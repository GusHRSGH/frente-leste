class_name RiverCrossingGen
extends RefCounted
## Eastern Front 1941 river-valley crossing (640 x 640 m, deterministic by master seed).
## A broad valley & brook/marshland separates West and East banks with 3 fortified
## crossings (center road + north/south ford tracks), riverside farmsteads, ridge
## trenches, and open tank approaches. Fully compatible with Terrain, UkrBuild,
## ZoneMap, WorldSeed and MapValidator.

const HALF := 320.0
const RIDGE_X := 210.0
const SPAWN_X := 292.0

var ws: WorldSeed
var zmap: ZoneMap
var plan: Array = []
var flats: Array = []
var fields: Array = []
var sunflowers: Array = []
var orchards: Array = []
var woods: Array = []
var swamps: Array = []
var trenches: Array = []
var roads: Array = []


static func make(seed_v: int) -> Dictionary:
	return MapValidator.generate_validated(seed_v, func(s: int) -> Dictionary:
		var g := RiverCrossingGen.new()
		return g._make(s)
	)


func _make(seed_v: int) -> Dictionary:
	ws = WorldSeed.new(seed_v)
	zmap = ZoneMap.new(HALF)

	var rng_r := ws.sub("roads")
	var rng_z := ws.sub("zones")
	var rng_t := ws.sub("terrain")

	var main_z := float(rng_r.randi_range(-10, 10))
	var north_ford_z := 132.0 + rng_r.randf_range(-14.0, 14.0)
	var south_ford_z := -132.0 + rng_r.randf_range(-14.0, 14.0)

	var flag_a := Vector2(-135.0 + rng_z.randf_range(-14.0, 14.0), south_ford_z)
	var flag_b := Vector2(-135.0 + rng_z.randf_range(-14.0, 14.0), north_ford_z)

	# Zones
	zmap.paint_rect(Rect2(-HALF, -180.0, 48.0, 360.0), ZoneMap.Zone.SPAWN, "Spawn Oeste")
	zmap.paint_rect(Rect2(HALF - 48.0, -180.0, 48.0, 360.0), ZoneMap.Zone.SPAWN, "Spawn Leste")
	zmap.paint_rect(Rect2(-SPAWN_X, north_ford_z - 6.0, SPAWN_X * 2.0, 12.0), ZoneMap.Zone.CORRIDOR, "Vau Norte")
	zmap.paint_rect(Rect2(-SPAWN_X, south_ford_z - 6.0, SPAWN_X * 2.0, 12.0), ZoneMap.Zone.CORRIDOR, "Vau Sul")

	# Central marshy valley pockets between the 3 crossings
	for sy in [-68.0, 68.0]:
		var sc := Vector2(rng_t.randf_range(-12.0, 12.0), main_z + sy)
		swamps.append([sc, 26.0])
		zmap.paint_circle(sc, 26.0, ZoneMap.Zone.SWAMP, "Varzea do Rio")

	# 3 crossing roads + riverbank lateral road
	roads.append(Rect2(-HALF + 14.0, main_z - 3.6, (HALF - 14.0) * 2.0, 7.2))
	roads.append(Rect2(-HALF + 20.0, north_ford_z - 2.8, (HALF - 20.0) * 2.0, 5.6))
	roads.append(Rect2(-HALF + 20.0, south_ford_z - 2.8, (HALF - 20.0) * 2.0, 5.6))
	roads.append(Rect2(-138.0, south_ford_z, 5.2, north_ford_z - south_ford_z))
	for r in roads:
		zmap.paint_rect(r, ZoneMap.Zone.ROAD, "Estrada da Travessia")

	# Riverside hamlets & bridgehead defenses on western bank
	_bridgehead_hamlet(main_z)
	_flank_hamlet(flag_a, "s")
	_flank_hamlet(flag_b, "n")
	_bank_defences(main_z, north_ford_z, south_ford_z)
	_valley_fields_and_woods(main_z)
	_mirror_with_asymmetry()

	# Central bridgehead checkpoint
	plan.append({"t": "sandbags", "a": Vector2(-14.0, main_z + 6.0), "b": Vector2(-6.0, main_z + 6.0)})
	plan.append({"t": "sandbags", "a": Vector2(6.0, main_z - 6.0), "b": Vector2(14.0, main_z - 6.0)})
	flats.append([Vector2(0.0, main_z), 36.0])

	zmap.paint_circle(flag_a, 22.0, ZoneMap.Zone.OBJECTIVE, "Obj A Vau Sul")
	zmap.paint_circle(flag_b, 22.0, ZoneMap.Zone.OBJECTIVE, "Obj B Vau Norte")
	zmap.paint_circle(Vector2(0.0, main_z), 26.0, ZoneMap.Zone.OBJECTIVE, "Obj C Ponte Central")
	zmap.paint_circle(Vector2(-flag_b.x, flag_b.y), 22.0, ZoneMap.Zone.OBJECTIVE, "Obj D Vau Norte")
	zmap.paint_circle(Vector2(-flag_a.x, flag_a.y), 22.0, ZoneMap.Zone.OBJECTIVE, "Obj E Vau Sul")

	# Valley brook running across the northern approaches
	var rav: Array = []
	var rx := -HALF
	while rx <= 0.01:
		rav.append(Vector2(rx, -225.0 + rng_t.randf_range(-12.0, 12.0)))
		rx += 64.0
	var rav_full: Array = rav.duplicate()
	for i in range(rav.size() - 2, -1, -1):
		rav_full.append(Vector2(-rav[i].x, rav[i].y))

	return {
		"id": "river_crossing",
		"kind": "generated",
		"brook": true,
		"seed": seed_v,
		"name": "Travessia do Rio (640 m, procedural)",
		"half": HALF,
		"ridge_x": RIDGE_X,
		"spawn_x": SPAWN_X,
		"lanes": [south_ford_z, main_z, north_ford_z],
		"ravine": rav_full,
		"ravine_depth": 3.0,
		"fields": fields,
		"sunflowers": sunflowers,
		"orchards": orchards,
		"woods": woods,
		"swamps": swamps,
		"roads": roads,
		"trenches": trenches,
		"farms": [],
		"flats": [[Vector2(0.0, main_z), 42.0]] + flats,
		"crater_x": Vector2(20.0, 260.0),
		"wrecks": [],
		"plan": plan,
		"zone_map": zmap,
		"flags": [
			["A", flag_a],
			["B", flag_b],
			["C", Vector2(0.0, main_z)],
			["D", Vector2(-flag_b.x, flag_b.y)],
			["E", Vector2(-flag_a.x, flag_a.y)],
		],
	}


func _bridgehead_hamlet(main_z: float) -> void:
	var rng_b := ws.sub("buildings")
	var rng_p := ws.sub("props")
	zmap.paint_rect(Rect2(-148.0, main_z - 52.0, 108.0, 104.0), ZoneMap.Zone.FARMSTEAD, "Cabeca de Ponte O")
	for s: float in [-1.0, 1.0]:
		for k in range(4):
			var cx := -56.0 - k * 23.0
			var cz := main_z + s * 14.0
			var door := "n" if s > 0.0 else "s"
			plan.append({"t": "khata", "c": Vector2(cx, cz), "w": 11, "d": 7, "door": door, "ruined": rng_b.randf() < 0.28})
			flats.append([Vector2(cx, cz), 13.0])
			plan.append({"t": "fence", "a": Vector2(cx - 10.5, main_z + s * 6.5), "b": Vector2(cx + 10.5, main_z + s * 6.5),
				"kind": "wattle", "gaps": [[cx - 1.8, cx + 1.8]]})
			if rng_b.randf() < 0.72:
				plan.append({"t": "komora", "c": Vector2(cx - 3.5, cz + s * 11.0), "w": 5, "d": 5, "door": door, "roof": "thatch"})
			if rng_b.randf() < 0.45:
				plan.append({"t": "khliv", "c": Vector2(cx + 5.0, cz + s * 11.5), "w": 7, "d": 5, "door": door})
			if rng_p.randf() < 0.7:
				plan.append({"t": "logpile", "c": Vector2(cx + 6.5, cz + s * 1.5), "along_x": false, "len": 3.8})
			if rng_p.randf() < 0.65:
				plan.append({"t": "haystack", "c": Vector2(cx + 5.5, cz + s * 16.5)})
			if rng_p.randf() < 0.35:
				plan.append({"t": "cart", "c": Vector2(cx - 4.0, main_z + s * 8.5)})
			var or_r := Rect2(cx - 9.0, minf(cz + s * 19.0, cz + s * 28.0), 18.0, 9.0)
			orchards.append(or_r)
			plan.append({"t": "trees", "rect": or_r, "kind": "cherry" if rng_p.randf() < 0.5 else "apple"})
	plan.append({"t": "well", "c": Vector2(-82.0, main_z + 9.0)})
	plan.append({"t": "well", "c": Vector2(-128.0, main_z - 9.0)})


func _flank_hamlet(c: Vector2, dir: String) -> void:
	var s := 1.0 if dir == "n" else -1.0
	plan.append({"t": "khata", "c": c + Vector2(-12.0, s * 14.0), "w": 11, "d": 7, "door": "s" if s > 0.0 else "n", "ruined": false})
	plan.append({"t": "khliv", "c": c + Vector2(8.0, s * 15.0), "w": 9, "d": 5, "door": "s" if s > 0.0 else "n"})
	plan.append({"t": "tractor", "c": c + Vector2(-2.0, s * 24.0)})
	plan.append({"t": "well", "c": c + Vector2(12.0, -s * 10.0)})
	flats.append([c, 26.0])


func _bank_defences(main_z: float, north_z: float, south_z: float) -> void:
	var tx := -RIDGE_X + 12.0
	zmap.paint_rect(Rect2(tx - 10.0, main_z - 80.0, 24.0, 160.0), ZoneMap.Zone.MILITARY, "Crista Defensiva O")
	zmap.paint_rect(Rect2(-tx - 14.0, main_z - 80.0, 24.0, 160.0), ZoneMap.Zone.MILITARY, "Crista Defensiva L")
	for sz in [-48.0, 48.0]:
		var a := Vector2(tx, main_z + sz - 22.0)
		var b := Vector2(tx + 3.0, main_z + sz + 22.0)
		trenches.append([a, b])
		zmap.paint_segment(a, b, 4.0, ZoneMap.Zone.TRENCH, "Trincheira")
	plan.append({"t": "bunker", "c": Vector2(tx - 4.0, main_z + 24.0), "facing": 1.0})
	plan.append({"t": "bunker", "c": Vector2(tx - 4.0, main_z - 24.0), "facing": 1.0})
	plan.append({"t": "nest", "c": Vector2(-50.0, north_z - 14.0), "facing": 1.0})
	plan.append({"t": "nest", "c": Vector2(-50.0, south_z + 14.0), "facing": 1.0})
	plan.append({"t": "hedgehogs", "pts": [Vector2(-38.0, main_z - 3.0), Vector2(-39.0, main_z + 0.5), Vector2(-38.0, main_z + 3.5)]})


func _valley_fields_and_woods(main_z: float) -> void:
	var rng := ws.sub("vegetation")
	for r in [
		Rect2(-245.0, main_z + 45.0, 70.0, 62.0),
		Rect2(-245.0, main_z - 108.0, 70.0, 62.0),
		Rect2(-125.0, main_z + 175.0, 82.0, 66.0),
		Rect2(-125.0, main_z - 240.0, 82.0, 64.0),
	]:
		zmap.paint_rect(r, ZoneMap.Zone.FIELD, "Campo da Margem")
		if rng.randf() < 0.5:
			fields.append(r)
		else:
			sunflowers.append(r)
	for gc in [Vector2(-260.0, 235.0), Vector2(-260.0, -235.0), Vector2(-45.0, 240.0), Vector2(-45.0, -240.0), Vector2(-195.0, 195.0), Vector2(-195.0, -195.0), Vector2(-58.0, 65.0), Vector2(-58.0, -65.0)]:
		for _c in range(2):
			var wr := Rect2(gc.x + rng.randf_range(-16.0, 16.0) - 26.0, gc.y + rng.randf_range(-14.0, 14.0) - 20.0, rng.randf_range(34.0, 56.0), rng.randf_range(28.0, 46.0))
			woods.append(wr)
			zmap.paint_rect(wr, ZoneMap.Zone.FOREST, "Mata Ciliar")


func _mirror_with_asymmetry() -> void:
	var rng_d := ws.sub("decoration")
	var extra: Array = []
	for e in plan:
		var m := _mirror(e)
		if String(m.get("t", "")) == "khata" and rng_d.randf() < 0.18:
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
