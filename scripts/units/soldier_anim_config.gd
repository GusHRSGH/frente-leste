class_name SoldierAnimConfig
extends Resource
## Centralized animation configuration for both Main Menu diorama soldiers and In-Game RTS units.
## No scattered magic numbers: tune cross-fades, springs, breathing, Look-At limits, LOD and
## external Mixamo/.glb/.fbx clip mappings in one place.

# --- 1. State Machine & Cross-Fade ---
@export_range(0.10, 0.60, 0.01) var crossfade_min := 0.18
@export_range(0.15, 0.80, 0.01) var crossfade_max := 0.40
@export var max_delta_clamp := 0.05  # protects springs/slerp against frame-rate spikes

# --- 2. Critically Damped Springs (stiffness / omega) ---
@export var head_spring_omega := 9.5       # fast eye/head response
@export var neck_spring_omega := 7.0       # medium neck follow-through
@export var torso_spring_omega := 4.2      # heavier chest/shoulder inertia
@export var weight_spring_omega := 3.4     # slow hip/weight shift
@export var lean_spring_omega := 5.5       # acceleration / braking / banking inertia
@export var hip_turn_spring_omega := 4.8   # turn-in-place lower body follow

# --- 3. Layered Additive Micro-Life (irrational frequencies prevent looping) ---
@export var breath_amp := 0.028            # chest/spine pitch amplitude (radians)
@export var breath_shoulder_amp := 0.018   # clavicle/upper-arm subtle rise
@export var breath_freq_primary := 1.24    # ~12 breaths/min base
@export var breath_freq_irrational := 1.6180339  # golden ratio modulation
@export var sway_amp := 0.018              # torso lateral/fore-aft micro-sway
@export var sway_freq_a := 0.41
@export var sway_freq_b := 0.6634          # sqrt-like irrational pair
@export var weapon_breath_lag_s := 0.14    # slight phase delay on weapon arm

# --- 4. Hierarchical Procedural Look-At (50% head / 30% neck / 20% chest) ---
@export var look_head_share := 0.50
@export var look_neck_share := 0.30
@export var look_chest_share := 0.20
@export var look_yaw_max_deg := 68.0
@export var look_pitch_min_deg := -24.0
@export var look_pitch_max_deg := 28.0

# --- 5. Turn-in-Place & Locomotion ---
@export var turn_in_place_threshold_deg := 38.0
@export var walk_ref_speed := 1.85         # m/s for 1.0x walk speed-matching
@export var run_ref_speed := 3.75          # m/s for 1.0x run speed-matching
@export var accel_lean_gain := 0.045       # forward/back torso lean on accel/brake
@export var bank_lean_gain := 0.055        # lateral torso bank on turns

# --- 6. Desynchronization & Micro-Actions ---
@export var playback_speed_min := 0.88
@export var playback_speed_max := 1.14
@export var micro_action_min_s := 4.0
@export var micro_action_max_s := 12.0
@export var social_glance_delay_min_s := 0.50
@export var social_glance_delay_max_s := 1.20

# --- 7. Performance LOD Distances (m from active camera) ---
@export var lod_full_dist := 28.0          # 60 Hz full IK + springs + additive
@export var lod_mid_dist := 72.0           # 30 Hz springs + additive
@export var lod_far_dist := 135.0          # 12 Hz lightweight pose

# --- 8. Plug-and-Play External Animation Clips (.glb / .fbx from Mixamo or custom) ---
## Map state names -> external asset path. If a file does not exist yet, SoldierAnimator
## seamlessly runs the procedural skeletal fallback without breaking the scene.
@export var external_clips: Dictionary = {
	"idle": "res://assets/animations/soldiers/idle_tactical.glb",
	"alert": "res://assets/animations/soldiers/idle_alert.glb",
	"crouch": "res://assets/animations/soldiers/crouch_idle.glb",
	"walk": "res://assets/animations/soldiers/walk_rifle.glb",
	"run": "res://assets/animations/soldiers/run_rifle.glb",
	"cover": "res://assets/animations/soldiers/cover_idle.glb",
	"aim": "res://assets/animations/soldiers/aim_rifle.glb",
	"radio": "res://assets/animations/soldiers/idle_radio.glb",
	"lookout": "res://assets/animations/soldiers/idle_lookout.glb",
}

## Canonical bone aliases (supports our 39-bone rig AND Mixamo/Humanoid rigs automatically)
const BONE_ALIASES: Dictionary = {
	"pelvis": ["pelvis", "Hips", "mixamorig:Hips"],
	"spine": ["spine", "Spine", "mixamorig:Spine"],
	"chest": ["chest", "Spine1", "Spine2", "mixamorig:Spine2"],
	"neck": ["neck", "Neck", "mixamorig:Neck"],
	"head": ["head", "Head", "mixamorig:Head"],
	"upper_arm_l": ["upper_arm_l", "LeftArm", "mixamorig:LeftArm"],
	"forearm_l": ["forearm_l", "LeftForeArm", "mixamorig:LeftForeArm"],
	"hand_l": ["hand_l", "LeftHand", "mixamorig:LeftHand"],
	"upper_arm_r": ["upper_arm_r", "RightArm", "mixamorig:RightArm"],
	"forearm_r": ["forearm_r", "RightForeArm", "mixamorig:RightForeArm"],
	"hand_r": ["hand_r", "RightHand", "mixamorig:RightHand"],
	"thigh_l": ["thigh_l", "LeftUpLeg", "mixamorig:LeftUpLeg"],
	"shin_l": ["shin_l", "LeftLeg", "mixamorig:LeftLeg"],
	"foot_l": ["foot_l", "LeftFoot", "mixamorig:LeftFoot"],
	"thigh_r": ["thigh_r", "RightUpLeg", "mixamorig:RightUpLeg"],
	"shin_r": ["shin_r", "RightLeg", "mixamorig:RightLeg"],
	"foot_r": ["foot_r", "RightFoot", "mixamorig:RightFoot"],
}


static func default_config() -> SoldierAnimConfig:
	return SoldierAnimConfig.new()
