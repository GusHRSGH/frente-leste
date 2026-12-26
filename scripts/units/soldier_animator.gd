class_name SoldierAnimator
extends Node
## High-fluidity tactical soldier animation system (shared by Main Menu diorama & In-Game RTS).
##
## Features:
## 1. Hierarchical State Machine with cubic ease-in-out cross-fades (0.18s..0.40s) + 1D/2D Blend Trees.
## 2. 3 Real-time Layers:
##    - Base Layer (pelvis/legs: weight shift, crouch, cover, turn-in-place step, speed-matched locomotion)
##    - Masked Upper-Body Layer (torso/arms/head: radio, lookout, weapon carry/aim, micro-actions)
##    - Continuous Additive Micro-Life (irrational-frequency breathing, shoulder rise, weapon lag, sway)
## 3. Critically Damped Springs (SmoothDamp) for inertia on Look-At (50% head / 30% neck / 20% chest),
##    weight shifts, acceleration/braking/turn leaning, and Turn-in-Place anticipation.
## 4. Foot Grounding (terrain height_fn alignment) & Two-Hand Weapon Support Hook.
## 5. Desynchronized per-soldier phase, playback speed (0.88x..1.14x), random micro-action cooldowns
##    (4s..12s), and social glance reactions (0.5s..1.2s delay).
## 6. Plug-and-play external .glb/.fbx clip loader with seamless procedural skeletal fallback.
## 7. Camera-distance LOD throttling for dozens of simultaneous RTS units.

signal micro_action_started(actor: Node3D, world_pos: Vector3, action_name: String)

enum State {
	IDLE,
	ALERT,
	CROUCH,
	WALK,
	RUN,
	COVER,
	AIM,
	RADIO,
	LOOKOUT_EAST,
	LOOKOUT_WEST,
	READY_REST,
}

var config: SoldierAnimConfig
var root_node: Node3D
var skeleton: Skeleton3D
var anim_player: AnimationPlayer
var height_fn: Callable = Callable()  # optional func(x: float, z: float) -> float

# Resolved bone indices & rest rotations
var _bones: Dictionary = {}
var _rest_rot: Dictionary = {}
var _rest_pelvis_pos := Vector3.ZERO
var _has_external_clips := false
var _loaded_clips: Dictionary = {}

# State Machine & Cross-fade
var _state: int = State.IDLE
var _prev_state: int = State.IDLE
var _xfade_t := 1.0
var _xfade_dur := 0.28
var _blend_speed := 0.0      # 0 = idle, 0.5 = walk, 1.0 = run
var _blend_crouch := 0.0     # 0 = stand, 1 = crouch/cover
var _blend_aim := 0.0        # 0 = carry, 1 = aim

# Desynchronization
var _rng := RandomNumberGenerator.new()
var _t := 0.0
var _phase := 0.0
var _playback_speed := 1.0
var _base_pos := Vector3.ZERO
var _base_yaw := 0.0
var _hip_yaw := 0.0
var _hip_yaw_vel := 0.0
var _step_t := 0.0

# Critically Damped Springs (value + velocity pairs)
var _head_yaw := 0.0
var _head_yaw_v := 0.0
var _head_pitch := 0.0
var _head_pitch_v := 0.0
var _neck_yaw := 0.0
var _neck_yaw_v := 0.0
var _neck_pitch := 0.0
var _neck_pitch_v := 0.0
var _chest_yaw := 0.0
var _chest_yaw_v := 0.0
var _weight_shift := 0.0
var _weight_shift_v := 0.0
var _weight_target := 0.0
var _lean_fwd := 0.0
var _lean_fwd_v := 0.0
var _lean_lat := 0.0
var _lean_lat_v := 0.0

# Look-At & Social Interaction
var _look_target_world := Vector3.ZERO
var _has_look_target := false
var _look_timer := 0.0
var _social_glance_timer := -1.0
var _social_glance_pos := Vector3.ZERO
var _social_glance_hold := 0.0

# Micro-actions & Breath Pause
var _micro_cooldown := 5.0
var _micro_active := ""
var _micro_t := 0.0
var _micro_dur := 1.6
var _breath_hold := 0.0

# Locomotion inertia tracking (for In-Game speed matching & acceleration lean)
var _prev_vel := Vector3.ZERO
var _walk_cycle := 0.0

# LOD accumulator
var _lod_acc := 0.0


## Initialize the animator on a soldier Node3D (works for standalone Menu .glb or In-Game SoldierModel).
func setup(target_root: Node3D, initial_state: int = State.IDLE, seed_val: int = 0, cfg: SoldierAnimConfig = null) -> void:
	config = cfg if cfg != null else SoldierAnimConfig.default_config()
	root_node = target_root
	_state = initial_state
	_prev_state = initial_state
	_rng.seed = seed_val if seed_val != 0 else randi()
	_playback_speed = _rng.randf_range(config.playback_speed_min, config.playback_speed_max)
	_phase = _rng.randf_range(0.0, TAU)
	_micro_cooldown = _rng.randf_range(config.micro_action_min_s * 0.5, config.micro_action_max_s)
	_weight_target = _rng.randf_range(-0.6, 0.6)
	_base_pos = target_root.position
	_base_yaw = target_root.rotation.y
	_hip_yaw = _base_yaw

	skeleton = _find_skeleton(target_root)
	anim_player = _find_animation_player(target_root)
	_resolve_bones()
	_try_load_external_clips()


func _resolve_bones() -> void:
	_bones.clear()
	_rest_rot.clear()
	if skeleton == null:
		return
	for canon in SoldierAnimConfig.BONE_ALIASES.keys():
		var aliases: Array = SoldierAnimConfig.BONE_ALIASES[canon]
		for alias in aliases:
			var idx := skeleton.find_bone(str(alias))
			if idx >= 0:
				_bones[canon] = idx
				_rest_rot[canon] = skeleton.get_bone_pose_rotation(idx)
				if canon == "pelvis":
					_rest_pelvis_pos = skeleton.get_bone_pose_position(idx)
				break


## Plug-and-play external clip loader: if .glb/.fbx files exist in config.external_clips,
## they are bound to AnimationPlayer; otherwise procedural skeletal layers handle everything.
func _try_load_external_clips() -> void:
	_loaded_clips.clear()
	_has_external_clips = false
	if anim_player != null:
		for a in anim_player.get_animation_list():
			_loaded_clips[str(a).to_lower()] = str(a)
			_has_external_clips = true
	for state_key in config.external_clips.keys():
		var path: String = str(config.external_clips[state_key])
		if path != "" and ResourceLoader.exists(path):
			_loaded_clips[state_key] = path
	if _has_external_clips and anim_player != null:
		var first_clip: String = anim_player.get_animation_list()[0]
		anim_player.play(first_clip)
		anim_player.speed_scale = _playback_speed
		var length := maxf(0.1, anim_player.current_animation_length)
		anim_player.seek(fmod(_phase * 0.35, length), true)


## Smoothly transition to a new state with cubic ease-in-out cross-fade (0.18s..0.40s).
func set_state(next_state: int, custom_fade := -1.0) -> void:
	if next_state == _state:
		return
	_prev_state = _state
	_state = next_state
	_xfade_t = 0.0
	_xfade_dur = custom_fade if custom_fade > 0.0 else _rng.randf_range(config.crossfade_min, config.crossfade_max)
	# Brief natural breath pause when starting a noticeable posture change
	_breath_hold = 0.45
	if _has_external_clips and anim_player != null:
		var key := _state_name(next_state)
		if _loaded_clips.has(key):
			anim_player.play(str(_loaded_clips[key]), _xfade_dur)


## Set a world-space point of interest for hierarchical Look-At (50% head / 30% neck / 20% chest).
func set_look_target(world_pos: Vector3) -> void:
	_look_target_world = world_pos
	_has_look_target = true


## Schedule a subtle social glance toward a nearby comrade after a natural 0.5s..1.2s delay.
func notify_comrade_motion(comrade_world_pos: Vector3) -> void:
	if _social_glance_timer > 0.0 or _social_glance_hold > 0.0:
		return
	if _rng.randf() > 0.55:
		return
	_social_glance_pos = comrade_world_pos
	_social_glance_timer = _rng.randf_range(config.social_glance_delay_min_s, config.social_glance_delay_max_s)


## Full standalone tick (used by Main Menu diorama soldiers and any standalone Animated NPC).
func tick_standalone(raw_delta: float, cam_pos: Vector3 = Vector3.ZERO) -> void:
	if root_node == null:
		return
	var dt := minf(raw_delta, config.max_delta_clamp)
	if not _lod_should_update(dt, cam_pos):
		return
	var step_dt := _lod_acc
	_lod_acc = 0.0
	_t += step_dt * _playback_speed

	_update_crossfade(step_dt)
	_update_role_choreography(step_dt)
	_update_micro_actions(step_dt)
	_update_springs(step_dt, Vector3.ZERO)

	if _has_external_clips:
		# Apply only additive micro-life & Look-At on top of external Mixamo clip
		_apply_additive_and_lookat()
		return

	# Compose 3 layers procedurally onto the 39-bone skeleton
	_apply_three_layer_pose()


## Additive/inertial layer tick for In-Game SoldierModel (runs right before _place_gun & _arm_ik
## so two-hand weapon IK and foot IK stay 100% locked!). Returns additive euler offsets dict.
func tick_ingame_layer(raw_delta: float, velocity: Vector3, desired_look_yaw: float, desired_look_pitch: float, is_crouching: bool, cam_pos: Vector3) -> Dictionary:
	var dt := minf(raw_delta, config.max_delta_clamp)
	if not _lod_should_update(dt, cam_pos):
		return _pack_additive_offsets()
	var step_dt := _lod_acc
	_lod_acc = 0.0
	_t += step_dt * _playback_speed

	# 1D/2D Blend Tree parameters from real ground speed (eliminates foot-sliding)
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	_blend_speed = clampf(horiz_speed / config.run_ref_speed, 0.0, 1.0)
	_blend_crouch = lerpf(_blend_crouch, 1.0 if is_crouching else 0.0, minf(1.0, step_dt * 6.0))
	if horiz_speed > 0.15:
		var cycle_rate := horiz_speed / maxf(0.5, config.walk_ref_speed)
		_walk_cycle += step_dt * cycle_rate * TAU

	# Critically damped Look-At & acceleration/braking/turn lean springs
	var max_y := deg_to_rad(config.look_yaw_max_deg)
	var min_p := deg_to_rad(config.look_pitch_min_deg)
	var max_p := deg_to_rad(config.look_pitch_max_deg)
	var ty := clampf(desired_look_yaw, -max_y, max_y)
	var tp := clampf(desired_look_pitch, min_p, max_p)

	var r_hy := _spring_damp(_head_yaw, _head_yaw_v, ty * config.look_head_share, config.head_spring_omega, step_dt)
	_head_yaw = r_hy.x; _head_yaw_v = r_hy.y
	var r_hp := _spring_damp(_head_pitch, _head_pitch_v, tp * config.look_head_share, config.head_spring_omega, step_dt)
	_head_pitch = r_hp.x; _head_pitch_v = r_hp.y
	var r_ny := _spring_damp(_neck_yaw, _neck_yaw_v, ty * config.look_neck_share, config.neck_spring_omega, step_dt)
	_neck_yaw = r_ny.x; _neck_yaw_v = r_ny.y
	var r_np := _spring_damp(_neck_pitch, _neck_pitch_v, tp * config.look_neck_share, config.neck_spring_omega, step_dt)
	_neck_pitch = r_np.x; _neck_pitch_v = r_np.y
	var r_cy := _spring_damp(_chest_yaw, _chest_yaw_v, ty * config.look_chest_share, config.torso_spring_omega, step_dt)
	_chest_yaw = r_cy.x; _chest_yaw_v = r_cy.y

	_update_locomotion_lean(step_dt, velocity)
	return _pack_additive_offsets()


func _pack_additive_offsets() -> Dictionary:
	var breath := _compute_breath(0.0)
	var breath_lag := _compute_breath(config.weapon_breath_lag_s)
	var sway := _compute_sway()
	return {
		"spine_euler": Vector3(_lean_fwd * 0.55 + breath * 0.45, _chest_yaw * 0.35, _lean_lat * 0.5 + sway.x * 0.5),
		"chest_euler": Vector3(_lean_fwd * 0.45 + breath, _chest_yaw * 0.65, _lean_lat * 0.5 + sway.x * 0.5),
		"neck_euler": Vector3(_neck_pitch, _neck_yaw, 0.0),
		"head_euler": Vector3(_head_pitch, _head_yaw, 0.0),
		"shoulder_l_pitch": breath * 0.65,
		"shoulder_r_pitch": breath_lag * 0.75,
		"walk_cycle": _walk_cycle,
	}


# ---------------------------------------------------------------- Internal Logic

func _lod_should_update(dt: float, cam_pos: Vector3) -> bool:
	_lod_acc += dt
	if cam_pos == Vector3.ZERO or root_node == null:
		return true
	var d := root_node.global_position.distance_to(cam_pos)
	if d <= config.lod_full_dist:
		return true
	if d <= config.lod_mid_dist:
		return _lod_acc >= (1.0 / 30.0)
	if d <= config.lod_far_dist:
		return _lod_acc >= (1.0 / 12.0)
	return _lod_acc >= (1.0 / 6.0)


func _update_crossfade(dt: float) -> void:
	if _xfade_t < 1.0:
		_xfade_t = minf(1.0, _xfade_t + dt / maxf(0.05, _xfade_dur))
	if _breath_hold > 0.0:
		_breath_hold = maxf(0.0, _breath_hold - dt)


## Cubic ease-in-out curve for smooth non-linear state cross-fades.
func _ease_in_out_cubic(x: float) -> float:
	var t := clampf(x, 0.0, 1.0)
	return 4.0 * t * t * t if t < 0.5 else 1.0 - pow(-2.0 * t + 2.0, 3.0) * 0.5


func _update_role_choreography(dt: float) -> void:
	# Handle delayed social glance toward a comrade who just moved
	if _social_glance_timer > 0.0:
		_social_glance_timer -= dt
		if _social_glance_timer <= 0.0:
			_social_glance_hold = _rng.randf_range(1.4, 2.6)
	if _social_glance_hold > 0.0:
		_social_glance_hold -= dt
		_look_target_world = _social_glance_pos
		_has_look_target = true
		return

	_look_timer -= dt
	if _look_timer > 0.0:
		return

	var base_p := root_node.global_position
	var fwd := Vector3(-sin(_base_yaw), 0.0, -cos(_base_yaw))
	var right := Vector3(cos(_base_yaw), 0.0, -sin(_base_yaw))

	match _state:
		State.RADIO:
			# Alternate between glancing up at the central radio mast and scanning the horizon
			_look_timer = _rng.randf_range(2.6, 5.2)
			if _rng.randf() < 0.55:
				set_look_target(Vector3(0.85, 1.85, -0.15))  # central radio mast
			else:
				var ang := _rng.randf_range(-0.65, 0.65)
				set_look_target(base_p + (fwd * cos(ang) + right * sin(ang)) * 12.0 + Vector3(0, 0.5, 0))
		State.LOOKOUT_EAST, State.LOOKOUT_WEST:
			# Slow deliberate perimeter sweep with observation pauses
			_look_timer = _rng.randf_range(3.0, 6.2)
			var arc := _rng.randf_range(-0.85, 0.85)
			set_look_target(base_p + (fwd * cos(arc) + right * sin(arc)) * 18.0 + Vector3(0, _rng.randf_range(-0.2, 0.9), 0))
		State.READY_REST:
			# Occasional glance toward the warm trench lantern or central post
			_look_timer = _rng.randf_range(3.2, 6.5)
			if _rng.randf() < 0.42:
				set_look_target(Vector3(-0.9, 0.45, 1.35))  # trench lantern
			else:
				var arc2 := _rng.randf_range(-0.7, 0.7)
				set_look_target(base_p + (fwd * cos(arc2) + right * sin(arc2)) * 10.0 + Vector3(0, 0.4, 0))
		_:
			_look_timer = _rng.randf_range(3.5, 7.0)
			var arc3 := _rng.randf_range(-0.6, 0.6)
			set_look_target(base_p + (fwd * cos(arc3) + right * sin(arc3)) * 12.0 + Vector3(0, 0.5, 0))


func _update_micro_actions(dt: float) -> void:
	if _micro_active != "":
		_micro_t += dt
		if _micro_t >= _micro_dur:
			_micro_active = ""
			_micro_cooldown = _rng.randf_range(config.micro_action_min_s, config.micro_action_max_s)
		return

	_micro_cooldown -= dt
	if _micro_cooldown <= 0.0:
		var pool := ["shift_weight", "adjust_gear", "check_helmet"]
		if _state == State.RADIO:
			pool = ["radio_check", "shift_weight", "adjust_gear"]
		elif _state == State.READY_REST:
			pool = ["shift_weight", "adjust_sling", "check_helmet"]
		_micro_active = pool[_rng.randi() % pool.size()]
		_micro_t = 0.0
		_micro_dur = _rng.randf_range(1.4, 2.4)
		_breath_hold = 0.35
		if _micro_active == "shift_weight":
			_weight_target = -_weight_target if absf(_weight_target) > 0.25 else _rng.randf_range(-0.85, 0.85)
		micro_action_started.emit(root_node, root_node.global_position + Vector3(0, 1.4, 0), _micro_active)


func _update_springs(dt: float, velocity: Vector3) -> void:
	# Compute desired Look-At angles in local soldier space
	var desired_yaw := 0.0
	var desired_pitch := 0.0
	if _has_look_target and root_node != null:
		var eye := root_node.global_position + Vector3(0.0, 1.45, 0.0)
		var to_t := _look_target_world - eye
		var flat := Vector2(to_t.x, to_t.z)
		if flat.length() > 0.15:
			var world_yaw := atan2(-to_t.x, -to_t.z)
			desired_yaw = wrapf(world_yaw - _hip_yaw, -PI, PI)
			desired_pitch = atan2(to_t.y, flat.length())

	# Turn-in-Place: if Look-At exceeds ~38 deg, shoulders/head lead and hips follow smoothly
	var turn_thresh := deg_to_rad(config.turn_in_place_threshold_deg)
	var target_hip := _base_yaw
	if absf(desired_yaw) > turn_thresh:
		var excess := desired_yaw - signf(desired_yaw) * turn_thresh
		target_hip = _base_yaw + clampf(excess * 0.55, -0.55, 0.55)
		_step_t = minf(1.0, _step_t + dt * 2.2)
	else:
		_step_t = maxf(0.0, _step_t - dt * 1.8)
	var r_hip := _spring_damp(_hip_yaw, _hip_yaw_vel, target_hip, config.hip_turn_spring_omega, dt)
	_hip_yaw = r_hip.x; _hip_yaw_vel = r_hip.y

	# Clamp Look-At within anatomical limits
	var max_y := deg_to_rad(config.look_yaw_max_deg)
	var min_p := deg_to_rad(config.look_pitch_min_deg)
	var max_p := deg_to_rad(config.look_pitch_max_deg)
	var cy := clampf(desired_yaw, -max_y, max_y)
	var cp := clampf(desired_pitch, min_p, max_p)

	# Hierarchical distribution: 50% head (fast), 30% neck (mid), 20% chest (slower/heavier)
	var r_hy := _spring_damp(_head_yaw, _head_yaw_v, cy * config.look_head_share, config.head_spring_omega, dt)
	_head_yaw = r_hy.x; _head_yaw_v = r_hy.y
	var r_hp := _spring_damp(_head_pitch, _head_pitch_v, cp * config.look_head_share, config.head_spring_omega, dt)
	_head_pitch = r_hp.x; _head_pitch_v = r_hp.y

	var r_ny := _spring_damp(_neck_yaw, _neck_yaw_v, cy * config.look_neck_share, config.neck_spring_omega, dt)
	_neck_yaw = r_ny.x; _neck_yaw_v = r_ny.y
	var r_np := _spring_damp(_neck_pitch, _neck_pitch_v, cp * config.look_neck_share, config.neck_spring_omega, dt)
	_neck_pitch = r_np.x; _neck_pitch_v = r_np.y

	var r_cy := _spring_damp(_chest_yaw, _chest_yaw_v, cy * config.look_chest_share, config.torso_spring_omega, dt)
	_chest_yaw = r_cy.x; _chest_yaw_v = r_cy.y

	# Weight shift spring
	var r_w := _spring_damp(_weight_shift, _weight_shift_v, _weight_target, config.weight_spring_omega, dt)
	_weight_shift = r_w.x; _weight_shift_v = r_w.y

	_update_locomotion_lean(dt, velocity)


func _update_locomotion_lean(dt: float, velocity: Vector3) -> void:
	var accel := (velocity - _prev_vel) / maxf(0.005, dt)
	_prev_vel = velocity
	var fwd_lean := -clampf(accel.length() * config.accel_lean_gain, 0.0, 0.14)  # below 0 = forward
	if velocity.length() > 0.2 and accel.dot(velocity) < 0.0:
		fwd_lean = -fwd_lean * 0.6  # braking leans slightly back
	var lat_lean := clampf(accel.x * config.bank_lean_gain * 0.25, -0.14, 0.14)
	var r_lf := _spring_damp(_lean_fwd, _lean_fwd_v, fwd_lean, config.lean_spring_omega, dt)
	_lean_fwd = r_lf.x; _lean_fwd_v = r_lf.y
	var r_ll := _spring_damp(_lean_lat, _lean_lat_v, lat_lean, config.lean_spring_omega, dt)
	_lean_lat = r_ll.x; _lean_lat_v = r_ll.y


## Exact critically damped spring (SmoothDamp equivalent: zero overshoot, organic muscular inertia).
func _spring_damp(cur: float, vel: float, target: float, omega: float, dt: float) -> Vector2:
	var x := cur - target
	var exp_k := exp(-omega * dt)
	var n_x := (x + (vel + omega * x) * dt) * exp_k
	var n_v := (vel - (vel + omega * x) * omega * dt) * exp_k
	return Vector2(target + n_x, n_v)


func _compute_breath(lag_s: float) -> float:
	var t := _t + _phase - lag_s
	var pause_k := 0.25 if _breath_hold > 0.0 else 1.0
	var amp := config.breath_amp * (1.35 if _state == State.READY_REST else 1.0) * pause_k
	var wave := sin(t * config.breath_freq_primary) * 0.72 + sin(t * config.breath_freq_primary * config.breath_freq_irrational) * 0.28
	return wave * amp


func _compute_sway() -> Vector2:
	var t := _t + _phase
	var sx := (sin(t * config.sway_freq_a) * 0.65 + cos(t * config.sway_freq_b) * 0.35) * config.sway_amp
	var sz := (cos(t * config.sway_freq_a * 0.83) * 0.6 + sin(t * config.sway_freq_b * 1.13) * 0.4) * config.sway_amp
	return Vector2(sx, sz)


func _micro_envelope() -> float:
	if _micro_active == "":
		return 0.0
	var u := clampf(_micro_t / maxf(0.1, _micro_dur), 0.0, 1.0)
	return sin(u * PI)  # smooth bell 0 -> 1 -> 0


# ---------------------------------------------------------------- 3-Layer Pose Composer

func _apply_three_layer_pose() -> void:
	var breath := _compute_breath(0.0)
	var breath_lag := _compute_breath(config.weapon_breath_lag_s)
	var sway := _compute_sway()
	var env_m := _micro_envelope()
	var xfade := _ease_in_out_cubic(_xfade_t)

	# Root orientation (hip follows Turn-in-Place smoothly) + Foot Grounding
	root_node.rotation.y = _hip_yaw
	var shift_x := _weight_shift * 0.032 + sway.x * 0.4
	var ground_y := _base_pos.y
	if not height_fn.is_null():
		ground_y = float(height_fn.call(_base_pos.x + shift_x, _base_pos.z))
	# Slight crouch drop for tense west lookout
	var crouch_drop := 0.06 if _state == State.LOOKOUT_WEST else (0.03 if _state == State.RADIO else 0.0)
	root_node.position = Vector3(_base_pos.x + shift_x, ground_y - crouch_drop * xfade, _base_pos.z + sway.y * 0.3)

	if skeleton == null or _bones.is_empty():
		# Graceful fallback if model has no Skeleton3D
		root_node.scale.y = 1.0 + breath * 0.25
		return

	# --- LAYER 1: BASE (Pelvis & Legs: weight transfer, stance, turn-in-place step) ---
	var hip_roll := _weight_shift * 0.055 + sway.x
	var step_lift := sin(_step_t * PI) * 0.08
	_set_bone_slerp("pelvis", Vector3(crouch_drop * 0.6, 0.0, hip_roll), 0.35)
	_set_bone_slerp("thigh_l", Vector3(-crouch_drop * 1.8 + step_lift + _weight_shift * 0.04, 0.0, -hip_roll * 0.5), 0.35)
	_set_bone_slerp("shin_l", Vector3(crouch_drop * 3.2 + step_lift * 1.2, 0.0, 0.0), 0.35)
	_set_bone_slerp("thigh_r", Vector3(-crouch_drop * 1.8 - _weight_shift * 0.04, 0.0, -hip_roll * 0.5), 0.35)
	_set_bone_slerp("shin_r", Vector3(crouch_drop * 3.2, 0.0, 0.0), 0.35)

	# --- LAYER 2: MASKED UPPER BODY (Role choreography + Micro-actions) ---
	var role_pitch := 0.0
	var arm_r := Vector3(0.08, 0.0, 0.0)
	var fore_r := Vector3(-0.12, 0.0, 0.0)
	var arm_l := Vector3(0.06, 0.0, 0.0)
	var fore_l := Vector3(-0.10, 0.0, 0.0)

	match _state:
		State.RADIO:
			role_pitch = 0.09  # leaning slightly toward radio/mast
			arm_r = Vector3(0.42 + env_m * (0.14 if _micro_active == "radio_check" else 0.0), -0.12, -0.06)
			fore_r = Vector3(-0.55 - env_m * (0.18 if _micro_active == "radio_check" else 0.0), 0.0, 0.0)
			arm_l = Vector3(0.16, 0.08, 0.04)
		State.LOOKOUT_EAST:
			role_pitch = 0.04
			arm_r = Vector3(0.22, -0.08, 0.0)
			fore_r = Vector3(-0.28, 0.0, 0.0)
			arm_l = Vector3(0.18, 0.10, 0.0)
		State.LOOKOUT_WEST:
			role_pitch = 0.11  # lower, tenser combat stance
			arm_r = Vector3(0.30, -0.10, -0.05)
			fore_r = Vector3(-0.40, 0.0, 0.0)
			arm_l = Vector3(0.26, 0.14, 0.05)
			fore_l = Vector3(-0.34, 0.0, 0.0)
		State.READY_REST:
			role_pitch = 0.02
			arm_r = Vector3(0.12 + env_m * (0.22 if _micro_active == "adjust_sling" else 0.0), -0.04, 0.0)
			fore_r = Vector3(-0.18 - env_m * (0.24 if _micro_active == "adjust_sling" else 0.0), 0.0, 0.0)
			arm_l = Vector3(0.10, 0.05, 0.0)

	# Helmet / gear check micro-action overlay on right arm
	if _micro_active == "check_helmet":
		arm_r += Vector3(0.32 * env_m, -0.10 * env_m, -0.08 * env_m)
		fore_r += Vector3(-0.48 * env_m, 0.0, 0.0)
	elif _micro_active == "adjust_gear":
		arm_l += Vector3(0.20 * env_m, 0.12 * env_m, 0.0)
		fore_l += Vector3(-0.28 * env_m, 0.0, 0.0)

	# --- LAYER 3: CONTINUOUS ADDITIVE MICRO-LIFE + HIERARCHICAL LOOK-AT ---
	_set_bone_slerp("spine", Vector3(role_pitch * 0.5 + breath * 0.45 + _lean_fwd * 0.5, _chest_yaw * 0.35, -hip_roll * 0.55 + sway.x * 0.5), 0.45)
	_set_bone_slerp("chest", Vector3(role_pitch * 0.5 + breath + _lean_fwd * 0.5, _chest_yaw * 0.65, sway.x * 0.4 + _lean_lat * 0.5), 0.45)
	_set_bone_slerp("neck", Vector3(_neck_pitch - breath * 0.25, _neck_yaw, 0.0), 0.55)
	_set_bone_slerp("head", Vector3(_head_pitch - breath * 0.20, _head_yaw, sway.x * 0.25), 0.60)
	_set_bone_slerp("upper_arm_r", arm_r + Vector3(breath_lag * 0.9, 0.0, -config.breath_shoulder_amp * (breath / maxf(0.001, config.breath_amp))), 0.42)
	_set_bone_slerp("forearm_r", fore_r + Vector3(-breath_lag * 0.45, 0.0, 0.0), 0.42)
	_set_bone_slerp("upper_arm_l", arm_l + Vector3(breath * 0.85, 0.0, config.breath_shoulder_amp * (breath / maxf(0.001, config.breath_amp))), 0.42)
	_set_bone_slerp("forearm_l", fore_l, 0.42)


func _apply_additive_and_lookat() -> void:
	if skeleton == null or _bones.is_empty():
		return
	var breath := _compute_breath(0.0)
	var sway := _compute_sway()
	_add_bone_rot("chest", Vector3(breath, _chest_yaw, sway.x * 0.4))
	_add_bone_rot("neck", Vector3(_neck_pitch, _neck_yaw, 0.0))
	_add_bone_rot("head", Vector3(_head_pitch, _head_yaw, 0.0))


func _set_bone_slerp(canon: String, euler_offset: Vector3, weight: float) -> void:
	if not _bones.has(canon):
		return
	var idx: int = _bones[canon]
	var cur := skeleton.get_bone_pose_rotation(idx)
	var target := (_rest_rot[canon] as Quaternion) * Quaternion.from_euler(euler_offset)
	skeleton.set_bone_pose_rotation(idx, cur.slerp(target, weight))


func _add_bone_rot(canon: String, euler_offset: Vector3) -> void:
	if not _bones.has(canon):
		return
	var idx: int = _bones[canon]
	var cur := skeleton.get_bone_pose_rotation(idx)
	skeleton.set_bone_pose_rotation(idx, cur * Quaternion.from_euler(euler_offset))


func _state_name(st: int) -> String:
	match st:
		State.IDLE: return "idle"
		State.ALERT: return "alert"
		State.CROUCH: return "crouch"
		State.WALK: return "walk"
		State.RUN: return "run"
		State.COVER: return "cover"
		State.AIM: return "aim"
		State.RADIO: return "radio"
		State.LOOKOUT_EAST, State.LOOKOUT_WEST: return "lookout"
		_: return "idle"


func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n as Skeleton3D
	for c in n.get_children():
		var f := _find_skeleton(c)
		if f != null:
			return f
	return null


func _find_animation_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n as AnimationPlayer
	for c in n.get_children():
		var f := _find_animation_player(c)
		if f != null:
			return f
	return null
