shader_type spatial;
render_mode cull_disabled;
// One material for every prop made by tools/blender/props/ww2_props.py. The vertex colour is
// the base colour with its shade baked in; the vertex alpha says what it is made of
// (1 wood, 0.75 rust, 0.5 paint, 0.25 cloth, 0.17 thatch, 0 earth). Fine grain comes from shared textures.
uniform sampler2D earth_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D straw_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float wet : hint_range(0.0, 1.0) = 0.0;
uniform float near : hint_range(0.0, 1.0) = 0.0; // seen from an arm's length: finer rust, some sheen
varying vec3 lpos;
varying vec3 lnor;
varying float tint;

void vertex() {
	lpos = VERTEX;
	lnor = NORMAL;
	vec3 o = MODEL_MATRIX[3].xyz;
	tint = 0.9 + 0.2 * fract(sin(dot(o.xz, vec2(12.9898, 78.233))) * 43758.5453);
}

vec3 tri(sampler2D t, vec3 p, vec3 w) {
	return texture(t, p.zy).rgb * w.x + texture(t, p.xz).rgb * w.y + texture(t, p.xy).rgb * w.z;
}

void fragment() {
	vec3 w = pow(abs(lnor), vec3(4.0));
	w /= w.x + w.y + w.z;
	float cls = COLOR.a;
	vec3 c = COLOR.rgb;
	float n = tri(noise_tex, lpos * 0.9, w).r;
	float fine = tri(noise_tex, lpos * 4.1, w).r;
	float r = 0.9;
	float m = 0.0;
	if (cls > 0.87) {
		// Along the grain: UV.x runs down the board, in metres.
		vec3 g = texture(grain_tex, vec2(UV.x * 0.42, UV.y * 1.9)).rgb;
		c *= mix(0.42, 1.5, g.r) * mix(0.82, 1.1, n) * (1.0 - g.g * 0.55);
		c = mix(c, vec3(dot(c, vec3(0.333))) * vec3(1.12, 1.03, 0.92), 0.3 * smoothstep(0.35, 0.7, g.r));
	} else if (cls > 0.62) {
		c = mix(c * 0.55, c * vec3(1.15, 1.0, 0.95), smoothstep(0.3, 0.7, n)) * mix(0.75, 1.25, fine);
		r = 0.82;
		m = 0.25;
	} else if (cls > 0.37) {
		float worn = smoothstep(0.66, 0.74, n * 0.6 + fine * 0.4);
		c = mix(c * mix(0.82, 1.15, n), vec3(0.1, 0.05, 0.028), worn);
		r = mix(0.6, 0.85, worn);
	} else if (cls > 0.21) {
		c *= mix(0.7, 1.25, fine);
		r = 0.97;
	} else if (cls > 0.1) {
		vec3 s = texture(straw_tex, vec2(UV.y * 0.55, -UV.x * 0.62)).rgb;
		c *= clamp(pow(dot(s, vec3(0.3, 0.6, 0.1)), 1.6) * 4.0, 0.22, 1.7) * mix(0.8, 1.15, n);
		c = mix(c, c * vec3(0.72, 1.0, 0.55), smoothstep(0.02, 0.12, s.g - s.r) * 0.6);
		r = 0.98;
	} else {
		float g = pow(dot(tri(earth_tex, lpos * 0.7, w), vec3(0.33)), 2.2);
		c *= mix(0.55, 1.6, smoothstep(0.05, 0.4, g));
		r = 0.97;
	}
	if (near > 0.0) {
		float grit = tri(noise_tex, lpos * 9.0, w).r;
		if (cls > 0.62 && cls <= 0.87) {
			c = COLOR.rgb * mix(0.72, 1.18, grit) * mix(vec3(1.0), vec3(1.05, 0.86, 0.70), smoothstep(0.56, 0.70, n));
			r = mix(0.36, 0.62, grit);
			m = 0.6;
		} else if (cls > 0.37 && cls <= 0.62) {
			float scratch = smoothstep(0.67, 0.72, fine * 0.55 + grit * 0.45);
			c = mix(COLOR.rgb * mix(0.86, 1.10, grit), vec3(0.16, 0.155, 0.15), scratch * 0.55);
			r = mix(0.40, 0.55, grit);
		} else if (cls > 0.21 && cls <= 0.37) {
			// woven: warp and weft
			vec2 th = vec2(lpos.x + lpos.y * 0.6, lpos.z + lpos.y * 0.6) * 900.0;
			c = COLOR.rgb * mix(0.72, 1.22, grit) * (0.90 + 0.10 * sin(th.x) * sin(th.y));
		}
	}
	ALBEDO = c * tint * mix(1.0, 0.62, wet);
	ROUGHNESS = mix(r, 0.45, wet);
	METALLIC = m;
	SPECULAR = 0.3;
}
