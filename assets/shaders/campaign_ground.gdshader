shader_type spatial;
// The country of the grand campaign: relief, fields, woods, water, mud, snow, and whose land it is.
// One metre of this world is one unit of the campaign's map. Maps: tools/campaign_relief.py.
uniform sampler2D relief : filter_linear, repeat_disable;
uniform sampler2D slopes : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D cover : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D lines : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D ids : filter_nearest, repeat_disable;
uniform sampler2D holds : filter_linear, repeat_disable; // r: 0 German .. 1 Soviet, g: 1 where anybody is
uniform sampler2D grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dry : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D floor_ : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_t : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paper : source_color, filter_linear_mipmap_anisotropic, repeat_disable; // the sheets of 1944
uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ripples : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float far = 400.0;    // how far the camera stands off
uniform float mud = 0.0;
uniform float snow = 0.0;
uniform float cloudy = 0.35;
uniform vec2 drift = vec2(0.0);
uniform float politics = 0.5; // how strongly the land wears the colour of its holder
uniform int pointed = 0;      // the province under the mouse
uniform int picked = 0;
uniform vec3 blue = vec3(0.16, 0.27, 0.42);
uniform vec3 red = vec3(0.50, 0.075, 0.05);
uniform vec3 haze = vec3(0.4);
uniform int layer = 0;        // 0 front, 1 supply, 2 weather, 3 the sheets of 1944
const float SPAN = 1210.0;
const float DEEP = -0.55;
varying vec2 at;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	at = w.xz;
	float h = textureLod(relief, (w.xz + 20.0) / SPAN, 0.0).r;
	VERTEX.y = h - COLOR.r * 6.0;  // the hem of each piece hangs down and hides the seams
	NORMAL = vec3(0.0, 1.0, 0.0);
}

float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }

// Fields of a kolkhoz: a cracked pattern of plots, each ploughed its own way.
vec4 plots(vec2 p) {  // edge, tone, and which way the rows run
	vec2 i = floor(p), f = fract(p);
	float a = 9.0, b = 9.0;
	vec2 who = vec2(0.0);
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 g = vec2(float(x), float(y));
		vec2 o = vec2(hash(i + g), hash(i + g + 37.0)) * 0.72 + 0.14;
		vec2 d = g + o - f;
		float q = max(abs(d.x), abs(d.y));
		if (q < a) { b = a; a = q; who = i + g; } else if (q < b) b = q;
	}
	return vec4(b - a, hash(who + 5.0), hash(who + 11.0), hash(who + 23.0));
}

float band(float d, float a, float b, float s) { return smoothstep(a - s, a + s, d) * (1.0 - smoothstep(b - s, b + s, d)); }

void fragment() {
	vec2 uv = (at + 20.0) / SPAN;
	vec3 sl = texture(slopes, uv).rgb;
	vec2 g = (sl.rg - 0.498) * 2.0;
	g = sign(g) * g * g * 60.0 * 0.0125 / (SPAN / 4096.0);
	vec3 cv = texture(cover, uv).rgb;
	vec4 ln = texture(lines, uv);
	float shore = (ln.r - 0.502) * 2.0 * 7.09;  // units inside the water
	float n1 = texture(noise, at / 310.0).r, n2 = texture(noise, at / 47.0).r, n3 = texture(noise, at / 8.3).r;
	float near = 1.0 - smoothstep(80.0, 330.0, far);
	float steep = length(g);

	// What grows there
	vec2 tile = at / 9.0;
	float dg = dot(mix(texture(grass, tile).rgb, texture(grass, at / 71.0).rgb, 0.45), vec3(0.30, 0.59, 0.11)) / 0.243;  // only the grain of the photographs
	float dd = dot(mix(texture(dry, tile).rgb, texture(dry, at / 83.0).rgb, 0.45), vec3(0.30, 0.59, 0.11)) / 0.050;
	vec3 gr = mix(vec3(0.070, 0.086, 0.034), vec3(0.108, 0.112, 0.046), n2) * mix(1.0, dg, 0.75);
	vec3 dr = mix(vec3(0.138, 0.120, 0.058), vec3(0.176, 0.146, 0.076), n3) * mix(1.0, min(dd, 2.0), 0.35);
	vec3 c = mix(gr, dr, smoothstep(0.34, 0.80, n1 * 0.55 + n2 * 0.35 + uv.y * 0.34 - 0.08));
	float farm = smoothstep(0.25, 0.7, cv.g + (n2 - 0.5) * 0.5) * (1.0 - smoothstep(0.35, 0.9, steep));
	if (farm > 0.01) {
		vec4 pl = plots(at / vec2(3.1, 1.5) + (n2 - 0.5) * 0.15);
		vec3 wheat = vec3(0.215, 0.168, 0.074), rye = vec3(0.168, 0.158, 0.070), plough = vec3(0.108, 0.084, 0.055), clover = vec3(0.084, 0.104, 0.042);
		vec3 f = pl.y < 0.38 ? wheat : (pl.y < 0.62 ? rye : (pl.y < 0.90 ? clover : plough));
		f *= 0.80 + 0.42 * pl.z;
		float a = pl.w * 3.14159;
		float rows = sin(dot(at, vec2(cos(a), sin(a))) * 26.0);
		f *= 1.0 + rows * 0.10 * (1.0 - smoothstep(60.0, 130.0, far));
		f *= mix(1.0, 0.84, (1.0 - smoothstep(0.02, 0.07, pl.x)) * near);
		vec3 mean = vec3(0.158, 0.136, 0.064) * (0.86 + 0.28 * n3);
		c = mix(c, mix(mean, f, mix(0.30, 0.55, near)), farm * 0.80);
	}
	c = mix(c, texture(rock, at / 23.0).rgb * vec3(0.60, 0.57, 0.50), smoothstep(0.9, 2.1, steep + (n3 - 0.5) * 0.6) * 0.75);
	float bog = smoothstep(0.2, 0.75, cv.b + (n2 - 0.5) * 0.55);
	c = mix(c, mix(vec3(0.046, 0.058, 0.032), vec3(0.098, 0.092, 0.046), n3), bog * 0.8);
	// The woods: a dark roof of crowns from afar, the floor under the trees from near by
	float wood = smoothstep(0.34, 0.56, cv.r + (n3 - 0.5) * 0.30);
	float crowns = texture(noise, at / 3.1).r;
	vec3 roof = mix(vec3(0.018, 0.030, 0.015), vec3(0.048, 0.066, 0.027), smoothstep(0.3, 0.75, crowns * 0.6 + n2 * 0.4));
	c = mix(c, mix(roof, vec3(0.040, 0.044, 0.022) * (0.55 + n3), near * 0.7), wood * 0.96);
	// Weather on the ground
	float soft = mud * 0.7 * (1.0 - wood * 0.7) * (1.0 - smoothstep(0.5, 1.4, steep));
	c = mix(c, texture(soil, at / 11.0).rgb * vec3(0.46, 0.38, 0.30), soft * (0.35 + 0.5 * n3));
	float white = snow * smoothstep(0.10, 0.45, snow + n2 * 0.5 + 0.25 - wood * 0.42 - steep * 0.10);
	c = mix(c, texture(snow_t, at / 19.0).rgb * vec3(0.80, 0.85, 0.92), white * 0.94);
	c *= 1.0 - clamp((sl.b - 0.5) * 0.55, -0.12, 0.30) * 1.0;  // the bottoms of valleys lie darker

	vec3 nrm = normalize(vec3(-g.x, 1.35, -g.y));
	nrm.xz += (vec2(crowns, texture(noise, at / 3.1 + 0.37).r) - 0.5) * wood * 0.75;
	float rough = mix(0.96, 0.58, max(soft * smoothstep(0.55, 0.75, n3), bog * smoothstep(0.62, 0.7, n3)));
	float spec = 0.14;

	// Water
	float px = max(fwidth(shore), 0.02);
	float wet = smoothstep(-px, px, shore);
	float open = smoothstep(0.46, 0.60, ln.b);
	c *= mix(1.0, 0.62, smoothstep(-0.9, 0.0, shore) * (1.0 - wet));
	if (wet > 0.0) {
		float d = smoothstep(0.0, 6.0, shore);
		vec3 w = mix(vec3(0.030, 0.046, 0.046), vec3(0.012, 0.026, 0.038), d);
		w = mix(w, vec3(0.008, 0.018, 0.029), smoothstep(0.62, 1.0, ln.b));
		float foam = band(shore + (n3 - 0.5) * 0.5 + sin(TIME * 0.5 + n2 * 9.0) * 0.12, 0.12, 0.34, 0.10) * open * near;
		w = mix(w, vec3(0.34, 0.37, 0.36), foam * 0.5);
		float ice = smoothstep(0.35, 0.8, snow) * (1.0 - smoothstep(0.6, 0.95, ln.b));
		w = mix(w, vec3(0.50, 0.57, 0.63), ice * 0.85);
		vec3 r1 = texture(ripples, at / 13.0 + TIME * vec2(0.010, 0.006)).rgb * 2.0 - 1.0;
		vec3 r2 = texture(ripples, at / 5.1 - TIME * vec2(0.013, -0.009)).rgb * 2.0 - 1.0;
		vec3 wn = normalize(vec3((r1.xy + r2.xy) * 0.10 * (1.0 - ice), 1.0).xzy);
		c = mix(c, w, wet);
		nrm = mix(nrm, wn, wet);
		rough = mix(rough, mix(0.13, 0.42, ice), wet);
		spec = mix(spec, 0.5, wet);
	}
	// The shade of the clouds
	float cl = texture(noise, (at - drift) / 760.0).r * 0.66 + texture(noise, (at - drift).yx / 330.0 + 0.3).r * 0.34;
	float shade = smoothstep(0.66 - cloudy * 0.34, 0.86 - cloudy * 0.34, cl);
	c *= 1.0 - shade * 0.34;

	// ---------------- what the staff sees
	vec4 hd = texture(holds, uv);
	float anybody = smoothstep(0.35, 0.65, hd.g);
	float dry_land = 1.0 - open;
	float e = 1.6 / SPAN;
	vec2 fall = vec2(texture(holds, uv + vec2(e, 0.0)).r - texture(holds, uv - vec2(e, 0.0)).r, texture(holds, uv + vec2(0.0, e)).r - texture(holds, uv - vec2(0.0, e)).r) / 3.2;
	float off = (hd.r - 0.5) / max(length(fall), 0.006);  // units beyond the front
	float scale = clamp(far / 260.0, 0.30, 3.2);
	float line_near = 1.0 - smoothstep(0.0, 15.0 * scale, abs(off));
	vec3 flag = hd.r < 0.5 ? blue : red;
	float lum = dot(c, vec3(0.30, 0.59, 0.11));
	if (layer == 3) { c = texture(paper, uv).rgb * vec3(0.50, 0.47, 0.41) * (0.94 + 0.12 * n3); rough = 0.95; spec = 0.1; wet = 0.0; }
	float wear = (politics * (0.40 + 0.24 * line_near)) * anybody * dry_land * (1.0 - wet * 0.65);
	c = mix(c, vec3(lum) * 1.02, 0.42 * politics * anybody * dry_land);
	c = mix(c, flag * (0.07 + lum * 2.5), wear);
	if (layer == 2) c = mix(c, vec3(0.30, 0.18, 0.07) * (0.5 + n2), mud * 0.5 * dry_land);
	// Provinces
	float edge = ln.g * 24.0 * 0.295;  // units to the nearest border
	float thin = clamp(far / 900.0, 0.10, 0.62);
	float seen = (1.0 - smoothstep(620.0, 1000.0, far)) * 0.42 + 0.10;
	float rim = (1.0 - smoothstep(thin * 0.45, thin * 1.25, edge)) * anybody * dry_land;
	c = mix(c, c * 0.28, rim * seen);
	vec3 id3 = texelFetch(ids, ivec2(uv * vec2(textureSize(ids, 0))), 0).rgb;
	int id = int(id3.r * 255.0 + 0.5) + int(id3.g * 255.0 + 0.5) * 256;
	vec3 glow = vec3(0.0);
	if (id > 0 && (id == pointed || id == picked)) {
		float inner = 1.0 - smoothstep(0.0, 2.6 * scale + 0.8, edge);
		float hard = 1.0 - smoothstep(thin * 1.2, thin * 2.2, edge);
		vec3 amber = vec3(0.95, 0.62, 0.24);
		float s = id == picked ? 1.0 : 0.55;
		c = mix(c, amber, (inner * 0.32 + hard * 0.55) * s * dry_land);
		glow += amber * hard * 0.22 * s * dry_land;
	}
	// The front: a dark trench between two bands, one in each side's colour
	float w1 = 3.3 * scale;
	float soft_e = max(fwidth(off), 0.05);
	float on_land = anybody * dry_land;
	float hatch = smoothstep(0.30, 0.42, abs(fract((at.x + at.y) / (2.3 * scale)) - 0.5) * 2.0);
	float ours = band(off, -w1, -0.32 * scale, soft_e), theirs = band(off, 0.32 * scale, w1, soft_e);
	vec3 b1 = vec3(0.075, 0.165, 0.34), r1_ = vec3(0.42, 0.028, 0.020);
	c = mix(c, b1, ours * on_land * mix(0.62, 0.95, hatch));
	c = mix(c, r1_, theirs * on_land * mix(0.62, 0.95, hatch));
	c = mix(c, vec3(0.012, 0.010, 0.009), band(off, -0.42 * scale, 0.42 * scale, soft_e) * on_land * 0.95);
	glow += (b1 * ours + r1_ * theirs) * on_land * 0.28;
	float flat_ = max((ours + theirs) * on_land, 0.0);
	nrm = mix(nrm, vec3(0.0, 1.0, 0.0), flat_ * 0.35);

	vec2 rimd = abs(at - 585.0);
	float gone = smoothstep(520.0, 602.0, max(rimd.x, rimd.y) + (n2 - 0.5) * 50.0);  // the map ends in haze
	ALBEDO = max(c, vec3(0.0)) * (1.0 - gone);
	EMISSION = glow * (1.0 - gone) + haze * gone;
	ROUGHNESS = mix(rough, 0.9, flat_);
	SPECULAR = mix(spec, 0.1, flat_) * (1.0 - gone);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(nrm), 0.0)).xyz);
}
