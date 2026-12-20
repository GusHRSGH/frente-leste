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
					fords.append({"pos": cp, "radius": half_width + 3.0})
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
			if d > half_width + 6.5:
				continue
			var idx_i := iz * N + ix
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

	# 1. Animated water ribbon mesh following the river spline
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var v_accum := 0.0
	for i in range(points.size() - 1):
		var a := points[i]
		var b := points[i + 1]
		var seg := b - a
		var slen := seg.length()
		if slen < 0.1:
			continue
		var perp := Vector2(-seg.y, seg.x).normalized() * (half_width + 1.1)
		var p0 := Vector3(a.x - perp.x, water_y, a.y - perp.y)
		var p1 := Vector3(a.x + perp.x, water_y, a.y + perp.y)
		var p2 := Vector3(b.x + perp.x, water_y, b.y + perp.y)
		var p3 := Vector3(b.x - perp.x, water_y, b.y - perp.y)
		var v0 := v_accum * 0.1
		var v1 := (v_accum + slen) * 0.1
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0, v0)); st.add_vertex(p0)
		st.set_uv(Vector2(1, v0)); st.add_vertex(p1)
		st.set_uv(Vector2(1, v1)); st.add_vertex(p2)
		st.set_uv(Vector2(0, v0)); st.add_vertex(p0)
		st.set_uv(Vector2(1, v1)); st.add_vertex(p2)
		st.set_uv(Vector2(0, v1)); st.add_vertex(p3)
		v_accum += slen

	var water_mi := MeshInstance3D.new()
	water_mi.mesh = st.commit()
	var sh := Shader.new()
	sh.code = WATER_SHADER
	var wmat := ShaderMaterial.new()
	wmat.shader = sh
	water_mi.material_override = wmat
	water_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water_mi)

	# 2. Timber/stone bridges aligned to road crossings (deck + piers + guardrails)
	var deck_mat := MaterialLibrary.get_triplanar_material("log_wood", Color(0.76, 0.70, 0.60), 0.55)
	var pier_mat := MaterialLibrary.get_triplanar_material("brick", Color(0.68, 0.65, 0.62), 0.55)
	var rail_mat := MaterialLibrary.get_triplanar_material("fence_wood", Color(0.72, 0.66, 0.56), 0.7)
	for br in bridges:
		var bp: Vector2 = br["pos"]
		var bdir: Vector2 = br["dir"]
		var hw: float = float(br["half_w"])
		var hl: float = float(br["half_l"])
		var holder := Node3D.new()
		holder.position = Vector3(bp.x, water_y + 0.65, bp.y)
		holder.rotation.y = atan2(-bdir.x, -bdir.y)
		add_child(holder)
		# Main bridge deck
		var deck := MeshInstance3D.new()
		var dbm := BoxMesh.new()
		dbm.size = Vector3(hw * 2.0, 0.28, hl * 2.0)
		deck.mesh = dbm
		deck.material_override = deck_mat
		holder.add_child(deck)
		# Guardrails on both sides
		for sx in [-hw + 0.14, hw - 0.14]:
			var rail := MeshInstance3D.new()
			var rbm := BoxMesh.new()
			rbm.size = Vector3(0.22, 0.72, hl * 2.0)
			rail.mesh = rbm
			rail.material_override = rail_mat
			rail.position = Vector3(sx, 0.45, 0.0)
			holder.add_child(rail)
		# Support piers resting in riverbed
		for pz in [-hl * 0.55, 0.0, hl * 0.55]:
			for px in [-hw * 0.72, hw * 0.72]:
				var pier := MeshInstance3D.new()
				var pbm := BoxMesh.new()
				pbm.size = Vector3(0.65, 2.6, 0.65)
				pier.mesh = pbm
				pier.material_override = pier_mat
				pier.position = Vector3(px, -1.35, pz)
				holder.add_child(pier)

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


## Blocks deep water in NavGrid (leaving bridges & fords passable as tactical choke points!).
func apply_nav_blocking(grid, vgrid = null) -> void:
	if hydrology != null and grid != null:
		# Differentiate INFANTRY vs TANKS/VEHICLES across variable-width river, steep banks, bridges & fords
		for i in range(hydrology.river_nodes.size() - 1):
			var a: Vector2 = hydrology.river_nodes[i]["pos"]
			var b: Vector2 = hydrology.river_nodes[i + 1]["pos"]
			var w: float = maxf(float(hydrology.river_nodes[i]["width"]), float(hydrology.river_nodes[i + 1]["width"]))
			var seg_len := a.distance_to(b)
			var n := maxi(1, int(ceil(seg_len / 2.5)))
			var perp := Vector2(-(b.y - a.y), b.x - a.x).normalized()
			for k in range(n + 1):
				var p := a.lerp(b, float(k) / float(n))
				var q := hydrology.query_point(p.x, p.y)
				if not bool(q["infantry_can_cross"]):
					grid.block_box(Vector3(p.x, water_y, p.y), Vector3(w * 0.72, 2.0, w * 0.72))
				if not bool(q["tank_can_cross"]):
					grid.tank_block_box(Vector3(p.x, water_y, p.y), Vector3(w * 0.85, 2.0, w * 0.85), 1)
					if vgrid != null:
						vgrid.block_box(Vector3(p.x, water_y, p.y), Vector3(w * 0.85, 2.0, w * 0.85))
				# Steep cut-banks block vehicles/tanks even outside water
				for side_v in [-1.0, 1.0]:
					var bp := p + perp * (float(side_v) * (w * 0.5 + 2.2))
					var bq := hydrology.query_point(bp.x, bp.y)
					if not bool(bq["tank_can_cross"]):
						grid.tank_block_box(Vector3(bp.x, water_y, bp.y), Vector3(3.0, 2.0, 3.0), 1)
		return
	if points.size() < 2 or grid == null:
		return
	var step := 2.0
	for i in range(points.size() - 1):
		var a := points[i]
		var b := points[i + 1]
		var slen := a.distance_to(b)
		var n := maxi(1, int(ceil(slen / step)))
		for k in range(n + 1):
			var p := a.lerp(b, float(k) / float(n))
			if water_state_at(p.x, p.y) == "deep":
				grid.block_box(Vector3(p.x, water_y, p.y), Vector3(half_width * 1.45, 2.0, half_width * 1.45))
				if vgrid != null:
					vgrid.block_box(Vector3(p.x, water_y, p.y), Vector3(half_width * 1.55, 2.0, half_width * 1.55))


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
			if Vector2(x, z).distance_to(bp) < float(br["half_w"]) + 2.2:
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
