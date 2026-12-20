class_name WaterBody
extends Node3D
## Variable-width Eastern European river & tributary water renderer + modular bridges,
## rocky fords, and GPU-instanced shoreline details (reeds, river rocks, driftwood).
## Water aesthetic: cold, muddy, subdued Eastern European river — ZERO tropical blue!

const EASTERN_WATER_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;

uniform vec3 shallow_col : source_color = vec3(0.24, 0.36, 0.34); // crisp translucent shallows
uniform vec3 deep_col    : source_color = vec3(0.08, 0.24, 0.32); // cold slate-teal Eastern European river
uniform vec3 sky_refl    : source_color = vec3(0.68, 0.78, 0.86); // crisp sky Fresnel reflection
uniform vec3 mud_foam    : source_color = vec3(0.74, 0.78, 0.80); // subtle shoreline glint/froth
uniform float flow_speed = 0.48;

varying vec3 v_wpos;

float h21e(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}
float vne(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21e(i), h21e(i + vec2(1.0, 0.0)), f.x),
	           mix(h21e(i + vec2(0.0, 1.0)), h21e(i + vec2(1.0, 1.0)), f.x), f.y);
}
// Smooth C-infinity multi-directional Gerstner/sine wave sum (ZERO value-noise grid creases!)
vec3 water_normal(vec2 p, float t) {
	float dx = 0.0;
	float dz = 0.0;
	// 6 incommensurate rotated wave directions for organic liquid ripples
	vec2 d1 = vec2( 0.86,  0.51); float ph1 = dot(p, d1) * 1.15 - t * flow_speed * 2.2; float c1 = cos(ph1) * 0.055; dx += d1.x * c1; dz += d1.y * c1;
	vec2 d2 = vec2(-0.42,  0.91); float ph2 = dot(p, d2) * 1.85 - t * flow_speed * 2.9; float c2 = cos(ph2) * 0.042; dx += d2.x * c2; dz += d2.y * c2;
	vec2 d3 = vec2( 0.31, -0.95); float ph3 = dot(p, d3) * 2.75 + t * flow_speed * 2.1; float c3 = cos(ph3) * 0.032; dx += d3.x * c3; dz += d3.y * c3;
	vec2 d4 = vec2(-0.93, -0.36); float ph4 = dot(p, d4) * 4.10 - t * flow_speed * 3.4; float c4 = cos(ph4) * 0.024; dx += d4.x * c4; dz += d4.y * c4;
	vec2 d5 = vec2( 0.64, -0.77); float ph5 = dot(p, d5) * 6.30 + t * flow_speed * 4.2; float c5 = cos(ph5) * 0.016; dx += d5.x * c5; dz += d5.y * c5;
	vec2 d6 = vec2(-0.18,  0.98); float ph6 = dot(p, d6) * 9.10 - t * flow_speed * 5.0; float c6 = cos(ph6) * 0.011; dx += d6.x * c6; dz += d6.y * c6;
	return normalize(vec3(-dx, 1.0, -dz));
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float bank_t = 1.0 - abs(UV.x * 2.0 - 1.0);
	float shore_noise = (sin(v_wpos.x * 0.45 + v_wpos.z * 0.32) * 0.5 + 0.5) * 0.07;
	float depth_k = smoothstep(0.04, 0.52, bank_t + shore_noise);

	// Smooth C-infinity liquid surface normal (zero grid lines!)
	vec3 w_norm = water_normal(v_wpos.xz, TIME);
	NORMAL = normalize((VIEW_MATRIX * vec4(w_norm, 0.0)).xyz);

	// Fresnel reflection of crisp autumn sky + subtle wave crest sparkle
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.6);
	float crest = clamp((w_norm.x + w_norm.z) * 2.2 + 0.5, 0.0, 1.0);
	float shore_silt = smoothstep(0.18, 0.02, bank_t) * smoothstep(0.35, 0.80, crest);

	vec3 col = mix(shallow_col, deep_col, depth_k);
	col = mix(col, sky_refl, clamp(fresnel * 0.58, 0.0, 0.65));
	col = mix(col, mud_foam, shore_silt * 0.36);
	col += vec3(0.06, 0.075, 0.085) * smoothstep(0.72, 0.96, crest);

	ALBEDO = col;
	float edge_fade = smoothstep(0.0, 0.14, bank_t + shore_noise * 0.5);
	ALPHA = clamp(edge_fade * mix(0.45, 0.94, depth_k) + shore_silt * 0.12, 0.0, 0.95);
	ROUGHNESS = mix(0.20, 0.07, depth_k);
	SPECULAR = 0.76;
	METALLIC = 0.10;
}
"""

const SHORE_ASSETS := {
	"reeds": "res://assets/models/modular/hydrology/reeds_cluster.glb",
	"river_rock": "res://assets/models/modular/hydrology/river_rock.glb",
	"driftwood": "res://assets/models/modular/hydrology/driftwood_log.glb",
}


func build(parent: Node3D, hydro: Hydrology, terrain) -> void:
	name = "WaterBody"
	parent.add_child(self)
	if hydro == null or hydro.river_nodes.size() < 2:
		return

	var sh := Shader.new()
	sh.code = EASTERN_WATER_SHADER
	var wmat := ShaderMaterial.new()
	wmat.shader = sh

	# 1. Variable-width main river surface mesh
	_build_ribbon(hydro.river_nodes, hydro.water_y, wmat, 1.4)

	# 2. Tributary stream surfaces
	for trib in hydro.tributaries:
		_build_ribbon(trib["nodes"], hydro.water_y - 0.04, wmat, 0.8)

	# 3. Modular Bridges & Shallow Rocky Fords
	_build_crossings(hydro, terrain)

	# 4. Context-aware GPU-instanced shoreline details (reeds, river rocks, driftwood)
	_build_shoreline_details(hydro, terrain)


func _build_ribbon(nodes: Array, wy: float, mat: Material, margin: float) -> void:
	if nodes.size() < 2:
		return
	# Compute smooth continuous perpendiculars per node (eliminates kinks & diagonal quad seams!)
	var perps: Array = []
	for i in range(nodes.size()):
		var p_prev: Vector2 = nodes[maxi(0, i - 1)]["pos"]
		var p_next: Vector2 = nodes[mini(nodes.size() - 1, i + 1)]["pos"]
		var tan := (p_next - p_prev).normalized()
		if tan.length_squared() < 0.001:
			tan = Vector2(0.0, 1.0)
		perps.append(Vector2(-tan.y, tan.x))

	const U_STEPS := 8
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var v_acc := 0.0
	for i in range(nodes.size() - 1):
		var a: Vector2 = nodes[i]["pos"]
		var b: Vector2 = nodes[i + 1]["pos"]
		var slen := a.distance_to(b)
		if slen < 0.1:
			continue
		var pa: Vector2 = perps[i]
		var pb: Vector2 = perps[i + 1]
		var wa := float(nodes[i]["width"]) * 0.5 + margin
		var wb := float(nodes[i + 1]["width"]) * 0.5 + margin
		var v_steps := maxi(1, int(ceilf(slen / 4.0)))
		for iv in range(v_steps):
			var tv0 := float(iv) / float(v_steps)
			var tv1 := float(iv + 1) / float(v_steps)
			var c0 := a.lerp(b, tv0)
			var c1 := a.lerp(b, tv1)
			var pr0 := pa.lerp(pb, tv0).normalized()
			var pr1 := pa.lerp(pb, tv1).normalized()
			var w0 := lerpf(wa, wb, tv0)
			var w1 := lerpf(wa, wb, tv1)
			var vv0 := (v_acc + slen * tv0) * 0.08
			var vv1 := (v_acc + slen * tv1) * 0.08
			for iu in range(U_STEPS):
				var u0 := float(iu) / float(U_STEPS)
				var u1 := float(iu + 1) / float(U_STEPS)
				var s0 := u0 * 2.0 - 1.0
				var s1 := u1 * 2.0 - 1.0
				var q0 := Vector3(c0.x + pr0.x * w0 * s0, wy, c0.y + pr0.y * w0 * s0)
				var q1 := Vector3(c0.x + pr0.x * w0 * s1, wy, c0.y + pr0.y * w0 * s1)
				var q2 := Vector3(c1.x + pr1.x * w1 * s1, wy, c1.y + pr1.y * w1 * s1)
				var q3 := Vector3(c1.x + pr1.x * w1 * s0, wy, c1.y + pr1.y * w1 * s0)
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(u0, vv0)); st.add_vertex(q0)
				st.set_uv(Vector2(u1, vv0)); st.add_vertex(q1)
				st.set_uv(Vector2(u1, vv1)); st.add_vertex(q2)
				st.set_uv(Vector2(u0, vv0)); st.add_vertex(q0)
				st.set_uv(Vector2(u1, vv1)); st.add_vertex(q2)
				st.set_uv(Vector2(u0, vv1)); st.add_vertex(q3)
		v_acc += slen
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _make_namaqualand_mat(base_name: String, tint: Color, tri_scale: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * tri_scale
	m.roughness = 0.90
	const NAMA := "res://assets/textures/namaqualand/"
	if ResourceLoader.exists(NAMA + base_name + "_albedo.jpg"):
		m.albedo_texture = load(NAMA + base_name + "_albedo.jpg")
	if ResourceLoader.exists(NAMA + base_name + "_normal.jpg"):
		m.normal_enabled = true
		m.normal_texture = load(NAMA + base_name + "_normal.jpg")
		m.normal_scale = 1.25
	if ResourceLoader.exists(NAMA + base_name + "_roughness.jpg"):
		m.roughness_texture = load(NAMA + base_name + "_roughness.jpg")
	return m


func _make_arch_pbr_mat(base_name: String, tint: Color, tri_scale: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * tri_scale
	m.roughness = 0.88
	const ARCH := "res://assets/textures/architecture/"
	if ResourceLoader.exists(ARCH + base_name + "_albedo.jpg"):
		m.albedo_texture = load(ARCH + base_name + "_albedo.jpg")
	if ResourceLoader.exists(ARCH + base_name + "_normal.jpg"):
		m.normal_enabled = true
		m.normal_texture = load(ARCH + base_name + "_normal.jpg")
		m.normal_scale = 1.15
	if ResourceLoader.exists(ARCH + base_name + "_roughness.jpg"):
		m.roughness_texture = load(ARCH + base_name + "_roughness.jpg")
	return m


func _build_crossings(hydro: Hydrology, terrain) -> void:
	var deck_mat := _make_arch_pbr_mat("wood_planks_hq", Color(0.95, 0.88, 0.78), 0.42)
	var stone_mat := _make_namaqualand_mat("rock_face", Color(0.92, 0.90, 0.86), 0.38)
	var rail_mat := _make_arch_pbr_mat("wood_planks_hq", Color(0.76, 0.68, 0.58), 0.65)
	var ford_mat := _make_namaqualand_mat("sandy_gravel_02", Color(0.88, 0.85, 0.78), 0.42)

	for cr in hydro.crossings:
		var cp: Vector2 = cr["pos"]
		var cdir: Vector2 = cr["dir"]
		var w: float = float(cr["width"])
		var l: float = float(cr["length"])
		if str(cr["kind"]) == "bridge":
			var variant: String = str(cr.get("variant", "rural_wooden_bridge"))
			var holder := Node3D.new()
			holder.name = "Bridge_" + variant
			var deck_y := hydro.water_y + (0.95 if variant == "large_road_bridge" else 0.72)
			holder.position = Vector3(cp.x, deck_y, cp.y)
			holder.rotation.y = atan2(-cdir.x, -cdir.y)
			add_child(holder)

			# 1. Main weathered timber plank deck (NEVER rough cliff rock!)
			var deck := MeshInstance3D.new()
			var dbm := BoxMesh.new()
			dbm.size = Vector3(w, 0.24, l)
			deck.mesh = dbm
			deck.material_override = deck_mat
			holder.add_child(deck)

			# 2. Raised longitudinal timber wheel-runner planks (distinct tactical bridge tracks)
			for rx in [-w * 0.24, w * 0.24]:
				var runner := MeshInstance3D.new()
				var rnm := BoxMesh.new()
				rnm.size = Vector3(w * 0.26, 0.06, l + 0.4)
				runner.mesh = rnm
				runner.material_override = rail_mat
				runner.position = Vector3(rx, 0.14, 0.0)
				holder.add_child(runner)

			# 3. Structural longitudinal steel/timber stringer beams beneath the deck
			for bx in [-w * 0.40, 0.0, w * 0.40]:
				var beam := MeshInstance3D.new()
				var bbm := BoxMesh.new()
				bbm.size = Vector3(0.32, 0.46, l + 1.2)
				beam.mesh = bbm
				beam.material_override = rail_mat
				beam.position = Vector3(bx, -0.34, 0.0)
				holder.add_child(beam)

			# 4. Approach ramps + stone abutments smoothly meeting both riverbanks
			for end_s in [-1.0, 1.0]:
				var ramp := MeshInstance3D.new()
				var rbm := BoxMesh.new()
				rbm.size = Vector3(w, 0.24, 3.8)
				ramp.mesh = rbm
				ramp.material_override = deck_mat
				ramp.position = Vector3(0.0, -0.20, float(end_s) * (l * 0.5 + 1.7))
				ramp.rotation.x = float(end_s) * 0.13
				holder.add_child(ramp)

				var abut := MeshInstance3D.new()
				var abm := BoxMesh.new()
				abm.size = Vector3(w + 0.8, 2.6, 2.2)
				abut.mesh = abm
				abut.material_override = stone_mat
				abut.position = Vector3(0.0, -1.45, float(end_s) * (l * 0.5 + 0.6))
				holder.add_child(abut)

			# 5. Open post-and-rail wooden parapet (curb + vertical posts + mid-rail + top handrail)
			var n_posts := maxi(4, int(roundf(l / 2.6)) + 1)
			for sx in [-w * 0.5 + 0.16, w * 0.5 - 0.16]:
				# Wheel-guard curb
				var curb := MeshInstance3D.new()
				var cbm := BoxMesh.new()
				cbm.size = Vector3(0.24, 0.22, l + 0.6)
				curb.mesh = cbm
				curb.material_override = rail_mat
				curb.position = Vector3(sx, 0.22, 0.0)
				holder.add_child(curb)
				# Top handrail & mid-rail
				for ry in [0.58, 0.96]:
					var hrail := MeshInstance3D.new()
					var hbm := BoxMesh.new()
					hbm.size = Vector3(0.14, 0.12, l + 0.4)
					hrail.mesh = hbm
					hrail.material_override = rail_mat
					hrail.position = Vector3(sx, ry, 0.0)
					holder.add_child(hrail)
				# Vertical timber posts
				for ip in range(n_posts):
					var pz := lerpf(-l * 0.48, l * 0.48, float(ip) / float(maxi(1, n_posts - 1)))
					var post := MeshInstance3D.new()
					var pbm2 := BoxMesh.new()
					pbm2.size = Vector3(0.18, 1.05, 0.18)
					post.mesh = pbm2
					post.material_override = rail_mat
					post.position = Vector3(sx, 0.52, pz)
					holder.add_child(post)

			# 6. Heavy stone/timber support piers anchored into riverbed
			var pier_span := maxf(4.5, l * 0.30)
			for pz in [-pier_span, 0.0, pier_span]:
				var cap := MeshInstance3D.new()
				var cap_bm := BoxMesh.new()
				cap_bm.size = Vector3(w + 0.3, 0.36, 0.72)
				cap.mesh = cap_bm
				cap.material_override = stone_mat
				cap.position = Vector3(0.0, -0.68, pz)
				holder.add_child(cap)
				for px in [-w * 0.36, w * 0.36]:
					var pier := MeshInstance3D.new()
					var pbm := BoxMesh.new()
					pbm.size = Vector3(0.78, 3.2, 0.78)
					pier.mesh = pbm
					pier.material_override = stone_mat
					pier.position = Vector3(px, -2.15, pz)
					holder.add_child(pier)
		else:
			# Rocky Ford: submerged gravel roadbed + bank approach gravel strips
			var fmi := MeshInstance3D.new()
			fmi.name = "RockyFord"
			var fbm := BoxMesh.new()
			fbm.size = Vector3(w, 0.16, l)
			fmi.mesh = fbm
			fmi.material_override = ford_mat
			fmi.position = Vector3(cp.x, hydro.water_y - 0.26, cp.y)
			fmi.rotation.y = atan2(-cdir.x, -cdir.y)
			fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(fmi)


func _build_shoreline_details(hydro: Hydrology, terrain) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hydro.seed_val ^ 0x9931
	var reed_xfs: Array = []
	var rock_xfs: Array = []
	var drift_xfs: Array = []

	for i in range(hydro.river_nodes.size() - 1):
		var nd: Dictionary = hydro.river_nodes[i]
		var p: Vector2 = nd["pos"]
		var hw: float = float(nd["width"]) * 0.5
		var tan: Vector2 = nd["tangent"]
		var perp := Vector2(-tan.y, tan.x)
		for side_v in [-1.0, 1.0]:
			var side: float = float(side_v)
			var btype: int = int(nd["bank_l_type"]) if side < 0.0 else int(nd["bank_r_type"])
			# Skip crossings so reeds/rocks never block bridges or fords
			var edge_p := p + perp * (side * (hw + rng.randf_range(0.4, 2.8)))
			var q := hydro.query_point(edge_p.x, edge_p.y)
			if not (q["crossing"] as Dictionary).is_empty():
				continue
			var gy: float = terrain.height_at(edge_p.x, edge_p.y)
			if btype == Hydrology.BankType.REED_MARSH or btype == Hydrology.BankType.GRASSY:
				for _r in range(3):
					var rp := edge_p + Vector2(rng.randf_range(-2.5, 2.5), rng.randf_range(-2.5, 2.5))
					var ry: float = terrain.height_at(rp.x, rp.y)
					var s := rng.randf_range(0.75, 1.35)
					reed_xfs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.85, 1.25), s)), Vector3(rp.x, ry - 0.05, rp.y)))
			elif btype == Hydrology.BankType.ROCKY or rng.randf() < 0.30:
				var s2 := rng.randf_range(0.55, 1.25)
				rock_xfs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s2, s2 * 0.75, s2)), Vector3(edge_p.x, gy - 0.04, edge_p.y)))
			if rng.randf() < 0.22:
				var s3 := rng.randf_range(0.75, 1.15)
				drift_xfs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s3), Vector3(edge_p.x, gy + 0.02, edge_p.y)))

	# Populate islands with reeds & rocks too
	for isl in hydro.islands:
		var ip: Vector2 = isl["pos"]
		for _k in range(5):
			var rp := ip + Vector2(rng.randf_range(-4.0, 4.0), rng.randf_range(-4.0, 4.0))
			var ry: float = terrain.height_at(rp.x, rp.y)
			if ry > hydro.water_y - 0.15:
				var s := rng.randf_range(0.8, 1.3)
				reed_xfs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(rp.x, ry - 0.04, rp.y)))

	_spawn_shore_mm("ShoreReeds", SHORE_ASSETS["reeds"], reed_xfs, false, 155.0)
	_spawn_shore_mm("ShoreRocks", SHORE_ASSETS["river_rock"], rock_xfs, false, 165.0)
	_spawn_shore_mm("ShoreDriftwood", SHORE_ASSETS["driftwood"], drift_xfs, false, 145.0)


func _spawn_shore_mm(node_name: String, glb_path: String, xforms: Array, shadows: bool, vis_end: float) -> void:
	if xforms.is_empty() or not ResourceLoader.exists(glb_path):
		return
	var ps := load(glb_path) as PackedScene
	if ps == null:
		return
	var inst := ps.instantiate()
	var mesh: Mesh = null
	var stack: Array = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			mesh = (n as MeshInstance3D).mesh
			break
		for c in n.get_children():
			stack.append(c)
	inst.free()
	if mesh == null:
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
	var mi := MultiMeshInstance3D.new()
	mi.name = node_name
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = vis_end
	add_child(mi)
