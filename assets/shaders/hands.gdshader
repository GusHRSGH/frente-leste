shader_type spatial;
// Bare hands (tools/blender/hand_model.py). The picture is a shade round 0.5 of the man's own skin; its alpha is the relief.
uniform sampler2D skin_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 tone = vec3(0.63, 0.485, 0.405);  // sRGB
uniform vec3 fill = vec3(0.0);  // see BodyMesh.set_fill_light()
instance uniform vec4 skin_tint = vec4(1.0, 1.0, 1.0, 0.0);
instance uniform vec4 weather = vec4(0.0);  // mud, wet, dust, soot
instance uniform vec4 marks = vec4(0.0);  // dark, blood, seed, fade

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
	vec3 s = tone * t.rgb * 2.0;
	float low = 1.0 - smoothstep(0.30, 0.48, t.a);  // dirt stays in the creases
	float grime = clamp(0.16 + low * 0.28 + weather.x * 0.35 + weather.w * 0.45, 0.0, 0.85);
	s = mix(s, s * vec3(0.52, 0.48, 0.45), grime);
	s = mix(s, vec3(0.30, 0.07, 0.05) * (0.7 + t.a * 0.5), clamp(marks.y, 0.0, 1.0) * 0.55 * smoothstep(0.35, 0.55, t.a));
	vec3 c = pow(max(s, vec3(0.0)), vec3(2.2)) * skin_tint.rgb * (1.0 - marks.x * 0.6);
	NORMAL = bump(VERTEX, NORMAL, t.a, 0.0011);
	ALBEDO = c;
	ROUGHNESS = mix(mix(0.66, 0.86, grime), 0.34, weather.y);
	SPECULAR = 0.28;
	EMISSION = c * fill * 1.28 * (1.0 - weather.w * 0.7);
}
