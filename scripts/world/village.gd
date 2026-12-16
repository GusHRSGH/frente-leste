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
var _materials := {}


func build(parent: Node3D, nav_grid) -> void:
	root = Node3D.new()
	root.name = "Village"
	parent.add_child(root)
	grid = nav_grid

	_ground()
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


func _mat(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.95
		_materials[color] = m
	return _materials[color]


func _ground() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = MASK_WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80.0, 1.0, 60.0)
	shape.shape = box
	shape.position.y = -0.5
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(80.0, 1.0, 60.0)
	mesh.mesh = bm
	mesh.position.y = -0.5
	mesh.material_override = _mat(C_GROUND)
	body.add_child(mesh)
	root.add_child(body)
	# Road (visual only).
	var road := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(80.0, 0.02, 4.0)
	road.mesh = rm
	road.position = Vector3(0.0, 0.01, 0.0)
	road.material_override = _mat(C_ROAD)
	root.add_child(road)


func add_box(center: Vector3, size: Vector3, color: Color, vaultable := false) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = MASK_WORLD
	body.collision_mask = 0
	body.position = center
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
