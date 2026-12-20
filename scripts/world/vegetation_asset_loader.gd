class_name VegetationAssetLoader
extends RefCounted
## Unified loader for realistic vegetation (wheat, sunflowers, grass tufts, trees):
## 1. Uses ResourceLoader.exists() (100% safe inside exported .pck / FrenteLeste.exe!)
##    to load real external .glb trees & crops when present.
## 2. For wheat & open-field grass tufts, uses crisp 512x512 PNG Alpha Cutout billboards
##    (vegetation_billboard.gdshader: BILLBOARD_FIXED_Y + top-down pitch tilt, upward normals,
##    soil-matched root gradient, cast_shadow = OFF, ZERO black bases).
## 3. Provides a fast spatial ExclusionMask (buildings + OBB + 0.75m margin, roads, trenches,
##    steep rock, and registered tank/vehicle chassis footprints).

const CROPS_DIR := "res://assets/models/crops/"
const FOLIAGE_DIR := "res://assets/models/foliage/"
const TREES_DIR := "res://assets/models/trees/"

const WHEAT_PNG := "res://assets/textures/foliage/wheat_card.png"
const GRASS_PNG := "res://assets/textures/foliage/grass_card.png"
const TREE_LEAF_PNG := "res://assets/textures/foliage/tree_foliage_card.png"
const BILLBOARD_SHADER_PATH := "res://scripts/world/vegetation_billboard.gdshader"

const KNOWN_TREES := ["oak_01.glb", "birch_01.glb", "pine_01.glb", "autumn_dry_01.glb"]
const KNOWN_WHEAT := ["wheat_01.glb", "wheat_02.glb"]
const KNOWN_SUNFLOWERS := ["sunflower_01.glb", "sunflower_02.glb"]

static var _billboard_shader: Shader
static var _cache_meshes: Dictionary = {}
static var _cache_mats: Dictionary = {}
static var _cache_trees: Array = []
static var _trees_loaded := false


static func _get_billboard_shader() -> Shader:
	if _billboard_shader == null:
		if ResourceLoader.exists(BILLBOARD_SHADER_PATH):
			_billboard_shader = load(BILLBOARD_SHADER_PATH) as Shader
	return _billboard_shader


## Export-safe (.pck compatible) discovery using ResourceLoader.exists() instead of raw DirAccess.
static func discover_known_meshes(dir_path: String, filenames: Array) -> Array:
	var out: Array = []
	for fn_v in filenames:
		var full := dir_path + str(fn_v)
		if ResourceLoader.exists(full):
			var m := _extract_mesh_from_glb(full)
			if m != null:
				out.append(m)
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
			var m := (n as MeshInstance3D).mesh.duplicate() as Mesh
			for s in range(m.get_surface_count()):
				var sm := m.surface_get_material(s)
				if sm is BaseMaterial3D:
					var bm := (sm as BaseMaterial3D).duplicate() as BaseMaterial3D
					if bm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA or bm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_HASH:
						bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
						bm.alpha_scissor_threshold = 0.42
						bm.cull_mode = BaseMaterial3D.CULL_DISABLED
					bm.roughness = clampf(bm.roughness, 0.76, 0.96)
					m.surface_set_material(s, bm)
			found = m
			break
		for c in n.get_children():
			stack.append(c)
	inst.free()
	return found


# ------------------------------------------------------------------ Wheat (Compact, Dense PNG Billboard)
static func get_wheat_asset(_windy := false, wet := false) -> Dictionary:
	var ext := discover_known_meshes(CROPS_DIR, KNOWN_WHEAT)
	if not ext.is_empty():
		return {"mesh": ext[0], "material": null, "external": true}
	if not _cache_meshes.has("wheat"):
		# Compact realistic wheat height (~0.56m) so tanks & soldiers are never swallowed
		_cache_meshes["wheat"] = _build_billboard_quad_mesh(0.95, 0.56)
		var tex: Texture2D = load(WHEAT_PNG) if ResourceLoader.exists(WHEAT_PNG) else _fallback_wheat_tex()
		_cache_mats["wheat"] = _make_billboard_mat(tex, Color(0.48, 0.41, 0.21), 0.26, 0.014, 0.90 if not wet else 0.72)
	return {"mesh": _cache_meshes["wheat"], "material": _cache_mats["wheat"], "external": false}


# ------------------------------------------------------------------ Sunflower (PNG Billboard)
static func get_sunflower_asset(_windy := false, wet := false) -> Dictionary:
	var ext := discover_known_meshes(CROPS_DIR, KNOWN_SUNFLOWERS)
	if not ext.is_empty():
		return {"mesh": ext[0], "material": null, "external": true}
	if not _cache_meshes.has("sunflower"):
		_cache_meshes["sunflower"] = _build_billboard_quad_mesh(0.68, 0.92)
		_cache_mats["sunflower"] = _make_billboard_mat(_gen_sunflower_texture(), Color(0.26, 0.30, 0.14), 0.22, 0.012, 0.88 if not wet else 0.72)
	return {"mesh": _cache_meshes["sunflower"], "material": _cache_mats["sunflower"], "external": false}


# ------------------------------------------------------------------ Grass Tufts (Lush Coherent Meadow PNG Billboard)
static func get_grass_asset(_windy := false, wet := false) -> Dictionary:
	if not _cache_meshes.has("grass"):
		_cache_meshes["grass"] = _build_billboard_quad_mesh(1.28, 0.56)
		var tex: Texture2D = load(GRASS_PNG) if ResourceLoader.exists(GRASS_PNG) else _fallback_grass_tex()
		_cache_mats["grass"] = _make_billboard_mat(tex, Color(0.42, 0.44, 0.24), 0.36, 0.010, 0.94 if not wet else 0.75)
	return {"mesh": _cache_meshes["grass"], "material": _cache_mats["grass"], "external": false}


# ------------------------------------------------------------------ External Real CC0 Trees (.pck safe!)
static func get_external_tree_meshes() -> Array:
	if not _trees_loaded:
		_trees_loaded = true
		_cache_trees = discover_known_meshes(TREES_DIR, KNOWN_TREES)
	return _cache_trees


static func _make_billboard_mat(tex: Texture2D, ground_col: Color, tilt: float, sway: float, rough: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _get_billboard_shader()
	m.set_shader_parameter("albedo_tex", tex)
	m.set_shader_parameter("alpha_scissor", 0.45)
	m.set_shader_parameter("ground_color", ground_col)
	m.set_shader_parameter("pitch_tilt", tilt)
	m.set_shader_parameter("sway_amp", sway)
	m.set_shader_parameter("roughness_val", rough)
	return m


## Single bottom-anchored quad for BILLBOARD_FIXED_Y vertex shader (zero dark self-intersection).
static func _build_billboard_quad_mesh(width: float, height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := width * 0.5
	var p0 := Vector3(-hw, 0.0, 0.0)
	var p1 := Vector3(hw, 0.0, 0.0)
	var p2 := Vector3(hw, height, 0.0)
	var p3 := Vector3(-hw, height, 0.0)
	st.set_normal(Vector3.UP)
	st.set_uv(Vector2(0, 1)); st.add_vertex(p0)
	st.set_uv(Vector2(1, 1)); st.add_vertex(p1)
	st.set_uv(Vector2(1, 0)); st.add_vertex(p2)
	st.set_uv(Vector2(0, 1)); st.add_vertex(p0)
	st.set_uv(Vector2(1, 0)); st.add_vertex(p2)
	st.set_uv(Vector2(0, 0)); st.add_vertex(p3)
	return st.commit()


static func _fallback_wheat_tex() -> ImageTexture:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.75, 0.65, 0.30, 1.0))
	return ImageTexture.create_from_image(img)


static func _fallback_grass_tex() -> ImageTexture:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.36, 0.40, 0.20, 1.0))
	return ImageTexture.create_from_image(img)


static func _gen_sunflower_texture() -> ImageTexture:
	var w := 256
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.28, 0.34, 0.14, 0.0))
	for py in range(62, h):
		var cx := 128 + int(sin(float(py) * 0.025) * 4.0)
		var col := Color(0.28, 0.38, 0.15, 1.0)
		for dx in range(-4, 5):
			img.set_pixel(cx + dx, py, col)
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
						img.set_pixel(px, py, Color(0.26, 0.38, 0.14, 1.0))
	var fc := Vector2(128.0, 56.0)
	for py in range(4, 112):
		for px in range(74, 182):
			var d := Vector2(px, py) - fc
			var dist := d.length()
			var ang := atan2(d.y, d.x)
			var petal_r := 40.0 + 11.0 * pow(absf(sin(ang * 9.0)), 0.7)
			if dist < 21.0:
				img.set_pixel(px, py, Color(0.18, 0.11, 0.05, 1.0))
			elif dist < petal_r:
				img.set_pixel(px, py, Color(0.84, 0.66, 0.12, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


# ------------------------------------------------------------------ Spatial Exclusion Mask
class ExclusionMask:
	extends RefCounted
	## Fast spatial grid of building footprints, structure OBBs (+margin), roads, trenches & vehicles.
	const CELL := 8.0
	var _rects_by_cell: Dictionary = {}
	var _terrain = null

	func build_from_world(terrain, structures = null, margin := 0.75) -> void:
		_terrain = terrain
		_rects_by_cell.clear()
		# Exclude pre-generated craters + rim margin so zero vegetation spawns inside or on crater crests
		if terrain != null and "craters" in terrain:
			for cr in terrain.craters:
				var cp: Vector2 = cr[0]
				var cr_r: float = float(cr[1]) + 0.85
				_insert_rect(Rect2(cp.x - cr_r, cp.y - cr_r, cr_r * 2.0, cr_r * 2.0))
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

	func add_vehicle_rect(pos: Vector3, half_w: float = 2.4, half_l: float = 3.6) -> void:
		_insert_rect(Rect2(pos.x - half_w, pos.z - half_l, half_w * 2.0, half_l * 2.0))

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
		var key := Vector2i(int(floor(x / CELL)), int(floor(z / CELL)))
		if _rects_by_cell.has(key):
			var pt := Vector2(x, z)
			for r in (_rects_by_cell[key] as Array):
				if (r as Rect2).has_point(pt):
					return true
		if _terrain != null:
			if _terrain.road_net != null and _terrain.road_net.road_weight(x, z) > 0.14:
				return true
			if _terrain.has_method("is_rock_cliff") and _terrain.is_rock_cliff(x, z):
				return true
			if _terrain.blueprint != null:
				var g: Vector2 = _terrain.blueprint.world_to_grid(x, z)
				var ex: int = _terrain.blueprint.exclusion_mask[_terrain.blueprint.idx(int(round(g.x)), int(round(g.y)))]
				if (ex & 1) != 0 or (ex & 2) != 0 or (ex & 4) != 0:
					return true
		return false
