class_name CommandBar
extends Control
## The bottom of the battle screen. Always there: one thin card per squad and per tank, and the
## reinforcements button. Only while something is selected: who they are and the orders they can
## be given, each with its key written on it.
## Card: click selects, double click also brings the camera, Shift adds.
## Man in the list: click selects only him.

const TacticalIcons = preload("res://scripts/ui/tactical_icons.gd")

const CARD_H := 72.0
const GAP := 5.0
const FACE_W := 60.0
const TANK_W := 66.0
const TANK_H := 25.0
const EDGE := 10.0
const BTN := Vector2(68, 46)
const C_CARD := Color(0.056, 0.068, 0.080, 0.92)
const C_LINE := Color(1.0, 1.0, 1.0, 0.14)
const C_INK := Color(0.935, 0.922, 0.892)
const C_DIM := Color(0.62, 0.64, 0.67)
const C_SEL := Color(0.90, 0.60, 0.24)
const C_GOOD := Color(0.42, 0.78, 0.50)
const C_WARN := Color(0.95, 0.74, 0.30)
const C_BAD := Color(0.90, 0.36, 0.28)

## [id, label, key action, needs a point on the ground, what it does]
const ORDERS := [
	["attack", "ASSAULT", "order_assault", true, "Advance on a point in bounds: half of them fire while the others run"],
	["sprint", "RUN", "order_run", true, "Run there without stopping"],
	["tactical", "SNEAK", "order_sneak", true, "Go there at a careful walk, stooping when the enemy is near"],
	["defend", "DEFEND", "order_defend", true, "Go there and hold that position"],
	["retreat", "FALL BACK", "order_fall_back", true, "Run back to that point"],
	["grenade", "GRENADE", "grenade", true, "Throw a grenade there (a mortar fires on that point)"],
	["smoke", "SMOKE", "", true, "Throw a hand smoke grenade to screen movement or rescue"],
	["roe", "FIRE FREE", "", false, "Cycle Rules of Engagement: Fire Free / Return Fire / Hold Fire"],
	["rejoin", "REJOIN", "", false, "Regroup detached soldier(s) back onto their squad leader"],
	["hold", "HOLD", "hold", false, "Stop and stay put, without looking for other cover"],
	["dig_now", "DIG IN", "dig", false, "Dig foxholes where they are; again to stop"],
	["stand", "STAND", "stand", false, "Everybody on his feet"],
	["crouch", "CROUCH", "crouch", false, "Everybody crouched"],
	["prone", "PRONE", "prone", false, "Everybody flat on the ground"],
	["auto_posture", "AUTO", "auto_posture", false, "Each man chooses his own posture"],
	["flag_up", "FLAG", "raise_flag", false, "One or two men lower the enemy flag at the nearest pole and raise ours; again to stop"],
	["follow", "FOLLOW", "follow", false, "The camera goes down behind them and stays with them; again to stop"],
	["kit", "KIT", "inventory", false, "What this man wears and carries, and what lies within his reach"],
]
const ENG_ORDERS := [
	["mine_at", "AT MINE", "", true, "Plant an anti-tank mine (Tellermine / TM-35) that blows enemy tank tracks"],
	["mine_ap", "AP MINE", "", true, "Plant an anti-personnel mine against enemy infantry"],
	["sandbags", "SANDBAGS", "", true, "Build a physical sandbag barricade providing real cover"],
	["supply", "SUPPLY", "", true, "Deploy a field ammo crate refilling nearby troops"],
	["satchel", "SATCHEL", "", true, "Place a 3 kg demolition charge to breach walls and houses"],
	["repair", "REPAIR", "", false, "Send an engineer to repair the nearest damaged allied tank"],
]
const FLARE_ORDER := ["flare", "FLARE", "", true, "Fire an illumination parachute flare to light up the battlefield"]
const UNLOAD_ORDER := ["unload", "UNLOAD", "", false, "Disembark all infantry passengers from this vehicle (U)"]
const UNHOOK_ORDER := ["unhook", "UNHOOK", "", false, "Unhook and deploy the towed field gun"]
const BARRAGE_ORDER := ["barrage", "BARRAGE", "", true, "Fire indirect rocket salvo or mortar barrage on target area"]
const TANK_ORDERS := [
	["hold", "HOLD", "hold", false, "Stop and stay put"],
	["roe", "FIRE FREE", "", false, "Cycle Rules of Engagement: Fire Free / Return Fire / Hold Fire"],
	["smoke_pop", "SMOKE", "", false, "Pop defensive hull smoke canisters to screen a reverse withdrawal"],
	["drive", "DRIVE", "drive_tank", false, "Drive this tank yourself"],
	["follow", "FOLLOW", "follow", false, "The camera goes down behind them and stays with them; again to stop"],
]
const GUN_ORDERS := [
	["hold", "HOLD", "hold", false, "Hold emplacement"],
	["roe", "FIRE FREE", "", false, "Cycle Rules of Engagement: Fire Free / Return Fire / Hold Fire"],
	["follow", "FOLLOW", "follow", false, "The camera goes down behind this gun; again to stop"],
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
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	if battle == null or not battle.ready_done:
		return
	# Out of the way while driving a tank, directly controlling a soldier, or laying out sandbox.
	var direct: bool = (battle.driver != null and battle.driver.active()) or (battle.soldier_driver != null and battle.soldier_driver.active())
	visible = not direct and not (battle.sandbox_ctrl != null and battle.sandbox_ctrl.visible and get_tree().paused)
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


## What the thing under the mouse is or does, written above the bar: the engine's own tooltip would open at the
## mouse and cover the cards next to it.
func _draw_tip(vs: Vector2, at: Vector2) -> void:
	var h = _hit(at)
	if h == null or str(h[2]) == "":
		return
	var r: Rect2 = h[0]
	var t := L.sentence(str(h[2]))
	var ts := _sans.get_multiline_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, 300.0, 13)
	var b := Rect2(clampf(r.position.x, EDGE, maxf(EDGE, vs.x - EDGE - ts.x - 20.0)), r.position.y - ts.y - 18.0, ts.x + 20.0, ts.y + 12.0)
	for o in _hits:  # and above whatever stands over it
		if (o[0] as Rect2).position.y < r.position.y and (o[0] as Rect2).position.x < b.end.x and (o[0] as Rect2).end.x > b.position.x:
			b.position.y = minf(b.position.y, (o[0] as Rect2).position.y - ts.y - 18.0)
	draw_rect(b, Color(0.055, 0.062, 0.072, 0.95))
	draw_rect(b, C_LINE, false, 1.0)
	draw_multiline_string(_sans, b.position + Vector2(10, 6 + _sans.get_ascent(13)), t, HORIZONTAL_ALIGNMENT_LEFT, 300.0, 13, -1, C_INK)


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

func _collect() -> void:
	_units.clear()
	var team: int = battle.player_team
	var squads := {}
	for s in battle.soldiers:
		if is_instance_valid(s) and s.team == team and s.cmdr == 0 and s.role != "crew":
			if not squads.has(s.squad_id):
				squads[s.squad_id] = []
			squads[s.squad_id].append(s)
	var mine: Array = battle.my_squads()
	var count := mine.size()
	for i in battle.control_groups.keys():
		var alive: Array = battle.control_groups[i].filter(func(u): return is_instance_valid(u) and u.is_active())
		if not alive.is_empty():
			_units.append({"kind": "group", "i": i, "key": i, "units": alive})
	_units.sort_custom(func(a, b): return a["i"] < b["i"])
	var taken: Array = _units.map(func(u): return u["i"])
	for n in range(count):
		var sq: int = mine[n]
		var men: Array = squads.get(sq, [])
		var up: Array = men.filter(func(s): return s.is_active())
		if up.is_empty() and not men.any(func(s): return s.is_down()):
			continue
		_units.append({"kind": "squad", "i": n, "sq": sq, "key": -1 if taken.has(n) else n, "men": men, "units": up})
	var k := 0
	for t in battle.tanks:
		if t.team != team or t.cmdr != 0:
			continue
		if t.is_active():
			var ti := count + k
			_units.append({"kind": "tank", "i": ti, "key": -1 if taken.has(ti) else ti, "tank": t, "units": [t]})
		k += 1
	for fg in battle.field_guns:
		if is_instance_valid(fg) and fg.team == team and fg.cmdr == 0 and fg.is_active():
			var gi := count + k
			_units.append({"kind": "gun", "i": gi, "key": -1 if taken.has(gi) else gi, "gun": fg, "units": [fg]})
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
	_draw_tip(vs, get_local_mouse_position())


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
	var w := clampf((room - GAP * (_units.size() - 1)) / _units.size(), 48.0, 182.0)
	var x := EDGE
	for u in _units:
		var r := Rect2(x, top, w, CARD_H)
		_card(r, u)
		x += w + GAP


func _compact_card_name(raw: String, max_w: float, fs: int) -> String:
	if _width(raw, fs) <= max_w:
		return raw
	var s := raw
	for pair in [
		["Scharfschützen", "Sniper"], ["Scharfschütze", "Sniper"], ["Panzerwerfer", "Pzw."],
		["Panzergrenadiere", "PzGren."], ["Panzergrenadier", "PzGren."], ["Panzerbüchse", "PzB 39"],
		["Panzerjäger", "PzJäg."], ["Mot. Pioniere", "Mot.Pion."], ["Mech. PzGren", "M.PzGren"],
		["Sd.Kfz. ", ""], ["SdKfz ", ""], ["Wirbelwind", "Wirbelw."], ["Katyusha", "Katy."],
	]:
		s = s.replace(pair[0], pair[1])
		if _width(s, fs) <= max_w:
			return s
	return s


func _card(r: Rect2, u: Dictionary) -> void:
	var units: Array = u["units"]
	var sel: bool = not units.is_empty() and units.any(func(m): return is_instance_valid(m) and m.selected)
	var under_fire := false
	for m in units:
		if is_instance_valid(m) and "last_suppressed_time" in m and battle.sim_time - m.last_suppressed_time < 1.5:
			under_fire = true
			break
	var hov := _hover(r)
	# Subtle drop shadow + clean glass card surface
	draw_rect(Rect2(r.position + Vector2(0, 2), r.size), Color(0.0, 0.0, 0.0, 0.38))
	draw_rect(r, Color(0.135, 0.120, 0.095, 0.94) if sel else (Color(0.095, 0.108, 0.122, 0.94) if hov else C_CARD))
	draw_line(r.position + Vector2(1, 1), Vector2(r.end.x - 1, r.position.y + 1), Color(1.0, 1.0, 1.0, 0.07), 1.0)
	var line := C_SEL if sel else (Color(1.0, 1.0, 1.0, 0.26) if hov else C_LINE)
	if under_fire and fmod(_blink, 0.8) < 0.45:
		line = C_BAD
	draw_rect(r, line, false, 1.5 if sel or under_fire else 1.0)
	var narrow := r.size.x < 140.0
	var x := r.position.x + 6.0
	if str(u["kind"]) == "squad":
		_face(r, u["men"], narrow)
		if not narrow:
			draw_line(Vector2(r.position.x + FACE_W + 1.0, r.position.y + 2.0), Vector2(r.position.x + FACE_W + 1.0, r.end.y - 2.0), Color(1.0, 1.0, 1.0, 0.12), 1.0)
			x = r.position.x + FACE_W + 8.0
	if str(u["kind"]) == "tank":
		_tank_face(r, u["tank"], narrow, sel)
		if not narrow:
			draw_line(Vector2(r.position.x + TANK_W + 1.0, r.position.y + 2.0), Vector2(r.position.x + TANK_W + 1.0, r.end.y - 2.0), Color(1.0, 1.0, 1.0, 0.12), 1.0)
			x = r.position.x + TANK_W + 8.0
	if str(u["kind"]) == "gun":
		_gun_face(r, u["gun"], narrow, sel)
		if not narrow:
			draw_line(Vector2(r.position.x + TANK_W + 1.0, r.position.y + 2.0), Vector2(r.position.x + TANK_W + 1.0, r.end.y - 2.0), Color(1.0, 1.0, 1.0, 0.12), 1.0)
			x = r.position.x + TANK_W + 8.0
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
			var full: String = L.w(battle.squad_name(battle.player_team, int(u["sq"])))
			if not narrow:
				var sq_fs := 11 if _width(full, 12) > name_w else 12
				var sq_lbl := _compact_card_name(full, name_w, sq_fs)
				_text(Vector2(x, r.position.y + 17), sq_lbl, sq_fs, C_INK, name_w)
				var sq_vet := 0
				for ms in units:
					if is_instance_valid(ms) and ms.has_method("vet_level"):
						sq_vet = maxi(sq_vet, int(ms.vet_level()))
				if sq_vet > 0:
					var vs_txt := "★".repeat(sq_vet)
					_text(Vector2(r.end.x - 6.0 - _width(vs_txt, 10, _mono), r.position.y + 16), vs_txt, 10, Color(0.96, 0.80, 0.30), -1, _mono)
				_men_dots(r, men)
			var st := _squad_state(units)
			if not narrow:
				var st_fs := 9 if r.size.x < 168.0 else 10
				var status: String = "UNDER FIRE" if under_fire else str(st[0]).to_upper()
				var count := "%d/%d" % [units.size(), men.size()]
				var cw_c := _width(count, st_fs, _mono) + 8.0
				_text(Vector2(r.position.x + FACE_W + 8.0, r.end.y - 13.0), status, st_fs, C_BAD if under_fire else st[2], r.size.x - FACE_W - 12.0 - cw_c, _mono)
				_text(Vector2(r.end.x - 6.0 - _width(count, st_fs, _mono), r.end.y - 13.0), count, st_fs, C_INK, -1, _mono)
			else:
				draw_rect(Rect2(r.position.x + 1, r.end.y - 23, r.size.x - 2, 15), Color(0.04, 0.05, 0.06, 0.94))
				var cnt_s := "%d/%d" % [units.size(), men.size()]
				var cw_n := _width(cnt_s, 9, _mono) + 8.0
				var nw_lbl := maxf(14.0, r.size.x - 6.0 - cw_n)
				_text(Vector2(r.position.x + 4, r.end.y - 11), _compact_card_name(full, nw_lbl, 9), 9, C_INK, nw_lbl)
				_text(Vector2(r.end.x - 4 - _width(cnt_s, 9, _mono), r.end.y - 11), cnt_s, 9, C_DIM, -1, _mono)
			tip = "%s: %d / %d, %s" % [full, units.size(), men.size(), L.w(st[0])]
			var mor := 0.0
			for s in units:
				mor += s.morale
			mor = mor / maxf(1.0, units.size()) / 100.0
			var mx := r.position.x + (4.0 if narrow else FACE_W + 8.0)
			var mb := Rect2(mx, r.end.y - 6, r.end.x - 6 - mx, 2)
			draw_rect(mb, Color(1, 1, 1, 0.12))
			draw_rect(Rect2(mb.position, Vector2(mb.size.x * clampf(mor, 0.0, 1.0), 2)), C_GOOD if mor > 0.55 else (C_WARN if mor > 0.3 else C_BAD))
			if not narrow:
				_state_mark(Vector2(r.end.x - 11, r.position.y + 32), st)
		"tank":
			var t = u["tank"]
			if not narrow:
				var t_fs := 11 if _width(str(t.short_name), 12) > name_w else 12
				_text(Vector2(x, r.position.y + 17), _compact_card_name(str(t.short_name), name_w, t_fs), t_fs, C_INK, name_w)
				var t_vet: int = t.vet_level() if t.has_method("vet_level") else 0
				if t_vet > 0:
					var tv_txt := "★".repeat(t_vet)
					_text(Vector2(r.end.x - 6.0 - _width(tv_txt, 10, _mono), r.position.y + 16), tv_txt, 10, Color(0.96, 0.80, 0.30), -1, _mono)
			var cx := r.position.x + TANK_W + 13.0
			for c in (t.crew if not narrow else []):
				var cc := C_INK
				if not c["alive"]:
					cc = Color(0.30, 0.31, 0.33, 0.72)
				elif c["out"]:
					cc = C_DIM
				elif float(c["health"]) < 60.0:
					cc = C_WARN
				_man(Vector2(cx, r.position.y + 34.0), cc, true)
				cx += 13.0
			var trouble: bool = t.status_text() != "" and (t.on_fire or t.track_broken[0] or t.track_broken[1] or t.gun_state == 2 or t.module_state("engine") == 2)
			if trouble:
				TacticalIcons.draw(self, "panic", Vector2(r.end.x - 12, r.position.y + 13), 6.0, C_BAD, true)
			elif not narrow:
				var am := ""
				var role_lbl := "ARMOR"
				var cal_t := float(t.def.get("gun", {}).get("caliber", 45.0))
				if t.on_fire:
					role_lbl = "FIRE"
				elif t.is_supply_truck():
					role_lbl = "SUP"
					am = "%d CR" % int(t.supply_left)
				elif t.transport_capacity() > 0 and t.passengers.size() > 0:
					role_lbl = "TRPS"
					am = "%d/%d" % [t.passengers.size(), t.transport_capacity()]
				elif t.is_unarmed():
					role_lbl = "TRK"
					am = "%d/%d" % [t.passengers.size(), t.transport_capacity()]
				elif t.is_flamethrower() and cal_t <= 20.0:
					role_lbl = "FLM"
					am = "%d FL" % int(t.flame_fuel)
				elif t.is_rocket_artillery():
					role_lbl = "RKT"
					am = "%d RKT" % int(t.ammo.get("HE", 0))
				elif cal_t < 20.0:
					role_lbl = "VEH"
					am = "%d RDS" % (int(t.ammo.get("AP", 0)) + int(t.ammo.get("HE", 0)))
				else:
					am = "%d SH" % (int(t.ammo.get("AP", 0)) + int(t.ammo.get("HE", 0)))
				var avail_w := (r.end.x - 6.0) - (r.position.x + TANK_W + 8.0)
				var am_w := _width(am, 10, _mono)
				var lbl_w := _width(role_lbl, 10, _mono)
				if lbl_w + am_w + 8.0 <= avail_w:
					_text(Vector2(r.position.x + TANK_W + 8.0, r.end.y - 13.0), role_lbl, 10, C_BAD if t.on_fire else (C_GOOD if t.passengers.size() > 0 or t.is_supply_truck() else C_DIM), -1, _mono)
				_text(Vector2(r.end.x - 6.0 - am_w, r.end.y - 13.0), am, 10, C_INK, -1, _mono)
			else:
				draw_rect(Rect2(r.position.x + 1, r.end.y - 23, r.size.x - 2, 15), Color(0.04, 0.05, 0.06, 0.94))
				_text(Vector2(r.position.x + 4, r.end.y - 11), _compact_card_name(str(t.short_name), r.size.x - 8.0, 9), 9, C_INK, r.size.x - 8.0)
			var crew_f := float(t.crew_alive()) / maxf(1.0, float(t.crew.size()))
			var tx := r.position.x + (4.0 if narrow else TANK_W + 8.0)
			var tb := Rect2(tx, r.end.y - 6, r.end.x - 6 - tx, 2)
			draw_rect(tb, Color(1, 1, 1, 0.12))
			draw_rect(Rect2(tb.position, Vector2(tb.size.x * clampf(crew_f, 0.0, 1.0), 2)), C_GOOD if crew_f > 0.6 else (C_WARN if crew_f > 0.3 else C_BAD))
			tip = "%s: %s" % [t.display_name, L.parts(t.status_text(), ", ")]
		"gun":
			var fg = u["gun"]
			if not narrow:
				_text(Vector2(x, r.position.y + 17), str(fg.short_name), 12, C_INK, name_w)
			var gx := r.position.x + TANK_W + 13.0
			var c_max := int(fg.def.get("crew", 3))
			var c_live: int = fg.crew_alive()
			for ci in range(c_max if not narrow else 0):
				_man(Vector2(gx, r.position.y + 34.0), C_INK if ci < c_live else Color(0.30, 0.31, 0.33, 0.72), false)
				gx += 13.0
			if not narrow:
				var glbl := "TOW" if fg.towed_by != null else ("MG" if fg.is_mg() else "GUN")
				var gam := ("%d RDS" % int(fg.mg_ammo)) if fg.is_mg() else ("%d SH" % (int(fg.ammo.get("AP", 0)) + int(fg.ammo.get("HE", 0))))
				var g_avail := (r.end.x - 6.0) - (r.position.x + TANK_W + 8.0)
				var gam_w := _width(gam, 9, _mono)
				var glbl_w := _width(glbl, 10, _mono)
				if glbl_w + gam_w + 8.0 <= g_avail:
					_text(Vector2(r.position.x + TANK_W + 8.0, r.end.y - 13.0), glbl, 10, C_GOOD if fg.towed_by != null else C_DIM, -1, _mono)
				_text(Vector2(r.end.x - 6.0 - gam_w, r.end.y - 13.0), gam, 9, C_INK, -1, _mono)
			else:
				draw_rect(Rect2(r.position.x + 1, r.end.y - 23, r.size.x - 2, 15), Color(0.04, 0.05, 0.06, 0.94))
				_text(Vector2(r.position.x + 4, r.end.y - 11), str(fg.short_name), 9, C_INK, r.size.x - 8.0)
			var g_f := clampf(float(fg.hp) / maxf(1.0, float(fg.max_hp)), 0.0, 1.0)
			var gbx := r.position.x + (4.0 if narrow else TANK_W + 8.0)
			var gb := Rect2(gbx, r.end.y - 6, r.end.x - 6 - gbx, 2)
			draw_rect(gb, Color(1, 1, 1, 0.12))
			draw_rect(Rect2(gb.position, Vector2(gb.size.x * g_f, 2)), C_GOOD if g_f > 0.6 else (C_WARN if g_f > 0.3 else C_BAD))
			tip = "%s: %s" % [fg.display_name, fg.status_text()]
	if sel or under_fire:
		draw_rect(Rect2(r.position, Vector2(r.size.x, 3)), C_BAD if under_fire else C_SEL)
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


## One man or tank crewman pip: crisp 128x128 mipmapped WWII helmeted/tanker bust centered at `p`.
func _man(p: Vector2, c: Color, crew := false) -> void:
	TacticalIcons.draw(self, "crew_pip" if crew else "man_pip", p, 6.8 if crew else 5.8, c, true)


## Dark 2D chiaroscuro portrait on the left of a squad card, with Conquest-style corner class diamond.
func _face(r: Rect2, men: Array, narrow: bool) -> void:
	var h := r.size.y - 2.0
	var box := Rect2(r.position + Vector2(1, 1), Vector2(minf(FACE_W, r.size.x - 2.0) if not narrow else r.size.x - 2.0, h))
	draw_rect(box, Color(0.05, 0.055, 0.062, 1.0))
	var t := UnitIcon.face_for(men, battle.player_team)
	if t != null:
		var up: bool = men.any(func(s): return is_instance_valid(s) and s.is_active())
		var side := minf(float(t.get_width()), float(t.get_height()) * box.size.x / box.size.y)
		var sh := side * box.size.y / box.size.x
		var src := Rect2((t.get_width() - side) * 0.5, maxf(0.0, (t.get_height() - sh) * 0.25), side, sh)
		draw_texture_rect_region(t, box, src, Color(1.0, 0.99, 0.96) if up else Color(0.35, 0.35, 0.38))
	# Subtle bottom shadow vignette + faction accent stripe on left edge
	var vig := Rect2(box.position.x, box.end.y - 16.0, box.size.x, 16.0)
	draw_polygon(PackedVector2Array([vig.position, Vector2(vig.end.x, vig.position.y), vig.end, Vector2(vig.position.x, vig.end.y)]),
		PackedColorArray([Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0), Color(0.02, 0.025, 0.03, 0.78), Color(0.02, 0.025, 0.03, 0.78)]))
	var fac_c := Color(0.54, 0.62, 0.68, 0.85) if battle.player_team == 0 else Color(0.76, 0.34, 0.26, 0.88)
	draw_rect(Rect2(box.position, Vector2(2.0, box.size.y)), fac_c)
	# Compact Conquest-style corner class diamond (top-left of portrait)
	var role_id := UnitIcon.for_men(men, battle.player_team)
	_class_diamond(box.position + Vector2(11.0, 11.0), role_id)


## Dark 2D chiaroscuro portrait on the left of a tank card (replaces raw flat silhouette).
func _tank_face(r: Rect2, tank, narrow: bool, sel: bool) -> void:
	var h := r.size.y - 2.0
	var box := Rect2(r.position + Vector2(1, 1), Vector2(minf(TANK_W, r.size.x - 2.0) if not narrow else r.size.x - 2.0, h))
	draw_rect(box, Color(0.05, 0.055, 0.062, 1.0))
	var t := UnitIcon.portrait_for_tank(tank)
	if t != null:
		var side := minf(float(t.get_width()), float(t.get_height()) * box.size.x / box.size.y)
		var sh := side * box.size.y / box.size.x
		var src := Rect2((t.get_width() - side) * 0.5, (t.get_height() - sh) * 0.5, side, sh)
		draw_texture_rect_region(t, box, src, Color(1.06, 1.02, 0.96) if sel else Color(0.96, 0.96, 0.94))
	else:
		var iw := minf(TANK_H * UnitIcon.ASPECT, box.size.x - 6.0)
		var ih := iw / UnitIcon.ASPECT
		UnitIcon.draw(self, UnitIcon.for_tank(tank), Vector2(box.position.x + 3.0, box.end.y - 5.0 - ih), ih, C_INK)
	var vig := Rect2(box.position.x, box.end.y - 14.0, box.size.x, 14.0)
	draw_polygon(PackedVector2Array([vig.position, Vector2(vig.end.x, vig.position.y), vig.end, Vector2(vig.position.x, vig.end.y)]),
		PackedColorArray([Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0), Color(0.02, 0.025, 0.03, 0.72), Color(0.02, 0.025, 0.03, 0.72)]))
	var fac_c := Color(0.54, 0.62, 0.68, 0.85) if battle.player_team == 0 else Color(0.76, 0.34, 0.26, 0.88)
	draw_rect(Rect2(box.position, Vector2(2.0, box.size.y)), fac_c)
	_class_diamond(box.position + Vector2(11.0, 11.0), "armor")


func _gun_face(r: Rect2, fg, narrow: bool, sel: bool) -> void:
	var h := r.size.y - 2.0
	var box := Rect2(r.position + Vector2(1, 1), Vector2(minf(TANK_W, r.size.x - 2.0) if not narrow else r.size.x - 2.0, h))
	draw_rect(box, Color(0.05, 0.055, 0.062, 1.0))
	var t := UnitIcon.portrait_for_gun(fg)
	if t != null:
		var side := minf(float(t.get_width()), float(t.get_height()) * box.size.x / box.size.y)
		var sh := side * box.size.y / box.size.x
		var src := Rect2((t.get_width() - side) * 0.5, (t.get_height() - sh) * 0.5, side, sh)
		draw_texture_rect_region(t, box, src, Color(1.06, 1.02, 0.96) if sel else Color(0.96, 0.96, 0.94))
	var fac_c := Color(0.54, 0.62, 0.68, 0.85) if battle.player_team == 0 else Color(0.76, 0.34, 0.26, 0.88)
	draw_rect(Rect2(box.position, Vector2(2.0, box.size.y)), fac_c)
	_class_diamond(box.position + Vector2(11.0, 11.0), "crew_gun")


func _class_diamond(c: Vector2, role_id: String) -> void:
	var d := 8.0
	var pts := PackedVector2Array([c + Vector2(0, -d), c + Vector2(d, 0), c + Vector2(0, d), c + Vector2(-d, 0), c + Vector2(0, -d)])
	draw_colored_polygon(pts.slice(0, 4), Color(0.06, 0.07, 0.08, 0.86))
	draw_polyline(pts, Color(0.86, 0.84, 0.78, 0.65), 1.0, true)
	var g := "attack"
	if role_id == "armor":
		g = "drive"
	elif role_id.ends_with("medic") or role_id == "medic":
		g = "wounded"
	elif role_id.ends_with("sniper"):
		g = "aim"
	elif role_id.ends_with("mg"):
		g = "defend"
	elif role_id.ends_with("smg") or role_id.ends_with("assault"):
		g = "sprint"
	elif role_id.ends_with("at") or role_id.ends_with("atr"):
		g = "grenade"
	elif role_id.ends_with("mortar"):
		g = "dig"
	TacticalIcons.draw(self, g, c, 4.4, Color(0.93, 0.91, 0.86, 0.94), false)


func _men_dots(r: Rect2, men: Array) -> void:
	var x := r.position.x + FACE_W + 11.0
	var avail := maxf(18.0, r.size.x - FACE_W - 38.0)
	var step := minf(8.8, avail / maxf(1.0, men.size() - 1))
	for s in men:
		var c := C_INK
		if s.is_down():
			c = C_BAD
		elif not s.is_active():
			c = Color(0.28, 0.29, 0.31, 0.72)
		elif s.is_pinned():
			c = C_WARN
		_man(Vector2(x, r.position.y + 34.0), c, false)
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
		var col: Color = st[2]
		draw_circle(p, 8.5, Color(0.03, 0.036, 0.045, 0.72))
		draw_arc(p, 8.5, 0.0, TAU, 20, Color(col, 0.45), 1.0, true)
		TacticalIcons.draw(self, st[1], p, 6.2, col, true)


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
	_hits.append([r, func(_d): hud.toggle_build(0 if troops else 3), L.t("Call for troops, tanks, artillery and smoke")])


func _keycap(p: Vector2, k: String, active := false) -> void:
	k = k.to_upper()
	var w := maxf(15.0, _width(k, 9, _mono) + 7.0)
	var bg := Color(0.08, 0.085, 0.095, 0.78) if active else Color(0.13, 0.145, 0.165, 0.86)
	var bd := Color(0.08, 0.085, 0.095, 0.95) if active else Color(1.0, 1.0, 1.0, 0.20)
	var tc := C_INK if active else Color(0.86, 0.85, 0.82, 0.92)
	draw_rect(Rect2(p, Vector2(w, 14)), bg)
	draw_rect(Rect2(p, Vector2(w, 14)), bd, false, 1.0)
	_text(p + Vector2((w - _width(k, 9, _mono)) * 0.5, 10.5), k, 9, tc, -1, _mono)


# ---------------------------------------------------------------- the selection

func _selection(sel: Array, vs: Vector2) -> void:
	var men: Array = sel.filter(func(u): return not u.has_method("is_tank") and not u.has_method("is_field_gun"))
	var veh: Array = sel.filter(func(u): return u.has_method("is_tank"))
	var guns: Array = sel.filter(func(u): return u.has_method("is_field_gun"))
	var orders: Array = ORDERS.duplicate() if not men.is_empty() else (GUN_ORDERS.duplicate() if veh.is_empty() and not guns.is_empty() else TANK_ORDERS.duplicate())
	if not men.is_empty() and (battle.capture == null or not battle.capture.flags.any(func(f): return not f.locked)):
		orders = orders.filter(func(o): return o[0] != "flag_up")  # no flag to raise in this battle
	# Context-aware specialist toolkit: unlock engineering buttons when Engineers are selected,
	# and manual Flare button when Observers/Radio Ops with flare guns are selected!
	if not men.is_empty():
		if men.any(func(s): return s.role == "engineer"):
			for eo in ENG_ORDERS:
				orders.append(eo)
		if men.any(func(s): return s.inv.count("flare_gun") > 0):
			orders.append(FLARE_ORDER)
	elif not veh.is_empty():
		if veh.any(func(v): return is_instance_valid(v) and v.has_method("has_barrage_order") and v.has_barrage_order()):
			orders.append(BARRAGE_ORDER)
		if veh.any(func(v): return is_instance_valid(v) and v.passengers.size() > 0):
			orders.append(UNLOAD_ORDER)
		if veh.any(func(v): return is_instance_valid(v) and v.towed_gun != null):
			orders.append(UNHOOK_ORDER)
	var cols := ceili(orders.size() / 2.0) if not men.is_empty() else (3 if orders.size() > 4 else 2)
	var rows := ceili(float(orders.size()) / cols)
	var h := 2 * BTN.y + GAP
	var y := top - h - GAP * 2.0
	var info := Rect2(EDGE, y, 0, h)
	info.size.x = _info(info, men, veh + guns)
	if not men.is_empty() and info.size.x >= 310.0:
		_readiness(Rect2(info.position - Vector2(0, 33), Vector2(info.size.x, 30)), men)
	var ox := info.end.x + GAP * 2.0
	var oy := y + h - rows * BTN.y - (rows - 1) * GAP
	for i in range(orders.size()):
		_order_button(Rect2(Vector2(ox + (i % cols) * (BTN.x + GAP), oy + (i / cols) * (BTN.y + GAP)), BTN), orders[i], men, veh)


## The roster gives individual detail. The header answers whether the
## selected infantry are in shape to push. It never includes hidden enemies.
func _readiness(r: Rect2, men: Array) -> void:
	var morale := 0.0
	var suppressed := 0
	var empty := 0
	for s in men:
		morale += s.morale
		if s.is_pinned() or s.suppression > 35.0:
			suppressed += 1
		if s.role != "medic" and s.total_ammo() <= 0:
			empty += 1
	morale /= maxf(1.0, men.size())
	_panel(r)
	var x := r.position.x + 9
	var y := r.position.y + 19
	_text(Vector2(x,y), "MORALE %d" % roundi(morale), 11, C_GOOD if morale >= 55 else C_WARN, -1, _mono)
	_text(Vector2(x + 106,y), "SUPPRESSED %d" % suppressed, 11, C_WARN if suppressed else C_DIM, -1, _mono)
	_text(Vector2(r.end.x - 99,y), "NO AMMO %d" % empty, 11, C_BAD if empty else C_DIM, -1, _mono)


## Is this one already in force for everybody?
func _on(id: String, men: Array, veh: Array) -> bool:
	var all := men + veh
	match id:
		"hold": return all.all(func(u): return u.hold_position)
		"roe": return not all.is_empty() and all.any(func(u): return int(u.roe) != 0)
		"rejoin":
			if men.is_empty():
				return false
			var sq_id: int = men[0].squad_id
			var full: Array = battle.squad_members(battle.player_team, sq_id)
			return full.size() > men.size() and men.size() < full.size()
		"dig_now": return men.all(func(u): return u.digging)
		"flag_up": return men.any(func(u): return u.flag_job != null)
		"stand": return men.all(func(u): return u.forced_posture == 0)
		"crouch": return men.all(func(u): return u.forced_posture == 1)
		"prone": return men.all(func(u): return u.forced_posture == 2)
		"auto_posture": return men.all(func(u): return u.forced_posture < 0)
		"follow": return battle.follow_view.follows(all)
	return false


func _order_button(r: Rect2, o: Array, men: Array, veh: Array) -> void:
	var id: String = o[0]
	var armed: bool = battle.armed_order == id
	var on := _on(id, men, veh)
	var off: bool = id == "grenade" and not men.any(func(s): return s.grenades > 0 or s.is_mortar())
	if id == "rejoin":
		var can_rj := false
		for s in men:
			if battle.squad_members(battle.player_team, s.squad_id).size() > 1:
				can_rj = true
				break
		off = not can_rj
	elif id in ["mine_at", "mine_ap", "supply", "satchel", "flare"]:
		var cnt_it := 0
		for s in men:
			var de: bool = s.team == 0
			match id:
				"mine_at": cnt_it += s.inv.count("mine_at_de" if de else "mine_at_su")
				"mine_ap": cnt_it += s.inv.count("mine_ap_de" if de else "mine_ap_su")
				"supply": cnt_it += s.inv.count("supply_crate")
				"satchel": cnt_it += s.inv.count("satchel_de" if de else "satchel_su")
				"flare": cnt_it += s.inv.count("flare_gun")
		off = cnt_it <= 0
	var hov := _hover(r) and not off
	var icon_id := "aim" if id == "barrage" else id
	var label := L.t(o[1])
	var accent: Color = TacticalIcons.accent_for("attack" if id == "barrage" else id, C_SEL)
	if id == "roe":
		var all := men + veh
		var cur_roe: int = int(all[0].roe) if not all.is_empty() else 0
		if cur_roe == 1:
			icon_id = "roe_return"
			label = "RET FIRE"
			accent = TacticalIcons.accent_for("roe_return", C_SEL)
		elif cur_roe == 2:
			icon_id = "roe_hold"
			label = "HOLD FIRE"
			accent = TacticalIcons.accent_for("roe_hold", C_BAD)
		else:
			icon_id = "roe_free"
			label = "FIRE FREE"
			accent = TacticalIcons.accent_for("roe_free", C_SEL)

	# Soft drop shadow + clean glass button surface
	draw_rect(Rect2(r.position + Vector2(0, 1.5), r.size), Color(0.0, 0.0, 0.0, 0.36))
	var bg := C_CARD
	if armed:
		bg = accent
	elif on:
		bg = Color(0.095, 0.105, 0.118, 0.94).lerp(accent, 0.11)
	elif hov:
		bg = Color(0.105, 0.12, 0.135, 0.95).lerp(accent, 0.12)
	draw_rect(r, bg)
	# Crisp subtle top glass sheen + tactical border
	if not armed:
		draw_line(r.position + Vector2(1, 1), Vector2(r.end.x - 1, r.position.y + 1), Color(1.0, 1.0, 1.0, 0.10 if hov else 0.05), 1.0)
	var border_col := accent if armed else (Color(accent, 0.78) if on else (Color(accent, 0.68) if hov else C_LINE))
	draw_rect(r, border_col, false, 1.3 if (on or armed) else 1.0)
	if on and not armed:
		draw_rect(Rect2(r.position, Vector2(r.size.x, 2.2)), accent)

	# Monochrome cream icon at rest; subtle tactical accent on hover/active; dark ink when armed
	var icon_col := Color(0.06, 0.065, 0.075) if armed else (Color(0.38, 0.40, 0.43, 0.7) if off else (accent.lightened(0.16) if (hov or on) else C_INK))
	var txt_col := Color(0.06, 0.065, 0.075) if armed else (Color(0.42, 0.43, 0.45) if off else (Color.WHITE if (hov or on) else C_INK))
	var icon_r := 9.4 if id == "prone" else 10.6
	var icon_dx := 8.5 if id == "prone" else 3.5
	var icon_dy := 18.0 if id == "prone" else 17.5
	TacticalIcons.draw(self, icon_id, Vector2(r.position.x + r.size.x * 0.5 + icon_dx, r.position.y + icon_dy), icon_r, icon_col, not armed)
	if o[2] != "":
		_keycap(r.position + Vector2(3.5, 3.5), Settings.key_name(o[2]), armed)
	var fs := 10
	_text(Vector2(r.position.x + (r.size.x - minf(_width(label, fs), r.size.x - 6)) * 0.5, r.end.y - 5.5), label, fs, txt_col, r.size.x - 6)
	var key_str := (" (%s)" % Settings.key_name(o[2]).to_upper()) if o[2] != "" else ""
	var tip := "%s%s\n%s" % [label, key_str, L.t(o[4])]
	if o[3]:
		tip += "\n" + L.t("Then click the place. Right click cancels.")
	_hits.append([r, func(_d): battle.give_order(id), tip])


## Who is selected. Returns the width it took.
func _info(r: Rect2, men: Array, veh: Array) -> float:
	var squads := {}
	for s in men:
		squads[s.squad_id] = true
	if men.size() == 1 and veh.is_empty():
		return _info_man(r, men[0])
	if men.is_empty() and veh.size() == 1:
		return _info_gun(r, veh[0]) if veh[0].has_method("is_field_gun") else _info_tank(r, veh[0])
	if squads.size() == 1 and veh.is_empty():
		return _info_squad(r, men)
	r.size.x = 182.0
	_panel(r)
	_text(r.position + Vector2(10, 20), L.t("SEVERAL UNITS"), 13, C_INK)
	var yy := 42.0
	if not men.is_empty():
		_text(r.position + Vector2(10, yy), L.tf("%d men in %d squads", [men.size(), squads.size()]), 12, C_DIM)
		yy += 18.0
	if not veh.is_empty():
		var n_tanks := 0
		var n_guns := 0
		for v in veh:
			if v.has_method("is_field_gun"):
				n_guns += 1
			else:
				n_tanks += 1
		var parts: Array[String] = []
		if n_tanks > 0:
			parts.append("%d %s" % [n_tanks, "tank" if n_tanks == 1 else "tanks"])
		if n_guns > 0:
			parts.append("%d %s" % [n_guns, "gun" if n_guns == 1 else "guns"])
		_text(r.position + Vector2(10, yy), ", ".join(parts), 12, C_DIM)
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
	r.size.x = 368.0
	_panel(r)
	_text(r.position + Vector2(8, 16), "%s   %s" % [t.display_name, t.def["name"]], 12, C_INK, 352)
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
	var line1 := "AP %d · HE %d" % [t.ammo.get("AP", 0), t.ammo.get("HE", 0)]
	var line2 := ""
	if t.is_unarmed():
		line1 = "SUPPLY %d CR" % int(t.supply_left) if t.is_supply_truck() else "UNARMED TRANSPORT"
		line2 = "TROOPS %d/%d" % [t.passengers.size(), t.transport_capacity()] if t.transport_capacity() > 0 else ""
	elif t.has_method("is_rocket_artillery") and t.is_rocket_artillery():
		line1 = "ROCKETS %d" % int(t.ammo.get("HE", 0))
		line2 = "CLICK BARRAGE TO FIRE"
	elif t.has_method("is_indirect_mortar") and t.is_indirect_mortar():
		line1 = "81MM HE %d" % int(t.ammo.get("HE", 0))
		line2 = "TROOPS %d/%d" % [t.passengers.size(), t.transport_capacity()] if t.transport_capacity() > 0 else "INDIRECT FIRE"
	elif t.has_method("is_flamethrower") and t.is_flamethrower():
		line1 = ("AP %d · FUEL %d" % [t.ammo.get("AP", 0), int(t.flame_fuel)]) if int(t.ammo.get("AP", 0)) > 0 else ("FLAME FUEL %d" % int(t.flame_fuel))
		line2 = "TROOPS %d/%d" % [t.passengers.size(), t.transport_capacity()] if t.transport_capacity() > 0 else "FLAMETHROWER"
	elif t.has_method("is_spaa") and t.is_spaa():
		line1 = "HE %d · AP %d [AA]" % [t.ammo.get("HE", 0), t.ammo.get("AP", 0)]
		line2 = "TROOPS %d/%d" % [t.passengers.size(), t.transport_capacity()] if t.transport_capacity() > 0 else "ANTI-AIR / INFANTRY"
	elif t.transport_capacity() > 0:
		line2 = "TROOPS %d/%d" % [t.passengers.size(), t.transport_capacity()]
	_text(r.position + Vector2(174, 34), line1, 11, C_INK, 186, _mono)
	if line2 != "":
		_text(r.position + Vector2(174, 48), line2, 10, C_GOOD if t.passengers.size() > 0 else C_DIM, 186, _mono)
	var status: String = L.parts(t.status_text(), ", ")
	draw_multiline_string(_sans, r.position + Vector2(174, 62 if line2 != "" else 52), status, HORIZONTAL_ALIGNMENT_LEFT, 186, 10, 2, C_WARN if t.on_fire or t.gun_state > 0 else C_DIM)
	return r.size.x


func _info_gun(r: Rect2, fg) -> float:
	r.size.x = 344.0
	_panel(r)
	_text(r.position + Vector2(8, 16), "%s   %s" % [fg.display_name, str(fg.def.get("name", ""))], 12, C_INK, 328)
	_text(r.position + Vector2(8, 36), "CREW %d/%d   HP %d%%" % [fg.crew_alive(), int(fg.def.get("crew", 3)), int(100.0 * fg.hp / maxf(1.0, fg.max_hp))], 11, C_INK, 180, _mono)
	_text(r.position + Vector2(8, 54), fg.ammo_summary(), 11, C_GOOD, 180, _mono)
	var st: String = fg.status_text()
	_text(r.position + Vector2(8, 72), st, 10, C_DIM, 328)
	return r.size.x
