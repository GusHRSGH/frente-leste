class_name WaterBody
extends Node3D
## Variable-width Eastern European river & tributary water renderer + modular bridges,
## rocky fords, and GPU-instanced shoreline details (reeds, river rocks, driftwood).
## Water aesthetic: cold, muddy, subdued Eastern European river — ZERO tropical blue!

const EASTERN_WATER_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;
// A slow lowland river: brown where the bed shows through, dark green-brown where it does not, and the
// sky only where one looks along it. How deep it is comes from the picture itself (depth texture).
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap, repeat_disable;
uniform vec3 silt : source_color = vec3(0.25, 0.205, 0.135);
uniform vec3 deep : source_color = vec3(0.105, 0.115, 0.075);
uniform float flow_speed = 0.35;
uniform float winter_ice = 0.0;
uniform sampler2D wake_tex : filter_linear, repeat_disable, hint_default_black;  // scripts/fx/water_waves.gd
uniform vec4 wake = vec4(0.0, 0.0, 64.0, 0.0);  // middle, metres across, how much of it
varying vec3 at;
varying vec3 level;  // straight up, as seen from the camera

float h(vec2 p) {
	uvec2 q = uvec2(ivec2(p) + 32768) * uvec2(1597334673u, 3812015801u);
	return float((q.x ^ q.y) * 1597334673u) / 4294967295.0;
}
float n(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(h(i), h(i + vec2(1.0, 0.0)), f.x), mix(h(i + vec2(0.0, 1.0)), h(i + vec2(1.0, 1.0)), f.x), f.y);
}
// Small broken water where it has been stirred: short, sharp crests, never a smooth swell.
float chop(vec2 p) {
	float t = TIME;
	p += vec2(n(p * 0.9 + t * 0.4), n(p * 0.9 + 31.0 - t * 0.4)) * 0.9;
	return n(p * 4.0 + vec2(t * 1.4, -t * 1.1)) * 0.55 + n(p * 9.0 + vec2(-t * 2.1, -t * 1.7) + 11.0) * 0.30 + n(p * 19.0 + vec2(t * 2.6, t * 2.2) + 5.0) * 0.15;
}
float waves(vec2 u) {
	float t = TIME * flow_speed;
	float s = n(u * vec2(0.9, 0.35) + vec2(0.0, -t * 0.8)) * 0.55;
	s += n(u * vec2(2.3, 1.1) + vec2(t * 0.3, -t * 1.7) + 7.0) * 0.28;
	s += n(u * vec2(5.3, 3.1) + vec2(-t * 0.5, -t * 2.6) + 23.0) * 0.12;
	return s;
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// along the river: UV.y runs with the current
	vec2 u = vec2((UV.x - 0.5) * 22.0, UV.y * 12.5);
	float far = length(VERTEX);
	float e = 0.09 + far * 0.002;
	float w = waves(u);
	vec2 g = vec2(waves(u + vec2(e, 0.0)) - w, waves(u + vec2(0.0, e)) - w) / e;
	g *= 0.16 / (1.0 + far * 0.012);
	vec3 stirred = vec3(0.0);  // height, foam, mud
	vec2 q = (at.xz - wake.xy) / wake.z + 0.5;
	if (wake.w > 0.0 && all(greaterThan(q, vec2(0.01))) && all(lessThan(q, vec2(0.99)))) {
		float t = 1.0 / 512.0;
		stirred = texture(wake_tex, q).rba * wake.w;
		g += vec2(texture(wake_tex, q + vec2(t, 0.0)).r - texture(wake_tex, q - vec2(t, 0.0)).r, texture(wake_tex, q + vec2(0.0, t)).r - texture(wake_tex, q - vec2(0.0, t)).r) * wake.w * 3.4;
		g /= 1.0 + 1.6 * length(g);  // a steep wave must not flash like a mirror
		float rough = smoothstep(0.01, 0.35, stirred.y + stirred.z * 0.45 + abs(stirred.x) * 3.0) / (1.0 + far * 0.02);
		if (rough > 0.01) {
			float c0 = chop(at.xz);
			g += vec2(chop(at.xz + vec2(0.04, 0.0)) - c0, chop(at.xz + vec2(0.0, 0.04)) - c0) / 0.04 * 0.085 * rough;
		}
	}
	vec4 p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	float through = max(0.0, -p.z / p.w + VERTEX.z);
	vec3 up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	float down = through * clamp(dot(up, VIEW), 0.15, 1.0);  // metres of water straight down
	float k = smoothstep(0.05, 1.1, down);
	float patchy = n(at.xz * 0.11) * 0.6 + n(at.xz * 0.37 + 9.0) * 0.4;
	vec3 c = mix(silt, deep, k) * (0.8 + 0.4 * patchy);
	// Wet dark silt shoreline + breathing river foam band + subtle current sheen
	float lap = down + (w - 0.45) * 0.12;
	float edge = smoothstep(0.12, 0.025, lap) * smoothstep(0.0, 0.022, down);
	float wet_band = smoothstep(0.32, 0.04, down);
	float streak = smoothstep(0.42, 0.96, n(vec2(u.x * 1.4 + n(u * 0.42) * 1.5, u.y * 0.32 - TIME * flow_speed * 0.34))) * smoothstep(0.28, 0.88, n(u * 1.8 - vec2(0.0, TIME * flow_speed)));
	// Darken shallow wet silt margin so water meets muddy bank organically (no pale flat edge)
	c = mix(c, c * vec3(0.62, 0.58, 0.50), wet_band * 0.52);
	// Soft natural reed-water froth along lapping waterline & drifting current foam streaks
	c = mix(c, vec3(0.66, 0.64, 0.56), clamp(edge * 0.16 * patchy + streak * 0.05 * k, 0.0, 0.82));
	c = mix(c, silt * 0.72, clamp(stirred.z * (0.35 + 0.9 * n(at.xz * 1.7)), 0.0, 0.5));  // mud off the bed
	float lace = chop(at.xz * 1.5 + 5.0);  // foam in threads, not an even wash
	float foam = smoothstep(0.16, 0.60, stirred.y * smoothstep(0.42, 0.72, lace) * 1.5);
	c = mix(c, vec3(0.30, 0.30, 0.265), foam * 0.6);
	// Gentle Fresnel cool sky reflection along glancing viewing angles
	float fresnel = pow(1.0 - clamp(dot(up, VIEW), 0.0, 1.0), 3.2);
	c = mix(c, vec3(0.36, 0.42, 0.46), fresnel * 0.28 * k);
	level = up;
	// What makes a ripple show is the sky it mirrors: each slope that leans away from the eye picks up more of it
	vec3 facet = normalize((VIEW_MATRIX * vec4(normalize(vec3(-g.x, 1.0, -g.y)), 0.0)).xyz);
	float lean = pow(1.0 - clamp(dot(facet, VIEW), 0.0, 1.0), 2.2) - pow(1.0 - clamp(dot(up, VIEW), 0.0, 1.0), 2.2);
	float stir = clamp(abs(stirred.x) * 14.0 + stirred.y * 2.0 + stirred.z, 0.0, 1.0);
	c = mix(c, vec3(0.34, 0.39, 0.42), clamp(lean * 0.75, 0.0, 0.5) * stir);
	c *= 1.0 + clamp(lean, -0.35, 0.0) * 0.9 * stir;
	if (winter_ice > 0.5) {
		// Bleak frozen Eastern Front winter river: dark glacial slate-black water center, frosted cracked ice shelves & drifted snow along banks (ZERO pastel cyan!)
		float bank_edge = abs(UV.x * 2.0 - 1.0);
		float ice_n = n(at.xz * 0.22) * 0.55 + n(at.xz * 0.72 + vec2(4.1, 7.3)) * 0.45;
		float ice_shelf = smoothstep(0.30, 0.78, bank_edge + (ice_n - 0.5) * 0.36);
		float crack_v = abs(n(at.xz * 1.45 + vec2(n(at.xz * 0.45) * 2.2, 3.1)) - 0.5);
		float crack = (1.0 - smoothstep(0.015, 0.065, crack_v)) * ice_shelf;
		vec3 dark_icy_water = mix(vec3(0.032, 0.044, 0.056), vec3(0.068, 0.088, 0.108), fresnel * 0.65 + patchy * 0.25);
		vec3 frosted_ice = mix(vec3(0.26, 0.32, 0.39), vec3(0.62, 0.67, 0.73), smoothstep(0.38, 0.85, bank_edge * 0.75 + ice_n * 0.45));
		frosted_ice = mix(frosted_ice, vec3(0.14, 0.18, 0.23), crack * 0.62);
		ALBEDO = mix(dark_icy_water, frosted_ice, ice_shelf);
		ALPHA = clamp(smoothstep(0.0, 0.12, down) * mix(0.86, 0.98, ice_shelf) + ice_shelf * 0.45, 0.0, 0.98);
		ROUGHNESS = mix(0.14, 0.58, ice_shelf);
		SPECULAR = mix(0.55, 0.26, ice_shelf);
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(-g.x * (1.0 - ice_shelf * 0.85), 1.0, -g.y * (1.0 - ice_shelf * 0.85))), 0.0)).xyz);
	} else {
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(-g.x, 1.0, -g.y)), 0.0)).xyz);
		ALBEDO = c;
		ALPHA = clamp(smoothstep(0.0, 0.16, down) * mix(0.56, 0.97, k) + edge * 0.05 + (foam * 0.3 + stirred.z * 0.25) * smoothstep(0.0, 0.10, down), 0.0, 0.98);
		ROUGHNESS = mix(0.11, 0.45, max(edge, foam));
		SPECULAR = mix(0.55, 0.25, foam);
	}
}

// Water has no shaded side: the sun lights the brown below evenly, only the glints follow the ripples.
void light() {
	DIFFUSE_LIGHT += clamp(dot(level, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	vec3 half_way = normalize(LIGHT + VIEW);
	float nh = clamp(dot(NORMAL, half_way), 0.0, 1.0);
	float a2 = max(ROUGHNESS * ROUGHNESS, 0.02);
	a2 *= a2;
	float d = a2 / max(PI * pow(nh * nh * (a2 - 1.0) + 1.0, 2.0), 1e-5);
	float f = 0.03 + 0.97 * pow(1.0 - clamp(dot(half_way, VIEW), 0.0, 1.0), 5.0);
	SPECULAR_LIGHT += min(d * f * 0.25, 3.0) * clamp(dot(level, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR * SPECULAR_AMOUNT;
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
	var is_win: bool = terrain != null and terrain.blueprint != null and str(terrain.blueprint.params.get("biome", "")).to_upper() == "WINTER"
	wmat.set_shader_parameter("winter_ice", 1.0 if is_win else 0.0)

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
			# Solid bridge deck + parapet colliders + terrain height deck so units walk ON TOP and bullets collide!
			var bbody := StaticBody3D.new()
			bbody.collision_layer = 1
			bbody.collision_mask = 0
			var dcs := CollisionShape3D.new()
			var dsh := BoxShape3D.new()
			dsh.size = Vector3(w, 0.28, l + 0.4)
			dcs.shape = dsh
			bbody.add_child(dcs)
			for sx in [-w * 0.5 + 0.16, w * 0.5 - 0.16]:
				var pcs := CollisionShape3D.new()
				var psh := BoxShape3D.new()
				psh.size = Vector3(0.24, 0.92, l + 0.4)
				pcs.shape = psh
				pcs.position = Vector3(sx, 0.50, 0.0)
				bbody.add_child(pcs)
			holder.add_child(bbody)
			if terrain != null and terrain.has_method("add_deck"):
				terrain.add_deck(cp, cdir.normalized(), l * 0.5 + 1.8, w * 0.5, deck_y + 0.14)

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
