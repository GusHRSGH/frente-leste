class_name MenuSpots
extends Control
## The main menu is what one sees: the officers over the map, the tank and its crew, the man at the signpost.
## Each option has a steel tag hanging over its place on a thin line. Pointing at the tag or at the men
## themselves is the same; a click, or the arrow keys and ENTER, takes it.

signal chosen(id: String)
signal hovered(id: String)

const ORDER := ["options", "skirmish", "new", "campaign", "sandbox", "watch"]
## Name, what it is, how high the tag hangs (part of the picture's height, its middle).
const TAGS := {
	"campaign": ["GRAND CAMPAIGN", "The whole Eastern Front, on the staff's map", 0.235],
	"skirmish": ["SKIRMISH", "You and the computer, up to three against three", 0.335],
	"new": ["CUSTOM BATTLE", "Pick the ground, the rules and the men", 0.165],
	"sandbox": ["SANDBOX", "Two armies of your own making", 0.345],
	"watch": ["WATCH A BATTLE", "The computer leads both sides", 0.215],
	"options": ["OPTIONS", "Picture, sound, keys", 0.545],
}

var diorama: MenuDiorama
var active := false:  # shown, and listening
	set(v):
		if v != active:
			active = v
			if not v:
				point_at("")
			_since = 0.0
var _over := ""
var _tags := {}
var _since := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for id in ORDER:
		var hold := Control.new()
		hold.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(hold)
		var faces: Array = []
		for face in ["button", "strong"]:
			var p := Panel.new()
			p.add_theme_stylebox_override("panel", CampaignKit.plate(face, 0.0, 7.0))
			p.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hold.add_child(p)
			faces.append(p)
		var name_ := UiKit.label(TAGS[id][0], 23, CampaignKit.TEXT)
		var says := UiKit.label(TAGS[id][1], 16, Color(1.0, 0.94, 0.84))
		for l in [name_, says]:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			hold.add_child(l)
		_tags[id] = {"hold": hold, "faces": faces, "name": name_, "says": says, "up": 0.0, "drop": 0.0, "foot": Vector2.ZERO, "area": Rect2(), "plate": Rect2()}


func pointed() -> String:
	return _over


func point_at(id: String) -> void:
	if id == _over:
		return
	_over = id
	hovered.emit(id)


## What lies under this point of the picture ("" = nothing). Tags come before men, near men before far ones.
func at(where: Vector2) -> String:
	for id in ORDER:
		if (_tags[id]["plate"] as Rect2).grow(6.0).has_point(where):
			return id
	var best := ""
	var size_ := INF
	for id in ORDER:
		var r: Rect2 = _tags[id]["area"]
		if r.has_point(where) and r.get_area() < size_:
			size_ = r.get_area()
			best = id
	return best


func _process(delta: float) -> void:
	if diorama.travelling():  # the tags wait until the camera is back
		_since = 0.0
	_since += delta
	var cam := get_viewport().get_camera_3d()
	visible = cam != null and (active or _tags["campaign"]["drop"] > 0.0)
	if not visible:
		if cam != null and active:
			visible = true
		return
	var i := 0
	for id in ORDER:
		var t: Dictionary = _tags[id]
		var due: bool = active and _since > 0.07 * i
		i += 1
		t["drop"] = move_toward(t["drop"], 1.0 if due else 0.0, delta * (2.4 if active else 5.0))
		t["up"] = lerpf(t["up"], 1.0 if id == _over else 0.0, 1.0 - exp(-delta * 14.0))
		_lay(id, t, cam)
	queue_redraw()


func _lay(id: String, t: Dictionary, cam: Camera3D) -> void:
	var points: Array = diorama.spot(id)
	var area := Rect2()
	for k in points.size():
		if cam.is_position_behind(points[k]):
			t["area"] = Rect2()
			(t["hold"] as Control).visible = false
			return
		var q := cam.unproject_position(points[k])
		if k == 0:
			t["foot"] = q
			area = Rect2(q, Vector2.ZERO)
		else:
			area = area.expand(q)
	t["area"] = area.grow(12.0)
	var up: float = t["up"]
	var name_: Label = t["name"]
	var says: Label = t["says"]
	var big := clampf(size.y / 900.0, 0.8, 1.5)
	name_.add_theme_font_size_override("font_size", roundi(lerpf(23.0, 30.0, up) * big))
	says.add_theme_font_size_override("font_size", roundi(16.0 * big))
	name_.add_theme_color_override("font_color", CampaignKit.TEXT.lerp(Color(1.0, 0.97, 0.90), up))
	var a := name_.get_minimum_size()
	var b := says.get_minimum_size()
	var wide := maxf(a.x, lerpf(0.0, b.x, up)) + 34.0 * big
	var high := a.y + 12.0 * big + b.y * up
	var k: float = t["drop"]
	var fall := 1.0 + 2.4 * pow(k - 1.0, 3.0) + 1.4 * pow(k - 1.0, 2.0)  # a little too far, and back
	var mid := Vector2(clampf((t["foot"] as Vector2).x, wide * 0.5 + 20.0, size.x - wide * 0.5 - 20.0), size.y * float(TAGS[id][2]) - 46.0 * (1.0 - fall))
	var r := Rect2(mid - Vector2(wide, high) * 0.5, Vector2(wide, high))
	t["plate"] = r if k > 0.5 else Rect2()
	var hold: Control = t["hold"]
	hold.visible = k > 0.0
	hold.position = r.position.round()
	hold.modulate.a = smoothstep(0.0, 0.5, k) * (1.0 if _over in ["", id] else 0.72)
	for f in 2:
		var p: Panel = t["faces"][f]
		p.size = r.size
		p.modulate.a = 1.0 if f == 0 else up
	name_.position = Vector2(0.0, 6.0 * big)
	name_.size = Vector2(wide, a.y)
	says.position = Vector2(0.0, 4.0 * big + a.y)
	says.size = Vector2(wide, b.y)
	says.modulate.a = smoothstep(0.82, 1.0, up)


func _draw() -> void:
	for id in ORDER:
		var t: Dictionary = _tags[id]
		var k: float = t["drop"]
		if k <= 0.0 or not (t["hold"] as Control).visible:
			continue
		var r := Rect2((t["hold"] as Control).position, (t["faces"][0] as Panel).size)
		var foot: Vector2 = t["foot"]
		var from := Vector2(clampf(foot.x, r.position.x + 8.0, r.end.x - 8.0), r.end.y)
		if foot.y < from.y + 6.0:
			continue
		var up: float = t["up"]
		var col := Color(0.78, 0.77, 0.72, 0.55).lerp(Color(CampaignKit.AMBER, 0.95), up)
		col.a *= k * (1.0 if _over in ["", id] else 0.6)
		var to := from.lerp(foot, smoothstep(0.2, 1.0, k))
		draw_line(from + Vector2(1, 1), to + Vector2(1, 1), Color(0, 0, 0, 0.45 * col.a), 2.0, true)
		draw_line(from, to, col, 1.5 + 0.7 * up, true)
		draw_circle(to, 4.5 + 2.0 * up, Color(0, 0, 0, 0.5 * col.a))
		draw_circle(to, 3.2 + 1.8 * up, col)


func _unhandled_input(ev: InputEvent) -> void:
	if not active:
		return
	if ev is InputEventMouseMotion:
		point_at(at(ev.position))
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if _over != "" else Input.CURSOR_ARROW)
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		point_at(at(ev.position))
		if _over != "":
			chosen.emit(_over)
			get_viewport().set_input_as_handled()
	elif ev is InputEventKey and ev.pressed and not ev.echo:
		match ev.keycode:
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				if _over != "":
					chosen.emit(_over)
					get_viewport().set_input_as_handled()
			KEY_LEFT, KEY_UP:
				_step(-1)
			KEY_RIGHT, KEY_DOWN:
				_step(1)


## The next one along the picture.
func _step(way: int) -> void:
	var row := ORDER.duplicate()
	row.sort_custom(func(a, b): return _tags[a]["foot"].x < _tags[b]["foot"].x)
	var k := row.find(_over)
	point_at("campaign" if k < 0 else row[posmod(k + way, row.size())])
	get_viewport().set_input_as_handled()
