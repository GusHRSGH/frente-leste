class_name UkrVillageGen
extends RefCounted
## Rural Ukrainian Eastern Front 1941 village (600 x 600 m, deterministic by master seed).
## Uses independent subsystem sub-seeds (WorldSeed), conceptual zones (ZoneMap),
## spatial hierarchy (terrain -> zones -> roads -> buildings -> military -> spawns ->
## fields/forests -> vegetation -> props -> validation) and controlled natural asymmetry
## on top of a balanced West-East tactical frontline.

const HALF := 300.0
const RIDGE_X := 195.0
const SPAWN_X := 274.0

var ws: WorldSeed
var zmap: ZoneMap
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


static func make(seed_v: int) -> Dictionary:
	return MapValidator.generate_validated(seed_v, func(s: int) -> Dictionary:
		var g := UkrVillageGen.new()
		return g._make(s)
	)


func _make(seed_v: int) -> Dictionary:
	ws = WorldSeed.new(seed_v)
	zmap = ZoneMap.new(HALF)

	var rng_zones := ws.sub("zones")
	var rng_roads := ws.sub("roads")
	var rng_terr := ws.sub("terrain")

	# 1. Macro layout & road offsets (different seeds shift macrostructure meaningfully)
	var road_z := float(rng_roads.randi_range(-12, 12))
	var lane_x := -float(rng_roads.randi_range(84, 112)) - 0.5
	var outer_lane_x := -float(rng_roads.randi_range(172, 198)) - 0.5
	_flag_a = Vector2(outer_lane_x, -float(rng_zones.randi_range(150, 174)))
	_flag_b = Vector2(lane_x - float(rng_zones.randi_range(26, 48)), float(rng_zones.randi_range(154, 178)))

	# 2. Paint macro conceptual zones (Spawns, Corridors, Roads, Village Core, Objectives)
	_paint_macro_zones(road_z, lane_x, outer_lane_x)

	# 3. Roads & Street Farmsteads (Buildings subsystem)
	_street(road_z, lane_x)
	_lane(road_z, lane_x)
	_outer_track(road_z, outer_lane_x)

	# 4. Landmarks & Objectives
	_kolkhoz(_flag_a)
	_khutir(_flag_b)

	# 5. Military Positions & Trenches (Military subsystem)
	_defences(road_z)

	# 6. Fields, Groves & Forest Borders (Vegetation subsystem)
	_fields_and_woods(road_z, lane_x, outer_lane_x)

	# 7. Balanced tactical mirror + natural organic asymmetry on eastern half
	_mirror_with_asymmetry(road_z)

	# 8. Central Village Square (Objective C)
	_square(road_z)

	# 9. Natural ravine across northern/southern approach (Terrain subsystem)
	var rav_y := -88.0 + rng_terr.randf_range(-14.0, 14.0)
	var ravine: Array = []
	var x := -HALF
	while x <= 0.01:
		ravine.append(Vector2(x, rav_y + rng_terr.randf_range(-11.0, 11.0)))
		x += 50.0
	var rav_full: Array = ravine.duplicate()
	for i in range(ravine.size() - 2, -1, -1):
		rav_full.append(Vector2(-ravine[i].x, ravine[i].y + rng_terr.randf_range(-4.0, 4.0)))

	return {
		"id": "ukr_village",
		"kind": "generated",
		"seed": seed_v,
		"name": "Vila Ucraniana (600 m, procedural)",
		"half": HALF,
		"ridge_x": RIDGE_X,
		"spawn_x": SPAWN_X,
		"lanes": [-115.0, road_z, 115.0],
		"ravine": rav_full,
		"fields": fields,
		"sunflowers": sunflowers,
		"orchards": orchards,
		"woods": woods,
		"roads": roads,
		"trenches": trenches,
		"farms": [],
		"flats": [[Vector2(0.0, road_z), 46.0]] + flats,
		"crater_x": Vector2(24.0, 245.0),
		"wrecks": [],
		"plan": plan,
		"zone_map": zmap,
		"flags": [
			["A", _flag_a],
			["B", _flag_b],
			["C", Vector2(0.0, road_z + 7.0)],
			["D", Vector2(-_flag_b.x, _flag_b.y)],
			["E", Vector2(-_flag_a.x, _flag_a.y)],
		],
	}


func _paint_macro_zones(road_z: float, lane_x: float, outer_lane_x: float) -> void:
	# Spawns (West & East)
	zmap.paint_rect(Rect2(-HALF, -160.0, 46.0, 320.0), ZoneMap.Zone.SPAWN, "Spawn Oeste")
	zmap.paint_rect(Rect2(HALF - 46.0, -160.0, 46.0, 320.0), ZoneMap.Zone.SPAWN, "Spawn Leste")
	# Tank & infantry movement corridors
	zmap.paint_rect(Rect2(-SPAWN_X, -121.0, SPAWN_X * 2.0, 12.0), ZoneMap.Zone.CORRIDOR, "Corredor Sul")
	zmap.paint_rect(Rect2(-SPAWN_X, 109.0, SPAWN_X * 2.0, 12.0), ZoneMap.Zone.CORRIDOR, "Corredor Norte")
	# Village core & periphery
	zmap.paint_circle(Vector2(0.0, road_z), 46.0, ZoneMap.Zone.VILLAGE_CORE, "Praca Central")
	zmap.paint_rect(Rect2(-178.0, road_z - 52.0, 356.0, 104.0), ZoneMap.Zone.PERIPHERY, "Periferia da Vila")
	# Main road & side roads
	zmap.paint_rect(Rect2(-HALF + 10.0, road_z - 3.5, (HALF - 10.0) * 2.0, 7.0), ZoneMap.Zone.ROAD, "Estrada Principal")
	zmap.paint_rect(Rect2(lane_x - 3.0, -172.0, 6.0, 344.0), ZoneMap.Zone.ROAD, "Rua Transversal O")
	zmap.paint_rect(Rect2(-lane_x - 3.0, -172.0, 6.0, 344.0), ZoneMap.Zone.ROAD, "Rua Transversal L")
	zmap.paint_rect(Rect2(outer_lane_x - 2.5, -175.0, 5.0, 185.0), ZoneMap.Zone.ROAD, "Estrada Kolkhoz O")
	zmap.paint_rect(Rect2(-outer_lane_x - 2.5, -175.0, 5.0, 185.0), ZoneMap.Zone.ROAD, "Estrada Kolkhoz L")
	# Objectives
	zmap.paint_circle(_flag_a, 24.0, ZoneMap.Zone.OBJECTIVE, "Obj A Kolkhoz")
	zmap.paint_circle(_flag_b, 22.0, ZoneMap.Zone.OBJECTIVE, "Obj B Khutir")
	zmap.paint_circle(Vector2(0.0, road_z + 7.0), 26.0, ZoneMap.Zone.OBJECTIVE, "Obj C Praca")
	zmap.paint_circle(Vector2(-_flag_b.x, _flag_b.y), 22.0, ZoneMap.Zone.OBJECTIVE, "Obj D Khutir")
	zmap.paint_circle(Vector2(-_flag_a.x, _flag_a.y), 24.0, ZoneMap.Zone.OBJECTIVE, "Obj E Kolkhoz")


# ---------------------------------------------------------------- street & farmsteads

func _street(road_z: float, lane_x: float) -> void:
	var rng := ws.sub("buildings")
	roads.append(Rect2(-HALF + 12.0, road_z - 3.2, (HALF - 12.0) * 2.0, 6.4))
	for s in [-1.0, 1.0]:
		var x1 := -20.5
		while x1 > -170.0:
			var pw := float(rng.randi_range(22, 29))
			var x0 := x1 - pw
			if x0 < lane_x + 5.0 and x1 > lane_x - 5.0:
				x1 = floorf(lane_x - 5.5)
				continue
			if x0 < -176.0:
				break
			_plot(x0, x1, road_z, s)
			x1 = x0


## One coherent rural property: house -> yard -> fence/gate -> granary/barn -> props -> orchard.
func _plot(x0: float, x1: float, road_z: float, s: float) -> void:
	var rng_b := ws.sub("buildings")
	var rng_p := ws.sub("props")
	var rng_v := ws.sub("vegetation")

	var depth := float(rng_b.randi_range(36, 46))
	var front := road_z + s * 6.0
	var back := road_z + s * (5.0 + depth)
	var plot_rect := Rect2(x0, minf(front, back), x1 - x0, absf(back - front))
	zmap.paint_rect(plot_rect, ZoneMap.Zone.FARMSTEAD, "Propriedade")

	var roll := rng_b.randf()
	var kind := "home" if roll < 0.72 else ("ruin" if roll < 0.88 else "empty")
	var hw := 11 if rng_b.randf() < 0.6 else 9
	var hcx := floorf((x0 + x1) * 0.5 + rng_b.randf_range(-2.2, 2.2))
	var hcz := road_z + s * float(rng_b.randi_range(12, 14))
	var door := "n" if s > 0.0 else "s"
	var gate_x := hcx + 0.5 + rng_b.randf_range(-3.0, 3.0)

	if kind != "empty":
		var hrect := Rect2(hcx - hw * 0.5, hcz - 3.5, hw, 7.0)
		zmap.reserve_rect(hrect, "building", 1.0)
		plan.append({"t": "khata", "c": Vector2(hcx, hcz), "w": hw, "d": 7, "door": door, "ruined": kind == "ruin"})
		flats.append([Vector2(hcx, hcz + s * 6.0), 14.0])

	# Fences with access gate facing road
	var fkind := "plank" if rng_p.randf() < 0.22 else "wattle"
	plan.append({"t": "fence", "a": Vector2(x0 + 0.5, front), "b": Vector2(x1 - 0.5, front), "kind": fkind,
		"gaps": [[gate_x - 1.7, gate_x + 1.7]] + ([[x0 + 1.0, x0 + 4.2]] if kind == "ruin" else [])})
	var side_gaps: Array = []
	if rng_p.randf() < 0.55:
		var gz := road_z + s * rng_p.randf_range(17.0, 28.0)
		side_gaps.append([minf(gz, gz + s * 3.2), maxf(gz, gz + s * 3.2)])
	plan.append({"t": "fence", "a": Vector2(x0, front + s * 0.5), "b": Vector2(x0, back), "kind": "wattle", "gaps": side_gaps})
	if x1 > -21.0:
		plan.append({"t": "fence", "a": Vector2(x1, front + s * 0.5), "b": Vector2(x1, back), "kind": "wattle", "gaps": []})
	if rng_p.randf() < 0.6:
		plan.append({"t": "fence", "a": Vector2(x0 + 0.5, back), "b": Vector2(x1 - 0.5, back), "kind": "wattle", "gaps": [[x0 + 6.0, x0 + 9.5]]})

	if kind == "empty":
		var er := Rect2(x0 + 2.0, minf(front + s * 3.0, back - s * 2.0), x1 - x0 - 4.0, absf(back - front) - 5.0)
		orchards.append(er)
		plan.append({"t": "trees", "rect": er, "kind": "cherry" if rng_v.randf() < 0.55 else "apple"})
		return

	# Yard behind house: granary (komora) + barn (khliv) + firewood (logpile) + haystacks + well/cart
	var yard_z := hcz + s * float(rng_b.randi_range(10, 12))
	if kind == "home":
		var kx := floorf(x0 + 4.5 + rng_b.randf_range(0.0, 2.0))
		plan.append({"t": "komora", "c": Vector2(kx, yard_z), "w": 5, "d": 5, "door": "s" if s < 0.0 else "n",
			"roof": "thatch" if rng_b.randf() < 0.4 else "plank"})
		var bx := floorf(x1 - 6.0 - rng_b.randf_range(0.0, 2.0))
		if bx - 4.0 > kx + 3.5:
			plan.append({"t": "khliv", "c": Vector2(bx, yard_z), "w": 7, "d": 5, "door": "s" if s < 0.0 else "n"})
		# Contextual firewood pile beside house or barn
		if rng_p.randf() < 0.78:
			plan.append({"t": "logpile", "c": Vector2(hcx + (hw * 0.5 + 2.2), hcz + s * 1.5), "along_x": false, "len": rng_p.randf_range(3.2, 4.8)})
		# Clustered haystacks (1-2) in back yard
		if rng_p.randf() < 0.88:
			plan.append({"t": "haystack", "c": Vector2(floorf((x0 + x1) * 0.5) + 0.5, yard_z + s * 6.0)})
		if rng_p.randf() < 0.55:
			plan.append({"t": "haystack", "c": Vector2(floorf((x0 + x1) * 0.5) + 3.8, yard_z + s * 7.2)})
		if rng_p.randf() < 0.52:
			plan.append({"t": "well", "c": Vector2(x1 - 3.5, front + s * 3.2)})
		if rng_p.randf() < 0.34:
			plan.append({"t": "cart", "c": Vector2(gate_x + 2.8, front + s * 2.8)})
	else:
		# Ruined yard still retains woodpile / abandoned cart / rubble context
		if rng_p.randf() < 0.6:
			plan.append({"t": "logpile", "c": Vector2(hcx + 5.5, hcz + s * 3.0), "along_x": true, "len": 3.5})
		if rng_p.randf() < 0.45:
			plan.append({"t": "cart", "c": Vector2(gate_x + 2.5, front + s * 3.0)})

	# Back orchard
	var oz0 := yard_z + s * 9.5
	if absf(back - road_z) - absf(oz0 - road_z) > 6.5:
		var r := Rect2(x0 + 1.5, minf(oz0, back - s * 1.5), x1 - x0 - 3.0, absf(back - s * 1.5 - oz0))
		orchards.append(r)
		plan.append({"t": "trees", "rect": r, "kind": "cherry" if rng_v.randf() < 0.55 else "apple"})


func _lane(road_z: float, lane_x: float) -> void:
	var rng_b := ws.sub("buildings")
	var rng_p := ws.sub("props")
	roads.append(Rect2(lane_x - 2.6, -168.0, 5.2, 336.0))
	# Three rural farmsteads along the northern side lane
	var z0 := road_z + 58.0
	for k in range(3):
		var pz := z0 + k * 24.0
		if pz + 22.0 > 142.0:
			break
		var hx := lane_x - 13.0
		var hz := floorf(pz + 8.5)
		zmap.paint_rect(Rect2(lane_x - 27.0, pz, 23.0, 21.0), ZoneMap.Zone.FARMSTEAD, "Sitio Lateral N")
		plan.append({"t": "khata", "c": Vector2(hx, hz), "w": 7, "d": 11, "door": "e", "ruined": rng_b.randf() < 0.22})
		flats.append([Vector2(hx, hz), 13.0])
		plan.append({"t": "fence", "a": Vector2(lane_x - 4.2, pz), "b": Vector2(lane_x - 4.2, pz + 20.5), "kind": "wattle", "gaps": [[hz - 1.6, hz + 1.6]]})
		plan.append({"t": "fence", "a": Vector2(lane_x - 26.0, floorf(pz) + 20.5), "b": Vector2(lane_x - 4.2, floorf(pz) + 20.5), "kind": "wattle", "gaps": []})
		plan.append({"t": "komora", "c": Vector2(lane_x - 21.5, floorf(pz + 4.5)), "w": 5, "d": 5, "door": "e", "roof": "plank"})
		plan.append({"t": "haystack", "c": Vector2(lane_x - 22.5, pz + 15.0)})
		if rng_p.randf() < 0.65:
			plan.append({"t": "logpile", "c": Vector2(hx - 2.0, hz + 7.0), "along_x": true, "len": 3.8})
		if k == 1:
			plan.append({"t": "well", "c": Vector2(lane_x - 7.0, pz + 16.5)})
	# Two peripheral farmsteads along the southern side lane (opposite side, organic village spread)
	for k in range(2):
		var pz := road_z - 76.0 - k * 26.0
		var hx := lane_x + 13.5
		var hz := floorf(pz + 9.0)
		zmap.paint_rect(Rect2(lane_x + 4.5, pz, 24.0, 22.0), ZoneMap.Zone.FARMSTEAD, "Sitio Lateral S")
		plan.append({"t": "khata", "c": Vector2(hx, hz), "w": 7, "d": 11, "door": "w", "ruined": rng_b.randf() < 0.2})
		flats.append([Vector2(hx, hz), 13.0])
		plan.append({"t": "fence", "a": Vector2(lane_x + 4.5, pz), "b": Vector2(lane_x + 4.5, pz + 21.0), "kind": "wattle", "gaps": [[hz - 1.6, hz + 1.6]]})
		plan.append({"t": "khliv", "c": Vector2(lane_x + 22.5, hz - 3.0), "w": 5, "d": 7, "door": "w"})
		plan.append({"t": "haystack", "c": Vector2(lane_x + 22.0, hz + 7.0)})
		plan.append({"t": "logpile", "c": Vector2(hx + 3.0, pz + 2.5), "along_x": true, "len": 3.5})
	# Poplars & roadside fences lining the southern approach
	plan.append({"t": "trees", "rect": Rect2(lane_x - 6.0, road_z - 64.0, 2.2, 50.0), "kind": "poplar"})
	plan.append({"t": "fence", "a": Vector2(lane_x + 4.0, road_z + 52.0), "b": Vector2(lane_x + 4.0, road_z + 118.0), "kind": "pole", "gaps": [[road_z + 78.0, road_z + 86.0]]})


func _outer_track(road_z: float, outer_x: float) -> void:
	var rng_b := ws.sub("buildings")
	# Connects main street to the kolkhoz (Flag A) and southern tank approach
	roads.append(Rect2(outer_x - 2.4, _flag_a.y - 6.0, 4.8, (road_z - _flag_a.y) + 10.0))
	# Roadside poplars and a peripheral farmstead cluster near the kolkhoz approach
	plan.append({"t": "trees", "rect": Rect2(outer_x + 3.6, road_z - 92.0, 2.4, 62.0), "kind": "poplar"})
	var fx := outer_x - 14.0
	var fz := road_z - 62.0
	zmap.paint_rect(Rect2(fx - 10.0, fz - 12.0, 22.0, 24.0), ZoneMap.Zone.FARMSTEAD, "Chacara Periferica")
	plan.append({"t": "khata", "c": Vector2(fx, fz), "w": 9, "d": 7, "door": "e", "ruined": rng_b.randf() < 0.25})
	plan.append({"t": "komora", "c": Vector2(fx - 7.0, fz - 9.0), "w": 5, "d": 5, "door": "s", "roof": "thatch"})
	plan.append({"t": "haystack", "c": Vector2(fx + 3.0, fz - 9.5)})
	plan.append({"t": "fence", "a": Vector2(outer_x - 4.0, fz - 12.0), "b": Vector2(outer_x - 4.0, fz + 12.0), "kind": "wattle", "gaps": [[fz - 2.0, fz + 2.0]]})
	flats.append([Vector2(fx, fz), 15.0])


func _kolkhoz(c: Vector2) -> void:
	var rng_p := ws.sub("props")
	plan.append({"t": "barn", "c": c + Vector2(-1.0, 10.0), "w": 25, "d": 9})
	plan.append({"t": "barn", "c": c + Vector2(1.0, -12.0), "w": 23, "d": 9})
	plan.append({"t": "komora", "c": c + Vector2(-20.0, 0.0), "w": 7, "d": 5, "door": "e", "roof": "plank"})
	plan.append({"t": "tractor", "c": c + Vector2(12.0, -1.0)})
	if rng_p.randf() < 0.75:
		plan.append({"t": "tractor", "c": c + Vector2(-10.0, -2.0)})
	plan.append({"t": "cart", "c": c + Vector2(6.0, 2.0)})
	for k in range(3):
		plan.append({"t": "haystack", "c": c + Vector2(-22.5 + k * 4.2, -18.5)})
	plan.append({"t": "well", "c": c + Vector2(-5.5, -0.5)})
	plan.append({"t": "fence", "a": c + Vector2(-26.5, 17.5), "b": c + Vector2(23.5, 17.5), "kind": "stone", "gaps": [[c.x - 3.5, c.x + 3.5]]})
	plan.append({"t": "fence", "a": c + Vector2(-26.5, 17.5), "b": c + Vector2(-26.5, -22.5), "kind": "stone", "gaps": [[c.y - 4.0, c.y + 3.0]]})
	flats.append([c, 32.0])


func _khutir(c: Vector2) -> void:
	plan.append({"t": "khata", "c": c + Vector2(0.0, -4.0), "w": 11, "d": 7, "door": "s", "ruined": false})
	plan.append({"t": "khliv", "c": c + Vector2(-10.0, 9.0), "w": 9, "d": 5, "door": "s"})
	plan.append({"t": "komora", "c": c + Vector2(9.0, 9.0), "w": 5, "d": 5, "door": "s", "roof": "thatch"})
	plan.append({"t": "well", "c": c + Vector2(6.5, -12.5)})
	plan.append({"t": "haystack", "c": c + Vector2(15.5, -2.5)})
	plan.append({"t": "haystack", "c": c + Vector2(-16.5, -7.5)})
	plan.append({"t": "fence", "a": c + Vector2(-18.5, -16.5), "b": c + Vector2(19.5, -16.5), "kind": "wattle", "gaps": [[c.x + 3.0, c.x + 7.5]]})
	plan.append({"t": "fence", "a": c + Vector2(-18.5, -16.5), "b": c + Vector2(-18.5, 15.5), "kind": "wattle", "gaps": []})
	plan.append({"t": "fence", "a": c + Vector2(19.5, -16.5), "b": c + Vector2(19.5, 15.5), "kind": "wattle", "gaps": [[c.y - 4.0, c.y]]})
	var orch := Rect2(c.x - 18.0, c.y + 16.5, 36.0, 18.0)
	orchards.append(orch)
	plan.append({"t": "trees", "rect": orch, "kind": "apple"})
	flats.append([c, 25.0])


# ---------------------------------------------------------------- military line

func _defences(road_z: float) -> void:
	var rng := ws.sub("military")
	var tx := -RIDGE_X - 8.0 + rng.randf_range(-5.0, 5.0)
	zmap.paint_rect(Rect2(tx - 10.0, road_z - 75.0, 26.0, 150.0), ZoneMap.Zone.MILITARY, "Linha Defensiva O")
	zmap.paint_rect(Rect2(-tx - 16.0, road_z - 75.0, 26.0, 150.0), ZoneMap.Zone.MILITARY, "Linha Defensiva L")

	var z := road_z - 68.0
	var pts: Array = []
	while z < road_z + 72.0:
		pts.append(Vector2(tx + (2.8 if pts.size() % 2 == 1 else 0.0), z))
		z += rng.randf_range(8.0, 11.5)
	for i in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		if absf(a.y - road_z) < 8.5 or absf(b.y - road_z) < 8.5:
			continue  # main road stays open for tanks
		trenches.append([a, b])
		zmap.paint_segment(a, b, 4.0, ZoneMap.Zone.TRENCH, "Trincheira")

	plan.append({"t": "nest", "c": Vector2(floorf(tx) + 3.5, road_z - 58.5), "facing": 1.0})
	plan.append({"t": "nest", "c": Vector2(floorf(tx) + 3.5, road_z + 60.5), "facing": 1.0})
	plan.append({"t": "bunker", "c": Vector2(floorf(tx) - 3.5, road_z + float(rng.randi_range(18, 30))), "facing": 1.0})
	plan.append({"t": "bunker", "c": Vector2(floorf(tx) - 3.5, road_z - float(rng.randi_range(22, 34))), "facing": 1.0})

	var wx := floorf(tx) + 14.5
	var wz := road_z - 62.0
	while wz < road_z + 64.0:
		var l := rng.randf_range(10.0, 16.0)
		if absf(wz - road_z) > 10.0 and absf(wz + l - road_z) > 10.0 and not (wz < road_z and wz + l > road_z):
			plan.append({"t": "wire", "a": Vector2(wx, wz), "b": Vector2(wx, wz + l)})
		wz += l + rng.randf_range(5.0, 9.0)

	# Roadblock hedgehogs (leaving a narrow bypass on one edge)
	plan.append({"t": "hedgehogs", "pts": [
		Vector2(tx + 19.0, road_z - 3.0),
		Vector2(tx + 18.0, road_z + 0.5),
		Vector2(tx + 19.0, road_z + 3.5),
	]})
	# Forward sandbag firing positions at village edge & flank approaches
	for k in range(5):
		var sz := road_z + (10.0 + rng.randf_range(0.0, 38.0)) * (1.0 if k % 2 == 0 else -1.0)
		var sx := -176.5 if k < 3 else -125.5
		plan.append({"t": "sandbags", "a": Vector2(sx, floorf(sz)), "b": Vector2(sx, floorf(sz) + 6.5)})
	# Secondary flank trench & sandbags guarding Kolkhoz and Khutir approaches
	var ka := _flag_a + Vector2(28.0, -14.0)
	var kb := _flag_a + Vector2(30.0, 12.0)
	trenches.append([ka, kb])
	zmap.paint_segment(ka, kb, 3.8, ZoneMap.Zone.TRENCH, "Trincheira Kolkhoz")
	plan.append({"t": "sandbags", "a": _flag_b + Vector2(22.0, -8.0), "b": _flag_b + Vector2(22.0, 8.0)})
	plan.append({"t": "wire", "a": _flag_a + Vector2(35.0, -16.0), "b": _flag_a + Vector2(35.0, 14.0)})


# ---------------------------------------------------------------- fields, groves & forest borders

func _fields_and_woods(road_z: float, lane_x: float, outer_lane_x: float) -> void:
	var rng := ws.sub("vegetation")
	var rng_p := ws.sub("props")
	# Agricultural fields & sunflower plots scaled for 600m rural expanse
	var field_specs := [
		Rect2(-255.0 + rng.randf_range(0.0, 10.0), road_z + 62.0 + rng.randf_range(0.0, 10.0), 72.0, 78.0),
		Rect2(lane_x + 10.0, -256.0 + rng.randf_range(0.0, 12.0), 70.0, 62.0),
		Rect2(-78.0, road_z + 128.0 + rng.randf_range(0.0, 10.0), 62.0, 60.0),
		Rect2(lane_x + 10.0, road_z + 64.0, 48.0, 52.0),
		Rect2(-276.0, -252.0, 60.0, 58.0),
		Rect2(outer_lane_x + 10.0, -138.0, 58.0, 48.0),
		Rect2(-248.0, road_z - 102.0, 52.0, 46.0),
		Rect2(-74.0, -192.0, 56.0, 48.0),
	]
	for r in field_specs:
		zmap.paint_rect(r, ZoneMap.Zone.FIELD, "Campo Agricola")
		if rng.randf() < 0.45:
			sunflowers.append(r)
		else:
			fields.append(r)
		# Contextual field border: pole fence + haystack + hedgerow trees along one edge
		if rng_p.randf() < 0.65:
			plan.append({"t": "fence", "a": Vector2(r.position.x, r.position.y - 1.2), "b": Vector2(r.end.x, r.position.y - 1.2), "kind": "pole",
				"gaps": [[r.position.x + r.size.x * 0.4, r.position.x + r.size.x * 0.6]]})
		if rng_p.randf() < 0.55:
			plan.append({"t": "haystack", "c": Vector2(r.end.x - 4.0, r.end.y + 3.5)})

	# Organic multi-cluster groves & forest edges (staggered overlapping rects so borders aren't rigid lines)
	var grove_centers := [
		Vector2(-248.0, 224.0),
		Vector2(-92.0, 238.0),
		Vector2(-115.0, -264.0),
		Vector2(-268.0, -52.0),
		Vector2(-46.0, -225.0),
		Vector2(-225.0, 152.0),
		Vector2(-235.0, -185.0),
		Vector2(-32.0, 244.0),
	]
	for gc in grove_centers:
		var clusters := rng.randi_range(2, 4)
		for _c_idx in range(clusters):
			var ox := rng.randf_range(-18.0, 18.0)
			var oz := rng.randf_range(-16.0, 16.0)
			var w := rng.randf_range(28.0, 50.0)
			var d := rng.randf_range(24.0, 46.0)
			var wr := Rect2(
				clampf(gc.x + ox - w * 0.5, -HALF + 6.0, -18.0),
				clampf(gc.y + oz - d * 0.5, -HALF + 6.0, HALF - d - 6.0),
				w, d
			)
			# Keep spawns, objectives, and tank corridors free of dense woods
			if wr.intersects(Rect2(-SPAWN_X - 18.0, -135.0, 46.0, 270.0)):
				zmap.record_rejection(wr.get_center(), "wood", "near spawn")
				continue
			if wr.intersects(Rect2(_flag_a.x - 28.0, _flag_a.y - 28.0, 56.0, 56.0)) or wr.intersects(Rect2(_flag_b.x - 26.0, _flag_b.y - 26.0, 52.0, 52.0)):
				zmap.record_rejection(wr.get_center(), "wood", "near objective")
				continue
			woods.append(wr)
			zmap.paint_rect(wr, ZoneMap.Zone.FOREST if w > 38.0 else ZoneMap.Zone.GROVE, "Bosque")


# ---------------------------------------------------------------- square

func _square(road_z: float) -> void:
	plan.append({"t": "church", "c": Vector2(0.0, road_z - 25.0), "door": "s"})
	plan.append({"t": "fence", "a": Vector2(-13.5, road_z - 33.5), "b": Vector2(13.5, road_z - 33.5), "kind": "wattle", "gaps": []})
	plan.append({"t": "khata", "c": Vector2(0.0, road_z + 22.0), "w": 13, "d": 9, "door": "n", "ruined": false})
	plan.append({"t": "well", "c": Vector2(9.5, road_z + 9.0)})
	plan.append({"t": "trees", "rect": Rect2(-14.0, road_z - 17.0, 4.0, 10.0), "kind": "poplar"})
	plan.append({"t": "trees", "rect": Rect2(10.0, road_z - 17.0, 4.0, 10.0), "kind": "poplar"})
	flats.append([Vector2(0.0, road_z - 25.0), 17.0])
	flats.append([Vector2(0.0, road_z + 22.0), 15.0])


# ---------------------------------------------------------------- balanced mirror + organic asymmetry

func _mirror_with_asymmetry(road_z: float) -> void:
	var rng_dec := ws.sub("decoration")
	var extra: Array = []
	for e in plan:
		var m := _mirror(e)
		# Subtle organic asymmetry on non-structural details (ruined state, haystack/cart jitter)
		var t := String(m.get("t", ""))
		if t == "khata" and rng_dec.randf() < 0.14:
			m["ruined"] = not bool(m.get("ruined", false))
		elif (t == "haystack" or t == "cart") and m.has("c"):
			m["c"] = (m["c"] as Vector2) + Vector2(rng_dec.randf_range(-1.2, 1.2), rng_dec.randf_range(-1.2, 1.2))
		extra.append(m)
	plan += extra

	flats += flats.map(func(f): return [Vector2(-f[0].x, f[0].y), f[1]])
	fields += fields.map(_mirror_rect)
	sunflowers += sunflowers.map(_mirror_rect)
	orchards += orchards.map(_mirror_rect)
	woods += woods.map(func(r: Rect2) -> Rect2:
		var mr := _mirror_rect(r)
		mr.position.y = clampf(mr.position.y + rng_dec.randf_range(-6.0, 6.0), -HALF + 6.0, HALF - mr.size.y - 6.0)
		zmap.paint_rect(mr, ZoneMap.Zone.GROVE, "Bosque Leste")
		return mr
	)
	roads += roads.filter(func(r): return r.position.x + r.size.x < 0.0).map(_mirror_rect)
	trenches += trenches.map(func(t):
		var a := Vector2(-t[0].x, t[0].y)
		var b := Vector2(-t[1].x, t[1].y)
		zmap.paint_segment(a, b, 4.0, ZoneMap.Zone.TRENCH, "Trincheira L")
		return [a, b]
	)
	# Isolated decorative trees / small groves outside main forests (contextual Eastern Front look)
	for k in range(18):
		var side := -1.0 if k % 2 == 0 else 1.0
		var gx := side * rng_dec.randf_range(42.0, 240.0)
		var gz := rng_dec.randf_range(-255.0, 255.0)
		if absf(gz - road_z) < 48.0 or absf(gz - 115.0) < 16.0 or absf(gz + 115.0) < 16.0:
			continue
		if zmap.zone_at(gx, gz) == ZoneMap.Zone.OPEN:
			var r := Rect2(gx - 7.0, gz - 6.0, 14.0, 12.0)
			plan.append({"t": "trees", "rect": r, "kind": "poplar" if rng_dec.randf() < 0.45 else ("cherry" if rng_dec.randf() < 0.7 else "apple")})
			zmap.paint_rect(r, ZoneMap.Zone.GROVE, "Arvores Isoladas")


func _mirror_rect(r: Rect2) -> Rect2:
	return Rect2(-r.end.x, r.position.y, r.size.x, r.size.y)


func _mirror(e: Dictionary) -> Dictionary:
	var m := e.duplicate(true)
	for k in ["c", "a", "b"]:
		if m.has(k):
			var v: Vector2 = m[k]
			m[k] = Vector2(-v.x, v.y)
	if m.has("rect"):
		m["rect"] = _mirror_rect(m["rect"])
	if m.has("pts"):
		m["pts"] = m["pts"].map(func(p): return Vector2(-p.x, p.y))
	if m.has("door"):
		m["door"] = {"e": "w", "w": "e"}.get(m["door"], m["door"])
	if m.has("facing"):
		m["facing"] = -float(m["facing"])
	if m.has("gaps") and absf((m["a"] as Vector2).x - (m["b"] as Vector2).x) > 0.5:
		m["gaps"] = m["gaps"].map(func(g): return [-g[1], -g[0]])
	return m
