class_name WorldPipeline
extends RefCounted
## Hierarchical Eastern European 1941 World Generation Pipeline.
## Orchestrates strict causal dependencies between layers:
##   1. WorldTerrainField (MACRO / MESO / MICRO elevation, slope, wetness, regions)
##   2. HydrologyGen (river following watershed valley, streams, ponds, wetlands, crossings)
##   3. SettlementGen: where the villages stand and the line of their streets
##   4. RoadNetwork: roads through the streets and straight over the crossings
##   5. SettlementGen: plots along the streets, each with house, yard and garden
##   6. Woods, then ParcelGen: the fields, cut to fit between everything above
##   7. WarTraces: what the advance of summer 1941 left behind, and why there

const HALF := 600.0   # 1200 x 1200 m combined-arms operational battlefield showcase
const RIDGE_X := 410.0
const SPAWN_X := 545.0


## The country the battle is fought in, when the grand campaign says so: {woods: share of the land under
## trees, fields: under the plough, town: 0 villages, 1 a town, 2 a city, marsh}. Empty: the usual sector.
static var country := {}


static func make_showcase(seed_v: int, style: String = "ukraine_steppe") -> Dictionary:
	if float(country.get("woods", 0.0)) > 0.42 or bool(country.get("marsh", false)):
		style = "belarus_forest"
	return MapValidator.generate_validated(seed_v, func(s: int) -> Dictionary:
		var p := WorldPipeline.new()
		return p._generate(s, style)
	)


func _generate(seed_v: int, style: String) -> Dictionary:
	var ws := WorldSeed.new(seed_v)
	var zmap := ZoneMap.new(HALF)
	var rnet := RoadNetwork.new(ws.sub_seed("roads"))

	# 1. Multi-scale Terrain Field
	var field := WorldTerrainField.new()
	field.setup(HALF, ws.sub_seed("terrain"), style)

	# 2. Hydrology Layer (watershed river + streams + ponds + crossings)
	var hydro := HydrologyGen.new()
	hydro.generate(field, ws.sub("hydrology"))

	# 3. Where the villages stand, and the line of their streets
	var set_gen := SettlementGen.new()
	set_gen.town = int(country.get("town", -1))
	set_gen.plan(field, hydro, ws.sub("settlements"))
	var settlements := set_gen.settlements
	var town: Dictionary = settlements[0]
	var east: Dictionary = settlements[1]

	# 4. Roads: they run through the streets and straight over the crossings
	var rng_r := ws.sub("roads")
	var spawn_w := Vector2(-SPAWN_X, rng_r.randf_range(-90.0, 90.0))
	var spawn_e := Vector2(SPAWN_X, rng_r.randf_range(-90.0, 90.0))
	var bridge: Dictionary = hydro.crossings[0]
	var bridge_c: Vector2 = bridge["pos"]
	var main: Array = [Vector2(-HALF + 2.0, spawn_w.y), spawn_w]
	var t_line := Array(town["street"])
	t_line.reverse()
	_over_land(field, spawn_w, t_line[0], rng_r, main)
	main.append_array(t_line)
	main.append_array(_approach(hydro, bridge, -1.0))
	main.append_array(_approach(hydro, bridge, 1.0))
	main.append_array(Array(east["street"]))
	_over_land(field, main[-1], spawn_e, rng_r, main)
	main.append_array([spawn_e, Vector2(HALF - 2.0, spawn_e.y)])
	rnet.add_road(main, RoadNetwork.Level.MAIN, "main_highway")

	# From the middle of the town a side street leaves for each hamlet, crosses the river there and
	# comes back to the highway behind the eastern village.
	var mid: int = (town["street"] as PackedVector2Array).size() / 2
	var first := 1.0 if rng_r.randf() < 0.5 else -1.0
	town["lanes"] = []
	for i in range(2):
		var ham: Dictionary = settlements[2 + i]
		var cr: Dictionary = hydro.crossings[int(ham["crossing"])]
		var j := mid + int(first * (4 if i == 0 else -4))
		var from: Vector2 = town["street"][j]
		var u: Vector2 = (town["street"][j + 1] - town["street"][j - 1]).normalized()
		var n := u.orthogonal()
		if n.dot((cr["pos"] as Vector2) - from) < 0.0:
			n = -n
		var lane := PackedVector2Array([from])
		var veer := rng_r.randf_range(-0.16, 0.16)
		for k in range(1, 15):
			lane.append(from + n.rotated(veer * k / 14.0) * k * 7.0)
		town["lanes"].append(lane)
		var sec := Array(lane)
		var street := Array(ham["street"])
		if float(ham["side"]) < 0.0:
			street.reverse()
			_over_land(field, sec[-1], street[0], rng_r, sec)
			sec.append_array(street)
			sec.append_array(_approach(hydro, cr, -1.0))
			sec.append_array(_approach(hydro, cr, 1.0))
		else:
			var w_side := _approach(hydro, cr, -1.0)
			_over_land(field, sec[-1], w_side[0], rng_r, sec)
			sec.append_array(w_side)
			sec.append_array(_approach(hydro, cr, 1.0))
			sec.append_array(street)
		var out: Vector2 = east["street"][-1] + (east["axis"] as Vector2) * (92.0 + 26.0 * i)
		var back := rnet.closest_point(out, RoadNetwork.Level.MAIN)
		_over_land(field, sec[-1], back, rng_r, sec)
		sec.append(back)
		rnet.add_road(sec, RoadNetwork.Level.SECONDARY, "secondary_%d" % i)

	if set_gen.town == 2:
		set_gen.plan_quarters(rnet)

	# 5. Plots along the streets, lanes between them, farms on their own out in the country
	set_gen.plan_farms(rnet)
	set_gen.lay_plots(rnet)
	rnet.paint_into_zones(zmap)
	zmap.paint_circle(spawn_w, 65.0, ZoneMap.Zone.SPAWN, "west_spawn")
	zmap.paint_circle(spawn_e, 65.0, ZoneMap.Zone.SPAWN, "east_spawn")
	var plan: Array = []
	var flats: Array = []
	set_gen.furnish(plan, flats)
	for q in set_gen.plots:
		zmap.paint_poly(q["poly"], ZoneMap.Zone.FARMSTEAD if str(q["tier"]) == "farm" else ZoneMap.Zone.VILLAGE_CORE)

	# Capture points: the streets themselves, and the bridge.
	var flags := [
		["A", settlements[2]["center"]],
		["B", town["center"]],
		["C", bridge_c],
		["D", east["center"]],
		["E", settlements[3]["center"]],
	]
	for fl in flags:  # the mast stands beside the road, not in it, and on dry ground
		fl[1] = _mast(fl[1], hydro, rnet, set_gen, 15.0 if fl[0] == "C" else 5.0)  # clear of the bridge ramps

	# 6. Woods, then the fields in what is left
	var woods := _woods(field, hydro, rnet, set_gen, ws.sub("forests"))
	for w in woods:
		zmap.paint_poly(ParcelGen._oval(w), ZoneMap.Zone.FOREST)
	var pgen := ParcelGen.new()
	pgen.wild = clampf(float(country.get("woods", 0.0)) * 1.5 - 0.5, 0.0, 0.9)
	pgen.generate(field, hydro, rnet, set_gen, woods, ws.sub("parcels"))
	var fields_rects: Array = []
	for pc in pgen.parcels:
		zmap.paint_poly(pc["poly"], {"wheat": ZoneMap.Zone.FIELD, "orchard": ZoneMap.Zone.GROVE}.get(pc["kind"], ZoneMap.Zone.OPEN))
		if pc["kind"] == "wheat":
			fields_rects.append(pc["rect"])
	for fl in flags:
		zmap.paint_circle(fl[1] as Vector2, 24.0, ZoneMap.Zone.OBJECTIVE, "flag_" + str(fl[0]))

	# 7. What the first weeks of the war left here
	var war := WarTraces.new().plan(field, hydro, rnet, set_gen, spawn_w, spawn_e, ws.sub("military"), pgen.parcels)

	return {
		"id": "eastern_sector_1941",
		"name": "Eastern European Sector 1941 (1200 m)",
		"seed": seed_v,
		"half": HALF,
		"ridge_x": RIDGE_X,
		"spawn_x": SPAWN_X,
		"lanes": [-220.0, 0.0, 220.0],
		"terrain_field": field,
		"hydrology": hydro,
		"parcels": pgen.parcels,
		"hedges": pgen.hedges,
		"settlements": settlements,
		"plots": set_gen.plots,
		"war": war,
		"zone_map": zmap,
		"road_network": rnet,
		"roads": [],
		"plan": plan,
		"flats": flats,
		"fields": fields_rects,
		"sunflowers": [],
		"orchards": [],
		"woods": woods,
		"country": country,
		"trenches": [],
		"flags": flags,
		"ravine": [],
		"farms": [],
		"wrecks": [],
		"crater_x": Vector2(20.0, 420.0),
		"river_spline": hydro.river_spline,
		"river_half_width": hydro.river_half_width,
		"river_crossings": hydro.crossings,
	}


## The nearest place beside the road where a flagpole and the men at it have room.
static func _mast(at: Vector2, hydro: HydrologyGen, rnet: RoadNetwork, set_gen: SettlementGen, dry: float) -> Vector2:
	var best := at
	var best_score := INF
	for ring in range(1, 60):
		var r := ring * 0.8
		if r > best_score:
			break
		for k in range(24):
			var p := at + Vector2.from_angle(TAU * k / 24.0) * r
			var road := rnet.distance_to_road(p)
			if road < 1.3 or hydro.is_water(p, dry):
				continue
			var score := r + road
			for q in set_gen.plots:
				var poly: PackedVector2Array = q["poly"]
				var inside := Geometry2D.is_point_in_polygon(p, poly)
				if inside:
					score += 14.0  # somebody's yard: only if there is nothing else
				for i in range(poly.size()):
					if Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()]).distance_to(p) < 1.8:
						score += 40.0  # in the fence
			if score < best_score:
				best_score = score
				best = p
	return best


## The straight stretch from the bank up to the middle of the crossing, in the order west to east.
func _approach(hydro: HydrologyGen, cr: Dictionary, side: float) -> Array:
	var d := SettlementGen._bank(cr, side)
	var p: Vector2 = cr["pos"]
	var e := hydro.river_half_width
	var out := [p + d * (e + 24.0), p + d * (e + 8.0), p + d * 3.0]
	if side > 0.0:
		out.reverse()
	return out


## Bends in the open country between two places: round the hills, one every 80 m or so.
func _over_land(field: WorldTerrainField, a: Vector2, b: Vector2, rng: RandomNumberGenerator, into: Array) -> void:
	var n := int(a.distance_to(b) / 80.0)
	var perp := (b - a).normalized().orthogonal()
	for k in range(1, n + 1):
		var t := float(k) / (n + 1)
		var base := a.lerp(b, t)
		var best := base
		var best_cost := INF
		for off: float in [-20.0, -10.0, 0.0, 10.0, 20.0]:
			var p := base + perp * (off * sin(t * PI) + rng.randf_range(-4.0, 4.0))
			var cost := field.slope_at(p.x, p.y) + field.wetness_at(p.x, p.y) * 0.05
			if cost < best_cost:
				best_cost = cost
				best = p
		into.append(best)


## Woods on the hills and in the wet corners; none in a village, on a capture point or where a side starts.
func _woods(field: WorldTerrainField, hydro: HydrologyGen, rnet: RoadNetwork, set_gen: SettlementGen, rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	var most := 26
	var tries := 170
	var share := float(country.get("woods", -1.0))
	var gap := 12.0
	var target := INF  # ground under trees, in square metres
	if share >= 0.0:  # as much wood as grows round that place on the map, as far as a computer can draw it
		target = minf(share * 0.72, 0.46) * pow(HALF * 2.0, 2.0)
		most = 400
		tries = 260 + int(share * 900.0)
		gap = lerpf(14.0, -14.0, clampf(share * 1.8, 0.0, 1.0))
	var covered := 0.0
	for i in range(tries):
		if out.size() >= most or covered >= target:
			break
		var c := Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * (HALF - 40.0)
		var size := Vector2(rng.randf_range(56.0, 130.0), rng.randf_range(50.0, 120.0))
		if absf(c.x) > SPAWN_X - 75.0 - size.x * 0.5 and absf(c.y) < 300.0:
			continue
		if i < (110 if share < 0.35 else 0) and field.region_at(c.x, c.y) != WorldTerrainField.RegionType.FOREST:
			continue
		var r := Rect2(c - size * 0.5, size)
		var ok := true
		for w: Rect2 in out:
			ok = ok and not w.grow(maxf(gap, -0.3 * minf(w.size.x, w.size.y))).intersects(r)
		for cr in hydro.crossings:
			ok = ok and not r.grow(26.0).has_point(cr["pos"])
		if not ok or rnet.distance_to_road_far(c, RoadNetwork.Level.SECONDARY) < minf(size.x, size.y) * 0.42:
			continue
		var edge := ParcelGen._oval(r.grow(7.0))
		for q in set_gen.plots:
			if (q["p"] as Vector2).distance_to(c) < 150.0 and not Geometry2D.intersect_polygons(edge, q["poly"]).is_empty():
				ok = false
				break
		if ok:
			out.append(r)
			covered += size.x * size.y * 0.88
			# Few woods are one neat clump: most have a spur or two.
			for k in range(rng.randi_range(0, 2)):
				var part := size * rng.randf_range(0.42, 0.66)
				var spur := Rect2(c + Vector2.from_angle(rng.randf() * TAU) * size * 0.46 - part * 0.5, part)
				var clear := absf(spur.get_center().x) < SPAWN_X - 95.0 or absf(spur.get_center().y) > 260.0
				for cr in hydro.crossings:
					clear = clear and not spur.grow(26.0).has_point(cr["pos"])
				var rim := ParcelGen._oval(spur.grow(6.0))
				for q in set_gen.plots:
					if not clear:
						break
					clear = (q["p"] as Vector2).distance_to(spur.get_center()) > 150.0 or Geometry2D.intersect_polygons(rim, q["poly"]).is_empty()
				if clear:
					out.append(spur)
					covered += part.x * part.y * 0.4
	return out
