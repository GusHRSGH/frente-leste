class_name MenuTouch
extends Node
## What it feels like to pass the hand over the menu: buttons lean towards it and are underlined in
## pencil, without a sound. Only a press is heard, a finger on paper (tools/compose_menu_audio.py, tap).

var _finger: AudioStreamPlayer


func _ready() -> void:
	_finger = AudioStreamPlayer.new()
	_finger.bus = "UI"
	_finger.stream = load("res://assets/audio/ui/tap_01.ogg")
	add_child(_finger)
	get_tree().node_added.connect(_on_node)


func _on_node(n: Node) -> void:
	if n is BaseButton and get_parent().is_ancestor_of(n):
		_wire(n)


## Something is taken: the finger lands.
func take() -> void:
	_finger.pitch_scale = randf_range(0.92, 1.02)
	_finger.volume_db = -11.0
	_finger.play()


# ---------------------------------------------------------------- buttons

func _wire(b: BaseButton) -> void:
	if b.has_meta("touch"):
		return
	b.set_meta("touch", true)
	var u := Underline.new()
	b.add_child(u)
	b.mouse_entered.connect(func():
		if not b.disabled:
			_lean(b, u, true))
	b.mouse_exited.connect(func(): _lean(b, u, b.has_focus() and not b.toggle_mode))
	b.focus_entered.connect(func(): if not b.disabled and not b.is_hovered(): _lean(b, u, true))
	b.focus_exited.connect(func(): if not b.is_hovered(): _lean(b, u, false))
	b.pressed.connect(func():
		take()
		_press(b))


func _tween(b: BaseButton) -> Tween:
	if b.has_meta("lean") and is_instance_valid(b.get_meta("lean")):
		(b.get_meta("lean") as Tween).kill()
	var tw := b.create_tween()
	b.set_meta("lean", tw)
	return tw


## Small things grow a little more than wide ones, or a long row would leave its sheet.
func _lean(b: BaseButton, u: Underline, on: bool) -> void:
	b.pivot_offset = b.size * 0.5
	var grow := 1.0 + clampf(5.0 / maxf(b.size.x, 1.0), 0.0, 0.05)
	var tw := _tween(b).set_parallel()
	if on:
		tw.tween_property(b, "scale", Vector2.ONE * grow, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(u, "drawn", 1.0, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		tw.tween_property(b, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(u, "drawn", 0.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)


func _press(b: BaseButton) -> void:
	if not b.is_inside_tree():
		return
	b.pivot_offset = b.size * 0.5
	var grow := 1.0 + clampf(5.0 / maxf(b.size.x, 1.0), 0.0, 0.05) if b.is_hovered() else 1.0
	var tw := _tween(b)
	tw.tween_property(b, "scale", Vector2.ONE * 0.975, 0.05)
	tw.tween_property(b, "scale", Vector2.ONE * grow, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## A stroke of red pencil, drawn from left to right by a hand that is not a ruler.
class Underline extends Control:
	var drawn := 0.0:
		set(v):
			drawn = v
			queue_redraw()
	var _seed := randf() * 50.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		if drawn <= 0.01:
			return
		var a := 9.0
		var w := (size.x - 2.0 * a) * drawn
		if w < 4.0:
			return
		var pts := PackedVector2Array()
		var n := maxi(6, int(w / 14.0))
		for i in range(n + 1):
			var x := a + w * i / n
			pts.append(Vector2(x, size.y - 4.0 + sin(x * 0.045 + _seed) * 0.9 + sin(x * 0.13 + _seed * 2.0) * 0.4))
		var c := UiKit.C_ACCENT
		draw_polyline(pts, Color(c.r, c.g, c.b, 0.75 * drawn), 1.8, true)
