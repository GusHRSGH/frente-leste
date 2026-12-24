extends CanvasLayer
## Battle HUD: help, pause banner, squad/tank lines, selected men, event log, drag box,
## the ESC pause menu (with options) and the end-of-battle report.

var battle
var mono: SystemFont
var help_label: Label
var pause_label: Label
var info_label: Label
var log_label: Label
var end_label: Label
var flash_label: Label
var drag_rect: ColorRect
var drag_border: ReferenceRect

var capture_ui: CaptureUi
var cards: UnitCards
var tank_panel: TankPanel
var support_panel: SupportPanel
var diorama_hud: DioramaHud
var _flash_left := 0.0
var _dim: ColorRect
var _pause_menu: PanelContainer
var _options: OptionsPanel
var _report: Control
var _pause_text := ""
var _lang := ""
var _was_driving := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mono = UiKit.mono()
	help_label = _label(14)
	help_label.visible = false
	pause_label = _label(22)
	pause_label.visible = false
	info_label = _label(14)
	info_label.visible = false
	log_label = _label(13)
	log_label.visible = false
	end_label = _label(30)
	end_label.visible = false
	flash_label = _label(26)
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
		lines.append(L.tf("%s follow a soldier (zoom in close with the wheel)", [_k("follow")]))
		lines.append(L.tf("%s hide help    ESC menu", [_k("toggle_help")]))
	else:
		var n: int = battle.team_squads[battle.player_team] if battle != null else 3
		lines.append(L.t("LMB select / drag box (click empty ground to deselect)    RMB move (they take cover at the destination)"))
		lines.append(L.tf("RMB on a visible enemy: focus fire    %s throw grenade at cursor (they also throw on their own)", [_k("grenade")]))
		lines.append(L.tf("%s dig in (right-click wheel: dig in over there)", [_k("dig")]))
		lines.append(L.tf("%s stand  %s crouch  %s prone  %s auto posture    %s hold position (no auto cover)", [
			_k("stand"), _k("crouch"), _k("prone"), _k("auto_posture"), _k("hold")]))
		lines.append(L.tf("1-%d select squad, %d+ select tank (twice: centre camera)   %s select all", [n, n + 1, _k("select_all")]))
		lines.append(L.tf("%s pause (orders work while paused)    %s pan  %s/%s rotate  wheel zoom", [
			_k("pause"), pan, _k("cam_rot_left"), _k("cam_rot_right")]))
		lines.append(L.tf("%s / %s slower / faster battle (1/2x, 1x, 2x, 4x)", [_k("speed_down"), _k("speed_up")]))
		lines.append(L.tf("RMB drag: form a line    Shift+RMB: add a waypoint    %s minimap", [_k("toggle_minimap")]))
		lines.append(L.tf("%s follow a soldier (zoom in close with the wheel)", [_k("follow")]))
		if battle != null and battle.capture != null:
			lines.append(L.tf("%s reinforcements (bought with command points; flags earn them)", [_k("reinforce")]))
		lines.append(L.tf("%s drive the selected tank (WASD, mouse aims, RMB sight)", [_k("drive_tank")]))
		lines.append(L.tf("%s artillery and smoke (an officer must see the target)", [_k("support")]))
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

func menu_open() -> bool:
	return (_pause_menu != null and _pause_menu.visible) or (_options != null and _options.visible) \
		or (_report != null and _report.visible)


func toggle_pause_menu() -> void:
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
	_pause_menu = UiKit.panel(0.92)
	_pause_menu.process_mode = Node.PROCESS_MODE_ALWAYS
	var v := UiKit.vbox(10)
	_pause_menu.add_child(v)
	v.add_child(UiKit.title(L.t("Paused"), 28))
	v.add_child(UiKit.label(L.tf("Battle time %s", [battle.time_string()]), 15, UiKit.C_DIM))
	var items := [
		[L.t("Continue"), func(): _close_pause_menu()],
		[L.t("Options"), func(): _open_options()],
		[L.t("Restart battle"), func(): battle.restart()],
		["Return to campaign" if get_tree().has_meta("front_battle") else L.t("Back to main menu"), func(): battle.go_to_menu()],
		[L.t("Quit game"), func(): get_tree().quit()],
	]
	for it in items:
		var b := UiKit.button(it[0], 19, 300.0)
		b.pressed.connect(it[1])
		v.add_child(b)
	add_child(_pause_menu)
	_dim.visible = true
	_center(_pause_menu)
	get_tree().paused = true
	(v.get_child(2) as Button).grab_focus()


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
	info_label.visible = not driving
	if cards != null:
		cards.visible = not driving
	if driving:
		help_label.visible = false
	elif _was_driving:
		help_label.visible = bool(Settings.game["show_help"])
	_was_driving = driving
	# The capture mode's flag bar sits at the top centre: the help goes below it.
	help_label.position = Vector2(12, 96 if capture_ui != null and capture_ui.visible else 10)
	pause_label.position = Vector2((vs.x - pause_label.size.x) * 0.5, info_label.position.y - pause_label.size.y - 18)
	end_label.position = Vector2((vs.x - end_label.size.x) * 0.5, vs.y * 0.4)
	if _flash_left > 0.0:
		_flash_left -= delta / maxf(0.01, Engine.time_scale)
		flash_label.modulate.a = clampf(_flash_left / 0.5, 0.0, 1.0)
		flash_label.position = Vector2((vs.x - flash_label.size.x) * 0.5, vs.y * 0.3)
		flash_label.visible = _flash_left > 0.0

	var lines: Array[String] = []
	var watch_team: int = battle.player_team
	# Squads and tanks are on the unit cards; here: details of the selected men.
	if not battle.selected.is_empty() and battle.selected.size() <= 10:
		lines.append("")
		for s in battle.selected:
			if not is_instance_valid(s):
				continue
			if s.has_method("is_tank"):
				lines.append(" %s - %s, %s" % [s.display_name, s.def["name"], s.def["gun"]["name"]])
				for c in s.crew:
					var st := L.t("KIA") if not c["alive"] else (L.t("bailed out") if c["out"] else "HP %d%s" % [int(c["health"]), L.t(" (changing seats)") if c["moving"] > 0.0 else ""])
					lines.append("   %-28s %-17s %s %-9s %s" % [c["name"], L.w(str(c["title"]).to_lower()), L.t("at"), L.w(s._station_word(c["seat"])), st])
				var mods: Array[String] = []
				for m in s.modules:
					if m["state"] > 0:
						mods.append("%s %s" % [L.w(m["id"]), L.w("destroyed" if m["state"] == 2 else "damaged")])
				for vk in s.vision_damage.keys():
					if s.vision_damage[vk] > 0:
						mods.append(L.w("%s vision %s" % [vk, "smashed" if s.vision_damage[vk] >= 2 else "cracked"]))
				lines.append(L.tf("   Damage: %s   Nerve %d   %s", [", ".join(mods) if not mods.is_empty() else L.t("none"), int(s.nerve),
					L.t("buttoned up") if s.buttoned else L.t("commander head-out")]))
				continue
			lines.append(L.tf(" %-27s %-9s HP %3d  %-7s %2d/%-3d G%d  Morale %3d  Supp %3d  %s", [
				s.display_name, L.w(s.role), int(s.health), s.weapon["name"].left(7),
				s.ammo_mag, s.ammo_reserve, s.grenades, int(s.morale), int(s.suppression), L.sentence(s.status_text())]))
	elif battle.selected.size() > 10:
		lines.append("")
		lines.append(L.tf(" %d men selected", [battle.selected.size()]))
	var own: Array = battle.active_soldiers(watch_team)
	lines.append(L.tf("%s: %d in action    Enemy contacts: %d    Time %s", [
		L.w(battle.team_name(watch_team)), own.size(), battle.visible_enemies(watch_team).size(),
		battle.time_string()]) + ("    x%s" % str(battle.sim_speed) if battle.sim_speed != 1.0 else ""))
	info_label.text = "\n".join(PackedStringArray(lines))
	var cards_h: float = cards.rows_height + 8.0 if cards != null and cards.visible else 0.0
	info_label.position = Vector2(12, vs.y - info_label.size.y - 12 - cards_h)

	# The reinforcements panel takes the right side while it is open.
	log_label.visible = bool(Settings.game["show_log"]) and not (capture_ui != null and capture_ui.panel.visible) \
		and not (support_panel != null and support_panel.panel.visible)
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
