extends RefCounted
## Ruined farmsteads, trees and haystacks outside the villages.
## Every solid piece is an axis-aligned box so the nav grid and cover map stay exact.

const MASK_WORLD := 1

const C_GROUND := Color(0.20, 0.17, 0.12)
const C_ROAD := Color(0.27, 0.23, 0.17)
const C_STONE := Color(0.36, 0.35, 0.33)
const C_PLASTER := Color(0.42, 0.39, 0.34)
const C_RUIN := Color(0.30, 0.28, 0.26)
const C_HEDGE := Color(0.20, 0.26, 0.16)
const C_CRATE := Color(0.36, 0.28, 0.18)
const C_WRECK := Color(0.21, 0.23, 0.21)
const C_TRUNK := Color(0.16, 0.14, 0.12)

const WALL_T := 0.3

var root: Node3D
var grid
var terrain
var base_y := 0.0  # ground height under what is being placed
var _materials := {}
var _rng := RandomNumberGenerator.new()


func build(parent: Node3D, nav_grid, ground) -> void:
	root = Node3D.new()
	root.name = "Village"
	parent.add_child(root)
	grid = nav_grid
	terrain = ground
	_rng.seed = 1941
	base_y = 0.0
	if bool(terrain.layout.get("flat_sandbox", false)):
		return  # the empty field really is empty: the player builds it
	_outskirts()


func _mat(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var bright := maxf(color.r, maxf(color.g, color.b))
		var kind := "log_wood"
		if bright > 0.58:
			kind = "plaster"
		elif color.r > color.g * 1.25 and color.r > color.b * 1.3:
			kind = "brick"
		elif absf(color.r - color.g) < 0.05 and absf(color.g - color.b) < 0.05:
			kind = "ruin_stucco" if bright > 0.25 else "fence_wood"
		elif color.g > color.r * 1.1:
			kind = "fence_wood"
		_materials[color] = MaterialLibrary.get_triplanar_material(kind, color.lerp(Color.WHITE, 0.35), 0.45)
	return _materials[color]


func add_box(center: Vector3, size: Vector3, color: Color, vaultable := false) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = MASK_WORLD
	body.collision_mask = 0
	body.position = center + Vector3(0.0, base_y, 0.0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	mesh.material_override = _mat(color)
	body.add_child(mesh)
	root.add_child(body)
	if vaultable:
		grid.vault_box(center, size)
	elif center.y - size.y * 0.5 < 0.5:
		grid.block_box(center, size)


func _wall_x(z: float, x0: float, x1: float, h: float, t: float, color: Color) -> void:
	add_box(Vector3((x0 + x1) * 0.5, h * 0.5, z), Vector3(x1 - x0, h, t), color, h <= 1.0 and t <= 0.5)


func _wall_z(x: float, z0: float, z1: float, h: float, t: float, color: Color) -> void:
	add_box(Vector3(x, h * 0.5, (z0 + z1) * 0.5), Vector3(t, h, z1 - z0), color, h <= 1.0 and t <= 0.5)


## Coherent lived-in rural house: bright weathered plaster, pitched terracotta/slate roof,
## brick chimney, wooden window/door trim, dirt yard & wooden perimeter fence.
func _house(cx: float, cz: float, w: float, d: float, door_side: String,
		window_sides: Array, h: float, color: Color, add_yard: bool = false) -> void:
	var sides := {
		"north": [true, cz - d * 0.5, cx - w * 0.5 - WALL_T * 0.5, cx + w * 0.5 + WALL_T * 0.5, cx],
		"south": [true, cz + d * 0.5, cx - w * 0.5 - WALL_T * 0.5, cx + w * 0.5 + WALL_T * 0.5, cx],
		"west": [false, cx - w * 0.5, cz - d * 0.5, cz + d * 0.5, cz],
		"east": [false, cx + w * 0.5, cz - d * 0.5, cz + d * 0.5, cz],
	}
	for side in sides:
		var s: Array = sides[side]
		var along_x: bool = s[0]
		var fixed: float = s[1]
		var s0: float = s[2]
		var s1: float = s[3]
		var mid: float = s[4]
		var openings: Array = []
		if side == door_side:
			var dc := floorf(mid) + 0.5
			openings.append([dc - 0.7, dc + 0.7, 0.0, minf(2.2, h)])
		elif window_sides.has(side) and h > 2.0:
			var span := s1 - s0
			openings.append([mid - span * 0.25 - 0.6, mid - span * 0.25 + 0.6, 0.80, 1.85])
			openings.append([mid + span * 0.25 - 0.6, mid + span * 0.25 + 0.6, 0.80, 1.85])
		_wall_line(along_x, fixed, s0, s1, openings, h, color)

	# Pitched terracotta / aged slate roof + brick chimney (gives every house real architectural silhouette)
	if h >= 2.2:
		var roof_col := Color(0.62, 0.34, 0.24) if int(absf(cx + cz)) % 2 == 0 else Color(0.36, 0.38, 0.40)
		var roof_mat := MaterialLibrary.get_triplanar_material("roof_tile", roof_col.lerp(Color.WHITE, 0.25), 0.55)
		var ridge_h := 1.45
		var over := 0.45
		var half_d := d * 0.5 + over
		var slope_len := sqrt(half_d * half_d + ridge_h * ridge_h)
		var slope_ang := atan2(ridge_h, half_d)
		for side_s in [-1.0, 1.0]:
			var rmi := MeshInstance3D.new()
			var rbm := BoxMesh.new()
			rbm.size = Vector3(w + over * 2.0, 0.16, slope_len)
			rmi.mesh = rbm
			rmi.material_override = roof_mat
			rmi.position = Vector3(cx, base_y + h + ridge_h * 0.5, cz + side_s * (half_d * 0.5))
			rmi.rotation.x = side_s * slope_ang
			root.add_child(rmi)
		# Solid roof ceiling collider so bullets/shells cannot pass vertically through roofs
		var roof_body := StaticBody3D.new()
		roof_body.collision_layer = MASK_WORLD
		roof_body.collision_mask = 0
		roof_body.position = Vector3(cx, base_y + h + ridge_h * 0.35, cz)
		var rcs := CollisionShape3D.new()
		var rbx := BoxShape3D.new()
		rbx.size = Vector3(w + 0.3, ridge_h * 0.7, d + 0.3)
		rcs.shape = rbx
		roof_body.add_child(rcs)
		root.add_child(roof_body)
		# Brick chimney protruding through roof slope
		var ch := MeshInstance3D.new()
		var cbm := BoxMesh.new()
		cbm.size = Vector3(0.65, 1.35, 0.65)
		ch.mesh = cbm
		ch.material_override = MaterialLibrary.get_triplanar_material("brick", Color(0.88, 0.76, 0.70), 0.7)
		ch.position = Vector3(cx + w * 0.22, base_y + h + ridge_h * 0.75 + 0.35, cz - d * 0.14)
		root.add_child(ch)

	# Fenced rectangular wooden yard + firewood pile beside the house (lived-in rural homestead)
	if add_yard:
		var f_col := Color(0.46, 0.40, 0.32)
		var yx0 := cx - w * 0.5 - 3.2
		var yx1 := cx + w * 0.5 + 3.2
		var yz0 := cz - d * 0.5 - 2.6
		var yz1 := cz + d * 0.5 + 2.6
		_wall_x(yz0, yx0, yx1, 0.85, 0.16, f_col)
		_wall_z(yx0, yz0, yz1, 0.85, 0.16, f_col)
		_wall_z(yx1, yz0, yz1, 0.85, 0.16, f_col)
		# Stacked firewood / supply crates tucked neatly beside the house wall
		add_box(Vector3(cx + w * 0.5 + 0.85, 0.42, cz), Vector3(1.1, 0.84, 1.8), Color(0.54, 0.42, 0.26), true)


func _wall_line(along_x: bool, fixed: float, s0: float, s1: float, openings: Array,
		h: float, color: Color) -> void:
	openings.sort_custom(func(a, b): return a[0] < b[0])
	var cur := s0
	for o in openings:
		var o0: float = o[0]
		var o1: float = o[1]
		var bottom: float = o[2]
		var top: float = o[3]
		if o0 > cur:
			_wall_piece(along_x, fixed, cur, o0, 0.0, h, color)
		if bottom > 0.0:
			_wall_piece(along_x, fixed, o0, o1, 0.0, bottom, color)
		if top < h:
			_wall_piece(along_x, fixed, o0, o1, top, h, color)
		cur = o1
	if cur < s1:
		_wall_piece(along_x, fixed, cur, s1, 0.0, h, color)


func _wall_piece(along_x: bool, fixed: float, a: float, b: float, y0: float, y1: float,
		color: Color) -> void:
	var mid := (a + b) * 0.5
	var length := b - a
	if length < 0.05:
		return
	if along_x:
		add_box(Vector3(mid, (y0 + y1) * 0.5, fixed), Vector3(length, y1 - y0, WALL_T), color)
	else:
		add_box(Vector3(fixed, (y0 + y1) * 0.5, mid), Vector3(WALL_T, y1 - y0, length), color)


# ---------------------------------------------------------------- outside the village

func _at(x: float, z: float) -> void:
	base_y = terrain.height_at(x, z) - 0.15  # sink a little so nothing floats on slopes


func _outskirts() -> void:
	# Two ruined farmsteads on the ridges: natural strongpoints for each side.
	for f in terrain.layout["farms"]:
		var sx := 1.0 if f.x > 0.0 else -1.0
		_at(f.x, f.y)
		_house(f.x, f.y, 7, 7, "east" if sx < 0.0 else "west", ["north", "south"], 3.0, C_PLASTER)
		_at(f.x - sx * 1.0, f.y + 9.0)
		_house(f.x - sx * 1.0, f.y + 9.0, 9, 5, "north", [], 1.4, C_RUIN)
		_at(f.x, f.y - 6.5)
		_wall_x(f.y - 6.5, f.x - 7.0, f.x + 7.0, 0.86, 0.4, C_STONE)
		_at(f.x + sx * 6.5, f.y + 2.5)
		add_box(Vector3(f.x + sx * 6.5, 0.45, f.y + 2.5), Vector3(1.0, 0.90, 1.0), C_CRATE, true)
		if terrain.HALF > 200.0:
			# On the big map the farms are capture points: give them more to fight from.
			_at(f.x + sx * 11.0, f.y - 1.0)
			_house(f.x + sx * 11.0, f.y - 1.0, 5, 6, "south", ["north"], 3.0, C_PLASTER)
			_at(f.x - sx * 9.5, f.y - 2.0)
			_wall_z(f.x - sx * 9.5, f.y - 8.0, f.y + 4.0, 0.86, 0.4, C_STONE)
			_at(f.x + sx * 4.0, f.y + 16.5)
			_wall_x(f.y + 16.5, f.x + minf(sx * 10.0, -sx * 2.0), f.x + maxf(sx * 10.0, -sx * 2.0), 1.2, 0.8, C_HEDGE)
			_at(f.x - sx * 8.0, f.y - 14.5)
			_wall_x(f.y - 14.5, f.x + minf(-sx * 2.0, -sx * 14.0), f.x + maxf(-sx * 2.0, -sx * 14.0), 1.2, 0.8, C_HEDGE)
			_at(f.x - sx * 3.0, f.y - 9.5)
			add_box(Vector3(f.x - sx * 3.0, 0.45, f.y - 9.5), Vector3(1.0, 0.90, 1.0), C_CRATE, true)
			_at(f.x - sx * 2.0, f.y - 9.5)
			add_box(Vector3(f.x - sx * 2.0, 0.45, f.y - 9.5), Vector3(1.0, 0.90, 1.0), C_CRATE, true)
	_plant_trees()
	# The wheat itself is drawn by GrassField.
	for r in ([] if terrain.zone_map != null else terrain.FIELDS):
		if not terrain.layout.has("parcels"):  # generated maps get theirs from SetDresser
			# A few haystacks: real (if soft) cover in open fields.
			for i in range(4):
				var hx := floorf(_rng.randf_range(r.position.x + 6.0, r.end.x - 6.0)) + 0.5
				var hz := floorf(_rng.randf_range(r.position.y + 6.0, r.end.y - 6.0)) + 0.5
				if terrain.zone_at(hx, hz) == "field":
					_at(hx, hz)
					add_box(Vector3(hx, 0.9, hz), Vector3(2.0, 1.8, 2.0), Color(0.5, 0.42, 0.2))
	# Removed orphan un-wired dark poles and generic wreck boxes from open fields
	base_y = 0.0


# ---------------------------------------------------------------- trees, by what grows where

var _trees: Array = []
var _spots: Array = []


func _tree(sp: String, x: float, z: float, lo: float, hi: float, sink := 0.05) -> void:
	var s := _rng.randf_range(lo, hi)
	var b := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.9, 1.14), s))
	var col := OrganicTrees.green(sp, _rng)
	if terrain.HALF > 400.0 and absf(x) > terrain.HALF - 40.0 and absf(z) < 110.0:
		return  # the two sides start here: no tank should appear inside a tree
	_trees.append({"xf": Transform3D(b, Vector3(x, terrain.height_at(x, z) - sink, z)), "species": sp, "color": col})
	if sp != "bush":
		_spots.append(Vector2(x, z))


func _pick(pool: Dictionary) -> String:
	var t := 0.0
	for k in pool:
		t += float(pool[k])
	var r := _rng.randf() * t
	for k in pool:
		r -= float(pool[k])
		if r <= 0.0:
			return k
	return pool.keys()[0]


func _clear_for_tree(p: Vector2, gap: float) -> bool:
	if absf(p.x) > terrain.HALF - 6.0 or absf(p.y) > terrain.HALF - 6.0:
		return false
	if terrain.road_net != null and terrain.road_net.distance_to_road(p) < gap:
		return false
	for q in terrain.layout.get("plots", []):
		if p.distance_squared_to(q["p"]) < 5000.0 and Geometry2D.is_point_in_polygon(p, q["poly"]):
			return false
	if _by_war(p):
		return false
	for t in terrain.layout.get("trenches", []):
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, t[0], t[1])) < 5.0:
			return false
	return true


## Men digging in or blocking a road cleared the spot first.
func _by_war(p: Vector2) -> bool:
	var war: Dictionary = terrain.layout.get("war", {})
	for w in war.get("props", []):
		if p.distance_squared_to(w[1]) < 34.0:
			return true
	for w in war.get("pits", []):
		if p.distance_squared_to(w[0]) < 9.0:
			return true
	for w in war.get("walls", []):
		if p.distance_squared_to((w[0] + w[1]) * 0.5) < 36.0:
			return true
	return false


func _plant_trees() -> void:
	if terrain.blueprint != null:
		return  # Blueprint maps own 100% of biome-accurate trees via terrain._build_blueprint_organic_trees() (prevents duplicate summer birches/green bushes on winter maps!)
	var hyd = terrain.layout.get("hydrology", null)
	var spacing := 5.4 if terrain.HALF > 350.0 else 4.5
	spacing += clampf(float((terrain.layout.get("country", {}) as Dictionary).get("woods", 0.0)) - 0.35, 0.0, 0.4) * 2.5  # a great forest has to be drawn too
	# Woods: each one has its character, as on the map of the region.
	for r in terrain.WOODS:
		var rc: Vector2 = r.get_center()
		var wet := 0.4
		if hyd != null and hyd.distance_to_river(rc) < 90.0:
			wet = 0.9
		var roll := _rng.randf()
		var mix := {"broadleaf_wide": 0.45, "broadleaf_slim": 0.25, "birch": 0.3}
		if wet > 0.7:
			mix = {"willow": 0.35, "birch": 0.35, "broadleaf_slim": 0.3}
		elif roll < 0.34:
			mix = {"pine": 0.72, "birch": 0.2, "conifer": 0.08}
		elif roll < 0.6:
			mix = {"conifer": 0.62, "birch": 0.23, "pine": 0.15}
		var x0: float = r.position.x
		while x0 < r.end.x:
			var z0: float = r.position.y
			while z0 < r.end.y:
				var x := floorf(x0 + _rng.randf_range(0.0, spacing * 0.75)) + 0.5
				var z := floorf(z0 + _rng.randf_range(0.0, spacing * 0.75)) + 0.5
				z0 += spacing
				# Ragged edge instead of a square plot.
				var q: Vector2 = ((Vector2(x, z) - rc) / (r.size * 0.5)).abs()
				if pow(q.x, 3.0) + pow(q.y, 3.0) > 1.0 + _noise_at(x, z) * (0.6 if not terrain.layout.has("plots") else 0.3):
					continue
				if terrain.layout.has("plots"):
					# Where two parts of a wood overlap only the first one plants, and nothing grows on a farm or a road.
					var taken := false
					for r2 in terrain.WOODS:
						if r2 == r:
							break
						var q2: Vector2 = ((Vector2(x, z) - r2.get_center()) / (r2.size * 0.5)).abs()
						if pow(q2.x, 3.0) + pow(q2.y, 3.0) < 1.0:
							taken = true
							break
					if taken or not _clear_for_tree(Vector2(x, z), 1.6):
						continue
				if terrain.road_net != null and terrain.road_net.road_weight(x, z) > 0.15:
					continue
				if terrain.slope_at(x, z) >= 0.65 or (hyd != null and hyd.is_water(Vector2(x, z), 1.0)):
					continue
				grid.block_box(Vector3(x, 2.5, z), Vector3(0.7, 5.0, 0.7))
				_tree(_pick(mix), x, z, 1.35, 1.95)
				if _rng.randf() < 0.35:
					_tree("bush", x + _rng.randf_range(-2.4, 2.4), z + _rng.randf_range(-2.4, 2.4), 0.7, 1.3)
			x0 += spacing
	if not terrain.layout.has("parcels"):
		OrganicTrees.populate(root, _trees, "summer")
		return
	# Field borders: bushes with a tree here and there; some are rows of poplars or birches.
	for fseg in terrain.layout.get("hedges", []):
		var fa: Vector2 = fseg[0]
		var fb: Vector2 = fseg[1]
		var tall := "" if str(fseg[2]) == "bush" else str(fseg[2])
		var step := 5.0 if tall != "" else 2.3
		var cnt := maxi(2, int(roundf(fa.distance_to(fb) / step)))
		var since := 0
		for hi in range(cnt):
			var off := 0.25 if tall != "" else 0.8
			var hp := fa.lerp(fb, (hi + 0.5) / cnt) + Vector2(_rng.randf_range(-off, off), _rng.randf_range(-off, off))
			if not _clear_for_tree(hp, 1.6) or (hyd != null and hyd.is_water(hp, 1.0)):
				continue
			since += 1
			if tall != "":
				_tree(tall, hp.x, hp.y, 1.25, 1.6)
			elif since >= 5 and _rng.randf() < 0.4:
				since = 0
				_tree(_pick({"broadleaf_slim": 0.4, "broadleaf_wide": 0.35, "birch": 0.15, "apple": 0.1}), hp.x, hp.y, 1.1, 1.7)
			elif _rng.randf() < 0.82:
				_tree("bush", hp.x, hp.y, 0.85, 1.6)
	for pc in terrain.layout["parcels"]:
		if str(pc["kind"]) == "orchard":
			# Apple trees in straight rows.
			var c: Vector2 = pc["center"]
			for i in range(-9, 10):
				for k in range(-9, 10):
					var op := c + Vector2(i * 5.2, k * 5.2).rotated(float(pc["angle"]))
					if Geometry2D.is_point_in_polygon(op, pc["poly"]) and _rng.randf() < 0.92 and _clear_for_tree(op, 2.0):
						_tree("apple", op.x, op.y, 1.35, 1.75)
	# Open country: thickets, and a lone tree here and there.
	for i in range(330):
		var p: Vector2 = Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * (terrain.HALF - 20.0)
		if terrain.zone_at(p.x, p.y) != "" or (hyd != null and hyd.is_water(p, 4.0)) or terrain.slope_at(p.x, p.y) > 0.6:
			continue
		var sp := _pick({"birch": 0.35, "broadleaf_wide": 0.35, "pine": 0.15, "broadleaf_slim": 0.15})
		var trees := _rng.randi_range(1, 4) if _rng.randf() < 0.45 else 0
		for k in range(trees + _rng.randi_range(2, 6)):
			var q: Vector2 = p + Vector2(_rng.randfn(0.0, 3.6), _rng.randfn(0.0, 3.6))
			if _clear_for_tree(q, 3.0):
				_tree(sp if k < trees else "bush", q.x, q.y, 1.2 if k < trees else 0.8, 1.8 if k < trees else 1.5)
	# Yards, gardens and greens: each tree has its place on the plot.
	for q in terrain.layout.get("plots", []):
		for tr in q["trees"]:
			var p: Vector2 = tr[1]
			if terrain.road_net.distance_to_road(p) > 0.8 and not _by_war(p):
				_tree(tr[0], p.x, p.y, tr[2], tr[3])
	if hyd != null:
		# Willows and thickets along the river and the ponds.
		var banks: Array = []
		var sp: Array = Array(hyd.river_spline)
		for i in range(sp.size() - 1):
			var u: Vector2 = (sp[i + 1] - sp[i]).normalized()
			var L: float = sp[i].distance_to(sp[i + 1])
			var t := 0.0
			while t < L:
				t += 5.5
				for side in [-1.0, 1.0]:
					banks.append(sp[i] + u * t + u.orthogonal() * side * (float(hyd.river_half_width) + _rng.randf_range(2.0, 6.5)))
		for pond in hyd.ponds:
			for i in range(14):
				banks.append(pond["pos"] + Vector2.from_angle(_rng.randf() * TAU) * (float(pond["radius"]) + _rng.randf_range(1.5, 5.0)))
		for p in banks:
			if _rng.randf() < 0.55 and _clear_for_tree(p, 5.0) and not hyd.is_water(p, 0.8):
				_tree(_pick({"bush": 0.62, "willow": 0.28, "birch": 0.05, "poplar": 0.05}), p.x, p.y, 1.0, 1.6)
	# Shelled trees where the fighting was.
	var hot: Array = []
	for cr in terrain.layout.get("river_crossings", []):
		hot.append(cr["pos"])
	for t in terrain.layout.get("trenches", []):
		hot.append((t[0] + t[1]) * 0.5)
	for h in hot:
		for i in range(7):
			var p: Vector2 = h + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(10.0, 34.0)
			if _clear_for_tree(p, 3.0) and (hyd == null or not hyd.is_water(p, 1.5)):
				_tree("dead", p.x, p.y, 1.1, 1.6)
	terrain.layout["tree_spots"] = _spots
	OrganicTrees.populate(root, _trees, "summer")


func _noise_at(x: float, z: float) -> float:
	return sin(x * 0.31 + z * 0.17) * 0.5 + sin(z * 0.43 - x * 0.12) * 0.5


## Rectangular homestead yard exclusion (replaces huge circular bare cutout in wheat fields!)
func _near_any_flat(x: float, z: float) -> bool:
	for f in terrain.FLATS:
		var c: Vector2 = f[0]
		var r: float = float(f[1])
		# Only exclude the exact rectangular farmstead yard (~10x9m), never a giant bare green circle
		var hw := minf(r * 0.58, 10.5)
		var hd := minf(r * 0.52, 9.0)
		if absf(x - c.x) < hw and absf(z - c.y) < hd:
			return true
	return false


## Sunflowers: realistic Alpha Cutout stalks, broad leaves & sun-facing heads (or external sunflower_*.glb).
