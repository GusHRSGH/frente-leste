shader_type spatial;
render_mode unshaded, blend_mul, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
// The shade of the clouds that drift over the field, laid over everything solid in one pass (LivingLight).
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D banks : filter_linear_mipmap, repeat_enable;
uniform vec2 drift = vec2(0.0);  // how far the wind has carried them, in metres
uniform float deep = 0.3;        // how much light a thick cloud takes away
uniform float gleam = 0.1;       // how much brighter it is where the sun comes through

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float d = texture(depth_tex, SCREEN_UV).r;
	vec3 mul = vec3(1.0);
	if (d > 0.0) {
		vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
		v.xyz /= v.w;
		vec2 at = (INV_VIEW_MATRIX * vec4(v.xyz, 1.0)).xz - drift;
		float n = texture(banks, at / 260.0).r * 0.72 + texture(banks, at.yx / 97.0 + 0.31).r * 0.28;
		float shade = smoothstep(0.42, 0.62, n);
		// What the shade keeps is the light of the sky, a little bluer than the sun.
		vec3 there = mix(vec3(1.0 + gleam), vec3(1.0 - deep) * vec3(0.985, 1.0, 1.03), shade);
		mul = mix(there, vec3(1.0), smoothstep(380.0, 760.0, length(v.xyz)));
	}
	ALBEDO = mul;
	ALPHA = 1.0;
}
