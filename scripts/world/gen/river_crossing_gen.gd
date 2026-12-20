class_name RiverCrossingGen
extends RefCounted
## Redesigned Eastern Front 1941 River Crossing showcase (640 x 640 m, 100% deterministic).
## Demonstrates the full geographic hydrology pipeline:
##   GEOGRAPHY -> TERRAIN -> HYDROLOGY -> VARIABLE-WIDTH RIVER -> FLOODPLAIN ->
##   BRIDGES & FORDS -> CURVED ROADS -> BRIDGEHEAD SETTLEMENTS -> IRREGULAR PARCELS ->
##   TACTICAL HIGH-GROUND DEFENSES.

const HALF := 320.0
const RIDGE_X := 215.0
const SPAWN_X := 290.0


static func make(seed_v: int) -> Dictionary:
	return MapValidator.generate_validated(seed_v, func(s: int) -> Dictionary:
		var g := RiverCrossingGen.new()
		return g._make(s)
	)


func _make(seed_v: int) -> Dictionary:
	var ws := WorldSeed.new(seed_v)
	var zmap := ZoneMap.new(HALF)
	var rnet := RoadNetwork.new(ws.sub_seed("roads"))

	# 1. Organic Multi-Scale Valley Terrain (ridges on West & East banks overlooking river basin)
	var field := WorldTerrainField.new()
	field.setup(HALF, ws.sub_seed("terrain"), "river_valley")

	# 2. Full Geographic Hydrology v2 (meandering river, variable width, asymmetric banks,
	#    tributary stream, gravel island/sandbar, irregular floodplain)
	var hydro := RiverGenerator.generate(field, HALF, ws.sub_seed("hydrology"))

	# 3. Geographically Optimal Crossings (central road bridge + north military crossing + south rocky ford)
	var crossings := CrossingGenerator.plan_crossings(hydro, ws.sub_seed("crossings"))
	var c_main: Vector2 = crossings[0]["pos"]
	var c_north: Vector2 = crossings[1]["pos"]
	var c_south: Vector2 = crossings[2]["pos"]

	# 4. Curved Road Network aware of crossings (MAIN highway across bridge, SECONDARY to flanks)
	var rng_r := ws.sub("roads")
	var spawn_w := Vector2(-SPAWN_X, rng_r.randf_range(-42.0, 42.0))
	var spawn_e := Vector2(SPAWN_X, rng_r.randf_range(-42.0, 42.0))
	var west_hub := Vector2(c_main.x - 115.0, c_main.y + rng_r.randf_range(-26.0, 26.0))
	var east_hub := Vector2(c_main.x + 115.0, c_main.y + rng_r.randf_range(-26.0, 26.0))

	rnet.add_curved_road([spawn_w, west_hub, c_main, east_hub, spawn_e], RoadNetwork.Level.MAIN, "bridge_highway", 4)
	rnet.add_curved_road([west_hub, Vector2(c_north.x - 88.0, c_north.y), c_north, Vector2(c_north.x + 88.0, c_north.y), east_hub], RoadNetwork.Level.SECONDARY, "north_crossing_road", 4)
	rnet.add_curved_road([west_hub, Vector2(c_south.x - 88.0, c_south.y), c_south, Vector2(c_south.x + 88.0, c_south.y), east_hub], RoadNetwork.Level.SECONDARY, "south_ford_track", 4)
	rnet.paint_into_zones(zmap)

	zmap.paint_circle(spawn_w, 46.0, ZoneMap.Zone.SPAWN, "west_spawn")
	zmap.paint_circle(spawn_e, 46.0, ZoneMap.Zone.SPAWN, "east_spawn")

	# 5. Bridgehead Settlements on river terraces OUTSIDE the floodplain
	var plan: Array = []
	var flats: Array = []
	var rng_b := ws.sub("buildings")
	var placed: Array[Vector2] = []
	var hubs := [
		{"c": west_hub, "tier": "village", "rad": 74.0},
		{"c": east_hub, "tier": "village", "rad": 74.0},
		{"c": Vector2(c_north.x - 95.0, c_north.y), "tier": "hamlet", "rad": 46.0},
		{"c": Vector2(c_south.x + 95.0, c_south.y), "tier": "hamlet", "rad": 46.0},
	]
	for hb in hubs:
		var hc: Vector2 = hb["c"]
		var hrad: float = float(hb["rad"])
		zmap.paint_circle(hc, hrad * 0.65, ZoneMap.Zone.VILLAGE_CORE, str(hb["tier"]))
		for seg in rnet.segments:
			var a: Vector2 = seg["a"]
			var b: Vector2 = seg["b"]
			var mid := (a + b) * 0.5
			if mid.distance_to(hc) > hrad:
				continue
			var sdir := (b - a).normalized()
			var perp := Vector2(-sdir.y, sdir.x)
			for side_v in [-1.0, 1.0]:
				var side: float = float(side_v)
				if rng_b.randf() > 0.62:
					continue
				var bp: Vector2 = mid + perp * (side * rng_b.randf_range(9.0, 14.0))
				var hq := hydro.query_point(bp.x, bp.y)
				if bool(hq["in_water"]) or float(hq["floodplain"]) > 0.35:
					continue
				if rnet.distance_to_road(bp, RoadNetwork.Level.STREET) < 7.5:
					continue
				var ok := true
				for q in placed:
					if bp.distance_squared_to(q) < 280.0:
						ok = false
						break
				if not ok:
					continue
				var yaw := atan2(sdir.y, sdir.x) + (0.0 if side > 0.0 else PI) + rng_b.randf_range(-0.12, 0.12)
				var btype := "modular_house" if rng_b.randf() < 0.70 else "modular_barn"
				plan.append({"t": btype, "c": bp, "yaw": yaw, "style": "plaster" if rng_b.randf() < 0.65 else "timber", "damage": 1 if rng_b.randf() < 0.25 else 0})
				flats.append([bp, 11.0])
				placed.append(bp)

	# 6. Irregular Agricultural Parcels respecting river & floodplain
	var fields_rects: Array = []
	var sunflower_rects: Array = []
	var orchard_rects: Array = []
	var wood_rects: Array = []
	var rng_f := ws.sub("fields")
	for _k in range(28):
		var fx := rng_f.randf_range(-HALF + 52.0, HALF - 52.0)
		var fz := rng_f.randf_range(-HALF + 52.0, HALF - 52.0)
		var hq := hydro.query_point(fx, fz)
		if bool(hq["in_water"]) or float(hq["dist_to_river"]) < float(hq["half_width"]) + 28.0:
			continue
		if rnet.distance_to_road(Vector2(fx, fz), RoadNetwork.Level.SECONDARY) < 22.0:
			continue
		var zn := zmap.zone_at(fx, fz)
		if zn == ZoneMap.Zone.VILLAGE_CORE or zn == ZoneMap.Zone.SPAWN:
			continue
		var fw := rng_f.randf_range(34.0, 68.0)
		var fd := rng_f.randf_range(28.0, 58.0)
		var rect := Rect2(fx - fw * 0.5, fz - fd * 0.5, fw, fd)
		var wet := field.wetness_at(fx, fz)
		if wet > 0.58 or rng_f.randf() < 0.34:
			wood_rects.append(rect)
			zmap.paint_rect(rect, ZoneMap.Zone.FOREST, "riverside_grove")
		elif rng_f.randf() < 0.62:
			fields_rects.append(rect)
			zmap.paint_rect(rect, ZoneMap.Zone.FIELD, "wheat_parcel")
		else:
			sunflower_rects.append(rect)
			zmap.paint_rect(rect, ZoneMap.Zone.FIELD, "sunflower_parcel")

	# 7. Tactical Bridgehead & Overlook Trenches (defending all 3 crossings)
	var trenches: Array = []
	for cr in crossings:
		var cp: Vector2 = cr["pos"]
		var cdir: Vector2 = cr["dir"]
		var perp := Vector2(-cdir.y, cdir.x)
		for side_v in [-1.0, 1.0]:
			var tp: Vector2 = cp + cdir * (float(side_v) * 32.0)
			var hq := hydro.query_point(tp.x, tp.y)
			if not bool(hq["in_water"]) and rnet.distance_to_road(tp, RoadNetwork.Level.SECONDARY) > 8.0:
				trenches.append([tp - perp * 11.0, tp + perp * 11.0])
				zmap.paint_circle(tp, 14.0, ZoneMap.Zone.TRENCH, "bridgehead_trench")

	# 8. Contextual Riverside & Road Details (utility poles along highway, rural carts/hay)
	var detail_props: Array = []
	var pole_acc := 0.0
	for seg in rnet.segments:
		if int(seg["level"]) != RoadNetwork.Level.MAIN:
			continue
		var a: Vector2 = seg["a"]
		var b: Vector2 = seg["b"]
		pole_acc += a.distance_to(b)
		if pole_acc >= 36.0:
			pole_acc = 0.0
			var d := (b - a).normalized()
			var pp := b + Vector2(-d.y, d.x) * 5.2
			if not bool(hydro.query_point(pp.x, pp.y)["in_water"]):
				detail_props.append({"kind": "utility_pole", "pos": pp, "yaw": atan2(d.y, d.x)})
	for hb in hubs:
		var hc: Vector2 = hb["c"]
		for _p in range(3):
			var pp := hc + Vector2(rng_b.randf_range(-28.0, 28.0), rng_b.randf_range(-28.0, 28.0))
			if not bool(hydro.query_point(pp.x, pp.y)["in_water"]) and rnet.distance_to_road(pp, RoadNetwork.Level.STREET) > 6.0:
				detail_props.append({"kind": "wooden_cart" if rng_b.randf() < 0.5 else "haystack_round", "pos": pp, "yaw": rng_b.randf_range(0.0, TAU)})

	# Capture points on strategic crossings & bridgeheads
	var flags := [
		["A", Vector2(c_south.x - 85.0, c_south.y)],
		["B", west_hub],
		["C", c_main],
		["D", east_hub],
		["E", Vector2(c_north.x + 85.0, c_north.y)],
	]
	for fl in flags:
		zmap.paint_circle(fl[1] as Vector2, 22.0, ZoneMap.Zone.OBJECTIVE, "flag_" + str(fl[0]))

	return {
		"id": "river_crossing",
		"kind": "generated",
		"seed": seed_v,
		"name": "River Crossing (640 m, Hydrology v2)",
		"half": HALF,
		"ridge_x": RIDGE_X,
		"spawn_x": SPAWN_X,
		"lanes": [c_south.y, c_main.y, c_north.y],
		"terrain_field": field,
		"hydrology_v2": hydro,
		"zone_map": zmap,
		"road_network": rnet,
		"roads": [],
		"plan": plan,
		"detail_props": detail_props,
		"flats": flats,
		"fields": fields_rects,
		"tall": sunflower_rects,
		"orchards": orchard_rects,
		"woods": wood_rects,
		"swamps": [],
		"trenches": trenches,
		"ravine": [],
		"farms": [],
		"wrecks": [],
		"crater_x": Vector2(20.0, 240.0),
		"flags": flags,
	}
