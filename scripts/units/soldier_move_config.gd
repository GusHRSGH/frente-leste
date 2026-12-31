class_name SoldierMoveConfig
extends RefCounted
## Centralized tuning for Animation-First (Stride-Locked) soldier locomotion,
## realistic WWII human speeds, reaction desync, RMB Radial Wheel, and minimalist head tags.

# --- 1. Weight: how he gathers speed, brakes and turns ---
const ACCELERATION := 2.5             # m/s² under a second to full pace
const DECELERATION := 2.9             # m/s² two or three steps to stop from a run
const TURN_RUN := 3.0                 # rad/s he can swing round while running: he takes a curve
const TURN_WALK := 3.6                # rad/s at a walk or slower
const TURN_SPOT := 4.0                # rad/s turning on the spot, stepping round
const TURN_GAIN := 23.0               # rad/s² how fast a turn builds up
const ABOUT_TURN_PACE := 1.25         # speed of the captured half turn, compared with the capture
const PIVOT_ANGLE_DEG := 70.0         # beyond this he brakes, turns on the spot and sets off again
const AIM_RAISE_TIME_S := 0.55        # mandatory raise-and-aim time after stopping before firing

# --- 2. Speeds (m/s) ---
# The steps move the man (Soldier._gait_step), so these are what the captured strides reach at a
# believable step rate for a body of WorldMetrics.SOLDIER_SCALE. Raising them alone does nothing:
# he cannot go faster than his legs.
# A small man steps faster than a tall one (by the root of the size: 1.34 for 0.56). At the pace of the
# full-sized capture the figures looked as if filmed in slow motion (30 Dec 2026).
const SPEED_CROUCH := 0.88            # bent low, but with whole strides
const SPEED_SLOW_TACTICAL := 1.00     # walk
const SPEED_JOG := 2.25               # combat trot
const SPEED_SPRINT := 2.90            # sprint order only
const SPEED_PRONE := 0.38
const SPEED_CARRY := 0.70
const SPEED_DRAG := 0.42
const SPEED_LIMP := 0.52
const SPEED_CRAWL_HURT := 0.26

# --- 3. Gaits: the highest step rate of each, compared with the capture ---
const GAIT_RATE := {"walk": 1.45, "run": 1.38, "sprint": 1.5, "crouch_walk": 1.7, "crawl": 2.4, "limp": 2.1, "crawl_hurt": 1.6, "drag_backward": 2.1}
const GAIT_SLOWEST := 0.85            # below this rate he takes shorter steps instead of slower ones

# --- 4. Human Squad Reaction Desync ---
const REACTION_DELAY_MIN_S := 0.10
const REACTION_DELAY_MAX_S := 0.45
const SPEED_JITTER_MIN := 0.93
const SPEED_JITTER_MAX := 1.07

# --- 5. RMB Radial Order Wheel ---
const RMB_HOLD_THRESHOLD_MS := 220
const RADIAL_INNER_RADIUS := 34.0
const RADIAL_HOLE := 98.0  # the wheel is open in the middle: the ghost stands there
const RADIAL_OUTER_RADIUS := 176.0

# --- 6. Minimalist Overhead Head Tags (Fixed Screen Pixel Size) ---
const HEAD_TAG_FONT_SIZE := 10
const HEAD_TAG_HEIGHT_OFFSET := 1.24
const HEAD_TAG_MAX_CAM_DIST := 92.0
const HEAD_TAG_FADE_START := 66.0
