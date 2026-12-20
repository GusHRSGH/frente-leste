class_name RiverChannel
extends RefCounted
## Carves a geographically authentic recessed river channel, asymmetric banks,
## shallow shelves, islands/sandbars, tributary valleys and irregular floodplains
## directly into terrain.heights[] BEFORE terrain mesh generation.


static func carve_into_terrain(hydro: Hydrology, terrain) -> void:
	if hydro == null or hydro.river_nodes.size() < 2 or terrain.heights.is_empty():
		return
	var N: int = terrain.N
	var STEP: float = terrain.STEP
	var H: float = terrain.HALF

	# Set water level slightly below the natural mid-valley elevation
	var mid_p: Vector2 = hydro.river_nodes[hydro.river_nodes.size() / 2]["pos"]
	var base_h: float = terrain.height_at(mid_p.x, mid_p.y)
	hydro.water_y = base_h - 0.65

	for iz in range(N):
		var wz := iz * STEP - H
		for ix in range(N):
			var wx := ix * STEP - H
			var q := hydro.query_point(wx, wz)
			var dist: float = float(q["dist_to_river"])
			var flood_k: float = float(q["floodplain"])
			if dist > 64.0 and flood_k <= 0.001:
				continue
			var idx := iz * N + ix
			var cur_h: float = terrain.heights[idx]
			var hw: float = float(q["half_width"])
			var depth: float = float(q["depth"])
			var isl: float = float(q["island_lift"])
			var slope: float = float(q["bank_slope"])

			if dist < hw:
				# Asymmetric recessed riverbed with shallow shelf & central/outer thalweg
				var target_bed := hydro.water_y - depth
				if isl > 0.05:
					target_bed = maxf(target_bed, hydro.water_y - 0.25 + isl * 0.45)
				terrain.heights[idx] = minf(cur_h, target_bed) if isl <= 0.05 else lerpf(cur_h, target_bed, 0.85)
			else:
				# Asymmetric bank slope: steep cut-banks drop sharply; gentle banks taper into floodplain
				var bank_span := clampf(2.2 / maxf(0.12, slope), 4.5, 16.0)
				if dist < hw + bank_span:
					var bk := 1.0 - smoothstep(hw, hw + bank_span, dist)
					var bank_y := hydro.water_y + lerpf(0.28, 1.35, clampf(slope * 1.8, 0.0, 1.0))
					terrain.heights[idx] = lerpf(cur_h, bank_y, bk * 0.72)
				elif flood_k > 0.0:
					# Gentle lowering across irregular floodplain terrace
					terrain.heights[idx] = lerpf(cur_h, minf(cur_h, hydro.water_y + 1.45), flood_k * 0.30)

	# Carve tributary creeks into smaller side valleys
	for trib in hydro.tributaries:
		var tnodes: Array = trib["nodes"]
		for i in range(tnodes.size() - 1):
			var a: Vector2 = tnodes[i]["pos"]
			var b: Vector2 = tnodes[i + 1]["pos"]
			var tw: float = float(tnodes[i]["width"]) * 0.5
			var td: float = float(tnodes[i]["depth"])
			var ix0 := clampi(floori((minf(a.x, b.x) - tw - 6.0 + H) / STEP), 0, N - 1)
			var ix1 := clampi(ceili((maxf(a.x, b.x) + tw + 6.0 + H) / STEP), 0, N - 1)
			var iz0 := clampi(floori((minf(a.y, b.y) - tw - 6.0 + H) / STEP), 0, N - 1)
			var iz1 := clampi(ceili((maxf(a.y, b.y) + tw + 6.0 + H) / STEP), 0, N - 1)
			for iz in range(iz0, iz1 + 1):
				var wz := iz * STEP - H
				for ix in range(ix0, ix1 + 1):
					var wx := ix * STEP - H
					var d := Vector2(wx, wz).distance_to(Geometry2D.get_closest_point_to_segment(Vector2(wx, wz), a, b))
					if d < tw + 4.5:
						var k := 1.0 - smoothstep(0.0, tw + 4.5, d)
						var ii := iz * N + ix
						terrain.heights[ii] = minf(terrain.heights[ii], lerpf(terrain.heights[ii], hydro.water_y - td * 0.65, k * 0.85))
