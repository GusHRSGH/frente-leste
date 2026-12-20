class_name ModularBuildingKit
extends RefCounted
## Modular Eastern European 1941 building assembler + GPU-batched contextual prop spawner.
## Assembles unique houses, barns, sheds and civic buildings with arbitrary road-aligned yaw,
## varied footprints, roof styles (thatch/terracotta/slate), regional wall materials
## (plaster/log/brick/timber) and battle-damage states (INTACT / WEATHERED / DAMAGED),
## while registering solid cover/navigation footprints with the existing Structures/Terrain system.

const PROP_GLBS := {
	"utility_pole": "res://assets/models/modular/infrastructure/utility_pole.glb",
	"road_signpost": "res://assets/models/modular/infrastructure/road_signpost.glb",
	"wooden_cart": "res://assets/models/modular/props/wooden_cart.glb",
	"haystack_round": "res://assets/models/modular/props/haystack_round.glb",
	"log_pile": "res://assets/models/modular/props/log_pile.glb",
	"village_well": "res://assets/models/modular/props/village_well.glb",
	"fence_wattle": "res://assets/models/modular/props/fence_wattle.glb",
}

static var _prop_mesh_cache: Dictionary = {}


static func build_entry(parent: Node3D, entry: Dictionary, terrain, rng: RandomNumberGenerator) -> void:
	var btype: String = str(entry.get("t", "modular_house"))
	var c: Vector2 = entry["c"]
	var yaw: float = float(entry.get("yaw", 0.0))
	var style: String = str(entry.get("style", "plaster"))
	var dmg: int = int(entry.get("damage", 0))
	var gy: float = terrain.height_at(c.x, c.y)

	var root := Node3D.new()
	root.name = "ModBldg_%s" % btype
	root.position = Vector3(c.x, gy, c.y)
	root.rotation.y = yaw
	var sc := WorldMetrics.BUILDING_VISUAL_SCALE
	root.scale = Vector3.ONE * sc
	parent.add_child(root)

	var w := 7.2
	var d := 5.4
	var h := 2.9
	var roof_h := 2.1
	var roof_kind := "thatch"
	match btype:
		"modular_house":
			w = rng.randf_range(6.4, 8.6)
			d = rng.randf_range(4.8, 6.2)
			h = rng.randf_range(2.6, 3.1)
			roof_h = rng.randf_range(1.9, 2.5)
			roof_kind = "thatch" if style == "plaster" and rng.randf() < 0.55 else ("tile" if rng.randf() < 0.65 else "slate")
		"modular_barn":
			w = rng.randf_range(9.0, 12.2)
			d = rng.randf_range(6.0, 7.6)
			h = rng.randf_range(3.3, 4.0)
			roof_h = rng.randf_range(2.4, 3.0)
			style = "timber"
			roof_kind = "thatch" if rng.randf() < 0.45 else "slate"
		"modular_shed":
			w = rng.randf_range(4.2, 5.8)
			d = rng.randf_range(3.4, 4.4)
			h = rng.randf_range(2.2, 2.6)
			roof_h = 1.2
			style = "timber"
			roof_kind = "slate"
		"modular_civic":
			w = rng.randf_range(10.5, 13.5)
			d = rng.randf_range(7.2, 8.8)
			h = rng.randf_range(4.6, 5.6)
			roof_h = 2.6
			style = "brick" if style != "plaster" else "plaster"
			roof_kind = "tile"

	# 1. Foundation plinth (sunk 0.8m into slope so houses NEVER float on hillsides!)
	var found_mat := MaterialLibrary.get_triplanar_material("concrete", Color(0.46, 0.44, 0.40), 1.4)
	_add_box(root, Vector3(w + 0.35, 1.2, d + 0.35), Vector3(0.0, -0.2, 0.0), found_mat)

	# 2. Main walls with regional PBR material
	var wall_mat: Material
	match style:
		"brick":
			wall_mat = MaterialLibrary.get_triplanar_material("brick", Color(0.76, 0.48, 0.40), 1.2)
		"log", "timber":
			wall_mat = MaterialLibrary.get_triplanar_material("wood", Color(0.62, 0.50, 0.38), 1.3)
		_:
			var plaster_tones := [Color(0.90, 0.87, 0.80), Color(0.86, 0.82, 0.72), Color(0.88, 0.85, 0.76)]
			wall_mat = MaterialLibrary.get_triplanar_material("plaster", plaster_tones[rng.randi() % plaster_tones.size()], 1.1)

	var eff_h := h if dmg < 2 else h * 0.62
	_add_box(root, Vector3(w, eff_h, d), Vector3(0.0, 0.4 + eff_h * 0.5, 0.0), wall_mat)

	# 3. Painted window trims & door on front/back facades
	var trim_col := Color(0.28, 0.42, 0.50) if style == "plaster" else Color(0.30, 0.23, 0.16)
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = trim_col
	trim_mat.roughness = 0.86
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.14, 0.19, 0.24)
	glass_mat.roughness = 0.25
	var win_cnt := clampi(int(w / 2.6), 2, 4)
	for i in range(win_cnt):
		var wx := lerpf(-w * 0.34, w * 0.34, float(i) / float(maxi(1, win_cnt - 1)))
		for side_z in [-1.0, 1.0]:
			_add_box(root, Vector3(0.82, 0.92, 0.08), Vector3(wx, 0.4 + eff_h * 0.54, side_z * (d * 0.5 + 0.02)), glass_mat)
			_add_box(root, Vector3(1.02, 0.12, 0.12), Vector3(wx, 0.4 + eff_h * 0.54 + 0.50, side_z * (d * 0.5 + 0.03)), trim_mat)
			_add_box(root, Vector3(1.06, 0.10, 0.14), Vector3(wx, 0.4 + eff_h * 0.54 - 0.50, side_z * (d * 0.5 + 0.03)), trim_mat)

	# Front wooden door + porch step
	var door_mat := StandardMaterial3D.new()
	door_mat.albedo_color = Color(0.32, 0.22, 0.14)
	door_mat.roughness = 0.88
	_add_box(root, Vector3(1.0, 1.95, 0.10), Vector3(0.0, 1.38, d * 0.5 + 0.03), door_mat)

	# 4. Pitched Gable Roof (omitted or breached on battle-damaged state 2)
	if dmg < 2:
		var roof_mat: Material
		if roof_kind == "thatch":
			roof_mat = MaterialLibrary.get_triplanar_material("thatch", Color(0.74, 0.64, 0.42), 1.3)
		elif roof_kind == "tile":
			roof_mat = MaterialLibrary.get_triplanar_material("roof_tile", Color(0.76, 0.42, 0.28), 1.4)
		else:
			roof_mat = MaterialLibrary.get_triplanar_material("roof_tile", Color(0.42, 0.45, 0.48), 1.5)
		_add_gable_roof(root, w + 0.7, d + 0.7, roof_h, 0.4 + eff_h, roof_mat)

		# Brick Chimney
		var ch_mat := MaterialLibrary.get_triplanar_material("brick", Color(0.54, 0.28, 0.22), 1.4)
		_add_box(root, Vector3(0.58, roof_h * 0.85 + 0.6, 0.58), Vector3(w * 0.22, 0.4 + eff_h + roof_h * 0.55, d * 0.12), ch_mat)

	# 5. Static collision body for line-of-sight & cover
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(w, eff_h + 0.6, d)
	cs.shape = sh
	cs.position = Vector3(0.0, 0.4 + eff_h * 0.5, 0.0)
	sb.add_child(cs)
	root.add_child(sb)


## GPU-instanced contextual props from Asset Factory GLBs (MultiMesh per prop kind = ~1 draw call each).
static func spawn_detail_props(parent: Node3D, detail_props: Array, terrain) -> void:
	if detail_props.is_empty():
		return
	var buckets: Dictionary = {}
	for p in detail_props:
		var kind: String = str(p.get("kind", ""))
		if not PROP_GLBS.has(kind):
			continue
		if not buckets.has(kind):
			buckets[kind] = []
		(buckets[kind] as Array).append(p)

	for kind in buckets.keys():
		var mesh := _load_prop_mesh(kind)
		if mesh == null:
			continue
		var list: Array = buckets[kind]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = list.size()
		var sc := WorldMetrics.BUILDING_VISUAL_SCALE
		for i in range(list.size()):
			var rec: Dictionary = list[i]
			var pos2: Vector2 = rec["pos"]
			var gy: float = terrain.height_at(pos2.x, pos2.y)
			var yaw: float = float(rec.get("yaw", 0.0))
			var b := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc)
			mm.set_instance_transform(i, Transform3D(b, Vector3(pos2.x, gy - 0.02, pos2.y)))
		var mi := MultiMeshInstance3D.new()
		mi.name = "DetailProps_" + kind
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if kind != "haystack_round" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 190.0
		parent.add_child(mi)


static func _load_prop_mesh(kind: String) -> Mesh:
	if _prop_mesh_cache.has(kind):
		return _prop_mesh_cache[kind]
	var path: String = str(PROP_GLBS.get(kind, ""))
	if path == "" or not ResourceLoader.exists(path):
		push_warning("[ModularBuildingKit] Prop GLB not found: %s" % path)
		_prop_mesh_cache[kind] = null
		return null
	var ps := load(path) as PackedScene
	if ps == null:
		return null
	var inst := ps.instantiate()
	var merged := ArrayMesh.new()
	var stack: Array = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var mi := n as MeshInstance3D
			var m := mi.mesh
			for s in range(m.get_surface_count()):
				var st := SurfaceTool.new()
				st.create_from(m, s)
				var arr := st.commit_to_arrays()
				var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var xf := mi.transform
				for vi in range(verts.size()):
					verts[vi] = xf * verts[vi]
				arr[Mesh.ARRAY_VERTEX] = verts
				merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
				merged.surface_set_material(merged.get_surface_count() - 1, m.surface_get_material(s))
		for c in n.get_children():
			stack.append(c)
	inst.free()
	_prop_mesh_cache[kind] = merged
	return merged


static func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)


static func _add_gable_roof(parent: Node3D, w: float, d: float, h: float, base_y: float, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := w * 0.5
	var hd := d * 0.5
	var p0 := Vector3(-hw, base_y, -hd)
	var p1 := Vector3(hw, base_y, -hd)
	var p2 := Vector3(hw, base_y, hd)
	var p3 := Vector3(-hw, base_y, hd)
	var r0 := Vector3(-hw, base_y + h, 0.0)
	var r1 := Vector3(hw, base_y + h, 0.0)
	# North slope
	_tri(st, p0, p1, r1); _tri(st, p0, r1, r0)
	# South slope
	_tri(st, p2, p3, r0); _tri(st, p2, r0, r1)
	# West & East gable triangles
	_tri(st, p3, p0, r0); _tri(st, p1, p2, r1)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	parent.add_child(mi)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.set_uv(Vector2(0, 0)); st.add_vertex(a)
	st.set_uv(Vector2(1, 0)); st.add_vertex(b)
	st.set_uv(Vector2(0.5, 1)); st.add_vertex(c)
