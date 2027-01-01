class_name MenuTouch
extends Node
## What it feels like to pass the hand over the menu: buttons lean towards it and a strip of light comes
## on under them, without a sound. Only a press is heard, a latch going home (recorded, docs/FIELD_AUDIO.md).

var _latch: AudioStreamPlayer


func _ready() -> void:
	_latch = AudioStreamPlayer.new()
	_latch.bus = "UI"
	add_child(_latch)
	get_tree().node_added.connect(_on_node)


func _on_node(n: Node) -> void:
	if n is BaseButton and get_parent().is_ancestor_of(n):
		_wire(n)


## Something is taken.
func take() -> void:
	_latch.stream = load("res://assets/audio/foley/mag_0%d.ogg" % randi_range(1, 3))
	_latch.pitch_scale = randf_range(0.84, 0.94)
	_latch.volume_db = -7.0
	_latch.play()


# ---------------------------------------------------------------- buttons

func _wire(b: BaseButton) -> void:
	if b.has_meta("touch"):
		return
	b.set_meta("touch", true)
	var u := Strip.new()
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


## Small things grow a little more than wide ones, or a long row would leave its plate.
func _lean(b: BaseButton, u: Strip, on: bool) -> void:
	b.pivot_offset = b.size * 0.5
	var grow := 1.0 + clampf(4.0 / maxf(b.size.x, 1.0), 0.0, 0.04)
	var tw := _tween(b).set_parallel()
	tw.tween_property(b, "scale", Vector2.ONE * (grow if on else 1.0), 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(u, "lit", 1.0 if on else 0.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _press(b: BaseButton) -> void:
	if not b.is_inside_tree():
		return
	b.pivot_offset = b.size * 0.5
	var grow := 1.0 + clampf(4.0 / maxf(b.size.x, 1.0), 0.0, 0.04) if b.is_hovered() else 1.0
	var tw := _tween(b)
	tw.tween_property(b, "scale", Vector2.ONE * 0.97, 0.05)
	tw.tween_property(b, "scale", Vector2.ONE * grow, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Amber light along the lower edge, from the middle outwards.
class Strip extends Control:
	var lit := 0.0:
		set(v):
			lit = v
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		if lit <= 0.01:
			return
		var w := (size.x - 12.0) * lit
		draw_rect(Rect2((size.x - w) * 0.5, size.y - 3.0, w, 2.0), Color(CampaignKit.AMBER, 0.9 * lit))
