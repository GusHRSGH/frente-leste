extends RefCounted
## Height-mapped ground for the 300 x 300 m battlefield.
## Heights are sampled every metre; gameplay (soldier feet, cover, grenades) and the
## collision shape both use the same samples, so what you see is what blocks bullets.
## Rolling ground, a low ridge in front of each start line, a ravine running across
## the map, shell craters, wheat fields and woods.

var HALF := 150.0
var STEP := 1.0
var N := 301  # samples per side (1 m spacing)
const MASK_WORLD := 1

const C_GRASS := Color(0.18, 0.27, 0.11)
const C_GRASS2 := Color(0.28, 0.33, 0.13)
const C_MUD := Color(0.21, 0.16, 0.11)
const C_ROAD := Color(0.32, 0.27, 0.19)
const C_FIELD := Color(0.46, 0.40, 0.17)
const C_WOOD := Color(0.13, 0.19, 0.08)
const C_RAVINE := Color(0.19, 0.16, 0.11)

## The ravine follows this line (west to east, south of the village).
## The whole map is mirrored across x = 0 so neither side gets better ground.
var RAVINE: Array = []
const RAVINE_HALF_W := 10.0
var RAVINE_DEPTH := 4.5

## Areas: wheat fields and woods (x0, z0, x1, z1).
var FIELDS: Array = []
var WOODS: Array = []

## Flat ground for buildings: centre and radius.
var FLATS: Array = []
## Sunflowers (taller than a man), orchards and side lanes, on the generated maps.
var TALL: Array = []
var crops: CropMap = null  # where the wheat stands and what has been trodden down
var ORCHARDS: Array = []
var ROADS: Array = []
## Forest maps: woods everywhere except clearings (circles [centre, r]), meadows (rects),
## roads and yards. Swamps and thickets are circles too.
var FOREST := false
var CLEARINGS: Array = []
var MEADOWS: Array = []
var SWAMPS: Array = []
var THICKETS: Array = []
var RIDGE_X := 95.0
var layout: Dictionary = {}
var zone_map: ZoneMap = null
var road_net: RoadNetwork = null
var blueprint: MapBlueprint = null

var heights := PackedFloat32Array()
var craters: Array = []
var _noise := FastNoiseLite.new()
var _noise2 := FastNoiseLite.new()


var material: Material
var snowbank_mat: ShaderMaterial = null
var _snowbank_root: Node3D = null
var _snowbank_mi: MeshInstance3D = null
var _dyn_craters: Array[Vector3] = []

const TEX_DIR := "res://assets/textures/world/"
const TERRAIN_SHADER := """
shader_type spatial;
render_mode cull_back, depth_draw_opaque;
uniform sampler2D tex_grass : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D nor_grass : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_grass_dry : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D nor_grass_dry : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_road : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D nor_road : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_mud : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D nor_mud : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_rubble : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_crater_earth : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_cliff_rock : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D nor_cliff_rock : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_asphalt_cracked : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_snow_fresh : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D nor_snow_fresh : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rou_snow_fresh : filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_snow_trampled : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D nor_snow_trampled : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rou_snow_trampled : filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_snow_aerial : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D nor_snow_aerial : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rou_snow_aerial : filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_scars : filter_linear, repeat_disable;
uniform sampler2D tex_blood_wet : filter_linear, repeat_disable;
uniform sampler2D tex_pools : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D road_sdf_map : filter_linear, repeat_disable;
uniform bool has_road_sdf = false;
uniform float map_half = 150.0;
uniform float wet = 0.0;
uniform float low_eye = 0.0; // 1 = seen from a man's height, where a low sun makes a mirror of every wet spot
uniform float is_winter_biome = 0.0;

// Intelligent Relief & Triplanar Rock parameters (driven by TerrainReliefConfig)
uniform float mid_slope_start = 0.11;
uniform float rock_slope_start = 0.23;
uniform float rock_slope_full = 0.48;
uniform float altitude_rock_boost = 0.012;
uniform float altitude_rock_base_m = 5.5;
uniform float triplanar_scale = 0.17;
uniform float triplanar_sharpness = 4.5;
uniform float cliff_ao_strength = 0.34;
uniform vec3 rock_tint = vec3(0.34, 0.33, 0.30);

varying vec3 wpos;
uniform sampler2D pit_map : filter_nearest, repeat_disable;  // foxholes: the middle of the one in each half metre, see Foxholes
uniform bool has_pits = false;
varying vec3 wnorm;
uniform bool has_fields = false;
uniform sampler2D plan_map : filter_linear_mipmap, repeat_disable;  // see GroundPlan
uniform bool has_plan = false;

float h21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = h21(i);
	float b = h21(i + vec2(1.0, 0.0));
	float c = h21(i + vec2(0.0, 1.0));
	float d = h21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
float fbm3(vec2 p) {
	float v = 0.0;
	v += 0.52 * vnoise(p);
	v += 0.31 * vnoise(p * 2.07 + vec2(13.4, 7.1));
	v += 0.17 * vnoise(p * 4.19 + vec2(27.8, 19.3));
	return v;
}
vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy) * 2.0 - 1.0;
}
float gnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float a = dot(hash22(i + vec2(0.0, 0.0)), f - vec2(0.0, 0.0));
	float b = dot(hash22(i + vec2(1.0, 0.0)), f - vec2(1.0, 0.0));
	float c = dot(hash22(i + vec2(0.0, 1.0)), f - vec2(0.0, 1.0));
	float d = dot(hash22(i + vec2(1.0, 1.0)), f - vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y) * 0.5 + 0.5;
}
float gfbm(vec2 p) {
	mat2 m2 = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	float v = 0.0;
	float amp = 0.50;
	for (int i = 0; i < 4; i++) {
		v += amp * gnoise(p);
		p = m2 * p * 2.03 + vec2(17.1, 31.7);
		amp *= 0.50;
	}
	return v;
}
// Pure organic domain-warped wind-carved snowdrifts & snow pillows (ZERO periodic sine/corduroy stripes!)
float snow_drift_h(vec2 p) {
	vec2 wp = p * 0.044;
	vec2 wd = vec2(gfbm(wp + vec2(2.3, 6.7)), gfbm(wp + vec2(8.1, 1.9))) - 0.5;
	vec2 wd2 = vec2(gfbm(wp * 2.15 + wd * 1.65 + vec2(5.4, 1.2)), gfbm(wp * 2.15 + wd * 1.65 + vec2(1.9, 6.3))) - 0.5;
	float macro_drift = gfbm(wp * 0.88 + wd * 1.85);
	float meso_pillow = gfbm(p * 0.115 + wd * 1.60 + wd2 * 1.20);
	float micro_crust = gfbm(p * 0.27 + wd2 * 1.15);
	return macro_drift * 0.50 + meso_pillow * 0.34 + micro_crust * 0.16;
}
//CROPS//
vec3 triplanar_rock(sampler2D t, vec3 p, vec3 n, float sc, float sharp) {
	vec3 w = pow(max(abs(n), vec3(0.0001)), vec3(sharp));
	w /= max(w.x + w.y + w.z, 0.0001);
	vec3 tx = texture(t, p.zy * sc).rgb;
	vec3 ty = texture(t, p.xz * sc).rgb;
	vec3 tz = texture(t, p.xy * sc).rgb;
	return tx * w.x + ty * w.y + tz * w.z;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	if (has_pits) {
		ivec2 cell = ivec2(mod(floor(wpos.xz * 2.0), 256.0));
		if (distance(wpos.xz, texelFetch(pit_map, cell, 0).rg) < 0.66) {
			discard;
		}
	}
	vec3 n = normalize(wnorm);

	// 1. Crisp dual-scale rotated anti-tiling world-space sampling (Poly Haven CC0 temperate PBR)
	vec2 uv1 = wpos.xz * 0.24;
	mat2 rot37 = mat2(vec2(0.7986, -0.6018), vec2(0.6018, 0.7986));
	vec2 uv2 = (rot37 * wpos.xz) * 0.085 + vec2(0.37, 0.71);

	// Macro organic field patches (domain-warped 3-octave fBM + elevation moisture gradient)
	vec2 mp = wpos.xz * 0.011;
	vec2 warp = vec2(fbm3(mp + vec2(4.1, 2.3)), fbm3(mp + vec2(9.7, 6.2))) - 0.5;
	float macro_n = fbm3(mp + warp * 1.85);
	float elev_dry = clamp(wpos.y * 0.038, -0.18, 0.24);
	float dry_k = smoothstep(0.28, 0.78, macro_n + elev_dry);

	// Blend lush European meadow grass with sunlit autumn golden grass
	float cam_dist = length(CAMERA_POSITION_WORLD - wpos);
	float far_k = smoothstep(45.0, 105.0, cam_dist);
	vec3 g_lush = mix(texture(tex_grass, uv1).rgb, texture(tex_grass, uv2).rgb, 0.42);
	vec3 ng_lush = mix(texture(nor_grass, uv1).rgb, texture(nor_grass, uv2).rgb, 0.42);
	vec3 g_dry = mix(texture(tex_grass_dry, uv1 * 1.05).rgb, texture(tex_grass_dry, uv2 * 1.02).rgb, 0.42);
	vec3 ng_dry = mix(texture(nor_grass_dry, uv1 * 1.05).rgb, texture(nor_grass_dry, uv2 * 1.02).rgb, 0.42);
	// From far away the repeats of the photographs show as squares: use their average instead.
	g_lush = mix(g_lush, textureLod(tex_grass, uv1, 8.0).rgb, far_k * 0.85);
	g_dry = mix(g_dry, textureLod(tex_grass_dry, uv1, 8.0).rgb, far_k * 0.85);
	vec3 g = mix(g_lush, g_dry, dry_k * 0.65);
	vec3 ng = mix(ng_lush, ng_dry, dry_k * 0.65);

	vec3 r_base = mix(texture(tex_road, wpos.xz * 0.28).rgb, texture(tex_road, uv2 * 1.65).rgb, 0.36);
	vec3 nr = mix(texture(nor_road, wpos.xz * 0.28).rgb, texture(nor_road, uv2 * 1.65).rgb, 0.36);
	vec3 m = mix(texture(tex_mud, uv1 * 1.22).rgb, texture(tex_mud, uv2 * 1.52).rgb, 0.44);
	m = mix(m, textureLod(tex_mud, uv1, 8.0).rgb, far_k * 0.7);
	vec3 nm = mix(texture(nor_mud, uv1 * 1.22).rgb, texture(nor_mud, uv2 * 1.52).rgb, 0.44);
	vec3 b = texture(tex_rubble, uv1 * 1.4).rgb;

	// Narrow, crisp rural twin-track dirt roads (eliminates giant blurry mud smears!)
	float edge_noise = fbm3(wpos.xz * 0.38);
	float road_raw = clamp(UV.x, 0.0, 1.0);
	vec4 lay = has_plan ? texture(plan_map, (wpos.xz + vec2(map_half)) / (map_half * 2.0)) : vec4(0.0);
	float ragged = (vnoise(wpos.xz * 1.3) - 0.5) * 0.6 + (vnoise(wpos.xz * 4.1) - 0.5) * 0.4;
	float verge_k = 0.0;
	float road_mask = smoothstep(0.46, 0.88, road_raw + (edge_noise - 0.5) * 0.16 * step(0.05, road_raw));
	// Two darker compacted wheel ruts with a lighter dusty/grassy ridge down the middle
	float track_center = smoothstep(0.76, 0.96, road_raw);
	float wheel_rut = smoothstep(0.52, 0.72, road_raw) * (1.0 - track_center * 0.65);
	vec3 r = mix(r_base * vec3(1.12, 1.04, 0.90), vec3(0.32, 0.26, 0.18), wheel_rut * 0.48);
	r = mix(r, g * 0.92, track_center * 0.35 * (0.5 + 0.5 * edge_noise));
	if (has_plan) {
		// A dirt road drawn from its real distance: worn earth, two ruts, grass left between them, trampled verges.
		float rd = lay.r + ragged * 0.2;
		road_mask = smoothstep(0.47, 0.6, rd);
		verge_k = smoothstep(0.12, 0.5, rd) * (1.0 - road_mask);
		float inner = (lay.r - 0.5) * 4.0;               // metres in from the edge
		float ruts = smoothstep(0.35, 0.75, inner) * (1.0 - smoothstep(1.15, 1.6, inner));
		float crown = smoothstep(1.55, 1.9, inner) * smoothstep(0.35, 0.65, edge_noise);
		float rl = dot(r_base, vec3(0.3, 0.5, 0.2));
		r = vec3(0.43, 0.375, 0.29) * mix(0.6, 1.3, smoothstep(0.1, 0.45, rl)) * (0.86 + 0.28 * fbm3(rot37 * wpos.xz * 0.4));
		r = mix(r, r * vec3(0.6, 0.56, 0.52), ruts * (0.55 + 0.4 * edge_noise));
		r = mix(r, g * 0.8, crown * 0.6);
	}

	vec3 tex = mix(g, r, road_mask);
	float yard_k = smoothstep(0.24, 0.62, lay.g + ragged * 0.42);
	float bed_k = smoothstep(0.3, 0.6, lay.b + ragged * 0.12);
	tex = mix(tex, m, clamp(UV.y * 0.75, 0.0, 0.85));
	tex = mix(tex, b, clamp(UV2.x, 0.0, 1.0));

	// 2. Deep cinematic cold European autumn olive-green -> warm golden straw (zero yellow washout!)
	vec3 lush_tint = vec3(0.80, 0.86, 0.60);
	vec3 dry_tint = vec3(0.98, 0.92, 0.66);
	vec3 macro_tint = mix(lush_tint, dry_tint, dry_k);

	// 3. Velvety high-frequency grass blade grain + subtle directional wind/plow streaks
	float micro_lod = 1.0 - smoothstep(85.0, 340.0, cam_dist);
	float grain_hi = vnoise(wpos.xz * 4.4) - 0.5;
	float grain_lo = vnoise(wpos.xz * 1.85 + vec2(0.0, wpos.x * 0.35)) - 0.5;
	float streak = vnoise(vec2(wpos.x * 0.45, wpos.z * 2.8)) - 0.5;
	float micro_mod = 1.0 + (grain_hi * 0.11 + grain_lo * 0.13 + streak * 0.07) * micro_lod;

	vec3 vc = COLOR.rgb * macro_tint * micro_mod;
	float tex_luma = dot(tex, vec3(0.299, 0.587, 0.114));
	vec3 detail_ratio = clamp(tex / max(tex_luma, 0.22), vec3(0.48), vec3(1.60));
	vec3 tinted_pbr = mix(tex * macro_tint * micro_mod * 1.14, vc * detail_ratio * 1.08, 0.66);
	vec3 col = mix(tinted_pbr, tex * 1.02, clamp(road_mask * 0.52 + UV.y * 0.38 + UV2.x * 0.45, 0.0, 0.72));

	// Summer dust: the textures and the tints together came out far too yellow and lime.
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(lum), col, mix(0.7, 0.62, clamp(UV.y * 1.5, 0.0, 1.0))) * mix(vec3(0.9, 0.97, 0.88), vec3(0.95, 0.93, 0.9), clamp(road_mask + UV.y, 0.0, 1.0));

	// Open country is not one lawn: grazed moss hollows, dry hay-ochre patches, subtle worn-earth trails, and wild steppe texture.
	float open_k = (1.0 - road_mask) * (1.0 - clamp(UV.y * 1.6, 0.0, 1.0));
	float patch_a = fbm3(wpos.xz * 0.055 + warp * 0.85);
	float patch_b = fbm3(wpos.xz * 0.019 + warp * 1.45 + vec2(8.3, 2.9));
	float dry_meadow = smoothstep(0.42, 0.76, patch_b + elev_dry * 0.55);
	float damp_hollow = smoothstep(0.45, 0.78, fbm3(wpos.xz * 0.028 - warp * 0.9 + vec2(21.4, 14.1)) - elev_dry * 0.65);
	// Blend real dry grass & forest-floor earth subtly into open steppe to kill flat green lawn look
	col = mix(col, g_dry * vec3(0.92, 0.84, 0.58) * micro_mod, dry_meadow * open_k * 0.46);
	col = mix(col, m * vec3(0.78, 0.86, 0.62), damp_hollow * open_k * 0.26);
	col *= mix(vec3(1.0), mix(vec3(0.72, 0.83, 0.63), vec3(1.22, 1.12, 0.84), smoothstep(0.28, 0.74, patch_b)), open_k * 0.72);
	col *= mix(1.0, 0.86 + 0.28 * smoothstep(0.28, 0.72, fbm3(rot37 * wpos.xz * 0.31) * 0.5 + fbm3(wpos.xz * 0.9 + 4.0) * 0.2 + patch_a * 0.3), open_k * (0.35 + 0.65 * far_k));

	if (has_plan) {
		col = mix(col, mix(g_dry * vec3(0.8, 0.72, 0.52), r_base * 0.75, 0.45), verge_k * 0.55 * open_k);
		// Farmyards: trodden earth and chaff, a little grass where nobody walks.
		float el = dot(mix(r_base, m, 0.4), vec3(0.3, 0.5, 0.2));
		vec3 earth = vec3(0.3, 0.255, 0.195) * mix(0.55, 1.35, smoothstep(0.08, 0.42, el)) * (0.84 + 0.32 * fbm3(rot37 * wpos.xz * 0.5));
		earth = mix(earth, vec3(0.36, 0.31, 0.2), smoothstep(0.35, 0.85, fbm3(rot37 * wpos.xz * 1.1 + 5.0)) * 0.3);
		col = mix(col, earth, yard_k * (1.0 - road_mask) * 0.92);
		// Garden beds: ridges of dark soil.
		if (bed_k > 0.01) {
			float ba = lay.a * 3.14159265;
			float ridge = 0.5 + 0.5 * sin(dot(wpos.xz, vec2(-sin(ba), cos(ba))) * 8.976);
			vec3 soil = vec3(0.135, 0.1, 0.066) * (0.6 + 0.75 * mix(ridge, 0.5, smoothstep(40.0, 110.0, cam_dist))) * (0.8 + 0.4 * vnoise(wpos.xz * 6.0));
			col = mix(col, soil, bed_k * 0.95);
		}
		open_k *= (1.0 - yard_k) * (1.0 - bed_k);
	}
	float trail = trod(wpos.xz);
	if (has_fields) {
		vec4 f = crop_at(wpos.xz);
		float k = crop_edge(wpos.xz, f.r) * step(0.02, f.r);
		if (k > 0.01) {
			vec3 crop = crop_tint(wpos.xz, f.b);
			float a = f.g * 3.14159265;
			float across = dot(wpos.xz, vec2(-sin(a), cos(a)));
			float rows = 0.5 + 0.5 * sin(across * 12.566);
			// Up close this is the soil under the stalks; from far away it stands in for the crop itself.
			vec3 near_c = mix(vec3(0.15, 0.115, 0.07), crop * 0.55, 0.35 + rows * 0.4) * (0.8 + 0.4 * vnoise(wpos.xz * 5.0));
			float swell = vnoise(vec2(across * 0.9, dot(wpos.xz, vec2(cos(a), sin(a))) * 0.09));
			vec3 far_c = crop * (0.7 + 0.22 * swell + 0.12 * vnoise(wpos.xz * 1.7)) * mix(1.0, 0.86, crop_lodged(wpos.xz, f.b)) * vec3(0.74, 0.67, 0.50);
			vec3 c = mix(near_c, far_c, far_k);
			c = mix(c, crop * vec3(1.0, 0.94, 0.78) * mix(0.72 + 0.4 * vnoise(wpos.xz * vec2(9.0, 3.0)), 0.62, far_k), trail * 0.85);
			col = mix(col, c, k);
		}
	}
	col *= 1.0 - trail * 0.12 * open_k;

	// 4. Intelligent 3-Layer Relief Shader: Biome -> Eroded Slope Dirt -> Triplanar Stratified Rock
	float slope = 1.0 - clamp(n.y, 0.0, 1.0);
	float slope_noise = (fbm3(wpos.xz * 0.085) - 0.5) * 0.12;
	float alt_boost = max(0.0, wpos.y - altitude_rock_base_m) * altitude_rock_boost;
	float eff_slope = slope + alt_boost + slope_noise;

	// Layer 2: Mid-slope exposed earth/gravel transition
	float mid_k = smoothstep(mid_slope_start, rock_slope_start + 0.06, eff_slope) * (1.0 - road_mask * 0.7);
	vec3 eroded_dirt = mix(m * 0.72, vec3(0.24, 0.20, 0.15), 0.38);
	col = mix(col, eroded_dirt, mid_k * 0.72);

	// 5. Dynamic battlefield scars splatmap (R=churned earth/splash, G=scorched core, B=tracks, A=contextual urban rubble weight)
	vec2 scar_uv = clamp((wpos.xz + vec2(map_half)) / max(1.0, map_half * 2.0), vec2(0.0), vec2(1.0));
	vec4 sc = texture(tex_scars, scar_uv);
	float crater_mask = clamp(max(sc.r, sc.g), 0.0, 1.0);
	float urban_rubble_k = clamp(sc.a, 0.0, 1.0);

	// Layer 3: High-slope / cliff stratified rock using dedicated cliff_rock (NEVER urban rubble!)
	// Suppressed inside rural craters so steep crater walls show churned earth instead of cliff rock.
	float rock_raw = smoothstep(rock_slope_start, rock_slope_full, eff_slope);
	float rock_k = rock_raw * (1.0 - crater_mask * (1.0 - step(0.45, alt_boost)));
	if (rock_k > 0.005) {
		vec3 rock_tri = triplanar_rock(tex_cliff_rock, wpos, n, triplanar_scale, triplanar_sharpness);
		float strata = 0.86 + 0.24 * vnoise(vec2(wpos.y * 1.85 + fbm3(wpos.xz * 0.09) * 1.4, wpos.x * 0.08));
		float cliff_ao = 1.0 - cliff_ao_strength * smoothstep(0.0, 3.8, 3.8 - max(0.0, wpos.y)) * rock_k;
		vec3 rock_col = rock_tri * rock_tint * 2.15 * strata * cliff_ao;
		col = mix(col, rock_col, rock_k);
	}

	// Vehicle tracks (B channel) with jagged churned-mud clods & tread breakup (ZERO smooth airbrushed bands!)
	float rut_clod = gfbm(wpos.xz * 1.85 + vec2(4.2, 1.9));
	float rut_fine = fbm3(wpos.xz * 5.2 + vec2(9.1, 3.4));
	float rut_grit = vnoise(wpos.xz * 15.0);
	float rut_edge_n = (rut_clod - 0.5) * 0.22 + (rut_fine - 0.5) * 0.16;
	float sc_broken = clamp((sc.b + rut_edge_n) * smoothstep(0.04, 0.20, sc.b), 0.0, 1.0);
	float rut_core = smoothstep(0.24, 0.72, sc_broken);
	float rut_berm = smoothstep(0.06, 0.34, sc_broken) * (1.0 - smoothstep(0.42, 0.78, sc_broken));
	vec3 mud_trough = mix(vec3(0.135, 0.098, 0.064), vec3(0.21, 0.155, 0.102), rut_fine * 0.62 + rut_grit * 0.38);
	vec3 mud_berm_col = mix(vec3(0.19, 0.142, 0.094), vec3(0.26, 0.195, 0.130), rut_clod * 0.6 + rut_grit * 0.4);
	if (is_winter_biome < 0.5) {
		col = mix(col, mud_berm_col * (0.78 + m.r * 0.45), clamp(rut_berm * 0.85, 0.0, 0.85));
		col = mix(col, mud_trough * (0.76 + m.r * 0.48), clamp(rut_core * 0.90, 0.0, 0.90));
	}

	// AAA Eastern Front Winter Terrain (Poly Haven 2K CC0 PBR snow_02 + snow_03 + snow_field_aerial):
	// Rotated anti-tiling + 3D finite-diff sastrugi dunes + height-blended frozen mud/snowbanks + crisp cleat tracks + clean craters!
	float snow_cover_out = 0.0;
	float win_rough_out = 0.78;
	float win_ice_out = 0.0;
	float win_sparkle_out = 0.0;
	float win_road_out = 0.0;
	vec3 win_normal_map = vec3(0.5, 0.5, 1.0);
	if (is_winter_biome > 0.5) {
		// All UV planes use distinct non-orthogonal rotations -> ZERO horizontal combed grain or axis-aligned tiling!
		mat2 rot29 = mat2(vec2(0.8746, -0.4848), vec2(0.4848, 0.8746));
		mat2 rot71 = mat2(vec2(0.3256, -0.9455), vec2(0.9455, 0.3256));
		mat2 rot118 = mat2(vec2(-0.4695, -0.8829), vec2(0.8829, -0.4695));
		vec2 suv_m1 = (rot29 * wpos.xz) * 0.032;
		vec2 suv_m2 = (rot118 * wpos.xz) * 0.022 + vec2(0.41, 0.67);
		vec2 suv_f1 = (rot71 * wpos.xz) * 0.095 + vec2(0.17, 0.31);
		vec2 suv_f2 = (rot118 * wpos.xz) * 0.068 + vec2(0.53, 0.19);
		vec2 suv_hi = (rot29 * wpos.xz) * 0.21 + vec2(0.71, 0.13);
		vec2 suv_tr1 = (rot29 * wpos.xz) * 0.135;
		vec2 suv_tr2 = (rot71 * wpos.xz) * 0.092 + vec2(0.31, 0.82);

		// 1. Real photogrammetric 2K snow albedo, normal & roughness maps
		vec3 s_aer = mix(texture(tex_snow_aerial, suv_m1).rgb, texture(tex_snow_aerial, suv_m2).rgb, 0.48);
		vec3 ns_aer = mix(texture(nor_snow_aerial, suv_m1).rgb, texture(nor_snow_aerial, suv_m2).rgb, 0.48);
		float rs_aer = mix(texture(rou_snow_aerial, suv_m1).r, texture(rou_snow_aerial, suv_m2).r, 0.48);

		vec3 s_fre = mix(texture(tex_snow_fresh, suv_f1).rgb, texture(tex_snow_fresh, suv_f2).rgb, 0.46);
		vec3 ns_fre = mix(texture(nor_snow_fresh, suv_f1).rgb, texture(nor_snow_fresh, suv_f2).rgb, 0.46);
		float rs_fre = mix(texture(rou_snow_fresh, suv_f1).r, texture(rou_snow_fresh, suv_f2).r, 0.46);
		s_fre = mix(s_fre, texture(tex_snow_fresh, suv_hi).rgb, (1.0 - far_k) * 0.22);
		ns_fre = mix(ns_fre, texture(nor_snow_fresh, suv_hi).rgb, (1.0 - far_k) * 0.26);

		vec3 s_trm = mix(texture(tex_snow_trampled, suv_tr1).rgb, texture(tex_snow_trampled, suv_tr2).rgb, 0.46);
		vec3 ns_trm = mix(texture(nor_snow_trampled, suv_tr1).rgb, texture(nor_snow_trampled, suv_tr2).rgb, 0.46);
		float rs_trm = mix(texture(rou_snow_trampled, suv_tr1).r, texture(rou_snow_trampled, suv_tr2).r, 0.46);

		// 2. Real 3D finite-difference wind-carved snowdrifts & meso sastrugi height field (0.35m tap captures crisp close-up wind ripples!)
		float d_h0 = snow_drift_h(wpos.xz);
		float d_hx = snow_drift_h(wpos.xz + vec2(0.35, 0.0));
		float d_hz = snow_drift_h(wpos.xz + vec2(0.0, 0.35));
		float drift_macro = gfbm(wpos.xz * 0.020 + vec2(3.1, 7.4));
		float drift_meso = gfbm(wpos.xz * 0.072 + vec2(9.2, 1.8));

		// 3. Frozen dark-brown Eastern Front chernozem mud (legible rich earth under overcast storm sky — ZERO #030405 pitch-black crush!)
		float mud_luma = dot(m, vec3(0.30, 0.52, 0.18));
		vec3 frozen_mud = mix(vec3(0.095, 0.072, 0.050), vec3(0.205, 0.160, 0.114), smoothstep(0.12, 0.56, mud_luma)) * (0.86 + 0.28 * drift_meso);

		// 4. Cold overcast Eastern Front snow (clean icy silver-white crests #AEBBC8-#CCD6E0 sRGB, cold steel-blue drift troughs -> ZERO lunar grey concrete AND ZERO blown-out #FFFFFF!)
		float fre_luma = dot(s_fre, vec3(0.30, 0.55, 0.15));
		float aer_luma = dot(s_aer, vec3(0.30, 0.55, 0.15));
		float snow_tex_v = clamp(fre_luma * 0.62 + aer_luma * 0.38, 0.30, 1.0);
		vec3 snow_trough = vec3(0.42, 0.49, 0.58);
		vec3 snow_crest = vec3(0.76, 0.80, 0.85);
		float crest_k = clamp(0.18 + d_h0 * 0.82 + (snow_tex_v - 0.62) * 0.32, 0.0, 1.0);
		vec3 clean_snow = mix(snow_trough, snow_crest, crest_k) * (0.92 + 0.14 * snow_tex_v);
		clean_snow = mix(clean_snow, clamp(s_fre * 0.92, vec3(0.54), vec3(0.80)) * vec3(0.95, 0.98, 1.02), 0.20);
		// Subtle low-frequency wind-scoured war-ash & frost-slush patches (smooth & organic, never gritty gravel!)
		float war_grime = smoothstep(0.58, 0.84, gfbm(wpos.xz * 0.024 + vec2(6.4, 2.1)));
		float trm_luma = dot(s_trm, vec3(0.30, 0.55, 0.15));
		vec3 ash_slush = vec3(0.35, 0.39, 0.44) * (0.86 + 0.26 * trm_luma);
		clean_snow = mix(clean_snow, ash_slush, war_grime * 0.15);

		// 5. Winter road via 2048px sub-decimeter road SDF (100% UNBROKEN center snow crown + soft slush-graded frost-dusted frozen clay wheel ruts + bold 3D snowbanks!)
		float road_d_m = 99.0;
		float d_m_px = 99.0; float d_m_nx = 99.0; float d_m_pz = 99.0; float d_m_nz = 99.0;
		if (has_road_sdf) {
			float rs_v = texture(road_sdf_map, scar_uv).r;
			road_d_m = (1.0 - rs_v) * 5.5;
			float rd_eps = 0.28 / max(1.0, map_half * 2.0);
			d_m_px = (1.0 - texture(road_sdf_map, scar_uv + vec2(rd_eps, 0.0)).r) * 5.5;
			d_m_nx = (1.0 - texture(road_sdf_map, scar_uv - vec2(rd_eps, 0.0)).r) * 5.5;
			d_m_pz = (1.0 - texture(road_sdf_map, scar_uv + vec2(0.0, rd_eps)).r) * 5.5;
			d_m_nz = (1.0 - texture(road_sdf_map, scar_uv - vec2(0.0, rd_eps)).r) * 5.5;
		} else {
			road_d_m = (1.0 - road_raw) * 4.8;
		}
		// Gentle organic edge modulation (+/- 11cm max) so edges look natural yet NEVER form zipper-teeth or bridge across the center crown!
		float edge_jit_m = (gfbm(wpos.xz * 0.45) - 0.5) * 0.18 + (rut_fine - 0.5) * 0.08;
		float d_jit = road_d_m + edge_jit_m;
		// Graded slush-to-snow road boundary (~4.2m wide rural winter lane with soft compacted-slush shoulder!)
		float road_cut = 1.0 - smoothstep(1.82, 2.24, d_jit);
		// 100% UNBROKEN compacted-snow center crown (d_m in 0.0..0.64m, max waviness +/-5cm -> mathematically impossible to sever or notch!)
		float crown_jit = (gfbm(wpos.xz * 0.35 + vec2(4.2, 8.1)) - 0.5) * 0.10;
		float road_crown_w = 1.0 - smoothstep(0.50, 0.78, road_d_m + crown_jit);
		// Twin parallel frost-dusted frozen-clay wheel ruts centered at +/-1.12m (EXACT 2.24m WWII vehicle gauge!)
		float road_ruts_w = smoothstep(0.62, 0.86, road_d_m + crown_jit * 0.5) * (1.0 - smoothstep(1.38, 1.72, road_d_m + edge_jit_m * 0.4));
		// Road shoulder snowbank strip backing our tall 3D plowed snowbank ribbon mesh
		float road_berm = smoothstep(1.92, 2.22, road_d_m) * (1.0 - smoothstep(3.15, 3.75, road_d_m));
		float road_berm_crest = smoothstep(2.15, 2.55, road_d_m) * (1.0 - smoothstep(2.75, 3.30, road_d_m));
		win_road_out = road_cut;

		// Continuous winter snow blanket on flat steppe (NO isolated brown cow-pat ovals on flat ground!)
		float steep_bare = smoothstep(0.14, 0.30, slope + (drift_meso - 0.5) * 0.08);
		float h_snow = clamp(0.92 + (d_h0 - 0.5) * 0.24 + road_berm * 0.40 - steep_bare * 0.78 - slope * 0.95, 0.0, 1.0);
		float h_ground = clamp(0.30 + mud_luma * 0.26 + (rut_fine - 0.5) * 0.16 + rock_k * 0.62, 0.0, 1.0);
		float snow_cov = smoothstep(-0.04, 0.06, h_snow - h_ground);
		float frost_rim = smoothstep(-0.10, 0.01, h_snow - h_ground) * (1.0 - snow_cov);
		snow_cov = clamp(snow_cov * (1.0 - road_cut) + road_berm * 0.98, 0.0, 1.0) * (1.0 - rock_k * 0.88) * (1.0 - trail * 0.50);

		vec3 frost_earth = mix(frozen_mud, clean_snow * 0.78, 0.42);
		vec3 wcol = mix(frozen_mud, frost_earth, clamp(frost_rim * 0.82, 0.0, 1.0));
		wcol = mix(wcol, clean_snow, snow_cov);

		// Winter road interior: rich dark-brown frozen Russian chernozem wheel ruts + cold icy-silver compacted-snow center crown + subtle damp black-ice sheen!
		float r_tex_l = dot(r_base, vec3(0.30, 0.52, 0.18));
		float slush_fleck = smoothstep(0.46, 0.78, rut_fine * 0.58 + rut_grit * 0.42);
		vec3 road_slush_shoulder = mix(vec3(0.16, 0.135, 0.110), vec3(0.36, 0.37, 0.39), smoothstep(0.18, 0.68, r_tex_l) * 0.62 + slush_fleck * 0.38);
		road_slush_shoulder = mix(road_slush_shoulder, clean_snow * 0.84, 0.36);
		vec3 road_crown_snow = mix(clean_snow * 0.92, vec3(0.42, 0.40, 0.38), 0.10 + 0.14 * rut_clod);
		// Rich dark-brown frozen mud wheel ruts (#2C221A..#524030 sRGB under ACES -> unmistakably muddy brown, NEVER black soot!)
		vec3 road_rut_mud = mix(vec3(0.105, 0.078, 0.054), vec3(0.225, 0.172, 0.122), rut_fine * 0.55 + r_tex_l * 0.45);
		road_rut_mud = mix(road_rut_mud, vec3(0.32, 0.36, 0.41), slush_fleck * 0.18);
		vec3 road_col = mix(road_slush_shoulder, road_rut_mud, clamp(road_ruts_w * 0.94, 0.0, 0.94));
		road_col = mix(road_col, road_crown_snow, clamp(road_crown_w * 0.96, 0.0, 0.96));
		// Smooth flat damped black-ice pockets strictly inside recessed wheel rut bottoms ONLY (ZERO on road crown -> kills plastic mirror sheen!)
		float ice_patch = road_ruts_w * road_cut * (1.0 - road_crown_w) * smoothstep(0.66, 0.80, gfbm(wpos.xz * 0.24 + vec2(4.7, 2.3)));
		road_col = mix(road_col, vec3(0.20, 0.26, 0.33), ice_patch * 0.46);
		wcol = mix(wcol, road_col, road_cut);
		wcol = mix(wcol, snow_crest * vec3(1.01, 1.02, 1.03), clamp(road_berm_crest * 0.45, 0.0, 0.45));

		// Twin full-width dark-brown frozen-mud armored treads with kicked-up slush lips (NEVER black Sharpie ink!)
		float sc_eps = 0.28 / max(1.0, map_half * 2.0);
		float sc_b_px = texture(tex_scars, scar_uv + vec2(sc_eps, 0.0)).b;
		float sc_b_nx = texture(tex_scars, scar_uv - vec2(sc_eps, 0.0)).b;
		float sc_b_pz = texture(tex_scars, scar_uv + vec2(0.0, sc_eps)).b;
		float sc_b_nz = texture(tex_scars, scar_uv - vec2(0.0, sc_eps)).b;
		float trk_edge_jit = (rut_clod - 0.5) * 0.16 + (rut_fine - 0.5) * 0.10;
		float trk_cut = smoothstep(0.14, 0.44, sc.b + trk_edge_jit * step(0.05, sc.b));
		float trk_lip = smoothstep(0.05, 0.16, sc.b) * (1.0 - smoothstep(0.18, 0.30, sc.b)) * (1.0 - road_cut);
		vec2 trk_grad = vec2(sc_b_px - sc_b_nx, sc_b_pz - sc_b_nz);
		vec2 trk_tan = length(trk_grad) > 0.002 ? normalize(vec2(-trk_grad.y, trk_grad.x)) : vec2(0.707, 0.707);
		float cleat_wave = sin(dot(wpos.xz, trk_tan) * 14.5 + rut_clod * 0.8);
		float cleat_bar = smoothstep(-0.20, 0.30, cleat_wave);
		vec3 trk_mud_deep = vec3(0.068, 0.052, 0.038) * (0.86 + 0.28 * rut_fine);
		vec3 trk_mud_ridge = mix(vec3(0.135, 0.104, 0.075), vec3(0.215, 0.175, 0.135), rut_clod * 0.60 + rut_grit * 0.40);
		vec3 trk_trough = mix(trk_mud_deep, trk_mud_ridge, cleat_bar * 0.78);
		vec3 trk_slush_lip = mix(snow_crest * 0.96, vec3(0.32, 0.29, 0.26), 0.32);
		wcol = mix(wcol, trk_slush_lip, clamp(trk_lip * 0.78 * snow_cov, 0.0, 0.78));
		float trk_blend = trk_cut * mix(0.92, 0.58, road_cut);
		wcol = mix(wcol, trk_trough, clamp(trk_blend, 0.0, 0.92));
		snow_cov *= (1.0 - trk_cut * 0.94);

		// Rock outcrops stay cold frost-dusted granite with crisp snow on horizontal ledges
		if (rock_k > 0.01) {
			vec3 frost_rock = col * vec3(0.86, 0.90, 0.96);
			float ledge_snow = smoothstep(0.54, 0.84, n.y + (drift_meso - 0.5) * 0.20);
			wcol = mix(wcol, mix(frost_rock, clean_snow * 0.96, ledge_snow * 0.74), rock_k);
		}

		// Sculpt BOLD 3D view-space normals from macro+meso sastrugi wind ripples + recessed twin wheel-rut walls + tight track cleat/wall bevel!
		float rut_wall_slope = 0.0;
		vec2 rd_dir = vec2(0.0);
		if (has_road_sdf && road_d_m < 3.6) {
			vec2 raw_g = vec2(d_m_px - d_m_nx, d_m_pz - d_m_nz);
			if (length(raw_g) > 0.002) {
				rd_dir = normalize(raw_g);
				float in_wall = smoothstep(0.56, 0.84, road_d_m) * (1.0 - smoothstep(0.88, 1.12, road_d_m));
				float out_wall = smoothstep(1.22, 1.50, road_d_m) * (1.0 - smoothstep(1.62, 1.92, road_d_m));
				rut_wall_slope = (in_wall * 0.60 - out_wall * 0.70) * road_cut;
			}
		}
		float cleat_n = cleat_wave * 0.34 * trk_cut;
		float h_total_x = (d_h0 - d_hx) * 2.05 * (1.0 - road_cut * 0.78) + rd_dir.x * rut_wall_slope + (sc_b_px - sc_b_nx) * 0.30 + trk_tan.x * cleat_n;
		float h_total_z = (d_h0 - d_hz) * 2.05 * (1.0 - road_cut * 0.78) + rd_dir.y * rut_wall_slope + (sc_b_pz - sc_b_nz) * 0.30 + trk_tan.y * cleat_n;
		vec3 s_norm_w = normalize(vec3(wnorm.x + h_total_x, max(0.38, wnorm.y), wnorm.z + h_total_z));
		vec3 s_norm_v = normalize((VIEW_MATRIX * vec4(s_norm_w, 0.0)).xyz);
		NORMAL = normalize(mix(NORMAL, s_norm_v, clamp(snow_cov * 0.78 + road_cut * 0.62 + trk_cut * 0.58, 0.0, 0.85)));

		// Smooth photogrammetric snow normals (ZERO noisy sandpaper popcorn!) + earthy dirt_road on frozen ruts
		vec3 n_snow_mix = mix(ns_fre, ns_aer, far_k * 0.45 + 0.32);
		vec3 n_road_w = mix(nr, n_snow_mix, road_crown_w * 0.78);
		win_normal_map = mix(mix(nm, n_road_w, road_cut), n_snow_mix, snow_cov);

		// Strictly matte frozen mud/tracks (0.88-0.94), matte powdery snow & road crown (0.78-0.90), damped satin ice ONLY on flat ice_patch (0.30)!
		float snow_r = mix(clamp(rs_fre * 0.72 + rs_aer * 0.28, 0.78, 0.92), 0.72, smoothstep(0.62, 0.88, d_h0) * 0.25);
		float road_r = mix(0.90, 0.86, road_ruts_w);
		win_ice_out = clamp(ice_patch, 0.0, 0.70);
		win_rough_out = mix(mix(0.92, road_r, road_cut), snow_r, snow_cov);
		win_rough_out = mix(win_rough_out, 0.88, road_crown_w * road_cut);
		win_rough_out = mix(win_rough_out, 0.30, win_ice_out);
		win_sparkle_out = 0.0;

		col = wcol;
		snow_cover_out = snow_cov;
	}

	// Context-aware crater surface texturing:
	//   - Rural field/grass/dirt: ONLY dark churned earth, damp bottom mud & subtle soot (ZERO bricks/concrete/tiles)
	//   - Road/asphalt: cracked gravel/asphalt + dark sub-base + soot
	//   - Rocky slope: shattered cliff rock & grey gravel
	//   - Building/ruin proximity (sc.a > 0): urban brick/concrete rubble blended proportionally ONLY there
	//   - Winter biome: dirty churned snow + frozen dark earth + soot rim
	if (crater_mask > 0.01) {
		vec3 earth_tex = mix(texture(tex_crater_earth, uv1 * 1.8).rgb, texture(tex_crater_earth, uv2 * 2.6).rgb, 0.42);
		// The photograph is of red sand; here it is black earth over clay.
		vec3 crater_col = vec3(0.235, 0.19, 0.14) * (0.45 + 1.5 * dot(earth_tex, vec3(0.3, 0.5, 0.2))) * (0.82 + 0.36 * fbm3(wpos.xz * 1.1));
		// Road / paved surface context
		if (road_mask > 0.15) {
			vec3 asp_tex = texture(tex_asphalt_cracked, uv1 * 2.1).rgb;
			crater_col = mix(crater_col, asp_tex * 0.78, clamp(road_mask * 0.82, 0.0, 0.82));
		}
		// Rocky cliff context
		if (rock_raw > 0.35 && alt_boost > 0.05) {
			vec3 rock_cr = texture(tex_cliff_rock, uv1 * 1.9).rgb * 0.72;
			crater_col = mix(crater_col, rock_cr, clamp((rock_raw - 0.35) * 1.2, 0.0, 0.75));
		}
		// Urban building / ruin proximity ONLY (sc.a > 0)
		if (urban_rubble_k > 0.02) {
			vec3 rub_tex = texture(tex_rubble, uv1 * 1.6).rgb * 0.82;
			crater_col = mix(crater_col, rub_tex, urban_rubble_k * 0.85);
		}
		// Winter biome: matte powdery coal-soot blast halo -> rich dark-brown churned frozen chernozem bowl -> legible charcoal scorch core (ZERO #030405 black void!)
		if (is_winter_biome > 0.5) {
			float clod_hi = gfbm(wpos.xz * 3.8 + vec2(3.1, 7.2));
			float clod_micro = vnoise(wpos.xz * 14.5 + vec2(7.3, 2.1));
			float clod_ej = smoothstep(0.18, 0.78, clod_hi * 0.55 + clod_micro * 0.45);
			float earth_l = dot(earth_tex, vec3(0.30, 0.52, 0.18));
			vec3 dark_frozen = mix(vec3(0.082, 0.062, 0.044), vec3(0.205, 0.160, 0.116), clod_ej) * (0.80 + 0.40 * earth_l);
			// 1. Broad, soft-falloff powdery coal-soot/ash fallout halo fading organically over cold winter snow
			float soot_halo = smoothstep(0.008, 0.46, sc.r) * (0.66 + 0.34 * clod_hi);
			vec3 soot_snow = mix(col, vec3(0.22, 0.21, 0.20) * (0.86 + 0.26 * clod_micro), clamp(soot_halo * 0.64, 0.0, 0.64));
			col = mix(col, soot_snow, clamp(soot_halo, 0.0, 1.0));
			// 2. Softly feathered frozen-earth crater bowl + fine blasted mud clod specks
			float bowl_soft = smoothstep(0.34, 0.78, sc.r + (clod_hi - 0.5) * 0.24);
			float fine_specks = smoothstep(0.66, 0.86, sc.r * 0.55 + clod_micro * 0.52 + clod_hi * 0.20) * smoothstep(0.10, 0.40, sc.r) * 0.68;
			float dirt_blend = clamp(max(bowl_soft, fine_specks), 0.0, 0.94);
			vec3 scorch_core = vec3(0.062, 0.052, 0.044) * (0.84 + 0.32 * rut_fine);
			col = mix(col, dark_frozen, dirt_blend);
			col = mix(col, scorch_core, clamp(smoothstep(0.30, 0.86, sc.g) * 0.72, 0.0, 0.72));
		} else {
			// Blend churned earth rim + shaded damp crater floor (never crushed #000000 black!)
			col = mix(col, crater_col, clamp(sc.r * 0.96, 0.0, 0.96));
			vec3 pit_floor = crater_col * 0.56 + vec3(0.055, 0.044, 0.032);
			col = mix(col, pit_floor, clamp(sc.g * 0.78, 0.0, 0.78));
			// The heights are 2 m apart on the big map, too coarse for a shell hole: its bowl and its thrown-up
			// lip are read from the picture of the scar, so the light falls into it.
			vec2 e = vec2(0.75 / (map_half * 2.0), 0.0);
			vec4 xa = texture(tex_scars, scar_uv + e.xy);
			vec4 xb = texture(tex_scars, scar_uv - e.xy);
			vec4 za = texture(tex_scars, scar_uv + e.yx);
			vec4 zb = texture(tex_scars, scar_uv - e.yx);
			vec4 hs = vec4(xa.r, xb.r, za.r, zb.r);
			vec4 hh = hs * (1.0 - hs) * 1.5 - vec4(xa.g, xb.g, za.g, zb.g) * 0.8 * smoothstep(0.3, 0.8, sc.r);
			vec2 slope = vec2(hh.x - hh.y, hh.z - hh.w) / 1.5;
			slope += (vec2(gnoise(wpos.xz * 2.6), gnoise(wpos.zx * 2.6 + 7.0)) - 0.5) * 0.55 * crater_mask;
			NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(-slope.x, 0.0, -slope.y, 0.0)).xyz * 0.95 * step(sc.b, 0.3));
		}
	}

	// Blend photogrammetric normal maps (grass -> road -> mud -> cliff rock; or dedicated 2K snow maps in winter!)
	vec3 n_surf = mix(ng, nr, road_mask);
	n_surf = mix(n_surf, nm, clamp(max(UV.y, max(rut_core, rut_berm) * 0.95), 0.0, 1.0));
	vec3 n_cliff = texture(nor_cliff_rock, wpos.xz * triplanar_scale).rgb;
	n_surf = mix(n_surf, n_cliff, rock_k);
	if (is_winter_biome > 0.5) {
		n_surf = mix(win_normal_map, n_cliff, rock_k * 0.75);
		n_surf = mix(n_surf, nm, clamp(crater_mask * 0.90, 0.0, 0.90));
	}
	// Rasputitsa organic rainwater puddles: C2 quintic gradient-noise domain warp (ZERO straight/polygonal edges!) + gravity-level water normals!
	float puddle = 0.0;
	float mud_rim = 0.0;
	if (wet > 0.25 && is_winter_biome < 0.5) {
		vec2 p_base = wpos.xz * 0.085;
		vec2 pw1 = vec2(gfbm(p_base + vec2(1.7, 9.2)), gfbm(p_base + vec2(8.3, 2.8))) - 0.5;
		vec2 pw2 = vec2(gfbm(p_base * 1.45 + pw1 * 2.4 + vec2(5.1, 3.7)), gfbm(p_base * 1.45 + pw1 * 2.4 + vec2(2.6, 7.4))) - 0.5;
		float p_n = gfbm(p_base + pw1 * 1.7 + pw2 * 1.35);
		float shore_jit = (gnoise(wpos.xz * 0.72 + pw2 * 1.8) - 0.5) * 0.055;
		float p_field = p_n + shore_jit;
		// Crisp organically curved puddle shoreline + discontinuous rain puddles pooled inside deep churned rut troughs
		float p_nat = smoothstep(0.555, 0.605, p_field);
		float p_rut = smoothstep(0.56, 0.88, sc_broken) * smoothstep(0.50, 0.78, rut_clod) * 0.45;
		puddle = clamp(max(p_nat, p_rut) * wet, 0.0, 1.0);
		// Glistening dark-chocolate wet-mud collar hugging curved puddle shorelines & ragged churned track berms (never flat black!)
		float rim_nat = smoothstep(0.42, 0.565, p_field) * (1.0 - p_nat * 0.85);
		float rim_rut = clamp(rut_berm * 0.85 + rut_core * 0.55, 0.0, 1.0);
		mud_rim = clamp(max(rim_nat, rim_rut) * wet, 0.0, 1.0);
		vec3 wet_choc = mix(vec3(0.115, 0.078, 0.048), vec3(0.185, 0.132, 0.084), rut_fine * 0.60 + rut_grit * 0.40);
		col = mix(col, wet_choc, rim_nat * wet * 0.80);
		col = mix(col, wet_choc * 0.86, rut_berm * wet * 0.58);
		// True gravity-level water surface normal with micro rain ripples -> ZERO 5.625m heightmap normal-crease horizon seams!
		float rip_x = sin(wpos.x * 11.5 + TIME * 4.2 + p_n * 8.0) * 0.018;
		float rip_z = cos(wpos.z * 11.5 - TIME * 3.6 + p_n * 8.0) * 0.018;
		vec3 level_n = normalize((VIEW_MATRIX * vec4(rip_x, 1.0, rip_z, 0.0)).xyz);
		NORMAL = normalize(mix(NORMAL, level_n, puddle));
		float ndv = clamp(dot(level_n, normalize(VIEW)), 0.0, 1.0);
		float fresnel = pow(1.0 - ndv, 2.4);
		float sky_cloud = gfbm(wpos.xz * 0.14 + vec2(VIEW.x, VIEW.z) * 2.2);
		vec3 sky_refl = mix(vec3(0.17, 0.19, 0.22), vec3(0.36, 0.39, 0.43), smoothstep(0.32, 0.68, sky_cloud));
		vec3 water_dark = vec3(0.035, 0.038, 0.042);
		vec3 puddle_col = mix(water_dark, sky_refl, clamp(0.16 + 0.78 * fresnel + 0.14 * smoothstep(0.48, 0.74, sky_cloud), 0.0, 0.82));
		col = mix(col, puddle_col, puddle * 0.94);
		// Keep ragged mud berms poking out cleanly where twin tracks plow through puddles!
		float rut_ridge = rut_berm * (0.65 + 0.55 * rut_clod);
		col = mix(col, wet_choc * 0.78, clamp(rut_ridge * 0.78, 0.0, 0.78));
		puddle = clamp(puddle * (1.0 - rut_ridge * 0.72), 0.0, 1.0);
		n_surf = mix(n_surf, nm, mud_rim * 0.85);
	}
	if (is_winter_biome < 0.5) {
		// Water left standing in the shell holes, brown and still, with the grey sky in it.
		float hole = texture(tex_pools, scar_uv).r;
		if (hole > 0.02) {
			// A shallow brown pool: it thins out over the mud, clods stand out of it, and only the deep middle holds the sky.
			float shore = hole + (gnoise(wpos.xz * 0.55) - 0.5) * 0.46 + (gnoise(wpos.xz * 1.7 + 3.0) - 0.5) * 0.20 + (gnoise(wpos.xz * 5.5) - 0.5) * 0.12;
			float pond = smoothstep(0.55, 0.66, shore);
			float deep = smoothstep(0.62, 0.98, shore);
			float damp = smoothstep(0.26, 0.56, shore) * (1.0 - pond);
			col = mix(col, col * vec3(0.50, 0.46, 0.42) + vec3(0.012, 0.008, 0.004), damp * 0.85);
			mud_rim = max(mud_rim, damp * 0.55);
			vec3 flat_n = normalize((VIEW_MATRIX * vec4(sin(wpos.x * 7.0 + TIME * 1.3) * 0.008, 1.0, cos(wpos.z * 7.0 - TIME * 1.1) * 0.008, 0.0)).xyz);
			NORMAL = normalize(mix(NORMAL, flat_n, pond * mix(0.7, 1.0, deep)));
			float fr = pow(1.0 - clamp(dot(flat_n, normalize(VIEW)), 0.0, 1.0), 2.6);
			float cloud = gfbm(wpos.xz * 0.16 + vec2(VIEW.x, VIEW.z) * 2.0);
			vec3 broth = mix(vec3(0.105, 0.078, 0.050), vec3(0.052, 0.043, 0.032), deep);
			broth = mix(broth, vec3(0.185, 0.182, 0.172), clamp(0.04 + 0.62 * fr + 0.14 * smoothstep(0.42, 0.68, cloud), 0.0, 0.7) * mix(0.25, 1.0, deep));
			col = mix(col, mix(col * vec3(0.50, 0.45, 0.39), broth, mix(0.45, 0.96, deep)), pond);
			pond *= mix(0.72, 1.0, deep);
			puddle = max(puddle, pond);
		}
	}
	NORMAL_MAP = n_surf;
	float base_ndepth = mix(mix(0.85, 1.35, max(road_mask, rock_k)), 1.55, mud_rim) * (1.0 - puddle);
	// Smooth powdery snow normal (0.38), smooth matte frozen mud/tracks (0.34 -> ZERO stippled sandpaper TV-static!), matte craters (0.58), FLAT (0.02) on ice!
	float win_ndepth = mix(mix(0.34, 0.38, snow_cover_out), 0.58, clamp(crater_mask + rock_k, 0.0, 1.0)) * (1.0 - win_ice_out * 0.98);
	NORMAL_MAP_DEPTH = is_winter_biome > 0.5 ? win_ndepth : base_ndepth;

	// MaterialStandard albedo clamp (no pure white or crushed black)
	// Bare wet earth where the mud weight is full (trench floors), and no orange soil anywhere.
	col = mix(col, vec3(0.2, 0.158, 0.11) * (0.65 + m.g * 0.9), smoothstep(0.8, 1.0, UV.y) * 0.85);
	if (is_winter_biome < 0.5) {
		float warm = clamp((col.r - col.b) / max(col.r, 0.02) - 0.5, 0.0, 0.5) * 2.0;
		col = mix(col, dot(col, vec3(0.299, 0.587, 0.114)) * vec3(1.1, 0.98, 0.72), warm);
	}
	// Drifting soft cloud shadows across the diorama (gentle sky-blue drift shade in winter; overcast shade in autumn/summer)
	vec2 cloud_uv = wpos.xz * 0.0054 + vec2(TIME * 0.012, TIME * 0.007);
	vec2 cloud_w = vec2(fbm3(cloud_uv * 0.85 + vec2(3.1, 1.7)), fbm3(cloud_uv * 0.85 + vec2(8.4, 5.2))) - 0.5;
	float cloud_n = fbm3(cloud_uv + cloud_w * 0.95);
	float cloud_shadow = smoothstep(0.45, 0.76, cloud_n);
	if (is_winter_biome > 0.5) {
		// Smooth brooding overcast storm-cloud shadows drifting across the Eastern Front steppe!
		col *= mix(vec3(1.0), vec3(0.66, 0.72, 0.80), cloud_shadow * 0.34);
		ALBEDO = clamp(col, vec3(0.036), vec3(0.86));
		// Craters MUST stay strictly matte frozen soil/ash (0.88-0.96) with ZERO clearcoat -> kills 100% of white-pixel TV-static specular aliasing!
		float cr_r = mix(0.96, 0.88, clamp(sc.g * 1.15, 0.0, 1.0));
		ROUGHNESS = mix(win_rough_out, cr_r, crater_mask);
		METALLIC = win_ice_out * 0.06 * (1.0 - crater_mask);
		SPECULAR = mix(clamp(mix(0.14, 0.22, snow_cover_out) + win_ice_out * 0.28, 0.10, 0.52), 0.08, crater_mask);
		CLEARCOAT = clamp(win_ice_out * 0.26 * (1.0 - crater_mask), 0.0, 0.26);
		CLEARCOAT_ROUGHNESS = 0.18;
	} else {
		col *= mix(vec3(1.0), vec3(0.68, 0.73, 0.80), cloud_shadow * 0.54);
		ALBEDO = clamp(col * mix(1.0, 0.82, wet), vec3(0.045), vec3(0.82));
		// Matte dry earth rim (0.90..0.96) -> damp mud (0.50) -> rainwater (0.10); any glossier and a low sun turns it into white glare
		float base_rough = clamp(mix(0.94, 0.58, wet) - (1.0 - dry_k) * 0.04 - road_mask * 0.07 + rock_k * 0.03, 0.52, 0.97);
		float crater_rough = mix(0.93, 0.62, clamp(sc.g * 1.15, 0.0, 1.0));
		ROUGHNESS = mix(mix(mix(base_rough, 0.50, mud_rim * 0.92), crater_rough, crater_mask), 0.10, puddle);
		METALLIC = 0.0; // any metal here gives the grazing sun its full strength back
		// Keep it near 0.1: the grazing shine of a low sun grows with its square, and at 0.2 wet earth against the light burns white like snow.
		SPECULAR = mix(mix(mix(0.07, 0.10, max(wet * 0.50, mud_rim)), mix(0.07, 0.10, sc.g), crater_mask), 0.14, puddle) * (1.0 - 0.85 * low_eye);
		ROUGHNESS = mix(ROUGHNESS, max(ROUGHNESS, 0.45), low_eye);
		// Only open water keeps a thin glint; the wet shore round it stays dull.
		CLEARCOAT = smoothstep(0.75, 1.0, puddle) * 0.05 * (1.0 - low_eye);
		CLEARCOAT_ROUGHNESS = 0.12;
	}
}
"""


## Takes a layout from MapDefs; call before generate().
func configure(map: Dictionary) -> void:
	layout = map
	HALF = float(map["half"])
	STEP = 3.0 if HALF > 650.0 else (2.0 if HALF > 350.0 else 1.0)
	N = int(roundf(HALF * 2.0 / STEP)) + 1
	RAVINE = map["ravine"]
	FIELDS = map["fields"]
	WOODS = map["woods"]
	RIDGE_X = float(map["ridge_x"])
	var zmin := INF
	var zmax := -INF
	for rp in RAVINE:
		zmin = minf(zmin, rp.y)
		zmax = maxf(zmax, rp.y)
	_rav_z = Vector2(zmin - 60.0, zmax + 60.0)
	TALL = map.get("sunflowers", [])
	ORCHARDS = map.get("orchards", [])
	ROADS = map.get("roads", [])
	FOREST = bool(map.get("forest", false))
	zone_map = map.get("zone_map", null)
	road_net = map.get("road_network", null)
	blueprint = map.get("blueprint", null)
	CLEARINGS = map.get("clearings", [])
	MEADOWS = map.get("meadows", [])
	SWAMPS = map.get("swamps", [])
	THICKETS = map.get("thickets", [])
	RAVINE_DEPTH = float(map.get("ravine_depth", 4.5))
	if map.has("flats"):
		FLATS = map["flats"]
		return
	FLATS = [[Vector2(0, 0), 46.0]]
	for f in map["farms"]:
		FLATS.append([f, 13.0 if HALF < 200.0 else 19.0])


func generate(rng_seed: int) -> void:
	if layout.is_empty():
		configure(MapDefs.get_map("eastern_sector_1941"))
	var cx: Vector2 = layout["crater_x"]
	_noise.seed = rng_seed
	_noise.frequency = 0.012
	_noise2.seed = rng_seed + 7
	_noise2.frequency = 0.004
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	craters.clear()
	while craters.size() < 26:
		var c := Vector2(rng.randf_range(cx.x, cx.y), rng.randf_range(-HALF + 20.0, HALF - 20.0))
		if c.length() < 52.0 or _ravine_dist(c.x, c.y) < 14.0 or _near_farm(c):
			continue
		var r := rng.randf_range(1.8, 3.2)
		var d := rng.randf_range(0.6, 1.1)
		craters.append([c, r, d])
		craters.append([Vector2(-c.x, c.y), r, d])
	# On the generated maps the shelling fell where there was something to hit.
	var targets: Array = []
	if layout.has("war"):
		craters = (layout["war"]["craters"] as Array).duplicate()
	for t in layout.get("trenches", []):
		targets.append((t[0] + t[1]) * 0.5)
	for t in layout.get("river_crossings", []):
		targets.append(t["pos"])
	if layout.has("parcels") and not layout.has("war"):
		for t in targets:
			for i in range(9):
				var c: Vector2 = t + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(9.0, 42.0)
				var hyd = layout.get("hydrology", null)
				if (hyd != null and hyd.is_water(c, 5.0)) or _in_trench(c.x, c.y) or (road_net != null and road_net.distance_to_road(c) < 4.5):
					continue
				craters.append([c, rng.randf_range(1.5, 3.4), rng.randf_range(0.5, 1.0)])
	_index_craters()
	_index_flats()
	_index_parcels()
	_index_orchards()
	heights.resize(N * N)
	for iz in range(N):
		for ix in range(N):
			heights[iz * N + ix] = _raw(ix * STEP - HALF, iz * STEP - HALF)
	# Smooth C2 Gaussian pass on blueprint maps to eliminate 5.625m piecewise-bilinear heightmap normal creases!
	if blueprint != null:
		var tmp_h := heights.duplicate()
		for _pass in range(3):
			for iz in range(1, N - 1):
				var row := iz * N
				for ix in range(1, N - 1):
					var k := row + ix
					tmp_h[k] = (heights[k] * 4.0 + heights[k - 1] + heights[k + 1] + heights[k - N] + heights[k + N]) * 0.125
			heights = tmp_h.duplicate()
	# 2-pass organic Laplacian smoothing on recessed riverbanks/valleys (eliminates sawtooth square steps!)
	for _pass in range(2):
		var tmp := heights.duplicate()
		for iz in range(1, N - 1):
			var row := iz * N
			for ix in range(1, N - 1):
				var idx := row + ix
				if heights[idx] < 1.2:
					tmp[idx] = (heights[idx] * 4.0 + heights[idx - 1] + heights[idx + 1] + heights[idx - N] + heights[idx + N]) * 0.125
		heights = tmp
	_trench_zone = Rect2()
	for t in layout.get("trenches", []):
		_dig_trench(t[0], t[1])
		for p in [t[0], t[1]]:
			var q := Vector2(absf(p.x), p.y)
			if _trench_zone.size == Vector2.ZERO:
				_trench_zone = Rect2(q, Vector2(0.01, 0.01))
			else:
				_trench_zone = _trench_zone.expand(q)


## A trench: a ditch ~1.3 m deep with the spoil thrown up on both lips.
func _dig_trench(a: Vector2, b: Vector2) -> void:
	var ix0 := clampi(floori((minf(a.x, b.x) - 3.0 + HALF) / STEP), 0, N - 1)
	var ix1 := clampi(ceili((maxf(a.x, b.x) + 3.0 + HALF) / STEP), 0, N - 1)
	var iz0 := clampi(floori((minf(a.y, b.y) - 3.0 + HALF) / STEP), 0, N - 1)
	var iz1 := clampi(ceili((maxf(a.y, b.y) + 3.0 + HALF) / STEP), 0, N - 1)
	var ab := b - a
	for iz in range(iz0, iz1 + 1):
		for ix in range(ix0, ix1 + 1):
			var p := Vector2(ix * STEP - HALF, iz * STEP - HALF)
			var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
			var d := p.distance_to(a + ab * t)
			var i := iz * N + ix
			if STEP > 1.5:
				# Coarse ground on the big maps: a wider ditch, or it would fall between two samples.
				if d < 2.3:
					heights[i] = minf(heights[i], _raw(p.x, p.y) - 1.3 * (1.0 - smoothstep(1.0, 2.3, d)))
				elif d < 3.8:
					heights[i] = maxf(heights[i], _raw(p.x, p.y) + 0.3 * (1.0 - absf(d - 3.0) / 0.8))
			elif d < 1.6:
				heights[i] = minf(heights[i], _raw(p.x, p.y) - 1.35 * (1.0 - smoothstep(0.55, 1.6, d)))
			elif d < 2.8:
				heights[i] = maxf(heights[i], _raw(p.x, p.y) + 0.35 * (1.0 - absf(d - 2.2) / 0.6))


var _flat_cells := {}
var _trench_zone := Rect2()  # |x|, z box round all trenches (they are mirrored)


## Flat yards bucketed in 32 m cells, so each height sample checks only its neighbours.
func _index_flats() -> void:
	_flat_cells.clear()
	if layout.has("plots"):
		for f in FLATS:
			f.append((layout["terrain_field"] as WorldTerrainField).height_at(f[0].x, f[0].y))
	for f in FLATS:
		var c: Vector2 = f[0]
		var reach := float(f[1]) + 16.0
		for kx in range(floori((c.x - reach) / 32.0), floori((c.x + reach) / 32.0) + 1):
			for kz in range(floori((c.y - reach) / 32.0), floori((c.y + reach) / 32.0) + 1):
				var k := Vector2i(kx, kz)
				if not _flat_cells.has(k):
					_flat_cells[k] = []
				_flat_cells[k].append(f)


var _parcel := PackedInt32Array()  # on the generated maps: which field each point of the ground lies in, from 1


func _index_parcels() -> void:
	_parcel = PackedInt32Array()
	if not layout.has("plots"):
		return
	_parcel.resize(N * N)
	var list: Array = layout["parcels"]
	for k in range(list.size()):
		var poly: PackedVector2Array = list[k]["poly"]
		var r: Rect2 = list[k]["rect"]
		for iz in range(maxi(0, ceili((r.position.y + HALF) / STEP)), mini(N - 1, floori((r.end.y + HALF) / STEP)) + 1):
			for ix in range(maxi(0, ceili((r.position.x + HALF) / STEP)), mini(N - 1, floori((r.end.x + HALF) / STEP)) + 1):
				if _parcel[iz * N + ix] == 0 and Geometry2D.is_point_in_polygon(Vector2(ix * STEP - HALF, iz * STEP - HALF), poly):
					_parcel[iz * N + ix] = k + 1


## The field this place lies in, or an empty one.
func parcel_at(x: float, z: float) -> Dictionary:
	if _parcel.is_empty():
		return {}
	var k := _parcel[clampi(roundi((z + HALF) / STEP), 0, N - 1) * N + clampi(roundi((x + HALF) / STEP), 0, N - 1)]
	return layout["parcels"][k - 1] if k > 0 else {}


var _orch_cells := {}


func _index_orchards() -> void:
	_orch_cells.clear()
	for r in ORCHARDS:
		for kx in range(floori(r.position.x / 32.0), floori(r.end.x / 32.0) + 1):
			for kz in range(floori(r.position.y / 32.0), floori(r.end.y / 32.0) + 1):
				var k := Vector2i(kx, kz)
				if not _orch_cells.has(k):
					_orch_cells[k] = []
				_orch_cells[k].append(r)


func _flats_near(x: float, z: float) -> Array:
	return _flat_cells.get(Vector2i(floori(x / 32.0), floori(z / 32.0)), [])


func _raw(x: float, z: float) -> float:
	if blueprint != null:
		return blueprint.sample_height(x, z)
	# Hierarchical multi-scale terrain field (MACRO / MESO / MICRO) when provided by WorldPipeline
	var h := (layout["terrain_field"] as WorldTerrainField).height_at(x, z) if (layout.has("terrain_field") and layout["terrain_field"] != null) else _noise_base(x, z)
	var flat_w := 0.0
	var flat_h := 0.0
	for f in _flats_near(x, z):
		var d: float = Vector2(x, z).distance_to(f[0])
		var r: float = f[1]
		var w := 1.0 - smoothstep(r, r + 14.0, d)
		if w > flat_w:
			flat_w = w
			var cx: Vector2 = f[0]
			flat_h = 0.0 if r > 40.0 else _noise_base(cx.x, cx.y)
	if layout.has("plots"):
		# Houses stand on the lie of the land; only the ground right under them is evened out.
		var sum := 0.0
		flat_w = 0.0
		flat_h = 0.0
		for f in _flats_near(x, z):
			var w: float = 1.0 - smoothstep(float(f[1]), float(f[1]) + 7.0, Vector2(x, z).distance_to(f[0]))
			flat_w = maxf(flat_w, w)
			sum += w * w
			flat_h += w * w * float(f[2])
		flat_h /= maxf(sum, 0.0001)
	h = lerpf(h, flat_h, flat_w)
	var rd := _ravine_dist(x, z)
	if rd < RAVINE_HALF_W:
		h -= RAVINE_DEPTH * (1.0 - smoothstep(3.0, RAVINE_HALF_W, rd))
	if not SWAMPS.is_empty():
		# The bog: the ground sinks to just round the water level, with tussocks above it.
		for i in range(SWAMPS.size()):
			var s: Array = SWAMPS[i]
			var dd := Vector2(x, z).distance_to(s[0])
			var w := clampf((float(s[1]) - dd) / 6.0, 0.0, 1.0)
			if w > 0.0:
				var hum := _noise.get_noise_2d(x * 7.0, z * 7.0) * 0.35 - 0.05
				h = lerpf(h, swamp_level(i) + hum, w)
	for c in _craters_near(x, z):
		var d2: float = Vector2(x, z).distance_to(c[0])
		var r2: float = c[1]
		if d2 < r2:
			h -= float(c[2]) * (1.0 - (d2 / r2) * (d2 / r2))
		elif d2 < r2 + 1.2:
			h += 0.3 * (1.0 - (d2 - r2) / 1.2)  # thrown-up rim
	return h


func _noise_base(x: float, z: float) -> float:
	x = absf(x)  # mirror
	return _noise.get_noise_2d(x, z) * 1.6 + _noise2.get_noise_2d(x, z) * 2.5 + 3.2 * exp(-pow((absf(x) - RIDGE_X) / 16.0, 2.0))


func _near_farm(c: Vector2) -> bool:
	for i in range(1, FLATS.size()):
		if c.distance_to(FLATS[i][0]) < maxf(24.0, float(FLATS[i][1]) + 10.0):
			return true
	for r in ROADS:
		if r.grow(4.0).has_point(c):
			return true
	return false


var _rav_z := Vector2(-INF, INF)
var _crater_cells := {}


## Craters bucketed in 16 m cells so each height sample only checks its neighbours.
func _index_craters() -> void:
	_crater_cells.clear()
	for c in craters:
		var p: Vector2 = c[0]
		var k := Vector2i(floori(p.x / 16.0), floori(p.y / 16.0))
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var kk := k + Vector2i(dx, dz)
				if not _crater_cells.has(kk):
					_crater_cells[kk] = []
				_crater_cells[kk].append(c)


func _craters_near(x: float, z: float) -> Array:
	return _crater_cells.get(Vector2i(floori(x / 16.0), floori(z / 16.0)), [])


func _ravine_dist(x: float, z: float) -> float:
	if z < _rav_z.x or z > _rav_z.y:
		return 99.0  # far from the ravine band: skip the segment maths
	var p := Vector2(x, z)
	var best := INF
	for i in range(RAVINE.size() - 1):
		var a: Vector2 = RAVINE[i]
		var b: Vector2 = RAVINE[i + 1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


func in_ravine(p: Vector3) -> bool:
	return _ravine_dist(p.x, p.z) < 5.0


var dug := {}  # foxholes by 2 m square (Foxholes keeps it)


## Ground height at any point, foxholes & 3D winter plowed road snowbanks included.
func height_at(x: float, z: float) -> float:
	var y := base_at(x, z)
	if _winter_road_sdf_img != null:
		var res := _winter_road_sdf_img.get_width()
		var px := clampi(int(((x + HALF) / (HALF * 2.0)) * float(res)), 0, res - 1)
		var pz := clampi(int(((z + HALF) / (HALF * 2.0)) * float(res)), 0, res - 1)
		var rv := _winter_road_sdf_img.get_pixel(px, pz).r
		if rv > 0.02:
			var d_m := (1.0 - rv) * 5.5
			if d_m > 1.88 and d_m < 3.85:
				var lift := smoothstep(1.88, 2.58, d_m) * (1.0 - smoothstep(2.65, 3.85, d_m))
				y += lift * 0.15
	for dk in decks:
		if (dk["box"] as Rect2).has_point(Vector2(x, z)):
			y = maxf(y, _deck_y(dk, x, z, y))
	if not dug.is_empty():
		for h in dug.get(Vector2i(floori(x * 0.5), floori(z * 0.5)), []):
			y += Foxholes.shape(h, x, z)
	return y


## Bridges men and tanks walk on: [{box, pos, dir, half_l, half_w, y}]. The river bed stays below.
var decks: Array = []


func add_deck(pos: Vector2, dir: Vector2, half_l: float, half_w: float, y: float) -> void:
	var r := half_l + half_w + 5.0
	decks.append({"box": Rect2(pos - Vector2(r, r), Vector2(r, r) * 2.0), "pos": pos, "dir": dir, "half_l": half_l, "half_w": half_w, "y": y})


func _deck_y(dk: Dictionary, x: float, z: float, ground: float) -> float:
	var rel: Vector2 = Vector2(x, z) - (dk["pos"] as Vector2)
	var along := absf(rel.dot(dk["dir"]))
	if absf(rel.dot((dk["dir"] as Vector2).orthogonal())) > float(dk["half_w"]) or along > float(dk["half_l"]) + 3.6:
		return ground
	return lerpf(dk["y"], ground, clampf((along - float(dk["half_l"])) / 3.6, 0.0, 1.0))


func on_deck(x: float, z: float) -> bool:
	for dk in decks:
		var rel: Vector2 = Vector2(x, z) - (dk["pos"] as Vector2)
		if absf(rel.dot(dk["dir"])) < float(dk["half_l"]) + 3.6 and absf(rel.dot((dk["dir"] as Vector2).orthogonal())) < float(dk["half_w"]):
			return true
	return false


## The ground without foxholes (bilinear between the samples of the grid).
func base_at(x: float, z: float) -> float:
	var fx := clampf((x + HALF) / STEP, 0.0, N - 1.001)
	var fz := clampf((z + HALF) / STEP, 0.0, N - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var h00 := heights[iz * N + ix]
	var h10 := heights[iz * N + ix + 1]
	var h01 := heights[(iz + 1) * N + ix]
	var h11 := heights[(iz + 1) * N + ix + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func h(p: Vector3) -> float:
	return height_at(p.x, p.z)


func on_ground(p: Vector3) -> Vector3:
	return Vector3(p.x, height_at(p.x, p.z), p.z)


## Is there a trench here (for the colour of the ground)?
func _in_trench(x: float, z: float) -> bool:
	if not _trench_zone.grow(3.0).has_point(Vector2(absf(x), z)):
		return false
	for t in layout.get("trenches", []):
		var a: Vector2 = t[0]
		var ab: Vector2 = t[1] - a
		var p := Vector2(x, z)
		var k := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		if p.distance_to(a + ab * k) < 2.6:
			return true
	return false


func zone_at(x: float, z: float) -> String:
	var p2 := Vector2(x, z)
	if not _parcel.is_empty():
		var pc := parcel_at(x, z)
		if not pc.is_empty():
			return {"wheat": "field", "orchard": "orchard"}.get(pc["kind"], "")
		for r: Rect2 in WOODS:
			if r.has_point(p2) and not zone_map.zone_at(x, z) in [ZoneMap.Zone.VILLAGE_CORE, ZoneMap.Zone.FARMSTEAD]:
				return "wood"
		return ""
	for r in _orch_cells.get(Vector2i(floori(x / 32.0), floori(z / 32.0)), []):
		if r.has_point(p2):
			return "orchard"
	for f in _flats_near(x, z):
		if float(f[1]) < 40.0 and p2.distance_to(f[0]) < float(f[1]) + 2.0:
			return ""  # farmyard
	for r in TALL:
		if r.has_point(p2) and _ravine_dist(x, z) > 7.0 and absf(z) > 3.0:
			return "tall"
	for r in FIELDS:
		if r.has_point(Vector2(x, z)) and _ravine_dist(x, z) > 7.0 and absf(z) > 3.0:
			return "field"
	if FOREST or not SWAMPS.is_empty():
		for r in ROADS:
			if r.has_point(p2):
				return ""
		for s in SWAMPS:
			if p2.distance_to(s[0]) < float(s[1]):
				return "swamp"
	if FOREST:
		for m in MEADOWS:
			if m.has_point(p2):
				return ""
		for c in CLEARINGS:
			if p2.distance_to(c[0]) < float(c[1]):
				return ""
		for c in THICKETS:
			if p2.distance_to(c[0]) < float(c[1]):
				return "thicket"
		return "wood"
	for r in WOODS:
		if r.has_point(Vector2(x, z)):
			return "wood"
	return ""


## The still water of swamp i.
func swamp_level(i: int) -> float:
	var c: Vector2 = SWAMPS[i][0]
	return _noise_base(c.x, c.y) - 0.45


## How deep in the swamp (0 at its edge, 1 in the middle).
func swamp_depth(x: float, z: float) -> float:
	var best := 0.0
	for s in SWAMPS:
		var d := Vector2(x, z).distance_to(s[0])
		best = maxf(best, clampf((float(s[1]) - d) / 6.0, 0.0, 1.0))
	return best


## Steepest rise to a neighbouring sample: used to block cliffs and slow climbs.
func slope_at(x: float, z: float) -> float:
	if not decks.is_empty() and on_deck(x, z):
		return 0.0
	var c := height_at(x, z)
	var s := 0.0
	for o in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		s = maxf(s, absf(height_at(x + o.x, z + o.y) - c))
	return s


## The ground is drawn in square chunks, so a new crater only rebuilds the chunks it touches.
const CHUNK := 50
var colors := PackedColorArray()
var _blend_uv := PackedVector2Array()
var _blend_uv2 := PackedVector2Array()
var _chunks := {}
var plan_map: GroundPlan = null
var _body: StaticBody3D
var _hm: HeightMapShape3D


func build(parent: Node3D) -> void:
	colors.resize(N * N)
	_blend_uv.resize(N * N)
	_blend_uv2.resize(N * N)
	for iz in range(N):
		Loading.beat()
		for ix in range(N):
			var idx_i := iz * N + ix
			var wx := ix * STEP - HALF
			var wz := iz * STEP - HALF
			colors[idx_i] = _color(wx, wz)
			_blend_uv[idx_i] = _zone_uv(wx, wz)
			_blend_uv2[idx_i] = _zone_uv2(wx, wz)
	material = _make_material()
	if layout.has("plots"):
		plan_map = GroundPlan.new()
		plan_map.build(layout, HALF)
		material.set_shader_parameter("plan_map", plan_map.tex)
		material.set_shader_parameter("has_plan", true)
		material.set_shader_parameter("map_half", HALF)
	if blueprint != null and not blueprint.roads.is_empty():
		var rsdf_tex := _bake_blueprint_road_sdf()
		material.set_shader_parameter("road_sdf_map", rsdf_tex)
		material.set_shader_parameter("has_road_sdf", true)
		material.set_shader_parameter("map_half", HALF)
	_body = StaticBody3D.new()
	_body.name = "Terrain"
	_body.collision_layer = MASK_WORLD
	_body.collision_mask = 0
	var shape := CollisionShape3D.new()
	_hm = HeightMapShape3D.new()
	_hm.map_width = N
	_hm.map_depth = N
	_hm.map_data = heights
	shape.shape = _hm
	shape.scale = Vector3(STEP, 1.0, STEP)
	_body.add_child(shape)
	parent.add_child(_body)
	var nc := ceili(float(N - 1) / CHUNK)
	for cz in range(nc):
		for cx in range(nc):
			_build_chunk(Vector2i(cx, cz))
	_build_diorama_frame(parent)
	if blueprint != null:
		_build_blueprint_features(parent)


## Returns exact terrain surface normal at (x, z) for aligning fallen soldiers & props to crater slopes.
func normal_at(x: float, z: float) -> Vector3:
	var e := maxf(STEP, 1.0)
	var hl := height_at(x - e, z)
	var hr := height_at(x + e, z)
	var hd := height_at(x, z - e)
	var hu := height_at(x, z + e)
	return Vector3(hl - hr, 2.0 * e, hd - hu).normalized()


## Dynamically excavates a crater with an irregular raised rim in heights[], updates HeightMapShape3D,
## and rebuilds only the affected terrain chunks (recalculating smooth local normals for shadows).
func deform_crater(wx: float, wz: float, rad: float, depth: float, rim_h: float, phase: float) -> void:
	if heights.is_empty():
		return
	var reach := rad * 1.55
	var ix0 := clampi(floori((wx - reach + HALF) / STEP), 1, N - 2)
	var ix1 := clampi(ceili((wx + reach + HALF) / STEP), 1, N - 2)
	var iz0 := clampi(floori((wz - reach + HALF) / STEP), 1, N - 2)
	var iz1 := clampi(ceili((wz + reach + HALF) / STEP), 1, N - 2)
	for iz in range(iz0, iz1 + 1):
		var pz := iz * STEP - HALF
		var dz := pz - wz
		for ix in range(ix0, ix1 + 1):
			var px := ix * STEP - HALF
			var dx := px - wx
			var dist := sqrt(dx * dx + dz * dz)
			if dist > reach:
				continue
			var ang := atan2(dz, dx)
			var jag := 1.0 + sin(ang * 5.0 + phase) * 0.14 + cos(ang * 8.0 - phase * 1.2) * 0.10
			var nd := dist / maxf(0.25, rad * jag)
			var idx_i := iz * N + ix
			# On coarse 2m large-map grids, soften vertical drop & lip smoothly so craters never expose flat polygonal triangle steps!
			var coarse_k := 0.54 if STEP >= 1.5 else 1.0
			if nd < 1.0:
				var bowl := (1.0 - nd * nd)
				bowl = bowl * bowl * (3.0 - 2.0 * bowl) if STEP >= 1.5 else bowl
				heights[idx_i] -= depth * coarse_k * bowl
			elif nd < 1.50:
				var rt := (nd - 1.0) / 0.50
				var lip := sin(rt * PI) * rim_h * (0.45 if STEP >= 1.5 else 1.0) * (0.78 + 0.28 * sin(ang * 3.0 + phase))
				heights[idx_i] += lip

	if _hm != null:
		_hm.map_data = heights
	var cx0 := maxi(0, (ix0 - 1) / CHUNK)
	var cx1 := mini(ceili(float(N - 1) / CHUNK) - 1, (ix1 + 1) / CHUNK)
	var cz0 := maxi(0, (iz0 - 1) / CHUNK)
	var cz1 := mini(ceili(float(N - 1) / CHUNK) - 1, (iz1 + 1) / CHUNK)
	for cz in range(cz0, cz1 + 1):
		for cx in range(cx0, cx1 + 1):
			_build_chunk(Vector2i(cx, cz))
	_dyn_craters.append(Vector3(wx, wz, rad))
	if _snowbank_root != null and is_instance_valid(_snowbank_root) and _winter_road_sdf_img != null:
		var sres := _winter_road_sdf_img.get_width()
		var spx := clampi(int(((wx + HALF) / (HALF * 2.0)) * float(sres)), 0, sres - 1)
		var spz := clampi(int(((wz + HALF) / (HALF * 2.0)) * float(sres)), 0, sres - 1)
		if _winter_road_sdf_img.get_pixel(spx, spz).r > 0.01 or road_coverage(wx, wz) > 0.01:
			_build_winter_road_snowbanks(_snowbank_root)


func _build_blueprint_features(parent: Node3D) -> void:
	var root := Node3D.new()
	root.name = "BlueprintFeatures"
	parent.add_child(root)

	# 1. Legacy river water plane skipped on WINTER (RiverSystem renders dark frozen cracked glacial ice instead of flat cyan!)
	if not blueprint.rivers.is_empty() and str(blueprint.params.get("biome", "")) != "WINTER":
		var wmi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(HALF * 2.0, HALF * 2.0)
		wmi.mesh = pm
		var wmat := StandardMaterial3D.new()
		wmat.albedo_color = Color(0.14, 0.19, 0.22, 0.88)
		wmat.roughness = 0.18
		wmat.metallic = 0.10
		wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		wmi.material_override = wmat
		wmi.position = Vector3(0.0, -0.32, 0.0)
		root.add_child(wmi)

	# 2. Timber/stone bridges over river crossings
	if not blueprint.bridges.is_empty():
		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = Color(0.38, 0.30, 0.21)
		bmat.roughness = 0.92
		for br in blueprint.bridges:
			var p: Vector2 = br["pos"]
			var d: Vector2 = br["dir"]
			var w: float = float(br["width"])
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(24.0, 0.65, w)
			mi.mesh = bm
			mi.material_override = bmat
			mi.position = Vector3(p.x, 0.35, p.y)
			mi.rotation.y = -atan2(d.y, d.x)
			root.add_child(mi)
			var bbody := StaticBody3D.new()
			bbody.collision_layer = 1
			bbody.collision_mask = 0
			bbody.position = mi.position
			bbody.rotation.y = mi.rotation.y
			var bcs := CollisionShape3D.new()
			var bsh := BoxShape3D.new()
			bsh.size = Vector3(24.0, 0.65, w)
			bcs.shape = bsh
			bbody.add_child(bcs)
			root.add_child(bbody)
			add_deck(p, d.normalized(), 12.0, w * 0.5, 0.68)

	# 3. Real 3D buildings in blueprint positions (rural Eastern Front villages)
	if not blueprint.buildings.is_empty():
		var rng_b := RandomNumberGenerator.new()
		rng_b.seed = MapCode.hash_string(blueprint.code + "_bldgs") & 0x7FFFFFFF
		for b in blueprint.buildings:
			var p: Vector2 = b["pos"]
			var kind: String = str(b["kind"])
			var t_kind := "modular_civic" if kind == "civic" else ("modular_barn" if kind == "factory" else "modular_house")
			var entry := {"t": t_kind, "c": p, "yaw": -float(b["yaw"]), "style": "plaster", "damage": 0}
			ModularBuildingKit.build_entry(root, entry, self, rng_b)
			layout["blueprint_buildings"].append(entry)
		if str(blueprint.params.get("biome", "")) == "WINTER":
			PropField.snow_over(root)

	# 4 & 5. Replace geometric hedgerow blocks and sphere forests with GPU-instanced OrganicTrees
	_build_blueprint_organic_trees(root)
	# 6. On Winter maps, build smooth 3D shadow-casting plowed snowbank ribbons flanking BOTH sides of every road!
	if str(blueprint.params.get("biome", "")) == "WINTER" and not blueprint.roads.is_empty():
		_build_winter_road_snowbanks(root)


var _winter_road_sdf_img: Image = null


## 2-pass Chaikin corner-cutting smoother so winter road bends & 3D snowbanks sweep gracefully with ZERO sharp angular polyline kinks!
func _smooth_road_chain(raw_pts: PackedVector2Array) -> PackedVector2Array:
	if raw_pts.size() < 3:
		return raw_pts
	var pts: Array[Vector2] = []
	for p in raw_pts:
		pts.append(p)
	for _pass in range(2):
		var nxt: Array[Vector2] = [pts[0]]
		for i in range(pts.size() - 1):
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			nxt.append(a.lerp(b, 0.25))
			nxt.append(a.lerp(b, 0.75))
		nxt.append(pts[pts.size() - 1])
		pts = nxt
	return PackedVector2Array(pts)


## Fast 2048x2048 sub-decimeter road Euclidean SDF texture (uses Chaikin-smoothed road splines -> silky curves, ZERO kinks!).
func _bake_blueprint_road_sdf() -> ImageTexture:
	const RES := 2048
	const MAX_D := 5.5
	var img := Image.create(RES, RES, false, Image.FORMAT_R8)
	img.fill(Color(0.0, 0.0, 0.0, 1.0))
	var px_per_m := float(RES) / (HALF * 2.0)
	var pad_px := ceili(MAX_D * px_per_m) + 2
	for rd in blueprint.roads:
		var pts := _smooth_road_chain(rd["pts"])
		for si in range(pts.size() - 1):
			var a: Vector2 = pts[si]
			var b: Vector2 = pts[si + 1]
			var x0 := clampi(floori((minf(a.x, b.x) + HALF) * px_per_m) - pad_px, 0, RES - 1)
			var x1 := clampi(ceili((maxf(a.x, b.x) + HALF) * px_per_m) + pad_px, 0, RES - 1)
			var z0 := clampi(floori((minf(a.y, b.y) + HALF) * px_per_m) - pad_px, 0, RES - 1)
			var z1 := clampi(ceili((maxf(a.y, b.y) + HALF) * px_per_m) + pad_px, 0, RES - 1)
			var ab := b - a
			var ab2 := maxf(0.0001, ab.length_squared())
			for pz in range(z0, z1 + 1):
				var wz := (float(pz) + 0.5) / px_per_m - HALF
				for px in range(x0, x1 + 1):
					var wx := (float(px) + 0.5) / px_per_m - HALF
					var ap := Vector2(wx, wz) - a
					var t := clampf(ap.dot(ab) / ab2, 0.0, 1.0)
					var d := ap.distance_to(ab * t)
					if d < MAX_D:
						var v := clampf(1.0 - d / MAX_D, 0.0, 1.0)
						var cur := img.get_pixel(px, pz).r
						if v > cur:
							img.set_pixel(px, pz, Color(v, 0.0, 0.0, 1.0))
	if str(blueprint.params.get("biome", "")) == "WINTER":
		_winter_road_sdf_img = img
	return ImageTexture.create_from_image(img)


## Builds velvety-smooth, sleek ankle-high (0.15m) plowed winter snowdrifts flanking road shoulders,
## smoothly tapered at every end/junction/crater so snowbanks NEVER form 90° cut-off walls, faceted ridges, or float over shell craters!
func _build_winter_road_snowbanks(root: Node3D) -> void:
	_snowbank_root = root
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	# Sleek, realistic 0.15m ankle-high plowed snowdrift cross-section (wider soft shoulders -> ZERO waist-high dikes!)
	var prof := [
		[1.88, -0.05, 1.0],
		[2.24, 0.11, 0.36],
		[2.60, 0.15, 0.05],
		[3.18, 0.07, 0.0],
		[3.88, -0.05, 0.0],
	]
	var n_prof := prof.size()
	var smooth_roads: Array[PackedVector2Array] = []
	for rd in blueprint.roads:
		smooth_roads.append(_smooth_road_chain(rd["pts"]))
	for r_idx in range(smooth_roads.size()):
		var raw_pts: PackedVector2Array = smooth_roads[r_idx]
		if raw_pts.size() < 2:
			continue
		var chain: Array[Vector2] = []
		for si in range(raw_pts.size() - 1):
			var p0: Vector2 = raw_pts[si]
			var p1: Vector2 = raw_pts[si + 1]
			var steps := maxi(1, int(ceilf(p0.distance_to(p1) / 1.4)))
			for k in range(steps):
				chain.append(p0.lerp(p1, float(k) / float(steps)))
		chain.append(raw_pts[raw_pts.size() - 1])
		if chain.size() < 3:
			continue
		for side_sgn in [-1.0, 1.0]:
			var rings: Array = []
			for i in range(chain.size()):
				var p: Vector2 = chain[i]
				var p_prev: Vector2 = chain[maxi(0, i - 1)]
				var p_next: Vector2 = chain[mini(chain.size() - 1, i + 1)]
				var tangent := (p_next - p_prev).normalized()
				var right := Vector2(-tangent.y, tangent.x) * float(side_sgn)
				# Long smooth 6-step (~8.5m) end-taper sinking gently underground -> ZERO 90-degree flat cut-off end walls!
				var end_t := minf(clampf(float(i) / 6.0, 0.0, 1.0), clampf(float(chain.size() - 1 - i) / 6.0, 0.0, 1.0))
				var end_fade := end_t * end_t * (3.0 - 2.0 * end_t)
				var crest_2d := p + right * 2.60
				var cross_clear := 1.0
				for o_idx in range(smooth_roads.size()):
					if o_idx == r_idx:
						continue
					var opts: PackedVector2Array = smooth_roads[o_idx]
					for oi in range(opts.size() - 1):
						var cl := Geometry2D.get_closest_point_to_segment(crest_2d, opts[oi], opts[oi + 1])
						var od := crest_2d.distance_to(cl)
						if od < 4.8:
							cross_clear = minf(cross_clear, smoothstep(2.2, 4.8, od))
				# Also taper cleanly before river banks & bridges
				if blueprint.sample_river(crest_2d.x, crest_2d.y) > 0.02:
					cross_clear = 0.0
				# Smoothly blast away snowbank height inside any shell crater radius -> ZERO floating ridge over craters!
				var crater_clear := 1.0
				for cr in _dyn_craters:
					var cd := crest_2d.distance_to(Vector2(cr.x, cr.y))
					if cd < cr.z * 1.65:
						crater_clear = minf(crater_clear, smoothstep(cr.z * 0.72, cr.z * 1.65, cd))
				var clump := 0.90 + 0.12 * sin(float(i) * 0.55 + side_sgn * 1.9) + 0.06 * cos(float(i) * 1.25 - side_sgn * 0.8)
				var h_mul := end_fade * cross_clear * crater_clear * clump
				var ring: Array = []
				for pi in range(n_prof):
					var off_m: float = float(prof[pi][0]) + sin(float(i) * 0.45 + float(pi) * 1.1) * 0.08
					var dy: float = float(prof[pi][1])
					var toe_w: float = float(prof[pi][2])
					var wp2 := p + right * off_m
					var gy := base_at(wp2.x, wp2.y)
					# When tapered to 0 (ends, intersections, craters), sink smoothly 5cm beneath terrain so zero sharp lip ever shows!
					var y_pos := gy + lerpf(-0.05, dy, h_mul) if dy > 0.0 else gy + dy
					ring.append([Vector3(wp2.x, y_pos, wp2.y), toe_w])
				rings.append(ring)
			for i in range(rings.size() - 1):
				var r0: Array = rings[i]
				var r1: Array = rings[i + 1]
				for pi in range(n_prof - 1):
					var v00: Vector3 = r0[pi][0]; var c00 := Color(float(r0[pi][1]), 0.0, 0.0)
					var v01: Vector3 = r0[pi + 1][0]; var c01 := Color(float(r0[pi + 1][1]), 0.0, 0.0)
					var v10: Vector3 = r1[pi][0]; var c10 := Color(float(r1[pi][1]), 0.0, 0.0)
					var v11: Vector3 = r1[pi + 1][0]; var c11 := Color(float(r1[pi + 1][1]), 0.0, 0.0)
					if side_sgn > 0.0:
						st.set_color(c00); st.add_vertex(v00); st.set_color(c10); st.add_vertex(v10); st.set_color(c11); st.add_vertex(v11)
						st.set_color(c00); st.add_vertex(v00); st.set_color(c11); st.add_vertex(v11); st.set_color(c01); st.add_vertex(v01)
					else:
						st.set_color(c00); st.add_vertex(v00); st.set_color(c01); st.add_vertex(v01); st.set_color(c11); st.add_vertex(v11)
						st.set_color(c00); st.add_vertex(v00); st.set_color(c11); st.add_vertex(v11); st.set_color(c10); st.add_vertex(v10)
	st.index()
	st.generate_normals()
	var mesh := st.commit()
	if mesh == null or mesh.get_surface_count() == 0:
		return
	if snowbank_mat == null:
		var bsh := Shader.new()
		bsh.code = """
shader_type spatial;
render_mode cull_back, depth_draw_opaque;
uniform sampler2D tex_snow : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D nor_snow : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_scars : filter_linear, repeat_disable;
uniform bool has_scars = false;
uniform float map_half = 150.0;
varying vec3 wpos;
varying vec3 wnorm;
float bh21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float bvn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(bh21(i), bh21(i + vec2(1.0, 0.0)), f.x), mix(bh21(i + vec2(0.0, 1.0)), bh21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float bfbm3(vec2 p) {
	return 0.52 * bvn(p) + 0.31 * bvn(p * 2.07 + vec2(13.4, 7.1)) + 0.17 * bvn(p * 4.19 + vec2(27.8, 19.3));
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec2 uv_s = wpos.xz * 0.14;
	vec3 stex = texture(tex_snow, uv_s).rgb;
	float luma = dot(stex, vec3(0.30, 0.55, 0.15));
	// Cold overcast silver snowbank crest + steel-slate lee slope + warm-dark frozen slush road-facing inner toe!
	vec3 bank_col = mix(vec3(0.44, 0.51, 0.60), vec3(0.76, 0.80, 0.85), clamp(wnorm.y * 0.72 + luma * 0.28, 0.0, 1.0));
	float mud_n = bfbm3(wpos.xz * 1.35);
	float scuff = clamp(COLOR.r * (0.45 + 0.50 * mud_n), 0.0, 0.78);
	bank_col = mix(bank_col, vec3(0.16, 0.132, 0.105) * (0.85 + 0.30 * mud_n), scuff * 0.64);
	float rough_out = mix(0.84, 0.92, scuff);
	float ndepth_out = 0.32;
	// Sample live battlefield scars so nearby shell blasts feather powdery coal soot & frozen mud clods across the tapered lip!
	if (has_scars) {
		vec2 suv = clamp((wpos.xz + vec2(map_half)) / max(1.0, map_half * 2.0), vec2(0.0), vec2(1.0));
		vec4 sc = texture(tex_scars, suv);
		float cm = clamp(max(sc.r, sc.g), 0.0, 1.0);
		if (cm > 0.01) {
			float soot_k = smoothstep(0.01, 0.46, sc.r) * (0.68 + 0.32 * mud_n);
			bank_col = mix(bank_col, vec3(0.22, 0.21, 0.20) * (0.86 + 0.26 * bvn(wpos.xz * 8.0)), clamp(soot_k * 0.64, 0.0, 0.64));
			float clod_k = smoothstep(0.32, 0.76, sc.r + (mud_n - 0.5) * 0.22);
			bank_col = mix(bank_col, vec3(0.095, 0.074, 0.054) * (0.82 + 0.36 * mud_n), clamp(clod_k * 0.88, 0.0, 0.88));
			bank_col = mix(bank_col, vec3(0.062, 0.052, 0.044), clamp(smoothstep(0.30, 0.84, sc.g) * 0.74, 0.0, 0.74));
			rough_out = 0.95;
			ndepth_out = 0.48;
		}
	}
	// Exact same drifting storm-cloud shadows as TERRAIN_SHADER for seamless visual lock!
	vec2 cloud_uv = wpos.xz * 0.0054 + vec2(TIME * 0.012, TIME * 0.007);
	vec2 cloud_w = vec2(bfbm3(cloud_uv * 0.85 + vec2(3.1, 1.7)), bfbm3(cloud_uv * 0.85 + vec2(8.4, 5.2))) - 0.5;
	float cloud_shadow = smoothstep(0.45, 0.76, bfbm3(cloud_uv + cloud_w * 0.95));
	bank_col *= mix(vec3(1.0), vec3(0.66, 0.72, 0.80), cloud_shadow * 0.34);
	ALBEDO = clamp(bank_col * (0.94 + 0.12 * luma), vec3(0.036), vec3(0.86));
	NORMAL_MAP = texture(nor_snow, uv_s).rgb;
	NORMAL_MAP_DEPTH = ndepth_out;
	ROUGHNESS = rough_out;
	SPECULAR = 0.20;
}
"""
		var bmat := ShaderMaterial.new()
		bmat.shader = bsh
		bmat.set_shader_parameter("map_half", HALF)
		const PBR_DIR := "res://assets/textures/pbr_cc0/"
		if ResourceLoader.exists(PBR_DIR + "snow_02_albedo.jpg"):
			bmat.set_shader_parameter("tex_snow", load(PBR_DIR + "snow_02_albedo.jpg"))
			bmat.set_shader_parameter("nor_snow", load(PBR_DIR + "snow_02_normal.jpg"))
		snowbank_mat = bmat
	if _snowbank_mi != null and is_instance_valid(_snowbank_mi):
		_snowbank_mi.mesh = mesh
	else:
		var mi := MeshInstance3D.new()
		mi.name = "WinterRoadSnowbanks"
		mi.mesh = mesh
		mi.material_override = snowbank_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		root.add_child(mi)
		_snowbank_mi = mi


func _build_blueprint_organic_trees(root: Node3D) -> void:
	var biome_k := str(blueprint.params.get("biome", "AUTUMN"))
	var pal: Array = FoliageConfig.AUTUMN_CANOPY_COLORS
	if biome_k == "SUMMER":
		pal = FoliageConfig.SUMMER_CANOPY_COLORS
	elif biome_k == "WINTER":
		pal = FoliageConfig.WINTER_CANOPY_COLORS
	elif biome_k == "DESERT":
		pal = FoliageConfig.DESERT_CANOPY_COLORS

	var rng := RandomNumberGenerator.new()
	rng.seed = MapCode.hash_string(blueprint.code + "_organic_trees") & 0x7FFFFFFF
	var placements: Array = []

	var smooth_roads_t: Array[PackedVector2Array] = []
	for rd in blueprint.roads:
		smooth_roads_t.append(_smooth_road_chain(rd["pts"]))
	var near_bp_road := func(wx: float, wz: float, min_d: float) -> bool:
		var pt := Vector2(wx, wz)
		for sr in smooth_roads_t:
			for si in range(sr.size() - 1):
				if pt.distance_to(Geometry2D.get_closest_point_to_segment(pt, sr[si], sr[si + 1])) < min_d:
					return true
		return false

	# A. Organic hedgerow rows along BSP field borders (varied heights, species & seasonal tones, strictly clear of roads!)
	for hd in blueprint.field_hedges:
		var a: Vector2 = hd["a"]; var b: Vector2 = hd["b"]
		var length := a.distance_to(b)
		var n_trees := maxi(2, int(round(length / 5.2)))
		for i in range(n_trees):
			var t := (float(i) + rng.randf_range(0.1, 0.9)) / float(n_trees)
			var p := a.lerp(b, t) + Vector2(rng.randf_range(-1.2, 1.2), rng.randf_range(-1.2, 1.2))
			if absf(p.x) > HALF - 4.0 or absf(p.y) > HALF - 4.0 or blueprint.sample_river(p.x, p.y) > 0.06 or near_bp_road.call(p.x, p.y, 8.5):
				continue
			var sp := _pick_weighted_species(rng, FoliageConfig.HEDGE_WEIGHTS)
			if biome_k == "WINTER":
				var wr := rng.randf()
				sp = "conifer" if wr < 0.62 else ("dead" if wr < 0.82 else ("pine" if wr < 0.92 else "broadleaf_slim"))
			var sc := rng.randf_range(0.68, 1.18)
			var h_sc := sc * rng.randf_range(0.85, 1.28)
			var gy := height_at(p.x, p.y)
			var tilt := Basis(Vector3.RIGHT, rng.randf_range(-0.06, 0.06)) * Basis(Vector3.FORWARD, rng.randf_range(-0.06, 0.06))
			var basis := Basis(Vector3.UP, rng.randf() * TAU) * tilt
			var xf := Transform3D(basis.scaled(Vector3(sc, h_sc, sc)), Vector3(p.x, gy - 0.05, p.y))
			var col: Color = (FoliageConfig.CONIFER_COLORS[rng.randi() % FoliageConfig.CONIFER_COLORS.size()] if (sp == "conifer" and biome_k != "WINTER") else pal[rng.randi() % pal.size()]) * rng.randf_range(0.86, 1.14)
			placements.append({"species": sp, "xf": xf, "color": col})

	# B. Domain-warped organic forest groves (taller dense core -> shorter sparse edges)
	var step_m := 7.2
	var z := -HALF + 8.0
	while z < HALF - 8.0:
		var x := -HALF + 8.0
		while x < HALF - 8.0:
			var wd := blueprint.sample_woods(x, z)
			if wd > 0.14 and rng.randf() < (0.38 + wd * 0.62):
				var jx := x + rng.randf_range(-3.0, 3.0)
				var jz := z + rng.randf_range(-3.0, 3.0)
				if blueprint.sample_river(jx, jz) < 0.06 and not near_bp_road.call(jx, jz, 8.5):
					var sp := _pick_weighted_species(rng, FoliageConfig.FOREST_WEIGHTS)
					if biome_k == "WINTER":
						var wr2 := rng.randf()
						sp = "conifer" if wr2 < 0.66 else ("dead" if wr2 < 0.84 else ("pine" if wr2 < 0.94 else "broadleaf_slim"))
					var sc := lerpf(0.65, 1.42, wd) * rng.randf_range(0.84, 1.22)
					var h_sc := sc * rng.randf_range(0.88, 1.26)
					var gy := height_at(jx, jz)
					var tilt := Basis(Vector3.RIGHT, rng.randf_range(-0.07, 0.07)) * Basis(Vector3.FORWARD, rng.randf_range(-0.07, 0.07))
					var basis := Basis(Vector3.UP, rng.randf() * TAU) * tilt
					var xf := Transform3D(basis.scaled(Vector3(sc, h_sc, sc)), Vector3(jx, gy - 0.05, jz))
					var col: Color = (FoliageConfig.CONIFER_COLORS[rng.randi() % FoliageConfig.CONIFER_COLORS.size()] if (sp == "conifer" and biome_k != "WINTER") else pal[rng.randi() % pal.size()]) * rng.randf_range(0.85, 1.15)
					placements.append({"species": sp, "xf": xf, "color": col})
			x += step_m
		z += step_m

	OrganicTrees.populate(root, placements, biome_k)


func _pick_weighted_species(rng: RandomNumberGenerator, weights: Dictionary) -> String:
	var r := rng.randf()
	var acc := 0.0
	for k in weights.keys():
		acc += float(weights[k])
		if r <= acc:
			return str(k)
	return "broadleaf_wide"


## The land outside the map. Strips and blocks of field in their own colours, broken by woods; no picture repeats.
const FAR_COUNTRY := """
shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform sampler2D meadow : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float autumn = 0.0;
uniform float map_half = 400.0;
varying vec3 at;
float h2(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}
float f2(vec2 p) { return n2(p) * 0.55 + n2(p * 2.13 + 7.1) * 0.29 + n2(p * 4.31 + 3.7) * 0.16; }
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = at.xz;
	float away = length(VERTEX);
	vec2 bent = p + (vec2(f2(p * 0.0045), f2(p * 0.0045 + 19.0)) - 0.5) * 150.0;
	// Each district lays its fields its own way.
	float turn = floor(n2(p * 0.0011 + 5.0) * 4.0) * 0.55 + 0.3;
	vec2 q = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * bent;
	vec2 cell = q / vec2(230.0, 120.0);
	cell.x += h2(vec2(floor(cell.y), 3.0)) * 0.8;
	vec2 id = floor(cell);
	float pick = h2(id + 11.0);
	vec3 green = mix(vec3(0.085, 0.100, 0.042), vec3(0.125, 0.128, 0.060), f2(p * 0.012));
	vec3 fallow = mix(vec3(0.105, 0.083, 0.056), vec3(0.150, 0.120, 0.080), f2(p * 0.019 + 4.0));
	vec3 ripe = mix(vec3(0.200, 0.160, 0.080), vec3(0.265, 0.222, 0.125), f2(p * 0.015 + 9.0));
	vec3 c = pick < 0.46 ? green : (pick < 0.74 ? fallow : (pick < 0.90 ? ripe * 0.86 : green * 0.80));
	vec2 in_ = min(fract(cell), 1.0 - fract(cell)) * vec2(230.0, 120.0);
	c = mix(c, green * 0.62, (1.0 - smoothstep(2.0, 7.0, min(in_.x, in_.y))) * 0.6);  // the unmown strip between two fields
	c = mix(c, c * vec3(1.18, 0.98, 0.76), autumn * 0.7);
	c *= 0.78 + 0.44 * f2(p * 0.05 + 2.0);
	float wood = smoothstep(0.555, 0.60, f2(p * 0.0031 + 31.0) * 0.8 + f2(p * 0.02) * 0.2);
	c = mix(c, mix(vec3(0.028, 0.038, 0.019), vec3(0.060, 0.050, 0.024), autumn) * (0.6 + 0.8 * n2(p * 0.16)), wood);
	// Next to the border it is the same meadow as inside.
	float out_ = max(abs(p.x), abs(p.y)) - map_half;
	c = mix(green, c, smoothstep(0.0, 60.0, out_ + (f2(p * 0.03) - 0.5) * 50.0));
	float blade = dot(texture(meadow, p * 0.11).rgb, vec3(0.333)) + dot(texture(meadow, p.yx * 0.037 + 0.3).rgb, vec3(0.333));
	c *= mix(clamp(0.35 + blade * 1.35, 0.6, 1.5), 1.0, smoothstep(60.0, 260.0, away));
	ALBEDO = c;
	ROUGHNESS = 1.0;
}
"""


## Double crisp diorama border around the playable board + pale faded outer terrain skirt
## so the arena reads like a physical military tabletop diorama.
func _build_diorama_frame(parent: Node3D) -> void:
	var holder := Node3D.new()
	holder.name = "DioramaFrame"
	parent.add_child(holder)

	var bk := str(blueprint.params.get("biome", "AUTUMN")) if blueprint != null else "AUTUMN"
	var is_win_skirt := bk == "WINTER"
	var y_top := 0.35
	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.46, 0.51, 0.58) if is_win_skirt else Color(0.17, 0.14, 0.10)
	dark_mat.roughness = 0.95

	var light_mat := StandardMaterial3D.new()
	light_mat.albedo_color = Color(0.60, 0.65, 0.72) if is_win_skirt else Color(0.36, 0.31, 0.22)
	light_mat.roughness = 0.95

	var outer_w := 0.9
	var inner_w := 0.35
	var span := HALF * 2.0
	for spec in [
		[dark_mat, outer_w, HALF + outer_w * 0.5, y_top + 0.05],
		[light_mat, inner_w, HALF - inner_w * 0.5, y_top + 0.14],
	]:
		var mat: Material = spec[0]
		var w: float = spec[1]
		var off: float = spec[2]
		var yy: float = spec[3]
		for side in [
			[Vector3(0, yy, -off), Vector3(span + w * 2.0, 0.18, w)],
			[Vector3(0, yy, off), Vector3(span + w * 2.0, 0.18, w)],
			[Vector3(-off, yy, 0), Vector3(w, 0.18, span + w * 2.0)],
			[Vector3(off, yy, 0), Vector3(w, 0.18, span + w * 2.0)],
		]:
			var bm := BoxMesh.new()
			bm.size = side[1]
			var mi := MeshInstance3D.new()
			mi.mesh = bm
			mi.material_override = mat
			mi.position = side[0]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(mi)

	# The country beyond the map: fields, pasture and woods as far as the sky (snow in winter).
	var skirt_mat: Material
	if is_win_skirt:
		var snow := StandardMaterial3D.new()
		snow.roughness = 0.96
		snow.cull_mode = BaseMaterial3D.CULL_DISABLED
		snow.albedo_color = Color(0.76, 0.81, 0.87)
		const PBR_WIN := "res://assets/textures/pbr_cc0/snow_field_aerial_albedo.jpg"
		if ResourceLoader.exists(PBR_WIN):
			snow.albedo_texture = load(PBR_WIN)
			snow.uv1_triplanar = true
			snow.uv1_world_triplanar = true
			snow.uv1_scale = Vector3.ONE * 0.025
		skirt_mat = snow
	else:
		var land := ShaderMaterial.new()
		land.shader = Shader.new()
		land.shader.code = FAR_COUNTRY
		land.set_shader_parameter("meadow", load(TEX_DIR + "steppe_meadow_01.jpg"))
		land.set_shader_parameter("autumn", 1.0 if bk == "AUTUMN" else 0.0)
		land.set_shader_parameter("map_half", HALF)
		skirt_mat = land
	# The country goes on past the edge of the map: it starts at the height of the border and levels out.
	var level := 0.0
	for k in range(16):
		var t := -HALF + (k + 0.5) * HALF / 8.0
		level += (height_at(t, -HALF) + height_at(t, HALF) + height_at(-HALF, t) + height_at(HALF, t)) / 64.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var out := [0.0, 14.0, 45.0, 110.0, HALF * 2.2, 3000.0]
	var n := 48
	for side in range(4):
		for r in range(out.size()):
			for k in range(n + 1):
				var t := (float(k) / n * 2.0 - 1.0)
				var e := Vector2(t * HALF, -HALF).rotated(side * PI * 0.5)
				var o: Vector2 = (Vector2(t, -1.0) * (HALF + out[r])).rotated(side * PI * 0.5)
				var lim := HALF - 0.5
				var y: float = lerpf(height_at(clampf(e.x, -lim, lim), clampf(e.y, -lim, lim)) - 0.02, level, smoothstep(0.0, 110.0, out[r]))
				st.set_normal(Vector3.UP)
				st.add_vertex(Vector3(o.x, y, o.y))
	for side in range(4):
		for r in range(out.size() - 1):
			for k in range(n):
				var i := side * out.size() * (n + 1) + r * (n + 1) + k
				for q in [i, i + n + 2, i + 1, i, i + n + 1, i + n + 2]:
					st.add_index(q)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = skirt_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mi)


func _build_chunk(k: Vector2i) -> void:
	var x0 := k.x * CHUNK
	var z0 := k.y * CHUNK
	var x1 := mini(x0 + CHUNK, N - 1)
	var z1 := mini(z0 + CHUNK, N - 1)
	var w := x1 - x0 + 1
	var d := z1 - z0 + 1
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var idx := PackedInt32Array()
	verts.resize(w * d)
	cols.resize(w * d)
	norms.resize(w * d)
	uvs.resize(w * d)
	uv2s.resize(w * d)
	for iz in range(z0, z1 + 1):
		for ix in range(x0, x1 + 1):
			var i := iz * N + ix
			var j := (iz - z0) * w + (ix - x0)
			verts[j] = Vector3(ix * STEP - HALF, heights[i], iz * STEP - HALF)
			cols[j] = colors[i]
			uvs[j] = _blend_uv[i]
			uv2s[j] = _blend_uv2[i]
			var hl := heights[i - 1] if ix > 0 else heights[i]
			var hr := heights[i + 1] if ix < N - 1 else heights[i]
			var hd := heights[i - N] if iz > 0 else heights[i]
			var hu := heights[i + N] if iz < N - 1 else heights[i]
			norms[j] = Vector3(hl - hr, 2.0 * STEP, hd - hu).normalized()
	idx.resize((w - 1) * (d - 1) * 6)
	var n := 0
	for iz in range(d - 1):
		for ix in range(w - 1):
			var a := iz * w + ix
			idx[n] = a
			idx[n + 1] = a + 1
			idx[n + 2] = a + w
			idx[n + 3] = a + 1
			idx[n + 4] = a + w + 1
			idx[n + 5] = a + w
			n += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi: MeshInstance3D = _chunks.get(k)
	if mi == null:
		mi = MeshInstance3D.new()
		mi.material_override = material
		_body.add_child(mi)
		_chunks[k] = mi
	mi.mesh = mesh


## A shell or grenade digs a crater: the ground sinks, a rim of earth is thrown up and
## the soil around goes dark. Gameplay (feet, cover, rays) sees the new ground at once.
## Returns false when the spot cannot change (outside the map).
func deform(at: Vector3, radius: float, depth: float) -> bool:
	if absf(at.x) > HALF - 2.0 or absf(at.z) > HALF - 2.0 or radius < 0.3:
		return false
	var reach := radius + 1.2
	var ix0 := clampi(floori((at.x - reach + HALF) / STEP), 0, N - 1)
	var ix1 := clampi(ceili((at.x + reach + HALF) / STEP), 0, N - 1)
	var iz0 := clampi(floori((at.z - reach + HALF) / STEP), 0, N - 1)
	var iz1 := clampi(ceili((at.z + reach + HALF) / STEP), 0, N - 1)
	var c2 := Vector2(at.x, at.z)
	for iz in range(iz0, iz1 + 1):
		for ix in range(ix0, ix1 + 1):
			var p := Vector2(ix * STEP - HALF, iz * STEP - HALF)
			var d := p.distance_to(c2)
			var i := iz * N + ix
			if d < radius:
				var k := 1.0 - (d / radius) * (d / radius)
				heights[i] -= depth * k
				colors[i] = colors[i].lerp(Color(0.10, 0.085, 0.065), 0.55 + 0.3 * k)
				_blend_uv2[i].x = maxf(_blend_uv2[i].x, 0.75 + 0.25 * k)
			elif d < reach:
				heights[i] += depth * 0.35 * (1.0 - (d - radius) / 1.2)
				colors[i] = colors[i].lerp(Color(0.16, 0.13, 0.10), 0.4)
				_blend_uv2[i].x = maxf(_blend_uv2[i].x, 0.45)
	_hm.map_data = heights
	var k0 := Vector2i(maxi(0, ix0 - 1) / CHUNK, maxi(0, iz0 - 1) / CHUNK)
	var k1 := Vector2i(mini(N - 2, ix1 + 1) / CHUNK, mini(N - 2, iz1 + 1) / CHUNK)
	for kz in range(k0.y, k1.y + 1):
		for kx in range(k0.x, k1.x + 1):
			_build_chunk(Vector2i(kx, kz))
	return true


func _color(x: float, z: float) -> Color:
	var n := _noise.get_noise_2d(absf(x) * 3.0, z * 3.0)
	var c := C_GRASS.lerp(C_GRASS2, 0.5 + n * 0.5)
	var zone := zone_at(x, z)
	if zone == "field":
		c = C_FIELD.lerp(C_FIELD.darkened(0.15), 0.5 + n * 0.5)
	elif zone == "tall":
		c = Color(0.24, 0.21, 0.11).lerp(Color(0.2, 0.2, 0.1), 0.5 + n * 0.5)
	elif zone == "orchard":
		c = C_GRASS2.lerp(C_WOOD, 0.4)
	elif zone == "wood":
		c = C_WOOD if not FOREST else Color(0.27, 0.22, 0.13).lerp(Color(0.2, 0.23, 0.11), 0.5 + n * 0.5)
	elif zone == "thicket":
		c = Color(0.12, 0.15, 0.07)
	elif zone == "swamp":
		var wet := swamp_depth(x, z)
		c = Color(0.21, 0.23, 0.1).lerp(Color(0.1, 0.12, 0.07), wet * (0.6 + 0.4 * n))
	if zone_map != null:
		var zn := zone_map.zone_at(x, z)
		if layout.has("plots"):
			pass  # drawn finer, see GroundPlan
		elif zn == ZoneMap.Zone.VILLAGE_CORE or zn == ZoneMap.Zone.FARMSTEAD:
			c = c.lerp(C_MUD, 0.45)
		elif zn == ZoneMap.Zone.MILITARY or zn == ZoneMap.Zone.TRENCH:
			c = c.lerp(Color(0.24, 0.2, 0.14), 0.55)
		elif zn == ZoneMap.Zone.ROAD:
			c = C_ROAD.lerp(C_MUD, 0.25 + 0.2 * n)
	elif blueprint == null:
		var flat_d := Vector2(x, z).length()
		if flat_d < 40.0 and not FOREST:
			c = c.lerp(C_MUD, clampf((40.0 - flat_d) / 8.0, 0.0, 1.0))
		if absf(z) < 2.2:
			c = C_ROAD
	for r in ROADS:
		if r.has_point(Vector2(x, z)):
			c = C_ROAD.lerp(C_MUD, 0.3 + 0.2 * n)
	if layout.has("hydrology_v2") and layout["hydrology_v2"] != null:
		var hv: Hydrology = layout["hydrology_v2"] as Hydrology
		var hq := hv.query_point(x, z)
		var bz: int = int(hq["bank_zone"])
		if bz == Hydrology.BankZone.DEEP_WATER or bz == Hydrology.BankZone.SHALLOW_WATER:
			c = c.lerp(Color(0.24, 0.21, 0.16), 0.88)
		elif bz == Hydrology.BankZone.MUD:
			c = c.lerp(C_MUD, 0.78)
		elif bz == Hydrology.BankZone.MOIST_SOIL:
			c = c.lerp(C_MUD.lerp(Color(0.28, 0.34, 0.18), 0.45), 0.55)
		elif bz == Hydrology.BankZone.FLOODPLAIN:
			var fk: float = float(hq["floodplain"])
			c = c.lerp(Color(0.29, 0.34, 0.20), fk * 0.38)
	if layout.has("parcels"):
		# Organic domain-warped lookup so parcel borders are NEVER stair-stepped square pixels!
		var jx := _noise.get_noise_2d(x * 0.45 + 17.3, z * 0.45) * 3.8
		var jz := _noise.get_noise_2d(x * 0.45, z * 0.45 + 41.7) * 3.8
		var qp := Vector2(x + jx, z + jz)
		var here := parcel_at(lerpf(x, qp.x, 0.4), lerpf(z, qp.y, 0.4))
		for pc in ([] if here.is_empty() else [here]):
			var pkind: String = str(pc["kind"])
			var pang: float = float(pc["angle"])
			var ca_p := cos(-pang)
			var sa_p := sin(-pang)
			var lx_p := x * ca_p - z * sa_p
			var furrow_p := sin(lx_p * 1.45) * 0.065
			match pkind:
				"wheat":
					c = Color(0.48, 0.42, 0.17) * (0.92 + furrow_p + n * 0.08)
				"pasture":
					c = Color(0.18, 0.29, 0.11) * (0.94 + furrow_p * 0.4 + n * 0.08)
				"fallow_mud":
					c = Color(0.18, 0.13, 0.09) * (0.92 + furrow_p * 1.4 + n * 0.06)
				"orchard":
					c = Color(0.15, 0.25, 0.10) * (0.94 + n * 0.08)
				"vegetable":
					c = Color(0.22, 0.26, 0.11) * (0.92 + furrow_p * 1.5)
				"sunflower":
					c = Color(0.38, 0.35, 0.14) * (0.92 + furrow_p)
			break
	if road_net != null and not layout.has("plots"):
		var rw := road_net.road_weight(x, z)
		if rw > 0.02:
			c = c.lerp(C_ROAD.lerp(C_MUD, 0.28 + 0.22 * n), rw)
	if blueprint != null:
		var biome_k := str(blueprint.params.get("biome", "AUTUMN"))
		var pal: Dictionary = MapGenConfig.BIOME_PALETTE.get(biome_k, MapGenConfig.BIOME_PALETTE["AUTUMN"])
		var cpal: Dictionary = StrategicConfig.CROP_PALETTE.get(biome_k, StrategicConfig.CROP_PALETTE["AUTUMN"])
		if str(layout.get("id", "")) == "rasputitsa_1941":
			# Continuous organic Rasputitsa autumn mud steppe (ZERO rectangular BSP farm-lot borders or 90-degree grid seams!)
			var m1 := 0.5 + 0.5 * _noise.get_noise_2d(x * 1.9, z * 1.9)
			var m2 := 0.5 + 0.5 * _noise2.get_noise_2d(x * 3.8 + 41.0, z * 3.8 - 17.0)
			var mud_patch := smoothstep(0.32, 0.72, m1 * 0.62 + m2 * 0.38)
			c = Color(0.25, 0.27, 0.14).lerp(Color(0.20, 0.16, 0.11), mud_patch) * (0.86 + 0.22 * m2)
		elif biome_k == "WINTER":
			# Continuous organic frozen chernozem steppe (ZERO rectangular BSP lot seams slicing across the snow!)
			var w1 := 0.5 + 0.5 * _noise.get_noise_2d(x * 1.6, z * 1.6)
			var w2 := 0.5 + 0.5 * _noise2.get_noise_2d(x * 3.2 - 19.0, z * 3.2 + 27.0)
			c = Color(0.22, 0.19, 0.16).lerp(Color(0.34, 0.32, 0.29), smoothstep(0.28, 0.74, w1 * 0.65 + w2 * 0.35)) * (0.90 + 0.16 * w2)
		else:
			var lot := blueprint.sample_lot(x, z)
			if not lot.is_empty():
				var crop_col: Color = cpal.get(str(lot["crop"]), cpal["pasture"])
				# Directional plow furrows aligned to each lot's longest axis
				var yaw: float = float(lot["yaw"])
				var ca := cos(-yaw); var sa := sin(-yaw)
				var lx := x * ca - z * sa
				var lz := x * sa + z * ca
				var axis := lz if bool(lot["furrow_along_x"]) else lx
				var furrow := sin(axis * 1.45) * 0.055
				c = crop_col * (0.86 + furrow + n * 0.08)
			else:
				var h_n := clampf(blueprint.sample_height(x, z) / maxf(2.0, blueprint.max_elev_m), 0.0, 1.0)
				c = (pal["land_low"] as Color).lerp(pal["land_high"] as Color, h_n) * 0.62
			var g := blueprint.world_to_grid(x, z)
			var ex := blueprint.exclusion_mask[blueprint.idx(int(round(g.x)), int(round(g.y)))]
			if blueprint.sample_woods(x, z) > 0.12:
				c = c.lerp((pal["woods"] as Color) * 0.58, 0.58)
			if (ex & 4) != 0:
				c = c.lerp(C_MUD, 0.45)
		var rw_b := road_coverage(x, z)
		if rw_b > 0.02:
			c = c.lerp(C_ROAD.lerp(C_MUD, 0.22), rw_b)
		if blueprint.sample_river(x, z) > 0.15:
			c = (pal["water_bank"] as Color) * 0.55
	if _in_trench(x, z):
		c = c.lerp(Color(0.2, 0.16, 0.11), 0.8)
	var rd := _ravine_dist(x, z)
	if rd < RAVINE_HALF_W - 2.0:
		c = c.lerp(C_RAVINE, 0.7)
	for cr in _craters_near(x, z):
		var d: float = Vector2(x, z).distance_to(cr[0])
		if d < float(cr[1]) + 0.8:
			c = c.lerp(Color(0.11, 0.09, 0.07), 0.75)
	return c


func road_coverage(x: float, z: float) -> float:
	var road_w := 0.0
	if zone_map == null and blueprint == null and absf(z) < 2.2:
		road_w = 1.0
	elif zone_map != null and road_net == null and zone_map.zone_at(x, z) == ZoneMap.Zone.ROAD:
		road_w = 1.0
	for r in ROADS:
		if r.has_point(Vector2(x, z)):
			road_w = 1.0
			break
	if road_net != null:
		road_w = 0.0 if layout.has("plots") else maxf(road_w, road_net.road_weight(x, z))
	if blueprint != null and not blueprint.roads.is_empty():
		# Smooth true Euclidean distance to blueprint road polylines (authentic WWII Eastern Front 4.4m road + 2.0m axle gauge + 2.4m plowed snowbanks!)
		var is_win_r := str(blueprint.params.get("biome", "")) == "WINTER"
		var pt2 := Vector2(x, z)
		var min_d := 1e9
		var best_hw := 2.4 if is_win_r else 3.6
		for rd in blueprint.roads:
			var pts: PackedVector2Array = rd["pts"]
			var hw := (2.4 if int(rd.get("tier", 2)) == 1 else 1.9) if is_win_r else (4.0 if int(rd.get("tier", 2)) == 1 else 2.8)
			for si in range(pts.size() - 1):
				var cl := Geometry2D.get_closest_point_to_segment(pt2, pts[si], pts[si + 1])
				var dd := pt2.distance_to(cl)
				if dd < min_d:
					min_d = dd
					best_hw = hw
		var env_w := best_hw + (2.4 if is_win_r else 2.2)
		if min_d < env_w:
			road_w = maxf(road_w, clampf(1.0 - min_d / env_w, 0.0, 1.0))
	return road_w


func _zone_uv(x: float, z: float) -> Vector2:
	var road_w := road_coverage(x, z)
	var mud_w := 0.0
	if zone_at(x, z) == "swamp":
		mud_w = clampf(0.45 + swamp_depth(x, z) * 0.55, 0.0, 1.0)
	elif _in_trench(x, z) or _ravine_dist(x, z) < RAVINE_HALF_W - 2.0:
		mud_w = 1.0 if _in_trench(x, z) else 0.7
	elif zone_map != null and not layout.has("plots"):
		var zn := zone_map.zone_at(x, z)
		if zn == ZoneMap.Zone.VILLAGE_CORE:
			mud_w = 0.45
		elif zn == ZoneMap.Zone.FARMSTEAD or zn == ZoneMap.Zone.MILITARY:
			mud_w = 0.32
	elif blueprint == null and Vector2(x, z).length() < 40.0 and not FOREST:
		mud_w = clampf((40.0 - Vector2(x, z).length()) / 8.0, 0.0, 0.6)
	return Vector2(road_w, mud_w)


func _zone_uv2(x: float, z: float) -> Vector2:
	# Urban rubble ONLY inside destroyed urban/military zones — NEVER blindly on open-field craters!
	var rub := 0.0
	if zone_map != null and zone_map.zone_at(x, z) == ZoneMap.Zone.MILITARY:
		rub = 0.25
	return Vector2(rub, 0.0)


func _make_material() -> Material:
	const PBR_DIR := "res://assets/textures/pbr_cc0/"
	const NAMA_DIR := "res://assets/textures/namaqualand/"
	var paths := {
		"tex_grass": PBR_DIR + "grass_meadow_albedo.jpg" if ResourceLoader.exists(PBR_DIR + "grass_meadow_albedo.jpg") else TEX_DIR + "steppe_meadow_01.jpg",
		"nor_grass": PBR_DIR + "grass_meadow_normal.jpg",
		"tex_grass_dry": PBR_DIR + "grass_dry_albedo.jpg" if ResourceLoader.exists(PBR_DIR + "grass_dry_albedo.jpg") else NAMA_DIR + "aerial_grass_rock_albedo.jpg",
		"nor_grass_dry": PBR_DIR + "grass_dry_normal.jpg",
		"tex_road": PBR_DIR + "dirt_road_albedo.jpg" if ResourceLoader.exists(PBR_DIR + "dirt_road_albedo.jpg") else NAMA_DIR + "gravelly_sand_albedo.jpg",
		"nor_road": PBR_DIR + "dirt_road_normal.jpg",
		"tex_mud": PBR_DIR + "forest_floor_albedo.jpg" if ResourceLoader.exists(PBR_DIR + "forest_floor_albedo.jpg") else NAMA_DIR + "brown_mud_leaves_01_albedo.jpg",
		"nor_mud": PBR_DIR + "forest_floor_normal.jpg",
		"tex_rubble": NAMA_DIR + "rock_face_albedo.jpg" if ResourceLoader.exists(NAMA_DIR + "rock_face_albedo.jpg") else TEX_DIR + "rubble_01.jpg",
	}
	var sh := Shader.new()
	sh.code = TERRAIN_SHADER.replace("//CROPS//", CropMap.GLSL)
	var sm := ShaderMaterial.new()
	sm.shader = sh
	for k in paths:
		var p: String = str(paths[k])
		if ResourceLoader.exists(p):
			sm.set_shader_parameter(k, load(p))
	# Bind Poly Haven Namaqualand cliff_side & sandy_gravel_02 for steep banks, cliffs & craters
	var extra_tex := {
		"tex_crater_earth": NAMA_DIR + "sandy_gravel_02_albedo.jpg" if ResourceLoader.exists(NAMA_DIR + "sandy_gravel_02_albedo.jpg") else "res://assets/textures/terrain/crater_earth_albedo.png",
		"tex_cliff_rock": NAMA_DIR + "cliff_side_albedo.jpg" if ResourceLoader.exists(NAMA_DIR + "cliff_side_albedo.jpg") else "res://assets/textures/terrain/cliff_rock_albedo.png",
		"nor_cliff_rock": NAMA_DIR + "cliff_side_normal.jpg",
		"tex_asphalt_cracked": "res://assets/textures/terrain/asphalt_cracked_albedo.png",
		"tex_snow_fresh": PBR_DIR + "snow_02_albedo.jpg",
		"nor_snow_fresh": PBR_DIR + "snow_02_normal.jpg",
		"rou_snow_fresh": PBR_DIR + "snow_02_roughness.jpg",
		"tex_snow_trampled": PBR_DIR + "snow_03_albedo.jpg",
		"nor_snow_trampled": PBR_DIR + "snow_03_normal.jpg",
		"rou_snow_trampled": PBR_DIR + "snow_03_roughness.jpg",
		"tex_snow_aerial": PBR_DIR + "snow_field_aerial_albedo.jpg",
		"nor_snow_aerial": PBR_DIR + "snow_field_aerial_normal.jpg",
		"rou_snow_aerial": PBR_DIR + "snow_field_aerial_roughness.jpg",
	}
	for ek in extra_tex.keys():
		var ep: String = extra_tex[ek]
		if ResourceLoader.exists(ep):
			sm.set_shader_parameter(ek, load(ep))
		else:
			sm.set_shader_parameter(ek, load(paths["tex_mud"]))
	var is_win := 1.0 if (blueprint != null and str(blueprint.params.get("biome", "")) == "WINTER") else 0.0
	sm.set_shader_parameter("is_winter_biome", is_win)
	var rcfg := TerrainReliefConfig.default_config()
	sm.set_shader_parameter("mid_slope_start", rcfg.mid_slope_start)
	sm.set_shader_parameter("rock_slope_start", rcfg.rock_slope_start)
	sm.set_shader_parameter("rock_slope_full", rcfg.rock_slope_full)
	sm.set_shader_parameter("altitude_rock_boost", rcfg.altitude_rock_boost)
	sm.set_shader_parameter("altitude_rock_base_m", rcfg.altitude_rock_base_m)
	sm.set_shader_parameter("triplanar_scale", rcfg.triplanar_scale)
	sm.set_shader_parameter("triplanar_sharpness", rcfg.triplanar_sharpness)
	sm.set_shader_parameter("cliff_ao_strength", rcfg.cliff_ao_strength)
	var rock_col := rcfg.rock_tint_autumn
	if blueprint != null:
		var bk := str(blueprint.params.get("biome", "AUTUMN"))
		if bk == "WINTER":
			rock_col = rcfg.rock_tint_winter
		elif bk == "DESERT":
			rock_col = rcfg.rock_tint_desert
	sm.set_shader_parameter("rock_tint", Vector3(rock_col.r, rock_col.g, rock_col.b))
	return sm


## Returns world-space rock slope in [0.0 (flat) .. 1.0 (vertical cliff)] at (x, z).
func rock_slope_at(x: float, z: float) -> float:
	var e := maxf(STEP, 1.0)
	var hx0 := height_at(x - e, z)
	var hx1 := height_at(x + e, z)
	var hz0 := height_at(x, z - e)
	var hz1 := height_at(x, z + e)
	var n := Vector3(hx0 - hx1, 2.0 * e, hz0 - hz1).normalized()
	return 1.0 - clampf(n.y, 0.0, 1.0)


## True when (x, z) is a steep rock cliff (blocks buildings, trees & vehicles).
func is_rock_cliff(x: float, z: float) -> bool:
	var rcfg := TerrainReliefConfig.default_config()
	return rock_slope_at(x, z) >= rcfg.rock_slope_start
