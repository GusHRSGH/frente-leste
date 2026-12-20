class_name SoldierMoveConfig
extends RefCounted
## Centralized tuning for gradual soldier locomotion, stance speeds, reaction desync,
## RMB Radial Wheel timing, and minimalist overhead Name + Action head tags.

# --- 1. Gradual Acceleration, Braking & Smooth Turning ---
const ACCELERATION := 3.4             # m/s² ramp-up from Idle -> Walk -> Jog -> Sprint
const DECELERATION := 6.2             # m/s² smooth stop
const BRAKING_DISTANCE := 1.45        # metres before final destination to start decelerating
const ANGULAR_SPEED_RAD := 7.2        # rad/s smooth body facing turn (no 1-frame 180° snaps)

# --- 2. Tactical Movement Mode Speeds (m/s) ---
const SPEED_SLOW_TACTICAL := 1.55     # cautious crouched/aim-ready advance
const SPEED_WALK := 2.35              # standard tactical walk
const SPEED_JOG := 3.45               # default combat jog
const SPEED_SPRINT := 4.85            # full sprint across open ground

# --- 3. Human Squad Reaction Desync ---
const REACTION_DELAY_MIN_S := 0.08
const REACTION_DELAY_MAX_S := 0.25
const SPEED_JITTER_MIN := 0.94
const SPEED_JITTER_MAX := 1.06

# --- 4. RMB Radial Order Wheel ---
const RMB_HOLD_THRESHOLD_MS := 140    # hold > 140ms opens wheel; quick click runs default order
const RADIAL_INNER_RADIUS := 34.0     # deadzone / cancel center (px)
const RADIAL_OUTER_RADIUS := 124.0    # slice ring radius (px)

# --- 5. Minimalist Overhead Head Tags (Fixed Screen Pixel Size) ---
const HEAD_TAG_FONT_SIZE := 10        # crisp fixed screen px (never explodes on zoom-in)
const HEAD_TAG_HEIGHT_OFFSET := 1.24  # world metres above feet (right above miniature helmet)
const HEAD_TAG_MAX_CAM_DIST := 92.0   # hides individual soldier tags in strategic zoom-out
const HEAD_TAG_FADE_START := 66.0     # begins smooth alpha fade between 66m and 92m
