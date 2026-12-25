class_name ParcelGen
extends RefCounted
## The open land: the big fields of the collective farm. The country is cut into blocks along bent
## lines, and whatever is already there is cut out of them, so a field ends at the verge of the road,
## at the back fences of the village, at the edge of the wood and at the meadows by the river, as it
## does in the country, and nothing lies across anything else.

var parcels: Array = []   # {poly, rect, center, angle, kind, area}
var wild := 0.0           # in a forest most clearings are meadows, not corn
var hedges: Array = []    # [[a, b, kind], ...] rows between the fields: "bush", "poplar", "birch"

var _r: RandomNumberGenerator
var _bend := FastNoiseLite.new()
var _turn := 0.0
var _lines: Array = []


func generate(field: WorldTerrainField, hydro: HydrologyGen, rnet: RoadNetwork, set_gen: SettlementGen, woods: Array, rng: RandomNumberGenerator) -> void:
	_r = rng
	parcels.clear()
	hedges.clear()
	_lines.clear()
	_bend.seed = rng.randi()
	_bend.frequency = 0.0032
	_turn = rng.randf_range(-0.22, 0.22)
	var S := field.half_size - 12.0
	var blocks: Array = []
	_split(Rect2(-S * 1.25, -S * 1.25, S * 2.5, S * 2.5), 0, blocks)

	# What the fields have to make room for.
	var cut: Array = []
	for rd in rnet.lines:
		cut.append_array(Geometry2D.offset_polyline(rd["pts"], float(rd["w"]) * 0.5 + (3.6 if int(rd["level"]) < RoadNetwork.Level.PATH else 1.6), Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND))
	cut.append_array(Geometry2D.offset_polyline(PackedVector2Array(hydro.river_spline), hydro.river_half_width + 9.0, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND))
	for pond in hydro.ponds:
		cut.append(_disc(pond["pos"], float(pond["radius"]) + 7.0))
	for q in set_gen.plots:
		cut.append_array(Geometry2D.offset_polygon(q["poly"], 2.4))
	for w in woods:
		cut.append(_oval(w))
	for i in range(cut.size()):
		if Geometry2D.is_polygon_clockwise(cut[i]):
			cut[i].reverse()
	var boxes: Array = cut.map(func(c): return _box(c))
	var land := PackedVector2Array([Vector2(-S, -S), Vector2(S, -S), Vector2(S, S), Vector2(-S, S)])

	for b: Rect2 in blocks:
		var poly := _outline(b.grow(-1.3))
		var pieces: Array = Geometry2D.intersect_polygons(poly, land)
		var bb := _box(poly)
		for i in range(cut.size()):
			if not bb.intersects(boxes[i]):
				continue
			var next: Array = []
			for pc in pieces:
				for part in Geometry2D.clip_polygons(pc, cut[i]):
					if not Geometry2D.is_polygon_clockwise(part) and SettlementGen._area(part) > 260.0:
						next.append(part)
			pieces = next
		for pc: PackedVector2Array in pieces:
			_add(pc, b, field, hydro, set_gen)

	for ln in _lines:
		if _r.randf() > 0.42:
			continue
		var roll := _r.randf()
		var kind := "poplar" if roll < 0.2 else ("birch" if roll < 0.34 else "bush")
		var n := maxi(1, int(ln[0].distance_to(ln[1]) / 26.0))
		for i in range(n):
			if _r.randf() < 0.14:
				continue  # a way through
			hedges.append([_warp(ln[0].lerp(ln[1], float(i) / n)), _warp(ln[0].lerp(ln[1], float(i + 1) / n)), kind])


func _add(poly: PackedVector2Array, b: Rect2, field: WorldTerrainField, hydro: HydrologyGen, set_gen: SettlementGen) -> void:
	var area := SettlementGen._area(poly)
	var c := _inside(poly)
	if c == Vector2.INF:
		return
	var home := INF
	for q in set_gen.plots:
		home = minf(home, c.distance_to(SettlementGen.on(q, 0.0, float(q["d"]))))
	var wet := field.wetness_at(c.x, c.y)
	var kind := "wheat"
	var roll := _r.randf()
	if hydro.distance_to_river(c) < hydro.river_half_width + 34.0 or wet > 0.72 or field.slope_at(c.x, c.y) > 0.2:
		kind = "pasture"       # hay meadow by the water
	elif area < 1500.0:
		kind = "pasture" if roll < 0.75 else "fallow_mud"
	elif home < 46.0:
		# Close to the houses: the common where the cows go, a few orchards, and the nearest corn.
		kind = "pasture" if roll < 0.42 else ("orchard" if roll < 0.56 and area < 9000.0 else ("fallow_mud" if roll < 0.68 else "wheat"))
	elif roll > 0.84:
		kind = "fallow_mud"
	elif roll > 0.66:
		kind = "pasture"
	if wild > 0.0 and (kind == "fallow_mud" and wild > 0.3 or kind in ["wheat", "fallow_mud"] and _r.randf() < wild):
		kind = "pasture"
	parcels.append({"poly": poly, "rect": _box(poly), "center": c, "area": area, "kind": kind,
		"angle": _turn + (0.0 if b.size.x > b.size.y else PI * 0.5) + _swing(c)})


func _split(r: Rect2, depth: int, out: Array) -> void:
	var long := maxf(r.size.x, r.size.y)
	if long < 120.0 or (long < 210.0 and _r.randf() < 0.42):
		out.append(r)
		return
	var k := _r.randf_range(0.36, 0.64)
	if r.size.x > r.size.y:
		var x := r.size.x * k
		_lines.append([r.position + Vector2(x, 0.0), Vector2(r.position.x + x, r.end.y)])
		_split(Rect2(r.position, Vector2(x, r.size.y)), depth + 1, out)
		_split(Rect2(r.position + Vector2(x, 0.0), Vector2(r.size.x - x, r.size.y)), depth + 1, out)
	else:
		var y := r.size.y * k
		_lines.append([r.position + Vector2(0.0, y), Vector2(r.end.x, r.position.y + y)])
		_split(Rect2(r.position, Vector2(r.size.x, y)), depth + 1, out)
		_split(Rect2(r.position + Vector2(0.0, y), Vector2(r.size.x, r.size.y - y)), depth + 1, out)


## The bend that keeps the fields from lying in a chequerboard.
func _warp(p: Vector2) -> Vector2:
	return (p + Vector2(_bend.get_noise_2d(p.x, p.y), _bend.get_noise_2d(p.x + 700.0, p.y - 300.0)) * 62.0).rotated(_turn)


## How much the bend turns things round this place.
func _swing(c: Vector2) -> float:
	var p := c.rotated(-_turn)
	return (_warp(p + Vector2(20.0, 0.0)) - _warp(p - Vector2(20.0, 0.0))).angle() - _turn


func _outline(b: Rect2) -> PackedVector2Array:
	var q := [b.position, Vector2(b.end.x, b.position.y), b.end, Vector2(b.position.x, b.end.y)]
	var out := PackedVector2Array()
	for i in range(4):
		var a: Vector2 = q[i]
		var e: Vector2 = q[(i + 1) % 4]
		var n := maxi(1, int(a.distance_to(e) / 22.0))
		for k in range(n):
			out.append(_warp(a.lerp(e, float(k) / n)))
	return out


static func _box(poly: PackedVector2Array) -> Rect2:
	var r := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		r = r.expand(p)
	return r


static func _disc(c: Vector2, rad: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(20):
		out.append(c + Vector2.from_angle(TAU * i / 20.0) * rad)
	return out


## The outline trees are planted in (see Village._plant_trees): a rounded box.
static func _oval(r: Rect2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(28):
		var a := TAU * i / 28.0
		var d := Vector2(cos(a), sin(a))
		var k := pow(pow(absf(d.x), 3.0) + pow(absf(d.y), 3.0), -1.0 / 3.0)
		out.append(r.get_center() + d * k * (r.size * 0.5 + Vector2(1.5, 1.5)))
	return out


## Some point well inside; the middle of a bent field may lie outside it.
func _inside(poly: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for p in poly:
		c += p / poly.size()
	if Geometry2D.is_point_in_polygon(c, poly):
		return c
	var b := _box(poly)
	for i in range(30):
		var p := b.position + b.size * Vector2(_r.randf(), _r.randf())
		if Geometry2D.is_point_in_polygon(p, poly):
			return p
	return Vector2.INF
