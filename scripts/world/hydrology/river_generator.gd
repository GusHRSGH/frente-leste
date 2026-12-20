class_name RiverGenerator
extends RefCounted
## Geographically driven procedural river generator for Eastern Front 1941.
## Produces deterministic meandering rivers (never simple sine waves) with:
## - Naturally varying width (narrow upstream -> medium -> wide lowland + bend widening)
## - Asymmetric banks (steep muddy cut-bank on outer bend, gentle grassy/gravel bar on inner bend)
## - Organic irregular floodplains
## - Secondary tributary streams feeding the main river
## - Geographically plausible islands & gravel sandbars in wide lowland stretches


static func generate(field: WorldTerrainField, half_size: float, seed_val: int) -> Hydrology:
	var hydro := Hydrology.new()
	hydro.seed_val = seed_val
	hydro.half_size = half_size

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val ^ 0x71E3
	var w_noise := FastNoiseLite.new()
	w_noise.seed = seed_val + 901
	w_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	w_noise.frequency = 0.0085

	var steps := clampi(int(half_size / 14.0), 32, 96)
	var raw_pts: Array[Vector2] = []
	var cur_x := rng.randf_range(-half_size * 0.14, half_size * 0.14)
	var vel_x := rng.randf_range(-0.18, 0.18)

	# 1. Trace terrain-guided meandering river from north (-H) to south (+H)
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var z := lerpf(-half_size - 16.0, half_size + 16.0, t)
		# Sample terrain gradient to steer naturally toward lowest valley floor
		var best_x := cur_x
		var best_score := 1e9
		for dx_v in [-36.0, -20.0, -10.0, 0.0, 10.0, 20.0, 36.0]:
			var dx: float = float(dx_v)
			var tx := clampf(cur_x + dx, -half_size * 0.38, half_size * 0.38)
			var h := field.height_at(tx, z) if field != null else 0.0
			var sc := h + absf(dx) * 0.045
			if sc < best_score:
				best_score = sc
				best_x = tx
		# Momentum + terrain pull + multi-frequency meander perturbation (not a simple sine wave!)
		var pull := (best_x - cur_x) * 0.22
		var meander := w_noise.get_noise_1d(z * 1.4) * 14.0 + w_noise.get_noise_1d(z * 3.7 + 210.0) * 5.5
		vel_x = clampf(vel_x * 0.68 + pull * 0.16 + meander * 0.06, -18.0, 18.0)
		cur_x = clampf(cur_x + vel_x, -half_size * 0.42, half_size * 0.42)
		raw_pts.append(Vector2(cur_x, z))

	# Smooth centerline gently (2 Chaikin passes) while keeping organic meanders
	for _p in range(2):
		var sm: Array[Vector2] = [raw_pts[0]]
		for i in range(1, raw_pts.size() - 1):
			sm.append(raw_pts[i - 1] * 0.24 + raw_pts[i] * 0.52 + raw_pts[i + 1] * 0.24)
		sm.append(raw_pts[raw_pts.size() - 1])
		raw_pts = sm

	# 2. Compute per-node width, depth, curvature, asymmetric banks & floodplain extent
	var base_w_up := rng.randf_range(11.0, 14.0)
	var base_w_down := rng.randf_range(21.0, 28.0)
	for i in range(raw_pts.size()):
		var t := float(i) / float(raw_pts.size() - 1)
		var p := raw_pts[i]
		var prev_p := raw_pts[maxi(0, i - 1)]
		var next_p := raw_pts[mini(raw_pts.size() - 1, i + 1)]
		var tan := (next_p - prev_p).normalized()

		# Signed curvature (-1..+1): positive = bending right (left bank is outer cut-bank)
		var curv := 0.0
		if i > 0 and i < raw_pts.size() - 1:
			var d0 := (p - prev_p).normalized()
			var d1 := (next_p - p).normalized()
			curv = clampf((d0.x * d1.y - d0.y * d1.x) * 4.5, -1.0, 1.0)

		# Upstream narrow -> Midsection medium -> Lowland wide + organic local widening
		var loc_var := w_noise.get_noise_2d(p.x * 1.8, p.y * 1.8) * 4.8
		var width := lerpf(base_w_up, base_w_down, pow(t, 0.85)) + absf(curv) * 4.5 + loc_var
		width = clampf(width, 9.5, 34.0)
		var depth := clampf(1.45 + (width / 26.0) * 1.15 + absf(curv) * 0.35, 1.35, 2.95)

		# Asymmetric banks: outer bend is steep/muddy, inner bend is gentle grassy/gravel
		var bank_l_slope := clampf(0.24 + maxf(0.0, curv) * 0.26 + rng.randf_range(-0.04, 0.05), 0.10, 0.55)
		var bank_r_slope := clampf(0.24 + maxf(0.0, -curv) * 0.26 + rng.randf_range(-0.04, 0.05), 0.10, 0.55)
		var bank_l_type := _pick_bank_type(bank_l_slope, rng)
		var bank_r_type := _pick_bank_type(bank_r_slope, rng)

		# Irregular floodplain width driven by elevation & local noise
		var flood_w := width * 0.5 + lerpf(16.0, 38.0, t) + (w_noise.get_noise_2d(p.x + 500.0, p.y - 300.0) * 0.5 + 0.5) * 22.0

		hydro.river_nodes.append({
			"pos": p,
			"width": width,
			"depth": depth,
			"curvature": curv,
			"bank_l_slope": bank_l_slope,
			"bank_r_slope": bank_r_slope,
			"bank_l_type": bank_l_type,
			"bank_r_type": bank_r_type,
			"flood_w": flood_w,
			"tangent": tan,
		})

	# 3. Tributary streams feeding into the main river (1-2 natural creeks)
	var trib_count := 1 if half_size < 400.0 else 2
	for tr in range(trib_count):
		var side := -1.0 if tr == 0 else 1.0
		var join_i := rng.randi_range(raw_pts.size() / 4, (raw_pts.size() * 3) / 4)
		var join_p: Vector2 = hydro.river_nodes[join_i]["pos"]
		var t_nodes: Array = [{"pos": join_p, "width": 5.5, "depth": 0.95}]
		var tp := join_p
		for k in range(1, 12):
			var step_v := Vector2(side * rng.randf_range(18.0, 30.0), rng.randf_range(-18.0, 12.0))
			tp = (tp + step_v).clamp(Vector2(-half_size + 20.0, -half_size + 20.0), Vector2(half_size - 20.0, half_size - 20.0))
			var tw := lerpf(5.2, 2.6, float(k) / 11.0)
			t_nodes.append({"pos": tp, "width": tw, "depth": lerpf(0.90, 0.45, float(k) / 11.0)})
		hydro.tributaries.append({"nodes": t_nodes, "join_idx": join_i})
		# Confluence widens the river slightly downstream
		for j in range(join_i, mini(hydro.river_nodes.size(), join_i + 6)):
			hydro.river_nodes[j]["width"] = float(hydro.river_nodes[j]["width"]) + 2.8

	# 4. Geographically plausible islands & gravel sandbars ONLY in wide stretches (> 20m)
	for i in range(6, hydro.river_nodes.size() - 6, 7):
		var nd: Dictionary = hydro.river_nodes[i]
		var w: float = float(nd["width"])
		if w >= 19.5 and hydro.islands.size() < 2:
			var kind := "vegetated_island" if w > 22.5 else "gravel_sandbar"
			hydro.islands.append({
				"pos": nd["pos"] + Vector2(rng.randf_range(-1.8, 1.8), rng.randf_range(-1.8, 1.8)),
				"dir": nd["tangent"],
				"length": rng.randf_range(16.0, 28.0),
				"width": clampf(w * 0.34, 4.5, 9.0),
				"kind": kind,
				"elev": 2.35 if kind == "vegetated_island" else 1.75,
			})

	hydro.rebuild_spatial_index()
	return hydro


static func _pick_bank_type(slope: float, rng: RandomNumberGenerator) -> int:
	if slope > 0.36:
		return Hydrology.BankType.STEEP_MUD if rng.randf() < 0.72 else Hydrology.BankType.EXPOSED_SOIL
	if slope > 0.24:
		return Hydrology.BankType.ROCKY if rng.randf() < 0.38 else Hydrology.BankType.EXPOSED_SOIL
	return Hydrology.BankType.REED_MARSH if rng.randf() < 0.48 else Hydrology.BankType.GRASSY
