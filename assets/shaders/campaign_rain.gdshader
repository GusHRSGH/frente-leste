shader_type canvas_item;
// Rain over the campaign map, seen from above: fine slanting threads, thicker the closer the camera is.
uniform float hard = 0.0;
uniform float size = 1.0;
float h(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float sheet(vec2 p, float k, float fast) {
	p.x += p.y * 0.16;
	p *= vec2(210.0, 9.0) * k;
	p.y -= TIME * fast;
	vec2 i = floor(p), f = fract(p);
	float r = h(i);
	return step(0.86, r) * smoothstep(0.0, 0.2, f.y) * smoothstep(1.0, 0.45, f.y) * (1.0 - smoothstep(0.10, 0.30, abs(f.x - 0.5))) * (r - 0.6);
}
void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.78, 1.0);
	float a = sheet(p, 0.7 * size, 15.0) + sheet(p + 3.7, 1.15 * size, 19.0) * 0.8 + sheet(p + 9.1, 1.9 * size, 24.0) * 0.55;
	COLOR = vec4(vec3(0.66, 0.72, 0.80), a * hard * 0.55);
}
