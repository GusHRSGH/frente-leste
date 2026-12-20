class_name MaterialStandard
extends RefCounted
## Unified PBR visual standard for Frente Leste 1941.
## Guarantees desaturated, matte, cohesive materials across terrain, roads, walls, roofs and props.
## Prohibits pure #FFFFFF / #000000 albedos and glossy plastic speculars.

# --- Calibrated Roughness Ranges (matte military diorama) ---
const ROUGH_GRASS := 0.92
const ROUGH_MUD := 0.93
const ROUGH_ASPHALT := 0.85
const ROUGH_CONCRETE := 0.88
const ROUGH_BRICK := 0.89
const ROUGH_WOOD := 0.90
const ROUGH_ROCK := 0.90
const ROUGH_METAL_PAINTED := 0.58

# --- Calibrated Metallic & Specular ---
const METALLIC_MATTE := 0.03
const METALLIC_PAINTED := 0.12
const SPECULAR_MATTE := 0.14
const SPECULAR_ROAD := 0.22

# --- Uniform Texel Density (UV repeats per metre) ---
const TEXEL_TERRAIN_MACRO := 0.048
const TEXEL_TERRAIN_MICRO := 0.135
const TEXEL_ROAD := 0.18
const TEXEL_WALL := 0.36
const TEXEL_ROOF := 0.40
const TEXEL_ROCK_TRIPLANAR := 0.17

# --- Albedo Clamping Bounds (prevents white blowout or crushed black) ---
const ALBEDO_MIN := 0.045
const ALBEDO_MAX := 0.82


static func clamp_albedo(c: Color) -> Color:
	return Color(
		clampf(c.r, ALBEDO_MIN, ALBEDO_MAX),
		clampf(c.g, ALBEDO_MIN, ALBEDO_MAX),
		clampf(c.b, ALBEDO_MIN, ALBEDO_MAX),
		c.a
	)


static func apply_matte_standard(mat: StandardMaterial3D, roughness: float = ROUGH_CONCRETE, metallic: float = METALLIC_MATTE) -> void:
	mat.albedo_color = clamp_albedo(mat.albedo_color)
	mat.roughness = clampf(roughness, 0.78, 0.98)
	mat.metallic = clampf(metallic, 0.0, 0.15)
	mat.metallic_specular = SPECULAR_MATTE
	mat.emission_enabled = false
