class_name MenuTouch
extends Node
## What it feels like to pass the hand over the menu. Every paper and button answers with a soft wooden
## note from the key of the music that is playing. Passing from one to the next climbs the scale, turns
## at the top and comes back, so a run over the table is a little melody and never a wrong note. Buttons
## lean towards the hand and are underlined in pencil. Sounds: tools/compose_menu_audio.py (touch, tap).

const SAMPLES := [60, 65, 70, 75, 80]  # MIDI notes that exist as sounds; the others are bent from the nearest
const MINOR := [0, 3, 5, 7, 10]  # five notes, any of which go together
const LOW := 62  # the melody stays between here and two octaves less a bit up
const STEPS := 9
const RUN := 1.1  # seconds within which the next touch goes on with the melody
const QUICK := 0.045  # two touches closer than this are one

var root := 2  # the music's key, as semitones above C (the minor one that shares its notes)
var _players: Array[AudioStreamPlayer] = []
var _turn := 0
var _step := 0
var _way := 1
var _last := -10.0
var _quiet := 0.0


func _ready() -> void:
	for i in range(8):
		var p := AudioStreamPlayer.new()
		p.bus = "UI"
		add_child(p)
		_players.append(p)
	get_tree().node_added.connect(_on_node)


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _on_node(n: Node) -> void:
	if n is BaseButton and get_parent().is_ancestor_of(n):
		_wire(n)


## The scale of the key, from the lowest note of the range up.
func _pitch(step: int) -> int:
	var base := LOW + posmod(root - LOW, 12)
	if base > LOW + 6:
		base -= 12
	return base + 12 * floori(step / 5.0) + int(MINOR[posmod(step, 5)])


func _note(midi: int, db: float, wait := 0.0) -> void:
	if wait > 0.0:
		get_tree().create_timer(wait).timeout.connect(func(): if is_inside_tree(): _note(midi, db))
		return
	var near: int = SAMPLES[0]
	for s in SAMPLES:
		if absi(s - midi) < absi(near - midi):
			near = s
	var p := _players[_turn]
	_turn = (_turn + 1) % _players.size()
	p.stream = load("res://assets/audio/ui/touch_%d.ogg" % near)
	p.pitch_scale = pow(2.0, (midi - near) / 12.0) * randf_range(0.998, 1.002)
	p.volume_db = db + randf_range(-1.0, 0.5)
	p.play()


## The hand comes over something.
func pass_over() -> void:
	var t := _now()
	if t < _quiet or t - _last < QUICK:
		return
	if t - _last > RUN:
		_step = randi_range(0, 2)
		_way = 1
	else:
		_step += _way
		if _step >= STEPS or _step < 0:
			_way = -_way
			_step += 2 * _way
	_last = t
	_note(_pitch(_step), -13.0)


## Something is taken: the finger lands and two notes open upwards.
func take() -> void:
	var t := _now()
	_quiet = t + 0.22  # what appears under the still hand does not sound
	_last = t
	var p := _players[_turn]
	_turn = (_turn + 1) % _players.size()
	p.stream = load("res://assets/audio/ui/tap_01.ogg")
	p.pitch_scale = randf_range(0.95, 1.05)
	p.volume_db = -9.0
	p.play()
	_note(_pitch(0), -13.0)
	_note(_pitch(3), -14.0, 0.06)
	_note(_pitch(5), -16.0, 0.12)


## One step back: the same, falling.
func back() -> void:
	_quiet = _now() + 0.22
	_note(_pitch(3), -15.0)
	_note(_pitch(0), -14.0, 0.07)


# ---------------------------------------------------------------- buttons

func _wire(b: BaseButton) -> void:
	if b.has_meta("touch"):
		return
	b.set_meta("touch", true)
	var u := Underline.new()
	b.add_child(u)
	b.mouse_entered.connect(func():
		if not b.disabled:
			pass_over()
			_lean(b, u, true))
	b.mouse_exited.connect(func(): _lean(b, u, b.has_focus() and not b.toggle_mode))
	b.focus_entered.connect(func(): if not b.disabled and not b.is_hovered(): _lean(b, u, true))
	b.focus_exited.connect(func(): if not b.is_hovered(): _lean(b, u, false))
	b.pressed.connect(func():
		if b is Button and (b as Button).text in ["BACK", "CANCEL"]:
			back()
		else:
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
