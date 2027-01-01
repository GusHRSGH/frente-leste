extends CanvasLayer
## What is seen while a battle is being built or the menu comes back: a picture of the march, where and how
## the fight will be, a piece of advice and a bar that moves with the real work (autoload `Loading`).
## The battle is built in one go, without a frame in between, so `step()` paints the window itself.

const BG := Color(0.027, 0.027, 0.024)
const INK := Color(0.93, 0.89, 0.79)
const DIM := Color(0.93, 0.89, 0.79, 0.62)
const RED := Color(0.81, 0.30, 0.20)
const PICTURES := {
	0: ["res://assets/ui/loading/de_1.jpg", "res://assets/ui/loading/de_2.jpg", "res://assets/ui/loading/de_3.jpg"],
	1: ["res://assets/ui/loading/su_1.jpg", "res://assets/ui/loading/su_2.jpg", "res://assets/ui/loading/su_3.jpg"],
}
const TIPS := [
	"Right-click a house and your men take its doors and windows.",
	"Hold the right mouse button for the order wheel. The ghosts show where everybody will stand.",
	"Assault moves by halves: one half fires while the other runs.",
	"One man can raise a flag. Two do it faster.",
	"Space stops the clock. Look, think, give your orders, then let them happen.",
	"Smoke hides your men and the enemy alike. Throw it before you cross open ground.",
	"Front armour is the thickest. Work your way round to the side.",
	"Machine guns and anti-tank rifles fire only from a rest. Give them time to set up.",
	"J digs in. A hole grows spadeful by spadeful and covers whoever is in it.",
	"Drag with the right button to draw a line. Your men keep their order along it.",
	"Hold Shift and right-click to string several places into one march.",
	"T puts you in direct control of a soldier, a tank or a field gun.",
	"Artillery needs a living officer who can see the target.",
	"A siren overhead means a dive bomber. You have a few seconds to move.",
	"Men who stand in the open do not last. Right-click near cover and they will find it.",
]
## Where the steps of main.gd stand on the bar, so that `beat()` never runs past the next one.
const MARKS := [0.02, 0.08, 0.15, 0.23, 0.25, 0.28, 0.46, 0.55, 0.59, 0.65, 0.67, 0.80, 0.92, 1.0]
const SHADE := """
shader_type canvas_item;
void fragment() {
	float low = smoothstep(0.42, 1.0, UV.y);
	float top = smoothstep(0.30, 0.0, UV.y) * 0.55;
	float side = smoothstep(0.75, 0.0, UV.x) * 0.35;
	COLOR = vec4(0.020, 0.019, 0.016, clamp(max(low * 0.93, top) + side * (1.0 - low), 0.0, 0.96));
}
"""

var active := false
var last := {}  # the battle shown last, for "restart"

var _root: Control
var _picture: TextureRect
var _bar: RID
var _at := 0.0
var _what := ""
var _beat := 0  # when the window was last painted, in ms
var _quiet := 0  # frames gone by since anything was reported
var _leaving := false
var _tip := -1
var _tip_until := 0.0  # how far the bar goes before the next piece of advice


func _exit_tree() -> void:
	# Release both custom cursors while the rendering server is still alive.
	if DisplayServer.get_name() != "headless":
		for shape in [Input.CURSOR_ARROW, Input.CURSOR_POINTING_HAND]:
			Input.set_custom_mouse_cursor(null, shape)


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	UiKit.arrow()


## What to say about a battle, from the choices of the menu or the campaign.
func battle_info(b: Dictionary) -> Dictionary:
	var mode := BattleModes.get_mode(str(b.get("mode", "")))
	var map := MapCatalog.get_by_id(str(b.get("map", "")))
	var free := bool(b.get("sandbox", false)) or str(b.get("mode", "")) == "sandbox"
	return {
		"side": int(b.get("side", 0)),
		"over": L.t("FREE FIELD") if free else L.t(str(mode.get("name", "Battle"))).to_upper(),
		"title": L.t(str(map.get("display_name", "EASTERN FRONT"))).to_upper(),
		"text": "" if free else L.t(str(mode.get("brief", ""))),
	}


## Covers the window, then goes to another scene. That scene calls `done()` when it can be seen.
func travel(scene: String, info := {}) -> void:
	if active:
		return
	if DisplayServer.get_name() == "headless":
		get_tree().change_scene_to_file.call_deferred(scene)
		return
	active = true
	_leaving = false
	_quiet = 0
	if not info.is_empty():
		last = info
	_build(info)
	visible = true
	_root.modulate.a = 0.0
	get_viewport().gui_disable_input = true
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 1.0, 0.45)
	await tw.finished
	step("Opening the orders" if not info.is_empty() else "Back to the command post", 0.02)
	await get_tree().process_frame
	get_tree().root.disable_3d = true  # nothing behind the cover is worth drawing
	get_tree().change_scene_to_file(scene)


## The work has come this far. Paints at once.
func step(what: String, at: float) -> void:
	if not active or _leaving:
		return
	_quiet = 0
	_what = L.t(what)
	_at = maxf(_at, at)
	_paint()


## Called from inside the long loops: Windows calls a program that says nothing for five seconds "not responding".
func beat() -> void:
	if not active or _leaving or Time.get_ticks_msec() - _beat < 250:
		return
	for m in MARKS:
		if m > _at + 0.004:
			_at += (m - _at) * 0.035
			break
	_paint()


func _paint() -> void:
	_beat = Time.get_ticks_msec()
	_draw_bar()
	# Windows hears that we are alive; what the player presses meanwhile is not for a half-built battle.
	DisplayServer.force_process_and_drop_events()
	RenderingServer.force_draw()


## The new scene is ready: it is drawn a few times under the cover, where its first slow frames do not show.
func done() -> void:
	if not active or _leaving:
		return
	step("Ready", 1.0)
	_leaving = true
	get_tree().root.disable_3d = false
	for i in 6:
		await get_tree().process_frame
	get_viewport().gui_disable_input = false
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 0.0, 0.7)
	await tw.finished
	visible = false
	RenderingServer.free_rid(_bar)
	_root.queue_free()
	_root = null
	active = false


func _process(delta: float) -> void:
	if not active or _leaving:
		return
	# The picture comes nearer, very slowly, whenever there are frames to show it.
	_picture.pivot_offset = _picture.size * 0.5
	_picture.scale += Vector2.ONE * minf(delta, 0.1) * 0.004
	_quiet += 1
	if _quiet > 600:  # whatever went wrong there, the player is not left in the dark
		push_warning("Loading: nobody reported back")
		done()


func _build(info: Dictionary) -> void:
	_at = 0.0
	_what = ""
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.clip_contents = true
	add_child(_root)
	var back := ColorRect.new()
	back.color = BG
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(back)
	_picture = TextureRect.new()
	_picture.texture = load((PICTURES[clampi(int(info.get("side", randi() % 2)), 0, 1)] as Array).pick_random())
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_picture)
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sm := ShaderMaterial.new()
	sm.shader = Shader.new()
	sm.shader.code = SHADE
	shade.material = sm
	_root.add_child(shade)

	var logo := TextureRect.new()
	logo.texture = load("res://assets/branding/logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	logo.position = Vector2(64, 48)
	logo.size = Vector2(300, 84)
	_root.add_child(logo)

	if not info.is_empty():
		var words := VBoxContainer.new()
		words.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		words.grow_vertical = Control.GROW_DIRECTION_BEGIN
		words.offset_left = 64
		words.offset_right = 760
		words.offset_bottom = -122
		words.add_theme_constant_override("separation", 6)
		_root.add_child(words)
		words.add_child(_line(str(info.get("over", "")), UiKit.typed(), 17, RED.lightened(0.12)))
		words.add_child(_line(str(info.get("title", "")), UiKit.stencil(), 46, INK))
		var brief := _line(str(info.get("text", "")), UiKit.typed(), 17, INK)
		brief.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if brief.text != "":
			words.add_child(brief)
	_bar = RenderingServer.canvas_item_create()
	RenderingServer.canvas_item_set_parent(_bar, _root.get_canvas_item())
	RenderingServer.canvas_item_set_draw_index(_bar, 100)
	_tip_until = 0.0
	_draw_bar()


func _line(text: String, font: Font, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("shadow_offset_y", 1)
	return l


## Straight to the renderer: controls redraw themselves only between frames, and there are none.
func _draw_bar() -> void:
	var size := get_viewport().get_visible_rect().size
	if _at >= _tip_until and _at < 0.99:
		_tip = randi() % TIPS.size() if _tip < 0 else (_tip + 1 + randi() % (TIPS.size() - 1)) % TIPS.size()
		_tip_until = _at + 0.27
	var y := size.y - 74.0
	var wide := size.x - 128.0
	var to := 64.0 + wide * clampf(_at, 0.0, 1.0)
	RenderingServer.canvas_item_clear(_bar)
	RenderingServer.canvas_item_add_rect(_bar, Rect2(64.0, y, wide, 2.0), Color(INK, 0.20))
	RenderingServer.canvas_item_add_rect(_bar, Rect2(64.0, y - 0.5, to - 64.0, 3.0), INK)
	# the needle of the emblem goes ahead of it
	var c := Vector2(to, y + 1.0)
	RenderingServer.canvas_item_add_polygon(_bar, PackedVector2Array([c + Vector2(-20, 0), c + Vector2(-7, -6.5), c + Vector2(15, 0), c + Vector2(-7, 6.5)]), PackedColorArray([RED]))
	UiKit.typed().draw_string(_bar, Vector2(64.0, y + 32.0), _what, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, DIM)
	UiKit.typed().draw_string(_bar, Vector2(64.0, y + 32.0), "%d%%" % roundi(_at * 100.0), HORIZONTAL_ALIGNMENT_RIGHT, wide, 15, DIM)
	var tip := L.t(TIPS[_tip])
	var tall := UiKit.typed().get_multiline_string_size(tip, HORIZONTAL_ALIGNMENT_RIGHT, 430.0, 16).y
	UiKit.typed().draw_multiline_string(_bar, Vector2(size.x - 494.0, size.y - 122.0 - tall + UiKit.typed().get_ascent(16)), tip, HORIZONTAL_ALIGNMENT_RIGHT, 430.0, 16, -1, DIM)
