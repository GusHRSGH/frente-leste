extends SceneTree
## One row per act, eight moments of it from left to right, on the real soldier with the real weapon.
## die_back, die_front, die_run and die_low show a death.
## godot --path . -s tools/act_gallery.gd -- OUT.png ACT,ACT,... [yaw] [weapon]
const Model = preload("res://scripts/units/soldier_model.gd")
const COLS := 8
var _men: Array = []
var _out := ""
var _n := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0]
	Engine.max_fps = 60
	var acts: PackedStringArray = args[1].split(",")
	var yaw := float(args[2]) if args.size() > 2 else 60.0
	var gun: String = args[3] if args.size() > 3 else "Kar98k"
	var f: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/factions.json"))
	var scene := Node3D.new()
	root.add_child(scene)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.64, 0.68)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.9, 0.9, 0.92)
	env.environment.ambient_light_energy = 1.3
	scene.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 160, 0)
	sun.light_energy = 1.6
	scene.add_child(sun)
	var cam := Camera3D.new()
	scene.add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	var rows := acts.size()
	var rh := 1.25
	root.size = Vector2i(1600, 210 * rows)
	cam.size = rh * rows
	var pm := PlaneMesh.new()
	pm.size = Vector2(12, 0.9)
	for r in range(rows):
		var fl := MeshInstance3D.new()
		fl.mesh = pm
		fl.position = Vector3(0, -r * rh, 0)
		scene.add_child(fl)
		var lb := Label3D.new()
		lb.text = acts[r]
		lb.pixel_size = 0.0035
		lb.modulate = Color.BLACK
		lb.outline_size = 0
		lb.position = Vector3(-4.2, -r * rh + 1.05, 1.5)
		scene.add_child(lb)
		for c in range(COLS):
			var m := Model.new()
			scene.add_child(m)
			m.height_fn = func(_x, _z): return -r * rh
			m.position = Vector3((c - (COLS - 1) * 0.5) * 1.15, -r * rh, 0)
			m.rotation_degrees.y = yaw
			m.build(f["germany"], "smg" if gun.begins_with("MP") else "rifle", "rifleman", {"weapon_name": gun, "seed": 5})
			_men.append([m, acts[r], c / float(COLS - 1)])
	cam.look_at_from_position(Vector3(0, -(rows - 1) * rh * 0.5 + 2.4, 10), Vector3(0, -(rows - 1) * rh * 0.5 + 0.45, 0))


func _process(_d: float) -> bool:
	_n += 1
	for e in _men:
		if not is_instance_valid(e[0]):
			continue
		if e[1].begins_with("die"):
			var start := 170 - int(e[2] * 150.0)  # each man further to the right was hit earlier
			if _n < start:
				var run: bool = e[1] == "die_run"
				e[0].animate(1.0 / 60.0, {"pose": "crouch" if e[1] == "die_low" else "stand", "gun": "carry", "moving": run, "speed": 3.0 if run else 0.0})
			elif _n == start:
				var b: Basis = e[0].global_transform.basis.orthonormalized()
				e[0].fall("torso", b.z if e[1] != "die_front" else -b.z, 0.0, true, -b.z * 2.5 if e[1] == "die_run" else Vector3.ZERO)
			continue
		if e[1].begins_with("tie_"):
			e[0].set_band(e[1].substr(4), smoothstep(0.12, 0.50, e[2]))
		e[0].animate(0.05, {"pose": "crouch" if e[1].contains("cover") else "stand", "gun": "carry", "moving": false, "act": e[1], "act_t": e[2], "reload_t": e[2], "edge": 0.5})
	if _n == (170 if _men[0][1].begins_with("die") else 25):
		root.get_texture().get_image().save_png(_out)
		quit()
	return false
