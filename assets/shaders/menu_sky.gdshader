shader_type sky;
// The sky over the command post: torn cloud lit from below by a low sun, stars at night.
uniform vec3 top : source_color;
uniform vec3 horizon : source_color;
uniform vec3 glow : source_color;
uniform vec3 cloud_dark : source_color;
uniform float cover = 0.5;
uniform float stars = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float a = 0.5, s = 0.0;
	for (int i = 0; i < 6; i++) { s += a * noise(p); p = p * 2.03 + vec2(17.0, 9.2); a *= 0.5; }
	return s;
}
void sky() {
	vec3 d = EYEDIR;
	float up = max(d.y, 0.0);
	float to_sun = max(dot(d, LIGHT0_DIRECTION), 0.0);
	vec3 c = mix(horizon, top, pow(smoothstep(0.0, 0.55, up), 0.62));
	c += glow * (pow(to_sun, 5.0) * 0.35 + pow(to_sun, 40.0) * 0.5) * (1.0 - smoothstep(0.0, 0.7, up));
	if (d.y > 0.005) {
		vec2 uv = d.xz / (d.y + 0.14);
		uv += TIME * vec2(0.0035, 0.0012);
		float n = fbm(uv * vec2(0.75, 1.35));
		float thin = fbm(uv * 3.1 + 4.0);
		float m = smoothstep(1.0 - cover, 1.0 - cover + 0.30, n + (thin - 0.5) * 0.22);
		float lit = clamp((n - fbm((uv + LIGHT0_DIRECTION.xz * 0.16) * vec2(0.75, 1.35))) * 3.2 + 0.35, 0.0, 1.0);
		vec3 cl = mix(cloud_dark, glow * (0.55 + 0.7 * pow(to_sun, 2.0)) + horizon * 0.35, lit);
		c = mix(c, cl, m * 0.85 * smoothstep(0.0, 0.09, d.y));
		if (stars > 0.0) {
			vec2 g = d.xz / (d.y + 0.35) * 90.0;
			float h = hash(floor(g));
			float r = length(fract(g) - 0.5);
			c += vec3(0.8, 0.88, 1.0) * step(0.987, h) * smoothstep(0.18, 0.02, r) * stars * (1.0 - m) * smoothstep(0.03, 0.3, d.y);
		}
	}
	COLOR = c;
}
