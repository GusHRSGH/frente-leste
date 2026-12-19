class_name SmallTownGen
extends RefCounted
## Eastern Front 1941 rural market town (600 x 600 m, deterministic by master seed).
## Features a central town square with church & civic hall, denser urban/suburban blocks
## along two parallel streets and cross-avenues, industrial kolkhoz/depot yards on the
## flanks, defensive barricades, and surrounding fields/groves.
## Fully compatible with Terrain, UkrBuild, ZoneMap, WorldSeed and MapValidator.

const HALF := 300.0
const RIDGE_X := 205.0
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


static func make(seed_v: int) -> Dictionary:
	return MapValidator.generate_validated(seed_v, func(s: int) -> Dictionary:
		var g := SmallTownGen.new()
		return g._make(s)
	)


func _make(seed_v: int) -> Dictionary:
	ws = WorldSeed.new(seed_v)
	zmap = ZoneMap.new(HALF)

	var rng_r := ws.sub("roads")
	var rng_z := ws.sub("zones")
	var rng_t := ws.sub("terrain")

	var main_z := float(rng_r.randi_range(-8, 8))
	var north_z := main_z + 74.0
	var south_z := main_z - 74.0
	var ave1_x := -float(rng_r.randi_range(62, 78)) - 0.5
	var ave2_x := -float(rng_r.randi_range(148, 170)) - 0.5

	var flag_a := Vector2(ave2_x - 16.0, south_z - 52.0 + rng_z.randf_range(-10.0, 10.0))
	var flag_b := Vector2(ave1_x - 36.0, north_z + 56.0 + rng_z.randf_range(-10.0, 10.0))

	# Zones
	zmap.paint_rect(Rect2(-HALF, -170.0, 48.0, 340.0), ZoneMap.Zone.SPAWN, "Spawn Oeste")
	zmap.paint_rect(Rect2(HALF - 48.0, -170.0, 48.0, 340.0), ZoneMap.Zone.SPAWN, "Spawn Leste")
	zmap.paint_rect(Rect2(-SPAWN_X, south_z - 5.0, SPAWN_X * 2.0, 10.0), ZoneMap.Zone.CORRIDOR, "Avenida Sul")
	zmap.paint_rect(Rect2(-SPAWN_X, north_z - 5.0, SPAWN_X * 2.0, 10.0), ZoneMap.Zone.CORRIDOR, "Avenida Norte")
	zmap.paint_circle(Vector2(0.0, main_z), 58.0, ZoneMap.Zone.VILLAGE_CORE, "Centro Urbano")
	zmap.paint_rect(Rect2(-185.0, main_z - 105.0, 370.0, 210.0), ZoneMap.Zone.PERIPHERY, "Bairro Residencial")

	# Road grid (main boulevard + north/south avenues + 2 cross streets per side)
	roads.append(Rect2(-HALF + 12.0, main_z - 3.6, (HALF - 12.0) * 2.0, 7.2))
	roads.append(Rect2(-210.0, north_z - 2.8, 420.0, 5.6))
	roads.append(Rect2(-210.0, south_z - 2.8, 420.0, 5.6))
	roads.append(Rect2(ave1_x - 2.8, -170.0, 5.6, 340.0))
	roads.append(Rect2(ave2_x - 2.6, -155.0, 5.2, 310.0))
	for r in roads:
		zmap.paint_rect(r, ZoneMap.Zone.ROAD, "Rua Urbana")

	# Town blocks along main boulevard and side avenues
	_town_blocks(main_z, north_z, south_z, ave1_x, ave2_x)
	_depot_yard(flag_a)
	_north_quarter(flag_b)
	_defences(main_z, ave2_x)
	_outskirts(main_z)
	_mirror_with_asymmetry()
	_central_square(main_z)

	# Objectives
	zmap.paint_circle(flag_a, 24.0, ZoneMap.Zone.OBJECTIVE, "Obj A Deposito")
	zmap.paint_circle(flag_b, 24.0, ZoneMap.Zone.OBJECTIVE, "Obj B Bairro Norte")
	zmap.paint_circle(Vector2(0.0, main_z + 6.0), 26.0, ZoneMap.Zone.OBJECTIVE, "Obj C Praca")
	zmap.paint_circle(Vector2(-flag_b.x, flag_b.y), 24.0, ZoneMap.Zone.OBJECTIVE, "Obj D Bairro Norte")
	zmap.paint_circle(Vector2(-flag_a.x, flag_a.y), 24.0, ZoneMap.Zone.OBJECTIVE, "Obj E Deposito")

	# Gentle drainage gully far south
	var rav: Array = []
	var rx := -HALF
	while rx <= 0.01:
		rav.append(Vector2(rx, -215.0 + rng_t.randf_range(-10.0, 10.0)))
		rx += 60.0
	var rav_full: Array = rav.duplicate()
	for i in range(rav.size() - 2, -1, -1):
		rav_full.append(Vector2(-rav[i].x, rav[i].y))

	return {
		"id": "small_town",
		"kind": "generated",
		"seed": seed_v,
		"name": "Cidade Pequena (600 m, procedural)",
		"half": HALF,
		"ridge_x": RIDGE_X,
		"spawn_x": SPAWN_X,
		"lanes": [south_z, main_z, north_z],
		"ravine": rav_full,
		"ravine_depth": 2.6,
		"fields": fields,
		"sunflowers": sunflowers,
		"orchards": orchards,
		"woods": woods,
		"roads": roads,
		"trenches": trenches,
		"farms": [],
		"flats": [[Vector2(0.0, main_z), 65.0]] + flats,
		"crater_x": Vector2(20.0, 235.0),
		"wrecks": [],
		"plan": plan,
		"zone_map": zmap,
		"flags": [
			["A", flag_a],
			["B", flag_b],
			["C", Vector2(0.0, main_z + 6.0)],
			["D", Vector2(-flag_b.x, flag_b.y)],
			["E", Vector2(-flag_a.x, flag_a.y)],
		],
	}


func _town_blocks(main_z: float, north_z: float, south_z: float, ave1_x: float, ave2_x: float) -> void:
	var rng_b := ws.sub("buildings")
	var rng_p := ws.sub("props")
	# Row houses / town khatas between center (-26) and ave2_x on both sides of main_z
	for s: float in [-1.0, 1.0]:
		var x1 := -26.0
		while x1 > ave2_x + 8.0:
			var pw := float(rng_b.randi_range(19, 24))
			var x0 := x1 - pw
			if x0 < ave1_x + 5.5 and x1 > ave1_x - 5.5:
				x1 = floorf(ave1_x - 6.0)
				continue
			if x0 < ave2_x + 6.0:
				break
			var cx := floorf((x0 + x1) * 0.5)
			var cz := main_z + s * 13.0
			var door := "n" if s > 0.0 else "s"
			var ruined := rng_b.randf() < 0.25
			zmap.paint_rect(Rect2(x0, minf(main_z + s * 5.0, main_z + s * 36.0), pw, 31.0), ZoneMap.Zone.FARMSTEAD, "Quarteirao")
			plan.append({"t": "khata", "c": Vector2(cx, cz), "w": 11, "d": 7, "door": door, "ruined": ruined})
			flats.append([Vector2(cx, cz), 13.0])
			plan.append({"t": "fence", "a": Vector2(x0 + 0.5, main_z + s * 6.0), "b": Vector2(x1 - 0.5, main_z + s * 6.0),
				"kind": "plank" if rng_p.randf() < 0.55 else "stone", "gaps": [[cx - 1.8, cx + 1.8]]})
			if not ruined and rng_b.randf() < 0.78:
				plan.append({"t": "komora", "c": Vector2(cx - 4.0, cz + s * 11.0), "w": 5, "d": 5, "door": door, "roof": "plank"})
			if not ruined and rng_b.randf() < 0.55:
				plan.append({"t": "khliv", "c": Vector2(cx + 4.5, cz + s * 11.5), "w": 7, "d": 5, "door": door})
			if rng_p.randf() < 0.72:
				plan.append({"t": "logpile", "c": Vector2(cx + 6.2, cz + s * 1.5), "along_x": false, "len": 3.8})
			if rng_p.randf() < 0.45:
				plan.append({"t": "well", "c": Vector2(cx + 5.0, cz + s * 8.0)})
			if rng_p.randf() < 0.35:
				plan.append({"t": "cart", "c": Vector2(cx - 5.0, main_z + s * 8.5)})
			var or_r := Rect2(x0 + 1.5, minf(cz + s * 16.5, cz + s * 24.5), pw - 3.0, 8.0)
			orchards.append(or_r)
			plan.append({"t": "trees", "rect": or_r, "kind": "cherry" if rng_p.randf() < 0.5 else "apple"})
			x1 = x0 - 1.5
	# Secondary row facing north_z and south_z (full suburban yards with fences, barns, firewood, hay)
	for row_z: float in [north_z, south_z]:
		var s: float = 1.0 if row_z > main_z else -1.0
		var x1 := -24.0
		while x1 > ave2_x + 10.0:
			var pw := float(rng_b.randi_range(20, 26))
			var x0 := x1 - pw
			if x0 < ave1_x + 5.5 and x1 > ave1_x - 5.5:
				x1 = floorf(ave1_x - 6.0)
				continue
			if x0 < ave2_x + 8.0:
				break
			var cx := floorf((x0 + x1) * 0.5)
			var cz := row_z + s * 13.0
			var door := "n" if s > 0.0 else "s"
			plan.append({"t": "khata", "c": Vector2(cx, cz), "w": 9, "d": 7, "door": door, "ruined": rng_b.randf() < 0.2})
			flats.append([Vector2(cx, cz), 12.0])
			plan.append({"t": "fence", "a": Vector2(x0 + 0.5, row_z + s * 6.0), "b": Vector2(x1 - 0.5, row_z + s * 6.0),
				"kind": "wattle", "gaps": [[cx - 1.8, cx + 1.8]]})
			if rng_b.randf() < 0.65:
				plan.append({"t": "komora", "c": Vector2(cx - 4.0, cz + s * 10.5), "w": 5, "d": 5, "door": door, "roof": "thatch"})
			if rng_p.randf() < 0.7:
				plan.append({"t": "haystack", "c": Vector2(cx + 4.5, cz + s * 9.5)})
			if rng_p.randf() < 0.6:
				plan.append({"t": "logpile", "c": Vector2(cx + 5.5, cz + s * 1.5), "along_x": false, "len": 3.5})
			x1 = x0 - 2.0
	# Corner sandbag barricades along avenues
	plan.append({"t": "sandbags", "a": Vector2(ave1_x + 5.0, main_z + 7.5), "b": Vector2(ave1_x + 12.0, main_z + 7.5)})
	plan.append({"t": "sandbags", "a": Vector2(ave1_x - 12.0, main_z - 7.5), "b": Vector2(ave1_x - 5.0, main_z - 7.5)})


func _depot_yard(c: Vector2) -> void:
	plan.append({"t": "barn", "c": c + Vector2(0.0, 11.0), "w": 24, "d": 9})
	plan.append({"t": "barn", "c": c + Vector2(0.0, -12.0), "w": 22, "d": 9})
	plan.append({"t": "tractor", "c": c + Vector2(10.0, 0.0)})
	plan.append({"t": "cart", "c": c + Vector2(-9.0, 1.0)})
	plan.append({"t": "fence", "a": c + Vector2(-20.0, 18.0), "b": c + Vector2(20.0, 18.0), "kind": "stone", "gaps": [[c.x - 4.0, c.x + 4.0]]})
	flats.append([c, 30.0])


func _north_quarter(c: Vector2) -> void:
	plan.append({"t": "khata", "c": c + Vector2(-10.0, -5.0), "w": 11, "d": 7, "door": "s", "ruined": false})
	plan.append({"t": "khliv", "c": c + Vector2(10.0, 6.0), "w": 9, "d": 5, "door": "n"})
	plan.append({"t": "well", "c": c + Vector2(0.0, 0.0)})
	plan.append({"t": "sandbags", "a": c + Vector2(-6.0, 10.0), "b": c + Vector2(6.0, 10.0)})
	flats.append([c, 26.0])


func _defences(main_z: float, ave2_x: float) -> void:
	var rng := ws.sub("military")
	var tx := ave2_x - 24.0
	zmap.paint_rect(Rect2(tx - 10.0, main_z - 65.0, 22.0, 130.0), ZoneMap.Zone.MILITARY, "Defesa Urbana O")
	zmap.paint_rect(Rect2(-tx - 12.0, main_z - 65.0, 22.0, 130.0), ZoneMap.Zone.MILITARY, "Defesa Urbana L")
	for sz in [-48.0, 48.0]:
		var a := Vector2(tx, main_z + sz - 18.0)
		var b := Vector2(tx + 3.0, main_z + sz + 18.0)
		trenches.append([a, b])
		zmap.paint_segment(a, b, 3.8, ZoneMap.Zone.TRENCH, "Trincheira")
	plan.append({"t": "bunker", "c": Vector2(tx - 4.0, main_z + 22.0), "facing": 1.0})
	plan.append({"t": "nest", "c": Vector2(tx + 4.0, main_z - 22.0), "facing": 1.0})
	plan.append({"t": "hedgehogs", "pts": [Vector2(tx + 14.0, main_z - 3.0), Vector2(tx + 13.0, main_z + 0.5), Vector2(tx + 14.0, main_z + 3.5)]})
	plan.append({"t": "wire", "a": Vector2(tx + 11.0, main_z + 12.0), "b": Vector2(tx + 11.0, main_z + 34.0)})
	if rng.randf() < 0.8:
		plan.append({"t": "wire", "a": Vector2(tx + 11.0, main_z - 34.0), "b": Vector2(tx + 11.0, main_z - 12.0)})


func _outskirts(main_z: float) -> void:
	var rng := ws.sub("vegetation")
	var fspecs := [
		Rect2(-260.0, main_z + 115.0, 78.0, 74.0),
		Rect2(-260.0, main_z - 188.0, 78.0, 72.0),
		Rect2(-125.0, main_z + 185.0, 86.0, 62.0),
		Rect2(-125.0, main_z - 248.0, 86.0, 60.0),
		Rect2(-255.0, main_z - 36.0, 56.0, 68.0),
	]
	for r in fspecs:
		zmap.paint_rect(r, ZoneMap.Zone.FIELD, "Campo Periferico")
		if rng.randf() < 0.5:
			fields.append(r)
		else:
			sunflowers.append(r)
	for gc in [Vector2(-240.0, 235.0), Vector2(-115.0, -250.0), Vector2(-245.0, -235.0), Vector2(-42.0, 238.0), Vector2(-235.0, 140.0)]:
		for _c in range(2):
			var wr := Rect2(gc.x + rng.randf_range(-16.0, 16.0) - 24.0, gc.y + rng.randf_range(-14.0, 14.0) - 20.0, rng.randf_range(34.0, 52.0), rng.randf_range(28.0, 44.0))
			woods.append(wr)
			zmap.paint_rect(wr, ZoneMap.Zone.GROVE, "Bosque")


func _central_square(main_z: float) -> void:
	plan.append({"t": "church", "c": Vector2(0.0, main_z - 26.0), "door": "s"})
	plan.append({"t": "khata", "c": Vector2(0.0, main_z + 24.0), "w": 15, "d": 9, "door": "n", "ruined": false})
	plan.append({"t": "well", "c": Vector2(10.0, main_z + 8.0)})
	plan.append({"t": "trees", "rect": Rect2(-15.0, main_z - 18.0, 4.0, 10.0), "kind": "poplar"})
	plan.append({"t": "trees", "rect": Rect2(11.0, main_z - 18.0, 4.0, 10.0), "kind": "poplar"})


func _mirror_with_asymmetry() -> void:
	var rng_d := ws.sub("decoration")
	var extra: Array = []
	for e in plan:
		var m := _mirror(e)
		if String(m.get("t", "")) == "khata" and rng_d.randf() < 0.16:
			m["ruined"] = not bool(m.get("ruined", false))
		extra.append(m)
	plan += extra
	flats += flats.map(func(f): return [Vector2(-f[0].x, f[0].y), f[1]])
	fields += fields.map(_mirror_rect)
	sunflowers += sunflowers.map(_mirror_rect)
	orchards += orchards.map(_mirror_rect)
	woods += woods.map(_mirror_rect)
	roads += roads.filter(func(r): return r.position.x + r.size.x < 0.0).map(_mirror_rect)
	trenches += trenches.map(func(t): return [Vector2(-t[0].x, t[0].y), Vector2(-t[1].x, t[1].y)])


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
