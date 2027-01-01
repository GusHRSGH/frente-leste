shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;
// Roads, railways and the arrows of the staff: strips laid over the relief, never thinner than the eye can follow.
// UV: how far along, and across (-1 to 1). UV2: to the side, as long as the strip is half wide. COLOR: its paint.
uniform sampler2D relief : filter_linear, repeat_disable;
uniform int kind = 0;       // 0 road, 1 railway, 2 a march, 3 an attack, 4 a plain line, 5 a solid line of the staff, 6 dashes
uniform float wide = 1.0;   // grows as the camera backs off
uniform float lift = 0.12;
uniform float fade = 1.0;
varying vec2 at;
varying float half_w;

void vertex() {
	vec2 w = VERTEX.xz + UV2 * wide;
	at = w;
	half_w = length(UV2) * wide;
	vec2 r = (w + 20.0) / 1210.0;
	float h = textureLod(relief, r, 0.0).r;
	if (kind > 1) {  // over the hills in one sweep, not up and down each of them
		vec2 s = vec2(7.0 / 1210.0, 0.0);
		h = (h + textureLod(relief, r + s, 0.0).r + textureLod(relief, r - s, 0.0).r + textureLod(relief, r + s.yx, 0.0).r + textureLod(relief, r - s.yx, 0.0).r) * 0.2;
	}
	VERTEX = vec3(w.x, max(h, 0.0) + lift + VERTEX.y, w.y);
	NORMAL = vec3(0.0, 1.0, 0.0);
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	v.xyz *= kind < 2 ? 0.9965 : 0.975;  // a little nearer to the eye than the ground it lies on; the arrows more, or hills tear them
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	float x = UV.x, y = UV.y;
	float e = fwidth(y) + 0.001;
	float body = 1.0 - smoothstep(1.0 - e * 1.5, 1.0, abs(y));
	vec3 c = COLOR.rgb;
	float a = COLOR.a * body;
	ROUGHNESS = 0.95;
	if (kind == 0) {
		float rut = smoothstep(0.25, 0.5, abs(abs(y) - 0.45));
		c *= 0.82 + 0.22 * rut;
		a *= 0.9 * (1.0 - 0.35 * abs(y));
	} else if (kind == 1) {
		float t = x / max(half_w * 1.9, 0.2);
		float w = fwidth(t);
		float tie = smoothstep(0.28, 0.40, abs(fract(t) - 0.5) * 2.0);
		tie = mix(tie, 0.55, smoothstep(0.3, 0.9, w));
		float rail = 1.0 - smoothstep(0.10, 0.18, abs(abs(y) - 0.52));
		c = mix(c * 0.9, vec3(0.055, 0.042, 0.034), tie * 0.85 * step(abs(y), 0.9));
		c = mix(c, mix(vec3(0.15, 0.145, 0.14), vec3(0.055, 0.048, 0.044), smoothstep(1.3, 3.0, wide)), rail * 0.9);
		ROUGHNESS = 0.6;
		a *= 0.97;
	} else if (kind == 2 || kind == 3) {
		float t = x / max(half_w * 2.6, 0.5);
		float chev = fract(t + abs(y) * 0.55 - TIME * (kind == 3 ? 1.1 : 0.55));
		float w = fwidth(t) + 0.02;
		float bar = smoothstep(0.5 - w, 0.5 + w, chev) * (1.0 - smoothstep(0.96 - w, 0.96, chev));
		float rim = smoothstep(0.66, 0.76, abs(y));
		c = mix(c * 0.62, c * 1.25, bar);
		c = mix(c, vec3(0.94, 0.88, 0.74) * (kind == 3 ? 1.0 : 0.85), rim * 0.6);
		a *= mix(0.74, 0.97, max(bar, rim));
		EMISSION = c * 0.30;
	} else if (kind == 5) {
		c = mix(vec3(0.02, 0.018, 0.015), c, 1.0 - smoothstep(0.58, 0.80, abs(y)));
		EMISSION = c * 0.45;
	} else if (kind == 6) {
		float t = fract(x / max(half_w * 7.0, 0.5));
		float w = fwidth(x / max(half_w * 7.0, 0.5)) + 0.01;
		a *= smoothstep(0.0, w, t) * (1.0 - smoothstep(0.64, 0.64 + w, t));
		c = mix(vec3(0.02, 0.018, 0.015), c, 1.0 - smoothstep(0.58, 0.82, abs(y)));
		EMISSION = c * 0.45;
	} else {
		EMISSION = c * 0.25;
	}
	ALBEDO = c;
	ALPHA = a * fade;
}
