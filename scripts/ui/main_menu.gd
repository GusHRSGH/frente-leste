extends Node
## Main menu. It opens high over a living command post (MenuDiorama); any key brings the camera down
## to the map table, where the papers are the menu (MenuTable). The pages (map, rules, sandbox,
## options...) are sheets of paper held up in front of the table.

const BATTLE_SCENE := "res://scenes/main.tscn"
const STUDIO_SCENE := "res://scenes/anim_studio.tscn"
const VERSION := "v0.9.0"
const PALE := Color(0.93, 0.90, 0.82)  # writing on the picture itself, not on paper
const PALE_DIM := Color(0.76, 0.73, 0.66)
const AMBER := Color(0.90, 0.60, 0.26)

const VIGNETTE_SHADER := """
shader_type canvas_item;
uniform float wide = 1.0;  // 1 beside the road, 0 at the table
uniform float page = 0.0;  // 1 behind an open sheet
void fragment() {
	vec2 d = (UV - vec2(0.5, 0.5)) * vec2(1.1, 1.25);
	float rad = smoothstep(0.42, 1.0, length(d)) * 0.62;
	float left = smoothstep(0.46, 0.0, UV.x) * 0.50 * wide;
	float right = smoothstep(0.25, 0.75, UV.x) * 0.42 * page;
	float a = max(max(rad, left), right);
	COLOR = vec4(0.030, 0.027, 0.022, a);
}
"""

static var _been_here := false  # back from a battle: straight to the table

var _diorama: MenuDiorama
var _ui: CanvasLayer
var _root: Control
var _veil: ShaderMaterial
var _home_box: Control
var _title_box: Control
var _hint: Label
var _sound: MenuSound
var _touch: MenuTouch
var _curtain: ColorRect
var _leaving := false
var _choose_box: Control
var _sandbox_page: SandboxSetupPage
var _mapgen_return_page := "choose_map"
var _setup_page := "new"  # whose map is being chosen: "new" or "skirmish"
var _mapgen_modal: MapGeneratorModal
var _modal_wrap: Control  # the sheet of the open page; the one before it leaves while the new one comes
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
	UiKit.set_paper(true)
	tree_exiting.connect(func(): UiKit.set_paper(false))
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--lang="):
			Settings.game["language"] = a.get_slice("=", 1)
		elif a.begins_with("--menu-shot="):
			_shot_dir = a.get_slice("=", 1)
		elif a.begins_with("--menu-page="):
			_page = a.get_slice("=", 1)
		elif a == "--qa-smoke" and get_tree().current_scene == self:  # not when the test itself opens the menu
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
	_form = _playable(Settings.battle)

	_diorama = MenuDiorama.new()
	add_child(_diorama)

	_ui = CanvasLayer.new()
	_ui.layer = 10
	add_child(_ui)

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_root)

	_touch = MenuTouch.new()  # before the buttons: it takes each one as it is added
	add_child(_touch)
	_root.theme = UiKit.paper_theme()
	var vig := ColorRect.new()
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = VIGNETTE_SHADER
	var sm := ShaderMaterial.new()
	sm.shader = sh
	vig.material = sm
	_veil = sm
	_root.add_child(vig)

	_build_home_layout()
	_build_choose_map_layout()
	_build_modal_container()

	_perf_overlay = PerfOverlay.new()
	add_child(_perf_overlay)

	_sound = MenuSound.new()
	_sound.weather = {MenuDiorama.RAIN: "bed_rain_01", MenuDiorama.FIRES: "bed_fire_01"}.get(_diorama.hour, "")
	add_child(_sound)
	_sound.gun.connect(_diorama.flash)
	_diorama.table.hovered.connect(_say)
	_diorama.table.chosen.connect(_on_paper)
	_diorama.arrived.connect(func(): _diorama.table.active = _page == "home")
	_lay_papers()

	_curtain = ColorRect.new()
	_curtain.color = Color(0.027, 0.027, 0.024)
	_curtain.set_anchors_preset(Control.PRESET_FULL_RECT)
	_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_curtain)
	var lift := create_tween()
	if Loading.active:  # back from a battle: its cover opens by itself
		_curtain.modulate.a = 0.0
		Loading.done()
	elif not _been_here:
		# The program's first picture stays a moment and melts into the road.
		var first := TextureRect.new()
		first.texture = load("res://assets/branding/boot_splash.png")
		first.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		first.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		first.set_anchors_preset(Control.PRESET_FULL_RECT)
		first.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_curtain.add_child(first)
		lift.tween_property(first, "modulate:a", 0.0, 0.7).set_delay(0.5)  # gone before the menu's own title shows
	lift.tween_property(_curtain, "modulate:a", 0.0, 1.4)
	if Array(OS.get_cmdline_user_args()).any(func(a): return a.begins_with("--menu-shot=")):
		lift.kill()  # the picture is taken after 40 frames
		_curtain.modulate.a = 0.0

	if get_tree().has_meta("front_return"):
		_page = "campaign"
	if _been_here or _page != "home" or args.has("--menu-table"):
		_diorama.descend(true, true)
		_diorama.table.active = true
	_been_here = true
	if _page != "home":
		_open_page(_page)


## The last battle set up, if it can still be fought: a map that is open, a real mode, no leftovers
## of the sandbox or of Dev Mode.
func _playable(b: Dictionary) -> Dictionary:
	var f := b.duplicate(true)
	for k in ["dev", "sandbox", "blue_roster", "red_roster", "blue_faction", "red_faction"]:
		f.erase(k)
	f["spectator"] = false
	if f.get("map") == "blueprint":
		var params := MapCode.decode(str(f.get("blueprint_code", "")))
		if params.is_empty():
			f["map"] = "eastern_sector_1941"
		else:
			MapBlueprint.active_blueprint = MapBlueprintGen.generate(params)
	var e := MapCatalog.get_by_id(str(f.get("map", "")))
	if e.is_empty() or str(e.get("status", "")) != MapCatalog.STATUS_AVAILABLE or bool(e.get("is_generator", false)):
		f["map"] = "eastern_sector_1941"
		f["mode"] = "capture"
		f["weather"] = 1
	if BattleModes.get_mode(str(f.get("mode", ""))).is_empty():
		f["mode"] = "capture"
		f["squads"] = 3
	return f


func _wordmark(width: float) -> VBoxContainer:
	var series := VBoxContainer.new()
	series.mouse_filter = Control.MOUSE_FILTER_IGNORE
	series.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	series.add_theme_constant_override("separation", roundi(width * 0.024))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", roundi(width * 0.04))
	series.add_child(row)
	for side in 2:
		var bar := ColorRect.new()
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.color = Color("ce5538")
		bar.custom_minimum_size.y = maxf(2.0, width * 0.008)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(bar)
		if side == 0:
			row.add_child(_pale("U N D E R   O R D E R S", roundi(width * 0.05)))
	var mark := TextureRect.new()
	mark.texture = preload("res://assets/branding/wordmark.png")
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mark.custom_minimum_size = Vector2(width, width * 0.16835)
	mark.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	series.add_child(mark)
	return series


func _pale(text: String, size: int, col := PALE, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font if font != null else UiKit.typed())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _build_home_layout() -> void:
	# Beside the road: the name of the game, and what to press.
	_title_box = VBoxContainer.new()
	_title_box.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_title_box.offset_left = 72
	_title_box.offset_right = 900
	_title_box.offset_bottom = -330  # in the sky, clear of the men on the road
	_title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_box.add_theme_constant_override("separation", 2)
	_root.add_child(_title_box)
	_title_box.add_child(_wordmark(510.0))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 46)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_box.add_child(gap)
	var press := _pale("PRESS ANY KEY", 20)
	_title_box.add_child(press)
	var tw := press.create_tween().set_loops()
	tw.tween_property(press, "modulate:a", 0.76, 1.1).set_trans(Tween.TRANS_SINE)
	tw.tween_property(press, "modulate:a", 1.0, 1.1).set_trans(Tween.TRANS_SINE)

	# At the table: a small heading and one line on the paper under the hand.
	_home_box = Control.new()
	_home_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_home_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_home_box.modulate.a = 0.0
	_root.add_child(_home_box)
	var head := HBoxContainer.new()
	head.position = Vector2(36, 24)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", 12)
	head.add_child(_wordmark(216.0))
	_home_box.add_child(head)
	_hint = _pale("", 16)
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -40
	_hint.offset_bottom = -14
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_home_box.add_child(_hint)
	var ver := _pale("%s  EARLY ACCESS" % VERSION, 12, PALE_DIM)
	ver.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	ver.offset_left = -330
	ver.offset_right = -36
	ver.offset_top = 32
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_home_box.add_child(ver)
	_say("")


const SAYS := {
	"": "Click a paper, or arrow keys and ENTER.  ESC steps back from the table.",
	"play": "Grand campaign, custom battle or quick battle.",
	"custom": "Pick the map, side, weather, difficulty and forces.",
	"sandbox": "Build two armies by hand and let them meet.",
	"watch": "The computer plays both sides. You only look on.",
	"options": "Picture, sound, music, keys.",
	"quit": "Leave the front.",
	"news": "What is new in this version.",
	"wiki": "Controls and orders.",
	"credits": "Who and what made this.",
	"dev": "The workshop: cover lab and animation studio.",
}


func _say(id: String) -> void:
	_hint.text = SAYS[id]


# ---------------------------------------------------------------- the papers

## A paper's text: [text, size, colour or null, stencil?] lines from the top, sizes in 1/1000 m.
func _written(lines: Array, margin := 26, centred := false) -> Control:
	var m := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.alignment = BoxContainer.ALIGNMENT_CENTER if centred else BoxContainer.ALIGNMENT_BEGIN
	m.add_child(v)
	for l in lines:
		if l[0] == "-":
			var hr := ColorRect.new()
			hr.color = Color(UiKit.C_TEXT, 0.6)
			hr.custom_minimum_size = Vector2(0, 3)
			v.add_child(hr)
			continue
		var lb := UiKit.label(l[0], int(float(l[1]) * MenuTable.PX / 1000.0), l[2] if l.size() > 2 and l[2] != null else UiKit.C_TEXT)
		if l.size() > 3 and l[3]:
			lb.add_theme_font_override("font", UiKit.stencil())
		lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if centred:
			lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(lb)
	return m


## A photograph with its caption on the white border.
func _photographed(file: String, caption: String) -> Control:
	var c := Control.new()
	var t := TextureRect.new()
	t.texture = load("res://assets/ui/menu/%s.jpg" % file)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.set_anchors_preset(Control.PRESET_FULL_RECT)
	t.offset_bottom = -0.058 * MenuTable.PX
	c.add_child(t)
	var l := UiKit.label(caption, int(0.041 * MenuTable.PX))
	l.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	l.offset_top = -0.066 * MenuTable.PX
	l.offset_bottom = -0.012 * MenuTable.PX
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c.add_child(l)
	return c


func _lay_papers() -> void:
	var red := UiKit.C_ACCENT
	var dim := UiKit.C_DIM
	_diorama.table.lay({
		"play": _written([["ORDER OF THE DAY", 21, dim], ["-"], ["PLAY", 92, red, true], ["Grand Campaign", 28], ["Custom battle", 25], ["Quick battle", 25]], 40),
		"custom": _written([["FORM 12", 17, dim], ["-"], ["CUSTOMIZE", 43, null, true], ["map  [x]", 25], ["side  [x]", 25], ["weather  [x]", 25], ["forces  [x]", 25]], 30),
		"sandbox": _photographed("photo_kneel", "SANDBOX"),
		"watch": _photographed("photo_run", "WATCH BATTLE"),
		"options": _written([["OPTIONS", 45, null, true], ["picture, sound, keys", 18, dim]], 14, true),
		"quit": _written([["QUIT", 47, null, true]], 10, true),
		"wiki": _written([["FIELD MANUAL", 35]], 8, true),
		"credits": _written([["CREDITS", 35]], 8, true),
		"dev": _written([["DEV MODE", 35]], 8, true),
		"news": _written([["TELEGRAM    31 DEC", 19, dim], ["-"], ["NEWS " + VERSION, 42, red, true], ["REAL ARMOUR STOP AIRCRAFT FALL STOP NIGHT FIRES CAST SHADOWS STOP", 29]], 26),
	})


func _on_paper(id: String) -> void:
	if _leaving:
		return
	_touch.take()
	match id:
		"play":
			_sound.paper()
			_open_page("play")
		"quit":
			_leaving = true
			_sound.fade_out(0.5)
			_curtain_then(0.5, func(): get_tree().quit())
		_:
			_sound.paper()
			_open_page({"custom": "new", "news": "patch_notes"}.get(id, id))


## The curtain falls, then the battle.
func _go(battle: Dictionary) -> void:
	if _leaving:
		return
	_leaving = true
	_diorama.table.active = false
	Settings.battle = battle.duplicate(true)
	Settings.background = false
	if not battle.has("sandbox"):  # what PLAY repeats next time
		Settings.save()
	_sound.fade_out(0.9)
	Loading.travel(BATTLE_SCENE, Loading.battle_info(Settings.battle))


func _curtain_then(secs: float, what: Callable) -> void:
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	var tw := create_tween()
	tw.tween_property(_curtain, "modulate:a", 1.0, secs)
	tw.tween_callback(what)


func _build_choose_map_layout() -> void:
	_choose_box = Control.new()
	_choose_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_choose_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_choose_box.visible = false
	_root.add_child(_choose_box)

	var sheet := Panel.new()
	sheet.add_theme_stylebox_override("panel", UiKit.sheet_style())
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet.offset_left = 24
	sheet.offset_top = 20
	sheet.offset_right = -24
	sheet.offset_bottom = -8
	sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	_choose_box.add_child(sheet)

	# Top-left stenciled title + "CHOOSE A MAP" header
	var top := VBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_LEFT)
	top.offset_left = 54
	top.offset_top = 48
	top.offset_right = 880
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 4)
	_choose_box.add_child(top)
	top.add_child(UiKit.title("UNDER ORDERS   /   OSTFRONT", 32))
	var sub_row := HBoxContainer.new()
	sub_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_row.add_theme_constant_override("separation", 12)
	sub_row.add_child(UiKit.label("CHOOSE A BATTLEFIELD", 14, UiKit.C_TEXT, true))
	top.add_child(sub_row)

	# Responsive 2-column area anchored between header and footer (safe at 1280x720, 1600x900, 1920x1080)
	var cols := HBoxContainer.new()
	cols.set_anchors_preset(Control.PRESET_FULL_RECT)
	cols.offset_left = 54
	cols.offset_top = 132
	cols.offset_right = -54
	cols.offset_bottom = -64
	cols.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cols.add_theme_constant_override("separation", 32)
	_choose_box.add_child(cols)

	var col1 := VBoxContainer.new()
	col1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col1.add_theme_constant_override("separation", 8)
	var col2 := VBoxContainer.new()
	col2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col2.add_theme_constant_override("separation", 8)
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
	_choose_back_btn.pressed.connect(func(): _open_page(_setup_page))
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
	foot.add_child(UiKit.label("EARLY ACCESS · %s · UNDER ORDERS: OSTFRONT" % VERSION, 10, UiKit.C_DIM, true))


func _make_map_entry(entry: Dictionary, idx: int) -> Dictionary:
	var enabled: bool = str(entry.get("status", MapCatalog.STATUS_AVAILABLE)) == MapCatalog.STATUS_AVAILABLE
	var b := Button.new()
	b.flat = false
	b.disabled = not enabled
	b.focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_STOP if enabled else Control.MOUSE_FILTER_PASS
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_ARROW
	b.custom_minimum_size = Vector2(0, 62)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT

	var normal_st := StyleBoxFlat.new()
	normal_st.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	normal_st.border_width_left = 2
	normal_st.border_color = Color(1.0, 1.0, 1.0, 0.0)

	var active_st := StyleBoxFlat.new()
	active_st.bg_color = Color(0.2, 0.15, 0.1, 0.10)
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
	var t_lbl := UiKit.label(str(entry.get("display_name", "")), 15, UiKit.C_TEXT if enabled else UiKit.C_DISABLED, false)
	t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hrow.add_child(t_lbl)
	if not enabled:
		var pl := UiKit.pill(StringsEN.BADGE_COMING_SOON, UiKit.C_DISABLED)
		pl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for c in pl.get_children():
			if c is Control:
				(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		hrow.add_child(pl)
	elif int(entry.get("size_m", 0)) > 0:
		var sz_lbl := UiKit.label("%dM" % int(entry.get("size_m", 0)), 10, UiKit.C_DIM, true)
		sz_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sz_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hrow.add_child(sz_lbl)
	vb.add_child(hrow)

	var d_lbl := UiKit.label(str(entry.get("subtitle", "")), 11, UiKit.C_DIM if enabled else UiKit.C_DISABLED, false)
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
			tl.add_theme_color_override("font_color", UiKit.C_STRONG if is_sel else UiKit.C_TEXT)
			dl.add_theme_color_override("font_color", UiKit.C_TEXT if is_sel else UiKit.C_DIM)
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
		_pick_preset_map(str(entry.get("id", "eastern_sector_1941")))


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
	if _form.get("map") == "blueprint":
		_form["seed"] = -1
	_form["map"] = map_id
	_form["blueprint_code"] = ""
	if entry.has("default_weather"):
		_form["weather"] = int(entry["default_weather"])
	var pcfg: Dictionary = entry.get("preset_config", {})
	if pcfg.has("mode"):
		_form["mode"] = str(pcfg["mode"])
	_open_page(_setup_page)


func _build_modal_container() -> void:
	_modal_wrap = CenterContainer.new()
	_modal_wrap.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_wrap.anchor_left = 0.42
	_modal_wrap.anchor_right = 0.985
	_modal_wrap.visible = false
	_modal_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_modal_wrap)

	var panel := UiKit.panel(0.88)
	panel.custom_minimum_size = Vector2(660, 0)
	_modal_wrap.add_child(panel)

	_modal_body = VBoxContainer.new()
	_modal_body.add_theme_constant_override("separation", 12)
	panel.add_child(_modal_body)


var _operation: Control
var _shown := ""
var _veil_page := 0.0


## A clean sheet for the next page. The old one slides back and fades, unless it is the same page
## written anew.
func _turn_page(same: bool) -> void:
	var old := _modal_wrap
	var had := old.visible
	_build_modal_container()
	if same or not had:
		old.queue_free()
		return
	for c in old.find_children("*", "Control", true, false):
		(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		(c as Control).focus_mode = Control.FOCUS_NONE
	old.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := old.create_tween().set_parallel()
	tw.tween_property(old, "modulate:a", 0.0, 0.22)
	tw.tween_property(old, "position:x", old.position.x + 46.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(old.queue_free)


## A sheet comes to hand: from the right, a little turned, while the camera is still on its way.
func _come_in(what: Control, wait: float) -> void:
	what.modulate.a = 0.0
	if _shot_dir != "":
		wait = 0.0
	var tw := what.create_tween().set_parallel()
	tw.tween_property(what, "modulate:a", 1.0, 0.34).set_delay(wait)
	var at := what.position.x
	what.position.x = at + 90.0
	tw.tween_property(what, "position:x", at, 0.62).set_delay(wait).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	what.pivot_offset = get_viewport().get_visible_rect().size * 0.5
	what.rotation = 0.022
	tw.tween_property(what, "rotation", 0.0, 0.70).set_delay(wait).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _open_page(name: String) -> void:
	if is_instance_valid(_operation):
		_root.remove_child(_operation)  # at once: its dark palette must be gone before this page is written
		_operation.queue_free()
		_operation = null
	var was := _shown
	_shown = name
	_page = name
	_turn_page(name == was)
	if _mapgen_modal != null:
		_mapgen_modal.queue_free()
		_mapgen_modal = null
	if _sandbox_page != null:
		_sandbox_page.visible = false
	_choose_box.visible = false
	_modal_wrap.visible = false

	_diorama.go_to(name if name != "campaign" else "home")
	_diorama.table.taken = {"new": "custom", "skirmish": "custom", "patch_notes": "news", "choose_map": "custom", "map_gen": "custom"}.get(name, name)
	_diorama.table.active = name == "home" and _diorama.at_table()
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)

	if name == "home":
		if was == "options":  # the language may have changed
			_lay_papers()
		return
	if name == "choose_map":
		_mapgen_return_page = "choose_map"
		_choose_box.visible = true
		_come_in(_choose_box, 0.30)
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
				_go(cfg))
			_root.add_child(_sandbox_page)
		_sandbox_page.visible = true
		_come_in(_sandbox_page, 0.30)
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
				_open_page(_setup_page))
		_mapgen_modal.cancelled.connect(func(): _open_page(_mapgen_return_page))
		_root.add_child(_mapgen_modal)
		return

	if name == "campaign":
		var cover := ColorRect.new()  # the country takes a second or two to lay out
		cover.color = Color(0.012, 0.014, 0.017)
		cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var say := UiKit.title("Laying out the maps", 26)
		say.add_theme_color_override("font_color", Color(0.60, 0.58, 0.52))
		say.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		cover.add_child(say)
		_root.add_child(cover)
		await get_tree().process_frame
		await get_tree().process_frame
		if _page != "campaign":
			cover.queue_free()
			return
		cover.create_tween().tween_callback(cover.queue_free).set_delay(0.1)
		_operation = preload("res://scripts/ui/operation.gd").new()
		_operation.diorama = _diorama
		_root.add_child(_operation)
		_operation.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_operation.connect("leave", func(): _open_page("play"))
		_operation.connect("battle", func(config):
			_leaving = true
			_sound.fade_out(0.5)
			get_tree().set_meta("front_battle", config)
			Loading.travel(BATTLE_SCENE, Loading.battle_info(config)))
		return
	if name in ["new", "skirmish"]:
		_setup_page = name
	_modal_wrap.visible = true
	if name != was:
		_come_in(_modal_wrap, 0.42 if was == "home" or was == "" else 0.16)
	match name:
		"play":
			_modal_body.add_child(UiKit.title("PLAY", 30))
			for entry in [["GRAND CAMPAIGN    /    Eastern Front", "campaign"], ["SKIRMISH    /    You and the computer, up to 3 v 3", "skirmish"], ["CUSTOM BATTLE", "new"], ["QUICK BATTLE    /    Last settings", "quick"], ["BACK", "home"]]:
				var option := UiKit.button(entry[0], 17, 460)
				var target := str(entry[1])
				option.pressed.connect(func():
					if target == "quick":
						_go(_form)
					else:
						_open_page(target))
				_modal_body.add_child(option)
		"new":
			_page_battle(false)
		"skirmish":
			var page := SkirmishPage.open(_form)
			page.change_map.connect(func(): _open_page("choose_map"))
			page.back.connect(func(): _open_page("play"))
			page.start.connect(func(b):
				_sound.stamp()
				_go(b))
			_modal_body.add_child(page)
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
	var map_id := str(_form.get("map", "eastern_sector_1941"))
	var summary := MapCatalog.get_summary(map_id, _form)
	var is_gen := bool(summary.get("is_generated", false))

	var title_s := "WATCH BATTLE" if watch else "CUSTOMIZE BATTLE"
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

	if _form.get("mode") == "versus":
		_form["mode"] = "capture"
	var mode: Dictionary = BattleModes.get_mode(str(_form.get("mode", "platoon")))
	var ids: Array = BattleModes.LIST.map(func(m): return m["id"])
	var modes := UiKit.choice_row(BattleModes.LIST.map(func(m): return m["name"]), ids.find(mode["id"]), func(i):
		_form["mode"] = ids[i]
		_open_page.call_deferred("watch" if watch else "new"))  # the troops depend on the mode
	modes.custom_minimum_size.x = 520.0
	_modal_body.add_child(UiKit.field("Mode", modes))
	var brief: String = mode["brief"]
	if mode["id"] == "last_stand" and int(Settings.records["last_stand"]) > 0:
		brief += " Your record: %d." % int(Settings.records["last_stand"])
	var brief_l := UiKit.label(brief, 13, UiKit.C_DIM, true)
	brief_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_modal_body.add_child(brief_l)
	var tanks_only: bool = mode["army"] == "tanks"
	var platoon: bool = mode["army"] != "" and not watch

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
			func(i):
				_form["side"] = i
				if platoon:
					_open_page.call_deferred("new"), 140.0)))
		_modal_body.add_child(UiKit.field("Difficulty", UiKit.choice_row(["Easy", "Normal", "Hard"], int(_form.get("difficulty", 1)),
			func(i): _form["difficulty"] = i, 96.0)))
	_modal_body.add_child(UiKit.field("Weather", UiKit.choice_row(["Random", "Golden Hour", "Misty", "Rain", "Night"], int(_form.get("weather", 1)),
		func(i): _form["weather"] = i)))
	_modal_body.add_child(UiKit.field("Year", UiKit.choice_row(Era.NAMES, Era.index(float(_form.get("year", Era.YEARS[0]))),
		func(i):
			_form["year"] = Era.YEARS[i]
			if platoon:
				_open_page.call_deferred("new"))))
	if not tanks_only:
		_modal_body.add_child(UiKit.field("Tanks", UiKit.choice_row(["Yes", "No"], 0 if bool(_form.get("tanks", true)) else 1,
			func(i):
				_form["tanks"] = i == 0
				if platoon:
					_open_page.call_deferred("new"), 96.0)))
	_form["squads"] = 3
	var picker: ArmyPicker = null
	if platoon:
		var side := int(_form.get("side", 0))
		# The tank battle keeps an army of its own.
		var key := "tank_roster" if tanks_only else "roster"
		if not _form.has(key):
			_form[key] = {}
		if (_form[key] as Dictionary).get(side, {}).is_empty():
			_form[key][side] = Platoon.default_roster(side, mode["id"], float(_form.get("year", Era.YEARS[0])))
		picker = ArmyPicker.new()
		picker.tanks_only = tanks_only
		picker.date = float(_form.get("year", Era.YEARS[0]))
		picker.points = int(mode.get("points", Platoon.BUDGET))
		picker.max_tanks = int(mode.get("tanks", Capture.MAX_TANKS))
		picker.setup(side, _form[key][side], tanks_only or bool(_form.get("tanks", true)))
		_modal_body.add_child(picker)
		_modal_body.add_theme_constant_override("separation", 8)
		var file := UnitHistory.new()
		_modal_wrap.add_child(file)
		file.top_level = true
		file.position = Vector2(36, 36)
		file.show_card(side, picker.first(), true)
		picker.looked_at.connect(func(item): file.show_card(side, item))

	var sp_act := Control.new()
	sp_act.custom_minimum_size = Vector2(0, 6)
	_modal_body.add_child(sp_act)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var start := UiKit.accent_button("WATCH BATTLE" if watch else "DEPLOY", 16, 220.0)
	start.custom_minimum_size = Vector2(220, 40)
	if picker != null:
		picker.changed.connect(func(): start.disabled = not picker.ready_to_fight())
	start.pressed.connect(func():
		_form["spectator"] = watch
		_sound.stamp()
		_go(_form))
	var back := UiKit.button("BACK", 14, 120.0)
	back.alignment = HORIZONTAL_ALIGNMENT_CENTER
	back.custom_minimum_size = Vector2(120, 40)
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
	var txt := "LMB: Select / Box-Select   |   RMB: Move to Cover / Hold RMB: Radial Orders\nWASD / Edge Pan: Move Camera   |   Q/E: Rotate   |   Wheel: Zoom\nSPACE: Tactical Pause (orders work paused)   |   J: Dig In\nCtrl+1..9: Control Groups   |   T: Direct Control (Tank)   |   F: Follow Soldier\nF3: Performance Monitor   |   F11: Fullscreen"
	var l := UiKit.label(txt, 13, UiKit.C_DIM, true)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_modal_body.add_child(l)
	var back := UiKit.button("BACK", 14, 120.0)
	back.alignment = HORIZONTAL_ALIGNMENT_CENTER
	back.pressed.connect(func(): _open_page("home"))
	_modal_body.add_child(back)


func _page_credits() -> void:
	_modal_body.add_child(UiKit.label("CREDITS", 20, UiKit.C_TEXT))
	_modal_body.add_child(UiKit.label("UNDER ORDERS: OSTFRONT\nCreator and project lead: Gustavo Henrique Rodrigues Santana\nEngine: Godot 4.3\nVoices: The Shtooka Project, Jeuwre, Church of emacs, Longbow4u, qubodup,\nboomerangquest, marc3122 and Thogarma via balloonhead\nFlora: Poly Haven, CC0\nCampaign map: War Office GSGS 4464 (1944), scans IGiPZ PAN / RCIN, public domain\nForests: HILDA+, Winkler et al. 2020, doi.org/10.1594/PANGAEA.921846, CC BY 4.0, adapted\nMenu music: our own arrangements, played by VSCO 2 CE and VCSL (CC0)\nand the singers of VocalSet 1.2, Wilkins et al., CC BY 4.0, adapted\nField audio: YleArkisto, Lubini, juskiddink, nicStage and others\nVoice licenses: CC BY, CC BY-SA, CC0 and public domain. Edits and sources\nat github.com/GusHRSGH/frente-leste/blob/prototype/eastern-front/docs/FIELD_AUDIO.md", 13, UiKit.C_DIM, true))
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


const DEV_MAPS := [["OPEN FIELD", "sandbox_flat"], ["EASTERN SECTOR", "eastern_sector_1941"]]
var _dev_map := 0


func _launch_lab() -> void:
	Settings.battle = {"sandbox": true, "dev": true, "spectator": false, "side": 0, "map": DEV_MAPS[_dev_map][1],
		"weather": 1, "mode": "sandbox", "tanks": true, "squads": 1}
	Settings.background = false
	Loading.travel(BATTLE_SCENE, Loading.battle_info(Settings.battle))


func _page_patch_notes() -> void:
	_modal_body.add_child(UiKit.label("PATCH NOTES %s (31 DEC)" % VERSION, 20, UiKit.C_ACCENT))
	var notes := "\n".join([
		"- A face of its own: new icon, opening, loading screen and mouse pointer.",
		"- Light that moves: fires and flares cast shadows, the sun travels, clouds pass, lightning strikes.",
		"- Aircraft catch fire, lose a wing and fall. The Stuka dives from height with its real siren.",
		"- Tanks, guns and explosions heard from real recordings. Every tank has its own voice.",
		"- Skirmish up to three against three, with a difficulty for every commander.",
		"- A dirtier war: mud, soot and blood on the men, flooded shell holes, wrecks, the fallen, graves, abandoned carts, drizzle and ash.",
		"- Doors, tailboards and hatches open. Men jump off slow vehicles, throw themselves out of burning ones and climb back into tanks left behind.",
		"- Men on the march stop and fight whoever they meet, then carry on. Bayonets, pistols and fright at arm's length.",
		"- The enemy lies in ambush, goes round your flank, searches and falls back in good order.",
		"- Drivers hold the wheel, gunners the gun. Men walk to the door, climb in, sit down, and climb out again.",
		"- Elegy, Lacrimosa and Chorus are played by recorded instruments and singers.",
		"- The 18 light vehicles rebuilt: half-tracks, armoured cars, trucks and rocket launchers. Troops sit inside them.",
		"- 23 vehicles and six aircraft rebuilt from detailed models. Every vehicle has its own weight, shows its damage and has a job of its own.",
		"- Aircraft fly, fight, miss and get shot down. Fighters of both sides turn up by themselves.",
		"- Battles end: a broken side surrenders or runs. Artillery hits much harder.",
		"- Real recordings in place of synthesised sounds.",
		"- Contact in the first minute: armies start just beyond rifle range, and reinforcements come up the road behind your men.",
		"- Winter Steppe has fenced yards, snow fences, wrecks, ricks and rifle pits to fight from, and it sounds like winter.",
		"- 56 kinds of vehicle, field guns with real crews, men who ride on trucks and tanks, mines, demolition charges, aircraft and rockets.",
		"- The grand campaign on a real map of 1944, in real time with a pause: trains, roads and forests decide the march, and the battle is fought in country like that of the place.",
		"- The leaves open over your men, so nobody is lost under the trees.",
		"- The command post rebuilt: men who lean over the map and follow the front with a finger, a storm lantern, a field set, a camera that travels from paper to paper.",
		"- Smoke, fire, dust and blood with real volume. Tanks blow up properly: sometimes the turret flies.",
		"- Darker battlefields: heavy skies, a weak low sun, washed-out colour.",
		"- Nine new battles: Hold the Line, Last Stand, Breakthrough, Defence in Depth, The Crossing, Meeting Engagement, Encircled, Raid and Armour Clash.",
		"- Battle speed: half, normal, 2x and 4x, with the buttons at the top left or the keys - and =. It drops back to normal when the enemy shows up.",
		"- Armies bought with points and laid out by hand, houses men can fight from, a new soundscape.",
		"- Flags: pick one or two men and right-click the pole (or K). They haul it up by hand; two are faster.",
		"- Dig in: J, or DIG IN on the order wheel. The hole grows spadeful by spadeful and protects whoever is in it.",
		"- Death is all physics: men fall the way they were hit, stumble, and drop what they carry.",
		"- Captured movement everywhere: walking, stopping, turning, signals, reloading, first aid.",
		"- Hands hold every weapon where a real soldier would. Machine guns and anti-tank rifles fire only when supported.",
		"- Cover you can read: exposure, flanks, men who peek and go back down.",
		"- New main menu: a living command post, a map table, an hour of the day by chance, music and the sound of the front."])
	var l := UiKit.label(notes, 13, UiKit.C_TEXT, true)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_modal_body.add_child(l)
	var back := UiKit.button("BACK", 14, 120.0)
	back.alignment = HORIZONTAL_ALIGNMENT_CENTER
	back.pressed.connect(func(): _open_page("home"))
	_modal_body.add_child(back)


func _process(delta: float) -> void:
	var near := _diorama.at_table()
	_title_box.modulate.a = move_toward(_title_box.modulate.a, 0.0 if _diorama._down_to > 0.0 else 1.0, delta * 1.6)
	_home_box.modulate.a = move_toward(_home_box.modulate.a, 1.0 if near and _page == "home" else 0.0, delta * 2.6)
	_veil.set_shader_parameter("wide", _title_box.modulate.a)
	_veil_page = move_toward(_veil_page, 0.0 if _page in ["home", "campaign"] else 1.0, delta * 1.4)
	_veil.set_shader_parameter("page", _veil_page)
	if _shot_dir != "":
		_shot_frames += 1
		if _shot_frames == 40:
			DirAccess.make_dir_recursive_absolute(_shot_dir)
			get_viewport().get_texture().get_image().save_png("%s/menu_%s.png" % [_shot_dir, _page])
			get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if _leaving or _diorama == null:
		return
	# Beside the road any key or click goes down to the table.
	if _page == "home" and _diorama._down_to == 0.0:
		if (event is InputEventKey or event is InputEventMouseButton) and event.pressed and not event.is_echo() and not (event is InputEventKey and event.keycode == KEY_F11):
			_diorama.descend(true)
			_sound.paper()
			get_viewport().set_input_as_handled()
			return
	elif _page == "home" and not _diorama.at_table() and (event is InputEventKey or event is InputEventMouseButton) and event.pressed and not event.is_echo():
		_diorama.descend(true, true)  # in a hurry
		_diorama.arrived.emit()
		get_viewport().set_input_as_handled()
		return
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
		if event.keycode == KEY_ESCAPE and _page == "home":
			_diorama.table.active = false
			_diorama.table.point_at("")
			_diorama.descend(false)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ESCAPE:
			if _page == "campaign":
				_operation.back()
			elif _page == "map_gen":
				_open_page(_mapgen_return_page)
			elif _page == "choose_map":
				_open_page(_setup_page)
			else:
				_open_page("home")
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F11:
			var m := DisplayServer.window_get_mode()
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if m == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)
