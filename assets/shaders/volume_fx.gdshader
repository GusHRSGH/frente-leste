shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled;
// Smoke, dust, blood mist and fire as real volumes: the view ray is walked through a box, the density
// at every step comes from a shape cut out of 3D noise, and the sun is dimmed by the smoke in its way.
// The box's own space runs from -1 to 1. Everything that changes per cloud is an instance uniform, so
// that all of them share one material (scripts/fx/volume_fx.gd).

uniform sampler3D noise : filter_linear, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 sun_dir = vec3(0.4, 0.7, 0.3);  // towards the sun
uniform vec3 sun_col = vec3(1.4);
uniform vec3 sky_col = vec3(0.5);
uniform float clock = 0.0;  // stands still while the battle is paused
uniform int steps = 20;
uniform int taps = 1;  // looks towards the sun at every step

instance uniform vec4 a;  // shape, age 0..1, seed, density
instance uniform vec4 tint = vec4(0.2, 0.2, 0.2, 0.3);  // colour (linear), noise per metre
instance uniform vec4 b;  // lean x, lean z, fire, how fast it boils

varying flat vec3 eye;
varying flat vec3 metres;
varying flat vec3 to_sun;
varying vec3 here;

void vertex() {
	mat4 inv = inverse(MODEL_MATRIX);
	eye = (inv * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz * 2.0;
	metres = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz)) * 0.5;
	to_sun = mat3(inv) * sun_dir * 2.0;
	here = VERTEX * 2.0;
}

// x: density, y: heat
vec2 shape(vec3 p, bool fine) {
	float kind = a.x, age = a.y;
	vec3 w = p * metres * tint.w + vec3(a.z * 7.31, a.z * 3.17, a.z * 5.77);
	float h = p.y * 0.5 + 0.5;
	float rr = length(p.xz);
	float boil = clock * b.w * tint.w;
	if (kind < 0.5) {  // a puff
		vec2 n = texture(noise, w - vec3(0.0, boil, 0.0)).rg;
		float v = n.r * 0.72 + (fine ? n.g : 0.5) * 0.28;
		float d = smoothstep(0.0, 0.42, 1.0 - length(p) - (1.0 - v) * mix(0.45, 0.95, age));
		return vec2(d, b.z * d * smoothstep(0.3, 0.9, v));
	}
	if (kind < 1.5) {  // a shell burst: earth thrown up in a fan, dust running out over the ground
		float open = 1.0 - exp(-age * 11.0);
		float top = open * (0.96 - 0.12 * age);
		float sink = smoothstep(0.18, 0.95, age);
		vec3 ray = vec3(p.xz / (0.22 + h) * 0.42, h * 0.5 - open * 0.7);
		float spike = texture(noise, ray.xzy + a.z).r;
		vec2 n = texture(noise, w - vec3(0.0, boil * 0.6 + open * 0.3, 0.0)).rg;
		float v = mix(spike, n.r, smoothstep(0.05, 0.45, age)) * 0.72 + (fine ? n.g : 0.5) * 0.28;
		vec2 off = p.xz - vec2(b.x, b.y) * age * h;
		float wide = (0.20 + 0.56 * pow(h, 0.9)) * (0.35 + 0.65 * open) + age * 0.20;
		float fan = smoothstep(0.0, 0.34, 1.0 - length(off) / wide - (1.0 - v) * mix(0.55, 0.9, age));
		fan *= 1.0 - smoothstep(top * (0.25 + 0.6 * v), top * (0.55 + 0.45 * v), h);
		fan *= mix(1.0, 0.16 + 0.3 * h, sink);
		float edge = open * 0.72;
		float low = 0.07 + 0.17 * age;
		float skirt = smoothstep(0.0, 0.4, 1.0 - abs(rr - edge * 0.62) / (0.20 + 0.34 * open) - h / low * 0.8 - (1.0 - v) * 0.8);
		float flash = b.z * (1.0 - smoothstep(0.012, 0.045, age)) * smoothstep(0.42, 0.05, length(vec3(p.x, h * 1.5, p.z)));
		return vec2(max(fan, skirt * 0.6 * (1.0 - age)), flash * (0.4 + v));
	}
	if (kind < 2.5) {  // a column over something that burns
		vec2 off = p.xz - vec2(b.x, b.y) * pow(h, 1.35);
		float r0 = 0.19, wide = mix(r0, 0.62, pow(h, 0.72));
		vec2 n = texture(noise, w * vec3(1.0, 0.75, 1.0) - vec3(0.0, boil, 0.0)).rg;
		float v = n.r * 0.7 + (fine ? n.g : 0.5) * 0.3;
		float body = 1.0 - length(off) / wide;
		float d = smoothstep(0.0, 0.34, body - (1.0 - v) * 0.74) * (1.0 - smoothstep(0.35, 0.98, h + (1.0 - v) * 0.2)) * mix(1.6, 0.55, h);
		float tongue = 0.0;
		if (b.z > 0.01) {
			// Tongues that lick upwards, thin out and tear off, never a ball.
			float reach = 0.33 * b.z;
			float u = h / reach;
			vec2 sway = (texture(noise, vec3(a.z, h * 1.6 - clock * 0.35, a.z * 0.7)).rg - 0.5) * 0.34 * u;
			vec2 f = texture(noise, vec3(w.x * 4.6, w.y * 1.9 - boil * 4.5, w.z * 4.6)).rg;
			float rf = r0 * 2.3 * max(0.05, 1.0 - 0.62 * u);
			float in_ = 1.0 - length(p.xz + sway - vec2(b.x, b.y) * h * 0.6) / rf;
			tongue = smoothstep(0.0, 0.55, in_ - (1.0 - (f.r * 0.7 + f.g * 0.3)) * mix(1.0, 2.0, u)) * (1.0 - smoothstep(0.75, 1.1, u));
			d *= smoothstep(0.0, reach * 0.75, h) * 0.85 + 0.15;
		}
		return vec2(d, tongue);
	}
	if (kind < 3.5) {  // a smoke screen lying over the ground
		vec2 big = texture(noise, w * 0.30 + vec3(boil * 0.25, 0.0, 0.0)).rg;
		vec2 n = texture(noise, w - vec3(boil, boil * 0.3, 0.0)).rg;
		float v = n.r * 0.7 + (fine ? n.g : 0.5) * 0.3;
		float body = 1.0 - length(vec3(p.x, h * (1.25 - 0.45 * big.r), p.z)) - (1.0 - big.r) * 0.18;
		return vec2(smoothstep(0.0, 0.30, body - (1.0 - v) * mix(0.36, 0.85, age)), 0.0);
	}
	// a jet: flame under pressure along +Y, or a gun's blast
	float reach = 1.0 - exp(-age * 9.0);
	vec2 n = texture(noise, w * vec3(3.2, 1.2, 3.2) - vec3(0.0, boil, 0.0)).rg;
	float v = n.r * 0.6 + (fine ? n.g : 0.5) * 0.4;
	float wide = 0.16 + 0.84 * pow(h, 0.8) * (0.55 + 0.45 * age);
	float d = smoothstep(0.0, 0.35, 1.0 - rr / wide - (1.0 - v) * mix(0.35, 1.35, h)) * (1.0 - smoothstep(reach * 0.6, reach, h + (1.0 - v) * 0.15));
	float hot = b.z * d * (1.0 - smoothstep(0.25, 0.95, h)) * (0.6 + 0.8 * v);
	return vec2(d * mix(1.0, 0.35, clamp(b.z, 0.0, 1.0)), hot);
}

void fragment() {
	vec3 dir = here - eye;
	float len = length(dir);
	dir /= len;
	vec3 inv = 1.0 / (dir + vec3(equal(dir, vec3(0.0))) * 1e-6);
	vec3 lo = (-1.0 - eye) * inv, hi = (1.0 - eye) * inv;
	vec3 near3 = min(lo, hi), far3 = max(lo, hi);
	float t0 = max(max(near3.x, max(near3.y, near3.z)), 0.0);
	float t1 = min(far3.x, min(far3.y, far3.z));
	// Whatever stands in the smoke cuts the ray short.
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float solid = length(v.xyz / v.w);
	float per = length(dir * metres);  // metres along the ray for one unit of the box
	t1 = min(t1, solid / per);
	if (t1 <= t0) discard;
	float big = max(metres.x, metres.y) * PROJECTION_MATRIX[1][1] / max(1.0, length(VERTEX));
	int count = int(max(5.0, float(steps) * clamp(big * 1.6, 0.3, 1.0)));
	if (a.x > 1.5 && (a.x < 2.5 || a.x > 3.5)) count = count * 9 / 5;  // thin things in a tall box
	float dt = (t1 - t0) / float(count);
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	bool flaming = a.x > 1.5 && a.x < 2.5 && b.z > 0.01;
	float t = t0 + dt * grain * (flaming ? 0.5 : 1.0);
	vec3 sun = normalize(to_sun);
	float along = dot(normalize(dir * metres), sun_dir);
	float gleam = 0.62 + 0.55 * pow(max(along, 0.0), 6.0);  // smoke lights up with the sun behind it
	vec3 sum = vec3(0.0);
	float clear = 1.0;
	for (int i = 0; i < count * 2; i++) {
		if (t >= t1) break;
		vec3 p = eye + dir * t;
		// Short steps among the flames, long ones above them, or the fire falls apart into rings.
		float step_ = flaming ? dt * (p.y < -0.25 && dot(p.xz, p.xz) < 0.5 ? 0.45 : 1.3) : dt;
		t += step_;
		vec2 s = shape(p, true);
		if (s.x + s.y < 0.004) continue;
		float k = s.x * a.w;
		float shade = 1.0;
		if (taps > 0 && k > 0.02) {
			float way = shape(p + sun * 0.17, false).x;
			if (taps > 1) way = way * 0.6 + shape(p + sun * 0.42, false).x * 0.8;
			shade = exp(-way * a.w * 0.42) * 0.85 + 0.15 * exp(-k * 0.2);
		}
		float up = 0.62 + 0.38 * clamp(p.y, -1.0, 1.0);
		vec3 lit = tint.rgb * (sun_col * shade * gleam + sky_col * up);
		float cover = 1.0 - exp(-(k * 1.15 + s.y * 2.2) * step_ * 2.0);
		float hot = clamp(s.y, 0.0, 1.6);
		vec3 fire = mix(vec3(0.75, 0.075, 0.006), vec3(1.0, 0.36, 0.055), smoothstep(0.05, 0.9, hot)) * (0.45 + 0.95 * hot);
		vec3 c = mix(lit + tint.rgb * vec3(1.0, 0.35, 0.10) * b.z * (1.0 - smoothstep(-1.0, -0.35, p.y)) * (a.x > 1.5 && a.x < 2.5 ? 1.6 : 0.0), fire, clamp(s.y * 2.4, 0.0, 1.0));
		sum += clear * cover * c;
		clear *= 1.0 - cover;
		if (clear < 0.02) break;
	}
	float alpha = 1.0 - clear;
	if (alpha < 0.004) discard;
	ALBEDO = max(sum / alpha, vec3(0.0));
	ALPHA = alpha;
}
