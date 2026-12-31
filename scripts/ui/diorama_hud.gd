class_name DioramaHud
extends Control
## The battle screen, apart from the bottom bar (CommandBar) and the pointer (OrderCursor):
## - top left: menu, help, pause and speed
## - top centre: the score on one line, the time and the task
## - top right: what there is to spend, men and tanks (the minimap hangs below)
## - bottom right: the reinforcement cards, closed until they are asked for (B)
## - flags over squads and tanks, the deployment zone and the names of the villages

var battle
var _top_pause_btn: Button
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
var _build_grid: GridContainer
var _build_scroll: ScrollContainer
var _build_tab := 0
var _cards: Array = []  # [button, item] of the open tab
var _cards_for = null
var _supply_box: Control
var _supply_cap: Label
var _ally_cap: Label
var _enemy_cap: Label
var _pause_title: Label
var _pause_sub: Label
var _acc := 0.0
var _top_right_panel: Control
var _build_panel: Control
var _last_flags_sig := ""
var _was_deploying := false
var _badges: Array = []  # [Rect2, team, squad number or tank] of the flags drawn
var _tab_btns: Array = []


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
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
	var bar := HBoxContainer.new()
	bar.set_anchors_preset(Control.PRESET_TOP_LEFT)
	bar.position = Vector2(10, 10)
	bar.add_theme_constant_override("separation", 4)
	add_child(bar)
	bar.add_child(_mini_btn("MENU", func(): battle.hud.toggle_pause_menu()))
	var help := _mini_btn("?", func(): battle.hud.toggle_help())
	help.tooltip_text = "%s (%s)" % [L.t("Controls"), Settings.key_name("toggle_help")]
	bar.add_child(help)
	_top_pause_btn = _mini_btn("II", func(): battle.set_game_paused(not battle._user_paused))
	_top_pause_btn.custom_minimum_size = Vector2(34, 0)
	bar.add_child(_top_pause_btn)
	# How fast the battle runs (keys - and =).
	for v in battle.SPEEDS:
		var sb := _mini_btn("½x" if v == 0.5 else "%dx" % int(v), func(): battle.set_speed(v))
		sb.tooltip_text = "Battle speed  (%s slower, %s faster)" % [Settings.key_name("speed_down").to_upper(), Settings.key_name("speed_up").to_upper()]
		bar.add_child(sb)
		_speed_btns.append([sb, v])


# ---------------------------------------------------------------- 2. Top-Center Scoreboard & Pause

func _build_top_center() -> void:
	var center := VBoxContainer.new()
	center.set_anchors_preset(Control.PRESET_CENTER_TOP)
	center.offset_left = -210
	center.grow_horizontal = Control.GROW_DIRECTION_BOTH
	center.offset_top = 8
	center.offset_right = 210
	center.offset_bottom = 160
	center.alignment = BoxContainer.ALIGNMENT_BEGIN
	center.add_theme_constant_override("separation", 5)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	# Geometric scoreboard strip: TICKETS | A B C | ENEMY
	var board := PanelContainer.new()
	board.add_theme_stylebox_override("panel", UiKit.glass_style(0.78, 5, 1))
	board.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(board)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	board.add_child(hb)

	# Ally tickets
	var al := VBoxContainer.new()
	al.custom_minimum_size = Vector2(74, 0)
	al.add_theme_constant_override("separation", 0)
	_tickets_ally = UiKit.label("500", 17, UiKit.C_TEXT, false)
	al.add_child(_tickets_ally)
	_ally_cap = UiKit.label("TICKETS", 10, UiKit.C_DIM, true)
	al.add_child(_ally_cap)
	_tickets_bar_ally = ColorRect.new()
	_tickets_bar_ally.color = UiKit.C_GOOD
	_tickets_bar_ally.custom_minimum_size = Vector2(72, 2)
	al.add_child(_tickets_bar_ally)
	hb.add_child(al)

	# Center diamonds (capture points A B C...)
	_flag_row = HBoxContainer.new()
	_flag_row.add_theme_constant_override("separation", 10)
	_flag_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_child(_flag_row)

	# Enemy tickets
	var en := VBoxContainer.new()
	en.custom_minimum_size = Vector2(74, 0)
	en.add_theme_constant_override("separation", 0)
	_tickets_enemy = UiKit.label("500", 17, UiKit.C_TEXT, false)
	_tickets_enemy.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	en.add_child(_tickets_enemy)
	var el := UiKit.label("ENEMY", 10, UiKit.C_DIM, true)
	_enemy_cap = el
	el.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	en.add_child(el)
	_tickets_bar_enemy = ColorRect.new()
	_tickets_bar_enemy.color = UiKit.C_BAD
	_tickets_bar_enemy.custom_minimum_size = Vector2(72, 2)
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
	panel.add_theme_stylebox_override("panel", UiKit.glass_style(0.78, 5, 1))
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -14
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.offset_top = 10
	panel.offset_right = -14
	panel.offset_bottom = 44
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	_top_right_panel = panel

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	panel.add_child(hb)

	# One line: a small word, its number.
	var pair := func(word: String, col: Color) -> Array:
		var b := HBoxContainer.new()
		b.add_theme_constant_override("separation", 5)
		var cap := UiKit.label(word, 11, UiKit.C_DIM, true)
		cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		b.add_child(cap)
		var val := UiKit.label("", 15, col, false)
		b.add_child(val)
		hb.add_child(b)
		return [b, cap, val]
	var a: Array = pair.call("SUPPLY", UiKit.C_ACCENT)
	_supply_box = a[0]
	_supply_cap = a[1]
	_supply_val = a[2]
	_supply_rate = UiKit.label("", 10, UiKit.C_GOOD, true)
	_supply_rate.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_supply_box.add_child(_supply_rate)
	_men_val = pair.call(L.t("MEN"), UiKit.C_TEXT)[2]
	_army_val = pair.call(L.t("TANKS"), UiKit.C_TEXT)[2]


# ---------------------------------------------------------------- 5. Mid/Bottom-Right 3-Column Build/Reinforce Grid

func _build_right_menu() -> void:
	var wrap := VBoxContainer.new()
	_build_panel = wrap
	wrap.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	wrap.offset_left = -318
	wrap.offset_top = -132
	wrap.offset_right = -10
	wrap.offset_bottom = -124
	wrap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	wrap.visible = false
	wrap.add_theme_constant_override("separation", 6)
	add_child(wrap)

	# 4 clean tactical categories: INFANTRY (foot + mech), VEHICLES (transports/recon/SPAA/guns), ARMOR (tanks/TDs/flame/rockets), SUPPORT (off-map)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 3)
	var tnames := ["INFANTRY", "VEHICLES", "ARMOR", "SUPPORT"]
	for i in range(tnames.size()):
		var idx := i
		var tb := _mini_btn(tnames[i], func():
			_build_tab = idx
			_rebuild_build_grid()
			_refresh())
		tb.add_theme_font_size_override("font_size", 10)
		_tab_btns.append(tb)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(tb)
	wrap.add_child(tabs)

	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.glass_style(0.76, 8, 1))
	wrap.add_child(p)

	_build_scroll = ScrollContainer.new()
	_build_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_build_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_build_scroll.custom_minimum_size = Vector2(296.0, 210.0)
	p.add_child(_build_scroll)

	_build_grid = GridContainer.new()
	_build_grid.columns = 3
	_build_grid.add_theme_constant_override("h_separation", 6)
	_build_grid.add_theme_constant_override("v_separation", 6)
	_build_scroll.add_child(_build_grid)
	_rebuild_build_grid()


func _item_tab(it: Dictionary) -> int:
	if it.has("field_gun"):
		return 1
	if it.has("tank"):
		var tk_id := str(it["tank"])
		var vdef: Dictionary = battle.vehicle_defs.get(tk_id, {}) if battle != null else {}
		if str(vdef.get("category", "")) == "vehicle" or tk_id in ["opel_blitz", "zis5", "sdkfz251", "sdkfz222", "ba10"]:
			return 1
		return 2
	return 0


## The cards are what this side can really call for: factions.json, through Capture or Platoon.
func _rebuild_build_grid() -> void:
	for c in _build_grid.get_children():
		c.queue_free()
	_cards.clear()
	if battle == null or battle.support == null:
		return
	var team: int = battle.player_team
	var items: Array = []
	if _build_tab == 3:
		items = battle.support.catalog(team)
	elif battle.army() != null:
		items = battle.army().catalog(team).filter(func(it): return _item_tab(it) == _build_tab)
	for it in items:
		_build_grid.add_child(_buy_card(it, team))
	if _build_scroll != null:
		var rows := maxi(1, ceili(float(items.size()) / 3.0))
		var want_h := clampf(float(rows) * 102.0 + 4.0, 104.0, 316.0)
		_build_scroll.custom_minimum_size = Vector2(296.0, want_h)
		_build_scroll.scroll_vertical = 0


func _buy_card(it: Dictionary, team: int) -> Button:
	var card := Button.new()
	card.custom_minimum_size = Vector2(88, 96)
	card.focus_mode = Control.FOCUS_NONE
	var st := UiKit.glass_style(0.90, 0, 1)
	st.bg_color = Color(0.055, 0.062, 0.072, 0.96)
	st.border_color = Color(1.0, 1.0, 1.0, 0.16)
	var hov := st.duplicate() as StyleBoxFlat
	hov.border_color = UiKit.C_ACCENT
	card.add_theme_stylebox_override("normal", st)
	card.add_theme_stylebox_override("hover", hov)
	card.add_theme_stylebox_override("pressed", hov)
	var pic: Texture2D = null
	if _build_tab != 3:
		pic = ArmyPicker.thumb(team, it["id"])
	else:
		var iid := str(it.get("id", "")).to_lower()
		var sid := "support_howitzer"
		if iid == "katyusha":
			sid = "support_katyusha"
		elif iid == "nebelwerfer":
			sid = "support_nebelwerfer"
		elif iid == "stuka":
			sid = "support_stuka"
		elif iid == "il2":
			sid = "support_il2"
		elif it.has("smoke"):
			sid = "support_smoke"
		elif iid.contains("mortar") or it.has("flare"):
			sid = "support_mortar"
		pic = UnitIcon.portrait(sid)
		if pic == null:
			pic = UnitIcon.portrait("support_barrage")
	if pic != null:
		var tr := TextureRect.new()
		tr.texture = pic
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.offset_left = 1; tr.offset_right = -1; tr.offset_top = 1; tr.offset_bottom = -1
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(tr)
		# Dark bottom plate for crisp card title over portrait
		var bot := ColorRect.new()
		bot.color = Color(0.03, 0.036, 0.044, 0.82)
		bot.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		bot.offset_left = 1; bot.offset_right = -1; bot.offset_top = -18; bot.offset_bottom = -1
		bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(bot)
	else:
		var mid := TacticalCardIcon.new()
		mid.icon_id = "smoke" if it.has("smoke") else ("mortar_barrage" if str(it["id"]).contains("mortar") else "artillery")
		mid.set_anchors_preset(Control.PRESET_FULL_RECT)
		mid.offset_top = 14
		mid.offset_bottom = -18
		card.add_child(mid)
	# Compact dark pill behind point cost (top-left)
	var cost_bg := ColorRect.new()
	cost_bg.color = Color(0.03, 0.035, 0.042, 0.80)
	cost_bg.position = Vector2(3, 3)
	cost_bg.size = Vector2(30, 15)
	cost_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(cost_bg)
	var cost_l := UiKit.label(str(int(it["cost"])), 10, UiKit.C_ACCENT, true)
	cost_l.position = Vector2(6, 3)
	cost_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(cost_l)
	var label_txt := str(it["name"]).to_upper()
	if _build_tab == 3:
		label_txt = label_txt.replace(" MM ", "MM ").replace(" CM ", "CM ").replace(" MORTAR BARRAGE", " MORTAR")
	var nm := UiKit.label(label_txt, 9, UiKit.C_TEXT, true)
	nm.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	nm.offset_left = 3
	nm.offset_right = -3
	nm.offset_top = -16
	nm.offset_bottom = -2
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nm.clip_text = true
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(nm)
	card.tooltip_text = str(it["name"]) if _build_tab == 3 else ArmyPicker.describe(team, it)
	if _build_tab != 3:
		card.tooltip_text = (card.tooltip_text + "\n\n" + UnitHistory.brief(team, it["id"])).strip_edges()
	var tab := _build_tab
	card.pressed.connect(func(): _use_card(it, tab))
	_cards.append([card, it])
	return card


func build_open() -> bool:
	return _build_panel.visible


## Opens the cards on a tab (0 infantry, 1 vehicles, 2 armor, 3 support); asked for again, closes them.
func toggle_build(tab := 0) -> void:
	if battle.spectator or battle.autobattle or battle.game_over:
		return
	if tab != 3 and battle.army() == null:
		tab = 3
	var same := (_build_tab == 3) == (tab == 3)
	if build_open() and same:
		_build_panel.visible = false
		return
	if not build_open() or not same or _cards.is_empty():
		_build_tab = tab
		_rebuild_build_grid()
	_build_panel.visible = true
	_refresh()


func _use_card(it: Dictionary, tab: int) -> void:
	if battle.autobattle or battle.game_over:
		return
	var team: int = battle.player_team
	var why := ""
	if tab == 3:
		why = battle.support.cannot_call(team, it)
		if why == "":
			battle.support.pending = it
			_build_panel.visible = false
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


# ---------------------------------------------------------------- Live Refresh

func _process(delta: float) -> void:
	var vp := get_viewport_rect().size
	if size != vp:
		position = Vector2.ZERO
		size = vp
	if battle == null:
		return
	if battle.hud != null and battle.hud.log_label != null:
		battle.hud.log_label.visible = false
	var paused := get_tree().paused
	_pause_pill.visible = paused
	_top_pause_btn.text = "▶" if paused else "II"
	_top_pause_btn.tooltip_text = "%s (%s)" % [L.t("Continue") if paused else L.t("Pause"), Settings.key_name("pause")]
	# Laying out the army: the cards are open; the battle starts with them closed.
	var laying: bool = battle.platoon != null and battle.platoon.deploying
	if laying != _was_deploying:
		_was_deploying = laying
		_build_panel.visible = laying and not battle.spectator and not battle.autobattle
	var driving: bool = (battle.driver != null and battle.driver.active()) or (battle.soldier_driver != null and battle.soldier_driver.active())
	if driving:
		_build_panel.visible = false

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
				alive_ally += 1 if u.cmdr == 0 or battle.spectator else 0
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
		e[0].custom_minimum_size.x = clampf(e[1] * 72.0, 4.0, 72.0)
	for e in _speed_btns:
		e[0].add_theme_color_override("font_color", UiKit.C_ACCENT if is_equal_approx(e[1], battle.sim_speed) else UiKit.C_DIM)

	# What there is to spend: only where something can be bought.
	var army = battle.army()
	if _build_tab == 3 and battle.support != null:
		_supply_val.text = str(int(battle.support.points(team)))
		_supply_cap.text = "FIRE SUPPORT"
		_supply_rate.text = "" if battle.capture != null else "+%d/MIN" % int(Support.INCOME * 60.0)
	elif army != null:
		_supply_val.text = str(int(army.cp[team]))
		_supply_cap.text = "SUPPLY" if battle.platoon == null else "RESERVE"
		_supply_rate.text = "+%d/MIN" % int(army.income(team) * 60.0) if battle.platoon == null else ""
	_supply_box.visible = army != null or _build_tab == 3
	if _cards_for != army or (_cards.is_empty() and battle.support != null and (army != null or _build_tab == 3)):
		_cards_for = army
		_rebuild_build_grid()
	for ci in _cards:
		var bad: String = battle.support.cannot_call(team, ci[1]) if _build_tab == 3 else army.cannot_buy(team, ci[1])
		(ci[0] as Button).modulate.a = 1.0 if bad == "" else 0.42

	for i in range(_tab_btns.size()):
		_tab_btns[i].visible = i == 3 or army != null
		_tab_btns[i].add_theme_color_override("font_color", UiKit.C_ACCENT if i == _build_tab else UiKit.C_DIM)
	_men_val.text = str(alive_ally)
	_army_val.text = str(battle.active_tanks(team).filter(func(t): return t.cmdr == 0 or battle.spectator).size())

	var sec := int(battle.sim_time) if "sim_time" in battle else 0
	var in_sight: bool = battle.camera_rig != null and battle.camera_rig.sight
	visible = not in_sight
	if in_sight:
		return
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
			if q["team"] == team and int(q.get("cmdr", 0)) == 0 and shown < 3:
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
		if flags_list.is_empty():
			pass  # no flags in this battle
		else:
			for f in flags_list:
				var col := StrategicConfig.FRONTLINE_BLUE_COLOR if int(f.owner) == team else (StrategicConfig.FRONTLINE_RED_COLOR if int(f.owner) == 1 - team else UiKit.C_ACCENT)
				var glyph := "◆" if int(f.owner) >= 0 else "◇"
				var dv := VBoxContainer.new()
				dv.alignment = BoxContainer.ALIGNMENT_CENTER
				dv.add_theme_constant_override("separation", -3)
				var sym := UiKit.label(glyph, 14, col, true)
				sym.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				var lb := UiKit.label(str(f.letter), 10, UiKit.C_DIM, true)
				lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				dv.add_child(sym)
				dv.add_child(lb)
				_flag_row.add_child(dv)


# ---------------------------------------------------------------- World-Space Tactical Badges

func _draw() -> void:
	if battle == null or battle.camera_rig == null or battle.camera_rig.cam == null:
		return
	var cam: Camera3D = battle.camera_rig.cam
	var vp := get_viewport_rect()
	var pteam: int = int(battle.player_team)
	var font: Font = UiKit.mono()

	_badges.clear()
	# Close to the men their own shapes are enough: the flag fades away.
	var near := smoothstep(34.0, 48.0, float(battle.camera_rig.distance))
	# 1. Group alive & visible soldiers by (team, squad_id)
	var groups := {}
	for u in battle.soldiers:
		if u == null or not is_instance_valid(u) or not u.is_alive():
			continue
		if int(u.team) != pteam and not u.seen:
			continue
		var key := "%d_%d" % [int(u.team), int(u.squad_id)]
		if not groups.has(key):
			groups[key] = {"team": int(u.team), "sq": int(u.squad_id), "sum": Vector3.ZERO, "n": 0, "hp": 0.0, "sel": false, "men": [], "cmdr": int(u.cmdr)}
		var g: Dictionary = groups[key]
		g["sum"] = (g["sum"] as Vector3) + u.global_position
		g["n"] = int(g["n"]) + 1
		g["men"].append(u)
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
		if near < 0.05:
			continue
		sp = _free_spot(sp, Vector2(86, 30))
		_draw_squad_badge(sp, font, UnitIcon.for_men(g["men"], int(g["team"])), battle.my_squads().find(int(g["sq"])) + 1, n, hp_avg, is_ally, is_sel, int(g["cmdr"]))
		_badges.append([Rect2(sp - Vector2(43, 34), Vector2(86, 30)), int(g["team"]), int(g["sq"])])

	# 2. Active & visible tanks
	for tk in battle.tanks:
		if tk == null or not is_instance_valid(tk) or tk.state != "active" or (battle.driver != null and battle.driver.tank == tk):
			continue
		if int(tk.team) != pteam and not tk.seen:
			continue
		var y_off := 4.15 if (tk.has_method("is_spaa") and tk.is_spaa()) else 3.0
		var world_p: Vector3 = tk.global_position + Vector3(0.0, y_off, 0.0)
		if cam.is_position_behind(world_p):
			continue
		var sp := cam.unproject_position(world_p)
		if not vp.grow(40.0).has_point(sp):
			continue
		var is_ally := int(tk.team) == pteam
		var crew_f := float(tk.crew_alive()) / maxf(1.0, float(tk.crew.size()))
		sp = _free_spot(sp, Vector2(78, 24))
		_draw_tank_badge(sp, font, UnitIcon.for_tank(tk), str(tk.short_name), crew_f, is_ally, bool(tk.selected), int(tk.cmdr))
		_badges.append([Rect2(sp - Vector2(39, 28), Vector2(78, 24)), int(tk.team), tk])

	if battle.platoon != null and battle.platoon.deploying:
		_draw_zone(cam, vp, font)

	if battle.capture is Operation and battle.capture.kind == "encircled":
		_draw_exit(cam, font)

	# 3. Clean World-Space Settlement Labels ("TOWN" / name + dynamic "TAKING · XX S" sub-line)
	_draw_settlement_labels(cam, vp, font)


## Two flags on the same place: the second goes above the first.
func _free_spot(p: Vector2, box: Vector2) -> Vector2:
	for _try in range(4):
		var r := Rect2(p - Vector2(box.x * 0.5, box.y + 5.0), box)
		var hit := _badges.filter(func(b): return (b[0] as Rect2).intersects(r))
		if hit.is_empty():
			break
		p.y = (hit[0][0] as Rect2).position.y - 1.0
	return p


## Our units whose flag is under the mouse.
func badge_at(p: Vector2) -> Array:
	for b in _badges:
		if b[1] == battle.player_team and (b[0] as Rect2).has_point(p):
			return [b[2]] if b[2] is Object else battle.squad_members(battle.player_team, b[2])
	return []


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
			if f.pulling >= 0:
				var word := "CHARGES" if battle.capture.charges() else ("RAISING" if f.progress * (1.0 if f.pulling == 0 else -1.0) >= 0.0 else "LOWERING")
				sub_s = "%s%s · %d S" % ["" if f.pulling == int(battle.player_team) else "ENEMY ", word, maxi(1, ceili(f.left(f.pulling)))]
				prog = absf(float(f.progress))
			elif absf(f.progress) > 0.02 and absf(f.progress) < 0.98:
				sub_s = "HALF WAY · NOBODY AT THE ROPE"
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


func _draw_squad_badge(p: Vector2, font: Font, icon: String, sq_num: int, count: int, hp_f: float, is_ally: bool, is_sel: bool, cmdr := 0) -> void:
	var numbered := is_ally and cmdr == 0
	var w := 86.0 if numbered else 72.0
	var h := 26.0
	var r := Rect2(p.x - w * 0.5, p.y - h - 6.0, w, h)
	var accent: Color = Color(0.94, 0.64, 0.26) if is_sel else (Skirmish.COLOURS[cmdr] if is_ally else Color(0.90, 0.38, 0.32))
	var bg := Color(0.058, 0.068, 0.080, 0.90) if is_ally else Color(0.14, 0.08, 0.08, 0.86)
	if is_sel:
		bg = Color(0.11, 0.095, 0.075, 0.95)
	var border := Color(accent, 0.95) if is_sel else Color(1.0, 1.0, 1.0, 0.22 if is_ally else 0.18)

	# Soft drop shadow + frosted plate + subtle top glass sheen + faction accent bar
	draw_rect(Rect2(r.position + Vector2(0, 2.0), r.size), Color(0.0, 0.0, 0.0, 0.44), true)
	draw_rect(r, bg, true)
	draw_line(r.position + Vector2(1.0, 1.0), Vector2(r.end.x - 1.0, r.position.y + 1.0), Color(1.0, 1.0, 1.0, 0.08), 1.0)
	draw_rect(Rect2(r.position, Vector2(2.5, r.size.y)), accent, true)
	draw_rect(r, border, false, 1.3 if is_sel else 1.0)

	var ic := Color(0.95, 0.94, 0.90, 0.96)
	var left_x := r.position.x + 5.0
	# Integrated squad number chip for player squads (clean, never pokes outside the plate)
	if numbered:
		var chip := Rect2(r.position.x + 3.0, r.position.y + 2.0, 14.0, r.size.y - 8.0)
		draw_rect(chip, Color(1.0, 1.0, 1.0, 0.07), true)
		var sqs := str(sq_num)
		var sqw := font.get_string_size(sqs, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		draw_string(font, Vector2(chip.position.x + (chip.size.x - sqw) * 0.5, r.position.y + 14.5), sqs, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, accent if is_sel else Color(0.76, 0.80, 0.85))
		left_x = chip.end.x + 3.0

	# Soldier count centered cleanly in its own dedicated slot (zero overlap with weapon icon!)
	var ns := str(count)
	var nw := font.get_string_size(ns, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var num_box_w := 18.0
	draw_string(font, Vector2(left_x + (num_box_w - nw) * 0.5, r.position.y + 15.0), ns, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, ic)
	# Crisp subtle divider separating count and weapon silhouette
	var div_x := left_x + num_box_w + 2.0
	draw_line(Vector2(div_x, r.position.y + 4.0), Vector2(div_x, r.end.y - 7.5), Color(1.0, 1.0, 1.0, 0.14), 1.0)
	# Crisp technical weapon silhouette with soft drop shadow
	var icon_p := Vector2(r.end.x - 4.0, r.position.y + 3.0)
	UnitIcon.draw(self, icon, icon_p + Vector2(0, 1.0), 14.5, Color(0, 0, 0, 0.55), true)
	UnitIcon.draw(self, icon, icon_p, 14.5, accent.lightened(0.25) if is_sel else ic, true)

	# Clean health bar along the bottom
	var bx := r.position.x + 4.5
	var bw := w - 8.5
	var by := r.end.y - 4.5
	draw_rect(Rect2(bx, by, bw, 2.2), Color(1, 1, 1, 0.14), true)
	var bcol := (Color(0.42, 0.78, 0.50, 0.95) if hp_f > 0.6 else Color(0.95, 0.68, 0.28, 0.95)) if is_ally else Color(0.90, 0.40, 0.34, 0.92)
	draw_rect(Rect2(bx, by, bw * hp_f, 2.2), bcol, true)


func _draw_tank_badge(p: Vector2, font: Font, icon: String, label_txt: String, crew_f: float, is_ally: bool, is_sel: bool, cmdr := 0) -> void:
	var txt_u := label_txt.to_upper()
	var w := 46.0 + font.get_string_size(txt_u, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	var h := 23.0
	var r := Rect2(p.x - w * 0.5, p.y - h - 6.0, w, h)
	var accent: Color = Color(0.94, 0.64, 0.26) if is_sel else (Skirmish.COLOURS[cmdr] if is_ally else Color(0.90, 0.38, 0.32))
	var bg := Color(0.058, 0.068, 0.080, 0.88) if is_ally else Color(0.14, 0.08, 0.08, 0.84)
	if is_sel:
		bg = Color(0.11, 0.095, 0.075, 0.94)
	var border := Color(accent, 0.95) if is_sel else Color(1.0, 1.0, 1.0, 0.20 if is_ally else 0.18)

	draw_rect(Rect2(r.position + Vector2(0, 2.0), r.size), Color(0.0, 0.0, 0.0, 0.44), true)
	draw_rect(r, bg, true)
	draw_line(r.position + Vector2(1.0, 1.0), Vector2(r.end.x - 1.0, r.position.y + 1.0), Color(1.0, 1.0, 1.0, 0.08), 1.0)
	draw_rect(Rect2(r.position, Vector2(2.5, r.size.y)), accent, true)
	draw_rect(r, border, false, 1.3 if is_sel else 1.0)

	var ic := Color(0.95, 0.94, 0.90, 0.96)
	var icon_p := r.position + Vector2(5.0, 2.2)
	UnitIcon.draw(self, icon, icon_p + Vector2(0, 1.0), 13.0, Color(0, 0, 0, 0.55))
	UnitIcon.draw(self, icon, icon_p, 13.0, accent.lightened(0.25) if is_sel else ic)
	draw_string(font, Vector2(r.position.x + 41.0, r.position.y + 13.0), txt_u, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, ic)

	var bx := r.position.x + 4.5
	var bw := w - 8.5
	var by := r.end.y - 4.5
	draw_rect(Rect2(bx, by, bw, 2.2), Color(1, 1, 1, 0.14), true)
	var bcol := Color(0.42, 0.78, 0.50, 0.95) if is_ally else Color(0.90, 0.38, 0.32, 0.95)
	draw_rect(Rect2(bx, by, bw * crew_f, 2.2), bcol, true)
