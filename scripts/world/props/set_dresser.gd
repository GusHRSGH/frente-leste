class_name SetDresser
extends RefCounted
## Decides what stands where on a generated map, and why: yards round the houses, stores
## and works round the trenches, wrecks along the road where columns were caught, hay in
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
	_military()
	_road_sides()
	_yards()
	_villages()
	_fields()
	_woods()
	f.finish()


# ---------------------------------------------------------------- room to stand

func _take(p: Vector2, rad: float) -> void:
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
func _wall(a: Vector2, b: Vector2, foe: Vector2, miss := 0.08, road_gap := 0.2) -> void:
	if (b - a).orthogonal().dot(foe) > 0.0:
		_run(["sandbags", "sandbags_b"], b, a, miss, road_gap)
	else:
		_run(["sandbags", "sandbags_b"], a, b, miss, road_gap)


func _bags(a: Vector2, b: Vector2, foe: Vector2) -> void:
	var flip := (b - a).orthogonal().dot(foe) > 0.0
	f.span(_pick(["sandbags", "sandbags_b"]), b if flip else a, a if flip else b)


func _pick(a: Array) -> String:
	return a[_r.randi() % a.size()]


func _off(m: float) -> Vector2:
	return Vector2(_r.randf_range(-m, m), _r.randf_range(-m, m))


# ---------------------------------------------------------------- the front

func _military() -> void:
	var crossings: Array = layout.get("river_crossings", [])
	for t in layout.get("trenches", []):
		var a: Vector2 = t[0]
		var b: Vector2 = t[1]
		var mid := (a + b) * 0.5
		var u := (b - a).normalized()
		var foe := u.orthogonal()  # towards the crossing it guards
		var best := INF
		for cr in crossings:
			if mid.distance_to(cr["pos"]) < best:
				best = mid.distance_to(cr["pos"])
				foe = u.orthogonal() * signf(u.orthogonal().dot(cr["pos"] - mid))
		if foe == Vector2.ZERO:
			foe = u.orthogonal()
		var side_su := mid.x > 0.0  # the Soviet side of the map
		var ammo := "ammo_su" if side_su else "ammo_de"
		# Parapet: sandbags on the lip that faces the enemy, with gaps to climb out.
		_wall(a + foe * 3.0 + u * 1.0, b + foe * 3.0 - u * 1.0, foe, 0.24)
		# Timbered rear wall and duckboards.
		_run_free("revetment", a - foe * 1.65, b - foe * 1.65, 0.12)
		_run_free("revetment", a + foe * 1.55, b + foe * 1.55, 0.12)
		var L := a.distance_to(b)
		for i in range(int(L / 1.5)):
			if _r.randf() < 0.75:
				f.put("duckboard", a + u * (0.75 + i * 1.5), u.angle() + _r.randf_range(-0.05, 0.05))
		# Gun pit at each end: a half ring of sandbags.
		for e in [[a, -1.0], [b, 1.0]]:
			var c: Vector2 = e[0] + u * float(e[1]) * 4.6 + foe * 1.2
			if not _free(c, 2.6):
				continue
			for k in range(3):
				var g := foe.angle() + (k - 1) * 0.95
				var d := Vector2(cos(g), sin(g))
				var o := c + d * 2.3
				var w := d.orthogonal() * 1.32
				_bags(o - w, o + w, d)
			_take(c, 3.0)
			f.put("ammo_open", c - foe * 1.0 + u * 0.9, _r.randf() * TAU)
		# Stores a few steps behind.
		# One dump, stacked in a row the way a supply party leaves it.
		var dump := mid - foe * 6.5 + u * _r.randf_range(-7.0, 7.0)
		for i in range(5):
			_put(["crate_stack", ammo, ammo, "crate", "jerrycans"][i], dump + u * (i - 2) * 1.9, u.angle() + _r.randf_range(-0.08, 0.08))
		# Wire well in front, with a lane left open.
		var wa := mid + foe * 13.0
		_run(["wire"], wa - u * 15.0, wa - u * 3.0, 0.06)
		_run(["wire"], wa + u * 3.0, wa + u * 15.0, 0.06)
	# The crossings: obstacles beside the road, never on it.
	for cr in crossings:
		var cp: Vector2 = cr["pos"]
		var dir: Vector2 = (cr["dir"] as Vector2).normalized()
		var n := dir.orthogonal()
		for s in [-1.0, 1.0]:
			var base: Vector2 = cp + dir * s * 24.0
			for i in range(7):
				var q: Vector2 = base + n * (i - 3) * 3.6 + _off(0.4)
				_put("hedgehog", q, _r.randf() * TAU, 0.9)
			for q in [base + n * 6.0 + dir * s * 5.0, base - n * 6.0 + dir * s * 5.0]:
				var w: Vector2 = n * f.module_length("sandbags")
				_wall(q - w, q + w, -dir * s, 0.0, 0.5)
				_put("crate", q + dir * s * 1.7 + n, dir.angle(), 0.5)


func _pick_side() -> float:
	return -1.0 if _r.randf() < 0.5 else 1.0


func _run_free(kind: String, a: Vector2, b: Vector2, miss: float) -> void:
	var n := maxi(1, roundi(a.distance_to(b) / (2.0 * PropField.SC)))
	for i in range(n):
		if _r.randf() >= miss:
			f.put(kind, a.lerp(b, (i + 0.5) / n), (b - a).angle())


# ---------------------------------------------------------------- along the road

func _road_sides() -> void:
	if roads == null:
		return
	var acc := 20.0
	var since_wreck := 60.0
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
		since_wreck += L
		if acc >= 26.0:
			acc = 0.0
			var p := b + n * (float(seg["w"]) * 0.5 + 1.9)
			if (hydro == null or not hydro.is_water(p, 1.0)) and not _in_house(p, 0.6):
				var broken := _r.randf() < 0.13
				f.put("pole_broken" if broken else "pole", p, u.angle() + PI * 0.5 if not broken else _r.randf() * TAU)
				_take(p, 0.5)
				if last != Vector2.INF and not broken and last.distance_to(p) < 60.0:
					wires.append([last, last_ang, p, u.angle() + PI * 0.5])
				last = Vector2.INF if broken else p
				last_ang = u.angle() + PI * 0.5
		# Every couple of hundred metres, what an air attack left of a column.
		if since_wreck >= 170.0 and _r.randf() < 0.6:
			var mid := (a + b) * 0.5
			var side := _pick_side()
			var c := mid + n * side * (float(seg["w"]) * 0.5 + _r.randf_range(3.2, 5.5))
			# Pushed off the road, still pointing the way it was going, its load beside the tailboard.
			var ang := u.angle() + PI * 0.5 + _r.randf_range(-0.35, 0.35)
			if _put("truck", c, ang):
				since_wreck = 0.0
				var back := c - u * 3.2
				for i in range(4):
					_put(["crate", "ammo_su", "drums", "crate"][i], back - u * (i / 2) * 1.5 + n * side * ((i % 2) * 1.6 - 0.8), u.angle() + _r.randf_range(-0.5, 0.5))
				if _r.randf() < 0.6:
					_put(_pick(["cart", "cart_b"]), c - u * 9.0, ang)
				_ruts(c, mid + u * 14.0)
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


# ---------------------------------------------------------------- houses

func _yards() -> void:
	for h in houses:
		var t := str(h["e"]["t"])
		if h["e"].has("ruin"):
			_burnt_yard(h)
		elif t == "modular_civic":
			_churchyard(h)
		elif t == "modular_house":
			_yard(h)
		elif t in ["modular_barn", "modular_shed"]:
			_barnyard(h)


func _w(h: Dictionary, x: float, z: float) -> Vector2:
	return h["c"] + Vector2(x, z).rotated(h["th"])


func _yard(h: Dictionary) -> void:
	var hx: float = h["hx"]
	var hz: float = h["hz"]
	var th: float = h["th"]
	var log_house := str(h["e"].get("style", "")) in ["log", "timber"]
	var fence: Array = ["fence_plank", "fence_plank", "fence_plank_b"] if log_house else ["fence_wattle"]
	if _r.randf() < 0.22:
		fence = ["fence_pole"]
	elif _r.randf() < 0.05:
		fence = ["stone_wall"]
	var x0 := -hx - _r.randf_range(2.2, 3.6)
	var x1 := hx + _r.randf_range(2.2, 4.2)
	var back := -hz - _r.randf_range(5.0, 9.0)
	var front := hz + 0.5
	# Leaning on the walls first, then the things out in the yard, the fence last.
	var side := _pick_side()
	if not _put("firewood", _w(h, side * (hx + 0.8), -hz * 0.3), th + PI * 0.5, 0.6, true):
		_put("firewood", _w(h, 0.0, -hz - 0.8), th, 0.6, true)
	if not _put("bench", _w(h, -side * hx * 0.5, hz + 0.45), th, 0.0, true):
		_put("bench", _w(h, side * hx * 0.5, hz + 0.45), th, 0.0, true)
	_put("barrels", _w(h, side * (hx - 0.35), hz + 0.6), th, 0.0, true)
	_put("outhouse", _w(h, side * (hx + 0.6), back + 1.3), th)
	# Behind the house: hay or hives against the back fence; the cart stands at the side, shafts to the lane.
	if _r.randf() < 0.55:
		_put("haystack_b", _w(h, -side * hx * 0.6, back + 2.0), th)
	else:
		for i in range(2):
			_put("beehives", _w(h, -side * (hx * 0.75 - i * 1.7), back + 1.2), th)
	if _r.randf() < 0.4:
		_put(_pick(["cart", "cart_b"]), _w(h, -side * (hx + 1.7), _r.randf_range(-0.6, 0.6)), th + PI * 0.5 + _r.randf_range(-0.12, 0.12))
	_run(fence, _w(h, x0, back), _w(h, x1, back))
	_run(fence, _w(h, x0, front), _w(h, x0, back), 0.05)
	_run(fence, _w(h, x1, front), _w(h, x1, back), 0.08)
	_run(fence, _w(h, x0, front), _w(h, -hx, front), 0.0)
	layout["gardens"] = layout.get("gardens", [])
	layout["gardens"].append({"c": _w(h, 0.0, (back - hz) * 0.5), "th": th, "hx": (x1 - x0) * 0.32, "hz": (-hz - back) * 0.32})
	# The path from the door to the lane.
	if scars != null:
		var p0 := _w(h, 0.0, hz)
		var p1 := _w(h, 0.0, hz + 4.0)
		for i in range(6):
			var q := p0.lerp(p1, i / 5.0)
			scars.stamp_track(Vector3(q.x, 0, q.y), Vector3(1, 0, 0), 0.0, 0.42)


## Only the stove and its chimney are left standing.
func _burnt_yard(h: Dictionary) -> void:
	var c: Vector2 = h["c"]
	f.put("burnt_house", c, h["th"])
	for i in range(2):
		_put("rubble", _w(h, [-4.2, 4.0][i], _r.randf_range(-1.5, 1.5)), _r.randf() * TAU, 0.2)
	_run(["fence_plank_b", "fence_wattle"], _w(h, -5.5, -6.5), _w(h, 5.5, -6.5), 0.45)
	_run(["fence_plank_b", "fence_wattle"], _w(h, -5.5, 2.5), _w(h, -5.5, -6.5), 0.45)


func _barnyard(h: Dictionary) -> void:
	var hx: float = h["hx"]
	var hz: float = h["hz"]
	var th: float = h["th"]
	var side := _pick_side()
	# Hay along the back wall, timber at one end, the wagons drawn up at the other.
	for i in range(2 if hx > 4.0 else 1):
		_put("haystack", _w(h, side * (hx * 0.5 - i * 3.6), -hz - 2.2), th)
	_put("logs", _w(h, side * (hx + 1.9), -hz * 0.3), th + PI * 0.5)
	if hx > 4.0:
		for i in range(2):
			_put(["cart", "cart_b"][i], _w(h, -side * (hx + 2.2 + i * 2.6), 0.4), th + PI * 0.5 + _r.randf_range(-0.1, 0.1))
		if _r.randf() < 0.45 and _put("tractor", _w(h, side * hx * 0.5, hz + 2.2), th + _r.randf_range(-0.2, 0.2), 0.3):
			_put("drums", _w(h, side * (hx * 0.5 + 3.0), hz + 0.9), th, 0.2)
	_put("trough", _w(h, -side * hx * 0.5, -hz - 1.6), th)
	_run(["fence_pole"], _w(h, -hx - 6.5, -hz - 6.0), _w(h, hx + 6.5, -hz - 6.0), 0.1)
	_run(["fence_pole"], _w(h, -hx - 6.5, -hz - 6.0), _w(h, -hx - 6.5, hz), 0.1)


func _churchyard(h: Dictionary) -> void:
	var hx: float = float(h["hx"]) + 6.0
	var hz: float = float(h["hz"]) + 7.0
	for i in range(10):
		_put("crosses", _w(h, -hx + 2.6 + (i / 2) * (hx * 2.0 - 5.2) / 4.0, -hz + 1.9 + (i % 2) * 2.4), h["th"])
	var c := [_w(h, -hx, hz), _w(h, -hx, -hz), _w(h, hx, -hz), _w(h, hx, hz)]
	for i in range(3):
		_run(["stone_wall"], c[i], c[i + 1], 0.07)


## Between the houses: the well on the green, and the lots that burnt down, on the street like the others.
func _villages() -> void:
	for s in layout.get("settlements", []):
		var c: Vector2 = s["center"]
		var rad: float = s["radius"]
		var tier := str(s["tier"])
		for i in range(12):
			if _put("well", c + _off(rad * 0.35), _r.randf() * TAU, 0.8):
				break
		var want := 4 if tier == "town" else (2 if tier == "village" else 0)
		if roads == null or want == 0:
			continue
		var segs: Array = roads.segments.filter(func(g): return ((g["a"] + g["b"]) * 0.5 as Vector2).distance_to(c) < rad * 0.9)
		for i in range(want * 12):
			if want <= 0 or segs.is_empty():
				break
			var g: Dictionary = segs[_r.randi() % segs.size()]
			var u: Vector2 = (g["b"] - g["a"]).normalized()
			var side := _pick_side()
			var n := u.orthogonal() * side
			var p: Vector2 = (g["a"] + g["b"]) * 0.5 + n * (float(g["w"]) * 0.5 + 6.0)
			if not _free(p, 5.0, 1.0):
				continue
			# Its front looks at the street.
			var ang := u.angle() if side < 0.0 else u.angle() + PI
			if _put("burnt_house", p, ang, 0.5):
				want -= 1
				_put("rubble", p + u * 4.4, _r.randf() * TAU, 0.3)
				_run(["fence_plank_b", "fence_wattle"], p + n * 5.0 - u * 5.0, p + n * 5.0 + u * 5.0, 0.4)


# ---------------------------------------------------------------- countryside

func _fields() -> void:
	_away = 9.0
	for pc in layout.get("parcels", []):
		var poly: PackedVector2Array = pc["poly"]
		var kind := str(pc["kind"])
		var c: Vector2 = pc["center"]
		var ang: float = pc["angle"]
		if kind in ["pasture", "wheat"] and poly.size() == 4:
			# Haycocks in rows on the mown part, as they were left when the war came.
			var rows := 2 if kind == "pasture" else 1
			var hay := 0
			for i in range(rows):
				for j in range(_r.randi_range(2, 4)):
					var p := c + Vector2((j - 1.5) * 11.0, (i - 0.5) * 12.0).rotated(ang) + _off(1.6)
					if Geometry2D.is_point_in_polygon(p, poly) and _r.randf() < 0.8:
						hay += 1 if _put(_pick(["haystack", "haystack_b"]), p, _r.randf() * TAU) else 0
			if hay > 1 and _r.randf() < 0.4:
				# The hay cart left standing between the rows.
				_put(_pick(["cart", "cart_b"]), c + Vector2(_r.randf_range(-8.0, 8.0), 0.0).rotated(ang), ang + PI * 0.5)
		if kind == "pasture":
			var fenced := _r.randf() < 0.3  # the rest is open common
			for i in range(4):
				if fenced and _r.randf() < 0.65:
					_run(["fence_pole"], poly[i], poly[(i + 1) % 4], 0.1)
			if fenced:
				_put("trough", poly[0].lerp(c, 0.18), ang)
		elif kind == "orchard":
			for i in range(3):
				_put("beehives", c + Vector2((i - 1) * 2.4, 0.0).rotated(ang), ang)
		elif kind == "vegetable":
			for i in range(4):
				if _r.randf() < 0.7:
					_run(["fence_wattle"], poly[i], poly[(i + 1) % 4], 0.1)


func _woods() -> void:
	_away = 0.0
	for r in layout.get("woods", []):
		var area: float = r.size.x * r.size.y
		for i in range(clampi(int(area / 260.0), 3, 22)):
			var p := Vector2(_r.randf_range(r.position.x, r.end.x), _r.randf_range(r.position.y, r.end.y))
			_put("fallen_log", p, _r.randf() * TAU)
