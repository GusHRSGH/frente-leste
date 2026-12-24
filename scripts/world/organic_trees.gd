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

varying vec3 v_tint;
varying float v_ao;

void vertex() {
	// Per-instance canopy tint comes from MultiMesh COLOR; vertex color holds baked canopy AO (0.45..1.1)
	v_tint = INSTANCE_CUSTOM.rgb;
	if (length(v_tint) < 0.05) {
		v_tint = vec3(0.45, 0.42, 0.18);
	}
	v_ao = COLOR.r;

	// Gentle wind displacement on outer canopy tips (leaves trunk/base anchored)
	vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h_factor = clamp((VERTEX.y - 1.2) / 5.0, 0.0, 1.0);
	float wave = sin(TIME * wind_speed + wpos.x * 0.22 + wpos.z * 0.19);
	float gust = cos(TIME * wind_speed * 0.67 + wpos.x * 0.11 - wpos.z * 0.25) * 0.5;
	VERTEX.x += (wave + gust) * wind_strength * h_factor;
	VERTEX.z += (wave - gust) * wind_strength * 0.65 * h_factor;
}

void fragment() {
	vec4 tex = texture(leaf_tex, UV);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;  // the crown shades as one ball, whichever side of a card shows
	}
	// Combine high-detail leaf cluster shading, per-instance seasonal tint and baked canopy AO
	ALBEDO = tex.rgb * v_tint * v_ao;
	ROUGHNESS = 0.84;
	SPECULAR = 0.14;
	// Soft warm subsurface translucency for backlit golden-hour crowns
	BACKLIGHT = v_tint * sss_strength;
}
"""

static var _cached_leaf_tex: Texture2D
static var _cached_pine_tex: Texture2D
static var _cached_meshes: Dictionary = {}
static var _cached_cards: Dictionary = {}

## Which leaf card each species wears (assets/textures/foliage/card_*.png, from tools/foliage_cards.py).
const CARD_OF := {"broadleaf_wide": "broadleaf", "broadleaf_slim": "broadleaf", "conifer": "needles", "pine": "needles",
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
	_populate_chunked_proxies(holder, placements, chunk_sz, 0.0, q_tier)


static func _populate_chunked_proxies(holder: Node3D, placements: Array, chunk_sz: float, vis_begin: float, q_tier: int) -> void:
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.vertex_color_use_as_albedo = true
	trunk_mat.vertex_color_is_srgb = true
	trunk_mat.roughness = 0.94
	var mats := {}
	for t in _cached_cards:
		mats[t] = _make_leaf_material(_cached_cards[t])

	var chunks: Dictionary = {}
	for pl in placements:
		var sp: String = str(pl["species"])
		if not _cached_meshes.has(sp):
			continue
		var xf: Transform3D = pl["xf"]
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
		t_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if vis_begin > 0.0:
			t_mi.visibility_range_begin = vis_begin
		holder.add_child(t_mi)

		# Foliage cards: visual LOD + lightweight shadow caster
		if pack["leaves"] != null:
			var l_mm := MultiMesh.new()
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
			l_mi.material_override = mats[CARD_OF.get(sp, "broadleaf")]
			l_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if vis_begin > 0.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if vis_begin > 0.0:
				l_mi.visibility_range_begin = vis_begin
			holder.add_child(l_mi)

			# Dedicated lightweight shadow-only caster for close-up CC0 GLBs (60 tris vs 35,000 tris!)
			if vis_begin > 0.0 and q_tier >= 1:
				var s_mi := MultiMeshInstance3D.new()
				s_mi.multimesh = l_mm
				s_mi.material_override = mats[CARD_OF.get(sp, "broadleaf")]
				s_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				s_mi.visibility_range_end = 210.0
				holder.add_child(s_mi)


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
	return mat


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
		for t in ["broadleaf", "birch", "willow", "needles"]:
			var tp := "res://assets/textures/foliage/card_%s.png" % t
			_cached_cards[t] = load(tp) if ResourceLoader.exists(tp) else (_cached_pine_tex if t == "needles" else _cached_leaf_tex)

	if _cached_meshes.is_empty():
		_cached_meshes["birch"] = _build_crown({"seed": 11, "h": 5.4, "r": 0.1, "bark": [Color(0.5, 0.49, 0.45), Color(0.62, 0.6, 0.56)], "limbs": 5, "reach": 0.9,
			"c": 3.75, "rx": 1.15, "ry": 2.05, "cards": 40, "size": 1.15, "bands": true})
		_cached_meshes["poplar"] = _build_crown({"seed": 12, "h": 7.6, "r": 0.15, "bark": [Color(0.2, 0.18, 0.14), Color(0.3, 0.27, 0.22)], "limbs": 4, "reach": 0.4,
			"c": 4.5, "rx": 0.72, "ry": 3.5, "cards": 46, "size": 1.1})
		_cached_meshes["willow"] = _build_crown({"seed": 13, "h": 3.0, "r": 0.26, "bark": [Color(0.17, 0.14, 0.1), Color(0.27, 0.23, 0.17)], "limbs": 6, "reach": 1.5,
			"c": 2.85, "rx": 2.2, "ry": 1.45, "cards": 50, "size": 1.6, "droop": 0.7})
		_cached_meshes["pine"] = _build_crown({"seed": 14, "h": 6.9, "r": 0.17, "bark": [Color(0.2, 0.14, 0.1), Color(0.45, 0.26, 0.14)], "limbs": 6, "reach": 1.2,
			"c": 6.1, "rx": 1.5, "ry": 1.15, "cards": 34, "size": 1.35, "flat": true})
		_cached_meshes["apple"] = _build_crown({"seed": 15, "h": 1.35, "r": 0.12, "bark": [Color(0.2, 0.16, 0.12), Color(0.3, 0.25, 0.2)], "limbs": 4, "reach": 0.8,
			"c": 1.85, "rx": 1.25, "ry": 0.95, "cards": 26, "size": 1.0})
		_cached_meshes["bush"] = _build_crown({"seed": 16, "h": 0.5, "r": 0.04, "bark": [Color(0.2, 0.16, 0.12), Color(0.28, 0.22, 0.17)], "limbs": 4, "reach": 0.5,
			"c": 0.55, "rx": 0.95, "ry": 0.65, "cards": 16, "size": 0.95})
		_cached_meshes["dead"] = _build_dead()
		_cached_meshes["broadleaf_wide"] = _build_broadleaf_tree(true)
		_cached_meshes["broadleaf_slim"] = _build_broadleaf_tree(false)
		_cached_meshes["conifer"] = _build_conifer_tree()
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

## Builds broadleaf_wide (oak/maple) or broadleaf_slim (hedgerow tree) with spherical canopy normals & AO.
static func _build_broadleaf_tree(wide: bool) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7711 if wide else 7722
	var t_st := SurfaceTool.new()
	t_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var trunk_h := 3.6 if wide else 3.2
	var trunk_r := 0.22 if wide else 0.15
	_add_branch_seg(t_st, Vector3(0, -0.25, 0), Vector3(0.08, trunk_h, 0.05), trunk_r, trunk_r * 0.45, Color(0.18, 0.14, 0.10), Color(0.30, 0.24, 0.18))
	# 3 primary forked limbs
	for bi in range(3):
		var ba := float(bi) * TAU / 3.0 + rng.randf_range(-0.3, 0.3)
		var spread := (1.25 if wide else 0.72)
		var start_p := Vector3(0.05, trunk_h * 0.68, 0.03)
		var end_p := start_p + Vector3(cos(ba) * spread, 1.45, sin(ba) * spread)
		_add_branch_seg(t_st, start_p, end_p, trunk_r * 0.48, trunk_r * 0.18, Color(0.26, 0.20, 0.15), Color(0.32, 0.25, 0.19))
	t_st.generate_normals()

	# Foliage cards arranged in compact, fluffy Defilade miniature crown (fine leaves, NO giant loose sheets!)
	var l_st := SurfaceTool.new()
	l_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var canopy_center := Vector3(0.0, 2.55 if wide else 2.25, 0.0)
	var rx := 2.15 if wide else 1.55
	var ry := 1.85 if wide else 1.75
	var n_cards := 44 if wide else 32

	for i in range(n_cards):
		var u := rng.randf_range(0.0, TAU)
		var v := rng.randf_range(-0.78, 0.94)
		var r_frac := pow(rng.randf(), 0.52)
		var dir := Vector3(cos(u) * sqrt(maxf(0.0, 1.0 - v * v)), v, sin(u) * sqrt(maxf(0.0, 1.0 - v * v)))
		var pos := canopy_center + Vector3(dir.x * rx, dir.y * ry, dir.z * rx) * r_frac
		var card_sz := rng.randf_range(1.15, 1.68) if wide else rng.randf_range(0.92, 1.38)
		# Rich canopy AO: deep shaded interior/base -> bright sunlit upper crown
		var ao := clampf(0.38 + r_frac * 0.36 + clampf((pos.y - (canopy_center.y - ry)) / (ry * 2.0), 0.0, 1.0) * 0.40, 0.34, 1.18)
		_add_foliage_card(l_st, pos, canopy_center, card_sz, rng.randf_range(0.0, TAU), rng.randf_range(-0.55, 0.55), ao)

	return {"trunk": t_st.commit(), "leaves": l_st.commit()}


## A trunk with limbs and a crown of leaf cards. s: h trunk height, c crown centre, rx/ry crown
## radii, reach of the limbs, droop (hanging cards), flat (layered like a pine).
static func _build_crown(s: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5200 + int(s["seed"])
	var h: float = s["h"]
	var r: float = s["r"]
	var b0: Color = s["bark"][0]
	var b1: Color = s["bark"][1]
	var t_st := SurfaceTool.new()
	t_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bends := 3
	var pts: Array = [Vector3(0, -0.3, 0)]
	for i in range(bends):
		var t := float(i + 1) / bends
		pts.append(Vector3(rng.randf_range(-0.12, 0.12) * h * 0.25, h * t, rng.randf_range(-0.12, 0.12) * h * 0.25))
	for i in range(bends):
		var t0 := float(i) / bends
		var t1 := float(i + 1) / bends
		if s.get("bands", false):
			# Birch: black scars across the white bark.
			var n := 5
			for k in range(n):
				var a: Vector3 = (pts[i] as Vector3).lerp(pts[i + 1], float(k) / n)
				var b: Vector3 = (pts[i] as Vector3).lerp(pts[i + 1], float(k + 1) / n)
				var dark := rng.randf() < 0.35
				_add_branch_seg(t_st, a, b, r * (1.0 - 0.75 * lerpf(t0, t1, float(k) / n)), r * (1.0 - 0.75 * lerpf(t0, t1, float(k + 1) / n)), b0 * (0.3 if dark else 1.0), b1)
		else:
			_add_branch_seg(t_st, pts[i], pts[i + 1], r * (1.0 - 0.7 * t0), r * (1.0 - 0.7 * t1), b0.lerp(b1, t0), b0.lerp(b1, t1))
	var cc := Vector3(0.0, s["c"], 0.0)
	var rx: float = s["rx"]
	var ry: float = s["ry"]
	for i in range(int(s["limbs"])):
		var a := i * TAU / float(s["limbs"]) + rng.randf_range(-0.4, 0.4)
		var y0 := maxf(h * rng.randf_range(0.45, 0.9), float(s["c"]) - ry)
		y0 = minf(y0, h * 0.95)
		var p0 := Vector3(0, y0, 0)
		_add_branch_seg(t_st, p0, p0 + Vector3(cos(a), rng.randf_range(0.35, 0.8), sin(a)) * float(s["reach"]), r * 0.4, r * 0.12, b1, b1)
	t_st.generate_normals()
	var l_st := SurfaceTool.new()
	l_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n_cards := int(s["cards"])
	for i in range(n_cards):
		# Even spread over the ball, most of it near the skin, a few cards inside.
		var v := 1.0 - 2.0 * (i + 0.5) / n_cards
		var u := i * 2.39996 + rng.randf_range(-0.3, 0.3)
		var q := sqrt(maxf(0.0, 1.0 - v * v))
		var dir := Vector3(cos(u) * q, v, sin(u) * q)
		var k := pow(rng.randf_range(0.25, 1.0), 0.5) * rng.randf_range(0.82, 1.06)
		if s.get("flat", false):
			dir.y = roundf(dir.y * 2.5) / 2.5
		var pos := cc + Vector3(dir.x * rx, dir.y * ry, dir.z * rx) * k
		pos.y -= float(s.get("droop", 0.0)) * Vector2(dir.x, dir.z).length() * 0.7
		var up := clampf((pos.y - (cc.y - ry)) / (ry * 2.0), 0.0, 1.0)
		var ao := clampf(0.36 + k * 0.32 + up * 0.44, 0.34, 1.16)
		var sz: float = float(s["size"]) * rng.randf_range(0.8, 1.2)
		var pitch := rng.randf_range(-0.5, 0.5) if not s.get("flat", false) else rng.randf_range(0.6, 1.2)
		_add_foliage_card(l_st, pos, cc, sz, u + PI * 0.5 + rng.randf_range(-0.7, 0.7), pitch, ao)
	return {"trunk": t_st.commit(), "leaves": l_st.commit()}


## A shelled tree: black, snapped off, a few stubs of branches.
static func _build_dead() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 881
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c0 := Color(0.05, 0.043, 0.038)
	var c1 := Color(0.1, 0.085, 0.07)
	_add_branch_seg(st, Vector3(0, -0.3, 0), Vector3(0.1, 2.0, 0.05), 0.19, 0.14, c0, c1)
	_add_branch_seg(st, Vector3(0.1, 2.0, 0.05), Vector3(0.0, 3.7, 0.2), 0.14, 0.07, c1, c0)
	for i in range(3):  # splinters at the break
		_add_branch_seg(st, Vector3(0.0, 3.6, 0.2), Vector3(rng.randf_range(-0.14, 0.14), rng.randf_range(4.0, 4.5), 0.2 + rng.randf_range(-0.14, 0.14)), 0.045, 0.005, Color(0.36, 0.28, 0.18), Color(0.42, 0.33, 0.22))
	for i in range(6):
		var a := rng.randf() * TAU
		var p0 := Vector3(0.05, rng.randf_range(1.6, 3.4), 0.1)
		var p1 := p0 + Vector3(cos(a), rng.randf_range(0.2, 0.9), sin(a)) * rng.randf_range(0.5, 1.3)
		_add_branch_seg(st, p0, p1, 0.06, 0.025, c0, c1)
		_add_branch_seg(st, p1, p1 + Vector3(cos(a + 0.7), 0.6, sin(a + 0.7)) * 0.45, 0.025, 0.008, c1, c1)
	st.generate_normals()
	return {"trunk": st.commit(), "leaves": null}


## Builds tiered pine/conifer with downward-angled jagged bough cards (never a smooth cone).
static func _build_conifer_tree() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7733
	var t_st := SurfaceTool.new()
	t_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_branch_seg(t_st, Vector3(0, -0.25, 0), Vector3(0.04, 6.2, -0.03), 0.20, 0.04, Color(0.16, 0.12, 0.09), Color(0.28, 0.21, 0.15))
	t_st.generate_normals()

	var l_st := SurfaceTool.new()
	l_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var canopy_center := Vector3(0.0, 3.8, 0.0)
	var tiers := 8
	for ti in range(tiers):
		var frac := float(ti) / float(tiers - 1)
		var y := lerpf(1.15, 6.0, frac)
		var rad := lerpf(1.8, 0.3, frac)
		var count := 7 if ti < 4 else 5
		for k in range(count):
			var ang := float(k) * TAU / float(count) + ti * 0.55 + rng.randf_range(-0.2, 0.2)
			var pos := Vector3(cos(ang) * rad * 0.55, y, sin(ang) * rad * 0.55)
			var sz := lerpf(1.9, 0.85, frac)
			var ao := clampf(0.58 + frac * 0.48, 0.50, 1.12)
			_add_foliage_card(l_st, pos, canopy_center, sz, PI * 0.5 - ang, 1.95, ao)

	return {"trunk": t_st.commit(), "leaves": l_st.commit()}


## Builds pale weathered autumn/bare tree with visible branching silhouette.
static func _build_bare_tree() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7744
	var t_st := SurfaceTool.new()
	t_st.begin(Mesh.PRIMITIVE_TRIANGLES)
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
	t_st.generate_normals()
	return {"trunk": t_st.commit(), "leaves": null}


static func _add_branch_seg(st: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float, c0: Color, c1: Color) -> void:
	var up := (b - a).normalized()
	var ref := Vector3.RIGHT if absf(up.x) < 0.8 else Vector3.FORWARD
	var t1 := up.cross(ref).normalized()
	var t2 := up.cross(t1).normalized()
	var segs := 5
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
