class_name CommandBar
extends Control
## The bottom of the battle screen. Always there: one thin card per squad and per tank, and the
## reinforcements button. Only while something is selected: who they are and the orders they can
## be given, each with its key written on it.
## Card: click selects, double click also brings the camera, Shift adds.
## Man in the list: click selects only him.

const CARD_H := 42.0
const GAP := 4.0
const EDGE := 10.0
const BTN := Vector2(64, 43)
const C_CARD := Color(0.055, 0.062, 0.072, 0.84)
const C_LINE := Color(1.0, 1.0, 1.0, 0.16)
const C_INK := Color(0.918, 0.910, 0.886)
const C_DIM := Color(0.60, 0.62, 0.65)
const C_SEL := Color(0.878, 0.569, 0.220)
const C_GOOD := Color(0.42, 0.74, 0.47)
const C_WARN := Color(0.95, 0.74, 0.30)
const C_BAD := Color(0.88, 0.36, 0.28)

## [id, label, key action, needs a point on the ground, what it does]
const ORDERS := [
	["attack", "ASSAULT", "order_assault", true, "Advance on a point in bounds: half of them fire while the others run"],
	["sprint", "RUN", "order_run", true, "Run there without stopping"],
	["tactical", "SNEAK", "order_sneak", true, "Go there slowly and crouched"],
	["defend", "DEFEND", "order_defend", true, "Go there and hold that position"],
	["retreat", "FALL BACK", "order_fall_back", true, "Run back to that point"],
	["grenade", "GRENADE", "grenade", true, "Throw a grenade there (a mortar fires on that point)"],
	["hold", "HOLD", "hold", false, "Stop and stay put, without looking for other cover"],
	["dig_now", "DIG IN", "dig", false, "Dig foxholes where they are; again to stop"],
	["stand", "STAND", "stand", false, "Everybody on his feet"],
	["crouch", "CROUCH", "crouch", false, "Everybody crouched"],
	["prone", "PRONE", "prone", false, "Everybody flat on the ground"],
	["auto_posture", "AUTO", "auto_posture", false, "Each man chooses his own posture"],
	["flag_up", "FLAG", "raise_flag", false, "One or two men lower the enemy flag at the nearest pole and raise ours; again to stop"],
]
const TANK_ORDERS := [
	["hold", "HOLD", "hold", false, "Stop and stay put"],
	["drive", "DRIVE", "drive_tank", false, "Drive this tank yourself"],
	["follow", "FOLLOW", "follow", false, "The camera follows it"],
]

var battle
var _sans: Font
var _mono: Font
var _hits: Array = []  # [Rect2, what to do (double: bool), tooltip]
var _units: Array = []  # what the strip shows: {kind, n, men / tank, ...}
var _acc := 1.0
var _blink := 0.0
## Where the top of the bar is now; messages and panels stay above it.
var top := 0.0


func _init(b) -> void:
	battle = b


func _ready() -> void:
	_sans = UiKit.sans()
	_mono = UiKit.mono()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	if battle == null or not battle.ready_done:
		return
	# Out of the way while driving a tank and while the sandbox is being laid out.
	visible = not (battle.driver != null and battle.driver.active()) and not (battle.sandbox_ctrl != null and battle.sandbox_ctrl.visible and get_tree().paused)
	if not visible:
		return
	delta /= maxf(Engine.time_scale, 0.01)
	_blink += delta
	_acc += delta
	if _acc >= 0.1:
		_acc = 0.0
		_collect()
		queue_redraw()


func refresh() -> void:
	_acc = 1.0


# ---------------------------------------------------------------- mouse

func _hit(p: Vector2) -> Variant:
	for i in range(_hits.size() - 1, -1, -1):
		if (_hits[i][0] as Rect2).has_point(p):
			return _hits[i]
	return null


func _has_point(p: Vector2) -> bool:
	return _hit(p) != null


func _get_tooltip(at: Vector2) -> String:
	var h = _hit(at)
	return str(h[2]) if h != null else ""


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		queue_redraw()
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var h = _hit(event.position)
			if h != null and h[1] is Callable:
				(h[1] as Callable).call(event.double_click)
				refresh()
		accept_event()


# ---------------------------------------------------------------- what there is to show

## What a squad is, from what its men carry.
static func icon_for(men: Array) -> String:
	var n := {}
	for s in men:
		var k: String = str(s.role)
		if s.has_method("is_mortar") and s.is_mortar():
			k = "mortar"
		elif s.is_atr():
			k = "at"
		n[k] = int(n.get(k, 0)) + 1
	if n.has("mortar"):
		return "mortar"
	if n.has("at"):
		return "at"
	if n.has("sniper") and men.size() <= 3:
		return "sniper"
	if int(n.get("medic", 0)) * 2 >= men.size():
		return "medic"
	if n.has("mg") and men.size() <= 5:
		return "nest"
	return "rifle"


func _collect() -> void:
	_units.clear()
	var team: int = battle.player_team
	var squads := {}
	for s in battle.soldiers:
		if is_instance_valid(s) and s.team == team and s.role != "crew":
			if not squads.has(s.squad_id):
				squads[s.squad_id] = []
			squads[s.squad_id].append(s)
	var count: int = battle.team_squads[team]
	for i in battle.control_groups.keys():
		var alive: Array = battle.control_groups[i].filter(func(u): return is_instance_valid(u) and u.is_active())
		if not alive.is_empty():
			_units.append({"kind": "group", "i": i, "key": i, "units": alive})
	_units.sort_custom(func(a, b): return a["i"] < b["i"])
	var taken: Array = _units.map(func(u): return u["i"])
	for sq in range(count):
		var men: Array = squads.get(sq, [])
		var up: Array = men.filter(func(s): return s.is_active())
		if up.is_empty() and not men.any(func(s): return s.is_down()):
			continue
		_units.append({"kind": "squad", "i": sq, "key": -1 if taken.has(sq) else sq, "men": men, "units": up})
	var k := 0
	for t in battle.tanks:
		if t.team != team:
			continue
		if t.is_active():
			var ti := count + k
			_units.append({"kind": "tank", "i": ti, "key": -1 if taken.has(ti) else ti, "tank": t, "units": [t]})
		k += 1


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	_hits.clear()
	var vs := get_viewport_rect().size
	if battle.sandbox_ctrl != null and battle.sandbox_ctrl.visible:
		vs.y -= 88.0  # above the sandbox's own bar
	_strip(vs)
	if not battle.autobattle and not battle.spectator:
		_reinforce_button(vs)
		var sel: Array = battle.selected.filter(func(u): return is_instance_valid(u) and u.is_active())
		if not sel.is_empty() and not battle.game_over:
			_selection(sel, vs)


func _text(p: Vector2, s: String, size: int, c: Color, width := -1.0, f: Font = null) -> void:
	draw_string(f if f != null else _sans, p, s, HORIZONTAL_ALIGNMENT_LEFT, width, size, c)


func _width(s: String, size: int, f: Font = null) -> float:
	return (f if f != null else _sans).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


func _hover(r: Rect2) -> bool:
	return r.has_point(get_local_mouse_position())


func _strip(vs: Vector2) -> void:
	top = vs.y - CARD_H - EDGE
	if _units.is_empty():
		return
	var room := vs.x - EDGE * 2.0
	var w := clampf((room - GAP * (_units.size() - 1)) / _units.size(), 46.0, 138.0)
	var x := EDGE
	for u in _units:
		var r := Rect2(x, top, w, CARD_H)
		_card(r, u)
		x += w + GAP


func _card(r: Rect2, u: Dictionary) -> void:
	var units: Array = u["units"]
	var sel: bool = not units.is_empty() and units.any(func(m): return is_instance_valid(m) and m.selected)
	var under_fire := false
	for m in units:
		if is_instance_valid(m) and "last_suppressed_time" in m and battle.sim_time - m.last_suppressed_time < 1.5:
			under_fire = true
			break
	draw_rect(r, Color(0.13, 0.115, 0.09, 0.92) if sel else (Color(0.10, 0.11, 0.125, 0.92) if _hover(r) else C_CARD))
	var line := C_SEL if sel else C_LINE
	if under_fire and fmod(_blink, 0.8) < 0.45:
		line = C_BAD
	draw_rect(r, line, false, 1.5 if sel or under_fire else 1.0)
	var narrow := r.size.x < 100.0
	var x := r.position.x + 6.0
	if int(u["key"]) >= 0 and int(u["key"]) < 9:
		_text(Vector2(x, r.position.y + 16), str(int(u["key"]) + 1), 13, C_SEL if sel else C_DIM, -1, _mono)
		x += 12.0
	var name_w := r.end.x - x - 6.0
	var tip := ""
	match str(u["kind"]):
		"group":
			_text(Vector2(x, r.position.y + 16), L.t("GROUP"), 11, C_INK, name_w)
			_text(Vector2(r.position.x + 6, r.position.y + 34), str(units.size()), 12, C_INK, -1, _mono)
			tip = L.tf("Your group %d (Ctrl + %d replaces it)", [int(u["i"]) + 1, int(u["i"]) + 1])
		"squad":
			var men: Array = u["men"]
			var full: String = L.w(battle.squad_name(battle.player_team, int(u["i"])))
			icon(icon_for(men), Rect2(x, r.position.y + 5, 18, 14), C_INK)
			if not narrow:
				_text(Vector2(x + 23, r.position.y + 16), full, 12, C_INK, name_w - 23)
			_men_dots(r, men)
			var st := _squad_state(units)
			tip = "%s: %d / %d, %s" % [full, units.size(), men.size(), L.w(st[0])]
			var mor := 0.0
			for s in units:
				mor += s.morale
			mor = mor / maxf(1.0, units.size()) / 100.0
			var mb := Rect2(r.position.x + 6, r.end.y - 5, r.size.x - 12, 2)
			draw_rect(mb, Color(1, 1, 1, 0.12))
			draw_rect(Rect2(mb.position, Vector2(mb.size.x * clampf(mor, 0.0, 1.0), 2)), C_GOOD if mor > 0.55 else (C_WARN if mor > 0.3 else C_BAD))
			if not narrow:
				_state_mark(Vector2(r.end.x - 11, r.position.y + 28), st)
		"tank":
			var t = u["tank"]
			icon("med_tank", Rect2(x, r.position.y + 5, 20, 14), C_INK)
			if not narrow:
				_text(Vector2(x + 25, r.position.y + 16), str(t.short_name), 12, C_INK, name_w - 25)
			var cx := r.position.x + 9.0
			for c in t.crew:
				var cc := C_INK
				if not c["alive"]:
					cc = Color(0.30, 0.31, 0.33)
				elif c["out"]:
					cc = C_DIM
				elif float(c["health"]) < 60.0:
					cc = C_WARN
				draw_rect(Rect2(cx - 2.5, r.position.y + 25, 5, 5), cc)
				cx += 8.0
			var trouble: bool = t.status_text() != "" and (t.on_fire or t.track_broken[0] or t.track_broken[1] or t.gun_state == 2 or t.module_state("engine") == 2)
			if trouble:
				_text(Vector2(r.end.x - 12, r.position.y + 32), "!", 14, C_BAD, -1, _mono)
			elif not narrow:
				var am := str(int(t.ammo.get("AP", 0)) + int(t.ammo.get("HE", 0)))
				_text(Vector2(r.end.x - 8 - _width(am, 11, _mono), r.position.y + 32), am, 11, C_DIM, -1, _mono)
			tip = "%s: %s" % [t.display_name, L.parts(t.status_text(), ", ")]
	var i: int = u["i"]
	var kind: String = u["kind"]
	_hits.append([r, func(dbl: bool):
		var live: Array = units.filter(func(m): return is_instance_valid(m) and m.is_active())
		if live.is_empty():
			return
		if battle.autobattle:
			battle.look_at_units(live)
			return
		if dbl:
			battle.look_at_units(live)
		else:
			battle._select(live, Input.is_key_pressed(KEY_SHIFT))
			battle.sound.answer("select", live)
			battle._last_number = i if kind != "tank" else -1, tip])


func _men_dots(r: Rect2, men: Array) -> void:
	var x := r.position.x + 9.0
	var step := minf(7.0, (r.size.x - 30.0) / maxf(1.0, men.size() - 1))
	for s in men:
		var c := C_INK
		if s.is_down():
			c = C_BAD
		elif not s.is_active():
			c = Color(0.28, 0.29, 0.31)
		elif s.is_pinned():
			c = C_WARN
		draw_rect(Rect2(x - 1.75, r.position.y + 23, 3.5, 9), c)
		x += step


## [word, symbol, colour]: what most of the squad is doing.
func _squad_state(men: Array) -> Array:
	var n := {"pinned": 0, "moving": 0, "fighting": 0, "cover": 0, "digging": 0, "flag": 0}
	for s in men:
		if s.is_pinned():
			n["pinned"] += 1
		if s.is_moving():
			n["moving"] += 1
		if s.target != null:
			n["fighting"] += 1
		if s.digging:
			n["digging"] += 1
		if s.flag_job != null:
			n["flag"] += 1
		if s.current_cover() != null:
			n["cover"] += 1
	var all := men.size()
	if n["flag"] > 0 and n["pinned"] * 2 < all:
		return ["at the flag", "flag", C_GOOD]
	if n["pinned"] * 2 >= all and all > 0:
		return ["pinned", "pinned", C_WARN]
	if n["moving"] * 2 >= all and all > 0:
		return ["moving", "move", C_INK]
	if n["fighting"] > 0:
		return ["fighting", "fight", C_BAD]
	if n["digging"] > 0:
		return ["digging in", "dig", C_DIM]
	if n["cover"] * 2 >= all and all > 0:
		return ["in cover", "cover", C_GOOD]
	return ["waiting", "", C_DIM]


func _state_mark(p: Vector2, st: Array) -> void:
	if st[1] != "":
		OrderCursor.glyph(self, st[1], p, 5.5, st[2])


func icon(id: String, r: Rect2, c: Color) -> void:
	var m := r.get_center()
	match id:
		"med_tank":
			draw_rect(Rect2(r.position.x, m.y - 1, r.size.x * 0.8, r.size.y * 0.45), c)
			draw_rect(Rect2(r.position.x + r.size.x * 0.18, m.y - r.size.y * 0.42, r.size.x * 0.38, r.size.y * 0.36), c)
			draw_line(Vector2(m.x, m.y - r.size.y * 0.25), Vector2(r.end.x, m.y - r.size.y * 0.25), c, 1.5)
		"mortar":
			draw_line(Vector2(m.x - 5, r.end.y - 1), Vector2(m.x + 4, r.position.y), c, 3.0)
			draw_line(Vector2(m.x + 1, m.y), Vector2(m.x + 6, r.end.y - 1), c, 1.3)
		"at":
			draw_polyline(PackedVector2Array([Vector2(m.x - 8, r.end.y - 1), Vector2(m.x, r.position.y + 1), Vector2(m.x + 8, r.end.y - 1)]), c, 1.6)
		"nest":
			draw_line(Vector2(m.x - 8, m.y - 1), Vector2(m.x + 9, m.y - 1), c, 2.2)
			draw_line(Vector2(m.x + 3, m.y), Vector2(m.x, r.end.y), c, 1.3)
			draw_line(Vector2(m.x + 3, m.y), Vector2(m.x + 6, r.end.y), c, 1.3)
		"sniper":
			draw_arc(m, 5.5, 0, TAU, 18, c, 1.3)
			draw_line(m - Vector2(8, 0), m + Vector2(8, 0), c, 1.0)
			draw_line(m - Vector2(0, 7), m + Vector2(0, 7), c, 1.0)
		"medic":
			draw_rect(Rect2(m.x - 1.8, m.y - 6, 3.6, 12), c)
			draw_rect(Rect2(m.x - 6, m.y - 1.8, 12, 3.6), c)
		_:
			draw_line(Vector2(m.x - 8, m.y + 5), Vector2(m.x + 8, m.y - 5), c, 1.6)
			draw_line(Vector2(m.x - 8, m.y - 5), Vector2(m.x + 8, m.y + 5), c, 1.6)


func _reinforce_button(vs: Vector2) -> void:
	var hud: DioramaHud = battle.hud.diorama_hud
	if hud == null or battle.game_over or (battle.army() == null and battle.support == null):
		return
	var troops: bool = battle.army() != null
	var txt := L.t("REINFORCEMENTS") if troops else L.t("FIRE SUPPORT")
	var act := "reinforce" if troops else "support"
	var pts := str(int(battle.army().cp[battle.player_team] if troops else battle.support.points(battle.player_team)))
	var w := 54.0 + _width(txt, 12) + _width(pts, 13, _mono)
	var r := Rect2(vs.x - EDGE - w, top - 34.0 - GAP, w, 34.0)
	var open: bool = hud.build_open()
	draw_rect(r, Color(0.13, 0.115, 0.09, 0.92) if open or _hover(r) else C_CARD)
	draw_rect(r, C_SEL if open else C_LINE, false, 1.0)
	_keycap(Vector2(r.position.x + 8, r.position.y + 9), Settings.key_name(act))
	_text(Vector2(r.position.x + 32, r.position.y + 22), txt, 12, C_INK)
	_text(Vector2(r.end.x - 9 - _width(pts, 13, _mono), r.position.y + 22), pts, 13, C_SEL, -1, _mono)
	_hits.append([r, func(_d): hud.toggle_build(0 if troops else 2), L.t("Call for troops, tanks, artillery and smoke")])


func _keycap(p: Vector2, k: String) -> void:
	k = k.to_upper()
	var w := maxf(15.0, _width(k, 10, _mono) + 7.0)
	draw_rect(Rect2(p, Vector2(w, 15)), Color(0.918, 0.910, 0.886, 0.92))
	_text(p + Vector2((w - _width(k, 10, _mono)) * 0.5, 11.5), k, 10, Color(0.08, 0.08, 0.09), -1, _mono)


# ---------------------------------------------------------------- the selection

func _selection(sel: Array, vs: Vector2) -> void:
	var men: Array = sel.filter(func(u): return not u.has_method("is_tank"))
	var veh: Array = sel.filter(func(u): return u.has_method("is_tank"))
	var orders: Array = ORDERS if not men.is_empty() else TANK_ORDERS
	if not men.is_empty() and (battle.capture == null or not battle.capture.flags.any(func(f): return not f.locked)):
		orders = ORDERS.filter(func(o): return o[0] != "flag_up")  # no flag to raise in this battle
	var cols := ceili(orders.size() / 2.0) if not men.is_empty() else 3
	var rows := ceili(float(orders.size()) / cols)
	var h := 2 * BTN.y + GAP
	var y := top - h - GAP * 2.0
	var info := Rect2(EDGE, y, 0, h)
	info.size.x = _info(info, men, veh)
	var ox := info.end.x + GAP * 2.0
	var oy := y + h - rows * BTN.y - (rows - 1) * GAP
	for i in range(orders.size()):
		_order_button(Rect2(Vector2(ox + (i % cols) * (BTN.x + GAP), oy + (i / cols) * (BTN.y + GAP)), BTN), orders[i], men, veh)


## Is this one already in force for everybody?
func _on(id: String, men: Array, veh: Array) -> bool:
	var all := men + veh
	match id:
		"hold": return all.all(func(u): return u.hold_position)
		"dig_now": return men.all(func(u): return u.digging)
		"flag_up": return men.any(func(u): return u.flag_job != null)
		"stand": return men.all(func(u): return u.forced_posture == 0)
		"crouch": return men.all(func(u): return u.forced_posture == 1)
		"prone": return men.all(func(u): return u.forced_posture == 2)
		"auto_posture": return men.all(func(u): return u.forced_posture < 0)
		"follow": return veh.has(battle.camera_rig.follow)
	return false


func _order_button(r: Rect2, o: Array, men: Array, veh: Array) -> void:
	var armed: bool = battle.armed_order == o[0]
	var on := _on(o[0], men, veh)
	var off: bool = o[0] == "grenade" and not men.any(func(s): return s.grenades > 0 or s.is_mortar())
	draw_rect(r, C_SEL if armed else (Color(0.19, 0.17, 0.13, 0.94) if _hover(r) else C_CARD))
	draw_rect(r, C_SEL if on or armed else C_LINE, false, 1.5 if on else 1.0)
	var ink := Color(0.07, 0.07, 0.08) if armed else (C_INK if not off else Color(0.42, 0.43, 0.45))
	OrderCursor.glyph(self, o[0], Vector2(r.position.x + r.size.x - 17, r.position.y + 14), 8.0, ink)
	_keycap(r.position + Vector2(4, 4), Settings.key_name(o[2]))
	var label := L.t(o[1])
	var fs := 11
	_text(Vector2(r.position.x + (r.size.x - minf(_width(label, fs), r.size.x - 4)) * 0.5, r.end.y - 5), label, fs, ink, r.size.x - 4)
	var tip := "%s (%s)\n%s" % [label, Settings.key_name(o[2]).to_upper(), L.t(o[4])]
	if o[3]:
		tip += "\n" + L.t("Then click the place. Right click cancels.")
	_hits.append([r, func(_d): battle.give_order(o[0]), tip])


## Who is selected. Returns the width it took.
func _info(r: Rect2, men: Array, veh: Array) -> float:
	var squads := {}
	for s in men:
		squads[s.squad_id] = true
	if men.size() == 1 and veh.is_empty():
		return _info_man(r, men[0])
	if men.is_empty() and veh.size() == 1:
		return _info_tank(r, veh[0])
	if squads.size() == 1 and veh.is_empty():
		return _info_squad(r, men)
	r.size.x = 170.0
	_panel(r)
	_text(r.position + Vector2(10, 20), L.t("SEVERAL UNITS"), 13, C_INK)
	_text(r.position + Vector2(10, 42), L.tf("%d men in %d squads", [men.size(), squads.size()]), 12, C_DIM)
	if not veh.is_empty():
		_text(r.position + Vector2(10, 60), L.tf("%d tanks", [veh.size()]), 12, C_DIM)
	return r.size.x


func _panel(r: Rect2) -> void:
	draw_rect(r, C_CARD)
	draw_rect(r, C_LINE, false, 1.0)
	_hits.append([r, null, ""])


func _info_squad(r: Rect2, men: Array) -> float:
	var sq: int = men[0].squad_id
	var all: Array = battle.soldiers.filter(func(s): return is_instance_valid(s) and s.team == battle.player_team and s.squad_id == sq and s.role != "crew" and (s.is_active() or s.is_down()))
	var cols := clampi(ceili(all.size() / 5.0), 1, 3)
	var cw := 172.0
	r.size.x = maxf(cols * cw + 12.0, 180.0)
	_panel(r)
	_text(r.position + Vector2(8, 15), L.w(battle.squad_name(battle.player_team, sq)).to_upper(), 12, C_INK, r.size.x - 90)
	var st := _squad_state(men)
	var word := L.w(st[0]).to_upper()
	_text(Vector2(r.end.x - 8 - _width(word, 11), r.position.y + 15), word, 11, st[2])
	for i in range(mini(all.size(), cols * 5)):
		var s = all[i]
		var c := Rect2(r.position.x + 6 + (i / 5) * cw, r.position.y + 21 + (i % 5) * 13.4, cw - 4, 13.4)
		if _hover(c):
			draw_rect(c, Color(1, 1, 1, 0.09))
		var parts: PackedStringArray = str(s.display_name).split(" ", false)
		var ink := C_INK if s.is_active() else C_BAD
		if s.is_active() and s.selected and men.size() < all.size():
			ink = C_SEL
		_text(c.position + Vector2(2, 10), parts[parts.size() - 1], 11, ink, 76)
		var weapon := str(s.weapon.get("name", ""))
		_text(c.position + Vector2(80, 10), weapon, 10, C_DIM, 56)
		var hp := clampf(s.health / 100.0, 0.0, 1.0)
		draw_rect(Rect2(c.position + Vector2(139, 5), Vector2(16, 3)), Color(1, 1, 1, 0.13))
		draw_rect(Rect2(c.position + Vector2(139, 5), Vector2(16 * hp, 3)), C_GOOD if hp > 0.6 else (C_WARN if hp > 0.3 else C_BAD))
		var mark: Dictionary = SoldierHeadTags.trouble(s)
		if not mark.is_empty():
			SoldierHeadTags.draw_mark(self, c.position + Vector2(162, 6.5), 4.5, mark, 1.0, false)
		_hits.append([c, func(dbl: bool):
			if is_instance_valid(s) and s.is_active():
				battle._select([s], Input.is_key_pressed(KEY_SHIFT))
			if dbl and is_instance_valid(s):
				battle.look_at_units([s]), "%s, %s\n%s %d/%d   %s" % [s.display_name, L.w(s.role), weapon, s.ammo_mag, s.ammo_reserve, L.sentence(s.status_text())]])
	return r.size.x


func _bar(p: Vector2, label: String, f: float, good_high := true) -> void:
	_text(p + Vector2(0, 8), label, 10, C_DIM)
	var b := Rect2(p + Vector2(74, 2), Vector2(80, 5))
	draw_rect(b, Color(1, 1, 1, 0.13))
	f = clampf(f, 0.0, 1.0)
	var q := f if good_high else 1.0 - f
	draw_rect(Rect2(b.position, Vector2(b.size.x * f, b.size.y)), C_GOOD if q > 0.55 else (C_WARN if q > 0.3 else C_BAD))


func _info_man(r: Rect2, s) -> float:
	r.size.x = 330.0
	_panel(r)
	_text(r.position + Vector2(8, 16), s.display_name, 13, C_INK, 200)
	var st := L.sentence(s.status_text())
	_text(Vector2(r.end.x - 8 - _width(st, 11), r.position.y + 15), st, 11, C_SEL)
	_text(r.position + Vector2(8, 34), "%s, %s" % [L.w(s.role), battle.squad_name(battle.player_team, s.squad_id)], 11, C_DIM, 150)
	_text(r.position + Vector2(8, 52), str(s.weapon.get("name", "")), 12, C_INK, 150)
	_text(r.position + Vector2(8, 70), L.tf("%d in the gun, %d left   %d grenades", [s.ammo_mag, s.ammo_reserve, s.grenades]), 10, C_DIM, 155)
	_bar(r.position + Vector2(168, 27), L.t("Health"), s.health / 100.0)
	_bar(r.position + Vector2(168, 43), L.t("Morale"), s.morale / 100.0)
	_bar(r.position + Vector2(168, 59), L.t("Suppression"), s.suppression / 100.0, false)
	return r.size.x


func _info_tank(r: Rect2, t) -> float:
	r.size.x = 330.0
	_panel(r)
	_text(r.position + Vector2(8, 16), "%s   %s" % [t.display_name, t.def["name"]], 12, C_INK, 314)
	var y := 32.0
	for c in t.crew.slice(0, 5):
		var ink := C_INK
		var word := "%d%%" % int(c["health"])
		if not c["alive"]:
			ink = C_BAD
			word = L.t("KIA")
		elif c["out"]:
			ink = C_DIM
			word = L.t("bailed out")
		_text(r.position + Vector2(8, y), L.w(str(c["title"]).to_lower()), 10, ink, 100)
		_text(r.position + Vector2(112, y), word, 10, ink, 50, _mono)
		y += 11.5
	_text(r.position + Vector2(172, 34), "AP %d   HE %d" % [t.ammo.get("AP", 0), t.ammo.get("HE", 0)], 12, C_INK, 150, _mono)
	var status: String = L.parts(t.status_text(), ", ")
	draw_multiline_string(_sans, r.position + Vector2(172, 52), status, HORIZONTAL_ALIGNMENT_LEFT, 150, 10, 3, C_WARN if t.on_fire or t.gun_state > 0 else C_DIM)
	return r.size.x
