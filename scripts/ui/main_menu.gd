extends Node
## Main menu. It opens somewhere in a living command post (MenuDiorama); any key brings the camera up
## until the whole halt is seen. What stands there is the menu: the officers, the tank, the man at the
## signpost (MenuSpots). The camera goes to what is clicked and a steel panel slides in beside it: a battle
## is set up step by step (SetupPage), the rest are single pages.

const BATTLE_SCENE := "res://scenes/main.tscn"
const STUDIO_SCENE := "res://scenes/anim_studio.tscn"
const VERSION := "v0.9.0"
const PALE := Color(0.93, 0.90, 0.82)  # writing on the picture itself
const PALE_DIM := Color(0.76, 0.73, 0.66)

const VIGNETTE_SHADER := """
shader_type canvas_item;
uniform float wide = 1.0;  // 1 at the opening, 0 after it
uniform float page = 0.0;  // 1 behind an open panel
void fragment() {
	vec2 d = (UV - vec2(0.5, 0.5)) * vec2(1.1, 1.25);
	float rad = smoothstep(0.42, 1.0, length(d)) * 0.62;
	float left = smoothstep(0.46, 0.0, UV.x) * 0.50 * wide;
	float right = smoothstep(0.25, 0.75, UV.x) * 0.42 * page;
	float foot = smoothstep(0.80, 1.0, UV.y) * 0.55 * (1.0 - wide) * (1.0 - page);
	float a = max(max(max(rad, left), right), foot);
	COLOR = vec4(0.030, 0.027, 0.022, a);
}
"""

static var _been_here := false  # back from a battle: no opening

var _diorama: MenuDiorama
var _ui: CanvasLayer
var _root: Control
var _board: Control  # the panels: drawn for 1600 x 900 and scaled to the window
var _veil: ShaderMaterial
var _home_box: Control
var _title_box: Control
var _spots: MenuSpots
var _quick: Button
var _sound: MenuSound
var _touch: MenuTouch
var _curtain: ColorRect
var _leaving := false
var _setup: SetupPage
var _setup_page := "new"  # the page the map generator goes back to
var _sandbox_form := {"map": "eastern_sector_1941", "weather": 1}
var _mapgen_modal: MapGeneratorModal
var _modal_wrap: Control  # the panel of the open page; the one before it leaves while the new one comes
var _modal_body: VBoxContainer
var _perf_overlay: PerfOverlay
var _page := "home"
var _form := {}
var _shot_dir := ""
var _shot_frames := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	UiKit.steel = true
	tree_exiting.connect(func(): UiKit.steel = false)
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
	_root.theme = UiKit.steel_theme()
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

	_board = Control.new()
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_board)
	_fit()
	get_viewport().size_changed.connect(_fit)

	_build_home_layout()
	_build_modal_container()

	_perf_overlay = PerfOverlay.new()
	add_child(_perf_overlay)

	_sound = MenuSound.new()
	_sound.weather = {MenuDiorama.RAIN: "bed_rain_01", MenuDiorama.FIRES: "bed_fire_01"}.get(_diorama.hour, "")
	add_child(_sound)
	_sound.gun.connect(_diorama.flash)
	_spots.hovered.connect(_diorama.notice)
	_spots.chosen.connect(_take)
	_diorama.arrived.connect(func(): _spots.active = _page == "home" and not _leaving)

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
		_spots.active = _page == "home"
	_been_here = true
	if _page != "home":
		_open_page(_page)
	for a in args:  # for pictures: what the mouse is on, and the step of a battle
		if a.begins_with("--menu-over="):
			_spots.point_at.call_deferred(a.get_slice("=", 1))
		elif a.begins_with("--menu-step=") and _setup != null:
			_setup._to(int(a.get_slice("=", 1)))


## Small windows get smaller panels, big screens somewhat bigger ones.
func _fit() -> void:
	var all := get_viewport().get_visible_rect().size
	var k := minf(all.x / 1600.0, all.y / 900.0)
	k = k if k < 1.0 else maxf(1.0, k * 0.85)
	_board.scale = Vector2.ONE * k
	_board.size = all / k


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
	l.add_theme_font_override("font", font if font != null else UiKit.sans())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _build_home_layout() -> void:
	# The opening: the name of the game, and what to press.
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

	_spots = MenuSpots.new()
	_spots.diorama = _diorama
	_root.add_child(_spots)
	_root.move_child(_spots, _board.get_index())  # under the panels

	# Over the whole halt: a small heading, and below what does not stand in the picture.
	_home_box = Control.new()
	_home_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_home_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_home_box.modulate.a = 0.0
	_home_box.visible = false
	_board.add_child(_home_box)
	var head := _wordmark(250.0)
	head.position = Vector2(36, 26)
	_home_box.add_child(head)
	var ver := _pale("%s  EARLY ACCESS" % VERSION, 14, PALE_DIM)
	ver.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	ver.offset_left = -330
	ver.offset_right = -36
	ver.offset_top = 32
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_home_box.add_child(ver)
	var bar := HBoxContainer.new()
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_left = 36
	bar.offset_right = -36
	bar.offset_bottom = -26
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.add_theme_constant_override("separation", 8)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_home_box.add_child(bar)
	for it in [["FIELD MANUAL", "wiki"], ["NEWS", "patch_notes"], ["CREDITS", "credits"], ["DEV MODE", "dev"], ["QUIT", "quit"]]:
		var b := UiKit.button(it[0], 16, 0.0)
		b.size_flags_vertical = Control.SIZE_SHRINK_END
		b.pressed.connect(func(): _take(it[1]))
		bar.add_child(b)
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(space)
	var fast := UiKit.vbox(4)
	fast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(fast)
	_quick = UiKit.accent_button("QUICK BATTLE", 21, 290.0)
	_quick.pressed.connect(func():
		_sound.shut()
		_go(_form))
	fast.add_child(_quick)
	var last := _pale("", 15, PALE_DIM)
	last.name = "last"
	last.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fast.add_child(last)
	for b in bar.find_children("*", "Button", true, false):
		(b as Button).mouse_entered.connect(func(): _spots.point_at(""))
	_tell_last()


## What the quick battle would be.
func _tell_last() -> void:
	var map := MapCatalog.get_summary(str(_form.get("map", "")), _form)
	(_quick.get_parent().get_node("last") as Label).text = "%s  ·  %s" % [str(map["display_name"]).capitalize(), BattleModes.get_mode(str(_form["mode"]))["name"]]


## Something in the picture or on the bar was clicked.
func _take(id: String) -> void:
	if _leaving or _page != "home":
		return
	_touch.take()
	if id == "quit":
		_leaving = true
		_spots.active = false
		_sound.fade_out(0.5)
		_curtain_then(0.5, func(): get_tree().quit())
		return
	_open_page(id)


## The curtain falls, then the battle.
func _go(battle: Dictionary) -> void:
	if _leaving:
		return
	_leaving = true
	_spots.active = false
	Settings.battle = battle.duplicate(true)
	Settings.background = false
	if not battle.has("sandbox"):  # what QUICK BATTLE repeats next time
		Settings.save()
	_sound.fade_out(0.9)
	Loading.travel(BATTLE_SCENE, Loading.battle_info(Settings.battle))


func _curtain_then(secs: float, what: Callable) -> void:
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	var tw := create_tween()
	tw.tween_property(_curtain, "modulate:a", 1.0, secs)
	tw.tween_callback(what)


func _build_modal_container() -> void:
	_modal_wrap = CenterContainer.new()
	_modal_wrap.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_wrap.anchor_left = 0.40
	_modal_wrap.anchor_right = 0.985
	_modal_wrap.visible = false
	_modal_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.add_child(_modal_wrap)

	var panel := UiKit.panel(0.88)
	panel.custom_minimum_size = Vector2(860, 0)
	_modal_wrap.add_child(panel)

	_modal_body = VBoxContainer.new()
	_modal_body.add_theme_constant_override("separation", 16)
	panel.add_child(_modal_body)


var _operation: Control
var _as_soldier := false  # the campaign as one man of it
var _shown := ""
var _veil_page := 0.0


## An empty panel for the next page. The old one slides back and fades, unless it is the same page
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


## A panel slides in from the right and locks, while the camera is still on its way.
func _come_in(what: Control, wait: float) -> void:
	if _shot_dir != "":
		return
	what.modulate.a = 0.0
	var tw := what.create_tween().set_parallel()
	tw.tween_property(what, "modulate:a", 1.0, 0.22).set_delay(wait)
	var at := what.position.x
	what.position.x = at + 260.0
	tw.tween_property(what, "position:x", at, 0.46).set_delay(wait).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(_sound.plate).set_delay(wait + 0.10)


func _open_page(name: String) -> void:
	if is_instance_valid(_operation):
		_root.remove_child(_operation)  # at once: it has switched the steel off (UiKit)
		_operation.queue_free()
		_operation = null
	var was := _shown
	_shown = name
	_page = name
	_turn_page(name == was)
	if _mapgen_modal != null:
		_mapgen_modal.queue_free()
		_mapgen_modal = null
	if _setup != null:
		if name == "map_gen":
			_setup.visible = false
		else:
			_leave_setup()
	_modal_wrap.visible = false

	if name != "map_gen":
		_diorama.go_to(name)
		_diorama.answer(name)
	_spots.active = name == "home" and _diorama.at_table() and not _leaving
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	# Long enough to see what was clicked answer.
	var wait := 0.85 if was in ["home", ""] else 0.10

	if name == "home":
		_tell_last()
		return
	if name in SetupPage.TITLES:
		_setup_page = name
		_setup = SetupPage.open(name, _sandbox_form if name == "sandbox" else _form)
		_setup.leave.connect(func(): _open_page("home"))
		_setup.generator.connect(func(): _open_page("map_gen"))
		_setup.deploy.connect(func(b):
			_sound.shut()
			_go(b))
		_board.add_child(_setup)
		_come_in(_setup, wait)
		return
	if name == "map_gen":
		_mapgen_modal = MapGeneratorModal.new()
		_mapgen_modal.confirmed.connect(func(bp: MapBlueprint):
			MapBlueprint.active_blueprint = bp
			var form := _sandbox_form if _setup_page == "sandbox" else _form
			form["map"] = "blueprint"
			form["blueprint_code"] = str(bp.code)
			form["seed"] = MapCode.hash_string(bp.code) & 0x7FFFFFFF
			var pal: Dictionary = MapGenConfig.BIOME_PALETTE.get(str(bp.params.get("biome", "AUTUMN")), {})
			if pal.has("weather_id"):
				form["weather"] = int(pal["weather_id"]) + 1
			_open_page(_setup_page))
		_mapgen_modal.cancelled.connect(func(): _open_page(_setup_page))
		_board.add_child(_mapgen_modal)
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
		if was == "home":  # down to the map on the table first
			cover.modulate.a = 0.0
			var dim := cover.create_tween()
			dim.tween_property(cover, "modulate:a", 1.0, 0.45).set_delay(0.95)
			await dim.finished
		await get_tree().process_frame
		await get_tree().process_frame
		if _page != "campaign":
			cover.create_tween().tween_property(cover, "modulate:a", 0.0, 0.2).finished.connect(cover.queue_free)
			return
		cover.create_tween().tween_callback(cover.queue_free).set_delay(0.1)
		if get_tree().has_meta("front_return"):
			_as_soldier = get_tree().get_meta("front_return").has("soldier")
		_operation = (load("res://scripts/ui/soldier_page.gd") if _as_soldier else load("res://scripts/ui/operation.gd")).new()
		_operation.diorama = _diorama
		_root.add_child(_operation)
		_operation.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_operation.connect("leave", func():
			var staff: bool = _as_soldier and _operation.screen == "setup"  # he was only looking: back to the staff's sheet
			_as_soldier = false
			_open_page("campaign" if staff else "home"))
		_operation.connect("soldier", func():
			_as_soldier = true
			_open_page("campaign"))
		_operation.connect("battle", func(config):
			_leaving = true
			_sound.fade_out(0.5)
			get_tree().set_meta("front_battle", config)
			Loading.travel(BATTLE_SCENE, Loading.battle_info(config)))
		return
	_modal_wrap.visible = true
	if name != was:
		_come_in(_modal_wrap, wait)
	match name:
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


func _leave_setup() -> void:
	var old := _setup
	_setup = null
	if not old.visible:
		old.queue_free()
		return
	for c in old.find_children("*", "Control", true, false):
		(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		(c as Control).focus_mode = Control.FOCUS_NONE
	var tw := old.create_tween().set_parallel()
	tw.tween_property(old, "modulate:a", 0.0, 0.20)
	tw.tween_property(old, "position:x", 180.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(old.queue_free)


## A page to read: a heading, text that scrolls when it is long, and the way back.
func _reading(heading: String, text: String, high := 0.0) -> void:
	_modal_body.add_child(UiKit.label(heading, 30, CampaignKit.TEXT))
	var l := UiKit.label(text, 18, Color(0.84, 0.82, 0.77))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_constant_override("line_spacing", 6)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var well := PanelContainer.new()
	well.add_theme_stylebox_override("panel", CampaignKit.plate("well", 22.0, 7.0))
	_modal_body.add_child(well)
	if high > 0.0:
		var sc := ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.custom_minimum_size.y = high
		well.add_child(sc)
		sc.add_child(l)
	else:
		well.add_child(l)
	_back_button()


func _back_button() -> void:
	var b := UiKit.button("BACK", 18, 150.0)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(func(): _open_page("home"))
	_modal_body.add_child(b)
	b.grab_focus.call_deferred()


func _page_options() -> void:
	var op := OptionsPanel.new()
	op.closed.connect(func(): _open_page("home"))
	_modal_body.add_child(op)


func _page_wiki() -> void:
	_reading("FIELD MANUAL", "LMB: Select / Box-Select\nRMB: Move to Cover / Hold RMB: Radial Orders\nWASD / Edge Pan: Move Camera\nQ/E: Rotate\nWheel: Zoom\nSPACE: Tactical Pause (orders work paused)\nJ: Dig In\nCtrl+1..9: Control Groups\nT: Direct Control (Tank)\nF: Follow Soldier\nF3: Performance Monitor\nF11: Fullscreen")


func _page_credits() -> void:
	_reading("CREDITS", "UNDER ORDERS: OSTFRONT\nCreator and project lead: Gustavo Henrique Rodrigues Santana\nEngine: Godot 4.3\nVoices: The Shtooka Project, Jeuwre, Church of emacs, Longbow4u, qubodup,\nboomerangquest, marc3122 and Thogarma via balloonhead\nFlora: Poly Haven, CC0\nCampaign map: War Office GSGS 4464 (1944), scans IGiPZ PAN / RCIN, public domain\nForests: HILDA+, Winkler et al. 2020, doi.org/10.1594/PANGAEA.921846, CC BY 4.0, adapted\nMenu music: our own arrangements, played by VSCO 2 CE and VCSL (CC0)\nand the singers of VocalSet 1.2, Wilkins et al., CC BY 4.0, adapted\nField audio: YleArkisto, Lubini, juskiddink, nicStage and others\nVoice licenses: CC BY, CC BY-SA, CC0 and public domain. Edits and sources\nat github.com/GusHRSGH/frente-leste/blob/prototype/eastern-front/docs/FIELD_AUDIO.md", 560.0)


func _page_dev() -> void:
	_modal_body.add_child(UiKit.label("DEV MODE", 30, CampaignKit.TEXT))
	_modal_body.add_child(UiKit.label("Where new systems are tried out before they reach the battle.", 18, CampaignKit.DIM))
	for it in [
		["COVER & AI LAB", "Build a scene with props and squads, press PLAY, RESET and try again. Cover X-ray, what each soldier is thinking, graded scenarios, slow motion, free camera", _launch_lab],
		["ANIMATION STUDIO", "Every captured clip on a real soldier, frame by frame, next to what the game does today",
			func(): get_tree().change_scene_to_file(STUDIO_SCENE)],
	]:
		var b := UiKit.accent_button(it[0], 19, 320.0)
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.pressed.connect(it[2])
		_modal_body.add_child(b)
		var l := UiKit.label(it[1], 17, UiKit.C_TEXT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_modal_body.add_child(l)
		if it[2] == _launch_lab:
			_modal_body.add_child(UiKit.choice_row(DEV_MAPS.map(func(m): return m[0]), _dev_map, func(i): _dev_map = i, 130.0))
	_back_button()


const DEV_MAPS := [["OPEN FIELD", "sandbox_flat"], ["EASTERN SECTOR", "eastern_sector_1941"]]
var _dev_map := 0


func _launch_lab() -> void:
	Settings.battle = {"sandbox": true, "dev": true, "spectator": false, "side": 0, "map": DEV_MAPS[_dev_map][1],
		"weather": 1, "mode": "sandbox", "tanks": true, "squads": 1}
	Settings.background = false
	Loading.travel(BATTLE_SCENE, Loading.battle_info(Settings.battle))


func _page_patch_notes() -> void:
	_reading("WHAT IS NEW IN %s" % VERSION, "\n".join([
		"- A new main menu: click what you see. The officers, the tank crew, the lookout and the others answer, and the camera goes to them.",
		"- Battles are set up one step at a time on steel panels, with pictures of every battlefield.",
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
		"- New main menu: a living command post, an hour of the day by chance, music and the sound of the front."]), 600.0)


func _process(delta: float) -> void:
	var near := _diorama.at_table()
	_title_box.modulate.a = move_toward(_title_box.modulate.a, 0.0 if _diorama._down_to > 0.0 else 1.0, delta * 1.6)
	_home_box.modulate.a = move_toward(_home_box.modulate.a, 1.0 if near and _page == "home" else 0.0, delta * 2.6)
	_home_box.visible = _home_box.modulate.a > 0.0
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
	# At the opening any key or click goes on to the menu.
	if _page == "home" and _diorama._down_to == 0.0:
		if (event is InputEventKey or event is InputEventMouseButton) and event.pressed and not event.is_echo() and not (event is InputEventKey and event.keycode == KEY_F11):
			_diorama.descend(true)
			_touch.take()
			get_viewport().set_input_as_handled()
			return
	elif _page == "home" and not _diorama.at_table() and (event is InputEventKey or event is InputEventMouseButton) and event.pressed and not event.is_echo():
		_diorama.descend(true, true)  # in a hurry
		_diorama.arrived.emit()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE and _page == "home":
			_spots.active = false
			_diorama.descend(false)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ESCAPE:
			if _page == "campaign" and is_instance_valid(_operation):
				_operation.back()
			elif _page == "map_gen":
				_open_page(_setup_page)
			elif _setup == null or not _setup.back():
				_open_page("home")
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F11:
			var m := DisplayServer.window_get_mode()
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if m == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)
