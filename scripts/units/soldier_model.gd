extends Node3D
## The soldier's body: a skinned mesh on a Skeleton3D built in code (see body_mesh.gd),
## posed procedurally every frame, with two-bone IK so the hands stay on the weapon and the
## feet on the ground, and a Verlet ragdoll for falls (ragdoll.gd).
##
## Interface used by soldier.gd:
##   build(faction, weapon_type, role, extra)   extra: weapon_name, rank, seed
##   animate(dt, p)     p from soldier._model_pose(): pose, gun, moving, speed, throw_t, ...
##   on_fire(), hit(region, dir), fall(region, dir, blast, dead), recover_from_fall()
##   darken(amount), set_env(mud, wet, dust), set_burning(b), shout(t)
## The model faces -Z. Positive X rotation swings a hanging limb forward.

const BodyMesh = preload("res://scripts/units/body_mesh.gd")
const WeaponMesh = preload("res://scripts/units/weapon_mesh.gd")
const Ragdoll = preload("res://scripts/units/ragdoll.gd")
const DroppedGun = preload("res://scripts/units/dropped_gun.gd")

const NB := 39
const NMAIN := 19
const PELVIS := 1
const SPINE := 2
const CHEST := 3
const NECK := 4
const HEAD := 5
const JAW := 6
const UA_L := 7
const FA_L := 8
const HA_L := 9
const UA_R := 10
const FA_R := 11
const HA_R := 12
const TH_L := 13
const SH_L := 14
const FT_L := 15
const TH_R := 16
const SH_R := 17
const FT_R := 18
const STAND_HIP := 0.96
const UPPER_ARM := 0.29
const FOREARM := 0.255
const THIGH := 0.43
const SHIN := 0.41

## Distances (m) at which the detail drops; tuned for locked top-down Defilade telephoto camera.
const LOD_NEAR := WorldMetrics.SOLDIER_LOD_NEAR
const LOD_MID := WorldMetrics.SOLDIER_LOD_MID
## Miniature diorama tactical scale: keeps infantry proportional to vehicles, trees and vast map.
const TACTICAL_SCALE := WorldMetrics.SOLDIER_SCALE
## 1 normally; below 1 at low soldier detail (LOD distances shrink).
var _lod_k := 1.0

static var _skin: Skin
static var _cam_frame := -1
static var _cam_pos := Vector3.ZERO
static var _cam: Camera3D

var skel: Skeleton3D
var meshes: Array = []
var gun_mi: MeshInstance3D
var gun: Node3D  # kept for older callers: the weapon node
var gun_def: Dictionary = {}
var look: Dictionary = {}
var lod := 1
var height_fn: Callable  # terrain height (x, z) -> y, for feet and the ragdoll
var sound = null  # sound.gd, for footsteps and handling noises
var fx = null

var _rest: Array = []  # rest offset of each bone (from its parent)
var _parent: Array = []
var _tgt := PackedVector3Array()
var _cur := PackedVector3Array()
var _q: Array = []  # final local rotation of each bone this frame
var _glob: Array = []  # model-space transform of each main bone
var _pelvis_tgt := Vector3(0.0, STAND_HIP, 0.0)
var _pelvis_cur := Vector3(0.0, STAND_HIP, 0.0)
var _gun_xf := Transform3D()
var _gun_mode := "carry"
var _gun_vis := true
var _ik_arms := [false, false]
var _hand_tgt := [Vector3.ZERO, Vector3.ZERO]
var _grip := [0.2, 0.2]  # finger curl per hand
var _t := 0.0
var _phase := 0.0
var _speed_s := 0.0  # smoothed speed: inertia when starting and stopping
var _prev_speed_s := 0.0
var _accel_lean := 0.0
var _accel_lean_v := 0.0
var _prev_yaw := 0.0
var _bank_lean := 0.0
var _bank_lean_v := 0.0
var _turn_step_t := 0.0
var _turn_dir := 0.0
var _stride_jitter := 1.0
var _step_side := 0
var _acc_dt := 0.0
var _frame := 0
var _seed := 0
var _rng := RandomNumberGenerator.new()
# Action timers
var _recoil := 0.0
var _bolt := -1.0  # bolt cycle progress after a shot, -1 = idle
var _hit_t := 0.0
var _hit_region := ""
var _hit_dir := Vector3.ZERO
var _jaw := 0.0
var _shout := 0.0
var _look_yaw := 0.0
var _look_tgt := 0.0
var _look_timer := 0.0
var _signal_t := -1.0
var _signal_cool := 6.0
var _sway := Vector2.ZERO
var _last_pose := "stand"
var _transition := 0.0
var _throw_t := -1.0
var _dust_cool := 0.0
var _height_scale := 1.0
# Ragdoll
var rd = null
var _rd_q: Array = []
var _rd_pelvis := Vector3.ZERO
var _rd_w := 0.0  # 1 = fully ragdoll, 0 = fully animated
var _rd_recover := -1.0  # time left before a wounded man takes his body back
var _rd_dead := false
var _rd_fix: Array = []  # per bone: how the pose at the hit differs from what the joints alone say
var _rd_hinge := {}  # per limb: the axis its joint bends on, kept while the limb is straight
var _rd_nod := 0.0  # which way the head rolls once he lies
var _rd_gun := -1.0  # time until the weapon slips from his hand
var _rd_grip := Transform3D.IDENTITY
var _lying_gun: Node3D = null
var _home := Transform3D.IDENTITY  # own size, at the feet of the soldier
var _drawn: Array = []  # the pose written last
## Set by the soldier: on_landed(where) when the trunk reaches the ground, and
## on_settled(where, towards the head, face up) before a wounded man takes his body back.
var on_landed := Callable()
var on_settled := Callable()
var _fallen_sound := false
# Look state for the shader
var _dark := 0.0
var _mud := 0.0
var _wet := 0.0
var _dust := 0.0
var _burn := 0.0
## Shared high-fluidity additive & spring-damped animation layer (reused with Main Menu).
var _fluid_anim: SoldierAnimator

# --- captured movement (ClipLibrary.move): replaces the calculated body where there is a clip
static var use_clips := true
var _clip_src := ""  # what drives the body now; "" = the calculated pose
var _clip_from: Array = []  # body and pelvis when the source last changed, to fade from
var _clip_from_pel := Vector3.ZERO
var _clip_fade := 1.0
var _clip_fade_len := 0.2
var _clip_out: Array = []  # body and pelvis written last
var _clip_out_pel := Vector3.ZERO
var _clip_shot := ""  # one-off movement playing (kneeling down, throwing himself flat...)
var _clip_shot_t := 0.0
var _clip_level := "stand"
var _clip_vaulting := false
var _clip_nervous := false
## An act (soldier_acts.gd) over the legs: which one, how far in, and how strongly it shows.
var _act_over := ""
var _act_f := 0.0
var _act_w := 0.0
var _act_d := 0.0  # ground covered, for the acts that move
var _act_whole := {}  # the act that has the whole body, or empty
var _ik_w := [1.0, 1.0]  # how much each hand holds on to the weapon
var _prop: MeshInstance3D
var _prop_kind := ""
var _prop_side := 1
static var _props := {}
static var _shared_anim_cfg: SoldierAnimConfig


func build(faction: Dictionary, weapon_type: String, role: String, extra: Dictionary = {}) -> void:
	set_physics_process(false)
	_seed = int(extra.get("seed", randi()))
	_rng.seed = _seed
	var rank: String = extra.get("rank", "private")
	look = BodyMesh.look_for(faction, role, weapon_type, rank, _rng)
	var table := BodyMesh.bone_table()
	if _skin == null:
		_skin = BodyMesh.make_skin()
	skel = Skeleton3D.new()
	add_child(skel)
	for i in range(table.size()):
		skel.add_bone(table[i][0])
		skel.set_bone_parent(i, table[i][1])
		skel.set_bone_rest(i, Transform3D(Basis(), table[i][2]))
		_rest.append(table[i][2])
		_parent.append(table[i][1])
	skel.reset_bone_poses()
	var mat := BodyMesh.material()
	# ALWAYS use HQ AI soldier meshes across ALL LODs (LOD0 full 22k-tri, LOD1 & LOD2 lightweight 3k-tri).
	# Never silently fall back to the primitive thin-box body!
	var hid := BodyMesh.hq_id(look)
	var hq_body: ArrayMesh = BodyMesh.hq_body(hid) if hid != "" else null
	var hq_lod1: ArrayMesh = BodyMesh.hq_body_lod1(hid) if hid != "" else null
	if hq_body == null and hq_lod1 != null:
		hq_body = hq_lod1
	if hq_lod1 == null and hq_body != null:
		hq_lod1 = hq_body
	if hq_body == null:
		push_error("[SoldierModel] Missing HQ AI soldier mesh for hid='%s' (role=%s, faction=%s)" % [hid, role, str(faction.get("id", ""))])
	for l in range(3):
		var mi := MeshInstance3D.new()
		mi.skin = _skin
		if l == 0 and hq_body != null:
			mi.mesh = hq_body
			mi.material_override = null
			mi.set_meta("hq", true)
		elif hq_lod1 != null:
			mi.mesh = hq_lod1
			mi.material_override = null
			mi.set_meta("hq", true)
		else:
			mi.mesh = BodyMesh.mesh_for(look, faction, l)
			mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if l < 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		skel.add_child(mi)
		mi.skeleton = NodePath("..")
		mi.visible = l == 0
		meshes.append(mi)
	lod = 0
	# Canonical WeaponSocket_R node (weapons are NEVER skinned to arm/spine weights)
	var weapon_socket := Node3D.new()
	weapon_socket.name = "WeaponSocket_R"
	add_child(weapon_socket)
	# Weapon
	var wname: String = extra.get("weapon_name", "")
	gun_def = WeaponMesh.get_weapon(wname, weapon_type)
	_lod_k = 0.6 if WeaponMesh.detail() == 0 else 1.0
	gun_mi = MeshInstance3D.new()
	gun_mi.name = "WeaponMesh"
	gun_mi.mesh = gun_def["mesh"]
	# A Blender model brings its own materials; the code-built one uses the body's shader.
	gun_mi.material_override = null if gun_def.get("hq", false) else mat
	weapon_socket.add_child(gun_mi)
	gun = gun_mi
	# Every man a little different: height, build, the tone of his uniform and skin.
	_height_scale = _rng.randf_range(0.95, 1.05) * TACTICAL_SCALE
	var girth := _rng.randf_range(0.96, 1.08)
	scale = Vector3(girth, 1.0, girth) * _height_scale
	_home = transform
	var tone := _rng.randf_range(0.9, 1.08)
	var cloth := Color(tone * _rng.randf_range(0.97, 1.03), tone * _rng.randf_range(0.97, 1.03), tone * _rng.randf_range(0.96, 1.04))
	var skin_t := _rng.randf_range(0.82, 1.08)
	var skin := Color(skin_t, skin_t * _rng.randf_range(0.96, 1.0), skin_t * _rng.randf_range(0.92, 1.0))
	_mud = _rng.randf_range(0.05, 0.2)
	_dust = _rng.randf_range(0.0, 0.25)
	for mi in meshes:
		if mi.has_meta("hq"):
			continue
		mi.set_instance_shader_parameter("cloth_tint", cloth)
		mi.set_instance_shader_parameter("skin_tint", skin)
	_apply_env()
	_tgt.resize(NB)
	_cur.resize(NB)
	_q.resize(NB)
	_glob.resize(NMAIN)
	_rd_q.resize(NB)
	for i in range(NB):
		_q[i] = Quaternion()
		_rd_q[i] = Quaternion()
	_phase = _rng.randf() * TAU
	_stride_jitter = _rng.randf_range(0.93, 1.07)
	_prev_yaw = global_rotation.y if is_inside_tree() else rotation.y
	_look_yaw = _rng.randf_range(-0.32, 0.32)
	_look_tgt = _look_yaw
	_look_timer = _rng.randf_range(1.0, 4.0)
	if _shared_anim_cfg == null:
		_shared_anim_cfg = SoldierAnimConfig.default_config()
	_fluid_anim = SoldierAnimator.new()
	add_child(_fluid_anim)
	_fluid_anim.setup(self, SoldierAnimator.State.IDLE, _seed, _shared_anim_cfg)
	var p := {"pose": "stand", "gun": "carry", "moving": false}
	_pose(p, 0.0)
	_cur = _tgt.duplicate()
	_pelvis_cur = _pelvis_tgt
	_finish(0.0, p, true)


# ---------------------------------------------------------------- the look

func darken(amount: float) -> void:
	_dark = clampf(_dark + amount, 0.0, 0.6)
	_apply_env()


func set_env(mud: float, wet: float, dust: float) -> void:
	_mud = clampf(mud, 0.0, 1.0)
	_wet = clampf(wet, 0.0, 1.0)
	_dust = clampf(dust, 0.0, 1.0)
	_apply_env()


func add_mud(amount: float) -> void:
	_mud = clampf(_mud + amount, 0.0, 1.0)


func add_dust(amount: float) -> void:
	_dust = clampf(_dust + amount, 0.0, 1.0)
	_apply_env()


func set_burning(amount: float) -> void:
	_burn = clampf(amount, 0.0, 1.0)
	_apply_env()


func _apply_env() -> void:
	for mi in meshes:
		if mi.has_meta("hq"):
			continue
		mi.set_instance_shader_parameter("dark", _dark)
		mi.set_instance_shader_parameter("mud", _mud)
		mi.set_instance_shader_parameter("wet", _wet)
		mi.set_instance_shader_parameter("dust", _dust)
		mi.set_instance_shader_parameter("burn", _burn)
	if gun_mi != null and gun_mi.material_override != null:
		gun_mi.set_instance_shader_parameter("dark", _dark * 0.6)
		gun_mi.set_instance_shader_parameter("wet", _wet * 0.5)


func mud_level() -> float:
	return _mud


# ---------------------------------------------------------------- events

## A shot leaves the muzzle: recoil, and a bolt action has to be worked afterwards.
func on_fire() -> void:
	_recoil = 1.0
	if bool(gun_def.get("bolt_action", false)):
		_bolt = -0.25  # a short pause before the hand goes to the bolt


func hit(region: String, dir_world: Vector3) -> void:
	_hit_t = 0.55
	_hit_region = region
	_hit_dir = _to_model_dir(dir_world)
	_jaw = maxf(_jaw, 0.8)


func shout(t := 1.2) -> void:
	_shout = maxf(_shout, t)


## Fall with physics: dead, or wounded (he takes his body back after a moment).
## dir_world is the bullet's direction, or for a blast the direction away from it.
## A bullet hardly moves a man: what fells him is that his body stops holding him up.
func fall(region: String, dir_world: Vector3, blast: float, dead: bool, body_vel := Vector3.ZERO) -> void:
	if height_fn.is_null():
		return
	if rd != null and _rd_w >= 1.0 and not _rd_dead and not rd.frozen and blast <= 0.0:
		# Killed while still falling: he just goes on falling.
		_rd_dead = dead
		rd.give = 0.0
		if dead:
			set_physics_process(true)
		return
	# From here on he is where the physics put him, whatever happens to the soldier's own node.
	# He falls out of the pose that is on the screen, leaning out of cover or not.
	var xf := global_transform
	for i in range(NMAIN):
		var par: int = _parent[i]
		var bone := Transform3D(Basis(skel.get_bone_pose_rotation(i)), skel.get_bone_pose_position(i))
		_glob[i] = bone if par < 0 else (_glob[par] as Transform3D) * bone
	top_level = true
	global_transform = xf
	var standing := PackedVector3Array()
	var lying := _last_pose in ["down", "dragged", "prone", "crawl"]
	standing = _joint_points(_rest_glob(), Transform3D(Basis.from_scale(_home.basis.get_scale()), Vector3.ZERO))
	rd = Ragdoll.new()
	rd.block = _blocked
	rd.setup(_joint_points(_glob, xf), standing, body_vel, height_fn, _height_scale)
	_rd_dead = dead
	_rd_w = 1.0
	_acc_dt = 0.0  # time from before the hit is not part of the fall
	_rd_recover = -1.0 if dead else _rng.randf_range(1.5, 2.0)
	_rd_nod = _rng.randf_range(0.35, 0.8) * (1.0 if _rng.randf() < 0.5 else -1.0)
	_rd_hinge = {}
	_rd_fix = []
	_from_ragdoll(true)
	_fallen_sound = lying
	var d := dir_world
	d.y = 0.0
	d = d.normalized()
	var k := _height_scale
	if blast > 0.0:
		# Knocked over with weight; only right next to it do his feet leave the ground.
		rd.push_all((d * (1.6 + 3.6 * blast) + Vector3.UP * (0.5 + 5.0 * maxf(0.0, blast - 0.45))) * k)
	else:
		if not lying:
			rd.give = 0.1 if region == "head" else _rng.randf_range(0.25, 0.5)
			# The knees go, one a little before the other.
			var fwd := -xf.basis.z.normalized()
			var first := _rng.randf_range(0.5, 1.1) if _last_pose == "stand" else 0.0
			rd.impulse(Ragdoll.KN_L, fwd * first * k)
			rd.impulse(Ragdoll.KN_R, fwd * ((1.6 - first) if first > 0.0 else 0.0) * k)
			rd.impulse(Ragdoll.CHEST, xf.basis.x.normalized() * _rng.randf_range(-0.35, 0.35) * k)
		match region:
			"none":
				pass  # he just collapses where he is
			"head":
				rd.impulse(Ragdoll.HEAD, d * 1.5 * k)
			"leg_l", "leg_r":
				rd.impulse(Ragdoll.KN_L if region == "leg_l" else Ragdoll.KN_R, d * 1.6 * k)
			"arm_l", "arm_r":
				rd.impulse(Ragdoll.SH_L if region == "arm_l" else Ragdoll.SH_R, d * 1.3 * k)
			_:
				rd.impulse(Ragdoll.CHEST, d * 1.1 * k)
	if gun_mi != null and gun_mi.visible:
		_rd_gun = 0.06 if region == "head" or blast > 0.0 else _rng.randf_range(0.08, 0.24)
		_rd_grip = _hand_xf().affine_inverse() * (xf * gun_mi.transform)
	else:
		_rd_gun = -1.0
	if _prop != null:
		_prop.visible = false
	if dead:
		rd.min_time = 2.2  # the head and hands are still settling
		set_physics_process(true)


## Solid things in the way of a falling joint or weapon: [] or [where it stops, the face it met].
func _blocked(from: Vector3, to: Vector3, r: float) -> Array:
	if not is_inside_tree():
		return []
	var way := to - from
	var space := get_world_3d().direct_space_state
	if space == null:
		return []
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to + way.normalized() * r, 1))
	if hit.is_empty() or (hit["normal"] as Vector3).length() < 0.5:
		return []
	return [hit["position"] + hit["normal"] * r, hit["normal"]]


func _rest_glob() -> Array:
	var out := []
	for i in range(NMAIN):
		var par: int = _parent[i]
		var off: Vector3 = _rest[i] if i != PELVIS else Vector3(0.0, STAND_HIP, 0.0)
		out.append(Transform3D(Basis(), off if par < 0 else (out[par] as Transform3D).origin + off))
	return out


## The right hand as the physics have it, in the world.
func _hand_xf() -> Transform3D:
	var g := Quaternion()
	var i := HA_R
	while i >= 0:
		g = (_rd_q[i] as Quaternion) * g
		i = _parent[i]
	return Transform3D(global_transform.basis.orthonormalized() * Basis(g), rd.p[Ragdoll.HA_R])


## The man is dragged or rises: blend from the ragdoll back to animation.
func recover_from_fall() -> void:
	if rd != null and not _rd_dead:
		_rd_recover = 0.0


func is_ragdoll() -> bool:
	return rd != null and _rd_w > 0.0


## Where the flash comes out: the muzzle of the weapon he holds (Vector3.INF if none).
func muzzle_world() -> Vector3:
	if gun_mi == null or not gun_mi.visible or not gun_mi.is_inside_tree():
		return Vector3.INF
	return gun_mi.global_transform * Vector3(0.0, 0.0, -float(gun_def.get("muzzle", 0.75)))


func head_world() -> Vector3:
	if _glob.size() > HEAD and _glob[HEAD] != null:
		return global_transform * (_glob[HEAD] as Transform3D).origin
	return global_position + Vector3(0, 1.6, 0)


## The weapon leaves his hands and falls by itself. A wounded man picks it up again when he rises.
func _drop_gun(vel := Vector3.ZERO) -> void:
	gun_mi.visible = false
	if _rd_dead:
		_gun_vis = false
	if _headless or not is_inside_tree():
		return
	var world: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	var g := DroppedGun.new()
	g.name = "DroppedWeapon"
	g.mesh = gun_mi.mesh
	g.material_override = gun_mi.material_override
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(g)
	if g.material_override != null:
		g.set_instance_shader_parameter("dark", 0.15)
	g.start(global_transform * gun_mi.transform, gun_def, vel, _height_scale, height_fn, _blocked, sound)
	if not _rd_dead:
		if is_instance_valid(_lying_gun):
			_lying_gun.queue_free()
		_lying_gun = g


# ---------------------------------------------------------------- per frame

func animate(delta: float, p: Dictionary) -> void:
	if _between and not top_level:
		transform = _home  # the drawn place trails the real one, see _process
	_walks = p.has("gait")
	_t += delta
	_acc_dt += delta
	_frame += 1
	var every := _choose_lod()
	if rd != null and _rd_w > 0.0:
		every = 1
	if every > 1 and (_frame + _seed) % every != 0:
		_between = false
		return
	var dt := _acc_dt
	_acc_dt = 0.0
	if rd != null and _rd_w > 0.0:
		_step_ragdoll(dt)
		if _rd_w >= 1.0:
			_keep_picture()
			return
	_pose(p, dt)
	_blend(dt, p)
	_finish(dt, p, false)
	_keep_picture()


# The battle runs at 30 steps a second. Close to the camera the body is drawn between the last two
# of them, so that it moves at the full frame rate of the screen.
const BETWEEN_DIST := 40.0
var _between := false
var _headless := DisplayServer.get_name() == "headless"
var _walks := false
var _pic_q: Array = []      # the last two poses
var _pic_pel := [Vector3.ZERO, Vector3.ZERO]
var _pic_xf := [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _pic_gun := [Transform3D.IDENTITY, Transform3D.IDENTITY]


func _keep_picture() -> void:
	if lod != 0 or not is_inside_tree() or _cam == null or global_position.distance_to(_cam_pos) > BETWEEN_DIST or _headless:
		_between = false
		return
	var now: Array = []
	now.resize(NMAIN)
	for i in range(NMAIN):
		now[i] = _drawn[i]
	var xf := global_transform
	var pel: Vector3 = skel.get_bone_pose_position(PELVIS)
	var gun_now: Transform3D = gun_mi.transform if gun_mi != null else Transform3D.IDENTITY
	if not _between or xf.origin.distance_to((_pic_xf[1] as Transform3D).origin) > 0.6:
		_pic_q = [now, now]
		_pic_pel = [pel, pel]
		_pic_xf = [xf, xf]
		_pic_gun = [gun_now, gun_now]
		_between = true
		return
	_pic_q = [_pic_q[1], now]
	_pic_pel = [_pic_pel[1], pel]
	_pic_xf = [_pic_xf[1], xf]
	_pic_gun = [_pic_gun[1], gun_now]


func _process(_delta: float) -> void:
	if not _between:
		return
	var f := Engine.get_physics_interpolation_fraction()
	var a: Array = _pic_q[0]
	var b: Array = _pic_q[1]
	for i in range(NMAIN):
		skel.set_bone_pose_rotation(i, (a[i] as Quaternion).slerp(b[i], f))
	skel.set_bone_pose_position(PELVIS, (_pic_pel[0] as Vector3).lerp(_pic_pel[1], f))
	global_transform = (_pic_xf[0] as Transform3D).interpolate_with(_pic_xf[1], f)
	if gun_mi != null and gun_mi.visible:
		gun_mi.transform = (_pic_gun[0] as Transform3D).interpolate_with(_pic_gun[1], f)


## Picks the mesh detail and how often to animate, by distance to the camera.
func _choose_lod() -> int:
	var f := Engine.get_physics_frames()
	if f != _cam_frame:
		_cam_frame = f
		_cam = get_viewport().get_camera_3d() if is_inside_tree() else null
		if _cam != null:
			_cam_pos = _cam.global_position
	if _cam == null:
		return 4
	var pos := global_position
	var d := pos.distance_to(_cam_pos)
	var want := lod
	# Low soldier detail: the simpler bodies take over sooner.
	if _lod_k != 1.0:
		d /= _lod_k
	if d < LOD_NEAR - 1.0:
		want = 0
	elif d > LOD_NEAR + 1.0 and d < LOD_MID - 2.0:
		want = 1
	elif d > LOD_MID + 2.0:
		want = 2
	if want != lod:
		lod = want
		for i in range(3):
			meshes[i].visible = i == lod
	var on_screen := _cam.is_position_in_frustum(pos + Vector3(0, 0.9, 0))
	if not on_screen and d > 4.0:
		return 8
	if lod == 0:
		return 1
	if lod == 1:
		return 1 if d < 75.0 and _walks or d <= 30.0 else 2
	return 4


## The dead keep falling on their own (the soldier no longer animates them).
func _physics_process(delta: float) -> void:
	if rd == null or not _rd_dead:
		set_physics_process(false)
		return
	_choose_lod()
	_step_ragdoll(delta)
	_keep_picture()
	if rd.frozen:
		# At rest: write him down once and for all.
		_between = false
		_write_ragdoll()
		set_physics_process(false)


func _step_ragdoll(dt: float) -> void:
	var fresh: bool = rd.landed < 0.0
	if _rd_recover > 0.0 or _rd_dead:
		rd.step(dt)
	if fresh and rd.landed >= 0.0:
		if on_landed.is_valid():
			on_landed.call(rd.p[Ragdoll.PELVIS])
		if not _fallen_sound:
			_fallen_sound = true
			if sound != null:
				sound.foley("bodyfall", rd.p[Ragdoll.PELVIS], -4.0)
	if not _rd_dead:
		var before := _rd_recover
		_rd_recover -= dt
		if _rd_recover <= 0.0:
			if before > 0.0:
				# The soldier moves to where his body lies, and turns the way it lies.
				var head: Vector3 = rd.p[Ragdoll.HEAD] - rd.p[Ragdoll.PELVIS]
				head.y = 0.0
				var right: Vector3 = rd.p[Ragdoll.HIP_R] - rd.p[Ragdoll.HIP_L]
				var up: bool = right.cross(rd.p[Ragdoll.CHEST] - rd.p[Ragdoll.PELVIS]).y > 0.0
				top_level = false
				transform = _home
				_between = false
				if on_settled.is_valid():
					on_settled.call(rd.p[Ragdoll.PELVIS], head.normalized(), up)
			_rd_w = maxf(0.0, _rd_w - dt / 0.9)
			if _rd_w <= 0.0:
				rd = null
				return
	_from_ragdoll()
	if _rd_w >= 1.0:
		_write_ragdoll()
		if _rd_gun >= 0.0:
			_rd_gun -= dt
			var gx := _hand_xf() * _rd_grip
			gun_mi.transform = global_transform.affine_inverse() * gx
			if _rd_gun < 0.0:
				_drop_gun(rd.velocity(Ragdoll.HA_R) * 0.6)


func _write_ragdoll() -> void:
	_drawn = _rd_q.duplicate()
	for i in range(NMAIN):
		skel.set_bone_pose_rotation(i, _rd_q[i])
	skel.set_bone_pose_position(PELVIS, _rd_pelvis)


# ---------------------------------------------------------------- the pose

func _ps(i: int, x: float, y := 0.0, z := 0.0) -> void:
	_tgt[i] = Vector3(x, y, z)


func _pa(i: int, x: float, y := 0.0, z := 0.0) -> void:
	_tgt[i] += Vector3(x, y, z)


## Fills the target pose from what the soldier is doing.
func _pose(p: Dictionary, dt: float) -> void:
	for i in range(NB):
		_tgt[i] = Vector3.ZERO
	_throw_t = -1.0
	var pose: String = p.get("pose", "stand")
	var g: String = p.get("gun", "carry")
	var moving: bool = p.get("moving", false)
	var speed: float = p.get("speed", 0.0)
	var supp: float = p.get("suppression", 0.0)
	var morale: float = p.get("morale", 80.0)
	var wound: String = p.get("wound", "")
	var reload_t: float = p.get("reload_t", -1.0)
	_prev_speed_s = _speed_s
	_speed_s = lerpf(_speed_s, speed if moving else 0.0, 1.0 - exp(-dt * 6.5))
	# Critically damped inertia springs for acceleration/braking pitch and turn banking
	var cfg_anim := _shared_anim_cfg if _shared_anim_cfg != null else SoldierAnimConfig.default_config()
	var safe_dt := clampf(dt, 0.001, cfg_anim.max_delta_clamp)
	var accel := (_speed_s - _prev_speed_s) / safe_dt
	var cur_yaw := global_rotation.y if is_inside_tree() else rotation.y
	var dyaw := wrapf(cur_yaw - _prev_yaw, -PI, PI)
	_prev_yaw = cur_yaw
	var yaw_rate := clampf(dyaw / safe_dt, -4.5, 4.5)
	var tgt_accel_lean := clampf(-accel * cfg_anim.accel_lean_gain, -0.22, 0.16)
	var tgt_bank_lean := clampf(yaw_rate * clampf(_speed_s / 3.0, 0.0, 1.0) * cfg_anim.bank_lean_gain, -0.18, 0.18)
	var w_lean := cfg_anim.lean_spring_omega
	var e_l := exp(-w_lean * safe_dt)
	var da := _accel_lean - tgt_accel_lean
	_accel_lean = tgt_accel_lean + (da + (_accel_lean_v + w_lean * da) * safe_dt) * e_l
	_accel_lean_v = (_accel_lean_v - w_lean * (_accel_lean_v + w_lean * da) * safe_dt) * e_l
	var db := _bank_lean - tgt_bank_lean
	_bank_lean = tgt_bank_lean + (db + (_bank_lean_v + w_lean * db) * safe_dt) * e_l
	_bank_lean_v = (_bank_lean_v - w_lean * (_bank_lean_v + w_lean * db) * safe_dt) * e_l
	# Turn-in-place anticipation when pivoting stationary
	if not moving and absf(yaw_rate) > deg_to_rad(cfg_anim.turn_in_place_threshold_deg):
		_turn_step_t = minf(1.0, _turn_step_t + safe_dt * 3.8)
		_turn_dir = signf(yaw_rate)
	else:
		_turn_step_t = maxf(0.0, _turn_step_t - safe_dt * 4.5)
	if pose != _last_pose:
		_transition = 0.0
		if (pose == "prone" or pose == "crawl") and _last_pose in ["stand", "crouch"] and fx != null and lod < 2:
			_dust_cool = 0.6  # throwing himself down raises dust
		_last_pose = pose
	_transition += dt
	if _dust_cool > 0.0:
		_dust_cool -= dt
		if _dust_cool <= 0.0 and fx != null:
			fx.dust_puff(global_transform * Vector3(0, 0.1, -0.5), 0.8)
			add_dust(0.08)
	_pelvis_tgt = Vector3(0.0, STAND_HIP, 0.0)
	_gun_mode = g
	_ik_arms = [false, false]
	_grip = [0.25, 0.25]
	var fear := clampf((supp - 25.0) / 60.0, 0.0, 1.0)
	var low_morale := clampf((40.0 - morale) / 40.0, 0.0, 1.0)
	# --- base body
	match pose:
		"crouch":
			_pelvis_tgt = Vector3(0.0, 0.62, 0.05)
			_ps(PELVIS, -0.35)
			_ps(SPINE, -0.15)
			_ps(CHEST, -0.05)
			_ps(TH_L, 1.35, 0.0, -0.08)
			_ps(SH_L, -1.9)
			_ps(FT_L, 0.5)
			_ps(TH_R, 0.55, 0.0, 0.1)
			_ps(SH_R, -1.95)
			_ps(FT_R, 1.0)
			_ps(NECK, 0.2)
			_ps(HEAD, 0.3)
		"kneel":
			_pelvis_tgt = Vector3(0.0, 0.52, 0.12)
			_ps(PELVIS, -0.12)
			_ps(TH_L, 1.55, 0.0, -0.1)
			_ps(SH_L, -1.6)
			_ps(FT_L, 0.1)
			_ps(TH_R, -0.15, 0.0, 0.05)
			_ps(SH_R, -1.5)
			_ps(FT_R, 1.3)
			_ps(NECK, 0.1)
			_ps(HEAD, 0.1)
		"prone", "crawl":
			_pelvis_tgt = Vector3(0.0, 0.14, 0.15)
			_ps(PELVIS, -PI / 2.0)
			_ps(SPINE, 0.18)
			_ps(CHEST, 0.18)
			_ps(NECK, 0.55)
			_ps(HEAD, 0.5)
			_ps(TH_L, 0.05, 0.0, -0.22)
			_ps(TH_R, -0.02, 0.0, 0.18)
			_ps(SH_L, -0.15)
			_ps(SH_R, -0.25)
			_ps(FT_L, -0.9)
			_ps(FT_R, -0.9)
			_ps(UA_L, 2.5, 0.0, -0.4)
			_ps(FA_L, 1.2)
			_ps(UA_R, 2.4, 0.0, 0.4)
			_ps(FA_R, 1.3)
		"down":
			# On his back, hurt
			_pelvis_tgt = Vector3(0.0, 0.12, -0.15)
			_ps(PELVIS, PI / 2.0)
			_ps(SPINE, -0.15)
			_ps(CHEST, -0.1)
			_ps(NECK, -0.3)
			_ps(HEAD, 0.25 + sin(_t * 0.7) * 0.1, sin(_t * 0.5) * 0.3)
			_ps(TH_L, 0.5, 0.0, -0.1)
			_ps(SH_L, -0.9)
			_ps(TH_R, 0.1, 0.0, 0.12)
			_ps(SH_R, -0.2)
			_ps(UA_L, 0.3, 0.0, -0.5)
			_ps(FA_L, 0.4)
			_ps(UA_R, 0.6, 0.0, 0.3)
			_ps(FA_R, 1.6)
			g = "none"
		"carried":
			# Face down over the other man's shoulders, limp.
			_pelvis_tgt = Vector3(0.0, 0.2, 0.1)
			_ps(PELVIS, -PI / 2.0)
			_ps(SPINE, -0.4)
			_ps(CHEST, -0.35)
			_ps(NECK, -0.4)
			_ps(HEAD, -0.3, sin(_t * 5.0) * 0.08)
			_ps(UA_L, 1.7 + sin(_t * 5.0) * 0.1, 0.0, -0.1)
			_ps(UA_R, 1.8 + sin(_t * 5.0 + 1.0) * 0.1, 0.0, 0.1)
			_ps(FA_L, 0.25)
			_ps(FA_R, 0.35)
			_ps(TH_L, 0.75)
			_ps(TH_R, 0.9)
			_ps(SH_L, -0.45)
			_ps(SH_R, -0.6)
			g = "none"
		"dragged":
			_pelvis_tgt = Vector3(0.0, 0.12, -0.15)
			_ps(PELVIS, PI / 2.0)
			_ps(NECK, -0.2)
			_ps(HEAD, -0.2)
			_ps(UA_L, 2.6, 0.0, -0.2)
			_ps(UA_R, 2.6, 0.0, 0.2)
			_ps(FA_L, 0.3)
			_ps(FA_R, 0.3)
			_ps(TH_L, 0.15)
			_ps(TH_R, 0.05)
			_ps(SH_L, -0.3)
			g = "none"
		"surrender":
			_ps(UA_L, PI - 0.25, 0.0, -0.3)
			_ps(FA_L, 0.5)
			_ps(UA_R, PI - 0.25, 0.0, 0.3)
			_ps(FA_R, 0.5)
			_ps(NECK, -0.25)
			_ps(HEAD, -0.15)
			_ps(CHEST, -0.1)
			g = "none"
		"drag":
			# Walking backwards, bent over, pulling a man by the collar
			_pelvis_tgt = Vector3(0.0, 0.72, 0.1)
			_ps(PELVIS, -0.55)
			_ps(SPINE, -0.3)
			_ps(CHEST, -0.15)
			_ps(NECK, 0.35)
			_ps(HEAD, 0.35)
			_ps(TH_L, 1.0)
			_ps(SH_L, -1.3)
			_ps(TH_R, 0.7)
			_ps(SH_R, -1.2)
			g = "slung"
			_ik_arms = [true, true]
			_hand_tgt = [Vector3(-0.15, 0.38, -0.65), Vector3(0.15, 0.38, -0.65)]
			_grip = [1.3, 1.3]
		"treat":
			_pelvis_tgt = Vector3(0.0, 0.52, 0.12)
			_ps(PELVIS, -0.35)
			_ps(SPINE, -0.25)
			_ps(CHEST, -0.15)
			_ps(NECK, 0.2)
			_ps(HEAD, -0.2)
			_ps(TH_L, 1.55, 0.0, -0.1)
			_ps(SH_L, -1.6)
			_ps(TH_R, -0.15, 0.0, 0.05)
			_ps(SH_R, -1.5)
			_ps(FT_R, 1.3)
			g = "slung"
			# Winding a bandage: the hands circle round the wound
			var a := _t * 4.0
			_ik_arms = [true, true]
			_hand_tgt = [Vector3(-0.05 + cos(a) * 0.07, 0.22 + sin(a) * 0.05, -0.55),
				Vector3(0.08 - cos(a) * 0.07, 0.24 - sin(a) * 0.05, -0.5)]
			_grip = [0.9, 0.9]
	if pose == "stand" or pose == "throw":
		_ps(TH_L, 0.0, 0.0, -0.04)
		_ps(TH_R, 0.0, 0.0, 0.04)
		# Idle: weight shifts from foot to foot, breathing
		if not moving:
			var shift := sin(_t * 0.4 + float(_seed % 7))
			_pelvis_tgt.x = shift * 0.025
			_pa(PELVIS, 0.0, 0.0, -shift * 0.04)
			_pa(TH_L, 0.0, 0.0, shift * 0.04)
			_pa(TH_R, 0.0, 0.0, shift * 0.04)
			_pa(SH_L if shift > 0.0 else SH_R, -absf(shift) * 0.15)
			_pa(TH_L if shift > 0.0 else TH_R, absf(shift) * 0.08)
	_pa(CHEST, sin(_t * 1.6) * 0.018)  # breathing
	# --- fear and morale show in the body
	if pose in ["stand", "crouch", "kneel"]:
		var hunch := maxf(fear, low_morale * 0.7)
		_pa(SPINE, -0.2 * hunch)
		_pa(CHEST, -0.15 * hunch)
		_pa(NECK, -0.25 * hunch)
		_pelvis_tgt.y -= 0.05 * hunch
	if moving or _speed_s > 0.08:
		_gait(pose, p, dt)
	elif _turn_step_t > 0.02 and pose in ["stand", "crouch"]:
		# Subtle turn-in-place anticipation: head/chest lead, hips & feet take a small pivot step
		var k_turn := sin(_turn_step_t * PI)
		_pa(HEAD, 0.0, _turn_dir * 0.22 * k_turn)
		_pa(CHEST, 0.0, _turn_dir * 0.16 * k_turn)
		_pa(TH_L, 0.16 * k_turn)
		_pa(SH_L, -0.32 * k_turn)
		_pa(TH_R, -0.10 * k_turn)
		_pa(SH_R, -0.18 * k_turn)
		_pelvis_tgt.y -= 0.015 * k_turn
	# --- head: looking around, more nervously with low morale
	_look_timer -= dt
	if _look_timer <= 0.0:
		var nervous := maxf(low_morale, fear * 0.6)
		_look_timer = _rng.randf_range(0.6, 1.5) if nervous > 0.4 else _rng.randf_range(2.0, 5.0)
		_look_tgt = _rng.randf_range(-0.7, 0.7) * (0.5 + nervous)
		if g == "aim":
			_look_tgt *= 0.1
	_look_yaw = lerpf(_look_yaw, _look_tgt, 1.0 - exp(-dt * 6.0))
	if pose in ["stand", "crouch", "kneel", "prone", "crawl"]:
		_pa(NECK, 0.0, _look_yaw * 0.4)
		_pa(HEAD, 0.0, _look_yaw * 0.6)
	# --- weapon handling
	_weapon_pose(pose, g, p, dt, reload_t, fear, low_morale)
	# --- grenade
	if pose == "throw":
		_throw_pose(float(p.get("throw_t", 0.0)), false)
	elif p.get("throw_prone", false):
		_throw_pose(float(p.get("throw_t", 0.0)), true)
	# --- panic: hands to the helmet, or arms flailing as he runs
	if p.get("panic", false) and pose == "stand":
		_gun_mode = "slung"
		_ik_arms = [true, true]
		_hand_tgt = [Vector3(-0.1, 1.82, -0.05), Vector3(0.1, 1.82, -0.05)]
		_grip = [1.0, 1.0]
		_pa(NECK, -0.3)
		_pa(SPINE, -0.2)
	# --- an officer waves his men on
	if p.get("officer", false) and moving and g != "aim" and pose != "drag":
		_signal_cool -= dt
		if _signal_cool <= 0.0 and _signal_t < 0.0:
			_signal_t = 0.0
			_signal_cool = _rng.randf_range(5.0, 9.0)
	if _signal_t >= 0.0:
		_signal_t += dt
		var k := sin(clampf(_signal_t / 1.4, 0.0, 1.0) * PI)
		_tgt[UA_L] = _tgt[UA_L].lerp(Vector3(2.6 + sin(_signal_t * 9.0) * 0.25, 0.0, -0.3), k)
		_tgt[FA_L] = _tgt[FA_L].lerp(Vector3(0.4, 0.0, 0.0), k)
		_ik_arms[0] = _ik_arms[0] and k < 0.1
		_pa(NECK, 0.0, 0.5 * k)
		_pa(HEAD, 0.0, 0.4 * k)
		if k > 0.2:
			_shout = maxf(_shout, 0.3)
		if _signal_t > 1.4:
			_signal_t = -1.0
	# --- wounded: a limp, or clutching the hit arm
	if wound != "" and pose != "down":
		match wound:
			"leg_l", "leg_r":
				if moving:
					var bad: int = TH_L if wound == "leg_l" else TH_R
					_pa(bad, -0.1)
					_pa(SPINE, -0.1)
			"arm_l":
				if not _ik_arms[0]:
					_ps(UA_L, 0.6, 0.0, 0.35)
					_ps(FA_L, 1.6)
			"arm_r":
				if g != "aim":
					_ps(UA_R, 0.6, 0.0, -0.35)
					_ps(FA_R, 1.6)
	if pose == "down":
		_down_pose(p, wound)
	# --- being hit: a jolt by region
	if _hit_t > 0.0:
		_hit_t -= dt
		var k2 := sin(clampf(_hit_t / 0.55, 0.0, 1.0) * PI) * 1.0
		var back := clampf(_hit_dir.z, -1.0, 1.0)
		match _hit_region:
			"leg_l":
				_pa(TH_L, -0.2 * k2)
				_pa(SH_L, -0.6 * k2)
				_pelvis_tgt.y -= 0.12 * k2
				_pa(PELVIS, 0.0, 0.0, 0.15 * k2)
			"leg_r":
				_pa(TH_R, -0.2 * k2)
				_pa(SH_R, -0.6 * k2)
				_pelvis_tgt.y -= 0.12 * k2
				_pa(PELVIS, 0.0, 0.0, -0.15 * k2)
			"arm_l":
				_pa(UA_L, -0.6 * k2, 0.0, -0.4 * k2)
				_pa(CHEST, 0.0, 0.3 * k2)
			"arm_r":
				_pa(UA_R, -0.6 * k2, 0.0, 0.4 * k2)
				_pa(CHEST, 0.0, -0.3 * k2)
			_:
				_pa(SPINE, 0.35 * k2 * back)
				_pa(CHEST, 0.25 * k2 * back)
				_pa(NECK, -0.3 * k2)
				_pelvis_tgt.z += 0.08 * k2 * back
	# --- face: shouting, pain, effort
	_shout = maxf(0.0, _shout - dt)
	var mouth := 0.0
	if _shout > 0.0:
		mouth = 0.45 + 0.15 * sin(_t * 17.0)
	if pose == "down":
		mouth = maxf(mouth, 0.25 + 0.2 * maxf(0.0, sin(_t * 1.3)))
	if g == "aim" and String(gun_def.get("type", "")) == "mg" and _recoil > 0.3:
		mouth = maxf(mouth, 0.15)
	_jaw = maxf(mouth, _jaw - dt * 1.5)
	_ps(JAW, -_jaw * 0.35)
	# Fingers: a grip on the weapon, or relaxed
	if g in ["aim", "carry", "low"] and pose not in ["down", "surrender", "dragged", "carried"]:
		_grip = [maxf(_grip[0], 1.15), maxf(_grip[1], 1.2)]


## Biomechanical 4-phase leg cycle (heel-strike -> cushioned mid-stance -> toe-off -> high knee swing).
## Returns Vector3(thigh_x, shin_x, foot_x) for cycle phase u in [0, 1).
func _leg_gait_angles(u: float, run_w: float, sprint_w: float) -> Vector3:
	var stride_amp := lerpf(0.36, 0.72, run_w) + 0.18 * sprint_w
	var knee_swing := lerpf(0.68, 1.38, run_w) + 0.28 * sprint_w
	var stance_len := lerpf(0.56, 0.40, run_w)  # shorter ground contact at higher speed
	var thigh_x := 0.0
	var shin_x := -0.06
	var foot_x := 0.0
	if u < stance_len:
		# Stance phase: foot planted from front (+stride_amp) sweeping cleanly back (-stride_amp)
		var t := u / stance_len
		var smooth_t := t * t * (3.0 - 2.0 * t)
		thigh_x = lerpf(stride_amp * 0.92, -stride_amp * 0.85, smooth_t)
		# Weight acceptance knee cushion early in stance, then extension at push-off
		var impact := sin(clampf(t / 0.55, 0.0, 1.0) * PI)
		shin_x = -(0.08 + (0.14 + 0.16 * run_w) * impact)
		# Heel strike (+0.18) -> flat sole (0.0) -> toe-off push (-0.32)
		if t < 0.22:
			foot_x = lerpf(0.20, 0.0, t / 0.22)
		elif t < 0.72:
			foot_x = 0.0
		else:
			foot_x = lerpf(0.0, -0.34 - 0.16 * run_w, (t - 0.72) / 0.28)
	else:
		# Swing phase: knee bends deeply to clear ground, thigh drives forward, shin extends for landing
		var t2 := (u - stance_len) / (1.0 - stance_len)
		var smooth_t2 := t2 * t2 * (3.0 - 2.0 * t2)
		thigh_x = lerpf(-stride_amp * 0.85, stride_amp * 0.92, smooth_t2)
		# Peak knee flexion around t2 = 0.42 so heel kicks back naturally instead of stiff pendulum
		var fold := sin(pow(t2, 0.78) * PI)
		shin_x = -0.08 - knee_swing * fold
		foot_x = lerpf(-0.28, 0.18, smooth_t2)
	return Vector3(thigh_x, shin_x, foot_x)


func _gait(pose: String, p: Dictionary, dt: float) -> void:
	var cfg := _shared_anim_cfg if _shared_anim_cfg != null else SoldierAnimConfig.default_config()
	var s := maxf(_speed_s, 0.12)
	var backwards := pose == "drag"
	# Speed-matched stride calculation (eliminates foot-sliding across walk / jog / sprint)
	var run_w := smoothstep(cfg.walk_ref_speed * 0.85, cfg.run_ref_speed, s)
	var sprint_w := smoothstep(cfg.run_ref_speed, cfg.sprint_ref_speed, s)
	var stride_m := lerpf(0.84, 1.56, run_w) * (1.0 + 0.18 * sprint_w) * (_height_scale / TACTICAL_SCALE)
	var cycles_per_sec := (s / maxf(0.45, stride_m)) * _stride_jitter
	var base_cps := lerpf(0.85, 1.65, run_w) + 0.35 * sprint_w
	var speed_ratio := clampf(cycles_per_sec / maxf(0.2, base_cps), cfg.stride_speed_clamp_min, cfg.stride_speed_clamp_max)
	var freq := base_cps * speed_ratio
	if pose == "crouch":
		freq = clampf(s / maxf(0.4, 0.62 * (_height_scale / TACTICAL_SCALE)), 0.65, 1.65)
	elif pose in ["prone", "crawl", "down"]:
		freq = clampf(0.6 + 0.55 * s, 0.55, 1.5)
	if use_clips:
		var cf := _clip_cadence(pose, s, p)
		if cf > 0.0:
			freq = cf
	var prev := _phase
	if use_clips and p.has("gait"):
		# The soldier has already moved by this step: show that very moment of it.
		_phase += wrapf(float(p["gait"][3]) * TAU - _phase, -PI, PI)
	else:
		_phase += dt * freq * TAU * (-1.0 if backwards else 1.0)
	# Footsteps right at each heel-strike (twice per full cycle)
	var a0 := int(floor(prev / PI))
	var a1 := int(floor(_phase / PI))
	if a0 != a1 and pose in ["stand", "crouch", "drag", "throw"]:
		_footstep(s)
	var c := sin(_phase)
	var c2 := sin(_phase + PI)
	var cl := cos(_phase)
	var move_fade := smoothstep(0.08, 0.45, s)
	match pose:
		"stand", "throw":
			var u_l := fposmod(_phase / TAU, 1.0)
			var u_r := fposmod(u_l + 0.5, 1.0)
			var leg_l := _leg_gait_angles(u_l, run_w, sprint_w) * move_fade
			var leg_r := _leg_gait_angles(u_r, run_w, sprint_w) * move_fade
			_pa(TH_L, leg_l.x)
			_pa(SH_L, leg_l.y)
			_pa(FT_L, leg_l.z)
			_pa(TH_R, leg_r.x)
			_pa(SH_R, leg_r.y)
			_pa(FT_R, leg_r.z)
			# Natural pelvis yaw + lateral hip drop + double-frequency vertical bounce
			var pel_yaw := c * (0.075 + 0.055 * run_w) * move_fade
			var pel_roll := -cl * (0.032 + 0.025 * run_w) * move_fade
			var fwd_lean := -(0.06 + 0.16 * run_w + 0.10 * sprint_w) * move_fade
			_pa(PELVIS, fwd_lean * 0.55, pel_yaw, pel_roll + _bank_lean * 0.35)
			# Upper torso counter-twist + acceleration/braking pitch + turn bank
			_pa(SPINE, fwd_lean * 0.45 + _accel_lean * 0.65, -pel_yaw * 0.65, _bank_lean * 0.45)
			_pa(CHEST, _accel_lean * 0.45, -pel_yaw * 0.85, _bank_lean * 0.35)
			# Keep head level looking ahead even while torso leans into sprint
			_pa(NECK, -fwd_lean * 0.55 - _accel_lean * 0.5, 0.0, -_bank_lean * 0.35)
			var bob := (-0.022 - 0.042 * run_w - 0.018 * sprint_w + absf(sin(_phase)) * (0.032 + 0.036 * run_w)) * cfg.pelvis_bob_scale * move_fade
			_pelvis_tgt.y += bob
			_pelvis_tgt.x += c * (0.016 - 0.004 * run_w) * move_fade
			if not _arms_busy():
				var arm_amp := (0.38 + 0.48 * run_w + 0.22 * sprint_w) * move_fade
				_pa(UA_L, c2 * arm_amp)
				_pa(UA_R, c * arm_amp)
				_pa(FA_L, (0.32 + 0.95 * run_w + 0.25 * sprint_w) * move_fade)
				_pa(FA_R, (0.32 + 0.95 * run_w + 0.25 * sprint_w) * move_fade)
		"crouch", "drag":
			var dir := -1.0 if backwards else 1.0
			_pa(TH_L, c * 0.38 * dir * move_fade)
			_pa(TH_R, c2 * 0.38 * dir * move_fade)
			_pa(SH_L, maxf(0.0, c) * 0.42 * move_fade)
			_pa(SH_R, maxf(0.0, c2) * 0.42 * move_fade)
			_pelvis_tgt.y += absf(cl) * 0.028 * cfg.pelvis_bob_scale * move_fade
			_pa(PELVIS, _accel_lean * 0.35, c * 0.07 * move_fade, _bank_lean * 0.35)
			_pa(CHEST, 0.0, -c * 0.08 * move_fade, _bank_lean * 0.25)
		"prone", "crawl":
			# Elbows and knees: the leopard crawl
			_pa(TH_L, 0.0, 0.0, -maxf(0.0, c) * 0.5)
			_pa(SH_L, -maxf(0.0, c) * 1.2)
			_pa(TH_R, 0.0, 0.0, maxf(0.0, c2) * 0.5)
			_pa(SH_R, -maxf(0.0, c2) * 1.2)
			_pa(UA_L, c2 * 0.3)
			_pa(UA_R, c * 0.3)
			_pa(FA_L, 0.3 * maxf(0.0, c))
			_pa(FA_R, 0.3 * maxf(0.0, c2))
			_pa(PELVIS, 0.0, 0.0, c * 0.08)
			_pa(CHEST, 0.0, -c * 0.1)
			if _gun_mode == "aim":
				_gun_mode = "prone_carry"
		"down":
			# Dragging himself along on his back with the elbows and heels
			_pa(TH_L, maxf(0.0, c) * 0.5)
			_pa(SH_L, -maxf(0.0, c) * 1.0)
			_pa(TH_R, maxf(0.0, c2) * 0.4)
			_pa(SH_R, -maxf(0.0, c2) * 0.9)
			_pa(UA_L, 0.0, 0.0, -0.3 * maxf(0.0, c2))
			_pa(UA_R, 0.0, 0.0, 0.3 * maxf(0.0, c))
			_pa(CHEST, -0.1 * absf(c))


func _arms_busy() -> bool:
	return _ik_arms[0] or _ik_arms[1] or _gun_mode in ["aim", "carry", "low", "prone_carry"]


func _footstep(s: float) -> void:
	if sound == null or lod == 2:
		return
	_step_side = 1 - _step_side
	var vol := -12.0 + clampf(s, 0.5, 5.0) * 1.6
	var kind := "step_mud" if _wet > 0.4 or _mud > 0.5 else "step"
	sound.foley(kind, global_position, vol)
	if _rng.randf() < 0.3 + 0.1 * s:
		sound.foley("gear", global_position + Vector3(0, 1.0, 0), vol - 6.0)


func _down_pose(p: Dictionary, wound: String) -> void:
	# Hand pressed to the wound, the other one moving: writhing and calling for help.
	_ik_arms = [false, true]
	var spot := Vector3(0.05, 0.25, -0.45)  # belly, in the lying model frame
	match wound:
		"leg_l":
			spot = Vector3(-0.1, 0.18, 0.35)
		"leg_r":
			spot = Vector3(0.1, 0.18, 0.35)
		"arm_l":
			spot = Vector3(-0.25, 0.2, -0.7)
		"head":
			spot = Vector3(0.0, 0.25, -1.4)
	_hand_tgt[1] = spot + Vector3(sin(_t * 2.3) * 0.02, 0.0, cos(_t * 1.7) * 0.02)
	_grip = [0.6, 1.1]
	var writhe := sin(_t * 1.1) * 0.5 + sin(_t * 2.7) * 0.2
	_pa(TH_L, writhe * 0.3)
	_pa(SH_L, -absf(writhe) * 0.5)
	_pa(PELVIS, 0.0, writhe * 0.1, writhe * 0.08)
	if p.get("calling", false):
		_ps(UA_L, 2.2 + sin(_t * 6.0) * 0.3, 0.0, -0.3)
		_ps(FA_L, 0.3)
		_shout = maxf(_shout, 0.2)


## Where the weapon is and what the hands do with it.
func _weapon_pose(pose: String, g: String, p: Dictionary, dt: float, reload_t: float, fear: float, low_morale: float) -> void:
	var type := String(gun_def.get("type", "rifle"))
	_gun_mode = g
	if reload_t >= 0.0 and g != "none" and pose not in ["down", "surrender", "drag", "treat", "dragged", "carried"]:
		_gun_mode = "reload"
	if g == "aim":
		if pose in ["prone", "crawl"]:
			_gun_mode = "prone_aim"
		if pose in ["prone", "crawl"]:
			_pa(NECK, 0.05)
			_pa(HEAD, 0.05, 0.0, 0.15)
		else:
			_pa(NECK, -0.32, 0.05, 0.1)
			_pa(HEAD, -0.12, 0.08, 0.22)  # cheek down on the stock
		# Shaking hands with low morale or under fire
		_sway = Vector2(sin(_t * 9.0 + 1.0), sin(_t * 7.3)) * (0.004 + 0.02 * maxf(low_morale, fear * 0.6))
		if pose in ["stand", "crouch", "kneel"] and type != "pistol":
			# Lean into the weapon; turn the shoulders a little
			_pa(CHEST, 0.0, -0.2)
			_pa(SPINE, 0.0, -0.15)
			_pa(PELVIS, 0.0, 0.1)
	elif g == "carry" and pose in ["prone", "crawl"]:
		_gun_mode = "prone_carry"
	elif g == "carry" and pose == "crouch":
		_gun_mode = "low"
	if p.get("mg_deployed", false):
		_gun_mode = "prone_aim"
	if _gun_mode in ["aim", "carry", "low", "prone_aim", "prone_carry", "reload"]:
		_ik_arms = [true, true]
	if _gun_mode == "slung" or _gun_mode == "none":
		_ik_arms = [_ik_arms[0] and pose in ["drag", "treat"], _ik_arms[1] and pose in ["drag", "treat"]]
	# Recoil and the bolt
	_recoil = maxf(0.0, _recoil - dt * (9.0 if type in ["smg", "mg"] else 5.0))
	if _bolt > -1.0:
		_bolt += dt / 0.85
		if _bolt >= 1.0:
			_bolt = -1.0
			if sound != null and lod < 2:
				sound.foley("bolt", global_position + Vector3(0, 1.4, 0), -10.0)


func _throw_pose(t: float, prone: bool) -> void:
	_gun_mode = "slung"
	_ik_arms = [false, false]
	if not prone:
		_throw_t = t
		var chest_r := Vector3(0.1, 1.25, -0.25)
		if t < 0.25:
			# Take the grenade from the belt, pull the cord / arm it in front of the chest
			var k := t / 0.25
			_ik_arms = [true, true]
			var hold := Vector3(0.05, 1.22, -0.28)
			_hand_tgt = [hold + Vector3(-0.06, -0.12 * sin(k * PI), 0.02), Vector3(0.14, 0.98, -0.12).lerp(hold, minf(1.0, k * 2.0))]
			_pa(NECK, -0.35)
		else:
			var k2 := (t - 0.25) / 0.75
			var wind := clampf(k2 / 0.65, 0.0, 1.0)
			var rel := clampf((k2 - 0.65) / 0.35, 0.0, 1.0)
			# Weight goes back onto the rear foot, the throwing arm cocks behind the head,
			# then the body uncoils and the arm whips over the top.
			_pa(SPINE, 0.12 * wind - 0.3 * rel, 0.45 * wind - 0.95 * rel)
			_pa(CHEST, 0.1 * wind - 0.3 * rel, 0.3 * wind - 0.55 * rel)
			_pa(PELVIS, 0.0, 0.2 * wind - 0.4 * rel)
			_ik_arms = [false, true]
			var cocked := Vector3(0.3, 1.72, 0.28)
			var over := Vector3(0.12, 1.95, -0.35)
			var follow := Vector3(-0.05, 1.05, -0.55)
			var h := chest_r.lerp(cocked, smoothstep(0.0, 1.0, wind))
			if rel > 0.0:
				h = cocked.lerp(over, minf(1.0, rel * 2.0)).lerp(follow, maxf(0.0, rel * 2.0 - 1.0))
			_hand_tgt[1] = h
			_ps(UA_L, 1.5 - 0.6 * rel, 0.0, 0.25)  # the free arm points at the target
			_ps(FA_L, 0.25)
			_pa(TH_L, 0.35 - 0.2 * rel)
			_pa(SH_L, -0.1)
			_pa(TH_R, -0.3 + 0.55 * rel)
			_pa(SH_R, -0.25 * rel)
	else:
		# Lying down: roll a little onto the side and lob it
		_pa(PELVIS, 0.0, 0.0, -0.4 * t)
		_ps(UA_R, lerpf(1.0, 3.0, t * t), 0.0, 0.4)
		_ps(FA_R, lerpf(1.6, 0.4, t))
	_grip = [0.3, 1.3]


## Smooth towards the target pose with some weight: big moves take time.
func _blend(dt: float, p: Dictionary) -> void:
	var moving: bool = p.get("moving", false)
	var rate := 13.0 if moving else 9.0
	# Dropping to the ground is quick, getting up slower: realistic weight.
	if _last_pose in ["prone", "crawl"] and _transition < 0.6:
		rate = 7.0
	elif _last_pose in ["stand", "crouch"] and _transition < 0.5:
		rate = 6.0
	var k := 1.0 - exp(-dt * rate)
	var kp := 1.0 - exp(-dt * rate * 0.8)
	for i in range(NB):
		_cur[i] = _cur[i].lerp(_tgt[i], k)
	_pelvis_cur = _pelvis_cur.lerp(_pelvis_tgt, kp)


func _finish(dt: float, p: Dictionary, first: bool) -> void:
	for i in range(NB):
		_q[i] = Quaternion.from_euler(_cur[i])
	_ik_w = [1.0, 1.0]
	if not use_clips and _prop_kind != "":
		_show_prop({}, 0.0)
	if use_clips and not first and not _rd_dead:
		_clip_layer(dt, p)
	# Apply continuous additive micro-life, spring-damped hierarchical Look-At & locomotion lean
	# BEFORE _fk / _place_gun / _arm_ik so two-hand weapon IK and foot IK remain 100% locked.
	if _fluid_anim != null and not first and _rd_w < 0.05 and _act_whole.is_empty():
		var vel := Vector3(0.0, 0.0, -float(p.get("speed", 0.0)))
		var is_cr := String(p.get("pose", "stand")) in ["crouch", "kneel"]
		var add := _fluid_anim.tick_ingame_layer(dt, vel, _look_yaw, float(p.get("aim_pitch", 0.0)), is_cr, _cam_pos)
		_q[SPINE] = (_q[SPINE] as Quaternion) * Quaternion.from_euler(add["spine_euler"])
		_q[CHEST] = (_q[CHEST] as Quaternion) * Quaternion.from_euler(add["chest_euler"])
		_q[NECK] = (_q[NECK] as Quaternion) * Quaternion.from_euler(add["neck_euler"])
		_q[HEAD] = (_q[HEAD] as Quaternion) * Quaternion.from_euler(add["head_euler"])
		_q[UA_L] = (_q[UA_L] as Quaternion) * Quaternion(Vector3.RIGHT, float(add["shoulder_l_pitch"]))
		_q[UA_R] = (_q[UA_R] as Quaternion) * Quaternion(Vector3.RIGHT, float(add["shoulder_r_pitch"]))
	# Readable top-down combat reactions: hit_flinch & suppression_crouch
	if _rd_w < 0.05:
		if _hit_t > 0.0:
			var flinch := sin(clampf(_hit_t / 0.55, 0.0, 1.0) * PI)
			_q[SPINE] = (_q[SPINE] as Quaternion) * Quaternion.from_euler(Vector3(-0.24 * flinch, 0.14 * flinch, 0.0))
			_q[CHEST] = (_q[CHEST] as Quaternion) * Quaternion.from_euler(Vector3(-0.18 * flinch, -0.10 * flinch, 0.0))
			_q[HEAD] = (_q[HEAD] as Quaternion) * Quaternion.from_euler(Vector3(-0.22 * flinch, 0.0, 0.0))
		if bool(p.get("suppressed", false)):
			# Soldier ducks lower and tightens shoulders under sustained fire
			_q[SPINE] = (_q[SPINE] as Quaternion) * Quaternion.from_euler(Vector3(0.26, 0.0, 0.0))
			_q[CHEST] = (_q[CHEST] as Quaternion) * Quaternion.from_euler(Vector3(0.22, 0.0, 0.0))
			_q[HEAD] = (_q[HEAD] as Quaternion) * Quaternion.from_euler(Vector3(-0.18, 0.0, 0.0))
			_q[UA_L] = (_q[UA_L] as Quaternion) * Quaternion.from_euler(Vector3(0.18, 0.0, 0.12))
			_q[UA_R] = (_q[UA_R] as Quaternion) * Quaternion.from_euler(Vector3(0.18, 0.0, -0.12))
	_fk(0, NMAIN)
	var cam_d := global_position.distance_to(_cam_pos) if _cam != null else 999.0
	if _rd_w < 0.05 and not _rd_dead:
		if lod < 2 and cam_d < FEET_DIST and not height_fn.is_null() and is_inside_tree() and String(p.get("pose", "stand")) in ["stand", "crouch", "kneel", "throw", "treat"] and (_act_whole.is_empty() or _pelvis_cur.y > 0.75):
			_feet(dt, p)
		else:
			_foot_state = [0, 0]
		_place_gun(dt, p, first)
		if cam_d < WorldMetrics.SOLDIER_IK_MAX_DIST:
			_arm_ik()
		if _prop_kind != "":
			_place_prop(_prop_side)
		_fingers(dt)
	else:
		# Freeze/disable upper-body IK & aim layers during death/ragdoll to prevent mesh stretching
		if gun_mi != null and _rd_dead:
			gun_mi.visible = false
	# Write the pose
	var w := _rd_w
	_drawn.resize(NMAIN)
	for i in range(NMAIN):
		var q: Quaternion = _q[i]
		if w > 0.0:
			var rq: Quaternion = _rd_q[i]
			q = q.slerp(rq, smoothstep(0.0, 1.0, w))
		skel.set_bone_pose_rotation(i, q)
		_drawn[i] = q
	var pp := _pelvis_cur
	if w > 0.0:
		pp = pp.lerp(_rd_pelvis, smoothstep(0.0, 1.0, w))
	skel.set_bone_pose_position(PELVIS, pp)
	if lod == 0:
		for i in range(NMAIN, NB):
			skel.set_bone_pose_rotation(i, _q[i])


# ---------------------------------------------------------------- captured movement

const CLIP_FLAT := ["stand_prone", "run_prone", "kneel_prone", "prone_kneel", "prone_stand"]
var _rise := 0.0
var _rise_v := 0.0
var _corner := 0.0  # leaning out: -1 to his left, 1 to his right
const WALL_ACTS := ["act:wall_hug", "act:peek_side", "act:peek_side_m"]  # turned towards the wall or away from it
var _clip_was := ""
const CLIP_IDLES := ["idle_a", "idle_b", "idle_c", "idle_d"]
## Fastest believable step rate of each loop, in cycles per second.
const CLIP_MAX_HZ := {"walk": 1.65, "walk_heavy": 1.5, "run": 1.9, "sprint": 2.05, "crouch_walk": 1.7, "crawl": 1.1, "limp": 1.2, "panic": 2.0}


## The loops for how he moves: [slower, faster, share of the faster].
func _clip_loops(pose: String, s: float, p: Dictionary) -> Array:
	match pose:
		"stand":
			if p.get("panic", false):
				return ["panic", "panic", 0.0]
			if String(p.get("wound", "")).begins_with("leg"):
				return ["limp", "limp", 0.0]
			var walk := "walk_heavy" if String(gun_def.get("type", "")) in ["mg", "atr"] or p.get("gun", "") == "slung" else "walk"
			if s < 3.0:
				return [walk, "run", smoothstep(1.6, 2.3, s)]
			return ["run", "sprint", smoothstep(3.1, 3.9, s)]
		"crouch", "kneel":
			return ["crouch_walk", "crouch_walk", 0.0]
		"prone", "crawl":
			return ["crawl", "crawl", 0.0]
	return []


## How big he is drawn, compared with the captured man.
func body_scale() -> float:
	return _height_scale


## Cycles per second that keep the feet from sliding, as far as a man can step that fast.
func _clip_cadence(pose: String, s: float, p: Dictionary) -> float:
	var l := _clip_loops(pose, s, p)
	if l.is_empty():
		return 0.0
	var stride: float = lerpf(ClipLibrary.move(l[0])["stride"], ClipLibrary.move(l[1])["stride"], l[2])
	return clampf(s / maxf(0.1, stride * _height_scale), 0.45, lerpf(CLIP_MAX_HZ[l[0]], CLIP_MAX_HZ[l[1]], l[2]))


## Puts the captured movement on the body (_q, _pelvis_cur). The weapon, the hands on it, the head
## looking around, recoil and uneven ground are still worked out on top of it by the caller.
func _clip_layer(dt: float, p: Dictionary) -> void:
	var pose: String = p.get("pose", "stand")
	var gait: Array = p.get("gait", [])
	var going: bool = not gait.is_empty() or (_speed_s > 0.3 and not p.has("steps"))
	var up := float(p.get("rise", 0.0)) - _rise
	_rise_v = move_toward(_rise_v, clampf(up * 8.0, -2.6, 2.1), dt * 16.0)
	_rise = clampf(_rise + _rise_v * dt, 0.0, 1.0)
	_corner = lerpf(_corner, float(p.get("corner", 0.0)), 1.0 - exp(-dt * 7.0))
	_clip_pick_shot(pose, going, p)
	var act: String = p.get("act", "")
	var info: Dictionary = SoldierActs.T.get(act, {})
	if String(info.get("part", "all")) != "all" and info.has("legs"):
		_act_whole = SoldierActs.T[info["legs"]]
	else:
		_act_whole = info if info.get("part", "") == "all" else {}
	if not _act_whole.is_empty():
		_clip_shot = ""
	_act_d += _speed_s * dt / _height_scale
	if _clip_shot != "":
		_clip_shot_t += dt / float(ClipLibrary.move(_clip_shot)["secs"])
		# On his feet and already moving off: hand over to the steps.
		if _clip_shot_t >= 1.0 or (going and _clip_shot_t > 0.7 and _clip_shot in ["prone_stand", "prone_kneel"]):
			_clip_shot = ""
	var src := ""
	var loops: Array = []
	var hold := ""
	var legs_only := false
	if not _act_whole.is_empty():
		src = "act:" + String(info.get("legs", act))
	elif _clip_shot != "":
		src = _clip_shot
	elif going:
		loops = gait if not gait.is_empty() else _clip_loops(pose, _speed_s, p)
		if not loops.is_empty():
			src = "steps" if loops[0] in ["walk", "run", "sprint"] else loops[0]
	elif pose in ["stand", "crouch", "kneel"]:
		# Aiming and loading keep the calculated upper body: the clip gives the stance.
		legs_only = _gun_mode in ["aim", "reload"]
		var fear: float = p.get("suppression", 0.0) + maxf(0.0, 40.0 - float(p.get("morale", 80.0)))
		_clip_nervous = fear > (25.0 if _clip_nervous else 40.0)
		if _rise > 0.02 and pose in ["crouch", "kneel"]:
			hold = "kneel_stand"  # half up over his cover: that far into the rising movement
		elif pose == "stand":
			hold = "stance" if legs_only else ("nervous" if _clip_nervous else CLIP_IDLES[_seed % 4])
		elif legs_only or pose == "kneel":
			hold = "kneel"
		else:
			hold = "duck" if _clip_nervous or p.get("hidden", false) else ("kneel" if _seed % 3 > 0 else "squat")
		src = hold + ("+" if legs_only else "")
	if _clip_out.is_empty():
		_clip_out = _q.slice(0, NMAIN)
		_clip_from = _clip_out.duplicate()
		_clip_out_pel = _pelvis_cur
	if src != _clip_src:
		_clip_src = src
		for i in range(NMAIN):
			_clip_from[i] = _clip_out[i]
		_clip_from_pel = _clip_out_pel
		_clip_fade = 0.0
		var by_wall: bool = src in WALL_ACTS or _clip_was in WALL_ACTS
		_clip_was = src
		_clip_fade_len = 0.65 if by_wall else 0.14 if _clip_shot != "" else (0.2 if going or not _act_whole.is_empty() else 0.32)
	if src != "":
		var smooth := lod < 2
		if not _act_whole.is_empty():
			var am := ClipLibrary.move(src.trim_prefix("act:"))
			var af := _act_frame(am, -1.0 if info.has("legs") else float(p.get("act_t", -1.0)))
			if not gait.is_empty() and am.has("adv"):
				af = float(gait[3]) * int(am["frames"])
			_clip_write(am, af, am["cyclic"], 1.0, smooth, false)
			if act == "carry_sack" and not gait.is_empty():
				_clip_steps(gait, smooth, true)  # his load on his back, his own steps under it
			_act_gun(_act_whole, 1.0)
		elif _clip_shot != "":
			var m := ClipLibrary.move(_clip_shot)
			_clip_write(m, _clip_shot_t * (int(m["frames"]) - 1), false, 1.0, smooth, false)
			if (_clip_shot in CLIP_FLAT or _clip_shot == "vault") and _clip_shot_t < 0.85 and _gun_mode in ["aim", "carry", "prone_aim", "prone_carry", "reload"]:
				_gun_mode = "low"  # the weapon stays in his hands until he is settled
		elif hold != "":
			var h := ClipLibrary.move(hold)
			_clip_write(h, _rise * (int(h["frames"]) - 1) if hold == "kneel_stand" else pingpong((_t + float(_seed % 13)) * float(h["fps"]), int(h["frames"]) - 1), false, 1.0, smooth, legs_only)
		else:
			var scared: bool = p.get("panic", false) and loops[0] != "panic"
			if scared:
				var pm := ClipLibrary.move("panic")
				_clip_write(pm, fposmod(_phase / TAU, 1.0) * int(pm["frames"]), true, 1.0, smooth, false)
				_ik_arms = [false, false]
			_clip_steps(loops, smooth, scared)
			_q[SPINE] = (_q[SPINE] as Quaternion) * Quaternion.from_euler(Vector3(_accel_lean * 0.6, 0.0, _bank_lean * 0.6))
			if loops[0] == "panic":
				_ik_arms = [false, false]  # the clip already holds the helmet
		if _act_whole.is_empty():
			_clip_keep_arms(p)
		if _hit_t > 0.0 and _hit_region.begins_with("leg"):
			var k := sin(clampf(_hit_t / 0.55, 0.0, 1.0) * PI)
			var th := TH_L if _hit_region == "leg_l" else TH_R
			_q[th] = (_q[th] as Quaternion) * Quaternion(Vector3.RIGHT, 0.3 * k)
			_q[th + 1] = (_q[th + 1] as Quaternion) * Quaternion(Vector3.RIGHT, -0.6 * k)
			_pelvis_cur.y -= 0.1 * k
	if absf(_corner) > 0.02:
		# Only the shoulders and the head go round the edge.
		_q[SPINE] = (_q[SPINE] as Quaternion) * Quaternion(Vector3.BACK, -0.1 * _corner)
		_q[CHEST] = (_q[CHEST] as Quaternion) * Quaternion(Vector3.BACK, -0.08 * _corner)
		_q[HEAD] = (_q[HEAD] as Quaternion) * Quaternion(Vector3.BACK, 0.08 * _corner)
	if _clip_fade < 1.0:
		_clip_fade = minf(1.0, _clip_fade + dt / _clip_fade_len)
		var e := _clip_fade * _clip_fade * (3.0 - 2.0 * _clip_fade)
		for i in range(1, NMAIN):
			_q[i] = (_clip_from[i] as Quaternion).slerp(_q[i], e)
		_pelvis_cur = _clip_from_pel.lerp(_pelvis_cur, e)
	for i in range(NMAIN):
		_clip_out[i] = _q[i]
	_clip_out_pel = _pelvis_cur
	_act_layer(dt, p, act if info.get("part", "all") != "all" else "")
	_show_prop(info, float(p.get("act_t", 0.0)))


## The steps: two loops mixed in time with each other, smaller when he is only just setting off.
## loops: [slower, faster, share of the faster, phase, size]; the last two may be missing.
func _clip_steps(loops: Array, smooth: bool, legs_only: bool) -> void:
	var u := fposmod(_phase / TAU, 1.0)
	var a := ClipLibrary.move(loops[0])
	var b := ClipLibrary.move(loops[1])
	var w: float = loops[2]
	if w < 0.98:
		_clip_write(a, u * int(a["frames"]), true, 1.0, smooth, legs_only)
	if w > 0.02:
		_clip_write(b, u * int(b["frames"]), true, 1.0 if w >= 0.98 else w, smooth, legs_only)
	var amp: float = loops[4] if loops.size() > 4 else 1.0
	if amp < 0.98 and loops[0] in ["walk", "run"]:
		_clip_write(ClipLibrary.move("idle_a"), 0.0, true, 1.0 - amp, smooth, legs_only)
	elif amp < 0.98 and loops[0] == "crouch_walk":
		_clip_write(ClipLibrary.move("squat"), 0.0, true, 1.0 - amp, smooth, legs_only)


## Which frame of an act to show: t is 0..1, or below 0 for something that goes on and on.
func _act_frame(m: Dictionary, t: float) -> float:
	var n: int = m["frames"]
	if t >= 0.0:
		return clampf(t, 0.0, 1.0) * (n - 1)
	if float(m["stride"]) > 0.0 and _speed_s > 0.1:
		return fposmod(_act_d / float(m["stride"]), 1.0) * n
	var f := (_t + float(_seed % 13)) * float(m["fps"])
	return fposmod(f, n) if m["cyclic"] else pingpong(f, n - 1)


## Where an act wants the weapon, and which hands stay on it.
func _act_gun(info: Dictionary, w: float) -> void:
	var g: String = info["gun"]
	if g == "keep":
		return
	_gun_mode = g
	var held: bool = g in ["low", "reload", "blind"]
	_ik_arms = [held, held]
	for side in info.get("free", []):
		_ik_arms[side] = false
	if held and w < 1.0:
		_ik_w = [w, w]


## The acts of arms and head: laid over the legs and body of the moment, fading in and out.
func _act_layer(dt: float, p: Dictionary, over: String) -> void:
	if over != _act_over and _act_w < 0.05:
		_act_over = over
	_act_w = move_toward(_act_w, 1.0 if over != "" and over == _act_over else 0.0, dt * 4.5)
	if _act_over == "" or _act_w <= 0.0:
		return
	var info: Dictionary = SoldierActs.T[_act_over]
	var m := ClipLibrary.move(_act_over)
	if over == _act_over:
		_act_f = _act_frame(m, float(p.get("act_t", -1.0)))
	var a := int(_act_f)
	var b := mini(a + 1, int(m["frames"]) - 1)
	var qa: Array = m["q"][mini(a, b)]
	var qb: Array = m["q"][b]
	var w := _act_w * _act_w * (3.0 - 2.0 * _act_w)
	var one_arm: bool = info["part"] == "arm_l"
	for i in [SPINE, CHEST, NECK, HEAD, UA_L, FA_L, HA_L] if one_arm else [SPINE, CHEST, NECK, HEAD, UA_L, FA_L, HA_L, UA_R, FA_R, HA_R]:
		var share := w * (0.5 if one_arm and i in [SPINE, CHEST] else 1.0)
		_q[i] = (_q[i] as Quaternion).slerp((qa[i] as Quaternion).slerp(qb[i], _act_f - a), share)
	_ik_w = [1.0 - w, 1.0 if one_arm else 1.0 - w]
	if w > 0.4 and not one_arm:
		_act_gun(info, w)
	elif one_arm and _gun_mode == "aim":
		_gun_mode = "low"


## Something small in his hand: the grenade before it flies, binoculars, a cigarette.
func _show_prop(info: Dictionary, t: float) -> void:
	var pr: Array = info.get("prop", [])
	var kind: String = pr[0] if not pr.is_empty() and lod < 2 and t <= float(pr[2]) else ""
	if kind != _prop_kind:
		_prop_kind = kind
		_prop_side = int(pr[1]) if kind != "" else 1
		if kind != "" and _prop == null:
			_prop = MeshInstance3D.new()
			add_child(_prop)
		if _prop != null:
			_prop.visible = kind != ""
			if kind != "":
				_prop.mesh = _prop_mesh(kind)


func _place_prop(side: int) -> void:
	var r := (_glob[HA_R] as Transform3D)
	var l := (_glob[HA_L] as Transform3D)
	if side == 2 and _prop_kind == "helmet":
		_prop.transform = _gun_xf * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.0, 0.0, -float(gun_def.get("muzzle", 0.75)) - 0.02))
	elif side == 2:
		# In front of the eyes when it is up there, otherwise between the hands.
		var mid := (r * Vector3(0, -0.07, 0) + l * Vector3(0, -0.07, 0)) * 0.5
		var hb := (_glob[HEAD] as Transform3D)
		var eyes := hb * Vector3(0.0, 0.1, -0.15)
		_prop.transform = Transform3D(hb.basis, eyes if mid.distance_to(eyes) < 0.2 else mid)
	else:
		var h := r if side == 1 else l
		_prop.transform = h * Transform3D(Basis(), Vector3(0.0, -0.09, -0.02))


static func _prop_mesh(kind: String) -> Mesh:
	if _props.has(kind):
		return _props[kind]
	# [shape, size or [radius, height], place, colour]
	var parts := {
		"grenade": [["cyl", [0.012, 0.2], Vector3(0, 0.02, 0), Color(0.45, 0.33, 0.2)], ["cyl", [0.032, 0.09], Vector3(0, -0.11, 0), Color(0.2, 0.22, 0.18)]],
		"satchel": [["box", Vector3(0.24, 0.16, 0.1), Vector3(0, -0.06, 0), Color(0.33, 0.29, 0.2)]],
		"shell": [["cyl", [0.025, 0.16], Vector3(0, -0.04, 0), Color(0.24, 0.25, 0.2)]],
		"bandage": [["cyl", [0.03, 0.06], Vector3.ZERO, Color(0.85, 0.83, 0.76)]],
		"canteen": [["cyl", [0.05, 0.15], Vector3(0, 0.0, 0), Color(0.3, 0.27, 0.2)]],
		"cigarette": [["cyl", [0.005, 0.08], Vector3(0.0, 0.0, -0.03), Color(0.88, 0.85, 0.78)]],
		"binoculars": [["cyl2", [0.026, 0.11], Vector3(-0.034, 0, 0), Color(0.06, 0.06, 0.06)], ["cyl2", [0.026, 0.11], Vector3(0.034, 0, 0), Color(0.06, 0.06, 0.06)], ["box", Vector3(0.05, 0.02, 0.05), Vector3.ZERO, Color(0.09, 0.09, 0.08)]],
		"helmet": [["dome", [0.14, 0.17], Vector3.ZERO, Color(0.24, 0.27, 0.23)]],
	}
	var out := ArrayMesh.new()
	for s in parts[kind]:
		var pm: PrimitiveMesh
		var b := Basis()
		if s[0] == "box":
			pm = BoxMesh.new()
			pm.size = s[1]
		elif s[0] == "dome":
			pm = SphereMesh.new()
			pm.radius = s[1][0]
			pm.height = s[1][1]
			pm.is_hemisphere = true
		else:
			pm = CylinderMesh.new()
			pm.top_radius = s[1][0]
			pm.bottom_radius = s[1][0]
			pm.height = s[1][1]
			pm.radial_segments = 10
			if s[0] == "cyl2":
				b = Basis(Vector3.RIGHT, PI * 0.5)
		var st := SurfaceTool.new()
		st.append_from(pm, 0, Transform3D(b, s[2]))
		var mt := StandardMaterial3D.new()
		mt.albedo_color = s[3]
		mt.roughness = 0.8
		mt.cull_mode = BaseMaterial3D.CULL_DISABLED
		st.set_material(mt)
		st.commit(out)
	_props[kind] = out
	return out


## Starts the movement between two levels (standing, kneeling, flat) or over an obstacle.
func _clip_pick_shot(pose: String, going: bool, p: Dictionary) -> void:
	var level := "other"
	match pose:
		"stand":
			level = "stand"
		"crouch", "kneel":
			level = "kneel"
		"prone", "crawl":
			level = "prone"
	var vaulting: bool = p.get("vault", false) and level in ["stand", "kneel"]
	if vaulting and not _clip_vaulting:
		_clip_shot = "vault"
		_clip_shot_t = 0.0
	_clip_vaulting = vaulting
	if level == _clip_level:
		return
	var shot := "%s_%s" % [_clip_level, level]
	_clip_level = level
	_clip_shot = ""
	if shot == "stand_prone" and _speed_s > 1.6:
		shot = "run_prone"
	if shot in CLIP_FLAT or (shot in ["stand_kneel", "kneel_stand"] and not going):
		_clip_shot = shot
		_clip_shot_t = 0.0


## Writes one frame of a clip into the body; share < 1 mixes it over what is there.
func _clip_write(m: Dictionary, f: float, loop: bool, share: float, smooth: bool, legs_only: bool) -> void:
	var n: int = m["frames"]
	var a := int(f)
	var w := f - a
	a = a % n if loop else clampi(a, 0, n - 1)
	var b := (a + 1) % n if loop else mini(a + 1, n - 1)
	var fa: Array = m["q"][a]
	var fb: Array = m["q"][b]
	var torso := Quaternion()
	if legs_only:
		torso = (_q[PELVIS] as Quaternion) * (_q[SPINE] as Quaternion)
	for i in range(PELVIS, NMAIN):
		if i == JAW or (legs_only and i > PELVIS and i < TH_L):
			continue
		var q: Quaternion = fa[i]
		if smooth:
			q = q.slerp(fb[i], w)
		_q[i] = q if share >= 1.0 else (_q[i] as Quaternion).slerp(q, share)
	if legs_only:
		_q[SPINE] = (_q[PELVIS] as Quaternion).inverse() * torso  # the shoulders stay where the aim needs them
	var pel := Vector3(0.0, lerpf(m["y"][a], m["y"][b], w), 0.0)
	_pelvis_cur = pel if share >= 1.0 else _pelvis_cur.lerp(pel, share)


## Arms that are doing something of their own: an officer's signal, clutching a wound.
func _clip_keep_arms(p: Dictionary) -> void:
	var wound: String = p.get("wound", "")
	if _signal_t >= 0.0 or (wound == "arm_l" and not _ik_arms[0]):
		for i in [UA_L, FA_L]:
			_q[i] = Quaternion.from_euler(_cur[i])
	if wound == "arm_r" and not _ik_arms[1]:
		for i in [UA_R, FA_R]:
			_q[i] = Quaternion.from_euler(_cur[i])


## Model-space transforms of the main bones from the local rotations.
func _fk(from: int, to: int) -> void:
	for i in range(from, to):
		var par: int = _parent[i]
		var off: Vector3 = _rest[i]
		if i == PELVIS:
			off = _pelvis_cur
		var local := Transform3D(Basis(_q[i] as Quaternion), off)
		_glob[i] = local if par < 0 else (_glob[par] as Transform3D) * local


func _chest_xf() -> Transform3D:
	return _glob[CHEST]


## Weapon transform in model space, for the mode of the moment.
var _gun_was := ""
var _gun_t := 1.0
func _place_gun(dt: float, p: Dictionary, first: bool) -> void:
	var mode := _gun_mode
	var type := String(gun_def.get("type", "rifle"))
	var ch := _chest_xf()
	var butt: float = gun_def.get("butt", 0.35)
	var pitch: float = p.get("aim_pitch", 0.0)
	var level := Basis(Vector3.RIGHT, pitch)
	var tgt := Transform3D()
	var vis := true
	match mode:
		"aim":
			if type == "pistol":
				tgt = Transform3D(level, ch * Vector3(0.06, 0.24, -0.5))
			elif type == "mg":
				# Assault fire from the hip
				tgt = Transform3D(level, ch * Vector3(0.14, -0.02, -0.28))
			else:
				var pocket := ch * Vector3(0.115, 0.21, -0.08)
				tgt = Transform3D(level, pocket - level * Vector3(0.0, 0.0, butt - 0.02))
			tgt.basis = tgt.basis * Basis.from_euler(Vector3(_sway.y, _sway.x, 0.0))
		"prone_aim":
			var fwd := Vector3(0.0, 0.0, -1.0)
			var shoulder := (_glob[UA_R] as Transform3D).origin
			var by := 0.27 if type not in ["mg", "atr"] else 0.24
			var pos := Vector3(0.09, by, shoulder.z - 0.04) - level * Vector3(0.0, 0.0, butt - 0.02)
			tgt = Transform3D(level * Basis.from_euler(Vector3(_sway.y, _sway.x, 0.0)), pos)
		"prone_carry":
			var b := Basis.looking_at(Vector3(0.25, -0.05, -1.0).normalized(), Vector3.UP)
			var sh := (_glob[UA_R] as Transform3D).origin
			tgt = Transform3D(b, Vector3(0.12, 0.1, sh.z - 0.3))
		"carry":
			var dir := Vector3(-0.45, 0.75, -0.5).normalized()
			if type == "pistol":
				dir = Vector3(0.0, -0.4, -1.0).normalized()
				tgt = Transform3D(Basis.looking_at(dir, Vector3.UP), ch * Vector3(0.17, -0.1, -0.12))
			elif type == "smg":
				dir = Vector3(-0.2, -0.25, -1.0).normalized()
				tgt = Transform3D(Basis.looking_at(dir, Vector3.UP), ch * Vector3(0.1, -0.02, -0.24))
			elif type in ["mg", "atr"]:
				dir = Vector3(-0.1, -0.15, -1.0).normalized()
				tgt = Transform3D(Basis.looking_at(dir, Vector3.UP), ch * Vector3(0.16, -0.08, -0.22))
			else:
				tgt = Transform3D(Basis.looking_at(dir, Vector3(0.3, 0.3, 1.0).normalized()), ch * Vector3(0.11, -0.02, -0.22))
		"low", "reload":
			var dir2 := Vector3(-0.15, -0.45, -1.0).normalized()
			if mode == "reload":
				dir2 = Vector3(-0.35, 0.35, -1.0).normalized()
			tgt = Transform3D(Basis.looking_at(dir2, Vector3.UP), ch * Vector3(0.11, -0.02, -0.26))
			if type == "pistol":
				tgt.origin = ch * Vector3(0.14, -0.05, -0.2)
		"slung":
			if type in ["smg", "pistol"]:
				tgt = Transform3D(Basis.looking_at(Vector3(0.7, -0.7, 0.0).normalized(), Vector3(0, 0, -1)), ch * Vector3(-0.08, 0.02, -0.15))
				if type == "pistol":
					vis = false  # holstered
			else:
				tgt = Transform3D(Basis.looking_at(Vector3(-0.15, 1.0, 0.3).normalized(), Vector3(0, 0, 1)), ch * Vector3(0.12, 0.05, 0.16))
		"hands", "trail", "blind", "port", "bait":
			var rp := (_glob[HA_R] as Transform3D) * Vector3(0.0, -0.08, 0.0)
			var lp := (_glob[HA_L] as Transform3D) * Vector3(0.0, -0.08, 0.0)
			var along := Vector3(-0.12, -0.12, -1.0)
			if mode == "hands" and rp.distance_to(lp) > 0.12:
				along = lp - rp
			elif mode == "port":
				along = Vector3(-0.35, 1.0, -0.12)  # upright against his chest
			elif mode == "bait":
				along = Vector3(-0.1, 1.0, -0.45)
				rp = rp.lerp(lp, 0.3)
			along = along.normalized()
			var hold := Vector3(0.0, -0.035, 0.03 if mode == "hands" else -0.16)
			tgt.basis = Basis.looking_at(along, Vector3.UP if absf(along.y) < 0.95 else Vector3.BACK)
			tgt.origin = rp - tgt.basis * hold
			if mode == "blind":
				# Laid over the edge without looking.
				var mid := (rp + lp) * 0.5
				tgt = Transform3D(level * Basis(Vector3.UP, sin(_t * 5.0) * 0.05), Vector3(mid.x + 0.55 * float(p.get("side", 0.0)), float(p.get("edge", mid.y)) / _height_scale + 0.09, minf(mid.z, -0.25)))
		_:
			vis = false
	# The reload moves the hands; the rifle comes off the shoulder for it
	if _recoil > 0.0 and mode in ["aim", "prone_aim", "blind"]:
		var r := _recoil * _recoil
		var kick := 0.05 if type == "rifle" else (0.09 if type == "atr" else 0.025)
		tgt.origin += tgt.basis * Vector3(0.0, 0.004 * r, kick * r)
		tgt.basis = tgt.basis * Basis(Vector3.RIGHT, 0.12 * r * (0.5 if type in ["smg", "mg"] else 1.0))
	# From one hold to another the weapon travels; within a hold it follows closely.
	if mode != _gun_was:
		_gun_was = mode
		_gun_t = 0.0
	_gun_t += dt
	var k := 1.0 if first else 1.0 - exp(-dt * lerpf(6.0, 20.0, smoothstep(0.1, 0.55, _gun_t)))
	if not _gun_vis:
		vis = false
	if vis and gun_mi.visible:
		_gun_xf = _gun_xf.interpolate_with(tgt, k)
	else:
		_gun_xf = tgt
	if vis and _lying_gun != null:
		if is_instance_valid(_lying_gun):
			_lying_gun.queue_free()
		_lying_gun = null
	if gun_mi != null:
		gun_mi.visible = vis and _gun_vis
		gun_mi.transform = _gun_xf
	# Hand targets on the weapon
	if vis and mode in ["aim", "carry", "low", "prone_aim", "prone_carry", "reload", "blind"]:
		var lh: Vector3 = gun_def.get("lh", Vector3(0, -0.02, -0.32))
		var rh := Vector3(0.0, -0.035, 0.03)
		_hand_tgt = [_gun_xf * lh, _gun_xf * rh]
		if _bolt >= 0.0 and mode in ["aim", "prone_aim", "low"]:
			# Work the bolt: up, back, forward, down, and back to the grip
			var bolt: Vector3 = gun_def.get("bolt", Vector3(0.04, 0.03, -0.02))
			var b := _bolt
			var reach := sin(clampf(b, 0.0, 1.0) * PI)
			var travel := 0.0
			if b > 0.25 and b < 0.75:
				travel = sin((b - 0.25) / 0.5 * PI) * 0.09
			var bolt_pos := _gun_xf * (bolt + Vector3(0.03, 0.0, travel))
			_hand_tgt[1] = (_hand_tgt[1] as Vector3).lerp(bolt_pos, clampf(reach * 1.6, 0.0, 1.0))
		if mode == "reload":
			_reload_hands(float(p.get("reload_t", 0.0)), type)
	if mode == "none" or not vis:
		pass


func _reload_hands(t: float, type: String) -> void:
	var pouch := (_glob[PELVIS] as Transform3D) * Vector3(0.08, 0.06, -0.14)
	var pouch_l := (_glob[PELVIS] as Transform3D) * Vector3(-0.08, 0.06, -0.14)
	var mag: Vector3 = _gun_xf * (gun_def.get("mag", Vector3(0, -0.08, -0.15)) as Vector3)
	var top: Vector3 = _gun_xf * Vector3(0.0, 0.07, -0.06)
	match type:
		"rifle", "atr":
			# Stripper clip: right hand to the pouch, to the receiver, press the rounds down, close the bolt
			var h: Vector3 = _hand_tgt[1]
			if t < 0.25:
				h = h.lerp(pouch, sin(t / 0.25 * PI * 0.5))
			elif t < 0.4:
				h = pouch.lerp(top, (t - 0.25) / 0.15)
			elif t < 0.8:
				h = top + Vector3(0.0, -0.025 * absf(sin((t - 0.4) * 40.0)), 0.0)
			else:
				h = top.lerp(_hand_tgt[1], (t - 0.8) / 0.2)
			_hand_tgt[1] = h
			_grip[1] = 1.0
			if t > 0.4 and t < 0.42 and sound != null and lod < 2:
				sound.foley("reload", global_position + Vector3(0, 1.3, 0), -12.0)
		"smg", "pistol":
			# Magazine out, a fresh one from the pouch, slap it home
			var h2: Vector3 = _hand_tgt[0]
			if t < 0.15:
				h2 = h2.lerp(mag, t / 0.15)
			elif t < 0.3:
				h2 = mag + Vector3(0.0, -0.12 * (t - 0.15) / 0.15, 0.0)
			elif t < 0.55:
				h2 = (mag + Vector3(0, -0.12, 0)).lerp(pouch_l, (t - 0.3) / 0.25)
			elif t < 0.8:
				h2 = pouch_l.lerp(mag, (t - 0.55) / 0.25)
			else:
				h2 = mag.lerp(_hand_tgt[0], (t - 0.8) / 0.2)
			_hand_tgt[0] = h2
			if (t > 0.78 and t < 0.8) and sound != null and lod < 2:
				sound.foley("reload", global_position + Vector3(0, 1.2, 0), -10.0)
		"mg":
			# Feed cover up, new belt or pan, cover down
			var h3: Vector3 = _hand_tgt[0]
			var lift := sin(clampf(t, 0.0, 1.0) * PI)
			_hand_tgt[0] = h3.lerp(mag + Vector3(0, 0.06 * lift, 0), clampf(lift * 1.5, 0.0, 1.0))
			_hand_tgt[1] = (_hand_tgt[1] as Vector3).lerp(top + Vector3(0, 0.05, 0), clampf(sin(clampf((t - 0.2) / 0.6, 0.0, 1.0) * PI) * 1.5, 0.0, 1.0))


## Two-bone IK for the arms onto their hand targets.
func _arm_ik() -> void:
	for side in range(2):
		if not _ik_arms[side]:
			continue
		var ua := UA_L if side == 0 else UA_R
		var fa := ua + 1
		var ha := ua + 2
		var sx := -1.0 if side == 0 else 1.0
		var sh := (_glob[ua] as Transform3D).origin
		var ch := (_glob[CHEST] as Transform3D).basis
		var pole := (ch * Vector3(sx * 0.7, -0.8, 0.35)).normalized()
		if side == 1 and _throw_t >= 0.25:
			pole = (ch * Vector3(1.0, -0.15, 0.25)).normalized()  # elbow out and up for the throw
		var w: float = _ik_w[side]
		if w < 0.02:
			continue
		var free := [_q[ua], _q[fa], _q[ha]]
		var res := _two_bone(sh, _hand_tgt[side], UPPER_ARM, FOREARM, pole, false)
		_set_ik(ua, fa, ha, res[0], res[1], false)
		if w < 0.98:
			for i in range(3):
				_q[ua + i] = (free[i] as Quaternion).slerp(_q[ua + i], w)
			_fk(ua, ua + 3)


# ---------------------------------------------------------------- feet

const FEET_DIST := 75.0      # beyond this nobody sees where a foot stands
const STEP_AWAY := 0.13      # standing: a foot this far from where it belongs takes a step (full-size metres)
const STEP_YAW := 0.5
const STEP_SECS := 0.3
# Per foot: 0 free, 1 on the ground, 2 stepping. Where it stands (world), and which way it points.
var _foot_state := [0, 0]
var _foot_at := [Vector3.ZERO, Vector3.ZERO]
var _foot_yaw := [0.0, 0.0]
var _foot_from := [Vector3.ZERO, Vector3.ZERO]
var _foot_from_yaw := [0.0, 0.0]
var _foot_t := [0.0, 0.0]
var _foot_off := [Vector3.ZERO, Vector3.ZERO]  # what is left of the old place after a foot lifts off
var _foot_off_yaw := [0.0, 0.0]
var _foot_last := Vector3.ZERO
var _foot_vel := Vector3.ZERO
var _foot_drop := 0.0


## A foot on the ground stays where it is, in the world, until it is lifted. Walking, the capture
## says when that is; standing, he takes a small step whenever the body has moved or turned too far
## from his feet. Also fits the feet to slopes and craters.
func _feet(dt: float, p: Dictionary) -> void:
	var xf := global_transform
	var inv := xf.affine_inverse()
	var yaw := global_rotation.y
	var root := xf.origin
	var gy: float = height_fn.call(root.x, root.z)
	var moved := root - _foot_last
	moved.y = 0.0
	if moved.length() > 0.6:  # just placed here
		_foot_state = [0, 0]
		moved = Vector3.ZERO
	_foot_last = root
	_foot_vel = _foot_vel.lerp(moved / maxf(dt, 0.001), 0.4)
	var gait: Array = p.get("gait", [])
	var walking: bool = not gait.is_empty() and _act_whole.is_empty() and _clip_shot == ""
	var standing: bool = gait.is_empty() and _clip_shot == "" and (_act_whole.is_empty() or _clip_src in WALL_ACTS) and String(p.get("pose", "stand")) in ["stand", "crouch", "kneel"]
	var loop := {}
	if walking:
		loop = ClipLibrary.move(gait[0] if float(gait[2]) < 0.5 else gait[1])
	var target := [Vector3.ZERO, Vector3.ZERO]
	var turn := [0.0, 0.0]
	var want := [Vector3.ZERO, Vector3.ZERO]
	var way := [yaw, yaw]  # where each foot points in the movement itself
	for side in range(2):
		var ft := (TH_L if side == 0 else TH_R) + 2
		want[side] = xf * (_glob[ft] as Transform3D).origin
		var toe: Vector3 = -(_glob[ft] as Transform3D).basis.z
		if Vector2(toe.x, toe.z).length() > 0.3:
			way[side] = yaw + atan2(-toe.x, -toe.z)
	# Standing: which foot is worse off goes first, and never both at once.
	if standing:
		var worst := -1
		var worst_e := 1.0
		for side in range(2):
			if _foot_state[side] == 1:
				var away: Vector3 = want[side] - _foot_at[side]
				away.y = 0.0
				var e := maxf(away.length() / (STEP_AWAY * _height_scale), absf(wrapf(way[side] - _foot_yaw[side], -PI, PI)) / STEP_YAW)
				if e > worst_e:
					worst = side
					worst_e = e
		if worst >= 0 and (_foot_state[1 - worst] != 2 or worst_e > 3.0):
			_foot_state[worst] = 2
			_foot_t[worst] = 0.0
			_foot_from[worst] = _foot_at[worst]
			_foot_from_yaw[worst] = _foot_yaw[worst]
	for side in range(2):
		var w: Vector3 = want[side]
		var down: bool = standing or (walking and ClipLibrary.stands(loop, float(gait[3]), side))
		var lift := 0.0
		if _foot_state[side] == 2 and not standing:
			_foot_state[side] = 0
			_foot_off[side] = _foot_at[side] - w
			_foot_off_yaw[side] = wrapf(_foot_yaw[side] - way[side], -PI, PI)
		if _foot_state[side] == 0 and down:
			# Comes down where it is drawn at this moment.
			_foot_state[side] = 1
			_foot_at[side] = w + _foot_off[side]
			_foot_yaw[side] = way[side] + _foot_off_yaw[side]
		elif _foot_state[side] == 1 and not down:
			_foot_state[side] = 0
			_foot_off[side] = _foot_at[side] - w
			_foot_off_yaw[side] = wrapf(_foot_yaw[side] - way[side], -PI, PI)
		if _foot_state[side] == 1 and walking:
			var gap: Vector3 = _foot_at[side] - w
			gap.y = 0.0
			var most := 0.24 * _height_scale
			if gap.length() > most:  # further than the leg can be asked to reach
				_foot_at[side] = w + gap.normalized() * most
		if _foot_state[side] == 2:
			_foot_t[side] += dt / (STEP_SECS * (0.75 if _foot_vel.length() > 0.5 else 1.0))
			var k := minf(_foot_t[side], 1.0)
			var e := k * k * (3.0 - 2.0 * k)
			# He puts it down where the body will be, not where it was.
			var lead := (_foot_vel * STEP_SECS * 0.55).limit_length(0.3 * _height_scale)
			_foot_at[side] = (_foot_from[side] as Vector3).lerp(w + lead, e)
			_foot_yaw[side] = lerp_angle(_foot_from_yaw[side], way[side], e)
			lift = sin(k * PI) * 0.075
			if k >= 1.0:
				_foot_state[side] = 1
		if _foot_state[side] == 0:
			var fade := exp(-dt * 11.0)
			_foot_off[side] = (_foot_off[side] as Vector3) * fade
			_foot_off_yaw[side] = _foot_off_yaw[side] * fade
			target[side] = w + _foot_off[side]
			turn[side] = _foot_off_yaw[side]
		else:
			_foot_off[side] = Vector3.ZERO
			_foot_off_yaw[side] = 0.0
			target[side] = _foot_at[side]
			turn[side] = wrapf(_foot_yaw[side] - way[side], -PI, PI)
		var t: Vector3 = target[side]
		var h: float = height_fn.call(t.x, t.z) - gy
		t.y = w.y + h + lift * _height_scale
		target[side] = inv * t
	# The hips come down as far as the longer leg needs.
	var drop := 0.0
	for side in range(2):
		var hip := (_glob[TH_L if side == 0 else TH_R] as Transform3D).origin
		var t: Vector3 = target[side]
		var flat := Vector2(hip.x - t.x, hip.z - t.z).length()
		var reach := THIGH + SHIN - 0.004
		drop = maxf(drop, hip.y - t.y - sqrt(maxf(reach * reach - flat * flat, 0.04)))
	_foot_drop = lerpf(_foot_drop, clampf(drop, 0.0, 0.35), 1.0 - exp(-dt * 18.0))
	var soles := []
	for side in range(2):
		soles.append((_glob[(TH_L if side == 0 else TH_R) + 2] as Transform3D).basis)
	if _foot_drop > 0.001:
		_pelvis_cur.y -= _foot_drop
		_fk(PELVIS, NMAIN)
	var fwd := ((_glob[PELVIS] as Transform3D).basis * Vector3(0, 0, -1)).normalized()
	for side in range(2):
		var th := TH_L if side == 0 else TH_R
		var hip := (_glob[th] as Transform3D).origin
		# The knee points between where the hips and where the foot point.
		var pole := fwd.rotated(Vector3.UP, clampf(turn[side], -0.8, 0.8) * 0.5)
		var knee := (_glob[th + 1] as Transform3D).origin
		var bent := knee - (hip + (_glob[th + 2] as Transform3D).origin) * 0.5
		if bent.length() > 0.05:
			pole = bent.normalized().rotated(Vector3.UP, clampf(turn[side], -0.8, 0.8) * 0.5)
		var res := _two_bone(hip, target[side], THIGH, SHIN, pole, true)
		_set_ik(th, th + 1, -1, res[0], res[1], true)
		var sole := Basis(Vector3.UP, clampf(turn[side], -1.0, 1.0)) * (soles[side] as Basis)
		var at: Vector3 = xf * (target[side] as Vector3)
		var n := Vector3(height_fn.call(at.x - 0.14, at.z) - height_fn.call(at.x + 0.14, at.z), 0.28, height_fn.call(at.x, at.z - 0.14) - height_fn.call(at.x, at.z + 0.14)).normalized()
		if n.y < 0.999:
			sole = Basis(Quaternion().slerp(Quaternion(Vector3.UP, (inv.basis * n).normalized()), 0.65)) * sole
		_q[th + 2] = Quaternion(((_glob[th + 1] as Transform3D).basis.transposed() * sole).orthonormalized())
		_glob[th + 2] = Transform3D(sole, res[1])


## Solves a two-bone chain; returns [middle joint, end point].
func _two_bone(a: Vector3, target: Vector3, l1: float, l2: float, pole: Vector3, _leg: bool) -> Array:
	var d := target - a
	var dist := clampf(d.length(), absf(l1 - l2) + 0.02, l1 + l2 - 0.002)
	var dir := d.normalized() if d.length() > 0.0001 else Vector3.DOWN
	var cos_a := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var ang := acos(cos_a)
	var perp := pole - dir * pole.dot(dir)
	if perp.length() < 0.0001:
		perp = Vector3.FORWARD - dir * Vector3.FORWARD.dot(dir)
	perp = perp.normalized()
	var mid := a + (dir * cos(ang) + perp * sin(ang)) * l1
	return [mid, a + dir * dist]


## Converts IK joint positions into bone rotations (model space -> local).
func _set_ik(b0: int, b1: int, b2: int, mid: Vector3, end: Vector3, leg: bool) -> void:
	var a := (_glob[b0] as Transform3D).origin
	var d1 := (mid - a).normalized()
	var d2 := (end - mid).normalized()
	var y := -d1
	var fp := d2 - d1 * d2.dot(d1)
	var z: Vector3
	if fp.length() < 0.001:
		z = (_glob[_parent[b0]] as Transform3D).basis.z
		z = (z - y * z.dot(y)).normalized()
	else:
		z = fp.normalized() * (1.0 if leg else -1.0)
	var x := y.cross(z).normalized()
	var g0 := Basis(x, y, z)
	var y1 := -d2
	var z1 := x.cross(y1).normalized()
	var g1 := Basis(x, y1, z1)
	var pb := (_glob[_parent[b0]] as Transform3D).basis.orthonormalized()
	_q[b0] = Quaternion((pb.transposed() * g0).orthonormalized())
	_q[b1] = Quaternion((g0.transposed() * g1).orthonormalized())
	_glob[b0] = Transform3D(g0, a)
	_glob[b1] = Transform3D(g1, mid)
	if b2 >= 0:
		# The wrist follows the forearm, turned so the palm wraps the weapon
		var sx := -1.0 if b0 == UA_L else 1.0
		_q[b2] = Quaternion(Basis(Vector3.UP, sx * 0.9))
		_glob[b2] = Transform3D(g1 * Basis(Vector3.UP, sx * 0.9), end)
	else:
		# Foot: keep it level on the ground
		var ft := b1 + 1
		_q[ft] = Quaternion(g1.transposed().orthonormalized())
		_glob[ft] = Transform3D(Basis(), end)


func _fingers(dt: float) -> void:
	if lod != 0:
		return
	for side in range(2):
		var base: int = BodyMesh.FINGER_BASE[side]
		var sx := -1.0 if side == 0 else 1.0
		var c: float = _grip[side]
		for f in range(5):
			var a := base + f * 2
			var cf := c
			if f == 1 and side == 1 and _gun_mode in ["aim", "prone_aim"]:
				cf = c * 0.6  # trigger finger
			if f == 0:
				_q[a] = Quaternion.from_euler(Vector3(-0.5 * cf, 0.0, -sx * 0.35 * cf))
				_q[a + 1] = Quaternion.from_euler(Vector3(0.0, 0.0, -sx * 0.5 * cf))
			else:
				_q[a] = Quaternion.from_euler(Vector3(0.0, 0.0, -sx * 0.9 * cf))
				_q[a + 1] = Quaternion.from_euler(Vector3(0.0, 0.0, -sx * 1.0 * cf))


# ---------------------------------------------------------------- ragdoll bridge

func _to_model_dir(dir_world: Vector3) -> Vector3:
	return (global_transform.basis.inverse() * dir_world).normalized()


## World positions of the 15 ragdoll joints from the current pose.
func _joint_points(glob: Array, xf: Transform3D) -> PackedVector3Array:
	var pts := PackedVector3Array()
	pts.resize(Ragdoll.N)
	var at := {Ragdoll.PELVIS: PELVIS, Ragdoll.SH_L: UA_L, Ragdoll.EL_L: FA_L, Ragdoll.HA_L: HA_L, Ragdoll.SH_R: UA_R,
		Ragdoll.EL_R: FA_R, Ragdoll.HA_R: HA_R, Ragdoll.HIP_L: TH_L, Ragdoll.KN_L: SH_L, Ragdoll.FT_L: FT_L,
		Ragdoll.HIP_R: TH_R, Ragdoll.KN_R: SH_R, Ragdoll.FT_R: FT_R}
	for j in at:
		pts[j] = xf * (glob[at[j]] as Transform3D).origin
	pts[Ragdoll.CHEST] = xf * ((glob[CHEST] as Transform3D) * Vector3(0, 0.1, 0))
	pts[Ragdoll.HEAD] = xf * ((glob[HEAD] as Transform3D) * Vector3(0, 0.1, 0))
	return pts


## Bone rotations from the ragdoll's joint positions.
## `first`: remember how the pose differs from what the joints alone say, so that nothing jumps.
func _from_ragdoll(first := false) -> void:
	if top_level:
		# The model travels under the body, so no part of the mesh is stretched back to where he stood.
		var o: Vector3 = rd.p[Ragdoll.PELVIS]
		if not first:
			global_position = Vector3(o.x, float(height_fn.call(o.x, o.z)), o.z)
	var inv := global_transform.affine_inverse()
	var P := PackedVector3Array()
	P.resize(Ragdoll.N)
	for i in range(Ragdoll.N):
		P[i] = inv * rd.p[i]
	var G := []
	G.resize(NMAIN)
	# Torso frame
	var up := (P[Ragdoll.CHEST] - P[Ragdoll.PELVIS]).normalized()
	var right := P[Ragdoll.HIP_R] - P[Ragdoll.HIP_L]
	right = (right - up * right.dot(up)).normalized()
	var pel := Basis(right, up, right.cross(up).normalized())
	var cr := P[Ragdoll.SH_R] - P[Ragdoll.SH_L]
	var cu := (P[Ragdoll.HEAD] - P[Ragdoll.CHEST]).normalized().lerp(up, 0.6).normalized()
	cr = (cr - cu * cr.dot(cu)).normalized()
	var chb := Basis(cr, cu, cr.cross(cu).normalized())
	var spb := Basis(pel.get_rotation_quaternion().slerp(chb.get_rotation_quaternion(), 0.5))
	var hu := (P[Ragdoll.HEAD] - P[Ragdoll.CHEST]).normalized()
	var hr := (cr - hu * cr.dot(hu)).normalized()
	var hb := Basis(hr, hu, hr.cross(hu).normalized())
	var root := Basis()
	G[0] = root
	G[PELVIS] = pel
	G[SPINE] = spb
	G[CHEST] = chb
	G[NECK] = Basis(chb.get_rotation_quaternion().slerp(hb.get_rotation_quaternion(), 0.5))
	G[HEAD] = hb
	G[JAW] = hb
	_limb_basis(G, UA_L, P[Ragdoll.SH_L], P[Ragdoll.EL_L], P[Ragdoll.HA_L], chb, false)
	_limb_basis(G, UA_R, P[Ragdoll.SH_R], P[Ragdoll.EL_R], P[Ragdoll.HA_R], chb, false)
	_limb_basis(G, TH_L, P[Ragdoll.HIP_L], P[Ragdoll.KN_L], P[Ragdoll.FT_L], pel, true)
	_limb_basis(G, TH_R, P[Ragdoll.HIP_R], P[Ragdoll.KN_R], P[Ragdoll.FT_R], pel, true)
	if first:
		for i in range(NMAIN):
			_rd_fix.append(((G[i] as Basis).orthonormalized().inverse() * (_glob[i] as Transform3D).basis.orthonormalized()).get_rotation_quaternion())
	# Once down, what muscles held lets go: the head rolls over, feet drop, hands open.
	var loose := smoothstep(0.0, 1.0, (rd.t - 0.1) / 0.9)
	var nod := smoothstep(0.0, 1.0, (rd.t - rd.landed - 0.15) / 1.1) if rd.landed >= 0.0 else 0.0
	for i in range(NMAIN):
		var fix: Quaternion = _rd_fix[i]
		if i == FT_L or i == FT_R:
			fix = fix.slerp(Quaternion.from_euler(Vector3(-0.6, 0.0, 0.0)), loose)
		elif i == HA_L or i == HA_R:
			fix = fix.slerp(Quaternion.from_euler(Vector3(0.3, 0.0, 0.0)), loose)
		elif i == HEAD or i == JAW:
			fix = Quaternion(Vector3.UP, _rd_nod * nod) * fix.slerp(Quaternion(), loose)
		elif i == NECK:
			fix = Quaternion(Vector3.UP, _rd_nod * nod * 0.5) * fix.slerp(Quaternion(), loose)
		G[i] = (G[i] as Basis).orthonormalized() * Basis(fix)
	_rd_q.resize(NMAIN)
	for i in range(NMAIN):
		var par: int = _parent[i]
		var pb: Basis = G[par] if par >= 0 else Basis()
		_rd_q[i] = Quaternion((pb.transposed() * (G[i] as Basis)).orthonormalized())
	_rd_q[JAW] = Quaternion(Vector3.RIGHT, -0.12 * loose)
	_rd_pelvis = P[Ragdoll.PELVIS]


func _limb_basis(G: Array, b0: int, a: Vector3, m: Vector3, e: Vector3, ref: Basis, leg: bool) -> void:
	var d1 := (m - a).normalized()
	var d2 := (e - m).normalized()
	var y := -d1
	var fp := d2 - d1 * d2.dot(d1)
	# The axis the joint bends on. A straight limb does not show it, so it keeps the one it had.
	var had: Vector3 = _rd_hinge.get(b0, ref.x)
	had = (had - y * had.dot(y)).normalized()
	var x := had
	if fp.length() > 0.02:
		var now := y.cross(fp * (1.0 if leg else -1.0)).normalized()
		x = had.lerp(now, smoothstep(0.05, 0.35, fp.length()) * (1.0 if not _rd_hinge.has(b0) else 0.35))
		x = (x - y * x.dot(y)).normalized() if x.length() > 0.1 else had
	_rd_hinge[b0] = x
	var z := x.cross(y).normalized()
	var g0 := Basis(x, y, z)
	var y1 := -d2
	var z1 := x.cross(y1).normalized()
	var x1 := y1.cross(z1).normalized()
	var g1 := Basis(x1, y1, z1)
	G[b0] = g0
	G[b0 + 1] = g1
	G[b0 + 2] = g1
