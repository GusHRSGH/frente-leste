class_name RegionGen
extends RefCounted
## Giant Eastern Front 1941 operational region (1200 x 1200 m = 1.44 km², Steel Division 2 scale).
## Not a stretched village: a complete rural military region with multiple distinct settlements
## (central crossroads town, 2 agricultural kolkhoz villages, 2 forest-edge hamlets, isolated farms),
## large multi-cluster forests, wide open tank plains & fields, hills/ravine, fortified ridges,
## and a connected 5-tier regional road network (Regional -> Main Flank -> Secondary -> Street -> Path).
##
## Uses Terrain STEP=2m & NavGrid CELL=2m automatically for fast load and smooth 60 FPS gameplay.

const HALF := 600.0
const RIDGE_X := 385.0
const SPAWN_X := 555.0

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
var _center_z := 0.0
var _pattern := 0
var _flag_a := Vector2(-355.0, -285.0)
var _flag_b := Vector2(-310.0, 295.0)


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

	# 1. Macro Regional Layout (strongly varies per seed)
	_pattern = rng_roads.randi_range(0, 2)
	_center_z = float(rng_reg.randi_range(-34, 34))
	_flag_a = Vector2(-float(rng_reg.randi_range(320, 395)), -float(rng_reg.randi_range(255, 325)))
	_flag_b = Vector2(-float(rng_reg.randi_range(285, 360)), float(rng_reg.randi_range(260, 330)))

	# 2. Macro Zones (Spawns, 3 Strategic Tank Corridors, 5 Regional Hubs/Objectives)
	_paint_macro_zones()

	# 3. 5-Tier Regional Organic Road Network (generated BEFORE settlements)
	_build_regional_roads()
	rnet.paint_into_zones(zmap)

	# 4. Five Regional Settlement Hubs (Central Village + 2 Kolkhoz Villages + 2 Forest Hamlets)
	_central_village_square()
	_kolkhoz_village(_flag_a)
	_kolkhoz_village(Vector2(-_flag_a.x, _flag_a.y))
	_forest_hamlet(_flag_b)
	_forest_hamlet(Vector2(-_flag_b.x, _flag_b.y))

	# 5. Road-Born Lots across Central Village, Secondary Hubs & Isolated Roadside Farms
	_populate_regional_lots()

	# 6. Defense-in-Depth Military Positions (Forward Trenches, Ridge Bunkers, Flank Works)
	_military_positions()

	# 7. Large Forests, Extensive Agricultural Fields & Open Tank Plains
	_forests_and_fields()

	# 8. Regional Valley / Ravine winding across the northern/southern sector
	var rav_y := _center_z - 165.0 + rng_terr.randf_range(-28.0, 28.0)
	var ravine: Array = []
	var x := -HALF
	while x <= 0.01:
		ravine.append(Vector2(x, rav_y + rng_terr.randf_range(-22.0, 22.0)))
		x += 75.0
	var rav_full: Array = ravine.duplicate()
	for i in range(ravine.size() - 2, -1, -1):
		rav_full.append(Vector2(-ravine[i].x, ravine[i].y + rng_terr.randf_range(-8.0, 8.0)))

	return {
		"id": "eastern_region",
		"kind": "generated",
		"seed": seed_v,
		"name": "Regiao Frente Leste (1200 m, gigante)",
		"half": HALF,
		"ridge_x": RIDGE_X,
		"spawn_x": SPAWN_X,
		"lanes": [_flag_a.y, _center_z, _flag_b.y],
		"ravine": rav_full,
		"ravine_depth": 4.2,
		"fields": fields,
		"sunflowers": sunflowers,
		"orchards": orchards,
		"woods": woods,
		"roads": roads,
		"road_network": rnet,
		"trenches": trenches,
		"farms": [],
		"flats": [[Vector2(0.0, _center_z), 55.0]] + flats,
		"crater_x": Vector2(45.0, 500.0),
		"wrecks": [],
		"plan": plan,
		"zone_map": zmap,
		"flags": [
			["A", _flag_a],
			["B", _flag_b],
			["C", Vector2(0.0, _center_z + 8.0)],
			["D", Vector2(-_flag_b.x, _flag_b.y)],
			["E", Vector2(-_flag_a.x, _flag_a.y)],
		],
	}


func _paint_macro_zones() -> void:
	zmap.paint_rect(Rect2(-HALF, -380.0, 72.0, 760.0), ZoneMap.Zone.SPAWN, "Spawn Oeste")
	zmap.paint_rect(Rect2(HALF - 72.0, -380.0, 72.0, 760.0), ZoneMap.Zone.SPAWN, "Spawn Leste")
	# 3 wide strategic tank corridors connecting West <-> East
	zmap.paint_rect(Rect2(-SPAWN_X, _flag_a.y - 9.0, SPAWN_X * 2.0, 18.0), ZoneMap.Zone.CORRIDOR, "Eixo Sul")
	zmap.paint_rect(Rect2(-SPAWN_X, _flag_b.y - 9.0, SPAWN_X * 2.0, 18.0), ZoneMap.Zone.CORRIDOR, "Eixo Norte")
	# 5 regional hubs
	zmap.paint_circle(Vector2(0.0, _center_z), 72.0, ZoneMap.Zone.VILLAGE_CORE, "Vila Central")
	zmap.paint_circle(_flag_a, 58.0, ZoneMap.Zone.PERIPHERY, "Vila Kolkhoz O")
	zmap.paint_circle(Vector2(-_flag_a.x, _flag_a.y), 58.0, ZoneMap.Zone.PERIPHERY, "Vila Kolkhoz L")
	zmap.paint_circle(_flag_b, 54.0, ZoneMap.Zone.PERIPHERY, "Vilarejo Floresta O")
	zmap.paint_circle(Vector2(-_flag_b.x, _flag_b.y), 54.0, ZoneMap.Zone.PERIPHERY, "Vilarejo Floresta L")
	# Objectives
	zmap.paint_circle(_flag_a, 28.0, ZoneMap.Zone.OBJECTIVE, "Obj A Kolkhoz")
	zmap.paint_circle(_flag_b, 28.0, ZoneMap.Zone.OBJECTIVE, "Obj B Floresta")
	zmap.paint_circle(Vector2(0.0, _center_z + 8.0), 30.0, ZoneMap.Zone.OBJECTIVE, "Obj C Vila Central")
	zmap.paint_circle(Vector2(-_flag_b.x, _flag_b.y), 28.0, ZoneMap.Zone.OBJECTIVE, "Obj D Floresta")
	zmap.paint_circle(Vector2(-_flag_a.x, _flag_a.y), 28.0, ZoneMap.Zone.OBJECTIVE, "Obj E Kolkhoz")


# ---------------------------------------------------------------- 5-tier regional roads

func _build_regional_roads() -> void:
	var rng := ws.sub("roads")
	var amp := rng.randf_range(34.0, 62.0) * (1.0 if rng.randf() < 0.5 else -1.0)

	# TIER 1: Regional Highway (7.4m) crossing all 1200m organically
	var reg_pts: Array = []
	if _pattern == 0:
		reg_pts = [
			Vector2(-HALF + 12.0, _center_z - amp * 0.6),
			Vector2(-410.0, _center_z - amp),
			Vector2(-200.0, _center_z - amp * 0.45),
			Vector2(0.0, _center_z),
			Vector2(200.0, _center_z + amp * 0.45),
			Vector2(410.0, _center_z + amp),
			Vector2(HALF - 12.0, _center_z + amp * 0.6),
		]
	elif _pattern == 1:
		reg_pts = [
			Vector2(-HALF + 12.0, _center_z - amp * 0.8),
			Vector2(-380.0, _center_z - amp * 0.25),
			Vector2(-180.0, _center_z + amp * 0.3),
			Vector2(0.0, _center_z),
			Vector2(180.0, _center_z + amp * 0.3),
			Vector2(380.0, _center_z - amp * 0.25),
			Vector2(HALF - 12.0, _center_z - amp * 0.8),
		]
	else:
		reg_pts = [
			Vector2(-HALF + 12.0, _center_z + amp * 0.45),
			Vector2(-400.0, _center_z - amp * 0.7),
			Vector2(-190.0, _center_z - amp * 0.15),
			Vector2(0.0, _center_z),
			Vector2(190.0, _center_z + amp * 0.4),
			Vector2(400.0, _center_z - amp * 0.5),
			Vector2(HALF - 12.0, _center_z + amp * 0.3),
		]
	rnet.add_curved_road(reg_pts, RoadNetwork.Level.MAIN, "Rodovia Regional", 6, 7.4)

	# TIER 2: Two Strategic Flank Highways connecting Spawns <-> Secondary Villages <-> Opposing Flanks
	rnet.add_curved_road([
		Vector2(-HALF + 16.0, _flag_a.y + 18.0),
		_flag_a + Vector2(0.0, 22.0),
		Vector2(-140.0, _flag_a.y - 18.0 + rng.randf_range(-18.0, 18.0)),
		Vector2(0.0, _flag_a.y + rng.randf_range(-16.0, 16.0)),
		Vector2(140.0, _flag_a.y - 18.0 + rng.randf_range(-18.0, 18.0)),
		Vector2(-_flag_a.x, _flag_a.y + 22.0),
		Vector2(HALF - 16.0, _flag_a.y + 18.0),
	], RoadNetwork.Level.SECONDARY, "Estrada Flanco Sul", 5, 5.2)

	rnet.add_curved_road([
		Vector2(-HALF + 16.0, _flag_b.y - 18.0),
		_flag_b + Vector2(0.0, -22.0),
		Vector2(-140.0, _flag_b.y + 18.0 + rng.randf_range(-18.0, 18.0)),
		Vector2(0.0, _flag_b.y + rng.randf_range(-16.0, 16.0)),
		Vector2(140.0, _flag_b.y + 18.0 + rng.randf_range(-18.0, 18.0)),
		Vector2(-_flag_b.x, _flag_b.y - 22.0),
		Vector2(HALF - 16.0, _flag_b.y - 18.0),
	], RoadNetwork.Level.SECONDARY, "Estrada Flanco Norte", 5, 5.2)

	# TIER 3: Cross-Regional Secondary Roads linking Regional Highway <-> North/South Villages
	for side: float in [-1.0, 1.0]:
		var j_mid := _curve_pt(reg_pts, side * rng.randf_range(165.0, 225.0))
		var j_out := _curve_pt(reg_pts, side * rng.randf_range(340.0, 390.0))
		rnet.add_curved_road([
			j_mid,
			Vector2(j_mid.x + side * 40.0, (j_mid.y + _flag_b.y) * 0.5),
			Vector2(side * absf(_flag_b.x), _flag_b.y - 22.0),
		], RoadNetwork.Level.SECONDARY, "Ligacao Norte", 4, 4.6)
		rnet.add_curved_road([
			j_out,
			Vector2((j_out.x + side * absf(_flag_a.x)) * 0.5, (j_out.y + _flag_a.y) * 0.5),
			Vector2(side * absf(_flag_a.x), _flag_a.y + 22.0),
		], RoadNetwork.Level.SECONDARY, "Ligacao Sul", 4, 4.6)

	# TIER 4: Internal Village Streets around Central Crossroads
	var jw := _curve_pt(reg_pts, -92.0)
	var je := _curve_pt(reg_pts, 92.0)
	rnet.add_curved_road([
		jw,
		Vector2(-48.0, _center_z + 68.0),
		Vector2(0.0, _center_z + 74.0),
		Vector2(48.0, _center_z + 68.0),
		je,
	], RoadNetwork.Level.STREET, "Alca Central Norte", 4, 3.6)
	rnet.add_curved_road([
		jw,
		Vector2(-46.0, _center_z - 64.0),
		Vector2(0.0, _center_z - 70.0),
		Vector2(46.0, _center_z - 64.0),
		je,
	], RoadNetwork.Level.STREET, "Alca Central Sul", 4, 3.6)

	# TIER 5: Rural Footpaths to Military Trenches & Forests
	for side: float in [-1.0, 1.0]:
		var jm := _curve_pt(reg_pts, side * (RIDGE_X - 10.0))
		rnet.add_curved_road([jm, Vector2(side * (RIDGE_X + 10.0), jm.y + 115.0)], RoadNetwork.Level.PATH, "Trilha Militar N", 3, 2.2)
		rnet.add_curved_road([jm, Vector2(side * (RIDGE_X + 10.0), jm.y - 115.0)], RoadNetwork.Level.PATH, "Trilha Militar S", 3, 2.2)


func _curve_pt(pts: Array, target_x: float) -> Vector2:
	for i in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		if (target_x >= a.x and target_x <= b.x) or (target_x <= a.x and target_x >= b.x):
			var t := clampf((target_x - a.x) / maxf(0.001, b.x - a.x), 0.0, 1.0)
			return a.lerp(b, t)
	return Vector2(target_x, _center_z)


# ---------------------------------------------------------------- regional settlements

func _central_village_square() -> void:
	var c := Vector2(0.0, _center_z)
	zmap.reserve_rect(Rect2(c.x - 26.0, c.y - 38.0, 52.0, 76.0), "square", 2.0)
	plan.append({"t": "church", "c": c + Vector2(0.0, -26.0), "door": "s"})
	plan.append({"t": "khata", "c": c + Vector2(0.0, 24.0), "w": 13, "d": 9, "door": "n", "ruined": false})
	plan.append({"t": "well", "c": c + Vector2(10.0, 9.0)})
	plan.append({"t": "trees", "rect": Rect2(c.x - 15.0, c.y - 18.0, 4.0, 10.0), "kind": "poplar"})
	plan.append({"t": "trees", "rect": Rect2(c.x + 11.0, c.y - 18.0, 4.0, 10.0), "kind": "poplar"})
	flats.append([c, 42.0])


func _kolkhoz_village(c: Vector2) -> void:
	zmap.reserve_rect(Rect2(c.x - 36.0, c.y - 32.0, 72.0, 62.0), "landmark", 2.0)
	plan.append({"t": "barn", "c": c + Vector2(0.0, 10.0), "w": 25, "d": 9})
	plan.append({"t": "barn", "c": c + Vector2(0.0, -14.0), "w": 23, "d": 9})
	plan.append({"t": "komora", "c": c + Vector2(-22.0, -2.0), "w": 7, "d": 5, "door": "e", "roof": "plank"})
	plan.append({"t": "khata", "c": c + Vector2(22.0, -2.0), "w": 11, "d": 7, "door": "w", "ruined": false})
	plan.append({"t": "tractor", "c": c + Vector2(10.0, -2.0)})
	plan.append({"t": "tractor", "c": c + Vector2(-10.0, -2.0)})
	plan.append({"t": "well", "c": c + Vector2(-3.0, -2.0)})
	for k in range(3):
		plan.append({"t": "haystack", "c": c + Vector2(-22.0 + k * 5.0, -24.0)})
	plan.append({"t": "fence", "a": c + Vector2(-30.0, 19.0), "b": c + Vector2(28.0, 19.0), "kind": "stone", "gaps": [[c.x - 5.0, c.x + 5.0]]})
	flats.append([c, 42.0])


func _forest_hamlet(c: Vector2) -> void:
	zmap.reserve_rect(Rect2(c.x - 32.0, c.y - 26.0, 64.0, 56.0), "landmark", 2.0)
	plan.append({"t": "khata", "c": c + Vector2(-12.0, -4.0), "w": 11, "d": 7, "door": "s", "ruined": false, "style": "log"})
	plan.append({"t": "khata", "c": c + Vector2(12.0, -4.0), "w": 9, "d": 7, "door": "s", "ruined": false, "style": "log"})
	plan.append({"t": "khliv", "c": c + Vector2(-12.0, 12.0), "w": 9, "d": 5, "door": "n"})
	plan.append({"t": "komora", "c": c + Vector2(12.0, 12.0), "w": 5, "d": 5, "door": "n", "roof": "plank"})
	plan.append({"t": "well", "c": c + Vector2(0.0, 3.0)})
	plan.append({"t": "logpile", "c": c + Vector2(21.0, 4.0), "along_x": false, "len": 5.0})
	plan.append({"t": "haystack", "c": c + Vector2(-22.0, 8.0)})
	plan.append({"t": "sandbags", "a": c + Vector2(-8.0, -16.0), "b": c + Vector2(8.0, -16.0)})
	flats.append([c, 36.0])


# ---------------------------------------------------------------- road-born lots (clustered around hubs + isolated farms)

func _populate_regional_lots() -> void:
	var rng_b := ws.sub("buildings")
	var rng_p := ws.sub("props")
	var rng_v := ws.sub("vegetation")

	var hubs := [
		Vector2(0.0, _center_z),
		_flag_a,
		Vector2(-_flag_a.x, _flag_a.y),
		_flag_b,
		Vector2(-_flag_b.x, _flag_b.y),
	]

	var lots := rnet.sample_lots(
		rng_b,
		[RoadNetwork.Level.MAIN, RoadNetwork.Level.SECONDARY, RoadNetwork.Level.STREET],
		-460.0, 460.0, 420.0
	)
	var placed := 0
	for lot in lots:
		if placed >= 68:
			break
		var hc: Vector2 = lot["center"]
		# Regional density gradient: dense inside hubs (<125m), sparse isolated farms along open roads
		var min_hub_d := 9999.0
		for h in hubs:
			min_hub_d = minf(min_hub_d, hc.distance_to(h))
		var keep_prob := 0.85 if min_hub_d < 115.0 else (0.28 if min_hub_d < 210.0 else 0.14)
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

		if absf(hc.x) > SPAWN_X - 45.0 or absf(hc.y) > HALF - 55.0:
			continue
		if rnet.rect_hits_road(hrect, 2.6, RoadNetwork.Level.STREET):
			continue
		if not zmap.is_free_rect(fp):
			continue

		zmap.reserve_rect(fp, "building")
		zmap.paint_rect(fp.grow(4.0), ZoneMap.Zone.FARMSTEAD, "Propriedade")
		var ruined := rng_b.randf() < 0.15
		plan.append({"t": "khata", "c": hc, "w": hw, "d": hd, "door": door, "ruined": ruined})
		flats.append([hc, 16.0])
		placed += 1

		if hc.distance_to(road_pt) > 10.5:
			rnet.add_curved_road([road_pt, hc - n * 3.5], RoadNetwork.Level.PATH, "Acesso Propriedade", 2, 2.0)

		var yard_c := hc + n * 12.0
		var yrect := Rect2(yard_c - Vector2(6.5, 5.5), Vector2(13.0, 11.0))
		if not ruined and not rnet.rect_hits_road(yrect, 2.0, RoadNetwork.Level.STREET) and zmap.is_free_rect(yrect, ["building"]):
			zmap.reserve_rect(yrect, "yard")
			plan.append({"t": "komora", "c": Vector2(floorf(yard_c.x - 3.0), floorf(yard_c.y)), "w": 5, "d": 5, "door": door, "roof": "thatch" if rng_b.randf() < 0.5 else "plank"})
			if rng_p.randf() < 0.72:
				plan.append({"t": "logpile", "c": hc + Vector2(hw * 0.5 + 2.4, 1.0), "along_x": not horiz, "len": 4.0})
			if rng_p.randf() < 0.8:
				plan.append({"t": "haystack", "c": yard_c + n * 5.5})
			if rng_p.randf() < 0.35:
				plan.append({"t": "well", "c": hc - n * 4.5 + Vector2(5.5 if horiz else 0.0, 0.0 if horiz else 5.5)})
			if rng_v.randf() < 0.65:
				var orect := Rect2(yard_c + n * 12.0 - Vector2(7.0, 5.0), Vector2(14.0, 10.0))
				if not rnet.rect_hits_road(orect, 2.0, RoadNetwork.Level.STREET):
					orchards.append(orect)
					plan.append({"t": "trees", "rect": orect, "kind": "cherry" if rng_v.randf() < 0.55 else "apple"})


# ---------------------------------------------------------------- defense-in-depth military positions

func _military_positions() -> void:
	var rng := ws.sub("military")
	for side: float in [-1.0, 1.0]:
		var tx := side * (RIDGE_X + rng.randf_range(-10.0, 10.0))
		zmap.paint_rect(Rect2(tx - 16.0, _center_z - 140.0, 32.0, 280.0), ZoneMap.Zone.MILITARY, "Linha Defensiva Regional")
		for seg_z in [-105.0, -45.0, 45.0, 105.0]:
			var a := Vector2(tx, _center_z + seg_z - 22.0)
			var b := Vector2(tx + side * 4.0, _center_z + seg_z + 22.0)
			if rnet.distance_to_road((a + b) * 0.5, RoadNetwork.Level.SECONDARY) < 10.0:
				continue
			trenches.append([a, b])
			zmap.paint_segment(a, b, 4.5, ZoneMap.Zone.TRENCH, "Trincheira")
		var facing := -side
		plan.append({"t": "bunker", "c": Vector2(floorf(tx) + side * 6.0, _center_z + 55.0), "facing": facing})
		plan.append({"t": "bunker", "c": Vector2(floorf(tx) + side * 6.0, _center_z - 55.0), "facing": facing})
		plan.append({"t": "nest", "c": Vector2(floorf(tx) - side * 5.0, _center_z + 120.0), "facing": facing})
		plan.append({"t": "nest", "c": Vector2(floorf(tx) - side * 5.0, _center_z - 120.0), "facing": facing})
		# Forward screening positions around the central village approaches
		for k in range(4):
			var sz := _center_z + (-85.0 + k * 56.0)
			plan.append({"t": "sandbags", "a": Vector2(side * 155.0, sz), "b": Vector2(side * 155.0, sz + 8.0)})


# ---------------------------------------------------------------- large regional forests & expansive agricultural fields

func _forests_and_fields() -> void:
	var rng := ws.sub("forests")
	var rng_p := ws.sub("props")

	# Large multi-cluster forest massifs (140-260m spans with natural clearings & irregular edges)
	var massif_centers := [
		Vector2(-460.0, 440.0), Vector2(460.0, 440.0),
		Vector2(-460.0, -440.0), Vector2(460.0, -440.0),
		Vector2(-165.0, 455.0), Vector2(165.0, 455.0),
		Vector2(-165.0, -455.0), Vector2(165.0, -455.0),
		Vector2(-245.0, 155.0), Vector2(245.0, 155.0),
		Vector2(-470.0, -110.0), Vector2(470.0, -110.0),
	]
	for mc in massif_centers:
		var clusters := rng.randi_range(3, 4)
		for _c in range(clusters):
			var w := rng.randf_range(58.0, 105.0)
			var d := rng.randf_range(52.0, 96.0)
			var wr := Rect2(
				clampf(mc.x + rng.randf_range(-42.0, 42.0) - w * 0.5, -HALF + 10.0, HALF - w - 10.0),
				clampf(mc.y + rng.randf_range(-38.0, 38.0) - d * 0.5, -HALF + 10.0, HALF - d - 10.0),
				w, d
			)
			if absf(wr.get_center().x) > SPAWN_X - 45.0 and absf(wr.get_center().y) < 340.0:
				continue
			if rnet.rect_hits_road(wr, 4.0, RoadNetwork.Level.SECONDARY):
				continue
			woods.append(wr)
			zmap.paint_rect(wr, ZoneMap.Zone.FOREST, "Macico Florestal")

	# Expansive regional agricultural fields (leaving wide open tank maneuver plains between regions)
	for side: float in [-1.0, 1.0]:
		var fspecs := [
			Rect2(side * 210.0 - 65.0, _center_z - 210.0, 130.0, 110.0),
			Rect2(side * 210.0 - 65.0, _center_z + 115.0, 130.0, 105.0),
			Rect2(side * 440.0 - 60.0, _center_z + 135.0, 120.0, 110.0),
			Rect2(side * 440.0 - 60.0, _center_z - 235.0, 120.0, 105.0),
			Rect2(side * 90.0 - 55.0, _center_z + 255.0, 110.0, 95.0),
			Rect2(side * 90.0 - 55.0, _center_z - 350.0, 110.0, 95.0),
		]
		for r in fspecs:
			if rnet.rect_hits_road(r, 3.0, RoadNetwork.Level.SECONDARY):
				continue
			zmap.paint_rect(r, ZoneMap.Zone.FIELD, "Campo Regional")
			if rng.randf() < 0.42:
				sunflowers.append(r)
			else:
				fields.append(r)
			if rng_p.randf() < 0.7:
				plan.append({"t": "haystack", "c": Vector2(r.get_center().x, r.end.y + 4.5)})
