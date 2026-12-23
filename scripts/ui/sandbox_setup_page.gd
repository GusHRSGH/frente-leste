class_name SandboxSetupPage
extends Control
## Full-screen Sandbox Army Builder inspired by tactical RTS sandbox setup:
## - Left panel: YOUR ARMY (BLUE) — Wehrmacht or Red Army
## - Right panel: ENEMY ARMY (RED) — Red Army or Wehrmacht
## - Top-right: Battlefield selector (Eastern Sector 1941 / Empty Flat Field / Map Generator)
## - LMB +1 (Shift +5), RMB -1 (Shift -5), CLEAR, SPECTATE, PLAY >

signal back_pressed
signal open_map_generator
signal launch_sandbox(config: Dictionary)

const INFANTRY_CARDS := [
	{"id": "rifle_sq", "label": "RIFLE SQUAD", "men": 6, "thumb": "res://assets/ui/unit_thumbs/rifle.png"},
	{"id": "smg_sq", "label": "SMG SQUAD", "men": 5, "thumb": "res://assets/ui/unit_thumbs/smg.png"},
	{"id": "mg_team", "label": "MG TEAM", "men": 3, "thumb": "res://assets/ui/unit_thumbs/at.png"},
	{"id": "sniper", "label": "SNIPER TEAM", "men": 2, "thumb": "res://assets/ui/unit_thumbs/sniper.png"},
	{"id": "mortar", "label": "MORTAR TEAM", "men": 3, "thumb": "res://assets/ui/unit_thumbs/mortar.png"},
]

const VEHICLE_CARDS := [
	{"id": "pz38t", "label": "PZ 38(T)", "thumb": "res://assets/ui/unit_thumbs/light_tank.png"},
	{"id": "pz4", "label": "PANZER IV", "thumb": "res://assets/ui/unit_thumbs/med_tank.png"},
	{"id": "t26", "label": "T-26", "thumb": "res://assets/ui/unit_thumbs/light_tank.png"},
	{"id": "t34", "label": "T-34/76", "thumb": "res://assets/ui/unit_thumbs/heavy_tank.png"},
]

const MAP_OPTIONS := [
	{"id": "eastern_sector_1941", "label": "EASTERN SECTOR 1941 (1200M)"},
	{"id": "sandbox_flat", "label": "EMPTY OPEN FIELD (600M)"},
	{"id": "village300", "label": "SMALL VILLAGE (300M)"},
]

var _blue_faction := 0 # 0=Wehrmacht, 1=Red Army
var _red_faction := 1
var _map_idx := 0
var _blue_counts: Dictionary = {"rifle_sq": 2, "mg_team": 1, "pz4": 1}
var _red_counts: Dictionary = {"rifle_sq": 2, "smg_sq": 1, "t34": 1}
var _blueprint_code := ""

var _blue_badges: Dictionary = {}
var _red_badges: Dictionary = {}
var _blue_summary: Label
var _red_summary: Label
var _blue_fac_btns: Array = []
var _red_fac_btns: Array = []
var _map_label: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	_refresh_all()


func set_blueprint_map(code: String) -> void:
	_blueprint_code = code
	if _map_label != null:
		_map_label.text = "CUSTOM GENERATOR · %s" % code


func _build_ui() -> void:
	# One big sheet in front of the map table
	var scrim := Panel.new()
	scrim.add_theme_stylebox_override("panel", UiKit.sheet_style())
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 14)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scrim)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 44)
	margin.add_theme_constant_override("margin_right", 44)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 22)
	add_child(margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 16)
	margin.add_child(root_v)

	# --- HEADER ROW ---
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 16)
	root_v.add_child(hdr)

	var title_v := VBoxContainer.new()
	title_v.add_theme_constant_override("separation", 1)
	title_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_v.add_child(UiKit.label("FRENTE LESTE 1941", 11, UiKit.C_DIM, true))
	title_v.add_child(UiKit.title("SANDBOX", 34))
	hdr.add_child(title_v)

	# Top-right battlefield selector + Map Generator button
	var bf_box := HBoxContainer.new()
	bf_box.add_theme_constant_override("separation", 12)
	bf_box.alignment = BoxContainer.ALIGNMENT_END
	hdr.add_child(bf_box)

	var bf_text := VBoxContainer.new()
	bf_text.add_theme_constant_override("separation", 2)
	var bfl := UiKit.label("BATTLEFIELD", 10, UiKit.C_DIM, true)
	bfl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bf_text.add_child(bfl)
	_map_label = UiKit.label(MAP_OPTIONS[0]["label"], 12, UiKit.C_TEXT, true)
	_map_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bf_text.add_child(_map_label)
	bf_box.add_child(bf_text)

	var cycle_btn := UiKit.button("SWITCH MAP", 12, 118.0)
	cycle_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	cycle_btn.custom_minimum_size = Vector2(118, 36)
	cycle_btn.pressed.connect(func():
		_blueprint_code = ""
		_map_idx = (_map_idx + 1) % MAP_OPTIONS.size()
		_map_label.text = MAP_OPTIONS[_map_idx]["label"])
	bf_box.add_child(cycle_btn)

	var mg_btn := UiKit.button("MAP GENERATOR", 12, 146.0)
	mg_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	mg_btn.custom_minimum_size = Vector2(146, 36)
	mg_btn.pressed.connect(func(): open_map_generator.emit())
	bf_box.add_child(mg_btn)

	# --- TWO ARMY PANELS SIDE BY SIDE ---
	var panels_h := HBoxContainer.new()
	panels_h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panels_h.add_theme_constant_override("separation", 22)
	root_v.add_child(panels_h)

	panels_h.add_child(_build_army_panel(true))
	panels_h.add_child(_build_army_panel(false))

	# --- FOOTER ROW (< BACK   |   SPECTATE   PLAY >) ---
	var foot_row := HBoxContainer.new()
	foot_row.add_theme_constant_override("separation", 12)
	root_v.add_child(foot_row)

	var back_btn := UiKit.ghost_button("<  BACK", 13, true)
	back_btn.custom_minimum_size = Vector2(110, 38)
	back_btn.pressed.connect(func(): back_pressed.emit())
	foot_row.add_child(back_btn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot_row.add_child(spacer)

	var spec_btn := UiKit.button("SPECTATE", 14, 150.0)
	spec_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	spec_btn.custom_minimum_size = Vector2(150, 40)
	spec_btn.pressed.connect(func(): _emit_launch(true))
	foot_row.add_child(spec_btn)

	var play_btn := UiKit.accent_button("PLAY  >", 15, 175.0)
	play_btn.custom_minimum_size = Vector2(175, 40)
	play_btn.pressed.connect(func(): _emit_launch(false))
	foot_row.add_child(play_btn)

	var hint := UiKit.label("click a unit to add one   ·   right-click takes one away   ·   shift for five   ·   ENTER play   ·   ESC back", 11, UiKit.C_DIM, true)
	root_v.add_child(hint)


func _build_army_panel(is_blue: bool) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UiKit.glass_style(0.76, 16, 1))
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	pc.add_child(vb)

	# Panel header: YOUR ARMY / ENEMY ARMY
	vb.add_child(UiKit.label("YOUR ARMY (BLUE)" if is_blue else "ENEMY ARMY (RED)", 11, UiKit.C_DIM, true))

	# Faction selector tabs
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 14)
	vb.add_child(tabs)
	var btn_list := _blue_fac_btns if is_blue else _red_fac_btns
	btn_list.clear()
	for fi in range(2):
		var fname := "WEHRMACHT" if fi == 0 else "RED ARMY"
		var tb := Button.new()
		tb.text = fname
		tb.flat = true
		tb.focus_mode = Control.FOCUS_NONE
		tb.add_theme_font_size_override("font_size", 14)
		var f_idx := fi
		tb.pressed.connect(func():
			if is_blue:
				_blue_faction = f_idx
			else:
				_red_faction = f_idx
			_refresh_all())
		tabs.add_child(tb)
		btn_list.append(tb)

	var sep := ColorRect.new()
	sep.color = UiKit.C_BORDER
	sep.custom_minimum_size = Vector2(0, 1)
	vb.add_child(sep)

	# Scrollable grids for INFANTRY & VEHICLES
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)

	var inner := VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_theme_constant_override("separation", 8)
	scroll.add_child(inner)

	inner.add_child(UiKit.label("INFANTRY", 10, UiKit.C_DIM, true))
	var inf_grid := GridContainer.new()
	inf_grid.columns = 5
	inf_grid.add_theme_constant_override("h_separation", 8)
	inf_grid.add_theme_constant_override("v_separation", 8)
	inner.add_child(inf_grid)
	for cdef in INFANTRY_CARDS:
		inf_grid.add_child(_make_unit_card(cdef, is_blue))

	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 6)
	inner.add_child(sp)

	inner.add_child(UiKit.label("VEHICLES", 10, UiKit.C_DIM, true))
	var veh_grid := GridContainer.new()
	veh_grid.columns = 5
	veh_grid.add_theme_constant_override("h_separation", 8)
	veh_grid.add_theme_constant_override("v_separation", 8)
	inner.add_child(veh_grid)
	for cdef in VEHICLE_CARDS:
		veh_grid.add_child(_make_unit_card(cdef, is_blue))

	# Bottom summary + CLEAR button
	var sum_row := HBoxContainer.new()
	vb.add_child(sum_row)
	var sl := UiKit.label("0 MEN   0 VEHICLES", 13, UiKit.C_TEXT, true)
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sum_row.add_child(sl)
	if is_blue:
		_blue_summary = sl
	else:
		_red_summary = sl

	var clr := UiKit.ghost_button("CLEAR", 12, true)
	clr.add_theme_color_override("font_color", UiKit.C_DIM)
	clr.pressed.connect(func():
		if is_blue:
			_blue_counts.clear()
		else:
			_red_counts.clear()
		_refresh_all())
	sum_row.add_child(clr)

	return pc


func _make_unit_card(cdef: Dictionary, is_blue: bool) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(96, 86)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.button_mask = MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT

	var st_n := StyleBoxFlat.new()
	st_n.bg_color = UiKit.C_CARD
	st_n.border_color = UiKit.C_BORDER
	st_n.set_border_width_all(1)
	var st_h := st_n.duplicate() as StyleBoxFlat
	st_h.bg_color = UiKit.C_CARD_HI
	st_h.border_color = UiKit.C_ACCENT
	b.add_theme_stylebox_override("normal", st_n)
	b.add_theme_stylebox_override("hover", st_h)
	b.add_theme_stylebox_override("pressed", st_h)

	# Portrait thumbnail
	var thumb_path: String = str(cdef.get("thumb", ""))
	if thumb_path != "" and ResourceLoader.exists(thumb_path):
		var tr := TextureRect.new()
		tr.texture = load(thumb_path)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.offset_left = 4; tr.offset_right = -4; tr.offset_top = 4; tr.offset_bottom = -20
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(tr)

	# Unit label at bottom
	var lbl := UiKit.label(str(cdef["label"]), 9, UiKit.C_TEXT, true)
	lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	lbl.offset_top = -18; lbl.offset_bottom = -2
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(lbl)

	# Count badge at top-left
	var badge := UiKit.label("", 15, UiKit.C_ACCENT, true)
	badge.set_anchors_preset(Control.PRESET_TOP_LEFT)
	badge.offset_left = 6; badge.offset_top = 3
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(badge)

	var cid: String = str(cdef["id"])
	if is_blue:
		_blue_badges[cid] = badge
	else:
		_red_badges[cid] = badge

	b.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed:
			var mb := ev as InputEventMouseButton
			var step := 5 if Input.is_key_pressed(KEY_SHIFT) else 1
			var counts := _blue_counts if is_blue else _red_counts
			var cur := int(counts.get(cid, 0))
			if mb.button_index == MOUSE_BUTTON_LEFT:
				counts[cid] = mini(25, cur + step)
				_refresh_all()
				b.accept_event()
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				counts[cid] = maxi(0, cur - step)
				if int(counts[cid]) <= 0:
					counts.erase(cid)
				_refresh_all()
				b.accept_event())
	return b


func _refresh_all() -> void:
	for is_blue in [true, false]:
		var counts := _blue_counts if is_blue else _red_counts
		var badges := _blue_badges if is_blue else _red_badges
		var fac := _blue_faction if is_blue else _red_faction
		var btns := _blue_fac_btns if is_blue else _red_fac_btns
		var accent := UiKit.C_BLUE if is_blue else UiKit.C_RED
		for i in range(btns.size()):
			var tb: Button = btns[i]
			tb.add_theme_color_override("font_color", accent if i == fac else UiKit.C_DIM)

		var total_men := 0
		var total_veh := 0
		for cdef in INFANTRY_CARDS:
			var cid: String = str(cdef["id"])
			var n := int(counts.get(cid, 0))
			total_men += n * int(cdef["men"])
			if badges.has(cid):
				(badges[cid] as Label).text = str(n) if n > 0 else ""
		for cdef in VEHICLE_CARDS:
			var cid: String = str(cdef["id"])
			var n := int(counts.get(cid, 0))
			total_veh += n
			if badges.has(cid):
				(badges[cid] as Label).text = str(n) if n > 0 else ""

		var sum_lbl := _blue_summary if is_blue else _red_summary
		if sum_lbl != null:
			sum_lbl.text = "%d MEN   ·   %d VEHICLES" % [total_men, total_veh]


func _emit_launch(spectate: bool) -> void:
	var map_id: String = "blueprint" if _blueprint_code != "" else str(MAP_OPTIONS[_map_idx]["id"])
	var cfg := {
		"sandbox": true,
		"spectator": spectate,
		"side": _blue_faction,
		"blue_faction": _blue_faction,
		"red_faction": _red_faction,
		"blue_roster": _blue_counts.duplicate(true),
		"red_roster": _red_counts.duplicate(true),
		"map": map_id,
		"blueprint_code": _blueprint_code,
		"weather": 1,
		"mode": "sandbox",
		"tanks": true,
		"squads": 1,
	}
	launch_sandbox.emit(cfg)
