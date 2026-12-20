class_name WorldTerrainField
extends RefCounted
## Multi-scale organic terrain foundation for Eastern European 1941 battlefields.
## Separates MACRO (watersheds, ridges, plateaus), MESO (hills, valleys, ravines),
## and MICRO (surface erosion, depressions) so terrain never looks like raw random noise.
## Provides slope, wetness and regional biome queries to drive Hydrology, Roads,
## Settlements, Parcels and Vegetation hierarchically.

enum RegionType {
	AGRICULTURE = 0,
	PASTURE = 1,
	FOREST = 2,
	WETLAND = 3,
	SETTLEMENT = 4,
}

var half_size := 600.0
var seed_val := 1941
var regional_style := "ukraine_steppe"  # "ukraine_steppe" | "belarus_forest" | "river_valley"

var _n_macro := FastNoiseLite.new()
var _n_warp := FastNoiseLite.new()
var _n_meso := FastNoiseLite.new()
var _n_ridge := FastNoiseLite.new()
var _n_micro := FastNoiseLite.new()
var _n_wet := FastNoiseLite.new()
var _n_forest := FastNoiseLite.new()
var _valley_angle := 0.0
var _valley_offset := 0.0


func setup(p_half: float, p_seed: int, p_style: String = "ukraine_steppe") -> void:
	half_size = p_half
	seed_val = p_seed
	regional_style = p_style
	var rng := RandomNumberGenerator.new()
	rng.seed = p_seed ^ 0x51A7
	_valley_angle = rng.randf_range(-0.42, 0.42)
	_valley_offset = rng.randf_range(-p_half * 0.16, p_half * 0.16)

	_n_macro.seed = p_seed + 101
	_n_macro.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_macro.frequency = 0.0014
	_n_macro.fractal_octaves = 2

	_n_warp.seed = p_seed + 211
	_n_warp.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_warp.frequency = 0.0022

	_n_meso.seed = p_seed + 307
	_n_meso.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_meso.frequency = 0.0046
	_n_meso.fractal_octaves = 3

	_n_ridge.seed = p_seed + 409
	_n_ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_ridge.frequency = 0.0032
	_n_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_n_ridge.fractal_octaves = 2

	_n_micro.seed = p_seed + 521
	_n_micro.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_n_micro.frequency = 0.024
	_n_micro.fractal_octaves = 2

	_n_wet.seed = p_seed + 631
	_n_wet.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_wet.frequency = 0.0036
	_n_wet.fractal_octaves = 2

	_n_forest.seed = p_seed + 743
	_n_forest.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_forest.frequency = 0.0030
	_n_forest.fractal_octaves = 3


## Organic multi-scale elevation (meters) at world (x, z).
func height_at(x: float, z: float) -> float:
	# Domain warp breaks directional/axis-aligned procedural artifacts
	var wx := x + _n_warp.get_noise_2d(x, z) * 75.0
	var wz := z + _n_warp.get_noise_2d(x + 913.0, z - 427.0) * 75.0

	# 1. MACRO: broad watershed sloping gently toward a central winding river basin
	var c := cos(_valley_angle)
	var s := sin(_valley_angle)
	var vx := wx * c - wz * s - _valley_offset
	var basin := clampf(absf(vx) / maxf(180.0, half_size * 0.55), 0.0, 1.4)
	var macro_h := _n_macro.get_noise_2d(wx, wz) * 7.5 + smoothstep(0.08, 1.15, basin) * 8.2

	# Broad gentle plateau shaping (Eastern European rolling steppe/hills)
	var plateau := clampf(_n_macro.get_noise_2d(wx * 0.7 + 410.0, wz * 0.7 - 220.0), -0.6, 0.85)
	macro_h += smoothstep(0.15, 0.72, plateau) * 4.6

	# 2. MESO: hills, asymmetric slopes, ridges & shallow ravines
	var meso_h := _n_meso.get_noise_2d(wx, wz) * 3.8
	var ridge_v := _n_ridge.get_noise_2d(wx, wz)
	var ridge_h := maxf(0.0, ridge_v - 0.35) * 4.2 * smoothstep(0.18, 0.85, basin)

	# 3. MICRO: subtle erosion, bumps & ground undulation
	var micro_h := _n_micro.get_noise_2d(x, z) * 0.42

	var amp := 1.0 if regional_style != "belarus_forest" else 0.78
	return (macro_h + meso_h + ridge_h) * amp + micro_h


## Approximate terrain slope (rise/run, 0.0 = flat, >0.22 = steep) via central differences.
func slope_at(x: float, z: float, step_m: float = 4.0) -> float:
	var hx := (height_at(x + step_m, z) - height_at(x - step_m, z)) / (2.0 * step_m)
	var hz := (height_at(x, z + step_m) - height_at(x, z - step_m)) / (2.0 * step_m)
	return sqrt(hx * hx + hz * hz)


## Soil wetness [0..1]: high in valleys/depressions, low on exposed ridges.
func wetness_at(x: float, z: float) -> float:
	var h := height_at(x, z)
	var low_k := clampf(1.0 - (h - 0.5) / 11.0, 0.0, 1.0)
	var wn := _n_wet.get_noise_2d(x, z) * 0.5 + 0.5
	return clampf(low_k * 0.65 + wn * 0.35, 0.0, 1.0)


func is_buildable(x: float, z: float, max_slope: float = 0.16) -> bool:
	if absf(x) > half_size - 45.0 or absf(z) > half_size - 45.0:
		return false
	if slope_at(x, z) > max_slope:
		return false
	if wetness_at(x, z) > 0.78:
		return false
	return true


## Macro land-use region driven by elevation, slope, wetness & regional identity.
func region_at(x: float, z: float) -> int:
	var sl := slope_at(x, z)
	var wet := wetness_at(x, z)
	var fn := _n_forest.get_noise_2d(x, z) * 0.5 + 0.5
	if wet > 0.76 and sl < 0.08:
		return RegionType.WETLAND
	var forest_thresh := 0.44 if regional_style == "belarus_forest" else 0.58
	if sl > 0.16 or fn > forest_thresh:
		return RegionType.FOREST
	if sl > 0.09 or wet > 0.58:
		return RegionType.PASTURE
	return RegionType.AGRICULTURE
