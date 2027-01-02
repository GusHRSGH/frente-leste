class_name CoverMap
extends RefCounted
## Cover generated from the real geometry of the map (the Defilade idea):
## for every walkable cell next to an obstacle, rays are cast in 8 directions at
## knee and head height. A hit at knee height means cover in that direction;
## a hit at head height too means the cover is high (soldier must lean out to fire).

const MASK_WORLD := 1
const MASK_COVER := 1 | 4 | 8  # World + Vehicle wrecks + Tree trunks (OrganicTrees.TRUNK_LAYER)
const RAY_LEN := 1.65
const LOW_Y := 0.42
const HIGH_Y := 1.08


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
		Loading.beat()
		for y in range(grid.SIZE.y):
			var c := Vector2i(x, y)
			if not grid.is_walkable(c):
				continue
			var p: Vector3 = grid.cell_to_world(c)
			if terrain != null:
				p.y = terrain.h(p)
			if not _near_obstacle(c) and OrganicTrees.trunk_near(p, grid.CELL + 1.4) == Vector3.INF and not (terrain != null and _terrain_lip(terrain, p)):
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
	var r := ceili(radius / maxf(grid.CELL, 0.5))
	for dx in range(-r, r + 1):
		for dy in range(-r, r + 1):
			var c := cc + Vector2i(dx, dy)
			if not grid.in_bounds(c):
				continue
			var p: Vector3 = grid.cell_to_world(c)
			if p.distance_to(Vector3(center.x, 0.0, center.z)) > radius:
				continue  # before anything is erased: it would not come back
			if indoors.has(c):
				var keep_in: Array = []
				for icp in indoors[c]:
					if icp.room != null and is_instance_valid(icp.room) and not icp.room.roof_gone:
						keep_in.append(icp)
					else:
						points.erase(icp)
				if keep_in.is_empty():
					indoors.erase(c)
				else:
					indoors[c] = keep_in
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
	_snug(space, terrain, cp)
	for i in range(8):
		var d := Vector3.RIGHT.rotated(Vector3.UP, -i * TAU / 8.0)
		if not _ray(space, cp.pos + Vector3(0.0, LOW_Y, 0.0), d):
			continue
		cp.dirs.append(d)
		cp.high.append(_ray(space, cp.pos + Vector3(0.0, HIGH_Y, 0.0), d))


## Move up to the nearest wall, sandbag, fence or tree trunk within reach so soldiers hug real cover.
func _snug(space: PhysicsDirectSpaceState3D, terrain, cp: CoverPoint) -> void:
	var from := cp.pos + Vector3(0.0, LOW_Y, 0.0)
	var best := INF
	var dir := Vector3.ZERO
	var reach := maxf(1.5, grid.CELL + 0.6)
	for i in range(8):
		var d := Vector3.RIGHT.rotated(Vector3.UP, -i * TAU / 8.0)
		var q := PhysicsRayQueryParameters3D.create(from, from + d * reach, MASK_COVER, _skip)
		q.hit_from_inside = true
		var hit := space.intersect_ray(q)
		if not hit.is_empty() and from.distance_to(hit["position"]) < best:
			best = from.distance_to(hit["position"])
			dir = d
	if best == INF or best < 0.55:
		return
	var mid: Vector3 = grid.cell_to_world(cp.cell)
	var lim: float = maxf(0.25, grid.CELL * 0.5 - 0.08)
	var p := cp.pos + dir * (best - 0.55)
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
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * RAY_LEN, MASK_COVER, _skip)
	q.hit_from_inside = true
	return not space.intersect_ray(q).is_empty()


func point_near(pos: Vector3):
	if grid == null:
		return null
	var cc: Vector2i = grid.world_to_cell(pos)
	var best = null
	var best_d := 0.85
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var c := cc + Vector2i(dx, dy)
			for cp in indoors.get(c, []):
				var d: float = cp.pos.distance_to(pos)
				if d < minf(0.55, best_d):
					best_d = d
					best = cp
			if by_cell.has(c):
				var cp = by_cell[c]
				var d: float = cp.pos.distance_to(pos)
				if d < best_d:
					best_d = d
					best = cp
	return best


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
	var r := ceili(radius / maxf(grid.CELL, 0.5))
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
	var real_threats := not threats.is_empty()
	for i in range(mini(12 if need_view else 6, cands.size())):
		if cands[i][0] + VIEW_BONUS <= best_score:
			break  # not even a view would make this one better
		var cp = cands[i][1]
		var t := _nearest(ths, cp.pos)
		# Verify with a real ray only against actual enemy positions (and at crouched-low 0.55m so
		# genuine fences, sandbags and crater lips are not discarded when the enemy is on slight slope).
		if real_threats and battle.has_los_solid(t + Vector3(0.0, 1.4, 0.0), cp.pos + Vector3(0.0, 0.55, 0.0)):
			continue
		var score: float = cands[i][0]
		if real_threats:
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


## Lightweight lookup for FormationManager.COVER_ARC: nearest free cover point protecting toward `threat_pos`.
func nearest_free(probe: Vector3, threat_pos: Vector3, radius: float):
	if grid == null:
		return null
	var cc: Vector2i = grid.world_to_cell(probe)
	var r := ceili(radius / maxf(grid.CELL, 0.5))
	var best = null
	var best_score := -INF
	for dx in range(-r, r + 1):
		for dy in range(-r, r + 1):
			var c := cc + Vector2i(dx, dy)
			for cp in _at(c):
				var dc: float = cp.pos.distance_to(probe)
				if dc > radius:
					continue
				if cp.reserved_by != null and is_instance_valid(cp.reserved_by) and cp.reserved_by.is_active():
					continue
				var prot := protection(cp, [threat_pos])
				if prot <= 0.0:
					continue
				var sc: float = prot * 8.0 - dc
				if sc > best_score:
					best_score = sc
					best = cp
	return best


## Squad-level magnetic cover snapping for RMB click, RMB drag line, and AUTO COVER.
## Keeps soldiers in left-to-right order along `axis` (zero path crossing) and aligns
## them cleanly along walls, fences, sandbags, trenches, and crater rims facing `face_dir`.
func find_cover_slots_for_group(men: Array, center: Vector3, axis: Vector3, face_dir: Vector3,
		line_a, line_b, threats: Array, battle, search_radius := 6.5) -> Dictionary:
	var out := {}
	if men.is_empty() or grid == null:
		return out
	var has_drag: bool = line_a != null and line_b != null and (line_b - line_a).length() > 1.5
	if not has_drag and search_radius <= 0.1:
		return out

	var fdir := Vector3(face_dir.x, 0.0, face_dir.z)
	if fdir.length_squared() < 0.001:
		fdir = Vector3.RIGHT
	fdir = fdir.normalized()
	var ax := Vector3(axis.x, 0.0, axis.z)
	if ax.length_squared() < 0.001:
		ax = Vector3(-fdir.z, 0.0, fdir.x)
	ax = ax.normalized()

	# Filter nearby real threats (within 150m) so far-away map-edge enemies don't ruin local wall snapping.
	var near_threats: Array = []
	for t in threats:
		if (t as Vector3).distance_to(center) < 150.0:
			near_threats.append(t)
	var v_threat := center + fdir * 60.0

	# Determine scan bounding box in grid coordinates.
	var min_x := center.x - search_radius
	var max_x := center.x + search_radius
	var min_z := center.z - search_radius
	var max_z := center.z + search_radius
	var drag_corridor := 3.4
	if has_drag:
		min_x = minf(line_a.x, line_b.x) - drag_corridor
		max_x = maxf(line_a.x, line_b.x) + drag_corridor
		min_z = minf(line_a.z, line_b.z) - drag_corridor
		max_z = maxf(line_a.z, line_b.z) + drag_corridor

	var c_min: Vector2i = grid.world_to_cell(Vector3(min_x, 0.0, min_z))
	var c_max: Vector2i = grid.world_to_cell(Vector3(max_x, 0.0, max_z))
	var x0 := mini(c_min.x, c_max.x)
	var x1 := maxi(c_min.x, c_max.x)
	var y0 := mini(c_min.y, c_max.y)
	var y1 := maxi(c_min.y, c_max.y)

	var a2 := Vector2(line_a.x, line_a.z) if has_drag else Vector2.ZERO
	var b2 := Vector2(line_b.x, line_b.z) if has_drag else Vector2.ZERO
	var ab2 := b2 - a2
	var ab_len_sq := maxf(ab2.length_squared(), 0.0001)

	# Collect every valid candidate cover point along the dragged line or around the clicked point.
	var cands: Array = []  # [score, cp, dir_dot, is_high]
	for cx in range(x0, x1 + 1):
		for cy in range(y0, y1 + 1):
			var c := Vector2i(cx, cy)
			if not grid.in_bounds(c):
				continue
			for cp in _at(c):
				if cp.room != null:
					continue  # houses are handled by _house_plan / _garrison
				var owner = cp.reserved_by
				if owner != null and is_instance_valid(owner) and owner.is_active() and not men.has(owner):
					continue
				if battle.structures != null and battle.structures.is_hazard(cp.pos):
					continue
				# Distance check to dragged line segment or click center
				var dist_metric := 0.0
				if has_drag:
					var p2 := Vector2(cp.pos.x, cp.pos.z)
					var t_seg := clampf((p2 - a2).dot(ab2) / ab_len_sq, 0.0, 1.0)
					var closest := a2 + ab2 * t_seg
					dist_metric = p2.distance_to(closest)
					if dist_metric > drag_corridor:
						continue
				else:
					dist_metric = Vector2(cp.pos.x - center.x, cp.pos.z - center.z).length()
					if dist_metric > search_radius:
						continue

				# Directional alignment with player's dragged facing (or nearby real threats)
				var face_dot := -1.0
				var is_high := false
				for k in range(cp.dirs.size()):
					var dd: float = cp.dirs[k].dot(fdir)
					if dd > face_dot:
						face_dot = dd
						is_high = cp.high[k]
				var prot_threat := protection(cp, near_threats) if not near_threats.is_empty() else 0.0
				var prot_face := protection(cp, [v_threat])

				var eff_prot := 0.0
				if has_drag:
					# Player explicitly drew the firing/cover line: respect their chosen facing first!
					eff_prot = maxf(prot_face, 0.85 if face_dot > 0.50 else 0.0)
					if eff_prot <= 0.0:
						continue
					eff_prot += prot_threat * 0.25
				else:
					# Click / AUTO COVER: protect against real nearby threats if any, else chosen facing.
					eff_prot = prot_threat if not near_threats.is_empty() else maxf(prot_face, 0.85 if face_dot > 0.50 else 0.0)
					if eff_prot <= 0.0 and face_dot > 0.50:
						eff_prot = 0.55  # still snap to nearby wall facing travel dir if enemies are off-angle
					if eff_prot <= 0.0:
						continue

				# Reject spots already occupied by an active friendly outside our selected group
				var blocked_by_other := false
				for f in battle.active_soldiers(men[0].team):
					if not men.has(f) and f.global_position.distance_squared_to(cp.pos) < 0.85:
						blocked_by_other = true
						break
				if blocked_by_other:
					continue

				var score: float = eff_prot * 10.0 + (0.9 if is_high else 0.0) - dist_metric * (1.85 if has_drag else 0.65)
				if not near_threats.is_empty():
					var t_near: Vector3 = _nearest(near_threats, cp.pos)
					if battle.has_los_solid(t_near + Vector3(0.0, 1.12, 0.0), cp.pos + Vector3(0.0, 0.48, 0.0)):
						score -= 5.0  # penalize exposed cover edges when real enemy LOS hits crouch height
				cands.append([score, cp, face_dot, is_high])

	if cands.is_empty():
		return out

	cands.sort_custom(func(a, b): return a[0] > b[0])

	# Greedily pick up to men.size() well-spaced cover slots (>= 1.15m apart).
	var picked: Array = []
	var min_sep := 1.15
	for item in cands:
		if picked.size() >= men.size():
			break
		var cp = item[1]
		var too_close := false
		for q in picked:
			if cp.pos.distance_squared_to(q.pos) < min_sep * min_sep:
				too_close = true
				break
		if not too_close:
			picked.append(cp)

	if picked.is_empty():
		return out

	# Sort both picked cover slots and soldiers left-to-right along `axis` so nobody crosses paths!
	picked.sort_custom(func(a, b): return a.pos.dot(ax) < b.pos.dot(ax))
	var sorted_men: Array = men.duplicate()
	sorted_men.sort_custom(func(a, b): return a.global_position.dot(ax) < b.global_position.dot(ax))

	# If fewer cover slots than men, match the men whose order along the line best aligns with the slots.
	var k := picked.size()
	var n := sorted_men.size()
	if k == n:
		for i in range(n):
			out[sorted_men[i]] = picked[i]
	else:
		# Center-biased assignment so middle/front men grab the wall cleanly while flanks keep formation.
		var start_idx := (n - k) / 2
		for i in range(k):
			out[sorted_men[start_idx + i]] = picked[i]
	return out


const VIEW_BONUS := 4.0


## Can a man in this spot shoot at the threat, by standing up or leaning out?
func has_view(cp, threat: Vector3, battle) -> bool:
	var at := threat + Vector3(0.0, 0.8, 0.0)
	var up: Vector3 = cp.pos + Vector3(0.0, 1.0, 0.0)
	if battle.has_los_solid(up, at):
		return true
	var side: Vector3 = threat - cp.pos
	side.y = 0.0
	if side.length_squared() < 0.001:
		return false
	side = side.normalized().cross(Vector3.UP) * 0.34
	for off in [side, -side]:
		if grid.is_walkable_world(cp.pos + off) and battle.has_los_solid(cp.pos + off + Vector3(0.0, 0.82, 0.0), at):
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
