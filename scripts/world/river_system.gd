class_name RiverSystem
extends Node3D
## Dynamic River System for Frente Leste 1941:
## - Smooth spline river carved gradually into the terrain heightmap (no black trenches!)
## - Animated directional water shader (flow ripples, depth transparency, sandy/gravel banks, sky sheen)
## - Automatic bridges where roads cross the river + shallow rocky fords
## - NavGrid deep-water blocking (forces infantry & tanks to use bridges or fords as real choke points)
## - Entity queries: water_state_at(x, z) -> "dry" | "bridge" | "ford" | "deep"

const WATER_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;

uniform vec3 shallow_col : source_color = vec3(0.24, 0.34, 0.28);
uniform vec3 deep_col    : source_color = vec3(0.08, 0.16, 0.19);
uniform vec3 foam_col    : source_color = vec3(0.76, 0.80, 0.78);
uniform float flow_speed = 0.42;

varying vec3 v_wpos;

float h21w(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}
float vnw(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21w(i), h21w(i + vec2(1.0, 0.0)), f.x),
	           mix(h21w(i + vec2(0.0, 1.0)), h21w(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Subtle animated surface wave height
	float w = sin(v_wpos.x * 0.45 + TIME * 1.8) * cos(v_wpos.z * 0.45 - TIME * 1.4) * 0.03;
	VERTEX.y += w;
}

void fragment() {
	// UV.x = 0..1 across river width (0 & 1 are banks, 0.5 is deep center); UV.y = along flow
	float bank_t = 1.0 - abs(UV.x * 2.0 - 1.0);
	float depth_k = smoothstep(0.0, 0.55, bank_t);
	vec2 flow_uv = vec2(v_wpos.x * 0.28, v_wpos.z * 0.28 - TIME * flow_speed);
	float r1 = vnw(flow_uv * 2.2);
	float r2 = vnw(flow_uv * 4.8 + vec2(TIME * 0.18, -TIME * 0.35));
	float ripple = (r1 * 0.6 + r2 * 0.4);

	// Subtle shore foam & gravel bank transition
	float shore_foam = smoothstep(0.18, 0.04, bank_t) * smoothstep(0.45, 0.78, ripple);
	vec3 col = mix(shallow_col, deep_col, depth_k);
	col = mix(col, foam_col, shore_foam * 0.45);
	col += vec3(0.06, 0.08, 0.09) * smoothstep(0.65, 0.92, ripple);

	ALBEDO = col;
	ALPHA = clamp(mix(0.32, 0.88, depth_k) + shore_foam * 0.2, 0.25, 0.92);
	ROUGHNESS = mix(0.24, 0.12, depth_k);
	SPECULAR = 0.62;
	METALLIC = 0.08;
}
"""

var points: Array[Vector2] = []   # centerline polyline across the map
var half_width := 7.2
var water_y := -0.45
var bridges: Array = []           # [{pos: Vector2, dir: Vector2, half_w: float, half_l: float, damaged: bool}]
var fords: Array = []             # [{pos: Vector2, radius: float}]
var hydrology: Hydrology = null   # Full geographic Hydrology v2 data model (when active)
var water_body: WaterBody = null
var debug_vis: HydrologyDebug = null
var _terrain_ref = null


func setup_for_terrain(terrain, map_seed: int) -> void:
	points.clear()
	bridges.clear()
	fords.clear()
	hydrology = null
	_terrain_ref = terrain
	if terrain.layout.has("hydrology_v2") and terrain.layout["hydrology_v2"] != null:
		hydrology = terrain.layout["hydrology_v2"] as Hydrology
		for nd in hydrology.river_nodes:
			points.append(nd["pos"] as Vector2)
		half_width = 9.0
		for cr in hydrology.crossings:
			if str(cr["kind"]) == "bridge":
				bridges.append({"pos": cr["pos"], "dir": cr["dir"], "half_w": float(cr["width"]) * 0.5, "half_l": float(cr["length"]) * 0.5, "damaged": bool(cr.get("damaged", false))})
			else:
				fords.append({"pos": cr["pos"], "radius": float(cr["width"]) * 0.6})
		return
	var H: float = float(terrain.HALF)
	var rng := RandomNumberGenerator.new()
	rng.seed = map_seed + 4109

	# Build a smooth winding spline river from HydrologyGen, MapBlueprint, or default basin
	if terrain.layout.has("river_spline") and not (terrain.layout["river_spline"] as Array).is_empty():
		for pt in terrain.layout["river_spline"]:
			points.append(Vector2(pt.x, pt.y))
		half_width = float(terrain.layout.get("river_half_width", 8.0))
		if terrain.layout.has("river_crossings"):
			for cr in terrain.layout["river_crossings"]:
				var cp: Vector2 = cr["pos"]
				var cdir: Vector2 = cr["dir"]
				if str(cr.get("kind", "bridge")) == "bridge":
					bridges.append({"pos": cp, "dir": cdir, "half_w": 3.5, "half_l": half_width + 4.0, "damaged": false})
				else:
					fords.append({"pos": cp, "radius": half_width + 5.0})
		return
	if terrain.blueprint != null and not terrain.blueprint.rivers.is_empty():
		var r0: Array = terrain.blueprint.rivers[0]
		for pt in r0:
			points.append(Vector2(pt.x, pt.y))
		half_width = maxf(6.5, float(terrain.blueprint.params.get("river_width", 7.5)))
	else:
		# Organic winding stream crossing east-of-center (between village and eastern approaches)
		var base_x := clampf(H * 0.28, 36.0, 95.0)
		var steps := 28
		var phase := rng.randf_range(0.0, TAU)
		for i in range(steps + 1):
			var t := float(i) / float(steps)
			var z := lerpf(-H - 8.0, H + 8.0, t)
			var bend := sin(t * PI * 2.2 + phase) * (H * 0.11) + cos(t * PI * 1.1) * (H * 0.05)
			points.append(Vector2(base_x + bend, z))
		half_width = 7.2

	# Place primary road bridge near z = 0 (where the main east-west road crosses the river)
	var br_pt := _point_at_z(0.0)
	var br_tan := _tangent_at_z(0.0)
	var br_cross := Vector2(-br_tan.y, br_tan.x).normalized()
	bridges.append({"pos": br_pt, "dir": br_cross, "half_w": 3.4, "half_l": half_width + 3.8, "damaged": false})

	# Place two shallow rocky fords (north & south flanks) for tactical infantry/tank flanking
	for fz in [-H * 0.42, H * 0.42]:
		fords.append({"pos": _point_at_z(fz), "radius": half_width + 2.6})


## Carves a smooth riverbed & raised gravel banks into terrain.heights[] BEFORE terrain.build().
func carve_into_terrain(terrain) -> void:
	if hydrology != null:
		RiverChannel.carve_into_terrain(hydrology, terrain)
		water_y = hydrology.water_y
		return
	if points.size() < 2 or terrain.heights.is_empty():
		return
	var N: int = terrain.N
	var STEP: float = terrain.STEP
	var H: float = terrain.HALF
	var base_h: float = terrain.height_at(points[points.size() / 2].x, 0.0)
	water_y = base_h - 0.55

	for iz in range(N):
		var wz := iz * STEP - H
		for ix in range(N):
			var wx := ix * STEP - H
			var d := _dist_to_river(wx, wz)
			var idx_i := iz * N + ix
			# The river lies in an open valley: no rock walls over the water or across the bridge heads.
			if d < half_width + 70.0:
				var over: float = terrain.heights[idx_i] - (water_y + 0.7 + maxf(0.0, d - half_width) * 0.3)
				if over > 0.0:
					terrain.heights[idx_i] -= over * (1.0 - smoothstep(half_width + 34.0, half_width + 70.0, d))
			if d > half_width + 6.5:
				continue
			var is_ford := _in_ford(wx, wz)
			var target_depth := 0.72 if is_ford else 1.85
			if d < half_width:
				var k := 1.0 - smoothstep(0.0, half_width, d)
				var bed_y := water_y - target_depth * k + 0.15
				terrain.heights[idx_i] = minf(terrain.heights[idx_i], lerpf(terrain.heights[idx_i], bed_y, clampf(k * 1.25, 0.0, 1.0)))
			else:
				# Smooth bank slope transition (zero harsh dark cliffs!)
				var bk := 1.0 - smoothstep(half_width, half_width + 6.5, d)
				terrain.heights[idx_i] = lerpf(terrain.heights[idx_i], water_y + 0.35, bk * 0.45)


## Builds the animated water ribbon mesh, textured bridges, and gravel ford stones.
func build_visuals(parent: Node3D) -> void:
	name = "RiverSystem"
	parent.add_child(self)
	if hydrology != null:
		water_body = WaterBody.new()
		water_body.build(self, hydrology, _terrain_ref)
		debug_vis = HydrologyDebug.new()
		debug_vis.build(self, hydrology)
		return
	if points.size() < 2:
		return

	# 1. Unified smooth C-infinity Fresnel water ribbon (8-strip subdivided, continuous node tangents — ZERO cracks!)
	var perps: Array = []
	for i in range(points.size()):
		var p_prev: Vector2 = points[maxi(0, i - 1)]
		var p_next: Vector2 = points[mini(points.size() - 1, i + 1)]
		var tan := (p_next - p_prev).normalized()
		if tan.length_squared() < 0.001:
			tan = Vector2(0.0, 1.0)
		perps.append(Vector2(-tan.y, tan.x))

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const U_STEPS := 8
	var v_accum := 0.0
	var full_hw := half_width + 1.6
	for i in range(points.size() - 1):
		var a := points[i]
		var b := points[i + 1]
		var slen := a.distance_to(b)
		if slen < 0.1:
			continue
		var pa: Vector2 = perps[i]
		var pb: Vector2 = perps[i + 1]
		var v_steps := maxi(1, int(ceilf(slen / 4.0)))
		for iv in range(v_steps):
			var tv0 := float(iv) / float(v_steps)
			var tv1 := float(iv + 1) / float(v_steps)
			var c0 := a.lerp(b, tv0)
			var c1 := a.lerp(b, tv1)
			var pr0 := pa.lerp(pb, tv0).normalized()
			var pr1 := pa.lerp(pb, tv1).normalized()
			var vv0 := (v_accum + slen * tv0) * 0.08
			var vv1 := (v_accum + slen * tv1) * 0.08
			for iu in range(U_STEPS):
				var u0 := float(iu) / float(U_STEPS)
				var u1 := float(iu + 1) / float(U_STEPS)
				var s0 := (u0 * 2.0 - 1.0) * full_hw
				var s1 := (u1 * 2.0 - 1.0) * full_hw
				var q0 := Vector3(c0.x + pr0.x * s0, water_y, c0.y + pr0.y * s0)
				var q1 := Vector3(c0.x + pr0.x * s1, water_y, c0.y + pr0.y * s1)
				var q2 := Vector3(c1.x + pr1.x * s1, water_y, c1.y + pr1.y * s1)
				var q3 := Vector3(c1.x + pr1.x * s0, water_y, c1.y + pr1.y * s0)
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(u0, vv0)); st.add_vertex(q0)
				st.set_uv(Vector2(u1, vv0)); st.add_vertex(q1)
				st.set_uv(Vector2(u1, vv1)); st.add_vertex(q2)
				st.set_uv(Vector2(u0, vv0)); st.add_vertex(q0)
				st.set_uv(Vector2(u1, vv1)); st.add_vertex(q2)
				st.set_uv(Vector2(u0, vv1)); st.add_vertex(q3)
		v_accum += slen

	var water_mi := MeshInstance3D.new()
	water_mi.mesh = st.commit()
	var sh := Shader.new()
	sh.code = WaterBody.EASTERN_WATER_SHADER
	var wmat := ShaderMaterial.new()
	wmat.shader = sh
	water_mi.material_override = wmat
	water_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water_mi)

	# 1b. Dense shoreline reeds, river rocks & bank tufts along both riverbanks (Print 4 aesthetic)
	_build_bank_reeds_and_rocks()

	# 2. Detailed timber & stone bridges (plank deck, wheel runners, open post-and-rail parapet, piers & abutments)
	var deck_mat := MaterialLibrary.get_triplanar_material("wood", Color(0.92, 0.85, 0.75), 0.45)
	var pier_mat := MaterialLibrary.get_triplanar_material("concrete", Color(0.84, 0.82, 0.78), 0.38)
	var rail_mat := MaterialLibrary.get_triplanar_material("wood", Color(0.70, 0.62, 0.52), 0.65)
	var sb_mat := MaterialLibrary.get_triplanar_material("sandbag", Color(0.56, 0.48, 0.34), 1.85)
	for br in bridges:
		var bp: Vector2 = br["pos"]
		var bdir: Vector2 = br["dir"]
		var hw: float = float(br["half_w"])
		var hl: float = float(br["half_l"])
		var w := hw * 2.0
		var l := hl * 2.0
		var holder := Node3D.new()
		holder.position = Vector3(bp.x, water_y + 0.75, bp.y)
		holder.rotation.y = atan2(-bdir.x, -bdir.y)
		add_child(holder)

		if _terrain_ref != null and not bool(br["damaged"]):
			_terrain_ref.add_deck(bp, bdir, hl, hw, water_y + 0.87)

		# Plank deck + raised timber wheel runners
		var deck := MeshInstance3D.new()
		var dbm := BoxMesh.new()
		dbm.size = Vector3(w, 0.24, l)
		deck.mesh = dbm
		deck.material_override = deck_mat
		holder.add_child(deck)
		for rx in [-w * 0.24, w * 0.24]:
			var rn := MeshInstance3D.new()
			var rbm := BoxMesh.new()
			rbm.size = Vector3(w * 0.24, 0.06, l + 0.3)
			rn.mesh = rbm
			rn.material_override = rail_mat
			rn.position = Vector3(rx, 0.14, 0.0)
			holder.add_child(rn)

		# Approach ramps + stone abutments
		for end_s in [-1.0, 1.0]:
			var ramp := MeshInstance3D.new()
			var rmp := BoxMesh.new()
			rmp.size = Vector3(w, 0.24, 3.6)
			ramp.mesh = rmp
			ramp.material_override = deck_mat
			ramp.position = Vector3(0.0, -0.20, float(end_s) * (hl + 1.6))
			ramp.rotation.x = float(end_s) * 0.13
			holder.add_child(ramp)
			var abut := MeshInstance3D.new()
			var abm := BoxMesh.new()
			abm.size = Vector3(w + 0.8, 2.6, 2.2)
			abut.mesh = abm
			abut.material_override = pier_mat
			abut.position = Vector3(0.0, -1.45, float(end_s) * (hl + 0.6))
			holder.add_child(abut)

		# Open post-and-rail wooden parapet
		var n_posts := maxi(4, int(roundf(l / 2.6)) + 1)
		for sx in [-hw + 0.16, hw - 0.16]:
			var curb := MeshInstance3D.new()
			var cbm := BoxMesh.new()
			cbm.size = Vector3(0.22, 0.20, l + 0.4)
			curb.mesh = cbm
			curb.material_override = rail_mat
			curb.position = Vector3(sx, 0.20, 0.0)
			holder.add_child(curb)
			for ry in [0.56, 0.94]:
				var hr := MeshInstance3D.new()
				var hbm := BoxMesh.new()
				hbm.size = Vector3(0.14, 0.12, l + 0.4)
				hr.mesh = hbm
				hr.material_override = rail_mat
				hr.position = Vector3(sx, ry, 0.0)
				holder.add_child(hr)
			for ip in range(n_posts):
				var pz := lerpf(-hl * 0.96, hl * 0.96, float(ip) / float(maxi(1, n_posts - 1)))
				var post := MeshInstance3D.new()
				var pbm2 := BoxMesh.new()
				pbm2.size = Vector3(0.18, 1.02, 0.18)
				post.mesh = pbm2
				post.material_override = rail_mat
				post.position = Vector3(sx, 0.50, pz)
				holder.add_child(post)

		# Support piers resting in riverbed
		for pz in [-hl * 0.55, 0.0, hl * 0.55]:
			for px in [-hw * 0.72, hw * 0.72]:
				var pier := MeshInstance3D.new()
				var pbm := BoxMesh.new()
				pbm.size = Vector3(0.72, 3.0, 0.72)
				pier.mesh = pbm
				pier.material_override = pier_mat
				pier.position = Vector3(px, -1.65, pz)
				holder.add_child(pier)

		# Pillowy stacked burlap sandbag emplacements flanking both bridgeheads (Menu Print 3 style!)
		var bag_mesh := _make_pillow_sandbag_mesh()
		for end_s in [-1.0, 1.0]:
			for side_s in [-1.0, 1.0]:
				var sb_pos := Vector3(float(side_s) * (hw + 2.8), -0.25, float(end_s) * (hl + 4.8))
				for layer in range(3):
					var n_bags := 4 if layer < 2 else 3
					for bi in range(n_bags):
						var bag := MeshInstance3D.new()
						bag.mesh = bag_mesh
						bag.material_override = sb_mat
						var bx := (float(bi) - float(n_bags - 1) * 0.5) * 0.72 + (0.18 if layer == 1 else 0.0)
						bag.position = sb_pos + Vector3(bx, float(layer) * 0.16, 0.0)
						bag.rotation.y = float(side_s) * 0.22
						holder.add_child(bag)

	# 3. Shallow rocky ford markers (light gravel bed visible beneath shallow water)
	var ford_mat := MaterialLibrary.get_triplanar_material("ruin_stucco", Color(0.72, 0.68, 0.58), 0.75)
	for fd in fords:
		var fp: Vector2 = fd["pos"]
		var fr: float = float(fd["radius"])
		var fmi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = fr * 0.78
		cm.bottom_radius = fr * 0.85
		cm.height = 0.12
		cm.radial_segments = 14
		fmi.mesh = cm
		fmi.material_override = ford_mat
		fmi.position = Vector3(fp.x, water_y - 0.22, fp.y)
		fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(fmi)


func _make_pillow_sandbag_mesh() -> ArrayMesh:
	var cap := CapsuleMesh.new()
	cap.radius = 0.18
	cap.height = 0.76
	cap.radial_segments = 8
	cap.rings = 3
	var arr := cap.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in range(verts.size()):
		var v := verts[i]
		var along := -v.y
		var bulge := 1.0 + 0.14 * cos(clampf(along / 0.38, -1.0, 1.0) * PI * 0.5)
		verts[i] = Vector3(along, v.x * 0.60 * bulge, v.z * 1.12 * bulge)
	arr[Mesh.ARRAY_VERTEX] = verts
	var st := SurfaceTool.new()
	st.create_from_arrays(arr)
	st.generate_normals()
	return st.commit()


## Blocks deep water in NavGrid (leaving bridges & fords passable as tactical choke points!).
func apply_nav_blocking(grid, vgrid = null) -> void:
	if hydrology != null and grid != null:
		# Cell by cell, so the water closes right up to a bridge or ford and never over it.
		var done := {}
		var one := Vector3.ONE * float(grid.CELL) * 0.9
		for i in range(hydrology.river_nodes.size() - 1):
			var a: Vector2 = hydrology.river_nodes[i]["pos"]
			var b: Vector2 = hydrology.river_nodes[i + 1]["pos"]
			var w: float = maxf(float(hydrology.river_nodes[i]["width"]), float(hydrology.river_nodes[i + 1]["width"]))
			var reach := ceili((w * 0.5 + 4.0) / float(grid.CELL))
			var n := maxi(1, int(ceil(a.distance_to(b) / 2.5)))
			for k in range(n + 1):
				var p := a.lerp(b, float(k) / float(n))
				var mid: Vector2i = grid.world_to_cell(Vector3(p.x, 0.0, p.y))
				for dx in range(-reach, reach + 1):
					for dy in range(-reach, reach + 1):
						var c := mid + Vector2i(dx, dy)
						if done.has(c) or not grid.in_bounds(c):
							continue
						done[c] = true
						var at: Vector3 = grid.cell_to_world(c)
						var q := hydrology.query_point(at.x, at.z)
						if not bool(q["infantry_can_cross"]):
							grid.block_box(at, one)
						if not bool(q["tank_can_cross"]):
							grid.tank_block_box(at, one, 1)
							if vgrid != null:
								vgrid.block_box(at, one)
		return
	if points.size() < 2 or grid == null:
		return
	var done := {}
	var one := Vector3.ONE * float(grid.CELL) * 0.9
	var reach := ceili((half_width + 2.0) / float(grid.CELL))
	for i in range(points.size() - 1):
		var a := points[i]
		var b := points[i + 1]
		var n := maxi(1, int(ceil(a.distance_to(b) / 2.0)))
		for k in range(n + 1):
			var p := a.lerp(b, float(k) / float(n))
			var mid: Vector2i = grid.world_to_cell(Vector3(p.x, 0.0, p.y))
			for dx in range(-reach, reach + 1):
				for dy in range(-reach, reach + 1):
					var c := mid + Vector2i(dx, dy)
					if done.has(c) or not grid.in_bounds(c):
						continue
					done[c] = true
					var at: Vector3 = grid.cell_to_world(c)
					if water_state_at(at.x, at.z) == "deep":
						grid.block_box(at, one)
						if vgrid != null:
							vgrid.block_box(at, one)


func water_state_at(x: float, z: float) -> String:
	if hydrology != null:
		var q := hydrology.query_point(x, z)
		var cr: Dictionary = q["crossing"]
		if not cr.is_empty():
			return str(cr["kind"])
		if not bool(q["in_water"]):
			return "dry"
		return "ford" if float(q["depth"]) < 0.55 else "deep"
	if points.size() < 2:
		return "dry"
	var d := _dist_to_river(x, z)
	if d > half_width:
		return "dry"
	for br in bridges:
		if not bool(br["damaged"]):
			var bp: Vector2 = br["pos"]
			var rel := Vector2(x, z) - bp
			var bd: Vector2 = br["dir"]
			if absf(rel.dot(bd)) < float(br["half_l"]) + 3.6 and absf(rel.dot(bd.orthogonal())) < float(br["half_w"]) + 0.4:
				return "bridge"
	if _in_ford(x, z):
		return "ford"
	return "deep"


func _in_ford(x: float, z: float) -> bool:
	var pt := Vector2(x, z)
	for fd in fords:
		if pt.distance_to(fd["pos"] as Vector2) < float(fd["radius"]):
			return true
	return false


func _dist_to_river(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var best := 1e9
	for i in range(points.size() - 1):
		var a := points[i]
		var b := points[i + 1]
		var ab := b - a
		var l2 := ab.length_squared()
		var t := clampf((p - a).dot(ab) / maxf(0.001, l2), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


func _point_at_z(target_z: float) -> Vector2:
	for i in range(points.size() - 1):
		var a := points[i]
		var b := points[i + 1]
		if (a.y <= target_z and b.y >= target_z) or (b.y <= target_z and a.y >= target_z):
			var t := clampf((target_z - a.y) / maxf(0.001, b.y - a.y), 0.0, 1.0)
			return a.lerp(b, t)
	return points[points.size() / 2]


func _tangent_at_z(target_z: float) -> Vector2:
	for i in range(points.size() - 1):
		var a := points[i]
		var b := points[i + 1]
		if (a.y <= target_z and b.y >= target_z) or (b.y <= target_z and a.y >= target_z):
			return (b - a).normalized()
	return Vector2(0, 1)


## Populates both riverbanks with GPU-instanced green reeds/cattails and wet river rocks (skipping bridges & fords).
func _build_bank_reeds_and_rocks() -> void:
	if points.size() < 2 or _terrain_ref == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 41897
	var reed_xfs: Array = []
	var reed_cols: Array = []
	var rock_xfs: Array = []
	var rock_cols: Array = []

	for i in range(points.size() - 1):
		var a := points[i]
		var b := points[i + 1]
		var seg_len := a.distance_to(b)
		if seg_len < 0.2:
			continue
		var tan := (b - a) / seg_len
		var perp := Vector2(-tan.y, tan.x)
		var steps := maxi(1, int(floor(seg_len / 2.2)))
		for s in range(steps):
			var p := a.lerp(b, (float(s) + rng.randf_range(0.15, 0.85)) / float(steps))
			# Skip near bridges or fords so crossings stay clean
			var near_cross := false
			for br in bridges:
				if p.distance_to(br["pos"] as Vector2) < float(br["half_w"]) + 5.5:
					near_cross = true; break
			if near_cross:
				continue
			for fd in fords:
				if p.distance_to(fd["pos"] as Vector2) < float(fd["radius"]) + 3.0:
					near_cross = true; break
			if near_cross:
				continue

			for side_v in [-1.0, 1.0]:
				var side: float = float(side_v)
				# Dense green reed clumps hugging the waterline & wet bank (Print 4 aesthetic)
				var n_reeds := rng.randi_range(3, 5)
				for _r in range(n_reeds):
					var off := half_width + rng.randf_range(-0.4, 2.4)
					var rp := p + perp * (side * off) + tan * rng.randf_range(-1.1, 1.1)
					var ry: float = _terrain_ref.height_at(rp.x, rp.y)
					if ry < water_y - 1.0 or ry > water_y + 5.0:
						continue
					var sc := rng.randf_range(1.15, 2.25)
					var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc * rng.randf_range(0.95, 1.55), sc)), Vector3(rp.x, maxf(ry, water_y - 0.12) - 0.06, rp.y))
					reed_xfs.append(xf)
					var g_tint := rng.randf_range(0.82, 1.24)
					reed_cols.append(Color(0.20 * g_tint, 0.42 * g_tint, 0.15 * g_tint))

				# Wet grey-brown river stones along the slope
				if rng.randf() < 0.72:
					var roff := half_width + rng.randf_range(-0.3, 2.2)
					var rkp := p + perp * (side * roff) + tan * rng.randf_range(-0.9, 0.9)
					var rky: float = _terrain_ref.height_at(rkp.x, rkp.y)
					if rky >= water_y - 0.9 and rky <= water_y + 5.0:
						var rsx := rng.randf_range(0.55, 1.35)
						var rsy := rng.randf_range(0.32, 0.78)
						var rsz := rng.randf_range(0.50, 1.25)
						var rxf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(rsx, rsy, rsz)), Vector3(rkp.x, maxf(rky, water_y - 0.10) - 0.10, rkp.y))
						rock_xfs.append(rxf)
						var st_v := rng.randf_range(0.34, 0.56)
						rock_cols.append(Color(st_v, st_v * 0.98, st_v * 0.94))

	# Generated maps get their reeds from Scenery (cards), not these plain blades.
	if not reed_xfs.is_empty() and _terrain_ref.layout.get("hydrology", null) == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for bi in range(7):
			var ang := float(bi) * (TAU / 7.0) + 0.18
			var dir := Vector3(cos(ang), 0.0, sin(ang))
			var lean := dir * 0.22
			var perp3 := Vector3(-dir.z, 0.0, dir.x) * 0.045
			var h := 0.92 + float(bi % 3) * 0.22
			var b0 := dir * 0.08 - perp3
			var b1 := dir * 0.08 + perp3
			var tip := dir * 0.08 + lean + Vector3(0.0, h, 0.0)
			st.set_normal(Vector3.UP); st.add_vertex(b0)
			st.set_normal(Vector3.UP); st.add_vertex(b1)
			st.set_normal(Vector3.UP); st.add_vertex(tip)
		var reed_mesh := st.commit()
		var rmat := StandardMaterial3D.new()
		rmat.vertex_color_use_as_albedo = true
		rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		rmat.roughness = 0.86
		var rmm := MultiMesh.new()
		rmm.transform_format = MultiMesh.TRANSFORM_3D
		rmm.use_colors = true
		rmm.mesh = reed_mesh
		rmm.instance_count = reed_xfs.size()
		for k in range(reed_xfs.size()):
			rmm.set_instance_transform(k, reed_xfs[k])
			rmm.set_instance_color(k, reed_cols[k])
		var rmi := MultiMeshInstance3D.new()
		rmi.name = "RiverBankReeds"
		rmi.multimesh = rmm
		rmi.material_override = rmat
		rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rmi.visibility_range_end = 220.0
		add_child(rmi)

	if not rock_xfs.is_empty():
		var rock_mesh := SphereMesh.new()
		rock_mesh.radius = 0.55
		rock_mesh.height = 0.72
		rock_mesh.radial_segments = 7
		rock_mesh.rings = 4
		var rkmat := StandardMaterial3D.new()
		rkmat.vertex_color_use_as_albedo = true
		rkmat.vertex_color_is_srgb = true
		rkmat.roughness = 0.82
		var rkmm := MultiMesh.new()
		rkmm.transform_format = MultiMesh.TRANSFORM_3D
		rkmm.use_colors = true
		rkmm.mesh = rock_mesh
		rkmm.instance_count = rock_xfs.size()
		for k in range(rock_xfs.size()):
			rkmm.set_instance_transform(k, rock_xfs[k])
			rkmm.set_instance_color(k, rock_cols[k])
		var rkmi := MultiMeshInstance3D.new()
		rkmi.name = "RiverBankRocks"
		rkmi.multimesh = rkmm
		rkmi.material_override = rkmat
		rkmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rkmi.visibility_range_end = 220.0
		add_child(rkmi)
