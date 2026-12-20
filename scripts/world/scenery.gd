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
	_grass(root, terrain, windy, wet, weather_preset)
	_flowers(root, terrain, weather_preset)
	_stones(root, terrain)
	_shrubs(root, terrain, windy, wet)
	_pbr_flora(root, terrain)
	_context_micro_props(root, terrain)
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
	var step_m := (2.6 if H > 350.0 else 1.65) / sqrt(density_mul)
	var max_inst := int(26000 * density_mul)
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
			if nval < 0.44:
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


func _flowers(_root: Node3D, _terrain, _preset: int) -> void:
	# Removed stray yellow/purple/lilac BoxMesh placeholder cubes from open fields.
	return


func _stones(root: Node3D, terrain) -> void:
	var rock_mesh := FoliageLib.get_mesh("rock_moss_set_01")
	var stump_mesh := FoliageLib.get_mesh("tree_stump_01")
	if rock_mesh != null:
		var rock_xf: Array = []
		var stump_xf: Array = []
		for _i in range(int(420 * minf(K, 2.5))):
			var x := _rng.randf_range(-H + 4.0, H - 4.0)
			var z := _rng.randf_range(-H + 4.0, H - 4.0)
			if not _open_ground(terrain, x, z):
				continue
			var y: float = terrain.height_at(x, z)
			var s := _rng.randf_range(0.65, 1.45)
			var xf := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(x, y - 0.04, z))
			if stump_mesh != null and terrain.zone_map != null and (terrain.zone_map.zone_at(x, z) == ZoneMap.Zone.FOREST or terrain.zone_map.zone_at(x, z) == ZoneMap.Zone.GROVE) and _rng.randf() < 0.45:
				stump_xf.append(xf)
			else:
				rock_xf.append(xf)
		FoliageLib.spawn_multimesh(root, rock_mesh, rock_xf, true, 145.0)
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


## Contextual visual micro-props (ammo/supply crates in military zones, rural crates/bales near farmsteads)
## batched into a single MultiMesh for zero extra draw calls.
func _context_micro_props(root: Node3D, terrain) -> void:
	if terrain.zone_map == null:
		return
	var zm: ZoneMap = terrain.zone_map
	var bm := BoxMesh.new()
	bm.size = Vector3(0.65, 0.42, 0.45)
	var xforms: Array = []
	var colors: Array = []
	for sh in zm.shapes:
		var zn: int = int(sh["zone"])
		if zn != ZoneMap.Zone.MILITARY and zn != ZoneMap.Zone.FARMSTEAD and zn != ZoneMap.Zone.VILLAGE_CORE:
			continue
		if String(sh["kind"]) != "rect":
			continue
		var r: Rect2 = sh["rect"]
		var count := 4 if zn == ZoneMap.Zone.MILITARY else 2
		for _k in range(count):
			var px := _rng.randf_range(r.position.x + 2.0, r.end.x - 2.0)
			var pz := _rng.randf_range(r.position.y + 2.0, r.end.y - 2.0)
			if zm.is_protected_corridor(px, pz):
				continue
			var y: float = terrain.height_at(px, pz)
			var yaw := _rng.randf() * TAU
			var sc := _rng.randf_range(0.8, 1.35)
			xforms.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc)), Vector3(px, y + 0.2 * sc, pz)))
			if zn == ZoneMap.Zone.MILITARY:
				colors.append(Color(0.24, 0.27, 0.18).lerp(Color(0.32, 0.29, 0.20), _rng.randf()))
			else:
				colors.append(Color(0.42, 0.32, 0.20).lerp(Color(0.55, 0.46, 0.26), _rng.randf()))
	if xforms.is_empty():
		return
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.92
	_multimesh(root, bm, mat, xforms, colors, true, 95.0)


## Burning villages and wrecks beyond the map: the war goes on around this field.
func _far_smoke(root: Node3D, fx) -> void:
	if fx == null:
		return
	for p in [Vector3(230.0, 0.0, 140.0), Vector3(-260.0, 0.0, -110.0), Vector3(190.0, 0.0, -230.0)]:
		var holder := Node3D.new()
		root.add_child(holder)
		holder.position = p * (H / 150.0)
		var col: CPUParticles3D = fx._smoke(Color(0.16, 0.15, 0.14, 0.6), 2.2)
		col.scale_amount_min = 6.0
		col.scale_amount_max = 10.0
		col.lifetime = 24.0
		col.initial_velocity_min = 3.0
		col.initial_velocity_max = 5.0
		col.gravity = Vector3(1.2, 0.4, 0.3)
		col.emission_sphere_radius = 4.0
		col.preprocess = 24.0
		holder.add_child(col)
