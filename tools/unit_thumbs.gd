extends SceneTree
## Pictures for the troop cards, taken of the soldiers and tanks the game really fields.
## G --path . -s tools/unit_thumbs.gd -- assets/ui/unit_thumbs --detail=2   (then --import)
## Writes <de|su>_<id>.png for every entry of "reinforcements" in factions.json.

const Tank3D = preload("res://scripts/vehicles/tank_model.gd")
const Man3D = preload("res://scripts/units/soldier_model.gd")
const SIZE := Vector2i(180, 200)


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var out := OS.get_cmdline_user_args()[0]
	var factions: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/factions.json"))
	var weapons: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/weapons.json"))
	var vehicles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/vehicles.json"))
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
		for item in f["reinforcements"]:
			var stage := Node3D.new()
			vp.add_child(stage)
			if item.has("tank"):
				var tank = Tank3D.new()
				tank.height_fn = func(_p: Vector3) -> float: return 0.0
				stage.add_child(tank)
				tank.build(vehicles[item["tank"]], f, 211)
				cam.size = float(vehicles[item["tank"]]["length"]) * 0.64 * 1.12
				cam.position = Vector3(-6.0, 5.0, -8.0)
				cam.look_at_from_position(cam.position, Vector3(0.0, 0.75, 0.0))
				for k in range(6):
					tank.tick(0.05, 0.0)
					await process_frame
			else:
				var slots: Array = f["squad"] if item["slots"] is String else item["slots"]
				# The man who gives the team its name: the first one, or a plain rifleman of the squad.
				var slot: Dictionary = slots[mini(3, slots.size() - 1)] if item["slots"] is String else slots[0]
				if item["id"] == "assault":
					slot = slots[1]
				var w: Dictionary = weapons[slot["weapon"]]
				var man = Man3D.new()
				man.height_fn = func(_x: float, _z: float) -> float: return 0.0
				stage.add_child(man)
				man.build(f, String(w["type"]), String(slot["role"]), {"weapon_name": w["name"], "rank": "private", "seed": 5})
				man.scale = Vector3.ONE
				man._home = man.transform
				man.rotation.y = 0.35
				man._home = man.transform
				cam.size = 1.42
				cam.look_at_from_position(Vector3(0.0, 1.7, -4.0), Vector3(0.0, 1.17, 0.0))
				for k in range(40):
					man.animate(1.0 / 30.0, {"pose": "stand", "gun": "slung" if w["type"] in ["pistol"] else ("aim" if item["id"] == "sniper" else "carry"), "moving": false, "morale": 80.0})
					await process_frame
			await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image()
			img.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_LANCZOS)
			img.save_png("%s/%s_%s.png" % [out, side[1], item["id"]])
			stage.queue_free()
			await process_frame
	print("done")
	quit()
