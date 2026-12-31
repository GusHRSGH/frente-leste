shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled;
// Real 3D raymarched volumetric smoke, shockwave dust, exhaust, muzzle blast, and blackbody fire.
// Multi-octave domain-warped 3D noise + Henyey-Greenstein forward scattering + Beer-Powder self-shadowing.
// Local box space runs [-1..1]. Per-cloud state is packed into instance uniforms so every cloud batches cleanly.

uniform sampler3D noise : filter_linear, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 sun_dir = vec3(0.4, 0.7, 0.3);  // towards the sun
uniform vec3 sun_col = vec3(1.4);
uniform vec3 sky_col = vec3(0.5);
uniform float clock = 0.0;  // freezes cleanly while paused
uniform int steps = 28;
uniform int taps = 2;       // self-shadow marches towards the sun

instance uniform vec4 a;    // x: shape (0=PUFF,1=BURST,2=COLUMN,3=SCREEN,4=JET,5=SHOCKWAVE), y: age 0..1, z: seed, w: density
instance uniform vec4 tint = vec4(0.2, 0.2, 0.2, 0.3);  // rgb: linear colour, w: noise freq per metre
instance uniform vec4 b;    // xy: wind lean, z: fire heat, w: boil speed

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

// 2-octave domain-warped 3D billowing turbulence (eliminates flat spherical puffs)
float fbm3(vec3 uvw, bool fine) {
	vec2 n1 = texture(noise, uvw).rg;
	if (!fine) {
		return n1.r * 0.78 + n1.g * 0.22;
	}
	vec3 warp = vec3(n1.r - 0.5, n1.g - 0.5, (n1.r + n1.g) * 0.5 - 0.5) * 0.32;
	vec2 n2 = texture(noise, uvw * 2.15 + warp).rg;
	return n1.r * 0.56 + n1.g * 0.20 + n2.r * 0.16 + n2.g * 0.08;
}

// Henyey-Greenstein phase function for realistic sunlight forward-scattering through dust & smoke
float hg_phase(float cos_theta, float g) {
	float g2 = g * g;
	return (1.0 - g2) / (4.0 * 3.14159265 * pow(max(0.05, 1.0 + g2 - 2.0 * g * cos_theta), 1.5));
}

// Returns vec2(density, heat)
vec2 shape(vec3 p, bool fine) {
	float kind = a.x, age = a.y;
	vec3 seed_off = vec3(a.z * 7.31, a.z * 3.17, a.z * 5.77);
	vec3 w = p * metres * tint.w + seed_off;
	float h = p.y * 0.5 + 0.5;  // 0 at bottom of box, 1 at top
	float rr = length(p.xz);
	float boil = clock * b.w * tint.w;

	if (kind < 0.5) {  // 0: PUFF — turbulent domain-warped billowing cloud (track dust, exhaust, smoke)
		float v = fbm3(w - vec3(0.0, boil * 0.85, 0.0), fine);
		// Slight vertical billowing rise + ragged organic silhouette
		vec3 pp = p * vec3(1.0, 1.12, 1.0);
		float r = length(pp);
		float erode = mix(0.42, 0.92, age);
		float d = smoothstep(0.0, 0.44, 1.0 - r - (1.0 - v) * erode);
		return vec2(d, b.z * d * smoothstep(0.28, 0.88, v));
	}

	if (kind < 1.5) {  // 1: BURST — explosive earth/smoke plume + rolling ground dust skirt
		float open = 1.0 - exp(-age * 10.5);
		float top = open * (0.97 - 0.10 * age);
		float sink = smoothstep(0.20, 0.96, age);
		vec3 ray = vec3(p.xz / (0.20 + h) * 0.42, h * 0.5 - open * 0.72);
		float spike = texture(noise, ray.xzy + a.z).r;
		float n_billow = fbm3(w - vec3(0.0, boil * 0.65 + open * 0.32, 0.0), fine);
		float v = mix(spike, n_billow, smoothstep(0.06, 0.42, age));
		vec2 off = p.xz - vec2(b.x, b.y) * age * h;
		float wide = (0.22 + 0.60 * pow(h, 0.85)) * (0.35 + 0.65 * open) + age * 0.22;
		float fan = smoothstep(0.0, 0.36, 1.0 - length(off) / wide - (1.0 - v) * mix(0.50, 0.88, age));
		fan *= 1.0 - smoothstep(top * (0.28 + 0.58 * v), top * (0.58 + 0.42 * v), h);
		fan *= mix(1.0, 0.20 + 0.32 * h, sink);
		// Rolling ground shock skirt
		float edge = open * 0.78;
		float low = 0.09 + 0.20 * age;
		float skirt = smoothstep(0.0, 0.42, 1.0 - abs(rr - edge * 0.64) / (0.24 + 0.34 * open) - h / low * 0.78 - (1.0 - v) * 0.75);
		float flash = b.z * (1.0 - smoothstep(0.015, 0.065, age)) * smoothstep(0.46, 0.04, length(vec3(p.x, h * 1.4, p.z)));
		return vec2(max(fan, skirt * 0.75 * (1.0 - age * 0.85)), flash * (0.55 + v));
	}

	if (kind < 2.5) {  // 2: COLUMN — sculpted turbulent billowing dark oil smoke + crisp licking fiery-orange flames leaning hard in wind
		vec2 off = p.xz - vec2(b.x, b.y) * pow(h, 1.12);
		float r0 = 0.16;
		float wide = mix(r0, 0.66, pow(h, 0.62));
		// High-detail turbulent 3D cauliflower smoke noise (eliminates smooth airbrushed dark cones!)
		float v = fbm3(w * vec3(2.25, 1.45, 2.25) - vec3(0.0, boil * 1.45, 0.0), fine);
		float v_puff = fbm3(w * vec3(3.8, 2.4, 3.8) - vec3(0.0, boil * 2.1, 0.0), fine);
		float turb = v * 0.66 + v_puff * 0.34;
		float body = 1.0 - length(off) / wide;
		float d = smoothstep(0.0, 0.32, body - (1.0 - turb) * mix(0.46, 0.74, h))
			* (1.0 - smoothstep(0.58, 0.99, h + (1.0 - turb) * 0.20))
			* mix(1.75, 0.85, h);
		float tongue = 0.0;
		if (b.z > 0.01) {
			float reach = 0.19 * min(b.z, 1.15);
			float u = h / max(reach, 0.01);
			vec2 sway = (texture(noise, vec3(a.z, h * 2.4 - clock * 0.85, a.z * 0.7)).rg - 0.5) * 0.22 * u;
			float f = fbm3(vec3(w.x * 5.8, w.y * 2.8 - boil * 6.2, w.z * 5.8), fine);
			float rf = r0 * 1.85 * max(0.08, 1.0 - 0.68 * u);
			float in_ = 1.0 - length(p.xz + sway - vec2(b.x, b.y) * pow(h, 1.05) * 1.25) / rf;
			tongue = smoothstep(0.0, 0.34, in_ - (1.0 - f) * mix(0.58, 1.45, u)) * (1.0 - smoothstep(0.56, 1.00, u)) * (0.95 + 0.30 * b.z);
			// The foot is ragged and drawn in at the rim: never a flat cut, wherever the fire hangs.
			float rim = 1.0 - clamp(in_, 0.0, 1.0);
			tongue *= smoothstep(0.0, 0.16, u - rim * rim * 0.30 - (1.0 - f) * 0.14);
			// Thick turbulent black oil smoke pours immediately out from the top of the orange flames!
			d *= smoothstep(0.02, reach * 0.62, h) * 0.92 + 0.08;
		}
		return vec2(d, tongue);
	}

	if (kind < 3.5) {  // 3: SCREEN — creeping volumetric smoke screen
		vec2 big = texture(noise, w * 0.30 + vec3(boil * 0.25, 0.0, 0.0)).rg;
		float v = fbm3(w - vec3(boil, boil * 0.28, 0.0), fine);
		float body = 1.0 - length(vec3(p.x, h * (1.22 - 0.45 * big.r), p.z)) - (1.0 - big.r) * 0.18;
		return vec2(smoothstep(0.0, 0.32, body - (1.0 - v) * mix(0.34, 0.84, age)), 0.0);
	}

	if (kind < 4.5) {  // 4: JET — pressurised gun muzzle flame/smoke, rocket backblast, or flamethrower stream along +Y
		float reach = mix(0.62, 1.0, 1.0 - exp(-age * 18.0));
		float v = fbm3(w * vec3(2.8, 1.25, 2.8) - vec3(0.0, boil, 0.0), fine);
		// Tight nozzle root at h=0 expanding smoothly into turbulent roaring flame plume (zero box seams!)
		float wide = mix(0.24, 0.78, pow(h, 0.62)) * (1.0 - smoothstep(0.72, 1.0, h) * 0.28);
		float base_fade = smoothstep(0.0, 0.025, h);
		float d = smoothstep(0.0, 0.36, 1.0 - rr / wide - (1.0 - v) * mix(0.20, 0.96, h))
			* (1.0 - smoothstep(reach * 0.62, reach, h + (1.0 - v) * 0.14)) * base_fade;
		float hot = b.z * d * (1.0 - smoothstep(0.22, 0.94, h)) * (0.90 + 0.75 * v);
		return vec2(d * mix(1.0, 0.24, clamp(b.z, 0.0, 1.0)), hot);
	}

	if (kind > 7.5) {  // 8: STREAM — a fire in the slipstream of a falling aircraft: long rags torn off backwards, soot between them
		vec2 whip = texture(noise, vec3(a.z, h * 0.8 - clock * 2.3, a.z * 0.7)).rg - 0.5;
		vec2 off = p.xz - whip * 0.95 * h;
		float f = fbm3(vec3(w.x * 2.3, w.y * 0.62, w.z * 2.3) - vec3(0.0, boil, 0.0), fine);
		float gust = texture(noise, vec3(a.z * 0.3, clock * 1.7, a.z)).r - 0.5;
		float wide = mix(0.17, 0.52, pow(h, 0.62));
		float body = 1.0 - length(off) / wide - (1.0 - f) * mix(0.30, 1.50, h);
		float fire_ = smoothstep(0.0, 0.40, body) * (1.0 - smoothstep(0.42, 0.98, h + (1.0 - f) * 0.42 - gust * 0.7)) * smoothstep(0.0, 0.03, h);
		float soot = smoothstep(-0.25, 0.40, body) * smoothstep(0.16, 0.62, h) * (1.0 - smoothstep(0.84, 1.0, h));
		return vec2(soot, b.z * fire_ * (0.45 + 0.85 * f) * (1.0 - 0.45 * h));
	}

	if (kind > 6.5) {  // 7: FLAME — fire roaring out of a hatch: it whips about, tears into tongues and never ends at one height
		float when = clock * 0.9 + a.z;
		vec2 whip = texture(noise, vec3(a.z, h * 0.55 - clock * 0.95, a.z * 0.7)).rg - 0.5;
		vec2 curl = texture(noise, vec3(h * 1.6 - clock * 1.7, a.z * 0.3, a.z)).rg - 0.5;
		vec2 off = p.xz - vec2(b.x, b.y) * h - whip * 1.7 * h - curl * 0.75 * h * h;
		float f = fbm3(vec3(w.x * 2.2, w.y * 0.95, w.z * 2.2) - vec3(0.0, boil, 0.0), fine);
		float gust = 0.62 + 0.75 * (texture(noise, vec3(when * 0.55, a.z, 0.31)).r - 0.22);
		float u = h / max(gust, 0.25);
		float wide = mix(0.17, 0.46, smoothstep(0.0, 0.34, u)) * (1.0 - 0.62 * smoothstep(0.34, 1.0, u));
		float body = 1.0 - length(off) / wide - (1.0 - f) * mix(0.35, 1.75, u);
		float fire_ = smoothstep(0.0, 0.42, body) * (1.0 - smoothstep(0.55, 1.05, u + (1.0 - f) * 0.35)) * smoothstep(0.0, 0.03, h);
		float reek = smoothstep(-0.25, 0.35, body) * smoothstep(0.25, 0.7, u) * (1.0 - smoothstep(0.7, 1.0, h));
		return vec2(reek * 0.8, b.z * fire_ * (0.45 + 0.85 * f) * (1.0 - 0.55 * u));
	}

	if (kind > 5.5) {  // 6: ERUPT — earth thrown up by a shell: many ragged jets out of one hole, that hang, tear and rain back
		float up_ = 1.0 - exp(-age * 9.0);
		vec3 q = vec3(p.x, h * 1.25 + 0.015, p.z);
		float r = length(q);
		vec3 way = q / r;
		// each direction has a jet of its own length; the middle ones go highest
		float jet = texture(noise, way * 0.62 + seed_off).r * 0.62 + texture(noise, way * 1.55 + seed_off.zxy).g * 0.38;
		jet = smoothstep(0.30, 0.68, jet);
		float steep = smoothstep(0.30, 0.90, way.y);
		float reach = up_ * (0.18 + 1.02 * steep * (0.30 + 0.70 * jet));
		float tear = fbm3(w * 1.25 - way * up_ * 0.9 - vec3(0.0, boil * 0.4, 0.0), fine);
		float edge = r - reach * (0.62 + 0.46 * tear);
		float d = 1.0 - smoothstep(-0.20 - 0.10 * age, 0.02, edge);
		// it opens into strands as it rises, then the tops come down first
		float strands = mix(1.0, smoothstep(0.26, 0.62, jet * 0.55 + tear * 0.60), smoothstep(0.10, 0.55, r));
		float falling = smoothstep(0.30, 0.95, age);
		d *= strands * mix(1.35, 0.55, smoothstep(0.1, 0.9, r)) * (1.0 - smoothstep(1.02 - falling * 0.92, 1.22 - falling * 0.80, h + (1.0 - tear) * 0.22));
		// the lip of the crater, low and thick
		float lip = smoothstep(0.0, 0.30, 1.0 - rr / (0.16 + 0.42 * up_ + 0.16 * age) - h * 4.2 - (1.0 - tear) * 0.55);
		float hot = b.z * (1.0 - smoothstep(0.02, 0.085, age)) * smoothstep(0.42, 0.05, r);
		return vec2(max(d, lip * 0.8 * (1.0 - age * 0.7)), hot * (0.5 + tear));
	}

	// 5: SHOCKWAVE — soft, wispy, irregular ground dust veil swept forward/outward by muzzle blast & explosions (never a hard dark donut!)
	float open = 1.0 - exp(-age * 5.2);
	vec2 rdir = rr > 0.001 ? p.xz / rr : vec2(1.0, 0.0);
	vec3 swirl_w = w - vec3(rdir.x * open * 1.15, boil * 0.55, rdir.y * open * 1.15);
	float v = fbm3(swirl_w, fine);
	// Strongly warp radius with 3D turbulence so the dust veil is completely organic and never circular/donut-like
	float warped_r = rr + (v - 0.5) * 0.42;
	float outer_edge = mix(0.28, 0.92, open);
	float soft_disc = 1.0 - smoothstep(outer_edge * 0.15, outer_edge, warped_r);
	// Gentle wave crest near the expanding front while keeping the interior softly veiled (no hollow donut hole!)
	float crest = exp(-pow((warped_r - outer_edge * 0.62) / 0.28, 2.0)) * 0.55;
	float horiz = clamp(soft_disc * 0.72 + crest, 0.0, 1.0);
	float height_cap = mix(0.26, 0.68, open) * (1.0 - 0.12 * age);
	float vert = smoothstep(0.0, 0.08, h) * (1.0 - smoothstep(height_cap * 0.22, height_cap, h + (1.0 - v) * 0.30));
	float d = smoothstep(0.04, 0.48, horiz * vert - (1.0 - v) * mix(0.32, 0.78, age));
	return vec2(d, 0.0);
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
	// Soft depth intersection against terrain, tanks and buildings
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float solid = length(v.xyz / v.w);
	float per = length(dir * metres);
	t1 = min(t1, solid / per);
	if (t1 <= t0) discard;

	float big = max(metres.x, metres.y) * PROJECTION_MATRIX[1][1] / max(1.0, length(VERTEX));
	int count = int(max(6.0, float(steps) * clamp(big * 1.75, 0.35, 1.0)));
	if (a.x > 1.5 && (a.x < 2.5 || (a.x > 3.5 && a.x < 4.5) || a.x > 6.5)) {
		count = count * 9 / 5;
	}
	float dt = (t1 - t0) / float(count);
	// Interleaved gradient noise jitter eliminates raymarch slicing bands
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	bool flaming = a.x > 1.5 && a.x < 2.5 && b.z > 0.01;
	float t = t0 + dt * grain * (flaming ? 0.5 : 1.0);

	vec3 sun = normalize(to_sun);
	float along = dot(normalize(dir * metres), sun_dir);
	// Physically grounded dual-lobe Henyey-Greenstein forward scattering + ambient silver lining
	float gleam = 0.58 + 2.4 * hg_phase(along, 0.55) + 0.35 * hg_phase(along, -0.22);

	vec3 sum = vec3(0.0);
	float clear = 1.0;
	for (int i = 0; i < count * 2; i++) {
		if (t >= t1) break;
		vec3 p = eye + dir * t;
		float step_ = flaming ? dt * (p.y < -0.25 && dot(p.xz, p.xz) < 0.5 ? 0.45 : 1.25) : dt;
		t += step_;
		vec2 s = shape(p, true);
		if (s.x + s.y < 0.004) continue;
		float k = s.x * a.w;

		// Multi-tap self-shadowing towards the sun + Beer-Powder edge brightening (soft sunlit dust, never muddy black)
		float shade = 1.0;
		if (taps > 0 && k > 0.015) {
			float way = shape(p + sun * 0.16, false).x;
			if (taps > 1) {
				way = way * 0.55 + shape(p + sun * 0.44, false).x * 0.85;
			}
			float beer = exp(-way * a.w * 0.30);
			float powder = 1.0 - 0.28 * exp(-k * 2.0);
			shade = mix(0.26, 1.0, beer * powder);
		}
		float up = 0.62 + 0.38 * clamp(p.y, -1.0, 1.0);
		// Natural height gradient on burning smoke columns: deep charcoal-black oil soot at base -> cool dark storm-grey upper billows (NEVER muddy brown!)
		float h_col = p.y * 0.5 + 0.5;
		vec3 base_col = (a.x > 1.5 && a.x < 2.5) ? mix(tint.rgb, tint.rgb * 1.85 + vec3(0.038, 0.042, 0.048), smoothstep(0.28, 0.90, h_col)) : tint.rgb;
		vec3 lit = base_col * (sun_col * shade * gleam + sky_col * up);

		// ACES-safe deep fiery blackbody ramp: deep ember red -> sizzling fiery orange-amber (green <= 0.52, blue <= 0.04 -> ZERO blown-out #FFF9D6 white torch!)
		float hot = clamp(s.y, 0.0, 1.35);
		vec3 fire_lo = mix(vec3(0.65, 0.045, 0.004), vec3(1.32, 0.28, 0.012), smoothstep(0.04, 0.56, hot));
		vec3 fire = mix(fire_lo, vec3(1.82, 0.52, 0.042), smoothstep(0.60, 1.30, hot));
		// Tight fiery under-glow illuminating ONLY the lowest rolling oil-soot billows right above the flames
		float glow_up = b.z * (1.0 - smoothstep(-0.96, -0.44, p.y)) * (a.x > 1.5 && a.x < 2.5 ? 2.2 : 0.0);
		// By night the blaze lights its own smoke from below, weaker with every metre it rises; by day the sun outshines it.
		if (a.x > 1.5 && a.x < 2.5 && b.z > 0.01) {
			float climb = h_col * metres.y / metres.x;
			lit += (base_col + vec3(0.045)) * vec3(1.0, 0.40, 0.11) * b.z * 1.15 * exp(-climb * 1.0) * (1.0 - 0.55 * s.x);
		}
		vec3 c = mix(lit + (base_col + vec3(0.03)) * vec3(1.0, 0.28, 0.04) * glow_up, fire, clamp(s.y * 1.85, 0.0, 1.0));

		float cover = 1.0 - exp(-(k * 0.92 + s.y * 2.2) * step_ * 2.0);
		sum += clear * cover * c;
		clear *= 1.0 - cover;
		if (clear < 0.018) break;
	}
	float alpha = 1.0 - clear;
	if (alpha < 0.004) discard;
	ALBEDO = max(sum / alpha, vec3(0.0));
	ALPHA = alpha;
}
