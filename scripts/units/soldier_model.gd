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
const WeaponHold = preload("res://scripts/units/weapon_hold.gd")

const NB := 47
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
var gears: Array = []  # what hangs on him, one mesh for each level of detail (Gear)
var body_id := ""
var pieces := PackedStringArray()
var _sling_mi: MeshInstance3D
var near_always := false  # in the inventory's window: always the full body
var on_stage := false  # in the main menu: never saves steps when half of him is outside the picture
var _fallen_gun: Node3D = null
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
var hold: WeaponHold  # where the weapon is and how the hands close round it
var _fingers_stale := true
var look: Dictionary = {}
var lod := 1
var height_fn: Callable  # terrain height (x, z) -> y, for feet and the ragdoll
var on_step: Callable  # told of every step he takes, with his speed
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
var _gun_heard := "carry"
var _german := true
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
var _soot := 0.0  # from shells and fires near him; it stays
var _gore := 0.0  # blood on his hands and front, his own or another's
var _helmet_mud := 0.0  # smeared on against the shine
var _fade := 0.5  # how long the sun has had his uniform
## Shared high-fluidity additive & spring-damped animation layer (reused with Main Menu).
var _fluid_anim: SoldierAnimator

# --- captured movement (ClipLibrary.move): replaces the calculated body where there is a clip
static var use_clips := true
var _clip_src := ""  # what drives the body now; "" = the calculated pose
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
var _hold_from: Array = []
var _prop_kind := ""
var _prop_side := 1
static var _props := {}
static var _shared_anim_cfg: SoldierAnimConfig


## Draws only the parts of a man that something close in front hides (wheat, reeds, a bush), as a
## faint shape with a brighter rim. Walls and houses farther off still hide him.
const OUTLINE := """
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, shadows_disabled, cull_back;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
void fragment() {
	vec4 p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	float gap = -VERTEX.z + p.z / p.w;
	float rim = 1.0 - abs(dot(normalize(NORMAL), VIEW));
	ALBEDO = vec3(1.0, 0.52, 0.2);
	ALPHA = smoothstep(0.4, 0.55, gap) * (1.0 - step(2.6, gap)) * (0.05 + 0.42 * rim * rim);
}
"""
static var _outline_mat: ShaderMaterial


func set_outline(on: bool) -> void:
	if on and _outline_mat == null:
		var sh := Shader.new()
		sh.code = OUTLINE
		_outline_mat = ShaderMaterial.new()
		_outline_mat.shader = sh
	for m in meshes:
		m.material_overlay = _outline_mat if on else null


const BareArms = preload("res://scripts/units/bare_arms.gd")
var sleeves := 0  # see BareArms.CUT
var suit := ""  # his uniform, a key of Wardrobe.SUITS


func _pick_sleeves() -> int:
	var u := fposmod(float(_seed) * 0.61803 + 0.37, 1.0)  # its own draw: nothing else about him changes
	var bare := Wardrobe.bare(suit, 0.50 if _german else 0.36)
	return 0 if u >= bare else (2 if u < bare * 0.55 else 1)


func build(faction: Dictionary, weapon_type: String, role: String, extra: Dictionary = {}) -> void:
	set_physics_process(false)
	_seed = int(extra.get("seed", randi()))
	fresh = bool(extra.get("fresh", true))
	_rng.seed = _seed
	var rank: String = extra.get("rank", "private")
	look = BodyMesh.look_for(faction, role, weapon_type, rank, _rng)
	_german = str(faction.get("id", "germany")) == "germany"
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
	skel.set_bone_pose_scale(HEAD, HEAD_SIZE)
	var mat := BodyMesh.material()
	# ALWAYS use HQ AI soldier meshes across ALL LODs (LOD0 full 22k-tri, LOD1 & LOD2 lightweight 3k-tri).
	# Never silently fall back to the primitive thin-box body!
	look["other_face"] = (_seed >> 3) % 2 == 1
	look["face"] = (_seed >> 4) % 2
	var hid := BodyMesh.hq_id(look)
	var hq_body: ArrayMesh = BodyMesh.hq_body(hid) if hid != "" else null
	var hq_lod1: ArrayMesh = BodyMesh.hq_body_lod1(hid) if hid != "" else null
	if hq_body == null and hq_lod1 != null:
		hq_body = hq_lod1
	if hq_lod1 == null and hq_body != null:
		hq_lod1 = hq_body
	body_id = hid
	# Nobody gave him a uniform (menus, ghosts): one that goes with his job.
	var dressed := {}
	if extra.has("suit"):
		suit = extra["suit"]
		if not extra.has("pieces"):
			dressed = {"suit": suit}
	elif not extra.has("pieces"):
		dressed = Wardrobe.dress("de" if _german else "su", role, rank, String(extra.get("depot", "line")), _seed)
		suit = dressed["suit"]
	if BodyMesh._winter_coat >= 0.01:
		suit = ""
	# Buttoned at the wrist, turned up below the elbow or rolled above it: every man as he likes, except an officer.
	var warm_day: bool = fresh and hid != "" and BodyMesh._winter_coat < 0.01 and rank != "officer"
	sleeves = int(extra.get("sleeves", _pick_sleeves() if warm_day else 0))
	_rng.randi()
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
			mi.mesh = hq_lod1 if sleeves == 0 else BareArms.body(hq_lod1, hid + "_lod1", sleeves, true)
			mi.material_override = null
			mi.set_meta("hq", true)
		else:
			mi.mesh = BodyMesh.mesh_for(look, faction, l)
			mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if l < 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		skel.add_child(mi)
		mi.skeleton = NodePath("..")
		mi.visible = l == 0
		if fresh and l == 0 and hq_body != null:
			mi.mesh = BodyMesh.handless(hid) if sleeves == 0 else BareArms.body(BodyMesh.handless(hid), hid, sleeves, false)
			hand_mi = MeshInstance3D.new()
			hand_mi.mesh = load("res://assets/models/soldiers/hands.res") if sleeves == 0 else BareArms.arms(sleeves)
			hand_mi.material_override = BodyMesh.hand_material()
			hand_mi.skin = _skin
			mi.add_child(hand_mi)
			hand_mi.skeleton = NodePath("../..")
		meshes.append(mi)
		var gm := MeshInstance3D.new()
		gm.skin = _skin
		gm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if l == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.add_child(gm)
		gm.skeleton = NodePath("../..")
		gears.append(gm)
	if extra.has("pieces"):
		wear(extra["pieces"])
	else:  # nobody issued him anything: the usual kit of his job (menus, ghosts)
		var std := Inventory.new()
		var gun_id := Gear.gun_id(String(extra.get("weapon_name", "")))
		std.issue("de" if _german else "su", role, rank, gun_id, 0, 0 if role in ["crew", "medic"] else 1, "m24" if _german else "rgd33", [], _rng, dressed)
		wear(std.pieces())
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
	hold = WeaponHold.new()
	hold.setup(self, gun_def)
	# Every man a little different: height, build, the tone of his uniform and skin.
	_height_scale = _rng.randf_range(0.95, 1.05) * TACTICAL_SCALE
	var girth := _rng.randf_range(0.96, 1.08)
	scale = Vector3(girth, 1.0, girth) * _height_scale
	_home = transform
	var tone := _rng.randf_range(0.9, 1.08)
	var cloth := Color(tone * _rng.randf_range(0.97, 1.03), tone * _rng.randf_range(0.97, 1.03), tone * _rng.randf_range(0.96, 1.04))
	var skin_t := _rng.randf_range(0.82, 1.08)
	var skin := Color(skin_t, skin_t * _rng.randf_range(0.96, 1.0), skin_t * _rng.randf_range(0.92, 1.0))
	_mud = _rng.randf_range(0.16, 0.38)  # nobody comes to this battle clean
	_soot = _rng.randf_range(0.0, 0.14)
	_dust = _rng.randf_range(0.0, 0.25)
	# Issued at different times, washed and bleached differently; older field-grey trousers match the tunic.
	var fade := _rng.randf()
	var warm := _rng.randf_range(-0.05, 0.06)
	var hq_cloth := Color(lerpf(0.84, 1.2, fade) * (1.0 + warm), lerpf(0.86, 1.18, fade), lerpf(0.86, 1.08, fade) * (1.0 - warm),
		_rng.randf_range(0.55, 1.0) if _rng.randf() < 0.45 else _rng.randf_range(0.0, 0.2))
	var tan_k := _rng.randf_range(0.84, 1.06)
	var hq_skin := Color(tan_k, tan_k * _rng.randf_range(0.955, 1.0), tan_k * _rng.randf_range(0.92, 1.0), _rng.randf_range(0.25, 0.75) if _rng.randf() < 0.5 else 0.0)
	_helmet_mud = _rng.randf_range(0.5, 0.9) if _rng.randf() < 0.3 else 0.0
	if not ("de_helmet" in pieces or "su_helmet" in pieces or "su_helmet36" in pieces):
		_helmet_mud = 0.0  # steel shines, cloth does not
	_fade = fade
	for mi in meshes:
		if mi.has_meta("hq"):
			mi.set_instance_shader_parameter("cloth_tint", hq_cloth)
			mi.set_instance_shader_parameter("skin_tint", hq_skin)
			if hand_mi != null:
				var own := BareArms.skin(hid)
				hand_mi.set_instance_shader_parameter("skin_tint", Color(hq_skin.r * own.r, hq_skin.g * own.g, hq_skin.b * own.b, hq_skin.a))
			continue
		mi.set_instance_shader_parameter("cloth_tint", cloth)
		mi.set_instance_shader_parameter("skin_tint", skin)
	var side_id := "de" if _german else "su"
	var sewn := int(extra.get("badge", Wardrobe.badge(side_id, suit, Wardrobe.arm_of(side_id, role, String(extra.get("arm", ""))), rank, _seed)))
	if BodyMesh._winter_coat >= 0.01:
		sewn = 0
	# Drawn from his number, not from _rng, so that nothing else about him changes.
	var dice := RandomNumberGenerator.new()
	dice.seed = _seed * 7919 + 13
	var plain_man: bool = fresh and rank != "officer" and BodyMesh._winter_coat < 0.01
	var own := Vector4(dice.randf_range(0.45, 1.0) if plain_man and dice.randf() < 0.55 else 0.0,
			1.0 if plain_man and dice.randf() < 0.13 else 0.0, 1.0 if plain_man and dice.randf() < 0.13 else 0.0, dice.randf())
	for mi in meshes:
		if mi.has_meta("hq"):
			mi.set_instance_shader_parameter("own", own)
			Wardrobe.paint(mi, suit, _seed, sewn)
	for gm in gears:
		gm.set_instance_shader_parameter("cloth_tint", hq_cloth)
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


## Earth and soot thrown over him by a shell.
func spatter(mud: float, soot: float) -> void:
	_mud = clampf(_mud + mud, 0.0, 0.95)
	_soot = clampf(_soot + soot, 0.0, 0.62)
	_apply_env()


func add_gore(amount: float) -> void:
	_gore = clampf(_gore + amount, 0.0, 1.0)
	_apply_env()


## Shows exactly these pieces on him (Inventory.pieces).
func wear(what: PackedStringArray) -> void:
	pieces = what
	for l in range(gears.size()):
		gears[l].mesh = Gear.mesh(body_id, what, l > 0)
		if meshes[l].has_meta("hq"):
			meshes[l].set_instance_shader_parameter("tuck", Gear.tuck(body_id, what))


## A second weapon across the back, "" = none.
func sling(item: String) -> void:
	if item == "":
		if _sling_mi != null:
			_sling_mi.visible = false
		return
	if _sling_mi == null:
		var at := BoneAttachment3D.new()
		at.bone_idx = CHEST
		skel.add_child(at)
		_sling_mi = MeshInstance3D.new()
		_sling_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		at.add_child(_sling_mi)
	var def := Gear.gun_def(item)
	_sling_mi.visible = true
	_sling_mi.mesh = def["mesh"]
	_sling_mi.material_override = null if def.get("hq", false) else BodyMesh.material()
	_sling_mi.transform = Gear.sling_place(body_id, pieces, def)


## Another weapon in his hands.
func set_weapon(wname: String, type: String) -> void:
	gun_def = WeaponMesh.get_weapon(wname, type)
	gun_mi.mesh = gun_def["mesh"]
	gun_mi.material_override = null if gun_def.get("hq", false) else BodyMesh.material()
	hold = WeaponHold.new()
	for c in gun_mi.get_children():
		gun_mi.remove_child(c)
		c.queue_free()
	hold.setup(self, gun_def)
	look["weapon"] = type


## Somebody took the weapon that lies beside him.
func take_fallen_gun() -> void:
	if is_instance_valid(_fallen_gun):
		_fallen_gun.queue_free()
	gun_mi.visible = false
	_gun_vis = false


func add_dust(amount: float) -> void:
	_dust = clampf(_dust + amount, 0.0, 1.0)
	_apply_env()


func set_burning(amount: float) -> void:
	_burn = clampf(amount, 0.0, 1.0)
	_apply_env()


func _apply_env() -> void:
	if hand_mi != null:
		hand_mi.set_instance_shader_parameter("weather", Vector4(_mud, _wet, _dust, maxf(_burn, _soot)))
		hand_mi.set_instance_shader_parameter("marks", Vector4(_dark, _gore, fposmod(_seed * 0.0137, 1.0), _fade * 0.6))
	for mi in meshes:
		if mi.has_meta("hq"):
			mi.set_instance_shader_parameter("weather", Vector4(_mud, _wet, _dust, maxf(_burn, _soot)))
			mi.set_instance_shader_parameter("marks", Vector4(_dark, _gore, fposmod(_seed * 0.0137, 1.0), _fade * 0.6))
			continue
		mi.set_instance_shader_parameter("dark", _dark)
		mi.set_instance_shader_parameter("mud", _mud)
		mi.set_instance_shader_parameter("wet", _wet)
		mi.set_instance_shader_parameter("dust", _dust)
		mi.set_instance_shader_parameter("burn", _burn)
	for gm in gears:
		gm.set_instance_shader_parameter("weather", Vector4(_mud, _wet, _dust, maxf(_burn, _soot * 0.5)))
		gm.set_instance_shader_parameter("dark", _dark)
		gm.set_instance_shader_parameter("smear", _helmet_mud)
	if gun_mi != null and gun_mi.material_override != null:
		gun_mi.set_instance_shader_parameter("dark", _dark * 0.6)
		gun_mi.set_instance_shader_parameter("wet", _wet * 0.5)


## A small dark stain where he was hit.
func bleed(region: String) -> void:
	var g := BodyMesh.rest_globals()
	var p: Vector3
	match region:
		"head": p = Vector3(0.05, 1.56, -0.07)
		"arm_l": p = g[BodyMesh.FA_L]
		"arm_r": p = g[BodyMesh.FA_R]
		"leg_l": p = g[BodyMesh.TH_L].lerp(g[BodyMesh.SH_L], 0.74)
		"leg_r": p = g[BodyMesh.TH_R].lerp(g[BodyMesh.SH_R], 0.74)
		"torso": p = Vector3(randf_range(-0.12, 0.12), randf_range(1.05, 1.35), -0.12)
		_: return
	for mi in meshes:
		if mi.has_meta("hq"):
			mi.set_instance_shader_parameter("wound", Vector4(p.x, p.y, p.z, 0.075 if region == "head" else randf_range(0.10, 0.14) if region == "torso" else randf_range(0.075, 0.105)))


## The white strip round a hurt limb (or his chest): 0 none, 1 tied. It stays when he falls.
func set_band(region: String, on: float) -> void:
	match region:
		"arm_l": _bands.x = on
		"arm_r": _bands.y = on
		"leg_l": _bands.z = on
		"leg_r": _bands.w = on
		"torso": _chest_band = on
		_: return
	for mi in meshes:
		if mi.has_meta("hq"):
			mi.set_instance_shader_parameter("bands", _bands)
			mi.set_instance_shader_parameter("chest_band", _chest_band)


var _bands := Vector4.ZERO
var _chest_band := 0.0


func mud_level() -> float:
	return _mud


# ---------------------------------------------------------------- events

## A shot leaves the muzzle: recoil, and a bolt action has to be worked afterwards.
func on_fire() -> void:
	_recoil = 1.0
	hold.on_fire()
	if bool(gun_def.get("bolt_action", false)):
		_bolt = -0.25  # a short pause before the hand goes to the bolt


func hit(region: String, dir_world: Vector3) -> void:
	_hit_t = 0.55
	_hit_region = region
	bleed(region)
	_hit_dir = _to_model_dir(dir_world)
	_jaw = maxf(_jaw, 0.8)


func shout(t := 1.2) -> void:
	_shout = maxf(_shout, t)


## Fall with physics: dead, or wounded (he takes his body back after a moment).
## dir_world is the bullet's direction, or for a blast the direction away from it.
## A bullet hardly moves a man: what fells him is that his body stops holding him up.
func fall(region: String, dir_world: Vector3, blast: float, dead: bool, body_vel := Vector3.ZERO) -> void:
	bleed(region)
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


## His right eye as he holds his head now, for looking out of it.
func eye_world() -> Vector3:
	if follow_pivot and _between and not top_level:
		# hide_head() shrinks the mesh, not the distance from the neck to the eye.
		var head := skel.get_bone_global_pose(HEAD).orthonormalized()
		return skel.global_transform * (head * WeaponHold.EYE)
	if _glob.size() > HEAD and _glob[HEAD] != null:
		return global_transform * ((_glob[HEAD] as Transform3D) * WeaponHold.EYE)
	return global_position + Vector3(0, 1.1, 0)


var _bead := Vector3.INF
var _bead_of: Mesh


var view_look := Vector3.INF  # where the player looks through this man's own eyes
var view_ads := 0.0           # 1 = behind the sights
var view_lean := 0.0          # -1..1 manual Q/E lean
var view_melee := 0.0         # >0 during bayonet/buttstroke lunge
var view_braced := false
var view_breath := false
var view_wounded := false
var view_inspect := 0.0
var view_bandage := 0.0
var view_grenade := 0.0


## In the weapon's own space: where the eye is when it looks over the sights.
func view_point() -> Vector3:
	var bead := _find_bead()
	var at: Vector3 = hold.d.get("eye", Vector3(0.0, 0.05, 0.32))
	var heavy: bool = hold.type in ["mg", "atr"]
	# Lying down the arms reach less far; the big feed cover of a machine gun wants the eye a little higher.
	return Vector3(0.0, bead.y + (0.014 if heavy else -0.005), at.z + (0.10 if _last_pose in ["prone", "crawl"] and not heavy else 0.15))


## The tip of the front sight: the highest point of the weapon near its muzzle.
func _find_bead() -> Vector3:
	if _bead_of != gun_mi.mesh:
		_bead_of = gun_mi.mesh
		_bead = Vector3.INF
		var z := -float(gun_def.get("muzzle", 0.75))
		for k in gun_mi.mesh.get_surface_count():
			for v: Vector3 in gun_mi.mesh.surface_get_arrays(k)[Mesh.ARRAY_VERTEX]:
				if v.z > z - 0.02 and v.z < z + 0.12 and absf(v.x) < 0.012 and (_bead == Vector3.INF or v.y > _bead.y):
					_bead = v
	return Vector3(0.0, 0.05, -0.7) if _bead == Vector3.INF else _bead


## Nobody sees his own head, nor what sits on it.
func hide_head(on: bool) -> void:
	skel.set_bone_pose_scale(HEAD, Vector3.ONE * 0.001 if on else HEAD_SIZE)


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
	g.mesh = gun_def["mesh"]
	g.material_override = gun_mi.material_override
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(g)
	if g.material_override != null:
		g.set_instance_shader_parameter("dark", 0.15)
	g.start(global_transform * gun_mi.transform, gun_def, vel, _height_scale, height_fn, _blocked, sound)
	_fallen_gun = g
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
const BETWEEN_DIST := 95.0
var _between := false
var follow_pivot := false
var _headless := DisplayServer.get_name() == "headless"
var _walks := false
var _pic_q: Array = []      # the last two poses
var _pic_pel := [Vector3.ZERO, Vector3.ZERO]
var _pic_xf := [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _pic_gun := [Transform3D.IDENTITY, Transform3D.IDENTITY]


func _keep_picture() -> void:
	if near_always or lod > 1 or not is_inside_tree() or _cam == null or global_position.distance_to(_cam_pos) > BETWEEN_DIST or _headless:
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


## Drops an arm signal that somebody taking him over would otherwise find frozen in the air.
func drop_gestures() -> void:
	_signal_t = -1.0


## The man was put somewhere else: forget where he was drawn last.
func snap_home() -> void:
	if top_level:
		return
	_between = false
	transform = _home


func _process(_delta: float) -> void:
	if not _between:
		return
	var f := Engine.get_physics_interpolation_fraction()
	var a: Array = _pic_q[0]
	var b: Array = _pic_q[1]
	for i in range(NMAIN):
		skel.set_bone_pose_rotation(i, (a[i] as Quaternion).slerp(b[i], f))
	skel.set_bone_pose_position(PELVIS, (_pic_pel[0] as Vector3).lerp(_pic_pel[1], f))
	var drawn := (_pic_xf[0] as Transform3D).interpolate_with(_pic_xf[1], f)
	# The player's pivot already follows the interpolated camera anchor. Blending its
	# old world positions again makes the torso alternate between two depths.
	# A falling man has left his pivot (top_level) and has no parent in space to follow: asking for one closes the exported game.
	if follow_pivot and not top_level:
		drawn.origin = get_parent_node_3d().to_global(_home.origin)
	global_transform = drawn
	if gun_mi != null and gun_mi.visible:
		gun_mi.transform = (_pic_gun[0] as Transform3D).interpolate_with(_pic_gun[1], f)


## For the men of the main menu, whom one watches from close by and at the edge of the picture: every
## step is drawn, and nothing of him is left out while he leans or reaches out of his own box.
func go_on_stage() -> void:
	on_stage = true
	for mi in meshes + gears:
		(mi as MeshInstance3D).extra_cull_margin = 1.2


## Picks the mesh detail and how often to animate, by distance to the camera.
func _choose_lod() -> int:
	if near_always:
		if lod != 0:
			lod = 0
			for i in range(3):
				if i < meshes.size():
					meshes[i].visible = (i == 0)
		return 1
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
	if not on_screen and d > 4.0 and not on_stage:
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
	if not moving or speed < 0.05:
		_speed_s = move_toward(_speed_s, 0.0, dt * 20.0)
	else:
		_speed_s = lerpf(_speed_s, speed, 1.0 - exp(-dt * 8.5))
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
			if sound != null:
				sound.foley("bodyfall", global_position, -10.0)
		_rustle(-8.0)
		_last_pose = pose
	_transition += dt
	if _dust_cool > 0.0:
		_dust_cool -= dt
		if _dust_cool <= 0.0 and fx != null:
			fx.dust_puff(global_transform * Vector3(0, 0.1, -0.5), 0.8)
			add_dust(0.08)
	_pelvis_tgt = Vector3(0.0, STAND_HIP, 0.0)
	if g != _gun_heard:
		if g == "aim" and sound != null and lod < 2:  # the rifle comes up
			sound.foley("handle", global_position + Vector3(0, 1.2, 0), -13.0)
			sound.foley("cloth", global_position + Vector3(0, 1.2, 0), -11.0)
		_gun_heard = g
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
	if a0 != a1 and _speed_s > 0.12 and pose in ["stand", "crouch", "drag", "throw", "crawl", "prone"]:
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
	if _last_pose in ["prone", "crawl", "down"]:
		sound.foley("crawl", global_position, -9.0)
		if _rng.randf() < 0.3:
			sound.foley(_kit_sound(), global_position, -17.0)
		return
	sound.footstep(global_position, s, _german, _wet > 0.4, _last_pose == "crouch", _seed)
	if on_step.is_valid():
		on_step.call(s)


func _kit_sound() -> String:
	return "kit_de" if _german else "kit_su"


## Getting up, kneeling, going down: wool, leather and whatever hangs on the belt.
func _rustle(db: float) -> void:
	if sound == null or lod == 2:
		return
	var at := global_position + Vector3(0.0, 0.8, 0.0)
	sound.foley("cloth", at, db)
	sound.foley("strap", at, db - 4.0)
	sound.foley(_kit_sound(), at, db - 3.0)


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
		if pose in ["prone", "crawl"] and _gun_mode != "reload":
			_gun_mode = "prone_aim"
		if pose in ["prone", "crawl"]:
			_pa(NECK, 0.05)
			_pa(HEAD, 0.05, 0.0, 0.15)
		else:
			_pa(NECK, -0.12)  # the rest of the way to the sight: weapon_hold.gd
		# Shaking hands with low morale or under fire
		# and slower, wider, with his breath when he is spent, hurt or new to it.
		var tired: float = p.get("tired", 0.0)
		var green: float = 1.0 - float(p.get("skill", 0.5))
		var hurt := 1.0 if String(p.get("wound", "")).begins_with("arm") else 0.0
		_sway = Vector2(sin(_t * 9.0 + 1.0), sin(_t * 7.3)) * (0.002 + 0.004 * green + 0.02 * maxf(low_morale, fear * 0.6) + 0.012 * hurt)
		_sway += Vector2(0.35 * sin(_t * 1.5), sin(_t * 3.1)) * (0.003 + 0.022 * tired + 0.005 * green + 0.008 * hurt)
		if p.has("rest") or pose in ["prone", "crawl"]:
			_sway *= 0.35
		if pose in ["stand", "crouch", "kneel"] and type != "pistol":
			# Lean into the weapon; turn the shoulders a little
			if type not in ["mg", "atr"] or p.has("rest"):
				_pa(CHEST, -0.10, -0.30)
				_pa(SPINE, -0.10, -0.26)
				_pa(PELVIS, 0.0, 0.1)
		elif type == "pistol" and pose in ["stand", "crouch", "kneel"]:
			# Side on, arm straight out
			_pa(CHEST, 0.0, 0.42)
			_pa(SPINE, 0.0, 0.34)
			_pa(NECK, 0.0, -0.38)
			_pa(HEAD, 0.0, -0.36)
	elif g == "carry" and pose in ["prone", "crawl"]:
		_gun_mode = "prone_carry"
	elif g == "carry" and pose == "crouch":
		_gun_mode = "low"
	if p.get("mg_deployed", false) and _gun_mode != "reload":
		_gun_mode = "prone_aim"
	if _gun_mode in ["aim", "carry", "low", "prone_aim", "prone_carry", "reload"]:
		_ik_arms = [true, true]
	elif _gun_mode == "holster":
		_ik_arms = [false, false]
	if _gun_mode == "slung" or _gun_mode == "none":
		_ik_arms = [_ik_arms[0] and pose in ["drag", "treat"], _ik_arms[1] and pose in ["drag", "treat"]]
	# Recoil and the bolt
	_recoil = maxf(0.0, _recoil - dt * (9.0 if type in ["smg", "mg"] else 5.0))
	if _bolt > -1.0:
		_bolt += dt / 0.85
		if _bolt >= 1.0:
			_bolt = -1.0
			if sound != null and lod < 2:
				sound.foley("bolt_de" if _german else "bolt", global_position + Vector3(0, 1.4, 0), -8.0)
				if _rng.randf() < 0.5:
					sound.foley("casing", global_position, -18.0)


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
	for i in range(NMAIN):  # the fingers go on from where they were (WeaponHold.fingers)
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
		var fear: float = p.get("fear", 0.0)
		if fear > 0.05 and _speed_s < 0.5:  # he shakes; it comes and goes
			var f := fear * (0.6 + 0.4 * sin(_t * 1.3 + _seed))
			var j := Vector3(sin(_t * 53.0 + _seed), sin(_t * 47.0 + 1.7 * _seed), sin(_t * 61.0)) * 0.014 * f
			_q[CHEST] = (_q[CHEST] as Quaternion) * Quaternion.from_euler(j)
			_q[HEAD] = (_q[HEAD] as Quaternion) * Quaternion.from_euler(-j * 1.6)
			_hips_up += 0.003 * f * sin(_t * 41.0)
		var slam: float = p.get("slam", 0.0)
		if slam > 0.0:  # thrown back against it, his head after him
			var hit := sin(minf(1.0, (1.0 - slam) * 2.2) * PI) if slam > 0.55 else 0.0
			_q[SPINE] = (_q[SPINE] as Quaternion) * Quaternion.from_euler(Vector3(0.16 * slam, 0.0, 0.0))
			_q[HEAD] = (_q[HEAD] as Quaternion) * Quaternion.from_euler(Vector3(0.22 * hit, 0.0, 0.0))
			_hips_up -= 0.05 * slam
		if bool(p.get("suppressed", false)):
			# Soldier ducks lower and tightens shoulders under sustained fire (stronger during bullet flinch!)
			var fl: float = float(p.get("flinch_w", 0.0))
			var d_mul := 1.0 + fl * 0.95
			_q[SPINE] = (_q[SPINE] as Quaternion) * Quaternion.from_euler(Vector3(-0.16 * d_mul, 0.0, 0.0))
			_q[CHEST] = (_q[CHEST] as Quaternion) * Quaternion.from_euler(Vector3(-0.12 * d_mul, 0.0, 0.0))
			_q[HEAD] = (_q[HEAD] as Quaternion) * Quaternion.from_euler(Vector3(0.14 * d_mul, 0.0, 0.0))
			_q[UA_L] = (_q[UA_L] as Quaternion) * Quaternion.from_euler(Vector3(0.18 * d_mul, 0.0, 0.12))
			_q[UA_R] = (_q[UA_R] as Quaternion) * Quaternion.from_euler(Vector3(0.18 * d_mul, 0.0, -0.12))
		# Prone firing arc: legs & pelvis stay 100% locked on the ground while upper torso/head/rifle track target!
		var pyaw: float = float(p.get("prone_aim_yaw", 0.0))
		if absf(pyaw) > 0.01 and String(p.get("pose", "")) == "prone":
			_q[SPINE] = (_q[SPINE] as Quaternion) * Quaternion(Vector3.UP, pyaw * 0.38)
			_q[CHEST] = (_q[CHEST] as Quaternion) * Quaternion(Vector3.UP, pyaw * 0.42)
			_q[NECK] = (_q[NECK] as Quaternion) * Quaternion(Vector3.UP, pyaw * 0.12)
			_q[HEAD] = (_q[HEAD] as Quaternion) * Quaternion(Vector3.UP, pyaw * 0.08)
	var twist := float(p.get("twist", 0.0))
	if absf(twist) > 0.01:
		# Hips and legs go one way, shoulders and weapon another.
		_q[SPINE] = (_q[SPINE] as Quaternion) * Quaternion(Vector3.UP, twist * 0.42)
		_q[CHEST] = (_q[CHEST] as Quaternion) * Quaternion(Vector3.UP, twist * 0.48)
		_q[NECK] = (_q[NECK] as Quaternion) * Quaternion(Vector3.UP, twist * 0.10)
	if use_clips and not first and _rd_w < 0.05:
		_straight_back(p)
	if p.has("sit"):
		_sit(p["sit"])
	if p.has("fight"):
		_fight(p["fight"], dt)
	_fix_bayonet(bool(p.get("bayonet", false)))
	if p.has("bend"):  # leaning over something
		var bend: float = p["bend"]
		# From the hips, the back stays nearly straight: a tunic folds there, not across the chest.
		var hip := Quaternion(Vector3.RIGHT, -0.58 * bend)
		_q[PELVIS] = (_q[PELVIS] as Quaternion) * hip
		for th in [TH_L, TH_R]:
			_q[th] = hip.inverse() * (_q[th] as Quaternion)
		_q[SPINE] = (_q[SPINE] as Quaternion) * Quaternion(Vector3.RIGHT, -0.24 * bend)
		_q[CHEST] = (_q[CHEST] as Quaternion) * Quaternion(Vector3.RIGHT, -0.18 * bend)
	if fresh and lod < 2 and _speed_s < 0.3 and String(p.get("pose", "stand")) in ["stand", "crouch", "kneel"]:
		_bearing(dt)
		_breathe(dt)
	_fk(0, NMAIN)
	if lod < 2 and _rd_w <= 0.0 and not p.has("sit") and String(p.get("pose", "stand")) in ["stand", "crouch", "drag"]:
		_clear_body(dt)
	if _clip_fade < 1.0 and _rd_w <= 0.0:
		# Between two captured movements a leg may pass under the ground: he is lifted that much.
		var deep := 0.0
		for i in [SH_L, SH_R, FT_L, FT_R]:
			deep = maxf(deep, 0.045 - (_glob[i] as Transform3D).origin.y)
		if deep > 0.0:
			_pelvis_cur.y += deep
			_fk(0, NMAIN)
	if p.has("eyes"):
		_eyes_on(p["eyes"], dt, first)
	var cam_d := 0.0 if near_always else (global_position.distance_to(_cam_pos) if _cam != null else 999.0)
	if _rd_w < 0.05 and not _rd_dead:
		var vd_foot: Dictionary = p.get("vault_data", {})
		var vault_airborne: bool = not vd_foot.is_empty() and float(vd_foot.get("t", 0.0)) > 0.12 and float(vd_foot.get("t", 1.0)) < 0.86
		if p.has("afloat") or p.has("fight") or vault_airborne:  # feet clear obstacle/vehicle, disable terrain grounding IK!
			_foot_state = [0, 0]
			_bank = 0.0
		elif lod < 2 and cam_d < FEET_DIST and not height_fn.is_null() and is_inside_tree() and String(p.get("pose", "stand")) in ["stand", "crouch", "kneel", "throw", "treat"] and (_act_whole.is_empty() and _seat_low < 0.05 or _pelvis_cur.y > 0.75):
			_feet(dt, p)
		else:
			_foot_state = [0, 0]
			if _sit_w > 0.0 and lod < 2 and not height_fn.is_null() and is_inside_tree():
				_sit_down()
			if lod < 2 and cam_d < FEET_DIST and not height_fn.is_null() and is_inside_tree() and String(p.get("pose", "stand")) in ["stand", "crouch", "kneel"]:
				_off_the_bank(dt)
			else:
				_bank = 0.0
		_sit_w = 0.0
		_ease_legs(dt)
		hold.far = cam_d >= WorldMetrics.SOLDIER_IK_MAX_DIST
		hold.place(dt, p, first)
		_ease_head(dt)
		if cam_d < WorldMetrics.SOLDIER_IK_MAX_DIST:
			_arm_ik(dt)
		if _prop_kind != "":
			_place_prop(_prop_side)
		_fingers(dt)
	else:
		# Freeze/disable upper-body IK & aim layers during death/ragdoll to prevent mesh stretching
		if gun_mi != null and _rd_dead:
			gun_mi.visible = false
	if fresh and lod == 0 and cam_d < 16.0:
		_living_eyes(dt, p)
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
	if lod == 0 or _fingers_stale:
		for i in range(NMAIN, NB):
			skel.set_bone_pose_rotation(i, _q[i])
		_fingers_stale = false


## Sitting on a seat, or standing with bent knees at a gun: hips at a given height, feet on the floor.
## s: hip (height), feet (how far in front of the hips), wide (each foot from the middle), lean (forward), w (how far down he is).
## Hand to hand: feet apart, knees bent, the body goes with the blow.
var _fight_w := Vector3.ZERO  # lean forward, turn, how low
func _fight(f: Dictionary, dt: float) -> void:
	var u: float = f["u"]
	var back := smoothstep(0.0, 0.26, u) * (1.0 - smoothstep(0.26, 0.42, u))
	var out := smoothstep(0.28, 0.46, u) * (1.0 - smoothstep(0.62, 0.95, u))
	var want := Vector3(0.22, -0.30, 0.09)
	match String(f["k"]):
		"thrust":
			want += Vector3(-0.16 * back + 0.42 * out, -0.25 * back + 0.55 * out, 0.02 * back + 0.06 * out)
		"butt":
			want += Vector3(-0.20 * back + 0.30 * out, -0.45 * back + 0.95 * out, 0.02 * out)
		"ward":
			want += Vector3(-0.28 * smoothstep(0.1, 0.42, u) * (1.0 - smoothstep(0.6, 1.0, u)), 0.25 * out, 0.05 * out)
	_fight_w = _fight_w.lerp(want, 1.0 - exp(-dt * 22.0))
	var lean := _fight_w.x
	_pelvis_cur = Vector3(0.0, _pelvis_cur.y - _fight_w.z, -0.10 * lean)
	_q[PELVIS] = Quaternion(Vector3.UP, _fight_w.y * 0.45) * Quaternion(Vector3.RIGHT, -0.30 * lean)
	_q[SPINE] = Quaternion(Vector3.UP, _fight_w.y * 0.30) * Quaternion(Vector3.RIGHT, -0.45 * lean)
	_q[CHEST] = Quaternion(Vector3.UP, _fight_w.y * 0.25) * Quaternion(Vector3.RIGHT, -0.35 * lean)
	_q[NECK] = Quaternion(Vector3.UP, -_fight_w.y * 0.45) * Quaternion(Vector3.RIGHT, 0.40 * lean)
	_q[HEAD] = Quaternion(Vector3.UP, -_fight_w.y * 0.45) * Quaternion(Vector3.RIGHT, 0.40 * lean)
	_fk(0, NMAIN)
	# left foot forward, right foot back
	for side in range(2):
		var th := TH_L if side == 0 else TH_R
		var sx := -1.0 if side == 0 else 1.0
		var foot := Vector3(sx * 0.15, 0.085, -0.30 - 0.14 * maxf(0.0, lean - 0.22) if side == 0 else 0.30)
		var res := _two_bone((_glob[th] as Transform3D).origin, foot, THIGH, SHIN, Vector3(sx * 0.2, 0.1, -1.0), true)
		_set_ik(th, th + 1, -1, res[0], res[1], true)


var _blade: MeshInstance3D
func _fix_bayonet(on: bool) -> void:
	if not on or gun_mi == null:
		if _blade != null:
			_blade.visible = false
		return
	if _blade == null:
		_blade = MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(0.020, 0.30, 0.007)
		_blade.mesh = pm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.40, 0.41, 0.42)
		mat.metallic = 0.85
		mat.roughness = 0.42
		_blade.material_override = mat
		gun_mi.add_child(_blade)
	_blade.visible = true
	_blade.layers = gun_mi.layers
	_blade.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.0, 0.028, -float(hold.d.get("muzzle", 0.76)) - 0.12))


func _sit(s: Dictionary) -> void:
	var w: float = s.get("w", 1.0)
	if w <= 0.0:
		return
	var was: Array = _q.slice(0, NMAIN)
	var lean: float = s.get("lean", 0.05)
	var hip: float = s["hip"]
	var feet: float = s.get("feet", 0.4)
	var wide: float = s.get("wide", 0.12)
	_pelvis_cur = _pelvis_cur.lerp(Vector3(0.0, hip, 0.0), w)
	_q[PELVIS] = Quaternion(Vector3.RIGHT, -0.35 * lean + (0.12 if hip < 0.7 else 0.0))
	_q[SPINE] = Quaternion(Vector3.RIGHT, -0.40 * lean - 0.04)
	_q[CHEST] = Quaternion(Vector3.RIGHT, -0.35 * lean - 0.04)
	_q[NECK] = (was[NECK] as Quaternion).slerp(Quaternion.IDENTITY, 0.6)
	_q[HEAD] = (was[HEAD] as Quaternion) * Quaternion(Vector3.RIGHT, 0.45 * lean if lean < 0.6 else -0.5)
	_fk(0, NMAIN)
	for side in range(2):
		var th := TH_L if side == 0 else TH_R
		var sx := -1.0 if side == 0 else 1.0
		var res := _two_bone((_glob[th] as Transform3D).origin, Vector3(sx * wide, 0.085, -feet), THIGH, SHIN, Vector3(sx * 0.18, 0.7, -1.0), true)
		_set_ik(th, th + 1, -1, res[0], res[1], true)
	if w < 1.0:
		for i in range(NMAIN):
			_q[i] = (was[i] as Quaternion).slerp(_q[i], w)
	for i in [UA_L, FA_L, UA_R, FA_R]:
		_q[i] = was[i]
	if s.get("arms_down", true):
		# arms that hold nothing rest on the thighs
		for side in range(2):
			var ua := UA_L if side == 0 else UA_R
			var sx := -1.0 if side == 0 else 1.0
			_q[ua] = (was[ua] as Quaternion).slerp(Quaternion.from_euler(Vector3(0.45, 0.0, sx * 0.10)), w)
			_q[ua + 1] = (was[ua + 1] as Quaternion).slerp(Quaternion.from_euler(Vector3(0.85, sx * -0.35, 0.0)), w)


## The modelled heads are too wide and deep for the bodies (1:7 instead of 1:7.6). Everything on the head follows.
const HEAD_SIZE := Vector3(0.95, 0.965, 0.94)
var _eyes_q := Quaternion.IDENTITY


## He turns towards a place in the world: chest and neck a little each, the head the rest, and never
## so far that the collar wrings.
func _eyes_on(at: Vector3, dt: float, at_once: bool) -> void:
	var h: Transform3D = _glob[HEAD]
	var to := (skel.global_transform.affine_inverse() * at - h.origin).normalized()
	var now := -h.basis.z.normalized()
	var axis := now.cross(to)
	var want := Quaternion.IDENTITY
	if axis.length() > 0.001:
		want = Quaternion(axis.normalized(), clampf(now.angle_to(to), 0.0, 0.80))
	_eyes_q = want if at_once else _eyes_q.slerp(want, 1.0 - exp(-dt * 3.6)).normalized()
	for part in [[CHEST, 0.34], [NECK, 0.26], [HEAD, 0.40]]:
		var i: int = part[0]
		var pb := (_glob[_parent[i]] as Transform3D).basis.orthonormalized().get_rotation_quaternion()
		_q[i] = (pb.inverse() * Quaternion.IDENTITY.slerp(_eyes_q, part[1]) * pb * (_q[i] as Quaternion)).normalized()
		_fk(CHEST, NMAIN)


# ---------------------------------------------------------------- captured movement

const CLIP_FLAT := ["stand_prone", "run_prone", "kneel_prone", "prone_kneel", "prone_stand"]
var _rise := 0.0
var _rise_v := 0.0
var _corner := 0.0  # leaning out: -1 to his left, 1 to his right
const WALL_ACTS := ["act:wall_hug", "act:peek_side", "act:peek_side_m"]  # turned towards the wall or away from it
var _clip_was := ""
const CLIP_IDLES := ["idle_a", "idle_b", "idle_c", "idle_d"]
const IDLES_ALL := ["idle_a", "idle_dm", "idle_e", "idle_c", "idle_bm", "idle_f", "idle_am", "idle_d", "idle_em", "idle_b", "idle_cm", "idle_fm"]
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
	_stoop = move_toward(_stoop, 1.0 if pose == "crouch" and not gait.is_empty() and ClipLibrary.kind(gait[0]) == "walk" else 0.0, dt * 3.5)
	_run_moods(dt, p)
	var act: String = p.get("act", "")
	var info: Dictionary = SoldierActs.T.get(act, {})
	if String(info.get("part", "all")) != "all" and info.has("legs"):
		_act_whole = SoldierActs.T[info["legs"]]
	else:
		_act_whole = info if info.get("part", "") == "all" else {}
	if act == "get_up" or act == "feed_belt" and _clip_shot in CLIP_FLAT:  # down beside the gun first, then the belt
		_act_whole = {}
	var seats := _between_seats(dt, act in SEATS, pose, p)
	if seats:
		_act_whole = {}
	if not _act_whole.is_empty() or seats:
		_clip_shot = ""
	_act_d += _speed_s * dt / _height_scale
	var vd: Dictionary = p.get("vault_data", {})
	if not vd.is_empty():
		_clip_shot = "vault"
		_clip_shot_t = clampf(float(vd.get("t", 0.0)), 0.0, 1.0)
	elif _clip_shot != "":
		_clip_shot_t += dt / float(ClipLibrary.move(_clip_shot)["secs"])
		# On his feet and already moving off: hand over to the steps.
		if _clip_shot_t >= 1.0 or (going and _clip_shot_t > 0.7 and _clip_shot in ["prone_stand", "prone_kneel"]):
			_clip_shot = ""
	var src := ""
	var loops: Array = []
	var hold := ""
	var legs_only := false
	if seats:
		src = "seats"
	elif not _act_whole.is_empty():
		src = "act:" + String(info.get("legs", act))
	elif _clip_shot != "":
		src = _clip_shot
	elif going:
		loops = gait if not gait.is_empty() else _clip_loops(pose, _speed_s, p)
		if not loops.is_empty():
			src = loops[0]
			if ClipLibrary.kind(src) in ["walk", "run", "sprint"]:
				# Walking faster into a run is one movement; another man's run is another one.
				src = "steps:" + String(loops[1] if ClipLibrary.kind(loops[1]) == "run" else loops[0])
	elif pose in ["stand", "crouch", "kneel"]:
		# Aiming and loading keep the calculated upper body: the clip gives the stance.
		legs_only = _gun_mode in ["aim", "reload"]
		var fear: float = p.get("suppression", 0.0) + maxf(0.0, 40.0 - float(p.get("morale", 80.0)))
		_clip_nervous = fear > (25.0 if _clip_nervous else 40.0)
		if _rise > 0.02 and pose in ["crouch", "kneel"]:
			hold = "kneel_stand"  # half up over his cover: that far into the rising movement
		elif pose == "stand":
			hold = "stance" if legs_only else ("nervous" if _clip_nervous else _stand_idle(p))
		elif legs_only or pose == "kneel":
			hold = "kneel"
		else:
			hold = "duck" if _clip_nervous or p.get("hidden", false) else ("kneel" if _seed % 3 > 0 else "squat")
		src = hold + ("+" if legs_only else "")
	if _clip_out.is_empty():
		_clip_out = _q.slice(0, NMAIN)
		_clip_out_pel = _pelvis_cur
	if src != _clip_src:
		var was_src := _clip_src
		_clip_src = src
		_clip_fade = 0.0
		var by_wall: bool = src in WALL_ACTS or _clip_was in WALL_ACTS
		var rolls: bool = src in ["act:lie_hurt", "act:crawl_hurt"] and _clip_was in ["act:lie_hurt", "act:crawl_hurt"]
		_clip_was = src
		var shifts: bool = src.begins_with("idle_") and was_src.begins_with("idle_") or src.begins_with("wait_") and was_src.begins_with("wait_")  # only moves his weight
		var is_level_shot: bool = _clip_shot in CLIP_FLAT or _clip_shot in ["stand_kneel", "kneel_stand"]
		_clip_fade_len = 1.3 if shifts else 0.75 if rolls else 0.65 if by_wall else (0.36 if is_level_shot else 0.22) if _clip_shot != "" else (0.28 if going or not _act_whole.is_empty() else 0.40)
	if src != "":
		var smooth := lod < 2
		if seats:
			_seat_pose(act)
			_tie_u = 0.0 if act.begins_with("tie_") else -1.0
			_act_gun(SoldierActs.T["get_up"], 1.0)
		elif not _act_whole.is_empty():
			var am := ClipLibrary.move(src.trim_prefix("act:"))
			var af := _act_frame(am, -1.0 if info.has("legs") else float(p.get("act_t", -1.0)))
			if not gait.is_empty() and am.has("adv"):
				af = float(gait[3]) * int(am["frames"])
			_clip_write(am, af, am["cyclic"], 1.0, smooth, false)
			_spade_u = float(p.get("dig_u", -1.0)) if act == "dig" else -1.0
			if _spade_u >= 0.0:
				var bent: float = _spade_key(_spade_u)[2]
				_q[SPINE] = Quaternion(Vector3.RIGHT, -bent * 0.55)
				_q[CHEST] = Quaternion(Vector3.RIGHT, -bent * 0.5)
				_q[HEAD] = Quaternion(Vector3.RIGHT, -0.12)
			_haul_u = float(p.get("haul_u", -1.0)) if act == "haul" else -1.0
			if _haul_u >= 0.0:
				# Every pull goes through his back: up on the reach, down and back with the weight.
				var give := sin(_haul_u * 2.0 * TAU)
				_q[SPINE] = Quaternion.from_euler(Vector3(0.03 + 0.06 * give, 0.10 * cos(_haul_u * TAU), 0.0))
				_q[CHEST] = Quaternion.from_euler(Vector3(0.02 + 0.05 * give, 0.12 * cos(_haul_u * TAU), 0.0))
				_q[HEAD] = Quaternion.from_euler(Vector3(0.38, -0.12 * cos(_haul_u * TAU), 0.0))
				_pelvis_cur.y -= 0.02 + 0.018 * give
			_tie_u = float(p.get("act_t", 0.0)) if act.begins_with("tie_") else -1.0
			if _tie_u >= 0.0:
				# Bent over the hurt limb; a jerk of the whole back when he draws it tight.
				var sd := -1.0 if act.ends_with("_l") else 1.0
				var bent := smoothstep(0.0, 0.12, _tie_u) * (1.0 - smoothstep(0.92, 1.0, _tie_u))
				var tug := _tie_tug(_tie_u)
				var leg := act.begins_with("tie_leg")
				_sit_w = 1.0 if p.has("steps") else bent  # see _sit_down()
				_q[SPINE] = (_q[SPINE] as Quaternion) * Quaternion(Vector3.RIGHT, (-0.14 if leg else -0.30) * bent)
				_q[SPINE] = (_q[SPINE] as Quaternion) * Quaternion.from_euler(Vector3((-0.30 if leg else -0.08) + 0.12 * tug, -0.10 * sd, 0.0) * bent)
				_q[CHEST] = (_q[CHEST] as Quaternion) * Quaternion.from_euler(Vector3((-0.24 if leg else -0.06) + 0.10 * tug, -0.10 * sd, 0.0) * bent)
				# He looks at his hands, whichever way the captured man was looking.
				_q[NECK] = (_q[NECK] as Quaternion).slerp(Quaternion.from_euler(Vector3(-0.12, (-0.05 if leg else -0.30) * sd, 0.0)), bent)
				_q[HEAD] = (_q[HEAD] as Quaternion).slerp(Quaternion.from_euler(Vector3(-0.35 + 0.22 * tug, (-0.12 if leg else -0.50) * sd, 0.0)), bent)
				_jaw = maxf(_jaw, 0.7 * tug)
			if act == "carry_sack" and not gait.is_empty():
				_clip_steps(gait, smooth, true)  # his load on his back, his own steps under it
			_act_gun(_act_whole, 1.0)
		elif _clip_shot != "":
			var m := ClipLibrary.move(_clip_shot)
			_clip_write(m, _clip_shot_t * (int(m["frames"]) - 1), false, 1.0, smooth, false)
			if not vd.is_empty():
				# One-handed right-side rifle carry so left hand plants cleanly onto the fence/sandbag rail!
				_gun_mode = "trail"
			elif (_clip_shot in CLIP_FLAT or _clip_shot.begins_with("vault")) and _clip_shot_t < 0.85 and _gun_mode in ["aim", "carry", "prone_aim", "prone_carry", "reload"]:
				_gun_mode = "low"  # the weapon stays in his hands until he is settled
		elif hold != "":
			var h := ClipLibrary.move(hold)
			_clip_write(h, _rise * (int(h["frames"]) - 1) if hold == "kneel_stand" else (_t - _wait_from) * float(h["fps"]) if h.has("xz") else pingpong((_t + float(_seed % 13)) * float(h["fps"]), int(h["frames"]) - 1), false, 1.0, smooth, legs_only)
		else:
			if p.get("panic", false):
				_ik_arms = [false, false]
			var over_head := []
			if float(_arms[AR_HEAD_L]) + float(_arms[AR_HEAD_R]) > 0.02 and loops[0] != "panic":
				var pm := ClipLibrary.move("panic")
				_clip_write(pm, fposmod(_phase / TAU, 1.0) * int(pm["frames"]), true, 1.0, smooth, false)
				over_head = _q.slice(UA_L, UA_L + 3) + _q.slice(UA_R, UA_R + 3)
			_clip_steps(loops, smooth, false)
			_free_arms(dt, p, loops, over_head)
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
		# Realistic corner lean: subtle hip counter-weight + expressive spine/chest lean around the wall
		# + gentle stepping knee bend while transitioning out/back so he NEVER glides like a statue!
		var lstep: float = float(p.get("lean_step", 0.0))
		_pelvis_cur.x += 0.06 * _corner
		_pelvis_cur.y -= 0.035 * absf(_corner)
		_q[PELVIS] = (_q[PELVIS] as Quaternion) * Quaternion(Vector3.BACK, -0.08 * _corner)
		_q[SPINE] = (_q[SPINE] as Quaternion) * Quaternion(Vector3.BACK, -0.22 * _corner)
		_q[CHEST] = (_q[CHEST] as Quaternion) * Quaternion(Vector3.BACK, -0.18 * _corner)
		_q[HEAD] = (_q[HEAD] as Quaternion) * Quaternion(Vector3.BACK, 0.24 * _corner)
		if absf(lstep) > 0.05:
			var sc := sin(_t * 11.0) * absf(lstep)
			_q[TH_L] = (_q[TH_L] as Quaternion) * Quaternion(Vector3.RIGHT, 0.22 * sc)
			_q[SH_L] = (_q[SH_L] as Quaternion) * Quaternion(Vector3.RIGHT, -0.26 * maxf(0.0, sc))
			_q[TH_R] = (_q[TH_R] as Quaternion) * Quaternion(Vector3.RIGHT, -0.22 * sc)
			_q[SH_R] = (_q[SH_R] as Quaternion) * Quaternion(Vector3.RIGHT, -0.26 * maxf(0.0, -sc))
	if _clip_fade < 1.0:
		# Each step a part of the way that is left: a goal that goes on moving never makes him spin round.
		var done := smoothstep(0.0, 1.0, _clip_fade)
		_clip_fade = minf(1.0, _clip_fade + dt / _clip_fade_len)
		var e := (smoothstep(0.0, 1.0, _clip_fade) - done) / maxf(1.0 - done, 0.0001)
		for i in range(1, NMAIN):
			_q[i] = (_clip_out[i] as Quaternion).slerp(_q[i], e)
		_pelvis_cur = _clip_out_pel.lerp(_pelvis_cur, e)
	for i in range(NMAIN):
		_clip_out[i] = _q[i]
	_clip_out_pel = _pelvis_cur
	if not vd.is_empty():
		# Apply progress-locked 4-phase speed-vault pose AFTER clip fade so hip roll, tucked leg clearance & head look-ahead are 100% crisp!
		_apply_vault_pose(vd)
	_act_layer(dt, p, act if info.get("part", "all") != "all" else "")
	if p.has("hold"):  # something he keeps in his hand whatever he does: [kind, side], and [.., from, how much] while he takes it
		_hold_from = p["hold"].slice(2)
		_show_prop({"prop": [p["hold"][0], p["hold"][1], 1.0]}, 0.0)
	else:
		_show_prop(info, float(p.get("act_t", 0.0)))


## The steps: two loops mixed in time with each other, smaller when he is only just setting off.
## loops: [slower, faster, share of the faster, phase, size]; the last two may be missing.
func _clip_steps(loops: Array, smooth: bool, legs_only: bool) -> void:
	var u := fposmod(_phase / TAU, 1.0)
	var a := ClipLibrary.move(loops[0])
	if not a["cyclic"]:
		_clip_write(a, float(loops[3]) * (int(a["frames"]) - 1), false, 1.0, smooth, legs_only)  # a stop or an about-turn
		return
	var b := ClipLibrary.move(loops[1])
	var w: float = loops[2]
	if w < 0.98:
		_clip_write(a, u * int(a["frames"]), true, 1.0, smooth, legs_only)
	if w > 0.02:
		_clip_write(b, u * int(b["frames"]), true, 1.0 if w >= 0.98 else w, smooth, legs_only)
	var amp: float = loops[4] if loops.size() > 4 else 1.0
	if amp < 0.98 and ClipLibrary.kind(loops[0]) in ["walk", "run"]:
		_clip_write(ClipLibrary.move("idle_a"), 0.0, true, 1.0 - amp, smooth, legs_only)
	elif amp < 0.98 and ClipLibrary.kind(loops[0]) == "crouch_walk":
		_clip_write(ClipLibrary.move("squat"), 0.0, true, 1.0 - amp, smooth, legs_only)
	if not legs_only:
		_clip_weight(loops, w, amp)


## Crawling flat: one knee drawn up beside him along the ground, then pushed straight, and the
## other; hips and shoulders wind from side to side. The captured legs only trail.
func _leopard(amp: float) -> void:
	var c := cos(_phase) * amp
	var hip := Quaternion.from_euler(Vector3(0.0, -0.14 * c, 0.10 * c))
	_q[PELVIS] = (_q[PELVIS] as Quaternion) * hip
	# from the hip joint down to where a boot lies
	var fall := asin(clampf((_pelvis_cur.y - 0.075) / (THIGH + SHIN), 0.0, 0.4))
	for side in range(2):
		var sg := -1.0 if side == 0 else 1.0
		var th := TH_L if side == 0 else TH_R
		var k := smoothstep(-0.55, 0.9, c if side == 0 else -c)
		var leg := Quaternion(Vector3.BACK, sg * (0.10 + 0.85 * k)) * Quaternion(Vector3.UP, -sg * (0.45 + 1.12 * k))
		var level := (_q[PELVIS] as Quaternion).inverse() * Quaternion(Vector3.RIGHT, fall - PI * 0.5)
		_q[th] = level * leg
		_q[th + 1] = Quaternion(Vector3.RIGHT, -(0.03 + 1.50 * k))
		_q[th + 2] = (_q[th + 2] as Quaternion).slerp(Quaternion(Vector3.RIGHT, -0.9), 0.8)
	_q[SPINE] = (_q[SPINE] as Quaternion) * Quaternion.from_euler(Vector3(0.0, 0.10 * c, -0.13 * c))
	_q[CHEST] = (_q[CHEST] as Quaternion) * Quaternion.from_euler(Vector3(0.0, 0.14 * c, -0.10 * c))
	_q[HEAD] = (_q[HEAD] as Quaternion) * Quaternion.from_euler(Vector3(0.0, -0.08 * c, 0.10 * c))


## How men differ when they run: leaning forward, rolling the shoulders, winding the body, low in the
## hips, chin down. The captured steps themselves differ too, see Soldier.GAITS.
const MANNERS := [
	[0.0, 1.0, 1.0, 0.0, 0.0],       # as the capture has it
	[0.09, 0.7, 0.9, 0.012, -0.03],   # drives forward, eyes on where he goes
	[-0.09, 0.6, 0.7, 0.0, -0.02],    # upright, stiff
	[0.04, 0.9, 0.8, 0.018, 0.02],    # heavy, low in the knees
	[0.06, 0.5, 0.6, 0.0, 0.03],      # quiet shoulders, a little forward
]
## However many reasons a man has to bend (his gait, his manner, fear, braking), his back never goes further
## than this on the way: forward, forward while shot at, sideways, turned (radians). The user would not have
## anybody running crooked.
const RUN_BACK := [0.40, 0.56, 0.06, 0.24]
## Legs on the move: the foot between these parts of the hip's half width, the knee's sideways share, the boot's turn and tilt.
## The captured men kicked a heel out to the side at every stride.
const LEG_LINE := [0.50, 1.05, 0.10, 0.10, 0.06]
## How a man with nothing in his hands uses his arms when he runs, and how one runs for his life:
## [how much of it is ours and not the capture's, swing, where the swing is centred, bend of the elbow, how much
## more it bends in front, elbows out, left and right arm over his head, back bent forward, chin up, hips low].
const AR_HEAD_L := 6
const AR_HEAD_R := 7
const ARMS_FREE := [
	[0.0, 0.7, 0.0, 1.4, 0.2, 0.12, 0.0, 0.0, 0.0, 0.0, 0.0],       # as captured
	[1.0, 0.82, 0.05, 1.62, 0.28, 0.10, 0.0, 0.0, 0.05, 0.0, 0.0],   # drives with his fists, elbows close
	[1.0, 0.46, 0.02, 1.12, 0.22, 0.24, 0.0, 0.0, 0.0, 0.03, 0.0],   # heavy, short, low
	[1.0, 0.58, 0.28, 1.50, 0.15, 0.16, 0.0, 0.0, 0.13, 0.05, 0.02], # bent forward, fists before his belly
	[1.0, 0.66, -0.10, 1.32, 0.45, 0.17, 0.0, 0.0, -0.05, 0.0, 0.0],  # upright, elbows thrown back
]
const ARMS_ROUT := [
	[1.0, 1.12, 0.08, 1.45, 0.35, 0.22, 0.0, 0.0, 0.10, 0.14, 0.0],   # flat out, head back
	# (Running with the hands over the head looked like a broken puppet: elbows out, forearms across the face.)
	[1.0, 0.86, 0.12, 1.38, 0.30, 0.13, 0.0, 0.0, 0.24, -0.10, 0.04],  # bent low, pumping
	[1.0, 1.00, 0.02, 1.58, 0.22, 0.17, 0.0, 0.0, 0.16, 0.06, 0.0],   # short quick arms
	[1.0, 0.95, 0.0, 1.30, 0.40, 0.18, 0.0, 0.0, 0.05, 0.02, 0.0],    # heavy, long arms
]
var _arms: Array = ARMS_FREE[0].duplicate()
var _arms_way := -1
var _arms_wait := 0.0
var _rout := 0.0
var _laden := 0.0  # a long weapon in the right hand while he flees


func _free_arms(dt: float, p: Dictionary, loops: Array, over_head: Array) -> void:
	_rout = move_toward(_rout, float(p.get("rout", 0.0)), dt * 2.5)
	var flees := float(p.get("rout", 0.0)) > 0.0
	var runs: bool = ClipLibrary.kind(loops[0]) in ["run", "sprint"] or ClipLibrary.kind(loops[1]) in ["run", "sprint"] and float(loops[2]) > 0.5
	var empty: bool = p.get("panic", false) or String(p.get("gun", "")) in ["none", "slung"] or String(gun_def.get("type", "")) == "pistol"
	var pool: Array = ARMS_ROUT if flees else ARMS_FREE
	_arms_wait -= dt
	if _arms_wait <= 0.0 or _arms_way >= pool.size():
		# Mostly his own way of running, now and then another.
		_arms_way = (_seed >> 3) % pool.size() if _arms_way < 0 or _rng.randf() < 0.45 else _rng.randi() % pool.size()
		_arms_wait = _rng.randf_range(1.4, 3.4) if flees else _rng.randf_range(4.0, 9.0)
	var want: Array = pool[_arms_way]
	var k := 1.0 - exp(-dt * (5.0 if flees else 3.0))
	for i in range(_arms.size()):
		var to: float = want[i] if runs and (empty or flees) else 0.0
		_arms[i] = lerpf(_arms[i], to if i != 1 or to != 0.0 else 0.7, k)
	var on: float = _arms[0]
	if on < 0.01:
		return
	var amp: float = loops[4] if loops.size() > 4 else 1.0
	var c := cos(_phase)
	var size: float = float(_arms[1]) * (0.88 + 0.24 * fposmod(_seed * 0.37, 1.0)) * amp
	var fall := 0.0
	if _trip_t >= 0.0:
		fall = smoothstep(0.0, 0.25, _trip_t) * (1.0 - smoothstep(0.45, 1.0, _trip_t))
	_laden = move_toward(_laden, 0.0 if empty else 1.0, dt * 3.0)
	for side in range(2):
		var sx := -1.0 if side == 0 else 1.0
		var ua := UA_L if side == 0 else UA_R
		var ahead := c * sx  # the arm goes with the other leg
		var up := Quaternion.from_euler(Vector3(float(_arms[2]) + size * ahead + 0.55 * fall, 0.0, sx * (float(_arms[5]) + 0.25 * fall)))
		up = up * Quaternion(Vector3.UP, sx * 0.30 * maxf(0.0, ahead))  # in front the fist comes towards the middle
		var fore := Quaternion(Vector3.RIGHT, maxf(0.15, float(_arms[3]) + float(_arms[4]) * ahead - 0.7 * fall))
		if side == 1 and _laden > 0.0:
			# Four kilos of rifle in that hand: the arm hangs, swings short and a little late, and the weapon goes with it.
			var late := cos(_phase - 0.45)
			up = up.slerp(Quaternion.from_euler(Vector3(-0.10 + 0.24 * late, 0.0, 0.20)), _laden)
			fore = fore.slerp(Quaternion(Vector3.RIGHT, 0.42 + 0.10 * late), _laden)
		var head_w: float = _arms[AR_HEAD_L + side]
		if over_head.size() == 6 and head_w > 0.02:
			up = up.slerp(over_head[side * 3], head_w)
			fore = fore.slerp(over_head[side * 3 + 1], head_w)
		_q[ua] = (_q[ua] as Quaternion).slerp(up, on)
		_q[ua + 1] = (_q[ua + 1] as Quaternion).slerp(fore, on)
		_q[ua + 2] = (_q[ua + 2] as Quaternion).slerp(over_head[side * 3 + 2] if over_head.size() == 6 and head_w > 0.5 else Quaternion.IDENTITY, on)
	var lean: float = float(_arms[8]) * on
	_q[SPINE] = (_q[SPINE] as Quaternion) * Quaternion.from_euler(Vector3(-lean * 0.55, 0.05 * c * _rout, 0.0))
	_q[CHEST] = (_q[CHEST] as Quaternion) * Quaternion.from_euler(Vector3(-lean * 0.45, 0.05 * c * _rout, 0.0))
	_q[HEAD] = (_q[HEAD] as Quaternion) * Quaternion.from_euler(Vector3(lean * 0.6 + float(_arms[9]) * on, 0.0, 0.0))
	_hips_up -= float(_arms[10]) * on
	_jaw = maxf(_jaw, 0.45 * _rout)


var _run_low := 0.0      # shot at: bent low
var _run_worn := 0.0     # out of breath: head hanging, rolling
var _glance_t := -1.0    # looks round over the shoulder while he runs
var _glance_to := 0.0
var _glance_wait := 4.0
var _trip_t := -1.0      # catches his foot and saves himself
var _trip_wait := 20.0
const GLANCE := 1.1
const TRIP := 0.62


## What happens to a man on the way.
func _run_moods(dt: float, p: Dictionary) -> void:
	var fear: float = clampf((float(p.get("suppression", 0.0)) - 12.0) / 40.0, 0.0, 1.0)
	_run_low = move_toward(_run_low, fear, dt * 1.6)
	_run_worn = move_toward(_run_worn, float(p.get("tired", 0.0)), dt * 0.5)
	var runs: bool = _speed_s > 1.35 and String(p.get("pose", "")) == "stand" and p.has("gait") and _act_whole.is_empty() and lod < 2
	if _glance_t >= 0.0:
		_glance_t += dt / GLANCE
		if _glance_t >= 1.0:
			_glance_t = -1.0
	elif runs:
		_glance_wait -= dt * (1.0 + 3.0 * _rout)  # is he after me?
		if _glance_wait <= 0.0:
			_glance_wait = _rng.randf_range(7.0, 20.0)
			_glance_t = 0.0
			_glance_to = _rng.randf_range(0.40, 0.75) * (1.0 if _rng.randf() < 0.5 else -1.0)
	if _trip_t >= 0.0:
		_trip_t += dt / TRIP
		if _trip_t >= 1.0:
			_trip_t = -1.0
	elif runs:
		_trip_wait -= dt * (1.0 + 1.5 * _run_worn + _run_low + 4.0 * _rout)
		if _trip_wait <= 0.0:
			_trip_wait = _rng.randf_range(45.0, 140.0)
			_trip_t = 0.0


func _on_the_run(amp: float) -> void:
	if _glance_t >= 0.0:
		var g := smoothstep(0.0, 0.30, _glance_t) * (1.0 - smoothstep(0.62, 1.0, _glance_t)) * _glance_to * amp
		_q[NECK] = (_q[NECK] as Quaternion) * Quaternion(Vector3.UP, g * 0.35)
		_q[HEAD] = (_q[HEAD] as Quaternion) * Quaternion(Vector3.UP, g * 0.50)
	if _trip_t >= 0.0:
		# Pitches forward at once, comes up again over two steps.
		var t := smoothstep(0.0, 0.28, _trip_t) * (1.0 - smoothstep(0.40, 1.0, _trip_t)) * amp * (1.0 + 0.9 * _rout)
		_hips_up -= 0.060 * t
		_q[SPINE] = (_q[SPINE] as Quaternion) * Quaternion.from_euler(Vector3(-0.20 * t, 0.0, 0.0))
		_q[CHEST] = (_q[CHEST] as Quaternion) * Quaternion.from_euler(Vector3(-0.12 * t, 0.0, 0.0))
		_q[HEAD] = (_q[HEAD] as Quaternion) * Quaternion.from_euler(Vector3(0.22 * t, 0.0, 0.0))


## How he stands about: every so often he puts his weight on the other leg.
## The new face, hands and way of standing (30 Dec 2026, approved by the user); "fresh": false is the man before that.
var hand_mi: MeshInstance3D  # the drawn hands of a "fresh" man
var fresh := false
const WAITS := ["wait_c", "wait_f", "wait_g", "wait_h"]  # the others stand with the feet together and swing the hips
var _waiting := ""
var _wait_from := 0.0
var _wait_past: Array = []


## What he does while nothing happens: one captured movement flows into another, never the same twice running.
func _wait() -> String:
	if _waiting == "" or _t - _wait_from > ClipLibrary.secs(_waiting) - 0.4 or _t < _wait_from:
		var pool := WAITS.filter(func(w: String) -> bool: return w not in _wait_past)
		var next: String = pool[_rng.randi() % pool.size()]
		_wait_past.append(next)
		if _wait_past.size() > 2:
			_wait_past.pop_front()
		_wait_from = _t if _waiting != "" else _t - _rng.randf_range(0.0, 2.0)
		_waiting = next + ("m" if _rng.randf() < 0.5 else "")
	return _waiting


var _breath := 0.0
var _gaze := Vector2.ZERO
var _gaze_to := Vector2.ZERO
var _gaze_wait := 0.0
var _blink_t := -1.0
var _blink_wait := 2.0


var _firm := 0.0
const STANCE := 0.29  # between the boots
var _spread := 0.0


## A soldier's bearing over what the captured actor did: he turns, looks and leans like the actor, but his
## boots stand apart, the hips stay level under him and the arms hang heavy.
func _bearing(dt: float) -> void:
	_firm = move_toward(_firm, 1.0 if _clip_src.begins_with("wait_") else 0.0, dt / 0.5)
	if _firm <= 0.0:
		return
	var k := smoothstep(0.0, 1.0, _firm)
	var pel: Quaternion = _q[PELVIS]
	var e := pel.get_euler()
	var level := Quaternion.from_euler(Vector3(e.x * 0.5, e.y * 0.35, e.z * 0.12))
	level = pel.slerp(level, k)
	var keep := level.inverse() * pel
	_q[PELVIS] = level
	_pelvis_cur.x *= lerpf(1.0, 0.30, k)
	_pelvis_cur.z *= lerpf(1.0, 0.45, k)
	# The boots apart, toes a little out.
	var gap := 0.0
	for th in [TH_L, TH_R]:
		_q[th] = keep * (_q[th] as Quaternion)
		var at := Transform3D(Basis(level), Vector3.ZERO)
		for i in [th, th + 1, th + 2]:
			at = at * Transform3D(Basis(_q[i] as Quaternion), _rest[i])
		gap += at.origin.x * (-1.0 if th == TH_L else 1.0)
	_spread = lerpf(_spread, clampf((STANCE - gap) * 0.5 / (THIGH + SHIN), -0.05, 0.16), 1.0 - exp(-dt * 3.0))
	_q[TH_L] = Quaternion(Vector3.BACK, -_spread * k) * (_q[TH_L] as Quaternion)
	_q[TH_R] = Quaternion(Vector3.BACK, _spread * k) * (_q[TH_R] as Quaternion)
	for i in [SPINE, CHEST, NECK, HEAD]:
		var b := (_q[i] as Quaternion).get_euler()
		var up := 0.75 if i <= CHEST else 0.60
		_q[i] = (_q[i] as Quaternion).slerp(Quaternion.from_euler(Vector3(b.x * up, b.y * 0.85, b.z * 0.15)), k)
	for side in 2:
		var sx := -1.0 if side == 0 else 1.0
		var ua := UA_L if side == 0 else UA_R
		var hang := [Quaternion.from_euler(Vector3(-0.03, -sx * 0.22, sx * 0.17)), Quaternion.from_euler(Vector3(0.30, 0.0, 0.0)), Quaternion.from_euler(Vector3(0.0, -sx * 0.18, 0.0))]
		for i in 3:
			_q[ua + i] = (_q[ua + i] as Quaternion).slerp((hang[i] as Quaternion).slerp(_q[ua + i], 0.08), k)


## Breath lifts the ribs and the shoulders with them, in quicker than out.
func _breathe(dt: float) -> void:
	_breath = fposmod(_breath + dt * lerpf(0.24, 0.55, clampf(_run_worn, 0.0, 1.0)), 1.0)
	var in_air := smoothstep(0.0, 0.38, _breath) * (1.0 - smoothstep(0.46, 0.96, _breath))
	var deep := lerpf(0.030, 0.075, clampf(_run_worn, 0.0, 1.0))
	_q[CHEST] = (_q[CHEST] as Quaternion) * Quaternion(Vector3.RIGHT, deep * in_air)
	_q[NECK] = (_q[NECK] as Quaternion) * Quaternion(Vector3.RIGHT, -deep * 0.8 * in_air)
	_q[UA_L] = (_q[UA_L] as Quaternion) * Quaternion(Vector3.BACK, -deep * 0.6 * in_air)
	_q[UA_R] = (_q[UA_R] as Quaternion) * Quaternion(Vector3.BACK, deep * 0.6 * in_air)
	# Nobody stands still: the body hangs a little to and fro over the feet.
	_pelvis_cur.x += 0.005 * sin(_t * 0.61 + _seed)
	_pelvis_cur.z += 0.005 * sin(_t * 0.47 + _seed * 3.0)


## The eyes get there before the head does; they jump, rest, and shut for a moment.
func _living_eyes(dt: float, p: Dictionary) -> void:
	_gaze_wait -= dt
	if p.has("eyes"):
		var h: Transform3D = _glob[HEAD]
		var to := (h.affine_inverse() * (skel.global_transform.affine_inverse() * (p["eyes"] as Vector3))).normalized()
		_gaze_to = Vector2(clampf(to.x * 2.4, -1.0, 1.0), clampf(to.y * 2.4, -1.0, 1.0))
	elif _gaze_wait <= 0.0:
		_gaze_wait = _rng.randf_range(0.5, 1.1) if _rng.randf() < 0.45 else _rng.randf_range(1.4, 3.6)
		var was := _gaze_to
		_gaze_to = Vector2(_rng.randf_range(-0.85, 0.85), _rng.randf_range(-0.45, 0.30)) if _rng.randf() < 0.7 else Vector2.ZERO
		if was.distance_to(_gaze_to) > 0.8 and _blink_t < 0.0:
			_blink_t = 0.0  # a long jump of the eyes goes with a blink
	_gaze = _gaze.lerp(_gaze_to, 1.0 - exp(-dt * 30.0))
	_blink_wait -= dt
	if _blink_wait <= 0.0:
		_blink_wait = 0.28 if _rng.randf() < 0.14 else _rng.randf_range(1.8, 5.5)
		_blink_t = 0.0
	var shut := 0.10 + 0.25 * clampf(_run_worn, 0.0, 1.0)
	if _blink_t >= 0.0:
		_blink_t += dt
		shut = maxf(shut, smoothstep(0.0, 0.07, _blink_t) * (1.0 - smoothstep(0.10, 0.24, _blink_t)))
		if _blink_t > 0.24:
			_blink_t = -1.0
	shut = maxf(shut, 0.30 * maxf(0.0, -_gaze.y))
	if _rd_dead:
		shut = 0.55
	meshes[0].set_instance_shader_parameter("eyes", Vector4(_gaze.x, _gaze.y, shut, 1.0))


func _stand_idle(p: Dictionary) -> String:
	if fresh:
		return _wait()
	if not p.has("steps"):
		return CLIP_IDLES[_seed % 4]  # placed by hand: at the table, in the studio
	var k := int((_t + float(_seed % 23)) / (9.0 + float(_seed % 8)))
	return IDLES_ALL[posmod(_seed + k * 5, IDLES_ALL.size())]


var _stoop := 0.0  # walking on bent knees, back low, eyes up


## What the captures leave out: the hips dropping and turning with each step, the shoulders going
## against them, and the whole man leaning into a run. The legs stay where the capture has them.
func _clip_weight(loops: Array, w: float, amp: float) -> void:
	var lean := 0.0
	var roll := 0.0
	var yaw := 0.0
	var run := 0.0
	match ClipLibrary.kind(loops[0]):
		"walk":
			run = w
			lean = lerpf(0.10, 0.17, w)
			roll = lerpf(0.055, 0.050, w)
			yaw = lerpf(0.060, 0.095, w)
			_hips_up = 0.014 * (1.0 - w) * amp - 0.15 * _stoop
			lean += 0.34 * _stoop
		"run":
			run = 1.0
			lean = lerpf(0.17, 0.26, w)
			roll = 0.050
			yaw = lerpf(0.095, 0.12, w)
		"crouch_walk":
			lean = -0.22  # bent low, but looking where he goes
			roll = 0.045
			yaw = 0.05
		"crawl":
			_leopard(amp)
			return
		_:
			return
	var own: Array = MANNERS[(_seed >> 2) % MANNERS.size()]
	var low := _run_low * run
	lean = lean + (float(own[0]) + 0.03 * sin(_seed * 1.7)) * lerpf(0.35, 1.0, run) + 0.20 * low
	roll *= float(own[1]) * (1.0 + 0.5 * _run_worn)
	yaw *= float(own[2])
	_hips_up -= (float(own[3]) + 0.055 * low) * run * amp
	# At phase 0 the left foot comes down in front: its hip is ahead, and drops when the other leg carries.
	var c := cos(_phase) * amp
	var s := sin(_phase) * amp
	var hip := Quaternion.from_euler(Vector3(-lean * 0.35 * amp, -yaw * c, -roll * s))
	var back := hip.inverse()
	_q[PELVIS] = (_q[PELVIS] as Quaternion) * hip
	_q[TH_L] = back * (_q[TH_L] as Quaternion)
	_q[TH_R] = back * (_q[TH_R] as Quaternion)
	_q[SPINE] = (_q[SPINE] as Quaternion) * Quaternion.from_euler(Vector3(-lean * 0.35 * amp, yaw * c * 1.1, roll * s * 0.9))
	_q[CHEST] = (_q[CHEST] as Quaternion) * Quaternion.from_euler(Vector3(-lean * 0.30 * amp, yaw * c * 1.0, roll * s * 0.5))
	_q[NECK] = (_q[NECK] as Quaternion) * Quaternion.from_euler(Vector3(lean * 0.40 * amp, -yaw * c * 0.6, 0.0))
	_q[HEAD] = (_q[HEAD] as Quaternion) * Quaternion.from_euler(Vector3((lean * 0.45 - float(own[4]) - 0.16 * _run_worn) * amp, -yaw * c * 0.5, -roll * s * 0.4))
	if run > 0.5:
		_on_the_run(amp)


## The last word on the back of a man who walks or runs upright: whatever was added up before, it stays within
## RUN_BACK. His face goes on looking where it looked.
func _straight_back(p: Dictionary) -> void:
	if not p.has("gait") or not _act_whole.is_empty() or _clip_shot != "" or p.has("sit") or p.has("fight") or String(p.get("pose", "")) != "stand":
		return
	var kind := ClipLibrary.kind((p["gait"] as Array)[0])
	if kind not in ["walk", "run", "sprint", "limp"]:
		return
	var k := smoothstep(0.15, 0.4, _speed_s) if kind == "limp" else smoothstep(0.5, 1.1, _speed_s)
	if k <= 0.0:
		return
	var hip: Quaternion = _q[PELVIS]
	var low: Quaternion = hip * (_q[SPINE] as Quaternion)
	var top: Quaternion = low * (_q[CHEST] as Quaternion)
	var neck: Quaternion = top * (_q[NECK] as Quaternion)
	var face: Quaternion = neck * (_q[HEAD] as Quaternion)
	var up := top * Vector3.UP
	var fwd := atan2(-up.z, up.y)
	var side := asin(clampf(up.x, -1.0, 1.0))
	var most: float = lerpf(RUN_BACK[0], RUN_BACK[1], _run_low) + 0.035 * cos(_phase * 2.0)  # gives a little at each step
	var f2 := _ease_to(fwd, -0.05, most)
	var s2 := _ease_to(side, -RUN_BACK[2], RUN_BACK[2])
	var goal := Vector3(sin(s2), cos(f2) * cos(s2), -sin(f2) * cos(s2))
	var fix := Quaternion(up.normalized(), goal.normalized())
	var ahead := fix * (top * Vector3.FORWARD)
	var twist: float = p.get("twist", 0.0)
	var turn := wrapf(atan2(-ahead.x, -ahead.z) - twist, -PI, PI)
	fix = Quaternion(goal.normalized(), _ease_to(turn, -RUN_BACK[3], RUN_BACK[3]) - turn) * fix
	fix = Quaternion.IDENTITY.slerp(fix, k)
	var low2 := Quaternion.IDENTITY.slerp(fix, 0.5) * low
	var top2 := fix * top
	_q[SPINE] = (hip.inverse() * low2).normalized()
	_q[CHEST] = (low2.inverse() * top2).normalized()
	# The head stays level as well.
	var crown := face * Vector3.UP
	var tilt := asin(clampf(crown.x, -1.0, 1.0))
	face = Quaternion(Vector3.FORWARD, (_ease_to(tilt, -RUN_BACK[2], RUN_BACK[2]) - tilt) * k) * face
	var neck2 := top2 * (_q[NECK] as Quaternion)
	neck2 = neck2.slerp(neck, 0.5)
	_q[NECK] = (top2.inverse() * neck2).normalized()
	_q[HEAD] = (neck2.inverse() * face).normalized()


## Holds x between two limits without a hard stop: the last third of the way it gives less and less.
func _ease_to(x: float, a: float, b: float) -> float:
	var mid := (a + b) * 0.5
	var half := (b - a) * 0.5
	var u := absf(x - mid) / half
	if u > 0.66:
		u = 0.66 + 0.34 * (1.0 - exp(-(u - 0.66) / 0.34))
	return mid + signf(x - mid) * u * half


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
				var own: Array = Gear.loose("m24" if _german else "rgd33") if kind == "grenade" else []
				_prop.mesh = own[0] if not own.is_empty() else _prop_mesh(kind)
	if kind == "grenade":
		_grip[_prop_side] = 1.25  # a fist round the handle


# At the flagpole the rope hangs straight down before him (metres of a full-size man).
var _haul_u := -1.0


## Where a hand is on the rope, and how firmly it holds it: one pulls down from over his head to his
## chest, the other one lets go and reaches up again.
func haul_hand(side: int) -> Array:
	var u := fposmod(_haul_u + 0.5 * side, 1.0)
	var hi := 1.70
	var lo := hi - FlagConfig.PULL / _height_scale * 0.5
	if u < 0.5:
		return [Vector3(0.0, lerpf(hi, lo, u * 2.0), -FlagConfig.ROPE_Z), 1.0]
	var k := (u - 0.5) * 2.0
	var free := sin(k * PI)
	return [Vector3((-0.07 if side == 0 else 0.07) * free, lerpf(lo, hi, smoothstep(0.0, 1.0, k)), -FlagConfig.ROPE_Z + 0.06 * free), 1.0 - free]


# Tying a tourniquet: how far he is, 0..1, or -1.
var _tie_u := -1.0


## The knot drawn tight, and once more after the stick is turned.
func _tie_tug(u: float) -> float:
	return smoothstep(0.50, 0.56, u) * (1.0 - smoothstep(0.62, 0.68, u))


## Where a hand is while he ties his own arm or leg: over and under the limb, a hard pull, then the
## stick is turned round and round until the strip bites. [place, how closed the hand is]
func tie_hand(side: int, act: String) -> Array:
	var left := act.ends_with("_l")
	var leg := act.begins_with("tie_leg")
	var limb: Transform3D = _glob[(TH_L if left else TH_R) if leg else (UA_L if left else UA_R)]
	var mid := limb * Vector3(0.0, -0.245, 0.0)
	var along := limb.basis.y.normalized()
	# Up and away from the limb, towards his face: that is where he can reach it.
	var up := ((_glob[HEAD] as Transform3D).origin - mid).slide(along).normalized()
	var across := up.cross(along).normalized()
	if across.x < 0.0:
		across = -across
	var r := 0.105 if leg else 0.075
	var hand := -1.0 if side == 0 else 1.0
	var u := _tie_u
	var wind := (u - 0.12) / 0.38 * TAU * 2.5
	# One hand passes over the limb while the other one goes under it.
	var a := 0.55 * hand + 0.75 * sin(wind + (0.0 if side == 0 else PI)) * smoothstep(0.10, 0.18, u)
	var c := mid + (up * cos(a) + across * sin(a)) * r
	var tug := _tie_tug(u)
	c = c.lerp(mid + across * hand * (0.20 if leg else 0.15) + up * (r + 0.07), tug)
	var turn := smoothstep(0.66, 0.70, u) * (1.0 - smoothstep(0.90, 0.94, u))
	var w := (u - 0.68) * TAU * 11.0
	var stick := mid + up * (r + 0.025) + ((across * cos(w) + along * sin(w)) * 0.045 if side == (1 if leg or left else 0) else across * hand * 0.05)
	c = c.lerp(stick, turn)
	return [c, 1.0, along, -up]


var _spade_u := -1.0
var _spade_off := Vector3.ZERO  # drawn in as far as his arms are too short
# One spadeful: when, where the edge of the blade is, which way the shaft points up from it,
# how far he bends (metres of a full-size man, his own axes).
const SPADE := [
	[0.00, Vector3(0.06, 0.24, -0.50), Vector3(0.10, 0.90, 0.42), 0.30],
	[0.18, Vector3(0.04, -0.06, -0.52), Vector3(0.12, 0.88, 0.40), 0.62],
	[0.40, Vector3(0.04, -0.03, -0.46), Vector3(0.14, 0.62, 0.77), 0.66],
	[0.58, Vector3(0.02, 0.26, -0.62), Vector3(0.18, 0.42, 0.88), 0.46],
	[0.74, Vector3(-0.10, 0.52, -0.92), Vector3(0.22, 0.16, 0.96), 0.24],
	[0.84, Vector3(-0.08, 0.50, -0.86), Vector3(0.20, 0.24, 0.94), 0.22],
	[1.00, Vector3(0.06, 0.24, -0.50), Vector3(0.10, 0.90, 0.42), 0.30],
]


func _spade_key(u: float) -> Array:
	for i in range(1, SPADE.size()):
		if u <= SPADE[i][0]:
			var a: Array = SPADE[i - 1]
			var b: Array = SPADE[i]
			var k := smoothstep(0.0, 1.0, (u - a[0]) / (b[0] - a[0]))
			return [(a[1] as Vector3).lerp(b[1], k), (a[2] as Vector3).lerp(b[2], k).normalized(), lerpf(a[3], b[3], k)]
	return [SPADE[0][1], (SPADE[0][2] as Vector3).normalized(), SPADE[0][3]]


## The spade in his hands: origin at the edge of the blade, +Y up the shaft, the hollow of the blade towards him.
func spade_xf() -> Transform3D:
	var k := _spade_key(_spade_u)
	var y: Vector3 = k[1]
	var x := Vector3.RIGHT
	x = (x - y * x.dot(y)).normalized()
	return Transform3D(Basis(x, y, x.cross(y)), (k[0] as Vector3) + _spade_off)


func _place_prop(side: int) -> void:
	if side == 3:
		_prop.transform = spade_xf()
		return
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
		if _prop_kind == "grenade":
			# Across the closed hand, the head on the side of the thumb.
			var out := (1.0 if side == 0 else -1.0) * 0.031
			_prop.transform = h * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(out, -0.078, -0.085 if _german else -0.035))
			return
		_prop.transform = h * Transform3D(Basis(), Vector3(0.0, -0.09, -0.02))
		if not _hold_from.is_empty():
			_prop.position = _prop.position.lerp(global_transform.affine_inverse() * (_hold_from[0] as Vector3), _hold_from[1])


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
		"spade": [["box", Vector3(0.15, 0.20, 0.006), Vector3(0, 0.10, 0), Color(0.23, 0.23, 0.22)], ["cyl", [0.015, 0.44], Vector3(0, 0.40, 0), Color(0.42, 0.29, 0.17)], ["box", Vector3(0.10, 0.03, 0.03), Vector3(0, 0.62, 0), Color(0.40, 0.27, 0.16)]],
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


## Progress-locked 4-phase physical speed-vault articulation (synced 1:1 with committed obstacle traversal):
## Takeoff knee-load -> cantilevered left hand-plant & sideways hip roll with scissored leg sweep -> swing-over -> landing absorb.
func _apply_vault_pose(vd: Dictionary) -> void:
	var t := clampf(float(vd.get("t", 0.0)), 0.0, 1.0)
	var h := clampf(float(vd.get("h", 0.85)), 0.30, 1.20)
	var is_step := str(vd.get("kind", "vault")) == "step"
	var takeoff := smoothstep(0.0, 0.15, t) * (1.0 - smoothstep(0.15, 0.28, t))
	var plant := smoothstep(0.14, 0.28, t) * (1.0 - smoothstep(0.56, 0.78, t))
	var swing := smoothstep(0.34, 0.58, t) * (1.0 - smoothstep(0.76, 0.92, t))
	var land := smoothstep(0.76, 0.90, t) * (1.0 - smoothstep(0.92, 1.0, t))
	var amp := clampf(h / 0.88, 0.65, 1.15) * (0.55 if is_step else 1.0)
	var w_air := clampf(plant + swing * 0.85, 0.0, 0.96)
	var w_all := clampf(takeoff + plant + swing + land, 0.0, 0.96)
	# Pelvis: keep clean rail clearance and shift hips slightly right (+X) while upper torso cantilevers over planted left arm
	_pelvis_cur.y = maxf(_pelvis_cur.y, 0.94) - (0.04 * takeoff + 0.06 * land) * amp
	if not is_step:
		_pelvis_cur.x += 0.16 * plant * amp
	# Replace symmetrical frog-hop pelvis with true athletic side-vault roll (+Z lowers left shoulder onto rail, stacks right hip & legs HIGH!)
	var pel_tgt := Quaternion.from_euler(Vector3(
		-(0.22 * takeoff + 0.36 * plant + 0.18 * swing + 0.22 * land) * amp,
		(0.50 * plant - 0.14 * swing) * (0.0 if is_step else amp),
		(0.82 * plant + 0.26 * swing) * (0.0 if is_step else amp)
	))
	_q[PELVIS] = (_q[PELVIS] as Quaternion).slerp(pel_tgt, w_all)
	var sp_tgt := Quaternion.from_euler(Vector3(
		-(0.16 * takeoff + 0.22 * plant + 0.10 * swing + 0.16 * land) * amp,
		(-0.22 * plant + 0.08 * swing) * (0.0 if is_step else amp),
		(-0.18 * plant) * (0.0 if is_step else amp)
	))
	_q[SPINE] = (_q[SPINE] as Quaternion).slerp(sp_tgt, w_all)
	var ch_tgt := Quaternion.from_euler(Vector3(
		-(0.12 * takeoff + 0.18 * plant + 0.08 * swing + 0.12 * land) * amp,
		(-0.26 * plant + 0.08 * swing) * (0.0 if is_step else amp),
		(-0.16 * plant) * (0.0 if is_step else amp)
	))
	_q[CHEST] = (_q[CHEST] as Quaternion).slerp(ch_tgt, w_all)
	# Counter-rotate neck & head upright so he looks straight ahead across the landing zone!
	_q[NECK] = (_q[NECK] as Quaternion).slerp(Quaternion.from_euler(Vector3(0.28 * plant + 0.14 * swing, 0.0, -0.26 * plant)), w_all)
	_q[HEAD] = (_q[HEAD] as Quaternion).slerp(Quaternion.from_euler(Vector3(0.30 * plant + 0.16 * swing, 0.0, -0.28 * plant)), w_all)
	# Right arm carries rifle clear of swinging thigh with a natural athletic bent combat elbow (zero T-pose stiffness!)
	if not is_step:
		_q[UA_R] = (_q[UA_R] as Quaternion).slerp(Quaternion.from_euler(Vector3(0.38, 0.16, 0.68)), w_air * 0.94)
		_q[FA_R] = (_q[FA_R] as Quaternion).slerp(Quaternion.from_euler(Vector3(0.85, -0.22, 0.0)), w_air * 0.94)
	# Athletic scissored lateral sweep (NO frog-squat, BOTH boots well above protruding fence stakes!):
	# Lead (right) leg sweeps forward-and-right clearing the rail; trail (left) leg tucks tightly UP & RIGHT behind it!
	var r_thigh := Quaternion.from_euler(Vector3(
		(0.32 * takeoff + 1.56 * plant + 0.78 * swing + 0.42 * land) * amp,
		-0.20 * plant,
		0.56 * plant
	))
	var r_shin := Quaternion(Vector3.RIGHT, -(0.52 * takeoff + 2.04 * plant + 0.62 * swing + 0.68 * land) * amp)
	var l_thigh := Quaternion.from_euler(Vector3(
		(0.24 * takeoff + 1.62 * plant + 1.18 * swing + 0.36 * land) * amp,
		-0.26 * plant,
		0.58 * plant
	))
	var l_shin := Quaternion(Vector3.RIGHT, -(0.45 * takeoff + 2.26 * plant + 1.50 * swing + 0.60 * land) * amp)
	_q[TH_R] = (_q[TH_R] as Quaternion).slerp(r_thigh, w_all)
	_q[SH_R] = (_q[SH_R] as Quaternion).slerp(r_shin, w_all)
	_q[TH_L] = (_q[TH_L] as Quaternion).slerp(l_thigh, w_all)
	_q[SH_L] = (_q[SH_L] as Quaternion).slerp(l_shin, w_all)
	_q[FT_R] = (_q[FT_R] as Quaternion).slerp(Quaternion(Vector3.RIGHT, -0.35 * plant), w_air)
	_q[FT_L] = (_q[FT_L] as Quaternion).slerp(Quaternion(Vector3.RIGHT, -0.55 * plant), w_air)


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
		_clip_shot = "vault" if _rng.randf() < 0.6 else "vault:b"
		_clip_shot_t = 0.0
	_clip_vaulting = vaulting
	if level == _clip_level:
		return
	var shot := "%s_%s" % [_clip_level, level]
	_clip_level = level
	_clip_shot = ""
	if shot == "stand_prone" and _speed_s > 1.6:
		shot = "run_prone"
	if shot in CLIP_FLAT or (shot in ["stand_kneel", "kneel_stand"] and (not going or _speed_s < 0.85)):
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
	if m.has("xz"):  # the weight goes from one leg to the other; _feet() keeps the boots where they are
		var over: Vector2 = (m["xz"][a] as Vector2).lerp(m["xz"][b], w)
		pel.x = over.x
		pel.z = over.y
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


var _clear := [0.0, 0.0]


## The captured actor wore no belt and no pouches: arms that swing free are kept outside the man himself.
func _clear_body(dt: float) -> void:
	var ch: Transform3D = _glob[CHEST]
	var low: Vector3 = (_glob[PELVIS] as Transform3D).origin
	var flat := Basis(Vector3.UP, ch.basis.get_euler().y)
	for side in 2:
		var ua := UA_L if side == 0 else UA_R
		var sx := -1.0 if side == 0 else 1.0
		var need := 0.0
		if not _ik_arms[side]:
			var sh: Vector3 = (_glob[ua] as Transform3D).origin
			var el: Vector3 = (_glob[ua + 1] as Transform3D).origin
			var ha: Vector3 = (_glob[ua + 2] as Transform3D).origin
			for at: Vector3 in [el, (el + ha) * 0.5, ha + (ha - el).normalized() * 0.07]:
				var up := clampf((at.y - low.y) / maxf(0.1, ch.origin.y - low.y), 0.0, 1.0)
				var d := flat.inverse() * (at - low.lerp(ch.origin, up))
				if absf(d.z) >= 0.19 or at.y < low.y - 0.22:
					continue
				var wide := 0.245 * sqrt(1.0 - d.z * d.z / 0.0361)  # half of him there, kit and the thickness of an arm included
				need = maxf(need, (wide - d.x * sx) / maxf(0.18, sh.y - at.y))
		_clear[side] = lerpf(_clear[side], clampf(need, 0.0, 0.55), 1.0 - exp(-dt * 14.0))
		if _clear[side] > 0.004:
			_q[ua] = Quaternion(Vector3.BACK, sx * _clear[side]) * (_q[ua] as Quaternion)
			_fk(ua, ua + 3)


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


## The arms onto whatever the hands are doing: the weapon (weapon_hold.gd) or a place of their own.
func _arm_ik(dt: float) -> void:
	hold.arms(_ik_w, dt)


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
var _hips_up := 0.0
var _sit_w := 0.0


## Sitting down on the ground and getting up from it: through one knee, never straight from the one to the other.
const SEATS := ["sit_cover", "smoke_sit", "clean_rifle", "tie_arm_l", "tie_arm_r", "tie_leg_l", "tie_leg_r"]
const DOWN_S := 1.35      # seconds to sit down
const UP_SLOW := 2.1      # and to get up
const UP_FAST := 1.1
var _seat := 0.0          # 0 on his feet, 0.5 on one knee, 1 seated
var _seat_low := 0.0      # how much of him is on the ground already
var _seat_q: Array = []   # how he sat
var _seat_pel := Vector3.ZERO


func sitting() -> float:
	return _seat


## True while he is on the way.
func _between_seats(dt: float, sits: bool, pose: String, p: Dictionary) -> bool:
	_seat_low = 0.0
	if not p.has("steps") or lod >= 2:
		_seat = 1.0 if sits else 0.0
		return false
	if sits:
		if _seat >= 1.0:
			return false
		if _seat <= 0.0:
			_seat = 0.5 if pose in ["crouch", "kneel", "prone", "crawl"] else 0.001
			_seat_q = []
		_seat = minf(1.0, _seat + dt / DOWN_S)
		return _seat < 1.0
	if _seat <= 0.0:
		return false
	if _seat >= 1.0:
		_seat_q = _clip_out.duplicate()  # as he sits there now
		_seat_pel = _clip_out_pel
	var hurry: bool = float(p.get("suppression", 0.0)) > 20.0 or String(p.get("act", "")) != "get_up"
	_seat -= dt / (UP_FAST if hurry else UP_SLOW)
	if _seat <= (0.0 if pose == "stand" else 0.5):
		_seat = 0.0
		_clip_level = "stand" if pose == "stand" else "kneel"  # flat on the ground he goes from the knee
		return false
	return true


func _seat_pose(act: String) -> void:
	var up := ClipLibrary.move("kneel_stand")
	var last := int(up["frames"]) - 1
	var sq := _seat_q
	var pel := _seat_pel
	if sq.size() < NMAIN:
		var info: Dictionary = SoldierActs.T.get(act, {})
		_clip_write(ClipLibrary.move(String(info.get("legs", act)) if act != "" else "sit_cover"), 0.0, false, 1.0, true, false)
		sq = _q.slice(0, NMAIN)
		pel = _pelvis_cur
		_seat_q = sq
		_seat_pel = pel
	var u := smoothstep(0.0, 1.0, (_seat - 0.5) * 2.0)
	_clip_write(up, (1.0 - smoothstep(0.0, 1.0, _seat * 2.0)) * last, false, 1.0, true, false)
	# He sits another way round than he stands: the turn is spread over the whole of it.
	var a := Basis(sq[PELVIS] as Quaternion).z
	var c := Basis(_q[PELVIS] as Quaternion).z
	var turn := Quaternion(Vector3.UP, wrapf(atan2(a.x, a.z) - atan2(c.x, c.z), -PI, PI) * smoothstep(0.0, 1.0, _seat))
	_q[PELVIS] = turn * (_q[PELVIS] as Quaternion)
	_pelvis_cur = turn * _pelvis_cur
	if u <= 0.0:
		return
	for i in range(PELVIS, NMAIN):
		_q[i] = (_q[i] as Quaternion).slerp(sq[i], u)
	_pelvis_cur = _pelvis_cur.lerp(pel, u)
	# His weight goes forward over his feet before it leaves the ground, or comes back onto it.
	var over := sin(u * PI)
	_q[SPINE] = (_q[SPINE] as Quaternion) * Quaternion(Vector3.RIGHT, -0.34 * over)
	_q[CHEST] = (_q[CHEST] as Quaternion) * Quaternion(Vector3.RIGHT, -0.22 * over)
	_q[HEAD] = (_q[HEAD] as Quaternion) * Quaternion(Vector3.RIGHT, 0.24 * over)
	_seat_low = u
	_sit_w = u * u


## Tying off a wound in the open. The captured man sat on something and leant on a wall: this one comes
## down on the ground as it lies under him, and his boots stand on it as well.
func _sit_down() -> void:
	var inv := global_transform.affine_inverse()
	var ground := func(q: Vector3) -> float:
		var w := global_transform * q
		return (inv * Vector3(w.x, height_fn.call(w.x, w.z), w.z)).y
	_pelvis_cur.y = lerpf(_pelvis_cur.y, ground.call(_pelvis_cur) + 0.115, _sit_w)
	_fk(0, NMAIN)
	for th: int in [TH_L, TH_R]:
		var foot: Vector3 = (_glob[th + 2] as Transform3D).origin
		foot.y = lerpf(foot.y, ground.call(foot) + 0.085, _sit_w)
		var knee: Vector3 = (_glob[th + 1] as Transform3D).origin - (_glob[th] as Transform3D).origin
		var res := _two_bone((_glob[th] as Transform3D).origin, foot, THIGH, SHIN, knee + Vector3(0.0, 0.2, 0.0), true)
		_set_ik(th, th + 1, -1, res[0], res[1], true)


var _hips_now := 0.0


# Kneeling or sitting on a slope: the ground under a knee or a foot may be higher than under him.
var _bank := 0.0


func _off_the_bank(dt: float) -> void:
	var xf := global_transform
	var size: float = xf.basis.get_scale().y
	var deep := 0.0
	for i in [SH_L, SH_R, FT_L, FT_R]:
		var at: Vector3 = (_glob[i] as Transform3D).origin
		var w := xf * at
		var up: float = (float(height_fn.call(w.x, w.z)) - xf.origin.y) / size
		deep = maxf(deep, minf(up, up + 0.045 - at.y))
	_bank = lerpf(_bank, clampf(deep, 0.0, 0.4), 1.0 - exp(-dt * 18.0))
	if _bank > 0.002:
		_pelvis_cur.y += _bank
		_fk(0, NMAIN)


# The same for neck and head: off the sight again, or suddenly looking elsewhere.
const HEAD_SECS := 0.22
var _head_q := []
var _head_t := 1.0
var _head_last := -1.0


func _ease_head(dt: float) -> void:
	# No further round than a neck goes.
	var z := ((_glob[CHEST] as Transform3D).basis.transposed() * (_glob[HEAD] as Transform3D).basis).orthonormalized().z
	var yaw := atan2(z.x, z.z)
	if absf(yaw) > 1.25 and absf(z.y) < 0.7:
		_q[NECK] = Quaternion(Vector3.UP, signf(yaw) * 1.25 - yaw) * (_q[NECK] as Quaternion).normalized()
		_fk(NECK, JAW + 1)
	if _head_last < 0.0 or _t < _head_last or _t - _head_last > dt * 1.5 + 0.01:
		_head_t = 1.0
	elif _head_t >= 1.0 and maxf((_head_q[0] as Quaternion).angle_to((_q[NECK] as Quaternion).normalized()), (_head_q[1] as Quaternion).angle_to((_q[HEAD] as Quaternion).normalized())) > 0.4 * maxf(1.0, dt * 30.0):
		_head_t = 0.0
	_head_last = _t
	if _head_t < 1.0:
		var done := smoothstep(0.0, 1.0, _head_t)
		_head_t = minf(1.0, _head_t + dt / HEAD_SECS)
		var e := (smoothstep(0.0, 1.0, _head_t) - done) / maxf(1.0 - done, 0.0001)
		for i in range(2):
			_q[NECK + i] = (_head_q[i] as Quaternion).slerp((_q[NECK + i] as Quaternion).normalized(), e)
		_fk(NECK, JAW + 1)
	_head_q = [(_q[NECK] as Quaternion).normalized(), (_q[HEAD] as Quaternion).normalized()]


# A leg that would snap from one place to another in a single step takes a moment instead.
const LEG_SECS := 0.2
var _leg_q := [[], []]
var _leg_t := [1.0, 1.0]
var _leg_last := -1.0


func _ease_legs(dt: float) -> void:
	var fresh: bool = _leg_last < 0.0 or _t < _leg_last or _t - _leg_last > dt * 1.5 + 0.01
	_leg_last = _t
	for side in range(2):
		var th := TH_L if side == 0 else TH_R
		if fresh:
			_leg_t[side] = 1.0
		elif _leg_t[side] >= 1.0:
			for i in range(3):
				if (_leg_q[side][i] as Quaternion).angle_to((_q[th + i] as Quaternion).normalized()) > 0.75 * maxf(1.0, dt * 30.0):
					_leg_t[side] = 0.0
		if _leg_t[side] < 1.0:
			var done := smoothstep(0.0, 1.0, _leg_t[side])
			_leg_t[side] = minf(1.0, _leg_t[side] + dt / LEG_SECS)
			var e := (smoothstep(0.0, 1.0, _leg_t[side]) - done) / maxf(1.0 - done, 0.0001)
			for i in range(3):
				_q[th + i] = (_leg_q[side][i] as Quaternion).slerp((_q[th + i] as Quaternion).normalized(), e)
			_fk(th, th + 3)
		_leg_q[side] = [(_q[th] as Quaternion).normalized(), (_q[th + 1] as Quaternion).normalized(), (_q[th + 2] as Quaternion).normalized()]


## A foot on the ground stays where it is, in the world, until it is lifted. Walking, the capture
## says when that is; standing, he takes a small step whenever the body has moved or turned too far
## from his feet. Also fits the feet to slopes and craters.
var _knee_way := [Vector3.ZERO, Vector3.ZERO]  # where each knee pointed the moment before


## How far the legs are held to the line he runs on (0 = as captured).
func _leg_line(gait: Array, p: Dictionary) -> float:
	if String(p.get("pose", "stand")) != "stand" or ClipLibrary.kind(gait[0]) not in ["walk", "run", "sprint", "limp"]:
		return 0.0
	return smoothstep(0.3, 0.9, _speed_s)


## A boot keeps its pitch but not a turn or a tilt to the side: lifted behind him it hung with the toes
## outwards, and from the back every stride looked like a kick to the side.
func _true_boot(b: Basis, line: float) -> Basis:
	if line <= 0.0:
		return b
	var x := b.x.normalized()
	var y := clampf(x.y, -LEG_LINE[4], LEG_LINE[4])
	var z := clampf(x.z, -LEG_LINE[3], LEG_LINE[3])
	var goal := Vector3(sqrt(1.0 - y * y - z * z), y, z)
	if x.dot(goal) < -0.9:
		return b
	return Basis(Quaternion.IDENTITY.slerp(Quaternion(x, goal), line)) * b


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
		_knee_way = [Vector3.ZERO, Vector3.ZERO]
		moved = Vector3.ZERO
	_foot_last = root
	_foot_vel = _foot_vel.lerp(moved / maxf(dt, 0.001), 0.4)
	var gait: Array = p.get("gait", [])
	_hips_now = lerpf(_hips_now, _hips_up, 1.0 - exp(-dt * 8.0))
	_hips_up = 0.0
	if absf(_hips_now) > 0.001:  # a man who walks nearly straightens the leg he stands on; low in the hips he bends both
		_pelvis_cur.y += _hips_now
		_fk(PELVIS, NMAIN)
	var walking: bool = not gait.is_empty() and _act_whole.is_empty() and _clip_shot == ""
	var standing: bool = gait.is_empty() and _clip_shot == "" and (_act_whole.is_empty() or _clip_src in WALL_ACTS) and String(p.get("pose", "stand")) in ["stand", "crouch", "kneel"]
	var loop := {}
	if walking:
		loop = ClipLibrary.move(gait[0] if float(gait[2]) < 0.5 else gait[1])
	var target := [Vector3.ZERO, Vector3.ZERO]
	var turn := [0.0, 0.0]
	var want := [Vector3.ZERO, Vector3.ZERO]
	var way := [yaw, yaw]  # where each foot points in the movement itself
	var line := _leg_line(gait, p) if walking else 0.0
	for side in range(2):
		var th := TH_L if side == 0 else TH_R
		var ft := th + 2
		var at: Vector3 = (_glob[ft] as Transform3D).origin
		if line > 0.0:
			var mid: float = (_glob[PELVIS] as Transform3D).origin.x
			var half: float = (_glob[th] as Transform3D).origin.x - mid
			at.x = lerpf(at.x, mid + half * _ease_to((at.x - mid) / half, LEG_LINE[0], LEG_LINE[1]), line)
		elif standing and String(p.get("pose", "stand")) == "stand":
			at.x += (-0.035 if side == 0 else 0.035)  # stands square, feet apart
		want[side] = xf * (at - Vector3(0.0, _hips_now, 0.0))
		var toe: Vector3 = -_true_boot((_glob[ft] as Transform3D).basis, line).z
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
	# A foot swung out in front comes down on its heel, toes up.
	var toes := [0.0, 0.0]
	if walking and loop.has("con") and ClipLibrary.kind(gait[0]) in ["walk", "run"]:
		for side in range(2):
			var hip := (_glob[TH_L if side == 0 else TH_R] as Transform3D).origin
			toes[side] = smoothstep(0.10, 0.30, hip.z - (target[side] as Vector3).z) * 0.34 * (float(gait[4]) if gait.size() > 4 else 1.0)
			target[side] = (target[side] as Vector3) + Vector3(0.0, 0.055 * toes[side], 0.0)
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
		soles.append(_true_boot((_glob[(TH_L if side == 0 else TH_R) + 2] as Transform3D).basis, line))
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
		if line > 0.0:  # the knee drives forward, not in or out
			var ahead := Vector3(clampf(pole.x, -LEG_LINE[2], LEG_LINE[2]), pole.y, minf(pole.z, -0.5))
			pole = pole.lerp(ahead, line).normalized()
		var res := _two_bone(hip, target[side], THIGH, SHIN, pole, true)
		# Doubled up over his own foot, the knee must not change sides from one moment to the next.
		var along := (res[1] - hip as Vector3).normalized()
		var out: Vector3 = (res[0] - hip) - along * along.dot(res[0] - hip)
		if out.length() > 0.01:
			var way_out := out.normalized()
			var before: Vector3 = _knee_way[side]
			before = (before - along * along.dot(before)).normalized()
			var most := 14.0 * dt
			var off := before.signed_angle_to(way_out, along)
			if before != Vector3.ZERO and absf(off) > most:
				way_out = before.rotated(along, signf(off) * most)
				res = _two_bone(hip, target[side], THIGH, SHIN, way_out, true)
			_knee_way[side] = way_out
		_set_ik(th, th + 1, -1, res[0], res[1], true)
		var sole := Basis(Vector3.UP, clampf(turn[side], -1.0, 1.0)) * (soles[side] as Basis)
		if toes[side] > 0.01:
			sole = Basis(fwd.cross(Vector3.UP).normalized(), toes[side]) * sole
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
	if lod == 0 or _fingers_stale:
		hold.fingers(dt if lod == 0 else 1.0)  # farther off they keep the last grip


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
