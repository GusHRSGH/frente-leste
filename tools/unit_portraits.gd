extends SceneTree
## First half of the vehicle, gun and aircraft cards: the very model that fights, photographed from low in front
## in a dark room. tools/card_paint.py then paints these over in the manner of the men's portraits.
##   G --path . --resolution 1024x1024 -s res://tools/unit_portraits.gd -- raw/cards [ids,separated,by,commas]
## Writes <folder>/<card>.png for every vehicle, gun and aircraft that has a card made by card_paint.py.
const HAVE := "res://assets/ui/unit_portraits/"
const TankModel := preload("res://scripts/vehicles/tank_model.gd")
const FieldGun := preload("res://scripts/vehicles/field_gun.gd")
const BodyMesh := preload("res://scripts/units/body_mesh.gd")
const SoldierModel := preload("res://scripts/units/soldier_model.gd")
const PLANES := {"support_stuka": "ju87_stuka", "support_il2": "il2_sturmovik"}

var cam: Camera3D
var only: PackedStringArray
var out := ""


func _initialize() -> void:
	go()


func _lamp(rot: Vector3, energy: float, col: Color, shadow := false) -> void:
	var l := DirectionalLight3D.new()
	l.rotation_degrees = rot
	l.light_energy = energy
	l.light_color = col
	l.shadow_enabled = shadow
	l.directional_shadow_max_distance = 60.0
	root.add_child(l)


## Every corner of what is seen, so that the picture is filled the same by a jeep and a Tiger.
func _corners(n: Node, into: PackedVector3Array) -> void:
	if n is MeshInstance3D and n.is_visible_in_tree() and n.mesh != null:
		var bb: AABB = n.get_aabb()
		var wide: float = maxf(bb.size.x, bb.size.z) * n.global_basis.get_scale().x
		if not (bb.size.y * n.global_basis.get_scale().y > 0.8 and wide < 0.12):  # not the aerials
			for i in 8:
				into.append(n.global_transform * bb.get_endpoint(i))
	elif n is MultiMeshInstance3D and n.is_visible_in_tree() and n.multimesh != null:
		var bb: AABB = n.get_aabb()
		for i in 8:
			into.append(n.global_transform * bb.get_endpoint(i))
	for c in n.get_children():
		_corners(c, into)


func _shoot(thing: Node3D, id: String, way: Vector3, fill: float) -> void:
	for i in 10:
		await process_frame
	for man in thing.find_children("*", "Node3D", true, false):
		if man is SoldierModel:
			man.visible = false
	var pts := PackedVector3Array()
	_corners(thing, pts)
	var mid := Vector3.ZERO
	for p in pts:
		mid += p / pts.size()
	way = way.normalized()
	# Step back until everything is in, then put it in the middle.
	var far := 30.0
	for turn in 6:
		cam.look_at_from_position(mid + way * far, mid)
		cam.make_current()
		var lo := Vector2.INF
		var hi := -Vector2.INF
		for p in pts:
			var q := cam.unproject_position(p) / Vector2(root.size)
			lo = lo.min(q)
			hi = hi.max(q)
		var c := (lo + hi) * 0.5 - Vector2(0.5, 0.53)
		var span := 2.0 * far * tan(deg_to_rad(cam.fov * 0.5))
		mid += cam.global_basis.x * c.x * span - cam.global_basis.y * c.y * span
		far *= maxf(hi.x - lo.x, (hi.y - lo.y) * 1.1) / fill
	cam.look_at_from_position(mid + way * far, mid)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://" + out + "/" + id + ".png"))
	print("shot ", id)
	thing.queue_free()
	await process_frame


## The paint of an aircraft, as air.gd mixes it (that script needs the whole game to be loaded).
func _skin(model: String) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = TankModel.PAINT_SHADER
	for p: String in ["col", "nrm", "orm"]:
		mat.set_shader_parameter(p, load("res://assets/models/vehicles/%s_%s.webp" % [model, p]))
	mat.set_shader_parameter("dust", 0.0)
	mat.set_shader_parameter("tint", Vector3.ONE)
	BodyMesh.add_filled(mat)
	return mat


## One tube, rod or wheel between two points.
func _bar(on: Node3D, a: Vector3, z: Vector3, r: float, col: Color, r2 := -1.0) -> void:
	var m := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r if r2 < 0.0 else r2
	c.bottom_radius = r
	c.height = a.distance_to(z)
	c.radial_segments = 28
	m.mesh = c
	_dye(m, col)
	on.add_child(m)
	var up := (z - a).normalized()
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.UP).normalized()
	m.transform = Transform3D(Basis(side, up, side.cross(up)), (a + z) * 0.5)


func _plate(on: Node3D, at: Vector3, size: Vector3, col: Color, tilt := 0.0) -> void:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	m.mesh = bm
	_dye(m, col)
	m.position = at
	m.rotation.x = tilt
	on.add_child(m)


func _dye(m: MeshInstance3D, col: Color) -> void:
	var sm := StandardMaterial3D.new()
	sm.albedo_color = col
	sm.roughness = 0.6
	m.material_override = sm


func _wheel(on: Node3D, x: float, y: float, z: float, r: float, wide: float, col: Color, tyre: Color) -> void:
	var m := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.outer_radius = r
	tm.inner_radius = r * 0.72
	m.mesh = tm
	_dye(m, tyre)
	m.rotation.z = PI * 0.5
	m.position = Vector3(x, y, z)
	on.add_child(m)
	_bar(on, Vector3(x - wide, y, z), Vector3(x + wide, y, z), r * 0.18, col)
	for i in 8:
		var a := TAU * i / 8
		_bar(on, Vector3(x, y, z), Vector3(x, y + sin(a) * r * 0.8, z + cos(a) * r * 0.8), r * 0.05, col)


## Moulds for the painter of the two whose own models are too plain to paint: real measures, front to -z.
func _maxim() -> Node3D:
	var n := Node3D.new()
	var g := Color(0.23, 0.26, 0.15)
	var s := Color(0.10, 0.10, 0.10)
	_bar(n, Vector3(0, 0.44, 0.06), Vector3(0, 0.44, -0.66), 0.055, g)  # the water jacket and its ribs
	for i in 17:
		_bar(n, Vector3(0, 0.44, -0.04 - i * 0.036), Vector3(0, 0.44, -0.055 - i * 0.036), 0.061, g)
	_bar(n, Vector3(0, 0.44, -0.66), Vector3(0, 0.44, -0.76), 0.030, s, 0.042)
	_plate(n, Vector3(0, 0.44, 0.22), Vector3(0.10, 0.19, 0.34), g)
	_bar(n, Vector3(-0.05, 0.47, 0.42), Vector3(-0.05, 0.36, 0.44), 0.014, Color(0.25, 0.14, 0.07))
	_bar(n, Vector3(0.05, 0.47, 0.42), Vector3(0.05, 0.36, 0.44), 0.014, Color(0.25, 0.14, 0.07))
	_plate(n, Vector3(-0.155, 0.48, 0.02), Vector3(0.20, 0.40, 0.008), g, -0.1)  # shield, slotted for the jacket
	_plate(n, Vector3(0.155, 0.48, 0.02), Vector3(0.20, 0.40, 0.008), g, -0.1)
	_plate(n, Vector3(0, 0.63, 0.0), Vector3(0.12, 0.10, 0.008), g, -0.1)
	_bar(n, Vector3(0, 0.38, 0.14), Vector3(0, 0.20, 0.10), 0.05, g, 0.09)
	_plate(n, Vector3(0, 0.185, 0.12), Vector3(0.26, 0.03, 0.36), g)
	_bar(n, Vector3(-0.25, 0.16, 0.0), Vector3(0.25, 0.16, 0.0), 0.018, s)
	_wheel(n, -0.25, 0.16, 0.0, 0.16, 0.03, g, s)
	_wheel(n, 0.25, 0.16, 0.0, 0.16, 0.03, g, s)
	for x in [-0.11, 0.11]:
		_bar(n, Vector3(x, 0.18, 0.28), Vector3(x, 0.05, 0.80), 0.016, g)
	_bar(n, Vector3(-0.11, 0.05, 0.80), Vector3(0.11, 0.05, 0.80), 0.016, g)
	_plate(n, Vector3(0.24, 0.09, 0.42), Vector3(0.10, 0.18, 0.30), g)  # the belt and its box
	_plate(n, Vector3(0.12, 0.42, 0.18), Vector3(0.20, 0.012, 0.07), Color(0.42, 0.38, 0.28))
	return n


func _nebelwerfer() -> Node3D:
	var n := Node3D.new()
	var g := Color(0.24, 0.26, 0.28)
	var s := Color(0.05, 0.05, 0.05)
	var way := Vector3(0, 0.50, -0.866)
	var up := Vector3(0, 0.866, 0.50)
	var hub := Vector3(0, 0.95, 0.0)
	for i in 6:
		var a := TAU * i / 6 + PI / 6
		var c := hub + (Vector3.RIGHT * cos(a) + up * sin(a)) * 0.20
		_bar(n, c - way * 0.62, c + way * 0.68, 0.092, g)
		_bar(n, c + way * 0.682, c + way * 0.684, 0.078, s)  # open mouths
	for d in [-0.45, 0.05, 0.55]:
		_bar(n, hub + way * (d - 0.02), hub + way * (d + 0.02), 0.30, g)
	_plate(n, Vector3(0, 0.55, 0.05), Vector3(0.46, 0.34, 0.24), g)
	_bar(n, Vector3(-0.62, 0.36, 0), Vector3(0.62, 0.36, 0), 0.05, g)
	_wheel(n, -0.62, 0.36, 0, 0.36, 0.07, g, s)
	_wheel(n, 0.62, 0.36, 0, 0.36, 0.07, g, s)
	for x in [-1.0, 1.0]:
		_bar(n, Vector3(x * 0.15, 0.36, 0.05), Vector3(x * 0.85, 0.06, 1.75), 0.045, g)
	return n


func _wanted(id: String, card: String) -> bool:
	return (only.is_empty() or only.has(id)) and FileAccess.file_exists(HAVE + card + ".jpg")


func go() -> void:
	await process_frame
	var vehicles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/vehicles.json"))
	var guns: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/field_guns.json"))
	var factions: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/factions.json"))
	var args := OS.get_cmdline_user_args()
	out = args[0]
	if args.size() > 1:
		only = args[1].split(",")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + out))
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.01, 0.011, 0.013)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.7, 0.76, 0.85)
	e.ambient_light_energy = 0.22
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.ssao_enabled = true
	we.environment = e
	root.add_child(we)
	root.msaa_3d = Viewport.MSAA_8X
	BodyMesh.set_fill_light(e.ambient_light_color, 0.22)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.02, 0.02, 0.019)
	sm.roughness = 1.0
	sm.metallic_specular = 0.0
	pm.material = sm
	ground.mesh = pm
	root.add_child(ground)
	_lamp(Vector3(-52, 118, 0), 0.95, Color(1.0, 0.95, 0.88), true)  # high over his front
	_lamp(Vector3(-20, -60, 0), 0.35, Color(0.62, 0.74, 0.95))  # cold edge from behind
	cam = Camera3D.new()
	cam.fov = 15.0
	cam.near = 0.2
	root.add_child(cam)
	var low := Vector3(0.80, 0.15, -0.66)
	for id in vehicles:
		var def = vehicles[id]
		if not def is Dictionary or not def.has("gear"):
			continue
		for side in ["de", "su"]:
			if _wanted(id, side + "_" + id):
				var tm = TankModel.new()
				tm.height_fn = func(_p: Vector3) -> float: return 0.0
				root.add_child(tm)
				tm.build(def, factions["germany" if side == "de" else "soviet"], 214)
				tm.tick(0.05, 0.0)
				await _shoot(tm, side + "_" + id, low, 0.94)
	for id in guns:
		for side in ["de", "su"]:
			if guns[id] is Dictionary and _wanted(id, side + "_" + id):
				var g = FieldGun.new()
				g.kind = id
				g.def = guns[id]
				root.add_child(g)
				g._build_visuals()
				await _shoot(g, side + "_" + id, low, 0.94)
	for card in {"maxim_mould": 1, "support_nebelwerfer": 1}:
		if only.is_empty() or only.has(card):
			var mould := _maxim() if card == "maxim_mould" else _nebelwerfer()
			root.add_child(mould)
			await _shoot(mould, card, low, 0.86)
	ground.visible = false
	for card in PLANES:
		if _wanted(PLANES[card], card):
			var plane: Node3D = load("res://assets/models/vehicles/%s.glb" % PLANES[card]).instantiate()
			root.add_child(plane)
			plane.rotation_degrees = Vector3(-14, 0, 16)
			for m: MeshInstance3D in plane.find_children("*", "MeshInstance3D", true, false):
				if m.name == "Glass":
					continue
				m.material_override = _skin(PLANES[card])
				m.visible = not str(m.name).begins_with("Prop")
			await _shoot(plane, card, Vector3(0.72, 0.10, -0.75), 1.25)
	quit()
