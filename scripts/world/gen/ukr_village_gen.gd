class_name UkrVillageGen
extends RefCounted
## A new Ukrainian village every battle (400 x 400 m). Like the real ones it is a street
## village: one long dirt street with farmsteads on both sides, each a whitewashed khata
## behind its wattle fence, a granary, a barn, haystacks and a cherry orchard at the back.
## The square in the middle has the wooden church and the village council; a side lane
## runs from the kolkhoz in the south, across the ravine, to a lone farm in the north.
## Each side dug a trench line on its ridge.
##
## Only the western half is generated; the eastern half is its mirror image, so the map
## is always fair, whatever the dice gave.

const HALF := 200.0

var rng := RandomNumberGenerator.new()
var plan: Array = []
var flats: Array = []
var fields: Array = []
var sunflowers: Array = []
var orchards: Array = []
var woods: Array = []
var trenches: Array = []
var roads: Array = []


static func make(seed_v: int) -> Dictionary:
	var g := UkrVillageGen.new()
	return g._make(seed_v)


func _make(seed_v: int) -> Dictionary:
	rng.seed = seed_v
	var lane_x := -float(rng.randi_range(56, 70)) - 0.5
	_street(lane_x)
	_lane(lane_x)
	_kolkhoz()
	_khutir()
	_defences()
	_fields_and_woods(lane_x)
	_mirror_all()
	_square()
	var ravine: Array = []
	var x := -HALF
	while x <= 0.01:
		ravine.append(Vector2(x, -62.0 + rng.randf_range(-7.0, 7.0)))
		x += 50.0
	var rav_full: Array = ravine.duplicate()
	for i in range(ravine.size() - 2, -1, -1):
		rav_full.append(Vector2(-ravine[i].x, ravine[i].y))
	return {
		"id": "ukr_village",
		"kind": "generated",
		"seed": seed_v,
		"name": "Ukrainian village (400 m, random)",
		"half": HALF,
		"ridge_x": 125.0,
		"spawn_x": 182.0,
		"lanes": [-70.0, 0.0, 70.0],
		"ravine": rav_full,
		"fields": fields,
		"sunflowers": sunflowers,
		"orchards": orchards,
		"woods": woods,
		"roads": roads,
		"trenches": trenches,
		"farms": [],
		"flats": [[Vector2(0, 0), 41.0]] + flats,
		"crater_x": Vector2(18, 170),
		"wrecks": [],
		"plan": plan,
		"flags": [["A", Vector2(-130, -114)], ["B", Vector2(-97, 124)], ["C", Vector2(0, 7)],
			["D", Vector2(97, 124)], ["E", Vector2(130, -114)]],
	}


# ---------------------------------------------------------------- the street

func _street(lane_x: float) -> void:
	for s in [-1.0, 1.0]:
		var x1 := -15.5
		while x1 > -122.0:
			var pw := float(rng.randi_range(20, 27))
			var x0 := x1 - pw
			# Leave the side lane free.
			if x0 < lane_x + 4.0 and x1 > lane_x - 4.0:
				x1 = floorf(lane_x - 4.5)
				continue
			if x0 < -128.0:
				break
			_plot(x0, x1, s)
			x1 = x0
	roads.append(Rect2(-130.0, -3.0, 260.0, 6.0))


## One farmstead between x0 and x1 on side s (-1 north of the street, +1 south).
func _plot(x0: float, x1: float, s: float) -> void:
	var depth := float(rng.randi_range(34, 42))
	var front := s * 5.5
	var back := s * (4.0 + depth)
	var roll := rng.randf()
	var kind := "home" if roll < 0.7 else ("ruin" if roll < 0.88 else "empty")
	var hw := 11 if rng.randf() < 0.6 else 9
	var hcx := floorf((x0 + x1) * 0.5 + rng.randf_range(-2.0, 2.0))
	var hcz := s * float(rng.randi_range(11, 13))
	var door := "n" if s > 0.0 else "s"
	var gate_x := hcx + 0.5 + rng.randf_range(-3.0, 3.0)
	if kind != "empty":
		plan.append({"t": "khata", "c": Vector2(hcx, hcz), "w": hw, "d": 7, "door": door, "ruined": kind == "ruin"})
		flats.append([Vector2(hcx, hcz + s * 6.0), 13.0])
	# Fences: front along the street with a gate, the side, sometimes the back.
	var fkind := "plank" if rng.randf() < 0.18 else "wattle"
	plan.append({"t": "fence", "a": Vector2(x0 + 0.5, front), "b": Vector2(x1 - 0.5, front), "kind": fkind,
		"gaps": [[gate_x - 1.6, gate_x + 1.6]] + ([[x0 + 1.0, x0 + 4.0]] if kind == "ruin" else [])})
	var side_gaps: Array = []
	if rng.randf() < 0.5:
		var gz := s * rng.randf_range(16.0, 26.0)
		side_gaps.append([minf(gz, gz + s * 3.0) , maxf(gz, gz + s * 3.0)])
	plan.append({"t": "fence", "a": Vector2(x0, front + s * 0.5), "b": Vector2(x0, back), "kind": "wattle", "gaps": side_gaps})
	if x1 > -16.0:
		plan.append({"t": "fence", "a": Vector2(x1, front + s * 0.5), "b": Vector2(x1, back), "kind": "wattle", "gaps": []})
	if rng.randf() < 0.6:
		plan.append({"t": "fence", "a": Vector2(x0 + 0.5, back), "b": Vector2(x1 - 0.5, back), "kind": "wattle", "gaps": [[x0 + 6.0, x0 + 9.0]]})
	if kind == "empty":
		orchards.append(Rect2(x0 + 2.0, minf(front + s * 3.0, back - s * 2.0), x1 - x0 - 4.0, absf(back - front) - 5.0))
		plan.append({"t": "trees", "rect": orchards[orchards.size() - 1], "kind": "cherry" if rng.randf() < 0.5 else "apple"})
		return
	# The yard behind the house: granary and barn, haystacks, maybe a well.
	var yard_z := hcz + s * float(rng.randi_range(10, 11))
	if kind == "home":
		var kx := floorf(x0 + 4.5 + rng.randf_range(0.0, 2.0))
		plan.append({"t": "komora", "c": Vector2(kx, yard_z), "w": 5, "d": 5, "door": "s" if s < 0.0 else "n",
			"roof": "thatch" if rng.randf() < 0.4 else "plank"})
		var bx := floorf(x1 - 6.0 - rng.randf_range(0.0, 2.0))
		if bx - 4.0 > kx + 3.5:
			plan.append({"t": "khliv", "c": Vector2(bx, yard_z + s * 0.0), "w": 7, "d": 5, "door": "s" if s < 0.0 else "n"})
		if rng.randf() < 0.8:
			plan.append({"t": "haystack", "c": Vector2(floorf((x0 + x1) * 0.5) + 0.5, yard_z + s * 6.0)})
		if rng.randf() < 0.4:
			plan.append({"t": "haystack", "c": Vector2(floorf((x0 + x1) * 0.5) + 3.5, yard_z + s * 7.0)})
		if rng.randf() < 0.35:
			plan.append({"t": "well", "c": Vector2(x1 - 3.5, front + s * 3.0)})
		if rng.randf() < 0.15:
			plan.append({"t": "cart", "c": Vector2(gate_x + 3.0, front + s * 2.5)})
	# The orchard at the back of the plot.
	var oz0 := yard_z + s * 9.0
	if absf(back) - absf(oz0) > 6.0:
		var r := Rect2(x0 + 1.5, minf(oz0, back - s * 1.5), x1 - x0 - 3.0, absf(back - s * 1.5 - oz0))
		orchards.append(r)
		plan.append({"t": "trees", "rect": r, "kind": "cherry" if rng.randf() < 0.55 else "apple"})


## The lane: north to the lone farm, south over the ravine to the kolkhoz.
func _lane(lane_x: float) -> void:
	roads.append(Rect2(lane_x - 2.5, -118.0, 5.0, 236.0))
	# Two farmsteads along the lane in the north, facing it.
	var z0 := 54.0
	for k in range(2):
		var pz := z0 + k * 23.0
		var hx := lane_x - 12.5
		var hz := floorf(pz + 8.0)
		plan.append({"t": "khata", "c": Vector2(hx, hz), "w": 7, "d": 11, "door": "e", "ruined": rng.randf() < 0.25})
		flats.append([Vector2(hx, hz), 12.0])
		plan.append({"t": "fence", "a": Vector2(lane_x - 4.0, pz), "b": Vector2(lane_x - 4.0, pz + 20.0), "kind": "wattle", "gaps": [[hz - 1.5, hz + 1.5]]})
		plan.append({"t": "fence", "a": Vector2(lane_x - 26.0, floorf(pz) + 20.5), "b": Vector2(lane_x - 4.0, floorf(pz) + 20.5), "kind": "wattle", "gaps": []})
		plan.append({"t": "komora", "c": Vector2(lane_x - 21.5, floorf(pz + 4.0)), "w": 5, "d": 5, "door": "e", "roof": "plank"})
		plan.append({"t": "haystack", "c": Vector2(lane_x - 22.5, pz + 14.5)})
	# Poplars along the lane south of the street.
	plan.append({"t": "trees", "rect": Rect2(lane_x + 3.0, -44.0, 2.0, 36.0), "kind": "poplar"})


func _kolkhoz() -> void:
	var c := Vector2(-130, -114)
	plan.append({"t": "barn", "c": Vector2(-131, -104), "w": 25, "d": 9})
	plan.append({"t": "barn", "c": Vector2(-129, -126), "w": 23, "d": 9})
	plan.append({"t": "komora", "c": Vector2(-150, -114), "w": 7, "d": 5, "door": "e", "roof": "plank"})
	plan.append({"t": "tractor", "c": Vector2(-118, -115)})
	if rng.randf() < 0.7:
		plan.append({"t": "tractor", "c": Vector2(-140, -116)})
	plan.append({"t": "cart", "c": Vector2(-124, -112)})
	for k in range(3):
		plan.append({"t": "haystack", "c": Vector2(-152.5 + k * 4.0, -132.5)})
	plan.append({"t": "well", "c": Vector2(-135.5, -114.5)})
	plan.append({"t": "fence", "a": Vector2(-156.5, -96.5), "b": Vector2(-106.5, -96.5), "kind": "stone", "gaps": [[-133.0, -127.0]]})
	plan.append({"t": "fence", "a": Vector2(-156.5, -96.5), "b": Vector2(-156.5, -136.5), "kind": "stone", "gaps": [[-118.0, -112.0]]})
	flats.append([c, 28.0])


func _khutir() -> void:
	var c := Vector2(-100, 116)
	plan.append({"t": "khata", "c": Vector2(-100, 112), "w": 11, "d": 7, "door": "s", "ruined": false})
	plan.append({"t": "khliv", "c": Vector2(-110, 125), "w": 9, "d": 5, "door": "s"})
	plan.append({"t": "komora", "c": Vector2(-91, 125), "w": 5, "d": 5, "door": "s", "roof": "thatch"})
	plan.append({"t": "well", "c": Vector2(-93.5, 103.5)})
	plan.append({"t": "haystack", "c": Vector2(-84.5, 113.5)})
	plan.append({"t": "haystack", "c": Vector2(-116.5, 108.5)})
	plan.append({"t": "fence", "a": Vector2(-118.5, 99.5), "b": Vector2(-80.5, 99.5), "kind": "wattle", "gaps": [[-97.0, -93.0]]})
	plan.append({"t": "fence", "a": Vector2(-118.5, 99.5), "b": Vector2(-118.5, 131.5), "kind": "wattle", "gaps": []})
	plan.append({"t": "fence", "a": Vector2(-80.5, 99.5), "b": Vector2(-80.5, 131.5), "kind": "wattle", "gaps": [[112.0, 115.0]]})
	var orch := Rect2(-118.0, 132.0, 36.0, 16.0)
	orchards.append(orch)
	plan.append({"t": "trees", "rect": orch, "kind": "apple"})
	flats.append([c, 22.0])


## The western side's line on its ridge: a zigzag trench, MG nests at its ends, a log
## bunker, wire in front, hedgehogs across the road.
func _defences() -> void:
	var tx := -131.0 + rng.randf_range(-3.0, 3.0)
	var z := -42.0
	var pts: Array = []
	while z < 46.0:
		pts.append(Vector2(tx + (2.5 if pts.size() % 2 == 1 else 0.0), z))
		z += rng.randf_range(7.0, 10.0)
	for i in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		if absf(a.y) < 7.0 or absf(b.y) < 7.0:
			continue  # the road stays open
		trenches.append([a, b])
	plan.append({"t": "nest", "c": Vector2(floorf(tx) + 3.5, -38.5), "facing": 1.0})
	plan.append({"t": "nest", "c": Vector2(floorf(tx) + 3.5, 42.5), "facing": 1.0})
	plan.append({"t": "bunker", "c": Vector2(floorf(tx) - 3.0, float(rng.randi_range(14, 24))), "facing": 1.0})
	var wx := floorf(tx) + 12.5
	var wz := -40.0
	while wz < 44.0:
		var l := rng.randf_range(9.0, 15.0)
		if absf(wz) > 9.0 and absf(wz + l) > 9.0 and not (wz < 0.0 and wz + l > 0.0):
			plan.append({"t": "wire", "a": Vector2(wx, wz), "b": Vector2(wx, wz + l)})
		wz += l + rng.randf_range(4.0, 8.0)
	plan.append({"t": "hedgehogs", "pts": [Vector2(-116.5, -3.0), Vector2(-117.5, 0.5), Vector2(-116.5, 3.5)]})
	# Sandbags behind a few garden fences at the edge of the village.
	for k in range(2):
		var sz := (8.5 + rng.randf_range(0.0, 20.0)) * (1.0 if k == 0 else -1.0)
		plan.append({"t": "sandbags", "a": Vector2(-108.5, floorf(sz)), "b": Vector2(-108.5, floorf(sz) + 6.0)})


func _fields_and_woods(lane_x: float) -> void:
	# Wheat and sunflowers between the village and the start line, and beyond the ravine.
	var r1 := Rect2(-178.0 + rng.randf_range(0.0, 8.0), 52.0 + rng.randf_range(0.0, 10.0), 50.0, 55.0)
	if rng.randf() < 0.5:
		fields.append(r1)
	else:
		sunflowers.append(r1)
	var r2 := Rect2(lane_x + 8.0, -170.0 + rng.randf_range(0.0, 10.0), 45.0, 40.0)
	if rng.randf() < 0.5:
		sunflowers.append(r2)
	else:
		fields.append(r2)
	fields.append(Rect2(-48.0, 94.0 + rng.randf_range(0.0, 8.0), 36.0, 36.0))
	sunflowers.append(Rect2(lane_x + 8.0, 52.0, 26.0, 34.0))
	fields.append(Rect2(-195.0, -170.0, 40.0, 35.0))
	woods.append(Rect2(-199.0, -36.0, 14.0, 26.0))
	woods.append(Rect2(-170.0 + rng.randf_range(-5.0, 5.0), 150.0, 45.0, 46.0))
	woods.append(Rect2(-55.0, 155.0 + rng.randf_range(0.0, 10.0), 40.0, 40.0))
	woods.append(Rect2(-75.0, -196.0, 45.0, 22.0))


## The square at the crossroads: the church on the north side, the council house south.
func _square() -> void:
	plan.append({"t": "church", "c": Vector2(0, -24), "door": "s"})
	plan.append({"t": "fence", "a": Vector2(-12.5, -32.5), "b": Vector2(12.5, -32.5), "kind": "wattle", "gaps": []})
	plan.append({"t": "khata", "c": Vector2(0, 21), "w": 13, "d": 9, "door": "n", "ruined": false})
	plan.append({"t": "well", "c": Vector2(8.5, 8.5)})
	plan.append({"t": "trees", "rect": Rect2(-13.0, -16.0, 4.0, 10.0), "kind": "poplar"})
	plan.append({"t": "trees", "rect": Rect2(9.0, -16.0, 4.0, 10.0), "kind": "poplar"})
	flats.append([Vector2(0, -24), 16.0])
	flats.append([Vector2(0, 21), 14.0])


# ---------------------------------------------------------------- mirror

func _mirror_all() -> void:
	var extra: Array = []
	for e in plan:
		extra.append(_mirror(e))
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
