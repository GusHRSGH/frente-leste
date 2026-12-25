class_name MapValidator
extends RefCounted
## Judges a generated map before anybody plays on it. Hard faults (a road through the river, a village
## that did not fit, a side shut in) throw the map away; the rest costs points, and of a few tries the
## best one is kept. `tools/map_audit.gd` runs it over many seeds.

const GOOD := 88.0


static func generate_validated(base_seed: int, builder: Callable, max_attempts: int = 7) -> Dictionary:
	var best: Dictionary = {}
	var best_score := -INF
	for attempt in range(max_attempts):
		var try_seed := absi(base_seed + attempt * 7919)
		var m: Dictionary = builder.call(try_seed)
		var report := judge(m)
		report["requested_seed"] = base_seed
		report["used_seed"] = try_seed
		report["attempt"] = attempt + 1
		m["validation"] = report
		if float(report["score"]) > best_score:
			best_score = report["score"]
			best = m
		if report["ok"] and best_score >= GOOD:
			break
	return best


static func judge(m: Dictionary) -> Dictionary:
	var errors: Array = []
	var notes: Array = []
	var score := 100.0
	var hydro: HydrologyGen = m["hydrology"]
	var rnet: RoadNetwork = m["road_network"]
	var field: WorldTerrainField = m["terrain_field"]
	var spawn_x: float = m["spawn_x"]
	var plots: Array = m["plots"]

	# Roads: one network, wet only at the crossings, no cliffs.
	var net := rnet.validate_connectivity()
	if not net["ok"]:
		errors.append("roads in %d pieces" % int(net["components"]))
	var wet := 0
	var steep := 0
	for sg in rnet.segments:
		var c: Vector2 = (sg["a"] + sg["b"]) * 0.5
		if hydro.is_water(c, 1.5):
			var at_crossing := false
			for cr in m["river_crossings"]:
				at_crossing = at_crossing or c.distance_to(cr["pos"]) < hydro.river_half_width + 14.0
			if not at_crossing:
				wet += 1
		if int(sg["level"]) <= RoadNetwork.Level.SECONDARY and field.slope_at(c.x, c.y) > 0.26:
			steep += 1
	if wet > 0:
		errors.append("road under water: %d" % wet)
	score -= steep * 1.5

	# Villages: enough homes on both sides of the street, one church, no ground shared.
	var homes := {}
	var kinds := {}
	for q in plots:
		var t := str(q["tier"])
		kinds[q["kind"]] = int(kinds.get(q["kind"], 0)) + 1
		if q["kind"] == "house":
			homes[t] = int(homes.get(t, 0)) + 1
	for want in [["town", 25, 30], ["village", 12, 15], ["hamlet", 16, 22]]:
		var n := int(homes.get(want[0], 0))
		var need: float = float(want[1]) * (0.5 if int((m.get("country", {}) as Dictionary).get("town", 1)) == 0 else 1.0)
		if n < need:
			errors.append("%s has only %d homes" % [want[0], n])
		elif n < want[2] and need >= want[1]:
			score -= (int(want[2]) - n) * 1.2
	if int(kinds.get("church", 0)) != 1:
		score -= 25.0
		notes.append("no church")
	if int(kinds.get("green", 0)) < 1:
		score -= 4.0
	if int(kinds.get("kolkhoz", 0)) < 1:
		score -= 8.0
		notes.append("no kolkhoz yard")

	# Capture points and the start: dry, open, fair.
	var west := 0.0
	var east := 0.0
	for fl in m["flags"]:
		var p: Vector2 = fl[1]
		if hydro.is_water(p, 4.0):
			errors.append("flag %s in the water" % fl[0])
		west += p.distance_to(Vector2(-spawn_x, 0.0))
		east += p.distance_to(Vector2(spawn_x, 0.0))
	var skew := absf(west - east) / maxf(1.0, (west + east) * 0.5)
	if skew > 0.24:
		errors.append("one side is %d%% nearer to the points" % int(skew * 100.0))
	score -= maxf(0.0, skew - 0.08) * 80.0
	for sx: float in [-spawn_x, spawn_x]:
		for lz: float in m["lanes"]:
			var p := Vector2(sx, lz)
			if hydro.is_water(p, 8.0):
				errors.append("start under water")
			for e in m["plan"]:
				if p.distance_to(e["c"]) < 12.0:
					errors.append("start blocked by a house")

	# The land: corn, meadow and wood in a mixture, none of it swallowing the rest.
	var area := {}
	var total := 0.0
	for pc in m["parcels"]:
		area[pc["kind"]] = float(area.get(pc["kind"], 0.0)) + float(pc["area"])
		total += float(pc["area"])
	var corn := float(area.get("wheat", 0.0)) / maxf(total, 1.0)
	if (m.get("country", {}) as Dictionary).is_empty():
		score -= maxf(0.0, absf(corn - 0.48) - 0.12) * 60.0
	if (m.get("country", {}) as Dictionary).is_empty():
		score -= maxi(0, 9 - (m["woods"] as Array).size()) * 1.5
	if not errors.is_empty():
		score -= 60.0

	return {"ok": errors.is_empty(), "score": snappedf(score, 0.1), "errors": errors, "warnings": notes, "fixes": [],
		"stats": {"homes": homes, "plots": kinds, "fields": (m["parcels"] as Array).size(), "corn": snappedf(corn, 0.01),
			"woods": (m["woods"] as Array).size(), "roads": net, "skew": snappedf(skew, 0.01), "steep": steep}}
