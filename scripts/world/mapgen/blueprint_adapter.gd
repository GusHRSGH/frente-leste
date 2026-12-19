class_name BlueprintAdapter
extends RefCounted
## Converts a MapBlueprint into the standard layout Dictionary consumed by Terrain, Village, Scenery & Main,
## guaranteeing 1:1 fidelity between the 2D Topographic Preview and the 3D Diorama battlefield.


static func to_layout(bp: MapBlueprint) -> Dictionary:
	var roads_out: Array = []
	for rd in bp.roads:
		var pts: PackedVector2Array = rd["pts"]
		var arr: Array = []
		for p in pts:
			arr.append(p)
		roads_out.append([arr, 6.5 if int(rd["tier"]) == 1 else 4.5])

	# Extract woods patches from woods_mask for Village/Scenery tree instancing
	var woods_rects: Array = []
	var step_g := 6
	var cell_m := bp.size_m / float(bp.grid_res - 1)
	for gz in range(0, bp.grid_res - step_g, step_g):
		for gx in range(0, bp.grid_res - step_g, step_g):
			var d := bp.woods_mask[bp.idx(gx + step_g / 2, gz + step_g / 2)]
			if d > 0.18:
				var p0 := bp.grid_to_world(float(gx), float(gz))
				woods_rects.append(Rect2(p0.x, p0.y, cell_m * float(step_g), cell_m * float(step_g)))

	# Convert objectives to capture flags
	var flags_out: Array = []
	for obj in bp.objectives:
		flags_out.append([str(obj["letter"]), obj["pos"]])

	# Convert settlements to flat pads + farms
	var flats_out: Array = []
	var farms_out: Array = []
	for s in bp.settlements:
		flats_out.append([s["center"], float(s["radius"])])
		if str(s["kind"]) != "city":
			farms_out.append(s["center"])

	# Convert blueprint buildings into standard building entries for Village
	var bld_out: Array = []
	for b in bp.buildings:
		bld_out.append({
			"pos": b["pos"],
			"yaw": float(b["yaw"]),
			"size": b["size"],
			"kind": str(b["kind"]),
		})

	var spawn_x := bp.half_m * 0.78
	if not bp.spawns.is_empty():
		spawn_x = clampf(absf((bp.spawns[0]["pos"] as Vector2).x), bp.half_m * 0.55, bp.half_m * 0.86)

	return {
		"id": "blueprint",
		"name": "%s (%s)" % [bp.map_name, bp.code],
		"half": bp.half_m,
		"ridge_x": bp.half_m * 0.65,
		"spawn_x": spawn_x,
		"lanes": [-bp.half_m * 0.28, 0.0, bp.half_m * 0.28],
		"ravine": [],
		"fields": [],
		"woods": woods_rects,
		"farms": farms_out,
		"flats": flats_out,
		"roads": [],
		"crater_x": Vector2(15.0, bp.half_m * 0.72),
		"wrecks": [],
		"flags": flags_out,
		"blueprint": bp,
		"blueprint_buildings": bld_out,
	}
