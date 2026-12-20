class_name UkrBuild
extends RefCounted
## Turns the village plan into buildings: whitewashed clay khatas under straw, log
## granaries, plank barns, a wooden church, the kolkhoz cowshed, wattle fences, wells,
## haystacks, orchards and the field works of 1941 (sandbags, wire, hedgehogs, bunkers).
## Everything is axis-aligned and placed on whole or half metres so the walls fall on
## the walkability grid exactly.

const WHITE := Color(0.87, 0.85, 0.79)
const WHITE_OLD := Color(0.78, 0.76, 0.7)
const BASE_BAND := Color(0.36, 0.27, 0.2)
const THATCH := Color(0.55, 0.47, 0.3)
const THATCH_OLD := Color(0.42, 0.36, 0.25)
const WOOD := Color(0.42, 0.32, 0.22)
const WOOD_DARK := Color(0.28, 0.21, 0.15)
const WOOD_GREY := Color(0.44, 0.41, 0.37)
const LOG := Color(0.45, 0.34, 0.22)
const BRICK := Color(0.56, 0.31, 0.23)
const SLATE := Color(0.43, 0.45, 0.46)
const CLAY_FLOOR := Color(0.36, 0.29, 0.22)
const STRAW := Color(0.62, 0.53, 0.31)
const SANDBAG := Color(0.5, 0.45, 0.33)
const EARTH := Color(0.27, 0.23, 0.16)
const IRON := Color(0.2, 0.2, 0.19)
const TRIMS := [Color(0.3, 0.48, 0.66), Color(0.28, 0.46, 0.33), Color(0.62, 0.22, 0.18), Color(0.3, 0.38, 0.6)]

const WIN_W := 1.1
const WIN_BOT := 0.95
const WIN_TOP := 1.85
const DOOR_W := 1.4
const DOOR_TOP := 2.05

var mgr: Structures
var terrain
var rng := RandomNumberGenerator.new()

const PROP_DIR := "res://assets/models/props/"
static var _prop_cache := {}


static func _load_prop(id: String) -> PackedScene:
	if _prop_cache.has(id):
		return _prop_cache[id]
	var path := PROP_DIR + id + ".glb"
	var ps: PackedScene = load(path) if ResourceLoader.exists(path) else null
	_prop_cache[id] = ps
	return ps


static func _spawn_prop(b: Building, id: String, world_pos: Vector3, yaw := 0.0, vis_end := 95.0) -> bool:
	var ps := _load_prop(id)
	if ps == null:
		return false
	var inst := ps.instantiate()
	if not (inst is Node3D):
		inst.free()
		return false
	var n := inst as Node3D
	n.position = world_pos - b.position
	n.rotation.y = yaw
	var stack: Array = [n]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			(cur as MeshInstance3D).visibility_range_end = vis_end
		for ch in cur.get_children():
			stack.append(ch)
	b.add_child(n)
	return true


func build_plan(structures: Structures, ground, plan: Array, seed_v: int) -> void:
	mgr = structures
	terrain = ground
	rng.seed = seed_v
	for e in plan:
		match str(e["t"]):
			"khata":
				khata(e)
			"komora":
				log_store(e)
			"khliv":
				plank_barn(e)
			"barn":
				cowshed(e)
			"church":
				church(e)
			"fence":
				fence(e)
			"haystack":
				haystack(e)
			"well":
				well(e)
			"trees":
				trees(e)
			"sandbags":
				sandbags(e)
			"nest":
				mg_nest(e)
			"wire":
				wire(e)
			"hedgehogs":
				hedgehogs(e)
			"bunker":
				bunker(e)
			"tractor":
				tractor(e)
			"cart":
				cart(e)
			"logpile":
				logpile(e)
			"abatis":
				abatis(e)
	for b in mgr.buildings:
		b.rebuild()


func _gy(x: float, z: float) -> float:
	return terrain.height_at(x, z)


# ---------------------------------------------------------------- walls

## A straight wall from s0 to s1 along x (at z = fixed) or along z (at x = fixed),
## split into pieces of at most `seg` metres, with door and window openings.
## out: +1/-1, which side is outside. style: white, log, plank, brick.
func wall_line(b: Building, along_x: bool, fixed: float, s0: float, s1: float, base: float, h: float, t: float,
		openings: Array, kind: String, col: Color, out: float, style: String, trim: Color, counts := true, seg := 2.6) -> void:
	openings.sort_custom(func(a, c): return a["a"] < c["a"])
	var cur := s0
	for o in openings:
		if o["a"] > cur:
			_solid_run(b, along_x, fixed, cur, o["a"], base, 0.0, h, t, kind, col, out, style, counts, seg)
		var sill := -1
		if o["bot"] > 0.0:
			sill = _wall_piece(b, along_x, fixed, o["a"], o["b"], base, 0.0, o["bot"], t, kind, col, out, style, counts, "vault")
		var lintel := -1
		if o["top"] < h:
			lintel = _wall_piece(b, along_x, fixed, o["a"], o["b"], base, o["top"], h, t, kind, col, out, style, counts, "none")
		if o["type"] == "window":
			var wdeps: Array = []
			if sill >= 0:
				wdeps.append(sill)
			if lintel >= 0:
				wdeps.append(lintel)
			_window_decor(b, along_x, fixed, (o["a"] + o["b"]) * 0.5, o["b"] - o["a"], base, o["bot"], o["top"], t, out, trim, sill if sill >= 0 else lintel, wdeps)
		elif o["type"] == "door":
			var ddeps: Array = [lintel] if lintel >= 0 else []
			_door_decor(b, along_x, fixed, (o["a"] + o["b"]) * 0.5, o["b"] - o["a"], base, o["top"], t, out, trim, lintel, ddeps)
		cur = o["b"]
	if cur < s1:
		_solid_run(b, along_x, fixed, cur, s1, base, 0.0, h, t, kind, col, out, style, counts, seg)


func _solid_run(b: Building, along_x: bool, fixed: float, a: float, c: float, base: float, y0: float, y1: float, t: float,
		kind: String, col: Color, out: float, style: String, counts: bool, seg: float) -> void:
	var n := maxi(1, ceili((c - a) / seg - 0.01))
	var step := (c - a) / n
	for i in range(n):
		_wall_piece(b, along_x, fixed, a + step * i, a + step * (i + 1), base, y0, y1, t, kind, col, out, style, counts, "block")


func _wall_piece(b: Building, along_x: bool, fixed: float, a: float, c: float, base: float, y0: float, y1: float, t: float,
		kind: String, col: Color, out: float, style: String, counts: bool, nav: String) -> int:
	var length := c - a
	if length < 0.05 or y1 - y0 < 0.05:
		return -1
	var mid := (a + c) * 0.5
	var centre: Vector3
	var size: Vector3
	if along_x:
		centre = Vector3(mid, base + (y0 + y1) * 0.5, fixed)
		size = Vector3(length, y1 - y0, t)
	else:
		centre = Vector3(fixed, base + (y0 + y1) * 0.5, mid)
		size = Vector3(t, y1 - y0, length)
	var low_wall := y0 <= 0.01 and y1 <= 1.05
	var piece_nav := nav
	if nav == "vault" and not low_wall:
		piece_nav = "block"
	if y0 > 0.01:
		piece_nav = "none"  # above a door or window: nothing on the floor
	var i := b.add_piece(centre, size, kind, {"nav": piece_nav, "wall": counts and y0 <= 0.01, "col": col,
		"soft": kind in ["plank", "wattle"] and y0 <= 0.01})
	var c2 := col.darkened(rng.randf_range(0.0, 0.06))
	match style:
		"white":
			b.add_box_op(centre, size, c2, i, 0.22)
			if y0 <= 0.01:
				# The dark clay plinth (prizba) along the foot of the wall, outside.
				var pc := centre
				var ps := size
				var o := Vector3(0, 0, out * 0.07) if along_x else Vector3(out * 0.07, 0, 0)
				pc.y = base + 0.2
				ps.y = 0.4
				if along_x:
					ps.z += 0.14
				else:
					ps.x += 0.14
				b.add_box_op(pc + o, ps, BASE_BAND, i, 0.1, 0)
		"log":
			b.add_box_op(centre, size, c2.darkened(0.1), i, 0.0, 2)
			var lr := 0.13
			var y := y0 + lr
			var k := 0
			while y < y1 - 0.02:
				var lc := c2.lightened(0.05) if k % 2 == 0 else c2.darkened(0.06)
				var ext := 0.18 if counts else 0.0
				var p0 := Vector3(a - ext, base + y, fixed) if along_x else Vector3(fixed, base + y, a - ext)
				var p1 := Vector3(c + ext, base + y, fixed) if along_x else Vector3(fixed, base + y, c + ext)
				b.add_op(func(g): g.log_between(p0, p1, lr, lc, 5), i, 0)
				y += lr * 1.9
				k += 1
		"plank":
			b.add_box_op(centre, size, c2, i, 0.15, 1)
			var nb := int(length / 0.22)
			for k in range(nb):
				if k % 2 == 1:
					continue
				var bx := a + (k + 0.5) * length / nb
				var bc := Vector3(bx, centre.y, fixed + out * (t * 0.5 + 0.01)) if along_x else Vector3(fixed + out * (t * 0.5 + 0.01), centre.y, bx)
				var bs := Vector3(0.1, size.y, 0.02) if along_x else Vector3(0.02, size.y, 0.1)
				b.add_box_op(bc, bs, c2.darkened(0.12), i, 0.1, 0)
		"brick":
			b.add_box_op(centre, size, c2, i, 0.12)
			# Mortar courses every few rows, on the outside.
			var yy := y0 + 0.32
			while yy < y1 - 0.1:
				var mc := Vector3(mid, base + yy, fixed + out * (t * 0.5 + 0.005)) if along_x else Vector3(fixed + out * (t * 0.5 + 0.005), base + yy, mid)
				var ms := Vector3(length, 0.025, 0.012) if along_x else Vector3(0.012, 0.025, length)
				b.add_box_op(mc, ms, Color(0.66, 0.6, 0.52), i, 0.0, 0)
				yy += 0.45
		_:
			b.add_box_op(centre, size, c2, i, 0.15)
	return i


func _w(along_x: bool, fixed: float, a: float, y: float, n: float, out: float) -> Vector3:
	return Vector3(a, y, fixed + n * out) if along_x else Vector3(fixed + n * out, y, a)


func _sz(along_x: bool, along: float, h: float, depth: float) -> Vector3:
	return Vector3(along, h, depth) if along_x else Vector3(depth, h, along)


## Carved frame, cross bars and open painted shutters (outside), plain frame inside.
## Tied to BOTH sill & lintel via `deps` so frames/bars NEVER float when upper wall or roof collapses!
func _window_decor(b: Building, ax: bool, fixed: float, mid: float, w: float, base: float, bot: float, top: float, t: float, out: float, trim: Color, piece: int, deps: Array = []) -> void:
	var y0 := base + bot
	var y1 := base + top
	var hh := y1 - y0
	var face := t * 0.5 + 0.03
	var fw := 0.09
	var ops: Array = []
	# Frame (jambs, sill, head) on both faces.
	for side: float in [1.0, -1.0]:
		var n := face * side
		var col := trim if side > 0.0 else WOOD
		ops.append([_w(ax, fixed, mid - w * 0.5 - fw * 0.5, (y0 + y1) * 0.5, n, out), _sz(ax, fw, hh + fw * 2.0, 0.05), col])
		ops.append([_w(ax, fixed, mid + w * 0.5 + fw * 0.5, (y0 + y1) * 0.5, n, out), _sz(ax, fw, hh + fw * 2.0, 0.05), col])
		ops.append([_w(ax, fixed, mid, y0 - fw * 0.5, n, out), _sz(ax, w + fw * 2.4, fw, 0.08), col])
		ops.append([_w(ax, fixed, mid, y1 + fw * 0.5, n, out), _sz(ax, w + fw * 2.0, fw, 0.05), col])
	# Cross bars in the middle of the wall.
	ops.append([_w(ax, fixed, mid, (y0 + y1) * 0.5, 0.0, out), _sz(ax, 0.05, hh, 0.05), WOOD_GREY])
	ops.append([_w(ax, fixed, mid, y0 + hh * 0.62, 0.0, out), _sz(ax, w, 0.05, 0.05), WOOD_GREY])
	# Carved head (lishtva): a stepped crown above the window.
	ops.append([_w(ax, fixed, mid, y1 + 0.17, face + 0.01, out), _sz(ax, w + 0.42, 0.12, 0.05), trim])
	ops.append([_w(ax, fixed, mid, y1 + 0.28, face + 0.01, out), _sz(ax, w * 0.55, 0.1, 0.05), trim.lightened(0.15)])
	# Shutters, swung open against the wall.
	var sw := w * 0.5
	for s in [-1.0, 1.0]:
		var sc := _w(ax, fixed, mid + s * (w * 0.5 + fw + sw * 0.5 + 0.02), (y0 + y1) * 0.5, face + 0.03, out)
		ops.append([sc, _sz(ax, sw, hh, 0.04), trim])
		ops.append([sc + _w(ax, 0.0, 0.0, 0.0, 0.025, out) * Vector3(1, 0, 1) - Vector3(0, 0, 0), _sz(ax, sw * 0.55, hh * 0.55, 0.02), trim.lightened(0.25)])
	for o in ops:
		var oc: Vector3 = o[0]
		var os: Vector3 = o[1]
		var ocol: Color = o[2]
		b.add_op(func(g): g.box_at(oc, os, ocol, 0.0), piece, 0, "main", deps)


func _door_decor(b: Building, ax: bool, fixed: float, mid: float, w: float, base: float, top: float, t: float, out: float, trim: Color, piece: int, deps: Array = []) -> void:
	var face := t * 0.5 + 0.03
	var fw := 0.1
	var hh := top
	for side: float in [1.0, -1.0]:
		var n := face * side
		var c_side := trim if side > 0.0 else WOOD
		var p1 := _w(ax, fixed, mid - w * 0.5 - fw * 0.5, base + hh * 0.5, n, out)
		var s1 := _sz(ax, fw, hh, 0.06)
		var p2 := _w(ax, fixed, mid + w * 0.5 + fw * 0.5, base + hh * 0.5, n, out)
		var p3 := _w(ax, fixed, mid, base + hh + fw * 0.5, n, out)
		var s3 := _sz(ax, w + fw * 2.0, fw, 0.06)
		b.add_op(func(g): g.box_at(p1, s1, c_side, 0.0), piece, 0, "main", deps)
		b.add_op(func(g): g.box_at(p2, s1, c_side, 0.0), piece, 0, "main", deps)
		b.add_op(func(g): g.box_at(p3, s3, c_side, 0.0), piece, 0, "main", deps)
	# The door leaf, swung open inwards against the wall.
	var hinge := mid - w * 0.5
	var leaf_c := _w(ax, fixed, hinge + 0.04, base + hh * 0.48, -(t * 0.5 + w * 0.5), out)
	var leaf_s := Vector3(0.05, hh * 0.95, w) if ax else Vector3(w, hh * 0.95, 0.05)
	b.add_op(func(g): g.box_at(leaf_c, leaf_s, WOOD_DARK, 0.1), piece, 0, "main", deps)
	# A step in front of the door.
	b.add_box_op(_w(ax, fixed, mid, base + 0.06, t * 0.5 + 0.35, out), _sz(ax, w + 0.3, 0.12, 0.6), Color(0.4, 0.38, 0.35), -1, 0.0, 0)


## Openings for one side: a door, and windows spread evenly between the corners.
func _openings(s0: float, s1: float, door: bool, windows: int, door_at := INF) -> Array:
	var out: Array = []
	var span := s1 - s0
	var mid := (s0 + s1) * 0.5
	if door:
		var dc := floorf(door_at if door_at != INF else mid) + 0.5
		out.append({"a": dc - DOOR_W * 0.5, "b": dc + DOOR_W * 0.5, "bot": 0.0, "top": DOOR_TOP, "type": "door"})
	if windows > 0:
		for k in range(windows):
			var wc := floorf(s0 + span * (k + 1.0) / (windows + 1.0)) + 0.5
			var clash := false
			for o in out:
				if absf(wc - (o["a"] + o["b"]) * 0.5) < 2.0:
					clash = true
			if clash or wc - WIN_W * 0.5 < s0 + 0.6 or wc + WIN_W * 0.5 > s1 - 0.6:
				continue
			out.append({"a": wc - WIN_W * 0.5, "b": wc + WIN_W * 0.5, "bot": WIN_BOT, "top": WIN_TOP, "type": "window"})
	return out


## Four walls round a w x d rectangle (outer edge) centred on c.
## doors / windows: per side ("n", "s", "e", "w"): bool / count.
func four_walls(b: Building, c: Vector2, w: float, d: float, base: float, h: float, t: float, doors: Dictionary,
		windows: Dictionary, kind: String, col: Color, style: String, trim: Color) -> void:
	var hx := w * 0.5 - t * 0.5
	var hz := d * 0.5 - t * 0.5
	# North and south walls run the full width; east and west fit between them.
	wall_line(b, true, c.y - hz, c.x - w * 0.5, c.x + w * 0.5, base, h, t,
		_openings(c.x - hx, c.x + hx, doors.get("n", false), windows.get("n", 0), doors.get("n_at", INF)), kind, col, -1.0, style, trim)
	wall_line(b, true, c.y + hz, c.x - w * 0.5, c.x + w * 0.5, base, h, t,
		_openings(c.x - hx, c.x + hx, doors.get("s", false), windows.get("s", 0), doors.get("s_at", INF)), kind, col, 1.0, style, trim)
	wall_line(b, false, c.x - hx, c.y - hz + t * 0.5, c.y + hz - t * 0.5, base, h, t,
		_openings(c.y - hz + t, c.y + hz - t, doors.get("w", false), windows.get("w", 0), doors.get("w_at", INF)), kind, col, -1.0, style, trim)
	wall_line(b, false, c.x + hx, c.y - hz + t * 0.5, c.y + hz - t * 0.5, base, h, t,
		_openings(c.y - hz + t, c.y + hz - t, doors.get("e", false), windows.get("e", 0), doors.get("e_at", INF)), kind, col, 1.0, style, trim)
	b.footprint = Rect2(c.x - hx + t * 0.5, c.y - hz + t * 0.5, (hx - t * 0.5) * 2.0, (hz - t * 0.5) * 2.0)
	b.has_interior = true


func _roof_piece(b: Building, c: Vector2, w: float, d: float, base: float, h: float, kind: String) -> void:
	# Something solid up there, so a man on the hill cannot see through the roof.
	b.add_piece(Vector3(c.x, base + h + 0.45, c.y), Vector3(w, 0.7, d), kind, {"nav": "none", "roof": true, "rubble": "none", "col": THATCH})


func _floor(b: Building, col: Color) -> void:
	var r := b.footprint
	var fc := Vector3(r.get_center().x, b.floor_y + 0.03, r.get_center().y)
	b.add_box_op(fc, Vector3(r.size.x, 0.06, r.size.y), col, -1, 0.0, 0)


# ---------------------------------------------------------------- khata

## The Ukrainian cottage: whitewashed clay walls on a dark plinth, painted window
## frames and shutters, a heavy straw hip roof, and inside the big white stove, the
## benches along the walls, the icon corner with its embroidered towel, a bed and a chest.
func khata(e: Dictionary) -> void:
	var c: Vector2 = e["c"]
	var w := float(e.get("w", 11))
	var d := float(e.get("d", 7))
	var base := _gy(c.x, c.y)
	var b := mgr.new_building("khata", Vector3(c.x, base, c.y))
	var ruined := bool(e.get("ruined", false))
	var door: String = e.get("door", "s")
	var t := 0.4
	var h := 2.7 if not ruined else rng.randf_range(1.1, 1.7)
	var trim: Color = TRIMS[rng.randi() % TRIMS.size()]
	var white := WHITE.lerp(WHITE_OLD, rng.randf())
	var doors := {door: true}
	# The door sits towards one end, into the entrance hall (sini).
	var long_x := w >= d
	var sini_left := rng.randf() < 0.5
	var door_off := (w * 0.5 - 1.9) * (-1.0 if sini_left else 1.0)
	if door in ["n", "s"]:
		doors[door + "_at"] = c.x + door_off
	else:
		doors[door + "_at"] = c.y + ((d * 0.5 - 1.9) * (-1.0 if sini_left else 1.0))
	var wins := {"n": 2, "s": 2, "e": 1, "w": 1}
	if long_x:
		wins[door] = 2
	# Belarusian houses: bare horizontal logs, white carved frames, a steep gable roof.
	var log_style := str(e.get("style", "")) == "log"
	var wall_kind := "log" if log_style else "clay"
	var wall_col: Color = LOG.lerp(WOOD_GREY, rng.randf() * 0.6) if log_style else white
	var wall_style := "log" if log_style else "white"
	if log_style:
		trim = [Color(0.86, 0.85, 0.8), Color(0.3, 0.45, 0.62), Color(0.86, 0.85, 0.8)][rng.randi() % 3]
	four_walls(b, c, w, d, base, h, t, doors, wins, wall_kind, wall_col, wall_style, trim)
	if ruined:
		b.soot = 0.8
		_rubble_inside(b, Color(0.3, 0.26, 0.2))
		return
	_floor(b, CLAY_FLOOR)
	var r := b.footprint
	# Partition between the hall (sini) and the main room, with a doorway.
	var sx := r.position.x + 2.6 if sini_left else r.end.x - 2.6
	if long_x and door in ["n", "s"]:
		var px := floorf(sx) + 0.5
		var pd := floorf(r.get_center().y) + 0.5
		wall_line(b, false, px, r.position.y, r.end.y, base, h, 0.24,
			[{"a": pd - 0.6, "b": pd + 0.6, "bot": 0.0, "top": 2.0, "type": "gap"}], wall_kind, wall_col, 1.0, wall_style, trim, false)
	# The stove (pich) in the main room's corner by the partition, mouth to the front.
	var main_x0 := (sx + 0.4) if sini_left else r.position.x
	var main_x1 := r.end.x if sini_left else (sx - 0.4)
	var back_z := r.position.y if door == "s" else r.end.y
	var front_sign := 1.0 if door == "s" else -1.0
	var stove_x := (main_x0 + 0.9) if sini_left else (main_x1 - 0.9)
	var stove := Vector3(stove_x, base + 0.85, back_z + front_sign * 0.95)
	var si := b.add_piece(stove, Vector3(1.8, 1.7, 1.9), "stove", {"nav": "block", "col": white})
	if not _spawn_prop(b, "pich_stove", Vector3(stove.x, base, stove.z), 0.0 if front_sign > 0.0 else PI, 75.0):
		b.add_box_op(stove, Vector3(1.8, 1.7, 1.9), white.lightened(0.05), si, 0.12, 0)
		b.add_box_op(stove + Vector3(0, 0.05, front_sign * 0.93), Vector3(0.7, 0.45, 0.1), Color(0.08, 0.07, 0.06), si, 0.0, 0)  # the mouth
		b.add_box_op(stove + Vector3(0, 0.9, -front_sign * 0.3), Vector3(1.6, 0.1, 1.2), white.darkened(0.05), si, 0.0, 0)
		b.add_box_op(stove + Vector3(0, 0.35, front_sign * 1.25), Vector3(1.8, 0.45, 0.6), white.darkened(0.04), si, 0.05, 0)  # the ledge
		for k in range(3):
			var pot := stove + Vector3(-0.5 + k * 0.45, 0.85, front_sign * 0.6)
			b.add_op(func(g): g.cyl(pot, 0.13, 0.25, Color(0.55, 0.32, 0.18), 7, 0.09), si, 0)
	# Chimney up through the roof.
	var chim := Vector3(stove.x, base + h + 1.4, stove.z)
	b.add_box_op(chim, Vector3(0.55, 2.0, 0.55), white.darkened(0.1), -1, 0.2, 1, "roof")
	b.add_box_op(chim + Vector3(0, 1.05, 0), Vector3(0.65, 0.12, 0.65), Color(0.25, 0.22, 0.2), -1, 0.0, 1, "roof")
	# The icon corner (pokut): diagonally opposite the stove. Table, benches, icon, towel.
	var px2 := main_x1 - 0.5 if sini_left else main_x0 + 0.5
	var pz := r.end.y - 0.5 if door == "s" else r.position.y + 0.5
	var inward_x := -1.0 if sini_left else 1.0
	var inward_z := -1.0 if door == "s" else 1.0
	var table := Vector3(px2 + inward_x * 1.1, base, pz + inward_z * 1.1)
	if not _spawn_prop(b, "table_benches", table, 0.0, 75.0):
		b.add_box_op(table + Vector3(0, 0.76, 0), Vector3(1.4, 0.07, 0.9), WOOD, -1, 0.0, 0)
		for lx in [-0.6, 0.6]:
			for lz in [-0.38, 0.38]:
				b.add_box_op(table + Vector3(lx, 0.37, lz), Vector3(0.07, 0.74, 0.07), WOOD_DARK, -1, 0.0, 0)
		b.add_box_op(table + Vector3(0, 0.81, 0), Vector3(0.8, 0.02, 0.92), Color(0.9, 0.88, 0.82), -1, 0.0, 0)  # tablecloth
		b.add_op(func(g): g.cyl(table + Vector3(0.3, 0.8, 0.1), 0.1, 0.18, Color(0.5, 0.3, 0.18), 7, 0.07), -1, 0)
		b.add_box_op(table + Vector3(-0.25, 0.85, -0.1), Vector3(0.3, 0.1, 0.18), Color(0.55, 0.4, 0.22), -1, 0.0, 0)  # bread
	# Benches along both walls of the corner.
	b.add_box_op(Vector3((main_x0 + main_x1) * 0.5, base + 0.45, pz), Vector3(minf((main_x1 - main_x0) * 0.8, 4.0), 0.07, 0.4), WOOD, -1, 0.0, 0)
	b.add_box_op(Vector3(px2, base + 0.45, r.get_center().y), Vector3(0.4, 0.07, r.size.y * 0.7), WOOD, -1, 0.0, 0)
	# The icon, high in the corner, under its embroidered towel (rushnyk).
	var icon := Vector3(px2 - inward_x * 0.12, base + 1.85, pz - inward_z * 0.12)
	if not _spawn_prop(b, "pokut_icon", Vector3(icon.x, base + 1.45, icon.z), atan2(inward_x, inward_z), 50.0):
		b.add_box_op(icon, Vector3(0.36, 0.46, 0.36), Color(0.55, 0.42, 0.2), -1, 0.0, 0)
		b.add_box_op(icon + Vector3(inward_x * 0.05, 0.0, inward_z * 0.05), Vector3(0.3, 0.38, 0.3), Color(0.25, 0.16, 0.1), -1, 0.0, 0)
		b.add_box_op(icon + Vector3(0, 0.3, 0), Vector3(0.6, 0.12, 0.6), Color(0.92, 0.9, 0.85), -1, 0.0, 0)
		for s in [-1.0, 1.0]:
			var drape := icon + (Vector3(s * 0.28 * inward_x, -0.05, 0.0) if s > 0.0 else Vector3(0.0, -0.05, -s * 0.28 * inward_z))
			b.add_box_op(drape + Vector3(0, -0.15, 0), Vector3(0.12, 0.6, 0.12), Color(0.92, 0.9, 0.85), -1, 0.0, 0)
			b.add_box_op(drape + Vector3(0, -0.4, 0), Vector3(0.13, 0.1, 0.13), Color(0.72, 0.12, 0.1), -1, 0.0, 0)
	# Bed with stacked pillows, beside the stove along the back wall.
	var bed := Vector3(stove.x - inward_x * 2.1, base, back_z + front_sign * 0.9)
	b.add_box_op(bed + Vector3(0, 0.3, 0), Vector3(1.9, 0.35, 1.4), WOOD_DARK, -1, 0.0, 0)
	b.add_box_op(bed + Vector3(0, 0.52, 0), Vector3(1.8, 0.12, 1.3), Color(0.82, 0.8, 0.74), -1, 0.0, 0)
	b.add_box_op(bed + Vector3(0, 0.55, front_sign * 0.66), Vector3(1.8, 0.22, 0.04), Color(0.7, 0.14, 0.12), -1, 0.0, 0)
	for k in range(3):
		b.add_box_op(bed + Vector3(-0.6, 0.66 + k * 0.14, -front_sign * 0.35), Vector3(0.6 - k * 0.1, 0.14, 0.4 - k * 0.06), Color(0.93, 0.92, 0.88), -1, 0.0, 0)
	# A painted dowry chest (skrynia) in the hall.
	var chest := Vector3((r.position.x + 1.2) if sini_left else (r.end.x - 1.2), base + 0.3, back_z + front_sign * 0.5)
	b.add_box_op(chest, Vector3(1.1, 0.6, 0.55), Color(0.24, 0.32, 0.5), -1, 0.0, 0)
	b.add_box_op(chest + Vector3(0, 0.0, front_sign * 0.28), Vector3(0.7, 0.25, 0.02), Color(0.75, 0.55, 0.2), -1, 0.0, 0)
	# Straw hip roof with a deep overhang; the ridge cap darker.
	var ov := 0.65
	var roof_base := base + h
	var rw := w + ov * 2.0
	var rd := d + ov * 2.0
	var rh := 2.6 + rng.randf_range(-0.2, 0.3)
	var straw := THATCH.lerp(THATCH_OLD, rng.randf())
	var rc := Vector3(c.x, roof_base - 0.25, c.y)
	if log_style:
		# Gable roof of boards (or straw), the gable end boarded with a carved fascia.
		var boards := rng.randf() < 0.6
		var rcol: Color = WOOD_GREY.darkened(0.2) if boards else straw
		b.add_op(func(g): g.gable_roof(rc + Vector3(0, 0.25, 0), rw, rd, rh + 0.3, rcol, wall_col.darkened(0.1), long_x, 0.08 if boards else 0.3), -1, 1, "roof")
		b.roof = "plank" if boards else "thatch"
		_roof_piece(b, c, w + 0.6, d + 0.6, base, h, "roof" if boards else "thatch")
		return
	b.add_op(func(g): g.hip_roof(rc, rw, rd, rh, straw, 0.32), -1, 1, "roof")
	b.add_op(func(g): g.hip_roof(rc + Vector3(0, 0.22, 0), rw - 0.5, rd - 0.5, rh - 0.12, straw.lightened(0.04), 0.05), -1, 0, "roof")
	var ridge := Vector3(c.x, roof_base - 0.25 + rh + 0.05, c.y)
	var rlen := absf(w - d) + 0.6
	b.add_box_op(ridge, Vector3(rlen if long_x else 0.5, 0.2, 0.5 if long_x else rlen), straw.darkened(0.25), -1, 0.0, 0, "roof")
	b.roof = "thatch"
	_roof_piece(b, c, w + 0.6, d + 0.6, base, h, "thatch")
	# A bench outside by the door, and pots drying on it.
	var bench_side := 1.0 if door == "s" else -1.0
	if door in ["n", "s"]:
		var bc := Vector3(c.x - door_off * 0.4, base + 0.42, c.y + bench_side * (d * 0.5 + 0.45))
		b.add_box_op(bc, Vector3(1.8, 0.07, 0.35), WOOD_GREY, -1, 0.0, 0)
		b.add_box_op(bc + Vector3(-0.75, -0.21, 0), Vector3(0.08, 0.42, 0.3), WOOD_DARK, -1, 0.0, 0)
		b.add_box_op(bc + Vector3(0.75, -0.21, 0), Vector3(0.08, 0.42, 0.3), WOOD_DARK, -1, 0.0, 0)


func _rubble_inside(b: Building, col: Color) -> void:
	var r := b.footprint
	var seed_v := rng.randi()
	var cc := Vector3(r.get_center().x, b.floor_y + 0.15, r.get_center().y)
	var rs := Vector3(r.size.x * 0.8, 0.3, r.size.y * 0.8)
	b.add_op(func(g): mgr._draw_bits(g, cc, rs, col, seed_v), -1, 0)
	# Charred roof beams across the walls.
	for k in range(2):
		var a := Vector3(r.position.x + rng.randf_range(0.5, r.size.x - 0.5), b.floor_y + rng.randf_range(0.1, 1.0), r.position.y)
		var e2 := a + Vector3(rng.randf_range(-1.5, 1.5), rng.randf_range(-0.2, 0.6), r.size.y)
		b.add_op(func(g): g.log_between(a, e2, 0.1, Color(0.15, 0.12, 0.1), 5), -1, 0)


# ---------------------------------------------------------------- outbuildings

## Granary (komora): horizontal logs notched at the corners, on stone pads, plank roof.
func log_store(e: Dictionary) -> void:
	var c: Vector2 = e["c"]
	var w := float(e.get("w", 5))
	var d := float(e.get("d", 5))
	var base := _gy(c.x, c.y)
	var b := mgr.new_building("komora", Vector3(c.x, base, c.y))
	var h := 2.4
	var door: String = e.get("door", "s")
	four_walls(b, c, w, d, base, h, 0.3, {door: true}, {}, "log", LOG.lerp(WOOD_GREY, rng.randf() * 0.5), "log", WOOD)
	_floor(b, WOOD_DARK)
	var r := b.footprint
	# Sacks and barrels.
	for k in range(3):
		var p := Vector3(r.position.x + 0.6 + k * 0.7, base + 0.3, r.position.y + 0.6)
		b.add_op(func(g): g.cyl(p, 0.3, 0.6, Color(0.6, 0.55, 0.42), 7, 0.22), -1, 0)
	var bp := Vector3(r.end.x - 0.6, base, r.end.y - 0.7)
	b.add_op(func(g): g.cyl(bp, 0.35, 0.85, WOOD, 8, 0.33), -1, 0)
	b.add_op(func(g): g.cyl(bp + Vector3(0, 0.2, 0), 0.37, 0.05, IRON, 8), -1, 0)
	b.add_op(func(g): g.cyl(bp + Vector3(0, 0.65, 0), 0.36, 0.05, IRON, 8), -1, 0)
	var along_x := w >= d
	var roof_c := Vector3(c.x, base + h, c.y)
	var gcol := WOOD.darkened(0.1)
	var rk: String = e.get("roof", "plank")
	if rk == "thatch":
		b.add_op(func(g): g.gable_roof(roof_c - Vector3(0, 0.2, 0), w + 1.0, d + 1.0, 2.0, THATCH_OLD, gcol, along_x, 0.3), -1, 1, "roof")
		b.roof = "thatch"
	else:
		b.add_op(func(g): g.gable_roof(roof_c, w + 0.8, d + 0.8, 1.6, WOOD_GREY.darkened(0.15), gcol, along_x, 0.06), -1, 1, "roof")
		b.roof = "plank"
	_roof_piece(b, c, w + 0.4, d + 0.4, base, h, "roof" if b.roof == "plank" else "thatch")


## Barn / shed (khliv): vertical plank walls, a wide door, straw gable roof, hay inside.
func plank_barn(e: Dictionary) -> void:
	var c: Vector2 = e["c"]
	var w := float(e.get("w", 7))
	var d := float(e.get("d", 5))
	var base := _gy(c.x, c.y)
	var b := mgr.new_building("khliv", Vector3(c.x, base, c.y))
	var h := 2.5
	var door: String = e.get("door", "s")
	var t := 0.16
	var hx := w * 0.5 - t * 0.5
	var hz := d * 0.5 - t * 0.5
	var col := WOOD.lerp(WOOD_GREY, rng.randf())
	var big := func(s0: float, s1: float) -> Array:
		var m := floorf((s0 + s1) * 0.5) + 0.5
		return [{"a": m - 1.3, "b": m + 1.3, "bot": 0.0, "top": 2.2, "type": "gap"}]
	wall_line(b, true, c.y - hz, c.x - w * 0.5, c.x + w * 0.5, base, h, t, big.call(c.x - hx, c.x + hx) if door == "n" else [], "plank", col, -1.0, "plank", WOOD)
	wall_line(b, true, c.y + hz, c.x - w * 0.5, c.x + w * 0.5, base, h, t, big.call(c.x - hx, c.x + hx) if door == "s" else [], "plank", col, 1.0, "plank", WOOD)
	wall_line(b, false, c.x - hx, c.y - hz + t * 0.5, c.y + hz - t * 0.5, base, h, t, big.call(c.y - hz, c.y + hz) if door == "w" else [], "plank", col, -1.0, "plank", WOOD)
	wall_line(b, false, c.x + hx, c.y - hz + t * 0.5, c.y + hz - t * 0.5, base, h, t, big.call(c.y - hz, c.y + hz) if door == "e" else [], "plank", col, 1.0, "plank", WOOD)
	b.footprint = Rect2(c.x - hx + t, c.y - hz + t, (hx - t) * 2.0, (hz - t) * 2.0)
	b.has_interior = true
	_floor(b, Color(0.4, 0.35, 0.22))
	# A pile of hay in the back.
	var r := b.footprint
	var hay := Vector3(r.get_center().x, base, r.position.y + 1.0 if door == "s" else r.end.y - 1.0)
	var hs := rng.randi()
	b.add_op(func(g): g.blob(hay + Vector3(0, 0.3, 0), 1.3, STRAW, hs, 0.45), -1, 0)
	var along_x := w >= d
	b.add_op(func(g): g.gable_roof(Vector3(c.x, base + h - 0.15, c.y), w + 1.0, d + 1.0, 2.1, THATCH.lerp(THATCH_OLD, 0.5), col, along_x, 0.3), -1, 1, "roof")
	b.roof = "thatch"
	_roof_piece(b, c, w + 0.4, d + 0.4, base, h, "thatch")


## The kolkhoz cowshed: long brick walls, whitewashed corners, many small windows,
## big doors at both ends, a grey plank roof.
func cowshed(e: Dictionary) -> void:
	var c: Vector2 = e["c"]
	var w := float(e.get("w", 25))
	var d := float(e.get("d", 9))
	var base := _gy(c.x, c.y)
	var b := mgr.new_building("barn", Vector3(c.x, base, c.y))
	var h := 3.2
	var along_x := w >= d
	var doors := {"e": true, "w": true} if along_x else {"n": true, "s": true}
	var wins := {"n": int(w / 4.0), "s": int(w / 4.0), "e": 0, "w": 0} if along_x else {"e": int(d / 4.0), "w": int(d / 4.0), "n": 0, "s": 0}
	four_walls(b, c, w, d, base, h, 0.5, doors, wins, "brick", BRICK.lerp(BRICK.darkened(0.2), rng.randf()), "brick", WHITE)
	_floor(b, Color(0.33, 0.28, 0.2))
	# Lime-washed corner pilasters.
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			b.add_box_op(Vector3(c.x + sx * (w * 0.5 - 0.2), base + h * 0.5, c.y + sz * (d * 0.5 - 0.2)), Vector3(0.55, h, 0.55), WHITE_OLD, -1, 0.2, 0)
	# Stall rails down the length.
	var r := b.footprint
	if along_x:
		for zz in [r.position.y + 2.2, r.end.y - 2.2]:
			b.add_box_op(Vector3(r.get_center().x, base + 0.9, zz), Vector3(r.size.x - 2.0, 0.08, 0.08), WOOD, -1, 0.0, 0)
			var x := r.position.x + 1.5
			while x < r.end.x - 1.0:
				b.add_box_op(Vector3(x, base + 0.6, zz), Vector3(0.1, 1.2, 0.1), WOOD_DARK, -1, 0.0, 0)
				x += 2.2
	b.add_op(func(g): g.gable_roof(Vector3(c.x, base + h, c.y), w + 0.8, d + 0.8, 2.6, SLATE.lerp(WOOD_GREY, 0.4), BRICK, along_x, 0.08), -1, 1, "roof")
	b.roof = "plank"
	_roof_piece(b, c, w, d, base, h, "roof")


## The village church: three log frames in a row (narthex, nave, sanctuary), each
## crowned by a tented roof, a drum and a green onion dome with a cross.
func church(e: Dictionary) -> void:
	var c: Vector2 = e["c"]
	var base := _gy(c.x, c.y)
	var b := mgr.new_building("church", Vector3(c.x, base, c.y))
	var h := 4.6
	var t := 0.4
	var col := LOG.darkened(0.12)
	var trim := Color(0.75, 0.62, 0.3)
	var door: String = e.get("door", "s")
	# Frames: west 5x5, middle 7x7, east 5x5 along x (odd sizes keep the grid exact).
	var frames := [[c.x - 6.0, 5.0], [c.x, 7.0], [c.x + 6.0, 5.0]]
	var x0 := c.x - 8.5
	var x1 := c.x + 8.5
	# Long walls (north/south) broken where the frames step in and out.
	for side: float in [-1.0, 1.0]:
		var out := side
		for f in frames:
			var fx: float = f[0]
			var fs: float = f[1]
			var z := c.y + side * (fs * 0.5 - t * 0.5)
			var a: float = fx - (2.5 if fs < 6.0 else 3.5)
			var bb: float = fx + (2.5 if fs < 6.0 else 3.5)
			var ops: Array = []
			if fs > 6.0:
				var dside := "s" if side > 0.0 else "n"
				ops = _openings(a + 0.5, bb - 0.5, dside == door, 1 if dside == door else 2)
			else:
				ops = _openings(a + 0.5, bb - 0.5, false, 1)
			wall_line(b, true, z, a, bb, base, h, t, ops, "log", col, out, "log", trim)
		# Short steps between the frames.
		for xs in [c.x - 3.5 + t * 0.5, c.x + 3.5 - t * 0.5]:
			var z0 := c.y + side * (2.5 - t)
			var z1 := c.y + side * (3.5)
			wall_line(b, false, xs, minf(z0, z1), maxf(z0, z1), base, h, t, [], "log", col, side, "log", trim)
	# End walls.
	wall_line(b, false, x0 + t * 0.5, c.y - 2.5 + t, c.y + 2.5 - t, base, h, t, _openings(c.y - 2.0, c.y + 2.0, false, 1), "log", col, -1.0, "log", trim)
	wall_line(b, false, x1 - t * 0.5, c.y - 2.5 + t, c.y + 2.5 - t, base, h, t, [], "log", col, 1.0, "log", trim)
	b.footprint = Rect2(x0 + t, c.y - 2.5 + t, (x1 - x0) - t * 2.0, 5.0 - t * 2.0)
	b.has_interior = true
	_floor(b, WOOD_DARK)
	# Iconostasis screen across the sanctuary arch.
	var ix := c.x + 3.3
	b.add_box_op(Vector3(ix, base + 1.6, c.y), Vector3(0.12, 3.2, 4.0), Color(0.5, 0.35, 0.18), -1, 0.0, 0)
	for k in range(4):
		b.add_box_op(Vector3(ix - 0.08, base + 1.3 + (k % 2) * 1.0, c.y - 1.4 + k * 0.9), Vector3(0.04, 0.7, 0.5), Color(0.7, 0.55, 0.25), -1, 0.0, 0)
	# Roofs, drums and domes.
	var green := Color(0.28, 0.42, 0.33)
	for f in frames:
		var fx: float = f[0]
		var fs: float = f[1]
		var top := base + h
		var rh := 2.2 if fs < 6.0 else 3.0
		var fc := Vector3(fx, top, c.y)
		b.add_op(func(g): g.hip_roof(fc, fs + 0.9, fs + 0.9, rh, WOOD_GREY.darkened(0.2), 0.12), -1, 1, "roof")
		var drum_h := 1.4 if fs < 6.0 else 2.2
		var dr := 0.9 if fs < 6.0 else 1.25
		b.add_op(func(g): g.cyl(fc + Vector3(0, rh - 0.4, 0), dr, drum_h, col, 8), -1, 1, "roof")
		b.add_op(func(g): g.onion(fc + Vector3(0, rh - 0.4 + drum_h, 0), dr * 1.1, green, 8), -1, 1, "roof")
	b.roof = "plank"
	_roof_piece(b, c, 17.0, 7.0, base, h, "roof")


# ---------------------------------------------------------------- fences and yards

## A straight fence from a to b (axis-aligned). kind: wattle, plank, stone. gaps: [[from, to], ...] along it.
func fence(e: Dictionary) -> void:
	var a: Vector2 = e["a"]
	var bpt: Vector2 = e["b"]
	var kind: String = e.get("kind", "wattle")
	var along_x := absf(bpt.x - a.x) >= absf(bpt.y - a.y)
	var s0 := minf(a.x, bpt.x) if along_x else minf(a.y, bpt.y)
	var s1 := maxf(a.x, bpt.x) if along_x else maxf(a.y, bpt.y)
	var fixed := a.y if along_x else a.x
	var mid := (s0 + s1) * 0.5
	var base := _gy(a.x if along_x else fixed, fixed if along_x else mid)
	var b := mgr.new_building("fence", Vector3(mid if along_x else fixed, base, fixed if along_x else mid))
	var gaps: Array = e.get("gaps", [])
	var runs: Array = []
	var cur := s0
	gaps.sort_custom(func(x, y): return x[0] < y[0])
	for g in gaps:
		if g[0] > cur:
			runs.append([cur, g[0]])
		cur = maxf(cur, g[1])
	if cur < s1:
		runs.append([cur, s1])
	for run in runs:
		var r0: float = run[0]
		var r1: float = run[1]
		var n := maxi(1, ceili((r1 - r0) / 3.0 - 0.01))
		var step := (r1 - r0) / n
		for i in range(n):
			var p0 := r0 + step * i
			var p1 := p0 + step
			var pm := (p0 + p1) * 0.5
			var gy := _gy(pm if along_x else fixed, fixed if along_x else pm)
			match kind:
				"plank":
					_plank_fence(b, along_x, fixed, p0, p1, gy)
				"stone":
					_stone_wall(b, along_x, fixed, p0, p1, gy)
				"pole":
					_pole_fence(b, along_x, fixed, p0, p1, gy)
				_:
					_wattle(b, along_x, fixed, p0, p1, gy)


func _wattle(b: Building, ax: bool, fixed: float, p0: float, p1: float, gy: float) -> void:
	var h := 1.05
	var t := 0.2
	var pm := (p0 + p1) * 0.5
	var c := _w(ax, fixed, pm, gy + h * 0.5, 0.0, 1.0)
	var i := b.add_piece(c, _sz(ax, p1 - p0, h, t), "wattle", {"nav": "vault", "soft": true, "col": WOOD_GREY})
	var col := Color(0.42, 0.36, 0.26).lerp(WOOD_GREY, rng.randf() * 0.6)
	b.add_box_op(c, _sz(ax, p1 - p0, h * 0.95, t * 0.6), col.darkened(0.15), i, 0.0, 2)
	# Stakes...
	var nst := maxi(2, int((p1 - p0) / 0.75) + 1)
	for k in range(nst):
		var sp := p0 + (p1 - p0) * k / (nst - 1)
		var sb := _w(ax, fixed, sp, gy, 0.0, 1.0)
		var top := 1.2 + rng.randf_range(-0.08, 0.12)
		b.add_op(func(g): g.cyl(sb, 0.045, top, WOOD_DARK, 5), i, 0)
		# ...and now and then a clay pot drying upside down on one.
		if rng.randf() < 0.12:
			var pc := sb + Vector3(0, top, 0)
			var pcol := Color(0.6, 0.33, 0.18).lerp(Color(0.25, 0.2, 0.17), rng.randf() * 0.5)
			b.add_op(func(g): g.cyl(pc - Vector3(0, 0.05, 0), 0.14, 0.24, pcol, 7, 0.09), i, 0)
	# ...with the withies woven in and out between them.
	var rows := 7
	for k in range(rows):
		var y := gy + 0.15 + k * (h - 0.25) / (rows - 1)
		var wob := 0.045 if k % 2 == 0 else -0.045
		var segn := maxi(1, nst - 1)
		for s in range(segn):
			var sa := p0 + (p1 - p0) * s / segn
			var sb2 := p0 + (p1 - p0) * (s + 1) / segn
			var o := wob * (1.0 if s % 2 == 0 else -1.0)
			var rc := _w(ax, fixed, (sa + sb2) * 0.5, y, o, 1.0)
			var rcol := col.lightened(rng.randf_range(-0.05, 0.08))
			b.add_box_op(rc, _sz(ax, sb2 - sa + 0.05, 0.07, 0.06), rcol, i, 0.0, 0)


func _plank_fence(b: Building, ax: bool, fixed: float, p0: float, p1: float, gy: float) -> void:
	var h := 1.6
	var c := _w(ax, fixed, (p0 + p1) * 0.5, gy + h * 0.5, 0.0, 1.0)
	var i := b.add_piece(c, _sz(ax, p1 - p0, h, 0.12), "plank", {"nav": "block", "soft": true, "col": WOOD})
	var col := WOOD_GREY.lerp(WOOD, rng.randf())
	b.add_box_op(c, _sz(ax, p1 - p0, h, 0.06), col, i, 0.15, 1)
	for y in [0.35, 1.3]:
		b.add_box_op(_w(ax, fixed, (p0 + p1) * 0.5, gy + y, 0.06, 1.0), _sz(ax, p1 - p0, 0.1, 0.05), WOOD_DARK, i, 0.0, 0)
	var nb := int((p1 - p0) / 0.2)
	for k in range(nb):
		if rng.randf() < 0.07:
			continue  # a missing board
		var px := p0 + (k + 0.5) * (p1 - p0) / nb
		var hh := h + rng.randf_range(-0.05, 0.1)
		b.add_box_op(_w(ax, fixed, px, gy + hh * 0.5, -0.02, 1.0), _sz(ax, 0.17, hh, 0.03), col.lightened(rng.randf_range(-0.06, 0.06)), i, 0.0, 0)


## Pole fence (zherdi), the Belarusian kind: posts and three or four long poles laid
## between them. You see and shoot straight through it; it only slows you down.
func _pole_fence(b: Building, ax: bool, fixed: float, p0: float, p1: float, gy: float) -> void:
	var h := 1.25
	var c := _w(ax, fixed, (p0 + p1) * 0.5, gy + h * 0.5, 0.0, 1.0)
	var i := b.add_piece(c, _sz(ax, p1 - p0, h, 0.15), "wattle", {"nav": "vault", "soft": true, "body": false, "col": WOOD_GREY})
	var col := WOOD_GREY.lerp(Color(0.36, 0.32, 0.26), rng.randf())
	for sp in [p0 + 0.1, p1 - 0.1]:
		var sb := _w(ax, fixed, sp, gy, 0.0, 1.0)
		b.add_op(func(g): g.cyl(sb, 0.06, h + 0.15, WOOD_DARK, 5), i, 1)
	var rows := 3 + (rng.randi() % 2)
	for k in range(rows):
		var y := gy + 0.3 + k * (h - 0.35) / (rows - 1) + rng.randf_range(-0.05, 0.05)
		var sag := rng.randf_range(-0.06, 0.0)
		var a := _w(ax, fixed, p0 - 0.15, y, 0.07, 1.0)
		var e2 := _w(ax, fixed, p1 + 0.15, y + sag, 0.07, 1.0)
		var pcol := col.lightened(rng.randf_range(-0.05, 0.05))
		b.add_op(func(g): g.log_between(a, e2, 0.045, pcol, 4), i, 0)


## A stack of felled pine logs at the sawmill: about the best cover in the forest.
func logpile(e: Dictionary) -> void:
	var c: Vector2 = e["c"]
	var ax := bool(e.get("along_x", true))
	var length := float(e.get("len", 6.0))
	var base := _gy(c.x, c.y)
	var b := mgr.new_building("logpile", Vector3(c.x, base, c.y))
	var rows := 3 + rng.randi() % 2
	var hh := rows * 0.4 + 0.1
	var depth := 2.4
	var i := b.add_piece(Vector3(c.x, base + hh * 0.5, c.y), _sz(ax, length, hh, depth), "logpile", {"nav": "block", "col": LOG})
	b.add_box_op(Vector3(c.x, base + hh * 0.45, c.y), _sz(ax, length - 0.2, hh * 0.9, depth - 0.3), LOG.darkened(0.25), i, 0.0, 2)
	for row in range(rows):
		var n := 6 - row
		for k in range(n):
			var off := (k - (n - 1) * 0.5) * 0.4
			var y := base + 0.22 + row * 0.37
			var jit := rng.randf_range(-0.25, 0.25)
			var a := Vector3(c.x, y, c.y) + (Vector3(-length * 0.5 + jit, 0, off) if ax else Vector3(off, 0, -length * 0.5 + jit))
			var e2 := Vector3(c.x, y, c.y) + (Vector3(length * 0.5 + jit, 0, off) if ax else Vector3(off, 0, length * 0.5 + jit))
			var lc := LOG.lerp(Color(0.55, 0.42, 0.28), rng.randf() * 0.5)
			b.add_op(func(g): g.log_between(a, e2, 0.19, lc, 6), i, 0)
			# The sawn ends, pale.
			b.add_op(func(g): g.cyl(e2 - (Vector3(0.01, 0, 0) if ax else Vector3(0, 0, 0.01)), 0.17, 0.02, Color(0.72, 0.6, 0.42), 6, -1.0, Basis(Vector3(0, 0, 1), -PI * 0.5) if ax else Basis(Vector3(1, 0, 0), PI * 0.5)), i, 0)
	# Stakes holding the stack.
	for s in [-1.0, 1.0]:
		for t2 in [-1.0, 1.0]:
			var sp := Vector3(c.x, base, c.y) + (Vector3(s * length * 0.42, 0, t2 * depth * 0.55) if ax else Vector3(t2 * depth * 0.55, 0, s * length * 0.42))
			b.add_op(func(g): g.cyl(sp, 0.06, hh + 0.2, WOOD_DARK, 5), i, 0)


## Abatis (zaseka): trees felled crosswise with their crowns towards the enemy, the old
## forest obstacle. Men climb through slowly and can shoot from behind it; tanks cannot
## pass until high explosive clears it.
func abatis(e: Dictionary) -> void:
	var a: Vector2 = e["a"]
	var bpt: Vector2 = e["b"]
	var toward := float(e.get("facing", 1.0))  # +1: crowns point to +x
	var ax := absf(bpt.x - a.x) >= absf(bpt.y - a.y)
	var s0 := minf(a.x, bpt.x) if ax else minf(a.y, bpt.y)
	var s1 := maxf(a.x, bpt.x) if ax else maxf(a.y, bpt.y)
	var fixed := a.y if ax else a.x
	var mid := (s0 + s1) * 0.5
	var b := mgr.new_building("abatis", Vector3(mid if ax else fixed, _gy(mid if ax else fixed, fixed if ax else mid), fixed if ax else mid))
	var n := maxi(1, ceili((s1 - s0) / 3.0))
	var step := (s1 - s0) / n
	for k in range(n):
		var p0 := s0 + step * k
		var pm := p0 + step * 0.5
		var gy := _gy(pm if ax else fixed, fixed if ax else pm)
		var c := _w(ax, fixed, pm, gy + 0.55, 0.0, 1.0)
		var i := b.add_piece(c, _sz(ax, step, 1.1, 2.2), "deadwood", {"nav": "vault", "tank_block": true, "col": LOG})
		# Each tree lies across the line, trunk back, branches forward.
		var dir := Vector3(toward, 0, 0) if not ax else Vector3(0, 0, toward)
		var root := c - dir * 1.6 + Vector3(0, -0.35, 0) + (Vector3(rng.randf_range(-0.5, 0.5), 0, 0) if ax else Vector3(0, 0, rng.randf_range(-0.5, 0.5)))
		var tip := c + dir * 2.0 + Vector3(0, 0.1, 0)
		var bark := Color(0.32, 0.25, 0.18).lerp(LOG, rng.randf() * 0.5)
		b.add_op(func(g): g.log_between(root, tip, 0.2, bark, 6), i, 1)
		for br in range(5):
			var bp := root.lerp(tip, 0.35 + br * 0.13)
			var side := (Vector3(0, 0, 1) if not ax else Vector3(1, 0, 0)) * (1.0 if br % 2 == 0 else -1.0)
			var be := bp + side * rng.randf_range(0.6, 1.3) + dir * 0.6 + Vector3(0, rng.randf_range(0.2, 0.8), 0)
			b.add_op(func(g): g.log_between(bp, be, 0.05, bark.darkened(0.1), 4), i, 0)
		# Sharpened stubs pointing at the enemy.
		var sc := tip + Vector3(0, 0.15, 0)
		var dcol := Color(0.24, 0.26, 0.15)
		var bs := rng.randi()
		b.add_op(func(g): g.blob(sc, 0.9, dcol, bs, 0.5, 3, 6), i, 1)


func _stone_wall(b: Building, ax: bool, fixed: float, p0: float, p1: float, gy: float) -> void:
	var h := 0.95
	var c := _w(ax, fixed, (p0 + p1) * 0.5, gy + h * 0.5, 0.0, 1.0)
	var i := b.add_piece(c, _sz(ax, p1 - p0, h, 0.45), "stone", {"nav": "vault", "soft": true, "col": Color(0.42, 0.4, 0.37)})
	b.add_box_op(c, _sz(ax, p1 - p0, h, 0.45), Color(0.42, 0.4, 0.37), i, 0.2, 2)
	var x := p0
	var row := 0
	while row < 3:
		x = p0 + (0.2 if row % 2 == 1 else 0.0)
		while x < p1 - 0.05:
			var sl := minf(rng.randf_range(0.35, 0.6), p1 - x)
			var sc := _w(ax, fixed, x + sl * 0.5, gy + 0.16 + row * 0.31, 0.0, 1.0)
			var g := rng.randf_range(0.33, 0.47)
			b.add_box_op(sc, _sz(ax, sl - 0.03, 0.29, 0.45), Color(g, g * 0.97, g * 0.92), i, 0.1, 0)
			x += sl
		row += 1


## Haystack (stih): a tall rounded stack round a pole. Soft cover, and it burns.
func haystack(e: Dictionary) -> void:
	var c: Vector2 = e["c"]
	var base := _gy(c.x, c.y)
	var b := mgr.new_building("haystack", Vector3(c.x, base, c.y))
	var r := rng.randf_range(1.2, 1.6)
	var h := rng.randf_range(2.4, 3.2)
	var i := b.add_piece(Vector3(c.x, base + 1.0, c.y), Vector3(r * 1.6, 2.0, r * 1.6), "straw", {"nav": "block", "soft": true, "burn": true, "col": STRAW, "rubble": "bits"})
	var col := STRAW.lerp(THATCH_OLD, rng.randf() * 0.6)
	var p := Vector3(c.x, base, c.y)
	var s := rng.randi()
	b.add_op(func(g): g.cyl(p, r, h * 0.45, col, 9, r * 1.05); g.cyl(p + Vector3(0, h * 0.45, 0), r * 1.05, h * 0.55, col.lightened(0.05), 9, 0.15), i, 1)
	b.add_op(func(g): g.blob(p + Vector3(0, h * 0.42, 0), r * 1.02, col.darkened(0.05), s, 0.5), i, 0)
	b.add_op(func(g): g.cyl(p + Vector3(0, h * 0.8, 0), 0.05, h * 0.45, WOOD_DARK, 5), i, 0)


## Crane well (zhuravel): a log curb, a forked post and a long sweep with a bucket pole.
func well(e: Dictionary) -> void:
	var c: Vector2 = e["c"]
	var base := _gy(c.x, c.y)
	var b := mgr.new_building("well", Vector3(c.x, base, c.y))
	var i := b.add_piece(Vector3(c.x, base + 0.45, c.y), Vector3(1.3, 0.9, 1.3), "well", {"nav": "block", "col": LOG})
	if not _spawn_prop(b, "well", Vector3(c.x, base, c.y), rng.randf() * TAU, 110.0):
		for k in range(4):
			var y := base + 0.12 + k * 0.24
			var o := 0.6
			for s in [[Vector3(-o, 0, -o), Vector3(o, 0, -o)], [Vector3(o, 0, -o), Vector3(o, 0, o)], [Vector3(o, 0, o), Vector3(-o, 0, o)], [Vector3(-o, 0, o), Vector3(-o, 0, -o)]]:
				var p0: Vector3 = Vector3(c.x, y, c.y) + s[0]
				var p1: Vector3 = Vector3(c.x, y, c.y) + s[1]
				b.add_op(func(g): g.log_between(p0, p1, 0.11, LOG.darkened(0.05 * (k % 2)), 5), i, 0)
		b.add_box_op(Vector3(c.x, base + 0.45, c.y), Vector3(1.3, 0.9, 1.3), LOG, i, 0.1, 2)
		b.add_op(_draw_crane.bind(Vector3(c.x, base, c.y)), i, 1)


static func _draw_crane(g: Geo, well_c: Vector3) -> void:
	var post := well_c + Vector3(2.2, 0, 0)
	var pivot := post + Vector3(0, 3.6, 0)
	var sweep_a := pivot + Vector3(2.6, -1.3, 0)
	var sweep_b := pivot + Vector3(-3.4, 1.9, 0)
	g.cyl(post, 0.12, 3.7, WOOD_DARK, 6)
	g.log_between(sweep_a, sweep_b, 0.07, WOOD_GREY, 5)
	g.box_at(sweep_a + Vector3(0.2, -0.1, 0), Vector3(0.5, 0.35, 0.35), Color(0.4, 0.38, 0.36))
	var hang := Vector3(well_c.x - 0.1, sweep_b.y - 3.0, well_c.z)
	g.log_between(sweep_b, hang, 0.03, WOOD_DARK, 4)
	g.cyl(hang - Vector3(0, 0.4, 0), 0.16, 0.35, Color(0.35, 0.33, 0.3), 7, 0.13)


## Fruit trees (cherry, apple) or poplars, in rows over a rectangle.
func trees(e: Dictionary) -> void:
	var rect: Rect2 = e["rect"]
	var kind: String = e.get("kind", "cherry")
	var step := 4.0 if kind != "poplar" else 5.0
	var b := mgr.new_building("trees", Vector3(rect.get_center().x, _gy(rect.get_center().x, rect.get_center().y), rect.get_center().y))
	var x := rect.position.x + step * 0.5
	while x < rect.end.x:
		var z := rect.position.y + step * 0.5
		while z < rect.end.y:
			if rng.randf() < 0.85:
				var tx := floorf(x + rng.randf_range(-0.8, 0.8)) + 0.5
				var tz := floorf(z + rng.randf_range(-0.8, 0.8)) + 0.5
				_tree(b, tx, tz, kind)
			z += step
		x += step


func _tree(b: Building, x: float, z: float, kind: String) -> void:
	var gy := _gy(x, z)
	var p := Vector3(x, gy, z)
	var th := 1.6 if kind != "poplar" else 3.0
	var i := b.add_piece(Vector3(x, gy + 1.0, z), Vector3(0.35, 2.0, 0.35), "trunk", {"nav": "block", "soft": true, "col": WOOD_DARK, "rubble": "bits"})
	var s := rng.randi()
	var lean := Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2))
	match kind:
		"poplar":
			var col := Color(0.2, 0.28, 0.13).lerp(Color(0.26, 0.31, 0.16), rng.randf())
			var hh := rng.randf_range(10.0, 14.0)
			b.add_op(func(g): g.cyl(p, 0.22, hh * 0.6, Color(0.35, 0.33, 0.3), 5, 0.12), i, 1)
			b.add_op(func(g): g.blob(p + Vector3(0, hh * 0.58, 0), 1.2, col, s, hh * 0.32, 5, 7), i, 1)
		_:
			var col2 := Color(0.17, 0.27, 0.1).lerp(Color(0.25, 0.3, 0.12), rng.randf())
			var r := rng.randf_range(1.4, 2.0) if kind == "cherry" else rng.randf_range(1.8, 2.4)
			var bark := Color(0.3, 0.24, 0.19)
			var fork := p + Vector3(0, th * 0.8, 0)
			b.add_op(func(g): g.cyl(p, 0.14, th, bark, 5, 0.09), i, 0)
			b.add_op(func(g): g.log_between(fork, fork + lean * 4.0 + Vector3(0, 0.9, 0), 0.06, bark, 4), i, 0)
			b.add_op(func(g): g.blob(p + Vector3(0, th + r * 0.7, 0) + lean, r, col2, s, 0.8), i, 1)
			if kind == "cherry":
				b.add_op(_draw_cherries.bind(p + Vector3(0, th + r * 0.7, 0) + lean, r, s), i, 0)


static func _draw_cherries(g: Geo, centre: Vector3, r: float, seed_v: int) -> void:
	var rr := RandomNumberGenerator.new()
	rr.seed = seed_v
	for k in range(9):
		var a := rr.randf() * TAU
		var q := centre + Vector3(cos(a) * r * 0.95, rr.randf_range(-0.5, 0.4) * r, sin(a) * r * 0.95)
		g.box_at(q, Vector3(0.12, 0.12, 0.12), Color(0.55, 0.08, 0.1))


# ---------------------------------------------------------------- field works

## A line of sandbags (a breastwork), along x or z.
func sandbags(e: Dictionary) -> void:
	var a: Vector2 = e["a"]
	var bpt: Vector2 = e["b"]
	var ax := absf(bpt.x - a.x) >= absf(bpt.y - a.y)
	var fixed := a.y if ax else a.x
	var s0 := minf(a.x, bpt.x) if ax else minf(a.y, bpt.y)
	var s1 := maxf(a.x, bpt.x) if ax else maxf(a.y, bpt.y)
	var mid := (s0 + s1) * 0.5
	var b := mgr.new_building("sandbags", Vector3(mid if ax else fixed, _gy(mid if ax else fixed, fixed if ax else mid), fixed if ax else mid))
	_bag_run(b, ax, fixed, s0, s1)


func _bag_run(b: Building, ax: bool, fixed: float, s0: float, s1: float) -> void:
	var n := maxi(1, ceili((s1 - s0) / 2.0 - 0.01))
	var step := (s1 - s0) / n
	for i in range(n):
		var p0 := s0 + step * i
		var p1 := p0 + step
		var pm := (p0 + p1) * 0.5
		var gy := _gy(pm if ax else fixed, fixed if ax else pm)
		var c := _w(ax, fixed, pm, gy + 0.45, 0.0, 1.0)
		var pi := b.add_piece(c, _sz(ax, p1 - p0, 0.9, 0.7), "sandbag", {"nav": "vault", "soft": true, "col": SANDBAG})
		b.add_box_op(c, _sz(ax, p1 - p0, 0.9, 0.7), SANDBAG, pi, 0.1, 2)
		for row in range(4):
			var off := 0.24 if row % 2 == 1 else 0.0
			var x := p0 + off
			while x < p1 - 0.1:
				var l := minf(0.48, p1 - x)
				var bc := _w(ax, fixed, x + l * 0.5, gy + 0.11 + row * 0.20, rng.randf_range(-0.04, 0.04), 1.0)
				var col := SANDBAG.lerp(Color(0.42, 0.38, 0.28), rng.randf())
				# Chamfered/pillow sandbag silhouette (wider middle core + slightly narrower rounded top/ends)
				b.add_box_op(bc, _sz(ax, l - 0.04, 0.15, 0.62 - row * 0.05), col, pi, 0.05, 0)
				b.add_box_op(bc + Vector3(0.0, 0.06, 0.0), _sz(ax, l - 0.10, 0.09, 0.50 - row * 0.05), col.lightened(0.05), pi, 0.03, 0)
				x += l


## Machine-gun nest: a U of sandbags open to the rear. facing: +1 east, -1 west.
func mg_nest(e: Dictionary) -> void:
	var c: Vector2 = e["c"]
	var f := float(e.get("facing", 1.0))
	var b := mgr.new_building("nest", Vector3(c.x, _gy(c.x, c.y), c.y))
	var front := c.x + f * 1.5
	_bag_run(b, false, front, c.y - 2.0, c.y + 2.0)
	_bag_run(b, true, c.y - 2.0, minf(c.x - f * 1.0, front), maxf(c.x - f * 1.0, front))
	_bag_run(b, true, c.y + 2.0, minf(c.x - f * 1.0, front), maxf(c.x - f * 1.0, front))


## Barbed wire on X-shaped pickets: slows men down, stops nothing, tanks roll it flat.
func wire(e: Dictionary) -> void:
	var a: Vector2 = e["a"]
	var bpt: Vector2 = e["b"]
	var ax := absf(bpt.x - a.x) >= absf(bpt.y - a.y)
	var fixed := a.y if ax else a.x
	var s0 := minf(a.x, bpt.x) if ax else minf(a.y, bpt.y)
	var s1 := maxf(a.x, bpt.x) if ax else maxf(a.y, bpt.y)
	var mid := (s0 + s1) * 0.5
	var b := mgr.new_building("wire", Vector3(mid if ax else fixed, _gy(mid if ax else fixed, fixed if ax else mid), fixed if ax else mid))
	var n := maxi(1, ceili((s1 - s0) / 3.0 - 0.01))
	var step := (s1 - s0) / n
	for i in range(n):
		var p0 := s0 + step * i
		var p1 := p0 + step
		var pm := (p0 + p1) * 0.5
		var gy := _gy(pm if ax else fixed, fixed if ax else pm)
		var pi := b.add_piece(_w(ax, fixed, pm, gy + 0.5, 0.0, 1.0), _sz(ax, p1 - p0, 1.0, 1.2), "wire", {"nav": "vault", "soft": true, "body": false, "col": IRON, "rubble": "bits"})
		for k in range(2):
			var sp := p0 + (p1 - p0) * k
			var sgy := _gy(sp if ax else fixed, fixed if ax else sp)
			var foot1 := _w(ax, fixed, sp, sgy, -0.5, 1.0)
			var foot2 := _w(ax, fixed, sp, sgy, 0.5, 1.0)
			var top1 := _w(ax, fixed, sp, sgy + 1.1, 0.35, 1.0)
			var top2 := _w(ax, fixed, sp, sgy + 1.1, -0.35, 1.0)
			b.add_op(func(g): g.log_between(foot1, top1, 0.04, WOOD_DARK, 4), pi, 1)
			b.add_op(func(g): g.log_between(foot2, top2, 0.04, WOOD_DARK, 4), pi, 1)
		for y in [0.3, 0.6, 0.9]:
			for o in [-0.25, 0.25]:
				var w0 := _w(ax, fixed, p0, gy + y, o, 1.0)
				var w1 := _w(ax, fixed, p1, gy + y + rng.randf_range(-0.08, 0.08), o, 1.0)
				b.add_op(func(g): g.log_between(w0, w1, 0.012, IRON, 3), pi, 0)
		var d0 := _w(ax, fixed, p0, gy + 0.95, -0.3, 1.0)
		var d1 := _w(ax, fixed, p1, gy + 0.2, 0.3, 1.0)
		b.add_op(func(g): g.log_between(d0, d1, 0.012, IRON, 3), pi, 0)


## Czech hedgehogs: three crossed steel beams. Tanks cannot pass, men walk through.
func hedgehogs(e: Dictionary) -> void:
	var pts: Array = e["pts"]
	var c0: Vector2 = pts[0]
	var b := mgr.new_building("hedgehogs", Vector3(c0.x, _gy(c0.x, c0.y), c0.y))
	for p2 in pts:
		var c: Vector2 = p2
		var gy := _gy(c.x, c.y)
		var pi := b.add_piece(Vector3(c.x, gy + 0.7, c.y), Vector3(1.8, 1.4, 1.8), "hedgehog", {"nav": "none", "tank_block": true, "body": false, "col": IRON})
		var p := Vector3(c.x, gy + 0.7, c.y)
		var yaw := rng.randf() * TAU
		for k in range(3):
			var bas := Basis(Vector3.UP, yaw)
			var dirs := [Vector3(1, 0.9, 0), Vector3(-0.5, 0.9, 0.87), Vector3(-0.5, -0.9, -0.87)]
			var dv: Vector3 = (bas * dirs[k]).normalized()
			var q0 := p - dv * 1.05
			var q1 := p + dv * 1.05
			b.add_op(func(g): g.log_between(q0, q1, 0.08, Color(0.25, 0.22, 0.2), 4), pi, 1)


## Log bunker (DZOT): low log walls under a thick earth roof; the gap between them is
## the firing slit. The entrance is at the back. facing: +1 east, -1 west.
func bunker(e: Dictionary) -> void:
	var c: Vector2 = e["c"]
	var f := float(e.get("facing", 1.0))
	var base := _gy(c.x, c.y)
	var b := mgr.new_building("bunker", Vector3(c.x, base, c.y))
	var h := 1.0
	var t := 0.4
	var doors := {"w": true} if f > 0.0 else {"e": true}
	four_walls(b, c, 5.0, 5.0, base, h, t, doors, {}, "log", LOG.darkened(0.15), "log", WOOD)
	b.add_piece(Vector3(c.x, base + 1.8, c.y), Vector3(5.6, 0.5, 5.6), "earth", {"nav": "none", "roof": true, "rubble": "none", "col": EARTH})
	var rc := Vector3(c.x, base + 1.55, c.y)
	b.add_box_op(rc + Vector3(0, 0.12, 0), Vector3(5.6, 0.25, 5.6), LOG.darkened(0.3), -1, 0.0, 1, "roof")
	b.add_op(func(g): g.hip_roof(rc + Vector3(0, 0.25, 0), 6.8, 6.8, 0.9, EARTH, 0.15), -1, 1, "roof")
	var s := rng.randi()
	b.add_op(func(g): g.blob(rc + Vector3(0, 0.9, 0), 1.6, Color(0.2, 0.26, 0.12), s, 0.3), -1, 0, "roof")
	b.roof = "earth"
	b.soot = 0.0


# ---------------------------------------------------------------- wrecks

func tractor(e: Dictionary) -> void:
	var c: Vector2 = e["c"]
	var base := _gy(c.x, c.y)
	var b := mgr.new_building("tractor", Vector3(c.x, base, c.y))
	var yaw := rng.randf() * TAU
	var bas := Basis(Vector3.UP, yaw)
	var p := Vector3(c.x, base, c.y)
	var i := b.add_piece(p + Vector3(0, 0.8, 0), Vector3(2.0, 1.6, 2.0), "wreck", {"nav": "block", "col": IRON})
	if not _spawn_prop(b, "tractor", p, yaw, 130.0):
		b.add_op(_draw_tractor.bind(p, bas), i, 1)


static func _draw_tractor(g: Geo, p: Vector3, bas: Basis) -> void:
	var rust := Color(0.38, 0.22, 0.14)
	var green := Color(0.24, 0.27, 0.2)
	var side := bas * Basis(Vector3(0, 0, 1), PI * 0.5)
	g.box(Transform3D(bas, p + bas * Vector3(0, 1.05, -0.4)), Vector3(0.8, 0.7, 2.2), green.lerp(rust, 0.5), 0.2)
	g.box(Transform3D(bas, p + bas * Vector3(0, 1.45, 0.7)), Vector3(0.6, 0.1, 0.5), IRON)
	g.cyl(p + bas * Vector3(0, 1.4, -1.2), 0.06, 0.8, IRON, 5)
	for s in [-1.0, 1.0]:
		g.cyl(p + bas * Vector3(s * 0.6, 0.75, 0.6), 0.75, 0.3, rust.darkened(0.2), 10, -1.0, side)
		g.cyl(p + bas * Vector3(s * 0.45, 0.4, -1.2), 0.4, 0.2, rust.darkened(0.2), 8, -1.0, side)


func cart(e: Dictionary) -> void:
	var c: Vector2 = e["c"]
	var base := _gy(c.x, c.y)
	var b := mgr.new_building("cart", Vector3(c.x, base, c.y))
	var bas := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3(0, 0, 1), 0.12)
	var p := Vector3(c.x, base, c.y)
	var i := b.add_piece(p + Vector3(0, 0.5, 0), Vector3(1.4, 1.0, 1.4), "plank", {"nav": "block", "soft": true, "col": WOOD})
	b.add_op(_draw_cart.bind(p, bas), i, 1)


static func _draw_cart(g: Geo, p: Vector3, bas: Basis) -> void:
	var side := bas * Basis(Vector3(0, 0, 1), PI * 0.5)
	g.box(Transform3D(bas, p + Vector3(0, 0.75, 0)), Vector3(1.2, 0.35, 2.4), WOOD_GREY, 0.2)
	g.log_between(p + bas * Vector3(-0.3, 0.6, 1.2), p + bas * Vector3(-0.2, 0.15, 3.0), 0.05, WOOD_DARK, 4)
	g.log_between(p + bas * Vector3(0.3, 0.6, 1.2), p + bas * Vector3(0.25, 0.15, 3.0), 0.05, WOOD_DARK, 4)
	for s in [-1.0, 1.0]:
		for z in [-0.7, 0.7]:
			g.cyl(p + bas * Vector3(s * 0.62, 0.45, z), 0.45, 0.08, WOOD_DARK, 9, -1.0, side)
