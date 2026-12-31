shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, world_vertex_coords;
// A round in flight: a hot point that draws a short fading tail behind it. The strip turns to the camera round
// its own line, and far off it grows no thinner than a pixel or so but fainter instead.
varying float thin;

void vertex() {
	vec3 along = MODEL_MATRIX[2].xyz;
	float w = length(MODEL_MATRIX[0].xyz);
	vec3 p = MODEL_MATRIX[3].xyz + along * (UV.y - 0.5);
	vec3 to = CAMERA_POSITION_WORLD - p;
	float ww = max(w, length(to) * 0.0017);
	thin = w / ww;
	vec3 side = cross(along, to);
	VERTEX = p + side / max(length(side), 0.0001) * (UV.x - 0.5) * ww;
}

void fragment() {
	float x = (UV.x - 0.5) * 2.0;
	float core = exp(-x * x * 5.0) * (1.0 - x * x);
	float tail = smoothstep(0.0, 0.05, UV.y) * pow(1.0 - UV.y, 1.7);
	ALBEDO = mix(vec3(1.0, 0.36, 0.09), vec3(1.0, 0.86, 0.60), core * tail) * 2.6;
	ALPHA = clamp(core * tail * sqrt(thin), 0.0, 1.0);
}
