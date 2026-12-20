class_name VegetationAssetLoader
extends RefCounted
## Unified loader for realistic vegetation (wheat, sunflowers, grass tufts, trees):
## 1. Automatically discovers external .glb / .gltf models in:
##      res://assets/models/crops/wheat_*.glb
##      res://assets/models/crops/sunflower_*.glb
##      res://assets/models/foliage/grass_*.glb
##      res://assets/models/trees/*.glb
## 2. When an external .glb is not yet present, builds a high-sharpness Alpha Cutout
##    procedural fallback (crossed/curved grass/crop cards with transparent PNG textures,
##    alpha_scissor = 0.45, DoubleSide, upward/spherical normals, wind sway).
## 3. Provides a fast spatial ExclusionMask (building footprints + OBBs + 0.65 m margin,
##    roads, trenches, steep rock) so ZERO vegetation spawns inside houses or on roads.

const CROPS_DIR := "res://assets/models/crops/"
const FOLIAGE_DIR := "res://assets/models/foliage/"
const TREES_DIR := "res://assets/models/trees/"

const ALPHA_CARD_SHADER := """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float alpha_scissor : hint_range(0.1, 0.9) = 0.45;
uniform float sway_amp = 0.14;
uniform float sway_speed = 1.65;
uniform float roughness_val = 0.90;

varying vec3 v_tint;

void vertex() {
	v_tint = COLOR.rgb;
	if (length(v_tint) < 0.05) {
		v_tint = vec3(1.0);
	}
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = clamp(VERTEX.y, 0.0, 2.2);
	float gust = 0.65 + 0.35 * sin(TIME * 0.45 + wp.x * 0.035 - wp.z * 0.025);
	float wave = sin(TIME * sway_speed + wp.x * 0.42 + wp.z * 0.31);
	VERTEX.x += wave * sway_amp * h * gust;
	VERTEX.z += cos(TIME * sway_speed * 0.82 + wp.z * 0.38) * sway_amp * 0.65 * h * gust;
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.72));
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	ALBEDO = clamp(tex.rgb * v_tint, vec3(0.045), vec3(0.84));
	ROUGHNESS = roughness_val;
	SPECULAR = 0.12;
	BACKLIGHT = ALBEDO * 0.22;
}
"""

static var _shader: Shader
static var _cache_meshes: Dictionary = {}
static var _cache_mats: Dictionary = {}


static func _get_shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = ALPHA_CARD_SHADER
	return _shader


## Scan a folder for external .glb/.gltf files matching an optional prefix.
static func discover_external_meshes(dir_path: String, prefix := "") -> Array:
	var out: Array = []
	var d := DirAccess.open(dir_path)
	if d == null:
		return out
	d.list_dir_begin()
	var fn := d.get_next()
	while fn != "":
		if not d.current_is_dir():
			var low := fn.to_lower()
			if (low.ends_with(".glb") or low.ends_with(".gltf")) and (prefix == "" or low.begins_with(prefix)):
				var full := dir_path + fn
				if ResourceLoader.exists(full):
					var m := _extract_mesh_from_glb(full)
					if m != null:
						out.append(m)
		fn = d.get_next()
	d.list_dir_end()
	return out


static func _extract_mesh_from_glb(path: String) -> Mesh:
	var ps := load(path) as PackedScene
	if ps == null:
		return null
	var inst := ps.instantiate()
	var found: Mesh = null
	var stack: Array = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			found = (n as MeshInstance3D).mesh
			break
		for c in n.get_children():
			stack.append(c)
	inst.free()
	return found


# ------------------------------------------------------------------ Wheat
static func get_wheat_asset(windy := false, wet := false) -> Dictionary:
	var ext := discover_external_meshes(CROPS_DIR, "wheat_")
	if not ext.is_empty():
		return {"mesh": ext[0], "material": null, "external": true}
	if not _cache_meshes.has("wheat"):
		_cache_meshes["wheat"] = _build_crossed_cards_mesh(4, 0.72, 0.92, 0.10)
		_cache_mats["wheat"] = _make_alpha_mat(_gen_wheat_texture(), 0.24 if windy else 0.14, 1.75, 0.88 if not wet else 0.65)
	return {"mesh": _cache_meshes["wheat"], "material": _cache_mats["wheat"], "external": false}


# ------------------------------------------------------------------ Sunflower
static func get_sunflower_asset(windy := false, wet := false) -> Dictionary:
	var ext := discover_external_meshes(CROPS_DIR, "sunflower_")
	if not ext.is_empty():
		return {"mesh": ext[0], "material": null, "external": true}
	if not _cache_meshes.has("sunflower"):
		_cache_meshes["sunflower"] = _build_sunflower_card_mesh()
		_cache_mats["sunflower"] = _make_alpha_mat(_gen_sunflower_texture(), 0.10 if windy else 0.055, 1.35, 0.88 if not wet else 0.65)
	return {"mesh": _cache_meshes["sunflower"], "material": _cache_mats["sunflower"], "external": false}


# ------------------------------------------------------------------ Grass Tufts
static func get_grass_asset(windy := false, wet := false) -> Dictionary:
	var ext := discover_external_meshes(FOLIAGE_DIR, "grass_")
	if not ext.is_empty():
		return {"mesh": ext[0], "material": null, "external": true}
	if not _cache_meshes.has("grass"):
		_cache_meshes["grass"] = _build_crossed_cards_mesh(3, 0.56, 0.44, 0.06)
		_cache_mats["grass"] = _make_alpha_mat(_gen_grass_texture(), 0.28 if windy else 0.14, 1.85, 0.92 if not wet else 0.65)
	return {"mesh": _cache_meshes["grass"], "material": _cache_mats["grass"], "external": false}


# ------------------------------------------------------------------ External Trees
static func get_external_tree_meshes() -> Array:
	return discover_external_meshes(TREES_DIR, "")


static func _make_alpha_mat(tex: Texture2D, sway_amp: float, sway_spd: float, rough: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _get_shader()
	m.set_shader_parameter("albedo_tex", tex)
	m.set_shader_parameter("alpha_scissor", 0.45)
	m.set_shader_parameter("sway_amp", sway_amp)
	m.set_shader_parameter("sway_speed", sway_spd)
	m.set_shader_parameter("roughness_val", rough)
	return m


## Crossed, slightly curved alpha-cutout cards (zero flat solid boxes or triangles).
static func _build_crossed_cards_mesh(card_count: int, width: float, height: float, bend: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := width * 0.5
	for k in range(card_count):
		var ang := float(k) * PI / float(card_count)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var perp := Vector3(-sin(ang), 0.0, cos(ang))
		var off := perp * ((float(k % 2) - 0.5) * 0.08)
		var p00 := -dir * hw + off
		var p10 := dir * hw + off
		var p01 := -dir * hw * 0.96 + off + Vector3(0.0, height * 0.5, 0.0) + perp * (bend * 0.4)
		var p11 := dir * hw * 0.96 + off + Vector3(0.0, height * 0.5, 0.0) + perp * (bend * 0.4)
		var p02 := -dir * hw * 0.92 + off + Vector3(0.0, height, 0.0) + perp * bend
		var p12 := dir * hw * 0.92 + off + Vector3(0.0, height, 0.0) + perp * bend
		for strip in [
			[p00, Vector2(0, 1), p10, Vector2(1, 1), p11, Vector2(1, 0.5), p01, Vector2(0, 0.5)],
			[p01, Vector2(0, 0.5), p11, Vector2(1, 0.5), p12, Vector2(1, 0), p02, Vector2(0, 0)],
		]:
			st.set_normal(Vector3.UP)
			st.set_uv(strip[1]); st.add_vertex(strip[0])
			st.set_uv(strip[3]); st.add_vertex(strip[2])
			st.set_uv(strip[5]); st.add_vertex(strip[4])
			st.set_uv(strip[1]); st.add_vertex(strip[0])
			st.set_uv(strip[5]); st.add_vertex(strip[4])
			st.set_uv(strip[7]); st.add_vertex(strip[6])
	return st.commit()


## Sunflower card cluster: 2 crossed stalk+leaf cards + 1 sun-facing flower head card angled toward +X (sun).
static func _build_sunflower_card_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := 0.34
	var h := 1.05
	for ang in [0.0, PI * 0.5]:
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var p0 := -dir * hw
		var p1 := dir * hw
		var p2 := dir * hw + Vector3(0.0, h, 0.0)
		var p3 := -dir * hw + Vector3(0.0, h, 0.0)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0, 1)); st.add_vertex(p0)
		st.set_uv(Vector2(1, 1)); st.add_vertex(p1)
		st.set_uv(Vector2(1, 0)); st.add_vertex(p2)
		st.set_uv(Vector2(0, 1)); st.add_vertex(p0)
		st.set_uv(Vector2(1, 0)); st.add_vertex(p2)
		st.set_uv(Vector2(0, 0)); st.add_vertex(p3)
	return st.commit()


## Procedural 256x256 transparent PNG texture: dense golden wheat stalks & bearded grain ears.
static func _gen_wheat_texture() -> ImageTexture:
	var w := 256
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 194155
	for _s in range(42):
		var bx := rng.randf_range(16.0, w - 16.0)
		var top_y := rng.randf_range(12.0, 58.0)
		var bend := rng.randf_range(-28.0, 28.0)
		var thick := rng.randf_range(1.6, 2.8)
		var base_c := Color(0.28, 0.25, 0.11, 1.0)
		var tip_c := Color(0.76, 0.64, 0.28, 1.0).lerp(Color(0.68, 0.56, 0.24, 1.0), rng.randf())
		for py in range(int(top_y), h):
			var t := float(h - py) / maxf(1.0, float(h - top_y))  # 0 at root, 1 at tip
			var cx := bx + bend * t * t
			var rad := thick * (1.0 - 0.35 * t)
			# Thick golden wheat ear at upper 28% of stalk
			if t > 0.70:
				var et := (t - 0.70) / 0.30
				rad = 4.5 * sin(et * PI) + 1.5
			var col := base_c.lerp(tip_c, clampf(t * 1.15, 0.0, 1.0))
			if t > 0.72 and int(py) % 4 == 0:
				col = col.darkened(0.16)
			for dx in range(int(-rad - 1), int(rad + 2)):
				var px := int(round(cx)) + dx
				if px >= 0 and px < w and absf(float(dx)) <= rad:
					img.set_pixel(px, py, col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Procedural 256x256 transparent PNG texture: tall sunflower stalk, broad serrated leaves, dark seed disc & golden petals.
static func _gen_sunflower_texture() -> ImageTexture:
	var w := 256
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	# Central stalk
	for py in range(62, h):
		var cx := 128 + int(sin(float(py) * 0.025) * 4.0)
		var col := Color(0.24, 0.34, 0.13, 1.0).lerp(Color(0.16, 0.24, 0.09, 1.0), float(py) / float(h))
		for dx in range(-4, 5):
			img.set_pixel(cx + dx, py, col)
	# Broad leaves along the stalk
	for leaf in [[124, 130, -1, 54, 24], [132, 158, 1, 56, 26], [124, 194, -1, 48, 22], [132, 218, 1, 44, 20]]:
		var lx: int = leaf[0]; var ly: int = leaf[1]; var dir: int = leaf[2]; var lw: int = leaf[3]; var lh: int = leaf[4]
		for dy in range(-lh, lh + 1):
			for dx in range(0, lw):
				var u := float(dx) / float(lw)
				var v := absf(float(dy)) / maxf(1.0, float(lh) * sin(u * PI))
				if v <= 1.0:
					var px := lx + dir * dx
					var py := ly + dy + int(u * u * 16.0)
					if px >= 0 and px < w and py >= 0 and py < h:
						var lc := Color(0.22, 0.34, 0.12, 1.0).lerp(Color(0.30, 0.42, 0.16, 1.0), u)
						img.set_pixel(px, py, lc)
	# Golden petals radiating around flower head at (128, 56)
	var fc := Vector2(128.0, 56.0)
	for py in range(4, 112):
		for px in range(74, 182):
			var d := Vector2(px, py) - fc
			var dist := d.length()
			var ang := atan2(d.y, d.x)
			var petal_r := 40.0 + 11.0 * pow(absf(sin(ang * 9.0)), 0.7)
			if dist < 21.0:
				# Textured dark brown seed center
				var seed_n := fposmod(sin(float(px) * 12.9 + float(py) * 78.2) * 43758.5, 1.0)
				img.set_pixel(px, py, Color(0.16, 0.10, 0.05, 1.0).lightened(seed_n * 0.08))
			elif dist < petal_r:
				var pt := (dist - 21.0) / maxf(1.0, petal_r - 21.0)
				var pc := Color(0.78, 0.56, 0.08, 1.0).lerp(Color(0.86, 0.72, 0.14, 1.0), pt)
				img.set_pixel(px, py, pc)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Procedural 256x256 transparent PNG texture: fine organic wild grass blades (olive/dry/moss).
static func _gen_grass_texture() -> ImageTexture:
	var w := 256
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 194177
	for _b in range(56):
		var bx := rng.randf_range(12.0, w - 12.0)
		var top_y := rng.randf_range(14.0, 128.0)
		var bend := rng.randf_range(-42.0, 42.0)
		var thick := rng.randf_range(1.6, 3.2)
		var root_c := Color(0.14, 0.17, 0.08, 1.0)
		var tip_c := Color(0.46, 0.44, 0.22, 1.0).lerp(Color(0.28, 0.35, 0.16, 1.0), rng.randf())
		for py in range(int(top_y), h):
			var t := float(h - py) / maxf(1.0, float(h - top_y))
			var cx := bx + bend * t * t
			var rad := maxf(0.6, thick * (1.0 - t * 0.88))
			var col := root_c.lerp(tip_c, t)
			for dx in range(int(-rad - 1), int(rad + 2)):
				var px := int(round(cx)) + dx
				if px >= 0 and px < w and absf(float(dx)) <= rad:
					img.set_pixel(px, py, col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


# ------------------------------------------------------------------ Spatial Exclusion Mask
class ExclusionMask:
	extends RefCounted
	## Fast spatial grid of building footprints, structure OBBs (+margin), roads & trenches.
	const CELL := 8.0
	var _rects_by_cell: Dictionary = {}
	var _terrain = null

	func build_from_world(terrain, structures = null, margin := 0.65) -> void:
		_terrain = terrain
		_rects_by_cell.clear()
		if structures == null:
			return
		for b in structures.buildings:
			if b.footprint.size != Vector2.ZERO:
				_insert_rect(b.footprint.grow(margin))
			for p in b.pieces:
				var c: Vector3 = p["c"]
				var s: Vector3 = p["s"]
				var r := Rect2(c.x - s.x * 0.5 - margin, c.z - s.z * 0.5 - margin, s.x + margin * 2.0, s.z + margin * 2.0)
				_insert_rect(r)

	func _insert_rect(r: Rect2) -> void:
		var x0 := int(floor(r.position.x / CELL))
		var x1 := int(floor(r.end.x / CELL))
		var z0 := int(floor(r.position.y / CELL))
		var z1 := int(floor(r.end.y / CELL))
		for cz in range(z0, z1 + 1):
			for cx in range(x0, x1 + 1):
				var key := Vector2i(cx, cz)
				if not _rects_by_cell.has(key):
					_rects_by_cell[key] = []
				(_rects_by_cell[key] as Array).append(r)

	func is_blocked(x: float, z: float) -> bool:
		# 1. Buildings, interiors, doorsteps, walls & fixed props (OBB + 0.65m safety margin)
		var key := Vector2i(int(floor(x / CELL)), int(floor(z / CELL)))
		if _rects_by_cell.has(key):
			var pt := Vector2(x, z)
			for r in (_rects_by_cell[key] as Array):
				if (r as Rect2).has_point(pt):
					return true
		# 2. Roads, trenches, blueprint urban pads & steep rock cliffs
		if _terrain != null:
			if _terrain.road_net != null and _terrain.road_net.road_weight(x, z) > 0.16:
				return true
			if _terrain.has_method("is_rock_cliff") and _terrain.is_rock_cliff(x, z):
				return true
			if _terrain.blueprint != null:
				var g: Vector2 = _terrain.blueprint.world_to_grid(x, z)
				var ex: int = _terrain.blueprint.exclusion_mask[_terrain.blueprint.idx(int(round(g.x)), int(round(g.y)))]
				if (ex & 1) != 0 or (ex & 2) != 0 or (ex & 4) != 0:
					return true
		return false
