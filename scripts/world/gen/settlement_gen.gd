class_name SettlementGen
extends RefCounted
## Organic settlement network generator (Town, Village, Hamlet, Isolated Farm).
## Generates curving internal streets and alleys FIRST, then aligns irregular property
## parcels and modular buildings to local road tangents with natural density gradients:
##   CENTER (dense civic/plaza) -> INNER VILLAGE -> OUTSKIRTS (barns/orchards) -> COUNTRYSIDE (farms).
## Never stamps buildings onto a uniform grid or identical global rotation.

var settlements: Array = []   # [{name: String, tier: String, center: Vector2, radius: float}]


func plan_anchors(field: WorldTerrainField, hydro: HydrologyGen, rng: RandomNumberGenerator) -> Array:
	settlements.clear()
	var H := field.half_size

	# 1. Primary Town/Village anchored near the central river crossing on buildable high ground
	var bridge_pos: Vector2 = hydro.crossings[0]["pos"] if not hydro.crossings.is_empty() else Vector2.ZERO
	var town_c := _find_buildable_near(field, hydro, bridge_pos + Vector2(-78.0, rng.randf_range(-45.0, 45.0)), 65.0, rng)
	settlements.append({"name": "Krasnoye", "tier": "town", "center": town_c, "radius": 118.0})

	# 2. Opposite-bank Village guarding the eastern approaches
	var east_c := _find_buildable_near(field, hydro, bridge_pos + Vector2(115.0, rng.randf_range(-70.0, 70.0)), 70.0, rng)
	settlements.append({"name": "Berezovka", "tier": "village", "center": east_c, "radius": 88.0})

	# 3. Two Flank Hamlets (North & South)
	var north_c := _find_buildable_near(field, hydro, Vector2(rng.randf_range(-H * 0.42, H * 0.35), -H * 0.46), 75.0, rng)
	var south_c := _find_buildable_near(field, hydro, Vector2(rng.randf_range(-H * 0.35, H * 0.42), H * 0.46), 75.0, rng)
	settlements.append({"name": "Zalesye", "tier": "hamlet", "center": north_c, "radius": 62.0})
	settlements.append({"name": "Podolye", "tier": "hamlet", "center": south_c, "radius": 62.0})

	# 4. Isolated Countryside Farms (Khutirs)
	for f_idx in range(4):
		var fx := rng.randf_range(-H * 0.72, H * 0.72)
		var fz := rng.randf_range(-H * 0.72, H * 0.72)
		var fc := _find_buildable_near(field, hydro, Vector2(fx, fz), 55.0, rng)
		var too_close := false
		for s in settlements:
			if fc.distance_to(s["center"] as Vector2) < float(s["radius"]) + 75.0:
				too_close = true
				break
		if not too_close:
			settlements.append({"name": "Khutir %d" % (f_idx + 1), "tier": "farm", "center": fc, "radius": 34.0})

	return settlements


## Builds curving internal streets/alleys for each settlement into RoadNetwork BEFORE buildings.
func build_internal_streets(field: WorldTerrainField, hydro: HydrologyGen, rnet: RoadNetwork, rng: RandomNumberGenerator) -> void:
	for s in settlements:
		var tier: String = str(s["tier"])
		var c: Vector2 = s["center"]
		var rad: float = float(s["radius"])
		if tier == "farm":
			continue
		var branch_count := 4 if tier == "town" else (3 if tier == "village" else 2)
		for b in range(branch_count):
			var ang := (TAU * float(b) / float(branch_count)) + rng.randf_range(-0.42, 0.42)
			var mid := c + Vector2(cos(ang), sin(ang)) * (rad * 0.55) + Vector2(rng.randf_range(-12.0, 12.0), rng.randf_range(-12.0, 12.0))
			var tip := c + Vector2(cos(ang + rng.randf_range(-0.35, 0.35)), sin(ang + rng.randf_range(-0.35, 0.35))) * (rad * 1.05)
			if hydro.is_water(mid, 10.0) or hydro.is_water(tip, 10.0):
				continue
			if field.slope_at(tip.x, tip.y) > 0.22:
				continue
			rnet.add_curved_road([c, mid, tip], RoadNetwork.Level.STREET, "street_" + tier, 3)

		# Curving perimeter alley / loop for towns and villages
		if tier in ["town", "village"]:
			var a0 := rng.randf_range(0.0, TAU)
			var pts: Array = []
			for k in range(5):
				var a := a0 + float(k) * 0.72
				var rp := c + Vector2(cos(a), sin(a)) * (rad * rng.randf_range(0.52, 0.72))
				if not hydro.is_water(rp, 10.0):
					pts.append(rp)
			if pts.size() >= 3:
				rnet.add_curved_road(pts, RoadNetwork.Level.PATH, "alley_" + tier, 3)


## Populates road-aligned buildings with authentic density gradient & mixed historical roles.
func populate_buildings(
	field: WorldTerrainField,
	hydro: HydrologyGen,
	rnet: RoadNetwork,
	zmap: ZoneMap,
	rng: RandomNumberGenerator,
	plan_out: Array,
	flats_out: Array
) -> void:
	var placed: Array[Vector2] = []

	for s in settlements:
		var tier: String = str(s["tier"])
		var c: Vector2 = s["center"]
		var rad: float = float(s["radius"])
		zmap.paint_circle(c, rad * 0.65, ZoneMap.Zone.VILLAGE_CORE if tier in ["town", "village"] else ZoneMap.Zone.FARMSTEAD, tier)

		# Civic / landmark centerpiece for Town & Village (church or village hall + well)
		if tier == "town" or tier == "village":
			var civic_p := c + Vector2(rng.randf_range(-10.0, 10.0), rng.randf_range(-10.0, 10.0))
			if not hydro.is_water(civic_p, 10.0) and rnet.distance_to_road(civic_p, RoadNetwork.Level.STREET) > 4.2:
				var yaw := rng.randf_range(0.0, TAU)
				plan_out.append({
					"t": "church" if tier == "town" else "modular_civic",
					"c": civic_p,
					"yaw": yaw,
					"style": "plaster" if tier == "town" else "brick",
					"damage": 0,
				})
				flats_out.append([civic_p, 14.0])
				placed.append(civic_p)
			# Village well near square
			var well_p := c + Vector2(rng.randf_range(-14.0, 14.0), rng.randf_range(-14.0, 14.0))
			if not hydro.is_water(well_p, 8.0) and _clear_of(well_p, placed, 7.5):
				plan_out.append({"t": "well", "c": well_p})
				placed.append(well_p)

		# Isolated farmstead cluster: farmhouse + barn + shed + hay/wood props
		if tier == "farm":
			var f_yaw := rng.randf_range(0.0, TAU)
			plan_out.append({"t": "modular_house", "c": c, "yaw": f_yaw, "style": "log" if field.regional_style == "belarus_forest" else "plaster", "damage": 0})
			flats_out.append([c, 13.0])
			placed.append(c)
			var barn_off := Vector2(cos(f_yaw + 1.4), sin(f_yaw + 1.4)) * rng.randf_range(13.0, 17.0)
			if not hydro.is_water(c + barn_off, 10.0):
				plan_out.append({"t": "modular_barn", "c": c + barn_off, "yaw": f_yaw + rng.randf_range(-0.25, 0.25), "damage": 0})
				flats_out.append([c + barn_off, 12.0])
				placed.append(c + barn_off)
			continue

		# Walk nearby road segments and generate ULTRA-COMPACT Defilade village blocks (25-40 tight houses!)
		var min_spacing := 7.4 if tier == "town" else (9.2 if tier == "village" else 13.0)
		for seg in rnet.segments:
			var a: Vector2 = seg["a"]
			var b: Vector2 = seg["b"]
			var mid := (a + b) * 0.5
			var d_center := mid.distance_to(c)
			if d_center > rad * 1.15:
				continue
			var seg_dir := (b - a)
			if seg_dir.length_squared() < 9.0:
				continue
			seg_dir = seg_dir.normalized()
			var perp := Vector2(-seg_dir.y, seg_dir.x)
			var road_w: float = float(seg["w"])

			for side_v in [-1.0, 1.0]:
				var side: float = float(side_v)
				# Dense cluster near town/village core so it reads like a true packed miniature town
				var density_p := lerpf(0.98, 0.62, clampf(d_center / maxf(rad, 1.0), 0.0, 1.0))
				if rng.randf() > density_p:
					continue
				var setback := road_w * 0.5 + rng.randf_range(3.4, 5.8)
				var bp: Vector2 = mid + perp * (side * setback) + seg_dir * rng.randf_range(-2.2, 2.2)
				if hydro.is_water(bp, 9.0):
					continue
				if field.slope_at(bp.x, bp.y) > 0.21:
					continue
				if rnet.distance_to_road(bp, RoadNetwork.Level.STREET) < road_w * 0.5 + 2.8:
					continue
				if not _clear_of(bp, placed, min_spacing):
					continue

				# Align building directly to local street tangent (+ subtle organic human jitter)
				var yaw := atan2(seg_dir.y, seg_dir.x) + (0.0 if side > 0.0 else PI) + rng.randf_range(-0.11, 0.11)
				var btype := "modular_house"
				if d_center > rad * 0.62 and rng.randf() < 0.36:
					btype = "modular_barn" if rng.randf() < 0.65 else "modular_shed"
				elif d_center < rad * 0.38 and tier == "town" and rng.randf() < 0.25:
					btype = "modular_civic"

				var style := "plaster"
				if field.regional_style == "belarus_forest":
					style = "log" if rng.randf() < 0.72 else "plaster"
				elif tier == "town" and d_center < rad * 0.45 and rng.randf() < 0.45:
					style = "brick"
				elif rng.randf() < 0.25:
					style = "timber"

				var dmg := 0
				if rng.randf() < 0.18:
					dmg = 1  # weathered / shell-chipped
				elif rng.randf() < 0.07:
					dmg = 2  # battle-damaged

				plan_out.append({
					"t": btype,
					"c": bp,
					"yaw": yaw,
					"style": style,
					"damage": dmg,
				})
				flats_out.append([bp, 12.0])
				placed.append(bp)


func _find_buildable_near(field: WorldTerrainField, hydro: HydrologyGen, target: Vector2, search_r: float, rng: RandomNumberGenerator) -> Vector2:
	var best := target
	var best_score := 1e9
	for _k in range(28):
		var cand := target + Vector2(rng.randf_range(-search_r, search_r), rng.randf_range(-search_r, search_r))
		if hydro.is_water(cand, 22.0):
			continue
		var sl := field.slope_at(cand.x, cand.y)
		var wet := field.wetness_at(cand.x, cand.y)
		var sc := sl * 40.0 + wet * 8.0 + cand.distance_to(target) * 0.03
		if sc < best_score:
			best_score = sc
			best = cand
	return best


func _clear_of(p: Vector2, placed: Array[Vector2], min_d: float) -> bool:
	var d2 := min_d * min_d
	for q in placed:
		if p.distance_squared_to(q) < d2:
			return false
	return true
