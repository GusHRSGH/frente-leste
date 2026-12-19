class_name RoadNetwork
extends RefCounted
## Hierarchical, organic, curved 4-level road network for Eastern Front 1941 maps.
## Level 1 (MAIN):      Wide dirt highway connecting spawns, village core & objectives (tank-capable).
## Level 2 (SECONDARY): Branching curved roads to hamlets, kolkhoz, khutir & flanks (tank-capable).
## Level 3 (STREET):    Internal village streets, loops & spurs serving housing clusters.
## Level 4 (PATH):      Narrow rural footpaths connecting yards->fields, roads->woods & military works.
##
## Features Catmull-Rom spline smoothing, natural width variation, 32m spatial hash for O(1)
## terrain painting / clearance queries, lot generation along segments, and BFS connectivity check.

enum Level {
	MAIN = 1,
	SECONDARY = 2,
	STREET = 3,
	PATH = 4,
}

const WIDTHS := {
	Level.MAIN: 6.6,
	Level.SECONDARY: 4.8,
	Level.STREET: 3.6,
	Level.PATH: 2.2,
}

const BUCKET := 32.0

var nodes: Array = []          # [{id: int, pos: Vector2, kind: String}]
var segments: Array = []       # [{a: Vector2, b: Vector2, na: int, nb: int, w: float, level: int, tag: String}]
var intersections: Array = []  # Array[Vector2]
var _grid: Dictionary = {}     # Vector2i -> Array[int] (segment indices)
var _adj: Dictionary = {}      # node_id -> Array[int] (connected node_ids)
var _noise := FastNoiseLite.new()


func _init(seed_v: int = 1941) -> void:
	_noise.seed = seed_v ^ 0x2f6e
	_noise.frequency = 0.085


func add_node(pos: Vector2, kind: String = "junction") -> int:
	# Snap to existing node within 6.5m to guarantee clean topological junctions
	var nearest_id := -1
	var nearest_d := 1e9
	for n in nodes:
		var d := (n["pos"] as Vector2).distance_to(pos)
		if d < nearest_d:
			nearest_d = d
			nearest_id = int(n["id"])
	if nearest_id >= 0 and nearest_d < 6.5:
		intersections.append(nodes[nearest_id]["pos"])
		return nearest_id
	var id := nodes.size()
	nodes.append({"id": id, "pos": pos, "kind": kind})
	_adj[id] = []
	# If starting/ending a branch on an existing road segment, link topologically to nearest road node
	if kind == "endpoint" and nearest_id >= 0 and nearest_d < 36.0 and distance_to_road(pos, Level.PATH) < 12.0:
		(_adj[id] as Array).append(nearest_id)
		(_adj[nearest_id] as Array).append(id)
		intersections.append(pos)
	return id


## Adds a smooth curved polyline through `ctrl_pts` using Catmull-Rom subdivision.
## Returns array of created segment indices.
func add_curved_road(ctrl_pts: Array, level: int, tag: String = "", subdiv: int = 4, width_override: float = -1.0) -> Array:
	if ctrl_pts.size() < 2:
		return []
	var w: float = width_override if width_override > 0.0 else float(WIDTHS[level])
	var sampled: Array = _catmull_rom(ctrl_pts, subdiv)
	var created: Array = []
	var prev_id := add_node(sampled[0], "endpoint")
	for i in range(1, sampled.size()):
		var cur_pos: Vector2 = sampled[i]
		var cur_id := add_node(cur_pos, "endpoint" if i == sampled.size() - 1 else "waypoint")
		if cur_id == prev_id:
			continue
		var seg_idx := _add_segment(prev_id, cur_id, w, level, tag)
		created.append(seg_idx)
		prev_id = cur_id
	return created


func _add_segment(na: int, nb: int, w: float, level: int, tag: String) -> int:
	var pa: Vector2 = nodes[na]["pos"]
	var pb: Vector2 = nodes[nb]["pos"]
	var idx := segments.size()
	segments.append({"a": pa, "b": pb, "na": na, "nb": nb, "w": w, "level": level, "tag": tag})
	if not (_adj[na] as Array).has(nb):
		(_adj[na] as Array).append(nb)
	if not (_adj[nb] as Array).has(na):
		(_adj[nb] as Array).append(na)
	# Register in 32m spatial hash with margin for organic borders & clearance checks
	var pad := w * 0.5 + 8.0
	var bx0 := int(floorf((minf(pa.x, pb.x) - pad) / BUCKET))
	var bx1 := int(floorf((maxf(pa.x, pb.x) + pad) / BUCKET))
	var bz0 := int(floorf((minf(pa.y, pb.y) - pad) / BUCKET))
	var bz1 := int(floorf((maxf(pa.y, pb.y) + pad) / BUCKET))
	for bz in range(bz0, bz1 + 1):
		for bx in range(bx0, bx1 + 1):
			var k := Vector2i(bx, bz)
			if not _grid.has(k):
				_grid[k] = []
			(_grid[k] as Array).append(idx)
	return idx


## Paints all road segments into ZoneMap (Level 1-3 as ROAD, Level 4 as subtle path/corridor).
func paint_into_zones(zmap: ZoneMap) -> void:
	for seg in segments:
		var lvl: int = int(seg["level"])
		var z := ZoneMap.Zone.ROAD if lvl <= Level.STREET else ZoneMap.Zone.CORRIDOR
		zmap.paint_segment(seg["a"], seg["b"], float(seg["w"]) + 1.2, z, String(seg["tag"]))


## Returns [0..1] road surface weight at (x, z) with organic edge noise for Terrain shader.
func road_weight(x: float, z: float) -> float:
	var k := Vector2i(int(floorf(x / BUCKET)), int(floorf(z / BUCKET)))
	var list = _grid.get(k, null)
	if list == null:
		return 0.0
	var p := Vector2(x, z)
	var best := 0.0
	var edge_jit := _noise.get_noise_2d(x, z) * 0.75
	for idx in list:
		var seg: Dictionary = segments[idx]
		var d := _dist_to_seg(p, seg["a"], seg["b"])
		var hw: float = float(seg["w"]) * 0.5 + edge_jit * (0.45 if int(seg["level"]) == Level.PATH else 0.85)
		if d < hw + 1.4:
			var w := clampf((hw + 1.2 - d) / 1.6, 0.0, 1.0)
			if int(seg["level"]) == Level.PATH:
				w *= 0.72
			best = maxf(best, w)
			if best >= 0.99:
				return 1.0
	return best


## Returns minimum distance from point `p` to any road of level <= max_level.
func distance_to_road(p: Vector2, max_level: int = Level.PATH) -> float:
	var k := Vector2i(int(floorf(p.x / BUCKET)), int(floorf(p.y / BUCKET)))
	var list = _grid.get(k, null)
	if list == null:
		return 999.0
	var best := 999.0
	for idx in list:
		var seg: Dictionary = segments[idx]
		if int(seg["level"]) > max_level:
			continue
		var d := _dist_to_seg(p, seg["a"], seg["b"]) - float(seg["w"]) * 0.5
		if d < best:
			best = d
	return best


func rect_hits_road(r: Rect2, margin: float = 1.2, max_level: int = Level.STREET) -> bool:
	var c := r.get_center()
	var rad := r.size.length() * 0.5 + margin
	var bx0 := int(floorf((c.x - rad) / BUCKET))
	var bx1 := int(floorf((c.x + rad) / BUCKET))
	var bz0 := int(floorf((c.y - rad) / BUCKET))
	var bz1 := int(floorf((c.y + rad) / BUCKET))
	var tested := {}
	var pts := [
		c,
		r.position,
		Vector2(r.end.x, r.position.y),
		r.end,
		Vector2(r.position.x, r.end.y),
		Vector2(c.x, r.position.y),
		Vector2(c.x, r.end.y),
		Vector2(r.position.x, c.y),
		Vector2(r.end.x, c.y),
	]
	for bz in range(bz0, bz1 + 1):
		for bx in range(bx0, bx1 + 1):
			var list = _grid.get(Vector2i(bx, bz), null)
			if list == null:
				continue
			for idx in list:
				if tested.has(idx):
					continue
				tested[idx] = true
				var seg: Dictionary = segments[idx]
				if int(seg["level"]) > max_level:
					continue
				var thresh: float = float(seg["w"]) * 0.5 + margin
				for pt in pts:
					if _dist_to_seg(pt, seg["a"], seg["b"]) < thresh:
						return true
	return false


## Samples candidate building lots along roads of `target_levels` on the western half (x < x_max).
## Each lot: {center: Vector2, front_pos: Vector2, door: String, normal: Vector2, tangent: Vector2,
##            width: float, depth: float, level: int, setback: float}
func sample_lots(rng: RandomNumberGenerator, target_levels: Array, x_min: float, x_max: float, z_limit: float) -> Array:
	var lots: Array = []
	for seg in segments:
		var lvl: int = int(seg["level"])
		if not target_levels.has(lvl):
			continue
		var a: Vector2 = seg["a"]
		var b: Vector2 = seg["b"]
		var mid := (a + b) * 0.5
		if mid.x < x_min or mid.x > x_max or absf(mid.y) > z_limit:
			continue
		var seg_vec := b - a
		var seg_len := seg_vec.length()
		if seg_len < 10.0:
			continue
		var tang := seg_vec / seg_len
		var norm := Vector2(-tang.y, tang.x)
		var step := 22.0 if lvl == Level.MAIN else (26.0 if lvl == Level.SECONDARY else 28.0)
		var t := rng.randf_range(0.15, 0.35)
		while t * seg_len < seg_len - 6.0:
			var road_pt := a + seg_vec * t
			if road_pt.x > x_min and road_pt.x < x_max and absf(road_pt.y) < z_limit:
				for side: float in [-1.0, 1.0]:
					var n := norm * side
					var setback := float(seg["w"]) * 0.5 + rng.randf_range(7.0, 12.5)
					var house_pos := road_pt + n * setback
					# Pick closest cardinal door facing back toward the road
					var to_road := -n
					var door := "s"
					if absf(to_road.x) > absf(to_road.y):
						door = "e" if to_road.x > 0.0 else "w"
					else:
						door = "s" if to_road.y > 0.0 else "n"
					lots.append({
						"center": Vector2(floorf(house_pos.x), floorf(house_pos.y)),
						"road_pt": road_pt,
						"door": door,
						"normal": n,
						"tangent": tang,
						"width": rng.randf_range(18.0, 27.0),
						"depth": rng.randf_range(26.0, 38.0),
						"level": lvl,
						"setback": setback,
					})
			t += (step + rng.randf_range(-3.0, 5.0)) / seg_len
	return lots


## Validates topological connectivity via BFS (returns {ok, components, nodes, segments, intersections}).
func validate_connectivity() -> Dictionary:
	if nodes.is_empty():
		return {"ok": false, "components": 0, "nodes": 0, "segments": 0, "intersections": 0}
	var visited := {}
	var components := 0
	for n in nodes:
		var start_id: int = int(n["id"])
		if visited.has(start_id):
			continue
		components += 1
		var q: Array = [start_id]
		visited[start_id] = true
		while not q.is_empty():
			var cur: int = int(q.pop_front())
			for nxt in _adj.get(cur, []):
				if not visited.has(nxt):
					visited[nxt] = true
					q.append(nxt)
	return {
		"ok": components == 1 and segments.size() >= 6,
		"components": components,
		"nodes": nodes.size(),
		"segments": segments.size(),
		"intersections": intersections.size(),
	}


static func _dist_to_seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.0001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)


static func _catmull_rom(pts: Array, subdiv: int) -> Array:
	if pts.size() <= 2 or subdiv <= 1:
		return pts.duplicate()
	var out: Array = []
	var n := pts.size()
	for i in range(n - 1):
		var p0: Vector2 = pts[maxi(0, i - 1)]
		var p1: Vector2 = pts[i]
		var p2: Vector2 = pts[i + 1]
		var p3: Vector2 = pts[mini(n - 1, i + 2)]
		for s in range(subdiv):
			var t := float(s) / float(subdiv)
			var t2 := t * t
			var t3 := t2 * t
			var q := 0.5 * (
				(2.0 * p1) +
				(-p0 + p2) * t +
				(2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 +
				(-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
			)
			out.append(q)
	out.append(pts[n - 1])
	return out
