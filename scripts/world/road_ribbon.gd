class_name RoadRibbon
extends Node3D
## Terrain-conforming 3D ribbon mesh for all RoadNetwork segments.
## Replaces blurry vertex-painted mud smears with crisp twin-track dirt/gravel roads
## featuring real Poly Haven CC0 albedo + normal maps, dark wheel ruts, dusty center crown,
## and organic noise-feathered alpha edges that melt seamlessly into the meadow.

const ROAD_RIBBON_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;

uniform sampler2D tex_dirt : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D nor_dirt : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_grass : source_color, filter_linear_mipmap, repeat_enable;

varying vec3 v_wpos;

float h21r(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}
float vnr(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21r(i), h21r(i + vec2(1.0, 0.0)), f.x),
	           mix(h21r(i + vec2(0.0, 1.0)), h21r(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float u = UV.x;           // 0..1 across road width
	float v = UV.y;           // meters along road
	float edge_d = 1.0 - abs(u * 2.0 - 1.0); // 0 at edge, 1 at center
	float n1 = vnr(v_wpos.xz * 0.65);
	float n2 = vnr(v_wpos.xz * 2.10);
	float edge_n = (n1 * 0.65 + n2 * 0.35 - 0.5) * 0.28;

	// Crisp feathered alpha border so road melts organically into grass
	float alpha = smoothstep(0.04, 0.34, edge_d + edge_n);
	if (alpha < 0.02) {
		discard;
	}

	vec2 uv_pbr = vec2(u * 1.35, v * 0.22);
	vec3 dirt = texture(tex_dirt, uv_pbr).rgb;
	vec3 ndirt = texture(nor_dirt, uv_pbr).rgb;
	vec3 grass = texture(tex_grass, v_wpos.xz * 0.24).rgb * vec3(0.75, 0.92, 0.58);

	// Authentic Eastern Front twin wheel tracks at u=0.28 and u=0.72 + grassy center crown
	float rut_l = exp(-pow((u - 0.30) / 0.11, 2.0));
	float rut_r = exp(-pow((u - 0.70) / 0.11, 2.0));
	float ruts = clamp(rut_l + rut_r, 0.0, 1.0);
	float center_crown = exp(-pow((u - 0.50) / 0.11, 2.0)) * (0.45 + 0.55 * n1);

	vec3 col = dirt * vec3(0.92, 0.84, 0.72);
	// Darken compacted muddy wheel ruts
	col = mix(col, col * vec3(0.58, 0.52, 0.45), ruts * 0.72);
	// Blend light olive grass strip down the center crown
	col = mix(col, grass * 0.82, center_crown * 0.48);
	// Subtle dusty shoulder
	col = mix(col * 0.88, col, smoothstep(0.10, 0.40, edge_d));

	ALBEDO = clamp(col, vec3(0.05), vec3(0.75));
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);  // up, whichever side of the strip shows
	NORMAL_MAP = ndirt;
	NORMAL_MAP_DEPTH = mix(0.85, 1.35, ruts);
	ROUGHNESS = mix(0.92, 0.74, ruts);
	SPECULAR = mix(0.14, 0.28, ruts);
	ALPHA = alpha;
}
"""


func build(parent: Node3D, terrain) -> void:
	name = "RoadRibbons"
	parent.add_child(self)
	if terrain == null or terrain.road_net == null:
		return
	var rnet = terrain.road_net
	if rnet.segments.is_empty():
		return

	var sh := Shader.new()
	sh.code = ROAD_RIBBON_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	const PBR := "res://assets/textures/pbr_cc0/"
	if ResourceLoader.exists(PBR + "dirt_road_albedo.jpg"):
		mat.set_shader_parameter("tex_dirt", load(PBR + "dirt_road_albedo.jpg"))
	if ResourceLoader.exists(PBR + "dirt_road_normal.jpg"):
		mat.set_shader_parameter("nor_dirt", load(PBR + "dirt_road_normal.jpg"))
	if ResourceLoader.exists(PBR + "grass_meadow_albedo.jpg"):
		mat.set_shader_parameter("tex_grass", load(PBR + "grass_meadow_albedo.jpg"))

	var hydro = terrain.layout.get("hydrology_v2", null)
	var hydro_old = terrain.layout.get("hydrology", null)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const U_STEPS := 4
	var v_off := 0.0

	for seg in rnet.segments:
		var a: Vector2 = seg["a"]
		var b: Vector2 = seg["b"]
		var slen := a.distance_to(b)
		if slen < 0.25:
			continue
		var dir := (b - a) / slen
		var perp := Vector2(-dir.y, dir.x)
		# Crisp narrow diorama road ribbon width
		var hw := float(seg["w"]) * 0.62
		var v_steps := maxi(1, int(ceilf(slen / 3.0)))

		for iv in range(v_steps):
			var t0 := float(iv) / float(v_steps)
			var t1 := float(iv + 1) / float(v_steps)
			var c0 := a.lerp(b, t0)
			var c1 := a.lerp(b, t1)
			var cm := (c0 + c1) * 0.5
			# Skip road ribbon directly over deep water (bridges sit above water)
			if hydro != null:
				var hq: Dictionary = hydro.query_point(cm.x, cm.y)
				if int(hq["bank_zone"]) <= 1:
					continue
			elif hydro_old != null and hydro_old.has_method("is_water") and hydro_old.is_water(cm, 1.5):
				continue

			var vv0 := v_off + slen * t0
			var vv1 := v_off + slen * t1
			for iu in range(U_STEPS):
				var u0 := float(iu) / float(U_STEPS)
				var u1 := float(iu + 1) / float(U_STEPS)
				var s0 := (u0 * 2.0 - 1.0) * hw
				var s1 := (u1 * 2.0 - 1.0) * hw
				var p0_2 := c0 + perp * s0
				var p1_2 := c0 + perp * s1
				var p2_2 := c1 + perp * s1
				var p3_2 := c1 + perp * s0
				var y_lift := 0.048
				var q0 := Vector3(p0_2.x, terrain.height_at(p0_2.x, p0_2.y) + y_lift, p0_2.y)
				var q1 := Vector3(p1_2.x, terrain.height_at(p1_2.x, p1_2.y) + y_lift, p1_2.y)
				var q2 := Vector3(p2_2.x, terrain.height_at(p2_2.x, p2_2.y) + y_lift, p2_2.y)
				var q3 := Vector3(p3_2.x, terrain.height_at(p3_2.x, p3_2.y) + y_lift, p3_2.y)
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(u0, vv0)); st.add_vertex(q0)
				st.set_uv(Vector2(u1, vv0)); st.add_vertex(q1)
				st.set_uv(Vector2(u1, vv1)); st.add_vertex(q2)
				st.set_uv(Vector2(u0, vv0)); st.add_vertex(q0)
				st.set_uv(Vector2(u1, vv1)); st.add_vertex(q2)
				st.set_uv(Vector2(u0, vv1)); st.add_vertex(q3)
		v_off += slen

	st.generate_tangents()  # without them the normal map turned whole roads black
	var mesh := st.commit()
	if mesh.get_surface_count() > 0:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
