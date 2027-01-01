extends Node
## Automated GPU Visual QA Smoke-Test & Regression Gate (--qa-smoke).
## Captures 6 fixed-camera screenshots into qa_captures/ (and optional --qa-out=DIR)
## and prints a structured JSON audit of animation clips, tank GLBs, and RTX 4050 frame time.

var _out_dir := "res://qa_captures" if OS.has_feature("editor") else "user://qa_captures"
var _extra_dir := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var mode_flag := "smoke"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--qa-out="):
			_extra_dir = a.get_slice("=", 1)
		elif a == "--qa-world":
			mode_flag = "world"
		elif a == "--qa-river":
			mode_flag = "river"
	if mode_flag == "world":
		call_deferred("_run_world_showcase")
	elif mode_flag == "river":
		call_deferred("_run_river_showcase")
	else:
		call_deferred("_run")


func _run_river_showcase() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	Settings.battle = {
		"mode": "capture",
		"map": "eastern_sector_1941",
		"seed": 1941,
		"side": 0,
		"difficulty": 1,
		"tanks": true,
		"squads": 3,
		"weather": 1,
		"spectator": false,
	}
	Settings.background = false
	var battle_sc: PackedScene = load("res://scenes/main.tscn")
	var battle := battle_sc.instantiate()
	add_child(battle)
	for _i in range(30):
		await get_tree().process_frame

	var hydro: Hydrology = battle.terrain.layout.get("hydrology_v2", null)
	var br_pos: Vector2 = hydro.crossings[0]["pos"] if (hydro != null and not hydro.crossings.is_empty()) else Vector2.ZERO
	var ford_pos: Vector2 = hydro.crossings[hydro.crossings.size() - 1]["pos"] if (hydro != null and hydro.crossings.size() >= 2) else Vector2(0.0, -140.0)

	# 1. Main Bridge + Asymmetric Banks + Shoreline Details
	if battle.camera_rig != null:
		battle.camera_rig.position = Vector3(br_pos.x, 0.0, br_pos.y)
		battle.camera_rig.distance = 68.0
	var t0 := Time.get_ticks_usec()
	for _i in range(45):
		await get_tree().process_frame
	var avg_ms := float(Time.get_ticks_usec() - t0) / 1000.0 / 45.0
	await _save_shot("print_river_1_bridge.png")

	# 2. Rocky Ford + Variable Width + Island/Floodplain
	if battle.camera_rig != null:
		battle.camera_rig.position = Vector3(ford_pos.x, 0.0, ford_pos.y)
		battle.camera_rig.distance = 82.0
	await _save_shot("print_river_2_ford_island.png")

	# 3. HydrologyDebug [F4] Overview showing centerline, width, floodplain, tributaries & crossings
	if battle.camera_rig != null:
		battle.camera_rig.position = Vector3(br_pos.x, 0.0, br_pos.y)
		battle.camera_rig.distance = 220.0
	var ev := InputEventKey.new()
	ev.keycode = KEY_F4
	ev.pressed = true
	Input.parse_input_event(ev)
	await _save_shot("print_river_3_debug_f4.png")

	var w_min := 999.0
	var w_max := 0.0
	if hydro != null:
		for nd in hydro.river_nodes:
			w_min = minf(w_min, float(nd["width"]))
			w_max = maxf(w_max, float(nd["width"]))
	var stats := {
		"map": "eastern_sector_1941",
		"seed": 1941,
		"river_nodes": hydro.river_nodes.size() if hydro != null else 0,
		"width_min_m": roundf(w_min * 10.0) / 10.0,
		"width_max_m": roundf(w_max * 10.0) / 10.0,
		"tributaries": hydro.tributaries.size() if hydro != null else 0,
		"islands": hydro.islands.size() if hydro != null else 0,
		"crossings": hydro.crossings.size() if hydro != null else 0,
		"fps": roundf((1000.0 / maxf(0.1, avg_ms)) * 10.0) / 10.0,
		"frame_ms": roundf(avg_ms * 100.0) / 100.0,
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"triangles": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
	}
	print("RIVER_SHOWCASE_REPORT=" + JSON.stringify(stats))
	get_tree().quit()


func _run_world_showcase() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	Settings.battle = {
		"mode": "capture",
		"map": "eastern_sector_1941",
		"seed": 1941,
		"side": 0,
		"difficulty": 1,
		"tanks": true,
		"squads": 3,
		"weather": 1,
		"spectator": false,
	}
	Settings.background = false
	var battle_sc: PackedScene = load("res://scenes/main.tscn")
	var battle := battle_sc.instantiate()
	add_child(battle)
	for _i in range(30):
		await get_tree().process_frame

	var mdef: Dictionary = battle.terrain.layout
	var settlements: Array = mdef.get("settlements", [])
	var crossings: Array = mdef.get("river_crossings", [])
	var town_c: Vector2 = settlements[0]["center"] if not settlements.is_empty() else Vector2(-80.0, 0.0)
	var bridge_c: Vector2 = crossings[0]["pos"] if not crossings.is_empty() else Vector2.ZERO

	# 1. Strategic Overview of 1200x1200m Hierarchical Battlefield
	if battle.camera_rig != null:
		battle.camera_rig.position = Vector3(bridge_c.x, 0.0, bridge_c.y)
		battle.camera_rig.distance = 360.0
	await _save_shot("print_world_1_overview.png")

	# 2. Tactical Close-Up of Organic Road-Aligned Town (Modular Building Kit + Rural Props)
	if battle.camera_rig != null:
		battle.camera_rig.position = Vector3(town_c.x, 0.0, town_c.y)
		battle.camera_rig.distance = 72.0
	var t0 := Time.get_ticks_usec()
	for _i in range(45):
		await get_tree().process_frame
	var avg_ms := float(Time.get_ticks_usec() - t0) / 1000.0 / 45.0
	await _save_shot("print_world_2_town_modular.png")

	# 3. River Crossing Bridge + Irregular Agricultural Parcels + Military Defense
	if battle.camera_rig != null:
		battle.camera_rig.position = Vector3(bridge_c.x, 0.0, bridge_c.y)
		battle.camera_rig.distance = 98.0
	await _save_shot("print_world_3_bridge_fields.png")

	var stats := {
		"map": "eastern_sector_1941",
		"size_m": 1200,
		"settlements": settlements.size(),
		"parcels": (mdef.get("parcels", []) as Array).size(),
		"plan_buildings": (mdef.get("plan", []) as Array).size(),
		"detail_props": (mdef.get("detail_props", []) as Array).size(),
		"river_crossings": crossings.size(),
		"fps": roundf((1000.0 / maxf(0.1, avg_ms)) * 10.0) / 10.0,
		"frame_ms": roundf(avg_ms * 100.0) / 100.0,
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"triangles": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
	}
	print("WORLD_SHOWCASE_REPORT=" + JSON.stringify(stats))
	get_tree().quit()


func _save_shot(name: String) -> void:
	for _i in range(10):
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	var abs_dir := ProjectSettings.globalize_path(_out_dir)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	img.save_png(abs_dir + "/" + name)
	if _extra_dir != "":
		DirAccess.make_dir_recursive_absolute(_extra_dir)
		img.save_png(_extra_dir + "/" + name)


func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var report := {}

	# Audit canonical animation clips
	var anim_cfg := SoldierAnimConfig.default_config()
	report["animation_clips"] = anim_cfg.audit_canonical_clips()

	# Audit tank GLB availability
	var tank_audit := {}
	for tid in ["pz38t", "pz2", "pz3", "pz4", "t26", "bt7", "t34", "kv1", "t40", "t60"]:
		var p_ov := "res://assets/models/tanks/%s.glb" % tid
		var p_hq := "res://assets/models/vehicles/%s.glb" % tid
		if ResourceLoader.exists(p_ov):
			tank_audit[tid] = "REAL_GLB_OVERRIDE (" + p_ov + ")"
		elif ResourceLoader.exists(p_hq):
			tank_audit[tid] = "REAL_GLB_HQ (" + p_hq + ")"
		else:
			tank_audit[tid] = "PROCEDURAL_FALLBACK"
	report["tanks"] = tank_audit
	var bank := SoundBank.new()
	var clips := 0
	for key in bank._index:
		if str(key).begins_with("voices/"):
			clips += bank._index[key].size()
	report["voice_clips"] = clips
	for lang in ["de", "ru"]:
		report[lang + "_voices"] = bank.folders("voices/%s/" % lang)

	# 1. Main Menu Trench
	var menu_sc: PackedScene = load("res://scenes/menu.tscn")
	var menu_node := menu_sc.instantiate()
	add_child(menu_node)
	for _i in range(25):
		await get_tree().process_frame
	await _save_shot("qa_1_main_menu_trench.png")

	# 2. Every option can be pointed at in the picture, and its tag too
	menu_node._diorama.descend(true, true)
	menu_node._spots.active = true
	for _i in range(60):
		await get_tree().process_frame
	for id in MenuSpots.ORDER:
		var tag: Dictionary = menu_node._spots._tags[id]
		assert((tag["plate"] as Rect2).has_area())
		assert(menu_node._spots.at((tag["plate"] as Rect2).get_center()) == id)
		assert(menu_node._spots.at(tag["foot"] + Vector2(0, 4)) == id)
	await _save_shot("qa_2_menu_options.png")

	# 3. A battle step by step, and back again
	for kind in SetupPage.TITLES:
		menu_node._open_page(kind)
		for step in menu_node._setup._steps().size():
			menu_node._setup._to(step)
			for _frame in 6:
				await get_tree().process_frame
		while menu_node._setup.back():
			await get_tree().process_frame
		menu_node._open_page("home")
	menu_node._open_page("new")
	for _frame in 60:
		await get_tree().process_frame
	assert(menu_node._page == "new")
	await _save_shot("qa_3_setup.png")

	menu_node.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

	# 4. In-Game Squad Movement & Combat Close-Up
	Settings.battle = {
		"mode": "capture",
		"map": "eastern_sector_1941",
		"seed": 1941,
		"side": 0,
		"difficulty": 1,
		"tanks": true,
		"squads": 3,
		"weather": 1,
		"spectator": false,
	}
	Settings.background = false
	var battle_sc: PackedScene = load("res://scenes/main.tscn")
	var battle := battle_sc.instantiate()
	add_child(battle)
	for _i in range(25):
		await get_tree().process_frame
	get_tree().paused = false

	# Advance squad 0 into open ground for clean movement & tag inspection
	var sq0: Array = []
	for s in battle.soldiers:
		if is_instance_valid(s) and s.is_alive() and int(s.team) == 0 and int(s.squad_id) == 0:
			sq0.append(s)
	if not sq0.is_empty():
		var lead_pos: Vector3 = sq0[0].global_position
		var dest := lead_pos + Vector3(26.0, 0.0, 4.0)
		for k in range(sq0.size()):
			var off := Vector3(float(k % 3) * 2.2, 0.0, float(k / 3) * 2.2 - 2.2)
			sq0[k].order_move(dest + off, false, false)
		battle.selected = sq0.duplicate()
		if battle.camera_rig != null:
			battle.camera_rig.position = lead_pos + Vector3(8.0, 0.0, 0.0)
			battle.camera_rig.distance = 36.0
	# Measure frame time during live movement
	var t0 := Time.get_ticks_usec()
	for _i in range(45):
		await get_tree().process_frame
	var avg_ms := float(Time.get_ticks_usec() - t0) / 1000.0 / 45.0
	report["ingame_frame_ms"] = roundf(avg_ms * 100.0) / 100.0
	report["ingame_fps"] = roundf((1000.0 / maxf(0.1, avg_ms)) * 10.0) / 10.0
	await _save_shot("qa_4_combat_closeup.png")

	# 5. Soldier Death Pose Close-Up (detached weapon on ground, single burgundy blood decal, zero stretch)
	if sq0.size() >= 2:
		var victim = sq0[1]
		var vpos: Vector3 = victim.global_position
		victim.take_hit(200.0, false, null, "chest", Vector3(1.0, 0.0, 0.2))
		if battle.camera_rig != null:
			battle.camera_rig.position = vpos
			battle.camera_rig.distance = 24.0
		for _i in range(40):
			await get_tree().process_frame
		await _save_shot("qa_5_death_pose_closeup.png")

	# 6. Tank + Contextual Crater Check
	var tk_pos := Vector3(0.0, 0.0, 0.0)
	if "tanks" in battle and not battle.tanks.is_empty():
		tk_pos = battle.tanks[0].global_position
	if "scars" in battle and battle.scars != null and battle.scars.has_method("add_crater"):
		battle.scars.add_crater(tk_pos + Vector3(6.5, 0.0, 4.5), 3.4, 0.85, battle.terrain)
	if battle.camera_rig != null:
		battle.camera_rig.position = tk_pos + Vector3(2.5, 0.0, 2.0)
		battle.camera_rig.distance = 34.0
	for _i in range(20):
		await get_tree().process_frame
	await _save_shot("qa_6_tank_and_crater.png")

	print("QA_SMOKE_REPORT=" + JSON.stringify(report))
	get_tree().quit()
