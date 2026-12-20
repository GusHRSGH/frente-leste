class_name Hydrology
extends RefCounted
## Central geographic hydrology data model for Frente Leste 1941.
## Exposes fast spatial queries for Terrain, RoadNetwork, Settlements, Agriculture,
## Vegetation, NavGrid (Infantry / Vehicles / Tanks), and AI tactical awareness.

enum BankType {
	GRASSY = 0,
	STEEP_MUD = 1,
	EXPOSED_SOIL = 2,
	ROCKY = 3,
	REED_MARSH = 4,
}

enum BankZone {
	DRY = 0,
	FLOODPLAIN = 1,
	MOIST_SOIL = 2,
	MUD = 3,
	SHALLOW_WATER = 4,
	DEEP_WATER = 5,
}

var seed_val := 1941
var half_size := 320.0
var water_y := -0.55

# Main river centerline nodes:
# [{pos: Vector2, width: float, depth: float, curvature: float,
#   bank_l_slope: float, bank_r_slope: float, bank_l_type: int, bank_r_type: int,
#   flood_w: float, tangent: Vector2}]
var river_nodes: Array = []

# Tributary streams: Array[{nodes: Array[{pos: Vector2, width: float, depth: float}], join_idx: int}]
var tributaries: Array = []

# River islands & sandbars: Array[{pos: Vector2, dir: Vector2, length: float, width: float, kind: String, elev: float}]
var islands: Array = []

# Crossings (bridges & fords):
# [{pos: Vector2, dir: Vector2, kind: "bridge"|"ford", variant: String,
#   width: float, length: float, infantry_ok: bool, vehicle_ok: bool, tank_ok: bool, damaged: bool}]
var crossings: Array = []

# Spatial hash (32m buckets) for O(1) river-segment queries on 500m..2000m+ maps
const BUCKET := 32.0
var _seg_grid: Dictionary = {}


func rebuild_spatial_index() -> void:
	_seg_grid.clear()
	for i in range(river_nodes.size() - 1):
		var a: Vector2 = river_nodes[i]["pos"]
		var b: Vector2 = river_nodes[i + 1]["pos"]
		var pad: float = maxf(float(river_nodes[i]["flood_w"]), float(river_nodes[i + 1]["flood_w"])) + 14.0
		var bx0 := int(floorf((minf(a.x, b.x) - pad) / BUCKET))
		var bx1 := int(floorf((maxf(a.x, b.x) + pad) / BUCKET))
		var bz0 := int(floorf((minf(a.y, b.y) - pad) / BUCKET))
		var bz1 := int(floorf((maxf(a.y, b.y) + pad) / BUCKET))
		for bz in range(bz0, bz1 + 1):
			for bx in range(bx0, bx1 + 1):
				var k := Vector2i(bx, bz)
				if not _seg_grid.has(k):
					_seg_grid[k] = []
				(_seg_grid[k] as Array).append(i)


## Returns detailed hydrology sample at world (x, z) in O(1) amortized time.
func query_point(x: float, z: float) -> Dictionary:
	var p := Vector2(x, z)
	var k := Vector2i(int(floorf(x / BUCKET)), int(floorf(z / BUCKET)))
	var cand = _seg_grid.get(k, null)
	if cand == null or (cand as Array).is_empty():
		return _dry_result(p)

	var best_d := 1e9
	var best_seg := -1
	var best_t := 0.0
	var best_signed := 0.0
	for seg_i in cand:
		var i: int = int(seg_i)
		var a: Vector2 = river_nodes[i]["pos"]
		var b: Vector2 = river_nodes[i + 1]["pos"]
		var ab := b - a
		var l2 := ab.length_squared()
		var t := clampf((p - a).dot(ab) / maxf(0.001, l2), 0.0, 1.0)
		var proj := a + ab * t
		var d := p.distance_to(proj)
		if d < best_d:
			best_d = d
			best_seg = i
			best_t = t
			var perp := Vector2(-ab.y, ab.x).normalized()
			best_signed = (p - proj).dot(perp)

	if best_seg < 0:
		return _dry_result(p)

	var na: Dictionary = river_nodes[best_seg]
	var nb: Dictionary = river_nodes[best_seg + 1]
	var half_w := lerpf(float(na["width"]), float(nb["width"]), best_t) * 0.5
	var max_depth := lerpf(float(na["depth"]), float(nb["depth"]), best_t)
	var flood_w := lerpf(float(na["flood_w"]), float(nb["flood_w"]), best_t)
	var curv := lerpf(float(na["curvature"]), float(nb["curvature"]), best_t)
	var bank_slope := lerpf(
		float(na["bank_l_slope"]) if best_signed < 0.0 else float(na["bank_r_slope"]),
		float(nb["bank_l_slope"]) if best_signed < 0.0 else float(nb["bank_r_slope"]),
		best_t
	)
	var bank_type := int(na["bank_l_type"]) if best_signed < 0.0 else int(na["bank_r_type"])

	# Check islands/sandbars (reduce depth or emerge dry above water_y)
	var island_lift := 0.0
	for isl in islands:
		var ip: Vector2 = isl["pos"]
		var idir: Vector2 = isl["dir"]
		var rel := p - ip
		var along := rel.dot(idir) / maxf(1.0, float(isl["length"]) * 0.5)
		var across := rel.dot(Vector2(-idir.y, idir.x)) / maxf(1.0, float(isl["width"]) * 0.5)
		var ell := along * along + across * across
		if ell < 1.25:
			island_lift = maxf(island_lift, (1.0 - smoothstep(0.25, 1.25, ell)) * float(isl["elev"]))

	# Check active crossings (bridge or ford)
	var active_crossing: Dictionary = {}
	for cr in crossings:
		var cp: Vector2 = cr["pos"]
		var cdir: Vector2 = cr["dir"]
		var rel := p - cp
		var along := absf(rel.dot(cdir))
		var across := absf(rel.dot(Vector2(-cdir.y, cdir.x)))
		if along < float(cr["length"]) * 0.55 and across < float(cr["width"]) * 0.65:
			active_crossing = cr
			break

	# Asymmetric thalweg (deepest channel shifts toward outer bend)
	var thalweg_off := clampf(curv * half_w * 0.32, -half_w * 0.35, half_w * 0.35)
	var d_thalweg := absf(best_signed - thalweg_off)

	var depth := 0.0
	var zone := BankZone.DRY
	if best_d < half_w:
		var cross_k := clampf(1.0 - best_d / maxf(0.1, half_w), 0.0, 1.0)
		var thal_k := clampf(1.0 - d_thalweg / maxf(0.1, half_w * 1.15), 0.0, 1.0)
		depth = max_depth * (0.35 * cross_k + 0.65 * pow(thal_k, 0.85))
		if not active_crossing.is_empty() and str(active_crossing["kind"]) == "ford":
			depth = minf(depth, 0.44)
		depth = maxf(0.0, depth - island_lift)
		if depth <= 0.04:
			zone = BankZone.MUD
		elif depth < 0.55:
			zone = BankZone.SHALLOW_WATER
		else:
			zone = BankZone.DEEP_WATER
	elif best_d < half_w + 2.8:
		zone = BankZone.MUD
	elif best_d < half_w + 7.5:
		zone = BankZone.MOIST_SOIL
	elif best_d < flood_w:
		zone = BankZone.FLOODPLAIN

	var flood_k := clampf(1.0 - (best_d - half_w) / maxf(1.0, flood_w - half_w), 0.0, 1.0) if best_d < flood_w else 0.0

	# Unit-class traversability (INFANTRY / VEHICLES / TANKS)
	var inf_ok := true
	var veh_ok := true
	var tnk_ok := true
	if not active_crossing.is_empty():
		inf_ok = bool(active_crossing["infantry_ok"])
		veh_ok = bool(active_crossing["vehicle_ok"])
		tnk_ok = bool(active_crossing["tank_ok"])
	elif zone == BankZone.DEEP_WATER:
		inf_ok = false
		veh_ok = false
		tnk_ok = false
	elif zone == BankZone.SHALLOW_WATER:
		inf_ok = depth < 0.52
		veh_ok = depth < 0.36
		tnk_ok = depth < 0.50
	elif bank_slope > 0.38 and best_d < half_w + 4.0:
		veh_ok = false
		tnk_ok = bank_slope < 0.48

	return {
		"in_water": depth > 0.04,
		"depth": depth,
		"water_y": water_y,
		"bank_zone": zone,
		"bank_type": bank_type,
		"bank_slope": bank_slope,
		"floodplain": flood_k,
		"dist_to_river": best_d,
		"half_width": half_w,
		"signed_offset": best_signed,
		"island_lift": island_lift,
		"crossing": active_crossing,
		"infantry_can_cross": inf_ok,
		"vehicle_can_cross": veh_ok,
		"tank_can_cross": tnk_ok,
	}


func _dry_result(_p: Vector2) -> Dictionary:
	return {
		"in_water": false,
		"depth": 0.0,
		"water_y": water_y,
		"bank_zone": BankZone.DRY,
		"bank_type": BankType.GRASSY,
		"bank_slope": 0.0,
		"floodplain": 0.0,
		"dist_to_river": 9999.0,
		"half_width": 0.0,
		"signed_offset": 0.0,
		"island_lift": 0.0,
		"crossing": {},
		"infantry_can_cross": true,
		"vehicle_can_cross": true,
		"tank_can_cross": true,
	}


## AI / Tactical helper: returns nearest passable crossing for "infantry", "vehicle", or "tank".
func nearest_crossing(pos: Vector2, unit_class: String = "tank") -> Dictionary:
	var best := {}
	var best_d := 1e9
	for cr in crossings:
		if unit_class == "tank" and not bool(cr["tank_ok"]):
			continue
		if unit_class == "vehicle" and not bool(cr["vehicle_ok"]):
			continue
		if unit_class == "infantry" and not bool(cr["infantry_ok"]):
			continue
		var d := pos.distance_to(cr["pos"] as Vector2)
		if d < best_d:
			best_d = d
			best = cr
	return best


## AI / Tactical helper: returns structured strategic river barrier & crossing info.
func ai_tactical_summary() -> Dictionary:
	var bridge_pts: Array = []
	var ford_pts: Array = []
	for cr in crossings:
		if str(cr["kind"]) == "bridge":
			bridge_pts.append(cr["pos"])
		else:
			ford_pts.append(cr["pos"])
	return {
		"bridges": bridge_pts,
		"fords": ford_pts,
		"islands": islands.size(),
		"tributaries": tributaries.size(),
		"water_y": water_y,
	}


func point_at_z(target_z: float) -> Vector2:
	for i in range(river_nodes.size() - 1):
		var a: Vector2 = river_nodes[i]["pos"]
		var b: Vector2 = river_nodes[i + 1]["pos"]
		if (target_z >= a.y and target_z <= b.y) or (target_z >= b.y and target_z <= a.y):
			var t := clampf((target_z - a.y) / maxf(0.001, b.y - a.y), 0.0, 1.0)
			return a.lerp(b, t)
	return river_nodes[river_nodes.size() / 2]["pos"] if not river_nodes.is_empty() else Vector2.ZERO


func tangent_at_z(target_z: float) -> Vector2:
	var a := point_at_z(target_z - 12.0)
	var b := point_at_z(target_z + 12.0)
	var d := b - a
	return d.normalized() if d.length_squared() > 0.001 else Vector2(0.0, 1.0)


func width_at_z(target_z: float) -> float:
	for i in range(river_nodes.size() - 1):
		var a: Vector2 = river_nodes[i]["pos"]
		var b: Vector2 = river_nodes[i + 1]["pos"]
		if (target_z >= a.y and target_z <= b.y) or (target_z >= b.y and target_z <= a.y):
			var t := clampf((target_z - a.y) / maxf(0.001, b.y - a.y), 0.0, 1.0)
			return lerpf(float(river_nodes[i]["width"]), float(river_nodes[i + 1]["width"]), t)
	return 14.0
