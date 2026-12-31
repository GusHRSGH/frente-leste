class_name EnvironmentController
extends RefCounted
## Unified controller for WorldEnvironment, ProceduralSkyMaterial and DirectionalLight3D:
## - ACES Filmic tonemapping + subtle military color grading (no grey wash, no crushed blacks)
## - Sky-driven cool shadow fill (AMBIENT_SOURCE_SKY) + balanced contact SSAO
## - Restrained HDR-only bloom (threshold ~1.45) for explosions/tracers/lantern only
## - Depth-restricted fog pushed OUTSIDE the playable board diamond (crystal-clear arena at all zooms)
## - Zoom-adaptive DirectionalLight3D shadow frustum & split distances

const BodyMesh := preload("res://scripts/units/body_mesh.gd")

var env: Environment
var sky_mat: ProceduralSkyMaterial
var sun: DirectionalLight3D
var current_time := "DAY"
var current_biome := "AUTUMN"
var _is_rain := false
var _from := {}  # the light the battle began with, and the one it goes towards
var _to := {}

## The way of the light during a battle: towards which hour the sky goes and how far, how much the sun turns and
## climbs, and what becomes of its colour and strength. It never gets so dark that men see less far.
const WAY := {
	"DAWN": {"to": "DAY", "by": 0.70, "elev": 10.0, "azim": -38.0, "col": Color(0.98, 0.93, 0.86), "power": 0.92},
	"DAY": {"to": "DUSK", "by": 0.55, "elev": -8.0, "azim": -18.0, "col": Color(1.0, 0.86, 0.70), "power": 1.12},
	"DUSK": {"to": "NIGHT", "by": 0.36, "elev": -7.5, "azim": -10.0, "col": Color(1.0, 0.76, 0.58), "power": 0.80},
	"NIGHT": {"to": "NIGHT", "by": 0.0, "elev": 7.0, "azim": -26.0, "col": Color(1.0, 1.0, 1.0), "power": 1.0},
}


func bind(p_env: Environment, p_sky_mat: ProceduralSkyMaterial, p_sun: DirectionalLight3D) -> void:
	env = p_env
	sky_mat = p_sky_mat
	sun = p_sun


func apply_in_game(time_key: String, biome_key: String, is_rain: bool = false) -> void:
	if env == null or sky_mat == null or sun == null:
		return
	current_time = time_key.to_upper()
	current_biome = biome_key.to_upper()
	_is_rain = is_rain
	_from = AtmosphereConfig.resolve(current_time, current_biome)
	_to = AtmosphereConfig.resolve(str((WAY.get(current_time, WAY["DAY"]) as Dictionary)["to"]), current_biome)

	# 1. Procedural Sky (its colours come with the hour, see _shade)
	sky_mat.sky_curve = 0.16
	sky_mat.sun_angle_max = 10.0
	# A closed sky: torn banks of cloud, a little paler than the grey behind them. Darker by night.
	if sky_mat.sky_cover == null:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency = 0.0055
		n.fractal_octaves = 5
		n.domain_warp_enabled = true
		n.domain_warp_amplitude = 40.0
		var shades := Gradient.new()
		shades.offsets = PackedFloat32Array([0.30, 0.52, 0.72])
		shades.colors = PackedColorArray([Color(0.0, 0.0, 0.0), Color(0.36, 0.37, 0.39), Color(0.86, 0.87, 0.88)])
		var tex := NoiseTexture2D.new()
		tex.width = 1024
		tex.height = 512
		tex.seamless = true
		tex.noise = n
		tex.color_ramp = shades
		sky_mat.sky_cover = tex
	sky_mat.sky_cover_modulate = Color.WHITE * (0.02 if current_time == "NIGHT" else 0.17)

	# 2. WorldEnvironment: ACES Filmic + subtle military Color Grading
	env.background_mode = Environment.BG_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = AtmosphereConfig.TONEMAP_WHITE

	env.adjustment_enabled = true

	# Cool sky ambient fill so shadowed tank sides, craters & facades stay legible (no pure black)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	# 3. Contact SSAO (quality-tiered: OFF on Low, balanced on Medium, full on High)
	var q_tier := clampi(int(Settings.video.get("quality", 1)), 0, 2)
	var win_ssao_mul := 1.06 if current_biome == "WINTER" else 1.0
	env.ssao_enabled = q_tier >= 1
	env.ssao_radius = AtmosphereConfig.SSAO_RADIUS
	env.ssao_intensity = AtmosphereConfig.SSAO_INTENSITY * (0.85 if q_tier == 1 else 1.0) * win_ssao_mul
	env.ssao_power = AtmosphereConfig.SSAO_POWER
	env.ssao_detail = 0.35 if q_tier == 1 else AtmosphereConfig.SSAO_DETAIL
	env.ssao_horizon = AtmosphereConfig.SSAO_HORIZON
	env.ssao_light_affect = AtmosphereConfig.SSAO_LIGHT_AFFECT

	# 4. Restrained Glow/Bloom (high HDR threshold so helmets, faces, snow & HUD never halo)
	env.glow_enabled = true
	env.glow_hdr_threshold = AtmosphereConfig.GLOW_HDR_THRESHOLD
	env.glow_intensity = AtmosphereConfig.GLOW_INTENSITY
	env.glow_bloom = AtmosphereConfig.GLOW_BLOOM
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

	# 5. Depth-Restricted Atmospheric Fog: pushed strictly OUTSIDE the playable diamond board!
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_sun_scatter = 0.14 if not is_rain else 0.04
	env.fog_height_density = 0.0
	env.fog_depth_curve = 1.35
	env.fog_depth_begin = 280.0
	env.fog_depth_end = 780.0

	# 6. DirectionalLight3D (low grazing sun + quality-tiered shadow splits)
	var sh_opt := int(Settings.video.get("shadows", 2))
	sun.shadow_enabled = sh_opt > 0
	sun.shadow_opacity = 0.68 if (current_biome == "WINTER" and not is_rain) else (0.86 if not is_rain else 0.65)
	sun.shadow_bias = 0.035
	sun.shadow_normal_bias = 1.35
	sun.shadow_blur = 2.05 if current_biome == "WINTER" else (1.0 if q_tier <= 1 else 1.15)
	if q_tier >= 2 and sh_opt >= 2:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_split_1 = 0.10
		sun.directional_shadow_split_2 = 0.26
		sun.directional_shadow_split_3 = 0.56
	else:
		# 2-split cascades cut shadow pass geometry in HALF while keeping crisp diorama shadows
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_split_1 = 0.24
	sun.directional_shadow_blend_splits = q_tier >= 2
	sun.directional_shadow_max_distance = WorldMetrics.SHADOW_DIST_MIN
	advance(0.0)


## Where the light has got to: k runs from 0 at the start of the battle to 1 (LivingLight.COURSE).
func advance(k: float) -> void:
	if _from.is_empty() or env == null or sun == null:
		return
	var way: Dictionary = WAY.get(current_time, WAY["DAY"])
	var by: float = float(way["by"]) * k
	var cfg := {}
	for key in _from:
		cfg[key] = lerp(_from[key], _to[key], by)
	cfg["sun_elev"] = float(_from["sun_elev"]) + float(way["elev"]) * k
	cfg["sun_azim"] = float(_from["sun_azim"]) + float(way["azim"]) * k
	cfg["sun_color"] = (_from["sun_color"] as Color) * Color.WHITE.lerp(way["col"], k)
	cfg["sun_energy"] = float(_from["sun_energy"]) * lerpf(1.0, way["power"], k)
	_shade(cfg)


## Everything about the light that changes with the hour.
func _shade(cfg: Dictionary) -> void:
	sky_mat.sky_top_color = cfg["sky_top"]
	sky_mat.sky_horizon_color = cfg["sky_horizon"]
	sky_mat.ground_horizon_color = cfg["ground_horizon"]
	sky_mat.ground_bottom_color = cfg["ground_bottom"]
	env.tonemap_exposure = float(cfg["exposure"]) * (0.94 if _is_rain else 1.0)
	env.adjustment_contrast = float(cfg["contrast"])
	env.adjustment_saturation = float(cfg["saturation"]) * (0.93 if _is_rain else 1.0)
	env.adjustment_brightness = float(cfg["brightness"])
	env.ambient_light_color = cfg["ambient_color"]
	env.ambient_light_energy = float(cfg["ambient_energy"])
	env.ambient_light_sky_contribution = float(cfg["ambient_sky_contrib"])
	env.fog_light_color = cfg["fog_color"]
	env.fog_density = float(cfg["fog_density"]) * (1.35 if _is_rain else 1.0)
	env.fog_sky_affect = float(cfg["fog_sky_affect"])
	sun.rotation_degrees = Vector3(-float(cfg["sun_elev"]), 90.0 - float(cfg["sun_azim"]), 0.0)
	sun.light_color = (cfg["sun_color"] as Color).lerp(Color(0.84, 0.87, 0.92), 0.35 if _is_rain else 0.0)
	sun.light_energy = float(cfg["sun_energy"]) * (0.72 if _is_rain else 1.0)
	# The shaded side of men and machines: a share of the light that lies on the ground beside them
	var around := (cfg["ambient_color"] as Color).lerp((cfg["sky_top"] as Color).lerp(cfg["sky_horizon"], 0.4), float(cfg["ambient_sky_contrib"]))
	BodyMesh.set_fill_light(around, float(cfg["ambient_energy"]) * (0.8 if _is_rain else 1.0))


## Updates shadow frustum & distant-only depth fog smoothly as the player zooms in/out.
## Guarantees crisp close-up shadows AND a fog-free playable diamond even at max strategic zoom-out!
func update_for_camera(cam_dist: float, map_half: float) -> void:
	if sun != null:
		var target_shadow := clampf(cam_dist * 2.15 + 32.0, WorldMetrics.SHADOW_DIST_MIN, WorldMetrics.SHADOW_DIST_MAX)
		sun.directional_shadow_max_distance = lerpf(sun.directional_shadow_max_distance, target_shadow, 0.25)
	if env != null and env.fog_enabled and env.fog_mode == Environment.FOG_MODE_DEPTH:
		if current_biome == "WINTER":
			# Foreground combat stays razor-sharp while distant winter woods & sky melt into bleak storm mist
			var w_start := maxf(cam_dist + 44.0, 90.0)
			var w_end := w_start + maxf(map_half * 0.72, 185.0)
			env.fog_depth_curve = 1.42
			env.fog_depth_begin = lerpf(env.fog_depth_begin, w_start, 0.25)
			env.fog_depth_end = lerpf(env.fog_depth_end, w_end, 0.25)
		else:
			# Push fog start beyond the far edge of the playable diamond from the camera's viewpoint
			var arena_diag := map_half * 1.48
			var fog_start := maxf(cam_dist + arena_diag * 0.72, 220.0)
			var fog_end := fog_start + maxf(map_half * 1.6, 380.0)
			env.fog_depth_begin = lerpf(env.fog_depth_begin, fog_start, 0.25)
			env.fog_depth_end = lerpf(env.fog_depth_end, fog_end, 0.25)


## Main menu preset: dramatic golden hour + warm lantern + shared ACES/SSAO.
static func apply_menu(p_env: Environment, p_sky_mat: ProceduralSkyMaterial, p_sun: DirectionalLight3D) -> void:
	p_sky_mat.sky_top_color = Color(0.11, 0.15, 0.22)
	p_sky_mat.sky_horizon_color = Color(0.46, 0.33, 0.21)
	p_sky_mat.ground_bottom_color = Color(0.08, 0.09, 0.07)
	p_sky_mat.ground_horizon_color = Color(0.24, 0.19, 0.14)

	p_env.background_mode = Environment.BG_SKY
	p_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	p_env.ambient_light_color = Color(0.36, 0.44, 0.58)
	p_env.ambient_light_energy = 0.50
	p_env.ambient_light_sky_contribution = 0.65

	p_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	p_env.tonemap_exposure = 1.04
	p_env.tonemap_white = AtmosphereConfig.TONEMAP_WHITE

	p_env.adjustment_enabled = true
	p_env.adjustment_contrast = 1.08
	p_env.adjustment_saturation = 0.95

	p_env.ssao_enabled = true
	p_env.ssao_radius = 1.0
	p_env.ssao_intensity = 1.35
	p_env.ssao_power = 1.50
	p_env.ssao_detail = 0.55

	# Soft depth fog pushed behind the halt into the background horizon
	p_env.fog_enabled = true
	p_env.fog_mode = Environment.FOG_MODE_DEPTH
	p_env.fog_light_color = Color(0.32, 0.25, 0.18)
	p_env.fog_depth_begin = 34.0
	p_env.fog_depth_end = 115.0
	p_env.fog_depth_curve = 1.25

	# Restrained bloom so the lantern glows warmly without blowing out helmets
	p_env.glow_enabled = true
	p_env.glow_hdr_threshold = 1.38
	p_env.glow_intensity = 0.20
	p_env.glow_bloom = 0.045
	p_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

	p_sun.light_color = Color(1.0, 0.78, 0.48)
	p_sun.light_energy = 2.15
	p_sun.shadow_enabled = true
	p_sun.shadow_bias = 0.035
	p_sun.shadow_normal_bias = 1.2
	p_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	p_sun.directional_shadow_max_distance = 75.0
	p_sun.rotation_degrees = Vector3(-16.0, -52.0, 0.0)
