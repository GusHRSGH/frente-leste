class_name MaterialLibrary
extends RefCounted
## Centralized matte PBR material & texture library for all architecture, ruins,
## fences, walls, roofs and sandbags across the entire game.
##
## Uses World-Space Triplanar Mapping (uv1_triplanar + uv1_world_triplanar) with real
## 512x512 tileable Albedo + Normal maps from res://assets/textures/architecture/,
## ground-contact grime/AO, and matte military roughness (0.85..0.95).

const ARCH_DIR := "res://assets/textures/architecture/"
static var _mat_cache: Dictionary = {}
static var _struct_mat: ShaderMaterial = null

const TRIPLANAR_ARCH_SHADER := """
shader_type spatial;
render_mode cull_back, depth_draw_opaque;

uniform sampler2D tex_plaster : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D nor_plaster : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_brick   : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D nor_brick   : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_log     : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D nor_log     : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_roof    : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D nor_roof    : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_fence   : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D nor_fence   : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_sandbag : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D nor_sandbag : hint_normal, filter_linear_mipmap, repeat_enable;

varying vec3 wpos;
varying vec3 wnorm;
varying float lpos_y;

float h21a(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

vec3 tri_sample(sampler2D t, vec3 p, vec3 n, float scale) {
	vec3 w = pow(max(abs(n), vec3(0.0001)), vec3(4.0));
	w /= max(w.x + w.y + w.z, 0.0001);
	return texture(t, p.zy * scale).rgb * w.x
		+ texture(t, p.xz * scale).rgb * w.y
		+ texture(t, p.xy * scale).rgb * w.z;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	lpos_y = VERTEX.y;
}

void fragment() {
	vec3 vc = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	vec3 n = normalize(wnorm);
	float horiz = step(0.62, abs(n.y));
	float bright = max(vc.r, max(vc.g, vc.b));
	float sat = bright - min(vc.r, min(vc.g, vc.b));

	vec3 alb_tex;
	vec3 nor_tex;
	float rough_out = 0.89;

	if (horiz > 0.5) {
		// Roofs, floors & horizontal sandbag tops
		if (vc.r > vc.b * 1.35 && vc.g > vc.b * 1.20 && bright > 0.14 && bright < 0.36) {
			alb_tex = tri_sample(tex_sandbag, wpos, n, 0.95);
			nor_tex = tri_sample(nor_sandbag, wpos, n, 0.95);
			rough_out = 0.95;
		} else {
			alb_tex = tri_sample(tex_roof, wpos, n, 0.44);
			nor_tex = tri_sample(nor_roof, wpos, n, 0.44);
			rough_out = 0.92;
		}
	} else {
		// Vertical walls, fences, brick chimneys, logs & sandbags
		if (bright > 0.46 && sat < 0.18) {
			// Peeling weathered plaster / whitewashed khata wall
			alb_tex = tri_sample(tex_plaster, wpos, n, 0.36);
			nor_tex = tri_sample(nor_plaster, wpos, n, 0.36);
			rough_out = 0.90;
		} else if (vc.r > vc.g * 1.32 && vc.r > vc.b * 1.45) {
			// Worn brick wall / chimney
			alb_tex = tri_sample(tex_brick, wpos, n, 0.48);
			nor_tex = tri_sample(nor_brick, wpos, n, 0.48);
			rough_out = 0.88;
		} else if (vc.r > vc.b * 1.38 && vc.g > vc.b * 1.22 && bright > 0.16 && bright < 0.34) {
			// Coarse burlap sandbags
			alb_tex = tri_sample(tex_sandbag, wpos, n, 0.95);
			nor_tex = tri_sample(nor_sandbag, wpos, n, 0.95);
			rough_out = 0.95;
		} else if (sat < 0.08 && bright < 0.32) {
			// Weathered fence wood / stone wall
			alb_tex = tri_sample(tex_fence, wpos, n, 0.55);
			nor_tex = tri_sample(nor_fence, wpos, n, 0.55);
			rough_out = 0.92;
		} else {
			// Rustic horizontal timber / logs
			alb_tex = tri_sample(tex_log, wpos, n, 0.42);
			nor_tex = tri_sample(nor_log, wpos, n, 0.42);
			rough_out = 0.88;
		}
	}

	// Preserve strong PBR detail while respecting building vertex color hue
	float luma = dot(alb_tex, vec3(0.299, 0.587, 0.114));
	vec3 detail_col = mix(vc * (alb_tex / max(luma, 0.22)), alb_tex * (0.55 + vc * 1.15), 0.52);

	// Ground-contact grime / AO darkening at base touching earth + subtle weathering streaks
	float base_ao = mix(0.64, 1.0, smoothstep(0.0, 0.85, max(0.0, lpos_y)));
	float streak = 1.0 - 0.10 * h21a(floor(vec2(wpos.x * 2.4 + wpos.z * 2.4, 1.0))) * (1.0 - horiz);
	float bld_var = 0.90 + 0.18 * h21a(floor(wpos.xz * 0.14));

	ALBEDO = clamp(detail_col * base_ao * streak * bld_var, vec3(0.045), vec3(0.82));
	NORMAL_MAP = nor_tex;
	NORMAL_MAP_DEPTH = 0.85;
	ROUGHNESS = rough_out;
	SPECULAR = 0.12;
}
"""


static func _load_tex(fn: String) -> Texture2D:
	var p := ARCH_DIR + fn
	if ResourceLoader.exists(p):
		return load(p) as Texture2D
	push_warning("[MaterialLibrary] Missing architecture texture: %s" % p)
	return null


## Unified world-triplanar PBR ShaderMaterial for Structures (buildings, ruins, fences, sandbags).
static func build_structures_shader_material() -> ShaderMaterial:
	if _struct_mat != null:
		return _struct_mat
	var sh := Shader.new()
	sh.code = TRIPLANAR_ARCH_SHADER
	var sm := ShaderMaterial.new()
	sm.shader = sh
	var pairs := {
		"tex_plaster": "plaster_hq_albedo.jpg" if ResourceLoader.exists(ARCH_DIR + "plaster_hq_albedo.jpg") else "plaster_albedo.png",
		"nor_plaster": "plaster_hq_normal.jpg" if ResourceLoader.exists(ARCH_DIR + "plaster_hq_normal.jpg") else "plaster_normal.png",
		"tex_brick": "brick_albedo.png", "nor_brick": "brick_normal.png",
		"tex_log": "wood_planks_hq_albedo.jpg" if ResourceLoader.exists(ARCH_DIR + "wood_planks_hq_albedo.jpg") else "log_wood_albedo.png",
		"nor_log": "wood_planks_hq_normal.jpg" if ResourceLoader.exists(ARCH_DIR + "wood_planks_hq_normal.jpg") else "log_wood_normal.png",
		"tex_roof": "roof_hq_albedo.jpg" if ResourceLoader.exists(ARCH_DIR + "roof_hq_albedo.jpg") else "roof_tile_albedo.png",
		"nor_roof": "roof_hq_normal.jpg" if ResourceLoader.exists(ARCH_DIR + "roof_hq_normal.jpg") else "roof_tile_normal.png",
		"tex_fence": "fence_wood_albedo.png", "nor_fence": "fence_wood_normal.png",
		"tex_sandbag": "sandbag_burlap_albedo.jpg" if ResourceLoader.exists(ARCH_DIR + "sandbag_burlap_albedo.jpg") else "sandbag_albedo.png",
		"nor_sandbag": "sandbag_burlap_normal.jpg" if ResourceLoader.exists(ARCH_DIR + "sandbag_burlap_normal.jpg") else "sandbag_normal.png",
	}
	for k in pairs.keys():
		var t := _load_tex(str(pairs[k]))
		if t != null:
			sm.set_shader_parameter(k, t)
	_struct_mat = sm
	return _struct_mat


## Ready-to-use World-Triplanar StandardMaterial3D for standalone boxes/walls (village.gd, props).
static func get_triplanar_material(kind: String, tint: Color = Color.WHITE, uv_scale: float = 0.42) -> StandardMaterial3D:
	var key := "%s_%s_%.2f" % [kind, tint.to_html(false), uv_scale]
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE * uv_scale
	mat.roughness = 0.94 if kind == "sandbag" else 0.89
	mat.metallic = 0.02
	const PBR_DIR := "res://assets/textures/pbr_cc0/"
	const NAMA_DIR := "res://assets/textures/namaqualand/"
	var alb_path := ARCH_DIR + kind + "_albedo.png"
	var nor_path := ARCH_DIR + kind + "_normal.png"
	match kind:
		"plaster":
			if ResourceLoader.exists(ARCH_DIR + "plaster_hq_albedo.jpg"):
				alb_path = ARCH_DIR + "plaster_hq_albedo.jpg"
				nor_path = ARCH_DIR + "plaster_hq_normal.jpg"
		"wood", "log_wood":
			if ResourceLoader.exists(ARCH_DIR + "wood_planks_hq_albedo.jpg"):
				alb_path = ARCH_DIR + "wood_planks_hq_albedo.jpg"
				nor_path = ARCH_DIR + "wood_planks_hq_normal.jpg"
		"roof_tile":
			if ResourceLoader.exists(ARCH_DIR + "roof_hq_albedo.jpg"):
				alb_path = ARCH_DIR + "roof_hq_albedo.jpg"
				nor_path = ARCH_DIR + "roof_hq_normal.jpg"
		"thatch":
			if ResourceLoader.exists(PBR_DIR + "grass_dry_albedo.jpg"):
				alb_path = PBR_DIR + "grass_dry_albedo.jpg"
				nor_path = PBR_DIR + "grass_dry_normal.jpg"
		"concrete":
			if ResourceLoader.exists(NAMA_DIR + "rock_face_albedo.jpg"):
				alb_path = NAMA_DIR + "rock_face_albedo.jpg"
				nor_path = NAMA_DIR + "rock_face_normal.jpg"
		"sandbag":
			if ResourceLoader.exists(ARCH_DIR + "sandbag_burlap_albedo.jpg"):
				alb_path = ARCH_DIR + "sandbag_burlap_albedo.jpg"
				nor_path = ARCH_DIR + "sandbag_burlap_normal.jpg"
	if ResourceLoader.exists(alb_path):
		mat.albedo_texture = load(alb_path) as Texture2D
	if ResourceLoader.exists(nor_path):
		mat.normal_enabled = true
		mat.normal_texture = load(nor_path) as Texture2D
		mat.normal_scale = 1.25 if kind == "sandbag" else 0.95
	if kind == "sandbag" and ResourceLoader.exists(ARCH_DIR + "sandbag_burlap_roughness.jpg"):
		mat.roughness_texture = load(ARCH_DIR + "sandbag_burlap_roughness.jpg") as Texture2D
	_mat_cache[key] = mat
	return mat
