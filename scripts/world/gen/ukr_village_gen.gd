class_name UkrVillageGen
extends RefCounted
## Rural Ukrainian Eastern Front 1941 village (600 x 600 m, deterministic by master seed).
## Spine-first architecture:
##   SEED -> TERRAIN -> ZONES -> 4-LEVEL ORGANIC ROAD NETWORK (splines, junctions, branches)
##        -> LOTS & RURAL PROPERTIES (born from roads, varied setbacks/orientations)
##        -> OBJECTIVES & MILITARY -> FIELDS/GROVES -> PROPS & PATHS -> VALIDATION.

const HALF := 300.0
const RIDGE_X := 195.0
const SPAWN_X := 274.0

var ws: WorldSeed
var zmap: ZoneMap
var rnet: RoadNetwork
var plan: Array = []
var flats: Array = []
var fields: Array = []
var sunflowers: Array = []
var orchards: Array = []
var woods: Array = []
var trenches: Array = []
var roads: Array = []
var _flag_a := Vector2(-188.0, -162.0)
var _flag_b := Vector2(-148.0, 168.0)
var _center_z := 0.0
var _pattern := 0


static func make(seed_v: int) -> Dictionary:
	return MapValidator.generate_validated(seed_v, func(s: int) -> Dictionary:
		var g := UkrVillageGen.new()
		return g._make(s)
	)


func _make(seed_v: int) -> Dictionary:
	ws = WorldSeed.new(seed_v)
	zmap = ZoneMap.new(HALF)
	rnet = RoadNetwork.new(ws.sub_seed("roads"))

	var rng_zones := ws.sub("zones")
	var rng_roads := ws.sub("roads")
	var rng_terr := ws.sub("terrain")

	# 1. Macro layout & road pattern (0=S-curve, 1=Arc+Bypass loop, 2=Multi-nucleus)
	_pattern = rng_roads.randi_range(0, 2)
	_center_z = float(rng_roads.randi_range(-14, 14))
	_flag_a = Vector2(-float(rng_zones.randi_range(168, 198)), -float(rng_zones.randi_range(144, 172)))
	_flag_b = Vector2(-float(rng_zones.randi_range(122, 158)), float(rng_zones.randi_range(148, 176)))

	# 2. Macro conceptual zones (Spawns, Corridors, Village Core, Periphery, Objectives)
	_paint_macro_zones()

	# 3. 4-Level Hierarchical Organic Road Network (generated BEFORE buildings!)
	_build_road_network()
	rnet.paint_into_zones(zmap)

	# 4. Central Village Square & Landmark Objectives (reserved before general lots)
	_square()
	_kolkhoz(_flag_a)
	_khutir(_flag_b)
	_kolkhoz(Vector2(-_flag_a.x, _flag_a.y))
	_khutir(Vector2(-_flag_b.x, _flag_b.y))

	# 5. Lots & Coherent Rural Properties born directly from the Road Network (both halves!)
	_populate_lots_from_roads()

	# 6. Military Positions, Trenches & Military Access Paths (Level 4)
	_defences()

	# 7. Fields, Groves, Forest Borders & Rural Paths (Level 4)
	_fields_and_woods()

	# 8. Natural Ravine adapting to road center
	var rav_y := _center_z - 94.0 + rng_terr.randf_range(-12.0, 12.0)
	var ravine: Array = []
	var x := -HALF
	while x <= 0.01:
		ravine.append(Vector2(x, rav_y + rng_terr.randf_range(-10.0, 10.0)))
		x += 50.0
	var rav_full: Array = ravine.duplicate()
	for i in range(ravine.size() - 2, -1, -1):
		rav_full.append(Vector2(-ravine[i].x, ravine[i].y + rng_terr.randf_range(-4.0, 4.0)))

	return {
		"id": "ukr_village",
		"kind": "generated",
		"seed": seed_v,
		"name": "Vila Ucraniana (600 m, rede viaria organica)",
		"half": HALF,
		"ridge_x": RIDGE_X,
		"spawn_x": SPAWN_X,
		"lanes": [-115.0, _center_z, 115.0],
		"ravine": rav_full,
		"fields": fields,
		"sunflowers": sunflowers,
		"orchards": orchards,
		"woods": woods,
		"roads": roads,
		"road_network": rnet,
		"trenches": trenches,
		"farms": [],
		"flats": [[Vector2(0.0, _center_z), 48.0]] + flats,
		"crater_x": Vector2(24.0, 245.0),
		"wrecks": [],
		"plan": plan,
		"zone_map": zmap,
		"flags": [
			["A", _flag_a],
			["B", _flag_b],
			["C", Vector2(0.0, _center_z + 7.0)],
			["D", Vector2(-_flag_b.x, _flag_b.y)],
			["E", Vector2(-_flag_a.x, _flag_a.y)],
		],
	}


func _paint_macro_zones() -> void:
	zmap.paint_rect(Rect2(-HALF, -165.0, 46.0, 330.0), ZoneMap.Zone.SPAWN, "Spawn Oeste")
	zmap.paint_rect(Rect2(HALF - 46.0, -165.0, 46.0, 330.0), ZoneMap.Zone.SPAWN, "Spawn Leste")
	zmap.paint_rect(Rect2(-SPAWN_X, -121.0, SPAWN_X * 2.0, 12.0), ZoneMap.Zone.CORRIDOR, "Corredor Sul")
	zmap.paint_rect(Rect2(-SPAWN_X, 109.0, SPAWN_X * 2.0, 12.0), ZoneMap.Zone.CORRIDOR, "Corredor Norte")
	zmap.paint_circle(Vector2(0.0, _center_z), 48.0, ZoneMap.Zone.VILLAGE_CORE, "Praca Central")
	zmap.paint_rect(Rect2(-182.0, _center_z - 75.0, 364.0, 150.0), ZoneMap.Zone.PERIPHERY, "Periferia da Vila")
	zmap.paint_circle(_flag_a, 24.0, ZoneMap.Zone.OBJECTIVE, "Obj A Kolkhoz")
	zmap.paint_circle(_flag_b, 22.0, ZoneMap.Zone.OBJECTIVE, "Obj B Khutir")
	zmap.paint_circle(Vector2(0.0, _center_z + 7.0), 26.0, ZoneMap.Zone.OBJECTIVE, "Obj C Praca")
	zmap.paint_circle(Vector2(-_flag_b.x, _flag_b.y), 22.0, ZoneMap.Zone.OBJECTIVE, "Obj D Khutir")
	zmap.paint_circle(Vector2(-_flag_a.x, _flag_a.y), 24.0, ZoneMap.Zone.OBJECTIVE, "Obj E Kolkhoz")


# ---------------------------------------------------------------- 4-level organic road network

func _build_road_network() -> void:
	var rng := ws.sub("roads")

	# LEVEL 1 — Curved Main Dirt Highway connecting West Spawn -> Village Square -> East Spawn
	var amp := rng.randf_range(16.0, 30.0) * (1.0 if rng.randf() < 0.5 else -1.0)
	var main_pts: Array = []
	if _pattern == 0:
		# Organic S-curve through the village
		main_pts = [
			Vector2(-HALF + 8.0, _center_z - amp * 0.55),
			Vector2(-210.0, _center_z - amp * 0.85),
			Vector2(-110.0, _center_z - amp * 0.45),
			Vector2(0.0, _center_z),
			Vector2(110.0, _center_z + amp * 0.45),
			Vector2(210.0, _center_z + amp * 0.85),
			Vector2(HALF - 8.0, _center_z + amp * 0.55),
		]
	elif _pattern == 1:
		# Gentle sweeping arc through village square
		main_pts = [
			Vector2(-HALF + 8.0, _center_z - amp * 0.7),
			Vector2(-190.0, _center_z - amp * 0.3),
			Vector2(-90.0, _center_z + amp * 0.25),
			Vector2(0.0, _center_z),
			Vector2(90.0, _center_z + amp * 0.25),
			Vector2(190.0, _center_z - amp * 0.3),
			Vector2(HALF - 8.0, _center_z - amp * 0.7),
		]
	else:
		# Winding multi-bend country road
		main_pts = [
			Vector2(-HALF + 8.0, _center_z + amp * 0.4),
			Vector2(-200.0, _center_z - amp * 0.65),
			Vector2(-95.0, _center_z - amp * 0.2),
			Vector2(0.0, _center_z),
			Vector2(95.0, _center_z + amp * 0.35),
			Vector2(200.0, _center_z - amp * 0.45),
			Vector2(HALF - 8.0, _center_z + amp * 0.25),
		]
	rnet.add_curved_road(main_pts, RoadNetwork.Level.MAIN, "Estrada Principal", 5)

	# Helper to sample a real junction point on the main highway near target_x
	var j_west_inner := _main_point_near(main_pts, -95.0 + rng.randf_range(-16.0, 14.0))
	var j_west_outer := _main_point_near(main_pts, -172.0 + rng.randf_range(-12.0, 12.0))
	var j_east_inner := _main_point_near(main_pts, 95.0 + rng.randf_range(-14.0, 16.0))
	var j_east_outer := _main_point_near(main_pts, 172.0 + rng.randf_range(-12.0, 12.0))

	# LEVEL 2 — Curved Secondary Roads branching from real junctions to Kolkhoz, Khutir & flank approaches
	rnet.add_curved_road([
		j_west_inner,
		Vector2(j_west_inner.x - rng.randf_range(8.0, 22.0), (j_west_inner.y + _flag_b.y) * 0.5),
		_flag_b + Vector2(0.0, -18.0),
	], RoadNetwork.Level.SECONDARY, "Estrada Khutir O", 4)

	rnet.add_curved_road([
		j_west_outer,
		Vector2((j_west_outer.x + _flag_a.x) * 0.5 + rng.randf_range(-14.0, 14.0), (j_west_outer.y + _flag_a.y) * 0.5),
		_flag_a + Vector2(0.0, 20.0),
	], RoadNetwork.Level.SECONDARY, "Estrada Kolkhoz O", 4)

	rnet.add_curved_road([
		j_east_inner,
		Vector2(j_east_inner.x + rng.randf_range(8.0, 22.0), (j_east_inner.y + _flag_b.y) * 0.5),
		Vector2(-_flag_b.x, _flag_b.y - 18.0),
	], RoadNetwork.Level.SECONDARY, "Estrada Khutir L", 4)

	rnet.add_curved_road([
		j_east_outer,
		Vector2((j_east_outer.x - _flag_a.x) * 0.5 + rng.randf_range(-14.0, 14.0), (j_east_outer.y + _flag_a.y) * 0.5),
		Vector2(-_flag_a.x, _flag_a.y + 20.0),
	], RoadNetwork.Level.SECONDARY, "Estrada Kolkhoz L", 4)

	# LEVEL 3 — Internal Village Streets / Loops / Spurs serving housing clusters
	var loop_s := 1.0 if _pattern != 1 else -1.0
	var loop_z := _center_z + loop_s * rng.randf_range(58.0, 74.0)
	rnet.add_curved_road([
		j_west_inner,
		Vector2(j_west_inner.x * 0.55, loop_z + rng.randf_range(-8.0, 8.0)),
		Vector2(0.0, loop_z),
		Vector2(j_east_inner.x * 0.55, loop_z + rng.randf_range(-8.0, 8.0)),
		j_east_inner,
	], RoadNetwork.Level.STREET, "Rua Interna da Vila", 4)

	# Extra village side-streets / spurs on opposite side of the main road
	for side_x in [-1.0, 1.0]:
		var j_spur := _main_point_near(main_pts, side_x * rng.randf_range(46.0, 68.0))
		var spur_dir := -loop_s
		rnet.add_curved_road([
			j_spur,
			j_spur + Vector2(side_x * rng.randf_range(6.0, 18.0), spur_dir * 34.0),
			j_spur + Vector2(side_x * rng.randf_range(16.0, 32.0), spur_dir * 66.0),
		], RoadNetwork.Level.STREET, "Travessa Rural", 3)

	# LEVEL 4 — Narrow Rural Footpaths (roads -> military trenches, fields, groves)
	for sx in [-1.0, 1.0]:
		var j_mil := _main_point_near(main_pts, sx * (RIDGE_X - 8.0))
		rnet.add_curved_road([
			j_mil,
			Vector2(sx * (RIDGE_X + 6.0), j_mil.y + 42.0),
			Vector2(sx * (RIDGE_X + 4.0), j_mil.y + 78.0),
		], RoadNetwork.Level.PATH, "Trilha Militar N", 3)
		rnet.add_curved_road([
			j_mil,
			Vector2(sx * (RIDGE_X + 6.0), j_mil.y - 42.0),
			Vector2(sx * (RIDGE_X + 4.0), j_mil.y - 78.0),
		], RoadNetwork.Level.PATH, "Trilha Militar S", 3)


func _main_point_near(pts: Array, target_x: float) -> Vector2:
	for i in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		if (target_x >= a.x and target_x <= b.x) or (target_x <= a.x and target_x >= b.x):
			var t := clampf((target_x - a.x) / maxf(0.001, b.x - a.x), 0.0, 1.0)
			return a.lerp(b, t)
	return Vector2(target_x, _center_z)


# ---------------------------------------------------------------- square & landmarks

func _square() -> void:
	var c := Vector2(0.0, _center_z)
	zmap.reserve_rect(Rect2(c.x - 24.0, c.y - 36.0, 48.0, 72.0), "square", 2.0)
	plan.append({"t": "church", "c": c + Vector2(0.0, -25.0), "door": "s"})
	plan.append({"t": "fence", "a": c + Vector2(-13.5, -33.5), "b": c + Vector2(13.5, -33.5), "kind": "wattle", "gaps": []})
	plan.append({"t": "khata", "c": c + Vector2(0.0, 22.0), "w": 13, "d": 9, "door": "n", "ruined": false})
	plan.append({"t": "well", "c": c + Vector2(9.5, 9.0)})
	plan.append({"t": "trees", "rect": Rect2(c.x - 14.0, c.y - 17.0, 4.0, 10.0), "kind": "poplar"})
	plan.append({"t": "trees", "rect": Rect2(c.x + 10.0, c.y - 17.0, 4.0, 10.0), "kind": "poplar"})
	flats.append([c + Vector2(0.0, -25.0), 18.0])
	flats.append([c + Vector2(0.0, 22.0), 16.0])


func _kolkhoz(c: Vector2) -> void:
	var rng_p := ws.sub("props")
	zmap.reserve_rect(Rect2(c.x - 28.0, c.y - 25.0, 56.0, 46.0), "landmark", 2.0)
	plan.append({"t": "barn", "c": c + Vector2(-1.0, 10.0), "w": 25, "d": 9})
	plan.append({"t": "barn", "c": c + Vector2(1.0, -12.0), "w": 23, "d": 9})
	plan.append({"t": "komora", "c": c + Vector2(-20.0 if c.x < 0.0 else 20.0, 0.0), "w": 7, "d": 5, "door": "e" if c.x < 0.0 else "w", "roof": "plank"})
	plan.append({"t": "tractor", "c": c + Vector2(12.0 if c.x < 0.0 else -12.0, -1.0)})
	if rng_p.randf() < 0.75:
		plan.append({"t": "tractor", "c": c + Vector2(-10.0 if c.x < 0.0 else 10.0, -2.0)})
	plan.append({"t": "cart", "c": c + Vector2(6.0 if c.x < 0.0 else -6.0, 2.0)})
	for k in range(3):
		plan.append({"t": "haystack", "c": c + Vector2(-18.5 + k * 4.5, -18.5)})
	plan.append({"t": "well", "c": c + Vector2(-5.5, -0.5)})
	plan.append({"t": "fence", "a": c + Vector2(-26.5, 17.5), "b": c + Vector2(23.5, 17.5), "kind": "stone", "gaps": [[c.x - 4.0, c.x + 4.0]]})
	flats.append([c, 34.0])


func _khutir(c: Vector2) -> void:
	zmap.reserve_rect(Rect2(c.x - 22.0, c.y - 20.0, 44.0, 44.0), "landmark", 2.0)
	plan.append({"t": "khata", "c": c + Vector2(0.0, -4.0), "w": 11, "d": 7, "door": "s", "ruined": false})
	plan.append({"t": "khliv", "c": c + Vector2(-10.0, 9.0), "w": 9, "d": 5, "door": "s"})
	plan.append({"t": "komora", "c": c + Vector2(9.0, 9.0), "w": 5, "d": 5, "door": "s", "roof": "thatch"})
	plan.append({"t": "well", "c": c + Vector2(6.5, -12.5)})
	plan.append({"t": "haystack", "c": c + Vector2(15.5, -2.5)})
	plan.append({"t": "haystack", "c": c + Vector2(-16.5, -7.5)})
	plan.append({"t": "fence", "a": c + Vector2(-18.5, -16.5), "b": c + Vector2(19.5, -16.5), "kind": "wattle", "gaps": [[c.x + 3.0, c.x + 7.5]]})
	var orch := Rect2(c.x - 18.0, c.y + 16.5, 36.0, 18.0)
	orchards.append(orch)
	plan.append({"t": "trees", "rect": orch, "kind": "apple"})
	flats.append([c, 26.0])


# ---------------------------------------------------------------- lots born from RoadNetwork

func _populate_lots_from_roads() -> void:
	var rng_b := ws.sub("buildings")
	var rng_p := ws.sub("props")
	var rng_v := ws.sub("vegetation")

	var lots := rnet.sample_lots(
		rng_b,
		[RoadNetwork.Level.MAIN, RoadNetwork.Level.SECONDARY, RoadNetwork.Level.STREET],
		-188.0, 188.0, 165.0
	)
	var placed := 0
	for lot in lots:
		if placed >= 52:
			break
		var lvl: int = int(lot["level"])
		# Density follows road hierarchy: MAIN (high) -> SECONDARY (medium) -> STREET (clustered)
		var occupy_prob := 0.88 if lvl == RoadNetwork.Level.MAIN else (0.72 if lvl == RoadNetwork.Level.SECONDARY else 0.65)
		if rng_b.randf() > occupy_prob:
			continue

		var hc: Vector2 = lot["center"]
		var door: String = lot["door"]
		var n: Vector2 = lot["normal"]
		var road_pt: Vector2 = lot["road_pt"]
		var horiz := (door == "n" or door == "s")
		var hw := (11 if rng_b.randf() < 0.6 else 9) if horiz else 7
		var hd := 7 if horiz else (11 if rng_b.randf() < 0.6 else 9)

		var hrect := Rect2(hc.x - hw * 0.5, hc.y - hd * 0.5, hw, hd)
		var lot_footprint := hrect.grow(5.5)

		# Strict spatial checks: never collide with roads, spawns, landmarks, or other buildings
		if absf(hc.x) > SPAWN_X - 30.0 or absf(hc.y) > HALF - 42.0:
			continue
		if rnet.rect_hits_road(hrect, 2.2, RoadNetwork.Level.STREET):
			zmap.record_rejection(hc, "khata", "too close to road")
			continue
		if not zmap.is_free_rect(lot_footprint):
			continue

		zmap.reserve_rect(lot_footprint, "building")
		zmap.paint_rect(lot_footprint.grow(3.0), ZoneMap.Zone.FARMSTEAD, "Propriedade")
		var ruined := rng_b.randf() < 0.16
		plan.append({"t": "khata", "c": hc, "w": hw, "d": hd, "door": door, "ruined": ruined})
		flats.append([hc, 14.0])
		placed += 1

		# Level 4 footpath connecting receded houses directly to their road
		if hc.distance_to(road_pt) > 10.5:
			rnet.add_curved_road([road_pt, hc - n * 3.5], RoadNetwork.Level.PATH, "Acesso Casa", 2, 2.0)

		# Front fence with gate facing the street
		var fpos := hc - n * (hd * 0.5 + 3.0 if horiz else hw * 0.5 + 3.0)
		var fkind := "plank" if rng_p.randf() < 0.25 else "wattle"
		if horiz:
			var fx0 := hc.x - 8.5
			var fx1 := hc.x + 8.5
			if not rnet.rect_hits_road(Rect2(fx0, fpos.y - 0.5, fx1 - fx0, 1.0), 0.6, RoadNetwork.Level.STREET):
				plan.append({"t": "fence", "a": Vector2(fx0, fpos.y), "b": Vector2(fx1, fpos.y), "kind": fkind, "gaps": [[hc.x - 1.8, hc.x + 1.8]]})
		else:
			var fz0 := hc.y - 8.5
			var fz1 := hc.y + 8.5
			if not rnet.rect_hits_road(Rect2(fpos.x - 0.5, fz0, 1.0, fz1 - fz0), 0.6, RoadNetwork.Level.STREET):
				plan.append({"t": "fence", "a": Vector2(fpos.x, fz0), "b": Vector2(fpos.x, fz1), "kind": fkind, "gaps": [[hc.y - 1.8, hc.y + 1.8]]})

		# Back yard: granary (komora) + optional barn (khliv) + firewood + haystacks + well/cart + orchard
		var yard_c := hc + n * 11.5
		var yrect := Rect2(yard_c - Vector2(7.0, 6.0), Vector2(14.0, 12.0))
		if not ruined and not rnet.rect_hits_road(yrect, 1.5, RoadNetwork.Level.STREET) and zmap.is_free_rect(yrect, ["building"]):
			zmap.reserve_rect(yrect, "yard")
			var kx := floorf(yard_c.x - 3.5)
			var kz := floorf(yard_c.y)
			plan.append({"t": "komora", "c": Vector2(kx, kz), "w": 5, "d": 5, "door": door, "roof": "thatch" if rng_b.randf() < 0.45 else "plank"})
			if rng_b.randf() < 0.52:
				var bc := Vector2(floorf(yard_c.x + 4.5), floorf(yard_c.y))
				if not rnet.rect_hits_road(Rect2(bc - Vector2(3.5, 2.5), Vector2(7.0, 5.0)), 1.5, RoadNetwork.Level.STREET):
					plan.append({"t": "khliv", "c": bc, "w": 7, "d": 5, "door": door})
			if rng_p.randf() < 0.78:
				plan.append({"t": "logpile", "c": hc + Vector2(hw * 0.5 + 2.2, 1.0), "along_x": not horiz, "len": rng_p.randf_range(3.2, 4.6)})
			if rng_p.randf() < 0.82:
				plan.append({"t": "haystack", "c": yard_c + n * 5.5})
			if rng_p.randf() < 0.42:
				plan.append({"t": "well", "c": hc - n * 4.5 + Vector2(5.5 if horiz else 0.0, 0.0 if horiz else 5.5)})
			if rng_p.randf() < 0.30:
				plan.append({"t": "cart", "c": hc - n * 4.0 + Vector2(-5.0 if horiz else 0.0, 0.0 if horiz else -5.0)})
			# Back orchard behind the yard
			var oc := yard_c + n * 12.5
			var orect := Rect2(oc - Vector2(7.5, 5.5), Vector2(15.0, 11.0))
			if not rnet.rect_hits_road(orect, 1.5, RoadNetwork.Level.STREET):
				orchards.append(orect)
				plan.append({"t": "trees", "rect": orect, "kind": "cherry" if rng_v.randf() < 0.55 else "apple"})


# ---------------------------------------------------------------- military defenses

func _defences() -> void:
	var rng := ws.sub("military")
	for side: float in [-1.0, 1.0]:
		var tx := side * (RIDGE_X + 8.0 + rng.randf_range(-4.0, 4.0))
		zmap.paint_rect(Rect2(tx - 12.0, _center_z - 75.0, 24.0, 150.0), ZoneMap.Zone.MILITARY, "Linha Defensiva")
		var z := _center_z - 68.0
		var pts: Array = []
		while z < _center_z + 72.0:
			pts.append(Vector2(tx + (2.8 if pts.size() % 2 == 1 else 0.0), z))
			z += rng.randf_range(8.5, 11.5)
		for i in range(pts.size() - 1):
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			if rnet.distance_to_road((a + b) * 0.5, RoadNetwork.Level.SECONDARY) < 7.5:
				continue
			trenches.append([a, b])
			zmap.paint_segment(a, b, 4.0, ZoneMap.Zone.TRENCH, "Trincheira")
		var facing := -side
		plan.append({"t": "nest", "c": Vector2(floorf(tx) - side * 3.5, _center_z - 56.5), "facing": facing})
		plan.append({"t": "nest", "c": Vector2(floorf(tx) - side * 3.5, _center_z + 58.5), "facing": facing})
		plan.append({"t": "bunker", "c": Vector2(floorf(tx) + side * 3.5, _center_z + 24.0), "facing": facing})
		plan.append({"t": "bunker", "c": Vector2(floorf(tx) + side * 3.5, _center_z - 26.0), "facing": facing})
		for k in range(3):
			var sz := _center_z + (16.0 + k * 14.0) * (1.0 if k % 2 == 0 else -1.0)
			plan.append({"t": "sandbags", "a": Vector2(side * 170.0, floorf(sz)), "b": Vector2(side * 170.0, floorf(sz) + 6.5)})


# ---------------------------------------------------------------- fields, groves & rural paths

func _fields_and_woods() -> void:
	var rng := ws.sub("vegetation")
	var rng_p := ws.sub("props")

	for side: float in [-1.0, 1.0]:
		var fspecs := [
			Rect2(side * 225.0 - 34.0, _center_z + 68.0, 68.0, 72.0),
			Rect2(side * 225.0 - 34.0, _center_z - 140.0, 68.0, 66.0),
			Rect2(side * 86.0 - 30.0, _center_z + 150.0, 60.0, 56.0),
			Rect2(side * 86.0 - 30.0, _center_z - 210.0, 60.0, 56.0),
		]
		for r in fspecs:
			if rnet.rect_hits_road(r, 2.0, RoadNetwork.Level.SECONDARY):
				continue
			zmap.paint_rect(r, ZoneMap.Zone.FIELD, "Campo Agricola")
			if rng.randf() < 0.45:
				sunflowers.append(r)
			else:
				fields.append(r)
			if rng_p.randf() < 0.65:
				plan.append({"t": "haystack", "c": Vector2(r.get_center().x, r.end.y + 3.5)})

		var gcenters := [
			Vector2(side * 246.0, 224.0),
			Vector2(side * 246.0, -224.0),
			Vector2(side * 96.0, 242.0),
			Vector2(side * 96.0, -242.0),
			Vector2(side * 252.0, -56.0),
			Vector2(side * 252.0, 56.0),
		]
		for gc in gcenters:
			for _c in range(rng.randi_range(2, 3)):
				var w := rng.randf_range(28.0, 48.0)
				var d := rng.randf_range(24.0, 44.0)
				var wr := Rect2(
					clampf(gc.x + rng.randf_range(-16.0, 16.0) - w * 0.5, -HALF + 6.0, HALF - w - 6.0),
					clampf(gc.y + rng.randf_range(-14.0, 14.0) - d * 0.5, -HALF + 6.0, HALF - d - 6.0),
					w, d
				)
				if absf(wr.get_center().x) > SPAWN_X - 24.0 and absf(wr.get_center().y) < 130.0:
					continue
				if rnet.rect_hits_road(wr, 3.0, RoadNetwork.Level.SECONDARY):
					continue
				woods.append(wr)
				zmap.paint_rect(wr, ZoneMap.Zone.FOREST if w > 38.0 else ZoneMap.Zone.GROVE, "Bosque")

	# Isolated trees & small roadside groves
	var rng_dec := ws.sub("decoration")
	for _k in range(18):
		var gx := rng_dec.randf_range(-240.0, 240.0)
		var gz := rng_dec.randf_range(-250.0, 250.0)
		if zmap.zone_at(gx, gz) == ZoneMap.Zone.OPEN and rnet.distance_to_road(Vector2(gx, gz), RoadNetwork.Level.STREET) > 8.0:
			var r := Rect2(gx - 7.0, gz - 6.0, 14.0, 12.0)
			if not rnet.rect_hits_road(r, 2.0, RoadNetwork.Level.STREET):
				plan.append({"t": "trees", "rect": r, "kind": "poplar" if rng_dec.randf() < 0.45 else "cherry"})
				zmap.paint_rect(r, ZoneMap.Zone.GROVE, "Arvores Isoladas")
