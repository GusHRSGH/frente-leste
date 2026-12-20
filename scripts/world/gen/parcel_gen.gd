class_name ParcelGen
extends RefCounted
## Irregular Eastern European agricultural parcel generator (ZERO global square grid!).
## Uses rotated recursive BSP with organic vertex jitter to build trapezoidal/polygonal
## fields aligned to local terrain & regional axes, then classifies crops, pastures,
## orchards, vegetable plots and muddy fallow plots based on distance to settlements,
## roads, hydrology and soil wetness.

var parcels: Array = []   # [{poly: PackedVector2Array, rect: Rect2, center: Vector2, angle: float, kind: String, soil: String, fences: Array}]


func generate(
	field: WorldTerrainField,
	hydro: HydrologyGen,
	rnet: RoadNetwork,
	settlements: Array,
	zmap: ZoneMap,
	rng: RandomNumberGenerator
) -> void:
	parcels.clear()
	var H := field.half_size

	# 100% CONTIGUOUS Defilade full-board agricultural partition (ZERO bare dry empty gaps!)
	# Divides the entire playable board into 4 tightly abutted regional blocks with subtle organic axis.
	var span := H - 24.0
	var base_ang := rng.randf_range(-0.16, 0.16)
	var zone_seeds := [
		{"center": Vector2(-span * 0.5, -span * 0.5), "size": Vector2(span, span), "angle": base_ang},
		{"center": Vector2(span * 0.5, -span * 0.5), "size": Vector2(span, span), "angle": base_ang + rng.randf_range(-0.08, 0.08)},
		{"center": Vector2(-span * 0.5, span * 0.5), "size": Vector2(span, span), "angle": base_ang + rng.randf_range(-0.08, 0.08)},
		{"center": Vector2(span * 0.5, span * 0.5), "size": Vector2(span, span), "angle": base_ang},
	]

	for zs in zone_seeds:
		var local_rects: Array = []
		var root_r := Rect2(-(zs["size"] as Vector2) * 0.5, zs["size"] as Vector2)
		_split_bsp(root_r, 0, rng, local_rects)
		var ang: float = float(zs["angle"])
		var origin: Vector2 = zs["center"]
		var ca := cos(ang)
		var sa := sin(ang)

		for lr in local_rects:
			var r: Rect2 = lr
			# Shrink slightly for hedgerow/track borders and jitter corners for natural irregularity
			var pad := rng.randf_range(2.2, 4.5)
			var corners_local := [
				Vector2(r.position.x + pad, r.position.y + pad),
				Vector2(r.end.x - pad, r.position.y + pad),
				Vector2(r.end.x - pad, r.end.y - pad),
				Vector2(r.position.x + pad, r.end.y - pad),
			]
			var poly := PackedVector2Array()
			var csum := Vector2.ZERO
			var min_p := Vector2(1e9, 1e9)
			var max_p := Vector2(-1e9, -1e9)
			for cl in corners_local:
				var clv: Vector2 = cl
				var jx: float = clv.x + rng.randf_range(-4.5, 4.5)
				var jy: float = clv.y + rng.randf_range(-4.5, 4.5)
				var wp := origin + Vector2(jx * ca - jy * sa, jx * sa + jy * ca)
				poly.append(wp)
				csum += wp
				min_p = Vector2(minf(min_p.x, wp.x), minf(min_p.y, wp.y))
				max_p = Vector2(maxf(max_p.x, wp.x), maxf(max_p.y, wp.y))
			var center := csum / 4.0
			if absf(center.x) > H - 28.0 or absf(center.y) > H - 28.0:
				continue
			if hydro.is_water(center, 10.0):
				continue
			if field.slope_at(center.x, center.y) > 0.24:
				continue
			var zn := zmap.zone_at(center.x, center.y)
			if zn == ZoneMap.Zone.VILLAGE_CORE:
				continue

			# Context-driven crop & soil classification
			var dist_set := _nearest_settlement_dist(center, settlements)
			var wet := field.wetness_at(center.x, center.y)
			var area := r.size.x * r.size.y
			var kind := "wheat"
			var soil := "dry"
			if wet > 0.66:
				kind = "pasture" if rng.randf() < 0.65 else "fallow_mud"
				soil = "muddy" if wet > 0.74 else "wet"
			elif dist_set < 95.0:
				if area < 2600.0:
					kind = "vegetable" if rng.randf() < 0.55 else "orchard"
				else:
					kind = "orchard" if rng.randf() < 0.45 else "pasture"
				soil = "wet" if wet > 0.50 else "dry"
			else:
				var roll := rng.randf()
				if roll < 0.44:
					kind = "wheat"
				elif roll < 0.62:
					kind = "sunflower"
				elif roll < 0.80:
					kind = "pasture"
				elif roll < 0.91:
					kind = "fallow_mud"
					soil = "muddy"
				else:
					kind = "woodlot"

			# Lush hedgerow/fence borders with mandatory tactical access gaps (Defilade bocage)
			var fences: Array = []
			if kind in ["pasture", "orchard", "vegetable", "wheat", "fallow_mud"] and rng.randf() < 0.80:
				for ei in range(4):
					if rng.randf() < 0.28:
						continue  # tactical gap / open edge
					var a := poly[ei]
					var b := poly[(ei + 1) % 4]
					if rnet.distance_to_road((a + b) * 0.5, RoadNetwork.Level.PATH) < 5.5:
						continue
					fences.append([a, b])

			var bbox := Rect2(min_p, max_p - min_p)
			parcels.append({
				"poly": poly,
				"rect": bbox,
				"center": center,
				"angle": ang,
				"kind": kind,
				"soil": soil,
				"fences": fences,
			})

			# Paint parcel into ZoneMap so forests/buildings respect agricultural land
			var zone_enum := ZoneMap.Zone.FIELD if kind in ["wheat", "sunflower", "vegetable"] else (ZoneMap.Zone.GROVE if kind in ["orchard", "woodlot"] else ZoneMap.Zone.OPEN)
			zmap.paint_rect(bbox, zone_enum, kind)

			# Occasional rural farm track connecting large field edge to nearest road
			if area > 4500.0 and rng.randf() < 0.35:
				var edge_pt := poly[rng.randi() % 4]
				var road_pt := _nearest_road_node(edge_pt, rnet)
				if road_pt != Vector2.INF and edge_pt.distance_to(road_pt) < 110.0 and edge_pt.distance_to(road_pt) > 18.0:
					var mid := edge_pt.lerp(road_pt, 0.5) + Vector2(rng.randf_range(-8.0, 8.0), rng.randf_range(-8.0, 8.0))
					rnet.add_curved_road([edge_pt, mid, road_pt], RoadNetwork.Level.PATH, "farm_track", 2)


func _split_bsp(r: Rect2, depth: int, rng: RandomNumberGenerator, out: Array) -> void:
	var min_side := 34.0
	if depth >= 4 or (r.size.x < min_side * 1.9 and r.size.y < min_side * 1.9):
		if r.size.x >= min_side and r.size.y >= min_side:
			out.append(r)
		return
	if depth >= 2 and rng.randf() < 0.24:
		out.append(r)
		return
	var split_x := r.size.x > r.size.y * 1.15
	if absf(r.size.x - r.size.y) <= r.size.y * 0.25:
		split_x = rng.randf() < 0.5
	var frac := rng.randf_range(0.32, 0.68)
	if split_x and r.size.x > min_side * 2.0:
		var sx := r.size.x * frac
		_split_bsp(Rect2(r.position, Vector2(sx, r.size.y)), depth + 1, rng, out)
		_split_bsp(Rect2(Vector2(r.position.x + sx, r.position.y), Vector2(r.size.x - sx, r.size.y)), depth + 1, rng, out)
	elif r.size.y > min_side * 2.0:
		var sy := r.size.y * frac
		_split_bsp(Rect2(r.position, Vector2(r.size.x, sy)), depth + 1, rng, out)
		_split_bsp(Rect2(Vector2(r.position.x, r.position.y + sy), Vector2(r.size.x, r.size.y - sy)), depth + 1, rng, out)
	else:
		out.append(r)


func _nearest_settlement_dist(p: Vector2, settlements: Array) -> float:
	var best := 1e9
	for s in settlements:
		var d := p.distance_to(s["center"] as Vector2)
		if d < best:
			best = d
	return best


func _nearest_road_node(p: Vector2, rnet: RoadNetwork) -> Vector2:
	var best := 1e9
	var out := Vector2.INF
	for n in rnet.nodes:
		var np: Vector2 = n["pos"]
		var d := p.distance_to(np)
		if d < best:
			best = d
			out = np
	return out
