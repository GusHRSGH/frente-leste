extends RefCounted
## Walkability grid (1 m cells) with A* pathfinding and path smoothing.
## Obstacles are axis-aligned boxes; any cell they overlap becomes solid.

var ORIGIN := Vector2(-150.0, -150.0)
var SIZE := Vector2i(300, 300)
var CELL := 1.0
const BODY_RADIUS := 0.3

var astar := AStarGrid2D.new()
## Cells holding a low wall: passable (soldiers climb over) but nobody stands there.
## Value is the axis the wall runs along ("x" or "z").
var vault := {}
## How many obstacles cover each cell, so a destroyed one only frees the cell when
## nothing else stands there. Cells closed by the ground itself are kept apart.
var _solid_n := {}
var _vault_n := {}
var _vault_at := {}  # where in the cell the low wall stands
var _vault_meta := {}  # cell -> Array of {c, s, yaw, top_y, axis, normal, half_thick, height}
var _terrain_solid := {}
var _terrain_weight := {}
## Obstacles a tank simply drives over (fences, wire, sandbags, low walls): counted so
## the tanks' own grid can leave those cells open.
var _soft_n := {}
## Cells only tanks cannot cross (anti-tank obstacles): men walk between the beams.
var tank_block := {}


func soft_box(center: Vector3, size: Vector3, delta: int, yaw := 0.0) -> void:
	for c in box_cells(center, size, yaw):
		var n := int(_soft_n.get(c, 0)) + delta
		if n > 0:
			_soft_n[c] = n
		else:
			_soft_n.erase(c)


func tank_block_box(center: Vector3, size: Vector3, delta: int, yaw := 0.0) -> void:
	for c in box_cells(center, size, yaw):
		var n := int(tank_block.get(c, 0)) + delta
		if n > 0:
			tank_block[c] = n
		else:
			tank_block.erase(c)


## Is there something here a tank cannot drive through?
func hard_for_tanks(c: Vector2i) -> bool:
	if tank_block.has(c):
		return true
	return int(_solid_n.get(c, 0)) + int(_vault_n.get(c, 0)) - int(_soft_n.get(c, 0)) > 0


func _init(half := 150.0, cell := 1.0) -> void:
	CELL = cell
	ORIGIN = Vector2(-half, -half)
	SIZE = Vector2i(int(roundf(half * 2.0 / CELL)), int(roundf(half * 2.0 / CELL)))
	astar.region = Rect2i(Vector2i.ZERO, SIZE)
	astar.cell_size = Vector2(CELL, CELL)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()


func world_to_cell(p: Vector3) -> Vector2i:
	return Vector2i(floori((p.x - ORIGIN.x) / CELL), floori((p.z - ORIGIN.y) / CELL))


func cell_to_world(c: Vector2i) -> Vector3:
	return Vector3(ORIGIN.x + (c.x + 0.5) * CELL, 0.0, ORIGIN.y + (c.y + 0.5) * CELL)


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
	var info := vault_info(p, Vector3.ZERO)
	if not info.is_empty():
		var h := clampf(float(info["height"]), 0.35, 1.15)
		var d: float = absf(float(info["signed_dist"]))
		var half_t: float = maxf(0.18, float(info["half_thick"]) + 0.16)
		return h * clampf(1.0 - d / half_t, 0.0, 1.0)
	var centre: Vector3 = _vault_at.get(c, cell_to_world(c)) if CELL > 1.0 else cell_to_world(c)
	var off: float = absf(p.z - centre.z) if vault[c] == "x" else absf(p.x - centre.x)
	return 0.75 * clampf(1.0 - off * 2.0, 0.0, 1.0)


## Structured obstacle metadata for realistic fence/sandbag/wall vaulting at pos moving along move_dir.
func vault_info(pos: Vector3, move_dir: Vector3) -> Dictionary:
	var cc := world_to_cell(pos)
	var best: Dictionary = {}
	var best_d := INF
	var flat_move := Vector2(move_dir.x, move_dir.z)
	if flat_move.length_squared() > 0.001:
		flat_move = flat_move.normalized()
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var cell := cc + Vector2i(dx, dz)
			var list: Array = _vault_meta.get(cell, [])
			for m in list:
				var c3: Vector3 = m["c"]
				var s3: Vector3 = m["s"]
				var yaw: float = float(m["yaw"])
				var d2 := Vector2(pos.x - c3.x, pos.z - c3.z)
				var cy := cos(yaw)
				var sy := sin(yaw)
				var lx := d2.x * cy - d2.y * sy
				var lz := d2.x * sy + d2.y * cy
				var hx := s3.x * 0.5
				var hz := s3.z * 0.5
				var along_x := s3.x >= s3.z
				var long_coord := lx if along_x else lz
				var long_half := hx if along_x else hz
				var cross_coord := lz if along_x else lx
				var cross_half := hz if along_x else hx
				if absf(long_coord) > long_half + 0.55:
					continue
				var dist_edge := maxf(0.0, absf(cross_coord) - cross_half)
				if dist_edge > 1.25:
					continue
				if dist_edge < best_d:
					best_d = dist_edge
					# Crossing normal in world XZ (perpendicular to the long axis of the obstacle)
					var n_local := Vector2(0.0, 1.0) if along_x else Vector2(1.0, 0.0)
					var n_world := Vector2(n_local.x * cy + n_local.y * sy, -n_local.x * sy + n_local.y * cy).normalized()
					if flat_move.length_squared() > 0.001:
						if n_world.dot(flat_move) < 0.0:
							n_world = -n_world
					elif cross_coord > 0.0:
						n_world = -n_world
					var along_local := Vector2(1.0, 0.0) if along_x else Vector2(0.0, 1.0)
					var along_world := Vector2(along_local.x * cy + along_local.y * sy, -along_local.x * sy + along_local.y * cy).normalized()
					var clamped_long := clampf(long_coord, -maxf(0.0, long_half - 0.15), maxf(0.0, long_half - 0.15))
					var edge_xz := Vector2(c3.x, c3.z) + along_world * clamped_long
					var h_obs := clampf(s3.y, 0.28, 1.25)
					var top_y := c3.y + s3.y * 0.5
					best = {
						"center": c3,
						"edge_world": Vector3(edge_xz.x, top_y, edge_xz.y),
						"normal": Vector3(n_world.x, 0.0, n_world.y),
						"along": Vector3(along_world.x, 0.0, along_world.y),
						"top_y": top_y,
						"height": h_obs,
						"half_thick": maxf(0.08, cross_half),
						"signed_dist": cross_coord,
						"dist_edge": dist_edge,
						"kind": "step" if h_obs <= 0.48 else "vault",
					}
	return best


func is_walkable_world(p: Vector3) -> bool:
	return is_walkable(world_to_cell(p))


## A low wall permits transit but not standing. Rooms are intentionally solid
## to the outdoor grid. A room route can cross that mask only at its door.
func permits_step(a: Vector3, b: Vector3, target: Vector3) -> bool:
	var src := world_to_cell(a)
	var dst := world_to_cell(b)
	if not in_bounds(dst):
		return false
	if not astar.is_point_solid(dst):
		if src.x != dst.x and src.y != dst.y and in_bounds(src) and not astar.is_point_solid(src):
			return not astar.is_point_solid(Vector2i(src.x, dst.y)) and not astar.is_point_solid(Vector2i(dst.x, src.y))
		return true
	# A crater can close the cell under a man. Let him walk out.
	if src == dst:
		return true
	for room in rooms:
		if room.contains(a) and room.contains(b):
			return true
		for door in room.doors:
			for end in door:
				if absf(target.x - end.x) < 0.01 and absf(target.z - end.z) < 0.01 and a.distance_squared_to(end) < 16.0:
					return true
	return false


## The cells a box footprint overlaps (supports arbitrary yaw without AABB corner bloat).
func box_cells(center: Vector3, size: Vector3, yaw := 0.0) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var rotated := absf(sin(yaw * 2.0)) > 0.04
	if rotated:
		var cy := cos(yaw)
		var sy := sin(yaw)
		var hx := size.x * 0.5
		var hz := size.z * 0.5
		var ax := absf(cy) * hx + absf(sy) * hz
		var az := absf(sy) * hx + absf(cy) * hz
		var c0 := world_to_cell(Vector3(center.x - ax, 0.0, center.z - az))
		var c1 := world_to_cell(Vector3(center.x + ax, 0.0, center.z + az))
		var pad := maxf(0.0, CELL * 0.5 - (0.35 if CELL > 1.0 else 0.02))
		for cx in range(c0.x, c1.x + 1):
			for cz in range(c0.y, c1.y + 1):
				var cell := Vector2i(cx, cz)
				if not in_bounds(cell):
					continue
				var w := cell_to_world(cell)
				var dx := w.x - center.x
				var dz := w.z - center.z
				var lx := dx * cy - dz * sy
				var lz := dx * sy + dz * cy
				if absf(lx) <= hx + pad and absf(lz) <= hz + pad:
					out.append(cell)
		if out.is_empty():
			var mid := world_to_cell(center)
			if in_bounds(mid):
				out.append(mid)
		return out
	# Axis-aligned (or 90-degree rotated) fast path
	var eff_x := size.x
	var eff_z := size.z
	if absf(sin(yaw)) > 0.7:
		eff_x = size.z
		eff_z = size.x
	if CELL > 1.0:
		# Wide cells: one counts when the box really reaches into it, not when it only grazes it,
		# or the gaps in fences and between houses would all close.
		var graze := 0.35
		var lo := Vector2((center.x - eff_x * 0.5 - ORIGIN.x + graze) / CELL, (center.z - eff_z * 0.5 - ORIGIN.y + graze) / CELL)
		var hi := Vector2((center.x + eff_x * 0.5 - ORIGIN.x - graze) / CELL, (center.z + eff_z * 0.5 - ORIGIN.y - graze) / CELL)
		var mid := world_to_cell(center)
		var a := Vector2i(floori(lo.x) if hi.x > lo.x else mid.x, floori(lo.y) if hi.y > lo.y else mid.y)
		var z := Vector2i(maxi(ceili(hi.x), a.x + 1) if hi.x > lo.x else mid.x + 1, maxi(ceili(hi.y), a.y + 1) if hi.y > lo.y else mid.y + 1)
		for cx in range(a.x, z.x):
			for cz in range(a.y, z.y):
				if in_bounds(Vector2i(cx, cz)):
					out.append(Vector2i(cx, cz))
		return out
	var min_x := center.x - eff_x * 0.5 - ORIGIN.x
	var max_x := center.x + eff_x * 0.5 - ORIGIN.x
	var min_z := center.z - eff_z * 0.5 - ORIGIN.y
	var max_z := center.z + eff_z * 0.5 - ORIGIN.y
	var eps := 0.02
	for cx in range(floori(min_x + eps), maxi(floori(min_x + eps) + 1, ceili(max_x - eps))):
		for cz in range(floori(min_z + eps), maxi(floori(min_z + eps) + 1, ceili(max_z - eps))):
			var c := Vector2i(cx, cz)
			if in_bounds(c):
				out.append(c)
	return out


## Marks every cell overlapped by the box footprint as solid.
func block_box(center: Vector3, size: Vector3, yaw := 0.0) -> void:
	for c in box_cells(center, size, yaw):
		_solid_n[c] = int(_solid_n.get(c, 0)) + 1
		astar.set_point_solid(c, true)


## An obstacle is gone (destroyed): its cells open again unless something else is there.
func unblock_box(center: Vector3, size: Vector3, yaw := 0.0) -> void:
	for c in box_cells(center, size, yaw):
		var n := int(_solid_n.get(c, 0)) - 1
		if n > 0:
			_solid_n[c] = n
			continue
		_solid_n.erase(c)
		if not _terrain_solid.has(c):
			astar.set_point_solid(c, false)
			if vault.has(c):
				astar.set_point_weight_scale(c, 3.0)


## A low wall: crossing it costs extra time, so paths only climb when it saves a detour.
func vault_box(center: Vector3, size: Vector3, yaw := 0.0) -> void:
	var cy := absf(cos(yaw))
	var sy := absf(sin(yaw))
	var wx := size.x * cy + size.z * sy
	var wz := size.x * sy + size.z * cy
	var axis := "x" if wx >= wz else "z"
	var meta := {"c": center, "s": size, "yaw": yaw}
	for c in box_cells(center, size, yaw):
		_vault_n[c] = int(_vault_n.get(c, 0)) + 1
		if not _vault_meta.has(c):
			_vault_meta[c] = []
		(_vault_meta[c] as Array).append(meta)
		if not astar.is_point_solid(c):
			vault[c] = axis
			_vault_at[c] = center
			astar.set_point_weight_scale(c, 3.0)


func unvault_box(center: Vector3, size: Vector3, yaw := 0.0) -> void:
	for c in box_cells(center, size, yaw):
		if _vault_meta.has(c):
			var list: Array = _vault_meta[c]
			for i in range(list.size() - 1, -1, -1):
				if (list[i]["c"] as Vector3).distance_squared_to(center) < 0.04:
					list.remove_at(i)
					break
			if list.is_empty():
				_vault_meta.erase(c)
		var n := int(_vault_n.get(c, 0)) - 1
		if n > 0:
			_vault_n[c] = n
			continue
		_vault_n.erase(c)
		vault.erase(c)
		_vault_at.erase(c)
		_vault_meta.erase(c)
		astar.set_point_weight_scale(c, float(_terrain_weight.get(c, 1.0)))


## Steep ground: cliffs block, slopes cost extra (climbing out of the ravine is slow).
func apply_terrain(terrain, slopes := PackedFloat64Array()) -> void:
	for x in range(SIZE.x):
		for y in range(SIZE.y):
			apply_terrain_cell(terrain, Vector2i(x, y), slopes[y * SIZE.x + x] if not slopes.is_empty() else -1.0)


## The ground changed here (a new crater): redo the slope rules for these cells.
func apply_terrain_area(terrain, center: Vector3, radius: float) -> void:
	var cc := world_to_cell(center)
	var r := ceili(radius / CELL)
	for dx in range(-r, r + 1):
		for dy in range(-r, r + 1):
			var c := cc + Vector2i(dx, dy)
			if not in_bounds(c):
				continue
			if _terrain_solid.has(c):
				_terrain_solid.erase(c)
				if not _solid_n.has(c):
					astar.set_point_solid(c, false)
			_terrain_weight.erase(c)
			if not vault.has(c):
				astar.set_point_weight_scale(c, 1.0)
			apply_terrain_cell(terrain, c)


func apply_terrain_cell(terrain, c: Vector2i, slope := -1.0) -> void:
	if astar.is_point_solid(c):
		return
	var p := cell_to_world(c)
	var s: float = slope if slope >= 0.0 else terrain.slope_at(p.x, p.z)
	if not terrain.SWAMPS.is_empty() and terrain.zone_at(p.x, p.z) == "swamp":
		s = maxf(s, 0.5)  # the bog is slow: paths go round it when they can
	if s > 1.25:
		_terrain_solid[c] = true
		astar.set_point_solid(c, true)
	elif s > 0.25:
		_terrain_weight[c] = 1.0 + s * 2.5
		if not vault.has(c):
			astar.set_point_weight_scale(c, 1.0 + s * 2.5)


func nearest_walkable(c: Vector2i, reserved := {}) -> Vector2i:
	if is_walkable(c) and not reserved.has(c):
		return c
	for r in range(1, 10):
		var best := Vector2i(-1, -1)
		var best_d := INF
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var n := c + Vector2i(dx, dy)
				if is_walkable(n) and not reserved.has(n):
					var d := float(dx * dx + dy * dy)
					if d < best_d:
						best_d = d
						best = n
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)


func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var ra = room_at(from)
	var rb = room_at(to)
	if ra == null and rb == null:
		return _open_path(from, to)
	if ra == rb:
		return PackedVector3Array([to])
	# In and out by the door.
	var head := PackedVector3Array()
	var tail := PackedVector3Array()
	if ra != null:
		var d := _door(ra, to)
		head = PackedVector3Array([d[1], d[0]])
		from = d[0]
	if rb != null:
		var d := _door(rb, from)
		tail = PackedVector3Array([d[0], d[1], to])
		to = d[0]
	var mid := _open_path(from, to)
	if mid.is_empty():
		return mid
	head.append_array(mid)
	head.append_array(tail)
	return head


var rooms: Array = []  # houses that can be entered (HouseRoom)


func room_at(p: Vector3):
	for r in rooms:
		if r.contains(p):
			return r
	return null


func _door(room, other: Vector3) -> Array:
	var best: Array = room.doors[0]
	for d in room.doors:
		if d[0].distance_to(other) < best[0].distance_to(other):
			best = d
	return best


func _open_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var a := nearest_walkable(world_to_cell(from))
	var b := nearest_walkable(world_to_cell(to))
	if a.x < 0 or b.x < 0:
		return out
	# Only shortcut adjacent steps. Longer routes must still account for
	# the cost of slopes, marshes and vaulting.
	if a == b and a == world_to_cell(from) and b == world_to_cell(to):
		return PackedVector3Array([Vector3(to.x, 0.0, to.z)])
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
		# Bracket the obstruction instead of ray marching forty overlapping
		# segments at every turn in a village.
		if j > i and not segment_clear(cur, pts[j]):
			var high := j
			j = i
			while high - j > 1:
				var mid := (high + j) / 2
				if segment_clear(cur, pts[mid]):
					j = mid
				else:
					high = mid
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
