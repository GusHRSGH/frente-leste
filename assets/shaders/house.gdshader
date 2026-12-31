shader_type spatial;
render_mode cull_disabled;
// One material for the houses made by tools/blender/props/houses.py. The vertex colour is a tint
// with the baked shade in it; the vertex alpha says what the spot is made of:
// 1 old wood, 0.87 shingles, 0.75 metal, 0.62 brick, 0.5 painted wood, 0.33 window glass, 0.25 limewashed brick,
// 0.17 thatch, 0.08 limewashed clay, 0 earth and stone.
// UV: metres along the grain, or round the house and up the wall; for shingles the place of the board in the photograph.
uniform sampler2D lime_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D clay_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lime_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D straw_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D straw_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brick_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brick_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D shingle_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D shingle_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float wet : hint_range(0.0, 1.0) = 0.0;
varying vec3 lpos;
varying float tint;
varying float whim;
instance uniform float lamp : hint_range(0.0, 1.0) = 0.0;  // somebody is at home (LivingLight)

void vertex() {
	lpos = VERTEX;
	vec3 o = MODEL_MATRIX[3].xyz;
	whim = fract(sin(dot(o.xz, vec2(12.9898, 78.233))) * 43758.5453);
	tint = 0.92 + 0.14 * whim;
}

void fragment() {
	float up = 1.0 - UV.y; // the importer turns v over
	float cls = COLOR.a;
	vec3 c = max(COLOR.rgb, vec3(0.0));
	vec2 at = vec2(lpos.x + lpos.z * 0.83, lpos.y + lpos.x * 0.21) + whim * 7.0;
	float big = texture(noise_tex, at * 0.16).r;
	float mid = texture(noise_tex, at * 0.55 + 0.37).r;
	float fine = texture(noise_tex, at * 2.7).r;
	float r = 0.92;
	float m = 0.0;
	vec3 nm = vec3(0.5, 0.5, 1.0);
	float depth = 1.0;
	if (cls > 0.93) {
		vec2 u = vec2(UV.x * 0.55, UV.y * 0.98);
		c *= texture(wood_tex, u).rgb * 2.1 * mix(0.8, 1.15, mid);
		nm = texture(wood_nrm, u).rgb;
	} else if (cls > 0.81) {
		// Split boards gone grey; the wet hollows of the roof keep moss.
		vec3 s = texture(shingle_tex, UV).rgb;
		float moss = smoothstep(0.56, 0.74, mid * 0.55 + big * 0.45);
		s = mix(s, s * vec3(0.66, 0.80, 0.40), moss * 0.75);
		c *= s * 1.2 * mix(0.68, 1.12, big);
		nm = texture(shingle_nrm, UV).rgb;
		r = 0.95;
	} else if (cls > 0.68) {
		// Sheet iron keeps its paint on the whole and rusts in runs from the seams.
		float painted = smoothstep(1.05, 1.25, c.g / max(c.r, 0.01));
		float rust = painted * smoothstep(0.58, 0.72, fine * 0.35 + mid * 0.65);
		c = mix(c * 0.55, c * vec3(1.15, 1.0, 0.95), smoothstep(0.3, 0.7, mid)) * mix(0.75, 1.25, fine);
		c = mix(c, vec3(0.19, 0.085, 0.04) * mix(0.6, 1.3, fine) * (0.4 + dot(COLOR.rgb, vec3(1.6))), rust * 0.6);
		r = mix(0.62, 0.92, rust);
		m = 0.25;
	} else if (cls > 0.56) {
		vec2 u = vec2(UV.x * 0.80, -up * 1.43);
		c *= texture(brick_tex, u).rgb * 1.25 * mix(0.72, 1.1, mid);
		nm = texture(brick_nrm, u).rgb;
		r = 0.96;
	} else if (cls > 0.42) {
		// Paint that lets go of the wood in flakes along the grain.
		vec2 u = vec2(UV.x * 0.55, UV.y * 0.98);
		vec3 wd = texture(wood_tex, u).rgb;
		float l = dot(wd, vec3(0.33));
		float gone_paint = smoothstep(0.62, 0.70, fine * 0.35 + mid * 0.35 + (1.0 - l) * 0.42);
		c = mix(c * mix(0.72, 1.12, mid) * (0.75 + l * 0.6), wd * 0.62 * dot(COLOR.rgb, vec3(1.6)), gone_paint);
		nm = texture(wood_nrm, u).rgb;
		depth = 0.7;
		r = mix(0.62, 0.92, gone_paint);
	} else if (cls > 0.29) {
		c = c * mix(0.6, 1.5, big);
		r = 0.12 + 0.2 * fine;
		// An oil lamp on the table behind a drawn curtain: brighter low down, and not in every window alike.
		float pane = fract(sin(dot(floor(lpos.xz / 0.9), vec2(41.3, 17.7))) * 9341.7);
		EMISSION = vec3(1.0, 0.50, 0.16) * lamp * mix(0.35, 1.5, pane) * mix(0.55, 1.1, fine) * 0.9;
	} else if (cls > 0.21) {
		// Lime on brick: it peels where water stands and under the cornices, course by course.
		vec2 u = vec2(UV.x * 0.30, -up * 0.45) + vec2(floor(whim * 9.0) * 0.17, 0.0);
		vec2 ub = vec2(UV.x * 0.80, -up * 1.43);
		vec4 lime = texture(lime_tex, u);
		vec3 bk = texture(brick_tex, ub).rgb;
		float worn = (1.0 - smoothstep(0.15, 1.3, up + (mid - 0.5) * 1.4)) * 0.8;
		worn = max(worn, smoothstep(0.55, 0.66, big * 0.6 + mid * 0.4) * 0.85);
		float bare = smoothstep(0.0, 0.05, lime.a - mix(1.02, 0.02, worn));
		vec3 w = lime.rgb * mix(0.94, 1.04, dot(bk, vec3(0.9)));
		float streak = texture(noise_tex, vec2(UV.x * 0.8, up * 0.045)).r;
		w *= mix(vec3(1.0), vec3(0.66, 0.62, 0.54), smoothstep(0.50, 0.74, streak) * 0.42);
		w *= mix(vec3(1.0), vec3(0.62, 0.54, 0.43), (1.0 - smoothstep(0.1, 0.9, up + (fine - 0.5) * 0.4)) * 0.7);
		c *= mix(w * mix(0.86, 1.04, mid), bk * 1.15, bare);
		nm = mix(texture(lime_nrm, u).rgb, texture(brick_nrm, ub).rgb, mix(0.4, 1.0, bare));
		depth = mix(0.22, 1.0, bare);
		r = 0.95;
	} else if (cls > 0.12) {
		// Straw runs down the slope. Older thatch is grey, new patches are yellow, the north side mossy.
		vec2 u = vec2(up * 0.95, -UV.x * 0.80);
		vec3 s = texture(straw_tex, u).rgb;
		float l = dot(s, vec3(0.33));
		vec3 grey = vec3(l) * vec3(1.06, 0.99, 0.88);
		s = mix(s, grey, smoothstep(0.35, 0.62, big) * 0.65);
		float moss = smoothstep(0.55, 0.72, mid * 0.6 + big * 0.4) * (1.0 - l);
		s = mix(s, s * vec3(0.72, 0.88, 0.45), moss * 0.7);
		c *= pow(s, vec3(1.18)) * 1.45 * mix(0.70, 1.12, mid);
		nm = texture(straw_nrm, u).rgb;
		depth = 0.9;
		r = 0.97;
	} else if (cls > 0.04) {
		vec2 u = vec2(UV.x * 0.30, -up * 0.45) + vec2(floor(whim * 9.0) * 0.17, 0.0);
		vec4 lime = texture(lime_tex, u);
		vec3 clay = texture(clay_tex, u).rgb;
		float white = smoothstep(0.80, 0.90, dot(COLOR.rgb, vec3(0.3333)) / max(0.02, max(COLOR.r, max(COLOR.g, COLOR.b)))); // coloured clay has no lime to lose
		// Lime falls where rain splashes and where water runs off; elsewhere the women put it back every spring.
		float worn = 1.0 - smoothstep(0.25, 1.05, up + (mid - 0.5) * 0.9);
		worn = max(worn * white, white * smoothstep(0.56, 0.70, big * 0.65 + mid * 0.35) * 0.8);
		float bare = smoothstep(0.0, 0.05, lime.a - mix(1.02, 0.02, worn)) ;
		vec3 w = lime.rgb * 1.02;
		float streak = texture(noise_tex, vec2(UV.x * 0.9, up * 0.05)).r;
		w *= mix(vec3(1.0), vec3(0.80, 0.74, 0.64), smoothstep(0.50, 0.72, streak) * 0.55);
		float splash = (1.0 - smoothstep(0.1, 0.75, up + (fine - 0.5) * 0.35)) * white;
		w *= mix(vec3(1.0), vec3(0.62, 0.52, 0.40), splash * 0.75);
		w *= mix(0.9, 1.05, mid);
		c *= mix(w, clay * 0.86, bare);
		nm = texture(lime_nrm, u).rgb;
		nm.xy = mix(vec2(0.5), nm.xy, mix(0.3, 1.0, max(bare, worn)) * mix(0.35, 1.0, white));
		r = 0.95;
	} else {
		c *= mix(0.55, 1.35, fine) * mix(0.8, 1.15, mid);
		r = 0.97;
	}
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = depth;
	ALBEDO = c * tint * mix(1.0, 0.62, wet);
	ROUGHNESS = mix(r, 0.45, wet);
	METALLIC = m;
	SPECULAR = 0.25;
}
