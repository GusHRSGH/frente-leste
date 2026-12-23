extends RefCounted
## Cover generated from the real geometry of the map (the Defilade idea):
## for every walkable cell next to an obstacle, rays are cast in 8 directions at
## knee and head height. A hit at knee height means cover in that direction;
## a hit at head height too means the cover is high (soldier must lean out to fire).

const MASK_WORLD := 1
const RAY_LEN := 1.6
const LOW_Y := 0.5
const HIGH_Y := 1.5


class CoverPoint:
	var pos: Vector3
	var cell: Vector2i
	var dirs: Array[Vector3] = []
	var high: Array[bool] = []
	var reserved_by = null


var points: Array = []
var by_cell := {}
var grid


func build(space: PhysicsDirectSpaceState3D, nav_grid, terrain = null) -> void:
	grid = nav_grid
	points.clear()
	by_cell.clear()
	for x in range(grid.SIZE.x):
		for y in range(grid.SIZE.y):
			var c := Vector2i(x, y)
			if not grid.is_walkable(c):
				continue
			var p: Vector3 = grid.cell_to_world(c)
			if terrain != null:
				p.y = terrain.h(p)
			if not _near_obstacle(c) and not (terrain != null and _terrain_lip(terrain, p)):
				continue
			var cp := CoverPoint.new()
			cp.pos = p
			cp.cell = c
			for i in range(8):
				var ang := i * TAU / 8.0
				var d := Vector3(cos(ang), 0.0, sin(ang))
				if not _ray(space, p + Vector3(0.0, LOW_Y, 0.0), d):
					continue
				cp.dirs.append(d)
				cp.high.append(_ray(space, p + Vector3(0.0, HIGH_Y, 0.0), d))
			if not cp.dirs.is_empty():
				points.append(cp)
				by_cell[c] = cp


## Something new appeared (a knocked-out tank): redo the cover points around it.
func rebuild_area(space: PhysicsDirectSpaceState3D, nav_grid, terrain, center: Vector3, radius: float) -> void:
	grid = nav_grid
	_skip.assign(live_vehicles.call() if live_vehicles.is_valid() else [])
	var cc: Vector2i = grid.world_to_cell(center)
	var r := ceili(radius)
	for dx in range(-r, r + 1):
		for dy in range(-r, r + 1):
			var c := cc + Vector2i(dx, dy)
			if not grid.in_bounds(c):
				continue
			if by_cell.has(c):
				var old = by_cell[c]
				points.erase(old)
				by_cell.erase(c)
			if not grid.is_walkable(c):
				continue
			var p: Vector3 = grid.cell_to_world(c)
			if p.distance_to(Vector3(center.x, 0.0, center.z)) > radius:
				continue
			p.y = terrain.h(p)
			var cp := CoverPoint.new()
			cp.pos = p
			cp.cell = c
			for i in range(8):
				var ang := i * TAU / 8.0
				var d := Vector3(cos(ang), 0.0, sin(ang))
				if not _ray(space, p + Vector3(0.0, LOW_Y, 0.0), d):
					continue
				cp.dirs.append(d)
				cp.high.append(_ray(space, p + Vector3(0.0, HIGH_Y, 0.0), d))
			if not cp.dirs.is_empty():
				points.append(cp)
				by_cell[c] = cp


func _near_obstacle(c: Vector2i) -> bool:
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			var n: Vector2i = c + Vector2i(dx, dy)
			if grid.in_bounds(n) and not grid.is_walkable(n):
				return true
	return false


## A bank, crater rim or ravine edge right next to the cell: the ground itself is cover.
func _terrain_lip(terrain, p: Vector3) -> bool:
	for o in [Vector3(1.2, 0, 0), Vector3(-1.2, 0, 0), Vector3(0, 0, 1.2), Vector3(0, 0, -1.2)]:
		if terrain.h(p + o) - p.y > 0.45:
			return true
	return false


## Returns the bodies of tanks that can still drive off: only wrecks are lasting cover.
var live_vehicles: Callable
var _skip: Array[RID] = []


func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * RAY_LEN, MASK_WORLD | 4, _skip)
	return not space.intersect_ray(q).is_empty()


func point_near(pos: Vector3):
	var c: Vector2i = grid.world_to_cell(pos)
	if by_cell.has(c) and by_cell[c].pos.distance_to(pos) < 0.8:
		return by_cell[c]
	return null


## 0..1: share of the threats this point protects against.
func protection(cp, threats: Array) -> float:
	if cp == null or threats.is_empty():
		return 0.0
	var total := 0.0
	for t in threats:
		var to: Vector3 = t - cp.pos
		to.y = 0.0
		if to.length() < 1.0:
			continue
		to = to.normalized()
		var best := 0.0
		for d in cp.dirs:
			best = maxf(best, d.dot(to))
		if best > 0.8:
			total += 1.0
		elif best > 0.55:
			total += 0.6
	return total / threats.size()


func protection_at(pos: Vector3, threats: Array) -> float:
	return protection(point_near(pos), threats)


func is_high_against(cp, threat: Vector3) -> bool:
	var to: Vector3 = threat - cp.pos
	to.y = 0.0
	to = to.normalized()
	var best := -2.0
	var high := false
	for k in range(cp.dirs.size()):
		var dd: float = cp.dirs[k].dot(to)
		if dd > best:
			best = dd
			high = cp.high[k]
	return high


## Best free cover point within radius of center against the given threats.
## If there are no known threats, fallback is used as the threat direction.
func find_cover(soldier, center: Vector3, radius: float, threats: Array, fallback: Vector3, battle):
	var ths: Array = threats
	if ths.is_empty():
		ths = [fallback]
	var cands: Array = []
	var cc: Vector2i = grid.world_to_cell(center)
	var r := ceili(radius)
	for dx in range(-r, r + 1):
		for dy in range(-r, r + 1):
			var c := cc + Vector2i(dx, dy)
			if not by_cell.has(c):
				continue
			var cp = by_cell[c]
			var dc: float = cp.pos.distance_to(center)
			if dc > radius:
				continue
			var owner = cp.reserved_by
			if owner != null and owner != soldier and is_instance_valid(owner) and owner.is_active():
				continue
			if battle.friend_near(soldier, cp.pos, 1.2):
				continue
			if battle.structures != null and battle.structures.is_hazard(cp.pos):
				continue
			var prot := protection(cp, ths)
			if prot <= 0.0:
				continue
			var score: float = prot * 10.0 - dc * 0.35 - cp.pos.distance_to(soldier.global_position) * 0.12
			for t in ths:
				if cp.pos.distance_to(t) < 6.0:
					score -= 6.0
			cands.append([score, cp, prot])
	cands.sort_custom(func(a, b): return a[0] > b[0])
	for i in range(mini(6, cands.size())):
		var cp = cands[i][1]
		var t := _nearest(ths, cp.pos)
		# Verify with a real ray: a crouched soldier there must be hidden from the threat.
		if battle.has_los_solid(t + Vector3(0.0, 1.5, 0.0), cp.pos + Vector3(0.0, 0.7, 0.0)):
			continue
		if battle.dev != null:
			_explain(soldier, cands, i, battle)
		return cp
	if battle.dev != null:
		_explain(soldier, cands, -1, battle)
	return null


## Dev Mode: keep the reasoning so it can be drawn over the soldier.
func _explain(soldier, cands: Array, picked: int, battle) -> void:
	var top: Array = []
	for c in cands.slice(0, 6):
		top.append([c[0], c[1].pos])
	soldier.cover_debug = {"time": battle.sim_time, "count": cands.size(), "top": top, "skipped": maxi(picked, 0),
		"picked": cands[picked][1].pos if picked >= 0 else null, "score": cands[picked][0] if picked >= 0 else 0.0,
		"prot": cands[picked][2] if picked >= 0 else 0.0,
		"dist": cands[picked][1].pos.distance_to(soldier.global_position) if picked >= 0 else 0.0}


func _nearest(ths: Array, p: Vector3) -> Vector3:
	var best: Vector3 = ths[0]
	for t in ths:
		if p.distance_to(t) < p.distance_to(best):
			best = t
	return best
