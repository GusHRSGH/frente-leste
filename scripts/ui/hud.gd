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
var soldier_panel
var support_panel: SupportPanel
var diorama_hud: DioramaHud
var _flash_left := 0.0
var _dim: ColorRect
var _alert_box: VBoxContainer
var _alerts: Array = []  # [{node, left, life}]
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
	layer = 20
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
	_alert_box = VBoxContainer.new()
	_alert_box.position = Vector2(12, 52)
	_alert_box.custom_minimum_size = Vector2(280, 0)
	_alert_box.add_theme_constant_override("separation", 5)
	_alert_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_alert_box)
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
		lines.append(L.t("Click a man: his whole squad.  Ctrl+Click or double click: only him.  Drag: a box.  Shift adds"))
		lines.append(L.t("Right click: move & snap cover.  Enemy: fire.  Downed ally: rescue.  Fallen body: resupply.  House: occupy"))
		lines.append(L.t("Right drag: form line along cover.  Shift + right click: numbered waypoints.  Hold right: order wheel"))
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
	if battle != null and "soldier_mode" in battle and battle.soldier_mode != null:
		battle.soldier_mode._say_notice(L.sentence(text), 2.4)
		return
	flash_label.text = L.sentence(text)
	flash_label.visible = true
	flash_label.move_to_front()
	_flash_left = 1.8


## Pushes a clickable dark frosted-glass Tactical Radio Alert card on the top-left.
## Clicking glides the camera smoothly to world_pos and plays a short radio chirp.
func push_alert(title: String, subtitle: String, world_pos: Vector3, col := UiKit.C_ACCENT, secs := 9.0) -> void:
	if _alert_box == null or battle == null or battle.autobattle or battle.background:
		return
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(276, 40)
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.062, 0.074, 0.88)
	sb.border_color = col
	sb.set_border_width_all(1)
	sb.border_width_left = 3
	sb.set_corner_radius_all(1)
	sb.set_content_margin_all(6)
	var sbh := sb.duplicate() as StyleBoxFlat
	sbh.bg_color = Color(0.10, 0.115, 0.135, 0.94)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sbh)
	btn.add_theme_stylebox_override("pressed", sbh)
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 8
	vb.offset_right = -6
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 1)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(vb)
	var t_lbl := UiKit.label(title.to_upper(), 11, col.lightened(0.12), true)
	t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(t_lbl)
	var s_lbl := UiKit.label(subtitle.to_upper(), 9, UiKit.C_DIM, true)
	s_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(s_lbl)
	var wp := world_pos
	btn.pressed.connect(func():
		if battle.sound != null:
			battle.sound.play_ui("radio", -5.5)
		if battle.camera_rig != null and battle.camera_rig.has_method("glide_to"):
			battle.camera_rig.glide_to(wp))
	_alert_box.add_child(btn)
	_alerts.append({"node": btn, "left": secs, "life": secs})
	while _alerts.size() > 4:
		var old: Dictionary = _alerts.pop_front()
		if is_instance_valid(old["node"]):
			old["node"].queue_free()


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

	var pt: int = r["player_team"]
	var w: int = r["winner"]
	var head := ""
	var col := UiKit.C_ACCENT
	if w < 0:
		head = L.t("Draw")
	elif r["spectator"]:
		head = L.tf("%s win", [L.w(r["sides"][w]["name"])])
	elif w == pt:
		head = L.t("Victory")
		col = UiKit.C_GOOD
	else:
		head = L.t("Defeat")
		col = UiKit.C_BAD

	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.052, 0.058, 0.068, 0.94)
	sb.border_color = Color(1.0, 1.0, 1.0, 0.16)
	sb.set_border_width_all(1)
	sb.border_width_top = 3
	sb.set_corner_radius_all(2)
	sb.set_content_margin_all(18)
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(760, 0)
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	_report = p

	var v := UiKit.vbox(10)
	p.add_child(v)

	# Semantic top rule
	var top_rule := ColorRect.new()
	top_rule.color = col
	top_rule.custom_minimum_size = Vector2(0, 2)
	v.add_child(top_rule)

	# Header strip: outcome title + reason on left, operation telemetry stamp on right
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 16)
	v.add_child(hdr)
	var hleft := UiKit.vbox(2)
	hleft.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(hleft)
	hleft.add_child(UiKit.label("AFTER-ACTION STAFF REPORT · EASTERN FRONT", 10, UiKit.C_DIM, true))
	var t := UiKit.title(head.to_upper(), 34)
	t.add_theme_color_override("font_color", col)
	hleft.add_child(t)
	if str(r["reason"]) != "":
		hleft.add_child(UiKit.label(L.sentence(str(r["reason"])), 14, UiKit.C_TEXT))

	var hright := UiKit.vbox(3)
	hright.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr.add_child(hright)
	var a_c: Array = r["sides"][pt].get("commanders", [])
	var diff_lbl := L.t(["Easy", "Normal", "Hard"][clampi(int(r["difficulty"]), 0, 2)]).to_upper()
	var time_lbl := UiKit.label("DURATION  %s" % str(r["time"]), 13, UiKit.C_ACCENT, true)
	time_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hright.add_child(time_lbl)
	var dif_l := UiKit.label("DIFFICULTY  %s" % diff_lbl, 11, UiKit.C_DIM, true)
	dif_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hright.add_child(dif_l)
	if a_c.size() > 0:
		dif_l.text = "%d v %d" % [a_c.size(), (r["sides"][1 - pt]["commanders"] as Array).size()]

	# Side-by-side Faction Executive Summary Cards
	var a: Dictionary = r["sides"][pt]
	var b: Dictionary = r["sides"][1 - pt]
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 12)
	v.add_child(cards)
	cards.add_child(_aar_side_card(a, pt == 0, true))
	cards.add_child(_aar_side_card(b, (1 - pt) == 0, false))

	# Compact Comparative Telemetry Table
	var tbl_wrap := PanelContainer.new()
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color(0.036, 0.042, 0.050, 0.90)
	tsb.border_color = Color(1.0, 1.0, 1.0, 0.10)
	tsb.set_border_width_all(1)
	tsb.set_content_margin_all(10)
	tbl_wrap.add_theme_stylebox_override("panel", tsb)
	v.add_child(tbl_wrap)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 4)
	tbl_wrap.add_child(grid)
	_row(grid, "COMBAT METRIC", L.w(a["name"]).to_upper(), L.w(b["name"]).to_upper(), UiKit.C_ACCENT)
	if a.has("vp"):
		_row(grid, L.t("Victory points / Flags held"), "%s VP · %s flags" % [str(a["vp"]), str(a["flags"])], "%s VP · %s flags" % [str(b["vp"]), str(b["flags"])])
		_row(grid, L.t("Reinforcements deployed"), str(a["bought"]), str(b["bought"]))
	_row(grid, L.t("Wounded saved / Bled out"), "%d / %d" % [int(a["rescued"]), int(a["bled_out"])], "%d / %d" % [int(b["rescued"]), int(b["bled_out"])])
	_row(grid, L.t("Fled / Surrendered"), "%d / %d" % [int(a["fled"]), int(a["surrendered"])], "%d / %d" % [int(b["fled"]), int(b["surrendered"])])
	_row(grid, L.t("Small-arms accuracy"), _pct(int(a["hits"]), int(a["shots"])), _pct(int(b["hits"]), int(b["shots"])))
	_row(grid, L.t("Grenades / Anti-tank throws"), "%d / %d" % [int(a["grenades"]), int(a["at_throws"])], "%d / %d" % [int(b["grenades"]), int(b["at_throws"])])
	if not a["tanks"].is_empty() or not b["tanks"].is_empty():
		_row(grid, L.t("Tank gunnery (shots: hit / pen)"), "%d: %d / %d" % [int(a["tank_shots"]), int(a["tank_hits"]), int(a["pens"])],
			"%d: %d / %d" % [int(b["tank_shots"]), int(b["tank_hits"]), int(b["pens"])])

	# Skirmish: how each commander did
	for team in ([pt, 1 - pt] if a_c.size() + (b.get("commanders", []) as Array).size() > 2 else []):
		for e in r["sides"][team]["commanders"]:
			var t_c: Dictionary = e[1]
			_row(grid, "YOU" if e[0]["human"] else "%s  ·  %s" % [e[0]["name"], L.t(Skirmish.LEVELS[e[0]["level"]])],
				L.tf("%d kills", [t_c["kills"]]), L.tf("%d men, %d tanks lost", [t_c["lost"], t_c["tanks_lost"]]), UiKit.C_GOOD if team == pt else UiKit.C_BAD)

	# Armored Losses & Kills Ledger (compact side-by-side scrollable ledger if tanks participated)
	if not a["tanks"].is_empty() or not b["tanks"].is_empty():
		var sc := ScrollContainer.new()
		sc.custom_minimum_size = Vector2(0, 88)
		sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(sc)
		var tcols := HBoxContainer.new()
		tcols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tcols.add_theme_constant_override("separation", 12)
		sc.add_child(tcols)
		for side: Dictionary in [a, b]:
			var tv := UiKit.vbox(3)
			tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tcols.add_child(tv)
			tv.add_child(UiKit.label("%s ARMOR LEDGER" % L.w(side["name"]).to_upper(), 11, UiKit.C_ACCENT, true))
			if side["tanks"].is_empty():
				tv.add_child(UiKit.label("No armored units deployed", 11, UiKit.C_DIM, true))
			else:
				for tl in side["tanks"]:
					var kills: int = int(tl[2])
					var st_raw := str(tl[1])
					var st_lo := st_raw.to_lower()
					var st_col := UiKit.C_GOOD
					if st_lo.contains("knock") or st_lo.contains("burn") or st_lo.contains("ammunition") or st_lo.contains("abandon") or st_lo.contains("killed"):
						st_col = UiKit.C_BAD
					elif st_lo.contains("track") or st_lo.contains("gun") or st_lo.contains("engine") or st_lo.contains("fire"):
						st_col = UiKit.C_ACCENT
					var tr := HBoxContainer.new()
					tr.add_theme_constant_override("separation", 6)
					tv.add_child(tr)
					var tn := UiKit.label(str(tl[0]), 11, UiKit.C_TEXT, true)
					tn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					tr.add_child(tn)
					var ts := UiKit.label(L.parts(st_raw, ", ").to_upper(), 10, st_col, true)
					tr.add_child(ts)
					if kills > 0:
						var v_s := "★★★" if kills >= 7 else ("★★" if kills >= 4 else ("★" if kills >= 2 else ""))
						var k_str := ("· %s %d K" % [v_s, kills]) if v_s != "" else ("· %d K" % kills)
						tr.add_child(UiKit.label(k_str, 10, Color(0.96, 0.80, 0.30) if v_s != "" else UiKit.C_ACCENT, true))

	# Action Footer
	var sep := ColorRect.new()
	sep.color = Color(1.0, 1.0, 1.0, 0.12)
	sep.custom_minimum_size = Vector2(0, 1)
	v.add_child(sep)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	var again := UiKit.accent_button(L.t("Rematch").to_upper(), 15, 190.0)
	again.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	again.pressed.connect(func():
		if battle.sound != null:
			battle.sound.play_ui("click", -6.0)
		battle.restart())
	var menu := UiKit.button(("Return to campaign" if get_tree().has_meta("front_battle") else L.t("Main menu")).to_upper(), 15, 220.0)
	menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu.pressed.connect(func():
		if battle.sound != null:
			battle.sound.play_ui("click", -6.0)
		battle.go_to_menu())
	var look := UiKit.button(L.t("Inspect battlefield (ESC)").to_upper(), 14, 230.0)
	look.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	look.pressed.connect(func():
		if battle.sound != null:
			battle.sound.play_ui("click", -6.0)
		_report.visible = false
		_dim.visible = false)
	row.add_child(again)
	row.add_child(menu)
	row.add_child(look)

	add_child(p)
	_dim.visible = true
	_center.call_deferred(p)


func _aar_side_card(side: Dictionary, is_german: bool, is_player: bool) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color(0.042, 0.048, 0.058, 0.94)
	csb.border_color = Color(0.32, 0.52, 0.72, 0.85) if is_german else Color(0.76, 0.24, 0.20, 0.85)
	csb.set_border_width_all(1)
	csb.border_width_left = 3
	csb.set_content_margin_all(10)
	card.add_theme_stylebox_override("panel", csb)

	var cv := UiKit.vbox(6)
	card.add_child(cv)
	var title_r := HBoxContainer.new()
	cv.add_child(title_r)
	var fn := UiKit.label(L.w(side["name"]).to_upper(), 14, UiKit.C_TEXT)
	fn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_r.add_child(fn)
	title_r.add_child(UiKit.label("YOUR FORCE" if is_player else "ENEMY FORCE", 10, UiKit.C_ACCENT if is_player else UiKit.C_DIM, true))

	# 4 big headline KPI tiles
	var kpis := HBoxContainer.new()
	kpis.add_theme_constant_override("separation", 10)
	cv.add_child(kpis)
	var lost_tanks := 0
	for tl in side["tanks"]:
		var sl := str(tl[1]).to_lower()
		if sl.contains("knock") or sl.contains("burn") or sl.contains("ammunition") or sl.contains("abandon") or sl.contains("killed"):
			lost_tanks += 1
	var total_tanks: int = side["tanks"].size()
	var kpi_data := [
		["FIGHTING", "%d/%d" % [int(side["alive"]), int(side["started"])], UiKit.C_GOOD],
		["KIA", str(int(side["killed"])), UiKit.C_BAD],
		["WIA", str(int(side["downed"])), UiKit.C_ACCENT],
		["ARMOR", "%d/%d" % [total_tanks - lost_tanks, total_tanks], UiKit.C_TEXT],
	]
	for kd in kpi_data:
		var kb := UiKit.vbox(1)
		kb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		kb.add_child(UiKit.label(str(kd[0]), 9, UiKit.C_DIM, true))
		kb.add_child(UiKit.label(str(kd[1]), 16, kd[2], true))
		kpis.add_child(kb)

	var mvp_txt := _mvp(side)
	cv.add_child(UiKit.label("★ MVP: %s" % mvp_txt, 11, UiKit.C_ACCENT if mvp_txt != "-" else UiKit.C_DIM, true))
	return card


func _row(grid: GridContainer, caption: String, x: String, y: String, col := UiKit.C_TEXT) -> void:
	var c0 := UiKit.label(caption, 12, UiKit.C_DIM)
	c0.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(c0)
	var c1 := UiKit.label(x, 12, col, true)
	c1.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	grid.add_child(c1)
	var c2 := UiKit.label(y, 12, col, true)
	c2.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	grid.add_child(c2)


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
	# Driving a tank or controlling a soldier directly: its own panel replaces the order help & cards.
	var driving: bool = (battle.driver != null and battle.driver.active()) or (battle.soldier_driver != null and battle.soldier_driver.active())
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
		var toast_y := 154.0 if get_tree().paused else 92.0
		flash_label.position = Vector2((vs.x - flash_label.size.x) * 0.5, toast_y)
		flash_label.visible = _flash_left > 0.0
	if not _alerts.is_empty():
		var dt_r := delta / maxf(0.01, Engine.time_scale)
		var kept_a: Array = []
		for al in _alerts:
			var n_btn: Button = al["node"]
			if not is_instance_valid(n_btn):
				continue
			al["left"] = float(al["left"]) - dt_r
			if float(al["left"]) <= 0.0:
				n_btn.queue_free()
				continue
			n_btn.modulate.a = clampf(float(al["left"]) / 1.2, 0.0, 1.0)
			kept_a.append(al)
		_alerts = kept_a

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
