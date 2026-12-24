class_name WarTraces
extends RefCounted
## What the first weeks of the war left in this place, summer 1941. The front went over it in days,
## so nobody dug proper trenches: rifle pits scraped out in an hour where one can see the crossing,
## a gun position in sandbags beside the road, a barricade of carts and logs where the street begins,
## and further back the column that aircraft caught on the open road.
## Everything has a reason to be where it is; SetDresser puts it there.

var props: Array = []     # [kind, place, heading, distance to keep from the road (-1: may stand on it)]
var pits: Array = []      # [place, towards the enemy]
var craters: Array = []   # [place, radius, depth]
var ruts: Array = []      # [from, to]
var walls: Array = []     # [from, to, towards the enemy] sandbags

var _r: RandomNumberGenerator
var _f: WorldTerrainField
var _hyd: HydrologyGen
var _roads: RoadNetwork
var _set: SettlementGen


func plan(field: WorldTerrainField, hydro: HydrologyGen, rnet: RoadNetwork, set_gen: SettlementGen, spawn_w: Vector2, spawn_e: Vector2, rng: RandomNumberGenerator) -> Dictionary:
	_r = rng
	_f = field
	_hyd = hydro
	_roads = rnet
	_set = set_gen
	for i in range(hydro.crossings.size()):
		_crossing(hydro.crossings[i], i == 0)
	var town: Dictionary = set_gen.settlements[0]
	var east: Dictionary = set_gen.settlements[1]
	# Each side closed the street the enemy would come down: the town looks west, the village to the bridge.
	_barricade(town["street"], town["street"].size() - 1, town["axis"])
	_barricade(east["street"], 0, -(east["axis"] as Vector2))
	_column(east["street"][-1], spawn_e, 6)
	_column(town["street"][-1], spawn_w, 3)
	for s in set_gen.settlements.slice(2, 4):
		_pits(s["street"][-1] + (s["axis"] as Vector2) * 9.0, s["axis"], 3)
	return {"props": props, "pits": pits, "craters": craters, "ruts": ruts, "walls": walls}


func _at(p: Vector2, m: float) -> Vector2:
	return p + Vector2(_r.randf_range(-m, m), _r.randf_range(-m, m))


func _open(p: Vector2, gap: float, road := 3.0) -> bool:
	if _hyd.is_water(p, gap) or _roads.distance_to_road(p) < road or maxf(absf(p.x), absf(p.y)) > _f.half_size - 30.0:
		return false
	for q in _set.plots:
		if (q["p"] as Vector2).distance_squared_to(p) < 6400.0 and Geometry2D.is_point_in_polygon(p, q["poly"]):
			return false
	return true


## Both banks: men dug in on either side of the road, on the best of the ground that looks down on the crossing.
func _crossing(cr: Dictionary, main: bool) -> void:
	var c: Vector2 = cr["pos"]
	for side: float in [-1.0, 1.0]:
		var out := SettlementGen._bank(cr, side)
		var n := out.orthogonal()
		for flank: float in ([-1.0, 1.0] if main else [1.0 if _r.randf() < 0.5 else -1.0]):
			var best := Vector2.INF
			var best_h := -INF
			for i in range(24):
				var p := c + out * _r.randf_range(_hyd.river_half_width + 14.0, _hyd.river_half_width + 34.0) + n * flank * _r.randf_range(13.0, 40.0)
				var h := _f.height_at(p.x, p.y)
				if h > best_h and _open(p, 8.0, 8.0):
					best_h = h
					best = p
			if best != Vector2.INF:
				_pits(best, -out, 4 if main else 3)
		if main:
			# A gun or a machine gun behind sandbags, a few steps off the road, shooting along the bridge.
			for i in range(20):
				var p := c + out * _r.randf_range(_hyd.river_half_width + 12.0, _hyd.river_half_width + 22.0) + n * (1.0 if i % 2 == 0 else -1.0) * _r.randf_range(8.0, 12.0)
				if _open(p, 5.0, 4.6):
					_nest(p, (c - p).normalized(), side)
					break
	# Aircraft tried for the bridge and mostly missed.
	for i in range(11 if main else 4):
		var a := _r.randf() * TAU
		var p := c + Vector2.from_angle(a) * _r.randf_range(11.0, 46.0)
		if _roads.distance_to_road(p) > 3.6 and not _hyd.is_water(p, 3.0) and _open(p, 3.0, 3.6):
			craters.append([p, _r.randf_range(1.5, 2.7), _r.randf_range(0.8, 1.3)])


## A section's rifle pits: a ragged line, a few steps apart, never a ruler-straight one.
func _pits(c: Vector2, foe: Vector2, men: int) -> void:
	var u := foe.orthogonal()
	for i in range(men):
		var p := c + u * ((i - (men - 1) * 0.5) * _r.randf_range(3.4, 5.4)) + foe * _r.randf_range(-1.8, 1.8)
		if _open(p, 5.0, 2.6):
			pits.append([p, foe])
			if _r.randf() < 0.3:
				props.append(["ammo_open", p - foe * 1.7 + u * _r.randf_range(-0.5, 0.5), _r.randf() * TAU, 1.0])


func _nest(p: Vector2, foe: Vector2, side: float) -> void:
	for k in range(3):
		var d := foe.rotated((k - 1) * 0.95)
		var w := d.orthogonal() * 1.32
		walls.append([p + d * 2.3 - w, p + d * 2.3 + w, d])
	var u := foe.orthogonal()
	props.append(["ammo_open", p - foe * 0.9 + u * 0.8, _r.randf() * TAU, 0.5])
	props.append(["ammo_su" if side > 0.0 else "ammo_de", p - foe * 2.6 - u * 0.9, u.angle() + _r.randf_range(-0.3, 0.3), 0.5])
	props.append(["crate", p - foe * 2.9 + u * 0.9, u.angle() + _r.randf_range(-0.5, 0.5), 0.5])


## Whatever the street had, dragged across it: it shuts one half of the road and leaves a bend to get through.
func _barricade(line: PackedVector2Array, at: int, out: Vector2) -> void:
	var c: Vector2 = line[at] + out * 7.0
	c = _roads.closest_point(c, RoadNetwork.Level.MAIN)
	var u := out.normalized()
	var n := u.orthogonal() * (1.0 if _r.randf() < 0.5 else -1.0)
	# First half on one side of the road, the second a cart's length further on, on the other.
	props.append(["cart", c + n * 1.5, n.angle() + _r.randf_range(-0.15, 0.15), -1.0])
	props.append(["logs", c + n * 4.3, n.angle() + _r.randf_range(-0.1, 0.1), -1.0])
	props.append(["logs", c + n * 1.9 + u * 1.7, n.angle() + _r.randf_range(-0.1, 0.1), -1.0])
	props.append(["harrow", c + n * 0.2 + u * 3.1, n.angle() + 0.2, -1.0])
	props.append(["barrel", c - n * 0.4 + u * 0.9, 0.0, -1.0])
	props.append(["barrel", c - n * 0.5 + u * 1.7, 1.0, -1.0])
	props.append(["crate_stack", c + n * 3.9 - u * 1.4, n.angle() + 0.3, -1.0])
	walls.append([c + n * 5.6 + u * 0.6, c + n * 8.2 + u * 0.2, u])
	var c2 := c - u * 9.0
	props.append(["cart_b", c2 - n * 1.9, n.angle() + _r.randf_range(-0.2, 0.2), -1.0])
	props.append(["fallen_log", c2 - n * 4.4 + u * 0.8, n.angle() + _r.randf_range(-0.2, 0.2), -1.0])
	props.append(["logs", c2 - n * 2.3 + u * 1.6, n.angle() + _r.randf_range(-0.1, 0.1), -1.0])
	props.append(["drums", c2 - n * 3.6 - u * 1.6, _r.randf() * TAU, -1.0])
	props.append(["crate", c2 - n * 1.0 - u * 1.4, n.angle() + 0.4, -1.0])
	walls.append([c2 - n * 5.4 + u * 0.3, c2 - n * 8.0 + u * 0.1, u])
	_pits(c + n * 9.5 - u * 1.0, u, 2)
	_pits(c - n * 9.5 - u * 2.0, u, 2)


## Lorries and farm carts caught nose to tail on the open road: some still on it at the edge,
## some driven for the ditch, and the bomb holes that explain it.
func _column(from: Vector2, spawn: Vector2, many: int) -> void:
	var run: Array = []
	for rd in _roads.lines:
		if int(rd["level"]) == RoadNetwork.Level.MAIN:
			var L := 0.0
			var pts: PackedVector2Array = rd["pts"]
			for i in range(pts.size() - 1):
				var p := pts[i]
				if p.distance_to(from) > 88.0 and p.distance_to(spawn) > 84.0 and signf(p.x) == signf(spawn.x) and absf(p.x) > absf(from.x) and absf(p.x) < absf(spawn.x):
					run.append([p, (pts[i + 1] - pts[i]).normalized()])
	if run.size() < 4:
		return
	var at := _r.randi_range(0, maxi(0, run.size() - many * 3))
	var away := 1.0 if spawn.x > 0.0 else -1.0
	for i in range(many):
		if at >= run.size():
			break
		var p: Vector2 = run[at][0]
		var u: Vector2 = run[at][1] * away * signf((run[at][1] as Vector2).x)
		var side := 1.0 if i % 2 == 0 else -1.0
		var n := u.orthogonal() * side
		var fled := _r.randf()
		var c := p + n * (3.9 + fled * 3.4)
		var kind := "truck" if i % 3 != 2 else ("cart" if _r.randf() < 0.5 else "cart_b")
		# The lorry's long side is its front to back; swung further round the further it ran for the ditch.
		var ang := u.angle() + side * (0.08 + fled * 0.7) + PI * 0.5
		props.append([kind, c, ang, 0.2])
		ruts.append([p - u * 9.0, c])
		for k in range(_r.randi_range(1, 3)):
			props.append([["crate", "drums", "ammo_su", "crate", "jerrycans"][_r.randi() % 5], _at(c - u * _r.randf_range(3.6, 5.5), 1.6), _r.randf() * TAU, 0.5])
		if _r.randf() < 0.75:
			var b := p - n * _r.randf_range(5.5, 12.0) + u * _r.randf_range(-6.0, 6.0)
			if _roads.distance_to_road(b) > 3.4:
				craters.append([b, _r.randf_range(1.5, 2.6), _r.randf_range(0.8, 1.2)])
		at += _r.randi_range(2, 3)
