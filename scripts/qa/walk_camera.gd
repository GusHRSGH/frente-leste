extends SceneTree
## Run with --fixed-fps 90 -s res://scripts/qa/walk_camera.gd -- --as-soldier --map=sandbox_flat --seed=1
var frames := 0


func _initialize() -> void:
	call_deferred("_run")


func _process(_dt: float) -> bool:
	frames += 1
	if frames > 2400:
		push_error("Walking camera test timed out")
		quit(1)
	return false


func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	while current_scene == null or current_scene.soldier_mode == null:
		await process_frame
	var battle = current_scene
	var rig = battle.camera_rig
	var man = battle.soldier_mode.man
	battle.soldier_driver.scripted = true
	var way := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(rig.drive_yaw))
	man.manual_move_dir = way
	man.manual_facing = way
	var failed := false
	DirAccess.make_dir_recursive_absolute("res://qa_captures/stability")
	for view in ["third", "first", "sprint", "strafe"]:
		rig.first = view in ["first", "strafe"]
		man.manual_sprint = view == "sprint"
		var direction := way.rotated(Vector3.UP, PI / 2.0) if view == "strafe" else way
		man.manual_move_dir = direction
		var prev := Vector3.ZERO
		var travel := 0.0
		var peak := 0.0
		var low := INF
		var body_error := 0.0
		for i in 150:
			# Sample after both the rig and the model have written their transforms.
			await RenderingServer.frame_post_draw
			var pos: Vector3 = rig.cam.global_position
			if i >= 60:
				var expected: Vector3 = rig._man_at + man._pivot_at
				body_error = maxf(body_error, man.model.global_position.distance_to(expected))
				var step := (pos - prev).dot(direction)
				travel += step
				peak = maxf(peak, step)
				low = minf(low, step)
			prev = pos
		print("WALK ", view, " travel=", travel, " min=", low, " max=", peak, " body_error_m=", body_error)
		failed = failed or body_error > 0.001 or travel < 0.5 or low <= 0.0 or peak > travel / 90.0 * 1.6
		var result := root.get_texture().get_image().save_png("res://qa_captures/stability/walk_%s.png" % view)
		failed = failed or result != OK
		paused = true
		var anchor: Vector3 = rig._man_at
		for i in 6:
			await process_frame
			failed = failed or not anchor.is_equal_approx(rig._man_at)
		paused = false
	print("WALK FAILED" if failed else "WALK PASS")
	quit(int(failed))
