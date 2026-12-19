class_name RegionGen
extends RefCounted
## Giant Eastern Front 1941 operational region (1600 x 1600 m = 2.56 km², Steel Division 2 scale).
## Features a complex, asymmetric, multi-layered central city that feels organically grown over time:
##   Layer 1: Historic Center (plaza, church, civic buildings, converging streets, alleys)
##   Layer 2: 4 Distinct Asymmetric Districts (seed-shuffled around the city):
##            - Residential / Workers' Quarter (irregular blocks, denser houses, back alleys)
##            - Industrial / Logistics Yard (large warehouses, depots, stone yards, tractors, lumber)
##            - War-Torn Quarter (ruined houses, street barricades, hedgehogs, urban trenches)
##            - Suburban / Rural Transition (larger yards, barns, orchards, wattle fences)
##   Layer 3: Periphery & Isolated Farms along regional roads
##   Layer 4: 4 Satellite Villages (2 Kolkhoz + 2 Forest Hamlets), Large Forests & Open Tank Plains.
##
## Uses Terrain STEP=3m & NavGrid CELL=2.5m automatically for fast load and smooth 60 FPS gameplay.

const HALF := 800.0
const RIDGE_X := 520.0
const SPAWN_X := 740.0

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
var _center := Vector2.ZERO
var _pattern := 0
var _flag_a := Vector2(-490.0, -395.0)
var _flag_b := Vector2(-440.0, 405.0)
var _districts: Dictionary = {}  # name -> Vector2 center


static func make(seed_v: int) -> Dictionary:
	return MapValidator.generate_validated(seed_v, func(s: int) -> Dictionary:
		var g := RegionGen.new()
		return g._make(s)
	)


func _make(seed_v: int) -> Dictionary:
	ws = WorldSeed.new(seed_v)
	zmap = ZoneMap.new(HALF)
	rnet = RoadNetwork.new(ws.sub_seed("roads"))

	var rng_reg := ws.sub("regions")
	var rng_roads := ws.sub("roads")
	var rng_terr := ws.sub("terrain")

	# 1. Macro Regional Layout & Asymmetric City District Placement (driven by master seed)
	_pattern = rng_roads.randi_range(0, 2)
	_center = Vector2(float(rng_reg.randi_range(-24, 24)), float(rng_reg.randi_range(-38, 38)))
	_flag_a = Vector2(-float(rng_reg.randi_range(445, 530)), -float(rng_reg.randi_range(355, 435)))
	_flag_b = Vector2(-float(rng_reg.randi_range(405, 490)), float(rng_reg.randi_range(360, 445)))

	# Assign 4 asymmetric district anchors around the city (NW, NE, SW, SE with organic jitter)
	var quad_anchors := [
		_center + Vector2(-135.0 + rng_reg.randf_range(-22.0, 18.0), 108.0 + rng_reg.randf_range(-18.0, 24.0)),
		_center + Vector2(142.0 + rng_reg.randf_range(-18.0, 24.0), 102.0 + rng_reg.randf_range(-20.0, 22.0)),
		_center + Vector2(-140.0 + rng_reg.randf_range(-24.0, 18.0), -110.0 + rng_reg.randf_range(-22.0, 18.0)),
		_center + Vector2(138.0 + rng_reg.randf_range(-18.0, 24.0), -106.0 + rng_reg.randf_range(-20.0, 20.0)),
	]
	var roles := ["residential", "industrial", "war_torn", "suburban"]
	for i in range(roles.size() - 1, 0, -1):
		var j := rng_reg.randi_range(0, i)
		var tmp = roles[i]
		roles[i] = roles[j]
		roles[j] = tmp
	_districts.clear()
	for i in range(4):
		_districts[roles[i]] = quad_anchors[i]

	# 2. Macro Zones
	_paint_macro_zones()

	# 3. 5-Tier Regional + Complex Urban Road Network (generated BEFORE buildings!)
	_build_regional_and_urban_roads()
	rnet.paint_into_zones(zmap)

	# 4. Layer 1: Asymmetric Historic City Center (plaza, church, civic buildings)
	_build_city_center()

	# 5. Layer 2: 4 Distinct Asymmetric Urban Districts
	_build_industrial_district(_districts["industrial"])
	_build_residential_district(_districts["residential"])
	_build_war_torn_district(_districts["war_torn"])
	_build_suburban_district(_districts["suburban"])

	# 6. Layer 4: 4 Satellite Villages (2 Kolkhoz + 2 Forest Hamlets)
	_kolkhoz_village(_flag_a)
	_kolkhoz_village(Vector2(-_flag_a.x, _flag_a.y))
	_forest_hamlet(_flag_b)
	_forest_hamlet(Vector2(-_flag_b.x, _flag_b.y))

	# 7. Layer 3: Organic Road-Born Lots (filling city blocks, periphery & isolated roadside farms)
	_populate_city_and_regional_lots()

	# 8. Regional Defense-in-Depth Military Positions
	_military_positions()

	# 9. Large Multi-Cluster Forests, Extensive Agricultural Fields & Open Tank Plains
	_forests_and_fields()

	# 10. Regional Valley / Ravine
	var rav_y := _center.y - 240.0 + rng_terr.randf_range(-32.0, 32.0)
	var ravine: Array = []
	var x := -HALF
	while x <= 0.01:
		ravine.append(Vector2(x, rav_y + rng_terr.randf_range(-26.0, 26.0)))
		x += 100.0
	var rav_full: Array = ravine.duplicate()
	for i in range(ravine.size() - 2, -1, -1):
		rav_full.append(Vector2(-ravine[i].x, ravine[i].y + rng_terr.randf_range(-10.0, 10.0)))

	return {
		"id": "eastern_region",
		"kind": "generated",
		"seed": seed_v,
		"name": "Regiao Frente Leste (1600 m, cidade + regiao)",
		"half": HALF,
		"ridge_x": RIDGE_X,
		"spawn_x": SPAWN_X,
		"lanes": [_flag_a.y, _center.y, _flag_b.y],
		"ravine": rav_full,
		"ravine_depth": 4.5,
		"fields": fields,
		"sunflowers": sunflowers,
		"orchards": orchards,
		"woods": woods,
		"roads": roads,
		"road_network": rnet,
		"trenches": trenches,
		"farms": [],
		"flats": [[_center, 185.0]] + flats,
		"crater_x": Vector2(60.0, 670.0),
		"wrecks": [],
		"plan": plan,
		"zone_map": zmap,
		"flags": [
			["A", _flag_a],
			["B", _flag_b],
			["C", _center + Vector2(0.0, 8.0)],
			["D", Vector2(-_flag_b.x, _flag_b.y)],
			["E", Vector2(-_flag_a.x, _flag_a.y)],
		],
	}


func _paint_macro_zones() -> void:
	zmap.paint_rect(Rect2(-HALF, -480.0, 88.0, 960.0), ZoneMap.Zone.SPAWN, "Spawn Oeste")
	zmap.paint_rect(Rect2(HALF - 88.0, -480.0, 88.0, 960.0), ZoneMap.Zone.SPAWN, "Spawn Leste")
	zmap.paint_rect(Rect2(-SPAWN_X, _flag_a.y - 10.0, SPAWN_X * 2.0, 20.0), ZoneMap.Zone.CORRIDOR, "Eixo Sul")
	zmap.paint_rect(Rect2(-SPAWN_X, _flag_b.y - 10.0, SPAWN_X * 2.0, 20.0), ZoneMap.Zone.CORRIDOR, "Eixo Norte")
	# Layered City Zones
	zmap.paint_circle(_center, 110.0, ZoneMap.Zone.VILLAGE_CORE, "Centro Urbano")
	zmap.paint_circle(_districts["residential"], 95.0, ZoneMap.Zone.PERIPHERY, "Bairro Residencial")
	zmap.paint_circle(_districts["industrial"], 95.0, ZoneMap.Zone.FARMSTEAD, "Zona Industrial")
	zmap.paint_circle(_districts["war_torn"], 90.0, ZoneMap.Zone.MILITARY, "Bairro Destruido")
	zmap.paint_circle(_districts["suburban"], 105.0, ZoneMap.Zone.PERIPHERY, "Bairro Suburbano")
	# Satellite hubs & objectives
	zmap.paint_circle(_flag_a, 62.0, ZoneMap.Zone.PERIPHERY, "Vila Kolkhoz O")
	zmap.paint_circle(Vector2(-_flag_a.x, _flag_a.y), 62.0, ZoneMap.Zone.PERIPHERY, "Vila Kolkhoz L")
	zmap.paint_circle(_flag_b, 58.0, ZoneMap.Zone.PERIPHERY, "Vilarejo Floresta O")
	zmap.paint_circle(Vector2(-_flag_b.x, _flag_b.y), 58.0, ZoneMap.Zone.PERIPHERY, "Vilarejo Floresta L")
	zmap.paint_circle(_flag_a, 30.0, ZoneMap.Zone.OBJECTIVE, "Obj A Kolkhoz")
	zmap.paint_circle(_flag_b, 30.0, ZoneMap.Zone.OBJECTIVE, "Obj B Floresta")
	zmap.paint_circle(_center + Vector2(0.0, 8.0), 34.0, ZoneMap.Zone.OBJECTIVE, "Obj C Centro")
	zmap.paint_circle(Vector2(-_flag_b.x, _flag_b.y), 30.0, ZoneMap.Zone.OBJECTIVE, "Obj D Floresta")
	zmap.paint_circle(Vector2(-_flag_a.x, _flag_a.y), 30.0, ZoneMap.Zone.OBJECTIVE, "Obj E Kolkhoz")


# ---------------------------------------------------------------- 5-tier regional + complex urban roads

func _build_regional_and_urban_roads() -> void:
	var rng := ws.sub("roads")
	var amp := rng.randf_range(40.0, 78.0) * (1.0 if rng.randf() < 0.5 else -1.0)

	# TIER 1: Regional Avenue / Highway (7.6m) crossing all 1600m through City Center
	var reg_pts: Array = []
	if _pattern == 0:
		reg_pts = [
			Vector2(-HALF + 16.0, _center.y - amp * 0.6),
			Vector2(-520.0, _center.y - amp),
			Vector2(-240.0, _center.y - amp * 0.4),
			_center,
			Vector2(240.0, _center.y + amp * 0.4),
			Vector2(520.0, _center.y + amp),
			Vector2(HALF - 16.0, _center.y + amp * 0.6),
		]
	elif _pattern == 1:
		reg_pts = [
			Vector2(-HALF + 16.0, _center.y - amp * 0.75),
			Vector2(-490.0, _center.y - amp * 0.2),
			Vector2(-220.0, _center.y + amp * 0.3),
			_center,
			Vector2(220.0, _center.y + amp * 0.3),
			Vector2(490.0, _center.y - amp * 0.2),
			Vector2(HALF - 16.0, _center.y - amp * 0.75),
		]
	else:
		reg_pts = [
			Vector2(-HALF + 16.0, _center.y + amp * 0.4),
			Vector2(-500.0, _center.y - amp * 0.65),
			Vector2(-230.0, _center.y - amp * 0.15),
			_center,
			Vector2(230.0, _center.y + amp * 0.45),
			Vector2(500.0, _center.y - amp * 0.45),
			Vector2(HALF - 16.0, _center.y + amp * 0.3),
		]
	rnet.add_curved_road(reg_pts, RoadNetwork.Level.MAIN, "Avenida Regional", 6, 7.6)

	# TIER 2: North & South Strategic Flank Highways (5.4m) across all 1600m
	rnet.add_curved_road([
		Vector2(-HALF + 20.0, _flag_a.y + 22.0),
		_flag_a + Vector2(0.0, 24.0),
		Vector2(-190.0, _flag_a.y - 20.0 + rng.randf_range(-20.0, 20.0)),
		Vector2(0.0, _flag_a.y + rng.randf_range(-18.0, 18.0)),
		Vector2(190.0, _flag_a.y - 20.0 + rng.randf_range(-20.0, 20.0)),
		Vector2(-_flag_a.x, _flag_a.y + 24.0),
		Vector2(HALF - 20.0, _flag_a.y + 22.0),
	], RoadNetwork.Level.SECONDARY, "Estrada Flanco Sul", 5, 5.4)

	rnet.add_curved_road([
		Vector2(-HALF + 20.0, _flag_b.y - 22.0),
		_flag_b + Vector2(0.0, -24.0),
		Vector2(-190.0, _flag_b.y + 20.0 + rng.randf_range(-20.0, 20.0)),
		Vector2(0.0, _flag_b.y + rng.randf_range(-18.0, 18.0)),
		Vector2(190.0, _flag_b.y + 20.0 + rng.randf_range(-20.0, 20.0)),
		Vector2(-_flag_b.x, _flag_b.y - 24.0),
		Vector2(HALF - 20.0, _flag_b.y - 22.0),
	], RoadNetwork.Level.SECONDARY, "Estrada Flanco Norte", 5, 5.4)

	# TIER 2B: Converging Regional Arterials linking City Center <-> Districts <-> Satellite Villages
	for dname in _districts:
		var dc: Vector2 = _districts[dname]
		var j_city := _curve_pt(reg_pts, dc.x * 0.45)
		rnet.add_curved_road([
			j_city,
			j_city.lerp(dc, 0.5) + Vector2(rng.randf_range(-18.0, 18.0), rng.randf_range(-14.0, 14.0)),
			dc,
		], RoadNetwork.Level.SECONDARY, "Avenida " + dname, 4, 4.8)
		# Continue outward from each district to the nearest satellite village or flank road
		var target_hub := (_flag_b if dc.x < 0.0 else Vector2(-_flag_b.x, _flag_b.y)) if dc.y > _center.y else (_flag_a if dc.x < 0.0 else Vector2(-_flag_a.x, _flag_a.y))
		var off := Vector2(0.0, -24.0 if dc.y > _center.y else 24.0)
		rnet.add_curved_road([
			dc,
			dc.lerp(target_hub + off, 0.5) + Vector2(rng.randf_range(-24.0, 24.0), rng.randf_range(-20.0, 20.0)),
			target_hub + off,
		], RoadNetwork.Level.SECONDARY, "Ligacao Regional " + dname, 4, 4.6)

	# TIER 3: Asymmetric Irregular City Ring (anchored directly to West/East highway junctions so graph stays 100% connected)
	var jw_ring := _curve_pt(reg_pts, _center.x - 135.0)
	var je_ring := _curve_pt(reg_pts, _center.x + 135.0)
	rnet.add_curved_road([
		jw_ring,
		_center + Vector2(-95.0, 92.0 + rng.randf_range(-16.0, 18.0)),
		_center + Vector2(rng.randf_range(-20.0, 20.0), 118.0 + rng.randf_range(-14.0, 16.0)),
		_center + Vector2(98.0, 88.0 + rng.randf_range(-16.0, 18.0)),
		je_ring,
	], RoadNetwork.Level.STREET, "Anel Urbano Norte", 3, 4.0)
	rnet.add_curved_road([
		jw_ring,
		_center + Vector2(-92.0, -90.0 + rng.randf_range(-18.0, 16.0)),
		_center + Vector2(rng.randf_range(-20.0, 20.0), -114.0 + rng.randf_range(-16.0, 14.0)),
		_center + Vector2(96.0, -86.0 + rng.randf_range(-18.0, 16.0)),
		je_ring,
	], RoadNetwork.Level.STREET, "Anel Urbano Sul", 3, 4.0)

	# Internal cross-streets & alleys inside the city core
	var jw_in := _curve_pt(reg_pts, _center.x - 68.0)
	var je_in := _curve_pt(reg_pts, _center.x + 68.0)
	rnet.add_curved_road([jw_in, _center + Vector2(-42.0, 56.0), _center + Vector2(36.0, 62.0), je_in], RoadNetwork.Level.STREET, "Rua Interna Norte", 3, 3.6)
	rnet.add_curved_road([jw_in, _center + Vector2(-38.0, -58.0), _center + Vector2(44.0, -54.0), je_in], RoadNetwork.Level.STREET, "Rua Interna Sul", 3, 3.6)
	rnet.add_curved_road([_center, _center + Vector2(-54.0, 34.0), _center + Vector2(-84.0, 42.0)], RoadNetwork.Level.PATH, "Beco Oeste", 2, 2.4)
	rnet.add_curved_road([_center, _center + Vector2(58.0, -32.0), _center + Vector2(88.0, -40.0)], RoadNetwork.Level.PATH, "Beco Leste", 2, 2.4)

	# TIER 5: Military Access Paths to Regional Ridge Trenches
	for side: float in [-1.0, 1.0]:
		var jm := _curve_pt(reg_pts, side * (RIDGE_X - 15.0))
		rnet.add_curved_road([jm, Vector2(side * (RIDGE_X + 12.0), jm.y + 150.0)], RoadNetwork.Level.PATH, "Trilha Militar N", 3, 2.2)
		rnet.add_curved_road([jm, Vector2(side * (RIDGE_X + 12.0), jm.y - 150.0)], RoadNetwork.Level.PATH, "Trilha Militar S", 3, 2.2)


func _curve_pt(pts: Array, target_x: float) -> Vector2:
	for i in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		if (target_x >= a.x and target_x <= b.x) or (target_x <= a.x and target_x >= b.x):
			var t := clampf((target_x - a.x) / maxf(0.001, b.x - a.x), 0.0, 1.0)
			return a.lerp(b, t)
	return Vector2(target_x, _center.y)


# ---------------------------------------------------------------- Layer 1: Historic City Center

func _build_city_center() -> void:
	var c := _center
	zmap.reserve_rect(Rect2(c.x - 32.0, c.y - 42.0, 64.0, 84.0), "square", 2.0)
	plan.append({"t": "church", "c": c + Vector2(-4.0, -28.0), "door": "s"})
	plan.append({"t": "khata", "c": c + Vector2(4.0, 26.0), "w": 15, "d": 9, "door": "n", "ruined": false})
	plan.append({"t": "khata", "c": c + Vector2(-24.0, 22.0), "w": 11, "d": 7, "door": "n", "ruined": false})
	plan.append({"t": "khata", "c": c + Vector2(24.0, -22.0), "w": 11, "d": 7, "door": "s", "ruined": false})
	plan.append({"t": "well", "c": c + Vector2(11.0, 8.0)})
	plan.append({"t": "trees", "rect": Rect2(c.x - 18.0, c.y - 18.0, 4.0, 10.0), "kind": "poplar"})
	plan.append({"t": "trees", "rect": Rect2(c.x + 12.0, c.y - 18.0, 4.0, 10.0), "kind": "poplar"})
	plan.append({"t": "sandbags", "a": c + Vector2(-18.0, 9.0), "b": c + Vector2(-10.0, 9.0)})
	flats.append([c, 65.0])


# ---------------------------------------------------------------- Layer 2: 4 Asymmetric Urban Districts

func _safe_add_building(entry: Dictionary) -> void:
	var c: Vector2 = entry["c"]
	var w := float(entry.get("w", 11.0))
	var d := float(entry.get("d", 7.0))
	if rnet.rect_hits_road(Rect2(c.x - w * 0.5, c.y - d * 0.5, w, d), 1.6, RoadNetwork.Level.SECONDARY):
		return
	plan.append(entry)


func _build_industrial_district(c: Vector2) -> void:
	zmap.reserve_rect(Rect2(c.x - 46.0, c.y - 40.0, 92.0, 80.0), "district", 2.0)
	_safe_add_building({"t": "barn", "c": c + Vector2(-20.0, 18.0), "w": 25, "d": 9})
	_safe_add_building({"t": "barn", "c": c + Vector2(20.0, 16.0), "w": 23, "d": 9})
	_safe_add_building({"t": "barn", "c": c + Vector2(-12.0, -20.0), "w": 25, "d": 9})
	_safe_add_building({"t": "komora", "c": c + Vector2(26.0, -18.0), "w": 7, "d": 5, "door": "w", "roof": "plank"})
	_safe_add_building({"t": "khliv", "c": c + Vector2(-34.0, -2.0), "w": 9, "d": 5, "door": "e"})
	plan.append({"t": "tractor", "c": c + Vector2(10.0, -2.0)})
	plan.append({"t": "tractor", "c": c + Vector2(-14.0, 2.0)})
	plan.append({"t": "cart", "c": c + Vector2(18.0, -6.0)})
	plan.append({"t": "logpile", "c": c + Vector2(26.0, 2.0), "along_x": false, "len": 6.5})
	plan.append({"t": "logpile", "c": c + Vector2(-24.0, -30.0), "along_x": true, "len": 6.0})
	plan.append({"t": "fence", "a": c + Vector2(-42.0, 30.0), "b": c + Vector2(38.0, 30.0), "kind": "stone", "gaps": [[c.x - 8.0, c.x + 8.0]]})
	flats.append([c, 58.0])


func _build_residential_district(c: Vector2) -> void:
	var rng := ws.sub("buildings")
	# Two irregular residential blocks branching from the district center
	rnet.add_curved_road([c, c + Vector2(-36.0, -6.0), c + Vector2(-62.0, -12.0)], RoadNetwork.Level.STREET, "Rua Residencial O", 3, 3.6)
	rnet.add_curved_road([c, c + Vector2(34.0, 6.0), c + Vector2(60.0, -4.0)], RoadNetwork.Level.STREET, "Rua Residencial L", 3, 3.6)
	zmap.reserve_rect(Rect2(c.x - 44.0, c.y - 36.0, 88.0, 72.0), "district", 2.0)
	for row_s: float in [-1.0, 1.0]:
		for k in range(4):
			var hx := floorf(c.x - 34.0 + k * 22.0 + rng.randf_range(-2.5, 2.5))
			var hz := floorf(c.y + row_s * (18.0 + rng.randf_range(-2.0, 3.5)))
			var door := "n" if row_s > 0.0 else "s"
			_safe_add_building({"t": "khata", "c": Vector2(hx, hz), "w": 9 if k % 2 == 0 else 11, "d": 7, "door": door, "ruined": rng.randf() < 0.12})
			if rng.randf() < 0.65:
				_safe_add_building({"t": "komora", "c": Vector2(hx + 2.0, hz + row_s * 10.5), "w": 5, "d": 5, "door": door, "roof": "plank"})
			if rng.randf() < 0.6:
				plan.append({"t": "logpile", "c": Vector2(hx + 6.0, hz + row_s * 1.5), "along_x": false, "len": 3.5})
	plan.append({"t": "well", "c": c + Vector2(12.0, -10.0)})
	flats.append([c, 54.0])


func _build_war_torn_district(c: Vector2) -> void:
	var rng := ws.sub("military")
	zmap.reserve_rect(Rect2(c.x - 42.0, c.y - 34.0, 84.0, 68.0), "district", 2.0)
	for row_s: float in [-1.0, 1.0]:
		for k in range(3):
			var hx := floorf(c.x - 28.0 + k * 26.0 + rng.randf_range(-2.5, 2.5))
			var hz := floorf(c.y + row_s * (17.0 + rng.randf_range(-2.0, 3.0)))
			_safe_add_building({"t": "khata", "c": Vector2(hx, hz), "w": 11, "d": 7, "door": "n" if row_s > 0.0 else "s", "ruined": rng.randf() < 0.72})
	plan.append({"t": "sandbags", "a": c + Vector2(-18.0, 8.0), "b": c + Vector2(-8.0, 8.0)})
	plan.append({"t": "sandbags", "a": c + Vector2(10.0, -8.0), "b": c + Vector2(20.0, -8.0)})
	plan.append({"t": "wire", "a": c + Vector2(-34.0, -12.0), "b": c + Vector2(-34.0, 12.0)})
	flats.append([c, 52.0])


func _build_suburban_district(c: Vector2) -> void:
	zmap.reserve_rect(Rect2(c.x - 48.0, c.y - 40.0, 96.0, 80.0), "district", 2.0)
	var offsets := [Vector2(-30.0, -20.0), Vector2(20.0, -22.0), Vector2(-24.0, 20.0), Vector2(24.0, 18.0)]
	for i in range(offsets.size()):
		var p: Vector2 = c + offsets[i]
		var s := 1.0 if offsets[i].y > 0.0 else -1.0
		_safe_add_building({"t": "khata", "c": p, "w": 11, "d": 7, "door": "n" if s > 0.0 else "s", "ruined": false})
		_safe_add_building({"t": "khliv", "c": p + Vector2(11.0, s * 6.0), "w": 7, "d": 5, "door": "w"})
		plan.append({"t": "haystack", "c": p + Vector2(-9.0, s * 8.0)})
		var or_r := Rect2(p + Vector2(-10.0, s * 13.0), Vector2(20.0, 11.0))
		orchards.append(or_r)
		plan.append({"t": "trees", "rect": or_r, "kind": "apple" if i % 2 == 0 else "cherry"})
	plan.append({"t": "well", "c": c + Vector2(10.0, 10.0)})
	flats.append([c, 56.0])


# ---------------------------------------------------------------- Layer 4: Satellite Villages

func _kolkhoz_village(c: Vector2) -> void:
	zmap.reserve_rect(Rect2(c.x - 42.0, c.y - 34.0, 84.0, 68.0), "landmark", 2.0)
	plan.append({"t": "barn", "c": c + Vector2(0.0, 10.0), "w": 25, "d": 9})
	plan.append({"t": "barn", "c": c + Vector2(0.0, -14.0), "w": 23, "d": 9})
	plan.append({"t": "komora", "c": c + Vector2(-24.0, -2.0), "w": 7, "d": 5, "door": "e", "roof": "plank"})
	plan.append({"t": "khata", "c": c + Vector2(24.0, -2.0), "w": 11, "d": 7, "door": "w", "ruined": false})
	plan.append({"t": "tractor", "c": c + Vector2(10.0, -2.0)})
	plan.append({"t": "tractor", "c": c + Vector2(-10.0, -2.0)})
	plan.append({"t": "well", "c": c + Vector2(-2.0, -2.0)})
	for k in range(3):
		plan.append({"t": "haystack", "c": c + Vector2(-22.0 + k * 5.0, -25.0)})
	plan.append({"t": "fence", "a": c + Vector2(-32.0, 20.0), "b": c + Vector2(30.0, 20.0), "kind": "stone", "gaps": [[c.x - 5.0, c.x + 5.0]]})
	flats.append([c, 46.0])


func _forest_hamlet(c: Vector2) -> void:
	zmap.reserve_rect(Rect2(c.x - 36.0, c.y - 28.0, 72.0, 58.0), "landmark", 2.0)
	plan.append({"t": "khata", "c": c + Vector2(-13.0, -4.0), "w": 11, "d": 7, "door": "s", "ruined": false, "style": "log"})
	plan.append({"t": "khata", "c": c + Vector2(13.0, -4.0), "w": 9, "d": 7, "door": "s", "ruined": false, "style": "log"})
	plan.append({"t": "khliv", "c": c + Vector2(-13.0, 13.0), "w": 9, "d": 5, "door": "n"})
	plan.append({"t": "komora", "c": c + Vector2(13.0, 13.0), "w": 5, "d": 5, "door": "n", "roof": "plank"})
	plan.append({"t": "well", "c": c + Vector2(0.0, 4.0)})
	plan.append({"t": "logpile", "c": c + Vector2(22.0, 4.0), "along_x": false, "len": 5.2})
	plan.append({"t": "haystack", "c": c + Vector2(-23.0, 8.0)})
	plan.append({"t": "sandbags", "a": c + Vector2(-8.0, -17.0), "b": c + Vector2(8.0, -17.0)})
	flats.append([c, 40.0])


# ---------------------------------------------------------------- Layer 3: Organic Road-Born Lots

func _populate_city_and_regional_lots() -> void:
	var rng_b := ws.sub("buildings")
	var rng_p := ws.sub("props")
	var rng_v := ws.sub("vegetation")

	var hubs := [
		_center,
		_districts["residential"],
		_districts["industrial"],
		_districts["war_torn"],
		_districts["suburban"],
		_flag_a, Vector2(-_flag_a.x, _flag_a.y),
		_flag_b, Vector2(-_flag_b.x, _flag_b.y),
	]

	var lots := rnet.sample_lots(
		rng_b,
		[RoadNetwork.Level.MAIN, RoadNetwork.Level.SECONDARY, RoadNetwork.Level.STREET],
		-640.0, 640.0, 560.0
	)
	var placed := 0
	for lot in lots:
		if placed >= 82:
			break
		var hc: Vector2 = lot["center"]
		var min_d := 9999.0
		for h in hubs:
			min_d = minf(min_d, hc.distance_to(h))
		var keep_prob := 0.86 if min_d < 145.0 else (0.30 if min_d < 260.0 else 0.14)
		if rng_b.randf() > keep_prob:
			continue

		var door: String = lot["door"]
		var n: Vector2 = lot["normal"]
		var road_pt: Vector2 = lot["road_pt"]
		var horiz := (door == "n" or door == "s")
		var hw := (11 if rng_b.randf() < 0.6 else 9) if horiz else 7
		var hd := 7 if horiz else (11 if rng_b.randf() < 0.6 else 9)
		var hrect := Rect2(hc.x - hw * 0.5, hc.y - hd * 0.5, hw, hd)
		var fp := hrect.grow(6.5)

		if absf(hc.x) > SPAWN_X - 55.0 or absf(hc.y) > HALF - 65.0:
			continue
		if rnet.rect_hits_road(hrect, 2.8, RoadNetwork.Level.STREET):
			continue
		if not zmap.is_free_rect(fp):
			continue

		zmap.reserve_rect(fp, "building")
		zmap.paint_rect(fp.grow(4.0), ZoneMap.Zone.FARMSTEAD, "Lote")
		var near_war := hc.distance_to(_districts["war_torn"]) < 130.0
		var ruined := rng_b.randf() < (0.55 if near_war else 0.14)
		plan.append({"t": "khata", "c": hc, "w": hw, "d": hd, "door": door, "ruined": ruined})
		flats.append([hc, 16.0])
		placed += 1

		if hc.distance_to(road_pt) > 10.5:
			rnet.add_curved_road([road_pt, hc - n * 3.5], RoadNetwork.Level.PATH, "Acesso Lote", 2, 2.0)

		var yard_c := hc + n * 12.0
		var yrect := Rect2(yard_c - Vector2(6.5, 5.5), Vector2(13.0, 11.0))
		if not ruined and not rnet.rect_hits_road(yrect, 2.0, RoadNetwork.Level.STREET) and zmap.is_free_rect(yrect, ["building"]):
			zmap.reserve_rect(yrect, "yard")
			if rng_b.randf() < 0.72:
				plan.append({"t": "komora", "c": Vector2(floorf(yard_c.x - 3.0), floorf(yard_c.y)), "w": 5, "d": 5, "door": door, "roof": "plank"})
			if rng_p.randf() < 0.7:
				plan.append({"t": "logpile", "c": hc + Vector2(hw * 0.5 + 2.4, 1.0), "along_x": not horiz, "len": 4.0})
			if rng_p.randf() < 0.75:
				plan.append({"t": "haystack", "c": yard_c + n * 5.5})
			if rng_v.randf() < 0.55:
				var orect := Rect2(yard_c + n * 12.0 - Vector2(7.0, 5.0), Vector2(14.0, 10.0))
				if not rnet.rect_hits_road(orect, 2.0, RoadNetwork.Level.STREET):
					orchards.append(orect)
					plan.append({"t": "trees", "rect": orect, "kind": "cherry" if rng_v.randf() < 0.55 else "apple"})


# ---------------------------------------------------------------- regional military defense-in-depth

func _military_positions() -> void:
	var rng := ws.sub("military")
	for side: float in [-1.0, 1.0]:
		var tx := side * (RIDGE_X + rng.randf_range(-14.0, 14.0))
		zmap.paint_rect(Rect2(tx - 18.0, _center.y - 185.0, 36.0, 370.0), ZoneMap.Zone.MILITARY, "Linha Defensiva Regional")
		for seg_z in [-145.0, -65.0, 65.0, 145.0]:
			var a := Vector2(tx, _center.y + seg_z - 28.0)
			var b := Vector2(tx + side * 5.0, _center.y + seg_z + 28.0)
			if rnet.distance_to_road((a + b) * 0.5, RoadNetwork.Level.SECONDARY) < 12.0:
				continue
			trenches.append([a, b])
			zmap.paint_segment(a, b, 5.0, ZoneMap.Zone.TRENCH, "Trincheira")
		var facing := -side
		plan.append({"t": "bunker", "c": Vector2(floorf(tx) + side * 6.0, _center.y + 72.0), "facing": facing})
		plan.append({"t": "bunker", "c": Vector2(floorf(tx) + side * 6.0, _center.y - 72.0), "facing": facing})
		plan.append({"t": "nest", "c": Vector2(floorf(tx) - side * 5.0, _center.y + 160.0), "facing": facing})
		plan.append({"t": "nest", "c": Vector2(floorf(tx) - side * 5.0, _center.y - 160.0), "facing": facing})
		for k in range(4):
			var sz := _center.y + (-120.0 + k * 80.0)
			plan.append({"t": "sandbags", "a": Vector2(side * 255.0, sz), "b": Vector2(side * 255.0, sz + 9.0)})


# ---------------------------------------------------------------- large regional forests & expansive fields

func _forests_and_fields() -> void:
	var rng := ws.sub("forests")
	var rng_p := ws.sub("props")

	var massif_centers := [
		Vector2(-620.0, 580.0), Vector2(620.0, 580.0),
		Vector2(-620.0, -580.0), Vector2(620.0, -580.0),
		Vector2(-240.0, 610.0), Vector2(240.0, 610.0),
		Vector2(-240.0, -610.0), Vector2(240.0, -610.0),
		Vector2(-355.0, 185.0), Vector2(355.0, 185.0),
		Vector2(-630.0, -145.0), Vector2(630.0, -145.0),
	]
	for mc in massif_centers:
		for _c in range(rng.randi_range(3, 4)):
			var w := rng.randf_range(76.0, 138.0)
			var d := rng.randf_range(68.0, 128.0)
			var wr := Rect2(
				clampf(mc.x + rng.randf_range(-54.0, 54.0) - w * 0.5, -HALF + 12.0, HALF - w - 12.0),
				clampf(mc.y + rng.randf_range(-48.0, 48.0) - d * 0.5, -HALF + 12.0, HALF - d - 12.0),
				w, d
			)
			if absf(wr.get_center().x) > SPAWN_X - 55.0 and absf(wr.get_center().y) < 420.0:
				continue
			if wr.get_center().distance_to(_center) < 235.0:
				continue
			if rnet.rect_hits_road(wr, 5.0, RoadNetwork.Level.SECONDARY):
				continue
			woods.append(wr)
			zmap.paint_rect(wr, ZoneMap.Zone.FOREST, "Macico Florestal")

	for side: float in [-1.0, 1.0]:
		var fspecs := [
			Rect2(side * 310.0 - 80.0, _center.y - 290.0, 160.0, 130.0),
			Rect2(side * 310.0 - 80.0, _center.y + 175.0, 160.0, 130.0),
			Rect2(side * 590.0 - 75.0, _center.y + 175.0, 150.0, 130.0),
			Rect2(side * 590.0 - 75.0, _center.y - 310.0, 150.0, 130.0),
			Rect2(side * 120.0 - 70.0, _center.y + 340.0, 140.0, 120.0),
			Rect2(side * 120.0 - 70.0, _center.y - 460.0, 140.0, 120.0),
		]
		for r in fspecs:
			if rnet.rect_hits_road(r, 4.0, RoadNetwork.Level.SECONDARY):
				continue
			zmap.paint_rect(r, ZoneMap.Zone.FIELD, "Campo Regional")
			if rng.randf() < 0.42:
				sunflowers.append(r)
			else:
				fields.append(r)
			if rng_p.randf() < 0.7:
				plan.append({"t": "haystack", "c": Vector2(r.get_center().x, r.end.y + 5.0)})
