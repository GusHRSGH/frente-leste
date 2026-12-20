class_name AtmosphereConfig
extends RefCounted
## Centralized lighting, sky, ACES tonemapping, color grading, contact SSAO,
## restrained bloom and distant-only fog presets for Frente Leste 1941.
##
## Supports Time-of-Day presets (DAY, DAWN, DUSK, NIGHT) x Biomes (AUTUMN, WINTER,
## SUMMER, DESERT) plus the dedicated MENU_TRENCH golden-hour diorama preset.

# --- Time-of-Day Base Presets (In-Game Tactical Diorama) ---
const TIME_PRESETS := {
	"DAY": {
		"sun_elev": 28.0,
		"sun_azim": 32.0,
		"sun_color": Color("#FFE2BA"),
		"sun_energy": 1.95,
		"sky_top": Color(0.24, 0.34, 0.48),       # cool slate-blue zenith
		"sky_horizon": Color(0.76, 0.72, 0.65),   # softly warmed autumn horizon
		"ground_horizon": Color(0.50, 0.47, 0.41),
		"ground_bottom": Color(0.18, 0.17, 0.15),
		"ambient_color": Color(0.50, 0.58, 0.72), # lifted cool slate-blue shadow fill (no crushed black silhouettes)
		"ambient_energy": 0.90,
		"ambient_sky_contrib": 0.78,
		"exposure": 1.02,
		"contrast": 1.08,
		"saturation": 0.94,
		"brightness": 1.01,
		"fog_color": Color(0.72, 0.74, 0.76),
		"fog_density": 0.00055,
		"fog_sky_affect": 0.28,
	},
	"DAWN": {
		"sun_elev": 24.0,
		"sun_azim": 148.0,
		"sun_color": Color("#FFDAB0"),
		"sun_energy": 1.72,
		"sky_top": Color(0.22, 0.30, 0.46),
		"sky_horizon": Color(0.84, 0.68, 0.56),
		"ground_horizon": Color(0.46, 0.42, 0.38),
		"ground_bottom": Color(0.15, 0.15, 0.14),
		"ambient_color": Color(0.48, 0.56, 0.72),
		"ambient_energy": 0.85,
		"ambient_sky_contrib": 0.75,
		"exposure": 1.00,
		"contrast": 1.07,
		"saturation": 0.92,
		"brightness": 1.00,
		"fog_color": Color(0.74, 0.71, 0.68),
		"fog_density": 0.00075,
		"fog_sky_affect": 0.35,
	},
	"DUSK": {
		"sun_elev": 24.5,
		"sun_azim": 18.0,
		"sun_color": Color("#FFC98E"),
		"sun_energy": 1.88,
		"sky_top": Color(0.20, 0.28, 0.44),
		"sky_horizon": Color(0.86, 0.58, 0.38),
		"ground_horizon": Color(0.48, 0.38, 0.30),
		"ground_bottom": Color(0.14, 0.13, 0.12),
		"ambient_color": Color(0.44, 0.52, 0.68),
		"ambient_energy": 0.82,
		"ambient_sky_contrib": 0.74,
		"exposure": 1.02,
		"contrast": 1.10,
		"saturation": 0.95,
		"brightness": 1.00,
		"fog_color": Color(0.68, 0.58, 0.49),
		"fog_density": 0.00065,
		"fog_sky_affect": 0.32,
	},
	"NIGHT": {
		"sun_elev": 30.0,
		"sun_azim": 55.0,
		"sun_color": Color("#9FB8D9"),
		"sun_energy": 0.72,
		"sky_top": Color(0.05, 0.08, 0.14),
		"sky_horizon": Color(0.12, 0.16, 0.24),
		"ground_horizon": Color(0.08, 0.10, 0.14),
		"ground_bottom": Color(0.04, 0.05, 0.06),
		"ambient_color": Color(0.24, 0.32, 0.46),
		"ambient_energy": 0.52,
		"ambient_sky_contrib": 0.60,
		"exposure": 0.98,
		"contrast": 1.08,
		"saturation": 0.86,
		"brightness": 0.98,
		"fog_color": Color(0.14, 0.18, 0.25),
		"fog_density": 0.00080,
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
		"sun_tint": Color(0.95, 0.98, 1.05),
		"ambient_tint": Color(0.92, 0.98, 1.10),
		"sat_mul": 0.90,
		"fog_mul": 1.15,
		"backdrop": Color(0.76, 0.78, 0.81),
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

# --- Contact SSAO & Restrained Bloom (RTX 4050 Forward+ Balanced) ---
const SSAO_RADIUS := 1.25
const SSAO_INTENSITY := 1.35
const SSAO_POWER := 1.55
const SSAO_DETAIL := 0.55
const SSAO_HORIZON := 0.08
const SSAO_LIGHT_AFFECT := 0.28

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
	base["saturation"] = clampf(float(base["saturation"]) * float(bmod["sat_mul"]), 0.84, 1.02)
	base["fog_density"] = float(base["fog_density"]) * float(bmod["fog_mul"])
	base["backdrop"] = bmod["backdrop"]
	return base


static func backdrop_color(biome_key: String) -> Color:
	var bmod: Dictionary = BIOME_MODS.get(biome_key.to_upper(), BIOME_MODS["AUTUMN"])
	return bmod["backdrop"] as Color
