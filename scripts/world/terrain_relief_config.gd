class_name TerrainReliefConfig
extends Resource
## Centralized parameters for slope- & altitude-driven terrain shading (triplanar rock on cliffs)
## and tactical movement/placement rules on steep rock faces.

# --- 1. Slope Thresholds (slope = 1.0 - worldNormal.y) ---
@export_range(0.05, 0.45, 0.01) var mid_slope_start := 0.11       # exposed dirt/gravel begins
@export_range(0.12, 0.55, 0.01) var rock_slope_start := 0.23      # stratified rock begins
@export_range(0.30, 0.80, 0.01) var rock_slope_full := 0.48       # 100% solid rock cliff
@export_range(0.0, 0.05, 0.002) var altitude_rock_boost := 0.012  # higher ridges expose rock earlier
@export var altitude_rock_base_m := 5.5                           # elevation above which boost applies

# --- 2. Triplanar Projection (zero vertical texture stretching on cliffs) ---
@export_range(0.05, 0.50, 0.01) var triplanar_scale := 0.17
@export_range(1.5, 10.0, 0.25) var triplanar_sharpness := 4.5
@export_range(0.0, 0.65, 0.02) var cliff_ao_strength := 0.34      # darkening at cliff bases & folds

# --- 3. Biome Rock Palettes (coherent, desaturated stone tones) ---
@export var rock_tint_autumn := Color(0.34, 0.33, 0.30)           # cold Eastern Front slate/earth grey
@export var rock_tint_winter := Color(0.42, 0.44, 0.47)           # frost-dusted granite
@export var rock_tint_desert := Color(0.56, 0.46, 0.34)           # weathered sandstone

# --- 4. Tactical / NavMesh Integration ---
@export_range(20.0, 50.0, 1.0) var impassable_vehicle_deg := 30.0
@export_range(28.0, 60.0, 1.0) var impassable_infantry_deg := 42.0
@export_range(18.0, 45.0, 1.0) var no_tree_or_building_deg := 24.0


static func default_config() -> TerrainReliefConfig:
	return TerrainReliefConfig.new()
