class_name AtmosphereConfig
extends RefCounted
## Centralized lighting, sky, ACES tonemapping, color grading, contact SSAO,
## restrained bloom and distant-only fog presets for Frente Leste 1941.
##
## Supports Time-of-Day presets (DAY, DAWN, DUSK, NIGHT) x Biomes (AUTUMN, WINTER,
## SUMMER, DESERT) plus the dedicated MENU_TRENCH golden-hour diorama preset.

# --- Time-of-Day Base Presets (In-Game Tactical Diorama) ---
# Sombre on purpose: a heavy sky, a weak low sun, washed-out colour, deep shade. The men stay readable
# through their own shadow fill (EnvironmentController).
const TIME_PRESETS := {
	"DAY": {
		"sun_elev": 31.0,
		"sun_azim": 34.0,
		"sun_color": Color("#F3DBBC"),
		"sun_energy": 1.42,
		"sky_top": Color(0.13, 0.17, 0.23),
		"sky_horizon": Color(0.46, 0.46, 0.45),
		"ground_horizon": Color(0.28, 0.28, 0.26),
		"ground_bottom": Color(0.10, 0.11, 0.10),
		"ambient_color": Color(0.38, 0.47, 0.62),
		"ambient_energy": 1.55,
		"ambient_sky_contrib": 0.45,
		"exposure": 0.90,
		"contrast": 1.15,
		"saturation": 0.70,
		"brightness": 0.98,
		"fog_color": Color(0.36, 0.39, 0.42),
		"fog_density": 0.00032,
		"fog_sky_affect": 0.26,
	},
	"DAWN": {
		"sun_elev": 16.0,
		"sun_azim": 148.0,
		"sun_color": Color("#F2C79A"),
		"sun_energy": 1.45,
		"sky_top": Color(0.13, 0.17, 0.24),
		"sky_horizon": Color(0.50, 0.42, 0.37),
		"ground_horizon": Color(0.29, 0.26, 0.24),
		"ground_bottom": Color(0.10, 0.10, 0.10),
		"ambient_color": Color(0.40, 0.48, 0.64),
		"ambient_energy": 2.0,
		"ambient_sky_contrib": 0.35,
		"exposure": 1.05,
		"contrast": 1.12,
		"saturation": 0.66,
		"brightness": 0.98,
		"fog_color": Color(0.40, 0.39, 0.39),
		"fog_density": 0.00070,
		"fog_sky_affect": 0.30,
	},
	"DUSK": {
		"sun_elev": 16.0,
		"sun_azim": 18.0,
		"sun_color": Color("#F0AC72"),
		"sun_energy": 1.7,
		"sky_top": Color(0.11, 0.14, 0.21),
		"sky_horizon": Color(0.48, 0.34, 0.26),
		"ground_horizon": Color(0.26, 0.22, 0.19),
		"ground_bottom": Color(0.09, 0.09, 0.09),
		"ambient_color": Color(0.40, 0.48, 0.62),
		"ambient_energy": 2.3,
		"ambient_sky_contrib": 0.35,
		"exposure": 1.12,
		"contrast": 1.10,
		"saturation": 0.62,
		"brightness": 0.98,
		"fog_color": Color(0.34, 0.30, 0.28),
		"fog_density": 0.00060,
		"fog_sky_affect": 0.28,
	},
	"NIGHT": {
		"sun_elev": 28.0,
		"sun_azim": 55.0,
		"sun_color": Color("#7EA3D8"),
		"sun_energy": 0.19,
		"sky_top": Color(0.015, 0.028, 0.062),
		"sky_horizon": Color(0.045, 0.072, 0.130),
		"ground_horizon": Color(0.032, 0.044, 0.072),
		"ground_bottom": Color(0.012, 0.016, 0.025),
		"ambient_color": Color(0.14, 0.21, 0.34),
		"ambient_energy": 0.20,
		"ambient_sky_contrib": 0.42,
		"exposure": 0.86,
		"contrast": 1.12,
		"saturation": 0.82,
		"brightness": 0.96,
		"fog_color": Color(0.05, 0.08, 0.14),
		"fog_density": 0.00095,
		"fog_sky_affect": 0.35,
	},
}

# --- Biome Fine-Tuning Modifiers ---
const BIOME_MODS := {
	"AUTUMN": {
		"sun_tint": Color(1.00, 0.97, 0.92),
		"ambient_tint": Color(0.96, 1.00, 1.06),
		"sat_mul": 0.96,
		"fog_mul": 1.00,
		"backdrop": Color(0.66, 0.64, 0.58),
	},
	"WINTER": {
		"sun_tint": Color(0.92, 0.95, 1.00),
		"ambient_tint": Color(0.76, 0.88, 1.02),
		"sat_mul": 0.92,
		"fog_mul": 1.25,
		"backdrop": Color(0.28, 0.32, 0.37),
	},
	"SUMMER": {
		"sun_tint": Color(1.02, 1.00, 0.96),
		"ambient_tint": Color(0.98, 1.00, 1.02),
		"sat_mul": 1.00,
		"fog_mul": 0.85,
		"backdrop": Color(0.64, 0.65, 0.57),
	},
	"DESERT": {
		"sun_tint": Color(1.04, 0.98, 0.88),
		"ambient_tint": Color(1.04, 0.98, 0.92),
		"sat_mul": 0.94,
		"fog_mul": 1.05,
		"backdrop": Color(0.74, 0.69, 0.59),
	},
}

# --- Contact SSAO & Restrained Bloom (RTX 4050 Forward+ Cinematic Diorama) ---
const SSAO_RADIUS := 1.65
const SSAO_INTENSITY := 1.85
const SSAO_POWER := 1.65
const SSAO_DETAIL := 0.65
const SSAO_HORIZON := 0.06
const SSAO_LIGHT_AFFECT := 0.32

const GLOW_HDR_THRESHOLD := 1.45
const GLOW_INTENSITY := 0.16
const GLOW_BLOOM := 0.032

const TONEMAP_WHITE := 6.0


static func resolve(time_key: String, biome_key: String) -> Dictionary:
	var tk := time_key.to_upper()
	var bk := biome_key.to_upper()
	var base: Dictionary = TIME_PRESETS.get(tk, TIME_PRESETS["DAY"]).duplicate(true)
	var bmod: Dictionary = BIOME_MODS.get(bk, BIOME_MODS["AUTUMN"])
	base["sun_color"] = (base["sun_color"] as Color) * (bmod["sun_tint"] as Color)
	base["ambient_color"] = (base["ambient_color"] as Color) * (bmod["ambient_tint"] as Color)
	base["saturation"] = clampf(float(base["saturation"]) * float(bmod["sat_mul"]), 0.55, 1.10)
	base["fog_density"] = float(base["fog_density"]) * float(bmod["fog_mul"])
	base["backdrop"] = bmod["backdrop"]
	# Grim, oppressive 1941-42 Eastern Front storm-overcast winter: soft low pale overcast break, rich cold steel-slate ambient fill (ZERO #000000 lunar black crush AND ZERO ski-resort blue!)
	if bk == "WINTER" and tk != "NIGHT":
		base["sun_elev"] = 20.5
		base["sun_azim"] = 34.0
		base["sun_color"] = Color(0.88, 0.91, 0.96)
		base["sun_energy"] = 1.24
		base["sky_top"] = Color(0.11, 0.145, 0.20)
		base["sky_horizon"] = Color(0.36, 0.41, 0.47)
		base["ground_horizon"] = Color(0.35, 0.40, 0.46)
		base["ground_bottom"] = Color(0.20, 0.24, 0.29)
		base["ambient_color"] = Color(0.32, 0.40, 0.50)
		base["ambient_energy"] = 1.04
		base["ambient_sky_contrib"] = 0.26
		base["exposure"] = 0.95
		base["contrast"] = 1.11
		base["saturation"] = 0.76
		base["brightness"] = 0.99
		base["fog_color"] = Color(0.36, 0.41, 0.47)
		base["fog_density"] = 0.00145
		base["fog_sky_affect"] = 0.86
	return base


static func backdrop_color(biome_key: String) -> Color:
	var bmod: Dictionary = BIOME_MODS.get(biome_key.to_upper(), BIOME_MODS["AUTUMN"])
	return bmod["backdrop"] as Color
