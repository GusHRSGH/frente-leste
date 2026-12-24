class_name SoldierChat
extends CanvasLayer
## Small talk. When the player's men stand idle and it is quiet, two who are close together chat in
## speech bubbles over their heads. Text only: what is shouted in a fight is recorded (VoiceCalloutSystem).
## The first shot, an order or a zoom out ends it. Subjects, lines and when they fit:
## tools/soldier_chats.txt (built into data/soldier_chats.json by tools/soldier_chats.py).

const MAX_CAM := 78.0  # above this the bubbles would hide more than they tell
const NEAR := 9.0  # metres between the two men
const QUIET := 12.0  # seconds without fire around them
const WIDTH := 210.0
const SIZE := 14
const HOMES := [
	["Kassel", "Bamberg", "Emden", "Passau", "Görlitz", "Trier", "Celle", "Ulm", "Rostock", "Erfurt", "Siegen", "Bayreuth"],
	["Tula", "Vologda", "Saratov", "Omsk", "Ryazan", "Kostroma", "Penza", "Perm", "Tambov", "Irkutsk", "Vyatka", "Murom"],
]
const PAPER := Color(0.95, 0.93, 0.86)
const INK := Color(0.13, 0.13, 0.12)

var battle
var said: Array = []  # [line, who], for the tests

var _canvas: Control
var _all := {}
var _left := {}  # side -> subjects not used yet this round
var _used := {}  # line -> how often it was said
var _pair: Array = []
var _lines: Array = []
var _at := 0
var _t := 0.0
var _len := 0.0
var _rest := 4.0
var _box := StyleBoxFlat.new()
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	layer = 41
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_bubble)
	add_child(_canvas)
	_box.set_corner_radius_all(9)
	_box.shadow_size = 5
	_box.shadow_offset = Vector2(0, 2)
	var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/soldier_chats.json"))
	if d is Dictionary:
		_all = d


func _process(delta: float) -> void:
	if battle == null or battle.background or battle.camera_rig == null or not battle.ready_done:
		return
	if not _pair.is_empty():
		_canvas.queue_redraw()
	if get_tree().paused:
		return
	delta /= maxf(Engine.time_scale, 0.01)
	if _pair.is_empty():
		_rest -= delta
		if _rest <= 0.0:
			_rest = 1.5
			if bool(Settings.game.get("soldier_chats", true)) and battle.camera_rig.distance <= MAX_CAM:
				_begin()
		return
	if not _idle(_pair[0]) or not _idle(_pair[1]) or battle.camera_rig.distance > MAX_CAM * 1.15:
		_end(6.0)
		return
	_t += delta
	if _t >= _len:
		_at += 1
		if _at >= _lines.size():
			_end(_rng.randf_range(9.0, 20.0))
		else:
			_line()


func _begin() -> void:
	var men: Array = battle.active_soldiers(battle.player_team).filter(func(s): return _idle(s) and _on_screen(s))
	var best: Array = []
	var top := INF
	for i in men.size():
		for j in range(i + 1, men.size()):
			var d: float = men[i].global_position.distance_to(men[j].global_position)
			if d > NEAR:
				continue
			var c: Vector3 = (men[i].global_position + men[j].global_position) * 0.5 - battle.camera_rig.global_position
			var score := Vector2(c.x, c.z).length() + _rng.randf() * 14.0
			if score < top:
				top = score
				best = [men[i], men[j]]
	if best.is_empty():
		return
	if _rng.randf() < 0.5:
		best.reverse()
	var chat := _pick("de" if battle.player_team == 0 else "ru")
	if chat.is_empty():
		return
	_pair = best
	_lines = _compose(chat["turns"])
	_at = 0
	_line()


## A chat that fits the hour, the weather and the day so far; none comes back before the others were used.
func _pick(side: String) -> Dictionary:
	var fits := func(c): return _fits(str(c.get("when", "")))
	var left: Array = _left.get(side, []).filter(fits)
	if left.is_empty():
		_left[side] = _all.get(side, []).duplicate()
		left = _left[side].filter(fits)
	if left.is_empty():
		return {}
	var c: Dictionary = left[_rng.randi() % left.size()]
	_left[side].erase(c)
	return c


## One version of every turn, the least used first, so a subject that comes back is another conversation.
func _compose(turns: Array) -> Array:
	var out := []
	for i in turns.size():
		var best := ""
		var top := INF
		for t in turns[i]:
			var score := float(_used.get(t, 0)) + _rng.randf() * 0.9
			if score < top:
				top = score
				best = t
		_used[best] = int(_used.get(best, 0)) + 1
		var who = _pair[i % 2]
		var dead = _fallen()
		out.append([i % 2, best.format({"mate": _surname(_pair[1 - i % 2]), "home": HOMES[who.team][who.get_instance_id() / 5 % HOMES[who.team].size()],
			"fallen": _surname(dead) if dead != null else ""})])
	return out


## The last of ours to die, or null.
func _fallen():
	for i in range(battle.soldiers.size() - 1, -1, -1):
		var s = battle.soldiers[i]
		if is_instance_valid(s) and s.team == battle.player_team and s.state == s.State.DEAD:
			return s
	return null


func _surname(s) -> String:
	var parts := str(s.display_name).split(" ", false)
	return parts[parts.size() - 1] if parts.size() > 0 else ""


func _fits(when: String) -> bool:
	match when:
		"":
			return true
		"rain":
			return battle.weather != null and battle.weather.raining
		"fallen":
			return _fallen() != null
		"after":
			return int(battle.stats["kills"][0]) + int(battle.stats["kills"][1]) > 2
	return battle.weather != null and battle.weather.time_key == when


func _line() -> void:
	var text: String = _lines[_at][1]
	_t = 0.0
	_len = 1.7 + text.length() * 0.055
	said.append([text, _pair[int(_lines[_at][0])]])


func _end(rest: float) -> void:
	_pair = []
	_rest = rest
	_canvas.queue_redraw()


func _idle(s) -> bool:
	return s != null and is_instance_valid(s) and s.is_active() and s.state != s.State.PANIC and s.state != s.State.RETREATING \
		and not s.is_moving() and s.target == null and not s.digging and s.flag_job == null and s.suppression < 5.0 and s.rescuing == null \
		and battle.sim_time - float(s.last_hit_time) > QUIET and battle.sim_time - float(s.last_suppressed_time) > QUIET


func _on_screen(s) -> bool:
	var cam: Camera3D = battle.camera_rig.cam
	var p: Vector3 = s.global_position + Vector3(0, 1.6, 0)
	return not cam.is_position_behind(p) and _canvas.get_viewport_rect().grow(-90.0).has_point(cam.unproject_position(p))


func _draw_bubble() -> void:
	if _pair.is_empty() or _at >= _lines.size() or battle.hud.menu_open():
		return
	var who = _pair[int(_lines[_at][0])]
	if not is_instance_valid(who):
		return
	var cam: Camera3D = battle.camera_rig.cam
	var head: Vector3 = who.global_position + Vector3(0.0, SoldierMoveConfig.HEAD_TAG_HEIGHT_OFFSET, 0.0)
	if cam.is_position_behind(head):
		return
	var tip := cam.unproject_position(head) - Vector2(0, 24)  # over his name tag
	var a := smoothstep(0.0, 0.18, _t) * (1.0 - smoothstep(_len - 0.2, _len, _t))
	var font := ThemeDB.fallback_font
	var text: String = _lines[_at][1]
	var ts := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, WIDTH, SIZE)
	var name_text := _surname(who)
	var w := maxf(ts.x, font.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x) + 22.0
	var h := ts.y + 27.0
	var view := _canvas.get_viewport_rect()
	var r := Rect2(clampf(tip.x - w * 0.5, 6.0, view.size.x - w - 6.0), tip.y - h - 9.0 + (1.0 - smoothstep(0.0, 0.18, _t)) * 6.0, w, h)
	_box.bg_color = Color(PAPER, 0.96 * a)
	_box.shadow_color = Color(0, 0, 0, 0.35 * a)
	_canvas.draw_style_box(_box, r)
	var x := clampf(tip.x, r.position.x + 16.0, r.end.x - 16.0)
	_canvas.draw_colored_polygon(PackedVector2Array([Vector2(x - 7, r.end.y - 0.5), Vector2(x + 7, r.end.y - 0.5), Vector2(tip.x, r.end.y + 9)]), Color(PAPER, 0.96 * a))
	var tint := Color(0.22, 0.36, 0.52) if who.team == 0 else Color(0.62, 0.2, 0.14)
	_canvas.draw_string(font, r.position + Vector2(11, 16), name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(tint, a))
	_canvas.draw_multiline_string(font, r.position + Vector2(11, 21 + font.get_ascent(SIZE)), text, HORIZONTAL_ALIGNMENT_LEFT, WIDTH, SIZE, -1, Color(INK, a))
