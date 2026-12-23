class_name DevMode
extends CanvasLayer
## Dev Mode panel (menu > DEV MODE, or F10 inside a Sandbox battle): scene editor, time control, free
## camera, cover X-ray, AI mind and graded scenarios.
## Command line, straight into the battle scene:
##   res://scenes/main.tscn -- --sandbox --map=sandbox_flat --dev-scenario=all|id,id --dev-runs=3 --seconds=40

const RATES := [0.1, 0.25, 0.5, 1.0, 2.0, 4.0, 8.0]
const BASE_TICKS := 30

const SoldierModel := preload("res://scripts/units/soldier_model.gd")

var battle
var scenarios: DevScenarios
var xray: DevXray
var build: DevBuild
var invulnerable := false
var eyes := -1  # whose fog of war is shown: -1 everything, or a team number
var _side := 0
var _eye_btns := {}
var rate := 1.0
var _panel: PanelContainer
var _status: Label
var _table: Label
var _rate_lbl: Label
var _pause_btn: Button
var _run_btn: Button
var _runs := 3
var _seconds := 40.0
var _picked := "sandbags"
var _cli := false


func setup(b) -> void:
	battle = b
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	scenarios = DevScenarios.new()
	scenarios.battle = b
	add_child(scenarios)
	xray = DevXray.new()
	xray.battle = b
	b.add_child(xray)
	xray.view_team = b.player_team
	build = DevBuild.new()
	b.add_child(build)
	build.setup(b)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dev-runs="):
			_runs = int(a.get_slice("=", 1))
		elif a.begins_with("--seconds="):
			_seconds = float(a.get_slice("=", 1))
		elif a == "--dev-minds":
			xray.show_minds = true
			_hide_tags(true)
		elif a == "--dev-lines":
			xray.show_lines = true
	_build_panel()
	scenarios.run_done.connect(func(_r): _refresh_table())
	tree_exiting.connect(_restore_clock)
	set_free_camera(true)
	_set_hud(false)
	battle.sandbox_ctrl.set_tools(false)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dev-scenario="):
			_run_from_cli(a.get_slice("=", 1))


func _run_from_cli(which: String) -> void:
	_cli = true
	var ids: Array = DevScenarios.LIST.map(func(d): return d["id"]) if which == "all" else Array(which.split(","))
	await scenarios.run(ids, _runs, _seconds)
	for r in scenarios.results:
		print("DEV_RESULT=" + JSON.stringify(r))
	if battle.shot_times.is_empty():
		get_tree().quit()


func on_shot(shooter, origin: Vector3, impact: Vector3, victim) -> void:
	scenarios.on_shot(shooter, origin, impact, victim)
	xray.on_shot(shooter, origin, impact, victim)


## Faster than real time runs more physics steps, never longer ones: the battle behaves the same.
func set_rate(v: float) -> void:
	rate = v
	Engine.time_scale = v
	Engine.physics_ticks_per_second = int(BASE_TICKS * maxf(1.0, v))
	Engine.max_physics_steps_per_frame = maxi(8, int(ceil(v * 4.0)))
	_rate_lbl.text = "x%s" % str(v)


func _restore_clock() -> void:
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = BASE_TICKS
	Engine.max_physics_steps_per_frame = 8


func change_rate(step: int) -> void:
	set_rate(RATES[clampi(RATES.find(rate) + step, 0, RATES.size() - 1)])


func toggle_play() -> void:
	get_tree().paused = not get_tree().paused


## Shows everything (-1) or only what one team knows.
func set_eyes(who: int) -> void:
	eyes = who
	if who >= 0:
		xray.view_team = who
		xray._cover_t = 0.0
	battle.refresh_seen()
	for k in _eye_btns:
		build._frame(_eye_btns[k], k == who)


## Jumps the camera behind the other side, looking at its enemy.
func switch_side() -> void:
	var mid := [Vector3.ZERO, Vector3.ZERO]
	for t in range(2):
		var who: Array = battle.active_soldiers(t) + battle.active_tanks(t)
		if who.is_empty():
			battle.hud.flash("Both sides need somebody on the field")
			return
		for u in who:
			mid[t] += u.global_position / who.size()
	var d: Vector3 = mid[1 - _side] - mid[_side]
	battle.camera_rig.follow = null
	battle.camera_rig.frame(mid[_side] + d.normalized() * 4.0, clampf(battle.camera_rig.distance, 12.0, 40.0), rad_to_deg(atan2(-d.x, -d.z)), 24.0)
	_side = 1 - _side


func step_once() -> void:
	battle.get_tree().paused = false
	await get_tree().physics_frame
	await get_tree().physics_frame
	battle.get_tree().paused = true


func set_free_camera(on: bool) -> void:
	battle.camera_rig.set_free(on)


func _set_hud(on: bool) -> void:
	battle.hud.visible = on


func _hide_tags(on: bool) -> void:
	battle.head_tags.set_process(not on)
	battle.head_tags.visible = not on


func toggle_panel() -> void:
	visible = not visible


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo:
		return
	if build.key(event):
		get_viewport().set_input_as_handled()
		return
	match event.keycode:
		KEY_SPACE:
			toggle_play()
		KEY_TAB:
			switch_side()
		KEY_F10:
			toggle_panel()
		KEY_BRACKETLEFT:
			change_rate(-1)
		KEY_BRACKETRIGHT:
			change_rate(1)
		KEY_PERIOD:
			step_once()
		_:
			return
	get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	_pause_btn.text = "PLAY" if get_tree().paused else "PAUSE"
	_run_btn.text = "STOP" if scenarios.running else "RUN & GRADE"
	var men := "%d v %d" % [battle.active_soldiers(0).size(), battle.active_soldiers(1).size()]
	_status.text = "%s   %s   %d fps" % [scenarios.status if scenarios.status != "" else "Ready", men, Engine.get_frames_per_second()]


func _small(text: String, cb: Callable, w := 0.0) -> Button:
	var b := UiKit.button(text, 11, w)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = Vector2(w, 26)
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(cb)
	return b


func _tick(text: String, on: bool, cb: Callable) -> CheckBox:
	var c := UiKit.check(text, on, cb)
	c.focus_mode = Control.FOCUS_NONE
	c.add_theme_font_size_override("font_size", 12)
	return c


func _build_panel() -> void:
	_panel = UiKit.panel(0.86)
	_panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_panel.offset_left = -404
	_panel.offset_right = -12
	_panel.offset_top = 12
	_panel.offset_bottom = -12
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(scroll)
	var v := UiKit.vbox(6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	v.add_child(UiKit.label("DEV MODE", 16, UiKit.C_ACCENT, true))
	_status = UiKit.label("", 11, UiKit.C_DIM, true)
	v.add_child(_status)

	v.add_child(UiKit.label("TIME   Space play   [ ] speed   . step", 10, UiKit.C_DIM, true))
	var tr := HBoxContainer.new()
	v.add_child(tr)
	_pause_btn = _small("PAUSE", toggle_play, 62)
	tr.add_child(_pause_btn)
	tr.add_child(_small("RESET", build.reset, 52))
	tr.add_child(_small("STEP", step_once, 48))
	tr.add_child(_small("-", func(): change_rate(-1), 28))
	_rate_lbl = UiKit.label("x1.0", 12, UiKit.C_TEXT, true)
	_rate_lbl.custom_minimum_size = Vector2(42, 0)
	_rate_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tr.add_child(_rate_lbl)
	tr.add_child(_small("+", func(): change_rate(1), 28))

	v.add_child(UiKit.label("SCENE", 10, UiKit.C_DIM, true))
	build.build_panel(v)

	v.add_child(UiKit.label("SEE   Tab other side", 10, UiKit.C_DIM, true))
	var er := HBoxContainer.new()
	v.add_child(er)
	for o in [[-1, "ALL", 40], [battle.player_team, "BLUE KNOWS", 88], [1 - battle.player_team, "RED KNOWS", 84]]:
		var b := _small(o[1], func(): set_eyes(o[0]), o[2])
		er.add_child(b)
		_eye_btns[o[0]] = b
		build._frame(b, o[0] == eyes)
	er.add_child(_small("OTHER SIDE", switch_side, 84))
	var g := GridContainer.new()
	g.columns = 2
	v.add_child(g)
	g.add_child(_tick("Cover X-ray", xray.show_cover, func(on): xray.show_cover = on; xray._cover_t = 0.0))
	g.add_child(_tick("Shots", xray.show_shots, func(on): xray.show_shots = on))
	g.add_child(_tick("Lines of fire", xray.show_lines, func(on): xray.show_lines = on))
	g.add_child(_tick("AI mind", xray.show_minds, func(on): xray.show_minds = on; _hide_tags(on)))
	g.add_child(_tick("Cover for RED", false, func(on): xray.view_team = 1 - battle.player_team if on else battle.player_team; xray._cover_t = 0.0))
	g.add_child(_tick("Free camera", true, set_free_camera))
	g.add_child(_tick("Nobody dies", false, func(on): invulnerable = on))
	g.add_child(_tick("Battle HUD", false, _set_hud))
	g.add_child(_tick("Captured clips", SoldierModel.use_clips, func(on): SoldierModel.use_clips = on))
	v.add_child(UiKit.label("Shift + middle mouse: turn camera", 10, UiKit.C_DIM, true))

	v.add_child(UiKit.label("ANIMATION   on the selected men, or on all", 10, UiKit.C_DIM, true))
	var ar := HBoxContainer.new()
	v.add_child(ar)
	var acts := OptionButton.new()
	acts.focus_mode = Control.FOCUS_NONE
	acts.add_theme_font_size_override("font_size", 12)
	acts.custom_minimum_size.x = 150
	for a in SoldierActs.T:
		acts.add_item(String(a).replace("_", " "))
	acts.get_popup().max_size.y = 420
	ar.add_child(acts)
	ar.add_child(_small("PLAY IT", func(): play_act(SoldierActs.T.keys()[acts.selected]), 64))

	v.add_child(UiKit.label("SCENARIO", 10, UiKit.C_DIM, true))
	var pick := OptionButton.new()
	pick.focus_mode = Control.FOCUS_NONE
	pick.add_theme_font_size_override("font_size", 12)
	for i in range(DevScenarios.LIST.size()):
		pick.add_item(DevScenarios.LIST[i]["label"], i)
		if DevScenarios.LIST[i]["id"] == _picked:
			pick.select(i)
	pick.item_selected.connect(func(i): _picked = DevScenarios.LIST[i]["id"])
	v.add_child(pick)
	var r1 := HBoxContainer.new()
	v.add_child(r1)
	r1.add_child(_small("WATCH", func(): build.watch(_picked), 80))
	_run_btn = _small("RUN & GRADE", func(): _toggle_run([_picked]), 100)
	r1.add_child(_run_btn)
	r1.add_child(_small("ALL", func(): _toggle_run(DevScenarios.LIST.map(func(d): return d["id"])), 44))
	_table = UiKit.label("Grade: 50 for staying alive, 35 for hurting\nthe enemy, 15 for not hitting own cover.", 10, UiKit.C_TEXT, true)
	v.add_child(_table)


## Every man selected (or everybody, when nobody is) does this, so it can be looked at up close.
func play_act(act: String) -> void:
	var men: Array = battle.selected.filter(func(s): return is_instance_valid(s) and not s.has_method("is_tank"))
	if men.is_empty():
		men = battle.soldiers.filter(func(s): return is_instance_valid(s) and s.is_active())
	for s in men:
		if s.is_active():
			s.do_act(act, maxf(ClipLibrary.secs(act), 4.0) if act in s.RESTING else -1.0)


func _toggle_run(ids: Array) -> void:
	if scenarios.running:
		scenarios.stop()
		return
	scenarios.run(ids, _runs, _seconds)


func _refresh_table() -> void:
	var t := "%-13s%5s%6s%6s%6s%6s\n" % ["", "GRADE", "ALIVE", "KILLS", "SEEN", "WASTE"]
	for r in scenarios.results:
		t += "%-13s%5d%5d%%%5d%%%5d%%%5d%%\n" % [str(r["id"]).to_upper(), r["grade"], int(100 * r["survived"]), int(100 * r["enemy_down"]), int(100 * r["exposed"]), int(100 * r["wasted"])]
	_table.text = t
