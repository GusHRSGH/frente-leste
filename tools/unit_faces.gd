extends SceneTree
## Portraits for the squad cards of the battle screen, taken of the soldiers the game really fields.
## G --path . -s tools/unit_faces.gd -- assets/ui/unit_icons --detail=2   (then --import)
## Writes face_<de|su>_<rifle|smg|mg|sniper|at|mortar|medic>.png

const Man3D = preload("res://scripts/units/soldier_model.gd")
const MEN := [["rifle", "kar98k", "mosin", "rifleman"], ["smg", "mp40", "ppsh41", "nco"], ["mg", "mg34", "dp28", "mg"],
	["sniper", "kar98k_zf", "mosin_pu", "sniper"], ["at", "pzb39", "ptrd41", "at"], ["mortar", "legrw36", "rm40", "mortar"], ["medic", "luger", "tt", "medic"]]
const SIZE := Vector2i(192, 192)


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var out := OS.get_cmdline_user_args()[0]
	var factions: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/factions.json"))
	var weapons: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/weapons.json"))
	var vp := SubViewport.new()
	vp.size = SIZE * 2
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_8X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0, 0, 0, 0)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.85, 0.88, 0.95)
	env.environment.ambient_light_energy = 0.42
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	vp.add_child(env)
	for l in [[Vector3(-35, 205, 0), 0.95], [Vector3(-20, 60, 0), 0.3]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = l[0]
		sun.light_energy = l[1]
		vp.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	for side in [["germany", "de"], ["soviet", "su"]]:
		var f: Dictionary = factions[side[0]]
		for m in MEN:
			var stage := Node3D.new()
			vp.add_child(stage)
			var id: String = m[1] if side[1] == "de" else m[2]
			if not weapons.has(id):
				id = weapons.keys().filter(func(k): return str(weapons[k].get("type", "")) == "pistol")[0]
			var w: Dictionary = weapons[id]
			var man = null
			for luck in range(MEN.find(m) * 7 + 1, 99):  # bare helmet: leaves are only noise this small
				man = Man3D.new()
				man.height_fn = func(_x: float, _z: float) -> float: return 0.0
				stage.add_child(man)
				man.build(f, String(w["type"]), String(m[3]), {"weapon_name": w["name"], "rank": "private", "seed": luck})
				if not man.kit & FieldKit.LEAVES:
					break
				man.free()
			man.scale = Vector3.ONE
			man.rotation.y = 0.45
			man._home = man.transform
			cam.size = 0.66
			cam.look_at_from_position(Vector3(0.0, 1.68, -4.0), Vector3(0.0, 1.53, 0.0))
			for k in range(40):
				man.animate(1.0 / 30.0, {"pose": "stand", "gun": "slung", "moving": false, "morale": 80.0})
				await process_frame
			await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image()
			img.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_LANCZOS)
			img.save_png("%s/face_%s_%s.png" % [out, side[1], m[0]])
			var small := Image.load_from_file("%s/face_%s_%s.png" % [out, side[1], m[0]])
			small.fix_alpha_edges()
			small.save_png("%s/face_%s_%s.png" % [out, side[1], m[0]])
			stage.queue_free()
			await process_frame
	print("done")
	quit()
