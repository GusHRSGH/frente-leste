extends CanvasLayer
## Battle HUD: help, pause banner, squad/tank lines, selected men, event log, drag box,
## the ESC pause menu (with options) and the end-of-battle report.

var battle
var mono: SystemFont
var help_label: Label
var pause_label: Label
var log_label: Label
var end_label: Label
var flash_label: Label
var drag_rect: ColorRect
var drag_border: ReferenceRect

var capture_ui: CaptureUi
var bar: CommandBar
var tank_panel: TankPanel
var support_panel: SupportPanel
var diorama_hud: DioramaHud
var _flash_left := 0.0
var _dim: ColorRect
var _pause_menu: PanelContainer
var _options: OptionsPanel
var _report: Control
var _kit: InventoryScreen
var _kit_was_hud := true
var _kit_was_bar := true
var _pause_text := ""
var _lang := ""
var _was_driving := false
var _help_before := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mono = UiKit.mono()
	help_label = _label(14)
	help_label.visible = false
	var sheet := UiKit.glass_style(0.9, 10, 1)
	help_label.add_theme_stylebox_override("normal", sheet)
	pause_label = _label(22)
	pause_label.visible = false
	log_label = _label(13)
	log_label.visible = false
	end_label = _label(30)
	end_label.visible = false
	flash_label = _label(18)
	flash_label.visible = false
	drag_rect = ColorRect.new()
	drag_rect.color = Color(1, 1, 1, 0.07)
	drag_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drag_rect.visible = false
	add_child(drag_rect)
	drag_border = ReferenceRect.new()
	drag_border.editor_only = false
	drag_border.border_color = Color(1, 1, 1, 0.8)
	drag_border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drag_border.visible = false
	add_child(drag_border)
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.55)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.visible = false
	add_child(_dim)
	diorama_hud = DioramaHud.new()
	diorama_hud.battle = battle
	add_child(diorama_hud)
	var perf := PerfOverlay.new()
	perf.battle_ref = battle
	add_child(perf)
	_build_help()
	Settings.changed.connect(_on_settings)


func _label(size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", mono)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(0.93, 0.92, 0.88))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func _on_settings() -> void:
	_build_help()
	pause_label.text = L.sentence(_pause_text)
	if str(Settings.game["language"]) != _lang and _pause_menu != null and _pause_menu.visible:
		_open_pause_menu()  # rebuild in the new language


func _k(a: String) -> String:
	return Settings.key_name(a)


func _build_help() -> void:
	_lang = str(Settings.game["language"])
	var lines: Array[String] = []
	var pan := _k("cam_forward") + _k("cam_left") + _k("cam_back") + _k("cam_right")
	if battle != null and battle.spectator:
		lines.append(L.t("SPECTATOR - AI against AI"))
		lines.append(L.tf("%s / %s slower / faster    %s pause", [_k("speed_down"), _k("speed_up"), _k("pause")]))
		lines.append(L.tf("%s pan  %s/%s rotate  wheel zoom", [pan, _k("cam_rot_left"), _k("cam_rot_right")]))
		lines.append(L.tf("%s follow a soldier, squad or tank   %s the next one", [_k("follow"), _k("follow_next")]))
		lines.append(L.tf("%s hide help    ESC menu", [_k("toggle_help")]))
	else:
		var n: int = battle.team_squads[battle.player_team] if battle != null else 3
		lines.append(L.t("Click a man: his whole squad.  Double click: only him.  Drag: a box.  Shift adds"))
		lines.append(L.t("Right click: go there and take cover.  On an enemy: fire at him.  In a house: occupy it"))
		lines.append(L.t("Right drag: form a line.  Shift + right click: add a point.  Hold right: order wheel"))
		lines.append(L.tf("%s assault  %s run  %s sneak  %s defend  %s fall back  %s grenade: then click where", [
			_k("order_assault"), _k("order_run"), _k("order_sneak"), _k("order_defend"), _k("order_fall_back"), _k("grenade")]))
		lines.append(L.tf("%s hold  %s dig in  %s flag  %s stand  %s crouch  %s prone  %s each his own posture", [
			_k("hold"), _k("dig"), _k("raise_flag"), _k("stand"), _k("crouch"), _k("prone"), _k("auto_posture")]))
		lines.append(L.tf("1-9 squads and tanks (twice: go there)   Ctrl + 1-9 make a group   %s select all", [_k("select_all")]))
		lines.append(L.tf("%s or the screen edge: move (Shift faster)   %s/%s or middle button: turn   wheel: zoom", [pan, _k("cam_rot_left"), _k("cam_rot_right")]))
		lines.append(L.tf("%s reinforcements   %s artillery and smoke   %s drive the tank   %s follow   %s map", [
			_k("reinforce"), _k("support"), _k("drive_tank"), _k("follow"), _k("toggle_minimap")]))
		lines.append(L.tf("%s pause (orders work while paused)   %s / %s slower / faster", [_k("pause"), _k("speed_down"), _k("speed_up")]))
		lines.append(L.tf("%s hide help    %s restart    ESC menu", [_k("toggle_help"), _k("restart")]))
	help_label.text = "\n".join(PackedStringArray(lines))


func toggle_help() -> void:
	help_label.visible = not help_label.visible


func set_paused(_p: bool, text := "") -> void:
	# Prototype bottom-screen pause text removed permanently:
	# DioramaHud's top-center "PAUSED / SPACE to carry on" banner handles pause state cleanly.
	_pause_text = text
	if pause_label != null:
		pause_label.visible = false


func show_end(text: String) -> void:
	end_label.text = L.sentence(text)
	end_label.visible = true


## Short message in the middle of the screen (speed changes and the like).
func flash(text: String) -> void:
	flash_label.text = L.sentence(text)
	flash_label.visible = true
	_flash_left = 1.6


func set_drag(rect: Rect2, on: bool) -> void:
	drag_rect.visible = on
	drag_border.visible = on
	drag_rect.position = rect.position
	drag_rect.size = rect.size
	drag_border.position = rect.position
	drag_border.size = rect.size


# ---------------------------------------------------------------- pause menu

## The dark sheet behind the menus covers everything else.
func dim_to_front() -> void:
	_dim.move_to_front()


func menu_open() -> bool:
	return (_pause_menu != null and _pause_menu.visible) or (_options != null and _options.visible) \
		or (_report != null and _report.visible) or _kit != null


## What one of our men wears and carries. The battle waits meanwhile.
func open_inventory(s) -> void:
	if menu_open() or not InventoryScreen.can_open(s):
		return
	_kit = InventoryScreen.new()
	_kit.battle = battle
	add_child(_kit)
	_kit.closed.connect(close_inventory)
	_kit.open(s)
	if diorama_hud != null:
		_kit_was_hud = diorama_hud.visible
		diorama_hud.visible = false
	if bar != null:
		_kit_was_bar = bar.visible
		bar.visible = false
	get_tree().paused = true


func close_inventory() -> void:
	if _kit != null:
		if battle != null and battle.sound != null:
			battle.sound.play_ui("bag_close", -6.5)
		_kit.queue_free()
		_kit = null
	if diorama_hud != null:
		diorama_hud.visible = _kit_was_hud
	if bar != null:
		bar.visible = _kit_was_bar
	get_tree().paused = battle._user_paused


func toggle_pause_menu() -> void:
	if _kit != null:
		close_inventory()
		return
	if _options != null and _options.visible:
		_close_options()
		return
	if _report != null:
		# After the battle ESC hides / shows the report, to look at the field.
		_report.visible = not _report.visible
		_dim.visible = _report.visible
		return
	if _pause_menu != null and _pause_menu.visible:
		_close_pause_menu()
	else:
		_open_pause_menu()


func _open_pause_menu() -> void:
	if _pause_menu != null:
		_pause_menu.queue_free()
	if battle != null and battle.sound != null:
		battle.sound.play_ui("click", -8.0)
	_pause_menu = UiKit.panel(0.92)
	_pause_menu.process_mode = Node.PROCESS_MODE_ALWAYS
	var v := UiKit.vbox(10)
	_pause_menu.add_child(v)
	var top_bar := ColorRect.new()
	top_bar.color = UiKit.C_ACCENT
	top_bar.custom_minimum_size = Vector2(0, 2)
	v.add_child(top_bar)
	v.add_child(UiKit.title(L.t("Paused"), 26))
	v.add_child(UiKit.label(L.tf("BATTLE TIME  %s", [battle.time_string()]), 12, UiKit.C_DIM, true))
	var div := ColorRect.new()
	div.color = Color(1.0, 1.0, 1.0, 0.10)
	div.custom_minimum_size = Vector2(0, 1)
	v.add_child(div)
	var items := [
		[L.t("Continue"), func(): _close_pause_menu(), true],
		[L.t("Options"), func(): _open_options(), false],
		[L.t("Restart battle"), func(): battle.restart(), false],
		["Return to campaign" if get_tree().has_meta("front_battle") else L.t("Back to main menu"), func(): battle.go_to_menu(), false],
		[L.t("Quit game"), func(): get_tree().quit(), false],
	]
	var first_btn: Button = null
	for it in items:
		var b: Button = UiKit.accent_button(it[0], 16, 300.0) if bool(it[2]) else UiKit.button(it[0], 16, 300.0)
		var cb: Callable = it[1]
		b.pressed.connect(func():
			if battle != null and battle.sound != null:
				battle.sound.play_ui("click", -8.0)
			cb.call())
		v.add_child(b)
		if first_btn == null:
			first_btn = b
	add_child(_pause_menu)
	_dim.visible = true
	_center(_pause_menu)
	get_tree().paused = true
	if first_btn != null:
		first_btn.grab_focus()


func _close_pause_menu() -> void:
	if _pause_menu != null:
		_pause_menu.queue_free()
		_pause_menu = null
	_dim.visible = false
	get_tree().paused = battle._user_paused


func _open_options() -> void:
	if _pause_menu != null:
		_pause_menu.visible = false
	_options = OptionsPanel.new()
	_options.closed.connect(_close_options)
	add_child(_options)
	_center(_options)


func _close_options() -> void:
	if _options != null:
		_options.queue_free()
		_options = null
	_open_pause_menu()


func _center(c: Control) -> void:
	c.reset_size()
	await get_tree().process_frame
	if not is_instance_valid(c):
		return
	var vs := get_viewport().get_visible_rect().size
	c.position = ((vs - c.size) * 0.5).floor()


# ---------------------------------------------------------------- end report

func show_report(r: Dictionary) -> void:
	if _pause_menu != null:
		_close_pause_menu()
	if _report != null:
		_report.queue_free()
	var p := UiKit.panel(0.94)
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	_report = p
	var v := UiKit.vbox(8)
	p.add_child(v)
	var pt: int = r["player_team"]
	var w: int = r["winner"]
	var head := ""
	var col := UiKit.C_TEXT
	if w < 0:
		head = L.t("Draw")
	elif r["spectator"]:
		head = L.tf("%s win", [L.w(r["sides"][w]["name"])])
		col = UiKit.C_ACCENT
	elif w == pt:
		head = L.t("Victory")
		col = UiKit.C_GOOD
	else:
		head = L.t("Defeat")
		col = UiKit.C_BAD
	var t := UiKit.title(head, 40)
	t.add_theme_color_override("font_color", col)
	v.add_child(t)
	if str(r["reason"]) != "":
		v.add_child(UiKit.label(L.sentence(str(r["reason"])), 17, UiKit.C_TEXT))
	v.add_child(UiKit.label(L.tf("Battle time %s    Difficulty: %s", [r["time"], L.t(["Easy", "Normal", "Hard"][int(r["difficulty"])])]), 15, UiKit.C_DIM))
	v.add_child(HSeparator.new())

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 40)
	grid.add_theme_constant_override("v_separation", 3)
	v.add_child(grid)
	var a: Dictionary = r["sides"][pt]
	var b: Dictionary = r["sides"][1 - pt]
	_row(grid, "", L.w(a["name"]), L.w(b["name"]), UiKit.C_ACCENT)
	if a.has("vp"):
		_row(grid, L.t("Victory points left"), str(a["vp"]), str(b["vp"]))
		_row(grid, L.t("Flags held at the end"), str(a["flags"]), str(b["flags"]))
		_row(grid, L.t("Reinforcements called"), str(a["bought"]), str(b["bought"]))
		_row(grid, L.t("Men in the battle"), str(a["started"]), str(b["started"]))
	else:
		_row(grid, L.t("Riflemen at the start"), str(a["started"]), str(b["started"]))
	_row(grid, L.t("Still fighting"), str(a["alive"]), str(b["alive"]))
	_row(grid, L.t("Killed"), str(a["killed"]), str(b["killed"]))
	_row(grid, L.t("Wounded and down"), str(a["downed"]), str(b["downed"]))
	_row(grid, L.t("Wounded saved"), str(a["rescued"]), str(b["rescued"]))
	_row(grid, L.t("Bled to death"), str(a["bled_out"]), str(b["bled_out"]))
	_row(grid, L.t("Fled / surrendered"), "%d / %d" % [a["fled"], a["surrendered"]], "%d / %d" % [b["fled"], b["surrendered"]])
	_row(grid, L.t("Rifle and MG accuracy"), _pct(a["hits"], a["shots"]), _pct(b["hits"], b["shots"]))
	_row(grid, L.t("Grenades / anti-tank throws"), "%d / %d" % [a["grenades"], a["at_throws"]], "%d / %d" % [b["grenades"], b["at_throws"]])
	if not a["tanks"].is_empty() or not b["tanks"].is_empty():
		_row(grid, L.t("Tank shots: hit / penetrated"), "%d: %d / %d" % [a["tank_shots"], a["tank_hits"], a["pens"]],
			"%d: %d / %d" % [b["tank_shots"], b["tank_hits"], b["pens"]])
	_row(grid, L.t("Best soldier"), _mvp(a), _mvp(b))

	for side in [a, b]:
		if side["tanks"].is_empty():
			continue
		v.add_child(HSeparator.new())
		v.add_child(UiKit.label(L.tf("%s tanks", [L.w(side["name"])]), 16, UiKit.C_ACCENT))
		for tl in side["tanks"]:
			var kills: int = tl[2]
			var st := L.parts(str(tl[1]), ", ")
			v.add_child(UiKit.label("  %-22s %s%s" % [tl[0], st, (L.tf("  - %d kills", [kills]) if kills > 0 else "")], 14, UiKit.C_TEXT, true))

	v.add_child(HSeparator.new())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var again := UiKit.button(L.t("Rematch"), 19, 200.0)
	again.pressed.connect(func(): battle.restart())
	var menu := UiKit.button("Return to campaign" if get_tree().has_meta("front_battle") else L.t("Main menu"), 19, 200.0)
	menu.pressed.connect(func(): battle.go_to_menu())
	var look := UiKit.button(L.t("Look at the field (ESC)"), 19, 260.0)
	look.pressed.connect(func():
		_report.visible = false
		_dim.visible = false)
	row.add_child(again)
	row.add_child(menu)
	row.add_child(look)
	v.add_child(row)
	add_child(p)
	_dim.visible = true
	_center(p)


func _row(grid: GridContainer, caption: String, x: String, y: String, col := UiKit.C_TEXT) -> void:
	grid.add_child(UiKit.label(caption, 15, UiKit.C_DIM))
	grid.add_child(UiKit.label(x, 15, col, true))
	grid.add_child(UiKit.label(y, 15, col, true))


func _pct(hits: int, shots: int) -> String:
	if shots <= 0:
		return "-"
	return "%d%%  (%d/%d)" % [int(round(100.0 * hits / shots)), hits, shots]


func _mvp(side: Dictionary) -> String:
	if str(side["mvp"]) == "":
		return "-"
	return L.tf("%s (%d kills)", [side["mvp"], side["mvp_kills"]])


# ---------------------------------------------------------------- per frame

func _process(delta: float) -> void:
	if battle == null:
		return
	var vs := get_viewport().get_visible_rect().size
	# Driving a tank: its own panel replaces the order help, the unit lines and the cards.
	var driving: bool = battle.driver != null and battle.driver.active()
	if driving and not _was_driving:
		_help_before = help_label.visible
		help_label.visible = false
	elif _was_driving and not driving:
		help_label.visible = _help_before
	_was_driving = driving
	# The capture mode's flag bar sits at the top centre: the help goes below it.
	help_label.position = Vector2(12, 150)
	end_label.position = Vector2((vs.x - end_label.size.x) * 0.5, vs.y * 0.4)
	if _flash_left > 0.0:
		_flash_left -= delta / maxf(0.01, Engine.time_scale)
		flash_label.modulate.a = clampf(_flash_left / 0.5, 0.0, 1.0)
		flash_label.position = Vector2((vs.x - flash_label.size.x) * 0.5, vs.y - 190.0)
		flash_label.visible = _flash_left > 0.0

	if log_label.visible:
		var ev: Array = battle.event_log
		var start := maxi(0, ev.size() - 9)
		var shown: PackedStringArray = []
		for e in ev.slice(start):
			shown.append(L.log_line(e))
		log_label.text = "\n".join(shown)
		log_label.position = Vector2(vs.x - log_label.size.x - 12, 10)
		# Long lines would run over the help text: drop the log below it.
		if help_label.visible and log_label.position.x < help_label.position.x + help_label.size.x + 16:
			log_label.position.y = help_label.position.y + help_label.size.y + 10
		elif capture_ui != null and capture_ui.visible and log_label.position.x < vs.x * 0.5 + CaptureUi.BAR_W * 0.5 + 10:
			log_label.position.y = 96
