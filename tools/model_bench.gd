extends SceneTree
## Times the soldier body: building N models and animating them.
## godot --headless --path . -s tools/model_bench.gd -- [N] [camera distance]

const Model = preload("res://scripts/units/soldier_model.gd")
const BodyMesh = preload("res://scripts/units/body_mesh.gd")

var _models: Array = []
var _frames := 0
var _t_anim := 0


func _g(_x: float, _z: float) -> float:
	return 0.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var n := int(args[0]) if args.size() > 0 else 200
	var cam_d := float(args[1]) if args.size() > 1 else 40.0
	var f: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/factions.json"))
	var w: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/weapons.json"))
	var scene := Node3D.new()
	root.add_child(scene)
	var cam := Camera3D.new()
	scene.add_child(cam)
	cam.look_at_from_position(Vector3(0, cam_d * 0.6, cam_d), Vector3.ZERO)
	var fids: Array = f.keys().filter(func(k): return f[k] is Dictionary and f[k].has("display"))
	var roles: Array = ["rifleman", "rifleman", "rifleman", "mg", "assistant", "officer", "medic", "sniper"]
	if args.size() > 2:
		roles = [args[2]]
	var wkeys: Array = w.keys().filter(func(k): return w[k] is Dictionary)
	var t0 := Time.get_ticks_usec()
	for i in range(n):
		var fac: Dictionary = f[fids[i % fids.size()]]
		var wd: Dictionary = w[wkeys[i % wkeys.size()]]
		var m = Model.new()
		m.height_fn = Callable(self, "_g")
		scene.add_child(m)
		m.position = Vector3((i % 20) * 2.0 - 20.0, 0, (i / 20) * 2.0 - 10.0)
		m.build(fac, String(wd.get("type", "rifle")), roles[i % roles.size()], {"weapon_name": String(wd.get("name", "")), "seed": i})
		_models.append(m)
	var t1 := Time.get_ticks_usec()
	print("build %d models: %.1f ms (%.2f ms each)" % [n, (t1 - t0) / 1000.0, (t1 - t0) / 1000.0 / n])


func _physics_process(_delta: float) -> bool:
	_frames += 1
	var t0 := Time.get_ticks_usec()
	for i in range(_models.size()):
		var m = _models[i]
		var p := {"pose": ["stand", "crouch", "prone", "kneel"][i % 4], "gun": "aim" if i % 3 == 0 else "carry",
			"moving": i % 2 == 0, "speed": 1.5}
		m.animate(1.0 / 30.0, p)
	_t_anim += Time.get_ticks_usec() - t0
	if _frames == 30:
		for i in range(0, _models.size(), 4):
			_models[i].fall("torso", Vector3(1, 0, 0), 0.0, true)
	if _frames >= 150:
		print("animate %d models: %.2f ms per frame" % [_models.size(), _t_anim / 1000.0 / _frames])
		return true
	return false
