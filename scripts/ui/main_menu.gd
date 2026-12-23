extends Node
## Main menu: live 3D golden-hour trench diorama (MenuDiorama) + heavy left directional vignette
## + purely typographic left navigation + bottom-right frosted-glass update card.
## Sub-pages (Choose a Map, Map Generator, Match Rules & Deployment, Replays, Wiki, Options, Credits)
## open in matching dark frosted-glass overlays without leaving the diorama.

const BATTLE_SCENE := "res://scenes/main.tscn"
const STUDIO_SCENE := "res://scenes/anim_studio.tscn"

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
var _sandbox_page: SandboxSetupPage
var _mapgen_return_page := "choose_map"
var _mapgen_modal: MapGeneratorModal
var _modal_wrap: CenterContainer
var _modal_body: VBoxContainer
var _perf_overlay: PerfOverlay
var _page := "home"
var _form := {}
var _shot_dir := ""
var _shot_frames := 0

# Unified Mouse + Keyboard selection state for CHOOSE A MAP
var _choose_entries: Array[Dictionary] = []
var _choose_col1_count := 0
var _choose_idx := 0
var _choose_back_btn: Button = null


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
		elif a == "--qa-smoke":
			get_tree().call_deferred("change_scene_to_file", "res://scripts/qa/qa_smoke_test.tscn")
			return
		elif a == "--autobattle" or a.begins_with("--shots=") or a.begins_with("--test-"):
			if not args.has("--menu"):
				get_tree().call_deferred("change_scene_to_file", BATTLE_SCENE)
				return

	if Settings.battle.get("dev", false):
		# The Dev Mode battle is a one-off: it must not leak into the next normal one.
		for k in ["dev", "sandbox", "blue_roster", "red_roster"]:
			Settings.battle.erase(k)
		Settings.battle["map"] = "eastern_sector_1941"
		Settings.battle["mode"] = "capture"
		Settings.battle["squads"] = 3
	_form = Settings.battle.duplicate(true)
	if not _form.has("map") or str(_form["map"]) == "" or str(_form["map"]) == "ukr_village":
		_form["map"] = "eastern_sector_1941"

	_diorama = MenuDiorama.new()
	add_child(_diorama)

	_ui = CanvasLayer.new()
	_ui.layer = 10
	add_child(_ui)

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_root)

	# Heavy directional vignette shader over the live 3D diorama (strictly MOUSE_FILTER_IGNORE)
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

	_perf_overlay = PerfOverlay.new()
	add_child(_perf_overlay)

	if _page != "home":
		_open_page(_page)


func _build_home_layout() -> void:
	_home_box = Control.new()
	_home_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_home_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_home_box)

	# Top-left stenciled title + thin hairline + purely typographic vertical menu
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	col.offset_left = 54
	col.offset_top = 72
	col.offset_right = 420
	col.offset_bottom = -84
	col.add_theme_constant_override("separation", 6)
	_home_box.add_child(col)

	var logo := UiKit.title("FRENTE LESTE", 46)
	col.add_child(logo)
	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 10)
	sub_row.add_child(UiKit.label("1 9 4 1", 13, UiKit.C_ACCENT, true))
	var hr := ColorRect.new()
	hr.color = Color(0.88, 0.57, 0.22, 0.45)
	hr.custom_minimum_size = Vector2(210, 1)
	hr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_row.add_child(hr)
	col.add_child(sub_row)
	col.add_child(UiKit.label("EASTERN FRONT TACTICAL RTS", 10, Color(0.62, 0.64, 0.68), true))

	var sp1 := Control.new()
	sp1.custom_minimum_size = Vector2(0, 30)
	sp1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(sp1)

	var first_btn: Button = null
	var items := [
		["SINGLE PLAYER", true, "", func(): _open_page("choose_map")],
		["SANDBOX", true, "", func(): _open_page("sandbox")],
		["CAMPAIGN", false, "COMING SOON", Callable()],
		["MULTIPLAYER", false, "COMING SOON", Callable()],
		["REPLAYS", true, "", func(): _open_page("watch")],
		["WIKI", true, "", func(): _open_page("wiki")],
		["OPTIONS", true, "", func(): _open_page("options")],
		["DEV MODE", true, "", func(): _open_page("dev")],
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
			pl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(pl)
		col.add_child(row)

	var sp2 := Control.new()
	sp2.custom_minimum_size = Vector2(0, 18)
	sp2.mouse_filter = Control.MOUSE_FILTER_IGNORE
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

	# Bottom-left responsive footer
	var foot := VBoxContainer.new()
	foot.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	foot.offset_left = 54
	foot.offset_top = -54
	foot.offset_right = 640
	foot.offset_bottom = -16
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_theme_constant_override("separation", 2)
	_home_box.add_child(foot)
	foot.add_child(UiKit.label("↑↓ choose    ENTER select    F11 fullscreen    F3 perf monitor", 11, UiKit.C_DIM, true))
	foot.add_child(UiKit.label("EARLY ACCESS · v0.6.0 · FRENTE LESTE 1941", 10, Color(0.42, 0.44, 0.47), true))

	# Bottom-right compact frosted-glass update card
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.glass_style(0.76, 14, 1))
	card.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	card.offset_left = -296
	card.offset_top = -126
	card.offset_right = -24
	card.offset_bottom = -20
	_home_box.add_child(card)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 4)
	card.add_child(cv)
	var ch := HBoxContainer.new()
	var c_new := UiKit.label("NEW UPDATE", 10, UiKit.C_ACCENT, true)
	c_new.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ch.add_child(c_new)
	ch.add_child(UiKit.label("20 DEC", 10, UiKit.C_DIM, true))
	cv.add_child(ch)
	cv.add_child(UiKit.label("v0.6.0", 20, UiKit.C_TEXT, false))
	cv.add_child(UiKit.label("Command Post Menu, TRELLIS 2 & Eastern Sector", 11, UiKit.C_DIM, false))
	var pbtn := UiKit.ghost_button("PATCH NOTES ›", 11, true)
	pbtn.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pbtn.add_theme_color_override("font_color", UiKit.C_TEXT)
	pbtn.pressed.connect(func(): _open_page("patch_notes"))
	cv.add_child(pbtn)


func _build_choose_map_layout() -> void:
	_choose_box = Control.new()
	_choose_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_choose_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_choose_box.visible = false
	_root.add_child(_choose_box)

	# Top-left stenciled title + "CHOOSE A MAP" header
	var top := VBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_LEFT)
	top.offset_left = 54
	top.offset_top = 48
	top.offset_right = 880
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 4)
	_choose_box.add_child(top)
	top.add_child(UiKit.title("FRENTE LESTE", 36))
	var sub_row := HBoxContainer.new()
	sub_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_row.add_theme_constant_override("separation", 12)
	sub_row.add_child(UiKit.label("1 9 4 1", 12, UiKit.C_ACCENT, true))
	sub_row.add_child(UiKit.label("·  CHOOSE A MAP", 14, UiKit.C_TEXT, true))
	top.add_child(sub_row)

	# Responsive 2-column area anchored between header and footer (safe at 1280x720, 1600x900, 1920x1080)
	var cols := HBoxContainer.new()
	cols.set_anchors_preset(Control.PRESET_FULL_RECT)
	cols.offset_left = 54
	cols.offset_top = 132
	cols.offset_right = -54
	cols.offset_bottom = -64
	cols.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cols.add_theme_constant_override("separation", 44)
	_choose_box.add_child(cols)

	var col1 := VBoxContainer.new()
	col1.custom_minimum_size = Vector2(380, 0)
	col1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col1.add_theme_constant_override("separation", 10)
	var col2 := VBoxContainer.new()
	col2.custom_minimum_size = Vector2(380, 0)
	col2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col2.add_theme_constant_override("separation", 10)
	cols.add_child(col1)
	cols.add_child(col2)

	_choose_entries.clear()
	var col1_data := MapCatalog.get_choose_map_entries(0)
	var col2_data := MapCatalog.get_choose_map_entries(1)
	_choose_col1_count = col1_data.size()

	for e in col1_data:
		var idx := _choose_entries.size()
		var rec := _make_map_entry(e, idx)
		_choose_entries.append(rec)
		col1.add_child(rec["btn"])

	for e in col2_data:
		var idx := _choose_entries.size()
		var rec := _make_map_entry(e, idx)
		_choose_entries.append(rec)
		col2.add_child(rec["btn"])

	# Separated BACK button below Column 1 with crisp hover & keyboard support
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 8)
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col1.add_child(sp)
	_choose_back_btn = UiKit.ghost_button("←  BACK", 14, true)
	_choose_back_btn.custom_minimum_size = Vector2(140, 32)
	_choose_back_btn.add_theme_color_override("font_color", UiKit.C_DIM)
	_choose_back_btn.pressed.connect(func(): _open_page("home"))
	col1.add_child(_choose_back_btn)

	# Bottom-left responsive 2-line footer (never clips on 720p / 900p / 1080p)
	var foot := VBoxContainer.new()
	foot.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	foot.offset_left = 54
	foot.offset_top = -50
	foot.offset_right = 760
	foot.offset_bottom = -14
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_theme_constant_override("separation", 2)
	_choose_box.add_child(foot)
	foot.add_child(UiKit.label("↑↓←→ / MOUSE choose   ·   ENTER / CLICK select   ·   ESC back   ·   F11 fullscreen", 11, UiKit.C_DIM, true))
	foot.add_child(UiKit.label("EARLY ACCESS · v0.6.0 · FRENTE LESTE 1941", 10, Color(0.42, 0.44, 0.47), true))


func _make_map_entry(entry: Dictionary, idx: int) -> Dictionary:
	var enabled: bool = str(entry.get("status", MapCatalog.STATUS_AVAILABLE)) == MapCatalog.STATUS_AVAILABLE
	var b := Button.new()
	b.flat = false
	b.disabled = not enabled
	b.focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_STOP if enabled else Control.MOUSE_FILTER_PASS
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_ARROW
	b.custom_minimum_size = Vector2(376, 62)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT

	var normal_st := StyleBoxFlat.new()
	normal_st.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	normal_st.border_width_left = 2
	normal_st.border_color = Color(1.0, 1.0, 1.0, 0.0)

	var active_st := StyleBoxFlat.new()
	active_st.bg_color = Color(1.0, 1.0, 1.0, 0.045)
	active_st.border_width_left = 2
	active_st.border_color = UiKit.C_ACCENT

	b.add_theme_stylebox_override("normal", normal_st)
	b.add_theme_stylebox_override("hover", active_st if enabled else normal_st)
	b.add_theme_stylebox_override("focus", active_st if enabled else normal_st)
	b.add_theme_stylebox_override("pressed", active_st if enabled else normal_st)
	b.add_theme_stylebox_override("disabled", normal_st)

	# Dedicated MarginContainer with 14px left padding so the 2px accent bar NEVER touches text!
	var mc := MarginContainer.new()
	mc.set_anchors_preset(Control.PRESET_FULL_RECT)
	mc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mc.add_theme_constant_override("margin_left", 14)
	mc.add_theme_constant_override("margin_right", 8)
	mc.add_theme_constant_override("margin_top", 5)
	mc.add_theme_constant_override("margin_bottom", 5)
	b.add_child(mc)

	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 2)
	mc.add_child(vb)

	var hrow := HBoxContainer.new()
	hrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hrow.add_theme_constant_override("separation", 10)
	var t_lbl := UiKit.label(str(entry.get("display_name", "")), 15, UiKit.C_TEXT if enabled else Color(0.66, 0.68, 0.72), false)
	t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hrow.add_child(t_lbl)
	if not enabled:
		var pl := UiKit.pill(StringsEN.BADGE_COMING_SOON, Color(0.68, 0.70, 0.74))
		pl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for c in pl.get_children():
			if c is Control:
				(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		hrow.add_child(pl)
	elif int(entry.get("size_m", 0)) > 0:
		var sz_lbl := UiKit.label("%dM" % int(entry.get("size_m", 0)), 10, Color(0.58, 0.60, 0.64), true)
		sz_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sz_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hrow.add_child(sz_lbl)
	vb.add_child(hrow)

	var d_lbl := UiKit.label(str(entry.get("subtitle", "")), 11, UiKit.C_DIM if enabled else Color(0.54, 0.56, 0.60), false)
	d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(d_lbl)

	if enabled:
		var cap_idx := idx
		b.mouse_entered.connect(func(): set_selected_index(cap_idx))
		b.focus_entered.connect(func(): set_selected_index(cap_idx, false))
		b.pressed.connect(func(): _activate_choose_index(cap_idx))

	return {
		"btn": b,
		"entry": entry,
		"title_lbl": t_lbl,
		"desc_lbl": d_lbl,
		"normal_st": normal_st,
		"active_st": active_st,
		"enabled": enabled,
	}


## Single unified selection handler for Mouse Hover + Keyboard Navigation on CHOOSE A MAP.
func set_selected_index(idx: int, grab_btn_focus := true) -> void:
	if idx < 0 or idx >= _choose_entries.size():
		return
	if not bool(_choose_entries[idx]["enabled"]):
		return
	_choose_idx = idx
	for i in range(_choose_entries.size()):
		var rec: Dictionary = _choose_entries[i]
		var is_sel := (i == _choose_idx)
		var b: Button = rec["btn"]
		var en: bool = bool(rec["enabled"])
		var tl: Label = rec["title_lbl"]
		var dl: Label = rec["desc_lbl"]
		if en:
			b.add_theme_stylebox_override("normal", rec["active_st"] if is_sel else rec["normal_st"])
			tl.add_theme_color_override("font_color", Color(1.0, 0.98, 0.93) if is_sel else UiKit.C_TEXT)
			dl.add_theme_color_override("font_color", Color(0.76, 0.77, 0.80) if is_sel else UiKit.C_DIM)
	if grab_btn_focus:
		var target_btn: Button = _choose_entries[_choose_idx]["btn"]
		if not target_btn.has_focus():
			target_btn.grab_focus()


func _activate_choose_index(idx: int) -> void:
	if idx < 0 or idx >= _choose_entries.size():
		return
	var rec: Dictionary = _choose_entries[idx]
	if not bool(rec["enabled"]):
		return
	var entry: Dictionary = rec["entry"]
	if bool(entry.get("is_generator", false)):
		_open_page("map_gen")
	else:
		_pick_preset_map(str(entry.get("id", "ukr_village")))


func _move_choose_selection(step: int) -> void:
	if _choose_entries.is_empty():
		return
	var n := _choose_entries.size()
	var cur := _choose_idx
	for _k in range(n):
		cur = (cur + step + n) % n
		if bool(_choose_entries[cur]["enabled"]):
			set_selected_index(cur)
			return


func _pick_preset_map(map_id: String) -> void:
	MapBlueprint.active_blueprint = null
	var entry := MapCatalog.get_by_id(map_id)
	_form["map"] = map_id
	_form["blueprint_code"] = ""
	if entry.has("default_weather"):
		_form["weather"] = int(entry["default_weather"])
	var pcfg: Dictionary = entry.get("preset_config", {})
	if pcfg.has("mode"):
		_form["mode"] = str(pcfg["mode"])
	_open_page("new")


func _build_modal_container() -> void:
	_modal_wrap = CenterContainer.new()
	_modal_wrap.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_wrap.visible = false
	_root.add_child(_modal_wrap)

	var panel := UiKit.panel(0.88)
	panel.custom_minimum_size = Vector2(660, 0)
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
	if _sandbox_page != null:
		_sandbox_page.visible = false
	_home_box.visible = false
	_choose_box.visible = false
	_modal_wrap.visible = false

	# Throttle background diorama slightly when heavy modals are open (keeps live look, saves GPU/CPU)
	var modal_open := (name != "home" and name != "choose_map")
	if _diorama != null and _diorama.has_method("set_modal_throttled"):
		_diorama.set_modal_throttled(modal_open)
	if _diorama != null and _diorama.has_method("set_submenu_focus"):
		_diorama.set_submenu_focus(name != "home")

	if name == "home":
		_home_box.visible = true
		return
	if name == "choose_map":
		_mapgen_return_page = "choose_map"
		_choose_box.visible = true
		set_selected_index(clampi(_choose_idx, 0, maxi(0, _choose_entries.size() - 1)))
		return
	if name == "sandbox":
		if _sandbox_page == null:
			_sandbox_page = SandboxSetupPage.new()
			_sandbox_page.back_pressed.connect(func(): _open_page("home"))
			_sandbox_page.open_map_generator.connect(func():
				_mapgen_return_page = "sandbox"
				_open_page("map_gen"))
			_sandbox_page.launch_sandbox.connect(func(cfg: Dictionary):
				Settings.battle = cfg.duplicate(true)
				Settings.background = false
				Settings.save()
				get_tree().change_scene_to_file(BATTLE_SCENE))
			_root.add_child(_sandbox_page)
		_sandbox_page.visible = true
		return
	if name == "map_gen":
		_mapgen_modal = MapGeneratorModal.new()
		_mapgen_modal.confirmed.connect(func(bp: MapBlueprint):
			MapBlueprint.active_blueprint = bp
			_form["map"] = "blueprint"
			_form["blueprint_code"] = str(bp.code)
			_form["seed"] = MapCode.hash_string(bp.code) & 0x7FFFFFFF
			var pal: Dictionary = MapGenConfig.BIOME_PALETTE.get(str(bp.params.get("biome", "AUTUMN")), {})
			if pal.has("weather_id"):
				_form["weather"] = int(pal["weather_id"]) + 1
			if _mapgen_return_page == "sandbox" and _sandbox_page != null:
				_sandbox_page.set_blueprint_map(str(bp.code))
				_open_page("sandbox")
			else:
				_open_page("new"))
		_mapgen_modal.cancelled.connect(func(): _open_page(_mapgen_return_page))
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
		"dev":
			_page_dev()
		"patch_notes":
			_page_patch_notes()


func _page_battle(watch: bool) -> void:
	var map_id := str(_form.get("map", "ukr_village"))
	var summary := MapCatalog.get_summary(map_id, _form)
	var is_gen := bool(summary.get("is_generated", false))

	var title_s := "REPLAYS / AI VS AI" if watch else "MATCH RULES & DEPLOYMENT"
	_modal_body.add_child(UiKit.label(title_s, 18, UiKit.C_TEXT, false))

	# Compact Selected Map Summary Card (REPLACES duplicated Map selection grid!)
	var map_card := PanelContainer.new()
	var mc_st := UiKit.glass_style(0.62, 12, 1)
	mc_st.border_color = Color(UiKit.C_ACCENT.r, UiKit.C_ACCENT.g, UiKit.C_ACCENT.b, 0.55)
	mc_st.border_width_left = 2
	map_card.add_theme_stylebox_override("panel", mc_st)

	var mc_row := HBoxContainer.new()
	mc_row.add_theme_constant_override("separation", 12)
	map_card.add_child(mc_row)

	var mc_info := VBoxContainer.new()
	mc_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mc_info.add_theme_constant_override("separation", 3)
	mc_info.add_child(UiKit.label("SELECTED BATTLEFIELD", 10, UiKit.C_ACCENT, true))
	mc_info.add_child(UiKit.label(str(summary["display_name"]), 16, UiKit.C_TEXT, false))
	var meta_txt := "%s  ·  %s" % [str(summary["size_label"]), str(summary["biome"])]
	if is_gen and str(summary["code"]) != "":
		meta_txt += "  ·  CODE: %s" % str(summary["code"])
	mc_info.add_child(UiKit.label(meta_txt, 11, UiKit.C_DIM, true))
	mc_row.add_child(mc_info)

	var chg_btn := UiKit.button("CHANGE MAP", 12, 128.0)
	chg_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	chg_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chg_btn.pressed.connect(func(): _open_page("choose_map"))
	mc_row.add_child(chg_btn)
	_modal_body.add_child(map_card)

	var mode_i := 1 if str(_form.get("mode", "platoon")) == "capture" else 0
	var modes := UiKit.choice_row(["Platoon vs Platoon", "Capture Points"], mode_i, func(i):
		_form["mode"] = ["platoon", "capture"][i])
	_modal_body.add_child(UiKit.field("Mode", modes))

	if is_gen and str(summary["code"]) != "":
		var code_row := HBoxContainer.new()
		code_row.add_theme_constant_override("separation", 8)
		var code_in := LineEdit.new()
		code_in.text = str(summary["code"])
		code_in.editable = false
		code_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		code_in.custom_minimum_size = Vector2(220, 32)
		var copy_b := UiKit.button("COPY", 12, 74.0)
		copy_b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		copy_b.pressed.connect(func():
			DisplayServer.clipboard_set(str(summary["code"]))
			copy_b.text = "COPIED")
		code_row.add_child(code_in)
		code_row.add_child(copy_b)
		_modal_body.add_child(UiKit.field("Map Code", code_row))
	else:
		var seed_row := HBoxContainer.new()
		seed_row.add_theme_constant_override("separation", 8)
		var seed_in := LineEdit.new()
		seed_in.placeholder_text = "Random (or type e.g. 1941)"
		seed_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		seed_in.custom_minimum_size = Vector2(220, 32)
		var cur_seed := int(_form.get("seed", -1))
		seed_in.text = str(cur_seed) if cur_seed >= 0 else ""
		seed_in.text_changed.connect(func(txt: String):
			var clean := txt.strip_edges()
			_form["seed"] = int(clean) if clean.is_valid_int() else -1)
		var roll_b := UiKit.button("ROLL", 12, 74.0)
		roll_b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		roll_b.pressed.connect(func():
			var ns := randi() % 90000 + 1000
			_form["seed"] = ns
			seed_in.text = str(ns))
		seed_row.add_child(seed_in)
		seed_row.add_child(roll_b)
		_modal_body.add_child(UiKit.field("Map Seed", seed_row))

	if not watch:
		_modal_body.add_child(UiKit.field("Side", UiKit.choice_row(["Wehrmacht", "Red Army"], int(_form.get("side", 0)),
			func(i): _form["side"] = i, 140.0)))
		_modal_body.add_child(UiKit.field("Difficulty", UiKit.choice_row(["Easy", "Normal", "Hard"], int(_form.get("difficulty", 1)),
			func(i): _form["difficulty"] = i, 96.0)))
	_modal_body.add_child(UiKit.field("Weather", UiKit.choice_row(["Random", "Golden Hour", "Misty", "Rain"], int(_form.get("weather", 1)),
		func(i): _form["weather"] = i)))
	# Uniform equal-width buttons for SQUADS (1, 2, 3)
	_modal_body.add_child(UiKit.field("Squads", UiKit.choice_row(["1", "2", "3"], clampi(int(_form.get("squads", 3)) - 1, 0, 2),
		func(i): _form["squads"] = i + 1, 96.0)))
	_modal_body.add_child(UiKit.field("Tanks", UiKit.choice_row(["Yes", "No"], 0 if bool(_form.get("tanks", true)) else 1,
		func(i): _form["tanks"] = i == 0, 96.0)))

	var sp_act := Control.new()
	sp_act.custom_minimum_size = Vector2(0, 6)
	_modal_body.add_child(sp_act)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var start := UiKit.accent_button("WATCH BATTLE" if watch else "DEPLOY", 16, 220.0)
	start.custom_minimum_size = Vector2(220, 40)
	start.pressed.connect(func():
		_form["spectator"] = watch
		Settings.battle = _form.duplicate(true)
		Settings.background = false
		Settings.save()
		get_tree().change_scene_to_file(BATTLE_SCENE))
	var back := UiKit.button("BACK", 14, 120.0)
	back.alignment = HORIZONTAL_ALIGNMENT_CENTER
	back.custom_minimum_size = Vector2(120, 40)
	back.pressed.connect(func(): _open_page("home" if watch else "choose_map"))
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
	var txt := "LMB: Select / Box-Select   |   RMB: Move to Cover / Hold RMB: Radial Orders\nWASD / Edge Pan: Move Camera   |   Q/E: Rotate   |   Wheel: Zoom\nSPACE: Tactical Pause (orders work paused)\nCtrl+1..9: Control Groups   |   T: Direct Control (Tank)   |   F: Follow Soldier\nF3: Performance Monitor   |   F11: Fullscreen"
	var l := UiKit.label(txt, 13, UiKit.C_DIM, true)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_modal_body.add_child(l)
	var back := UiKit.button("BACK", 14, 120.0)
	back.alignment = HORIZONTAL_ALIGNMENT_CENTER
	back.pressed.connect(func(): _open_page("home"))
	_modal_body.add_child(back)


func _page_credits() -> void:
	_modal_body.add_child(UiKit.label("CREDITS", 20, UiKit.C_TEXT))
	_modal_body.add_child(UiKit.label("FRENTE LESTE 1941 — Eastern Front Tactical RTS\nEngine: Godot 4.3 · 3D AI Soldiers & Props · Poly Haven CC0 Flora", 13, UiKit.C_DIM, true))
	var back := UiKit.button("BACK", 14, 120.0)
	back.alignment = HORIZONTAL_ALIGNMENT_CENTER
	back.pressed.connect(func(): _open_page("home"))
	_modal_body.add_child(back)


func _page_dev() -> void:
	_modal_body.add_child(UiKit.label("DEV MODE", 20, UiKit.C_ACCENT))
	_modal_body.add_child(UiKit.label("Where new systems are tried out before they reach the battle.", 13, UiKit.C_DIM, true))
	for it in [
		["COVER & AI LAB", "Build a scene with props and squads, press PLAY, RESET and try again. Cover X-ray, what each soldier is thinking, graded scenarios, slow motion, free camera", _launch_lab],
		["ANIMATION STUDIO", "Every captured clip on a real soldier, frame by frame, next to what the game does today",
			func(): get_tree().change_scene_to_file(STUDIO_SCENE)],
	]:
		var b := UiKit.accent_button(it[0], 15, 240.0)
		b.pressed.connect(it[2])
		_modal_body.add_child(b)
		var l := UiKit.label(it[1], 12, UiKit.C_TEXT, true)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_modal_body.add_child(l)
		if it[2] == _launch_lab:
			_modal_body.add_child(UiKit.choice_row(DEV_MAPS.map(func(m): return m[0]), _dev_map, func(i): _dev_map = i, 130.0))
	var back := UiKit.button("BACK", 14, 120.0)
	back.alignment = HORIZONTAL_ALIGNMENT_CENTER
	back.pressed.connect(func(): _open_page("home"))
	_modal_body.add_child(back)


const DEV_MAPS := [["OPEN FIELD", "sandbox_flat"], ["VILLAGE", "village300"]]
var _dev_map := 0


func _launch_lab() -> void:
	Settings.battle = {"sandbox": true, "dev": true, "spectator": false, "side": 0, "map": DEV_MAPS[_dev_map][1],
		"weather": 1, "mode": "sandbox", "tanks": true, "squads": 1}
	Settings.background = false
	get_tree().change_scene_to_file(BATTLE_SCENE)


func _page_patch_notes() -> void:
	_modal_body.add_child(UiKit.label("PATCH NOTES — v0.6.0 (20 DEC)", 20, UiKit.C_ACCENT))
	var notes := "- Overhauled Main Menu Command Post diorama: burlap sandbags, duckboards, map table, glowing radio & tripod MG\n- Real tactical soldier poses (zero floating rifles), dynamic faction switching & live atmosphere (dust motes, smoke, artillery flashes)\n- Smooth mouse parallax + submenu camera framing & refined minimalist tactical HUD\n- 5 new 3D TRELLIS 2 rural Eastern Front buildings + unified Eastern Sector 1941 showcase map\n- Organic riverbanks, continuous agricultural parcels & Poly Haven CC0 PBR textures"
	var l := UiKit.label(notes, 13, UiKit.C_TEXT, true)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_modal_body.add_child(l)
	var back := UiKit.button("BACK", 14, 120.0)
	back.alignment = HORIZONTAL_ALIGNMENT_CENTER
	back.pressed.connect(func(): _open_page("home"))
	_modal_body.add_child(back)


func _process(_delta: float) -> void:
	if _shot_dir != "":
		_shot_frames += 1
		if _shot_frames == 12:
			DirAccess.make_dir_recursive_absolute(_shot_dir)
			get_viewport().get_texture().get_image().save_png("%s/menu_%s.png" % [_shot_dir, _page])
			get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if _page == "choose_map":
			if event.keycode == KEY_DOWN:
				_move_choose_selection(1)
				get_viewport().set_input_as_handled()
				return
			elif event.keycode == KEY_UP:
				_move_choose_selection(-1)
				get_viewport().set_input_as_handled()
				return
			elif event.keycode == KEY_RIGHT:
				if _choose_idx < _choose_col1_count:
					var target := mini(_choose_col1_count + _choose_idx, _choose_entries.size() - 1)
					while target < _choose_entries.size() and not bool(_choose_entries[target]["enabled"]):
						target += 1
					if target < _choose_entries.size():
						set_selected_index(target)
				get_viewport().set_input_as_handled()
				return
			elif event.keycode == KEY_LEFT:
				if _choose_idx >= _choose_col1_count:
					var target := clampi(_choose_idx - _choose_col1_count, 0, _choose_col1_count - 1)
					set_selected_index(target)
				get_viewport().set_input_as_handled()
				return
			elif event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
				_activate_choose_index(_choose_idx)
				get_viewport().set_input_as_handled()
				return
		if event.keycode == KEY_ESCAPE and _page != "home":
			if _page == "map_gen" or _page == "new":
				_open_page("choose_map")
			else:
				_open_page("home")
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F11:
			var m := DisplayServer.window_get_mode()
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if m == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)
