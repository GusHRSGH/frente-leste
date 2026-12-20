class_name WorldMetrics
extends RefCounted
## Single source of truth for miniature diorama scale, locked top-down Defilade camera,
## and coherent gameplay metrics across units, vehicles, buildings, roads, cover and frontline.

# --- 1. Unified Miniature Scale (makes the battlefield feel vast & tactical) ---
const MINIATURE_SCALE := 0.56
const SOLDIER_SCALE := 0.56           # compact tactical infantry readable from top-down telephoto view
const VEHICLE_SCALE := 0.64           # tanks proportional to roads & infantry squads
const TREE_SCALE := 0.68              # canopies proportional to diorama board
const BUILDING_VISUAL_SCALE := 0.72   # roofs/facades cohesive with miniature units

# --- 2. Locked Top-Down Telephoto Camera (Defilade diorama — NEVER drops to eye-level) ---
const CAM_FOV := 23.0                 # tight telephoto lens for tabletop diorama feel
const CAM_DEFAULT_YAW := 45.0         # classic 45° diamond board orientation
const CAM_PITCH_MIN := 38.0           # closest zoom pitch (strictly aerial, never horizontal)
const CAM_PITCH_MAX := 56.0           # strategic zoom-out pitch
const CAM_PITCH_DEFAULT := 44.0
const CAM_MIN_DIST := 26.0            # prevents inspecting models horizontally up close
const CAM_DEFAULT_DIST := 78.0
const CAM_MAX_DIST_MULT := 3.6        # frames full diamond board at max zoom-out
const CAM_ZOOM_SMOOTH := 9.5

# --- 3. Recalibrated Gameplay & Rendering Distances ---
const SOLDIER_LOD_NEAR := 42.0        # switch to lightweight 2.8k LOD1 earlier for miniature zoom
const SOLDIER_LOD_MID := 145.0        # switch to ultra-light update cadence at strategic zoom
const SOLDIER_IK_MAX_DIST := 48.0     # disable expensive Foot/Hand IK beyond miniature close range
const SHADOW_DIST_MIN := 85.0         # crisp tight shadow frustum focused on visible RTS area
const SHADOW_DIST_MAX := 195.0        # capped for sharp shadows & high FPS on RTX 4050
const FRONTLINE_SOLVE_HZ := 5.0       # decoupled CPU influence map tick (interpolated smoothly)
const CRATER_RADIUS_SCALE := 0.85
const ROAD_WIDTH_SCALE := 0.82


## Computes dynamic aerial pitch (38°..56°) strictly locked to top-down diorama framing.
static func pitch_for_distance(dist: float, max_dist: float) -> float:
	var t := clampf((dist - CAM_MIN_DIST) / maxf(1.0, max_dist - CAM_MIN_DIST), 0.0, 1.0)
	var smooth := t * t * (3.0 - 2.0 * t)
	return lerpf(CAM_PITCH_MIN, CAM_PITCH_MAX, smooth)


## Computes dynamic shadow map distance tight to the current camera zoom frustum.
static func shadow_distance_for_cam(dist: float) -> float:
	return clampf(dist * 1.95, SHADOW_DIST_MIN, SHADOW_DIST_MAX)
