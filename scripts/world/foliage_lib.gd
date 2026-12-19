class_name FoliageLib
extends RefCounted
## Loads and caches Poly Haven CC0 foliage/tree .glb meshes from assets/models/foliage/
## configured for Godot 4.3 MultiMeshInstance3D rendering (Alpha Scissor + double-sided leaves).

const DIR := "res://assets/models/foliage/"
static var _cache: Dictionary = {}


static func get_mesh(id: String) -> Mesh:
	if _cache.has(id):
		return _cache[id]
	var path := DIR + id + ".glb"
	var out: Mesh = null
	if ResourceLoader.exists(path):
		var ps: PackedScene = load(path)
		if ps != null:
			var inst := ps.instantiate()
			out = _extract_first_mesh(inst)
			inst.free()
	_cache[id] = out
	return out


static func _extract_first_mesh(root: Node) -> Mesh:
	var stack: Array = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			var m: Mesh = (cur as MeshInstance3D).mesh.duplicate()
			for s in range(m.get_surface_count()):
				var sm: Material = m.surface_get_material(s)
				if sm is BaseMaterial3D:
					var bm := (sm as BaseMaterial3D).duplicate() as BaseMaterial3D
					if bm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or bm.albedo_texture != null:
						# Ensure foliage alpha cards use Alpha Scissor (fast, no sorting artifacts)
						if bm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA or bm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_HASH or bm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
							bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
							bm.alpha_scissor_threshold = 0.42
							bm.cull_mode = BaseMaterial3D.CULL_DISABLED
					bm.roughness = clampf(bm.roughness, 0.72, 1.0)
					m.surface_set_material(s, bm)
			return m
		for ch in cur.get_children():
			stack.append(ch)
	return null


static func spawn_multimesh(parent: Node3D, mesh: Mesh, xforms: Array, cast_shadow: bool = true, vis_end: float = 0.0) -> MultiMeshInstance3D:
	if mesh == null or xforms.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = false
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if vis_end > 0.0:
		mi.visibility_range_end = vis_end
	parent.add_child(mi)
	return mi
