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
		# The generated maps bring their own buildings (Structures); here only the
		# woods, the fields and the telegraph line.
		_rng.seed = int(terrain.layout.get("seed", 1941))
		_outskirts()
		_sunflowers()
		return
	_house(-12, -10, 9, 7, "south", ["west", "east", "north"], 3.0, C_PLASTER)
	_house(10, 9, 7, 7, "north", ["south", "east", "west"], 3.0, C_PLASTER)
	_house(2, -15, 7, 5, "west", [], 1.3, C_RUIN)
	_house(-5, 14, 7, 5, "north", ["east", "west", "south"], 3.0, C_PLASTER)

	# Barn wall (high cover).
	_wall_z(0.5, -10.0, -5.0, 2.4, 0.4, C_STONE)

	# Low stone walls.
	_wall_x(3.5, -24.0, -17.0, 0.9, 0.4, C_STONE)
	_wall_z(-20.5, 5.0, 12.0, 0.9, 0.4, C_STONE)
	_wall_x(-4.5, 17.0, 24.0, 0.9, 0.4, C_STONE)
	_wall_z(22.5, -12.0, -6.0, 0.9, 0.4, C_STONE)
	_wall_x(20.5, 4.0, 11.0, 0.9, 0.4, C_STONE)

	# Hedgerows (soft, low cover that also blocks sight).
	_wall_x(-20.5, -30.0, -20.0, 1.2, 0.8, C_HEDGE)
	_wall_x(22.5, 20.0, 30.0, 1.2, 0.8, C_HEDGE)
	_wall_z(-28.5, 10.0, 18.0, 1.2, 0.8, C_HEDGE)
	_wall_z(28.5, -18.0, -10.0, 1.2, 0.8, C_HEDGE)

	# Crates.
	for p in [Vector2(-25.5, -2.5), Vector2(-24.5, -2.5), Vector2(-25.5, -1.5),
			Vector2(25.5, 2.5), Vector2(24.5, 2.5), Vector2(25.5, 1.5),
			Vector2(-2.5, 6.5), Vector2(-1.5, 6.5), Vector2(15.5, -1.5),
			Vector2(-14.5, 2.5), Vector2(14.5, -10.5)]:
		add_box(Vector3(p.x, 0.5, p.y), Vector3(1.0, 1.0, 1.0), C_CRATE)

	# Wrecks.
	add_box(Vector3(6.0, 0.9, -3.0), Vector3(4.0, 1.8, 2.0), C_WRECK)   # truck
	add_box(Vector3(-16.0, 0.7, 19.0), Vector3(4.0, 1.4, 2.0), C_WRECK)  # car

	# Burnt tree trunks.
	for p in [Vector2(-30.5, -24.5), Vector2(-22.5, 24.5), Vector2(-10.5, -24.5),
			Vector2(16.5, -22.5), Vector2(30.5, 24.5), Vector2(20.5, 14.5),
			Vector2(-18.5, -16.5), Vector2(-33.5, 12.5), Vector2(33.5, -12.5)]:
		add_box(Vector3(p.x, 2.0, p.y), Vector3(0.6, 4.0, 0.6), C_TRUNK)

	_outskirts()


func _mat(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.95
		_materials[color] = m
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


## A rectangular house without roof (so the isometric camera sees inside).
## Odd widths/depths around an integer centre put the walls on cell centres.
func _house(cx: float, cz: float, w: float, d: float, door_side: String,
		window_sides: Array, h: float, color: Color) -> void:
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
	# Woods: real Poly Haven CC0 PBR trees instanced via MultiMesh (1 draw call per species!)
	# while preserving trunk collision boxes in NavGrid/physics for cover & tank blocking.
	var tree_meshes: Array = []
	for tid in ["pine_tree_01", "fir_tree_01", "tree_small_02"]:
		var tm := FoliageLib.get_mesh(tid)
		if tm != null:
			tree_meshes.append(tm)
	var tree_buckets: Array = []
	for _i in range(tree_meshes.size()):
		tree_buckets.append([])
	var crown_mesh: SphereMesh = null
	var crown_mat: Material = null
	if tree_meshes.is_empty():
		crown_mesh = SphereMesh.new()
		crown_mesh.radius = 1.8
		crown_mesh.height = 3.4
		crown_mesh.radial_segments = 7
		crown_mesh.rings = 4
		crown_mat = _mat(Color(0.16, 0.22, 0.11))
	var spacing := 6.5 if terrain.HALF > 350.0 else 5.2
	for r in terrain.WOODS:
		var x0: float = r.position.x
		while x0 < r.end.x:
			var z0: float = r.position.y
			while z0 < r.end.y:
				var x := floorf(x0 + _rng.randf_range(0.0, spacing * 0.7)) + 0.5
				var z := floorf(z0 + _rng.randf_range(0.0, spacing * 0.7)) + 0.5
				var road_ok := true
				if terrain.road_net != null and terrain.road_net.road_weight(x, z) > 0.15:
					road_ok = false
				if road_ok and terrain.slope_at(x, z) < 0.65:
					_at(x, z)
					if not tree_meshes.is_empty():
						# Trunk collision only (invisible physics + NavGrid cover), visual via MultiMesh
						grid.block_box(Vector3(x, 2.5, z), Vector3(0.7, 5.0, 0.7))
						var sp_idx := _rng.randi_range(0, tree_meshes.size() - 1)
						var sc := _rng.randf_range(0.78, 1.28)
						var yaw := _rng.randf() * TAU
						var b := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * _rng.randf_range(0.9, 1.15), sc))
						(tree_buckets[sp_idx] as Array).append(Transform3D(b, Vector3(x, base_y, z)))
					else:
						var tall := _rng.randf_range(5.0, 8.0)
						add_box(Vector3(x, tall * 0.5, z), Vector3(0.5, tall, 0.5), C_TRUNK)
						var crown := MeshInstance3D.new()
						crown.mesh = crown_mesh
						crown.material_override = crown_mat
						crown.position = Vector3(x, base_y + tall + 0.6, z)
						var k := _rng.randf_range(0.8, 1.3)
						crown.scale = Vector3(k, k, k)
						root.add_child(crown)
				z0 += spacing
			x0 += spacing
	for i in range(tree_meshes.size()):
		FoliageLib.spawn_multimesh(root, tree_meshes[i], tree_buckets[i], true, 480.0)
	# Wheat: knee-to-waist high, hides men who crouch or lie in it (no protection).
	var tuft := BoxMesh.new()
	tuft.size = Vector3(0.7, 0.95, 0.7)
	var tuft_mat := StandardMaterial3D.new()
	tuft_mat.albedo_color = Color(0.55, 0.47, 0.22)
	tuft_mat.roughness = 1.0
	tuft.material = tuft_mat
	var xforms: Array[Transform3D] = []
	for r in terrain.FIELDS:
		var x1: float = r.position.x
		while x1 < r.end.x:
			var z1: float = r.position.y
			while z1 < r.end.y:
				var x := x1 + _rng.randf_range(-0.4, 0.4)
				var z := z1 + _rng.randf_range(-0.4, 0.4)
				if terrain.zone_at(x, z) == "field":
					var hh := _rng.randf_range(0.75, 1.05)
					var b := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(1.0, hh, 1.0))
					xforms.append(Transform3D(b, Vector3(x, terrain.height_at(x, z) + 0.45 * hh, z)))
				z1 += 1.4
			x1 += 1.4
		# A few haystacks: real (if soft) cover in open fields.
		for i in range(4):
			var hx := floorf(_rng.randf_range(r.position.x + 6.0, r.end.x - 6.0)) + 0.5
			var hz := floorf(_rng.randf_range(r.position.y + 6.0, r.end.y - 6.0)) + 0.5
			if terrain.zone_at(hx, hz) == "field":
				_at(hx, hz)
				add_box(Vector3(hx, 0.9, hz), Vector3(2.0, 1.8, 2.0), Color(0.5, 0.42, 0.2))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = tuft
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, Color(0.55, 0.47, 0.22).lerp(Color(0.62, 0.55, 0.28), _rng.randf()))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	# The wheat waves in the wind (visual only).
	mmi.material_override = Scenery.new().sway_material(0.22, 0.475, false)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)
	# Burnt-out vehicles and telegraph poles along the road.
	for w in terrain.layout["wrecks"]:
		_at(w.x, w.z)
		add_box(Vector3(w.x, 0.9, w.z), Vector3(4.0, 1.8, 2.0), C_WRECK)
	var px: float = -terrain.HALF + 3.5
	var pole_z := 3.5 if str(terrain.layout.get("kind", "")) != "generated" else 4.5
	if terrain.FOREST:
		px = INF  # no telegraph line through the forest
	while px < terrain.HALF - 4.0:
		if absf(px) > 44.0:
			_at(px, pole_z)
			add_box(Vector3(px, 3.0, pole_z), Vector3(0.25, 6.0, 0.25), C_TRUNK)
		px += 25.0
	base_y = 0.0


## Sunflowers: taller than a man, heads turned east. They hide anyone who is not standing.
func _sunflowers() -> void:
	if terrain.TALL.is_empty():
		return
	var g := Geo.new()
	var stem := Color(0.3, 0.38, 0.16)
	g.cyl(Vector3.ZERO, 0.03, 1.0, stem, 4, 0.02)
	for k in range(3):
		var y := 0.3 + k * 0.22
		var a := k * 2.1
		var d := Vector3(cos(a), 0.0, sin(a))
		var side := d.cross(Vector3.UP) * 0.12
		g.quad_o(Vector3(0, y, 0), Vector3(0, y, 0) + d * 0.32 + side + Vector3(0, 0.05, 0), Vector3(0, y, 0) + d * 0.42 + Vector3(0, -0.04, 0), Vector3(0, y, 0) + d * 0.3 - side, Vector3.UP, Color(0.26, 0.36, 0.13))
	var head := Vector3(0.08, 1.02, 0.0)
	var face := Basis(Vector3(0, 0, 1), -PI * 0.5 + 0.35)  # tilted, facing +x (east)
	g.cyl(head - face * Vector3(0, 0.02, 0), 0.2, 0.05, Color(0.85, 0.66, 0.12), 9, -1.0, face)
	g.cyl(head, 0.11, 0.06, Color(0.24, 0.16, 0.08), 8, -1.0, face)
	var mesh := g.to_mesh()
	var xforms: Array[Transform3D] = []
	var cols: Array[Color] = []
	for r in terrain.TALL:
		var x1: float = r.position.x
		while x1 < r.end.x:
			var z1: float = r.position.y
			while z1 < r.end.y:
				var x := x1 + _rng.randf_range(-0.3, 0.3)
				var z := z1 + _rng.randf_range(-0.3, 0.3)
				if terrain.zone_at(x, z) == "tall":
					var hh := _rng.randf_range(1.5, 2.1)
					var b := Basis(Vector3.UP, _rng.randf_range(-0.35, 0.35)).scaled(Vector3(hh, hh, hh))
					xforms.append(Transform3D(b, Vector3(x, terrain.height_at(x, z) - 0.05, z)))
					cols.append(Color(1, 1, 1).darkened(_rng.randf() * 0.2))
				z1 += 0.85
			x1 += 0.85
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, cols[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = Scenery.new().sway_material(0.06, 0.0, false)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 260.0
	root.add_child(mmi)
