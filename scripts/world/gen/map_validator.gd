class_name MapValidator
extends RefCounted
## Validates procedural map definitions before accepting a seed.
## Checks: building overlaps, spawn accessibility, objective accessibility & balance,
## tank corridor passability, road/building conflicts, cover density, and object density.
## Attempts local auto-fixes (removing blocking props/trees) before rejecting a seed.

const SOLID_TYPES := ["khata", "komora", "khliv", "barn", "church", "bunker"]
const PROP_TYPES := ["haystack", "well", "tractor", "cart", "logpile", "trees"]


static func generate_validated(base_seed: int, builder: Callable, max_attempts: int = 6) -> Dictionary:
	var best_map: Dictionary = {}
	var best_score := -1
	for attempt in range(max_attempts):
		var try_seed := absi(base_seed + attempt * 7919)
		var m: Dictionary = builder.call(try_seed)
		var report := validate_and_fix(m)
		report["requested_seed"] = base_seed
		report["used_seed"] = try_seed
		report["attempt"] = attempt + 1
		m["validation"] = report
		if report["ok"]:
			return m
		var score: int = 100 - (report["errors"] as Array).size() * 20
		if score > best_score:
			best_score = score
			best_map = m
	return best_map


static func validate_and_fix(map_def: Dictionary) -> Dictionary:
	var errors: Array = []
	var warnings: Array = []
	var fixes: Array = []
	var half: float = float(map_def.get("half", 200.0))
	var spawn_x: float = float(map_def.get("spawn_x", half - 18.0))
	var lanes: Array = map_def.get("lanes", [-60.0, 0.0, 60.0])
	var flags: Array = map_def.get("flags", [])
	var roads: Array = map_def.get("roads", [])
	var plan: Array = map_def.get("plan", [])
	var zmap: ZoneMap = map_def.get("zone_map", null)
	var rnet: RoadNetwork = map_def.get("road_network", null)

	# 1. Collect solid building footprints
	var solids: Array = []  # [{idx, rect, type}]
	for i in range(plan.size()):
		var e: Dictionary = plan[i]
		var t := String(e.get("t", ""))
		if SOLID_TYPES.has(t):
			var r := _entry_rect(e)
			if r.size.x > 0.1 and r.size.y > 0.1:
				solids.append({"idx": i, "rect": r, "type": t})

	# 2. Check solid-vs-solid overlaps (reject if major overlap > 1.2m)
	var overlap_count := 0
	for i in range(solids.size()):
		var ri: Rect2 = solids[i]["rect"]
		for j in range(i + 1, solids.size()):
			var rj: Rect2 = solids[j]["rect"]
			if ri.intersects(rj):
				var inter := ri.intersection(rj)
				if inter.size.x > 1.2 and inter.size.y > 1.2:
					overlap_count += 1
					if zmap != null:
						zmap.record_rejection(inter.get_center(), "overlap", "building overlap %s/%s" % [solids[i]["type"], solids[j]["type"]])
	if overlap_count > 3:
		errors.append("Excessive building overlaps: %d" % overlap_count)
	elif overlap_count > 0:
		warnings.append("Minor building overlaps: %d" % overlap_count)

	# 3. Local fix: remove decorative props/trees invading roads, spawns or solid buildings
	var remove_indices := {}
	for i in range(plan.size()):
		var e: Dictionary = plan[i]
		var t := String(e.get("t", ""))
		if not PROP_TYPES.has(t):
			continue
		var r := _entry_rect(e)
		if r.size.x <= 0.05:
			continue
		var c := r.get_center()
		# Keep spawn corridors clear
		if absf(c.x) > spawn_x - 10.0 and absf(c.y) < 95.0:
			remove_indices[i] = "blocking spawn"
			continue
		# Keep main roads & curved road network clear of props/trees
		var blocked_road := false
		for rd in roads:
			if rd is Rect2 and (rd as Rect2).grow(1.2).intersects(r):
				blocked_road = true
				break
		if not blocked_road and rnet != null and rnet.rect_hits_road(r, 1.0, RoadNetwork.Level.STREET):
			blocked_road = true
		if blocked_road:
			remove_indices[i] = "blocking road"
			continue
		# Keep solid buildings clear of props/trees
		for s in solids:
			if (s["rect"] as Rect2).intersects(r):
				remove_indices[i] = "overlapping building"
				break

	if not remove_indices.is_empty():
		var cleaned: Array = []
		for i in range(plan.size()):
			if remove_indices.has(i):
				var reason: String = remove_indices[i]
				fixes.append("Removed %s (%s)" % [String(plan[i].get("t", "?")), reason])
				if zmap != null:
					zmap.record_rejection(_entry_rect(plan[i]).get_center(), String(plan[i].get("t", "prop")), reason)
			else:
				cleaned.append(plan[i])
		map_def["plan"] = cleaned
		plan = cleaned

	# 4. Validate spawn points (west & east)
	var spawn_ok := true
	for sx in [-spawn_x, spawn_x]:
		for lz in lanes:
			var sp := Vector2(sx, float(lz))
			if absf(sp.x) >= half - 4.0 or absf(sp.y) >= half - 8.0:
				errors.append("Spawn out of bounds: %s" % str(sp))
				spawn_ok = false
			var srect := Rect2(sp - Vector2(3.5, 3.5), Vector2(7.0, 7.0))
			for s in solids:
				if (s["rect"] as Rect2).intersects(srect):
					errors.append("Spawn blocked by %s at %s" % [s["type"], str(sp)])
					spawn_ok = false
					break

	# 5. Validate objective flags (accessibility + balance)
	var west_dist := 0.0
	var east_dist := 0.0
	for fl in flags:
		var pos: Vector2 = fl[1]
		var frect := Rect2(pos - Vector2(2.0, 2.0), Vector2(4.0, 4.0))
		for s in solids:
			if (s["rect"] as Rect2).intersects(frect):
				warnings.append("Flag %s near/inside %s" % [String(fl[0]), s["type"]])
				break
		west_dist += pos.distance_to(Vector2(-spawn_x, 0.0))
		east_dist += pos.distance_to(Vector2(spawn_x, 0.0))
	if not flags.is_empty():
		var ratio := absf(west_dist - east_dist) / maxf(1.0, (west_dist + east_dist) * 0.5)
		if ratio > 0.18:
			errors.append("Objective balance skew too high: %.1f%%" % (ratio * 100.0))

	# 6. Validate tank corridors (at least 2 of 3 lanes have clear 5.5m wide passable strip or road)
	var open_tank_lanes := 0
	for lz in lanes:
		var lane_z := float(lz)
		var blocked_segs := 0
		var x := -spawn_x + 12.0
		while x < spawn_x - 12.0:
			var probe := Rect2(x - 2.5, lane_z - 2.75, 5.0, 5.5)
			var hit := false
			for s in solids:
				if (s["rect"] as Rect2).intersects(probe):
					hit = true
					break
			if hit:
				# Check if a 12m bypass north or south is clear
				var bypass_ok := false
				for dy in [-12.0, 12.0, -20.0, 20.0]:
					var bp := Rect2(x - 2.5, lane_z + dy - 2.75, 5.0, 5.5)
					var bhit := false
					for s in solids:
						if (s["rect"] as Rect2).intersects(bp):
							bhit = true
							break
					if not bhit:
						bypass_ok = true
						break
				if not bypass_ok:
					blocked_segs += 1
			x += 12.0
		if blocked_segs == 0:
			open_tank_lanes += 1
	if open_tank_lanes < 2:
		errors.append("Insufficient tank lanes: %d/%d open" % [open_tank_lanes, lanes.size()])

	# 7. Density & composition metrics (per-zone & global)
	var bcount := solids.size()
	var prop_count := 0
	var fence_count := 0
	var tree_groups := 0
	var mil_count := 0
	for e in plan:
		var t := String(e.get("t", ""))
		if t == "fence":
			fence_count += 1
		elif t == "trees":
			tree_groups += 1
		elif t == "sandbags" or t == "nest" or t == "wire" or t == "hedgehogs" or t == "bunker" or t == "abatis":
			mil_count += 1
		elif PROP_TYPES.has(t):
			prop_count += 1
	var area_ha := (half * 2.0) * (half * 2.0) / 10000.0
	var zone_stats := zmap.coverage_stats() if zmap != null else {}
	var open_pct := float(zone_stats.get("open", 0.0))
	if bcount < 12 and not bool(map_def.get("forest", false)):
		errors.append("Too few buildings for rural map: %d" % bcount)
	if bcount > 220:
		warnings.append("High building count: %d (watch performance)" % bcount)
	if open_pct > 75.0:
		warnings.append("High empty open area: %.1f%%" % open_pct)

	# 8. Road network connectivity & clearance validation
	var road_stats := {}
	if rnet != null:
		road_stats = rnet.validate_connectivity()
		if not bool(road_stats.get("ok", false)):
			errors.append("Disconnected road network (components=%d)" % int(road_stats.get("components", 0)))
		var road_hits := 0
		for s in solids:
			if rnet.rect_hits_road(s["rect"], 0.4, RoadNetwork.Level.SECONDARY):
				road_hits += 1
				if zmap != null:
					zmap.record_rejection((s["rect"] as Rect2).get_center(), "road_hit", "building on road")
		if road_hits > 2:
			errors.append("Buildings obstructing main/secondary roads: %d" % road_hits)
		elif road_hits > 0:
			warnings.append("Minor building-road edge touches: %d" % road_hits)

	return {
		"ok": errors.is_empty() and spawn_ok,
		"errors": errors,
		"warnings": warnings,
		"fixes": fixes,
		"stats": {
			"buildings": bcount,
			"buildings_per_ha": snappedf(float(bcount) / maxf(1.0, area_ha), 0.1),
			"props": prop_count,
			"fences": fence_count,
			"tree_groups": tree_groups,
			"military": mil_count,
			"plan_entries": plan.size(),
			"open_tank_lanes": open_tank_lanes,
			"flags": flags.size(),
			"open_pct": open_pct,
			"roads": road_stats,
			"zones": zone_stats,
		},
	}


static func _entry_rect(e: Dictionary) -> Rect2:
	if e.has("rect") and e["rect"] is Rect2:
		return e["rect"] as Rect2
	if e.has("r") and e["r"] is Rect2:
		return e["r"] as Rect2
	if e.has("c") and e["c"] is Vector2:
		var c: Vector2 = e["c"]
		var t := String(e.get("t", ""))
		if e.has("w") and e.has("d"):
			var w := float(e["w"])
			var d := float(e["d"])
			return Rect2(c - Vector2(w * 0.5, d * 0.5), Vector2(w, d))
		var rad := 2.2
		if t == "church":
			return Rect2(c - Vector2(6.5, 9.0), Vector2(13.0, 18.0))
		elif t == "bunker":
			rad = 3.2
		elif t == "haystack" or t == "tractor":
			rad = 2.4
		elif t == "well" or t == "cart":
			rad = 1.6
		return Rect2(c - Vector2(rad, rad), Vector2(rad * 2.0, rad * 2.0))
	if e.has("p") and e["p"] is Vector2:
		var p: Vector2 = e["p"]
		return Rect2(p - Vector2(2.0, 2.0), Vector2(4.0, 4.0))
	return Rect2()
