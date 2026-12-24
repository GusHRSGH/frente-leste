extends SceneTree
## Plays one mode with AI on both sides and says how it went:
## G --headless --path . --fixed-fps 30 -s tools/mode_check.gd -- --autobattle --mode=hold --map=eastern_sector_1941 --seconds=1800 --seed=3
## WALL: how long it may take, in real milliseconds.
var b = null
var n := 0
var t0 := 0
var next := 0.0
var over := false


func _initialize() -> void:
	root.get_node("Settings").background = false
	change_scene_to_file("res://scenes/main.tscn")
	physics_frame.connect(_tick)


func _tick() -> void:
	if over or current_scene == null or not current_scene.has_method("active_soldiers") or not current_scene.ready_done:
		return
	b = current_scene
	if t0 == 0:
		t0 = Time.get_ticks_msec()
		print("[mode] %s loaded in %.1f s" % [b.mode, t0 / 1000.0])
	if b.sim_time >= next:
		next += 60.0
		_say()
	if b.game_over:
		_say()
		print("[mode] END %s at %.0f s: winner %d (player %d), %s" % [b.mode, b.sim_time, b.winner, b.player_team, b.end_reason])
		over = true
		quit()
	elif Time.get_ticks_msec() - t0 > int(OS.get_environment("WALL") if OS.has_environment("WALL") else "60000"):
		_say()
		print("[mode] STOP %s after %.0f s of battle, %.1fx real time" % [b.mode, b.sim_time, b.sim_time * 1000.0 / (Time.get_ticks_msec() - t0)])
		over = true
		quit()


func _say() -> void:
	var c = b.capture
	print("[mode] %4.0f s  men %d/%d tanks %d/%d  %s  %s" % [b.sim_time, b._infantry_count(0), b._infantry_count(1),
		b.active_tanks(0).size(), b.active_tanks(1).size(), c.board(b.player_team) if c != null else "", c.task(b.player_team) if c != null else ""])
