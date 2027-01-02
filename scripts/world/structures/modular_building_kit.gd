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

const TRELLIS_BUILDINGS := {
	"khata_01": "res://assets/models/houses/khata_01.glb",
	"khata_02": "res://assets/models/houses/khata_02.glb",
	"log_izba_a": "res://assets/models/houses/log_izba_a.glb",
	"log_izba_b": "res://assets/models/houses/log_izba_b.glb",
	"log_izba_c": "res://assets/models/houses/log_izba_c.glb",
	"kolkhoz_barn": "res://assets/models/houses/kolkhoz_barn.glb",
	"church_01": "res://assets/models/houses/church_01.glb",
}

static var _prop_mesh_cache: Dictionary = {}
static var _bldg_scene_cache: Dictionary = {}


static func _load_trellis_building(key: String) -> PackedScene:
	if _bldg_scene_cache.has(key):
		return _bldg_scene_cache[key] as PackedScene
	var p: String = str(TRELLIS_BUILDINGS.get(key, ""))
	if p != "" and ResourceLoader.exists(p):
		var ps := load(p) as PackedScene
		_bldg_scene_cache[key] = ps
		return ps
	return null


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

	# th: heading of the long side on the map; the front (door) is at local +z, on the road.
	var th := yaw + PI
	entry["th"] = th
	if btype == "modular_house" and dmg >= 2 and PropField.known("burnt_house"):
		# Burnt out: SetDresser puts the ruin here.
		entry["ruin"] = true
		entry["half"] = PropField.half_size("burnt_house")
		root.queue_free()
		return

	# Stalingrad 1942 industrial brick factory halls, multi-story shelled apartment blocks & brick CQB ruins!
	if btype.begins_with("stalingrad_") or style == "stalingrad_brick":
		_build_stalingrad_ruin(root, btype, entry, rng, sc)
		return

	# The models: all made in Blender by tools/blender/props/houses.py.
	var t_key := ""
	if btype in ["modular_church", "modular_civic"]:
		t_key = "church_01"
	elif btype == "modular_barn" or btype == "modular_shed":
		t_key = "kolkhoz_barn"
	elif style == "log" or style == "timber":
		t_key = ["log_izba_a", "log_izba_b", "log_izba_c"][rng.randi() % 3]
	else:
		t_key = "khata_01" if rng.randf() < 0.55 else "khata_02"
	var t_ps := _load_trellis_building(t_key)
	if t_ps != null:
		_place_model(root, t_ps, t_key, btype, entry, rng)
		return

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

	# 3. Corner timber posts, painted window frames/shutters on all 4 facades & porch awning
	var trim_col := Color(0.24, 0.38, 0.48) if style == "plaster" else Color(0.28, 0.21, 0.14)
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = trim_col
	trim_mat.roughness = 0.86
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.86, 0.84, 0.78)
	frame_mat.roughness = 0.88
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.11, 0.16, 0.22)
	glass_mat.roughness = 0.18
	glass_mat.metallic = 0.15

	# Corner wooden structural posts (gives sharp architectural framing from aerial view)
	for cx_s in [-1.0, 1.0]:
		for cz_s in [-1.0, 1.0]:
			_add_box(root, Vector3(0.22, eff_h + 0.05, 0.22), Vector3(float(cx_s) * (w * 0.5), 0.4 + eff_h * 0.5, float(cz_s) * (d * 0.5)), trim_mat)

	var win_cnt := clampi(int(w / 2.6), 2, 4)
	for i in range(win_cnt):
		var wx := lerpf(-w * 0.34, w * 0.34, float(i) / float(maxi(1, win_cnt - 1)))
		for side_z in [-1.0, 1.0]:
			var wy: float = 0.4 + eff_h * 0.54
			var wz: float = float(side_z) * (d * 0.5 + 0.03)
			_add_box(root, Vector3(0.88, 0.98, 0.08), Vector3(wx, wy, wz), glass_mat)
			_add_box(root, Vector3(1.04, 0.12, 0.12), Vector3(wx, wy + 0.52, wz), frame_mat)
			_add_box(root, Vector3(1.10, 0.12, 0.15), Vector3(wx, wy - 0.52, wz), frame_mat)
			# Painted wooden shutters flanking each window
			for sh_s in [-1.0, 1.0]:
				_add_box(root, Vector3(0.26, 0.96, 0.09), Vector3(wx + float(sh_s) * 0.56, wy, wz), trim_mat)

	# Side-wall windows too
	for side_x in [-1.0, 1.0]:
		var wy: float = 0.4 + eff_h * 0.54
		_add_box(root, Vector3(0.08, 0.94, 0.88), Vector3(float(side_x) * (w * 0.5 + 0.03), wy, 0.0), glass_mat)
		_add_box(root, Vector3(0.14, 0.12, 1.06), Vector3(float(side_x) * (w * 0.5 + 0.03), wy - 0.50, 0.0), frame_mat)

	# Front wooden door + small timber porch canopy
	var door_mat := StandardMaterial3D.new()
	door_mat.albedo_color = Color(0.32, 0.22, 0.14)
	door_mat.roughness = 0.88
	_add_box(root, Vector3(1.05, 1.98, 0.10), Vector3(0.0, 1.39, d * 0.5 + 0.04), door_mat)
	_add_box(root, Vector3(1.65, 0.12, 0.85), Vector3(0.0, 2.48, d * 0.5 + 0.42), trim_mat)

	# 4. Pitched Gable Roof + Ridge Beam + Eave Trim
	if dmg < 2:
		var roof_mat: Material
		if roof_kind == "thatch":
			roof_mat = MaterialLibrary.get_triplanar_material("thatch", Color(0.76, 0.66, 0.44), 1.3)
		elif roof_kind == "tile":
			roof_mat = MaterialLibrary.get_triplanar_material("roof_tile", Color(0.78, 0.44, 0.30), 1.4)
		else:
			roof_mat = MaterialLibrary.get_triplanar_material("roof_tile", Color(0.46, 0.49, 0.52), 1.5)
		_add_gable_roof(root, w + 0.85, d + 0.85, roof_h, 0.4 + eff_h, roof_mat)
		# Crisp weathered timber ridge beam along roof peak
		var ridge_mat := StandardMaterial3D.new()
		ridge_mat.albedo_color = Color(0.24, 0.19, 0.15)
		ridge_mat.roughness = 0.90
		_add_box(root, Vector3(w + 0.95, 0.22, 0.28), Vector3(0.0, 0.4 + eff_h + roof_h + 0.04, 0.0), ridge_mat)

		# Brick Chimney with stone cap
		var ch_mat := MaterialLibrary.get_triplanar_material("brick", Color(0.62, 0.34, 0.26), 1.4)
		_add_box(root, Vector3(0.62, roof_h * 0.85 + 0.7, 0.62), Vector3(w * 0.22, 0.4 + eff_h + roof_h * 0.58, d * 0.12), ch_mat)
		_add_box(root, Vector3(0.78, 0.12, 0.78), Vector3(w * 0.22, 0.4 + eff_h + roof_h + 0.52, d * 0.12), found_mat)

	# 4b. Rural Homestead Fence, Tilled Garden Patch & Firewood Stack (lived-in Eastern Front village)
	if btype == "modular_house" or btype == "modular_barn":
		var fmat := MaterialLibrary.get_triplanar_material("fence_wood", Color(0.56, 0.48, 0.38), 0.75)
		var yx := w * 0.5 + 2.8
		var yz := d * 0.5 + 2.4
		# Back & side rustic wooden fence rails + corner posts (leaves front road entry open)
		_add_box(root, Vector3(yx * 2.0, 0.92, 0.16), Vector3(0.0, 0.46, -yz), fmat)
		_add_box(root, Vector3(0.16, 0.92, yz * 1.85), Vector3(-yx, 0.46, -0.15), fmat)
		_add_box(root, Vector3(0.16, 0.92, yz * 1.85), Vector3(yx, 0.46, -0.15), fmat)
		# Stacked firewood log pile beside the wall
		var wood_pile_mat := MaterialLibrary.get_triplanar_material("wood", Color(0.54, 0.42, 0.30), 0.9)
		_add_box(root, Vector3(1.8, 0.78, 0.85), Vector3(w * 0.5 + 0.55, 0.39, -d * 0.18), wood_pile_mat)
		# Dark tilled backyard vegetable garden rows behind rural houses
		if btype == "modular_house":
			var soil_mat := StandardMaterial3D.new()
			soil_mat.albedo_color = Color(0.24, 0.19, 0.13)
			soil_mat.roughness = 0.96
			_add_box(root, Vector3(w * 0.72, 0.08, 1.9), Vector3(-w * 0.1, 0.04, -d * 0.5 - 1.25), soil_mat)
			var veg_mat := StandardMaterial3D.new()
			veg_mat.albedo_color = Color(0.28, 0.38, 0.16)
			veg_mat.roughness = 0.92
			for vr in range(3):
				_add_box(root, Vector3(w * 0.64, 0.22, 0.28), Vector3(-w * 0.1, 0.16, -d * 0.5 - 0.72 - float(vr) * 0.52), veg_mat)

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


## One of the real models: front to the road, walls and roof solid where they are drawn.
static func _place_model(root: Node3D, ps: PackedScene, key: String, btype: String, entry: Dictionary, rng: RandomNumberGenerator) -> void:
	var mul := 1.0
	if btype == "modular_house":
		mul = rng.randf_range(1.05, 1.2)
	elif btype == "modular_shed":
		mul = 0.58
	elif btype == "modular_barn":
		mul = 0.92
	root.rotation.y = -float(entry["th"])
	PropLib.mesh_from(TRELLIS_BUILDINGS[key])  # tones the shared material down
	var inst := ps.instantiate() as Node3D
	inst.scale = Vector3.ONE * mul
	inst.position = Vector3(0.0, -0.12, 0.0)
	root.add_child(inst)
	var bb := PropLib.mesh_from(TRELLIS_BUILDINGS[key]).get_aabb()
	var size := bb.size * mul
	# Size walls & nav footprint from the true interior wall plan (NOT eaves, porches, or church spires!).
	var plan: Dictionary = HouseRoom.PLAN.get(key, {})
	var hx: float = (plan["walls"] as Vector2).x * mul + 0.08 if plan.has("walls") else size.x * 0.44
	var hz: float = (plan["walls"] as Vector2).y * mul + 0.08 if plan.has("walls") else size.z * 0.42
	entry["half"] = Vector2(hx, hz) * root.scale.x
	if plan.has("annex"):
		var an: Array = plan["annex"]
		entry["annex"] = Rect2((an[0] - an[1]) * mul * root.scale.x, an[1] * 2.0 * mul * root.scale.x)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var inv_sc := 1.0 / maxf(0.1, root.scale.x)
	var wall_h: float = float(plan.get("top", HouseRoom.TOP)) * inv_sc if plan.has("walls") else size.y * 0.58
	var roof_h: float = clampf((float(plan["ridge"]) * mul - wall_h) if plan.has("ridge") else size.y * 0.30, 0.8, 3.6)
	for part in [[Vector3(hx * 2.0, wall_h, hz * 2.0), wall_h * 0.5], [Vector3(hx * 1.9, roof_h, hz * 1.1), wall_h + roof_h * 0.5]]:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = part[0]
		cs.shape = sh
		cs.position = Vector3(0.0, part[1], 0.0)
		body.add_child(cs)
	if plan.has("annex"):
		var an: Array = plan["annex"]
		var acs := CollisionShape3D.new()
		var ash := BoxShape3D.new()
		ash.size = Vector3(an[1].x * 2.0 * mul, an[2] * mul, an[1].y * 2.0 * mul)
		acs.shape = ash
		acs.position = Vector3(an[0].x * mul, an[2] * mul * 0.5, an[0].y * mul)
		body.add_child(acs)
	root.add_child(body)
	entry["model_key"] = key
	entry["mul"] = mul
	entry["model"] = inst
	entry["body"] = body


## Shuts the ground under a house that stands at any angle.
static func block_ground(grid, entry: Dictionary) -> void:
	if not entry.has("half") or bool(entry.get("ruin", false)):
		return
	var c: Vector2 = entry["c"]
	var hs: Vector2 = entry["half"]
	var th: float = entry["th"]
	var rad := hs.length() + 1.0
	for cell in grid.box_cells(Vector3(c.x, 0.0, c.y), Vector3(rad * 2.0, 1.0, rad * 2.0)):
		var w: Vector3 = grid.cell_to_world(cell)
		var q := (Vector2(w.x, w.z) - c).rotated(-th)
		if (absf(q.x) < hs.x + 0.08 and absf(q.y) < hs.y + 0.08) or (entry.has("annex") and (entry["annex"] as Rect2).grow(0.08).has_point(q)):
			grid.block_box(w, Vector3(0.1, 1.0, 0.1))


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


## Stalingrad 1942 Industrial Brick Architecture: red-brick tractor factory halls with tall smokestacks,
## multi-story bombed Soviet apartment blocks & jagged CQB brick ruins with concrete slabs and brick rubble!
static func _build_stalingrad_ruin(root: Node3D, btype: String, entry: Dictionary, rng: RandomNumberGenerator, sc: float) -> void:
	# Bright realistic albedo multipliers (remember brick/concrete textures already carry natural mid-dark PBR values!)
	var brick_tones := [Color(1.0, 0.86, 0.78), Color(0.96, 0.80, 0.72), Color(1.0, 0.90, 0.82), Color(0.92, 0.78, 0.70)]
	var brick_mat := MaterialLibrary.get_triplanar_material("brick", brick_tones[rng.randi() % brick_tones.size()], 1.15)
	var conc_mat := MaterialLibrary.get_triplanar_material("concrete", Color(0.88, 0.86, 0.82), 1.15)
	if conc_mat is StandardMaterial3D:
		conc_mat.emission_enabled = true
		conc_mat.emission = Color(0.22, 0.21, 0.20)
		conc_mat.emission_energy_multiplier = 0.60
	var soot_mat := MaterialLibrary.get_triplanar_material("brick", Color(0.76, 0.62, 0.55), 1.25)
	if soot_mat is StandardMaterial3D:
		soot_mat.emission_enabled = true
		soot_mat.emission = Color(0.16, 0.12, 0.10)
		soot_mat.emission_energy_multiplier = 0.50
	if brick_mat is StandardMaterial3D:
		brick_mat.emission_enabled = true
		brick_mat.emission = Color(0.28, 0.15, 0.11)
		brick_mat.emission_energy_multiplier = 0.65
	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.54, 0.55, 0.56)
	steel_mat.roughness = 0.65
	steel_mat.metallic = 0.35
	var dark_win := StandardMaterial3D.new()
	dark_win.albedo_color = Color(0.24, 0.26, 0.29)
	dark_win.roughness = 0.82

	var w := 10.0
	var d := 7.6
	if btype == "stalingrad_factory_hall":
		w = rng.randf_range(16.0, 21.0)
		d = rng.randf_range(9.8, 12.6)
		var h := rng.randf_range(6.4, 7.8)
		# Heavy concrete factory plinth
		_add_box(root, Vector3(w + 0.8, 1.3, d + 0.8), Vector3(0.0, -0.15, 0.0), conc_mat)
		# Four massive red-brick factory walls (front/back with tall industrial window pilasters, right wall shell-breached!)
		_add_box(root, Vector3(w, h, 0.55), Vector3(0.0, 0.45 + h * 0.5, -d * 0.5), brick_mat)
		_add_box(root, Vector3(w * 0.62, h, 0.55), Vector3(-w * 0.19, 0.45 + h * 0.5, d * 0.5), brick_mat)
		_add_box(root, Vector3(w * 0.24, h * 0.46, 0.55), Vector3(w * 0.38, 0.45 + h * 0.23, d * 0.5), soot_mat)
		_add_box(root, Vector3(0.55, h, d), Vector3(-w * 0.5, 0.45 + h * 0.5, 0.0), brick_mat)
		_add_box(root, Vector3(0.55, h * 0.66, d * 0.68), Vector3(w * 0.5, 0.45 + h * 0.33, -d * 0.16), soot_mat)
		# Concrete cornice + brick pilasters & tall industrial shattered factory window bays
		_add_box(root, Vector3(w + 0.35, 0.38, 0.78), Vector3(0.0, 0.45 + h, -d * 0.5), conc_mat)
		_add_box(root, Vector3(w * 0.64, 0.38, 0.78), Vector3(-w * 0.19, 0.45 + h, d * 0.5), conc_mat)
		var bays := clampi(int(w / 3.2), 4, 6)
		for bi in range(bays):
			var bx := lerpf(-w * 0.40, w * 0.40, float(bi) / float(maxi(1, bays - 1)))
			_add_box(root, Vector3(1.55, h * 0.54, 0.66), Vector3(bx, 0.45 + h * 0.52, -d * 0.5), dark_win)
			_add_box(root, Vector3(1.72, 0.20, 0.74), Vector3(bx, 0.45 + h * 0.80, -d * 0.5), conc_mat)
			_add_box(root, Vector3(1.72, 0.18, 0.74), Vector3(bx, 0.45 + h * 0.24, -d * 0.5), conc_mat)
			if bx < w * 0.08:
				_add_box(root, Vector3(1.55, h * 0.54, 0.66), Vector3(bx, 0.45 + h * 0.52, d * 0.5), dark_win)
				_add_box(root, Vector3(1.72, 0.20, 0.74), Vector3(bx, 0.45 + h * 0.80, d * 0.5), conc_mat)
		# Exposed steel roof girders + stepped dark corrugated industrial half-roof (no floating pyramid gap!)
		for gi in range(5):
			var gx := lerpf(-w * 0.42, w * 0.38, float(gi) / 4.0)
			_add_box(root, Vector3(0.32, 0.38, d + 0.2), Vector3(gx, 0.45 + h + 0.14, 0.0), steel_mat)
		_add_box(root, Vector3(w * 0.58, 0.28, d + 0.25), Vector3(-w * 0.20, 0.45 + h + 0.30, 0.0), steel_mat)
		_add_box(root, Vector3(w * 0.46, 0.72, d * 0.38), Vector3(-w * 0.22, 0.45 + h + 0.72, 0.0), conc_mat)  # factory skylight monitor
		# Iconic towering Stalingrad red-brick factory smokestack chimney (proportioned to read cleanly in RTS camera!)
		var sm_h := rng.randf_range(11.2, 12.8)
		var sm_mi := MeshInstance3D.new()
		var sm_cyl := CylinderMesh.new()
		sm_cyl.top_radius = 0.72
		sm_cyl.bottom_radius = 1.38
		sm_cyl.height = sm_h
		sm_cyl.radial_segments = 12
		sm_mi.mesh = sm_cyl
		sm_mi.material_override = brick_mat
		sm_mi.position = Vector3(-w * 0.44, sm_h * 0.5, -d * 0.44)
		root.add_child(sm_mi)
		# Concrete reinforcement bands + scorched rim at smokestack top
		for bh in [sm_h * 0.45, sm_h * 0.78, sm_h - 0.35]:
			var cap_mi := MeshInstance3D.new()
			var cap_cyl := CylinderMesh.new()
			var r_b := lerpf(1.38, 0.72, bh / sm_h) + 0.08
			cap_cyl.top_radius = r_b
			cap_cyl.bottom_radius = r_b
			cap_cyl.height = 0.55
			cap_cyl.radial_segments = 12
			cap_mi.mesh = cap_cyl
			cap_mi.material_override = conc_mat if bh < sm_h - 1.0 else soot_mat
			cap_mi.position = Vector3(-w * 0.44, bh, -d * 0.44)
			root.add_child(cap_mi)
		# Brick rubble mounds spilled out from the shell breach
		for ri in range(6):
			var rx := rng.randf_range(w * 0.08, w * 0.62)
			var rz := rng.randf_range(-d * 0.2, d * 0.64)
			_add_box(root, Vector3(rng.randf_range(1.6, 3.2), rng.randf_range(0.65, 1.55), rng.randf_range(1.5, 2.8)), Vector3(rx, 0.55, rz), brick_mat if ri % 2 == 0 else conc_mat)
	elif btype == "stalingrad_apartment":
		w = rng.randf_range(12.0, 14.8)
		d = rng.randf_range(8.2, 9.8)
		var h := rng.randf_range(9.6, 11.4)
		var stucco := MaterialLibrary.get_triplanar_material("plaster", Color(0.90, 0.85, 0.77), 1.1)
		if stucco is StandardMaterial3D:
			stucco.emission_enabled = true
			stucco.emission = Color(0.32, 0.29, 0.25)
			stucco.emission_energy_multiplier = 0.70
		var slab_mat := MaterialLibrary.get_triplanar_material("concrete", Color(0.96, 0.94, 0.90), 1.1)
		if slab_mat is StandardMaterial3D:
			slab_mat.emission_enabled = true
			slab_mat.emission = Color(0.42, 0.41, 0.39)
			slab_mat.emission_energy_multiplier = 0.82
		var wall_m := brick_mat if rng.randf() < 0.45 else stucco
		_add_box(root, Vector3(w + 0.6, 1.2, d + 0.6), Vector3(0.0, -0.15, 0.0), slab_mat)
		# Open L-shaped 3-story bombed Stalingrad apartment cutaway: BOTH front (+Z) AND right (+X) AND back-right (-Z/+X) blown open so sunlit concrete floor slabs & interior walls read from EVERY camera azimuth!
		_add_box(root, Vector3(w * 0.46, h, 0.52), Vector3(-w * 0.27, 0.4 + h * 0.5, -d * 0.5), wall_m)
		_add_box(root, Vector3(0.52, h * 0.96, d * 0.56), Vector3(-w * 0.5, 0.4 + h * 0.48, -d * 0.22), brick_mat)
		_add_box(root, Vector3(0.52, h * 0.55, d * 0.44), Vector3(-w * 0.5, 0.4 + h * 0.275, d * 0.28), brick_mat)
		# Low jagged ground-floor perimeter stubs framing the bombed cutaway without blocking ANY upper interior view!
		_add_box(root, Vector3(w * 0.48, h * 0.24, 0.48), Vector3(w * 0.24, 0.4 + h * 0.12, -d * 0.5), brick_mat)
		_add_box(root, Vector3(w * 0.36, h * 0.22, 0.48), Vector3(-w * 0.30, 0.4 + h * 0.11, d * 0.5), wall_m)
		# Bright sunlit plaster interior cross-walls dividing the bombed rooms across all 3 stories!
		_add_box(root, Vector3(0.36, h * 0.88, d * 0.82), Vector3(-w * 0.04, 0.4 + h * 0.44, -d * 0.06), stucco)
		_add_box(root, Vector3(w * 0.86, h * 0.64, 0.34), Vector3(-w * 0.04, 0.4 + h * 0.32, -d * 0.04), stucco)
		# Bold bright sunlit exposed concrete floor slabs on ALL 3 stories jutting clearly into view!
		_add_box(root, Vector3(w * 1.02, 0.42, d * 1.02), Vector3(0.0, 0.4 + h * 0.33, 0.0), slab_mat)
		_add_box(root, Vector3(w * 0.92, 0.42, d * 0.94), Vector3(-w * 0.04, 0.4 + h * 0.66, -d * 0.03), slab_mat)
		_add_box(root, Vector3(w * 0.58, 0.40, d * 0.66), Vector3(-w * 0.21, 0.4 + h * 0.95, -d * 0.17), slab_mat)
		for bi in range(4):
			_add_box(root, Vector3(w * 0.56, 0.22, 0.22), Vector3(w * 0.02, 0.4 + h * 0.96, -d * 0.34 + float(bi) * (d * 0.22)), steel_mat)
		# 3 floors of shattered windows with bright concrete sills on intact corner walls
		for fl in range(3):
			var fy := 0.4 + (float(fl) + 0.50) * (h / 3.0)
			for wi in range(2):
				var wx := lerpf(-w * 0.42, -w * 0.14, float(wi))
				_add_box(root, Vector3(1.18, 1.60, 0.62), Vector3(wx, fy, -d * 0.5), dark_win)
				_add_box(root, Vector3(1.38, 0.20, 0.72), Vector3(wx, fy - 0.84, -d * 0.5), slab_mat)
				_add_box(root, Vector3(1.38, 0.18, 0.72), Vector3(wx, fy + 0.84, -d * 0.5), slab_mat)
		# Sunlit multi-chunk brick & concrete rubble cascade pouring out of the bombed open corner
		for ri in range(6):
			_add_box(root, Vector3(rng.randf_range(1.6, 3.0), rng.randf_range(0.65, 1.65), rng.randf_range(1.4, 2.6)), Vector3(w * 0.34 + rng.randf_range(-1.4, 1.6), 0.52, rng.randf_range(-d * 0.15, d * 0.52)), brick_mat if ri % 2 == 0 else slab_mat)
	else:
		# Shelled 2-story CQB brick ruin (jagged stepped walls, shattered windows, charred beams & bright brick debris)
		w = rng.randf_range(8.6, 11.2)
		d = rng.randf_range(6.6, 8.4)
		var h := rng.randf_range(5.2, 6.6)
		_add_box(root, Vector3(w + 0.5, 1.0, d + 0.5), Vector3(0.0, -0.1, 0.0), conc_mat)
		_add_box(root, Vector3(w, h, 0.52), Vector3(0.0, 0.35 + h * 0.5, -d * 0.5), brick_mat)
		_add_box(root, Vector3(0.52, h * 0.86, d), Vector3(-w * 0.5, 0.35 + h * 0.43, 0.0), brick_mat)
		_add_box(root, Vector3(w * 0.55, h * 0.52, 0.52), Vector3(-w * 0.22, 0.35 + h * 0.26, d * 0.5), soot_mat)
		_add_box(root, Vector3(0.52, h * 0.42, d * 0.58), Vector3(w * 0.5, 0.35 + h * 0.21, -d * 0.20), soot_mat)
		# Shattered windows on intact brick walls + exposed steel girders + brick rubble heap
		for wi in range(3):
			var wx := lerpf(-w * 0.34, w * 0.34, float(wi) / 2.0)
			_add_box(root, Vector3(1.18, 1.45, 0.60), Vector3(wx, 0.35 + h * 0.36, -d * 0.5), dark_win)
			_add_box(root, Vector3(1.36, 0.16, 0.66), Vector3(wx, 0.35 + h * 0.36 - 0.78, -d * 0.5), conc_mat)
			_add_box(root, Vector3(1.18, 1.30, 0.60), Vector3(wx, 0.35 + h * 0.74, -d * 0.5), dark_win)
		for bi in range(3):
			_add_box(root, Vector3(w * 0.78, 0.20, 0.24), Vector3(-w * 0.08, 0.35 + h * 0.54 + float(bi) * 0.12, -d * 0.18 + float(bi) * 1.4), steel_mat)
		for ri in range(5):
			_add_box(root, Vector3(rng.randf_range(1.4, 2.8), rng.randf_range(0.55, 1.35), rng.randf_range(1.4, 2.6)), Vector3(rng.randf_range(-w * 0.25, w * 0.45), 0.48, rng.randf_range(-d * 0.15, d * 0.48)), brick_mat if ri % 2 == 0 else conc_mat)

	root.rotation.y = -float(entry["th"])
	var rbody := StaticBody3D.new()
	rbody.collision_layer = 1
	rbody.collision_mask = 0
	var rcs := CollisionShape3D.new()
	var rsh := BoxShape3D.new()
	rsh.size = Vector3(w, 5.5, d)
	rcs.shape = rsh
	rcs.position = Vector3(0.0, 2.75, 0.0)
	rbody.add_child(rcs)
	root.add_child(rbody)
	entry["half"] = Vector2(w * 0.5, d * 0.5) * sc
