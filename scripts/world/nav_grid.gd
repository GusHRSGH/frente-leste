extends RefCounted
## Walkability grid (1 m cells) with A* pathfinding and path smoothing.
## Obstacles are axis-aligned boxes; any cell they overlap becomes solid.

var ORIGIN := Vector2(-150.0, -150.0)
var SIZE := Vector2i(300, 300)
const BODY_RADIUS := 0.3

var astar := AStarGrid2D.new()
## Cells holding a low wall: passable (soldiers climb over) but nobody stands there.
## Value is the axis the wall runs along ("x" or "z").
var vault := {}


func _init(half := 150.0) -> void:
	ORIGIN = Vector2(-half, -half)
	SIZE = Vector2i(int(half * 2.0), int(half * 2.0))
	astar.region = Rect2i(Vector2i.ZERO, SIZE)
	astar.cell_size = Vector2.ONE
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()


func world_to_cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x - ORIGIN.x), floori(p.z - ORIGIN.y))


func cell_to_world(c: Vector2i) -> Vector3:
	return Vector3(c.x + ORIGIN.x + 0.5, 0.0, c.y + ORIGIN.y + 0.5)


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < SIZE.x and c.y < SIZE.y


## Somewhere a soldier can stand.
func is_walkable(c: Vector2i) -> bool:
	return in_bounds(c) and not astar.is_point_solid(c) and not vault.has(c)


func is_vault(c: Vector2i) -> bool:
	return vault.has(c)


## How high a soldier at p is lifted while climbing a low wall (0 elsewhere).
func vault_lift(p: Vector3) -> float:
	var c := world_to_cell(p)
	if not vault.has(c):
		return 0.0
	var centre := cell_to_world(c)
	var off: float = absf(p.z - centre.z) if vault[c] == "x" else absf(p.x - centre.x)
	return 0.75 * clampf(1.0 - off * 2.0, 0.0, 1.0)


func is_walkable_world(p: Vector3) -> bool:
	return is_walkable(world_to_cell(p))


## Marks every cell overlapped by the box footprint as solid.
func block_box(center: Vector3, size: Vector3) -> void:
	var min_x := center.x - size.x * 0.5 - ORIGIN.x
	var max_x := center.x + size.x * 0.5 - ORIGIN.x
	var min_z := center.z - size.z * 0.5 - ORIGIN.y
	var max_z := center.z + size.z * 0.5 - ORIGIN.y
	var eps := 0.02
	for cx in range(floori(min_x + eps), ceili(max_x - eps)):
		for cz in range(floori(min_z + eps), ceili(max_z - eps)):
			var c := Vector2i(cx, cz)
			if in_bounds(c):
				astar.set_point_solid(c, true)


## A low wall: crossing it costs extra time, so paths only climb when it saves a detour.
func vault_box(center: Vector3, size: Vector3) -> void:
	var min_x := center.x - size.x * 0.5 - ORIGIN.x
	var max_x := center.x + size.x * 0.5 - ORIGIN.x
	var min_z := center.z - size.z * 0.5 - ORIGIN.y
	var max_z := center.z + size.z * 0.5 - ORIGIN.y
	var eps := 0.02
	var axis := "x" if size.x >= size.z else "z"
	for cx in range(floori(min_x + eps), ceili(max_x - eps)):
		for cz in range(floori(min_z + eps), ceili(max_z - eps)):
			var c := Vector2i(cx, cz)
			if in_bounds(c) and not astar.is_point_solid(c):
				vault[c] = axis
				astar.set_point_weight_scale(c, 3.0)


## Steep ground: cliffs block, slopes cost extra (climbing out of the ravine is slow).
func apply_terrain(terrain) -> void:
	for x in range(SIZE.x):
		for y in range(SIZE.y):
			var c := Vector2i(x, y)
			if astar.is_point_solid(c):
				continue
			var p := cell_to_world(c)
			var s: float = terrain.slope_at(p.x, p.z)
			if s > 1.25:
				astar.set_point_solid(c, true)
			elif not vault.has(c) and s > 0.25:
				astar.set_point_weight_scale(c, 1.0 + s * 2.5)


func nearest_walkable(c: Vector2i) -> Vector2i:
	if is_walkable(c):
		return c
	for r in range(1, 10):
		var best := Vector2i(-1, -1)
		var best_d := INF
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var n := c + Vector2i(dx, dy)
				if is_walkable(n):
					var d := float(dx * dx + dy * dy)
					if d < best_d:
						best_d = d
						best = n
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)


func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var a := nearest_walkable(world_to_cell(from))
	var b := nearest_walkable(world_to_cell(to))
	if a.x < 0 or b.x < 0:
		return out
	var ids: Array[Vector2i] = astar.get_id_path(a, b)
	if ids.is_empty():
		return out
	var pts: Array[Vector3] = []
	for c in ids:
		pts.append(cell_to_world(c))
	if b == world_to_cell(to):
		pts[pts.size() - 1] = Vector3(to.x, 0.0, to.z)
	# String-pulling: skip intermediate points while the straight line stays clear.
	var cur := Vector3(from.x, 0.0, from.z)
	var i := 0
	while i < pts.size():
		var j := mini(pts.size() - 1, i + 40)  # look-ahead window keeps long paths cheap
		while j > i and not segment_clear(cur, pts[j]):
			j -= 1
		out.append(pts[j])
		cur = pts[j]
		i = j + 1
	return out


## True if a soldier-sized body can walk straight from a to b.
func segment_clear(a: Vector3, b: Vector3) -> bool:
	var d := b - a
	d.y = 0.0
	var length := d.length()
	if length < 0.01:
		return true
	var dir := d / length
	var perp := Vector3(-dir.z, 0.0, dir.x) * BODY_RADIUS
	var steps := ceili(length / 0.25)
	for k in range(steps + 1):
		var p := a + d * (float(k) / steps)
		if not is_walkable_world(p) or not is_walkable_world(p + perp) or not is_walkable_world(p - perp):
			return false
	return true
