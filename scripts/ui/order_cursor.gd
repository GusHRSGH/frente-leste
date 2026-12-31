class_name OrderCursor
extends Control
## What the next click will do, shown under the mouse, and what the last order did.
## - The pointer changes with the target: move, attack, enter a house, take cover, grenade...
## - An order given: a ring on every man's place and a line from him to it, until they set off.
## - Line of fire of the selected men, and brackets round the enemy under the mouse.

const TacticalIcons = preload("res://scripts/ui/tactical_icons.gd")
const INK := Color(0.93, 0.92, 0.89)
const AMBER := Color(0.94, 0.63, 0.25)
const RED := Color(0.95, 0.30, 0.22)
const GREEN := Color(0.40, 0.80, 0.50)
const BLUE := Color(0.45, 0.72, 0.98)
const COLOURS := {"move": AMBER, "attack": RED, "aim": RED, "sprint": AMBER, "tactical": INK, "defend": BLUE, "retreat": Color(0.78, 0.62, 0.92),
	"grenade": RED, "dig": Color(0.84, 0.67, 0.44), "occupy": GREEN, "flag": GREEN, "cover": GREEN, "auto_cover": AMBER, "rescue": GREEN, "resupply": AMBER,
	"mine_at": AMBER, "mine_ap": RED, "sandbags": Color(0.84, 0.72, 0.46), "supply": GREEN, "satchel": RED, "repair": GREEN, "flare": Color(0.98, 0.88, 0.46),
	"board": GREEN, "unload": AMBER, "tow": BLUE, "unhook": AMBER, "crew_gun": GREEN, "no": Color(0.70, 0.70, 0.70)}
const NOTE := {"attack": "ASSAULT", "sprint": "RUN", "tactical": "SNEAK", "defend": "DEFEND", "retreat": "FALL BACK", "grenade": "GRENADE",
	"mine_at": "PLANT AT MINE", "mine_ap": "PLANT AP MINE", "sandbags": "BUILD SANDBAGS", "supply": "DROP AMMO CRATE", "satchel": "PLANT SATCHEL", "flare": "FIRE FLARE"}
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
	if armed == "barrage":
		return {"kind": "aim", "note": "BARRAGE TARGET"}
	if enemy != null and (armed == "" or armed == "attack"):
		return {"kind": "aim", "target": enemy, "note": "ATTACK"}
	var fl = battle.flag_under(pos) if armed == "" else null
	if fl != null:
		if battle.capture.charges():
			return {"kind": "flag", "note": L.t("SET THE CHARGES  (up to 2 men)")}
		return {"kind": "flag", "note": L.tf("RAISE FLAG %s  (up to 2 men)", [fl.letter])}
	var on_foot: bool = battle.selected.any(func(u): return is_instance_valid(u) and not u.has_method("is_tank") and not u.has_method("is_field_gun"))
	if on_foot and armed == "":
		if battle.selected.any(func(u): return is_instance_valid(u) and not u.has_method("is_tank") and not u.has_method("is_field_gun") and u.role == "engineer"):
			var dmg_tk = battle.damaged_ally_tank_at(pos)
			if dmg_tk != null:
				return {"kind": "repair", "target": dmg_tk, "note": "REPAIR " + String(dmg_tk.display_name).to_upper(), "done": true}
		var crew_fg = battle.unmanned_gun_at(pos)
		if crew_fg != null:
			return {"kind": "crew_gun", "target": crew_fg, "note": "CREW " + String(crew_fg.short_name).to_upper(), "done": true}
		var board_tk = battle.boardable_ally_tank_at(pos)
		if board_tk != null:
			return {"kind": "board", "target": board_tk, "note": "BOARD %s (%d/%d)" % [String(board_tk.short_name).to_upper(), board_tk.passengers.size(), board_tk.transport_capacity()], "done": true}
		var downed = battle.downed_friend_at(pos)
		if downed != null:
			return {"kind": "rescue", "target": downed, "note": "RESCUE " + String(downed.display_name).to_upper(), "done": true}
		var body = battle.lootable_body_at(pos)
		if body != null:
			return {"kind": "resupply", "target": body, "note": "RESUPPLY / LOOT", "done": true}
	elif not on_foot and armed == "":
		for u in battle.selected:
			if is_instance_valid(u) and u.has_method("is_tank") and u.can_tow():
				var tfg = battle.towable_gun_at(pos, u)
				if tfg != null:
					return {"kind": "tow", "target": tfg, "note": "TOW " + String(tfg.short_name).to_upper(), "done": true}
	var g = battle.mouse_ground(pos)
	if g == null:
		return {"kind": "no"}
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
		or (battle.driver != null and battle.driver.active()) or (battle.soldier_driver != null and battle.soldier_driver.active()) or (battle.radial_menu != null and battle.radial_menu.is_open) \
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


## The pointers, drawn once each as crisp 40x40 vector icons.
static func pointer(kind: String) -> ImageTexture:
	if _cursors.has(kind):
		return _cursors[kind]
	var col: Color = COLOURS.get(kind, AMBER)
	var tex: ImageTexture = TacticalIcons.pointer(kind, col)
	if tex != null:
		_cursors[kind] = tex
	return tex


## Clean military-tactical SVG icons for buttons, cards and status marks.
static func glyph(on: CanvasItem, kind: String, c: Vector2, r: float, col: Color, shadow := true) -> void:
	if TacticalIcons.draw(on, kind, c, r, col, shadow):
		return
	on.draw_circle(c, maxf(2.0, r * 0.45), col)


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
	if battle == null or not battle.ready_done or battle.camera_rig.cam == null or (battle.driver != null and battle.driver.active()) or (battle.soldier_driver != null and battle.soldier_driver.active()):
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
	_on_the_way(k)
	_fire_lines()
	_under_mouse()


## Where the selected are going, while they are on the way: destination rings + numbered
## Shift+RMB chained waypoint badges (1, 2, 3...) connected by dashed amber lines.
func _on_the_way(k: float) -> void:
	var shown_chains := {}
	for s in battle.selected:
		if not is_instance_valid(s) or not s.is_active():
			continue
		var tank: bool = s.has_method("is_tank")
		var col := RED if not tank and s.move_mode == "assault" else AMBER
		# Numbered chained Shift+RMB waypoints (one crisp numbered chain per squad + each tank)
		if not s.waypoints.is_empty():
			var chain_key = s if tank else s.squad_id
			if not shown_chains.has(chain_key):
				shown_chains[chain_key] = true
				var chain: Array[Vector3] = []
				var leg0 = s.order_goal if tank else (s.path[s.path.size() - 1] if s.is_moving() else (battle.order_plan[s]["pos"] if battle.order_plan.has(s) else null))
				if leg0 != null:
					chain.append(battle.terrain.on_ground(leg0))
				for wp in s.waypoints:
					chain.append(battle.terrain.on_ground(wp))
				var prev_scr = _screen(battle.terrain.on_ground(s.global_position) + Vector3(0.0, 0.12, 0.0))
				for idx in range(chain.size()):
					var wpt: Vector3 = chain[idx]
					_ring(wpt, 1.55 if tank else 0.58 * k, Color(col, 0.88), 1.8)
					var cur_scr = _screen(wpt + Vector3(0.0, 0.15, 0.0))
					if prev_scr != null and cur_scr != null:
						draw_dashed_line(prev_scr, cur_scr, Color(0, 0, 0, 0.45), 3.2, 8.0)
						draw_dashed_line(prev_scr, cur_scr, Color(col, 0.85), 1.6, 8.0)
					if cur_scr != null:
						var badge_pos: Vector2 = (cur_scr as Vector2) + Vector2(0.0, -14.0)
						draw_circle(badge_pos, 9.5, Color(0.06, 0.07, 0.08, 0.90))
						draw_arc(badge_pos, 9.5, 0.0, TAU, 20, Color(col, 0.95), 1.6, true)
						var num_s := str(idx + 1)
						var tw := _font.get_string_size(num_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
						draw_string(_font, badge_pos + Vector2(-tw * 0.5, 4.0), num_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, INK)
					prev_scr = cur_scr
			continue
		if not _pings.is_empty():
			continue
		var end = null
		if tank or s.has_method("is_field_gun"):
			if Settings.game.get("move_ghosts", true):
				continue  # its ghost stands there
			end = s.order_goal
		elif s.is_moving():
			end = s.path[s.path.size() - 1]
		if end == null:
			continue
		var g: Vector3 = battle.terrain.on_ground(end)
		_ring(g, 1.6 if tank else 0.42 * k, Color(col, 0.7), 1.4)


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
		_brackets(_now["target"], col)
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
