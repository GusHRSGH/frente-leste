class_name DioramaHud
extends Control
## Complete frosted-glass tactical RTS In-Game HUD (Defilade-inspired diorama UI):
## - Top-Left: MENU | TIPS | PING | RESUME [SPACE] + compact unit/squad quick-cards
## - Top-Center: Geometric scoreboard (TICKETS | A B C diamonds | ENEMY) + timer/status + PAUSED banner
## - Top-Right: SUPPLY (+rate/min) | MEN | ARMY | sector dots
## - Mid-Right (below diamond minimap): 3-column Structures / Reinforcements build grid
## - Bottom-Left: DIRECT CONTROL toggle bar + selected squad roster card + "+ CREATE SQUAD"

var battle
var _top_pause_btn: Button
var _quick_box: HFlowContainer
var _tickets_ally: Label
var _tickets_enemy: Label
var _tickets_bar_ally: ColorRect
var _tickets_bar_enemy: ColorRect
var _flag_row: HBoxContainer
var _sub_status: Label
var _pause_pill: PanelContainer
var _supply_val: Label
var _supply_rate: Label
var _men_val: Label
var _army_val: Label
var _sector_dots: HBoxContainer
var _dc_toggle: CheckButton
var _sq_title: Label
var _sq_count: Label
var _sq_status: Label
var _sq_roster: VBoxContainer
var _build_grid: GridContainer
var _build_tab := 0
var _cards: Array = []  # [button, item] of the open tab
var _cards_for = null
var _supply_box: Control
var _supply_cap: Label
var _ally_cap: Label
var _enemy_cap: Label
var _pause_title: Label
var _pause_sub: Label
var _sq_card: Control
var _acc := 0.0
var _top_right_panel: Control
var _build_panel: Control
var _squad_panel: Control
var _cmd_pill: PanelContainer
var _cmd_val: Label
var _strategic_blend := 0.0
var _last_flags_sig := ""
var _last_quick_sig := ""
var _last_roster_sig := ""


func _ready() -> void:
	if battle != null and battle.mode == "armour":
		_build_tab = 1
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists("res://assets/ui/tactical_theme.tres"):
		theme = load("res://assets/ui/tactical_theme.tres") as Theme
	_build_top_left()
	_build_top_center()
	_build_top_right()
	_build_right_menu()
	_build_bottom_left()
	_build_strategic_cmd_pill()


func _build_strategic_cmd_pill() -> void:
	_cmd_pill = PanelContainer.new()
	_cmd_pill.add_theme_stylebox_override("panel", UiKit.glass_style(0.76, 6, 1))
	_cmd_pill.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_cmd_pill.offset_left = 14
	_cmd_pill.offset_top = -42
	_cmd_pill.offset_right = 154
	_cmd_pill.offset_bottom = -14
	_cmd_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cmd_pill.visible = false
	add_child(_cmd_pill)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	_cmd_pill.add_child(hb)
	hb.add_child(UiKit.label("▣ COMMAND", 10, UiKit.C_DIM, true))
	_cmd_val = UiKit.label("0", 11, UiKit.C_TEXT, true)
	hb.add_child(_cmd_val)


func _mini_btn(txt: String, on_click: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE  # or SPACE would press the last one clicked instead of pausing
	b.add_theme_font_override("font", UiKit.sans())
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", UiKit.C_TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", UiKit.C_ACCENT)
	var n := UiKit.glass_style(0.74, 5, 1)
	n.content_margin_left = 9
	n.content_margin_right = 9
	var h := UiKit.glass_style(0.92, 5, 1)
	h.border_color = UiKit.C_BORDER_HI
	h.content_margin_left = 9
	h.content_margin_right = 9
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", h)
	b.add_theme_stylebox_override("focus", n)
	b.pressed.connect(on_click)
	return b


# ---------------------------------------------------------------- 1. Top-Left

var _speed_btns: Array = []


func _build_top_left() -> void:
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_TOP_LEFT)
	vb.offset_left = 14
	vb.offset_top = 12
	vb.offset_right = 340
	vb.offset_bottom = 170
	vb.add_theme_constant_override("separation", 8)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vb)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 5)
	bar.add_child(_mini_btn("MENU", func():
		if battle != null and battle.hud != null:
			battle.hud.toggle_pause_menu()))
	bar.add_child(_mini_btn("TIPS", func():
		if battle != null and battle.hud != null:
			battle.hud.toggle_help()))
	bar.add_child(_mini_btn("◇ PING", func():
		if battle != null:
			battle.log_event("Tactical ping sent")))
	_top_pause_btn = _mini_btn("PAUSE  SPACE", func():
		if battle != null:
			battle.set_game_paused(not battle._user_paused))
	bar.add_child(_top_pause_btn)
	vb.add_child(bar)

	# How fast the battle runs (keys - and =).
	var pace := HBoxContainer.new()
	pace.add_theme_constant_override("separation", 5)
	for v in battle.SPEEDS:
		var sb := _mini_btn("½x" if v == 0.5 else "%dx" % int(v), func(): battle.set_speed(v))
		sb.custom_minimum_size = Vector2(38, 0)
		sb.tooltip_text = "Battle speed  (%s slower, %s faster)" % [Settings.key_name("speed_down").to_upper(), Settings.key_name("speed_up").to_upper()]
		pace.add_child(sb)
		_speed_btns.append([sb, v])
	vb.add_child(pace)

	_quick_box = HFlowContainer.new()
	_quick_box.add_theme_constant_override("h_separation", 6)
	_quick_box.add_theme_constant_override("v_separation", 6)
	_quick_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_quick_box)


# ---------------------------------------------------------------- 2. Top-Center Scoreboard & Pause

func _build_top_center() -> void:
	var center := VBoxContainer.new()
	center.set_anchors_preset(Control.PRESET_CENTER_TOP)
	center.offset_left = -210
	center.offset_top = 10
	center.offset_right = 210
	center.offset_bottom = 160
	center.alignment = BoxContainer.ALIGNMENT_BEGIN
	center.add_theme_constant_override("separation", 5)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	# Geometric scoreboard strip: TICKETS | A B C | ENEMY
	var board := PanelContainer.new()
	board.add_theme_stylebox_override("panel", UiKit.glass_style(0.78, 8, 1))
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(board)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	board.add_child(hb)

	# Ally tickets
	var al := VBoxContainer.new()
	al.custom_minimum_size = Vector2(92, 0)
	_tickets_ally = UiKit.label("500", 20, UiKit.C_TEXT, false)
	al.add_child(_tickets_ally)
	_ally_cap = UiKit.label("TICKETS", 9, UiKit.C_DIM, true)
	al.add_child(_ally_cap)
	_tickets_bar_ally = ColorRect.new()
	_tickets_bar_ally.color = UiKit.C_GOOD
	_tickets_bar_ally.custom_minimum_size = Vector2(88, 2)
	al.add_child(_tickets_bar_ally)
	hb.add_child(al)

	# Center diamonds (capture points A B C...)
	_flag_row = HBoxContainer.new()
	_flag_row.add_theme_constant_override("separation", 10)
	_flag_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_child(_flag_row)

	# Enemy tickets
	var en := VBoxContainer.new()
	en.custom_minimum_size = Vector2(92, 0)
	_tickets_enemy = UiKit.label("500", 20, UiKit.C_TEXT, false)
	_tickets_enemy.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	en.add_child(_tickets_enemy)
	var el := UiKit.label("ENEMY", 9, UiKit.C_DIM, true)
	_enemy_cap = el
	el.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	en.add_child(el)
	_tickets_bar_enemy = ColorRect.new()
	_tickets_bar_enemy.color = UiKit.C_BAD
	_tickets_bar_enemy.custom_minimum_size = Vector2(88, 2)
	en.add_child(_tickets_bar_enemy)
	hb.add_child(en)

	# Sub-bar: timer + zone status
	var sub_p := PanelContainer.new()
	var sb_sub := UiKit.glass_style(0.72, 4, 1)
	sb_sub.content_margin_left = 12
	sb_sub.content_margin_right = 12
	sub_p.add_theme_stylebox_override("panel", sb_sub)
	sub_p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sub_p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sub_status = UiKit.label("00:00", 11, UiKit.C_TEXT, true)
	sub_p.add_child(_sub_status)
	center.add_child(sub_p)

	# Central PAUSED banner pill
	_pause_pill = PanelContainer.new()
	var psb := UiKit.glass_style(0.86, 10, 2)
	psb.content_margin_left = 26
	psb.content_margin_right = 26
	_pause_pill.add_theme_stylebox_override("panel", psb)
	_pause_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_pause_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_pill.visible = false
	var pv := VBoxContainer.new()
	pv.alignment = BoxContainer.ALIGNMENT_CENTER
	var pt := UiKit.label("P A U S E D", 20, UiKit.C_TEXT, false)
	pt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var ps := UiKit.label(StringsEN.PAUSE_SUB, 11, UiKit.C_DIM, true)
	ps.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_title = pt
	_pause_sub = ps
	pv.add_child(pt)
	pv.add_child(ps)
	_pause_pill.add_child(pv)
	center.add_child(_pause_pill)


# ---------------------------------------------------------------- 3. Top-Right Resources

func _build_top_right() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.glass_style(0.78, 8, 1))
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -296
	panel.offset_top = 10
	panel.offset_right = -14
	panel.offset_bottom = 56
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	_top_right_panel = panel

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	panel.add_child(hb)

	# SUPPLY + rate/min
	var sbox := VBoxContainer.new()
	var sr := HBoxContainer.new()
	sr.add_theme_constant_override("separation", 4)
	_supply_val = UiKit.label("200", 16, UiKit.C_TEXT, false)
	_supply_rate = UiKit.label("+45/MIN", 10, UiKit.C_GOOD, true)
	_supply_rate.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	sr.add_child(_supply_val)
	sr.add_child(_supply_rate)
	sbox.add_child(sr)
	_supply_cap = UiKit.label("SUPPLY", 9, UiKit.C_DIM, true)
	sbox.add_child(_supply_cap)
	_supply_box = sbox
	hb.add_child(sbox)

	# MEN
	var mbox := VBoxContainer.new()
	_men_val = UiKit.label("30", 16, UiKit.C_TEXT, false)
	mbox.add_child(_men_val)
	mbox.add_child(UiKit.label("MEN", 9, UiKit.C_DIM, true))
	hb.add_child(mbox)

	# ARMY
	var abox := VBoxContainer.new()
	_army_val = UiKit.label("30/60", 16, UiKit.C_TEXT, false)
	abox.add_child(_army_val)
	abox.add_child(UiKit.label("TANKS", 9, UiKit.C_DIM, true))
	hb.add_child(abox)

	# Mini sector indicators
	_sector_dots = HBoxContainer.new()
	_sector_dots.add_theme_constant_override("separation", 5)
	_sector_dots.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_child(_sector_dots)


# ---------------------------------------------------------------- 5. Mid/Bottom-Right 3-Column Build/Reinforce Grid

func _build_right_menu() -> void:
	var wrap := VBoxContainer.new()
	_build_panel = wrap
	wrap.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	wrap.offset_left = -284
	wrap.offset_top = -310
	wrap.offset_right = -14
	wrap.offset_bottom = -16
	wrap.add_theme_constant_override("separation", 6)
	add_child(wrap)

	# Category tabs (ONLY functional tactical reinforcements & support — non-functional STRUCT removed!)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	var tnames := ["INFANTRY", "ARMOR", "SUPPORT"]
	for i in range(tnames.size()):
		var idx := i
		var tb := _mini_btn(tnames[i], func():
			_build_tab = idx
			_rebuild_build_grid())
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(tb)
	wrap.add_child(tabs)

	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.glass_style(0.76, 8, 1))
	wrap.add_child(p)

	_build_grid = GridContainer.new()
	_build_grid.columns = 3
	_build_grid.add_theme_constant_override("h_separation", 6)
	_build_grid.add_theme_constant_override("v_separation", 6)
	p.add_child(_build_grid)
	_rebuild_build_grid()


## The cards are what this side can really call for: factions.json, through Capture or Platoon.
func _rebuild_build_grid() -> void:
	for c in _build_grid.get_children():
		c.queue_free()
	_cards.clear()
	if battle == null or battle.support == null:
		return
	var team: int = battle.player_team
	var items: Array = []
	if _build_tab == 2:
		items = battle.support.catalog(team)
	elif battle.army() != null:
		items = battle.army().catalog(team).filter(func(it): return it.has("tank") == (_build_tab == 1))
	for it in items:
		_build_grid.add_child(_buy_card(it, team))


func _buy_card(it: Dictionary, team: int) -> Button:
	var card := Button.new()
	card.custom_minimum_size = Vector2(82, 86)
	card.focus_mode = Control.FOCUS_NONE
	var st := UiKit.glass_style(0.86, 4, 1)
	st.bg_color = Color(0.11, 0.12, 0.13, 0.92)
	var hov := st.duplicate() as StyleBoxFlat
	hov.border_color = UiKit.C_ACCENT
	card.add_theme_stylebox_override("normal", st)
	card.add_theme_stylebox_override("hover", hov)
	card.add_theme_stylebox_override("pressed", hov)
	var pic := ArmyPicker.thumb(team, it["id"]) if _build_tab != 2 else null
	if pic != null:
		var tr := TextureRect.new()
		tr.texture = pic
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.offset_top = 4
		tr.offset_bottom = -15
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(tr)
	else:
		var mid := TacticalCardIcon.new()
		mid.icon_id = "smoke" if it.has("smoke") else ("mortar_barrage" if str(it["id"]).contains("mortar") else "artillery")
		mid.set_anchors_preset(Control.PRESET_FULL_RECT)
		mid.offset_top = 14
		mid.offset_bottom = -16
		card.add_child(mid)
	var cost_l := UiKit.label(str(int(it["cost"])), 11, UiKit.C_ACCENT, true)
	cost_l.position = Vector2(5, 2)
	card.add_child(cost_l)
	var nm := UiKit.label(str(it["name"]).to_upper(), 9, UiKit.C_TEXT, true)
	nm.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	nm.offset_left = 4
	nm.offset_top = -15
	nm.offset_bottom = -2
	nm.clip_text = true
	card.add_child(nm)
	card.tooltip_text = str(it["name"]) if _build_tab == 2 else ArmyPicker.describe(team, it)
	var tab := _build_tab
	card.pressed.connect(func(): _use_card(it, tab))
	_cards.append([card, it])
	return card


func _use_card(it: Dictionary, tab: int) -> void:
	if battle.autobattle or battle.game_over:
		return
	var team: int = battle.player_team
	var why := ""
	if tab == 2:
		why = battle.support.cannot_call(team, it)
		if why == "":
			battle.support.pending = it
			battle.hud.flash(L.tf("%s: click the target (right click cancels)", [L.w(str(it["name"]))]))
	elif battle.platoon != null:
		why = battle.platoon.pick(it)
		if why == "" and not battle.platoon.deploying:
			battle.hud.flash("%s: %d s" % [L.w(str(it["name"])), int(it.get("arrive", 30))])
	else:
		why = battle.capture.cannot_buy(team, it)
		if why == "":
			battle.capture.buy(team, it)
			battle.hud.flash("%s: %d s" % [L.w(str(it["name"])), int(it.get("arrive", 30))])
	if why != "":
		battle.hud.flash(L.t(why).capitalize())
	_refresh()


# ---------------------------------------------------------------- 6. Bottom-Left Direct Control & Squad Card

func _build_bottom_left() -> void:
	var vb := VBoxContainer.new()
	_squad_panel = vb
	vb.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	vb.offset_left = 14
	vb.offset_top = -245
	vb.offset_right = 278
	vb.offset_bottom = -14
	vb.alignment = BoxContainer.ALIGNMENT_END
	vb.add_theme_constant_override("separation", 6)
	add_child(vb)

	# DIRECT CONTROL toggle bar
	var dc_p := PanelContainer.new()
	dc_p.add_theme_stylebox_override("panel", UiKit.glass_style(0.78, 6, 1))
	var dch := HBoxContainer.new()
	var dcl := UiKit.label("⌖ DIRECT CONTROL", 11, UiKit.C_TEXT, true)
	dcl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dcl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dch.add_child(dcl)
	_dc_toggle = CheckButton.new()
	_dc_toggle.toggled.connect(func(on: bool):
		if battle == null:
			return
		if on:
			var picked_tank = null
			for tk in battle.selected + battle.tanks:
				if not tk.has_method("is_tank"):
					continue
				if tk != null and is_instance_valid(tk) and tk.is_alive() and int(tk.team) == int(battle.player_team):
					picked_tank = tk
					break
			if picked_tank != null:
				battle.driver.start(picked_tank)
			elif not battle.selected.is_empty():
				battle.camera_rig.follow = battle.selected[0]
				battle.camera_rig.distance = 12.0
		else:
			if battle.driver != null and battle.driver.active():
				battle.driver.stop()
			battle.camera_rig.follow = null)
	dch.add_child(_dc_toggle)
	dc_p.add_child(dch)
	vb.add_child(dc_p)

	# Selected Squad Card
	var sq_p := PanelContainer.new()
	sq_p.add_theme_stylebox_override("panel", UiKit.glass_style(0.80, 10, 1))
	var sqv := VBoxContainer.new()
	sqv.add_theme_constant_override("separation", 5)
	sq_p.add_child(sqv)

	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 8)
	_sq_title = UiKit.label("SECTION 1", 12, UiKit.C_TEXT, true)
	_sq_count = UiKit.label("10 MEN", 11, UiKit.C_DIM, true)
	_sq_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sq_status = UiKit.label("● READY", 10, UiKit.C_GOOD, true)
	sh.add_child(_sq_title)
	sh.add_child(_sq_count)
	sh.add_child(_sq_status)
	sqv.add_child(sh)

	var div := ColorRect.new()
	div.color = UiKit.C_BORDER
	div.custom_minimum_size = Vector2(0, 1)
	sqv.add_child(div)

	_sq_card = sq_p
	_sq_roster = VBoxContainer.new()
	_sq_roster.add_theme_constant_override("separation", 2)
	sqv.add_child(_sq_roster)
	vb.add_child(sq_p)

	# + CREATE SQUAD button
	var create_b := _mini_btn("+ GROUP", func():
		if battle == null or battle.selected.is_empty():
			return
		for gi in range(9):
			if not battle.control_groups.has(gi) or (battle.control_groups[gi] as Array).is_empty():
				battle._save_control_group(gi)
				battle.hud.flash("Group %d" % (gi + 1))
				return)
	create_b.tooltip_text = "Keeps the selected units as a group (also CTRL + 1 to 9)"
	create_b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	vb.add_child(create_b)


# ---------------------------------------------------------------- Live Refresh

func _process(delta: float) -> void:
	var vp := get_viewport_rect().size
	if size != vp:
		position = Vector2.ZERO
		size = vp
	if battle == null:
		return
	if battle.hud != null:
		if battle.hud.info_label != null:
			battle.hud.info_label.visible = false
		if battle.hud.log_label != null:
			battle.hud.log_label.visible = false
		if battle.hud.cards != null:
			battle.hud.cards.visible = false
	var paused := get_tree().paused
	_pause_pill.visible = paused
	_top_pause_btn.text = "RESUME  SPACE" if paused else "PAUSE  SPACE"

	# Smooth Zoom-Based Strategic HUD transition (Defilade-style macro overview)
	var cam_dist := float(battle.camera_rig.distance) if battle.camera_rig != null else 80.0
	var want_strat := 1.0 if cam_dist >= StrategicConfig.STRATEGIC_HUD_ZOOM_DIST else 0.0
	_strategic_blend = lerpf(_strategic_blend, want_strat, minf(1.0, delta * 8.0))
	var tac_a := 1.0 - _strategic_blend
	for p in [_quick_box, _top_right_panel, _build_panel, _squad_panel]:
		if p != null:
			p.modulate.a = tac_a
			p.visible = tac_a > 0.03
	if battle.minimap != null:
		battle.minimap.modulate.a = tac_a
		battle.minimap.visible = tac_a > 0.03
	if _cmd_pill != null:
		_cmd_pill.visible = _strategic_blend > 0.05
		_cmd_pill.modulate.a = _strategic_blend

	queue_redraw()

	_acc += delta
	if _acc < 0.2:
		return
	_acc = 0.0
	_refresh()


func _refresh() -> void:
	var team: int = int(battle.player_team)
	var alive_ally := 0
	var alive_enemy := 0
	var lost_enemy := 0
	for u in battle.soldiers:
		if u != null and is_instance_valid(u) and u.is_alive():
			if int(u.team) == team:
				alive_ally += 1
			else:
				alive_enemy += 1
		elif u != null and is_instance_valid(u) and int(u.team) != team and u.role != "crew":
			lost_enemy += 1

	# Tickets & flags
	var board: Array = [str(alive_ally), "OUR MEN", str(lost_enemy), "ENEMY LOSSES", -1.0, -1.0]
	if battle.capture != null:
		board = battle.capture.board(team)
	_tickets_ally.text = board[0]
	_ally_cap.text = board[1]
	_tickets_enemy.text = board[2]
	_enemy_cap.text = board[3]
	for e in [[_tickets_bar_ally, board[4]], [_tickets_bar_enemy, board[5]]]:
		e[0].modulate.a = 1.0 if e[1] >= 0.0 else 0.0  # stays in place, so the row does not jump
		e[0].custom_minimum_size.x = clampf(e[1] * 88.0, 4.0, 88.0)
	for e in _speed_btns:
		e[0].add_theme_color_override("font_color", UiKit.C_ACCENT if is_equal_approx(e[1], battle.sim_speed) else UiKit.C_DIM)

	# What there is to spend: only where something can be bought.
	var army = battle.army()
	if _build_tab == 2 and battle.support != null:
		_supply_val.text = str(int(battle.support.points(team)))
		_supply_cap.text = "FIRE SUPPORT"
		_supply_rate.text = "" if battle.capture != null else "+%d/MIN" % int(Support.INCOME * 60.0)
	elif army != null:
		_supply_val.text = str(int(army.cp[team]))
		_supply_cap.text = "SUPPLY" if battle.platoon == null else "RESERVE"
		_supply_rate.text = "+%d/MIN" % int((1.0 + 0.25 * army.owned(team)) * 60.0) if battle.platoon == null else ""
	_supply_box.visible = army != null or _build_tab == 2
	if _cards_for != army or (_cards.is_empty() and battle.support != null and (army != null or _build_tab == 2)):
		_cards_for = army
		_rebuild_build_grid()
	for ci in _cards:
		var bad: String = battle.support.cannot_call(team, ci[1]) if _build_tab == 2 else army.cannot_buy(team, ci[1])
		(ci[0] as Button).modulate.a = 1.0 if bad == "" else 0.42

	if _cmd_val != null:
		_cmd_val.text = _supply_val.text
	_men_val.text = str(alive_ally)
	_army_val.text = str(battle.active_tanks(team).size())

	var sec := int(battle.sim_time) if "sim_time" in battle else 0
	var line := "%02d:%02d" % [sec / 60, sec % 60]
	var laying_out: bool = battle.platoon != null and battle.platoon.deploying
	if laying_out:
		line = "Pick a card, then click inside your zone. Orders inside the zone move your men at once."
		if battle.platoon.placing != null:
			line = "%s: click where it goes   (SHIFT keeps the card, right click puts it back)" % str(battle.platoon.placing["name"]).to_upper()
	elif battle.capture != null:
		line += "  |  " + battle.capture.task(team)
	if army != null and not laying_out:
		var shown := 0
		for q in army.queue:
			if q["team"] == team and shown < 3:
				shown += 1
				line += "  |  %s IN %d S" % [str(q["item"]["name"]).to_upper(), ceili(q["eta"])]
	_sub_status.text = line
	_pause_title.text = "D E P L O Y M E N T" if laying_out else "P A U S E D"
	_pause_sub.text = "SPACE starts the battle" if laying_out else StringsEN.PAUSE_SUB
	if laying_out and battle.platoon is Operation:
		_pause_sub.text = battle.platoon.brief() + "\n" + _pause_sub.text

	# Flag diamonds (5 sectors A..E) — dirty-checked to avoid per-tick queue_free() churn
	var flags_list: Array = battle.capture.flags if battle.capture != null else []
	var flags_sig := ""
	if flags_list.is_empty():
		flags_sig = "default"
	else:
		for f in flags_list:
			flags_sig += "%s:%d;" % [str(f.letter), int(f.owner)]
	if flags_sig != _last_flags_sig:
		_last_flags_sig = flags_sig
		for c in _flag_row.get_children():
			c.queue_free()
		for c in _sector_dots.get_children():
			c.queue_free()
		if flags_list.is_empty():
			pass  # no flags in this battle
		else:
			for f in flags_list:
				var col := StrategicConfig.FRONTLINE_BLUE_COLOR if int(f.owner) == team else (StrategicConfig.FRONTLINE_RED_COLOR if int(f.owner) == 1 - team else UiKit.C_ACCENT)
				var glyph := "◆" if int(f.owner) >= 0 else "◇"
				var dv := VBoxContainer.new()
				dv.alignment = BoxContainer.ALIGNMENT_CENTER
				var sym := UiKit.label(glyph, 13, col, true)
				sym.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				var lb := UiKit.label(str(f.letter), 9, UiKit.C_DIM, true)
				lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				dv.add_child(sym)
				dv.add_child(lb)
				_flag_row.add_child(dv)
				_sector_dots.add_child(UiKit.label(str(f.letter), 9, col, true))

	# Top-left quick cards: dirty-checked so buttons are only rebuilt on squad/group count changes
	var cg_dict: Dictionary = battle.control_groups if "control_groups" in battle else {}
	var cg_keys := cg_dict.keys()
	cg_keys.sort()
	var sq_groups := {}
	for u in battle.soldiers:
		if u != null and is_instance_valid(u) and u.is_alive() and int(u.team) == team:
			var sid := int(u.squad_id)
			if not sq_groups.has(sid):
				sq_groups[sid] = []
			(sq_groups[sid] as Array).append(u)
	var keys := sq_groups.keys()
	keys.sort()

	var quick_sig := ""
	for gi in cg_keys:
		var glist: Array = cg_dict[gi]
		var alive_cnt := 0
		for u in glist:
			if is_instance_valid(u) and u.is_active():
				alive_cnt += 1
		if alive_cnt > 0:
			quick_sig += "G%d:%d;" % [int(gi), alive_cnt]
	for sid in keys:
		quick_sig += "S%d:%d;" % [int(sid), (sq_groups[sid] as Array).size()]

	for tk in battle.active_tanks(team):
		quick_sig += "T%d:%d;" % [tk.number, tk.crew_alive()]

	if quick_sig != _last_quick_sig:
		_last_quick_sig = quick_sig
		for c in _quick_box.get_children():
			c.queue_free()
		for gi in cg_keys:
			var glist: Array = cg_dict[gi]
			var alive_cnt := 0
			for u in glist:
				if is_instance_valid(u) and u.is_active():
					alive_cnt += 1
			if alive_cnt == 0:
				continue
			var gb := Button.new()
			gb.custom_minimum_size = Vector2(46, 40)
			var gst := UiKit.glass_style(0.86, 4, 1)
			gst.border_color = Color(0.878, 0.569, 0.220, 0.85)
			gb.add_theme_stylebox_override("normal", gst)
			gb.text = "G%d\n%d" % [int(gi) + 1, alive_cnt]
			gb.add_theme_font_override("font", UiKit.mono())
			gb.add_theme_font_size_override("font_size", 10)
			gb.add_theme_color_override("font_color", Color("#E09138"))
			gb.mouse_filter = Control.MOUSE_FILTER_STOP
			var cap_g: int = int(gi)
			gb.pressed.connect(func(): battle._select_by_number(cap_g, Input.is_key_pressed(KEY_SHIFT)))
			_quick_box.add_child(gb)
		var idx := 1
		for sid in keys:
			var members: Array = sq_groups[sid]
			var qb := Button.new()
			qb.custom_minimum_size = Vector2(46, 40)
			qb.add_theme_stylebox_override("normal", UiKit.glass_style(0.82, 4, 1))
			var hov := UiKit.glass_style(0.95, 4, 1)
			hov.border_color = UiKit.C_ACCENT
			qb.add_theme_stylebox_override("hover", hov)
			qb.text = "%d\n%d" % [idx, members.size()]
			qb.add_theme_font_override("font", UiKit.mono())
			qb.add_theme_font_size_override("font_size", 10)
			qb.add_theme_color_override("font_color", UiKit.C_TEXT)
			var captured_members := members
			qb.tooltip_text = battle.squad_name(team, int(sid))
			qb.pressed.connect(func():
				battle._select(captured_members.filter(func(u): return is_instance_valid(u) and u.is_active()), Input.is_key_pressed(KEY_SHIFT)))
			_quick_box.add_child(qb)
			idx += 1
		for tk in battle.active_tanks(team):
			var tb := Button.new()
			tb.custom_minimum_size = Vector2(58, 40)
			tb.add_theme_stylebox_override("normal", UiKit.glass_style(0.82, 4, 1))
			var thov := UiKit.glass_style(0.95, 4, 1)
			thov.border_color = UiKit.C_ACCENT
			tb.add_theme_stylebox_override("hover", thov)
			tb.text = "%s\n▭ %d" % [str(tk.short_name).substr(0, 8).to_upper(), tk.crew_alive()]
			tb.tooltip_text = tk.display_name
			tb.add_theme_font_override("font", UiKit.mono())
			tb.add_theme_font_size_override("font_size", 10)
			tb.add_theme_color_override("font_color", UiKit.C_TEXT)
			tb.pressed.connect(func():
				if is_instance_valid(tk) and tk.is_active():
					battle._select([tk], Input.is_key_pressed(KEY_SHIFT)))
			_quick_box.add_child(tb)

	# Bottom-left selected squad roster — dirty-checked by unit IDs + quantized HP
	var show_units: Array = battle.selected.filter(func(u): return is_instance_valid(u))
	_sq_card.visible = not show_units.is_empty()
	if not show_units.is_empty() and "squad_id" in show_units[0]:
		var one: bool = show_units.all(func(u): return "squad_id" in u and u.squad_id == show_units[0].squad_id)
		_sq_title.text = battle.squad_name(team, int(show_units[0].squad_id)).to_upper() if one else "SEVERAL SQUADS"
	elif not show_units.is_empty() and "display_name" in show_units[0]:
		_sq_title.text = str(show_units[0].display_name).to_upper()
	else:
		_sq_title.text = "SECTION 1"
	_sq_count.text = "%d MEN" % show_units.size()
	if show_units.size() == 1 and show_units[0].has_method("is_tank"):
		_sq_count.text = "%d CREW" % show_units[0].crew_alive()
	var moving := false
	for u in show_units:
		if u != null and is_instance_valid(u) and u.is_alive():
			if "velocity" in u and u.velocity.length() > 0.3:
				moving = true
				break
			elif "speed" in u and absf(float(u.speed)) > 0.3:
				moving = true
				break
	_sq_status.text = "● TO COVER" if moving else "● READY"
	_sq_status.add_theme_color_override("font_color", UiKit.C_GOOD if moving else UiKit.C_ACCENT)

	var roster_sig := ""
	for i in range(mini(show_units.size(), 6)):
		var u = show_units[i]
		if u == null or not is_instance_valid(u):
			continue
		var hq := int(float(u.health) / 10.0) if "health" in u else 10
		roster_sig += "%d:%d:%d;" % [u.get_instance_id(), 1 if u.is_alive() else 0, hq]
	if roster_sig != _last_roster_sig:
		_last_roster_sig = roster_sig
		for c in _sq_roster.get_children():
			c.queue_free()
		for i in range(mini(show_units.size(), 6)):
			var u = show_units[i]
			if u == null or not is_instance_valid(u):
				continue
			var r := HBoxContainer.new()
			var nm_str: String = str(u.display_name) if "display_name" in u and str(u.display_name) != "" else ("PVT SOLDIER %d" % (i + 1))
			var nl := UiKit.label(nm_str.to_upper(), 11, UiKit.C_TEXT if u.is_alive() else UiKit.C_BAD, true)
			nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			r.add_child(nl)
			var hp_f := clampf(float(u.health) / 100.0, 0.0, 1.0) if "health" in u else 1.0
			var bar := ColorRect.new()
			bar.color = UiKit.C_GOOD if hp_f > 0.5 else (UiKit.C_ACCENT if hp_f > 0.25 else UiKit.C_BAD)
			bar.custom_minimum_size = Vector2(maxf(4.0, 26.0 * hp_f), 6)
			bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			r.add_child(bar)
			_sq_roster.add_child(r)


# ---------------------------------------------------------------- World-Space Tactical Badges

func _draw() -> void:
	if battle == null or battle.camera_rig == null or battle.camera_rig.cam == null:
		return
	var cam: Camera3D = battle.camera_rig.cam
	var vp := get_viewport_rect()
	var pteam: int = int(battle.player_team)
	var font: Font = UiKit.mono()

	# 1. Group alive & visible soldiers by (team, squad_id)
	var groups := {}
	for u in battle.soldiers:
		if u == null or not is_instance_valid(u) or not u.is_alive():
			continue
		if int(u.team) != pteam and not u.seen:
			continue
		var key := "%d_%d" % [int(u.team), int(u.squad_id)]
		if not groups.has(key):
			groups[key] = {"team": int(u.team), "sq": int(u.squad_id), "sum": Vector3.ZERO, "n": 0, "hp": 0.0, "sel": false}
		var g: Dictionary = groups[key]
		g["sum"] = (g["sum"] as Vector3) + u.global_position
		g["n"] = int(g["n"]) + 1
		g["hp"] = float(g["hp"]) + clampf(float(u.health) / 100.0, 0.0, 1.0)
		if u.selected:
			g["sel"] = true

	for g in groups.values():
		var n := int(g["n"])
		if n <= 0:
			continue
		var world_p: Vector3 = (g["sum"] as Vector3) / float(n) + Vector3(0.0, 2.1, 0.0)
		if cam.is_position_behind(world_p):
			continue
		var sp := cam.unproject_position(world_p)
		if not vp.grow(40.0).has_point(sp):
			continue
		var is_ally := int(g["team"]) == pteam
		var is_sel := bool(g["sel"])
		var hp_avg := clampf(float(g["hp"]) / float(n), 0.0, 1.0)
		_draw_squad_badge(sp, font, int(g["sq"]) + 1, n, hp_avg, is_ally, is_sel)

	# 2. Active & visible tanks
	for tk in battle.tanks:
		if tk == null or not is_instance_valid(tk) or tk.state != "active":
			continue
		if int(tk.team) != pteam and not tk.seen:
			continue
		var world_p: Vector3 = tk.global_position + Vector3(0.0, 3.0, 0.0)
		if cam.is_position_behind(world_p):
			continue
		var sp := cam.unproject_position(world_p)
		if not vp.grow(40.0).has_point(sp):
			continue
		var is_ally := int(tk.team) == pteam
		var crew_f := float(tk.crew_alive()) / maxf(1.0, float(tk.crew.size()))
		_draw_tank_badge(sp, font, str(tk.short_name), crew_f, is_ally, bool(tk.selected))

	if battle.platoon != null and battle.platoon.deploying:
		_draw_zone(cam, vp, font)
	elif battle.structures != null and battle.selected.any(func(u): return is_instance_valid(u) and not u.has_method("is_tank")) and battle.camera_rig.distance < 200.0:
		# Over a house that can be entered: say so.
		var m := get_local_mouse_position()
		var g = battle.mouse_ground(m)
		var house: Building = battle.structures.house_at(g) if g != null else null
		if house != null and house.has_interior and not house.burning:
			var note := "OCCUPY THE HOUSE  (%d windows)" % house.stations.size() if not house.stations.is_empty() else "OCCUPY THE HOUSE"
			draw_string_outline(font, m + Vector2(18, 4), note, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 4, Color(0, 0, 0, 0.7))
			draw_string(font, m + Vector2(18, 4), note, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.95, 0.66, 0.30))

	if battle.capture is Operation and battle.capture.kind == "encircled":
		_draw_exit(cam, font)

	# 3. Clean World-Space Settlement Labels ("TOWN" / name + dynamic "TAKING · XX S" sub-line)
	_draw_settlement_labels(cam, vp, font)


## Deployment: where our zone ends, and what is about to be put down under the mouse.
func _draw_zone(cam: Camera3D, vp: Rect2, font: Font) -> void:
	var pl: Platoon = battle.platoon
	var col := Color(0.95, 0.66, 0.30, 0.9)
	var half: float = battle.MAP_HALF
	var last = null
	var tagged := false
	var op: Operation = pl as Operation
	var round: bool = op != null and op.zone_r > 0.0
	var steps := 96 if round else int(half * 2.0 / 6.0)
	for k in range(steps + 1):
		var w := Vector3(pl.zone_x(), 0.0, -half + k * 6.0)
		if round:
			w = op.zone_c + Vector3(cos(TAU * k / steps), 0.0, sin(TAU * k / steps)) * op.zone_r
		w.y = battle.terrain.height_at(w.x, w.z) + 0.3
		var p = null if cam.is_position_behind(w) else cam.unproject_position(w)
		if p != null and last != null and k % 2 == 0 and (vp.has_point(p) or vp.has_point(last)):
			draw_line(last, p, col, 2.0, true)
			if not tagged and vp.grow(-120.0).has_point(p):
				tagged = true
				draw_string(font, p + Vector2(10, -8), "DEPLOYMENT ZONE", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)
		last = p
	if pl.placing == null:
		return
	var m := get_local_mouse_position()
	var g = battle.mouse_ground(m)
	if g == null:
		return
	var ok := pl.in_zone(g)
	var c := Color(0.45, 0.85, 0.5, 0.95) if ok else Color(0.9, 0.3, 0.25, 0.95)
	var r := 5.0 if pl.placing.has("tank") else 3.0 + Platoon.item_men(pl.placing) * 0.6
	var ring := PackedVector2Array()
	for k in range(33):
		var q: Vector3 = g + Vector3(cos(TAU * k / 32.0), 0.0, sin(TAU * k / 32.0)) * r
		q.y = battle.terrain.height_at(q.x, q.z) + 0.2
		if cam.is_position_behind(q):
			return
		ring.append(cam.unproject_position(q))
	draw_polyline(ring, c, 2.0, true)
	draw_string(font, m + Vector2(18, 4), str(pl.placing["name"]).to_upper() if ok else "OUTSIDE YOUR ZONE", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, c)


## Encircled: the line behind which our men are safe.
func _draw_exit(cam: Camera3D, font: Font) -> void:
	var op: Operation = battle.capture
	var half: float = battle.MAP_HALF
	var last = null
	for k in range(int(half * 2.0 / 8.0) + 1):
		var w := Vector3(op.exit_x, 0.0, -half + k * 8.0)
		w.y = battle.terrain.height_at(w.x, w.z) + 0.4
		var p = null if cam.is_position_behind(w) else cam.unproject_position(w)
		if p != null and last != null and k % 2 == 0:
			draw_line(last, p, Color(0.45, 0.85, 0.5, 0.9), 2.0, true)
			if k % 16 == 0:
				draw_string(font, p + Vector2(8, -6), "EXIT", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.45, 0.85, 0.5))
		last = p


func _draw_settlement_labels(cam: Camera3D, vp: Rect2, font: Font) -> void:
	if battle.terrain == null:
		return
	var entries: Array = []
	if battle.terrain.blueprint != null:
		for s in battle.terrain.blueprint.settlements:
			var p2: Vector2 = s["center"]
			var lbl := str(s["name"]).to_upper() if str(s["kind"]) == "city" else "TOWN"
			entries.append({"pos": p2, "label": lbl, "sub": "", "prog": 0.0})
	if battle.capture != null:
		for f in battle.capture.flags:
			var sub_s := ""
			var prog := 0.0
			if "progress" in f and absf(float(f.progress)) > 0.05 and absf(float(f.progress)) < 0.98:
				var rem := int(ceil((1.0 - absf(float(f.progress))) * 25.0))
				sub_s = "TAKING · %d S" % maxi(1, rem)
				prog = absf(float(f.progress))
			# Attach taking status to nearest settlement or add standalone
			var attached := false
			for e in entries:
				if (e["pos"] as Vector2).distance_to(Vector2(f.pos.x, f.pos.z)) < 45.0:
					e["sub"] = sub_s
					e["prog"] = prog
					attached = true
					break
			if not attached:
				entries.append({"pos": Vector2(f.pos.x, f.pos.z), "label": "SECTOR %s" % str(f.letter), "sub": sub_s, "prog": prog})

	for e in entries:
		var p2: Vector2 = e["pos"]
		var gy: float = float(battle.terrain.height_at(p2.x, p2.y))
		var wp := Vector3(p2.x, gy + 8.5, p2.y)
		if cam.is_position_behind(wp):
			continue
		var sp := cam.unproject_position(wp)
		if not vp.grow(40.0).has_point(sp):
			continue
		var txt: String = e["label"]
		var sub: String = e["sub"]
		var tw := maxf(54.0, float(txt.length()) * 7.8 + 16.0)
		var th := 20.0 if sub == "" else 34.0
		if sub != "":
			tw = maxf(tw, float(sub.length()) * 6.5 + 16.0)
		var r := Rect2(sp.x - tw * 0.5, sp.y - th * 0.5, tw, th)
		draw_rect(r, Color(0.06, 0.07, 0.08, 0.78), true)
		draw_rect(r, Color(1, 1, 1, 0.16), false, 1.0)
		draw_string(font, Vector2(r.position.x + 8.0, r.position.y + 14.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.94, 0.93, 0.89))
		if sub != "":
			draw_string(font, Vector2(r.position.x + 8.0, r.position.y + 28.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.68, 0.78, 0.92))
			draw_rect(Rect2(r.position.x + 2.0, r.end.y - 2.0, (tw - 4.0) * float(e["prog"]), 2.0), StrategicConfig.FRONTLINE_BLUE_COLOR, true)


func _draw_squad_badge(p: Vector2, font: Font, sq_num: int, count: int, hp_f: float, is_ally: bool, is_sel: bool) -> void:
	var w := 38.0
	var h := 25.0
	var r := Rect2(p.x - w * 0.5, p.y - h - 6.0, w, h)
	var bg := Color(0.07, 0.08, 0.09, 0.86) if is_ally else Color(0.24, 0.25, 0.27, 0.78)
	var border := Color(0.95, 0.62, 0.30, 0.95) if is_sel else (Color(0.90, 0.89, 0.86, 0.72) if is_ally else Color(0.75, 0.76, 0.78, 0.55))
	# Drop shadow + dark chamfered card
	draw_rect(Rect2(r.position + Vector2(1.5, 1.5), r.size), Color(0, 0, 0, 0.45), true)
	draw_rect(r, bg, true)
	draw_rect(r, border, false, 1.2)
	# Crossed rifles vector icon
	var cx := r.position.x + w * 0.54
	var cy := r.position.y + 10.5
	var ic := Color(0.94, 0.93, 0.90, 0.95)
	draw_line(Vector2(cx - 8.0, cy + 4.5), Vector2(cx + 8.0, cy - 4.5), ic, 1.5, true)
	draw_line(Vector2(cx - 8.0, cy - 4.5), Vector2(cx + 8.0, cy + 4.5), ic, 1.5, true)
	# Squad index pill (top-left) for player squads
	if is_ally:
		var tag := Rect2(r.position.x - 7.0, r.position.y - 3.0, 12.0, 12.0)
		draw_rect(tag, Color(0.10, 0.11, 0.13, 0.95), true)
		draw_rect(tag, border, false, 1.0)
		draw_string(font, tag.position + Vector2(3.0, 9.5), str(sq_num), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, ic)
	# Alive count (bottom-left)
	draw_string(font, Vector2(r.position.x + 3.0, r.end.y - 4.0), str(count), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, ic)
	# Thin health/morale bar along bottom
	var bx := r.position.x + 14.0
	var bw := w - 17.0
	var by := r.end.y - 5.5
	draw_rect(Rect2(bx, by, bw, 2.5), Color(1, 1, 1, 0.16), true)
	var bcol := Color(0.84, 0.34, 0.30, 0.95) if is_ally else Color(0.88, 0.88, 0.86, 0.85)
	draw_rect(Rect2(bx, by, bw * hp_f, 2.5), bcol, true)


func _draw_tank_badge(p: Vector2, font: Font, label_txt: String, crew_f: float, is_ally: bool, is_sel: bool) -> void:
	var w := 25.0 + font.get_string_size(label_txt.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
	var h := 22.0
	var r := Rect2(p.x - w * 0.5, p.y - h - 6.0, w, h)
	var bg := Color(0.07, 0.08, 0.09, 0.86) if is_ally else Color(0.24, 0.25, 0.27, 0.78)
	var border := Color(0.95, 0.62, 0.30, 0.95) if is_sel else (Color(0.90, 0.89, 0.86, 0.72) if is_ally else Color(0.75, 0.76, 0.78, 0.55))
	draw_rect(Rect2(r.position + Vector2(1.5, 1.5), r.size), Color(0, 0, 0, 0.45), true)
	draw_rect(r, bg, true)
	draw_rect(r, border, false, 1.2)
	var ic := Color(0.94, 0.93, 0.90, 0.95)
	# Compact NATO armor oval + short label
	draw_rect(Rect2(r.position.x + 4.0, r.position.y + 4.0, 12.0, 7.0), ic, false, 1.2)
	draw_string(font, Vector2(r.position.x + 19.0, r.position.y + 11.0), label_txt.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, ic)
	var bx := r.position.x + 4.0
	var bw := w - 8.0
	var by := r.end.y - 5.0
	draw_rect(Rect2(bx, by, bw, 2.5), Color(1, 1, 1, 0.16), true)
	var bcol := Color(0.35, 0.76, 0.45, 0.95) if is_ally else Color(0.84, 0.34, 0.30, 0.95)
	draw_rect(Rect2(bx, by, bw * crew_f, 2.5), bcol, true)
