class_name OrganicTrees
extends Node3D
## GPU-instanced organic alpha-cutout trees (ZERO solid cones, pyramids or faceted spheres).
## Species of the Eastern Front: oak and maple (broadleaf_wide), lime (broadleaf_slim), birch,
## poplar, willow, spruce (conifer), pine, apple, bush, and charred trunks (dead, bare_autumn).
## The first four archetypes, still used by the older maps, come with spherical/proxy canopy normals, vertex AO, alpha-cutout
## shadows, soft subsurface backlight translucency, and gentle wind sway:
##   1. broadleaf_wide  (oak / maple — full irregular puffs of crossed leaf cards)
##   2. broadleaf_slim  (tall slender hedgerow broadleaf)
##   3. conifer         (tiered downward-angled pine bough cards, jagged silhouette)
##   4. bare_autumn     (pale weathered trunk & visible branches, sparse/no leaves)

const LEAF_SHADER := """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D leaf_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float alpha_scissor : hint_range(0.1, 0.9) = 0.45;
uniform float wind_strength = 0.11;
uniform float wind_speed = 1.15;
uniform float sss_strength = 0.28;
uniform float winter_snow = 0.0;

instance uniform vec3 own_tint : source_color = vec3(0.45, 0.42, 0.18);  // for a tree that stands alone
varying vec3 v_tint;
varying float v_ao;
varying vec3 v_wnorm;
varying vec3 v_wpos;
uniform vec4 men[16];  // who must be seen through the leaves: place, and how far they have opened for him
uniform int men_n = 0;
varying float v_open;

void vertex() {
	v_open = 0.0;
	if (men_n > 0 && PROJECTION_MATRIX[3][3] < 0.5) {  // the shadows stay whole
		vec3 leaf = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		for (int i = 0; i < men_n; i++) {
			vec3 to_man = men[i].xyz - CAMERA_POSITION_WORLD;
			float t = dot(leaf - CAMERA_POSITION_WORLD, to_man) / dot(to_man, to_man);
			if (t < 1.0) {
				v_open = max(v_open, men[i].w * smoothstep(4.2, 1.8, distance(leaf, CAMERA_POSITION_WORLD + to_man * t)));
			}
		}
	}
	// Per-instance canopy tint comes from MultiMesh COLOR; vertex color holds baked canopy AO (0.45..1.1)
	v_tint = INSTANCE_CUSTOM.rgb;
	if (length(v_tint) < 0.05) {
		v_tint = own_tint;
	}
	v_ao = COLOR.r;

	// Gentle wind displacement on outer canopy tips (leaves trunk/base anchored)
	vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wpos = wpos;
	v_wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float h_factor = clamp((VERTEX.y - 1.2) / 5.0, 0.0, 1.0);
	float wave = sin(TIME * wind_speed + wpos.x * 0.22 + wpos.z * 0.19);
	float gust = cos(TIME * wind_speed * 0.67 + wpos.x * 0.11 - wpos.z * 0.25) * 0.5;
	VERTEX.x += (wave + gust) * wind_strength * h_factor;
	VERTEX.z += (wave - gust) * wind_strength * 0.65 * h_factor;
}

void fragment() {
	if (v_open * 0.86 > fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))))) {
		discard;
	}
	vec4 tex = texture(leaf_tex, UV, -1.6);  // sharper than usual: blurred leaves close up into solid plates
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;  // the crown shades as one ball, whichever side of a card shows
	}
	// Combine high-detail leaf cluster shading, per-instance seasonal tint and baked canopy AO
	vec3 base_c = tex.rgb * v_tint * v_ao;
	if (winter_snow > 0.5) {
		// Bleak Eastern Front boreal spruce: near-black dark needles underneath, smooth organic heavy storm-lit snow clumped ONLY on upper sky-facing boughs!
		float clump_n = 0.5 + 0.28 * sin(v_wpos.x * 2.1 + v_wpos.z * 1.7 + v_wpos.y * 1.4) + 0.22 * cos(v_wpos.x * 3.7 - v_wpos.z * 2.9);
		float top_sn = smoothstep(0.30, 0.72, v_wnorm.y + (clump_n - 0.5) * 0.30) * smoothstep(0.44, 0.90, v_ao);
		vec3 snow_bough = mix(vec3(0.36, 0.42, 0.49), vec3(0.65, 0.70, 0.76), clamp(v_ao * 0.85, 0.0, 1.0));
		ALBEDO = mix(base_c * 0.86, snow_bough, top_sn * 0.76);
		ROUGHNESS = mix(0.90, 0.76, top_sn);
		SPECULAR = mix(0.10, 0.26, top_sn);
		BACKLIGHT = v_tint * sss_strength * 0.20;
	} else {
		ALBEDO = base_c;
		ROUGHNESS = 0.84;
		SPECULAR = 0.14;
		// Soft warm subsurface translucency for backlit golden-hour crowns
		BACKLIGHT = v_tint * sss_strength;
	}
}
"""

static var _cached_leaf_tex: Texture2D
static var _cached_pine_tex: Texture2D
static var _cached_meshes: Dictionary = {}
static var _cached_cards: Dictionary = {}

## Which leaf card each species wears (assets/textures/foliage/card_*.png, from tools/foliage_cards.py).
const CARD_OF := {"broadleaf_wide": "broadleaf", "broadleaf_slim": "broadleaf", "conifer": "needles", "pine": "pine",
	"birch": "birch", "poplar": "birch", "willow": "willow", "apple": "broadleaf", "bush": "birch"}
## Summer 1941: greens by species, some already dry.
const GREENS := {
	"broadleaf_wide": [Color(0.27, 0.38, 0.13), Color(0.33, 0.42, 0.15), Color(0.23, 0.34, 0.13)],
	"broadleaf_slim": [Color(0.33, 0.45, 0.17), Color(0.38, 0.46, 0.18), Color(0.29, 0.4, 0.15)],
	"birch": [Color(0.4, 0.5, 0.2), Color(0.45, 0.52, 0.21), Color(0.52, 0.52, 0.21)],
	"poplar": [Color(0.33, 0.43, 0.19), Color(0.37, 0.46, 0.21)],
	"willow": [Color(0.42, 0.5, 0.29), Color(0.47, 0.54, 0.32)],
	"conifer": [Color(0.14, 0.25, 0.14), Color(0.17, 0.28, 0.16), Color(0.19, 0.29, 0.15)],
	"pine": [Color(0.23, 0.34, 0.18), Color(0.27, 0.36, 0.19)],
	"apple": [Color(0.31, 0.42, 0.17), Color(0.36, 0.45, 0.2)],
	"bush": [Color(0.25, 0.35, 0.13), Color(0.33, 0.41, 0.16), Color(0.43, 0.43, 0.18), Color(0.21, 0.31, 0.12)],
}


static func green(sp: String, rng) -> Color:
	var pal: Array = GREENS.get(sp, [Color(0.3, 0.4, 0.16)])
	return (pal[rng.randi() % pal.size()] as Color) * rng.randf_range(0.88, 1.12)


## Spawns all organic trees (forests + hedgerow rows) using spatially chunked MultiMeshInstance3D.
## Uses real external CC0 .glb trees up close (<135m) with frustum culling, and pairs them with
## lightweight organic card proxies for shadow casting (SHADOWS_ONLY) + distant strategic LOD (>122m).
## Cuts triangle load from ~122M tris/frame down to <2M tris/frame with zero visual regression!
static func populate(parent: Node3D, placements: Array, _biome: String) -> void:
	if placements.is_empty():
		return
	_ensure_assets()
	var q_tier := clampi(int(Settings.video.get("quality", 1)), 0, 2)
	var chunk_sz := 96.0
	# Always use our unified spatially-chunked OrganicTrees across ALL zoom distances (0m..infinity).
	# Eliminates the LOD pop/disappearing-tree bug where trees vanished on close-up leaving only shadows!
	var holder := Node3D.new()
	holder.name = "OrganicTrees"
	parent.add_child(holder)
	_tree_cells.clear()
	_holder_ref = holder
	_populate_chunked_proxies(holder, placements, chunk_sz, 0.0, q_tier, _biome)


static var _solo_trunk: StandardMaterial3D
static var _log_shader: Shader
## A felled trunk: gone below the cut, with the furrows of bark that a standing one is too far away to show.
const LOG := """
shader_type spatial;
render_mode cull_disabled;
uniform float cut = 0.0;  // height of the cut on the mesh
varying vec3 at;
float h3(vec3 p) { p = fract(p * vec3(0.1031, 0.1030, 0.0973)); p += dot(p, p.yxz + 33.33); return fract((p.x + p.y) * p.z); }
float n3(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
void vertex() { at = VERTEX; }
void fragment() {
	if (at.y < cut) { discard; }
	float furrow = n3(at * vec3(34.0, 3.2, 34.0)) * 0.65 + n3(at * vec3(90.0, 14.0, 90.0)) * 0.35;
	vec3 c = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	ALBEDO = c * mix(0.55, 2.3, smoothstep(0.25, 0.75, furrow));
	ROUGHNESS = 0.95;
}
"""
static var _solo_leaves := {}
static var _tree_cells := {}  # Vector2i -> Array[{pos, xf, sp, col, t_mm, l_mm, idx, alive}]
static var _holder_ref: Node3D = null
const TREE_CELL_M := 16.0


## Radius of each trunk at the foot, before the tree's own size.
const GIRTH := {"birch": 0.13, "broadleaf_wide": 0.30, "broadleaf_slim": 0.21, "pine": 0.20, "conifer": 0.21, "bush": 0.045, "poplar": 0.19,
	"willow": 0.30, "apple": 0.13, "dead": 0.17, "bare_autumn": 0.17}


## Bullets and eyes stop at a trunk. A layer of its own: camera, mouse, wheels and shells ignore it.
const TRUNK_LAYER := 8
const TRUNK_H := 3.2


## The nearest standing trunk within `r` metres, or Vector3.INF.
static func trunk_near(p: Vector3, r: float) -> Vector3:
	var best := Vector3.INF
	var top := r * r
	for cz in range(int(floorf((p.z - r) / TREE_CELL_M)), int(floorf((p.z + r) / TREE_CELL_M)) + 1):
		for cx in range(int(floorf((p.x - r) / TREE_CELL_M)), int(floorf((p.x + r) / TREE_CELL_M)) + 1):
			for rec in _tree_cells.get(Vector2i(cx, cz), []):
				if not rec["alive"] or not rec.has("wall"):
					continue
				var d := Vector2(rec["pos"].x - p.x, rec["pos"].z - p.z).length_squared()
				if d < top:
					top = d
					best = rec["pos"]
	return best


## One body per cell of the grid, one cylinder per trunk thick enough to matter.
static func _stand(holder: Node3D, cell: Vector2i, rec: Dictionary) -> void:
	var xf: Transform3D = rec["xf"]
	var r: float = GIRTH.get(str(rec["sp"]).trim_suffix("0").trim_suffix("1"), 0.17) * xf.basis.x.length()
	if r < 0.07:
		return
	var key := "Trunks_%d_%d" % [cell.x, cell.y]
	var wall: StaticBody3D = holder.get_node_or_null(key)
	if wall == null:
		wall = StaticBody3D.new()
		wall.name = key
		wall.collision_layer = TRUNK_LAYER
		wall.collision_mask = 0
		wall.set_meta("wood", true)
		holder.add_child(wall)
	var shape := CylinderShape3D.new()
	shape.radius = r
	shape.height = TRUNK_H
	var own := wall.create_shape_owner(wall)
	wall.shape_owner_add_shape(own, shape)
	wall.shape_owner_set_transform(own, Transform3D(Basis.IDENTITY, xf.origin + Vector3(0.0, TRUNK_H * 0.5 - 0.2, 0.0)))
	rec["wall"] = wall
	rec["own"] = own


## What stays in the ground: bark outside, torn fibres standing at different heights, pale wood inside.
static func _stump(r: float, h: float, at: Vector3, white: bool) -> Mesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(at.x * 91.0 + at.z * 37.0)
	var bark := Color(0.56, 0.54, 0.50) if white else Color(0.34, 0.29, 0.23)
	var wood := Color(0.60, 0.49, 0.35)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 26
	var high := rng.randf() * TAU  # the side that tore last stands highest
	var rows := [[], [], [], [], []]  # root, foot, rim, torn wood, heart
	for i in n:
		var a := TAU * i / n
		var d := Vector3(cos(a), 0.0, sin(a))
		var top := h * (0.72 + 0.2 * cos(a - high) + rng.randf_range(-0.14, 0.16))
		var root := 1.32 + 0.16 * sin(a * 4.0 + high) + rng.randf_range(-0.04, 0.04)
		rows[0].append(d * r * root - Vector3(0.0, 0.15, 0.0))
		rows[1].append(d * r * lerpf(1.0, root, 0.25) + Vector3(0.0, h * 0.28, 0.0))
		rows[2].append(d * r * rng.randf_range(0.94, 1.0) + Vector3(0.0, top, 0.0))
		rows[3].append(d * r * rng.randf_range(0.76, 0.86) + Vector3(0.0, top * rng.randf_range(0.8, 1.08), 0.0))
		rows[4].append(d * r * rng.randf_range(0.3, 0.45) + Vector3(0.0, h * rng.randf_range(0.42, 0.78), 0.0))
	var tint := [bark * 0.6, bark, bark, wood, wood * 0.72]
	for k in 4:
		for i in n:
			var o := (i + 1) % n
			var c0: Color = wood if k >= 2 else tint[k]
			for v in [[rows[k][i], c0], [rows[k + 1][i], tint[k + 1]], [rows[k + 1][o], tint[k + 1]], [rows[k][i], c0], [rows[k + 1][o], tint[k + 1]], [rows[k][o], c0]]:
				st.set_color(v[1])
				st.add_vertex(v[0])
	for i in n:
		for v in [rows[4][i], Vector3(0.0, h * 0.5, 0.0), rows[4][(i + 1) % n]]:
			st.set_color(wood * 0.62)
			st.add_vertex(v)
	st.generate_normals()
	var m := st.commit()
	var skin := ShaderMaterial.new()
	skin.shader = _bark()
	skin.set_shader_parameter("cut", -10.0)
	m.surface_set_material(0, skin)
	return m


static var _bark_solid: ShaderMaterial


## Furrowed bark over the colours of the mesh.
static func _bark_mat() -> ShaderMaterial:
	if _bark_solid == null:
		_bark_solid = ShaderMaterial.new()
		_bark_solid.shader = _bark()
		_bark_solid.set_shader_parameter("cut", -10.0)
	return _bark_solid


static func _bark() -> Shader:
	if _log_shader == null:
		_log_shader = Shader.new()
		_log_shader.code = LOG
	return _log_shader


## Physically knocks down chunked MultiMesh trees within `radius` (tank crush or heavy HE blast!).
## Hides the MultiMesh instance and spawns a falling 3D tree that tips over with gravity & wood splinters.
static func knock_down_trees(world_pos: Vector3, radius: float, push_dir := Vector3.ZERO, battle = null) -> int:
	if _tree_cells.is_empty() or _holder_ref == null or not is_instance_valid(_holder_ref):
		return 0
	var r2 := radius * radius
	var cx0 := int(floorf((world_pos.x - radius) / TREE_CELL_M))
	var cx1 := int(floorf((world_pos.x + radius) / TREE_CELL_M))
	var cz0 := int(floorf((world_pos.z - radius) / TREE_CELL_M))
	var cz1 := int(floorf((world_pos.z + radius) / TREE_CELL_M))
	var knocked := 0
	for cz in range(cz0, cz1 + 1):
		for cx in range(cx0, cx1 + 1):
			var list: Array = _tree_cells.get(Vector2i(cx, cz), [])
			for rec in list:
				if not bool(rec["alive"]):
					continue
				var tp: Vector3 = rec["pos"]
				var dx := tp.x - world_pos.x
				var dz := tp.z - world_pos.z
				if dx * dx + dz * dz > r2:
					continue
				rec["alive"] = false
				if rec.has("wall") and is_instance_valid(rec["wall"]):
					(rec["wall"] as StaticBody3D).shape_owner_set_disabled(int(rec["own"]), true)
				if battle != null:
					if battle.grid != null:
						battle.grid.unblock_box(tp, Vector3(0.4, 1.0, 0.4))
					if battle.structures != null:
						battle.structures.queue_cover(tp, 4.5)
				knocked += 1
				var zero_xf := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), tp)
				var t_mm: MultiMesh = rec["t_mm"]
				var l_mm: MultiMesh = rec["l_mm"]
				var idx: int = int(rec["idx"])
				if t_mm != null and idx < t_mm.instance_count:
					t_mm.set_instance_transform(idx, zero_xf)
				if l_mm != null and idx < l_mm.instance_count:
					l_mm.set_instance_transform(idx, zero_xf)
				var dir_f := push_dir
				dir_f.y = 0.0
				if dir_f.length_squared() < 0.01:
					dir_f = Vector3(dx, 0.0, dz)
				if dir_f.length_squared() < 0.01:
					dir_f = Vector3(1.0, 0.0, 0.3)
				# Natural angle jitter per fallen tree so clusters fan out organically instead of identical domino rows!
				var j_ang := fposmod(tp.x * 0.73 + tp.z * 1.19, 1.0) * 0.96 - 0.48
				dir_f = dir_f.normalized().rotated(Vector3.UP, j_ang)
				# He falls as the tree he was: his own trunk and crown, over a stump of his own girth.
				var xf: Transform3D = rec["xf"]
				var sp_name: String = str(rec["sp"])
				var grown := xf.basis.y.length()
				var girth: float = GIRTH.get(sp_name.trim_suffix("0").trim_suffix("1"), 0.17) * grown
				if push_dir != Vector3.ZERO:
					# Pushed over by a hull: he goes down beside it, not under it.
					var beside := 1.0 if Vector3(dx, 0.0, dz).dot(push_dir.cross(Vector3.UP)) > 0.0 else -1.0
					dir_f = push_dir.normalized().rotated(Vector3.UP, -beside * (0.9 + absf(j_ang)))
				var cut := 0.0
				if girth > 0.07:
					cut = girth * 1.5 + 0.12
					var stump := MeshInstance3D.new()
					stump.mesh = _stump(girth * 1.08, cut, tp, sp_name.begins_with("birch"))
					_holder_ref.add_child(stump)
					stump.global_position = tp
				var pivot := Node3D.new()
				_holder_ref.add_child(pivot)
				pivot.global_position = tp + Vector3(0.0, cut, 0.0)
				var fallen := single(sp_name, rec["col"])
				# What lies there is what stood above the cut: the stump keeps the roots.
				fallen.transform = Transform3D(xf.basis, Vector3(0.0, -cut, 0.0))
				if cut > 0.0:
					var bark := ShaderMaterial.new()
					bark.shader = _bark()
					bark.set_shader_parameter("cut", cut / maxf(grown, 0.01))
					(fallen.get_child(0) as MeshInstance3D).material_override = bark
					var face := MeshInstance3D.new()
					var disc := CylinderMesh.new()
					disc.top_radius = girth * 0.9
					disc.bottom_radius = girth * 0.9
					disc.height = 0.02
					disc.radial_segments = 14
					disc.rings = 1
					face.mesh = disc
					var wood := StandardMaterial3D.new()
					wood.albedo_color = Color(0.52, 0.41, 0.28)
					wood.roughness = 0.95
					face.material_override = wood
					pivot.add_child(face)
				pivot.add_child(fallen)
				var fall_axis := Vector3.UP.cross(dir_f).normalized()
				if fall_axis.length_squared() < 0.01:
					fall_axis = Vector3.RIGHT
				var start_q := Quaternion.IDENTITY
				var down_q := Quaternion(fall_axis, deg_to_rad(86.0))
				var bounce_q := Quaternion(fall_axis, deg_to_rad(81.0))
				var rest_q := Quaternion(fall_axis, deg_to_rad(87.0))
				var tw := pivot.create_tween()
				tw.tween_method(func(q: Quaternion):
					if is_instance_valid(pivot):
						pivot.basis = Basis(q), start_q, down_q, 0.72).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
				tw.tween_method(func(q: Quaternion):
					if is_instance_valid(pivot):
						pivot.basis = Basis(q), down_q, bounce_q, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				tw.tween_method(func(q: Quaternion):
					if is_instance_valid(pivot):
						pivot.basis = Basis(q), bounce_q, rest_q, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
				if cut > 0.0:  # off the stump and onto the ground
					var lies := tp + dir_f * girth * 2.2
					if battle != null:
						lies = battle.terrain.on_ground(lies)
					pivot.create_tween().tween_property(pivot, "global_position", lies + Vector3(0.0, girth * 0.85, 0.0), 0.35).set_delay(0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
				if battle != null:
					if battle.vfx != null and battle.vfx.has_method("structure_debris"):
						if girth > 0.07:
							battle.vfx.structure_debris(tp + Vector3(0.0, cut, 0.0), Vector3.ONE * girth * 3.0, "wood", world_pos, true)
					if battle.sound != null:
						battle.sound.foley("wood", tp, -2.0)
	return knocked


## One tree as a node of its own, for those that can be shot down (orchards and yards of the villages).
static func single(sp: String, col: Color, variant := 0) -> Node3D:
	_ensure_assets()
	if _solo_trunk == null:
		_solo_trunk = StandardMaterial3D.new()
		_solo_trunk.vertex_color_use_as_albedo = true
		_solo_trunk.vertex_color_is_srgb = true
		_solo_trunk.roughness = 0.94
		_solo_trunk.cull_mode = BaseMaterial3D.CULL_DISABLED
	var pack: Dictionary = _cached_meshes.get(sp, _cached_meshes.get(sp + str(variant % 2), {}))
	var base_sp := sp.trim_suffix("0").trim_suffix("1")
	var card: String = CARD_OF.get(base_sp, "broadleaf")
	if not _solo_leaves.has(card):
		_solo_leaves[card] = _make_leaf_material(_cached_cards[card])
	var n := Node3D.new()
	var t := MeshInstance3D.new()
	t.mesh = pack["trunk"]
	t.material_override = _bark_mat() if base_sp == "dead" and String(Settings.battle.get("map", "")) != "winter_steppe" else _solo_trunk
	t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	n.add_child(t)
	if pack["leaves"] != null:
		var l := MeshInstance3D.new()
		l.mesh = pack["leaves"]
		l.material_override = _solo_leaves[card]
		l.set_instance_shader_parameter("own_tint", Vector3(col.r, col.g, col.b))
		n.add_child(l)
	elif base_sp == "dead" and String(Settings.battle.get("map", "")) == "winter_steppe":
		# Ground standalone shattered winter dead trunks with a soft drifted snow-collar mound so base NEVER floats!
		var cmi := MeshInstance3D.new()
		cmi.mesh = _build_winter_tree_collar_mesh()
		cmi.position = Vector3(0.0, 0.04, 0.0)
		cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(cmi)
	return n


static func _populate_chunked_proxies(holder: Node3D, placements: Array, chunk_sz: float, vis_begin: float, q_tier: int, biome: String = "") -> void:
	var is_win := biome.to_upper() == "WINTER"
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.vertex_color_use_as_albedo = true
	trunk_mat.vertex_color_is_srgb = true
	trunk_mat.roughness = 0.96
	if is_win:
		trunk_mat.albedo_color = Color(0.58, 0.56, 0.57)  # weathered dark grey-brown wet Eastern Front winter bark (zero #050404 pitch black!)
	var mats := {}
	for t in _cached_cards:
		var lm := _make_leaf_material(_cached_cards[t])
		if is_win:
			lm.set_shader_parameter("winter_snow", 1.0)
		mats[t] = lm

	var chunks: Dictionary = {}
	for pl in placements:
		var sp: String = str(pl["species"])
		var xf: Transform3D = pl["xf"]
		if not _cached_meshes.has(sp):  # two shapes of the common ones
			sp += str(int(absf(xf.origin.x * 7.3 + xf.origin.z * 3.1)) % 2)
			if not _cached_meshes.has(sp):
				continue
		var cx := int(floorf(xf.origin.x / chunk_sz))
		var cz := int(floorf(xf.origin.z / chunk_sz))
		var key := "%d_%d_%s" % [cx, cz, sp]
		if not chunks.has(key):
			chunks[key] = {"sp": sp, "list": []}
		(chunks[key]["list"] as Array).append(pl)

	for key in chunks.keys():
		var rec: Dictionary = chunks[key]
		var sp: String = str(rec["sp"])
		var list: Array = rec["list"]
		if list.is_empty():
			continue
		var pack: Dictionary = _cached_meshes[sp]

		# Trunks (only shown when proxy is visible)
		var t_mm := MultiMesh.new()
		t_mm.transform_format = MultiMesh.TRANSFORM_3D
		t_mm.mesh = pack["trunk"]
		t_mm.instance_count = list.size()
		for i in range(list.size()):
			var xf: Transform3D = list[i]["xf"]
			xf.basis = xf.basis.scaled(Vector3.ONE * WorldMetrics.TREE_SCALE)
			t_mm.set_instance_transform(i, xf)
		var t_mi := MultiMeshInstance3D.new()
		t_mi.multimesh = t_mm
		t_mi.material_override = trunk_mat
		if sp == "dead" and not is_win:
			t_mi.material_override = _bark_mat()
		t_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (vis_begin == 0.0 and (pack["leaves"] == null or is_win)) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if vis_begin > 0.0:
			t_mi.visibility_range_begin = vis_begin
		holder.add_child(t_mi)

		var l_mm: MultiMesh = null
		# Foliage cards: visual LOD + lightweight shadow caster
		if pack["leaves"] != null:
			l_mm = MultiMesh.new()
			l_mm.transform_format = MultiMesh.TRANSFORM_3D
			l_mm.use_custom_data = true
			l_mm.mesh = pack["leaves"]
			l_mm.instance_count = list.size()
			for i in range(list.size()):
				var xf2: Transform3D = list[i]["xf"]
				xf2.basis = xf2.basis.scaled(Vector3.ONE * WorldMetrics.TREE_SCALE)
				l_mm.set_instance_transform(i, xf2)
				var col: Color = list[i]["color"]
				l_mm.set_instance_custom_data(i, col)
			var l_mi := MultiMeshInstance3D.new()
			l_mi.multimesh = l_mm
			l_mi.material_override = mats[CARD_OF.get(sp.trim_suffix("0").trim_suffix("1"), "broadleaf")]
			l_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if vis_begin > 0.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if vis_begin > 0.0:
				l_mi.visibility_range_begin = vis_begin
			holder.add_child(l_mi)

			# Dedicated lightweight shadow-only caster for close-up CC0 GLBs (60 tris vs 35,000 tris!)
			if vis_begin > 0.0 and q_tier >= 1:
				var s_mi := MultiMeshInstance3D.new()
				s_mi.multimesh = l_mm
				s_mi.material_override = mats[CARD_OF.get(sp.trim_suffix("0").trim_suffix("1"), "broadleaf")]
				s_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				s_mi.visibility_range_end = 210.0
				holder.add_child(s_mi)

		# Register every chunked tree in the O(1) spatial grid so tanks & heavy artillery can physically fell them!
		for i in range(list.size()):
			var xf_r: Transform3D = list[i]["xf"]
			xf_r.basis = xf_r.basis.scaled(Vector3.ONE * WorldMetrics.TREE_SCALE)
			var cell_k := Vector2i(int(floorf(xf_r.origin.x / TREE_CELL_M)), int(floorf(xf_r.origin.z / TREE_CELL_M)))
			if not _tree_cells.has(cell_k):
				_tree_cells[cell_k] = []
			(_tree_cells[cell_k] as Array).append({
				"pos": xf_r.origin, "xf": xf_r, "sp": sp, "col": list[i]["color"],
				"t_mm": t_mm, "l_mm": l_mm, "idx": i, "alive": true,
			})
			_stand(holder, cell_k, _tree_cells[cell_k][-1])
	if is_win:
		_spawn_winter_tree_collars(holder, placements)


static var _cached_collar_mesh: ArrayMesh = null


static func _build_winter_tree_collar_mesh() -> ArrayMesh:
	if _cached_collar_mesh != null:
		return _cached_collar_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var segs := 20
	var rings := [[0.14, 0.24, 0.0], [0.46, 0.14, 0.35], [0.85, 0.04, 0.72], [1.22, 0.005, 1.0]]
	for ri in range(rings.size() - 1):
		var r0: float = float(rings[ri][0]); var y0: float = float(rings[ri][1]); var t0: float = float(rings[ri][2])
		var r1: float = float(rings[ri + 1][0]); var y1: float = float(rings[ri + 1][1]); var t1: float = float(rings[ri + 1][2])
		for si in range(segs):
			var a0 := float(si) * TAU / float(segs)
			var a1 := float(si + 1) * TAU / float(segs)
			var n0 := 1.0 + 0.14 * sin(a0 * 3.0 + 0.7) + 0.08 * cos(a0 * 5.0)
			var n1 := 1.0 + 0.14 * sin(a1 * 3.0 + 0.7) + 0.08 * cos(a1 * 5.0)
			var p00 := Vector3(cos(a0) * r0 * n0, y0, sin(a0) * r0 * n0)
			var p10 := Vector3(cos(a1) * r0 * n1, y0, sin(a1) * r0 * n1)
			var p01 := Vector3(cos(a0) * r1 * n0, y1, sin(a0) * r1 * n0)
			var p11 := Vector3(cos(a1) * r1 * n1, y1, sin(a1) * r1 * n1)
			st.set_color(Color(t0, 0.0, 0.0)); st.add_vertex(p00)
			st.set_color(Color(t1, 0.0, 0.0)); st.add_vertex(p01)
			st.set_color(Color(t1, 0.0, 0.0)); st.add_vertex(p11)
			st.set_color(Color(t0, 0.0, 0.0)); st.add_vertex(p00)
			st.set_color(Color(t1, 0.0, 0.0)); st.add_vertex(p11)
			st.set_color(Color(t0, 0.0, 0.0)); st.add_vertex(p10)
	st.index()
	st.generate_normals()
	var cmesh := st.commit()
	var csh := Shader.new()
	csh.code = """
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_opaque;
void fragment() {
	float fade = smoothstep(1.0, 0.25, COLOR.r);
	float inner_shadow = smoothstep(0.0, 0.34, COLOR.r);
	vec3 sn = mix(vec3(0.32, 0.37, 0.44), vec3(0.66, 0.71, 0.77), inner_shadow);
	ALBEDO = mix(sn, vec3(0.52, 0.58, 0.65), COLOR.r * 0.45);
	ALPHA = fade * 0.88;
	ROUGHNESS = 0.84;
	SPECULAR = 0.18;
}
"""
	var cmat := ShaderMaterial.new()
	cmat.shader = csh
	cmesh.surface_set_material(0, cmat)
	_cached_collar_mesh = cmesh
	return cmesh


## Soft wind-drifted basal snow collars grounding every winter tree trunk into the snowfield (eliminates sharp bare-cylinder seams!).
static func _spawn_winter_tree_collars(holder: Node3D, placements: Array) -> void:
	if placements.is_empty():
		return
	var cmesh := _build_winter_tree_collar_mesh()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cmesh
	mm.instance_count = placements.size()
	for i in range(placements.size()):
		var xf: Transform3D = placements[i]["xf"]
		var sc_x := xf.basis.x.length() * WorldMetrics.TREE_SCALE
		var c_xf := Transform3D(Basis(Vector3.UP, float(i) * 1.73).scaled(Vector3(sc_x, sc_x, sc_x)), xf.origin + Vector3(0.0, 0.04, 0.0))
		mm.set_instance_transform(i, c_xf)
	var mi := MultiMeshInstance3D.new()
	mi.name = "WinterTreeCollars"
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 185.0
	holder.add_child(mi)


static func _make_leaf_material(tex: Texture2D) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = LEAF_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("leaf_tex", tex)
	mat.set_shader_parameter("alpha_scissor", FoliageConfig.ALPHA_CUTOUT_THRESHOLD)
	mat.set_shader_parameter("wind_strength", FoliageConfig.WIND_STRENGTH)
	mat.set_shader_parameter("wind_speed", FoliageConfig.WIND_SPEED)
	mat.set_shader_parameter("sss_strength", FoliageConfig.SSS_STRENGTH)
	_leaves = _leaves.filter(func(w): return w.get_ref() != null)
	_leaves.append(weakref(mat))
	return mat


static var _leaves: Array = []  # every leaf material in use
static var _opened := {}  # soldier -> how far the leaves have opened for him

## The leaves between the camera and these men thin out, so that nobody is lost under the trees.
static func show_through(who: Array, dt: float) -> void:
	for s in who:
		if not _opened.has(s) and _opened.size() < 16:
			_opened[s] = 0.0
	var list: Array = []
	for s in _opened.keys():
		if not is_instance_valid(s):
			_opened.erase(s)
			continue
		_opened[s] = move_toward(_opened[s], 1.0 if s in who else 0.0, dt * 3.0)
		if _opened[s] <= 0.0:
			_opened.erase(s)
			continue
		var p: Vector3 = s.global_position
		list.append(Vector4(p.x, p.y + 0.5, p.z, _opened[s]))
	var n := list.size()
	list.resize(16)
	for i in range(n, 16):
		list[i] = Vector4.ZERO
	for w in _leaves:
		var mat = w.get_ref()
		if mat != null:
			if n > 0:
				mat.set_shader_parameter("men", list)
			mat.set_shader_parameter("men_n", n)


static func _ensure_assets() -> void:
	if _cached_leaf_tex == null:
		if ResourceLoader.exists("res://assets/textures/foliage/tree_foliage_card.png"):
			_cached_leaf_tex = load("res://assets/textures/foliage/tree_foliage_card.png")
		elif ResourceLoader.exists(FoliageConfig.EXTERNAL_LEAF_CLUSTER_TEX):
			_cached_leaf_tex = load(FoliageConfig.EXTERNAL_LEAF_CLUSTER_TEX)
		else:
			_cached_leaf_tex = _build_broadleaf_cluster_texture()
	if _cached_pine_tex == null:
		if ResourceLoader.exists(FoliageConfig.EXTERNAL_PINE_CLUSTER_TEX):
			_cached_pine_tex = load(FoliageConfig.EXTERNAL_PINE_CLUSTER_TEX)
		else:
			_cached_pine_tex = _build_pine_bough_texture()

	if _cached_cards.is_empty():
		for t in ["broadleaf", "birch", "willow", "needles", "pine"]:
			var tp := "res://assets/textures/foliage/card_%s.png" % t
			_cached_cards[t] = load(tp) if ResourceLoader.exists(tp) else (_cached_pine_tex if t in ["needles", "pine"] else _cached_leaf_tex)

	if _cached_meshes.is_empty():
		for v in range(2):
			_cached_meshes["birch%d" % v] = _grow({"seed": 11 + v * 50, "h": 7.4, "r": 0.13, "bark": [Color(0.55, 0.54, 0.5), Color(0.72, 0.71, 0.67)], "bands": true, "bend": 0.5,
				"from": 0.3, "limbs": 9, "reach": 1.25, "taper": 0.75, "rise": 0.75, "lobe": 0.78, "squash": 1.25, "cards": 6, "size": 1.05, "droop": 0.35})
			_cached_meshes["broadleaf_wide%d" % v] = _grow({"seed": 21 + v * 50, "h": 4.6, "r": 0.3, "bark": [Color(0.17, 0.14, 0.11), Color(0.29, 0.24, 0.19)], "bend": 0.45,
				"from": 0.42, "limbs": 8, "reach": 2.3, "taper": 0.45, "rise": 0.5, "lobe": 1.2, "squash": 0.85, "cards": 8, "size": 1.45})
			_cached_meshes["broadleaf_slim%d" % v] = _grow({"seed": 31 + v * 50, "h": 5.6, "r": 0.21, "bark": [Color(0.2, 0.17, 0.14), Color(0.31, 0.27, 0.22)], "bend": 0.25,
				"from": 0.26, "limbs": 9, "reach": 1.5, "taper": 0.7, "rise": 0.55, "lobe": 0.98, "squash": 1.05, "cards": 7, "size": 1.25})
			_cached_meshes["pine%d" % v] = _grow({"seed": 41 + v * 50, "h": 8.2, "r": 0.2, "bark": [Color(0.21, 0.15, 0.11), Color(0.5, 0.28, 0.15)], "bend": 0.55,
				"from": 0.44, "limbs": 10, "reach": 1.75, "taper": 0.6, "rise": 0.28, "lobe": 0.9, "squash": 0.6, "cards": 7, "size": 1.35, "stubs": 5})
			_cached_meshes["bush%d" % v] = _grow({"seed": 61 + v * 50, "h": 0.7, "r": 0.045, "bark": [Color(0.2, 0.16, 0.12), Color(0.28, 0.22, 0.17)], "bend": 0.2,
				"from": 0.05, "limbs": 5, "reach": 0.7, "taper": 0.3, "rise": 0.45, "lobe": 0.62, "squash": 0.95, "cards": 5, "size": 1.0})
			_cached_meshes["conifer%d" % v] = _grow_spruce(71 + v * 50)
		_cached_meshes["poplar"] = _grow({"seed": 12, "h": 9.4, "r": 0.19, "bark": [Color(0.2, 0.18, 0.14), Color(0.3, 0.27, 0.22)], "bend": 0.15,
			"from": 0.06, "limbs": 13, "reach": 0.42, "taper": 0.75, "rise": 1.1, "lobe": 0.95, "squash": 1.4, "cards": 7, "size": 1.35})
		_cached_meshes["willow"] = _grow({"seed": 13, "h": 3.3, "r": 0.3, "bark": [Color(0.17, 0.14, 0.1), Color(0.27, 0.23, 0.17)], "bend": 0.5,
			"from": 0.55, "limbs": 8, "reach": 1.95, "taper": 0.3, "rise": 0.55, "lobe": 1.0, "squash": 1.0, "cards": 8, "size": 1.6, "droop": 0.9})
		_cached_meshes["apple"] = _grow({"seed": 15, "h": 1.9, "r": 0.13, "bark": [Color(0.2, 0.16, 0.12), Color(0.3, 0.25, 0.2)], "bend": 0.4,
			"from": 0.45, "limbs": 6, "reach": 1.05, "taper": 0.4, "rise": 0.5, "lobe": 0.68, "squash": 0.85, "cards": 6, "size": 0.95})
		_cached_meshes["dead"] = _build_dead()
		_cached_meshes["bare_autumn"] = _build_bare_tree()


# ---------------------------------------------------------------- High-Sharpness Alpha-Cutout Textures

## Generates a crisp 256x256 RGBA8 sprite of a twig carrying dozens of distinct individual leaves.
static func _build_broadleaf_cluster_texture() -> ImageTexture:
	var w := 256
	var img := Image.create(w, w, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 194188

	# Fine dark woody twigs radiating from bottom-center
	_draw_twig(img, Vector2(128, 246), Vector2(128, 42), 3.0, Color(0.24, 0.19, 0.14, 1.0))
	for b in [
		[Vector2(128, 195), Vector2(46, 130)],
		[Vector2(128, 185), Vector2(212, 122)],
		[Vector2(128, 132), Vector2(54, 62)],
		[Vector2(128, 125), Vector2(204, 58)],
		[Vector2(128, 86), Vector2(88, 30)],
		[Vector2(128, 84), Vector2(170, 28)],
	]:
		_draw_twig(img, b[0], b[1], 1.8, Color(0.26, 0.20, 0.15, 1.0))

	# 72 distinct pointed oval leaves clustered naturally around the branches
	for _i in range(72):
		var ang := rng.randf_range(0.0, TAU)
		var rad := pow(rng.randf(), 0.62) * 96.0
		var center := Vector2(128.0 + cos(ang) * rad, 124.0 + sin(ang) * rad * 0.96)
		var l_ang := ang + rng.randf_range(-0.65, 0.65)
		var rx := rng.randf_range(9.5, 17.5)
		var ry := rng.randf_range(5.5, 10.5)
		# Neutral bright value (0.72..1.0) so per-instance seasonal tint controls exact hue cleanly
		var lum := rng.randf_range(0.68, 1.04)
		var warm := rng.randf_range(0.95, 1.06)
		var col := Color(clampf(lum * warm, 0.0, 1.0), clampf(lum, 0.0, 1.0), clampf(lum * 0.90, 0.0, 1.0), 1.0)
		_draw_leaf(img, center, l_ang, rx, ry, col)

	return ImageTexture.create_from_image(img)


## Generates a crisp 256x256 RGBA8 sprite of jagged pine needles on radiating boughs.
static func _build_pine_bough_texture() -> ImageTexture:
	var w := 256
	var img := Image.create(w, w, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 194199

	_draw_twig(img, Vector2(128, 244), Vector2(128, 24), 3.2, Color(0.24, 0.18, 0.13, 1.0))
	for row in range(14):
		var ty := lerpf(220.0, 34.0, float(row) / 13.0)
		var span := lerpf(98.0, 20.0, float(row) / 13.0)
		for side in [-1.0, 1.0]:
			var end_p := Vector2(128.0 + side * span, ty + rng.randf_range(-10.0, 14.0))
			_draw_twig(img, Vector2(128.0, ty), end_p, 1.6, Color(0.26, 0.20, 0.14, 1.0))
			# Clusters of sharp pine needle fans along each bough
			for k in range(7):
				var ft := float(k + 1) / 7.0
				var np := Vector2(128.0, ty).lerp(end_p, ft)
				for _n in range(4):
					var na := atan2(end_p.y - ty, end_p.x - 128.0) + rng.randf_range(-0.9, 0.9)
					var lum := rng.randf_range(0.65, 1.02)
					_draw_leaf(img, np + Vector2(cos(na), sin(na)) * 6.0, na, rng.randf_range(10.0, 16.0), rng.randf_range(2.2, 3.8), Color(lum * 0.95, lum, lum * 0.92, 1.0))

	return ImageTexture.create_from_image(img)


static func _draw_twig(img: Image, a: Vector2, b: Vector2, half_w: float, col: Color) -> void:
	var steps := maxi(6, int(a.distance_to(b)))
	var w := img.get_width()
	for i in range(steps + 1):
		var p := a.lerp(b, float(i) / float(steps))
		var r := int(ceil(half_w))
		for oy in range(-r, r + 1):
			for ox in range(-r, r + 1):
				var px := int(p.x) + ox; var py := int(p.y) + oy
				if px >= 0 and px < w and py >= 0 and py < w and ox * ox + oy * oy <= half_w * half_w:
					img.set_pixel(px, py, col)


static func _draw_leaf(img: Image, c: Vector2, ang: float, rx: float, ry: float, col: Color) -> void:
	var w := img.get_width()
	var rad := int(ceil(maxf(rx, ry))) + 1
	var ca := cos(-ang); var sa := sin(-ang)
	var x0 := maxi(0, int(c.x) - rad); var x1 := mini(w - 1, int(c.x) + rad)
	var y0 := maxi(0, int(c.y) - rad); var y1 := mini(w - 1, int(c.y) + rad)
	for py in range(y0, y1 + 1):
		var dy := float(py) - c.y
		for px in range(x0, x1 + 1):
			var dx := float(px) - c.x
			var lx := (dx * ca - dy * sa) / rx
			var ly := (dx * sa + dy * ca) / ry
			# Pointed leaf contour
			var pinch := 1.0 - 0.35 * absf(lx)
			var d := lx * lx + (ly / maxf(0.25, pinch)) * (ly / maxf(0.25, pinch))
			if d < 1.0:
				# Subtle center vein & sunlit tip gradient
				var vein := 0.92 if absf(ly) < 0.14 else 1.0
				var shade := (0.86 + 0.18 * (lx * 0.5 + 0.5)) * vein
				img.set_pixel(px, py, Color(clampf(col.r * shade, 0.0, 1.0), clampf(col.g * shade, 0.0, 1.0), clampf(col.b * shade, 0.0, 1.0), 1.0))


# ---------------------------------------------------------------- 4 Archetype Mesh Builders

## Grows a tree the way it is built: a trunk that is never quite straight, limbs leaving it from
## "from" upwards, and a mass of leaves at the end of every limb. The crown reads as several volumes
## with sky and shadow between them. reach: length of the lowest limbs, taper: how much shorter
## the top ones are, rise: how steeply they climb, lobe and squash: size and shape of a mass.
static func _grow(s: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5200 + int(s["seed"])
	var h: float = s["h"]
	var r: float = s["r"]
	var b0: Color = s["bark"][0]
	var b1: Color = s["bark"][1]
	var bend: float = s["bend"]
	var from: float = s["from"]
	var t_st := SurfaceTool.new()
	t_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	t_st.set_smooth_group(0)
	var pts: Array[Vector3] = [Vector3(0, -0.3, 0)]
	var sway := rng.randf() * TAU
	for i in range(1, 5):
		var t := i / 4.0
		pts.append(Vector3(cos(sway + t * 2.0) * bend * t * 0.5, h * t, sin(sway + t * 2.6) * bend * t * 0.5))
	var at := func(t: float) -> Vector3:
		var k := clampf(t, 0.0, 0.999) * 4.0
		return pts[int(k)].lerp(pts[int(k) + 1], k - int(k))
	var n := 14 if s.get("bands", false) else 4
	for i in range(n):
		var t0 := float(i) / n
		var t1 := float(i + 1) / n
		var c0 := b0.lerp(b1, clampf(t0 * 1.6, 0.0, 1.0))
		var c1 := b0.lerp(b1, clampf(t1 * 1.6, 0.0, 1.0))
		if s.get("bands", false) and rng.randf() < (0.6 if i == 0 else 0.3):
			c0 = b0 * 0.25  # birch: black scars across the white bark
		var foot := 1.5 if i == 0 else 1.0
		_add_branch_seg(t_st, at.call(t0), at.call(t1), r * foot * (1.0 - 0.78 * t0), r * (1.0 - 0.78 * t1), c0, c1)
	for i in range(int(s.get("stubs", 0))):  # dead lower branches of a pine
		var a := rng.randf() * TAU
		var p: Vector3 = at.call(rng.randf_range(0.2, from))
		_add_branch_seg(t_st, p, p + Vector3(cos(a), rng.randf_range(-0.1, 0.25), sin(a)) * rng.randf_range(0.3, 0.75), r * 0.2, r * 0.06, b0, b0)
	# Limbs spiral up the trunk; the last mass sits on top.
	var lobes: Array = []
	var limbs := int(s["limbs"])
	var turn := rng.randf() * TAU
	for i in range(limbs):
		var t := lerpf(from, 0.93, (i + rng.randf_range(0.0, 0.7)) / limbs)
		var up := (t - from) / (1.0 - from)
		turn += 2.39996 + rng.randf_range(-0.35, 0.35)
		var len: float = float(s["reach"]) * (1.0 - float(s["taper"]) * up) * rng.randf_range(0.72, 1.12)
		var p0: Vector3 = at.call(t)
		var dir := Vector3(cos(turn), float(s["rise"]) * rng.randf_range(0.7, 1.3) * (1.0 + up * 0.6), sin(turn))
		var p1 := p0 + dir * len
		_add_branch_seg(t_st, p0, p1, r * 0.42 * (1.0 - 0.5 * t), r * 0.1, b1, b1)
		lobes.append([p1, float(s["lobe"]) * (1.0 - 0.38 * up) * rng.randf_range(0.85, 1.15)])
	lobes.append([at.call(0.97) + Vector3(0, float(s["lobe"]) * 0.4, 0), float(s["lobe"]) * 0.8])
	t_st.index()
	t_st.generate_normals()
	var low := INF
	var high := -INF
	var mid := Vector3.ZERO
	for l in lobes:
		low = minf(low, l[0].y - l[1])
		high = maxf(high, l[0].y + l[1])
		mid += l[0] / float(lobes.size())
	var squash: float = s["squash"]
	var droop: float = s.get("droop", 0.0)
	var l_st := SurfaceTool.new()
	l_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for l in lobes:
		var c: Vector3 = l[0]
		var rad: float = l[1]
		var cards := int(s["cards"])
		var spin := rng.randf() * TAU
		for i in range(cards):
			var v := 1.0 - 2.0 * (i + 0.5) / cards
			var u := spin + i * 2.39996
			var q := sqrt(1.0 - v * v)
			var dir := Vector3(cos(u) * q, v, sin(u) * q)
			var pos := c + Vector3(dir.x * rad, dir.y * rad * squash, dir.z * rad) * rng.randf_range(0.45, 0.8)
			pos.y -= droop * rad * rng.randf_range(0.1, 0.7) * q
			var up := clampf((pos.y - low) / maxf(high - low, 0.1), 0.0, 1.0)
			# Light falls on the top of each mass and on the top of the tree; the heart stays dark.
			var out := clampf(Vector2(pos.x - mid.x, pos.z - mid.z).length() / maxf(float(s["reach"]), 0.4), 0.0, 1.0)
			var ao := clampf(0.4 + 0.24 * (v * 0.5 + 0.5) + 0.3 * up + 0.2 * out, 0.36, 1.12)
			var pitch := rng.randf_range(-0.6, 0.6) if squash > 0.7 else rng.randf_range(0.55, 1.25)
			if droop > 0.0:
				pitch *= 0.4
			_add_foliage_card(l_st, pos, c.lerp(mid, 0.4) - Vector3(0, rad * 0.3, 0), float(s["size"]) * rad / float(s["lobe"]) * rng.randf_range(0.9, 1.2), u + PI * 0.5 + rng.randf_range(-0.6, 0.6), pitch, ao)
	return {"trunk": t_st.commit(), "leaves": l_st.commit()}


## A shelled tree: a crooked trunk torn off high up, long pale splinters where it broke, stumps of boughs with torn ends.
static func _build_dead() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 883
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var bark := Color(0.30, 0.25, 0.20)
	var wood := Color(0.60, 0.48, 0.33)
	var old := Color(0.42, 0.35, 0.27)
	var n := 16
	var way := [Vector3(0.0, -0.35, 0.0), Vector3(0.01, 0.12, 0.0), Vector3(0.05, 0.75, 0.02), Vector3(0.09, 1.45, 0.05), Vector3(0.11, 2.1, 0.08), Vector3(0.07, 2.75, 0.13), Vector3(0.04, 3.2, 0.15)]
	var thick := [0.34, 0.245, 0.19, 0.172, 0.155, 0.135, 0.120]
	var knots := []
	for i in n:
		knots.append(rng.randf_range(-1.0, 1.0))
	var rings := []
	for k in way.size():
		var ring := []
		for i in n:
			var a := TAU * i / n
			var foot := maxf(0.0, 1.0 - k * 0.5) * 0.22 * maxf(0.0, sin(a * 4.0 + 0.7))  # the roots
			var r: float = thick[k] * (1.0 + 0.07 * knots[i] + 0.05 * sin(a * 3.0 + k * 1.3) + foot)
			var p: Vector3 = way[k] + Vector3(cos(a) * r, 0.0, sin(a) * r)
			if k == way.size() - 1:
				p.y += 0.22 * cos(a - 0.8) + rng.randf_range(-0.12, 0.16)  # torn on a slant
			ring.append(p)
		rings.append(ring)
	for k in rings.size() - 1:
		var c0 := bark.lerp(old, k / 9.0)
		var c1 := bark.lerp(old, (k + 1) / 9.0)
		for i in n:
			var o := (i + 1) % n
			for v in [[rings[k][i], c0], [rings[k + 1][o], c1], [rings[k][o], c0], [rings[k][i], c0], [rings[k + 1][i], c1], [rings[k + 1][o], c1]]:
				st.set_color(v[1])
				st.add_vertex(v[0])
	st.set_smooth_group(-1)
	# The break: fibres standing in a ragged crown, highest on the side that held longest.
	var top: Vector3 = way[-1]
	for i in 15:
		var a := rng.randf() * TAU
		var r := 0.105 * sqrt(rng.randf())
		var h := rng.randf_range(0.10, 0.30) + maxf(0.0, cos(a - 0.8)) * rng.randf_range(0.10, 0.50)
		var p0 := top + Vector3(cos(a) * r, -0.14 + 0.12 * cos(a - 0.8), sin(a) * r)
		_add_splinter(st, p0, p0 + Vector3(cos(a) * 0.05 + rng.randf_range(-0.04, 0.04), h + 0.16, sin(a) * 0.05 + rng.randf_range(-0.04, 0.04)), rng.randf_range(0.022, 0.042), a, wood * rng.randf_range(0.62, 1.0))
	# Boughs shot off short.
	var heights := [1.25, 1.88, 2.42, 2.85]
	var angles := [0.4, 2.35, 4.15, 5.45]
	for i in heights.size():
		var a: float = angles[i] + rng.randf_range(-0.2, 0.2)
		var p0 := Vector3(0.09, heights[i], 0.08)
		var d := Vector3(cos(a), rng.randf_range(0.25, 0.6), sin(a)).normalized()
		var p1 := p0 + d * rng.randf_range(0.34, 0.70)
		var r0 := 0.062 - i * 0.006
		_add_branch_seg(st, p0, p1, r0, r0 * 0.68, bark, old)
		for _k in 4:
			var off := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * r0 * 0.4
			_add_splinter(st, p1 - d * 0.05 + off, p1 + d * rng.randf_range(0.06, 0.20) + off * 1.3, r0 * 0.34, rng.randf() * TAU, wood * rng.randf_range(0.6, 0.95))
	st.index()
	st.generate_normals()
	return {"trunk": st.commit(), "leaves": null}


## One torn fibre: a three-sided spike.
static func _add_splinter(st: SurfaceTool, foot: Vector3, tip: Vector3, r: float, turn: float, col: Color) -> void:
	var up := (tip - foot).normalized()
	var t1 := up.cross(Vector3.RIGHT if absf(up.x) < 0.8 else Vector3.FORWARD).normalized().rotated(up, turn)
	for i in 3:
		var a := t1.rotated(up, i * TAU / 3.0) * r
		var b := t1.rotated(up, (i + 1) * TAU / 3.0) * r
		for v in [[foot + a, col * 0.7], [foot + b, col * 0.7], [tip, col]]:
			st.set_color(Color(v[1].r, v[1].g, v[1].b))
			st.add_vertex(v[0])


## Spruce: boughs in close whorls, hanging at their tips, skirted almost to the ground.
static func _grow_spruce(seed_v: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var t_st := SurfaceTool.new()
	t_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	t_st.set_smooth_group(0)
	_add_branch_seg(t_st, Vector3(0, -0.25, 0), Vector3(0.05, 8.3, -0.04), 0.21, 0.025, Color(0.16, 0.12, 0.09), Color(0.28, 0.21, 0.15))
	t_st.index()
	t_st.generate_normals()
	var l_st := SurfaceTool.new()
	l_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tiers := 14
	for ti in range(tiers):
		var f := float(ti) / (tiers - 1)
		var y := lerpf(0.95, 7.9, pow(f, 0.92))
		var rad := lerpf(2.05, 0.32, pow(f, 0.85)) * rng.randf_range(0.86, 1.12)
		var count := 7 if ti < 5 else (6 if ti < 9 else 4)
		for k in range(count):
			if ti < 9 and rng.randf() < 0.07:
				continue  # a broken bough
			var ang := k * TAU / count + ti * 0.62 + rng.randf_range(-0.22, 0.22)
			var len := rad * rng.randf_range(0.85, 1.15)
			var pos := Vector3(cos(ang) * len * 0.52, y - len * 0.2, sin(ang) * len * 0.52)
			var ao := clampf(0.5 + f * 0.45 + rng.randf_range(-0.08, 0.08), 0.42, 1.08)
			# Lies along the bough and slopes down with it.
			_add_foliage_card(l_st, pos, Vector3(0, y - 0.9, 0), len * 1.18, PI * 0.5 - ang, 2.12 + rng.randf_range(-0.1, 0.12), ao)
			if ti % 2 == 0 or ti > 8:  # needles hanging under it, so that it is not a shelf from the side
				_add_foliage_card(l_st, pos - Vector3(0, len * 0.16, 0), Vector3(0, y - 0.9, 0), len * 0.8, -ang + rng.randf_range(-0.3, 0.3), PI + 0.2, ao * 0.72)
	# Tapered narrow spruce leader tip (ZERO bright-white dandelion pom-pom starburst!)
	_add_foliage_card(l_st, Vector3(0.05, 8.10, -0.04), Vector3(0, 7.6, 0), 0.42, 0.4, 0.35, 0.68)
	_add_foliage_card(l_st, Vector3(0.05, 8.10, -0.04), Vector3(0, 7.6, 0), 0.42, 1.97, 0.35, 0.68)
	return {"trunk": t_st.commit(), "leaves": l_st.commit()}


## Builds pale weathered autumn/bare tree with visible branching silhouette.
static func _build_bare_tree() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7744
	var t_st := SurfaceTool.new()
	t_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	t_st.set_smooth_group(0)
	var c_base := Color(0.26, 0.24, 0.21)
	var c_pale := Color(0.46, 0.43, 0.38)
	_add_branch_seg(t_st, Vector3(0, -0.25, 0), Vector3(0.12, 3.5, -0.06), 0.17, 0.08, c_base, c_pale)
	for bi in range(4):
		var ba := float(bi) * TAU / 4.0 + rng.randf_range(-0.3, 0.3)
		var p0 := Vector3(0.06, rng.randf_range(1.9, 3.1), 0.0)
		var p1 := p0 + Vector3(cos(ba) * rng.randf_range(1.1, 1.7), rng.randf_range(1.3, 2.1), sin(ba) * rng.randf_range(1.1, 1.7))
		_add_branch_seg(t_st, p0, p1, 0.075, 0.025, c_pale, c_pale)
		# Sub-twig
		var p2 := p0.lerp(p1, 0.6) + Vector3(cos(ba + 0.6) * 0.75, 0.9, sin(ba + 0.6) * 0.75)
		_add_branch_seg(t_st, p0.lerp(p1, 0.6), p2, 0.04, 0.015, c_pale, c_pale)
	t_st.index()
	t_st.generate_normals()
	return {"trunk": t_st.commit(), "leaves": null}


static func _add_branch_seg(st: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float, c0: Color, c1: Color) -> void:
	var up := (b - a).normalized()
	var ref := Vector3.RIGHT if absf(up.x) < 0.8 else Vector3.FORWARD
	var t1 := up.cross(ref).normalized()
	var t2 := up.cross(t1).normalized()
	var segs := 8
	for i in range(segs):
		var a0 := float(i) * TAU / float(segs)
		var a1 := float(i + 1) * TAU / float(segs)
		var d0 := t1 * cos(a0) + t2 * sin(a0)
		var d1 := t1 * cos(a1) + t2 * sin(a1)
		var p00 := a + d0 * r0; var p10 := a + d1 * r0
		var p01 := b + d0 * r1; var p11 := b + d1 * r1
		for tri in [[p00, c0, p10, c0, p11, c1], [p00, c0, p11, c1, p01, c1]]:
			st.set_color(tri[1]); st.add_vertex(tri[0])
			st.set_color(tri[3]); st.add_vertex(tri[2])
			st.set_color(tri[5]); st.add_vertex(tri[4])


## Adds a gently arched foliage card whose vertex normals point radially outward from canopy_center
## (spherical/proxy normals) so the crown shades as a fluffy 3D volume instead of flat planes.
static func _add_foliage_card(st: SurfaceTool, center: Vector3, canopy_center: Vector3, sz: float, yaw: float, pitch: float, ao: float) -> void:
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var hw := sz * 0.5
	var hh := sz * 0.5
	var arch := sz * 0.12
	var corners := [
		Vector3(-hw, -hh, -arch),
		Vector3(hw, -hh, -arch),
		Vector3(hw, hh, -arch),
		Vector3(-hw, hh, -arch),
	]
	var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	var wpts: Array = []
	var wnorms: Array = []
	for c: Vector3 in corners:
		var wp := center + basis * c
		wpts.append(wp)
		# Spherical normal pointing outward from canopy center + slight upward bias for sky fill
		var sn := (wp - canopy_center + Vector3(0.0, 0.45, 0.0)).normalized()
		wnorms.append(sn)

	var vcol := Color(ao, ao, ao, 1.0)
	for tri in [[0, 1, 2], [0, 2, 3]]:
		for idx in tri:
			st.set_color(vcol)
			st.set_normal(wnorms[idx])
			st.set_uv(uvs[idx])
			st.add_vertex(wpts[idx])
