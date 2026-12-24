class_name ZoneMap
extends RefCounted
## Conceptual zone grid + spatial reservation map for procedural 1941 Eastern Front maps.
## Drives generation rules (density, spacing, allowed assets), terrain texture blending,
## scenery placement, and F3 debug visualization.

const CELL := 4.0

enum Zone {
	OPEN,
	VILLAGE_CORE,
	PERIPHERY,
	FARMSTEAD,
	FIELD,
	GROVE,
	FOREST,
	ROAD,
	MILITARY,
	TRENCH,
	OBJECTIVE,
	SPAWN,
	CORRIDOR,
	SWAMP,
}

const NAMES := {
	Zone.OPEN: "open",
	Zone.VILLAGE_CORE: "village_core",
	Zone.PERIPHERY: "periphery",
	Zone.FARMSTEAD: "farmstead",
	Zone.FIELD: "field",
	Zone.GROVE: "grove",
	Zone.FOREST: "forest",
	Zone.ROAD: "road",
	Zone.MILITARY: "military",
	Zone.TRENCH: "trench",
	Zone.OBJECTIVE: "objective",
	Zone.SPAWN: "spawn",
	Zone.CORRIDOR: "corridor",
	Zone.SWAMP: "swamp",
}

## Rules per zone: surface category, densities, spacing, and debug overlay color.
const RULES := {
	Zone.OPEN: {"surface": "meadow", "tree_density": 0.08, "prop_density": 0.15, "min_tree": 14.0, "allow_build": false, "allow_tree": true, "color": Color(0.45, 0.65, 0.35, 0.25)},
	Zone.VILLAGE_CORE: {"surface": "mud", "tree_density": 0.20, "prop_density": 0.85, "min_tree": 6.5, "allow_build": true, "allow_tree": true, "color": Color(0.85, 0.62, 0.28, 0.45)},
	Zone.PERIPHERY: {"surface": "meadow", "tree_density": 0.25, "prop_density": 0.45, "min_tree": 7.5, "allow_build": true, "allow_tree": true, "color": Color(0.75, 0.72, 0.32, 0.35)},
	Zone.FARMSTEAD: {"surface": "dirt", "tree_density": 0.35, "prop_density": 0.75, "min_tree": 5.0, "allow_build": true, "allow_tree": true, "color": Color(0.82, 0.50, 0.24, 0.42)},
	Zone.FIELD: {"surface": "meadow", "tree_density": 0.02, "prop_density": 0.10, "min_tree": 18.0, "allow_build": false, "allow_tree": false, "color": Color(0.88, 0.80, 0.30, 0.35)},
	Zone.GROVE: {"surface": "meadow", "tree_density": 0.55, "prop_density": 0.20, "min_tree": 5.5, "allow_build": false, "allow_tree": true, "color": Color(0.24, 0.58, 0.28, 0.45)},
	Zone.FOREST: {"surface": "mud", "tree_density": 0.85, "prop_density": 0.25, "min_tree": 4.5, "allow_build": false, "allow_tree": true, "color": Color(0.12, 0.42, 0.18, 0.52)},
	Zone.ROAD: {"surface": "road", "tree_density": 0.0, "prop_density": 0.05, "min_tree": 99.0, "allow_build": false, "allow_tree": false, "color": Color(0.68, 0.56, 0.40, 0.65)},
	Zone.MILITARY: {"surface": "rubble", "tree_density": 0.05, "prop_density": 0.60, "min_tree": 10.0, "allow_build": true, "allow_tree": false, "color": Color(0.82, 0.28, 0.22, 0.50)},
	Zone.TRENCH: {"surface": "mud", "tree_density": 0.0, "prop_density": 0.30, "min_tree": 99.0, "allow_build": false, "allow_tree": false, "color": Color(0.55, 0.24, 0.16, 0.60)},
	Zone.OBJECTIVE: {"surface": "dirt", "tree_density": 0.10, "prop_density": 0.50, "min_tree": 8.0, "allow_build": true, "allow_tree": false, "color": Color(0.95, 0.85, 0.20, 0.60)},
	Zone.SPAWN: {"surface": "meadow", "tree_density": 0.05, "prop_density": 0.10, "min_tree": 12.0, "allow_build": false, "allow_tree": false, "color": Color(0.25, 0.55, 0.95, 0.55)},
	Zone.CORRIDOR: {"surface": "meadow", "tree_density": 0.0, "prop_density": 0.0, "min_tree": 99.0, "allow_build": false, "allow_tree": false, "color": Color(0.30, 0.82, 0.85, 0.40)},
	Zone.SWAMP: {"surface": "mud", "tree_density": 0.20, "prop_density": 0.15, "min_tree": 7.0, "allow_build": false, "allow_tree": true, "color": Color(0.22, 0.34, 0.30, 0.55)},
}

## Priority order so higher-priority gameplay zones aren't overwritten by decorative ones.
const PRIORITY := {
	Zone.OPEN: 0,
	Zone.PERIPHERY: 1,
	Zone.FIELD: 2,
	Zone.GROVE: 3,
	Zone.FOREST: 4,
	Zone.SWAMP: 5,
	Zone.VILLAGE_CORE: 6,
	Zone.FARMSTEAD: 7,
	Zone.CORRIDOR: 8,
	Zone.MILITARY: 9,
	Zone.TRENCH: 10,
	Zone.OBJECTIVE: 11,
	Zone.ROAD: 12,
	Zone.SPAWN: 13,
}

var half: float = 200.0
var dim: int = 100
var cells: PackedByteArray = PackedByteArray()
var shapes: Array = []          # [{zone, kind:"rect"|"circle"|"seg", rect/center/r/a/b/w, label}]
var reserved: Array = []        # [{rect: Rect2, tag: String}]
var _res_grid: Dictionary = {}  # Vector2i -> Array[int] (spatial hash at 16m buckets)
var rejections: Array = []      # [{pos: Vector2, tag: String, reason: String}]


func _init(map_half: float) -> void:
	half = map_half
	dim = int(ceilf(half * 2.0 / CELL))
	cells.resize(dim * dim)
	cells.fill(Zone.OPEN)


func _to_cell(p: Vector2) -> Vector2i:
	return Vector2i(
		clampi(int(floorf((p.x + half) / CELL)), 0, dim - 1),
		clampi(int(floorf((p.y + half) / CELL)), 0, dim - 1)
	)


func paint_rect(r: Rect2, z: int, label: String = "", force: bool = false) -> void:
	shapes.append({"zone": z, "kind": "rect", "rect": r, "label": label})
	var c0 := _to_cell(r.position)
	var c1 := _to_cell(r.end)
	var prio: int = PRIORITY.get(z, 0)
	for gz in range(c0.y, c1.y + 1):
		var row := gz * dim
		for gx in range(c0.x, c1.x + 1):
			var idx := row + gx
			if force or prio >= PRIORITY.get(cells[idx], 0):
				cells[idx] = z


func paint_circle(center: Vector2, radius: float, z: int, label: String = "", force: bool = false) -> void:
	shapes.append({"zone": z, "kind": "circle", "center": center, "r": radius, "label": label})
	var c0 := _to_cell(center - Vector2(radius, radius))
	var c1 := _to_cell(center + Vector2(radius, radius))
	var r2 := radius * radius
	var prio: int = PRIORITY.get(z, 0)
	for gz in range(c0.y, c1.y + 1):
		var wz := -half + (gz + 0.5) * CELL
		var row := gz * dim
		for gx in range(c0.x, c1.x + 1):
			var wx := -half + (gx + 0.5) * CELL
			if Vector2(wx - center.x, wz - center.y).length_squared() <= r2:
				var idx := row + gx
				if force or prio >= PRIORITY.get(cells[idx], 0):
					cells[idx] = z


func paint_segment(a: Vector2, b: Vector2, width: float, z: int, label: String = "", force: bool = false) -> void:
	shapes.append({"zone": z, "kind": "seg", "a": a, "b": b, "w": width, "label": label})
	var hw := width * 0.5
	var min_p := Vector2(minf(a.x, b.x) - hw, minf(a.y, b.y) - hw)
	var max_p := Vector2(maxf(a.x, b.x) + hw, maxf(a.y, b.y) + hw)
	var c0 := _to_cell(min_p)
	var c1 := _to_cell(max_p)
	var ab := b - a
	var ab2 := maxf(ab.length_squared(), 0.001)
	var hw2 := hw * hw
	var prio: int = PRIORITY.get(z, 0)
	for gz in range(c0.y, c1.y + 1):
		var wz := -half + (gz + 0.5) * CELL
		var row := gz * dim
		for gx in range(c0.x, c1.x + 1):
			var wx := -half + (gx + 0.5) * CELL
			var p := Vector2(wx, wz)
			var t := clampf((p - a).dot(ab) / ab2, 0.0, 1.0)
			if p.distance_squared_to(a + ab * t) <= hw2:
				var idx := row + gx
				if force or prio >= PRIORITY.get(cells[idx], 0):
					cells[idx] = z


## Fills a polygon, where nothing more important is marked.
func paint_poly(poly: PackedVector2Array, z: int) -> void:
	var r := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		r = r.expand(p)
	var c0 := _to_cell(r.position)
	var c1 := _to_cell(r.end)
	var prio: int = PRIORITY.get(z, 0)
	for gz in range(c0.y, c1.y + 1):
		for gx in range(c0.x, c1.x + 1):
			var i := gz * dim + gx
			if prio >= int(PRIORITY.get(cells[i], 0)) and Geometry2D.is_point_in_polygon(Vector2(gx + 0.5, gz + 0.5) * CELL - Vector2(half, half), poly):
				cells[i] = z


func zone_at(x: float, z: float) -> int:
	var c := _to_cell(Vector2(x, z))
	return cells[c.y * dim + c.x]


func rule_at(x: float, z: float) -> Dictionary:
	return RULES[zone_at(x, z)]


func surface_at(x: float, z: float) -> String:
	return String(RULES[zone_at(x, z)]["surface"])


func is_protected_corridor(x: float, z: float) -> bool:
	var zn := zone_at(x, z)
	return zn == Zone.ROAD or zn == Zone.CORRIDOR or zn == Zone.SPAWN


func reserve_rect(r: Rect2, tag: String, margin: float = 0.0) -> void:
	var rr := r.grow(margin) if margin > 0.0 else r
	var id := reserved.size()
	reserved.append({"rect": rr, "tag": tag})
	var bx0 := int(floorf(rr.position.x / 16.0))
	var bx1 := int(floorf(rr.end.x / 16.0))
	var bz0 := int(floorf(rr.position.y / 16.0))
	var bz1 := int(floorf(rr.end.y / 16.0))
	for bz in range(bz0, bz1 + 1):
		for bx in range(bx0, bx1 + 1):
			var k := Vector2i(bx, bz)
			if not _res_grid.has(k):
				_res_grid[k] = []
			_res_grid[k].append(id)


func is_free_rect(r: Rect2, ignore_tags: Array = []) -> bool:
	var bx0 := int(floorf(r.position.x / 16.0))
	var bx1 := int(floorf(r.end.x / 16.0))
	var bz0 := int(floorf(r.position.y / 16.0))
	var bz1 := int(floorf(r.end.y / 16.0))
	for bz in range(bz0, bz1 + 1):
		for bx in range(bx0, bx1 + 1):
			var list = _res_grid.get(Vector2i(bx, bz), null)
			if list == null:
				continue
			for id in list:
				var entry: Dictionary = reserved[id]
				if not ignore_tags.is_empty() and ignore_tags.has(entry["tag"]):
					continue
				if (entry["rect"] as Rect2).intersects(r):
					return false
	return true


func record_rejection(pos: Vector2, tag: String, reason: String) -> void:
	if rejections.size() < 256:
		rejections.append({"pos": pos, "tag": tag, "reason": reason})


func coverage_stats() -> Dictionary:
	var counts := {}
	for i in range(cells.size()):
		var z := cells[i]
		counts[z] = int(counts.get(z, 0)) + 1
	var out := {}
	var total := float(max(1, cells.size()))
	for z in counts:
		out[NAMES[z]] = snappedf(float(counts[z]) / total * 100.0, 0.1)
	return out
