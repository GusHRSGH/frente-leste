class_name HydrologyGen
extends RefCounted
## Logical hydrology layer driven by WorldTerrainField:
## - Traces primary river along the lowest terrain basin path (meandering naturally)
## - Generates secondary streams / drainage channels flowing into the river
## - Places ponds & wetland marshes in low-lying depressions
## - Computes geographically optimal bridge & ford crossing sites for RoadNetwork

var river_spline: Array[Vector2] = []
var streams: Array = []          # Array[Array[Vector2]]
var ponds: Array = []            # [{pos: Vector2, radius: float}]
var wetlands: Array = []         # [{pos: Vector2, radius: float}]
var crossings: Array = []        # [{pos: Vector2, dir: Vector2, kind: "bridge"|"ford", width: float}]
var river_half_width := 8.5


func generate(field: WorldTerrainField, rng: RandomNumberGenerator) -> void:
	river_spline.clear()
	streams.clear()
	ponds.clear()
	wetlands.clear()
	crossings.clear()

	var H := field.half_size
	var steps := 36
	var cur_x := rng.randf_range(-H * 0.18, H * 0.22)
	river_half_width = rng.randf_range(7.2, 10.5)

	# 1. Trace main river from north (-H) to south (+H) steering gently toward lowest valley floor
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var z := lerpf(-H - 12.0, H + 12.0, t)
		var best_x := cur_x
		var best_score := 1e9
		for dx in [-44.0, -28.0, -14.0, 0.0, 14.0, 28.0, 44.0]:
			var tx := clampf(cur_x + dx, -H * 0.45, H * 0.45)
			var sc := field.height_at(tx, z) + absf(dx) * 0.035
			if sc < best_score:
				best_score = sc
				best_x = tx
		cur_x = lerpf(cur_x, best_x, 0.55) + sin(t * PI * 3.0) * 8.0
		river_spline.append(Vector2(cur_x, z))

	# Smooth spline (2 passes of Chaikin-like averaging)
	for _p in range(2):
		var sm: Array[Vector2] = [river_spline[0]]
		for i in range(1, river_spline.size() - 1):
			sm.append(river_spline[i - 1] * 0.25 + river_spline[i] * 0.50 + river_spline[i + 1] * 0.25)
		sm.append(river_spline[river_spline.size() - 1])
		river_spline = sm

	# 2. Secondary tributary streams / drainage channels flowing downhill into the river
	for s_idx in range(2):
		var side := -1.0 if s_idx == 0 else 1.0
		var join_i := rng.randi_range(steps / 4, (steps * 3) / 4)
		var join_pt := river_spline[join_i]
		var st_pts: Array[Vector2] = [join_pt]
		var p := join_pt
		for k in range(1, 10):
			var step_dir := Vector2(side * rng.randf_range(26.0, 42.0), rng.randf_range(-24.0, 24.0))
			p = (p + step_dir).clamp(Vector2(-H + 30.0, -H + 30.0), Vector2(H - 30.0, H - 30.0))
			st_pts.append(p)
		streams.append(st_pts)

	# 3. Lowland ponds & marshes near river bends and wet depressions
	for _k in range(10):
		var px := rng.randf_range(-H * 0.78, H * 0.78)
		var pz := rng.randf_range(-H * 0.78, H * 0.78)
		var d_riv := distance_to_river(Vector2(px, pz))
		if d_riv > river_half_width + 14.0 and field.wetness_at(px, pz) > 0.68 and field.slope_at(px, pz) < 0.08:
			if ponds.size() < 3 and rng.randf() < 0.45:
				ponds.append({"pos": Vector2(px, pz), "radius": rng.randf_range(12.0, 22.0)})
			else:
				wetlands.append({"pos": Vector2(px, pz), "radius": rng.randf_range(22.0, 44.0)})

	# 4. Optimal river crossings (1 central main bridge + 2 flank crossings: bridge or rocky ford)
	var target_zs := [rng.randf_range(-H * 0.08, H * 0.08), -H * 0.46, H * 0.46]
	for idx in range(target_zs.size()):
		var tz: float = target_zs[idx]
		var cp := point_at_z(tz)
		var tan := tangent_at_z(tz)
		var cross_dir := Vector2(-tan.y, tan.x).normalized()
		var kind := "bridge" if idx == 0 else ("bridge" if rng.randf() < 0.45 else "ford")
		crossings.append({
			"pos": cp,
			"dir": cross_dir,
			"kind": kind,
			"width": 6.8 if kind == "bridge" else (river_half_width + 3.2),
		})


func point_at_z(z: float) -> Vector2:
	for i in range(river_spline.size() - 1):
		var a := river_spline[i]
		var b := river_spline[i + 1]
		if (z >= a.y and z <= b.y) or (z >= b.y and z <= a.y):
			var t := clampf((z - a.y) / maxf(0.001, b.y - a.y), 0.0, 1.0)
			return a.lerp(b, t)
	return river_spline[river_spline.size() / 2] if not river_spline.is_empty() else Vector2.ZERO


func tangent_at_z(z: float) -> Vector2:
	var a := point_at_z(z - 12.0)
	var b := point_at_z(z + 12.0)
	var d := b - a
	return d.normalized() if d.length_squared() > 0.001 else Vector2(0.0, 1.0)


func distance_to_river(p: Vector2) -> float:
	var best := 1e9
	for i in range(river_spline.size() - 1):
		var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, river_spline[i], river_spline[i + 1]))
		if d < best:
			best = d
	return best


func is_water(p: Vector2, margin: float = 3.0) -> bool:
	if distance_to_river(p) < river_half_width + margin:
		return true
	for pond in ponds:
		if p.distance_to(pond["pos"] as Vector2) < float(pond["radius"]) + margin:
			return true
	return false
