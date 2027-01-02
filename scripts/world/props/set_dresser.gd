class_name SetDresser
extends RefCounted
## Decides what stands where on a generated map, and why: a household on every plot, the
## church in its walled ground, the farm yard, what the fighting left behind, hay in
## the meadows, timber and camps in the woods. Everything goes through PropField.
## The same map seed always gives the same map.

var f: PropField
var terrain
var scars
var hydro
var roads: RoadNetwork
var zones: ZoneMap
var layout: Dictionary
var houses: Array = []  # {c, th (heading of its long side; the road is at local +z), hx, hz, e}
var H := 600.0
var _r := RandomNumberGenerator.new()
var _away := 0.0        # field fences keep this far from the houses
var _taken := {}        # 8 m cells -> [[pos, radius], ...]


func build(field: PropField, ground, battle_scars, plan: Array, seed_v: int) -> void:
	f = field
	terrain = ground
	scars = battle_scars
	layout = terrain.layout
	hydro = layout.get("hydrology", null)
	roads = terrain.road_net
	zones = terrain.zone_map
	H = terrain.HALF
	_r.seed = seed_v ^ 0x5E7D
	for e in plan:
		if not e.has("half"):
			continue
		var hs: Vector2 = e["half"]
		houses.append({"c": e["c"], "th": e["th"], "hx": hs.x, "hz": hs.y, "e": e})
	for p in layout.get("tree_spots", []):
		_take(p, 0.9)
	for room in f.grid.rooms:
		for o in room.openings:
			_take(o[0], o[1])  # nothing in front of a door or a window
	_war()
	_plots()
	_road_sides()
	_fields()
	_woods()
	f.finish()


# ---------------------------------------------------------------- room to stand

func _take(p: Vector2, rad: float) -> void:
	Loading.beat()
	var k := Vector2i(floori(p.x / 8.0), floori(p.y / 8.0))
	if not _taken.has(k):
		_taken[k] = []
	_taken[k].append([p, rad])


func _in_house(p: Vector2, grow: float) -> bool:
	for h in houses:
		var d: Vector2 = p - h["c"]
		if d.length_squared() > 400.0:
			continue
		var q := d.rotated(-float(h["th"]))
		if absf(q.x) < float(h["hx"]) + grow and absf(q.y) < float(h["hz"]) + grow:
			return true
	return false


func _free(p: Vector2, rad: float, road_gap := 0.6, wall := -1.0) -> bool:
	if absf(p.x) > H - 14.0 or absf(p.y) > H - 14.0:
		return false
	if hydro != null and hydro.is_water(p, rad + 1.5):
		return false
	if roads != null and roads.distance_to_road(p) < rad + road_gap:
		return false
	if zones != null and zones.zone_at(p.x, p.y) == ZoneMap.Zone.SPAWN:
		return false
	for fl in layout.get("flags", []):
		if p.distance_to(fl[1]) < rad + 3.0:
			return false
	if _in_house(p, rad if wall < 0.0 else wall):
		return false
	var k := Vector2i(floori(p.x / 8.0), floori(p.y / 8.0))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for t in _taken.get(k + Vector2i(dx, dz), []):
				if p.distance_to(t[0]) < rad + float(t[1]):
					return false
	return true


## Puts it there if there is room. Returns whether it did.
## at_wall: it leans on the house, so only its short side needs to clear the wall.
func _put(kind: String, p: Vector2, ang: float, road_gap := 0.6, at_wall := false) -> bool:
	if not PropField.known(kind):
		return false
	var hs := PropField.half_size(kind)
	var rad := maxf(hs.x, hs.y) * 0.9
	if not _free(p, rad, road_gap, minf(hs.x, hs.y) * 0.7 if at_wall else -1.0):
		return false
	f.put(kind, p, ang)
	_take(p, rad)
	return true


## A fence or wall from a to b, in modules; leaves gaps at roads, houses, trees and water.
## miss: chance that a module is gone.
func _run(kinds: Array, a: Vector2, b: Vector2, miss := 0.08, road_gap := 0.2) -> void:
	var ln := f.module_length(kinds[0])
	var n := roundi(a.distance_to(b) / ln)
	if n < 1:
		return
	for i in range(n):
		var p0 := a.lerp(b, float(i) / n)
		var p1 := a.lerp(b, float(i + 1) / n)
		var m := (p0 + p1) * 0.5
		if _r.randf() < miss or (_away > 0.0 and _in_house(m, _away)) or not _free(m, 0.45, road_gap) or _in_house(p0, 0.1) or _in_house(p1, 0.1):
			continue
		if roads != null and (roads.distance_to_road(p0) < road_gap or roads.distance_to_road(p1) < road_gap):
			continue
		if absf(terrain.height_at(p0.x, p0.y) - terrain.height_at(p1.x, p1.y)) > ln * 0.45:
			continue
		f.span(kinds[_r.randi() % kinds.size()], p0, p1)
		_take(m, 0.5)


## Sandbags bulge towards the enemy.
func _bags(a: Vector2, b: Vector2, foe: Vector2) -> void:
	var flip := (b - a).orthogonal().dot(foe) > 0.0
	f.span(_pick(["sandbags", "sandbags_b"]), b if flip else a, a if flip else b)


func _pick(a: Array) -> String:
	return a[_r.randi() % a.size()]


func _off(m: float) -> Vector2:
	return Vector2(_r.randf_range(-m, m), _r.randf_range(-m, m))


# ---------------------------------------------------------------- the war

## What WarTraces planned. Barricades stand on the road, everything else keeps off it.
func _war() -> void:
	var war: Dictionary = layout.get("war", {})
	for w in war.get("walls", []):
		_bags(w[0], w[1], w[2])
		_take((w[0] + w[1]) * 0.5, 1.2)
	for p in war.get("props", []):
		if _put(p[0], p[1], p[2], float(p[3]) if float(p[3]) >= 0.0 else -9.0) and scars != null and str(p[0]).get_slice("_", 0) in ["grave", "stretcher", "refugee"]:
			scars.clear_plants(terrain.on_ground(Vector3(p[1].x, 0.0, p[1].y)), 1.9)
	for r in war.get("ruts", []):
		_ruts(r[0], r[1], 0.7)
	if scars != null:
		for c in war.get("craters", []):
			var at: Vector3 = terrain.on_ground(Vector3(c[0].x, 0.0, c[0].y))
			scars.clear_plants(at, float(c[1]) + 0.5)
			scars.burn_ground(at, float(c[1]) * 0.8)
			if float(c[1]) > 1.35 and _r.randf() < 0.7:
				scars.add_pool(at, float(c[1]))
	for p in war.get("pits", []):
		_take(p[0], 1.2)
	for w in war.get("wrecks", []):
		_take(w[2], 3.0)
	if scars != null:
		scars.finish_pools()


func _pick_side() -> float:
	return -1.0 if _r.randf() < 0.5 else 1.0


# ---------------------------------------------------------------- along the road

func _road_sides() -> void:
	if roads == null:
		return
	var acc := 20.0
	var last := Vector2.INF
	var last_ang := 0.0
	var wires: Array = []
	for seg in roads.segments:
		if int(seg["level"]) != RoadNetwork.Level.MAIN:
			continue
		var a: Vector2 = seg["a"]
		var b: Vector2 = seg["b"]
		var u := (b - a).normalized()
		var n := u.orthogonal()
		var L := a.distance_to(b)
		acc += L
		if acc >= 26.0:
			acc = 0.0
			var p := b + n * (float(seg["w"]) * 0.5 + 1.0)
			if (hydro == null or not hydro.is_water(p, 1.0)) and not _in_house(p, 0.6):
				var broken := _r.randf() < 0.13
				f.put("pole_broken" if broken else "pole", p, u.angle() + PI * 0.5 if not broken else _r.randf() * TAU)
				_take(p, 0.5)
				if last != Vector2.INF and not broken and last.distance_to(p) < 60.0:
					wires.append([last, last_ang, p, u.angle() + PI * 0.5])
				last = Vector2.INF if broken else p
				last_ang = u.angle() + PI * 0.5
	_wires(wires)
	# Farm tracks and lanes worn by carts.
	for seg in roads.segments:
		if int(seg["level"]) == RoadNetwork.Level.MAIN and scars != null:
			_ruts(seg["a"], seg["b"], 0.35)


## The four telegraph wires between two poles, sagging.
func _wires(list: Array) -> void:
	if list.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_LINES)
	for w in list:
		var a: Vector2 = w[0]
		var b: Vector2 = w[2]
		for i in range(8):
			var x: float = [-0.58, -0.25, 0.25, 0.58][i % 4] * PropField.SC
			var y := (6.5 if i < 4 else 6.05) * PropField.SC
			var pa := a + Vector2.from_angle(w[1]) * x
			var pb := b + Vector2.from_angle(w[3]) * x
			var va := Vector3(pa.x, terrain.height_at(a.x, a.y) + y, pa.y)
			var vb := Vector3(pb.x, terrain.height_at(b.x, b.y) + y, pb.y)
			var prev := va
			for k in range(1, 9):
				var t := k / 8.0
				var q := va.lerp(vb, t) - Vector3(0, 0.55 * 4.0 * t * (1.0 - t), 0)
				st.add_vertex(prev)
				st.add_vertex(q)
				prev = q
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.05, 0.05, 0.05, 0.55)
	mi.material_override = m
	# One mesh for the whole line, so its size counts: from high up a wire would be a black stroke on the map.
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 260.0
	m.distance_fade_max_distance = 150.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.add_child(mi)


## Two wheel ruts pressed into the ground from a to b.
func _ruts(a: Vector2, b: Vector2, strength := 0.55) -> void:
	if scars == null:
		return
	var L := a.distance_to(b)
	var u := (b - a) / maxf(L, 0.01)
	for i in range(int(L / 0.9)):
		var p := a + u * i * 0.9
		scars.stamp_track(Vector3(p.x, 0, p.y), Vector3(u.x, 0, u.y), 0.75, strength)


# ---------------------------------------------------------------- the plots

func _on(q: Dictionary, x: float, y: float) -> Vector2:
	return SettlementGen.on(q, x, y)


func _plots() -> void:
	for q in layout.get("plots", []):
		_r.seed = int(q["seed"]) ^ 0x77
		match str(q["kind"]):
			"church": _church(q)
			"green": _green(q)
			"kolkhoz": _kolkhoz(q)
			_: _homestead(q)


## One household. The street fence is boarded (or wattle), the yard is shut in on both sides, and the
## garden has only rails: one can step over them, and see from one end of the village to the other.
func _homestead(q: Dictionary) -> void:
	var w: float = float(q["w"]) * 0.5
	var d: float = q["d"]
	var yard: float = q["yard"]
	var gate: float = q["gate"]
	var h: float = q["hand"]          # the side the house stands on
	var th := SettlementGen.facing(q)
	var burnt := str(q["kind"]) == "burnt"
	var house: Vector2 = q["house"]
	var roll := _r.randf()
	var front := "fence_picket" if roll < 0.5 else ("fence_plank" if roll < 0.72 else "fence_wattle")
	var sides := "fence_wattle" if _r.randf() < 0.6 else "fence_plank"
	var gone := 0.3 if burnt else 0.03

	# Fences first: they follow the edge of the plot, corner to corner.
	var g0 := gate - 1.7
	var g1 := gate + 1.7
	_line(front, _on(q, -w, 0.0), _on(q, g0, 0.0), gone)
	_line(front, _on(q, g1, 0.0), _on(q, w, 0.0), gone)
	if not burnt:
		_gate(q, g0, g1, th)
	for sx: float in [-1.0, 1.0]:
		if sx < 0.0 and q["share"]:
			continue
		_line(sides, _on(q, sx * w, 0.0), _on(q, sx * w, yard), gone)
		_line("fence_pole", _on(q, sx * w, yard), _on(q, sx * w, d), 0.08)
	# Between the yard and the garden, so the hens stay out of the beds; and the back of the garden.
	_line("fence_wattle", _on(q, -w, yard + 3.4), _on(q, gate * 0.25 - 1.0, yard + 3.4), 0.05 + gone)
	_line("fence_wattle", _on(q, gate * 0.25 + 1.0, yard + 3.4), _on(q, w, yard + 3.4), 0.05 + gone)
	_line("fence_pole", _on(q, -w, d), _on(q, gate * 0.25 - 1.3, d), 0.08)
	_line("fence_pole", _on(q, gate * 0.25 + 1.3, d), _on(q, w, d), 0.08)

	if burnt:
		f.put("burnt_house", _on(q, house.x, house.y), th + float(q["turn"]))
		_take(_on(q, house.x, house.y), 3.4)
		_put("burnt_beams", _on(q, house.x - h * 4.6, house.y + 1.4), _r.randf() * TAU)
		_put("rubble", _on(q, house.x, house.y + 4.4), _r.randf() * TAU)
		if _r.randf() < 0.5:
			_put("shed", _on(q, q["shed"][0].x, q["shed"][0].y), th + float(q["shed"][1]), 0.0)
		return

	# The shed and what belongs to it.
	var sp: Vector2 = q["shed"][0]
	var turned := absf(float(q["shed"][1])) > 0.1
	var shed := "shed" if q["log"] or _r.randf() < 0.55 else "shed_wattle"
	_put(shed, _on(q, sp.x, sp.y), th + float(q["shed"][1]), 0.0, true)
	var hay := Vector2(-h * (w - 2.0), yard + 0.9) if not turned else Vector2(h * (w - 2.2), yard + 0.6)
	if _r.randf() < 0.55:
		_put("haystack", _on(q, hay.x, hay.y), th, 0.0)
	else:
		_put("dung", _on(q, hay.x, hay.y), th, 0.0)
	# Against the house: the firewood for the winter on the yard side, a bench under the window, the rain barrel.
	var hs := _house_half(q)
	var in_x := house.x - h * (hs.x + 0.5)
	_put("firewood", _on(q, house.x + h * 0.4, house.y + hs.y + 0.55), th, 0.0, true)
	_put("bench", _on(q, house.x + h * hs.x * 0.45, house.y - hs.y - 0.35), th, 0.0, true)
	_put("barrel", _on(q, in_x + h * 0.15, house.y + hs.y - 0.3), _r.randf() * TAU, 0.0, true)
	# At the back of the yard, as far from the well as it goes.
	_put("outhouse", _on(q, (-h if not turned else h) * (w - 1.0), yard + 2.4), th, 0.0)
	var extra := _r.randf()
	if extra < 0.3:
		_put("yard_well", _on(q, gate * 0.3, yard * 0.62), th, 0.0)
	elif extra < 0.55:
		_put("cellar", _on(q, h * (w - 2.0), yard + 1.6 if turned else yard * 0.62), th, 0.0)
	elif extra < 0.75:
		_put(_pick(["cart", "cart_b"]), _on(q, gate - signf(gate) * 0.2, yard * 0.55), th + PI * 0.5 + _r.randf_range(-0.12, 0.12), 0.0)
	_put(_pick(["chopping_block", "trough", "chopping_block", "grindstone"]), _on(q, _r.randf_range(-0.2, 0.2) * w, yard * _r.randf_range(0.62, 0.82)), th + _r.randf_range(-0.5, 0.5), 0.0)
	if _r.randf() < 0.25:
		for i in range(2):
			_put("beehives", _on(q, h * (w - 1.5 - i * 1.9), d - 1.4), th, 0.0)


## Half the ground of the house of this plot, along the street and away from it.
func _house_half(q: Dictionary) -> Vector2:
	var c := _on(q, q["house"].x, q["house"].y)
	for h in houses:
		if (h["c"] as Vector2).distance_squared_to(c) < 1.0:
			return Vector2(h["hx"], h["hz"]) if absf(float(q["turn"])) < 0.1 else Vector2(h["hz"], h["hx"])
	return Vector2(3.0, 2.0)


## Two leaves of the yard gate, standing open into the yard more often than not.
func _gate(q: Dictionary, x0: float, x1: float, th: float) -> void:
	var a := _r.randf_range(1.1, 1.7)
	for e in [[x0, 1.0], [x1, -1.0]]:
		var dir: Vector2 = (q["u"] as Vector2) * float(e[1])
		var swing := dir.rotated(a * signf(dir.cross(q["n"])))
		f.put("gate", _on(q, e[0], 0.0) + swing * 0.8, swing.angle())


## The church stands in its own walled ground at the back of the green.
func _church(q: Dictionary) -> void:
	var w: float = float(q["w"]) * 0.5
	var g := SettlementGen.GREEN
	var d: float = q["d"]
	var th := SettlementGen.facing(q)
	_line("stone_wall", _on(q, -w, g), _on(q, -1.9, g), 0.0)
	_line("stone_wall", _on(q, 1.9, g), _on(q, w, g), 0.0)
	_line("stone_wall", _on(q, -w, g), _on(q, -w, d), 0.0)
	_line("stone_wall", _on(q, w, g), _on(q, w, d), 0.04)
	_line("stone_wall", _on(q, -w, d), _on(q, w, d), 0.0)
	for i in range(18):
		var side := -1.0 if i % 2 == 0 else 1.0
		_put("crosses", _on(q, side * (w - 2.6 - (i / 2) % 3 * 2.3), g + 9.0 + (i / 6) * 5.2 + _r.randf_range(-0.4, 0.4)), th + _r.randf_range(-0.1, 0.1))
	_put("well", _on(q, -w * 0.55, 5.6), th)
	_put("notice_board", _on(q, w * 0.36, 2.4), th)
	_put("bench", _on(q, w * 0.36 + 2.4, 3.6), th)
	_put(_pick(["cart", "cart_b"]), _on(q, w * 0.1 + 3.0, 8.4), th + _r.randf_range(0.2, 0.5))


func _green(q: Dictionary) -> void:
	var th := SettlementGen.facing(q)
	_put("well", _on(q, 1.0, 5.4), th)
	_put("trough", _on(q, 3.6, 6.0), th)
	_put("notice_board", _on(q, -6.0, 2.2), th)
	_put("bench", _on(q, -8.4, 7.2), th)


## The collective farm: barns, machines drawn up in a row, ricks behind, and an open yard to turn a wagon in.
func _kolkhoz(q: Dictionary) -> void:
	var w: float = float(q["w"]) * 0.5
	var d: float = q["d"]
	var th := SettlementGen.facing(q)
	_line("fence_pole", _on(q, -w, 0.0), _on(q, -12.0, 0.0), 0.05)
	_line("fence_pole", _on(q, -5.0, 0.0), _on(q, w, 0.0), 0.05)
	_line("fence_pole", _on(q, -w, 0.0), _on(q, -w, d), 0.05)
	_line("fence_pole", _on(q, -w, d), _on(q, w, d), 0.1)
	_line("fence_pole", _on(q, w, 0.0), _on(q, w, d), 0.1)
	_put("tractor", _on(q, 8.0, 7.0), th + 0.12)
	_put("drums", _on(q, 11.8, 6.0), th)
	for i in range(3):
		_put(["cart", "cart_b", "cart"][i], _on(q, -20.0 + i * 3.2, 11.0), th + PI * 0.5 + _r.randf_range(-0.06, 0.06))
	_put("harrow", _on(q, 1.0, 5.6), th + _r.randf_range(-0.2, 0.2))
	_put("harrow", _on(q, 4.2, 5.8), th + _r.randf_range(-0.2, 0.2))
	for i in range(4):
		_put("haystack_b", _on(q, -w + 5.0 + i * 5.4, d - 3.6), th)
	_put("logs", _on(q, 10.0, 34.0), th)
	_put("trough", _on(q, 14.4, 15.0), th + PI * 0.5)
	_put("trough", _on(q, 14.4, 18.4), th + PI * 0.5)
	_put("shed", _on(q, -w + 5.0, 18.0), th - PI * 0.5)
	# The supply dump somebody set up in the shade of the barn and left in a hurry.
	for i in range(4):
		_put(["crate_stack", "ammo_su", "crate", "jerrycans"][i], _on(q, -13.0 + i * 2.1, 26.4), th + _r.randf_range(-0.08, 0.08))


## A fence that runs true from corner to corner. Only roads, water and buildings break it.
func _line(kind: String, a: Vector2, b: Vector2, miss := 0.0) -> void:
	if not PropField.known(kind) or a.distance_to(b) < 0.7:
		return
	var n := maxi(1, roundi(a.distance_to(b) / f.module_length(kind)))
	for i in range(n):
		var p0 := a.lerp(b, float(i) / n)
		var p1 := a.lerp(b, float(i + 1) / n)
		var m := (p0 + p1) * 0.5
		if _r.randf() < miss or _in_house(m, 0.0) or _in_house(p0, -0.1) or _in_house(p1, -0.1):
			continue
		# Never spawn yard fences across house doorways or window openings!
		var blocked_opening := false
		var tk := Vector2i(floori(m.x / 8.0), floori(m.y / 8.0))
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for t in _taken.get(tk + Vector2i(dx, dz), []):
					if m.distance_to(t[0]) < 0.35 + float(t[1]):
						blocked_opening = true
						break
				if blocked_opening:
					break
			if blocked_opening:
				break
		if blocked_opening:
			continue
		if roads.distance_to_road(m) < 0.3 or (hydro != null and hydro.is_water(m, 0.8)):
			continue
		var tree := false
		for t in terrain.layout.get("tree_spots", []):
			if m.distance_squared_to(t) < 0.12:
				tree = true
				break
		if not tree:
			f.span(kind, p0, p1)
			_take(m, 0.25)


# ---------------------------------------------------------------- countryside

func _fields() -> void:
	_away = 9.0
	for pc in layout.get("parcels", []):
		var poly: PackedVector2Array = pc["poly"]
		var kind := str(pc["kind"])
		var c: Vector2 = pc["center"]
		var ang: float = pc["angle"]
		if kind == "wheat" or (kind == "pasture" and _r.randf() < 0.6 and float(pc["area"]) > 1400.0):
			# Haycocks in rows on the mown part, as they were left when the war came.
			var rows := 2 if kind == "pasture" else 0
			var hay := 0
			for i in range(rows):
				for j in range(_r.randi_range(2, 4)):
					var p := c + Vector2((j - 1.5) * 11.0, (i - 0.5) * 12.0).rotated(ang) + _off(1.6)
					if Geometry2D.is_point_in_polygon(p, poly) and _r.randf() < 0.8:
						hay += 1 if _put(_pick(["haystack", "haystack_b"]), p, _r.randf() * TAU) else 0
			if hay > 1 and _r.randf() < 0.4:
				# The hay cart left standing between the rows.
				_put(_pick(["cart", "cart_b"]), c + Vector2(_r.randf_range(-8.0, 8.0), 0.0).rotated(ang), ang + PI * 0.5)
		if kind == "pasture" and _r.randf() < 0.25:
			_put("trough", c + _off(6.0), ang)
		elif kind == "orchard":
			for i in range(3):
				_put("beehives", c + Vector2((i - 1) * 2.4, 0.0).rotated(ang), ang)


func _woods() -> void:
	_away = 0.0
	for r in layout.get("woods", []):
		var area: float = r.size.x * r.size.y
		for i in range(clampi(int(area / 260.0), 3, 22)):
			var p := Vector2(_r.randf_range(r.position.x, r.end.x), _r.randf_range(r.position.y, r.end.y))
			_put("fallen_log", p, _r.randf() * TAU)


# ---------------------------------------------------------------- the winter steppe

## The open snow of a map made from a blueprint: yards round the houses, snow fences along the roads, ricks in
## the fields, timber at the woods and what the retreat left on the road. Returns the rifle pits, [place, facing].
var snow := true  # build_steppe: a winter map


func build_steppe(field: PropField, ground, battle_scars, seed_v: int, winter := true) -> Array:
	snow = winter
	f = field
	terrain = ground
	scars = battle_scars
	layout = terrain.layout
	H = terrain.HALF
	_r.seed = seed_v ^ 0x3A1F
	var bp = terrain.blueprint
	for e in layout.get("blueprint_buildings", []):
		var hs: Vector2 = e.get("half", Vector2(4.5, 3.5))
		houses.append({"c": e["c"], "th": float(e.get("th", 0.0)), "hx": hs.x, "hz": hs.y, "e": e})
	for p in layout.get("tree_spots", []):
		_take(p, 0.9)
	var lanes: Array = []  # {pts, w}
	for rd in bp.roads:
		var main_road := int(rd["tier"]) == 1
		lanes.append({"pts": terrain._smooth_road_chain(rd["pts"]), "w": 6.5 if main_road else 4.5, "main": main_road})
	var pits: Array = []
	for i in range(houses.size()):
		_winter_yard(houses[i])
	for l in lanes:
		_winter_road(l)
	for s in bp.settlements:
		_village_edge(s, pits)
	for fl in layout.get("flags", []):
		for side: float in [-1.0, 1.0]:
			for k in range(3):
				var p: Vector2 = fl[1] + Vector2(side * _r.randf_range(24.0, 34.0), (k - 1) * 11.0 + _r.randf_range(-3.0, 3.0))
				if _clear(p, 1.6):
					pits.append([p, Vector2(side, 0.0)])
					_take(p, 1.6)
	_winter_fields()
	f.finish()
	return pits


## Room for it, and not on a road (these maps have no road network to ask).
func _clear(p: Vector2, rad: float) -> bool:
	if terrain.road_coverage(p.x, p.y) > 0.08 or terrain.slope_at(p.x, p.y) > 0.5:
		return false
	return _free(p, rad)


func _stand(kind: String, p: Vector2, ang: float) -> bool:
	if not PropField.known(kind):
		return false
	var hs := PropField.half_size(kind)
	return _clear(p, maxf(hs.x, hs.y) * 0.9) and _put(kind, p, ang)


func _rail(kind: String, a: Vector2, b: Vector2, miss: float) -> void:
	var n := maxi(1, roundi(a.distance_to(b) / f.module_length(kind)))
	for i in range(n):
		var p0 := a.lerp(b, float(i) / n)
		var p1 := a.lerp(b, float(i + 1) / n)
		var m := (p0 + p1) * 0.5
		if terrain.road_coverage(p0.x, p0.y) < 0.08 and terrain.road_coverage(p1.x, p1.y) < 0.08 and terrain.road_coverage(m.x, m.y) < 0.08:
			_run([kind], p0, p1, miss)


## A yard behind the house: wattle on three sides, open to the street, with the wood for the winter in it.
func _winter_yard(h: Dictionary) -> void:
	var th: float = h["th"]
	var u := Vector2.from_angle(th)
	var v := u.orthogonal()
	var c: Vector2 = h["c"]
	# The yard lies on the side away from the road.
	var out := 1.0 if terrain.road_coverage((c + v * 9.0).x, (c + v * 9.0).y) <= terrain.road_coverage((c - v * 9.0).x, (c - v * 9.0).y) else -1.0
	v *= out
	var w: float = float(h["hx"]) + _r.randf_range(3.5, 5.0)
	var d: float = float(h["hz"]) + _r.randf_range(9.0, 13.0)
	var kind := _pick(["fence_wattle", "fence_pole", "fence_wattle"])
	var gate := _r.randf_range(-0.4, 0.4) * w
	_rail(kind, c - u * w, c - u * w + v * d, 0.1)
	_rail(kind, c + u * w, c + u * w + v * d, 0.1)
	_rail(kind, c - u * w + v * d, c + u * (gate - 1.6) + v * d, 0.1)
	_rail(kind, c + u * (gate + 1.6) + v * d, c + u * w + v * d, 0.1)
	_stand("firewood", c + u * (w - 2.2) + v * (d * 0.62), th + PI * 0.5)
	if _r.randf() < 0.6:
		_stand(_pick(["shed", "shed_wattle"]), c - u * (w - 3.4) + v * (d - 3.4), th)
	if _r.randf() < 0.45:
		_stand(_pick(["haystack", "haystack_b"]), c + u * (w * 0.3) + v * (d - 3.2), 0.0)
	if _r.randf() < 0.3:
		_stand(_pick(["cart", "cart_b"]), c + u * (w * 0.2) + v * (float(h["hz"]) + 3.6), th + 0.4)


## Telegraph poles and wires on one side of the main road, snow fences on its windward side, and here and
## there a machine that got no further.
func _winter_road(l: Dictionary) -> void:
	var pts: PackedVector2Array = l["pts"]
	var half: float = float(l["w"]) * 0.5
	var acc := 14.0
	var fence_in := 30.0
	var wreck_in := _r.randf_range(45.0, 80.0)
	var last := Vector2.INF
	var last_ang := 0.0
	var wires: Array = []
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var len := a.distance_to(b)
		if len < 0.01:
			continue
		var u := (b - a) / len
		var n := u.orthogonal()
		var steps := maxi(1, ceili(len / 2.0))
		for k in range(steps):
			var p := a.lerp(b, float(k + 1) / steps)
			var ds := len / steps
			acc += ds
			fence_in -= ds
			wreck_in -= ds
			if absf(p.x) > H - 16.0 or absf(p.y) > H - 16.0:
				last = Vector2.INF
				continue
			if bool(l["main"]) and acc >= 26.0:
				acc = 0.0
				var q := p + n * (half + 2.4)
				if not _in_house(q, 0.6):
					var broken := _r.randf() < 0.13
					var ang := u.angle() + PI * 0.5
					f.put("pole_broken" if broken else "pole", q, _r.randf() * TAU if broken else ang)
					_take(q, 0.5)
					if last != Vector2.INF and not broken and last.distance_to(q) < 60.0:
						wires.append([last, last_ang, q, ang])
					last = Vector2.INF if broken else q
					last_ang = ang
			if fence_in <= 0.0 and snow:
				# A snow fence: a few boards across the wind, a dozen paces off the road.
				fence_in = _r.randf_range(30.0, 58.0)
				var o := p - n * (half + _r.randf_range(9.0, 13.0))
				var L := _r.randf_range(9.0, 17.0)
				if houses.all(func(h): return o.distance_to(h["c"]) > 24.0):
					_rail("fence_plank_b", o - u * L * 0.5, o + u * L * 0.5, 0.12)
			if wreck_in <= 0.0:
				wreck_in = _r.randf_range(70.0, 125.0)
				var side := _pick_side()
				_stand(_pick(["truck", "truck", "cart", "cart_b", "wreck_t26", "wreck_bt7", "wreck_pz38t"]), p + n * side * (half + _r.randf_range(4.2, 6.5)), u.angle() + PI * 0.5 + _r.randf_range(-0.5, 0.5))
	_wires(wires)


## The garrison dug in at the end of the village: rifle pits to the west and east, wire in front of them.
func _village_edge(s: Dictionary, pits: Array) -> void:
	var c: Vector2 = s["center"]
	var rad: float = float(s["radius"])
	for side: float in [-1.0, 1.0]:
		for k in range(4):
			var a := (k - 1.5) * 0.28
			var dir := Vector2(side * cos(a), sin(a))
			var p := c + dir * (rad + 9.0)
			if _clear(p, 1.6):
				pits.append([p, dir])
				_take(p, 1.6)
		var m := c + Vector2(side * (rad + 27.0), _r.randf_range(-8.0, 8.0))
		_rail("wire", m - Vector2(0.0, 13.0), m + Vector2(0.0, 13.0), 0.12)
		_stand("hedgehog", c + Vector2(side * (rad + 22.0), -9.0 + _off(2.0).y), _r.randf() * TAU)
		_stand("hedgehog", c + Vector2(side * (rad + 22.0), 9.0 + _off(2.0).y), _r.randf() * TAU)


## Ricks left out in the fields, two or three together, and felled timber by the edge of the woods.
func _winter_fields() -> void:
	var step := 64.0
	var x := -H + 50.0
	while x < H - 50.0:
		var z := -H + 50.0
		while z < H - 50.0:
			var p := Vector2(x, z) + _off(24.0)
			z += step
			var near_wood: bool = (layout.get("woods", []) as Array).any(func(w): return (w as Rect2).grow(9.0).has_point(p))
			if near_wood:
				_stand("logs", p, _r.randf() * TAU)
				_stand("fallen_log", p + _off(9.0), _r.randf() * TAU)
			elif _r.randf() < 0.55:
				for k in range(_r.randi_range(2, 3)):
					_stand(_pick(["haystack", "haystack_b"]), p + Vector2.from_angle(k * 2.1 + x) * 5.5, 0.0)
			elif _r.randf() < 0.5:
				var u := Vector2.from_angle(_r.randf() * TAU)
				_rail("fence_pole", p - u * 11.0, p + u * 11.0, 0.18)
		x += step
