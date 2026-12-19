extends Node
## Main menu: live 3D golden-hour trench diorama (MenuDiorama) + heavy left directional vignette
## + purely typographic left navigation + bottom-right frosted-glass update card.
## Sub-pages (Single Player / Battle setup, Replays, Wiki, Options, Credits, Patch Notes)
## open in matching dark frosted-glass overlays without leaving the diorama.

const BATTLE_SCENE := "res://scenes/main.tscn"

const VIGNETTE_SHADER := """
shader_type canvas_item;
void fragment() {
	vec2 uv = UV;
	// Heavy dark gradient over the left third for crisp typographic legibility (zero boxes!)
	float left_dark = smoothstep(0.56, 0.04, uv.x) * 0.88;
	// Soft radial vignette on top, bottom and right edges
	vec2 d = (uv - vec2(0.56, 0.50)) * vec2(1.1, 1.35);
	float rad = smoothstep(0.32, 0.92, length(d)) * 0.62;
	float a = clamp(max(left_dark, rad), 0.0, 0.94);
	COLOR = vec4(0.035, 0.040, 0.045, a);
}
"""

var _diorama: MenuDiorama
var _ui: CanvasLayer
var _root: Control
var _home_box: Control
var _choose_box: Control
var _mapgen_modal: MapGeneratorModal
var _modal_wrap: CenterContainer
var _modal_body: VBoxContainer
var _fps_lbl: Label
var _show_fps := false
var _page := "home"
var _form := {}
var _shot_dir := ""
var _shot_frames := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--lang="):
			Settings.game["language"] = a.get_slice("=", 1)
		elif a.begins_with("--menu-shot="):
			_shot_dir = a.get_slice("=", 1)
		elif a.begins_with("--menu-page="):
			_page = a.get_slice("=", 1)
		elif a == "--autobattle" or a.begins_with("--shots=") or a.begins_with("--test-"):
			if not args.has("--menu"):
				get_tree().call_deferred("change_scene_to_file", BATTLE_SCENE)
				return

	_form = Settings.battle.duplicate(true)
	_diorama = MenuDiorama.new()
	add_child(_diorama)

	_ui = CanvasLayer.new()
	_ui.layer = 10
	add_child(_ui)

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(_root)

	# Heavy directional vignette shader over the live 3D diorama
	var vig := ColorRect.new()
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = VIGNETTE_SHADER
	var sm := ShaderMaterial.new()
	sm.shader = sh
	vig.material = sm
	_root.add_child(vig)

	_build_home_layout()
	_build_choose_map_layout()
	_build_modal_container()

	_fps_lbl = UiKit.label("", 12, UiKit.C_DIM, true)
	_fps_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_fps_lbl.offset_left = -160
	_fps_lbl.offset_top = 14
	_fps_lbl.offset_right = -16
	_fps_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fps_lbl.visible = false
	_root.add_child(_fps_lbl)

	if _page != "home":
		_open_page(_page)


func _build_home_layout() -> void:
	_home_box = Control.new()
	_home_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_home_box)

	# Top-left stenciled title + thin hairline + purely typographic vertical menu
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	col.offset_left = 54
	col.offset_top = 82
	col.offset_right = 420
	col.offset_bottom = -96
	col.add_theme_constant_override("separation", 6)
	_home_box.add_child(col)

	var logo := UiKit.title("FRENTE LESTE", 44)
	col.add_child(logo)
	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 10)
	sub_row.add_child(UiKit.label("1 9 4 1", 13, UiKit.C_ACCENT, true))
	var hr := ColorRect.new()
	hr.color = Color(1, 1, 1, 0.16)
	hr.custom_minimum_size = Vector2(210, 1)
	hr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sub_row.add_child(hr)
	col.add_child(sub_row)

	var sp1 := Control.new()
	sp1.custom_minimum_size = Vector2(0, 34)
	col.add_child(sp1)

	var first_btn: Button = null
	var items := [
		["SINGLE PLAYER", true, "", func(): _open_page("choose_map")],
		["CAMPAIGN", false, "COMING SOON", Callable()],
		["MULTIPLAYER", false, "COMING SOON", Callable()],
		["REPLAYS", true, "", func(): _open_page("watch")],
		["WIKI", true, "", func(): _open_page("wiki")],
		["OPTIONS", true, "", func(): _open_page("options")],
	]
	for it in items:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 18)
		var b := UiKit.ghost_button(it[0], 18, it[1])
		b.custom_minimum_size = Vector2(180, 30)
		if it[1] and (it[3] as Callable).is_valid():
			b.pressed.connect(it[3])
		if first_btn == null and it[1]:
			first_btn = b
		row.add_child(b)
		if String(it[2]) != "":
			var pl := UiKit.pill(it[2], UiKit.C_DIM)
			pl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(pl)
		col.add_child(row)

	var sp2 := Control.new()
	sp2.custom_minimum_size = Vector2(0, 18)
	col.add_child(sp2)

	for it2 in [
		["CREDITS", func(): _open_page("credits")],
		["QUIT", func(): get_tree().quit()],
	]:
		var b2 := UiKit.ghost_button(it2[0], 15, true)
		b2.add_theme_color_override("font_color", UiKit.C_DIM)
		b2.pressed.connect(it2[1])
		col.add_child(b2)

	if first_btn != null:
		first_btn.grab_focus()

	# Bottom-left 2-line subtle footer (keybinds + build metadata)
	var foot := VBoxContainer.new()
	foot.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	foot.offset_left = 54
	foot.offset_top = -62
	foot.offset_right = 560
	foot.offset_bottom = -20
	foot.add_theme_constant_override("separation", 3)
	_home_box.add_child(foot)
	foot.add_child(UiKit.label("↑↓ choose    ENTER select    F11 fullscreen    F3 frame time", 11, UiKit.C_DIM, true))
	foot.add_child(UiKit.label("EARLY ACCESS · v0.4.0 build 19 Dec · FRENTE LESTE 1941", 10, Color(0.42, 0.44, 0.47), true))

	# Bottom-right compact frosted-glass update card
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.glass_style(0.76, 14, 1))
	card.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	card.offset_left = -280
	card.offset_top = -126
	card.offset_right = -28
	card.offset_bottom = -24
	_home_box.add_child(card)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 4)
	card.add_child(cv)
	var ch := HBoxContainer.new()
	var c_new := UiKit.label("NEW UPDATE", 10, UiKit.C_ACCENT, true)
	c_new.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ch.add_child(c_new)
	ch.add_child(UiKit.label("19 DEC", 10, UiKit.C_DIM, true))
	cv.add_child(ch)
	cv.add_child(UiKit.label("v0.4.0", 20, UiKit.C_TEXT, false))
	cv.add_child(UiKit.label("diorama UI, 1600m city-region, CC0 flora", 11, UiKit.C_DIM, false))
	var pbtn := UiKit.ghost_button("PATCH NOTES ›", 11, true)
	pbtn.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pbtn.add_theme_color_override("font_color", UiKit.C_TEXT)
	pbtn.pressed.connect(func(): _open_page("patch_notes"))
	cv.add_child(pbtn)


func _build_choose_map_layout() -> void:
	_choose_box = Control.new()
	_choose_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_choose_box.visible = false
	_root.add_child(_choose_box)

	# Same top-left stenciled title + "CHOOSE A MAP" header
	var top := VBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_LEFT)
	top.offset_left = 54
	top.offset_top = 64
	top.offset_right = 880
	top.add_theme_constant_override("separation", 4)
	_choose_box.add_child(top)
	top.add_child(UiKit.title("FRENTE LESTE", 38))
	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 12)
	sub_row.add_child(UiKit.label("1 9 4 1", 12, UiKit.C_ACCENT, true))
	sub_row.add_child(UiKit.label("·  CHOOSE A MAP", 14, UiKit.C_TEXT, true))
	top.add_child(sub_row)

	# 2 vertical borderless columns (left & right) over the live 3D trench diorama
	var cols := HBoxContainer.new()
	cols.set_anchors_preset(Control.PRESET_TOP_LEFT)
	cols.offset_left = 54
	cols.offset_top = 158
	cols.offset_right = 920
	cols.offset_bottom = 600
	cols.add_theme_constant_override("separation", 48)
	_choose_box.add_child(cols)

	var col1 := VBoxContainer.new()
	col1.custom_minimum_size = Vector2(360, 0)
	col1.add_theme_constant_override("separation", 16)
	var col2 := VBoxContainer.new()
	col2.custom_minimum_size = Vector2(360, 0)
	col2.add_theme_constant_override("separation", 16)
	cols.add_child(col1)
	cols.add_child(col2)

	var col1_items := [
		{"title": "MAP GENERATOR", "desc": "A map made for this match. Its size, season, towns, rivers and hills are yours.", "enabled": true, "on_pick": func(): _open_page("map_gen")},
		{"title": "EASTERN FRONT VILLAGE", "desc": "Ukrainian collective farm, dirt roads, orchard hedgerows and thatched khatas.", "enabled": true, "on_pick": func(): _pick_preset_map("ukr_village")},
		{"title": "RIVER CROSSING", "desc": "Wide eastern river, contested timber bridge and entrenched opposite banks.", "enabled": true, "on_pick": func(): _pick_preset_map("river_crossing")},
		{"title": "SMALL TOWN", "desc": "Crossroads market square, brick buildings and dense urban street fighting.", "enabled": true, "on_pick": func(): _pick_preset_map("small_town")},
	]
	var col2_items := [
		{"title": "BELARUSIAN FOREST", "desc": "Dense pine and fir woodland, muddy logging tracks and close-range ambushes.", "enabled": true, "on_pick": func(): _pick_preset_map("by_forest")},
		{"title": "OPERATIONAL REGION 1600M", "desc": "Large-scale 1.6 km sector with layered city districts, satellite villages and armor plains.", "enabled": true, "on_pick": func(): _pick_preset_map("eastern_region")},
		{"title": "SOVIET CITY", "desc": "Heavy industrial boulevard, rail yard and ruined stone apartment blocks.", "enabled": false, "on_pick": Callable()},
		{"title": "REALISTIC AUTUMN", "desc": "Rasputitsa mud, golden birch ridges and long-range armored engagements.", "enabled": false, "on_pick": Callable()},
	]

	var first_btn: Button = null
	for item in col1_items:
		var b := _make_map_entry(item)
		if first_btn == null:
			first_btn = b
		col1.add_child(b)
	for item in col2_items:
		col2.add_child(_make_map_entry(item))

	# Separated BACK button below Column 1
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 12)
	col1.add_child(sp)
	var back_b := UiKit.ghost_button("BACK", 15, true)
	back_b.add_theme_color_override("font_color", UiKit.C_DIM)
	back_b.pressed.connect(func(): _open_page("home"))
	col1.add_child(back_b)
	_choose_box.set_meta("first_btn", first_btn)

	# Bottom-left 2-line subtle footer
	var foot := VBoxContainer.new()
	foot.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	foot.offset_left = 54
	foot.offset_top = -62
	foot.offset_right = 640
	foot.offset_bottom = -20
	foot.add_theme_constant_override("separation", 3)
	_choose_box.add_child(foot)
	foot.add_child(UiKit.label("↑↓ choose   ·   ENTER select   ·   ESC back   ·   F11 fullscreen", 11, UiKit.C_DIM, true))
	foot.add_child(UiKit.label("EARLY ACCESS · v0.4.0 build 19 Dec · FRENTE LESTE 1941", 10, Color(0.42, 0.44, 0.47), true))


func _make_map_entry(item: Dictionary) -> Button:
	var enabled: bool = bool(item["enabled"])
	var b := Button.new()
	b.flat = true
	b.disabled = not enabled
	b.custom_minimum_size = Vector2(345, 58)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT

	var normal_st := StyleBoxFlat.new()
	normal_st.bg_color = Color(0, 0, 0, 0)
	normal_st.border_width_left = 2
	normal_st.border_color = Color(1, 1, 1, 0.0)
	normal_st.content_margin_left = 12
	var active_st := StyleBoxFlat.new()
	active_st.bg_color = Color(0, 0, 0, 0)
	active_st.border_width_left = 2
	active_st.border_color = UiKit.C_ACCENT
	active_st.content_margin_left = 12
	b.add_theme_stylebox_override("normal", normal_st)
	b.add_theme_stylebox_override("hover", active_st if enabled else normal_st)
	b.add_theme_stylebox_override("focus", active_st if enabled else normal_st)
	b.add_theme_stylebox_override("pressed", active_st if enabled else normal_st)
	b.add_theme_stylebox_override("disabled", normal_st)

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 2)
	b.add_child(vb)

	var hrow := HBoxContainer.new()
	hrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hrow.add_theme_constant_override("separation", 10)
	var t_lbl := UiKit.label(str(item["title"]), 16, UiKit.C_TEXT if enabled else Color(0.45, 0.47, 0.50), false)
	t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hrow.add_child(t_lbl)
	if not enabled:
		var pl := UiKit.pill("COMING SOON", Color(0.45, 0.47, 0.50))
		pl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hrow.add_child(pl)
	vb.add_child(hrow)

	var d_lbl := UiKit.label(str(item["desc"]), 11, UiKit.C_DIM if enabled else Color(0.38, 0.40, 0.42), false)
	d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(d_lbl)

	if enabled and (item["on_pick"] as Callable).is_valid():
		b.pressed.connect(item["on_pick"])
	return b


func _pick_preset_map(map_id: String) -> void:
	MapBlueprint.active_blueprint = null
	_form["map"] = map_id
	_open_page("new")


func _build_modal_container() -> void:
	_modal_wrap = CenterContainer.new()
	_modal_wrap.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_wrap.visible = false
	_root.add_child(_modal_wrap)

	var panel := UiKit.panel(0.86)
	panel.custom_minimum_size = Vector2(680, 0)
	_modal_wrap.add_child(panel)

	_modal_body = VBoxContainer.new()
	_modal_body.add_theme_constant_override("separation", 12)
	panel.add_child(_modal_body)


func _open_page(name: String) -> void:
	_page = name
	for c in _modal_body.get_children():
		c.queue_free()
	if _mapgen_modal != null:
		_mapgen_modal.queue_free()
		_mapgen_modal = null
	_home_box.visible = false
	_choose_box.visible = false
	_modal_wrap.visible = false

	if name == "home":
		_home_box.visible = true
		return
	if name == "choose_map":
		_choose_box.visible = true
		var fb = _choose_box.get_meta("first_btn", null)
		if fb is Button:
			(fb as Button).grab_focus()
		return
	if name == "map_gen":
		_mapgen_modal = MapGeneratorModal.new()
		_mapgen_modal.confirmed.connect(func(bp: MapBlueprint):
			MapBlueprint.active_blueprint = bp
			_form["map"] = "blueprint"
			_form["seed"] = MapCode.hash_string(bp.code) & 0x7FFFFFFF
			var pal: Dictionary = MapGenConfig.BIOME_PALETTE.get(str(bp.params.get("biome", "WINTER")), {})
			if pal.has("weather_id"):
				_form["weather"] = int(pal["weather_id"]) + 1
			_open_page("new"))
		_mapgen_modal.cancelled.connect(func(): _open_page("choose_map"))
		_root.add_child(_mapgen_modal)
		return

	_modal_wrap.visible = true
	match name:
		"new":
			_page_battle(false)
		"watch":
			_page_battle(true)
		"options":
			_page_options()
		"wiki":
			_page_wiki()
		"credits":
			_page_credits()
		"patch_notes":
			_page_patch_notes()


func _page_battle(watch: bool) -> void:
	var title_s := "REPLAYS / AI VS AI" if watch else "MATCH RULES & DEPLOYMENT"
	if not watch and str(_form.get("map", "")) == "blueprint" and MapBlueprint.active_blueprint != null:
		title_s = "MAP GENERATOR · %s (%s)" % [MapBlueprint.active_blueprint.map_name, MapBlueprint.active_blueprint.code]
	_modal_body.add_child(UiKit.label(title_s, 18, UiKit.C_ACCENT if str(_form.get("map", "")) == "blueprint" else UiKit.C_TEXT))
	var mode_i := 1 if str(_form.get("mode", "platoon")) == "capture" else 0
	var map_i := maxi(0, MapDefs.IDS.find(str(_form.get("map", "ukr_village"))))
	var map_row := UiKit.choice_row([
		"Vila 300m",
		"Vale 500m",
		"Vila Ucraniana 600m",
		"Floresta 520m",
		"Cidade 600m",
		"Rio 640m",
		"Regiao 1600m",
	], map_i, func(i): _form["map"] = MapDefs.IDS[i])
	var modes := UiKit.choice_row(["Platoon vs Platoon", "Capture Points"], mode_i, func(i):
		_form["mode"] = ["platoon", "capture"][i])
	_modal_body.add_child(UiKit.field("Mode", modes))
	_modal_body.add_child(UiKit.field("Map", map_row))

	var seed_in := LineEdit.new()
	seed_in.placeholder_text = "Random (or type e.g. 1941)"
	seed_in.custom_minimum_size = Vector2(240, 30)
	var cur_seed := int(_form.get("seed", -1))
	seed_in.text = str(cur_seed) if cur_seed >= 0 else ""
	seed_in.text_changed.connect(func(txt: String):
		var clean := txt.strip_edges()
		_form["seed"] = int(clean) if clean.is_valid_int() else -1)
	_modal_body.add_child(UiKit.field("Map Seed", seed_in))

	if not watch:
		_modal_body.add_child(UiKit.field("Side", UiKit.choice_row(["Wehrmacht", "Red Army"], int(_form.get("side", 0)),
			func(i): _form["side"] = i)))
		_modal_body.add_child(UiKit.field("Difficulty", UiKit.choice_row(["Easy", "Normal", "Hard"], int(_form.get("difficulty", 1)),
			func(i): _form["difficulty"] = i)))
	_modal_body.add_child(UiKit.field("Weather", UiKit.choice_row(["Random", "Golden Hour", "Misty", "Rain"], int(_form.get("weather", 1)),
		func(i): _form["weather"] = i)))
	_modal_body.add_child(UiKit.field("Squads", UiKit.choice_row(["1", "2", "3"], clampi(int(_form.get("squads", 3)) - 1, 0, 2),
		func(i): _form["squads"] = i + 1)))
	_modal_body.add_child(UiKit.field("Tanks", UiKit.choice_row(["Yes", "No"], 0 if bool(_form.get("tanks", true)) else 1,
		func(i): _form["tanks"] = i == 0)))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var start := UiKit.button("WATCH BATTLE" if watch else "DEPLOY", 16, 200.0)
	start.pressed.connect(func():
		_form["spectator"] = watch
		Settings.battle = _form.duplicate(true)
		Settings.background = false
		Settings.save()
		get_tree().change_scene_to_file(BATTLE_SCENE))
	var back := UiKit.button("BACK", 14, 110.0)
	back.pressed.connect(func(): _open_page("home"))
	row.add_child(start)
	row.add_child(back)
	_modal_body.add_child(row)
	start.grab_focus()


func _page_options() -> void:
	var op := OptionsPanel.new()
	op.closed.connect(func(): _open_page("home"))
	_modal_body.add_child(op)


func _page_wiki() -> void:
	_modal_body.add_child(UiKit.label("FIELD MANUAL / CONTROLS", 20, UiKit.C_TEXT))
	var txt := "LMB: Select / Box-Select   |   RMB: Move to Cover / Focus Fire\nWASD / Edge Pan: Move Camera   |   Q/E: Rotate   |   Wheel: Zoom\nSPACE: Tactical Pause (orders work paused)\nT: Direct Control (Tank)   |   F: Follow Soldier   |   N: Artillery/Smoke\nF3: Procedural Zone & Road Network Debug   |   F11: Fullscreen"
	var l := UiKit.label(txt, 13, UiKit.C_DIM, true)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_modal_body.add_child(l)
	var back := UiKit.button("BACK", 14, 120.0)
	back.pressed.connect(func(): _open_page("home"))
	_modal_body.add_child(back)


func _page_credits() -> void:
	_modal_body.add_child(UiKit.label("CREDITS", 20, UiKit.C_TEXT))
	_modal_body.add_child(UiKit.label("FRENTE LESTE 1941 — Eastern Front Tactical RTS\nEngine: Godot 4.3 · 3D AI Soldiers & Props · Poly Haven CC0 Flora", 13, UiKit.C_DIM, true))
	var back := UiKit.button("BACK", 14, 120.0)
	back.pressed.connect(func(): _open_page("home"))
	_modal_body.add_child(back)


func _page_patch_notes() -> void:
	_modal_body.add_child(UiKit.label("PATCH NOTES — v0.4.0 (19 DEC)", 20, UiKit.C_ACCENT))
	var notes := "- New Live 3D Trench Diorama Main Menu with Tilt-Shift DoF & Golden Hour lighting\n- Complete Frosted-Glass Tactical HUD, 45° Diamond Minimap & Radial Fog of War\n- Giant 1600x1600m Operational City-Region with 4 Asymmetric Urban Districts\n- 4-Level Curved Organic Road Network & BFS Connectivity Validator\n- 10 Poly Haven CC0 Foliage & Tree Models instanced via MultiMesh\n- All 9 AI 3D Soldiers with HQ LOD1 active at normal RTS camera distances"
	var l := UiKit.label(notes, 13, UiKit.C_TEXT, true)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_modal_body.add_child(l)
	var back := UiKit.button("BACK", 14, 120.0)
	back.pressed.connect(func(): _open_page("home"))
	_modal_body.add_child(back)


func _process(_delta: float) -> void:
	if _show_fps and _fps_lbl != null:
		_fps_lbl.text = "%.1f ms (%d FPS)" % [1000.0 / maxf(1.0, Engine.get_frames_per_second()), Engine.get_frames_per_second()]
	if _shot_dir != "":
		_shot_frames += 1
		if _shot_frames == 12:
			DirAccess.make_dir_recursive_absolute(_shot_dir)
			get_viewport().get_texture().get_image().save_png("%s/menu_%s.png" % [_shot_dir, _page])
			get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE and _page != "home":
			if _page == "map_gen" or _page == "new":
				_open_page("choose_map")
			else:
				_open_page("home")
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F11:
			var m := DisplayServer.window_get_mode()
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if m == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)
		elif event.keycode == KEY_F3:
			_show_fps = not _show_fps
			_fps_lbl.visible = _show_fps
