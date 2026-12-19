class_name MapBlueprintGen
extends RefCounted
## Pure deterministic procedural generator producing a MapBlueprint from params + code.
## Zero rendering dependencies: runs in ~20-40ms for instant 2D preview and 1:1 3D loading.


static func generate(raw_params: Dictionary, auto_validate := true) -> MapBlueprint:
	var params := raw_params.duplicate(true)
	var max_tries := MapGenConfig.MAX_VALIDATION_ATTEMPTS if auto_validate else 1
	var best_bp: MapBlueprint = null

	for attempt in range(1, max_tries + 1):
		var bp := _build_once(params)
		bp.attempts = attempt
		bp.valid = _validate_connectivity(bp)
		best_bp = bp
		if bp.valid:
			return bp
		params["seed_suffix"] = MapCode.increment_suffix(str(params.get("seed_suffix", "7L8W")), 1)

	return best_bp


static func _build_once(params: Dictionary) -> MapBlueprint:
	var bp := MapBlueprint.new()
	bp.params = params.duplicate(true)
	bp.code = MapCode.encode(params)
	bp.grid_res = MapGenConfig.GRID_RES
	bp.size_m = float(MapGenConfig.SIZE_METERS.get(str(params.get("size", "MEDIUM")), 540.0))
	bp.half_m = bp.size_m * 0.5

	var master := MapCode.Mulberry32.new(MapCode.hash_string(bp.code))
	var rng_name := master.sub("name")
	var rng_terr := master.sub("terrain")
	var rng_riv := master.sub("rivers")
	var rng_set := master.sub("settlements")
	var rng_road := master.sub("roads")
	var rng_wood := master.sub("woods")
	var rng_sp := master.sub("spawns")

	bp.map_name = _gen_map_name(rng_name)
	bp.summary = _build_summary(params)

	var n := bp.grid_res * bp.grid_res
	bp.heightmap.resize(n)
	bp.river_mask.resize(n)
	bp.woods_mask.resize(n)
	bp.exclusion_mask.resize(n)
	bp.river_mask.fill(0.0)
	bp.woods_mask.fill(0.0)
	bp.exclusion_mask.fill(0)

	# 1. Heightmap (fBM Simplex)
	_gen_heightmap(bp, rng_terr)
	# 2. Spawns (placed early so settlements & roads respect fair sides)
	_gen_spawns(bp, rng_sp)
	# 3. Rivers (follow lower terrain valleys, carve gradual bed)
	_gen_rivers(bp, rng_riv)
	# 4. Settlements (Cities, Towns, Industry + gentle heightmap flattening)
	_gen_settlements(bp, rng_set)
	# 5. Roads via A* over heightmap + auto bridges at river crossings
	_gen_roads_and_bridges(bp, rng_road)
	# 6. Urban buildings aligned to local road & settlement orientation
	_gen_buildings(bp, rng_set)
	# 7. Rural agricultural fields & bocage hedges
	_gen_fields(bp, rng_road)
	# 8. Woods clusters with strict exclusion over roads, water, urban & spawns
	_gen_woods(bp, rng_wood)
	# 9. Strategic capture objectives (A, B, C)
	_gen_objectives(bp)
	return bp


static func _gen_map_name(rng: MapCode.Mulberry32) -> String:
	return str(rng.pick(MapGenConfig.NAME_PREFIXES)) + str(rng.pick(MapGenConfig.NAME_SUFFIXES))


static func _build_summary(p: Dictionary) -> String:
	var biome_s := str(p.get("biome", "WINTER")).capitalize()
	var km := float(MapGenConfig.SIZE_KM.get(str(p.get("size", "MEDIUM")), 1.5))
	var c := int(p.get("cities", 1))
	var t := int(p.get("towns", 4))
	var ind := int(p.get("industry", 1))
	var r_str := str(p.get("rivers", "ONE"))
	var parts: Array = [biome_s, "%.1f km" % km]
	if c > 0:
		parts.append("%d %s" % [c, "city" if c == 1 else "cities"])
	if t > 0:
		parts.append("%d %s" % [t, "town" if t == 1 else "towns"])
	if ind > 0:
		parts.append("%d industry" % ind)
	if r_str != "NONE":
		parts.append("1 river" if r_str == "ONE" else ("2 rivers" if r_str == "TWO" else "forked river"))
	return " · ".join(parts) + "."


# ---------------------------------------------------------------- 1. Heightmap

static func _gen_heightmap(bp: MapBlueprint, rng: MapCode.Mulberry32) -> void:
	var hills := str(bp.params.get("hills", "SOME"))
	var ground := str(bp.params.get("ground", "REALISTIC"))

	var amp := 0.0
	match hills:
		"NONE": amp = 1.2
		"SOME": amp = 7.5
		"MANY": amp = 14.0
		"MOUNTAINS": amp = 22.0
	if ground == "FLAT":
		amp *= 0.25
	elif ground == "ROUGH":
		amp *= 1.35
	elif ground == "BALANCED":
		amp *= 0.80
	bp.max_elev_m = maxf(4.0, amp)

	var noise := FastNoiseLite.new()
	noise.seed = int(rng.next_u32() & 0x7FFFFFFF)
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4 if ground != "FLAT" else 2
	noise.frequency = 0.022 if ground == "REALISTIC" else (0.032 if ground == "ROUGH" else 0.018)

	var ridge := FastNoiseLite.new()
	ridge.seed = int(rng.next_u32() & 0x7FFFFFFF)
	ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX
	ridge.frequency = 0.014

	var res := bp.grid_res
	for gz in range(res):
		for gx in range(res):
			var n0 := (noise.get_noise_2d(float(gx), float(gz)) + 1.0) * 0.5
			var h := n0
			if ground == "REALISTIC":
				# Mix flat agricultural plains with natural rolling hills & LOS dividers
				var r0 := (ridge.get_noise_2d(float(gx), float(gz)) + 1.0) * 0.5
				var plain_k := smoothstep(0.32, 0.72, r0)
				h = lerpf(0.28 + n0 * 0.18, pow(n0, 1.25), plain_k)
			elif ground == "BALANCED":
				# Mild mirror-softened undulations for symmetric fair play
				var mgx := res - 1 - gx
				var n_sym := (noise.get_noise_2d(float(mgx), float(gz)) + 1.0) * 0.5
				h = lerpf(n0, (n0 + n_sym) * 0.5, 0.55)
			bp.heightmap[bp.idx(gx, gz)] = h * amp


# ---------------------------------------------------------------- 2. Spawns

static func _gen_spawns(bp: MapBlueprint, rng: MapCode.Mulberry32) -> void:
	var mode := str(bp.params.get("starts", "FACING"))
	var edge := bp.half_m * 0.78
	var p0 := Vector2(-edge, 0.0)
	var p1 := Vector2(edge, 0.0)

	match mode:
		"FACING":
			var z_off := rng.range_f(-bp.half_m * 0.25, bp.half_m * 0.25)
			if rng.next_f() < 0.5:
				p0 = Vector2(-edge, z_off)
				p1 = Vector2(edge, -z_off)
			else:
				p0 = Vector2(z_off, -edge)
				p1 = Vector2(-z_off, edge)
		"DIAGONAL":
			if rng.next_f() < 0.5:
				p0 = Vector2(-edge * 0.92, -edge * 0.92)
				p1 = Vector2(edge * 0.92, edge * 0.92)
			else:
				p0 = Vector2(-edge * 0.92, edge * 0.92)
				p1 = Vector2(edge * 0.92, -edge * 0.92)
		_:  # RANDOM opposing angles
			var ang := rng.range_f(0.0, TAU)
			p0 = Vector2(cos(ang), sin(ang)) * edge
			p1 = -p0

	var dir0 := (p1 - p0).normalized()
	bp.spawns.append({"team": 0, "pos": p0, "facing": atan2(-dir0.x, -dir0.y)})
	bp.spawns.append({"team": 1, "pos": p1, "facing": atan2(dir0.x, dir0.y)})

	# Flatten & mark spawn exclusion zones
	for sp in bp.spawns:
		_flatten_circle(bp, sp["pos"], bp.size_m * 0.085, 8)


# ---------------------------------------------------------------- 3. Rivers

static func _gen_rivers(bp: MapBlueprint, rng: MapCode.Mulberry32) -> void:
	var mode := str(bp.params.get("rivers", "ONE"))
	if mode == "NONE":
		return
	var vertical := rng.next_f() < 0.55
	var r1 := _trace_river(bp, rng, vertical, rng.range_f(-0.22, 0.22))
	bp.rivers.append(r1)
	_carve_river(bp, r1, 1.0)

	if mode == "TWO":
		var r2 := _trace_river(bp, rng, not vertical, rng.range_f(-0.25, 0.25))
		bp.rivers.append(r2)
		_carve_river(bp, r2, 0.85)
	elif mode == "FORK":
		# Branch a tributary from midpoint of main river out to an adjacent edge
		var mid_i := r1.size() / 2
		var start_p := r1[mid_i]
		var branch := PackedVector2Array()
		var side := 1.0 if rng.next_f() < 0.5 else -1.0
		var target_p := Vector2(side * bp.half_m * 1.05, start_p.y + rng.range_f(-0.3, 0.3) * bp.half_m) if vertical else Vector2(start_p.x + rng.range_f(-0.3, 0.3) * bp.half_m, side * bp.half_m * 1.05)
		var steps := 24
		for i in range(steps + 1):
			var t := float(i) / float(steps)
			var base := start_p.lerp(target_p, t)
			var perp := (target_p - start_p).normalized().orthogonal()
			var wobble := sin(t * PI * 2.0 + rng.range_f(-0.2, 0.2)) * bp.size_m * 0.04 * sin(t * PI)
			branch.append(base + perp * wobble)
		bp.rivers.append(branch)
		_carve_river(bp, branch, 0.78)


static func _trace_river(bp: MapBlueprint, rng: MapCode.Mulberry32, vertical: bool, offset_n: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var steps := 44
	var freq1 := rng.range_f(1.2, 2.4)
	var freq2 := rng.range_f(2.6, 4.2)
	var ph1 := rng.range_f(0.0, TAU)
	var ph2 := rng.range_f(0.0, TAU)
	var amp1 := bp.size_m * rng.range_f(0.06, 0.13)
	var amp2 := bp.size_m * rng.range_f(0.02, 0.05)
	var base_off := offset_n * bp.size_m

	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var along := lerpf(-bp.half_m * 1.02, bp.half_m * 1.02, t)
		var meander := base_off + sin(t * TAU * freq1 + ph1) * amp1 + cos(t * TAU * freq2 + ph2) * amp2
		var p := Vector2(meander, along) if vertical else Vector2(along, meander)
		# Gently pull toward lower terrain elevation nearby
		var best_p := p
		var best_h := bp.sample_height(p.x, p.y)
		for delta_off in [-14.0, 14.0]:
			var cand := p + (Vector2(delta_off, 0.0) if vertical else Vector2(0.0, delta_off))
			var ch := bp.sample_height(cand.x, cand.y)
			if ch < best_h - 0.5:
				best_h = ch
				best_p = p.lerp(cand, 0.35)
		pts.append(best_p)
	return pts


static func _carve_river(bp: MapBlueprint, pts: PackedVector2Array, width_scale: float) -> void:
	var cell_m := bp.size_m / float(bp.grid_res - 1)
	var rw := MapGenConfig.RIVER_HALF_WIDTH_CELLS * width_scale * cell_m
	var bank_w := rw * 2.1
	var res := bp.grid_res

	for gz in range(res):
		for gx in range(res):
			var wp := bp.grid_to_world(float(gx), float(gz))
			var min_d := 99999.0
			for i in range(pts.size() - 1):
				var d := _dist_seg(wp, pts[i], pts[i + 1])
				if d < min_d:
					min_d = d
			if min_d < bank_w:
				var k := bp.idx(gx, gz)
				if min_d < rw:
					var depth := 1.0 - (min_d / rw)
					bp.river_mask[k] = maxf(bp.river_mask[k], clampf(depth * 1.3, 0.35, 1.0))
					bp.heightmap[k] = minf(bp.heightmap[k], -1.6 * depth - 0.35)
					bp.exclusion_mask[k] = bp.exclusion_mask[k] | 2
				else:
					var bt := (min_d - rw) / maxf(0.1, bank_w - rw)
					bp.heightmap[k] = lerpf(0.25, bp.heightmap[k], smoothstep(0.0, 1.0, bt))


# ---------------------------------------------------------------- 4. Settlements

static func _gen_settlements(bp: MapBlueprint, rng: MapCode.Mulberry32) -> void:
	var n_cities := int(bp.params.get("cities", 1))
	var n_towns := int(bp.params.get("towns", 4))
	var n_ind := int(bp.params.get("industry", 1))
	var margin := bp.size_m * MapGenConfig.SETTLEMENT_BORDER_MARGIN

	# Place Cities first (near central tactical zones, away from deep water & spawns)
	for i in range(n_cities):
		var pos := _find_settlement_spot(bp, rng, margin, bp.size_m * MapGenConfig.MIN_CITY_DIST_NORM, i == 0)
		if pos != Vector2.INF:
			var rad := bp.size_m * rng.range_f(0.095, 0.125)
			var nm := bp.map_name if i == 0 else _gen_map_name(rng)
			bp.settlements.append({"kind": "city", "center": pos, "radius": rad, "yaw": rng.range_f(0.0, PI), "name": nm})
			_flatten_circle(bp, pos, rad * 1.25, 4)

	# Place Industry complexes (large rectangular yards near roads/rivers)
	for _i in range(n_ind):
		var pos := _find_settlement_spot(bp, rng, margin, bp.size_m * MapGenConfig.MIN_TOWN_DIST_NORM, false)
		if pos != Vector2.INF:
			var rad := bp.size_m * rng.range_f(0.060, 0.080)
			bp.settlements.append({"kind": "industry", "center": pos, "radius": rad, "yaw": rng.range_f(0.0, PI), "name": "FACTORY"})
			_flatten_circle(bp, pos, rad * 1.25, 4)

	# Place Towns
	for _i in range(n_towns):
		var pos := _find_settlement_spot(bp, rng, margin, bp.size_m * MapGenConfig.MIN_TOWN_DIST_NORM, false)
		if pos != Vector2.INF:
			var rad := bp.size_m * rng.range_f(0.052, 0.072)
			bp.settlements.append({"kind": "town", "center": pos, "radius": rad, "yaw": rng.range_f(0.0, PI), "name": _gen_map_name(rng)})
			_flatten_circle(bp, pos, rad * 1.2, 4)


static func _find_settlement_spot(bp: MapBlueprint, rng: MapCode.Mulberry32, margin: float, min_dist: float, prefer_center: bool) -> Vector2:
	var lo := -bp.half_m + margin
	var hi := bp.half_m - margin
	for _try in range(60):
		var p := Vector2(rng.range_f(lo, hi), rng.range_f(lo, hi))
		if prefer_center:
			p = Vector2(rng.range_f(-bp.half_m * 0.28, bp.half_m * 0.28), rng.range_f(-bp.half_m * 0.28, bp.half_m * 0.28))
		if bp.sample_river(p.x, p.y) > 0.05:
			continue
		var ok := true
		for sp in bp.spawns:
			if p.distance_to(sp["pos"]) < bp.size_m * 0.20:
				ok = false
				break
		if not ok:
			continue
		for s in bp.settlements:
			if p.distance_to(s["center"]) < min_dist:
				ok = false
				break
		if ok:
			return p
	return Vector2.INF


static func _flatten_circle(bp: MapBlueprint, center: Vector2, rad: float, excl_bit: int) -> void:
	var target_h := maxf(0.4, bp.sample_height(center.x, center.y))
	var res := bp.grid_res
	for gz in range(res):
		for gx in range(res):
			var wp := bp.grid_to_world(float(gx), float(gz))
			var d := wp.distance_to(center)
			if d < rad:
				var k := bp.idx(gx, gz)
				if bp.river_mask[k] < 0.1:
					var w := 1.0 - smoothstep(rad * 0.55, rad, d)
					bp.heightmap[k] = lerpf(bp.heightmap[k], target_h, w)
				if d < rad * 0.85:
					bp.exclusion_mask[k] = bp.exclusion_mask[k] | excl_bit


# ---------------------------------------------------------------- 5. Roads (A*) & Bridges

static func _gen_roads_and_bridges(bp: MapBlueprint, _rng: MapCode.Mulberry32) -> void:
	var road_grid := PackedByteArray()
	road_grid.resize(bp.grid_res * bp.grid_res)
	road_grid.fill(0)

	var nodes: Array = []
	for sp in bp.spawns:
		nodes.append(sp["pos"])
	for s in bp.settlements:
		nodes.append(s["center"])
	if nodes.size() < 2:
		return

	# Connect spawns through primary city/center first, then minimum-spanning + 1 flank loop
	var connected: Array = [0]
	var remaining: Array = []
	for i in range(1, nodes.size()):
		remaining.append(i)

	while not remaining.is_empty():
		var best_a := 0
		var best_b: int = int(remaining[0])
		var best_d := 999999.0
		for a in connected:
			for b in remaining:
				var d := (nodes[a] as Vector2).distance_to(nodes[b] as Vector2)
				if d < best_d:
					best_d = d
					best_a = a
					best_b = b
		var tier := 1 if (best_a < 2 or best_b < 2 or best_b == 2) else 2
		_route_road_astar(bp, nodes[best_a], nodes[best_b], tier, road_grid)
		connected.append(best_b)
		remaining.erase(best_b)

	# Extra tactical cross-link between two distant settlements for flanking routes
	if nodes.size() >= 4:
		_route_road_astar(bp, nodes[2], nodes[nodes.size() - 1], 2, road_grid)


static func _route_road_astar(bp: MapBlueprint, start_w: Vector2, goal_w: Vector2, tier: int, road_grid: PackedByteArray) -> void:
	var res := bp.grid_res
	var sg := bp.world_to_grid(start_w.x, start_w.y)
	var gg := bp.world_to_grid(goal_w.x, goal_w.y)
	var sx := int(round(sg.x)); var sz := int(round(sg.y))
	var gx := int(round(gg.x)); var gz := int(round(gg.y))
	var start_i := bp.idx(sx, sz)
	var goal_i := bp.idx(gx, gz)

	var g_score := PackedFloat32Array()
	g_score.resize(res * res)
	g_score.fill(1e20)
	var came := PackedInt32Array()
	came.resize(res * res)
	came.fill(-1)
	var closed := PackedByteArray()
	closed.resize(res * res)
	closed.fill(0)

	g_score[start_i] = 0.0
	var open: Array = [[0.0, start_i]]  # min-priority linear scan (fast enough on 96x96)
	var dirs := [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)
	]

	var found := false
	var iters := 0
	while not open.is_empty() and iters < 7000:
		iters += 1
		var best_idx := 0
		var best_f := float(open[0][0])
		for i in range(1, open.size()):
			if float(open[i][0]) < best_f:
				best_f = float(open[i][0])
				best_idx = i
		var cur: int = open[best_idx][1]
		open[best_idx] = open[open.size() - 1]
		open.pop_back()
		if closed[cur] == 1:
			continue
		closed[cur] = 1
		if cur == goal_i:
			found = true
			break
		var cx := cur % res
		var cz := cur / res
		var ch := bp.heightmap[cur]
		for d: Vector2i in dirs:
			var nx := cx + d.x
			var nz := cz + d.y
			if nx < 1 or nx >= res - 1 or nz < 1 or nz >= res - 1:
				continue
			var ni := nz * res + nx
			if closed[ni] == 1:
				continue
			var step_cost := 1.414 if (d.x != 0 and d.y != 0) else 1.0
			var slope := absf(bp.heightmap[ni] - ch)
			var cost := step_cost + slope * MapGenConfig.ROAD_SLOPE_COST * 0.18
			if bp.river_mask[ni] > 0.15:
				cost += MapGenConfig.ROAD_WATER_COST
			if road_grid[ni] == 1:
				cost *= MapGenConfig.ROAD_EXISTING_DISCOUNT
			var tg := g_score[cur] + cost
			if tg < g_score[ni]:
				g_score[ni] = tg
				came[ni] = cur
				var h := Vector2(float(gx - nx), float(gz - nz)).length()
				open.append([tg + h * 1.15, ni])

	if not found:
		return

	# Reconstruct & smooth polyline
	var raw_pts := PackedVector2Array()
	var c := goal_i
	while c >= 0:
		var rx := c % res
		var rz := c / res
		raw_pts.append(bp.grid_to_world(float(rx), float(rz)))
		# Mark road exclusion buffer
		for oz in range(-1, 2):
			for ox in range(-1, 2):
				var k := bp.idx(rx + ox, rz + oz)
				bp.exclusion_mask[k] = bp.exclusion_mask[k] | 1
		road_grid[c] = 1
		c = came[c]
	raw_pts.reverse()

	# Smooth polyline + detect bridge crossings
	var smooth := PackedVector2Array()
	for i in range(raw_pts.size()):
		if i == 0 or i == raw_pts.size() - 1:
			smooth.append(raw_pts[i])
		else:
			smooth.append((raw_pts[i - 1] + raw_pts[i] * 2.0 + raw_pts[i + 1]) * 0.25)
	bp.roads.append({"tier": tier, "pts": smooth})

	# Auto-bridge where road crosses river
	var in_water := false
	var entry_p := Vector2.ZERO
	for i in range(smooth.size()):
		var p := smooth[i]
		var wet := bp.sample_river(p.x, p.y) > 0.22
		if wet and not in_water:
			in_water = true
			entry_p = p
		elif not wet and in_water:
			in_water = false
			var mid := (entry_p + p) * 0.5
			var dir := (p - entry_p).normalized()
			if dir.length() < 0.1:
				dir = Vector2.RIGHT
			var too_close := false
			for br in bp.bridges:
				if (br["pos"] as Vector2).distance_to(mid) < 22.0:
					too_close = true
					break
			if not too_close:
				bp.bridges.append({"pos": mid, "dir": dir, "width": 9.0 if tier == 1 else 7.0})


# ---------------------------------------------------------------- 6. Urban Buildings

static func _gen_buildings(bp: MapBlueprint, rng: MapCode.Mulberry32) -> void:
	for s in bp.settlements:
		var kind: String = s["kind"]
		var c: Vector2 = s["center"]
		var rad: float = s["radius"]
		var yaw: float = s["yaw"]
		var fwd := Vector2(cos(yaw), sin(yaw))
		var right := fwd.orthogonal()

		if kind == "city":
			# Dense urban core with central square + road-aligned city blocks + perimeter houses
			var count := rng.range_i(26, 38)
			for _i in range(count):
				var gx := rng.range_f(-rad, rad)
				var gz := rng.range_f(-rad, rad)
				if Vector2(gx, gz).length() > rad or Vector2(gx, gz).length() < 11.0:
					continue  # keep central square open
				# Snap lightly to block corridors
				gx = round(gx / 11.0) * 11.0 + rng.range_f(-2.0, 2.0)
				gz = round(gz / 11.0) * 11.0 + rng.range_f(-2.0, 2.0)
				var wp := c + fwd * gx + right * gz
				if _building_blocked(bp, wp, 6.5):
					continue
				var b_kind := "civic" if Vector2(gx, gz).length() < rad * 0.45 and rng.next_f() < 0.45 else "house"
				var b_sz := Vector2(rng.range_f(9.0, 14.0), rng.range_f(7.0, 11.0)) if b_kind == "civic" else Vector2(rng.range_f(6.5, 9.5), rng.range_f(5.0, 7.5))
				bp.buildings.append({"pos": wp, "yaw": yaw + (PI * 0.5 if rng.next_f() < 0.5 else 0.0) + rng.range_f(-0.08, 0.08), "size": b_sz, "kind": b_kind})
		elif kind == "industry":
			# Large rectangular factory halls & warehouses
			var count := rng.range_i(6, 10)
			for _i in range(count):
				var gx := rng.range_f(-rad * 0.85, rad * 0.85)
				var gz := rng.range_f(-rad * 0.85, rad * 0.85)
				var wp := c + fwd * gx + right * gz
				if _building_blocked(bp, wp, 9.5):
					continue
				var b_sz := Vector2(rng.range_f(14.0, 22.0), rng.range_f(8.0, 13.0))
				bp.buildings.append({"pos": wp, "yaw": yaw + rng.range_f(-0.04, 0.04), "size": b_sz, "kind": "factory"})
		else:  # town: linear village along 1-2 crossing lanes
			var count := rng.range_i(10, 16)
			for i in range(count):
				var lane := fwd if (i % 3 != 0) else right
				var perp := lane.orthogonal()
				var along := rng.range_f(-rad * 0.95, rad * 0.95)
				var side := (1.0 if (i % 2 == 0) else -1.0) * rng.range_f(8.5, 16.0)
				var wp := c + lane * along + perp * side
				if _building_blocked(bp, wp, 6.0):
					continue
				var b_kind := "barn" if rng.next_f() < 0.25 else "house"
				var b_sz := Vector2(rng.range_f(7.0, 10.5), rng.range_f(5.0, 7.5))
				bp.buildings.append({"pos": wp, "yaw": atan2(lane.y, lane.x) + rng.range_f(-0.14, 0.14), "size": b_sz, "kind": b_kind})


static func _building_blocked(bp: MapBlueprint, wp: Vector2, min_space: float) -> bool:
	if absf(wp.x) > bp.half_m - 18.0 or absf(wp.y) > bp.half_m - 18.0:
		return true
	if bp.sample_river(wp.x, wp.y) > 0.05:
		return true
	var g := bp.world_to_grid(wp.x, wp.y)
	var ex := bp.exclusion_mask[bp.idx(int(round(g.x)), int(round(g.y)))]
	if (ex & 1) != 0 or (ex & 2) != 0 or (ex & 8) != 0:
		return true
	for b in bp.buildings:
		if (b["pos"] as Vector2).distance_to(wp) < min_space:
			return true
	return false


# ---------------------------------------------------------------- 7. Fields / Bocage

static func _gen_fields(bp: MapBlueprint, rng: MapCode.Mulberry32) -> void:
	# Create organic agricultural hedgerow grid in open rural land (great tactical infantry cover)
	var step := bp.size_m * 0.165
	var ang := rng.range_f(-0.22, 0.22)
	var ca := cos(ang); var sa := sin(ang)
	var n := 5
	for iz in range(-n, n):
		for ix in range(-n, n):
			if rng.next_f() < 0.30:
				continue
			var p0 := Vector2(float(ix) * step, float(iz) * step)
			var p1 := p0 + (Vector2(step, 0.0) if rng.next_f() < 0.5 else Vector2(0.0, step))
			var w0 := Vector2(p0.x * ca - p0.y * sa, p0.x * sa + p0.y * ca)
			var w1 := Vector2(p1.x * ca - p1.y * sa, p1.x * sa + p1.y * ca)
			var mid := (w0 + w1) * 0.5
			if absf(mid.x) > bp.half_m * 0.88 or absf(mid.y) > bp.half_m * 0.88:
				continue
			if bp.sample_river(mid.x, mid.y) > 0.08:
				continue
			var g := bp.world_to_grid(mid.x, mid.y)
			if (bp.exclusion_mask[bp.idx(int(round(g.x)), int(round(g.y)))] & (1 | 2 | 4 | 8)) != 0:
				continue
			bp.field_hedges.append({"a": w0, "b": w1})


# ---------------------------------------------------------------- 8. Woods Clusters

static func _gen_woods(bp: MapBlueprint, rng: MapCode.Mulberry32) -> void:
	var mode := str(bp.params.get("woods", "SOME"))
	if mode == "NONE":
		return
	var thresh := 0.56 if mode == "SOME" else 0.42
	var noise := FastNoiseLite.new()
	noise.seed = int(rng.next_u32() & 0x7FFFFFFF)
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.fractal_octaves = 3
	noise.frequency = 0.055

	var res := bp.grid_res
	for gz in range(res):
		for gx in range(res):
			var k := bp.idx(gx, gz)
			# Strict exclusion: never on roads, water, urban areas or spawns
			if bp.exclusion_mask[k] != 0 or bp.river_mask[k] > 0.05:
				continue
			var v := (noise.get_noise_2d(float(gx), float(gz)) + 1.0) * 0.5
			if v > thresh:
				bp.woods_mask[k] = clampf((v - thresh) / (1.0 - thresh), 0.0, 1.0)


# ---------------------------------------------------------------- 9. Objectives

static func _gen_objectives(bp: MapBlueprint) -> void:
	var candidates: Array = []
	for s in bp.settlements:
		var d_center := (s["center"] as Vector2).length()
		var score := (0.0 if s["kind"] == "city" else 40.0) + d_center
		candidates.append({"score": score, "name": str(s["name"]), "pos": s["center"]})
	for br in bp.bridges:
		candidates.append({"score": 25.0 + (br["pos"] as Vector2).length(), "name": "BRIDGE", "pos": br["pos"]})
	candidates.sort_custom(func(a, b): return float(a["score"]) < float(b["score"]))

	var letters := ["A", "B", "C"]
	for c in candidates:
		if bp.objectives.size() >= 3:
			break
		var ok := true
		for ex in bp.objectives:
			if (ex["pos"] as Vector2).distance_to(c["pos"]) < bp.size_m * 0.16:
				ok = false
				break
		if ok:
			bp.objectives.append({"letter": letters[bp.objectives.size()], "name": str(c["name"]), "pos": c["pos"]})

	# Guarantee 3 balanced objectives even on 0-city/0-town open maps
	var fallbacks := [Vector2(0.0, 0.0), Vector2(0.0, -bp.half_m * 0.38), Vector2(0.0, bp.half_m * 0.38)]
	while bp.objectives.size() < 3:
		var fp: Vector2 = fallbacks[bp.objectives.size()]
		bp.objectives.append({"letter": letters[bp.objectives.size()], "name": "SECTOR %s" % letters[bp.objectives.size()], "pos": fp})


# ---------------------------------------------------------------- 10. Validation (BFS)

static func _validate_connectivity(bp: MapBlueprint) -> bool:
	if bp.spawns.size() < 2 or bp.objectives.is_empty():
		return false
	var res := bp.grid_res
	# Passable cells: dry land OR road/bridge
	var visited := PackedByteArray()
	visited.resize(res * res)
	visited.fill(0)

	var sg := bp.world_to_grid(bp.spawns[0]["pos"].x, bp.spawns[0]["pos"].y)
	var start_i := bp.idx(int(round(sg.x)), int(round(sg.y)))
	var queue: Array = [start_i]
	visited[start_i] = 1
	var head := 0
	var dirs := [1, -1, res, -res]

	while head < queue.size():
		var cur: int = queue[head]
		head += 1
		var cx := cur % res
		var cz := cur / res
		for d in dirs:
			var ni: int = cur + d
			if ni < 0 or ni >= res * res or visited[ni] == 1:
				continue
			var nx := ni % res
			var nz := ni / res
			if absi(nx - cx) + absi(nz - cz) != 1:
				continue
			# Water blocks unless crossed by a road/bridge (exclusion bit 1)
			if bp.river_mask[ni] > 0.35 and (bp.exclusion_mask[ni] & 1) == 0:
				continue
			visited[ni] = 1
			queue.append(ni)

	# Verify enemy spawn and all objectives are reachable from spawn 0
	var s1g := bp.world_to_grid(bp.spawns[1]["pos"].x, bp.spawns[1]["pos"].y)
	if visited[bp.idx(int(round(s1g.x)), int(round(s1g.y)))] == 0:
		return false
	for obj in bp.objectives:
		var og := bp.world_to_grid(obj["pos"].x, obj["pos"].y)
		if visited[bp.idx(int(round(og.x)), int(round(og.y)))] == 0:
			return false
	return true


static func _dist_seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.0001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)
