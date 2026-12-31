class_name Scenery
extends RefCounted
## Visual-only dressing of the battlefield: tufts of grass and wheat that sway in the
## wind, wild flowers, stones, small shrubs, and smoke rising from burning villages
## beyond the map edge. Nothing here blocks movement, bullets or sight, so the
## battle plays exactly the same with or without it.

const SWAY_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform float sway = 0.12;
uniform float base = 0.0;
uniform float roughness_v = 1.0;
void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = max(VERTEX.y + base, 0.0);
	float gust = 0.6 + 0.4 * sin(TIME * 0.4 + wp.x * 0.02);
	VERTEX.x += sin(TIME * 1.7 + wp.x * 0.35 + wp.z * 0.21) * sway * h * gust;
	VERTEX.z += cos(TIME * 1.3 + wp.z * 0.3 + wp.x * 0.1) * sway * 0.6 * h * gust;
	NORMAL = vec3(0.0, 1.0, 0.0);
}
void fragment() {
	// Lit like the ground under it, whichever side of the blade faces the camera.
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALBEDO = COLOR.rgb;
	ROUGHNESS = roughness_v;
}
"""

var _rng := RandomNumberGenerator.new()
var _shader: Shader


func sway_material(strength: float, base: float, wet: bool) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SWAY_SHADER
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("sway", strength)
	m.set_shader_parameter("base", base)
	m.set_shader_parameter("roughness_v", 0.55 if wet else 1.0)
	return m


var H := 150.0
var K := 1.0  # area relative to the 300 m map
var _excl: VegetationAssetLoader.ExclusionMask = null


func build(parent: Node3D, terrain, weather_preset: int, fx, structures = null) -> void:
	var map_seed := int(terrain.layout.get("seed", 4141))
	_rng = WorldSeed.new(map_seed).sub("decoration")
	H = terrain.HALF
	K = (H / 150.0) * (H / 150.0)
	_excl = VegetationAssetLoader.ExclusionMask.new()
	_excl.build_from_world(terrain, structures, 0.65)
	var root := Node3D.new()
	root.name = "Scenery"
	parent.add_child(root)
	var windy := weather_preset == 3
	var wet := weather_preset == 3
	var biome := str(terrain.blueprint.params.get("biome", "")) if terrain.blueprint != null else ""
	var is_winter := biome == "WINTER"
	if is_winter:
		# Grim Eastern Front winter steppe: wet-basalt frosted rocks, stark dark-umber frosted sedge, brooding horizon battle smoke!
		_winter_steppe_tufts(root, terrain, windy)
		_stones(root, terrain, true)
		_far_smoke(root, fx, true)
		return
	if not biome in ["WINTER", "DESERT"] and terrain.crops != null:
		var gf := GrassField.new()
		root.add_child(gf)
		gf.build(terrain, clampi(int(Settings.video.get("quality", 1)), 0, 2), windy)
		if terrain.crops.has_fields:
			var wf := GrassField.new()
			root.add_child(wf)
			wf.build(terrain, clampi(int(Settings.video.get("quality", 1)), 0, 2), windy, true)
	elif biome != "WINTER":
		_grass(root, terrain, windy, wet, weather_preset)
	_verges(root, terrain)
	_gardens(root, terrain)
	_stones(root, terrain, false)
	_shrubs(root, terrain, windy, wet)
	_pbr_flora(root, terrain)
	_waterside(root, terrain, windy, wet)
	_nettles(root, terrain)
	_far_smoke(root, fx)


## Three crossed blades, dark at the root and light at the tip.
func _tuft_mesh(h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(3):
		var a := k * PI / 3.0
		var d := Vector3(cos(a), 0.0, sin(a)) * 0.22
		var lean := Vector3(sin(a * 2.0), 0.0, cos(a * 3.0)) * 0.08
		for tri in [[-d, d, lean + Vector3(0, h, 0)]]:
			st.set_color(Color(0.55, 0.6, 0.5))
			st.add_vertex(tri[0])
			st.set_color(Color(0.55, 0.6, 0.5))
			st.add_vertex(tri[1])
			st.set_color(Color(1.15, 1.15, 1.0))
			st.add_vertex(tri[2])
	return st.commit()


func _multimesh(root: Node3D, mesh: Mesh, mat: Material, xforms: Array, colors: Array, shadows := false, vis_end := 0.0) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, colors[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if vis_end > 0.0:
		mi.visibility_range_end = vis_end
	root.add_child(mi)


func _open_ground(terrain, x: float, z: float) -> bool:
	if _excl != null and _excl.is_blocked(x, z):
		return false
	if terrain.road_net != null and terrain.road_net.road_weight(x, z) > 0.2:
		return false
	if terrain.zone_map != null:
		var zn: int = terrain.zone_map.zone_at(x, z)
		if zn == ZoneMap.Zone.ROAD or zn == ZoneMap.Zone.VILLAGE_CORE or zn == ZoneMap.Zone.FARMSTEAD or zn == ZoneMap.Zone.FIELD or zn == ZoneMap.Zone.OBJECTIVE or zn == ZoneMap.Zone.TRENCH:
			return false
		return terrain.zone_at(x, z) == ""
	if absf(z) < 5.0:
		return false  # the road
	if Vector2(x, z).length() < 30.0:
		return false  # the village square
	return terrain.zone_at(x, z) == ""


func _grass(root: Node3D, terrain, windy: bool, wet: bool, preset: int) -> void:
	# Dense swaying tall steppe grass imported from the Main Menu trench diorama (Print 2):
	# 4-card curved crossed alpha-cutout blades clustered in organic fBM patches across fields & margins!
	var xforms: Array = []
	var colors: Array = []
	var dry := Color(0.96, 0.86, 0.54)
	var green := Color(0.68, 0.78, 0.42)
	if preset == 3:
		green = Color(0.58, 0.70, 0.44)
	var noise := FastNoiseLite.new()
	noise.seed = int(terrain.layout.get("seed", 4141)) + 77
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = 0.028
	var q_tier := clampi(int(Settings.video.get("quality", 1)), 0, 2)
	var density_mul := 0.60 if q_tier == 0 else (0.85 if q_tier == 1 else 1.0)
	# Cheap far away (drawn up to 165 m only), so the whole map gets its share.
	var step_m := (2.45 if H > 350.0 else 1.65) / sqrt(density_mul)
	var max_inst := int((150000 if H > 350.0 else 26000) * density_mul)
	var hydro_old = terrain.layout.get("hydrology", null)
	var x0 := -H + 6.0
	while x0 < H - 6.0 and xforms.size() < max_inst:
		var z0 := -H + 6.0
		while z0 < H - 6.0 and xforms.size() < max_inst:
			var x := x0 + _rng.randf_range(-step_m * 0.46, step_m * 0.46)
			var z := z0 + _rng.randf_range(-step_m * 0.46, step_m * 0.46)
			z0 += step_m
			if _excl != null and _excl.is_blocked(x, z):
				continue
			if hydro_old != null and hydro_old.has_method("is_water") and hydro_old.is_water(Vector2(x, z), 2.5):
				continue
			if terrain.road_net != null and terrain.road_net.road_weight(x, z) > 0.14:
				continue
			if terrain.zone_map != null:
				var zn: int = terrain.zone_map.zone_at(x, z)
				if zn == ZoneMap.Zone.ROAD or zn == ZoneMap.Zone.VILLAGE_CORE or zn == ZoneMap.Zone.TRENCH:
					continue
			# Organic fBM clustering: lush dense patches alternating with short grazed clearings
			var nval := noise.get_noise_2d(x, z) * 0.5 + 0.5
			if nval < 0.36:
				continue
			var y: float = terrain.height_at(x, z)
			var s := _rng.randf_range(0.85, 1.55) * (0.78 + 0.45 * clampf((nval - 0.44) / 0.56, 0.0, 1.0))
			var rot_b := Basis(Vector3.UP, _rng.randf() * TAU)
			var b := rot_b.scaled(Vector3(s, s * _rng.randf_range(0.82, 1.28), s))
			xforms.append(Transform3D(b, Vector3(x, y - 0.04, z)))
			colors.append(green.lerp(dry, clampf(nval * 0.92, 0.0, 1.0)))
		x0 += step_m
	if xforms.is_empty():
		return
	var mesh := _build_menu_tall_grass_mesh()
	var mat := _build_menu_tall_grass_mat(windy, wet)
	_multimesh_chunked(root, mesh, mat, xforms, colors, false, 165.0, 64.0)


func _build_menu_tall_grass_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var up_n := Vector3(0.0, 1.0, 0.0)
	var card_angles := [0.0, 0.78, 1.57, 2.36]
	var card_offsets := [Vector2(0.0, 0.0), Vector2(0.09, -0.06), Vector2(-0.08, 0.07), Vector2(0.06, 0.09)]
	var w_half := 0.44
	var h_total := 0.74
	for c_idx in range(card_angles.size()):
		var ang: float = card_angles[c_idx]
		var off: Vector2 = card_offsets[c_idx]
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var perp := Vector3(-sin(ang), 0.0, cos(ang))
		var curve := 0.16 if (c_idx % 2 == 0) else -0.14
		for sy in range(2):
			var t0 := float(sy) * 0.5
			var t1 := float(sy + 1) * 0.5
			var y0 := t0 * h_total
			var y1 := t1 * h_total
			var bend0 := perp * (curve * t0 * t0)
			var bend1 := perp * (curve * t1 * t1)
			var base_p := Vector3(off.x, 0.0, off.y)
			var p00 := base_p - dir * w_half + Vector3(0, y0, 0) + bend0
			var p10 := base_p + dir * w_half + Vector3(0, y0, 0) + bend0
			var p01 := base_p - dir * w_half + Vector3(0, y1, 0) + bend1
			var p11 := base_p + dir * w_half + Vector3(0, y1, 0) + bend1
			var uv00 := Vector2(0.0, 1.0 - t0); var uv10 := Vector2(1.0, 1.0 - t0)
			var uv01 := Vector2(0.0, 1.0 - t1); var uv11 := Vector2(1.0, 1.0 - t1)
			for tri in [[p00, uv00, p10, uv10, p11, uv11], [p00, uv00, p11, uv11, p01, uv01]]:
				st.set_normal(up_n); st.set_uv(tri[1]); st.add_vertex(tri[0])
				st.set_normal(up_n); st.set_uv(tri[3]); st.add_vertex(tri[2])
				st.set_normal(up_n); st.set_uv(tri[5]); st.add_vertex(tri[4])
	return st.commit()


func _build_menu_tall_grass_mat(windy: bool, wet: bool) -> ShaderMaterial:
	var w := 256; var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 194107
	var c_root := Color(0.18, 0.16, 0.09, 1.0)
	var c_mid := Color(0.46, 0.44, 0.21, 1.0)
	var c_tip := Color(0.76, 0.66, 0.30, 1.0)
	for _b in range(22):
		var x0 := rng.randf_range(14.0, float(w - 14))
		var blade_h := rng.randf_range(145.0, 244.0)
		var base_hw := rng.randf_range(2.2, 4.2)
		var bend := rng.randf_range(-44.0, 44.0)
		var tint := rng.randf_range(0.86, 1.14)
		for iy in range(int(blade_h)):
			var t := float(iy) / blade_h
			var py := h - 1 - iy
			var cx := x0 + bend * t * t
			var hw := maxf(0.7, base_hw * (1.0 - pow(t, 1.25)))
			var col := c_root.lerp(c_mid, clampf(t * 1.5, 0.0, 1.0))
			if t > 0.45:
				col = col.lerp(c_tip, (t - 0.45) / 0.55)
			col.r = clampf(col.r * tint, 0.0, 1.0); col.g = clampf(col.g * tint, 0.0, 1.0); col.b = clampf(col.b * tint, 0.0, 1.0)
			for px in range(maxi(0, int(floor(cx - hw))), mini(w - 1, int(ceil(cx + hw))) + 1):
				var edge := 1.0 - clampf((absf(float(px) - cx) - (hw - 0.8)) / 1.1, 0.0, 1.0)
				if edge > 0.05 and edge >= img.get_pixel(px, py).a:
					img.set_pixel(px, py, Color(col.r, col.g, col.b, edge))
	var tex := ImageTexture.create_from_image(img)
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
uniform sampler2D grass_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float wind_strength = 0.14;
uniform float rough_val = 0.88;
varying vec3 v_col;
void vertex() {
	v_col = COLOR.rgb;
	float ht = clamp(1.0 - UV.y, 0.0, 1.0);
	vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float disp = (sin(TIME * 1.15 + wp.x * 0.25 + wp.z * 0.20) + cos(TIME * 0.72 + wp.x * 0.13 - wp.z * 0.18) * 0.45) * wind_strength * ht * ht;
	VERTEX.x += disp;
	VERTEX.z += disp * 0.6;
	NORMAL = vec3(0.0, 1.0, 0.0);
}
void fragment() {
	vec4 t = texture(grass_tex, UV);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.40;
	float ao = mix(0.64, 1.12, clamp(1.0 - UV.y, 0.0, 1.0));
	ALBEDO = t.rgb * v_col * ao;
	ROUGHNESS = rough_val;
	SPECULAR = 0.10;
	BACKLIGHT = ALBEDO * 0.22;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("grass_tex", tex)
	m.set_shader_parameter("wind_strength", 0.20 if windy else 0.12)
	m.set_shader_parameter("rough_val", 0.72 if wet else 0.88)
	return m


func _multimesh_chunked(root: Node3D, mesh: Mesh, mat: Material, xforms: Array, colors: Array, shadows: bool, vis_end: float, chunk_sz: float) -> void:
	if xforms.is_empty():
		return
	var chunks: Dictionary = {}
	for i in range(xforms.size()):
		var xf: Transform3D = xforms[i]
		var cx := int(floorf(xf.origin.x / chunk_sz))
		var cz := int(floorf(xf.origin.z / chunk_sz))
		var key := "%d_%d" % [cx, cz]
		if not chunks.has(key):
			chunks[key] = {"xfs": [], "cols": []}
		(chunks[key]["xfs"] as Array).append(xf)
		if i < colors.size():
			(chunks[key]["cols"] as Array).append(colors[i])
	for key in chunks.keys():
		var rec: Dictionary = chunks[key]
		_multimesh(root, mesh, mat, rec["xfs"], rec["cols"], shadows, vis_end)


## The strip nobody mows: tall weeds and flowers beside the roads, along the fences and round the crops.
func _verges(root: Node3D, terrain) -> void:
	if terrain.blueprint != null or terrain.FOREST:
		return
	var lines: Array = []  # from, to, distance to each side
	if terrain.road_net != null:
		for sg in terrain.road_net.segments:
			lines.append([sg["a"], sg["b"], float(sg["w"]) * 0.5 + 0.9])
	for f in terrain.layout.get("hedges", []):
		lines.append([f[0], f[1], 0.8])
	if not terrain.layout.has("parcels") and not terrain.layout.get("flat_sandbox", false):
		for r: Rect2 in terrain.FIELDS:
			var q := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
			for i in range(4):
				lines.append([q[i], q[(i + 1) % 4], 0.6])
	var noise := FastNoiseLite.new()
	noise.seed = 77
	noise.frequency = 0.06
	var quality := clampi(int(Settings.video.get("quality", 1)), 0, 2)
	var step: float = [2.2, 1.5, 1.15][quality]
	var hyd = terrain.layout.get("hydrology", null)
	var xf := [[], []]
	var cols := [[], []]
	for l in lines:
		var a: Vector2 = l[0]
		var b: Vector2 = l[1]
		var side := (b - a).normalized().orthogonal()
		var n := int(a.distance_to(b) / step)
		for i in range(n):
			for sd: float in [-1.0, 1.0]:
				var p: Vector2 = a.lerp(b, (i + _rng.randf()) / n) + side * sd * (float(l[2]) + absf(_rng.randfn(0.0, 0.7)))
				var v := noise.get_noise_2d(p.x, p.y)
				if v < -0.12 or absf(p.x) > H - 2.0 or absf(p.y) > H - 2.0:
					continue  # in drifts, not a hedge of flowers
				if (terrain.road_net != null and terrain.road_net.road_weight(p.x, p.y) > 0.12) or (_excl != null and _excl.is_blocked(p.x, p.y)):
					continue
				if terrain.on_deck(p.x, p.y) or (hyd != null and hyd.is_water(p, 0.5)):
					continue
				if terrain.plan_map != null and terrain.plan_map.worn_at(p.x, p.y) > 0.3:
					continue
				var k := 0 if noise.get_noise_2d(p.x * 0.7 + 90.0, p.y * 0.7) > 0.0 else 1
				var s := _rng.randf_range(0.65, 1.1) * (0.85 + maxf(v, 0.0) * 0.8)
				xf[k].append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(p.x, terrain.height_at(p.x, p.y) - 0.04, p.y)))
				cols[k].append(Color(1, 1, 1) * _rng.randf_range(0.82, 1.12))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(3):
		var d := Vector3(cos(k * PI / 3.0), 0, sin(k * PI / 3.0)) * 0.52
		var out := Vector3(-d.z, 0, d.x).normalized() * (0.22 if k != 1 else -0.2)
		for v in [[-1, 0], [1, 0], [1, 1], [-1, 0], [1, 1], [-1, 1], [1, 1], [1, 0], [-1, 0], [-1, 1], [1, 1], [-1, 0]]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(v[0] * 0.5 + 0.5, 1.0 - v[1]))
			st.add_vertex(d * v[0] + out * v[1] + Vector3(0, 0.86 * v[1], 0))
	var mesh := st.commit()
	for k in range(2):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/textures/foliage/card_weeds_%s.png" % ["white", "mixed"][k])
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.35
		m.roughness = 0.95
		m.metallic_specular = 0.1
		_multimesh_chunked(root, mesh, m, xf[k], cols[k], false, 130.0, 64.0)


## What grows in the beds behind the houses: rows of potatoes, cabbages, a strip of sunflowers.
func _gardens(root: Node3D, terrain) -> void:
	var quality := clampi(int(Settings.video.get("quality", 1)), 0, 2)
	var kinds := {"potato": [0.62, 0.7, 0.52, 0.5], "cabbage": [0.62, 0.7, 0.46, 0.3], "sunflower": [0.8, 0.8, 0.62, 1.32]}  # step, row, half width, height
	var xf := {"potato": [], "cabbage": [], "sunflower": []}
	var cols := {"potato": [], "cabbage": [], "sunflower": []}
	for q in terrain.layout.get("plots", []):
		if not q.has("beds"):
			continue
		var path: float = float(q["gate"]) * 0.25
		for b in q["beds"]:
			var kind: String = {"tall": "sunflower", "bare": ""}.get(b["crop"], b["crop"])
			if kind == "":
				continue
			var k: Array = kinds[kind]
			var step: float = k[0] * [1.7, 1.15, 1.0][quality]
			var y: float = b["y0"] + 0.45
			while y < float(b["y1"]) - 0.3:
				var x: float = b["x0"] + 0.4
				while x < float(b["x1"]) - 0.3:
					var at := x + _rng.randf_range(-0.09, 0.09)
					x += step
					if absf(at - path) < 0.85 or _rng.randf() < 0.05:
						continue
					var p := SettlementGen.on(q, at, y + _rng.randf_range(-0.06, 0.06))
					var s := _rng.randf_range(0.75, 1.15)
					xf[kind].append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(p.x, terrain.height_at(p.x, p.y) - 0.03, p.y)))
					cols[kind].append(Color(1, 1, 1) * _rng.randf_range(0.78, 1.1))
				y += k[1]
	for kind in kinds:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for j in range(2 if kind == "sunflower" else 3):
			var a := j * PI / (2.0 if kind == "sunflower" else 3.0)
			var d := Vector3(cos(a), 0, sin(a)) * float(kinds[kind][2])
			var lean := Vector3(-d.z, 0, d.x) * (0.0 if kind == "sunflower" else (0.5 if j % 2 == 0 else -0.5))
			# Both faces, both lit from above.
			for v in [[-1, 0], [1, 0], [1, 1], [-1, 0], [1, 1], [-1, 1], [1, 1], [1, 0], [-1, 0], [-1, 1], [1, 1], [-1, 0]]:
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(v[0] * 0.5 + 0.5, 1.0 - v[1]))
				st.add_vertex(d * v[0] + lean * v[1] + Vector3(0, float(kinds[kind][3]) * v[1], 0))
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/textures/foliage/card_%s.png" % kind)
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.35
		m.roughness = 0.95
		m.metallic_specular = 0.1
		_multimesh_chunked(root, st.commit(), m, xf[kind], cols[kind], false, 150.0, 48.0)


func _winter_steppe_tufts(root: Node3D, terrain, windy: bool) -> void:
	# Natural organic dry ochre-straw winter steppe reeds poking through snowdrifts (ZERO dark barcode spikes!)
	var xforms: Array = []
	var colors: Array = []
	var noise := FastNoiseLite.new()
	noise.seed = int(terrain.layout.get("seed", 1941)) + 911
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = 0.052
	var straw_warm := Color(0.56, 0.48, 0.36)
	var straw_frost := Color(0.76, 0.80, 0.85)
	var step_m := 5.6 if H > 350.0 else 4.2
	var x0 := -H + 8.0
	while x0 < H - 8.0 and xforms.size() < 24000:
		var z0 := -H + 8.0
		while z0 < H - 8.0 and xforms.size() < 24000:
			var x := x0 + _rng.randf_range(-step_m * 0.44, step_m * 0.44)
			var z := z0 + _rng.randf_range(-step_m * 0.44, step_m * 0.44)
			z0 += step_m
			if not _open_ground(terrain, x, z):
				continue
			if terrain.road_coverage(x, z) > 0.22:
				continue
			var nv := noise.get_noise_2d(x, z) * 0.5 + 0.5
			if nv < 0.54:
				continue
			var cluster_n := _rng.randi_range(3, 5)
			for _c in range(cluster_n):
				var ox := x + _rng.randf_range(-0.95, 0.95)
				var oz := z + _rng.randf_range(-0.95, 0.95)
				var oy: float = terrain.height_at(ox, oz)
				var s := _rng.randf_range(0.75, 1.35)
				var tilt := Basis(Vector3.RIGHT, _rng.randf_range(-0.18, 0.18)) * Basis(Vector3.FORWARD, _rng.randf_range(-0.18, 0.18))
				var b := Basis(Vector3.UP, _rng.randf() * TAU) * tilt
				b = b.scaled(Vector3(s, s * _rng.randf_range(0.65, 1.05), s))
				xforms.append(Transform3D(b, Vector3(ox, oy - 0.04, oz)))
				colors.append(straw_warm.lerp(straw_frost, _rng.randf_range(0.15, 0.58)))
		x0 += step_m
	if xforms.is_empty():
		return
	# Fine wispy alpha-cutout frosted winter sedge stalks (36 curved hair-fine blades with dry root -> pale golden straw -> frosted tips, ZERO solid origami triangles!)
	var w := 256; var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var srng := RandomNumberGenerator.new()
	srng.seed = 194199
	var c_base := Color(0.38, 0.34, 0.27, 1.0)
	var c_mid := Color(0.62, 0.56, 0.46, 1.0)
	var c_tip := Color(0.82, 0.85, 0.90, 1.0)
	for _bi in range(34):
		var bx0 := srng.randf_range(58.0, float(w - 58))
		var bh := srng.randf_range(110.0, 228.0)
		var bhw := srng.randf_range(1.4, 2.6)
		var splay := (bx0 - float(w) * 0.5) * srng.randf_range(0.65, 1.35) + srng.randf_range(-28.0, 28.0)
		var tint := srng.randf_range(0.88, 1.12)
		for iy in range(int(bh)):
			var t := float(iy) / bh
			var py := h - 1 - iy
			var cx := bx0 + splay * t * t
			var hw := maxf(0.6, bhw * (1.0 - pow(t, 1.15)))
			var col := c_base.lerp(c_mid, clampf(t * 1.45, 0.0, 1.0))
			if t > 0.55:
				col = col.lerp(c_tip, (t - 0.55) / 0.45)
			col = Color(clampf(col.r * tint, 0.0, 1.0), clampf(col.g * tint, 0.0, 1.0), clampf(col.b * tint, 0.0, 1.0), 1.0)
			for px in range(maxi(0, int(floor(cx - hw))), mini(w - 1, int(ceil(cx + hw))) + 1):
				var edge := 1.0 - clampf((absf(float(px) - cx) - (hw - 0.6)) / 0.9, 0.0, 1.0)
				if edge > 0.08 and edge >= img.get_pixel(px, py).a:
					img.set_pixel(px, py, Color(col.r, col.g, col.b, edge))
	var sedge_tex := ImageTexture.create_from_image(img)
	var mesh := _build_menu_tall_grass_mesh()
	# Scale down the tall menu grass card height to compact natural 0.36m winter steppe sedge clumps
	for i in range(xforms.size()):
		var xf_i: Transform3D = xforms[i]
		xforms[i] = Transform3D(xf_i.basis.scaled(Vector3(0.75, 0.55, 0.75)), xf_i.origin)
	var wsh := Shader.new()
	wsh.code = """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
uniform sampler2D sedge_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float wind_strength = 0.07;
varying vec3 v_col;
void vertex() {
	v_col = COLOR.rgb;
	float ht = clamp(1.0 - UV.y, 0.0, 1.0);
	vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float disp = sin(TIME * 1.4 + wp.x * 0.28 + wp.z * 0.22) * wind_strength * ht * ht;
	VERTEX.x += disp;
	VERTEX.z += disp * 0.5;
	NORMAL = vec3(0.0, 1.0, 0.0);
}
void fragment() {
	vec4 t = texture(sedge_tex, UV);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.38;
	ALBEDO = clamp(t.rgb * mix(vec3(1.0), v_col * 1.15, 0.22), vec3(0.24), vec3(0.82));
	ROUGHNESS = 0.88;
	SPECULAR = 0.14;
	BACKLIGHT = vec3(0.26, 0.25, 0.22);
}
"""
	var wmat := ShaderMaterial.new()
	wmat.shader = wsh
	wmat.set_shader_parameter("sedge_tex", sedge_tex)
	wmat.set_shader_parameter("wind_strength", 0.10 if windy else 0.05)
	_multimesh_chunked(root, mesh, wmat, xforms, colors, false, 120.0, 64.0)


func _make_winter_rock_mat(base_mat: Material) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_back, depth_draw_opaque;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_nor : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool has_tex = false;
uniform bool has_nor = false;
uniform vec3 base_col = vec3(0.24, 0.25, 0.28);
varying vec3 v_wnorm;
varying vec3 v_wpos;
float rh(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float rn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(rh(i), rh(i + vec2(1.0, 0.0)), f.x), mix(rh(i + vec2(0.0, 1.0)), rh(i + vec2(1.0, 1.0)), f.x), f.y);
}
float rfbm(vec2 p) {
	return 0.52 * rn(p) + 0.30 * rn(p * 2.17 + vec2(4.1, 7.3)) + 0.18 * rn(p * 4.63 + vec2(11.7, 2.9));
}
void vertex() {
	v_wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 rc = has_tex ? texture(rock_tex, UV).rgb : base_col;
	float rl = dot(rc, vec3(0.30, 0.55, 0.15));
	// Craggy multi-octave 3D crevice breakup so 70% of dark matte basalt rock stays exposed, with snow ONLY on flat top ledges & rocky crevices!
	float crag_a = rfbm(v_wpos.xz * 4.2 + vec2(v_wpos.y * 3.4, -v_wpos.y * 2.7));
	float crag_b = rfbm(v_wpos.xy * 7.5 + vec2(v_wpos.z * 4.8, 1.7));
	float crag = crag_a * 0.55 + crag_b * 0.45;
	// Chiseled matte neutral-slate granite (multi-frequency angular crag facets — ZERO smooth glossy purple capsules!)
	float crag_hi = rfbm(v_wpos.xz * 12.5 + vec2(v_wpos.y * 9.2, -v_wpos.x * 6.4));
	float crag_all = crag * 0.58 + crag_hi * 0.42;
	vec3 cold_rock = (vec3(0.16, 0.168, 0.174) + mix(vec3(rl), rc, 0.22) * vec3(0.42, 0.43, 0.44)) * (0.64 + 0.68 * crag_all);
	// Organic crevice-only snow dusting on upward rock ledges (~30% coverage, chiseled granite exposed!)
	float ledge_n = v_wnorm.y + (crag_all - 0.54) * 0.54 + (rl - 0.50) * 0.20;
	float snow_k = smoothstep(0.68, 0.86, ledge_n);
	vec3 snow_c = mix(vec3(0.44, 0.50, 0.58), vec3(0.74, 0.78, 0.83), clamp(v_wnorm.y * 0.65 + crag_a * 0.35, 0.0, 1.0));
	ALBEDO = mix(cold_rock, snow_c, snow_k);
	if (has_nor) {
		NORMAL_MAP = texture(rock_nor, UV).rgb;
		NORMAL_MAP_DEPTH = mix(1.85, 0.42, snow_k);
	}
	ROUGHNESS = mix(0.94, 0.82, snow_k);
	SPECULAR = mix(0.08, 0.18, snow_k);
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	if base_mat is BaseMaterial3D:
		var bm := base_mat as BaseMaterial3D
		if bm.albedo_texture != null:
			sm.set_shader_parameter("rock_tex", bm.albedo_texture)
			sm.set_shader_parameter("has_tex", true)
		if bm.normal_texture != null:
			sm.set_shader_parameter("rock_nor", bm.normal_texture)
			sm.set_shader_parameter("has_nor", true)
	return sm


## Tight, smooth 28-segment alpha-feathered micro snow-drift skirt hugging each boulder base (ZERO giant polygonal white cone!)
func _spawn_winter_rock_collars(parent: Node3D, rock_xfs: Array) -> void:
	if rock_xfs.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 28
	var rings := [[0.18, 0.16, 0.0], [0.48, 0.11, 0.35], [0.76, 0.04, 0.72], [1.02, 0.01, 1.0]]
	for ri in range(rings.size() - 1):
		var r0: float = rings[ri][0]; var y0: float = rings[ri][1]; var t0: float = rings[ri][2]
		var r1: float = rings[ri + 1][0]; var y1: float = rings[ri + 1][1]; var t1: float = rings[ri + 1][2]
		for si in range(segs):
			var a0 := float(si) * TAU / float(segs)
			var a1 := float(si + 1) * TAU / float(segs)
			var n0 := 1.0 + 0.11 * sin(a0 * 3.0 + 0.4) + 0.06 * cos(a0 * 5.0)
			var n1 := 1.0 + 0.11 * sin(a1 * 3.0 + 0.4) + 0.06 * cos(a1 * 5.0)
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
	st.generate_normals()
	var collar_mesh := st.commit()
	var csh := Shader.new()
	csh.code = """
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_opaque;
void fragment() {
	float fade = smoothstep(1.0, 0.28, COLOR.r);
	float grit = smoothstep(0.0, 0.32, COLOR.r);
	vec3 sn = mix(vec3(0.24, 0.27, 0.31), vec3(0.62, 0.66, 0.72), grit);
	ALBEDO = mix(sn, vec3(0.46, 0.51, 0.58), COLOR.r * 0.55);
	ALPHA = fade * 0.90;
	ROUGHNESS = 0.80;
	SPECULAR = 0.24;
}
"""
	var cmat := ShaderMaterial.new()
	cmat.shader = csh
	collar_mesh.surface_set_material(0, cmat)
	FoliageLib.spawn_multimesh(parent, collar_mesh, rock_xfs, false, 145.0)


func _stones(root: Node3D, terrain, is_winter := false) -> void:
	var rock_mesh := FoliageLib.get_mesh("rock_moss_set_01")
	var stump_mesh := FoliageLib.get_mesh("tree_stump_01")
	if rock_mesh != null:
		var use_rock_mesh: Mesh = rock_mesh
		if is_winter:
			use_rock_mesh = rock_mesh.duplicate()
			for si in range(use_rock_mesh.get_surface_count()):
				use_rock_mesh.surface_set_material(si, _make_winter_rock_mat(use_rock_mesh.surface_get_material(si)))
		var rock_xf: Array = []
		var stump_xf: Array = []
		for _i in range(int((360 if is_winter else 420) * minf(K, 2.5))):
			var x := _rng.randf_range(-H + 4.0, H - 4.0)
			var z := _rng.randf_range(-H + 4.0, H - 4.0)
			if not _open_ground(terrain, x, z):
				continue
			var y: float = terrain.height_at(x, z)
			var s := _rng.randf_range(0.65, 1.45)
			var xf := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(x, y - (0.10 if is_winter else 0.04), z))
			if not is_winter and stump_mesh != null and terrain.zone_map != null and (terrain.zone_map.zone_at(x, z) == ZoneMap.Zone.FOREST or terrain.zone_map.zone_at(x, z) == ZoneMap.Zone.GROVE) and _rng.randf() < 0.45:
				stump_xf.append(xf)
			else:
				rock_xf.append(xf)
		FoliageLib.spawn_multimesh(root, use_rock_mesh, rock_xf, true, 145.0)
		if is_winter:
			_spawn_winter_rock_collars(root, rock_xf)
		FoliageLib.spawn_multimesh(root, stump_mesh, stump_xf, true, 160.0)
		return
	var sm := SphereMesh.new()
	sm.radius = 0.3
	sm.height = 0.36
	sm.radial_segments = 5
	sm.rings = 2
	var xforms: Array = []
	var colors: Array = []
	for i in range(int(500 * minf(K, 2.4))):
		var x := _rng.randf_range(-H + 2.0, H - 2.0)
		var z := _rng.randf_range(-H + 2.0, H - 2.0)
		if not _open_ground(terrain, x, z):
			continue
		var y: float = terrain.height_at(x, z)
		var s := _rng.randf_range(0.4, 1.1)
		var b := Basis.from_euler(Vector3(_rng.randf(), _rng.randf() * TAU, _rng.randf())).scaled(Vector3(s * 1.3, s * 0.6, s))
		xforms.append(Transform3D(b, Vector3(x, y, z)))
		var g := _rng.randf_range(0.28, 0.42)
		colors.append(Color(g, g * 0.97, g * 0.92))
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.95
	_multimesh(root, sm, m, xforms, colors, true, 130.0)


func _shrubs(root: Node3D, terrain, windy: bool, wet: bool) -> void:
	var sh1 := FoliageLib.get_mesh("shrub_01")
	var sh3 := FoliageLib.get_mesh("shrub_03")
	if sh1 != null or sh3 != null:
		var xf1: Array = []
		var xf3: Array = []
		for _i in range(int(520 * minf(K, 2.2))):
			var x := _rng.randf_range(-H + 5.0, H - 5.0)
			var z := _rng.randf_range(-H + 5.0, H - 5.0)
			if not _open_ground(terrain, x, z):
				continue
			if terrain.zone_map != null:
				var zn: int = terrain.zone_map.zone_at(x, z)
				if zn != ZoneMap.Zone.FOREST and zn != ZoneMap.Zone.GROVE:
					continue
			var y: float = terrain.height_at(x, z)
			var s := _rng.randf_range(0.55, 1.10) * WorldMetrics.TREE_SCALE
			var xf := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.85, 1.15), s)), Vector3(x, y - 0.04, z))
			if sh3 != null and (sh1 == null or _rng.randf() < 0.5):
				xf3.append(xf)
			else:
				xf1.append(xf)
		FoliageLib.spawn_multimesh(root, sh1, xf1, false, 165.0)
		FoliageLib.spawn_multimesh(root, sh3, xf3, false, 165.0)
	return
	var sm := SphereMesh.new()
	sm.radius = 0.45
	sm.height = 0.7
	sm.radial_segments = 6
	sm.rings = 3
	var xforms: Array = []
	var colors: Array = []
	# Context-aware shrubs: denser near forest edges, groves, periphery & roadsides; clear of roads/spawns/objectives
	for i in range(int(820 * minf(K, 2.8))):
		var x := _rng.randf_range(-H + 5.0, H - 5.0)
		var z := _rng.randf_range(-H + 5.0, H - 5.0)
		if not _open_ground(terrain, x, z):
			continue
		if terrain.zone_map != null:
			var zn: int = terrain.zone_map.zone_at(x, z)
			if zn == ZoneMap.Zone.SPAWN or zn == ZoneMap.Zone.CORRIDOR:
				continue
			# Higher keep chance near roadsides, groves, periphery & forest borders
			var near_road: bool = terrain.road_net != null and terrain.road_net.distance_to_road(Vector2(x, z), RoadNetwork.Level.STREET) < 6.0
			if zn == ZoneMap.Zone.OPEN and not near_road and _rng.randf() < 0.48:
				continue
		var y: float = terrain.height_at(x, z)
		var s := _rng.randf_range(0.55, 1.35)
		xforms.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s * 1.15, s * 0.85, s)), Vector3(x, y + 0.15, z)))
		colors.append(Color(0.13, 0.21, 0.08).lerp(Color(0.24, 0.25, 0.11), _rng.randf()))
	_multimesh(root, sm, sway_material(0.12 if windy else 0.05, 0.35, wet), xforms, colors, true, 165.0)


## Forest-only understory ferns (zero broad-leaf plants or diagonal rows across open fields!).
func _pbr_flora(root: Node3D, terrain) -> void:
	var fern := FoliageLib.get_mesh("fern_02")
	if fern == null:
		return
	var fern_xf: Array = []
	for _i in range(int(480 * minf(K, 2.0))):
		var x := _rng.randf_range(-H + 4.0, H - 4.0)
		var z := _rng.randf_range(-H + 4.0, H - 4.0)
		if not _open_ground(terrain, x, z):
			continue
		var zn: int = terrain.zone_map.zone_at(x, z) if terrain.zone_map != null else ZoneMap.Zone.OPEN
		if zn != ZoneMap.Zone.FOREST and zn != ZoneMap.Zone.GROVE and terrain.zone_at(x, z) != "wood":
			continue
		var y: float = terrain.height_at(x, z)
		var s := _rng.randf_range(0.60, 1.05) * WorldMetrics.TREE_SCALE
		fern_xf.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(x, y - 0.03, z)))
	FoliageLib.spawn_multimesh(root, fern, fern_xf, false, 110.0)


## Reeds in the shallows.
func _waterside(root: Node3D, terrain, windy: bool, _wet: bool) -> void:
	var hyd = terrain.layout.get("hydrology", null)
	if hyd == null or not ResourceLoader.exists("res://assets/textures/foliage/card_reeds.png"):
		return
	var spots: Array = []
	var sp: Array = Array(hyd.river_spline)
	for i in range(sp.size() - 1):
		var u: Vector2 = (sp[i + 1] - sp[i]).normalized()
		var t := 0.0
		while t < sp[i].distance_to(sp[i + 1]):
			t += 0.8
			for side in [-1.0, 1.0]:
				var p: Vector2 = sp[i] + u * t + u.orthogonal() * side * (float(hyd.river_half_width) + _rng.randf_range(-1.6, 1.6))
				if sin(p.x * 0.09) + sin(p.y * 0.13 + side) > -0.2:
					spots.append(p)
	for pond in hyd.ponds:
		for i in range(int(float(pond["radius"]) * 6.0)):
			spots.append(pond["pos"] + Vector2.from_angle(_rng.randf() * TAU) * (float(pond["radius"]) + _rng.randf_range(-1.6, 1.0)))
	var xforms: Array = []
	var colors: Array = []
	for p in spots:
		if terrain.road_net != null and terrain.road_net.distance_to_road(p) < 2.0:
			continue
		if terrain.on_deck(p.x, p.y):
			continue
		var s := _rng.randf_range(0.75, 1.25)
		xforms.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(p.x, terrain.height_at(p.x, p.y) - 0.1, p.y)))
		colors.append(Color(0.62, 0.74, 0.60).lerp(Color(0.80, 0.78, 0.68), _rng.randf()))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(3):
		var d := Vector3(cos(k * PI / 3.0), 0, sin(k * PI / 3.0)) * 0.75
		# Both sides are drawn as triangles of their own: a flipped back face would point down and go black.
		for v in [[-1, 0], [1, 0], [1, 1], [-1, 0], [1, 1], [-1, 1], [1, 1], [1, 0], [-1, 0], [-1, 1], [1, 1], [-1, 0]]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(v[0] * 0.5 + 0.5, 1.0 - v[1]))
			st.add_vertex(d * v[0] + Vector3(0, 1.5 * v[1], 0))
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/textures/foliage/card_reeds.png")
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.4
	m.roughness = 0.95
	_multimesh_chunked(root, st.commit(), m, xforms, colors, false, 190.0, 64.0)


## Nettles and weeds against walls and fences, where nobody mows.
func _nettles(root: Node3D, terrain) -> void:
	var mesh := FoliageLib.get_mesh("shrub_03")
	if mesh == null:
		return
	var xf: Array = []
	for pb in terrain.layout.get("plan", []):
		if not pb.has("c"):
			continue
		var c: Vector2 = pb["c"]
		for i in range(9):
			var p := c + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(4.6, 9.0)
			if (terrain.road_net != null and terrain.road_net.distance_to_road(p) < 1.2) or (_excl != null and _excl.is_blocked(p.x, p.y)):
				continue
			var s := _rng.randf_range(0.4, 0.8)
			var turn := _rng.randf() * TAU
			var q := (p - c).rotated(-float(pb.get("yaw", 0.0))).abs()
			var big: Vector2 = {"modular_church": Vector2(3.2, 6.2), "modular_barn": Vector2(6.1, 3.5)}.get(str(pb.get("t", "")), Vector2.ZERO)
			if q.x < big.x and q.y < big.y:  # not on the floor of the two long ones
				continue
			xf.append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3(s, s, s)), Vector3(p.x, terrain.height_at(p.x, p.y) - 0.03, p.y)))
	FoliageLib.spawn_multimesh(root, mesh, xf, false, 120.0)


## Burning villages and wrecks beyond the map: the war goes on around this field.
func _far_smoke(root: Node3D, fx, is_winter := false) -> void:
	if fx == null:
		return
	var pts := [Vector3(230.0, 0.0, 140.0), Vector3(-260.0, 0.0, -110.0), Vector3(190.0, 0.0, -230.0)]
	pts.append_array([Vector3(-190.0, 0.0, 215.0), Vector3(60.0, 0.0, -262.0)])
	var smoke_col := Color(0.20, 0.195, 0.19)
	var smoke_sz := Vector2(50.0, 100.0)
	if is_winter:
		pts = [
			Vector3(210.0, 0.0, 130.0), Vector3(-235.0, 0.0, -95.0), Vector3(165.0, 0.0, -205.0),
			Vector3(-140.0, 0.0, 215.0), Vector3(60.0, 0.0, -240.0), Vector3(-210.0, 0.0, 155.0),
		]
		smoke_col = Color(0.11, 0.115, 0.125)  # brooding dark-charcoal warfront smoke columns against bleak winter mist
		smoke_sz = Vector2(56.0, 108.0)
	for p in pts:
		var holder := Node3D.new()
		root.add_child(holder)
		holder.position = p * (H / 150.0)
		holder.position.y = fx.battle.terrain.height_at(clampf(holder.position.x, 1.0 - H, H - 1.0), clampf(holder.position.z, 1.0 - H, H - 1.0)) - 4.0
		fx.battle.vfx.carry(holder, smoke_sz * (H / 150.0), smoke_col, 1.0, 0.0, true)
