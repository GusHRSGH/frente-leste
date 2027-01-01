class_name OptionsPanel
extends PanelContainer
## Options: video, audio, game, keys. Every change is applied and saved at once.
## Used by the main menu and by the in-game pause menu.

signal closed

var _tab := 0
var _body: VBoxContainer
var _waiting_action := ""
var _waiting_button: Button
var _lang := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not UiKit.steel:
		var sb := UiKit.glass_style(0.92, 20, 1)
		sb.border_color = Color(1.0, 1.0, 1.0, 0.18)
		sb.border_width_top = 2
		add_theme_stylebox_override("panel", sb)
	else:
		add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	custom_minimum_size = Vector2(760, 560)
	_lang = str(Settings.game["language"])
	_build()


func _build() -> void:
	for c in get_children():
		c.queue_free()
	var root := UiKit.vbox(12)
	add_child(root)
	if not UiKit.steel:
		var bar := ColorRect.new()
		bar.color = UiKit.C_ACCENT
		bar.custom_minimum_size = Vector2(0, 2)
		root.add_child(bar)
	root.add_child(UiKit.title(L.t("Options"), 26))
	var tabs := [L.t("Video"), L.t("Audio"), L.t("Game"), L.t("Keys")]
	root.add_child(UiKit.choice_row(tabs, _tab, func(i):
		_tab = i
		_fill(), 110.0))
	if not UiKit.steel:
		var div := ColorRect.new()
		div.color = Color(1.0, 1.0, 1.0, 0.10)
		div.custom_minimum_size = Vector2(0, 1)
		root.add_child(div)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 380)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	_body = UiKit.vbox(12)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_body)
	var back := UiKit.accent_button(L.t("Back"), 15, 160.0) if not UiKit.steel else UiKit.button(L.t("Back"), 18, 150.0)
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.pressed.connect(func(): closed.emit())
	root.add_child(back)
	_fill()


func _fill() -> void:
	for c in _body.get_children():
		c.queue_free()
	match _tab:
		0:
			_video()
		1:
			_audio()
		2:
			_game()
		3:
			_keys()


func _video() -> void:
	var v: Dictionary = Settings.video
	_body.add_child(UiKit.field(L.t("Display"), UiKit.choice_row([L.t("Window"), L.t("Fullscreen")], 1 if v["fullscreen"] else 0,
		func(i): Settings.set_value("video", "fullscreen", i == 1))))
	var opt := OptionButton.new()
	opt.add_theme_font_size_override("font_size", 16)
	for r in Settings.RESOLUTIONS:
		opt.add_item(r)
	opt.selected = maxi(0, Settings.RESOLUTIONS.find(v["resolution"]))
	opt.item_selected.connect(func(i): Settings.set_value("video", "resolution", Settings.RESOLUTIONS[i]))
	_body.add_child(UiKit.field(L.t("Window size"), opt))
	_body.add_child(UiKit.field("Quality Preset", UiKit.choice_row(["Low", "Medium", "High"], clampi(int(v.get("quality", 1)), 0, 2),
		func(i): Settings.set_value("video", "quality", i), 96.0)))
	_body.add_child(UiKit.field(L.t("Shadows"), UiKit.choice_row([L.t("Off"), L.t("Low"), L.t("High")], int(v["shadows"]),
		func(i): Settings.set_value("video", "shadows", i))))
	_body.add_child(UiKit.field(L.t("Soldier detail"), UiKit.choice_row([L.t("Basic"), L.t("Normal"), L.t("Detailed")], int(v.get("soldier_detail", 2)),
		func(i): Settings.set_value("video", "soldier_detail", i))))
	var sd_note := UiKit.label(L.t("Detailed uses the models made in Blender (weapons, uniforms). Basic swaps to simpler bodies sooner, for slow PCs. Takes effect in the next battle."), 13, UiKit.C_DIM)
	sd_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sd_note.custom_minimum_size = Vector2(520, 0)
	_body.add_child(sd_note)
	var ui_val := UiKit.label("%d%%" % int(float(v["ui_scale"]) * 100.0), 16, UiKit.C_TEXT, true)
	var ui_row := HBoxContainer.new()
	ui_row.add_child(UiKit.slider(float(v["ui_scale"]), 0.75, 1.5, 0.05, func(x):
		ui_val.text = "%d%%" % int(x * 100.0)
		Settings.set_value("video", "ui_scale", x)))
	ui_row.add_child(ui_val)
	_body.add_child(UiKit.field(L.t("Interface scale"), ui_row))
	var fps_opts := [0, 30, 60, 120, 144]
	var fps_names := [L.t("No limit"), "30", "60", "120", "144"]
	_body.add_child(UiKit.field(L.t("FPS limit"), UiKit.choice_row(fps_names, maxi(0, fps_opts.find(int(v["max_fps"]))),
		func(i): Settings.set_value("video", "max_fps", fps_opts[i]))))


func _audio() -> void:
	var a: Dictionary = Settings.audio
	for pair in [["master", "Master volume"], ["sfx", "Effects (shots, explosions, engines)"], ["voices", "Soldiers' voices"], ["ambient", "Ambience (wind, birds, rain)"], ["music", "Music"]]:
		var key: String = pair[0]
		var val := UiKit.label("%d%%" % int(float(a[key]) * 100.0), 16, UiKit.C_TEXT, true)
		var row := HBoxContainer.new()
		row.add_child(UiKit.slider(float(a[key]), 0.0, 1.0, 0.05, func(x):
			val.text = "%d%%" % int(x * 100.0)
			Settings.set_value("audio", key, x)))
		row.add_child(val)
		_body.add_child(UiKit.field(L.t(pair[1]), row))
	_body.add_child(UiKit.field(L.t("Menu music"), UiKit.choice_row(MenuSound.LISTED.map(func(n): return L.t(MenuSound.MUSIC_NAMES[n])), MenuSound.LISTED.find(int(a["menu_tune"])),
		func(i): Settings.set_value("audio", "menu_tune", MenuSound.LISTED[i]))))


func _game() -> void:
	var g: Dictionary = Settings.game
	_body.add_child(UiKit.field("Language", UiKit.label("ENGLISH (STANDARD)", 13, UiKit.C_TEXT, true)))
	var cam_val := UiKit.label("x%.1f" % float(g["camera_speed"]), 16, UiKit.C_TEXT, true)
	var cam_row := HBoxContainer.new()
	cam_row.add_child(UiKit.slider(float(g["camera_speed"]), 0.4, 2.5, 0.1, func(x):
		cam_val.text = "x%.1f" % x
		Settings.set_value("game", "camera_speed", x)))
	cam_row.add_child(cam_val)
	_body.add_child(UiKit.field(L.t("Camera speed"), cam_row))
	_body.add_child(UiKit.check(L.t("Show key help at the start"), bool(g["show_help"]),
		func(on): Settings.set_value("game", "show_help", on)))
	_body.add_child(UiKit.check(L.t("Show event log"), bool(g["show_log"]),
		func(on): Settings.set_value("game", "show_log", on)))
	_body.add_child(UiKit.check(L.t("Show what the men say in bubbles"), bool(g.get("soldier_chats", true)),
		func(on): Settings.set_value("game", "soldier_chats", on)))
	_body.add_child(UiKit.check(L.t("Show ghosts of my men where an order takes them"), bool(g.get("move_ghosts", true)),
		func(on): Settings.set_value("game", "move_ghosts", on)))
	_body.add_child(UiKit.check(L.t("Pause when one of my men goes down"), bool(g["autopause_down"]),
		func(on): Settings.set_value("game", "autopause_down", on)))
	_body.add_child(UiKit.check(L.t("Pause when an enemy tank is spotted"), bool(g["autopause_tank"]),
		func(on): Settings.set_value("game", "autopause_tank", on)))
	_body.add_child(UiKit.check(L.t("Back to normal speed when the enemy shows up"), bool(g.get("slow_on_contact", true)),
		func(on): Settings.set_value("game", "slow_on_contact", on)))
	_body.add_child(UiKit.check(L.t("Move the camera with the mouse at the screen edge"), bool(g.get("edge_pan", true)),
		func(on): Settings.set_value("game", "edge_pan", on)))
	_body.add_child(UiKit.field(L.t("German flag"), UiKit.choice_row([L.t("Historical, 1935-45"), "Balkenkreuz"], int(g["german_flag"]),
		func(i): Settings.set_value("game", "german_flag", i))))
	var flag_note := UiKit.label(L.t("The historical flag carries the swastika, shown only as part of the period. Some countries restrict it."), 13, UiKit.C_DIM)
	flag_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	flag_note.custom_minimum_size = Vector2(520, 0)
	_body.add_child(flag_note)


func _keys() -> void:
	_body.add_child(UiKit.label(L.t("Click a key, then press the new one (Esc cancels). Arrow keys always move the camera; 1-9 select squads and tanks."), 14, UiKit.C_DIM))
	for a in Settings.ACTIONS.keys():
		var b := UiKit.button(Settings.key_name(a), 16, 180.0)
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		var act: String = a
		b.pressed.connect(func():
			if _waiting_button != null:
				_waiting_button.text = Settings.key_name(_waiting_action)
			_waiting_action = act
			_waiting_button = b
			b.text = L.t("press a key..."))
		_body.add_child(UiKit.field(L.t(Settings.ACTIONS[a][1]), b))
	var reset := UiKit.button(L.t("Restore default keys"), 16, 260.0)
	reset.pressed.connect(func():
		for a2 in Settings.ACTIONS.keys():
			Settings.keys[a2] = Settings.ACTIONS[a2][0]
		Settings.set_value("keys", "cam_forward", Settings.keys["cam_forward"])
		_fill())
	_body.add_child(reset)


func _input(event: InputEvent) -> void:
	if _waiting_action == "" or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	get_viewport().set_input_as_handled()
	var code: int = event.physical_keycode
	if code == KEY_ESCAPE:
		_waiting_button.text = Settings.key_name(_waiting_action)
		_waiting_action = ""
		_waiting_button = null
		return
	if code >= KEY_0 and code <= KEY_9:
		return  # digits are kept for selecting squads and tanks
	# Taken by another action? Swap them.
	var other := Settings.action_for_key(code)
	if other != "" and other != _waiting_action:
		Settings.keys[other] = Settings.keys[_waiting_action]
	Settings.set_value("keys", _waiting_action, code)
	_waiting_action = ""
	_waiting_button = null
	_fill()


func _process(_d: float) -> void:
	# Language changed: rebuild in the new language.
	if str(Settings.game["language"]) != _lang:
		_lang = str(Settings.game["language"])
		_build()
