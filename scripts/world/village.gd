extends RefCounted
## Builds the hand-made test village for Milestone 1: ruined houses with doors and
## windows, low stone walls, hedges, crates, wrecks and burnt tree trunks.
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
	if str(terrain.layout.get("kind", "")) == "generated":
		# The generated maps bring their own buildings (Structures); here we add 3D road ribbons,
		# woods, hedgerows, fields and ambient war smoke.
		_rng.seed = int(terrain.layout.get("seed", 1941))
		var rr := RoadRibbon.new()
		rr.build(root, terrain)
		_outskirts()
		_sunflowers()
		_war_atmosphere_smoke()
		return
	if bool(terrain.layout.get("flat_sandbox", false)):
		return  # the empty field really is empty: the player builds it
	# Coherent rural village houses (bright weathered plaster, terracotta/slate roofs, chimneys,
	# wooden door/window trim & fenced yards — ZERO orphan walls, stray brick cubes or dark poles!)
	_house(-12, -10, 9, 7, "south", ["west", "east", "north"], 3.0, Color(0.84, 0.80, 0.72), true)
	_house(10, 9, 7, 7, "north", ["south", "east", "west"], 3.0, Color(0.80, 0.75, 0.65), true)
	_house(2, -15, 7, 5, "west", ["south", "north"], 2.8, Color(0.76, 0.68, 0.56), true)
	_house(-5, 14, 7, 5, "north", ["east", "west", "south"], 3.0, Color(0.86, 0.82, 0.74), true)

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
			openings.append([mid - span * 0.25 - 0.6, mid - span * 0.25 + 0.6, 1.0, 2.0])
			openings.append([mid + span * 0.25 - 0.6, mid + span * 0.25 + 0.6, 1.0, 2.0])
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
		base_y = terrain.height_at(f.x, f.y)
		var sx := 1.0 if f.x > 0.0 else -1.0
		_house(f.x, f.y, 7, 7, "east" if sx < 0.0 else "west", ["north", "south"], 3.0, C_PLASTER)
		_house(f.x - sx * 1.0, f.y + 9.0, 9, 5, "north", [], 1.4, C_RUIN)
		_wall_x(f.y - 6.5, f.x - 7.0, f.x + 7.0, 0.9, 0.4, C_STONE)
		add_box(Vector3(f.x + sx * 6.5, 0.5, f.y + 2.5), Vector3(1.0, 1.0, 1.0), C_CRATE)
		if terrain.HALF > 200.0:
			# On the big map the farms are capture points: give them more to fight from.
			_house(f.x + sx * 11.0, f.y - 1.0, 5, 6, "south", ["north"], 3.0, C_PLASTER)
			_wall_z(f.x - sx * 9.5, f.y - 8.0, f.y + 4.0, 0.9, 0.4, C_STONE)
			_wall_x(f.y + 16.5, f.x + minf(sx * 10.0, -sx * 2.0), f.x + maxf(sx * 10.0, -sx * 2.0), 1.2, 0.8, C_HEDGE)
			_wall_x(f.y - 14.5, f.x + minf(-sx * 2.0, -sx * 14.0), f.x + maxf(-sx * 2.0, -sx * 14.0), 1.2, 0.8, C_HEDGE)
			add_box(Vector3(f.x - sx * 3.0, 0.5, f.y - 9.5), Vector3(1.0, 1.0, 1.0), C_CRATE)
			add_box(Vector3(f.x - sx * 2.0, 0.5, f.y - 9.5), Vector3(1.0, 1.0, 1.0), C_CRATE)
	# Woods, Bocage Hedgerows & Village Yard Trees: real CC0 .glb trees via OrganicTrees!
	var tree_placements: Array = []
	var spacing := 5.4 if terrain.HALF > 350.0 else 4.5
	var species_pool := ["broadleaf_wide", "broadleaf_slim", "conifer", "bare_autumn"]
	var palette := FoliageConfig.AUTUMN_CANOPY_COLORS
	for r in terrain.WOODS:
		var x0: float = r.position.x
		while x0 < r.end.x:
			var z0: float = r.position.y
			while z0 < r.end.y:
				var x := floorf(x0 + _rng.randf_range(0.0, spacing * 0.75)) + 0.5
				var z := floorf(z0 + _rng.randf_range(0.0, spacing * 0.75)) + 0.5
				var road_ok := true
				if terrain.road_net != null and terrain.road_net.road_weight(x, z) > 0.15:
					road_ok = false
				if road_ok and terrain.slope_at(x, z) < 0.65:
					_at(x, z)
					grid.block_box(Vector3(x, 2.5, z), Vector3(0.7, 5.0, 0.7))
					var sc := _rng.randf_range(1.35, 2.05)
					var yaw := _rng.randf() * TAU
					var b := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * _rng.randf_range(0.92, 1.18), sc))
					tree_placements.append({
						"xf": Transform3D(b, Vector3(x, base_y, z)),
						"species": species_pool[_rng.randi_range(0, species_pool.size() - 1)],
						"color": palette[_rng.randi_range(0, palette.size() - 1)],
					})
				z0 += spacing
			x0 += spacing

	# Dense Defilade-style Continuous Autumn Hedgerow Walls along agricultural parcel borders
	if terrain.layout.has("parcels"):
		for pc in terrain.layout["parcels"]:
			var fences_arr: Array = pc.get("fences", [])
			for fseg in fences_arr:
				var fa: Vector2 = fseg[0]
				var fb: Vector2 = fseg[1]
				var flen := fa.distance_to(fb)
				var cnt := maxi(3, int(roundf(flen / 2.2)))
				for hi in range(cnt):
					var ht := (float(hi) + _rng.randf_range(0.10, 0.90)) / float(cnt)
					var hp := fa.lerp(fb, ht) + Vector2(_rng.randf_range(-0.6, 0.6), _rng.randf_range(-0.6, 0.6))
					if absf(hp.x) > terrain.HALF - 8.0 or absf(hp.y) > terrain.HALF - 8.0:
						continue
					if terrain.road_net != null and terrain.road_net.road_weight(hp.x, hp.y) > 0.12:
						continue
					_at(hp.x, hp.y)
					var sc_h := _rng.randf_range(0.74, 1.22)
					var bh := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(sc_h * 1.12, sc_h * _rng.randf_range(0.68, 1.10), sc_h * 1.12))
					tree_placements.append({
						"xf": Transform3D(bh, Vector3(hp.x, base_y - 0.22, hp.y)),
						"species": "broadleaf_wide" if _rng.randf() < 0.55 else "broadleaf_slim",
						"color": palette[_rng.randi_range(0, palette.size() - 1)],
					})

	# Lush Orchard & Backyard Trees inside villages/settlements (never on roads or houses)
	if terrain.layout.has("settlements"):
		var plan_b: Array = terrain.layout.get("plan", [])
		for st in terrain.layout["settlements"]:
			var sc_c: Vector2 = st["center"]
			var sc_r: float = float(st["radius"])
			var n_vt := 26 if str(st["tier"]) == "town" else (18 if str(st["tier"]) == "village" else 10)
			for _vt in range(n_vt):
				var ang_v := _rng.randf() * TAU
				var dist_v := _rng.randf_range(8.0, sc_r * 0.95)
				var vp := sc_c + Vector2(cos(ang_v), sin(ang_v)) * dist_v
				if terrain.road_net != null and terrain.road_net.road_weight(vp.x, vp.y) > 0.10:
					continue
				var hit_b := false
				for pb in plan_b:
					if vp.distance_to(pb["c"] as Vector2) < 6.8:
						hit_b = true
						break
				if hit_b:
					continue
				_at(vp.x, vp.y)
				var sc_v := _rng.randf_range(1.15, 1.75)
				var bv := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(sc_v, sc_v * _rng.randf_range(0.90, 1.15), sc_v))
				tree_placements.append({
					"xf": Transform3D(bv, Vector3(vp.x, base_y, vp.y)),
					"species": "broadleaf_wide" if _rng.randf() < 0.6 else "broadleaf_slim",
					"color": palette[_rng.randi_range(0, palette.size() - 1)],
				})

	OrganicTrees.populate(root, tree_placements, "autumn")
	# Wheat: dense, compact golden PNG billboards + straw ground underlay (zero bare gaps, zero black bases)
	var wheat_asset := VegetationAssetLoader.get_wheat_asset(false, false)
	var excl := VegetationAssetLoader.ExclusionMask.new()
	excl.build_from_world(terrain, null, 0.75)
	var xforms: Array[Transform3D] = []
	for r in terrain.FIELDS:
		var x1: float = r.position.x
		while x1 < r.end.x:
			var z1: float = r.position.y
			while z1 < r.end.y:
				var x := x1 + _rng.randf_range(-0.26, 0.26)
				var z := z1 + _rng.randf_range(-0.26, 0.26)
				if terrain.zone_at(x, z) == "field" and not _near_any_flat(x, z) and not excl.is_blocked(x, z):
					var hh := _rng.randf_range(0.85, 1.15)
					var ww := _rng.randf_range(0.92, 1.18)
					var b := Basis().scaled(Vector3(ww, hh, ww))
					xforms.append(Transform3D(b, Vector3(x, terrain.height_at(x, z) - 0.02, z)))
				z1 += 0.62
			x1 += 0.62
		# A few haystacks: real (if soft) cover in open fields.
		for i in range(4):
			var hx := floorf(_rng.randf_range(r.position.x + 6.0, r.end.x - 6.0)) + 0.5
			var hz := floorf(_rng.randf_range(r.position.y + 6.0, r.end.y - 6.0)) + 0.5
			if terrain.zone_at(hx, hz) == "field":
				_at(hx, hz)
				add_box(Vector3(hx, 0.9, hz), Vector3(2.0, 1.8, 2.0), Color(0.5, 0.42, 0.2))
	# Spatially chunked wheat MultiMesh (64m cells) for true frustum culling & zero shadow cost
	var chunk_sz := 64.0
	var chunks: Dictionary = {}
	for i in range(xforms.size()):
		var xf: Transform3D = xforms[i]
		var cx := int(floorf(xf.origin.x / chunk_sz))
		var cz := int(floorf(xf.origin.z / chunk_sz))
		var key := "%d_%d" % [cx, cz]
		if not chunks.has(key):
			chunks[key] = []
		(chunks[key] as Array).append(xf)
	for key in chunks.keys():
		var list: Array = chunks[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = wheat_asset["mesh"]
		mm.instance_count = list.size()
		for i in range(list.size()):
			mm.set_instance_transform(i, list[i])
			mm.set_instance_color(i, Color(0.92, 0.88, 0.72).lerp(Color(1.0, 0.94, 0.78), _rng.randf()))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		if wheat_asset["material"] != null:
			mmi.material_override = wheat_asset["material"]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = 210.0
		root.add_child(mmi)
	# Removed orphan un-wired dark poles and generic wreck boxes from open fields
	base_y = 0.0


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
func _sunflowers() -> void:
	if terrain.TALL.is_empty():
		return
	var sf_asset := VegetationAssetLoader.get_sunflower_asset(false, false)
	var xforms: Array[Transform3D] = []
	var cols: Array[Color] = []
	for r in terrain.TALL:
		var x1: float = r.position.x
		while x1 < r.end.x:
			var z1: float = r.position.y
			while z1 < r.end.y:
				var x := x1 + _rng.randf_range(-0.3, 0.3)
				var z := z1 + _rng.randf_range(-0.3, 0.3)
				if terrain.zone_at(x, z) == "tall" and not _near_any_flat(x, z):
					var hh := _rng.randf_range(1.45, 2.05) * WorldMetrics.TREE_SCALE * 1.25
					var b := Basis(Vector3.UP, _rng.randf_range(-0.28, 0.28)).scaled(Vector3(hh, hh, hh))
					xforms.append(Transform3D(b, Vector3(x, terrain.height_at(x, z) - 0.04, z)))
					cols.append(Color(0.96, 0.94, 0.88).darkened(_rng.randf() * 0.14))
				z1 += 0.90
			x1 += 0.90
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = sf_asset["mesh"]
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, cols[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	if sf_asset["material"] != null:
		mmi.material_override = sf_asset["material"]
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 250.0
	root.add_child(mmi)


## Rising battlefield smoke columns near river crossings & damaged outskirts (cinematic war atmosphere).
func _war_atmosphere_smoke() -> void:
	var smoke_pts: Array = []
	if terrain.layout.has("river_crossings"):
		for cr in terrain.layout["river_crossings"]:
			var cp: Vector2 = cr["pos"]
			smoke_pts.append(cp + Vector2(18.0, -14.0))
	if terrain.layout.has("settlements"):
		var s_arr: Array = terrain.layout["settlements"]
		for si in range(mini(2, s_arr.size())):
			var sc: Vector2 = s_arr[si]["center"]
			smoke_pts.append(sc + Vector2(-22.0, 16.0))
	if smoke_pts.is_empty():
		return
	for sp2 in smoke_pts:
		var gy: float = terrain.height_at(sp2.x, sp2.y)
		var p := CPUParticles3D.new()
		p.position = Vector3(sp2.x, gy + 0.4, sp2.y)
		p.amount = 26
		p.lifetime = 6.5
		p.preprocess = 4.5
		p.explosiveness = 0.0
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 1.2
		p.direction = Vector3(0.45, 1.0, 0.25).normalized()
		p.spread = 16.0
		p.gravity = Vector3(0.6, 0.35, 0.25)
		p.initial_velocity_min = 1.8
		p.initial_velocity_max = 3.2
		p.scale_amount_min = 1.8
		p.scale_amount_max = 5.4
		var qm := QuadMesh.new()
		qm.size = Vector2(1.4, 1.4)
		var sm := StandardMaterial3D.new()
		sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.albedo_color = Color(0.14, 0.13, 0.12, 0.36)
		if ResourceLoader.exists("res://assets/textures/vfx/smoke_puff.png"):
			sm.albedo_texture = load("res://assets/textures/vfx/smoke_puff.png")
		qm.material = sm
		p.mesh = qm
		root.add_child(p)
