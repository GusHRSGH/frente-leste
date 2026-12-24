extends SceneTree
## Renders tank models for a visual check (tracks, suspension, variants).
## godot --path . -s tools/tank_gallery.gd -- OUT.png KINDS VIEW [speed] [--detail=N]
## KINDS: comma list of data/vehicles.json ids. VIEW: three_q, side, front, rear, top, close, track.
## speed > 0 drives them over bumpy ground for a couple of seconds before the shot.

const TankModel = preload("res://scripts/vehicles/tank_model.gd")

var _frames := 0
var _out := "user://tanks.png"
var _view := "three_q"
var _speed := 0.0
var _tanks: Array = []
var _cam: Camera3D
var _shot_at := 40
var _cam_off := Vector3.INF


func _ground(p: Vector3) -> float:
	if _speed <= 0.0:
		return 0.0
	return sin(p.z * 0.9) * 0.12 + sin(p.z * 2.3 + p.x) * 0.05


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var kinds := ["t34", "t34_40"]
	if args.size() > 0:
		_out = args[0]
	if args.size() > 1:
		kinds = args[1].split(",")
	if args.size() > 2:
		_view = args[2]
	if "--hatch" in args:
		_shot_at = 75
	if args.size() > 3 and not args[3].begins_with("--"):
		_speed = float(args[3])
	if _speed > 0.0:
		_shot_at = 75
	var vd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/vehicles.json"))
	var f: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/factions.json"))
	var scene := Node3D.new()
	root.add_child(scene)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.58, 0.63, 0.68)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.75, 0.78)
	env.environment.ambient_light_energy = 0.65
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	scene.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 140, 0)
	sun.shadow_enabled = true
	sun.light_energy = 1.25
	scene.add_child(sun)
	# Ground that matches _ground().
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 120
	var size := 60.0
	for j in n:
		for i in n:
			var q: Array = []
			for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var x := -size * 0.5 + (i + c.x) * size / n
				var z := -size * 0.5 + (j + c.y) * size / n
				q.append(Vector3(x, _ground(Vector3(x, 0, z)), z))
			st.add_vertex(q[0]); st.add_vertex(q[1]); st.add_vertex(q[2])
			st.add_vertex(q[3]); st.add_vertex(q[4]); st.add_vertex(q[5])
	st.generate_normals()
	var ground := MeshInstance3D.new()
	ground.mesh = st.commit()
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.33, 0.31, 0.22)
	ground.material_override = gm
	scene.add_child(ground)
	var gap := 6.5
	for i in kinds.size():
		var k: String = kinds[i]
		if not vd.has(k):
			push_error("no vehicle " + k)
			continue
		var holder := Node3D.new()
		holder.position = Vector3((i - (kinds.size() - 1) * 0.5) * gap, 0.0, 0.0)
		scene.add_child(holder)
		var m = TankModel.new()
		m.height_fn = _ground
		holder.add_child(m)
		var fac: Dictionary = f["soviet"] if k.begins_with("t") or k.begins_with("bt") or k.begins_with("kv") else f["germany"]
		m.build(vd[k], fac, 210 + i)
		m.set_hatch_open("--hatch" in args)
		var yaw := 0.25 if i % 2 == 0 else -0.2
		for a in args:
			if a.begins_with("--aim="):  # turret turned by this much, radians
				yaw = float(a.get_slice("=", 1))
		m.set_aim(yaw, 0.03)
		if "--burnt" in args:
			m.scorch(0.85)
		_tanks.append([m, holder])
	_cam = Camera3D.new()
	scene.add_child(_cam)
	var span := maxf(1.0, kinds.size()) * gap
	match _view:
		"side":
			_cam.fov = 30
			_cam.transform = Transform3D(Basis(), Vector3(span * 0.9 + 9.0, 2.2, 0.0)).looking_at(Vector3(0, 1.0, 0))
		"front":
			_cam.fov = 30
			_cam.transform = Transform3D(Basis(), Vector3(0.0, 2.0, -(span + 9.0))).looking_at(Vector3(0, 1.1, 0))
		"rear":
			_cam.fov = 30
			_cam.transform = Transform3D(Basis(), Vector3(0.0, 2.6, span + 9.0)).looking_at(Vector3(0, 1.1, 0))
		"top":
			_cam.fov = 35
			_cam.transform = Transform3D(Basis(), Vector3(0.0, span + 12.0, 0.01)).looking_at(Vector3(0, 0, 0))
		"close":
			_cam.fov = 38
			var p0: Vector3 = _tanks[0][1].position
			_cam.transform = Transform3D(Basis(), p0 + Vector3(-4.0, 3.0, -5.2)).looking_at(p0 + Vector3(0, 0.95, 0.0))
		"track":
			_cam.fov = 30
			var p1: Vector3 = _tanks[0][1].position
			_cam.transform = Transform3D(Basis(), p1 + Vector3(-5.5, 1.1, -0.5)).looking_at(p1 + Vector3(-1.2, 0.6, 0.0))
		_:
			_cam.fov = 32
			_cam.transform = Transform3D(Basis(), Vector3(-span * 0.55 - 6.0, 4.5, -span * 0.5 - 7.0)).looking_at(Vector3(0, 1.0, 0))
	for a: String in args:
		if a.begins_with("--fov="):
			_cam.fov = float(a.substr(6))


func _process(delta: float) -> bool:
	_frames += 1
	var dt := 1.0 / 30.0
	for t in _tanks:
		var holder: Node3D = t[1]
		if _speed > 0.0 and _frames < _shot_at - 8:
			holder.position.z -= _speed * dt
			# Sit the hull on the mean ground like the game does.
			var pz := holder.position
			var hf := _ground(pz + Vector3(0, 0, -2.4))
			var hr := _ground(pz + Vector3(0, 0, 2.4))
			holder.position.y = (hf + hr) * 0.5
			holder.rotation.x = atan2(hf - hr, 4.8)
		var spd := _speed if _frames < _shot_at - 8 else 0.0
		t[0].tick(dt, spd)
	if _cam_off == Vector3.INF:
		_cam_off = _cam.position - _tanks[0][1].position
	_cam.position = _tanks[0][1].position + _cam_off
	if _frames == _shot_at:
		var img := root.get_viewport().get_texture().get_image()
		img.save_png(_out)
		print("saved ", _out)
		return true
	return false
