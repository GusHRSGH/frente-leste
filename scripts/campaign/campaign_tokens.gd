class_name CampaignTokens
extends Control
## What stands over the map of the grand campaign: the counters of the formations, the names of the towns, and,
## when the camera comes down, the men and tanks themselves. The counters keep clear of one another on the screen.

const Command := preload("res://scripts/core/front_command.gd")
const Country := preload("res://scripts/campaign/campaign_country.gd")
const TankModel := preload("res://scripts/vehicles/tank_model.gd")
const SoldierModel := preload("res://scripts/units/soldier_model.gd")
const VfxManager := preload("res://scripts/fx/vfx_manager.gd")
const UI := "res://assets/campaign/ui/"
const CLOSE := 300.0  # below this the men and tanks stand on the map
const MOST := 14  # formations that show them at once
const NAMES := [["B A L T I C   S E A", 170, 235, 30.0, -0.95], ["B L A C K   S E A", 700, 1150, 26.0, 0.0], ["E S T O N I A", 415, 165, 15.0, 0.0], ["L A T V I A", 400, 318, 15.0, 0.0], ["L I T H U A N I A", 345, 405, 15.0, 0.1],
	["E A S T   P R U S S I A", 225, 490, 13.0, 0.05], ["B E L O R U S S I A", 560, 540, 25.0, 0.0], ["P O L A N D", 185, 655, 21.0, 0.0], ["U K R A I N E", 690, 860, 32.0, 0.1], ["R U S S I A", 905, 430, 36.0, 0.0],
	["P R I P E T   M A R S H E S", 520, 690, 12.0, 0.0], ["C A R P A T H I A N S", 335, 950, 13.0, 0.72], ["R O M A N I A", 400, 1090, 18.0, 0.0], ["H U N G A R Y", 165, 1000, 18.0, 0.0], ["S L O V A K I A", 180, 900, 11.0, 0.0], ["V A L D A I   H I L L S", 770, 300, 11.0, -0.3], ["D O N B A S S", 1060, 990, 13.0, 0.0]]

var theatre
var part := 1.0  # of the hour that has gone by
var ghosts: Array = []  # [formation, place] of a march that is being drawn
var list: Array = []  # of counters: {i, p, home, off, box, ...}
var _tex := {}
var _off := {}  # formation: how far its counter has stepped aside, in pixels
var _men := {}  # formation: {node, kind, models}
var _cities: Array = []
var _rows := {}
var _flash: Array = []  # [place, seconds left]
var _vfx
var _smokes := {}
var _net := PackedByteArray()
var _writ: Array = []
static var _serif: SystemFont
static var _face: SystemFont


static func serif() -> SystemFont:
	if _serif == null:
		_serif = SystemFont.new()
		_serif.font_names = PackedStringArray(["Georgia", "Cambria", "Times New Roman", "serif"])
		_serif.font_weight = 700
		_serif.generate_mipmaps = true
	return _serif


static func face() -> SystemFont:
	if _face == null:
		_face = SystemFont.new()
		_face.font_names = PackedStringArray(["Bahnschrift", "DIN Alternate", "Segoe UI", "Arial", "sans-serif"])
		_face.font_weight = 700
		_face.font_stretch = 85
		_face.generate_mipmaps = true
	return _face


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for k in ["token_0", "token_1", "token_dark", "shade", "s_arm", "s_foot", "i_cut", "i_idle", "i_star", "i_oil"]:
		_tex[k] = load(UI + k + ".png")
	_rows = JSON.parse_string(FileAccess.get_file_as_string("res://data/vehicles.json"))
	_cities = Country.towns.duplicate()
	_cities.sort_custom(func(a, b): return a.size > b.size)
	for e in NAMES:
		var l := Label3D.new()
		l.text = e[0]
		l.font = serif()
		l.font_size = 110
		l.pixel_size = float(e[3]) / 110.0
		l.modulate = Color(0.93, 0.89, 0.78, 0.0)
		l.outline_size = 10
		l.outline_modulate = Color(0.02, 0.02, 0.02, 0.0)
		l.rotation = Vector3(-PI * 0.5, e[4], 0.0)
		l.position = Vector3(e[1], 30.0, e[2])
		l.no_depth_test = true
		l.render_priority = 3
		l.outline_render_priority = 2
		theatre.world.add_child(l)
		_writ.append(l)
	_vfx = VfxManager.new()
	theatre.world.add_child(_vfx)


func refresh() -> void:
	var m = theatre.m
	_net = m.network(m.side)
	var keep := {}
	list = []
	for i in m.units.size():
		var u = m.units[i]
		if u.men <= 0:
			continue
		var seen: bool = theatre.shown(i)
		if not seen and not (u.has("mem") and m.hour - u.mem[1] < 72):
			continue
		var mine: bool = u.team == m.side
		var low: float = minf(minf(u.fuel, u.ammo), u.food)
		list.append({"i": i, "seen": seen, "mine": mine, "led": m.leads(i), "cut": mine and not m.supplied(u, _net), "low": mine and low < 25.0, "low_v": low, "on": i in theatre.ink.chosen, "fights": seen and m.engaged(i),
			"idle": m.leads(i) and u.hand and theatre.ink.turn_based and u.route.is_empty() and not m.engaged(i) and not u.get("hold", false)})
		keep[i] = true
	for i in _off.keys():
		if not keep.has(i):
			_off.erase(i)
	_smoke()


func clear() -> void:
	list = []
	_off.clear()
	for i in _men:
		_men[i].node.queue_free()
	_men.clear()


func flash(p: Vector2) -> void:
	_flash.append([p + Vector2(randf_range(-9, 9), randf_range(-9, 9)), 0.32])
	if _vfx != null:
		_vfx.flash(Country.at(_flash[-1][0], 1.5), Color(1.0, 0.72, 0.42), 26.0, 26.0, 0.18)


func _place_of(e: Dictionary) -> Vector2:
	var u = theatre.m.units[e.i]
	return (u.was as Vector2).lerp(u.p, part) if e.seen else u.mem[0]


func _process(delta: float) -> void:
	if theatre == null or theatre.m == null:
		return
	var k := size.y / 900.0
	var near: float = 1.0 - smoothstep(120.0, 420.0, theatre._dist)
	var s: float = lerpf(lerpf(0.66, 0.52, smoothstep(700.0, 1400.0, theatre._dist)), 0.86, near) * k
	var box := Vector2(74, 47) * s
	var air := Rect2(Vector2(-90, -90), size + Vector2(180, 180))
	var on: Array = []
	for e in list:
		e.p = _place_of(e)
		var tall: float = _size_of(e) * 1.25 if theatre._dist < CLOSE else 0.0
		var foot: Vector2 = theatre.on_screen(e.p)
		e.foot = foot
		var at := Country.at(e.p, tall + 0.4)
		e.home = theatre.cam.unproject_position(at) - Vector2(0.0, box.y * 0.5 + 5.0 * k) if not theatre.cam.is_position_behind(at) else Vector2(-9999, -9999)
		e.vis = air.has_point(foot)
		if e.vis:
			on.append(e)
	for _n in 3:  # those that lie over one another step aside
		for a in on.size():
			var ea: Dictionary = on[a]
			var pa: Vector2 = ea.home + _off.get(ea.i, Vector2.ZERO)
			for b in range(a + 1, on.size()):
				var eb: Dictionary = on[b]
				var d: Vector2 = eb.home + _off.get(eb.i, Vector2.ZERO) - pa
				var over := Vector2(box.x + 4.0 - absf(d.x), box.y + 4.0 - absf(d.y))
				if over.x <= 0.0 or over.y <= 0.0:
					continue
				var push := Vector2(0.0, over.y * (0.25 if d.y >= 0.0 else -0.25)) if over.y < over.x else Vector2(over.x * (0.25 if d.x >= 0.0 else -0.25), 0.0)
				_off[ea.i] = _off.get(ea.i, Vector2.ZERO) - push
				_off[eb.i] = _off.get(eb.i, Vector2.ZERO) + push
				pa -= push
	for e in on:
		var o: Vector2 = _off.get(e.i, Vector2.ZERO)
		_off[e.i] = (o * (1.0 - minf(delta * 1.2, 0.5))).limit_length(150.0 * k)
		e.box = Rect2(e.home + _off[e.i] - box * 0.5, box)
	for f in _flash.duplicate():
		f[1] -= delta
		if f[1] <= 0.0:
			_flash.erase(f)
	_bring_up(on, delta)
	var wide: float = smoothstep(430.0, 760.0, theatre._dist)
	for l in _writ:
		l.modulate.a = wide * 0.40
		l.outline_modulate.a = wide * 0.16
		l.visible = wide > 0.01
	queue_redraw()


## The middle of a formation's counter on the screen.
func spot(i: int) -> Vector2:
	for e in list:
		if e.i == i and e.get("vis", false) and e.has("box"):
			return e.box.get_center()
	return Vector2(-9999, -9999)


func at(screen: Vector2) -> int:
	for k in range(list.size() - 1, -1, -1):
		var e: Dictionary = list[k]
		if e.get("vis", false) and e.has("box") and (e.box as Rect2).grow(2.0).has_point(screen):
			return e.i
	return -1


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	if theatre == null or theatre.m == null:
		return
	_write_towns()
	_write_armies()
	for e in list:
		if e.get("vis", false) and e.has("box"):
			_stalk(e)
	for e in list:
		if e.get("vis", false) and e.has("box") and not e.on:
			_token(e)
	for e in list:
		if e.get("vis", false) and e.has("box") and e.on:
			_token(e)
	if theatre.ink.map_layer == "supply":
		_depots()
	for g in ghosts:
		var p: Vector2 = theatre.on_screen(g[1])
		var b := Rect2(p - Vector2(37, 24) * size.y / 900.0 * 0.8, Vector2(74, 47) * size.y / 900.0 * 0.8)
		draw_texture_rect(_tex["token_%d" % theatre.m.side], b, false, Color(1, 1, 1, 0.5))


## The names of our armies over their stretch of the front, and who is surrounded, and for how long.
func _write_armies() -> void:
	var m = theatre.m
	var k := size.y / 900.0
	var f := face()
	if theatre._dist > 330.0 and theatre.ink.map_layer != "supply":
		for a in m.armies:
			if a.team != m.side or a.line.size() < 2:
				continue
			var q := Command.along(a.line, Command.length(a.line) * 0.5)
			var p: Vector2 = theatre.on_screen(q[0] + Vector2(-92.0 if m.side == 0 else 92.0, 0.0))
			var text: String = a.name.to_upper()
			var fs := roundi((15.0 if a.led else 12.0) * k)
			var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			p.x -= w if m.side == 0 else 0.0
			draw_string_outline(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, roundi(5 * k), Color(0.02, 0.02, 0.02, 0.8))
			draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.76, 0.36) if a.led else Color(0.86, 0.86, 0.82, 0.85))
	for p in m.pockets:
		var there: Array = p.who.filter(func(i): return theatre.shown(i) and m.units[i].men > 0)
		if there.size() < 2:
			continue
		var text := "SURROUNDED, %s" % ("%d HOURS" % (m.hour - p.since) if m.hour - p.since < 48 else "%d DAYS" % ((m.hour - p.since) / 24))
		var fs := roundi(13.0 * k)
		var at: Vector2 = theatre.on_screen(p.p) + Vector2(-f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * 0.5, 42.0 * k)
		draw_string_outline(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, roundi(5 * k), Color(0.02, 0.02, 0.02, 0.85))
		draw_string(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.36, 0.24) if p.team == m.side else Color(1.0, 0.82, 0.36))


## The depots: a crate, and as much on its gauge as lies in it.
func _depots() -> void:
	var m = theatre.m
	var k := size.y / 900.0
	for n in m.points.size():
		if 0 not in m.sites[n] or m.held(n) != m.side:
			continue
		var p: Vector2 = theatre.on_screen(m.points[n]) + Vector2(0, -20) * k
		var full: float = 1.0 if m.base(n, m.side) else clampf(m.store[n] / m.FULL, 0.0, 1.0)
		var b := Rect2(p - Vector2(13, 13) * k, Vector2(26, 26) * k)
		draw_texture_rect(_tex["token_dark"], b, false)
		draw_texture_rect(_tex["i_oil"], Rect2(b.position + Vector2(6, 3) * k, Vector2(14, 14) * k), false, Color(0.9, 0.87, 0.76))
		_gauge(Rect2(b.position + Vector2(4, 19.5) * k, Vector2(18, 3.4) * k), full, Color(0.50, 0.74, 0.38))


func _stalk(e: Dictionary) -> void:
	var b: Rect2 = e.box
	var foot: Vector2 = e.foot
	var from := Vector2(b.get_center().x, b.end.y - 2.0)
	if foot.distance_to(from) > 7.0:
		draw_line(from, foot, Color(0, 0, 0, 0.55), 3.0, true)
		draw_line(from, foot, Color(0.86, 0.82, 0.70, 0.75) if not e.on else Color(0.98, 0.70, 0.28), 1.3, true)
	draw_circle(foot, 3.2, Color(0, 0, 0, 0.6))
	draw_circle(foot, 2.1, Color(0.9, 0.86, 0.74))


func _token(e: Dictionary) -> void:
	var u = theatre.m.units[e.i]
	var b: Rect2 = e.box
	var k := b.size.x / 74.0
	var a := 1.0 if e.seen else 0.58
	draw_texture_rect(_tex["shade"], b.grow_individual(8.5 * k, 6.0 * k, 8.5 * k, 9.5 * k), false, Color(1, 1, 1, a))
	if e.on:
		draw_rect(b.grow(3.0 * k), Color(0.98, 0.66, 0.24, 0.95), false, 2.6 * k)
		draw_rect(b.grow(5.5 * k), Color(0.98, 0.66, 0.24, 0.25), false, 3.0 * k)
	elif e.fights:
		var beat := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.006 + e.i)
		draw_rect(b.grow(2.0 * k), Color(1.0, 0.36, 0.14, 0.30 + 0.55 * beat), false, 2.0 * k)
	var far: bool = e.mine and not e.led  # one of ours, but under another command
	draw_texture_rect(_tex["token_%d" % u.team], b, false, Color(0.62, 0.64, 0.66, a) if far else Color(1, 1, 1, a))
	if e.led and theatre.m.cmd >= 0:
		draw_rect(Rect2(b.position + Vector2(1.5, 2.0) * k, Vector2(3.2, 43.0) * k), Color(0.98, 0.68, 0.26, a))
	var ink := Color(0.95, 0.91, 0.80, a)
	var sy := Rect2(b.position + Vector2(7, 7) * k, Vector2(30, 20) * k)  # the staff's sign for it
	draw_rect(sy, Color(0, 0, 0, 0.30 * a))
	var bar := maxf(1.3 * k, 1.0)
	draw_rect(sy, ink, false, bar)
	if u.arm:
		draw_texture_rect_region(_tex["s_arm"], sy.grow_individual(-3 * k, -3 * k, -3 * k, -3 * k), Rect2(4, 24, 88, 48), ink)
	else:
		draw_line(sy.position, sy.end, ink, bar, true)
		draw_line(Vector2(sy.end.x, sy.position.y), Vector2(sy.position.x, sy.end.y), ink, bar, true)
	var f := face()
	var num := ("%d" % u.id) if e.seen else "?"
	var fs := maxi(8, roundi(18.0 * k))
	draw_string(f, b.position + Vector2(40, 23.5) * k, num, HORIZONTAL_ALIGNMENT_CENTER, 29.0 * k, fs, ink)
	if e.seen:
		_gauge(Rect2(b.position + Vector2(7, 32) * k, Vector2(60, 3.6) * k), clampf(float(u.men) / maxf(u.full, 1.0), 0.0, 1.0), Color(0.56, 0.72, 0.36))
		_gauge(Rect2(b.position + Vector2(7, 37.4) * k, Vector2(60, 3.6) * k), clampf(u.morale / 100.0, 0.0, 1.0), Color(0.88, 0.64, 0.28))
		if u.dig > 45.0:  # dug in: the staff's toothed line under it
			var y := b.end.y + 2.5 * k
			for t in 6:
				draw_line(Vector2(b.position.x + (4 + t * 11.6) * k, y), Vector2(b.position.x + (11 + t * 11.6) * k, y), Color(0.04, 0.03, 0.02, 0.8), 3.4 * k)
				draw_line(Vector2(b.position.x + (4 + t * 11.6) * k, y), Vector2(b.position.x + (11 + t * 11.6) * k, y), Color(0.62, 0.50, 0.34), 2.0 * k)
	var sign_ := ""
	var col := Color.WHITE
	if e.cut:
		sign_ = "i_cut"
		col = Color(0.95, 0.24, 0.16)
	elif e.low:
		sign_ = "i_cut"
		col = Color(0.96, 0.66, 0.20)
	elif e.idle:
		sign_ = "i_idle"
		col = Color(0.93, 0.86, 0.66)
	if sign_ != "":
		var q := b.position + Vector2(74.0 - 3.0, 3.0) * k
		draw_circle(q, 8.6 * k, Color(0.03, 0.03, 0.035, 0.95))
		draw_texture_rect(_tex[sign_], Rect2(q - Vector2.ONE * 6.6 * k, Vector2.ONE * 13.2 * k), false, col)


func _gauge(r: Rect2, v: float, col: Color) -> void:
	draw_rect(r, Color(0.02, 0.02, 0.025, 0.78))
	draw_rect(Rect2(r.position, Vector2(r.size.x * v, r.size.y)), col if v > 0.3 else Color(0.84, 0.24, 0.15))


func _write_towns() -> void:
	var m = theatre.m
	var k := size.y / 900.0
	var d: float = theatre._dist
	var least := 3 if d > 430.0 else (2 if d > 210.0 else 1)
	var f := serif()
	var taken: Array = []
	for e in list:
		if e.get("vis", false) and e.has("box"):
			taken.append(e.box)
	var view := Rect2(Vector2(-60, -20), size + Vector2(120, 40))
	for t in _cities:
		if t.size < least:
			break
		if d > 1000.0 and t.size == 3 and t.city >= 0 and t.city not in m.objectives and t.name not in ["Riga", "Minsk", "Lviv", "Odesa", "Smolensk", "Königsberg", "Kharkiv", "Vilnius", "Brest", "Dnipro", "Orel", "Pskov", "Gomel", "Kaunas", "Lublin", "Chișinău"]:
			continue
		var p: Vector2 = theatre.on_screen(t.p)
		if not view.has_point(p):
			continue
		var goal: bool = t.city >= 0 and t.city in m.objectives
		var fs := roundi(([0, 12, 13.5, 16, 20][t.size] + (2.0 if d < 210.0 else 0.0)) * k)
		var w := f.get_string_size(t.name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var box := Rect2(p + Vector2(-w * 0.5, 5.0 * k), Vector2(w, fs * 1.2))
		var clash := false
		for r in taken:
			if (r as Rect2).intersects(box):
				clash = true
				break
		if clash and not goal:
			continue
		taken.append(box)
		if d > 300.0:
			var r: float = (1.4 + t.size * 0.75) * k
			draw_circle(p, r + 1.5 * k, Color(0, 0, 0, 0.75))
			draw_circle(p, r, Color(0.94, 0.90, 0.78))
		if goal:
			var ours: bool = m.held(t.city) == m.side
			var col := Color(0.45, 0.82, 0.45) if ours else Color(0.99, 0.72, 0.26)
			draw_arc(p, 11.0 * k, 0, TAU, 40, Color(0, 0, 0, 0.7), 5.0 * k, true)
			draw_arc(p, 11.0 * k, 0, TAU, 40, col, 2.6 * k, true)
			draw_texture_rect(_tex["i_star"], Rect2(box.position + Vector2(-fs * 1.15, fs * 0.08), Vector2.ONE * fs), false, col)
		var base := box.position + Vector2(0.0, fs)
		draw_string_outline(f, base, t.name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(3, roundi(4.5 * k)), Color(0.02, 0.02, 0.02, 0.82))
		draw_string(f, base, t.name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.97, 0.94, 0.85) if t.size > 1 else Color(0.86, 0.83, 0.74))


# ---------------------------------------------------------------- the men and the tanks

## How tall they stand on the map: near by like models on a table, a little larger as the camera backs off.
func _size_of(_e: Dictionary) -> float:
	return clampf(theatre._dist * 0.040, 4.6, 8.0)


func _bring_up(on: Array, delta: float) -> void:
	var want := {}
	if theatre._dist < CLOSE:
		var seen: Array = on.filter(func(e): return e.seen)
		seen.sort_custom(func(a, b): return a.p.distance_squared_to(theatre._look) < b.p.distance_squared_to(theatre._look))
		for e in seen.slice(0, MOST):
			want[e.i] = e
	for i in _men.keys():
		if not want.has(i) or _men[i].arm != theatre.m.units[i].arm:
			_men[i].node.queue_free()
			_men.erase(i)
	var built := false
	for i in want:
		if not _men.has(i):
			if built:
				continue  # one in each picture, so that nothing stutters
			_men[i] = _enlist(i)
			built = true
		_stand(_men[i], want[i], delta)


func _enlist(i: int) -> Dictionary:
	var u = theatre.m.units[i]
	var fac: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/factions.json"))[["germany", "soviet"][u.team]]
	var node := Node3D.new()
	theatre.world.add_child(node)
	var out := {"node": node, "arm": u.arm, "models": [], "yaw": 0.0 if u.team == 0 else PI, "at": Vector2.INF}
	out.yaw = -PI * 0.5 if u.team == 0 else PI * 0.5
	if u.arm:
		var best := ""
		for q in u.kinds:
			if u.kinds[q] > 0 and _rows.has(q) and (best == "" or u.kinds[q] > u.kinds[best]):
				best = q
		if best != "":
			var t := TankModel.new()
			t.height_fn = func(_x, _z = 0.0) -> float: return 0.0
			node.add_child(t)
			t.build(_rows[best], fac, 100 + i)
			out.models.append(t)
	else:
		for k in 3:
			var s := SoldierModel.new()
			s.height_fn = func(_x, _z = 0.0) -> float: return 0.0
			node.add_child(s)
			s.build(fac, ["rifle", "smg", "rifle"][k], ["rifleman", "officer", "rifleman"][k], {"rank": ["private", "nco", "private"][k], "seed": i * 31 + k, "weapon_name": [["Kar98k", "MP40", "Kar98k"], ["Mosin-Nagant 91/30", "PPSh-41", "Mosin-Nagant 91/30"]][u.team][k]})
			s.go_on_stage()
			s.position = [Vector3(-0.72, 0, 0.25), Vector3(0, 0, -0.45), Vector3(0.72, 0, 0.35)][k]
			s._home = s.transform
			out.models.append(s)
	return out


func _stand(d: Dictionary, e: Dictionary, delta: float) -> void:
	var u = theatre.m.units[e.i]
	var tall := _size_of(e)
	var go: bool = not u.route.is_empty() and not e.fights and theatre.tempo > 0.0
	var way: Vector2 = Vector2.ZERO
	if e.fights:
		var f = theatre.m.fight_of(e.i)
		var foe: int = f.d if f.d != e.i else f.a[0]
		way = theatre.m.units[foe].p - u.p
	elif not u.route.is_empty():
		way = u.route[0] - e.p
		if way.length() < 1.0 and u.route.size() > 1:
			way = u.route[1] - e.p
	if way.length() > 0.5:
		d.yaw = lerp_angle(d.yaw, atan2(-way.x, -way.y), 1.0 - exp(-delta * 4.0))
	var s := tall / (1.9 if d.arm else 1.06)
	if d.arm:
		s = tall / lerpf(1.25, 2.1, smoothstep(80.0, 220.0, theatre._dist))
	d.node.transform = Transform3D(Basis(Vector3.UP, d.yaw).scaled(Vector3.ONE * s), Country.at(e.p, 0.05))
	for k in d.models.size():
		var o = d.models[k]
		if d.arm:
			o.tick(delta, 3.0 if go else 0.0)
		else:
			var p := {"pose": "kneel" if e.fights else "stand", "gun": "aim" if e.fights else "low", "moving": go, "speed": 1.5 if go else 0.0, "reload_t": -1.0, "edge": 0.5}
			o.animate(delta, p)


# ---------------------------------------------------------------- smoke over the fights

func _smoke() -> void:
	var live := {}
	for f in theatre.m.fights:
		if not theatre.shown(f.d):
			continue
		live[f.d] = true
		if not _smokes.has(f.d) and _vfx != null and _smokes.size() < 10:
			var h := Node3D.new()
			theatre.world.add_child(h)
			h.position = Country.at(theatre.m.units[f.d].p + Vector2(randf_range(-4, 4), randf_range(-3, 3)))
			_vfx.carry(h, Vector2(3.4, 17.0), Color(0.16, 0.15, 0.14), 1.0, 0.5, true)
			_smokes[f.d] = h
	for i in _smokes.keys():
		if not live.has(i):
			_smokes[i].queue_free()
			_smokes.erase(i)
