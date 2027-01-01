shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// The clouds over the campaign map: thin veils from high up, gone when the camera comes down through them.
uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 drift = vec2(0.0);
uniform float cloudy = 0.35;
uniform float seen = 1.0;
uniform vec3 lit = vec3(0.8);
varying vec2 at;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
void fragment() {
	vec2 p = at - drift;
	float big = texture(noise, p / 760.0).r * 0.66 + texture(noise, p.yx / 330.0 + 0.3).r * 0.34;
	float fine = texture(noise, p / 71.0 + TIME * 0.0006).r;
	float d = smoothstep(0.60 - cloudy * 0.34, 1.02 - cloudy * 0.34, big + (fine - 0.5) * 0.13);
	float sun = texture(noise, (p + vec2(9.0, 7.0)) / 760.0).r * 0.66 + texture(noise, (p + vec2(9.0, 7.0)).yx / 330.0 + 0.3).r * 0.34;
	ALBEDO = lit * mix(0.72, 1.12, clamp(0.5 + (big - sun) * 9.0 + (fine - 0.5) * 0.5, 0.0, 1.0));
	vec2 m = abs(at - 585.0);
	ALPHA = d * d * (3.0 - 2.0 * d) * seen * 0.50 * (1.0 - smoothstep(470.0, 640.0, max(m.x, m.y)));
}
