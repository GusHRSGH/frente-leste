shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled;
// One body of dust or smoke along a path: what a tank leaves behind it, or a bank of several canisters.
// The path is a row of points that age, widen and drift (scripts/fx/smoke_trails.gd). Its density is the smooth
// union of them all and the noise lies in the world, so no point ever shows as a ball of its own.

const int MOST = 16;
uniform sampler3D noise : filter_linear, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 sun_dir = vec3(0.4, 0.7, 0.3);
uniform vec3 sun_col = vec3(1.4);
uniform vec3 sky_col = vec3(0.5);
uniform float clock = 0.0;
uniform int steps = 24;
uniform int taps = 1;

uniform vec4 pts[16];   // xyz: where, w: radius
uniform vec4 more[16];  // x: how much is there, y: age 0..1, z: half the distance between the two tracks
uniform int count = 0;
uniform vec3 box_lo;
uniform vec3 box_hi;
uniform vec3 tint = vec3(0.2);
uniform float dense = 3.0;
uniform float grain = 0.5;  // noise per metre
uniform float flat_k = 1.0;  // height against width
uniform float boil = 0.6;
uniform vec3 drift;
uniform float lumps = 0.45;  // how far the big billows stand out
uniform float soft = 0.46;  // how slowly it thickens from the edge inwards: more lets the light and the ground through

varying vec3 here;

void vertex() {
	here = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float fbm(vec3 w, bool fine) {
	vec2 a = texture(noise, w).rg;
	if (!fine) {
		return a.r * 0.78 + a.g * 0.22;
	}
	vec3 warp = vec3(a.r - 0.5, a.g - 0.5, (a.r + a.g) * 0.5 - 0.5) * 0.32;
	vec2 b = texture(noise, w * 2.15 + warp).rg;
	return a.r * 0.56 + a.g * 0.20 + b.r * 0.16 + b.g * 0.08;
}

float hg(float c, float g) {
	return (1.0 - g * g) / (12.566 * pow(max(0.05, 1.0 + g * g - 2.0 * g * c), 1.5));
}

float body(vec3 p, bool fine) {
	float f = -4.0, sum = 0.0, weight = 0.0001, old = 0.0;
	for (int i = 0; i < max(count - 1, 1); i++) {
		int j = min(i + 1, count - 1);
		vec3 ab = pts[j].xyz - pts[i].xyz;
		float t = clamp(dot(p - pts[i].xyz, ab) / max(dot(ab, ab), 1e-4), 0.0, 1.0);
		vec4 c = mix(pts[i], pts[j], t);
		vec4 m = mix(more[i], more[j], t);
		vec3 rel = p - c.xyz;
		if (m.z > 0.01) {  // two tracks, that soon become one
			vec2 n = normalize(vec2(-ab.z, ab.x) + vec2(1e-5, 0.0));
			float s = dot(rel.xz, n);
			rel.xz += n * (abs(s) - m.z - s);
		}
		rel.y /= flat_k;
		float one = 1.0 - length(rel) / c.w;
		float k = 0.22;
		float h = max(k - abs(f - one), 0.0) / k;
		f = max(f, one) + h * h * k * 0.25;
		float w = exp2(10.0 * min(one, 1.0));
		sum += w * m.x;
		old += w * m.y;
		weight += w;
	}
	if (f <= 0.0) {
		return 0.0;
	}
	vec3 w = (p - drift) * grain - vec3(0.0, clock * boil * grain, 0.0);
	float v = fbm(w, fine);
	float big = texture(noise, w * 0.31 + 0.37).r;
	return smoothstep(0.0, soft, f - (1.0 - v) * mix(0.50, 0.92, old / weight) - (0.55 - big) * lumps) * sum / weight;
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 dir = normalize(here - eye);
	vec3 inv = 1.0 / (dir + vec3(equal(dir, vec3(0.0))) * 1e-6);
	vec3 a = (box_lo - eye) * inv, b = (box_hi - eye) * inv;
	vec3 n3 = min(a, b), f3 = max(a, b);
	float t0 = max(max(n3.x, max(n3.y, n3.z)), 0.0);
	float t1 = min(f3.x, min(f3.y, f3.z));
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	t1 = min(t1, length(v.xyz / v.w));
	if (t1 <= t0) discard;
	// Only the stretch that passes near the path is worth walking.
	float s0 = 1e9, s1 = -1e9;
	for (int i = 0; i < max(count - 1, 1); i++) {
		int j = min(i + 1, count - 1);
		vec3 mid = (pts[i].xyz + pts[j].xyz) * 0.5;
		float r = max(pts[i].w, pts[j].w) * max(1.0, flat_k) + max(more[i].z, more[j].z) + distance(pts[i].xyz, pts[j].xyz) * 0.5;
		float m = dot(mid - eye, dir);
		vec3 off = mid - eye - dir * m;
		float h = r * r - dot(off, off);
		if (h > 0.0) {
			h = sqrt(h);
			s0 = min(s0, m - h);
			s1 = max(s1, m + h);
		}
	}
	t0 = max(t0, s0);
	t1 = min(t1, s1);
	if (t1 <= t0) discard;

	float grain_px = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float dt = (t1 - t0) / float(steps);
	float t = t0 + dt * grain_px;
	float along = dot(dir, sun_dir);
	float gleam = 0.58 + 2.4 * hg(along, 0.55) + 0.35 * hg(along, -0.22);
	float reach = pts[0].w * 0.45 + 0.12;
	vec3 sum = vec3(0.0);
	float clear = 1.0;
	for (int i = 0; i < steps; i++) {
		vec3 p = eye + dir * t;
		t += dt;
		float k = body(p, true) * dense;
		if (k < 0.004) continue;
		float shade = 1.0;
		if (taps > 0) {
			float way = body(p + sun_dir * reach, false);
			if (taps > 1) {
				way = way * 0.6 + body(p + sun_dir * reach * 2.4, false) * 0.8;
			}
			shade = mix(0.17, 1.0, exp(-way * dense * reach * 1.1) * (1.0 - 0.28 * exp(-k * 2.0)));
		}
		float up = 0.52 + 0.48 * clamp((p.y - box_lo.y) / max(box_hi.y - box_lo.y, 0.01) * 2.0 - 1.0, -1.0, 1.0);
		float cover = 1.0 - exp(-k * dt);
		sum += clear * cover * tint * (sun_col * shade * gleam + sky_col * up);
		clear *= 1.0 - cover;
		if (clear < 0.02) break;
	}
	float alpha = 1.0 - clear;
	if (alpha < 0.004) discard;
	ALBEDO = max(sum / alpha, vec3(0.0));
	ALPHA = alpha;
}
