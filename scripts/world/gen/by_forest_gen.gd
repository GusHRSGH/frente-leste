class_name ByForestGen
extends RefCounted
## A Belarusian forest, new every battle (320 x 320 m). Pine and spruce on sandy ground,
## a sandy forest road from west to east, a hamlet of grey log houses in the clearing in
## the middle, a sawmill clearing, a bog with a corduroy track, a brook in its hollow,
## thickets of young firs, and the field works of 1941: dugouts, abatis across the road,
## foxholes at the forest edge.
##
## Only the western half is generated; the eastern half is its mirror image.

const HALF := 160.0

var rng := RandomNumberGenerator.new()
var plan: Array = []
var flats: Array = []
var clearings: Array = []
var meadows: Array = []
var swamps: Array = []
var thickets: Array = []
var trenches: Array = []
var roads: Array = []


static func make(seed_v: int) -> Dictionary:
	var g := ByForestGen.new()
	return g._make(seed_v)


func _make(seed_v: int) -> Dictionary:
	rng.seed = seed_v
	var road_z := float(rng.randi_range(-6, 6)) + 0.5
	roads.append(Rect2(-HALF, road_z - 3.0, HALF, 6.0))
	_hamlet(road_z)
	_sawmill(road_z)
	_bog(road_z)
	_thickets()
	_works(road_z)
	_spawn_glade(road_z)
	_mirror_all()
	# The hamlet in the middle is one, not two.
	plan.append({"t": "well", "c": Vector2(0.5, road_z + 8.5)})
	# The brook: north of the road, in a shallow hollow (the "ravine" of the old maps).
	var brook: Array = []
	var bz := float(rng.randi_range(-78, -60))
	var x := -HALF
	while x <= 0.01:
		brook.append(Vector2(x, bz + rng.randf_range(-8.0, 8.0)))
		x += 40.0
	var full: Array = brook.duplicate()
	for i in range(brook.size() - 2, -1, -1):
		full.append(Vector2(-brook[i].x, brook[i].y))
	var flag_a: Vector2 = _flag_a
	var flag_b: Vector2 = _flag_b
	return {
		"id": "by_forest",
		"kind": "generated",
		"forest": true,
		"brook": true,
		"ravine_depth": 2.2,
		"seed": seed_v,
		"name": "Belarusian forest (320 m, random)",
		"half": HALF,
		"ridge_x": 105.0,
		"spawn_x": 145.0,
		"lanes": [-60.0, road_z, 60.0],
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
		"flats": [[Vector2(0, road_z), 30.0]] + flats,
		"crater_x": Vector2(10, 140),
		"wrecks": [],
		"plan": plan,
		"flags": [["A", flag_a], ["B", flag_b], ["C", Vector2(0, road_z + 2.0)],
			["D", Vector2(-flag_b.x, flag_b.y)], ["E", Vector2(-flag_a.x, flag_a.y)]],
	}


var _flag_a := Vector2.ZERO
var _flag_b := Vector2.ZERO


# ---------------------------------------------------------------- the hamlet

## A forest hamlet: a few log houses either side of the road round the central clearing.
func _hamlet(road_z: float) -> void:
	clearings.append([Vector2(0, road_z), 42.0])
	var x1 := -6.5
	for s: float in [-1.0, 1.0]:
		var hx := x1 - float(rng.randi_range(4, 8))
		var n := 2
		for k in range(n):
			var w := 9 if rng.randf() < 0.6 else 7
			var cx := floorf(hx - w * 0.5)
			var cz := road_z + s * float(rng.randi_range(12, 14)) - 0.5
			var door := "n" if s > 0.0 else "s"
			plan.append({"t": "khata", "c": Vector2(cx, cz), "w": w, "d": 7, "door": door,
				"ruined": rng.randf() < 0.2, "style": "log"})
			flats.append([Vector2(cx, cz), 9.0])
			# Yard behind: a log shed, a woodpile, sometimes a haystack; pole fence in front.
			var yz := cz + s * 10.0
			if rng.randf() < 0.7:
				plan.append({"t": "komora", "c": Vector2(cx + 0.5, yz), "w": 5, "d": 4, "door": "n" if s < 0.0 else "s", "roof": "plank"})
			if rng.randf() < 0.5:
				plan.append({"t": "haystack", "c": Vector2(cx - 6.5, yz + s * 1.0)})
			plan.append({"t": "logpile", "c": Vector2(cx + 6.0, cz + s * 1.0), "along_x": false, "len": 4.0})
			var fz := road_z + s * 5.5
			var gate := cx + rng.randf_range(-2.0, 2.0)
			plan.append({"t": "fence", "a": Vector2(cx - w * 0.5 - 3.5, fz), "b": Vector2(cx + w * 0.5 + 3.5, fz),
				"kind": "pole", "gaps": [[gate - 1.5, gate + 1.5]]})
			hx = cx - w * 0.5 - float(rng.randi_range(9, 13))
	# A small field behind the houses (potatoes, rye), the hamlet's clearing extended.
	meadows.append(Rect2(-40.0, road_z + 24.0, 34.0, 26.0))


# ---------------------------------------------------------------- the sawmill

## The sawmill (lesopilka) clearing in the north-west: log piles, a shed, sawdust.
func _sawmill(road_z: float) -> void:
	var c := Vector2(float(rng.randi_range(-118, -96)) + 0.5, float(rng.randi_range(-118, -100)) + 0.5)
	_flag_a = c + Vector2(0, 4)
	clearings.append([c, 28.0])
	flats.append([c, 24.0])
	plan.append({"t": "khliv", "c": c + Vector2(-9.5, -8.0), "w": 9, "d": 6, "door": "s"})
	plan.append({"t": "komora", "c": c + Vector2(9.5, -9.0), "w": 5, "d": 5, "door": "s", "roof": "plank"})
	for k in range(4):
		var p := c + Vector2(-12.0 + k * 7.5, 5.0 + rng.randf_range(-1.0, 3.0))
		plan.append({"t": "logpile", "c": Vector2(floorf(p.x) + 0.5, floorf(p.y) + 0.5), "along_x": rng.randf() < 0.3, "len": rng.randf_range(5.0, 7.0)})
	plan.append({"t": "cart", "c": c + Vector2(6.0, 14.0), "facing": rng.randf() * TAU})
	# The track from the sawmill down to the road.
	roads.append(Rect2(c.x - 2.0, c.y, 4.0, road_z - c.y))
	clearings.append([c + Vector2(0, (road_z - c.y) * 0.5), 6.0])


# ---------------------------------------------------------------- the bog

## A bog in the south-west, crossed by a corduroy track (gat') of logs.
func _bog(road_z: float) -> void:
	var c := Vector2(float(rng.randi_range(-110, -80)), float(rng.randi_range(70, 95)))
	var r := float(rng.randi_range(24, 30))
	swamps.append([c, r])
	# A hay meadow by the bog with a log barn: the second flag.
	var m := c + Vector2(-r - 18.0, 28.0)
	m.x = clampf(m.x, -HALF + 25.0, -40.0)
	m.y = clampf(m.y, road_z + 40.0, HALF - 25.0)
	_flag_b = Vector2(floorf(m.x) + 0.5, floorf(m.y) + 0.5)
	clearings.append([_flag_b, 24.0])
	flats.append([_flag_b, 16.0])
	plan.append({"t": "khliv", "c": _flag_b + Vector2(-0.5, -6.0), "w": 7, "d": 5, "door": "s"})
	plan.append({"t": "haystack", "c": _flag_b + Vector2(8.5, 4.5)})
	plan.append({"t": "haystack", "c": _flag_b + Vector2(-9.5, 6.5)})
	plan.append({"t": "sandbags", "a": _flag_b + Vector2(-4.0, 9.5), "b": _flag_b + Vector2(3.0, 9.5)})
	# Corduroy track across the bog, north-south, on the road's side: it is a road.
	var tx := floorf(c.x) + 0.5
	roads.append(Rect2(tx - 1.5, c.y - r - 4.0, 3.0, r * 2.0 + 8.0))
	clearings.append([Vector2(tx, road_z + (c.y - r - road_z) * 0.5), 5.0])
	roads.append(Rect2(tx - 1.5, road_z, 3.0, c.y - r - road_z))


func _thickets() -> void:
	for k in range(4):
		var c := Vector2(rng.randf_range(-140.0, -30.0), rng.randf_range(-140.0, 140.0))
		thickets.append([c, rng.randf_range(9.0, 15.0)])


# ---------------------------------------------------------------- field works

func _works(road_z: float) -> void:
	# Abatis across the road where it leaves the western edge of the hamlet's clearing:
	# the crowns face the enemy (east for the western side).
	var ax := -60.5 + float(rng.randi_range(-8, 4))
	plan.append({"t": "abatis", "a": Vector2(ax, road_z - 6.0), "b": Vector2(ax, road_z + 6.0), "facing": 1.0})
	# A dugout (zemlyanka) and a nest covering the road behind it.
	plan.append({"t": "bunker", "c": Vector2(ax - 12.0, road_z - 11.0), "facing": 1.0})
	plan.append({"t": "nest", "c": Vector2(ax - 6.5, road_z + 9.5), "facing": 1.0})
	# Foxholes along the forest edge of the hamlet clearing.
	var fx := -44.0
	var z := road_z - 30.0
	while z < road_z + 30.0:
		if absf(z - road_z) > 6.0:
			var l := rng.randf_range(4.0, 7.0)
			trenches.append([Vector2(fx + rng.randf_range(-2.0, 2.0), z), Vector2(fx + rng.randf_range(-2.0, 2.0), z + l)])
			z += l
		z += rng.randf_range(6.0, 11.0)
	# Windfall and wire at the sawmill.
	plan.append({"t": "wire", "a": _flag_a + Vector2(16.0, -10.0), "b": _flag_a + Vector2(16.0, 6.0)})


## Where each side comes in: a glade at the map edge on the road, for the tanks.
func _spawn_glade(road_z: float) -> void:
	meadows.append(Rect2(-HALF, road_z - 30.0, 34.0, 60.0))
	# A wide ride (firebreak) along the edge so tanks can spread north and south.
	meadows.append(Rect2(-HALF + 12.0, -HALF + 8.0, 10.0, HALF * 2.0 - 16.0))


# ---------------------------------------------------------------- mirror

func _mirror_all() -> void:
	var extra: Array = []
	for e in plan:
		extra.append(_mirror(e))
	plan += extra
	flats += flats.map(func(f): return [Vector2(-f[0].x, f[0].y), f[1]])
	clearings += clearings.filter(func(c): return c[0].x < -1.0).map(func(c): return [Vector2(-c[0].x, c[0].y), c[1]])
	swamps += swamps.map(func(c): return [Vector2(-c[0].x, c[0].y), c[1]])
	thickets += thickets.map(func(c): return [Vector2(-c[0].x, c[0].y), c[1]])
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
