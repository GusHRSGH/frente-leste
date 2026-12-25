class_name FlagConfig
extends Resource
## Centralized configuration for Verlet cloth flags (Menu Principal trench mast & In-Game Capture Points).

const PULL := 0.54  # metres of rope for one round of both hands
const ROPE_Z := 0.36  # from the man to the rope, metres of a full-size man

# --- 1. Dimensions & Mesh Resolution ---
@export var flag_height := 1.02        # the width follows from the nation's own proportions
@export var grid_cols := 18            # horizontal vertices along fly
@export var grid_rows := 11            # vertical vertices along hoist

# --- 2. Verlet Cloth Physics ---
@export var constraint_iterations := 4
@export var fixed_dt := 1.0 / 60.0
@export var gravity := -8.8
@export var damping := 0.985
@export var pole_radius := 0.075       # cylindrical collision radius around mast
@export var wind_base_dir := Vector3(0.86, 0.04, 0.50)
@export var wind_strength := 12.5      # shared directional breeze
@export var gust_strength := 6.5       # low-frequency wind gusts
@export var turbulence_strength := 3.8 # Simplex cross-flutter & snap on trailing edge

# --- 3. Pole Rig & Hoist Dynamics ---
@export var pole_height := 4.4
@export var hoist_min_y := 1.25        # lowered height when neutralized
@export var hoist_max_y := 4.15        # full top height when held
@export var hoist_speed := 2.6         # smooth raising/lowering speed (m/s)

# --- 4. Who flies it (the flags themselves: FlagTextureProvider, tools/flags.py) ---
## Menu mast faction: "LAST_PLAYED" (syncs with trench soldiers), "SOVIET", "GERMAN", or "NEUTRAL"
@export var menu_faction := "LAST_PLAYED"

# --- 5. Performance LOD ---
@export var lod_full_dist := 95.0      # 60 Hz Verlet inside 95 m (and always in Main Menu)
@export var lod_mid_dist := 220.0      # 20 Hz Verlet at mid-range


static func default_config() -> FlagConfig:
	return FlagConfig.new()
