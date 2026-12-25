class_name SettlementGen
extends RefCounted
## Street villages as they stood in Ukraine and Belarus in 1941. A village is its road: houses side by
## side along both edges, each on a long narrow plot of its own: fence and gate on the street, house,
## farmyard with the shed behind it, then the vegetable garden down to the open field. Between every
## few plots a lane lets carts (and tanks) out to the fields. The church stands on the green in the
## middle of the biggest one, the kolkhoz yard at the end of a street.
##
## The streets come first, the roads of the region run through them, and only then are plots laid out.
## Everything on a plot is measured from its front fence: x along the street, y away from it.

const VERGE := 2.0        # ground between the edge of the road and the front fences
const GREEN := 13.0       # depth of the green in front of the church

var settlements: Array = []  # {name, tier, center, radius, axis, half, street, lanes, side}
var town := -1               # -1 as usual, 0 smaller villages, 1 a town, 2 a city (see WorldPipeline.country)
var plots: Array = []        # {kind, p, u, n, w, d, yard, gate, side, seed, tier, poly, share, fence, house}

var _f: WorldTerrainField
var _hyd: HydrologyGen
var _roads: RoadNetwork
var _r: RandomNumberGenerator


# ---------------------------------------------------------------- where the villages stand

func plan(field: WorldTerrainField, hydro: HydrologyGen, rng: RandomNumberGenerator) -> void:
	_f = field
	_hyd = hydro
	_r = rng
	settlements.clear()
	plots.clear()
	var west_first := rng.randf() < 0.5
	var big: float = [0.74, 1.0, 1.3][town] if town >= 0 else 1.0
	# The market town commands the bridge; a village faces it across the river.
	_found("Krasnoye", "town", 0, -1.0, 112.0 * big, Vector2(46.0, 74.0), 0.26)
	_found("Berezovka", "village", 0, 1.0, 80.0 * (big if town != 2 else 1.6), Vector2(62.0, 120.0), 0.3)
	# A hamlet at each of the other crossings, one on either bank, so that neither side gets both.
	_found("Zalesye", "hamlet", 1, -1.0 if west_first else 1.0, 54.0 * (big if town != 2 else 1.6), Vector2(44.0, 80.0), 0.4)
	_found("Podolye", "hamlet", 2, 1.0 if west_first else -1.0, 54.0 * (big if town != 2 else 1.6), Vector2(44.0, 80.0), 0.4)


## Tries many places for a street that leaves the crossing, and keeps the flattest and driest.
func _found(nm: String, tier: String, crossing: int, side: float, half: float, gap: Vector2, swing: float) -> void:
	var cr: Dictionary = _hyd.crossings[crossing]
	var out := _bank(cr, side)
	var best := {}
	var best_cost := INF
	for i in range(40):
		var ax := out.rotated(_r.randf_range(-swing, swing))
		var c: Vector2 = cr["pos"] + out * _r.randf_range(gap.x, gap.y) + ax * half
		var bow := _r.randf_range(5.0, 13.0) * (1.0 if _r.randf() < 0.5 else -1.0)
		var line := _street(c, ax, half, bow)
		var cost := 0.0
		var lo := INF
		var hi := -INF
		for k in range(0, line.size(), 2):
			for off: float in [-44.0, -20.0, 0.0, 20.0, 44.0]:
				var p: Vector2 = line[k] + ax.orthogonal() * off
				var h := _f.height_at(p.x, p.y)
				lo = minf(lo, h)
				hi = maxf(hi, h)
				cost += _f.slope_at(p.x, p.y) * 4.0
				if _hyd.is_water(p, 8.0):
					cost += 6.0
				if maxf(absf(p.x), absf(p.y)) > _f.half_size - 46.0:
					cost += 6.0
		cost += (hi - lo) * 0.35
		if cost < best_cost:
			best_cost = cost
			best = {"name": nm, "tier": tier, "center": line[line.size() / 2], "radius": half + 8.0, "axis": ax, "half": half,
				"street": line, "side": side, "crossing": crossing}
	settlements.append(best)


## From the middle of a crossing straight out over the bank on this side (-1 west, 1 east).
static func _bank(cr: Dictionary, side: float) -> Vector2:
	var d: Vector2 = (cr["dir"] as Vector2).normalized()
	return d if signf(d.x) == side else -d


## The points of a gently bent street, from the end by the river to the far one.
func _street(c: Vector2, ax: Vector2, half: float, bow: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := maxi(4, int(half / 7.0))
	var twist := _r.randf_range(-0.5, 0.5)
	for i in range(n * 2 + 1):
		var t := float(i) / n - 1.0
		out.append(c + ax * t * half + ax.orthogonal() * bow * (cos(t * PI * 0.5) + twist * sin(t * PI)))
	return out


## The quarters of a city: side streets off every main street, both ways, joined at their ends.
func plan_quarters(rnet: RoadNetwork) -> void:
	for s in settlements:
		var line: PackedVector2Array = s["street"]
		if not s.has("lanes"):
			s["lanes"] = []
		var L := _length(line)
		for side: float in [-1.0, 1.0]:
			var ends := PackedVector2Array()
			var at := 22.0
			while at < L - 8.0:
				var g := _at(line, at)
				var n: Vector2 = (g[1] as Vector2).orthogonal() * side
				var lane := PackedVector2Array([g[0]])
				var veer := _r.randf_range(-0.05, 0.05)
				for k in range(1, 16):
					var p: Vector2 = g[0] + n.rotated(veer * k / 15.0) * k * 7.0
					if _hyd.is_water(p, 13.0) or maxf(absf(p.x), absf(p.y)) > _f.half_size - 60.0 or _f.slope_at(p.x, p.y) > 0.2 or (k > 2 and rnet.distance_to_road(p, RoadNetwork.Level.PATH) < 24.0):
						break
					lane.append(p)
				if lane.size() > 5:
					rnet.add_road(Array(lane), RoadNetwork.Level.STREET, "side_street")
					s["lanes"].append(lane)
					if lane.size() > 12:
						ends.append(lane[12])
				at += _r.randf_range(56.0, 64.0)
			for k in range(ends.size() - 1):  # a street across, parallel to the first
				if ends[k].distance_to(ends[k + 1]) < 80.0 and not _crosses_water(ends[k], ends[k + 1]):
					rnet.add_road([ends[k], ends[k].lerp(ends[k + 1], 0.5) + _jit(1.0), ends[k + 1]], RoadNetwork.Level.STREET, "cross_street")


## Up to four farms standing alone, away from the villages and the roads, one in each quarter.
func plan_farms(rnet: RoadNetwork) -> void:
	for q in range(4):
		var sx := -1.0 if q % 2 == 0 else 1.0
		var sz := -1.0 if q < 2 else 1.0
		var best := Vector2.INF
		var best_cost := INF
		for i in range(30):
			var c := Vector2(sx * _r.randf_range(90.0, 440.0), sz * _r.randf_range(80.0, 470.0))
			var road := rnet.distance_to_road_far(c, RoadNetwork.Level.SECONDARY)
			if road < 45.0 or _hyd.is_water(c, 34.0) or _near_village(c, 75.0):
				continue
			var cost := _f.slope_at(c.x, c.y) * 60.0 + maxf(0.0, road - 110.0) * 0.05 + _f.wetness_at(c.x, c.y) * 6.0
			if cost < best_cost:
				best_cost = cost
				best = c
		if best == Vector2.INF:
			continue
		var to := rnet.closest_point(best, RoadNetwork.Level.SECONDARY)
		if _crosses_water(best, to):
			continue
		var u := (to - best).normalized()
		# The track comes in along the front of the farmyard.
		var gate := best + u * 4.0
		var mid := gate.lerp(to, 0.5) + u.orthogonal() * _r.randf_range(-14.0, 14.0)
		rnet.add_road([to, mid, gate], RoadNetwork.Level.PATH, "farm_track")
		settlements.append({"name": "Khutor", "tier": "farm", "center": best, "radius": 26.0, "axis": u, "half": 0.0,
			"street": PackedVector2Array([gate]), "side": sx, "crossing": -1})


func _near_village(c: Vector2, gap: float) -> bool:
	for s in settlements:
		if c.distance_to(s["center"]) < float(s["half"]) + gap:
			return true
	return false


func _crosses_water(a: Vector2, b: Vector2) -> bool:
	for i in range(13):
		if _hyd.is_water(a.lerp(b, i / 12.0), 5.0):
			return true
	return false


# ---------------------------------------------------------------- plots

## Lays plots along every street. Call when all roads are in place.
func lay_plots(rnet: RoadNetwork) -> void:
	_roads = rnet
	for s in settlements:
		var tier := str(s["tier"])
		if tier == "farm":
			_farm(s)
			continue
		var line: PackedVector2Array = s["street"]
		var L := _length(line)
		if tier == "town":
			# The church and its green take the middle of one side.
			_place("church", line, L * 0.5 + _r.randf_range(-6.0, 6.0), -1.0 if _r.randf() < 0.5 else 1.0, 34.0, 44.0, 2.0, s)
		elif tier == "village":
			_place("green", line, L * 0.5 + _r.randf_range(-8.0, 8.0), -1.0 if _r.randf() < 0.5 else 1.0, 24.0, 17.0, 2.0, s)
		if tier in ["town", "village"]:
			_kolkhoz(s)
		for side: float in [-1.0, 1.0]:
			_row(line, side, s, 4.0 if tier == "town" else 3.2)
		for lane in s.get("lanes", []):
			for side: float in [-1.0, 1.0]:
				_row(lane, side, s, 3.0)


## One side of a street, plot after plot, with a lane to the fields every four to six of them.
func _row(line: PackedVector2Array, side: float, s: Dictionary, road_w: float) -> void:
	var L := _length(line)
	var at := _r.randf_range(0.0, 3.0)
	var until_lane := _r.randi_range(3, 5)
	# Neighbours built alike: the houses of one side stand at the same end of their plots.
	var hand := -1.0 if _r.randf() < 0.5 else 1.0
	var last := -1
	while at < L - 9.0:
		var w := _r.randf_range(13.5, 17.5) if town != 2 else _r.randf_range(11.5, 14.5)
		if at + w > L + 5.0:
			break
		var kind := "house"
		if _r.randf() < 0.07:
			kind = "burnt"
		var i := _place(kind, line, at + w * 0.5, side, w, (_r.randf_range(34.0, 47.0) if town != 2 else _r.randf_range(23.0, 29.0)), road_w * 0.5, s, hand)
		if i < 0:
			at += 3.0
			last = -1
			continue
		if last >= 0:
			plots[i]["share"] = true  # the fence on the near side belongs to the neighbour
		last = i
		at += w
		until_lane -= 1
		if until_lane <= 0 and at < L - 24.0:
			until_lane = _r.randi_range(4, 6)
			var g := _at(line, at + 2.4)
			var n: Vector2 = (g[1] as Vector2).orthogonal() * side
			var a: Vector2 = g[0]
			var b: Vector2 = a + n * 62.0
			if _hyd.is_water(b, 4.0) or not _clear_lane(a + n * 6.0, b):
				b = a + n * 40.0
			if _clear_lane(a + n * 6.0, b) and not _hyd.is_water(b, 4.0):
				_roads.add_road([a, a.lerp(b, 0.5) + _jit(0.5), b], RoadNetwork.Level.PATH, "field_lane")
				at += 4.8
				last = -1


func _clear_lane(a: Vector2, b: Vector2) -> bool:
	for i in range(12):
		var p := a.lerp(b, i / 11.0)
		if _roads.distance_to_road(p, RoadNetwork.Level.STREET) < 2.0:
			return false
		for q in plots:
			if Geometry2D.is_point_in_polygon(p, q["poly"]):
				return false
	return true


func _jit(m: float) -> Vector2:
	return Vector2(_r.randf_range(-m, m), _r.randf_range(-m, m))


## Lays one plot at this distance down the street; shortens it when something is in the way.
## Returns its number, or -1 when there is no room.
func _place(kind: String, line: PackedVector2Array, at: float, side: float, w: float, d: float, road_half: float, s: Dictionary, hand := 1.0) -> int:
	var g := _at(line, at)
	var u: Vector2 = g[1]
	var n := u.orthogonal() * side
	# The side fences stand square to the street at each corner, so on a bend the plots fan out or
	# taper, and two neighbours always share one line.
	var e0 := _at(line, at - w * 0.5)
	var e1 := _at(line, at + w * 0.5)
	var n0: Vector2 = (e0[1] as Vector2).orthogonal() * side
	var n1: Vector2 = (e1[1] as Vector2).orthogonal() * side
	var c0: Vector2 = e0[0] + n0 * (road_half + VERGE)
	var c1: Vector2 = e1[0] + n1 * (road_half + VERGE)
	u = (c1 - c0).normalized()
	n = u.orthogonal() * side
	w = c0.distance_to(c1)
	var p := (c0 + c1) * 0.5
	for k: float in [1.0, 0.8, 0.62]:
		var depth := d * k
		if depth < 22.0 and kind in ["house", "burnt"]:
			return -1
		var poly := PackedVector2Array([c0, c1, c1 + n1 * depth, c0 + n0 * depth])
		if poly[2].distance_to(poly[3]) < w * 0.55:
			continue
		if _fits(poly, p, u, n, w, depth):
			plots.append({"kind": kind, "p": p, "u": u, "n": n, "w": w, "d": depth, "yard": minf(depth * 0.46, _r.randf_range(15.0, 18.5)),
				"hand": hand, "seed": _r.randi(), "tier": s["tier"], "poly": poly, "share": false,
				"street": side})
			return plots.size() - 1
		if kind not in ["house", "burnt"]:
			return -1
	return -1


func _fits(poly: PackedVector2Array, p: Vector2, u: Vector2, n: Vector2, w: float, d: float) -> bool:
	for q in plots:
		if (q["p"] as Vector2).distance_squared_to(p) > 14400.0:
			continue
		for part in Geometry2D.intersect_polygons(poly, q["poly"]):
			if _area(part) > 5.0:
				return false
	var y := 0.0
	while y <= d + 0.1:
		for x: float in [-0.5, -0.25, 0.0, 0.25, 0.5]:
			var v := p + u * x * w + n * y
			if _roads.distance_to_road(v, RoadNetwork.Level.PATH) < 1.0 or _hyd.is_water(v, 7.0):
				return false
			if maxf(absf(v.x), absf(v.y)) > _f.half_size - 24.0:
				return false
			if y < 20.0 and _f.slope_at(v.x, v.y) > 0.24:
				return false
		y += d / 8.0
	return true


static func _area(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i in range(poly.size()):
		a += poly[i].cross(poly[(i + 1) % poly.size()])
	return absf(a) * 0.5


## The collective farm's yard, by the road just outside the end of the street.
func _kolkhoz(s: Dictionary) -> void:
	var line: PackedVector2Array = s["street"]
	var far := line[line.size() - 1]
	var u := (far - line[line.size() - 2]).normalized()
	var ext := PackedVector2Array([far, far + u * 74.0])
	# The road bends on beyond the last house, so measure from where it really runs.
	var pts := PackedVector2Array()
	for i in range(8):
		pts.append(_roads.closest_point(ext[0].lerp(ext[1], i / 7.0), RoadNetwork.Level.MAIN))
	var first := -1.0 if _r.randf() < 0.5 else 1.0
	for side: float in [first, -first]:
		for at: float in [34.0, 42.0]:
			if _place("kolkhoz", pts, at, side, 52.0, 42.0, 2.0, s) >= 0:
				return


func _farm(s: Dictionary) -> void:
	var c: Vector2 = s["center"]
	var ax: Vector2 = s["axis"]
	# The farmyard lies beyond the end of its track.
	var p := c + ax * 2.6
	var u := ax.orthogonal()
	var w := 22.0
	var d := 36.0
	var n := -ax
	plots.append({"kind": "house", "p": p, "u": u, "n": n, "w": w, "d": d, "yard": 19.0, "hand": 1.0 if _r.randf() < 0.5 else -1.0,
		"seed": _r.randi(), "tier": "farm", "share": false, "street": 1.0,
		"poly": PackedVector2Array([p - u * w * 0.5, p + u * w * 0.5, p + u * w * 0.5 + n * d, p - u * w * 0.5 + n * d])})


# ---------------------------------------------------------------- what stands on them

## A point of the plot on the map.
static func on(q: Dictionary, x: float, y: float) -> Vector2:
	var c: PackedVector2Array = q["poly"]
	var s := x / float(q["w"]) + 0.5
	var t := y / float(q["d"])
	return (c[0] + (c[1] - c[0]) * s).lerp(c[3] + (c[2] - c[3]) * s, t)


## Heading for something whose front looks at the street; turn: quarter turns etc. from there.
static func facing(q: Dictionary, turn := 0.0) -> float:
	var n: Vector2 = q["n"]
	return atan2(n.x, -n.y) + turn


## Puts the buildings into the plan, and the sheds, gates, trees and beds onto the plots.
func furnish(plan_out: Array, flats_out: Array) -> void:
	for q in plots:
		_r.seed = int(q["seed"])
		q["trees"] = []
		match str(q["kind"]):
			"church":
				_building(plan_out, flats_out, q, "church", 0.0, GREEN + 15.0, 0.0, "plaster", 0, 13.0)
				for sx: float in [-1.0, 1.0]:
					for y: float in [GREEN + 3.0, GREEN + 27.0]:
						_tree(q, _any(["broadleaf_wide", "birch", "broadleaf_slim"]), sx * 13.5, y, 1.5, 1.9)
				_tree(q, "broadleaf_wide", 13.0, 6.0, 1.5, 1.9)
			"green":
				_tree(q, "broadleaf_wide", -8.0, 10.0, 1.6, 2.0)
				_tree(q, "birch", 8.5, 13.0, 1.4, 1.7)
				_tree(q, "bush", 10.0, 14.0, 0.8, 1.2)
			"kolkhoz":
				# Two long barns at right angles round the yard, open to the road.
				_building(plan_out, flats_out, q, "barn", -4.0, 32.0, 0.0, "timber", 0, 8.0)
				_building(plan_out, flats_out, q, "barn", 20.0, 19.0, PI * 0.5, "timber", 0, 8.0)
				for i in range(4):
					_tree(q, "poplar", -24.0, 6.0 + i * 8.0, 1.3, 1.7)
			"house", "burnt":
				_homestead(q, plan_out, flats_out)


func _homestead(q: Dictionary, plan_out: Array, flats_out: Array) -> void:
	var w: float = q["w"]
	var d: float = q["d"]
	var yard: float = q["yard"]
	var h: float = q["hand"]
	var log_built := _r.randf() < (0.34 if _f.regional_style != "belarus_forest" else 0.85)
	# The house stands to one side, a few steps behind the fence; the gate and the yard fill the rest.
	var hx := h * (w * 0.5 - (3.9 if not log_built else 2.9) - _r.randf_range(0.0, 0.5))
	var hy := _r.randf_range(3.6, 5.2) if not log_built else _r.randf_range(4.0, 5.4)
	var turn := 0.0
	if not log_built and w > 14.5 and _r.randf() < 0.3:
		# Gable to the street, door to the yard.
		turn = -h * PI * 0.5
		hx = h * (w * 0.5 - 2.9)
		hy += 1.0
	q["house"] = Vector2(hx, hy)
	q["turn"] = turn
	q["log"] = log_built
	q["gate"] = -h * (w * 0.5 - 3.0)
	_building(plan_out, flats_out, q, "house", hx, hy, turn, "log" if log_built else "plaster", 2 if str(q["kind"]) == "burnt" else (1 if _r.randf() < 0.12 else 0), 5.0)
	# Shed: across the back of the yard, or along the fence opposite the house.
	if _r.randf() < 0.6:
		q["shed"] = [Vector2(h * (w * 0.5 - 3.6), yard - 1.2), 0.0]
	else:
		q["shed"] = [Vector2(-h * (w * 0.5 - 2.3), yard - 3.4), h * PI * 0.5]
	flats_out.append([on(q, q["shed"][0].x, q["shed"][0].y), 4.0])
	# Front garden: a birch or a lilac by the window. Behind the yard: a few fruit trees, then the beds.
	if _r.randf() < 0.45:
		_tree(q, "birch" if _r.randf() < 0.4 else "bush", h * (w * 0.5 - 1.2), 1.1, 0.8, 1.2)
	for i in range(_r.randi_range(1, 3)):
		_tree(q, "apple", -h * (w * 0.5 - 1.8 - i * 3.4), yard + 2.0 + _r.randf_range(-0.6, 0.6), 1.2, 1.6)
	if _r.randf() < 0.3:
		_tree(q, _any(["broadleaf_slim", "broadleaf_wide", "poplar"]), h * (w * 0.5 - 1.3), yard + 1.0, 1.3, 1.8)
	for i in range(_r.randi_range(1, 4)):
		_tree(q, "bush", h * (w * 0.5 - 0.7), _r.randf_range(yard + 4.0, d - 1.0), 0.6, 1.0)
	# The garden in beds across the whole plot: potatoes mostly, with cabbage, beet and a strip of sunflowers or maize.
	var y := yard + 4.6
	var beds: Array = []
	while y < d - 3.0:
		var deep := minf(_r.randf_range(4.5, 9.0), d - 1.2 - y)
		if deep < 2.0:
			break
		var crop := "potato"
		var roll := _r.randf()
		if roll > 0.88:
			crop = "bare"
		elif roll > 0.74:
			crop = "tall"
		elif roll > 0.46:
			crop = "cabbage"
		beds.append({"crop": crop, "x0": -w * 0.5 + 1.0, "x1": w * 0.5 - 1.0, "y0": y, "y1": y + deep})
		y += deep + 0.7
	q["beds"] = beds


func _any(a: Array) -> String:
	return a[_r.randi() % a.size()]


func _tree(q: Dictionary, sp: String, x: float, y: float, s0: float, s1: float) -> void:
	q["trees"].append([sp, on(q, x, y), s0, s1])


func _building(plan_out: Array, flats_out: Array, q: Dictionary, t: String, x: float, y: float, turn: float, style: String, damage: int, flat: float) -> void:
	var c := on(q, x, y)
	plan_out.append({"t": "modular_" + t, "c": c, "yaw": facing(q, turn) - PI, "style": style, "damage": damage, "tier": q["tier"]})
	flats_out.append([c, flat])


# ---------------------------------------------------------------- lines

static func _length(line: PackedVector2Array) -> float:
	var L := 0.0
	for i in range(line.size() - 1):
		L += line[i].distance_to(line[i + 1])
	return L


## [point, direction] this far down the line (beyond its ends it runs straight on).
static func _at(line: PackedVector2Array, at: float) -> Array:
	var left := at
	for i in range(line.size() - 1):
		var L := line[i].distance_to(line[i + 1])
		var u := (line[i + 1] - line[i]) / maxf(L, 0.001)
		if left <= L or i == line.size() - 2:
			# The direction turns evenly along the street, not at each corner of the line.
			var t := clampf(left / maxf(L, 0.001), 0.0, 1.0)
			var u0 := (line[i + 1] - line[maxi(i - 1, 0)]).normalized()
			var u1 := (line[mini(i + 2, line.size() - 1)] - line[i]).normalized()
			return [line[i] + u * left, u0.lerp(u1, t).normalized()]
		left -= L
	return [line[0], Vector2.RIGHT]
