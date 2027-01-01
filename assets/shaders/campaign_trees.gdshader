shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;
// One tree of the woods: a photograph of the game's own trees that always turns to the camera.
uniform sampler2D sheet : source_color, filter_linear_mipmap, repeat_disable;
uniform float snow = 0.0;
uniform float grown = 1.0;  // they sink into the ground as the camera backs off
varying vec2 cut;
varying float tone;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[1].xyz) * grown;
	vec3 right = normalize(INV_VIEW_MATRIX[0].xyz);
	vec3 up = normalize(mix(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[1].xyz, 0.55));
	vec3 w = foot + (right * VERTEX.x + up * (VERTEX.y + 0.44)) * s;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	cut = vec2((UV.x + INSTANCE_CUSTOM.x) * 0.25, UV.y);
	tone = INSTANCE_CUSTOM.y;
	NORMAL = normalize((inverse(MODEL_MATRIX) * vec4(normalize(vec3(0.0, 1.0, 0.0) + right * VERTEX.x * 0.7), 0.0)).xyz);
}

void fragment() {
	vec4 t = textureLod(sheet, cut, max(textureQueryLod(sheet, cut).x - 1.0, 0.0));
	if (t.a < 0.38) discard;
	vec3 c = t.rgb / max(t.a, 0.4);
	c = mix(c, vec3(0.62, 0.68, 0.74), snow * smoothstep(0.75, 0.15, UV.y) * 0.75);
	ALBEDO = mix(c, vec3(dot(c, vec3(0.33))) * vec3(0.95, 1.05, 0.62), 0.45) * 0.62 * tone * (0.45 + 0.55 * (1.0 - UV.y));
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
