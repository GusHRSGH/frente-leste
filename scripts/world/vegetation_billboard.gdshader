shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

// Godot 4.3 Forward+ MultiMesh BILLBOARD_FIXED_Y shader for lush meadow grass & wheat:
// - Uses filter_linear (no aggressive mipmap alpha erosion that turns grass into dark dashes!)
// - Generous top-down pitch tilt (0.36) so tufts read as full lush foliage from overhead diorama angle.
// - Upward normals + warm olive/soil root blend => ZERO black bases or dark lines.

uniform sampler2D albedo_tex : source_color, filter_linear, repeat_disable;
uniform float alpha_scissor : hint_range(0.1, 0.9) = 0.36;
uniform vec3 ground_color : source_color = vec3(0.42, 0.44, 0.24);
uniform float pitch_tilt : hint_range(0.0, 0.55) = 0.36;
uniform float sway_amp : hint_range(0.0, 0.08) = 0.012;
uniform float roughness_val : hint_range(0.5, 1.0) = 0.92;

varying vec3 v_tint;
varying float v_height_t;

void vertex() {
	v_tint = COLOR.rgb;
	if (length(v_tint) < 0.05) {
		v_tint = vec3(1.0);
	}
	v_height_t = clamp(1.0 - UV.y, 0.0, 1.0);

	vec3 origin = MODEL_MATRIX[3].xyz;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	float sz = length(MODEL_MATRIX[2].xyz);

	vec3 cam_right = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	vec3 cam_fwd = normalize(vec3(INV_VIEW_MATRIX[2].x, 0.0, INV_VIEW_MATRIX[2].z));
	vec3 bill_up = normalize(vec3(0.0, 1.0, 0.0) + cam_fwd * pitch_tilt);
	vec3 bill_fwd = normalize(cross(cam_right, bill_up));

	mat4 bill_model = mat4(
		vec4(cam_right * sx, 0.0),
		vec4(bill_up * sy, 0.0),
		vec4(bill_fwd * sz, 0.0),
		vec4(origin, 1.0)
	);
	MODELVIEW_MATRIX = VIEW_MATRIX * bill_model;

	float sway = sin(TIME * 0.85 + origin.x * 0.25 + origin.z * 0.18) * sway_amp * v_height_t;
	VERTEX.x += sway;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;

	vec3 base_tinted = tex.rgb * v_tint * 1.38;
	float root_blend = smoothstep(0.0, 0.34, v_height_t);
	vec3 col = mix(mix(ground_color * 1.12, base_tinted, 0.55), base_tinted, root_blend);

	ALBEDO = clamp(col, vec3(0.22, 0.24, 0.12), vec3(0.88));
	ROUGHNESS = roughness_val;
	SPECULAR = 0.05;
	BACKLIGHT = ALBEDO * 0.28;
}
