extends SceneTree
## Renders every soldier pose side by side for a visual check.
## xvfb-run godot --path . --rendering-driver opengl3 -s tools/pose_gallery.gd -- OUT.png [yaw]

const Model = preload("res://scripts/units/soldier_model.gd")

var _frames := 0
var _models: Array = []
var _poses := [
	{"pose": "stand", "gun": "carry"}, {"pose": "stand", "gun": "aim"},
	{"pose": "stand", "gun": "carry", "moving": true, "speed": 3.6},
	{"pose": "crouch", "gun": "aim"}, {"pose": "crouch", "gun": "carry", "moving": true, "speed": 1.9},
	{"pose": "kneel", "gun": "slung"}, {"pose": "prone", "gun": "aim"},
	{"pose": "throw", "throw_t": 0.3}, {"pose": "drag", "moving": true, "speed": 1.3},
	{"pose": "down"}, {"pose": "surrender"},
]
var _out := "user://poses.png"
var _yaw := 35.0
var _cam_x := 0.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	if args.size() > 1:
		_yaw = float(args[1])
	if args.size() > 2:
		_cam_x = float(args[2])
	var f: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/factions.json"))
	var scene := Node3D.new()
	root.add_child(scene)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.5, 0.52, 0.55)
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.7)
	env.environment.ambient_light_energy = 0.6
	scene.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.shadow_enabled = true
	scene.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 20)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.25, 0.22, 0.17)
	ground.material_override = gm
	scene.add_child(ground)
	for row in range(2):
		var fac: Dictionary = f["germany" if row == 0 else "soviet"]
		for i in range(_poses.size()):
			var m = Model.new()
			scene.add_child(m)
			var p: Dictionary = _poses[i]
			var wt := "rifle"
			if i == 1 and row == 1:
				wt = "smg"
			if i == 3:
				wt = "mg"
			m.build(fac, wt, "medic" if i == 5 else ("sniper" if i == 6 else "rifleman"))
			m.position = Vector3((i - _poses.size() / 2.0) * 2.2, 0.0, row * 3.2)
			m.rotation.y = deg_to_rad(_yaw)
			_models.append([m, p])
	var cam := Camera3D.new()
	scene.add_child(cam)
	cam.fov = 30
	cam.transform = Transform3D(Basis(), Vector3(_cam_x, 4.0, 9.0)).looking_at(Vector3(_cam_x, 0.7, 1.6))


func _process(delta: float) -> bool:
	for mp in _models:
		mp[0].animate(1.0 / 30.0, mp[1])
	_frames += 1
	if _frames == 40:
		var img := root.get_viewport().get_texture().get_image()
		img.save_png(_out)
		print("saved ", _out)
		return true
	return false
