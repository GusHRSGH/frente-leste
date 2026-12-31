shader_type spatial;
// Bare hands (tools/blender/hand_model.py). The picture is a shade round 0.5 of the man's own skin; its alpha is the relief.
uniform sampler2D skin_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 tone = vec3(0.63, 0.485, 0.405);  // sRGB
uniform vec3 fill = vec3(0.0);  // see BodyMesh.set_fill_light()
instance uniform vec4 skin_tint = vec4(1.0, 1.0, 1.0, 0.0);
instance uniform vec4 weather = vec4(0.0);  // mud, wet, dust, soot
instance uniform vec4 marks = vec4(0.0);  // dark, blood, seed, fade

varying vec2 limb;  // the bare arm above the hand (scripts/units/bare_arms.gd): the angle round it and the height

void vertex() {
	limb = UV2;
}

float h2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float n2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y);
}

vec3 bump(vec3 p, vec3 n, float h, float deep) {
	vec3 dx = dFdx(p);
	vec3 dy = dFdy(p);
	vec3 r1 = cross(dy, n);
	vec3 r2 = cross(n, dx);
	float det = dot(dx, r1);
	vec3 g = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	return normalize(abs(det) * n - deep * g);
}

void fragment() {
	vec4 t = texture(skin_tex, UV);
	float dust = 0.0;
	float watch = 0.0;
	vec3 paint = vec3(0.0);
	if (UV.x < -0.5) {
		vec2 q = vec2(limb.x * 0.040, limb.y);  // metres
		float back = smoothstep(-0.2, 0.7, cos(limb.x));  // the outer side is hairier and more tanned
		float broad = n2(q * vec2(60.0, 32.0) + marks.z * 40.0);
		float close = 1.0 - smoothstep(0.0004, 0.0014, fwidth(q.y));
		float hair = smoothstep(0.80, 0.95, n2(vec2(q.x * 900.0 + q.y * 260.0, q.y * 130.0))) * back * close;
		float vein = smoothstep(0.10, 0.0, abs(n2(vec2(q.x * 34.0 + 3.0, q.y * 11.0)) - 0.5)) * (1.0 - smoothstep(1.06, 1.12, q.y));
		t.rgb = vec3(0.49) * mix(vec3(1.05, 1.06, 1.06), vec3(0.95, 0.93, 0.92), back) * (0.94 + 0.12 * broad);
		t.rgb *= 1.0 - 0.30 * hair;
		t.rgb = mix(t.rgb, t.rgb * vec3(0.95, 0.98, 1.0), vein * 0.5);
		t.rgb *= mix(vec3(1.0), vec3(0.96, 0.88, 0.85), smoothstep(0.02, 0.0, abs(q.y - 1.135)) * smoothstep(0.5, 1.0, sin(limb.x)));
		t.a = 0.5 + vein * 0.03 + (n2(q * 700.0) - 0.5) * 0.05 * close;
		if (UV.x > -1.5 && marks.z > 0.0 && fract(marks.z * 7.3) < 0.34) {  // a watch on the left wrist
			float up = q.y - 0.986;
			vec2 face = vec2((mod(limb.x + 3.14159, 6.28318) - 3.14159) * 0.030, up);
			float strap = smoothstep(0.0078, 0.0070, abs(up));
			float dial = smoothstep(0.0172, 0.0165, length(face));
			watch = max(strap, dial);
			paint = mix(vec3(0.115, 0.070, 0.042) * (0.8 + 0.4 * n2(q * 900.0)), vec3(0.42, 0.40, 0.36), dial);
			paint = mix(paint, vec3(0.055, 0.052, 0.050), smoothstep(0.0138, 0.0132, length(face)));
			float hour = abs(fract(atan(face.y, face.x) / 6.28318 * 12.0) - 0.5);
			paint = mix(paint, vec3(0.55, 0.53, 0.44), smoothstep(0.42, 0.46, hour) * smoothstep(0.0125, 0.0120, length(face)) * smoothstep(0.0088, 0.0093, length(face)));
			t.a += 0.9 * watch + 0.5 * dial;
		}
		dust = 0.55 * smoothstep(0.35, 0.95, broad * 0.75 + n2(q * vec2(120.0, 45.0)) * 0.25 + 0.5 * (1.06 - q.y));
	}
	vec3 s = tone * t.rgb * 2.0;
	float low = 1.0 - smoothstep(0.30, 0.48, t.a);  // dirt stays in the creases
	float grime = clamp(0.16 + low * 0.28 + dust * 0.45 + weather.x * 0.35 + weather.w * 0.45, 0.0, 0.85);
	s = mix(s, s * vec3(0.52, 0.48, 0.45), grime);
	s = mix(s, vec3(0.30, 0.07, 0.05) * (0.7 + t.a * 0.5), clamp(marks.y, 0.0, 1.0) * 0.55 * smoothstep(0.35, 0.55, t.a));
	vec3 c = pow(max(s, vec3(0.0)), vec3(2.2)) * skin_tint.rgb * (1.0 - marks.x * 0.6);
	c = mix(c, pow(max(paint, vec3(0.0)), vec3(2.2)) * (1.0 - marks.x * 0.6), watch);
	NORMAL = bump(VERTEX, NORMAL, t.a, 0.0011);
	ALBEDO = c;
	ROUGHNESS = mix(mix(0.66, 0.86, grime), 0.34, weather.y);
	SPECULAR = 0.28;
	EMISSION = c * fill * 1.28 * (1.0 - weather.w * 0.7);
}
