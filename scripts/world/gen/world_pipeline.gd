class_name WorldPipeline
extends RefCounted
## Hierarchical Eastern European 1941 World Generation Pipeline.
## Orchestrates strict causal dependencies between layers:
##   1. WorldTerrainField (MACRO / MESO / MICRO elevation, slope, wetness, regions)
##   2. HydrologyGen (river following watershed valley, streams, ponds, wetlands, crossings)
##   3. SettlementGen anchors (town, village, hamlets, farms on buildable terrain near crossings)
##   4. RoadNetwork (5-tier terrain-aware curved roads crossing rivers at bridges/fords)
##   5. SettlementGen internal streets + road-aligned modular buildings (density gradients)
##   6. ParcelGen (irregular rotated-BSP agricultural fields, orchards, pastures & farm tracks)
##   7. Contextual Military Positions (trenches/sandbags overlooking bridges & approaches)
##   8. Regional Forests & Contextual World Detailing (roads, farms, villages, forests, military)

const HALF := 600.0   # 1200 x 1200 m combined-arms operational battlefield showcase
const RIDGE_X := 410.0
const SPAWN_X := 545.0


static func make_showcase(seed_v: int, style: String = "ukraine_steppe") -> Dictionary:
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

	# 3. Settlement Anchors (influenced by terrain & river crossings)
	var set_gen := SettlementGen.new()
	var settlements := set_gen.plan_anchors(field, hydro, ws.sub("settlements"))

	# 4. Hierarchical Terrain-Aware Road Network (MAIN -> SECONDARY -> STREET -> PATH)
	var rng_r := ws.sub("roads")
	var spawn_w := Vector2(-SPAWN_X, rng_r.randf_range(-90.0, 90.0))
	var spawn_e := Vector2(SPAWN_X, rng_r.randf_range(-90.0, 90.0))
	var bridge_c: Vector2 = hydro.crossings[0]["pos"] if not hydro.crossings.is_empty() else Vector2.ZERO
	var town_c: Vector2 = settlements[0]["center"]
	var east_c: Vector2 = settlements[1]["center"]

	# Level 1 MAIN HIGHWAY: West Spawn -> Town -> Central Bridge -> East Village -> East Spawn
	var main_pts := _route_avoiding_slopes(field, [spawn_w, town_c, bridge_c, east_c, spawn_e], rng_r, 18.0)
	rnet.add_curved_road(main_pts, RoadNetwork.Level.MAIN, "main_highway", 4)

	# Level 2 SECONDARY ROADS: connect North & South hamlets through flank crossings
	for idx in range(2, mini(4, settlements.size())):
		var hc: Vector2 = settlements[idx]["center"]
		var cross_p: Vector2 = hydro.crossings[mini(idx - 1, hydro.crossings.size() - 1)]["pos"]
		var sec_pts := _route_avoiding_slopes(field, [town_c, hc, cross_p, east_c], rng_r, 16.0)
		rnet.add_curved_road(sec_pts, RoadNetwork.Level.SECONDARY, "secondary_%d" % idx, 4)

	# Level 3 INTERNAL STREETS & ALLEYS inside settlements (BEFORE buildings!)
	set_gen.build_internal_streets(field, hydro, rnet, ws.sub("streets"))

	# Level 4 FARM TRACKS connecting isolated farms to nearest road
	for s in settlements:
		if str(s["tier"]) == "farm":
			var fc: Vector2 = s["center"]
			var nr := _nearest_node(fc, rnet)
			if nr != Vector2.INF and not hydro.is_water(fc.lerp(nr, 0.5), 6.0):
				var mid := fc.lerp(nr, 0.5) + Vector2(rng_r.randf_range(-14.0, 14.0), rng_r.randf_range(-14.0, 14.0))
				rnet.add_curved_road([fc, mid, nr], RoadNetwork.Level.PATH, "farm_track", 3)

	rnet.paint_into_zones(zmap)
	zmap.paint_circle(spawn_w, 65.0, ZoneMap.Zone.SPAWN, "west_spawn")
	zmap.paint_circle(spawn_e, 65.0, ZoneMap.Zone.SPAWN, "east_spawn")

	# 5. Populate Road-Aligned Organic Settlements (density gradients + modular buildings)
	var plan: Array = []
	var flats: Array = []
	set_gen.populate_buildings(field, hydro, rnet, zmap, ws.sub("buildings"), plan, flats)

	# 6. Irregular Agricultural Parcels (ZERO square grid!)
	var pgen := ParcelGen.new()
	pgen.generate(field, hydro, rnet, settlements, zmap, ws.sub("parcels"))

	var fields_rects: Array = []
	var sunflower_rects: Array = []
	var orchard_rects: Array = []
	var wood_rects: Array = []
	for pc in pgen.parcels:
		var kind: String = str(pc["kind"])
		var r: Rect2 = pc["rect"]
		if kind == "wheat":
			fields_rects.append(r)
		elif kind == "sunflower":
			sunflower_rects.append(r)
		elif kind == "orchard":
			orchard_rects.append(r)
		elif kind == "woodlot":
			wood_rects.append(r)

	# 7. Regional Organic Forests (placed in FOREST regions outside roads, water & fields)
	var rng_f := ws.sub("forests")
	for _k in range(36):
		var fx := rng_f.randf_range(-HALF + 75.0, HALF - 75.0)
		var fz := rng_f.randf_range(-HALF + 75.0, HALF - 75.0)
		var fp := Vector2(fx, fz)
		if hydro.is_water(fp, 18.0) or rnet.distance_to_road(fp, RoadNetwork.Level.STREET) < 22.0:
			continue
		if field.region_at(fx, fz) == WorldTerrainField.RegionType.FOREST:
			var zn := zmap.zone_at(fx, fz)
			if zn != ZoneMap.Zone.VILLAGE_CORE and zn != ZoneMap.Zone.FIELD and zn != ZoneMap.Zone.SPAWN:
				var fw := rng_f.randf_range(44.0, 96.0)
				var fd := rng_f.randf_range(40.0, 88.0)
				var wr := Rect2(fx - fw * 0.5, fz - fd * 0.5, fw, fd)
				wood_rects.append(wr)
				zmap.paint_rect(wr, ZoneMap.Zone.FOREST, "regional_forest")

	# 8. Contextual Military Positions overlooking river crossings & settlement approaches
	var trenches: Array = []
	var rng_m := ws.sub("military")
	for cr in hydro.crossings:
		var cp: Vector2 = cr["pos"]
		var cdir: Vector2 = cr["dir"]
		for side_v in [-1.0, 1.0]:
			var side: float = float(side_v)
			var tp: Vector2 = cp + cdir * (side * rng_m.randf_range(34.0, 48.0))
			if hydro.is_water(tp, 12.0) or rnet.distance_to_road(tp, RoadNetwork.Level.SECONDARY) < 10.0:
				continue
			var perp := Vector2(-cdir.y, cdir.x)
			trenches.append([tp - perp * 14.0, tp + perp * 14.0])
			zmap.paint_circle(tp, 16.0, ZoneMap.Zone.TRENCH, "crossing_defense")

	# Capture objectives placed at strategic geographic hubs (Town, Bridge, East Village, Flank Hamlets)
	var flags := [
		["A", settlements[2]["center"] if settlements.size() > 2 else Vector2(-260.0, -240.0)],
		["B", town_c],
		["C", bridge_c],
		["D", east_c],
		["E", settlements[3]["center"] if settlements.size() > 3 else Vector2(260.0, 240.0)],
	]
	for fl in flags:
		zmap.paint_circle(fl[1] as Vector2, 24.0, ZoneMap.Zone.OBJECTIVE, "flag_" + str(fl[0]))

	# 9. World Detailing Pass: contextual roadside/farm/village/military details
	var detail_props := _generate_contextual_details(field, hydro, rnet, settlements, pgen.parcels, rng_m)

	# Build lightweight road polyline list for compatibility with Terrain/Minimap
	var road_polylines: Array = []
	for seg in rnet.segments:
		if int(seg["level"]) <= RoadNetwork.Level.SECONDARY:
			road_polylines.append([seg["a"], seg["b"]])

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
		"settlements": settlements,
		"detail_props": detail_props,
		"zone_map": zmap,
		"road_network": rnet,
		"roads": [],
		"plan": plan,
		"flats": flats,
		"fields": fields_rects,
		"sunflowers": sunflower_rects,
		"orchards": orchard_rects,
		"woods": wood_rects,
		"trenches": trenches,
		"flags": flags,
		"ravine": [],
		"farms": [],
		"wrecks": [],
		"crater_x": Vector2(20.0, 420.0),
		"river_spline": hydro.river_spline,
		"river_half_width": hydro.river_half_width,
		"river_crossings": hydro.crossings,
	}


func _route_avoiding_slopes(field: WorldTerrainField, anchors: Array, rng: RandomNumberGenerator, wobble: float) -> Array:
	var out: Array = [anchors[0]]
	for i in range(anchors.size() - 1):
		var a: Vector2 = anchors[i]
		var b: Vector2 = anchors[i + 1]
		var dist := a.distance_to(b)
		var steps := clampi(int(dist / 95.0), 1, 5)
		var dir := (b - a).normalized()
		var perp := Vector2(-dir.y, dir.x)
		for k in range(1, steps):
			var t := float(k) / float(steps)
			var base := a.lerp(b, t)
			# Pick the lowest-slope lateral offset so roads naturally curve around hills
			var best_p := base
			var best_sl := 1e9
			for off_v in [-wobble, -wobble * 0.45, 0.0, wobble * 0.45, wobble]:
				var off: float = float(off_v)
				var cand: Vector2 = base + perp * (off + rng.randf_range(-5.0, 5.0))
				var sl := field.slope_at(cand.x, cand.y)
				if sl < best_sl:
					best_sl = sl
					best_p = cand
			out.append(best_p)
		out.append(b)
	return out


func _nearest_node(p: Vector2, rnet: RoadNetwork) -> Vector2:
	var best := 1e9
	var out := Vector2.INF
	for n in rnet.nodes:
		var np: Vector2 = n["pos"]
		var d := p.distance_to(np)
		if d < best:
			best = d
			out = np
	return out


func _generate_contextual_details(
	field: WorldTerrainField,
	hydro: HydrologyGen,
	rnet: RoadNetwork,
	settlements: Array,
	parcels: Array,
	rng: RandomNumberGenerator
) -> Array:
	var props: Array = []
	# 1. Utility poles spaced organically along MAIN highway
	var pole_acc := 0.0
	for seg in rnet.segments:
		if int(seg["level"]) != RoadNetwork.Level.MAIN:
			continue
		var a: Vector2 = seg["a"]
		var b: Vector2 = seg["b"]
		var l := a.distance_to(b)
		pole_acc += l
		if pole_acc >= 38.0:
			pole_acc = 0.0
			var dir := (b - a).normalized()
			var perp := Vector2(-dir.y, dir.x)
			var pp := b + perp * (float(seg["w"]) * 0.5 + 2.4)
			if not hydro.is_water(pp, 4.0):
				props.append({"kind": "utility_pole", "pos": pp, "yaw": atan2(dir.y, dir.x)})

	# 2. Rural farm/village props (wooden carts, wood piles, haystacks) near settlements
	for s in settlements:
		var c: Vector2 = s["center"]
		var rad: float = float(s["radius"])
		var count := 6 if str(s["tier"]) in ["town", "village"] else 3
		for _k in range(count):
			var pp := c + Vector2(rng.randf_range(-rad * 0.75, rad * 0.75), rng.randf_range(-rad * 0.75, rad * 0.75))
			if hydro.is_water(pp, 6.0) or rnet.distance_to_road(pp, RoadNetwork.Level.STREET) < 5.5:
				continue
			var kinds := ["wooden_cart", "log_pile", "haystack_round"]
			props.append({"kind": kinds[rng.randi() % kinds.size()], "pos": pp, "yaw": rng.randf_range(0.0, TAU)})

	# 3. Haystacks on edges of wheat parcels
	for pc in parcels:
		if str(pc["kind"]) == "wheat" and rng.randf() < 0.45:
			var poly: PackedVector2Array = pc["poly"]
			var hp := poly[0].lerp(poly[2], rng.randf_range(0.25, 0.75))
			if not hydro.is_water(hp, 8.0):
				props.append({"kind": "haystack_round", "pos": hp, "yaw": rng.randf_range(0.0, TAU)})
	return props
