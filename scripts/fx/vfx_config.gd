class_name VfxConfig
extends RefCounted
## Centralized configuration for pooled combat VFX, persistent smoke columns,
## track dust, contextual artillery impacts, armor ricochet/penetration,
## burning wrecks, LOD thresholds and trauma-based camera shake.

# --- 1. Object Pool & Ring Buffer Caps (RTX 4050 Forward+ Stable Frame Time) ---
const POOL_SMALL := 240             # small volumetric clouds: bullet dust, exhaust, track dust
const POOL_BIG := 56                # shell bursts, shockwave dust rings, gun smoke, burning tanks
const POOL_SPARKS := 220
const POOL_BITS := 220              # clods, splinters and steel fragments
const POOL_SPOTS := 160             # drops of blood on the ground
const POOL_LIGHTS := 14             # recycled transient OmniLight3D flashes (0.08..0.18s)
const POOL_DECALS := 96             # ring buffer for scorch/oil & armor gouge decals
const MAX_SMOKE_COLUMNS := 28       # cap on active persistent smoke/fire columns

# --- 2. Shared Global Wind Vector (synchronized with Weather, Flags & Foliage) ---
const DEFAULT_WIND_DIR := Vector3(0.82, 0.0, 0.57)
const DEFAULT_WIND_STRENGTH := 3.4

# --- 4. Camera-Distance LOD Thresholds ---
const LOD_DIST_MEDIUM := 95.0
const LOD_DIST_FAR := 190.0

# --- 5. Track Dust Tuning ---
const TRACK_DUST_MIN_SPEED := 0.45

# --- 6. Trauma-Based Camera Shake (shake = trauma^2) ---
static var shake_enabled := true
static var shake_intensity := 1.0      # user-configurable 0.0..1.5
const SHAKE_DECAY_PER_S := 1.85
const SHAKE_MAX_OFFSET_M := 0.42       # conservative cap (no visual discomfort)
const SHAKE_MAX_ROLL_DEG := 1.15
const SHAKE_FALLOFF_RADIUS := 75.0     # explosions beyond 75m from focus barely felt

const CALIBER_TRAUMA := {
	"grenade": 0.26,
	"mortar": 0.48,
	"tank_he": 0.56,
	"artillery": 0.78,
	"cookoff": 0.85,
}

## How big a burst is, against a 105 mm shell.
const BURST_SIZE := {"grenade": 0.36, "mortar": 0.55, "tank_he": 0.68, "artillery": 1.0, "cookoff": 1.0}
