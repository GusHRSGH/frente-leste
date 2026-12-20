class_name BattleScarsConfig
extends RefCounted
## Centralized configuration for dynamic terrain deformation, craters, vehicle tracks,
## blood pools, and ring-buffer performance limits.

# --- 1. Persistent Splatmap ---
const SPLAT_RES := 1024               # 1024x1024 RGBA8 (~4 MB VRAM) crisp tracks, craters & blood

# --- 2. Crater Calibers (radius in meters, depth in meters, rim height) ---
const CALIBERS := {
	"grenade":   {"radius": 1.6, "depth": 0.45, "rim": 0.12, "shrapnel": 3},
	"mortar":    {"radius": 2.7, "depth": 0.90, "rim": 0.24, "shrapnel": 5},
	"tank_he":   {"radius": 3.4, "depth": 1.15, "rim": 0.30, "shrapnel": 6},
	"artillery": {"radius": 4.6, "depth": 1.55, "rim": 0.42, "shrapnel": 8},
}
const CRATER_NOISE_AMOUNT := 0.36     # organic edge irregularity (0 = circle, 0.36 = jagged blast)
const CRATER_SPLASH_MULT := 1.85      # radial dirt splash extent beyond rim

# --- 3. Vehicle Tracks (two parallel ruts with intact center strip) ---
const TRACK_STAMP_SPACING_M := 0.85   # distance moved before next track stamp
const TRACK_INTENSITY := 0.72
const TRACK_RUT_WIDTH_M := 0.58

# --- 4. Casualties & Organic Blood Pools ---
const BLOOD_FRESH_COLOR := Color(0.32, 0.045, 0.045)  # realistic dark burgundy (low saturation)
const BLOOD_DRY_COLOR   := Color(0.13, 0.032, 0.028)  # darkened dried blood
const BLOOD_DRY_TIME_S  := 42.0       # seconds to dry & lose wet specular sheen
const BLOOD_OPACITY     := 0.88
const BLOOD_BASE_RADIUS := 0.72

# --- 5. Ring-Buffer Performance Limits ---
const MAX_CRATERS := 160
const MAX_BLOOD_POOLS := 120
const MAX_CORPSES := 90
