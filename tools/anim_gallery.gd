extends SceneTree
## Renders soldier bodies for a visual check of the animation slice.
## godot --path . -s tools/anim_gallery.gd -- OUT.png MODE [yaw]
## MODE: poses (all poses, both sides), close (faces and kit up close), gait (walk cycle
## frames), ragdoll (falls by hit region), lod (the three detail levels side by side),
## crew (tank crews and officers), weapons (every weapon aimed)

const Model = preload("res://scripts/units/soldier_model.gd")

var _frames := 0
var _models: Array = []
var _out := "user://anim.png"
var _mode := "poses"
var _yaw := 20.0
var _cam: Camera3D
var _shot_at := 45
var _fall_at := 5


func _ground(_x: float, _z: float) -> float:
	return 0.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	if args.size() > 1:
		_mode = args[1]
	if args.size() > 2:
		_yaw = float(args[2])
	var f: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/factions.json"))
	var w: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/weapons.json"))
	var scene := Node3D.new()
	root.add_child(scene)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.6, 0.65)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.75, 0.78)
	env.environment.ambient_light_energy = 0.7
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	scene.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 150, 0)
	sun.shadow_enabled = true
	sun.light_energy = 1.2
	scene.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 40)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.32, 0.3, 0.22)
	ground.material_override = gm
	scene.add_child(ground)
	_cam = Camera3D.new()
	scene.add_child(_cam)
	_cam.fov = 30
	var ger: Dictionary = f["germany"]
	var sov: Dictionary = f["soviet"]
	match _mode:
		"hq":  # the Blender riflemen (run with --detail=2): poses, front and back
			var specs_hq := [
				[ger, "rifleman", "Kar98k", "rifle", "private", {"pose": "stand", "gun": "carry"}],
				[ger, "rifleman", "Kar98k", "rifle", "private", {"pose": "stand", "gun": "aim"}],
				[ger, "rifleman", "Kar98k", "rifle", "private", {"pose": "crouch", "gun": "aim"}],
				[ger, "rifleman", "Kar98k", "rifle", "private", {"pose": "kneel", "gun": "aim"}],
				[ger, "rifleman", "Kar98k", "rifle", "corporal", {"pose": "stand", "gun": "carry", "moving": true, "speed": 1.4}],
			]
			_place(scene, specs_hq, 1.15, 0.0)
			_cam.fov = 26
			_cam.transform = Transform3D(Basis(), Vector3(0.0, 1.5, -6.2)).looking_at(Vector3(0.0, 0.95, 0.0))
		"close":
			var specs := [
				[ger, "rifleman", "Kar98k", "rifle", "private", {"pose": "stand", "gun": "carry"}],
				[ger, "officer", "MP 40", "smg", "nco", {"pose": "stand", "gun": "aim"}],
				[sov, "rifleman", "Mosin-Nagant 91/30", "rifle", "private", {"pose": "stand", "gun": "aim"}],
				[sov, "officer", "SVT-40", "rifle", "nco", {"pose": "stand", "gun": "carry"}],
				[ger, "medic", "Luger P08", "pistol", "private", {"pose": "stand", "gun": "slung"}],
				[sov, "rifleman", "PPSh-41", "smg", "private", {"pose": "stand", "gun": "carry", "shout": true}],
			]
			_place(scene, specs, 1.1, 0.0)
			_cam.fov = 22
			_cam.transform = Transform3D(Basis(), Vector3(0.0, 1.55, -4.6)).looking_at(Vector3(0.0, 1.2, 0.0))
		"kar":
			# The Kar98k up close: carried, aimed, slung (for the Blender model; add --detail=2).
			var specsk := [
				[ger, "rifleman", "Kar98k", "rifle", "private", {"pose": "stand", "gun": "carry"}],
				[ger, "rifleman", "Kar98k", "rifle", "private", {"pose": "stand", "gun": "aim"}],
				[ger, "sniper", "Kar98k ZF39", "rifle", "corporal", {"pose": "kneel", "gun": "aim"}],
			]
			_place(scene, specsk, 1.0, _yaw)
			_cam.fov = 20
			_cam.transform = Transform3D(Basis(), Vector3(-1.2, 1.5, -3.4)).looking_at(Vector3(0.0, 1.15, 0.0))
		"face":
			var specs2 := [
				[ger, "rifleman", "Kar98k", "rifle", "private", {"pose": "stand", "gun": "carry"}],
				[sov, "rifleman", "Mosin-Nagant 91/30", "rifle", "private", {"pose": "stand", "gun": "carry", "shout": true}],
				[sov, "crew", "TT-33", "pistol", "officer", {"pose": "stand", "gun": "slung"}],
				[ger, "crew", "Luger P08", "pistol", "corporal", {"pose": "stand", "gun": "slung"}],
			]
			_place(scene, specs2, 0.55, 0.0)
			_cam.fov = 18
			_cam.transform = Transform3D(Basis(), Vector3(0.0, 1.7, -2.3)).looking_at(Vector3(0.0, 1.55, 0.0))
		"weapons":
			var names := ["Kar98k", "Mosin-Nagant 91/30", "SVT-40", "MP 40", "PPSh-41", "MG 34", "DP-28", "Luger P08", "Kar98k ZF39"]
			var specs3 := []
			for n in names:
				var t := "rifle"
				for k in w:
					if w[k]["name"] == n:
						t = w[k]["type"]
				specs3.append([sov if n in ["Mosin-Nagant 91/30", "SVT-40", "PPSh-41", "DP-28"] else ger, "rifleman", n, t, "private", {"pose": "stand", "gun": "aim"}])
			_place(scene, specs3, 1.1, 90.0)
			_cam.transform = Transform3D(Basis(), Vector3(0.0, 1.6, -9.5)).looking_at(Vector3(0.0, 1.2, 0.0))
		"gait":
			var specs4 := []
			var speeds := [1.0, 1.0, 1.0, 3.6, 3.6, 3.6, 1.9, 0.6]
			var poses := ["stand", "stand", "stand", "stand", "stand", "stand", "crouch", "prone"]
			for i in range(speeds.size()):
				specs4.append([ger if i % 2 == 0 else sov, "rifleman", "Kar98k" if i % 2 == 0 else "Mosin-Nagant 91/30", "rifle", "private",
					{"pose": poses[i], "gun": "carry", "moving": true, "speed": speeds[i], "_phase": i * 0.8}])
			_place(scene, specs4, 1.3, 90.0)
			_cam.transform = Transform3D(Basis(), Vector3(0.0, 1.6, -11.0)).looking_at(Vector3(0.0, 0.9, 0.0))
		"ragdoll":
			var regions := ["torso", "head", "leg_l", "arm_r", "blast", "torso"]
			var specs5 := []
			for i in range(regions.size()):
				specs5.append([ger if i % 2 == 0 else sov, "rifleman", "Kar98k", "rifle", "private", {"pose": "stand", "gun": "aim", "_fall": regions[i]}])
			_place(scene, specs5, 2.2, 0.0)
			_shot_at = 75
			_cam.transform = Transform3D(Basis(), Vector3(0.0, 6.0, -9.0)).looking_at(Vector3(0.0, 0.3, 0.5))
		"lod":
			var specs6 := []
			for i in range(3):
				specs6.append([ger, "rifleman", "Kar98k", "rifle", "private", {"pose": "stand", "gun": "carry", "_lod": i}])
				specs6.append([sov, "rifleman", "Mosin-Nagant 91/30", "rifle", "private", {"pose": "stand", "gun": "carry", "_lod": i}])
			_place(scene, specs6, 0.9, 0.0)
			_cam.fov = 24
			_cam.transform = Transform3D(Basis(), Vector3(0.0, 1.5, -6.0)).looking_at(Vector3(0.0, 1.0, 0.0))
		_:
			var poses2 := [
				{"pose": "stand", "gun": "carry"}, {"pose": "stand", "gun": "aim"},
				{"pose": "stand", "gun": "carry", "moving": true, "speed": 3.6},
				{"pose": "crouch", "gun": "aim"}, {"pose": "crouch", "gun": "carry", "moving": true, "speed": 1.9},
				{"pose": "treat", "gun": "slung"}, {"pose": "prone", "gun": "aim"},
				{"pose": "throw", "throw_t": 0.6}, {"pose": "drag", "moving": true, "speed": 1.3},
				{"pose": "down", "wound": "torso"}, {"pose": "surrender"},
				{"pose": "stand", "gun": "aim", "reload_t": 0.3}, {"pose": "stand", "gun": "carry", "panic": true, "moving": true, "speed": 3.9},
			]
			var specs7 := []
			var first := 0
			var last := poses2.size()
			if _mode == "poses_a":
				last = 7
			elif _mode == "poses_b":
				first = 7
			for row in range(2):
				for i in range(first, last):
					var fac: Dictionary = ger if row == 0 else sov
					var wn := "Kar98k" if row == 0 else "Mosin-Nagant 91/30"
					var wt := "rifle"
					if i == 1:
						wn = "MP 40" if row == 0 else "PPSh-41"
						wt = "smg"
					if i == 6:
						wn = "MG 34" if row == 0 else "DP-28"
						wt = "mg"
					var p: Dictionary = poses2[i].duplicate()
					p["_row"] = row
					specs7.append([fac, "medic" if i == 5 else "rifleman", wn, wt, "private", p])
			_place(scene, specs7, 1.6, 0.0)
			if _mode == "poses":
				_cam.transform = Transform3D(Basis(), Vector3(0.0, 7.0, -16.0)).looking_at(Vector3(0.0, 0.5, 1.2))
			else:
				_cam.transform = Transform3D(Basis(), Vector3(0.0, 4.2, -9.5)).looking_at(Vector3(0.0, 0.5, 1.3))


func _place(scene: Node3D, specs: Array, spacing: float, yaw_add: float) -> void:
	var rows := 1
	var per_row := specs.size()
	for s in specs:
		if (s[5] as Dictionary).has("_row"):
			rows = 2
			per_row = specs.size() / 2
	for i in range(specs.size()):
		var sp: Array = specs[i]
		var m = Model.new()
		scene.add_child(m)
		var p: Dictionary = sp[5]
		var col := i % per_row
		var row: int = p.get("_row", 0)
		m.position = Vector3((col - (per_row - 1) / 2.0) * spacing, 0.0, row * 3.0)
		m.build(sp[0], sp[3], sp[1], {"weapon_name": sp[2], "rank": sp[4], "seed": 17 + i * 31})
		m.rotation.y = deg_to_rad(_yaw + yaw_add)
		m.height_fn = Callable(self, "_ground")
		if p.has("_phase"):
			m._phase = float(p["_phase"])
		if p.has("_lod"):
			m.lod = int(p["_lod"])
			for k in range(3):
				m.meshes[k].visible = k == m.lod
		_models.append([m, p])


func _process(_delta: float) -> bool:
	_frames += 1
	for mp in _models:
		var m = mp[0]
		var p: Dictionary = mp[1]
		if p.has("_fall") and _frames == _fall_at:
			var r: String = p["_fall"]
			var dir: Vector3 = m.global_transform.basis * Vector3(0, 0, 1)
			if r == "blast":
				m.fall("torso", dir, 0.8, true)
			else:
				m.fall(r, dir, 0.0, true)
		if p.get("shout", false):
			m.shout(1.0)
		if p.has("_lod"):
			m._acc_dt = 0.0
			var lod_keep: int = p["_lod"]
			m._pose(p, 1.0 / 30.0)
			m._blend(1.0 / 30.0, p)
			m.lod = lod_keep
			m._finish(1.0 / 30.0, p, false)
		elif not m.is_ragdoll():
			m.animate(1.0 / 30.0, p)
			if p.has("_lod"):
				pass
	if _frames == _shot_at:
		var img := root.get_viewport().get_texture().get_image()
		img.save_png(_out)
		print("saved ", _out)
		return true
	return false
