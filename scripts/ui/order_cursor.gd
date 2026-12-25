class_name OrderCursor
extends Control
## What the next click will do, shown under the mouse, and what the last order did.
## - The pointer changes with the target: move, attack, enter a house, take cover, grenade...
## - An order given: a ring on every man's place and a line from him to it, until they set off.
## - Line of fire of the selected men, and brackets round the enemy under the mouse.

const INK := Color(0.93, 0.92, 0.89)
const AMBER := Color(0.94, 0.63, 0.25)
const RED := Color(0.95, 0.30, 0.22)
const GREEN := Color(0.40, 0.80, 0.50)
const BLUE := Color(0.45, 0.72, 0.98)
const COLOURS := {"move": AMBER, "attack": RED, "aim": RED, "sprint": AMBER, "tactical": INK, "defend": BLUE, "retreat": Color(0.78, 0.62, 0.92),
	"grenade": RED, "dig": Color(0.84, 0.67, 0.44), "occupy": GREEN, "flag": GREEN, "cover": GREEN, "auto_cover": AMBER, "no": Color(0.70, 0.70, 0.70)}
const NOTE := {"attack": "ASSAULT", "sprint": "RUN", "tactical": "SNEAK", "defend": "DEFEND", "retreat": "FALL BACK", "grenade": "GRENADE"}
const PING_TIME := 1.6

var battle
var _font: Font
var _pings: Array = []  # {left, colour, pairs: [[unit, place]], point}
var _shape := ""
static var _cursors := {}


func _init(b) -> void:
	battle = b


func _ready() -> void:
	_font = UiKit.sans()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS


func _exit_tree() -> void:
	Input.set_custom_mouse_cursor(null)


## What a click there means now: {kind, target, note}. kind "" is the plain pointer.
func intent(pos: Vector2) -> Dictionary:
	var armed: String = battle.armed_order
	if battle.selected.is_empty():
		return {"kind": ""}
	var enemy = battle.enemy_at(pos)
	if armed == "grenade":
		return {"kind": "grenade", "note": "GRENADE"}
	if enemy != null and (armed == "" or armed == "attack"):
		return {"kind": "aim", "target": enemy, "note": "ATTACK"}
	var fl = battle.flag_under(pos) if armed == "" else null
	if fl != null:
		if battle.capture.charges():
			return {"kind": "flag", "note": L.t("SET THE CHARGES  (up to 2 men)")}
		return {"kind": "flag", "note": L.tf("RAISE FLAG %s  (up to 2 men)", [fl.letter])}
	var g = battle.mouse_ground(pos)
	if g == null:
		return {"kind": "no"}
	var on_foot: bool = battle.selected.any(func(u): return is_instance_valid(u) and not u.has_method("is_tank"))
	if on_foot and battle.structures != null and armed in ["", "defend", "sprint", "attack"]:
		var house: Building = battle.structures.house_at(g)
		if house != null and house.has_interior and not house.burning:
			return {"kind": "occupy", "note": L.tf("OCCUPY THE HOUSE  (%d windows)", [house.stations.size()]) if not house.stations.is_empty() else L.t("OCCUPY THE HOUSE"), "done": true}
	if armed != "":
		return {"kind": armed, "note": NOTE.get(armed, "")}
	if not on_foot:
		return {"kind": "move"}
	var c: Vector2i = battle.grid.world_to_cell(g)
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			if battle.cover != null and battle.cover.by_cell.has(c + Vector2i(dx, dy)):
				return {"kind": "cover"}
	return {"kind": "move"}


## Shows an order: where each of them goes. Without places: only the point.
func ping(kind: String, point: Vector3, places := {}) -> void:
	for old in _pings:  # a new order takes the place of the last one
		old["pairs"] = old["pairs"].filter(func(q): return not places.has(q[0]))
	var pairs: Array = []
	for u in places.keys():
		pairs.append([u, battle.terrain.on_ground(places[u])])
	_pings.append({"left": PING_TIME, "colour": COLOURS.get(kind, AMBER), "pairs": pairs, "point": battle.terrain.on_ground(point)})
	if _pings.size() > 4:
		_pings.pop_front()


func _process(delta: float) -> void:
	if battle == null or not battle.ready_done:
		return
	delta /= maxf(Engine.time_scale, 0.01)
	var keep: Array = []
	for p in _pings:
		# While paused the marks of the men still selected stay: nobody has set off yet.
		p["pairs"] = p["pairs"].filter(func(q): return is_instance_valid(q[0]) and q[0].selected)
		p["left"] = maxf(p["left"] - delta, PING_TIME * 0.55 if get_tree().paused and not p["pairs"].is_empty() else 0.0)
		if p["left"] > 0.0:
			keep.append(p)
	_pings = keep
	_set_pointer()
	queue_redraw()


func _busy() -> bool:
	return battle.autobattle or battle.spectator or battle.hud.menu_open() or battle.game_over \
		or (battle.driver != null and battle.driver.active()) or (battle.radial_menu != null and battle.radial_menu.is_open) \
		or (battle.support != null and battle.support.pending != null) or (battle.platoon != null and battle.platoon.placing != null) \
		or get_viewport().gui_get_hovered_control() != null


var _now := {}


## What a click would do where the mouse is ("" when it is not over the field).
func now_kind() -> String:
	return _now.get("kind", "")


func _set_pointer() -> void:
	_now = {} if _busy() else intent(get_viewport().get_mouse_position())
	var want: String = _now.get("kind", "")
	if want == _shape:
		return
	_shape = want
	if want == "" or DisplayServer.get_name() == "headless":
		Input.set_custom_mouse_cursor(null)
		return
	Input.set_custom_mouse_cursor(pointer(want), Input.CURSOR_ARROW, Vector2(20, 20))


## The pointers, drawn once each as small vector pictures.
static func pointer(kind: String) -> ImageTexture:
	if _cursors.has(kind):
		return _cursors[kind]
	var shapes := {
		"move": "<path d='M20 5v20M12 18l8 9 8-9'/><path d='M12 33h16'/>",
		"cover": "<path d='M20 5l12 4v9c0 8-5 13-12 16-7-3-12-8-12-16V9z'/><path d='M14 19l5 5 8-9'/>",
		"aim": "<circle cx='20' cy='20' r='11'/><path d='M20 3v10M20 27v10M3 20h10M27 20h10'/>",
		"attack": "<path d='M8 32L28 12M32 8l-9 2 7 7zM32 32L22 22M8 8l10 10'/>",
		"sprint": "<path d='M7 9l11 11L7 31M20 9l11 11-11 11'/>",
		"tactical": "<path d='M13 9l11 11-11 11'/><path d='M8 35h4M18 35h4M28 35h4'/>",
		"defend": "<path d='M20 5l12 4v9c0 8-5 13-12 16-7-3-12-8-12-16V9z'/>",
		"retreat": "<path d='M32 31V19c0-5-4-8-8-8H8M15 4l-7 7 7 7'/>",
		"grenade": "<ellipse cx='18' cy='25' rx='8' ry='10'/><path d='M18 15V9h6M24 9l7 5'/>",
		"dig": "<path d='M31 9L19 21M14 18l8 8-7 8c-4 1-7-2-6-6z'/>",
		"occupy": "<path d='M6 19L20 7l14 12M10 17v16h20V17M17 33v-9h6v9'/>",
		"flag": "<path d='M11 36V5M11 7c7-4 12 4 21 0v13c-9 4-14-4-21 0'/>",
		"no": "<circle cx='20' cy='20' r='11'/><path d='M12 12l16 16'/>",
	}
	var col: Color = COLOURS.get(kind, AMBER)
	var body: String = shapes.get(kind, shapes["move"])
	var svg := "<svg xmlns='http://www.w3.org/2000/svg' width='40' height='40' fill='none' stroke-linecap='round' stroke-linejoin='round'>" \
		+ "<g stroke='#0b0c0e' stroke-width='6.5'>%s</g><g stroke='#%s' stroke-width='3'>%s</g></svg>" % [body, col.to_html(false), body]
	var img := Image.new()
	if img.load_svg_from_string(svg) != OK:
		return null
	var tex := ImageTexture.create_from_image(img)
	_cursors[kind] = tex
	return tex


static func _pts(c: Vector2, r: float, xy: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, xy.size(), 2):
		out.append(c + Vector2(xy[i], xy[i + 1]) * r)
	return out


## Small symbols for buttons and cards, drawn on any canvas.
static func glyph(on: CanvasItem, kind: String, c: Vector2, r: float, col: Color) -> void:
	var w := maxf(1.3, r * 0.22)
	match kind:
		"attack", "fight":
			on.draw_line(c + Vector2(-r, r), c + Vector2(r, -r), col, w, true)
			on.draw_line(c + Vector2(-r, -r), c + Vector2(r, r), col, w, true)
			on.draw_colored_polygon(PackedVector2Array([c + Vector2(r, -r), c + Vector2(r * 0.2, -r * 0.8), c + Vector2(r * 0.8, -r * 0.2)]), col)
		"sprint":
			for k in [-0.7, 0.2]:
				on.draw_polyline(PackedVector2Array([c + Vector2(r * k, -r * 0.8), c + Vector2(r * (k + 0.7), 0), c + Vector2(r * k, r * 0.8)]), col, w, true)
		"move", "tactical":
			on.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.4, -r * 0.8), c + Vector2(r * 0.4, 0), c + Vector2(-r * 0.4, r * 0.8)]), col, w, true)
		"defend", "cover":
			on.draw_polyline(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.85, -r * 0.6), c + Vector2(r * 0.7, r * 0.3), c + Vector2(0, r),
				c + Vector2(-r * 0.7, r * 0.3), c + Vector2(-r * 0.85, -r * 0.6), c + Vector2(0, -r)]), col, w, true)
		"retreat":
			on.draw_arc(c + Vector2(r * 0.1, r * 0.35), r * 0.75, -PI * 0.5, PI * 0.5, 12, col, w, true)
			on.draw_line(c + Vector2(r * 0.1, -r * 0.4), c + Vector2(-r, -r * 0.4), col, w, true)
			on.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.5, -r), c + Vector2(-r, -r * 0.4), c + Vector2(-r * 0.5, r * 0.2)]), col, w, true)
		"grenade":  # a stick grenade
			on.draw_line(c + Vector2(-r * 0.85, r * 0.85), c + Vector2(r * 0.25, -r * 0.25), col, w * 1.3, true)
			on.draw_line(c + Vector2(r * 0.1, -r * 0.1), c + Vector2(r * 0.85, -r * 0.85), col, r * 0.72, true)
		"hold":
			on.draw_rect(Rect2(c - Vector2(r, r) * 0.65, Vector2(r, r) * 1.3), col, true)
		"flag_up", "flag":
			on.draw_line(c + Vector2(-r * 0.7, -r), c + Vector2(-r * 0.7, r), col, w, true)
			on.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.7, -r), c + Vector2(r * 0.9, -r * 0.8), c + Vector2(r * 0.9, r * 0.15), c + Vector2(-r * 0.7, 0)]), col)
		"dig_now", "dig":
			on.draw_line(c + Vector2(r * 0.9, -r * 0.9), c + Vector2(-r * 0.1, r * 0.1), col, w, true)
			on.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.5, -r * 0.3), c + Vector2(r * 0.3, r * 0.5), c + Vector2(-r * 0.4, r), c + Vector2(-r, r * 0.4)]), col)
		"stand":
			on.draw_circle(c + Vector2(0, -r * 0.8), r * 0.27, col, true, -1.0, true)
			on.draw_colored_polygon(_pts(c, r, [-0.42, -0.42, 0.42, -0.42, 0.42, 0.22, 0.26, 0.22, 0.24, 1.1, 0.05, 1.1, 0.0, 0.4, -0.05, 1.1, -0.24, 1.1, -0.26, 0.22, -0.42, 0.22]), col)
		"crouch":
			on.draw_circle(c + Vector2(0, -r * 0.55), r * 0.27, col, true, -1.0, true)
			on.draw_colored_polygon(_pts(c, r, [-0.38, -0.18, 0.32, -0.18, 0.28, 0.28, 0.82, 0.28, 0.82, 1.05, 0.55, 1.05, 0.55, 0.58, 0.05, 0.58, -0.25, 1.05, -0.95, 1.05, -0.95, 0.8, -0.42, 0.8, -0.3, 0.4]), col)
		"prone":
			on.draw_circle(c + Vector2(r * 0.42, -r * 0.02), r * 0.27, col, true, -1.0, true)
			on.draw_colored_polygon(_pts(c, r, [0.2, 0.18, 0.3, 0.42, 0.62, 0.62, 0.55, 0.8, -1.15, 0.8, -1.15, 0.56, -0.3, 0.42]), col)
			on.draw_line(c + Vector2(r * 0.45, r * 0.42), c + Vector2(r * 1.2, r * 0.36), col, w * 0.9, true)
		"auto_posture":
			on.draw_arc(c, r * 0.75, -PI * 0.3, PI * 1.35, 18, col, w, true)
			on.draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.05, -r * 0.95), c + Vector2(r * 0.85, -r * 0.75), c + Vector2(r * 0.4, -r * 0.1)]), col)
		"pinned":
			for k in [-0.7, 0.1]:
				on.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.8, r * k), c + Vector2(0, r * (k + 0.6)), c + Vector2(r * 0.8, r * k)]), col, w, true)
		"drive":
			on.draw_arc(c, r * 0.85, 0, TAU, 20, col, w, true)
			on.draw_circle(c, r * 0.25, col)
			for a in [0.0, PI, PI * 0.5]:
				on.draw_line(c, c + Vector2(cos(a), sin(a)) * r * 0.85, col, w, true)
		"follow":
			on.draw_arc(c, r * 0.35, 0, TAU, 12, col, w, true)
			on.draw_arc(c + Vector2(0, r * 0.9), r * 1.3, -PI * 0.85, -PI * 0.15, 12, col, w, true)
			on.draw_arc(c - Vector2(0, r * 0.9), r * 1.3, PI * 0.15, PI * 0.85, 12, col, w, true)


# ---------------------------------------------------------------- drawing

func _screen(p: Vector3) -> Variant:
	var cam: Camera3D = battle.camera_rig.cam
	return null if cam.is_position_behind(p) else cam.unproject_position(p)


## A circle lying on the ground.
func _ring(at: Vector3, radius: float, col: Color, w := 1.6) -> void:
	var pts := PackedVector2Array()
	for i in range(25):
		var a := TAU * i / 24.0
		var s = _screen(at + Vector3(cos(a) * radius, 0.08, sin(a) * radius))
		if s == null:
			return
		pts.append(s)
	draw_polyline(pts, Color(0, 0, 0, 0.45 * col.a), w + 2.4, true)
	draw_polyline(pts, col, w, true)


func _draw() -> void:
	if battle == null or not battle.ready_done or battle.camera_rig.cam == null or (battle.driver != null and battle.driver.active()):
		return
	var k: float = clampf(battle.camera_rig.distance / 70.0, 0.6, 3.0)
	for p in _pings:
		var f: float = p["left"] / PING_TIME
		var col: Color = p["colour"]
		_ring(p["point"], k * (0.9 + 1.6 * f), Color(col, minf(1.0, f * 1.6)), 2.5)
		for pr in p["pairs"]:
			if not is_instance_valid(pr[0]):
				continue
			_ring(pr[1], 0.5 * k if not pr[0].has_method("is_tank") else 1.6, Color(col, minf(1.0, f * 1.8)))
			var a = _screen(pr[0].global_position + Vector3(0, 0.3, 0))
			var b = _screen(pr[1])
			if a != null and b != null and (a as Vector2).distance_to(b) > 8.0:
				draw_dashed_line(a, b, Color(col, 0.75 * minf(1.0, f * 1.6)), 1.6, 6.0)
	_on_the_way(k)
	_fire_lines()
	_under_mouse()


## Where the selected are going, while they are on the way: a ring each, a line per squad.
func _on_the_way(k: float) -> void:
	if not _pings.is_empty():
		return
	var lined := {}
	for s in battle.selected:
		if not is_instance_valid(s) or not s.is_active():
			continue
		var end = null
		if not s.waypoints.is_empty():
			end = s.waypoints[s.waypoints.size() - 1]
		elif s.has_method("is_tank"):
			end = s.order_goal
		elif s.is_moving():
			end = s.path[s.path.size() - 1]
		if end == null:
			continue
		var tank: bool = s.has_method("is_tank")
		var g: Vector3 = battle.terrain.on_ground(end)
		var col := RED if not tank and s.move_mode == "assault" else AMBER
		_ring(g, 1.6 if tank else 0.42 * k, Color(col, 0.7), 1.4)
		var key = s if tank else s.squad_id
		if lined.has(key):
			continue
		lined[key] = true
		var a = _screen(s.global_position + Vector3(0, 0.3, 0))
		var b = _screen(g)
		if a != null and b != null and (a as Vector2).distance_to(b) > 20.0:
			draw_dashed_line(a, b, Color(col, 0.55), 1.4, 7.0)


func _fire_lines() -> void:
	var marked := {}
	for s in battle.selected:
		if not is_instance_valid(s) or not s.is_active():
			continue
		var t = s.target
		if t == null or not is_instance_valid(t) or not (t is Node3D) or not t.is_active() or not t.seen:
			continue
		var a = _screen(s.aim_point())
		var b = _screen(t.aim_point())
		if a == null or b == null:
			continue
		draw_line(a, b, Color(0, 0, 0, 0.30), 3.0, true)
		draw_line(a, b, Color(RED.lightened(0.15), 0.85 if s.focus_target == t else 0.6), 1.2, true)
		marked[t] = marked.get(t, false) or s.focus_target == t
	for t in marked.keys():
		if marked[t]:
			_brackets(t, RED)


func _brackets(t, col: Color) -> void:
	var c = _screen(t.aim_point())
	if c == null:
		return
	var r := clampf((26.0 if t.has_method("is_tank") else 11.0) * 70.0 / battle.camera_rig.distance, 9.0, 60.0)
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var q: Vector2 = c + Vector2(sx, sy) * r
			for w in [[5.0, Color(0, 0, 0, 0.55)], [2.4, col]]:
				draw_line(q, q - Vector2(sx * r * 0.45, 0), w[1], w[0])
				draw_line(q, q - Vector2(0, sy * r * 0.45), w[1], w[0])


func _under_mouse() -> void:
	if _now.is_empty() or _now.get("kind", "") == "":
		return
	var m := get_local_mouse_position()
	var col: Color = COLOURS.get(_now["kind"], INK)
	if _now.has("target") and is_instance_valid(_now["target"]):
		_brackets(_now["target"], RED)
	var note: String = _now.get("note", "")
	if not _now.get("done", false):
		note = L.t(note)
	if _now["kind"] == "grenade":
		var g = battle.mouse_ground(m)
		if g != null:
			var why: String = battle.grenade_problem(g)
			var ok: bool = why == ""
			_ring(battle.terrain.on_ground(g), 4.0, GREEN if ok else INK, 2.0)
			var who = battle.grenadier(g)
			if who != null:
				var a = _screen(who.aim_point())
				if a != null:
					draw_dashed_line(a, m, Color(GREEN, 0.8), 1.5, 7.0)
			if not ok:
				note = L.t(why)
				col = INK
	if note != "":
		draw_string_outline(_font, m + Vector2(24, 6), note, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 5, Color(0, 0, 0, 0.75))
		draw_string(_font, m + Vector2(24, 6), note, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)
