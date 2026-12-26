class_name RoadNetwork
extends RefCounted
## Hierarchical, organic, curved 4-level road network for Eastern Front 1941 maps.
## Level 1 (MAIN):      Wide dirt highway connecting spawns, village core & objectives (tank-capable).
## Level 2 (SECONDARY): Branching curved roads to hamlets, kolkhoz, khutir & flanks (tank-capable).
## Level 3 (STREET):    Internal village streets, loops & spurs serving housing clusters.
## Level 4 (PATH):      Narrow rural footpaths connecting yards->fields, roads->woods & military works.
##
## Smooth curves, a 32 m spatial hash for painting and clearance queries, and a check that
## everything hangs together.

enum Level {
	MAIN = 1,
	SECONDARY = 2,
	STREET = 3,
	PATH = 4,
}

const WIDTHS := {
	Level.MAIN: 4.0,
	Level.SECONDARY: 3.0,
	Level.STREET: 3.0,
	Level.PATH: 1.5,
}

const BUCKET := 32.0

var nodes: Array = []          # [{id: int, pos: Vector2, kind: String}]
var segments: Array = []       # [{a: Vector2, b: Vector2, na: int, nb: int, w: float, level: int, tag: String}]
var lines: Array = []          # [{pts, w, level, tag}] whole roads
var intersections: Array = []  # Array[Vector2]
var _grid: Dictionary = {}     # Vector2i -> Array[int] (segment indices)
var _adj: Dictionary = {}      # node_id -> Array[int] (connected node_ids)
var _noise := FastNoiseLite.new()


func _init(seed_v: int = 1941) -> void:
	_noise.seed = seed_v ^ 0x2f6e
	_noise.frequency = 0.085


## A road along a smooth curve through these points. Its ends join the roads they touch.
## Returns the points it really runs through.
func add_road(ctrl: Array, level: int, tag: String = "", width := -1.0) -> PackedVector2Array:
	var w: float = width if width > 0.0 else float(WIDTHS[level])
	var pts := _smooth(ctrl)
	var prev := _join(pts[0])
	for i in range(1, pts.size()):
		var id: int
		if i == pts.size() - 1:
			id = _join(pts[i])
		else:
			id = nodes.size()
			nodes.append({"id": id, "pos": pts[i], "kind": "waypoint"})
			_adj[id] = []
		if id != prev:
			_add_segment(prev, id, w, level, tag)
		prev = id
	lines.append({"pts": pts, "w": w, "level": level, "tag": tag})
	return pts


## The node for the end of a road: one that is there already, or a new one tied to the road it touches.
func _join(p: Vector2) -> int:
	var near := -1
	var best := INF
	for n in nodes:
		var d: float = (n["pos"] as Vector2).distance_to(p)
		if d < best:
			best = d
			near = int(n["id"])
	if best < 2.5:
		return near
	var id := nodes.size()
	nodes.append({"id": id, "pos": p, "kind": "endpoint"})
	_adj[id] = []
	if near >= 0 and best < 12.0:
		(_adj[id] as Array).append(near)
		(_adj[near] as Array).append(id)
		intersections.append(p)
	return id


## A smooth curve through points at any spacing, sampled every 6 m or so.
static func _smooth(p: Array) -> PackedVector2Array:
	var n := p.size()
	var v: Array = []
	for i in range(n):
		var a: Vector2 = p[maxi(i - 1, 0)]
		var b: Vector2 = p[i]
		var c: Vector2 = p[mini(i + 1, n - 1)]
		var h0 := maxf(a.distance_to(b), 0.01)
		var h1 := maxf(b.distance_to(c), 0.01)
		if i == 0:
			v.append((c - b) / h1)
		elif i == n - 1:
			v.append((b - a) / h0)
		else:
			v.append(((b - a) / h0 * h1 + (c - b) / h1 * h0) / (h0 + h1))
	var out := PackedVector2Array([p[0]])
	for i in range(n - 1):
		var a: Vector2 = p[i]
		var b: Vector2 = p[i + 1]
		var L := a.distance_to(b)
		var k := maxi(1, roundi(L / 6.0))
		for s in range(1, k + 1):
			var t := float(s) / k
			var t2 := t * t
			var t3 := t2 * t
			out.append(a * (2.0 * t3 - 3.0 * t2 + 1.0) + v[i] * L * (t3 - 2.0 * t2 + t) + b * (3.0 * t2 - 2.0 * t3) + v[i + 1] * L * (t3 - t2))
	return out


## The nearest point on any road up to this level, however far away.
func closest_point(p: Vector2, max_level: int = Level.PATH) -> Vector2:
	var best := INF
	var out := p
	for seg in segments:
		if int(seg["level"]) > max_level:
			continue
		var q := Geometry2D.get_closest_point_to_segment(p, seg["a"], seg["b"])
		if q.distance_squared_to(p) < best:
			best = q.distance_squared_to(p)
			out = q
	return out


func distance_to_road_far(p: Vector2, max_level: int = Level.PATH) -> float:
	return p.distance_to(closest_point(p, max_level))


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


## The exact carriageway under a boot or track. ZoneMap includes the shoulders too.
func contact_level(p: Vector2) -> int:
	var cell := Vector2i(floori(p.x / BUCKET), floori(p.y / BUCKET))
	var level := 0
	for idx in _grid.get(cell, []):
		var seg: Dictionary = segments[idx]
		if _dist_to_seg(p, seg["a"], seg["b"]) <= float(seg["w"]) * 0.5:
			level = int(seg["level"])
			if level == Level.STREET:
				break
	return level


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
