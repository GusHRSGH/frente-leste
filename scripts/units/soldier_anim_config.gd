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

# --- 5. Turn-in-Place, Speed Matching & Locomotion ---
@export var turn_in_place_threshold_deg := 38.0
@export var walk_ref_speed := 1.65          # m/s for 1.0x walk speed-matching
@export var run_ref_speed := 3.55           # m/s for 1.0x run speed-matching
@export var sprint_ref_speed := 5.20        # m/s for 1.0x sprint speed-matching
@export var stride_speed_clamp_min := 0.75  # prevents slow-mo sliding
@export var stride_speed_clamp_max := 1.35  # prevents Benny-Hill fast legs
@export var pelvis_bob_scale := 1.0         # vertical hip oscillation multiplier
@export var foot_ik_weight := 1.0           # terrain normal & height grounding weight
@export var hand_ik_weight := 1.0           # two-hand weapon anchor weight
@export var accel_lean_gain := 0.055        # forward/back torso lean on accel/brake
@export var bank_lean_gain := 0.075         # lateral torso bank on turns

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
## Map state names -> retargeted 39-bone SAM 3D animation GLBs in res://assets/animations/soldiers/.
## All 50 retargeted clips preserve their original video base names; any missing file falls back
## seamlessly to procedural skeletal layers without breaking the scene.
@export var external_clips: Dictionary = {
	# Canonical clip library mapped to retargeted 39-bone SAM 3D clips in res://assets/animations/soldiers/
	"idle_rifle": "res://assets/animations/soldiers/Person_standing_with_wooden_dowel_6dbd066b.glb",
	"idle": "res://assets/animations/soldiers/Person_standing_with_wooden_dowel_6dbd066b.glb",
	"alert": "res://assets/animations/soldiers/Person_holding_wooden_dowel_anxi…_69c3b45f.glb",
	"crouch_idle": "res://assets/animations/soldiers/Crouching_with_wooden_dowel_c51a6fd0.glb",
	"crouch": "res://assets/animations/soldiers/Crouching_with_wooden_dowel_c51a6fd0.glb",
	"crouch_walk": "res://assets/animations/soldiers/Crouch-walking_while_holding_woo…_25ae7ece.glb",
	"kneel": "res://assets/animations/soldiers/Person_kneeling_with_wooden_dowel_9e1c2894.glb",
	"walk": "res://assets/animations/soldiers/Person_walking_with_wooden_dowel_864640f8.glb",
	"tactical_jog": "res://assets/animations/soldiers/Person_jogs_with_wooden_dowel_2dc27545.glb",
	"march": "res://assets/animations/soldiers/Person_marching_with_wooden_dowel_49dc3661.glb",
	"walk_injured": "res://assets/animations/soldiers/Injured_person_walking_with_dowel_394278d3.glb",
	"run": "res://assets/animations/soldiers/Person_running_with_wooden_dowel_ed31287b.glb",
	"sprint": "res://assets/animations/soldiers/Person_sprinting_with_wooden_dowel_a0a1df64.glb",
	"run_panic": "res://assets/animations/soldiers/Person_running_in_panic_385a32ad.glb",
	"turn_left": "res://assets/animations/soldiers/Person_pivoting_with_wooden_dowel_9b939b1e.glb",
	"turn_right": "res://assets/animations/soldiers/Person_pivoting_with_wooden_dowel_c0d41f99.glb",
	"raise_aim": "res://assets/animations/soldiers/Tactical_side-step_strafing_with…_52174ac8.glb",
	"cover": "res://assets/animations/soldiers/Person_dropping_into_tactical_cr…_2864407d.glb",
	"aim": "res://assets/animations/soldiers/Tactical_side-step_strafing_with…_52174ac8.glb",
	"step_back": "res://assets/animations/soldiers/Stepping_backward_while_aiming_d…_211b66e4.glb",
	"prone": "res://assets/animations/soldiers/Person_lying_prone_holding_dowel_fa63d8fd.glb",
	"crawl": "res://assets/animations/soldiers/Person_belly_crawling_with_dowel_4a498fcd.glb",
	"dive": "res://assets/animations/soldiers/Person_belly-diving_with_wooden_…_bb230489.glb",
	"death_01": "res://assets/animations/soldiers/Man_lying_injured_on_floor_d5863502.glb",
	"death_02": "res://assets/animations/soldiers/Person_lying_flat_on_floor_ec1c57d5.glb",
	"death_03": "",            # MISSING mocap clip -> expected: res://assets/animations/soldiers/death_03.glb
	"fire_recoil": "",         # MISSING mocap clip -> expected: res://assets/animations/soldiers/fire_recoil.glb
	"reload": "",              # MISSING mocap clip -> expected: res://assets/animations/soldiers/reload.glb
	"hit_flinch": "",          # MISSING mocap clip -> expected: res://assets/animations/soldiers/hit_flinch.glb
	"suppression_crouch": "",  # MISSING mocap clip -> expected: res://assets/animations/soldiers/suppression_crouch.glb
	"down": "res://assets/animations/soldiers/Man_lying_injured_on_floor_d5863502.glb",
	"stand_up": "res://assets/animations/soldiers/Prone_wooden_dowel_stand-up_move…_9f4dec53.glb",
	"vault": "res://assets/animations/soldiers/Person_vaults_over_minimalist_box_7ac450ce.glb",
	"pivot": "res://assets/animations/soldiers/Person_pivoting_with_wooden_dowel_9b939b1e.glb",
	"radio": "res://assets/animations/soldiers/Man_standing_in_studio_db4ebbcb.glb",
	"lookout": "res://assets/animations/soldiers/Person_standing_with_confident_p…_64f4e02d.glb",
}

const CANONICAL_CLIP_KEYS: Array[String] = [
	"idle_rifle", "crouch_idle", "walk", "tactical_jog", "sprint",
	"turn_left", "turn_right", "raise_aim", "fire_recoil", "reload",
	"hit_flinch", "suppression_crouch", "death_01", "death_02", "death_03",
]


func audit_canonical_clips() -> Dictionary:
	var present: Array[String] = []
	var missing: Array[String] = []
	for k in CANONICAL_CLIP_KEYS:
		var path: String = str(external_clips.get(k, ""))
		if path != "" and ResourceLoader.exists(path):
			present.append(k)
		else:
			missing.append(k)
	return {"present": present, "missing": missing}

## Canonical bone aliases (supports our 39-bone rig AND Mixamo/Humanoid rigs automatically)
const BONE_ALIASES: Dictionary = {
	"pelvis": ["pelvis", "Hips", "mixamorig:Hips"],
	"spine": ["spine", "Spine", "mixamorig:Spine"],
	"chest": ["chest", "Spine1", "Spine2", "mixamorig:Spine2"],
	"neck": ["neck", "Neck", "mixamorig:Neck"],
	"head": ["head", "Head", "mixamorig:Head"],
	"upper_arm_l": ["upperarm_l", "upper_arm_l", "LeftArm", "mixamorig:LeftArm"],
	"forearm_l": ["forearm_l", "LeftForeArm", "mixamorig:LeftForeArm"],
	"hand_l": ["hand_l", "LeftHand", "mixamorig:LeftHand"],
	"upper_arm_r": ["upperarm_r", "upper_arm_r", "RightArm", "mixamorig:RightArm"],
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
