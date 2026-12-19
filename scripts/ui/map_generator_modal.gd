class_name MapGeneratorModal
extends Control
## Floating frosted-glass "MAP GENERATOR" modal (Defilade-inspired):
## 1. Header ("SKIRMISH RTS" / "MAP GENERATOR")
## 2. Live 2D Topographic Preview ("MAP") + Debug layer toggles (ALL/ELEV/MASK/ROADS/URBAN/OBJ)
## 3. Procedural city/map name + auto summary line
## 4. 2-column clickable cycling parameter grid + "NEW MAP" button
## 5. Shareable deterministic CODE (editable copy/paste)
## 6. Action footer ("NEXT" amber primary, "BACK" secondary, helper text)

signal confirmed(blueprint: MapBlueprint)
signal cancelled()

var params: Dictionary = {}
var blueprint: MapBlueprint

var _preview: MapPreview2D
var _name_lbl: Label
var _summary_lbl: Label
var _code_edit: LineEdit
var _code_status: Label
var _val_btns: Dictionary = {}
var _layer_btns: Dictionary = {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	params = MapGenConfig.default_params()
	_build_ui()
	_regenerate(true)


func _build_ui() -> void:
	# Dimming backdrop over the live 3D trench diorama (never reloads the 3D scene)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.035, 0.04, 0.62)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.glass_style(0.88, 18, 1))
	panel.custom_minimum_size = Vector2(560, 0)
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)

	# --- 1. Header ---
	var hdr := VBoxContainer.new()
	hdr.add_theme_constant_override("separation", 2)
	hdr.add_child(UiKit.label("SKIRMISH RTS", 10, UiKit.C_ACCENT, true))
	hdr.add_child(UiKit.label("MAP GENERATOR", 22, UiKit.C_TEXT, false))
	vb.add_child(hdr)

	# --- 2. 2D Topographic Preview ("MAP") + Debug Layer Bar ---
	var map_bar := HBoxContainer.new()
	map_bar.add_theme_constant_override("separation", 6)
	var ml := UiKit.label("MAP", 10, UiKit.C_DIM, true)
	ml.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_bar.add_child(ml)
	for lyr in ["ALL", "ELEV", "MASK", "ROADS", "URBAN", "OBJ"]:
		var lb := Button.new()
		lb.text = lyr
		lb.custom_minimum_size = Vector2(42, 20)
		lb.add_theme_font_override("font", UiKit.mono())
		lb.add_theme_font_size_override("font_size", 9)
		var captured: String = str(lyr)
		lb.pressed.connect(func(): _set_debug_layer(captured))
		map_bar.add_child(lb)
		_layer_btns[lyr] = lb
	vb.add_child(map_bar)

	var prev_wrap := CenterContainer.new()
	_preview = MapPreview2D.new()
	_preview.custom_minimum_size = Vector2(238, 238)
	prev_wrap.add_child(_preview)
	vb.add_child(prev_wrap)
	_refresh_layer_buttons("ALL")

	# --- 3. Procedural Name & Dynamic Summary ---
	var info_vb := VBoxContainer.new()
	info_vb.add_theme_constant_override("separation", 2)
	_name_lbl = UiKit.label("KOROSTEN", 17, UiKit.C_TEXT, true)
	_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summary_lbl = UiKit.label("Winter · 1.5 km · 1 city · 4 towns · 1 river.", 11, UiKit.C_DIM, false)
	_summary_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info_vb.add_child(_name_lbl)
	info_vb.add_child(_summary_lbl)
	vb.add_child(info_vb)

	# Thin divider
	var div1 := ColorRect.new()
	div1.color = Color(1, 1, 1, 0.12)
	div1.custom_minimum_size = Vector2(0, 1)
	vb.add_child(div1)

	# --- 4. Parameter Grid (2 columns) ---
	var top_map_row := HBoxContainer.new()
	var t_lbl := UiKit.label("MAP", 11, UiKit.C_DIM, true)
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_map_row.add_child(t_lbl)
	top_map_row.add_child(UiKit.label("MAP GENERATOR", 11, UiKit.C_ACCENT, true))
	vb.add_child(top_map_row)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 6)
	vb.add_child(grid)

	_add_param_cell(grid, "SIZE", "size", func(): _cycle_list("size", MapGenConfig.SIZES))
	_add_param_cell(grid, "BIOME", "biome", func(): _cycle_list("biome", MapGenConfig.BIOMES))
	_add_param_cell(grid, "GROUND", "ground", func(): _cycle_list("ground", MapGenConfig.GROUNDS))
	_add_param_cell(grid, "TIME", "time", func(): _cycle_list("time", MapGenConfig.TIMES))
	_add_param_cell(grid, "CITIES", "cities", func(): _cycle_int("cities", 0, MapGenConfig.CITIES_MAX))
	_add_param_cell(grid, "INDUSTRY", "industry", func(): _cycle_int("industry", 0, MapGenConfig.INDUSTRY_MAX))
	_add_param_cell(grid, "TOWNS", "towns", func(): _cycle_int("towns", 0, MapGenConfig.TOWNS_MAX))
	_add_param_cell(grid, "RIVERS", "rivers", func(): _cycle_list("rivers", MapGenConfig.RIVERS))
	_add_param_cell(grid, "HILLS", "hills", func(): _cycle_list("hills", MapGenConfig.HILLS))
	_add_param_cell(grid, "WOODS", "woods", func(): _cycle_list("woods", MapGenConfig.WOODS))
	_add_param_cell(grid, "STARTS", "starts", func(): _cycle_list("starts", MapGenConfig.STARTS))

	# "NEW MAP" button in bottom-right grid slot
	var new_btn := UiKit.button("NEW MAP", 11, 110.0)
	new_btn.custom_minimum_size = Vector2(0, 26)
	new_btn.pressed.connect(_on_new_map)
	grid.add_child(new_btn)

	# --- 5. Shareable Deterministic CODE ---
	var code_row := HBoxContainer.new()
	code_row.add_theme_constant_override("separation", 8)
	code_row.add_child(UiKit.label("CODE", 11, UiKit.C_DIM, true))
	_code_edit = LineEdit.new()
	_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_edit.add_theme_font_override("font", UiKit.mono())
	_code_edit.add_theme_font_size_override("font_size", 12)
	_code_edit.add_theme_color_override("font_color", UiKit.C_TEXT)
	_code_edit.add_theme_stylebox_override("normal", UiKit.glass_style(0.70, 6, 1))
	_code_edit.text_submitted.connect(_on_code_submitted)
	code_row.add_child(_code_edit)

	var apply_b := UiKit.button("APPLY", 10, 58.0)
	apply_b.custom_minimum_size = Vector2(58, 26)
	apply_b.pressed.connect(func(): _on_code_submitted(_code_edit.text))
	code_row.add_child(apply_b)

	var copy_b := UiKit.button("COPY", 10, 54.0)
	copy_b.custom_minimum_size = Vector2(54, 26)
	copy_b.pressed.connect(func():
		DisplayServer.clipboard_set(_code_edit.text)
		_code_status.text = "COPIED TO CLIPBOARD")
	code_row.add_child(copy_b)
	vb.add_child(code_row)

	_code_status = UiKit.label("", 10, UiKit.C_GOOD, true)
	vb.add_child(_code_status)

	# --- 6. Action Footer ---
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	var next_b := UiKit.button("NEXT", 14, 104.0)
	var nst := UiKit.glass_style(0.92, 8, 1)
	nst.border_color = UiKit.C_ACCENT
	nst.set_border_width_all(2)
	next_b.add_theme_stylebox_override("normal", nst)
	next_b.add_theme_color_override("font_color", UiKit.C_ACCENT)
	next_b.pressed.connect(func():
		MapBlueprint.active_blueprint = blueprint
		confirmed.emit(blueprint))
	var back_b := UiKit.button("BACK", 13, 88.0)
	back_b.custom_minimum_size = Vector2(88, 34)
	back_b.pressed.connect(func(): cancelled.emit())
	var hint := UiKit.label("Then your side, the fog and the rules, as on any map.", 11, UiKit.C_DIM, false)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	foot.add_child(next_b)
	foot.add_child(back_b)
	foot.add_child(hint)
	vb.add_child(foot)


func _add_param_cell(parent: GridContainer, label_txt: String, key: String, on_click: Callable) -> void:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lb := UiKit.label(label_txt, 11, UiKit.C_DIM, true)
	lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lb)

	var vb := Button.new()
	vb.flat = true
	vb.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vb.add_theme_font_override("font", UiKit.mono())
	vb.add_theme_font_size_override("font_size", 12)
	vb.add_theme_color_override("font_color", UiKit.C_TEXT)
	vb.add_theme_color_override("font_hover_color", UiKit.C_ACCENT)
	vb.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	vb.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	vb.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	vb.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	vb.pressed.connect(on_click)
	row.add_child(vb)
	parent.add_child(row)
	_val_btns[key] = vb


func _cycle_list(key: String, list: Array) -> void:
	var cur := str(params.get(key, list[0]))
	var i := (list.find(cur) + 1) % list.size()
	params[key] = list[i]
	_regenerate(true)


func _cycle_int(key: String, lo: int, hi: int) -> void:
	var cur := int(params.get(key, lo))
	params[key] = lo if cur >= hi else (cur + 1)
	_regenerate(true)


func _on_new_map() -> void:
	params["seed_suffix"] = MapCode.random_suffix()
	_regenerate(true)


func _on_code_submitted(text: String) -> void:
	var decoded := MapCode.decode(text)
	if decoded.is_empty():
		_code_status.add_theme_color_override("font_color", UiKit.C_BAD)
		_code_status.text = "INVALID CODE FORMAT"
		return
	params = decoded
	_code_status.add_theme_color_override("font_color", UiKit.C_GOOD)
	_code_status.text = "CODE DECODED"
	_regenerate(false)


func _set_debug_layer(lyr: String) -> void:
	_preview.set_debug_layer(lyr)
	_refresh_layer_buttons(lyr)


func _refresh_layer_buttons(active: String) -> void:
	for k in _layer_btns.keys():
		var b: Button = _layer_btns[k]
		var on := str(k) == active
		var st := UiKit.glass_style(0.90 if on else 0.55, 3, 1)
		st.border_color = UiKit.C_ACCENT if on else Color(1, 1, 1, 0.14)
		b.add_theme_stylebox_override("normal", st)
		b.add_theme_stylebox_override("hover", st)
		b.add_theme_color_override("font_color", UiKit.C_ACCENT if on else UiKit.C_DIM)


func _regenerate(auto_validate: bool) -> void:
	blueprint = MapBlueprintGen.generate(params, auto_validate)
	params = blueprint.params.duplicate(true)
	_preview.set_blueprint(blueprint)
	_name_lbl.text = blueprint.map_name
	_summary_lbl.text = blueprint.summary
	_code_edit.text = blueprint.code
	if _code_status.text != "COPIED TO CLIPBOARD" and _code_status.text != "CODE DECODED":
		_code_status.add_theme_color_override("font_color", UiKit.C_DIM)
		_code_status.text = "VALIDATED (BFS OK)" if blueprint.valid else "FALLBACK LAYOUT"

	# Sync all clickable parameter labels
	var km := float(MapGenConfig.SIZE_KM.get(str(params["size"]), 1.5))
	(_val_btns["size"] as Button).text = "%s (%.1f KM)" % [str(params["size"]), km]
	(_val_btns["biome"] as Button).text = str(params["biome"])
	(_val_btns["ground"] as Button).text = str(params["ground"])
	(_val_btns["time"] as Button).text = str(params["time"])
	(_val_btns["cities"] as Button).text = str(int(params["cities"]))
	(_val_btns["industry"] as Button).text = str(int(params["industry"]))
	(_val_btns["towns"] as Button).text = str(int(params["towns"]))
	(_val_btns["rivers"] as Button).text = str(params["rivers"])
	(_val_btns["hills"] as Button).text = str(params["hills"])
	(_val_btns["woods"] as Button).text = str(params["woods"])
	(_val_btns["starts"] as Button).text = str(params["starts"])
