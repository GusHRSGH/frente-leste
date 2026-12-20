class_name CrossingGenerator
extends RefCounted
## Generates geographically appropriate river crossings (modular bridges & shallow fords)
## based on river width, bank slopes and road hierarchy:
## - Major road -> Large Road Bridge or Rural Wooden Bridge (infantry, vehicles & tanks)
## - Secondary road -> Rural Wooden Bridge or Military Temporary Bridge / Damaged Bridge
## - Farm track / Flank -> Shallow Rocky Ford (infantry & tanks, slowed vehicles)


static func plan_crossings(hydro: Hydrology, seed_val: int) -> Array:
	hydro.crossings.clear()
	if hydro.river_nodes.size() < 6:
		return []
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val ^ 0x4B21
	var H := hydro.half_size

	# 1. Primary central crossing: pick narrowest stable spot near z = 0 for main highway bridge
	var best_z := 0.0
	var best_w := 1e9
	for z_try in range(-48, 52, 8):
		var w := hydro.width_at_z(float(z_try))
		if w < best_w:
			best_w = w
			best_z = float(z_try)
	var c_pos := hydro.point_at_z(best_z)
	var c_tan := hydro.tangent_at_z(best_z)
	var c_dir := Vector2(-c_tan.y, c_tan.x).normalized()
	hydro.crossings.append({
		"pos": c_pos,
		"dir": c_dir,
		"kind": "bridge",
		"variant": "large_road_bridge" if best_w > 16.0 else "rural_wooden_bridge",
		"width": 7.2,
		"length": best_w + 10.5,
		"infantry_ok": true,
		"vehicle_ok": true,
		"tank_ok": true,
		"damaged": false,
	})

	# 2. North flank crossing (~+42% H): rural wooden bridge or military temporary bridge
	var nz := clampf(H * 0.44 + rng.randf_range(-20.0, 20.0), 65.0, H - 70.0)
	var n_pos := hydro.point_at_z(nz)
	var n_tan := hydro.tangent_at_z(nz)
	var n_dir := Vector2(-n_tan.y, n_tan.x).normalized()
	var n_w := hydro.width_at_z(nz)
	var north_is_bridge := rng.randf() < 0.55
	hydro.crossings.append({
		"pos": n_pos,
		"dir": n_dir,
		"kind": "bridge" if north_is_bridge else "ford",
		"variant": "military_pontoon" if north_is_bridge else "rocky_ford",
		"width": 5.8 if north_is_bridge else 11.0,
		"length": (n_w + 9.0) if north_is_bridge else (n_w + 8.0),
		"infantry_ok": true,
		"vehicle_ok": north_is_bridge,
		"tank_ok": true,
		"damaged": false,
	})

	# 3. South flank crossing (~-42% H): shallow rocky ford (submerged track + muddy banks)
	var sz := -clampf(H * 0.44 + rng.randf_range(-20.0, 20.0), 65.0, H - 70.0)
	var s_pos := hydro.point_at_z(sz)
	var s_tan := hydro.tangent_at_z(sz)
	var s_dir := Vector2(-s_tan.y, s_tan.x).normalized()
	var s_w := hydro.width_at_z(sz)
	hydro.crossings.append({
		"pos": s_pos,
		"dir": s_dir,
		"kind": "ford",
		"variant": "rocky_ford",
		"width": 11.5,
		"length": s_w + 8.5,
		"infantry_ok": true,
		"vehicle_ok": false,
		"tank_ok": true,
		"damaged": false,
	})

	return hydro.crossings
