class_name PropLib
extends RefCounted
## Meshes for the props on the map. Those from tools/blender/props/ww2_props.py (folder ww2/)
## carry their colour in the vertices and share one material; those made with TRELLIS 2
## (folder world/) bring their own baked textures.

const TEX := "res://assets/textures/world/"
static var _cache := {}
static var _mat: ShaderMaterial = null
static var _house: ShaderMaterial = null


static func material() -> ShaderMaterial:
	if _mat != null:
		return _mat
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://assets/shaders/prop.gdshader")
	_mat.set_shader_parameter("earth_tex", load(TEX + "peat_bog_01.jpg"))
	_mat.set_shader_parameter("grain_tex", load(TEX + "wood_grain.png"))
	_mat.set_shader_parameter("straw_tex", load(TEX + "thatch_roof_02.jpg"))
	var n := FastNoiseLite.new()
	n.frequency = 0.02
	n.fractal_octaves = 4
	var nt := NoiseTexture2D.new()
	nt.width = 256
	nt.height = 256
	nt.seamless = true
	nt.generate_mipmaps = true
	nt.noise = n
	_mat.set_shader_parameter("noise_tex", nt)
	return _mat


## Lime, thatch and old wood of the houses made by tools/blender/props/houses.py.
static func house_material() -> ShaderMaterial:
	if _house != null:
		return _house
	_house = ShaderMaterial.new()
	_house.shader = load("res://assets/shaders/house.gdshader")
	for t: String in ["lime_tex", "clay_tex", "lime_nrm", "straw_tex", "straw_nrm", "wood_tex", "wood_nrm", "brick_tex", "brick_nrm", "shingle_tex", "shingle_nrm"]:
		_house.set_shader_parameter(t, load("res://assets/textures/houses/%s.webp" % t.replace("_tex", "_col")))
	_house.set_shader_parameter("noise_tex", material().get_shader_parameter("noise_tex"))
	return _house


## The one mesh in a prop's .glb, or null if the file is not there.
static func mesh_from(path: String) -> Mesh:
	if _cache.has(path):
		return _cache[path]
	var out: Mesh = null
	if ResourceLoader.exists(path):
		var inst: Node = (load(path) as PackedScene).instantiate()
		for n in [inst] + inst.find_children("*", "MeshInstance3D", true, false):
			if n is MeshInstance3D:
				out = (n as MeshInstance3D).mesh
				break
		inst.free()
		if out != null and path.contains("/houses/"):
			for s in range(out.get_surface_count()):
				out.surface_set_material(s, house_material())
		elif out != null and not path.contains("/ww2/"):
			calm(out)
		elif out != null:
			for s in range(out.get_surface_count()):
				out.surface_set_material(s, material())
	_cache[path] = out
	return out


## The baked textures come out lighter than the ground around them, straw above all.
static func calm(m: Mesh) -> void:
	for s in range(m.get_surface_count()):
		var mat := m.surface_get_material(s) as BaseMaterial3D
		if mat == null or mat.has_meta("calm"):
			continue
		mat.set_meta("calm", true)
		var straw := mat.resource_name.begins_with("haystack")
		mat.albedo_color = Color(0.57, 0.67, 0.56) if straw else Color(0.84, 0.82, 0.78)
		mat.metallic = 0.0
		if straw:
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
