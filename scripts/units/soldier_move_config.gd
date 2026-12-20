class_name SoldierMoveConfig
extends RefCounted
## Centralized tuning for Animation-First (Stride-Locked) soldier locomotion,
## realistic WWII human speeds, reaction desync, RMB Radial Wheel, and minimalist head tags.

# --- 1. Gradual Acceleration, Braking & Turn-Before-Stride ---
const ACCELERATION := 2.6             # m/s² heavy human ramp-up (first step before full pace)
const DECELERATION := 5.4             # m/s² grounded braking
const BRAKING_DISTANCE := 1.35        # metres before destination to begin decelerating
const ANGULAR_SPEED_RAD := 6.5        # rad/s natural torso/body turn before sprinting off
const TURN_LOCK_ANGLE_DEG := 38.0     # > 38° executes turn-in-place before accelerating forward
const AIM_RAISE_TIME_S := 0.45        # mandatory raise-and-aim time after stopping before firing

# --- 2. Realistic Human Tactical Speeds (m/s) ---
const SPEED_CROUCH := 1.05            # crouched tactical advance (0.9–1.2 m/s)
const SPEED_SLOW_TACTICAL := 1.45     # patrol / cautious walk (1.3–1.6 m/s)
const SPEED_WALK := 1.50              # standard walk (1.3–1.6 m/s)
const SPEED_JOG := 2.75               # combat trot / tactical advance (2.4–3.2 m/s)
const SPEED_SPRINT := 4.25            # sprint order only (4.0–4.6 m/s)

# --- 3. Stride-Locked Locomotion Calibration (Animation-First) ---
const STRIDE_LEN_CROUCH := 0.88       # metres per full 2-step crouch cycle
const STRIDE_LEN_WALK := 1.32         # metres per full 2-step walk cycle
const STRIDE_LEN_JOG := 1.76          # metres per full 2-step jog cycle
const STRIDE_LEN_SPRINT := 2.18       # metres per full 2-step sprint cycle

# --- 4. Human Squad Reaction Desync ---
const REACTION_DELAY_MIN_S := 0.10
const REACTION_DELAY_MAX_S := 0.45
const SPEED_JITTER_MIN := 0.93
const SPEED_JITTER_MAX := 1.07

# --- 5. RMB Radial Order Wheel ---
const RMB_HOLD_THRESHOLD_MS := 140
const RADIAL_INNER_RADIUS := 34.0
const RADIAL_OUTER_RADIUS := 124.0

# --- 6. Minimalist Overhead Head Tags (Fixed Screen Pixel Size) ---
const HEAD_TAG_FONT_SIZE := 10
const HEAD_TAG_HEIGHT_OFFSET := 1.24
const HEAD_TAG_MAX_CAM_DIST := 92.0
const HEAD_TAG_FADE_START := 66.0
