class_name ByForestGen
extends RefCounted
## Belarusian Eastern Front 1941 forest (520 x 520 m, deterministic by master seed).
## Uses WorldSeed (independent subsystem sub-RNGs), ZoneMap (clearings, forest, swamp,
## military works, tank corridors) and MapValidator.

const HALF := 260.0
const RIDGE_X := 172.0
const SPAWN_X := 238.0

var ws: WorldSeed
var zmap: ZoneMap
var plan: Array = []
var flats: Array = []
var clearings: Array = []
var meadows: Array = []
var swamps: Array = []
var thickets: Array = []
var trenches: Array = []
var roads: Array = []
var _flag_a := Vector2.ZERO
var _flag_b := Vector2.ZERO


static func make(seed_v: int) -> Dictionary:
	return MapValidator.generate_validated(seed_v, func(s: int) -> Dictionary:
		var g := ByForestGen.new()
		return g._make(s)
	)


func _make(seed_v: int) -> Dictionary:
	ws = WorldSeed.new(seed_v)
	zmap = ZoneMap.new(HALF)

	var rng_roads := ws.sub("roads")
	var rng_terr := ws.sub("terrain")

	# Base forest zone everywhere; clearings, roads, swamps and spawns carve out of it
	zmap.paint_rect(Rect2(-HALF, -HALF, HALF * 2.0, HALF * 2.0), ZoneMap.Zone.FOREST, "Floresta Bielorrussa")

	var road_z := float(rng_roads.randi_range(-10, 10)) + 0.5
	roads.append(Rect2(-HALF, road_z - 3.4, HALF, 6.8))
	zmap.paint_rect(Rect2(-HALF, road_z - 4.0, HALF * 2.0, 8.0), ZoneMap.Zone.ROAD, "Estrada Florestal")

	_hamlet(road_z)
	_sawmill(road_z)
	_bog(road_z)
	_tactical_clearings(road_z)
	_thickets()
	_works(road_z)
	_spawn_glade(road_z)
	_mirror_all(road_z)

	# Central hamlet well
	plan.append({"t": "well", "c": Vector2(0.5, road_z + 9.0)})

	# Brook in shallow hollow north of road
	var brook: Array = []
	var bz := float(rng_terr.randi_range(-118, -92))
	var x := -HALF
	while x <= 0.01:
		brook.append(Vector2(x, bz + rng_terr.randf_range(-12.0, 12.0)))
		x += 52.0
	var full: Array = brook.duplicate()
	for i in range(brook.size() - 2, -1, -1):
		full.append(Vector2(-brook[i].x, brook[i].y + rng_terr.randf_range(-4.0, 4.0)))

	return {
		"id": "by_forest",
		"kind": "generated",
		"forest": true,
		"brook": true,
		"ravine_depth": 2.4,
		"tree_spacing": 5.6,
		"seed": seed_v,
		"name": "Floresta Bielorrussa (520 m, procedural)",
		"half": HALF,
		"ridge_x": RIDGE_X,
		"spawn_x": SPAWN_X,
		"lanes": [-105.0, road_z, 105.0],
		"ravine": full,
		"fields": [],
		"sunflowers": [],
		"orchards": [],
		"woods": [],
		"roads": roads,
		"clearings": clearings,
		"meadows": meadows,
		"swamps": swamps,
		"thickets": thickets,
		"trenches": trenches,
		"farms": [],
		"flats": [[Vector2(0.0, road_z), 36.0]] + flats,
		"crater_x": Vector2(18.0, 215.0),
		"wrecks": [],
		"plan": plan,
		"zone_map": zmap,
		"flags": [
			["A", _flag_a],
			["B", _flag_b],
			["C", Vector2(0.0, road_z + 2.0)],
			["D", Vector2(-_flag_b.x, _flag_b.y)],
			["E", Vector2(-_flag_a.x, _flag_a.y)],
		],
	}


func _hamlet(road_z: float) -> void:
	var rng_b := ws.sub("buildings")
	var rng_p := ws.sub("props")
	clearings.append([Vector2(0.0, road_z), 54.0])
	zmap.paint_circle(Vector2(0.0, road_z), 54.0, ZoneMap.Zone.VILLAGE_CORE, "Clareira do Vilarejo")
	zmap.paint_circle(Vector2(0.0, road_z + 2.0), 26.0, ZoneMap.Zone.OBJECTIVE, "Obj C Vilarejo")
	var x1 := -7.5
	for s: float in [-1.0, 1.0]:
		var hx := x1 - float(rng_b.randi_range(4, 8))
		for _k in range(3):
			var w := 9 if rng_b.randf() < 0.6 else 7
			var cx := floorf(hx - w * 0.5)
			if cx < -50.0:
				break
			var cz := road_z + s * float(rng_b.randi_range(12, 15)) - 0.5
			var door := "n" if s > 0.0 else "s"
			plan.append({"t": "khata", "c": Vector2(cx, cz), "w": w, "d": 7, "door": door,
				"ruined": rng_b.randf() < 0.2, "style": "log"})
			flats.append([Vector2(cx, cz), 10.0])
			var yz := cz + s * 10.5
			if rng_b.randf() < 0.8:
				plan.append({"t": "komora", "c": Vector2(cx + 0.5, yz), "w": 5, "d": 4, "door": "n" if s < 0.0 else "s", "roof": "plank"})
			if rng_p.randf() < 0.72:
				plan.append({"t": "haystack", "c": Vector2(cx - 6.5, yz + s * 1.0)})
			if rng_p.randf() < 0.4:
				plan.append({"t": "cart", "c": Vector2(cx - 5.5, road_z + s * 8.0)})
			plan.append({"t": "logpile", "c": Vector2(cx + 6.0, cz + s * 1.0), "along_x": false, "len": 4.4})
			plan.append({"t": "logpile", "c": Vector2(cx - 5.8, cz + s * 3.0), "along_x": true, "len": 3.4})
			var fz := road_z + s * 5.8
			var gate := cx + rng_p.randf_range(-2.0, 2.0)
			plan.append({"t": "fence", "a": Vector2(cx - w * 0.5 - 3.5, fz), "b": Vector2(cx + w * 0.5 + 3.5, fz),
				"kind": "pole", "gaps": [[gate - 1.6, gate + 1.6]]})
			plan.append({"t": "fence", "a": Vector2(cx - w * 0.5 - 3.5, fz), "b": Vector2(cx - w * 0.5 - 3.5, yz + s * 4.0),
				"kind": "pole", "gaps": []})
			hx = cx - w * 0.5 - float(rng_b.randi_range(9, 13))
	var mr := Rect2(-52.0, road_z + 26.0, 44.0, 32.0)
	meadows.append(mr)
	zmap.paint_rect(mr, ZoneMap.Zone.FIELD, "Campo do Vilarejo")


func _sawmill(road_z: float) -> void:
	var rng := ws.sub("zones")
	var rng_p := ws.sub("props")
	var c := Vector2(float(rng.randi_range(-186, -150)) + 0.5, float(rng.randi_range(-178, -148)) + 0.5)
	_flag_a = c + Vector2(0.0, 4.0)
	clearings.append([c, 36.0])
	zmap.paint_circle(c, 36.0, ZoneMap.Zone.FARMSTEAD, "Serraria")
	zmap.paint_circle(_flag_a, 22.0, ZoneMap.Zone.OBJECTIVE, "Obj A Serraria")
	flats.append([c, 28.0])
	plan.append({"t": "khliv", "c": c + Vector2(-10.5, -8.5), "w": 9, "d": 6, "door": "s"})
	plan.append({"t": "komora", "c": c + Vector2(10.5, -9.5), "w": 5, "d": 5, "door": "s", "roof": "plank"})
	for k in range(5):
		var p := c + Vector2(-15.0 + k * 7.5, 5.5 + rng_p.randf_range(-1.2, 3.0))
		plan.append({"t": "logpile", "c": Vector2(floorf(p.x) + 0.5, floorf(p.y) + 0.5), "along_x": rng_p.randf() < 0.3, "len": rng_p.randf_range(5.0, 7.5)})
	plan.append({"t": "cart", "c": c + Vector2(7.0, 15.0), "facing": rng_p.randf() * TAU})
	var tr := Rect2(c.x - 2.4, c.y, 4.8, road_z - c.y)
	roads.append(tr)
	zmap.paint_rect(tr, ZoneMap.Zone.ROAD, "Trilha da Serraria")
	clearings.append([c + Vector2(0.0, (road_z - c.y) * 0.5), 8.0])


func _bog(road_z: float) -> void:
	var rng := ws.sub("zones")
	var c := Vector2(float(rng.randi_range(-168, -125)), float(rng.randi_range(108, 142)))
	var r := float(rng.randi_range(30, 38))
	swamps.append([c, r])
	zmap.paint_circle(c, r, ZoneMap.Zone.SWAMP, "Pantano")
	var m := c + Vector2(-r - 22.0, 34.0)
	m.x = clampf(m.x, -HALF + 36.0, -56.0)
	m.y = clampf(m.y, road_z + 60.0, HALF - 36.0)
	_flag_b = Vector2(floorf(m.x) + 0.5, floorf(m.y) + 0.5)
	clearings.append([_flag_b, 30.0])
	zmap.paint_circle(_flag_b, 30.0, ZoneMap.Zone.OPEN, "Prado do Pantano")
	zmap.paint_circle(_flag_b, 22.0, ZoneMap.Zone.OBJECTIVE, "Obj B Prado")
	flats.append([_flag_b, 20.0])
	plan.append({"t": "khliv", "c": _flag_b + Vector2(-0.5, -7.0), "w": 7, "d": 5, "door": "s"})
	plan.append({"t": "haystack", "c": _flag_b + Vector2(9.5, 4.5)})
	plan.append({"t": "haystack", "c": _flag_b + Vector2(-10.5, 6.5)})
	plan.append({"t": "sandbags", "a": _flag_b + Vector2(-4.5, 10.5), "b": _flag_b + Vector2(3.5, 10.5)})
	var tx := floorf(c.x) + 0.5
	var r1 := Rect2(tx - 2.0, c.y - r - 5.0, 4.0, r * 2.0 + 10.0)
	var r2 := Rect2(tx - 2.0, road_z, 4.0, c.y - r - road_z)
	roads.append(r1)
	roads.append(r2)
	zmap.paint_rect(r1, ZoneMap.Zone.ROAD, "Estiva do Pantano")
	zmap.paint_rect(r2, ZoneMap.Zone.ROAD, "Trilha do Pantano")
	clearings.append([Vector2(tx, road_z + (c.y - r - road_z) * 0.5), 7.0])


func _tactical_clearings(road_z: float) -> void:
	var rng := ws.sub("vegetation")
	# Extra natural forest clearings and flanking rides so infantry/tanks can maneuver
	for k in range(3):
		var cx := rng.randf_range(-210.0, -70.0)
		var cz := rng.randf_range(-200.0, 200.0)
		if absf(cz - road_z) < 30.0:
			continue
		var cr := rng.randf_range(16.0, 24.0)
		clearings.append([Vector2(cx, cz), cr])
		zmap.paint_circle(Vector2(cx, cz), cr, ZoneMap.Zone.OPEN, "Clareira Natural")
	# Flanking forest rides (firebreaks) along lanes ±105m for tanks
	var ride_n := Rect2(-HALF + 16.0, 99.0, HALF - 16.0, 12.0)
	var ride_s := Rect2(-HALF + 16.0, -111.0, HALF - 16.0, 12.0)
	meadows.append(ride_n)
	meadows.append(ride_s)
	zmap.paint_rect(ride_n, ZoneMap.Zone.CORRIDOR, "Aceiro Norte")
	zmap.paint_rect(ride_s, ZoneMap.Zone.CORRIDOR, "Aceiro Sul")


func _thickets() -> void:
	var rng := ws.sub("vegetation")
	for _k in range(6):
		var c := Vector2(rng.randf_range(-225.0, -45.0), rng.randf_range(-225.0, 225.0))
		thickets.append([c, rng.randf_range(10.0, 17.0)])


func _works(road_z: float) -> void:
	var rng := ws.sub("military")
	var ax := -86.5 + float(rng.randi_range(-10, 6))
	zmap.paint_rect(Rect2(ax - 18.0, road_z - 45.0, 28.0, 90.0), ZoneMap.Zone.MILITARY, "Bloqueio Florestal O")
	plan.append({"t": "abatis", "a": Vector2(ax, road_z - 6.5), "b": Vector2(ax, road_z + 6.5), "facing": 1.0})
	plan.append({"t": "bunker", "c": Vector2(ax - 13.0, road_z - 12.0), "facing": 1.0})
	plan.append({"t": "nest", "c": Vector2(ax - 7.5, road_z + 10.5), "facing": 1.0})
	var fx := -58.0
	var z := road_z - 42.0
	while z < road_z + 42.0:
		if absf(z - road_z) > 7.0:
			var l := rng.randf_range(4.5, 8.0)
			var a := Vector2(fx + rng.randf_range(-2.5, 2.5), z)
			var b := Vector2(fx + rng.randf_range(-2.5, 2.5), z + l)
			trenches.append([a, b])
			zmap.paint_segment(a, b, 3.5, ZoneMap.Zone.TRENCH, "Fosso")
			z += l
		z += rng.randf_range(6.5, 11.5)
	plan.append({"t": "wire", "a": _flag_a + Vector2(18.0, -12.0), "b": _flag_a + Vector2(18.0, 8.0)})


func _spawn_glade(road_z: float) -> void:
	var sg := Rect2(-HALF, road_z - 38.0, 44.0, 76.0)
	var fb := Rect2(-HALF + 14.0, -HALF + 12.0, 14.0, HALF * 2.0 - 24.0)
	meadows.append(sg)
	meadows.append(fb)
	zmap.paint_rect(sg, ZoneMap.Zone.SPAWN, "Spawn Oeste")
	zmap.paint_rect(Rect2(HALF - 44.0, road_z - 38.0, 44.0, 76.0), ZoneMap.Zone.SPAWN, "Spawn Leste")
	zmap.paint_rect(fb, ZoneMap.Zone.CORRIDOR, "Aceiro Perimetro O")
	zmap.paint_rect(Rect2(HALF - 28.0, -HALF + 12.0, 14.0, HALF * 2.0 - 24.0), ZoneMap.Zone.CORRIDOR, "Aceiro Perimetro L")


func _mirror_all(_road_z: float) -> void:
	var rng_dec := ws.sub("decoration")
	var extra: Array = []
	for e in plan:
		var m := _mirror(e)
		if String(m.get("t", "")) == "khata" and rng_dec.randf() < 0.15:
			m["ruined"] = not bool(m.get("ruined", false))
		extra.append(m)
	plan += extra
	flats += flats.map(func(f): return [Vector2(-f[0].x, f[0].y), f[1]])
	clearings += clearings.filter(func(c): return c[0].x < -1.0).map(func(c): return [Vector2(-c[0].x, c[0].y), c[1]])
	swamps += swamps.map(func(c):
		var sc := Vector2(-c[0].x, c[0].y)
		zmap.paint_circle(sc, c[1], ZoneMap.Zone.SWAMP, "Pantano L")
		return [sc, c[1]]
	)
	thickets += thickets.map(func(c):
		return [Vector2(-c[0].x, c[0].y + rng_dec.randf_range(-8.0, 8.0)), c[1]]
	)
	meadows += meadows.map(_mirror_rect)
	roads += roads.map(_mirror_rect)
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
