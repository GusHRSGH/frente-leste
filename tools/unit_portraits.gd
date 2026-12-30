extends SceneTree
# Photographs the vehicles of the game for their unit cards: the very model that fights, in a dark studio.
#   godot --path . --resolution 1024x1024 -s res://tools/unit_portraits.gd -- [ids,separated,by,commas]
# Writes assets/ui/unit_portraits/<side>_<id>.jpg for every vehicle that already has such a card.
const DIR := "res://assets/ui/unit_portraits/"
const TankModel := preload("res://scripts/vehicles/tank_model.gd")


func _initialize() -> void:
	go()


func _lamp(at: Vector3, to: Vector3, energy: float, col: Color, shadow: bool) -> SpotLight3D:
	var l := SpotLight3D.new()
	root.add_child(l)
	l.look_at_from_position(at, to)
	l.spot_range = 60.0
	l.spot_angle = 38.0
	l.spot_attenuation = 0.0
	l.light_energy = energy
	l.light_color = col
	l.light_size = 0.5
	l.shadow_enabled = shadow
	return l


func go() -> void:
	await process_frame
	var vehicles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/vehicles.json"))
	var factions: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/factions.json"))
	var args := OS.get_cmdline_user_args()
	var only: PackedStringArray = args[0].split(",") if args.size() > 0 and not args[0].begins_with("--") else PackedStringArray()
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.012, 0.014, 0.017)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.62, 0.7, 0.8)
	e.ambient_light_energy = 0.16
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.ssao_enabled = true
	we.environment = e
	root.add_child(we)
	root.msaa_3d = Viewport.MSAA_8X
	var floor_m := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(120, 120)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.022, 0.022, 0.022)
	sm.roughness = 0.95
	pm.material = sm
	floor_m.mesh = pm
	root.add_child(floor_m)
	_lamp(Vector3(-13, 12, -11), Vector3(0, 0.6, 0), 1.15, Color(1.0, 0.95, 0.88), true)
	_lamp(Vector3(14, 9, 10), Vector3(0, 1.0, 0), 1.1, Color(0.6, 0.74, 0.95), false)
	var cam := Camera3D.new()
	cam.fov = 24.0
	root.add_child(cam)
	for id in vehicles:
		var def = vehicles[id]
		if not def is Dictionary or not def.has("gear") or (not only.is_empty() and not only.has(id)):
			continue
		for side in ["de", "su"]:
			var out: String = DIR + side + "_" + id + ".jpg"
			if not FileAccess.file_exists(out):
				continue
			var fac := {}
			for k in factions:
				if factions[k] is Dictionary and str(k).begins_with("ger") == (side == "de"):
					fac = factions[k]
			var tm = TankModel.new()
			root.add_child(tm)
			tm.build(def, fac, 214)
			var l := float(def["length"])
			var h := float(def.get("hull_height", 1.4)) + 0.6
			var way := Vector3(-0.72, 0.25, -0.80).normalized()
			var aim := Vector3(0.0, h * 0.36, -l * 0.05)
			cam.look_at_from_position(aim + way * maxf(l, 3.8) * 1.4, aim)
			cam.make_current()
			for i in 12:
				await process_frame
			await RenderingServer.frame_post_draw
			var im := root.get_texture().get_image()
			im.convert(Image.FORMAT_RGB8)
			im.resize(512, 512, Image.INTERPOLATE_LANCZOS)
			im.save_jpg(ProjectSettings.globalize_path(out), 0.92)
			print("card ", side, "_", id)
			tm.queue_free()
			await process_frame
	quit()
