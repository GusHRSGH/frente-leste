extends SceneTree
## Same cameras on the playable map, before and after a change to the scenery, plus
## the frame time at each. Usage (real GPU):
##   G --path . -s tools/world_shots.gd -- --map=eastern_sector_1941 --seed=3 --out=DIR [--only=village,trench] [--cams=x,z,dist,yaw;...|tank] [--quality=0..2]
var out := "user://"
var only: PackedStringArray = []
var cams := ""
var quality := -1


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.get_slice("=", 1)
		elif a.begins_with("--only="):
			only = a.get_slice("=", 1).split(",")
		elif a.begins_with("--cams="):
			cams = a.get_slice("=", 1)
		elif a.begins_with("--quality="):  # 0 low, 1 medium, 2 high: only for this run
			quality = int(a.get_slice("=", 1))
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await process_frame  # the saved options are loaded by now
	if quality >= 0:
		root.get_node("Settings").video["quality"] = quality
	change_scene_to_file("res://scenes/main.tscn")
	await process_frame
	while current_scene == null or not current_scene.get("ready_done"):
		await process_frame
	var b = current_scene
	await create_timer(1.5).timeout
	var L: Dictionary = b.terrain.layout
	var spots := {}
	if cams == "tank":  # our first tank from close, normal and far
		var tp: Vector3 = b.tanks[0].global_position
		for d in [9.0, 24.0, 60.0]:
			spots["tank%d" % d] = [Vector2(tp.x, tp.z), d, 215.0]
	elif cams != "":
		var i := 0
		for c in cams.split(";"):
			var f := c.split_floats(",")
			spots["cam%d" % i] = [Vector2(f[0], f[1]), f[2], f[3]]
			i += 1
	else:
		var se: Array = L.get("settlements", [])
		for k in range(se.size()):
			print("SETTLEMENT ", k, " ", se[k]["tier"], " ", se[k]["center"], " r ", se[k]["radius"])
			spots["set%d" % k] = [se[k]["center"], 42.0, 35.0]
		var tr: Array = L.get("trenches", [])
		for k in range(mini(2, tr.size())):
			spots["trench%d" % k] = [(tr[k][0] + tr[k][1]) * 0.5, 28.0, 30.0]
		for kind in ["wheat", "orchard", "woodlot", "pasture"]:
			for p in L.get("parcels", []):
				if p["kind"] == kind and (p["rect"] as Rect2).get_center().length() < 380.0:
					spots[kind] = [(p["rect"] as Rect2).get_center(), 40.0, 35.0]
					break
		spots["wide"] = [se[1]["center"], 150.0, 35.0]
	var kinds := {}
	for e in L.get("plan", []):
		kinds[e.get("t")] = int(kinds.get(e.get("t"), 0)) + 1
	print("PLAN ", kinds)
	kinds = {}
	for e in L.get("detail_props", []):
		kinds[e.get("kind")] = int(kinds.get(e.get("kind"), 0)) + 1
	print("PROPS ", kinds)
	if b.hud:
		b.hud.visible = false
	paused = true
	var rig = b.camera_rig
	rig.process_mode = Node.PROCESS_MODE_ALWAYS
	for n in spots:
		if not only.is_empty() and not (n in only):
			continue
		var s: Array = spots[n]
		var p: Vector2 = s[0]
		rig.follow = null
		rig.position = Vector3(p.x, b.terrain.height_at(p.x, p.y), p.y)
		rig.distance = s[1]
		rig.yaw = s[2]
		if "_target_distance" in rig:
			rig._target_distance = s[1]
		await create_timer(1.0, true).timeout
		var t := Time.get_ticks_usec()
		for i in range(60):
			await process_frame
		var ms := (Time.get_ticks_usec() - t) / 60000.0
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [out, n])
		print("SPOT %s %.1f ms, %d draws, %d ktris" % [n, ms, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
	quit()
