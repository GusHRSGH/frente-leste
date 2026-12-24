class_name CoverMap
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
	var room = null  # the house whose window it is


var points: Array = []
var by_cell := {}
var indoors := {}  # cell -> the windows in it; more than one may share a wide cell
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
			_look_round(space, terrain, cp)
			if not cp.dirs.is_empty():
				points.append(cp)
				by_cell[c] = cp


func add_rooms(rooms: Array) -> void:
	for r in rooms:
		for cp in r.stations + r.floor_spots:
			points.append(cp)
			if not indoors.has(cp.cell):
				indoors[cp.cell] = []
			indoors[cp.cell].append(cp)


func _at(c: Vector2i) -> Array:
	var out: Array = indoors.get(c, []).duplicate()
	if by_cell.has(c):
		out.append(by_cell[c])
	return out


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
			var p: Vector3 = grid.cell_to_world(c)
			if p.distance_to(Vector3(center.x, 0.0, center.z)) > radius:
				continue  # before anything is erased: it would not come back
			if by_cell.has(c):
				var old = by_cell[c]
				points.erase(old)
				by_cell.erase(c)
			if not grid.is_walkable(c):
				continue
			p.y = terrain.h(p)
			var cp := CoverPoint.new()
			cp.pos = p
			cp.cell = c
			_look_round(space, terrain, cp)
			if not cp.dirs.is_empty():
				points.append(cp)
				by_cell[c] = cp


func _look_round(space: PhysicsDirectSpaceState3D, terrain, cp: CoverPoint) -> void:
	if grid.CELL > 1.0:
		_snug(space, terrain, cp)
	for i in range(8):
		var d := Vector3.RIGHT.rotated(Vector3.UP, -i * TAU / 8.0)
		if not _ray(space, cp.pos + Vector3(0.0, LOW_Y, 0.0), d):
			continue
		cp.dirs.append(d)
		cp.high.append(_ray(space, cp.pos + Vector3(0.0, HIGH_Y, 0.0), d))


## Wide cells: their middle can be two metres from the wall. Move up to the nearest thing in reach.
func _snug(space: PhysicsDirectSpaceState3D, terrain, cp: CoverPoint) -> void:
	var from := cp.pos + Vector3(0.0, LOW_Y, 0.0)
	var best := INF
	var dir := Vector3.ZERO
	for i in range(8):
		var d := Vector3.RIGHT.rotated(Vector3.UP, -i * TAU / 8.0)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + d * (grid.CELL + 0.6), MASK_WORLD | 4, _skip))
		if not hit.is_empty() and from.distance_to(hit["position"]) < best:
			best = from.distance_to(hit["position"])
			dir = d
	if best == INF or best < 0.6:
		return
	var mid: Vector3 = grid.cell_to_world(cp.cell)
	var lim: float = grid.CELL * 0.5 - 0.1
	var p := cp.pos + dir * (best - 0.6)
	p.x = clampf(p.x, mid.x - lim, mid.x + lim)
	p.z = clampf(p.z, mid.z - lim, mid.z + lim)
	if terrain != null:
		p.y = terrain.h(p)
	cp.pos = p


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
	for cp in indoors.get(c, []):
		if cp.pos.distance_to(pos) < 0.5:
			return cp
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
## need_view: only spots he can shoot from; otherwise a view is a strong plus.
func find_cover(soldier, center: Vector3, radius: float, threats: Array, fallback: Vector3, battle, need_view := false):
	var ths: Array = threats
	if ths.is_empty():
		ths = [fallback]
	var cands: Array = []
	var mine = grid.room_at(soldier.global_position)
	var cc: Vector2i = grid.world_to_cell(center)
	var r := ceili(radius)
	for dx in range(-r, r + 1):
		for dy in range(-r, r + 1):
			var c := cc + Vector2i(dx, dy)
			for cp in _at(c):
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
				if cp.room != mine:
					if mine != null and soldier.state != soldier.State.RETREATING:
						continue  # who holds a house holds it
					score -= 3.0  # round by the door, not through the wall
				cands.append([score, cp, prot])
	cands.sort_custom(func(a, b): return a[0] > b[0])
	var best := -1
	var best_score := -INF
	for i in range(mini(12 if need_view else 6, cands.size())):
		if cands[i][0] + VIEW_BONUS <= best_score:
			break  # not even a view would make this one better
		var cp = cands[i][1]
		var t := _nearest(ths, cp.pos)
		# Verify with a real ray: a crouched soldier there must be hidden from the threat.
		if battle.has_los_solid(t + Vector3(0.0, 1.5, 0.0), cp.pos + Vector3(0.0, 0.7, 0.0)):
			continue
		var score: float = cands[i][0]
		if not threats.is_empty():
			if has_view(cp, t, battle):
				score += VIEW_BONUS
			elif need_view:
				continue
		if score > best_score:
			best_score = score
			best = i
	if battle.dev != null:
		_explain(soldier, cands, best, battle)
	return cands[best][1] if best >= 0 else null


const VIEW_BONUS := 4.0


## Can a man in this spot shoot at the threat, by standing up or leaning out?
func has_view(cp, threat: Vector3, battle) -> bool:
	var at := threat + Vector3(0.0, 0.8, 0.0)
	var up: Vector3 = cp.pos + Vector3(0.0, 1.0, 0.0)
	if battle.has_los_solid(up, at):
		return true
	var side: Vector3 = threat - cp.pos
	side.y = 0.0
	side = side.normalized().cross(Vector3.UP) * 0.9
	for off in [side, -side]:
		if grid.is_walkable_world(cp.pos + off) and battle.has_los_solid(cp.pos + off + Vector3(0.0, 0.6, 0.0), at):
			return true
	return false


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
