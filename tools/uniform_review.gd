extends SceneTree
## Run on GPU with --fixed-fps 30 -s tools/uniform_review.gd -- res://qa_captures/review --detail=2
## Add --turn for 30 fps inspection frames. The characters use the normal game loadouts.
const Man3D = preload("res://scripts/units/soldier_model.gd")
const BodyMesh = preload("res://scripts/units/body_mesh.gd")
const MEN := [
	["line", "kar98k", "mosin", "rifleman"],
	["cap", "mp40", "ppsh41", "officer"],
	["medic", "p08", "tt33", "medic"],
	["crew", "mp40", "ppsh41", "crew"],
	["lineB", "kar98k", "mosin", "rifleman"]
]
const SIZE := Vector2i(640,800)


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	if OS.get_cmdline_user_args().is_empty() or DisplayServer.get_name() == "headless":
		push_error("Uniform review needs a GPU viewport and output directory")
		quit(1)
		return
	var out := OS.get_cmdline_user_args()[0]
	var turn := "--turn" in OS.get_cmdline_user_args()
	var frame := 0
	if DirAccess.make_dir_recursive_absolute(out) != OK:
		push_error(out)
		quit(1)
		return
	for id in BodyMesh.EYES:
		var body := BodyMesh.hq_body(id)
		if body == null or body.get_surface_count() == 0:
			push_error("Missing body " + id)
			quit(1)
			return
		var mat := body.surface_get_material(0) as ShaderMaterial
		var face := mat.get_shader_parameter("portrait") as Texture2D
		if face == null or not face.resource_path.ends_with("/%s.webp" % id) or face.get_width() < 512:
			push_error("Missing or mismatched portrait " + id)
			quit(1)
			return
	print("Verified %d body and portrait pairs" % BodyMesh.EYES.size())
	var factions: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/factions.json"))
	var weapons: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/weapons.json"))
	var vp := SubViewport.new()
	vp.size = Vector2i(900, 1000) if turn else SIZE
	vp.transparent_bg = false
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.21,0.22,0.21)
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
			if turn and not m[0] in (["lineB","cap","crew"] if side[1]=="de" else ["line","cap","crew"]):
				continue
			var stage := Node3D.new()
			vp.add_child(stage)
			var id: String = m[1] if side[1] == "de" else m[2]
			if not weapons.has(id):
				push_error("Missing weapon " + id)
				quit(1)
				return
			var w: Dictionary = weapons[id]
			var man := Man3D.new()
			man.height_fn = func(_x: float, _z: float) -> float: return 0.0
			stage.add_child(man)
			man.build(f, String(w["type"]), String(m[3]), {"weapon_name": w["name"], "rank": "officer" if m[0]=="cap" else "private", "seed": 9 if m[0]=="lineB" else 1})
			man.scale = Vector3.ONE
			man.rotation.y = 0.29
			man._home = man.transform
			print(man.body_id," ",man.pieces)
			cam.size = 1.12
			cam.look_at_from_position(Vector3(0.0, 1.68, -4.0), Vector3(0.0, 1.29, 0.0))
			var pose := {"pose": "stand", "gun": "slung", "moving": false, "morale": 80.0, "eyes": Vector3(0.0, 1.62, -4.0)}
			for k in range(7):
				man.animate(1.0 / 30.0, pose)
				await process_frame
			for k in range(90 if turn else 1):
				if turn:
					var t := float(k) / 89.0
					var u := smoothstep(0.0, 1.0, t)
					var angle := lerpf(-1.08, 0.59, t)
					if frame / 90 % 2 == 1:
						angle = lerpf(0.59, -1.08, t)
						u = 1.0-u
					var height := lerpf(1.35, 1.562, u)
					cam.size = lerpf(1.02, 0.575, u)
					cam.look_at_from_position(Vector3(4*sin(angle), height+0.21, -4*cos(angle)), Vector3(0, height, 0))
				man.animate(1.0 / 30.0, pose)
				await process_frame
				await RenderingServer.frame_post_draw
				var img := vp.get_texture().get_image()
				var err := img.save_jpg("%s/%04d.jpg" % [out, frame], 0.97) if turn else img.save_png("%s/face_%s_%s.png" % [out, side[1], m[0]])
				if err != OK:
					push_error("Capture failed at frame %d" % frame)
					quit(1)
					return
				frame += 1
			stage.queue_free()
			await process_frame
	print("Uniform review complete, %d frames" % frame)
	quit()
