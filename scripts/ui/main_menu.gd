extends Node
## Main menu: a live AI battle plays in the background behind a sober panel.
## Pages: main, new battle (or watch AI vs AI), options.
##
## Test helpers (command line, after --):
##   --menu                 stay in the menu even with other arguments
##   --menu-page=new|watch|options
##   --menu-shot=SECONDS    save a screenshot to --shot-dir and quit

const MAIN_SCENE := "res://scenes/main.tscn"
const BattleScene = preload("res://scenes/main.tscn")

var _ui: CanvasLayer
var _shade: TextureRect
var _panel: PanelContainer
var _body: VBoxContainer
var _page := "main"
var _lang := ""
var _battle: Node
var _static_bg: ColorRect
var _shot_at := -1.0
var _shot_dir := "user://"
var _clock := 0.0
## The form of the next battle (copied into Settings.battle on start).
var _form := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and not args.has("--menu"):
		# Tests and tools start the battle directly.
		get_tree().change_scene_to_file.call_deferred(MAIN_SCENE)
		return
	for a in args:
		if a.begins_with("--menu-page="):
			_page = a.get_slice("=", 1)
		elif a.begins_with("--menu-shot="):
			_shot_at = float(a.get_slice("=", 1))
		elif a.begins_with("--shot-dir="):
			_shot_dir = a.get_slice("=", 1)
		elif a.begins_with("--menu-auto="):
			# Press "start" or "watch" after a moment (tests the menu -> battle path).
			var watch := a.get_slice("=", 1) == "watch"
			get_tree().create_timer(3.0).timeout.connect(func(): _start_battle(watch))
	get_tree().paused = false
	Engine.time_scale = 1.0
	_form = Settings.battle.duplicate()
	_form["spectator"] = false
	if args.has("--menu-capture"):
		_form["mode"] = "capture"
		_form["map"] = "valley500"
	_static_bg = ColorRect.new()
	_static_bg.color = Color(0.16, 0.17, 0.14)
	_static_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg_layer := CanvasLayer.new()
	bg_layer.layer = -10
	bg_layer.add_child(_static_bg)
	add_child(bg_layer)
	_ui = CanvasLayer.new()
	_ui.layer = 10
	add_child(_ui)
	_shade = TextureRect.new()
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.stretch_mode = TextureRect.STRETCH_SCALE
	_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var g := Gradient.new()
	g.set_color(0, Color(0.03, 0.035, 0.03, 0.82))
	g.set_color(1, Color(0.03, 0.035, 0.03, 0.0))
	g.add_point(0.55, Color(0.03, 0.035, 0.03, 0.72))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 256
	gt.height = 4
	_shade.texture = gt
	_ui.add_child(_shade)
	_start_background()
	_build()
	Settings.changed.connect(_on_settings)


func _process(delta: float) -> void:
	_clock += delta
	var vs := get_viewport().get_visible_rect().size
	_shade.position = Vector2.ZERO
	_shade.size = Vector2(minf(1100.0, vs.x * 0.75), vs.y)
	if _panel != null:
		_panel.position = Vector2(60, maxf(30.0, (vs.y - _panel.size.y) * 0.5))
	if _shot_at >= 0.0 and _clock >= _shot_at:
		_shot_at = -1.0
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/menu_%s.png" % [_shot_dir, _page])
		get_tree().quit()


# ---------------------------------------------------------------- background battle

func _start_background() -> void:
	if _battle != null:
		_battle.queue_free()
		_battle = null
	_static_bg.visible = true
	if not bool(Settings.video["menu_background"]):
		return
	Settings.background = true
	_battle = BattleScene.instantiate()
	add_child(_battle)
	_battle.battle_finished.connect(func(): _start_background.call_deferred())
	_static_bg.visible = false


func _on_settings() -> void:
	var want := bool(Settings.video["menu_background"])
	if want != (_battle != null):
		_start_background()
	if str(Settings.game["language"]) != _lang and not _page.begins_with("options"):
		_build()


# ---------------------------------------------------------------- pages

func _build() -> void:
	_lang = str(Settings.game["language"])
	if _panel != null:
		_panel.queue_free()
		_panel = null
	if _page.begins_with("options"):
		var o := OptionsPanel.new()
		if _page.contains(":"):
			o._tab = int(_page.get_slice(":", 1))
		o.closed.connect(func(): _go("main"))
		_panel = o
		_ui.add_child(o)
		return
	_panel = UiKit.panel(0.0)
	(_panel.get_theme_stylebox("panel") as StyleBoxFlat).border_width_top = 0
	(_panel.get_theme_stylebox("panel") as StyleBoxFlat).set_border_width_all(0)
	_ui.add_child(_panel)
	_body = UiKit.vbox(12)
	_panel.add_child(_body)
	var title := UiKit.title(L.t("Eastern Front"), 52)
	title.add_theme_color_override("font_color", UiKit.C_TEXT)
	_body.add_child(title)
	_body.add_child(UiKit.label(L.t("Summer 1941 - Operation Barbarossa"), 18, UiKit.C_ACCENT))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 18)
	_body.add_child(gap)
	match _page:
		"new", "watch":
			_page_battle(_page == "watch")
		_:
			_page_main()


func _go(page: String) -> void:
	_page = page
	_build()


func _page_main() -> void:
	var items := [
		[L.t("New battle"), func(): _go("new")],
		[L.t("Watch AI against AI"), func(): _go("watch")],
		[L.t("Options"), func(): _go("options")],
		[L.t("Quit"), func(): get_tree().quit()],
	]
	for it in items:
		var b := UiKit.button(it[0], 22, 340.0)
		b.pressed.connect(it[1])
		_body.add_child(b)
	(_body.get_child(3) as Button).grab_focus()
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 30)
	_body.add_child(gap)
	_body.add_child(UiKit.label(L.t("Coming next: driving tanks by hand, Panzer III and T-34, off-map artillery."), 14, UiKit.C_DIM))


func _page_battle(watch: bool) -> void:
	_body.add_child(UiKit.label(L.t("Watch AI against AI") if watch else L.t("New battle"), 24, UiKit.C_TEXT))
	var mode_i := 1 if str(_form.get("mode", "platoon")) == "capture" else 0
	var map_i := maxi(0, MapDefs.IDS.find(str(_form.get("map", "village300"))))
	var mode_desc := UiKit.label("", 14, UiKit.C_DIM)
	mode_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mode_desc.custom_minimum_size = Vector2(560, 0)
	var set_mode_desc := func(i: int):
		mode_desc.text = L.t(["Wipe out or rout the enemy platoon.",
			"Five flags. Hold more flags than the enemy and its victory points bleed away. Flags earn command points for reinforcements. About 25 minutes."][i])
	var map_row := UiKit.choice_row([
		L.t("Village on the ridge (300 m)"),
		L.t("River valley (500 m)"),
		"Vila ucraniana (600 m, procedural)",
		"Floresta bielorrussa (520 m, procedural)",
		"Cidade pequena (600 m, procedural)",
		"Travessia do rio (640 m, procedural)",
		"Regiao Frente Leste (1600 m, cidade + regiao)",
	], map_i, func(i): _form["map"] = MapDefs.IDS[i])
	var modes := UiKit.choice_row([L.t("Platoon against platoon"), L.t("Capture points")], mode_i,
		func(i):
			_form["mode"] = ["platoon", "capture"][i]
			set_mode_desc.call(i)
			# The long battle is made for the big map: switch to it (it can be changed back).
			if i == 1 and str(_form.get("map", "")) == "village300":
				_form["map"] = "ukr_village"
				(map_row.get_child(2) as Button).button_pressed = true)
	set_mode_desc.call(mode_i)
	_body.add_child(UiKit.field(L.t("Mode"), modes))
	_body.add_child(mode_desc)
	_body.add_child(UiKit.field(L.t("Map"), map_row))
	var seed_in := LineEdit.new()
	seed_in.placeholder_text = "Aleatoria (ou digite ex: 1941)"
	seed_in.custom_minimum_size = Vector2(260, 32)
	var cur_seed := int(_form.get("seed", -1))
	seed_in.text = str(cur_seed) if cur_seed >= 0 else ""
	seed_in.text_changed.connect(func(txt: String):
		var clean := txt.strip_edges()
		_form["seed"] = int(clean) if clean.is_valid_int() else -1)
	_body.add_child(UiKit.field("Seed do mapa", seed_in))
	if not watch:
		_body.add_child(UiKit.field(L.t("Side"), UiKit.choice_row([L.w("Wehrmacht"), L.w("Red Army")], int(_form["side"]),
			func(i): _form["side"] = i)))
		var desc := UiKit.label("", 14, UiKit.C_DIM)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.custom_minimum_size = Vector2(560, 0)
		var set_desc := func(i: int):
			desc.text = L.t(["Green enemy troops, one tank fewer, slow to react.",
				"Even fight.",
				"Veteran enemy, one extra squad, quick and aggressive commanders."][i])
		_body.add_child(UiKit.field(L.t("Difficulty"), UiKit.choice_row([L.t("Easy"), L.t("Normal"), L.t("Hard")], int(_form["difficulty"]),
			func(i):
				_form["difficulty"] = i
				set_desc.call(i))))
		set_desc.call(int(_form["difficulty"]))
		_body.add_child(desc)
	_body.add_child(UiKit.field(L.t("Weather"), UiKit.choice_row([L.t("Random"), L.t("Evening"), L.t("Misty morning"), L.t("Rain")], int(_form.get("weather", 0)),
		func(i): _form["weather"] = i)))
	_body.add_child(UiKit.field(L.t("Squads per side"), UiKit.choice_row(["1", "2", "3"], int(_form["squads"]) - 1,
		func(i): _form["squads"] = i + 1)))
	_body.add_child(UiKit.field(L.t("Tanks"), UiKit.choice_row([L.t("Yes"), L.t("No")], 0 if _form["tanks"] else 1,
		func(i): _form["tanks"] = i == 0)))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	_body.add_child(gap)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var start := UiKit.button(L.t("Watch") if watch else L.t("Start battle"), 22, 260.0)
	start.pressed.connect(func(): _start_battle(watch))
	var back := UiKit.button(L.t("Back"), 20, 160.0)
	back.pressed.connect(func(): _go("main"))
	row.add_child(start)
	row.add_child(back)
	_body.add_child(row)
	start.grab_focus()


func _start_battle(watch: bool) -> void:
	for k in _form.keys():
		Settings.battle[k] = _form[k]
	Settings.battle["spectator"] = watch
	Settings.background = false
	Settings.save()
	if _battle != null:
		_battle.queue_free()
		_battle = null
	Engine.time_scale = 1.0
	get_tree().paused = false
	# Building a big map takes some seconds: say so before the screen freezes.
	var shade := ColorRect.new()
	shade.color = Color(0.05, 0.05, 0.04, 0.92)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var msg := UiKit.label(L.t("Loading the battlefield..."), 30, UiKit.C_TEXT)
	msg.set_anchors_preset(Control.PRESET_CENTER)
	shade.add_child(msg)
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().change_scene_to_file(MAIN_SCENE)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if _page != "main":
			_go("main")
			get_viewport().set_input_as_handled()
