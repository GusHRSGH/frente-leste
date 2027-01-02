extends Node3D
## Isometric-style camera: WASD/arrows pan (Shift: faster), Q/E or the middle button rotate, the
## wheel zooms on what is under the mouse, Shift + middle button drags the ground (keys from Settings).
## Zoomed right in (down to ~3 m) it flattens to eye level, and it can follow one man.
## Keeps working while the game is paused.

@export var diorama_fov := WorldMetrics.CAM_FOV
var cam: Camera3D
var yaw := WorldMetrics.CAM_DEFAULT_YAW
var pitch := WorldMetrics.CAM_PITCH_DEFAULT
var distance := WorldMetrics.CAM_DEFAULT_DIST
var _target_distance := WorldMetrics.CAM_DEFAULT_DIST
var terrain = null
## Slow circle around the map (the battle behind the main menu).
var orbit := false
## A soldier (or tank) the camera keeps centred on; panning lets go of him and gives the old zoom back.
var follow = null:
	set(v):
		follow = v
		if v == null:
			follow_men = []
			if _back > 0.0:
				_target_distance = _back
				_back = 0.0
## Follow mode (FollowView): lower and closer than the normal view. More than one man: their middle.
var follow_men: Array = []
var blocked := Callable()  # (from, to) -> whether a house or the ground stands between
const FOLLOW := {  # distance, pitch, height looked at
	"man": [11.5, 18.0, 0.75], "squad": [34.0, 32.0, 0.4], "tank": [26.0, 21.0, 1.1]}
const FOLLOW_NEAR := 6.0
const FOLLOW_FAR := 90.0
var _back := 0.0  # the zoom to return to
var _low := 0.0  # 0: the normal view, 1: the follow view
var _low_pitch := 20.0
var _low_eye := 0.75
var _lift := 0.0  # degrees added to see over what stands in the way
var _lift_want := 0.0
var _lift_t := 0.0
var _own_turn := false  # the player has turned the view himself: leave it alone
var _was_at := Vector2.ZERO
const MIN_DIST := WorldMetrics.CAM_MIN_DIST
## Dev Mode: come down to a man's face and look from any angle.
const FREE_MIN_DIST := 2.5
var free := false
var free_pitch := 38.0
var _mmb_dragging := false
var _mmb_last := Vector2.ZERO
var _vel := Vector2.ZERO  # how fast it is sliding over the ground, so it starts and stops softly
var _yaw_vel := 0.0
var _zoom_at = null  # the point of the screen that stays put while zooming
var _glide = null  # where it is going by itself
var _trauma := 0.0
var _shake_t := 0.0


func add_trauma(amount: float, world_pos: Vector3) -> void:
	if not VfxConfig.shake_enabled or get_tree().paused:
		return
	var dist := Vector2(world_pos.x - global_position.x, world_pos.z - global_position.z).length()
	var atten := clampf(1.0 - dist / maxf(10.0, VfxConfig.SHAKE_FALLOFF_RADIUS), 0.0, 1.0)
	_trauma = clampf(_trauma + amount * atten * atten, 0.0, 1.0)
## Direct control of a tank: the camera rides behind it (or looks through the gunner's
## sight), turned by the mouse; the gun follows where it looks.
var drive = null
var drive_yaw := 0.0  # degrees, same sense as yaw: the view looks along (-sin, -cos)
var drive_pitch := -6.0  # degrees, negative looks down
var drive_dist := 13.0
var sight := false
var sight_zoom := 0  # 0: low power, 1: high power
var focus_zoom := false  # true when holding Shift or scrolled to focus zoom while aiming (1P & 3P)
var binoc := false  # true when looking through 6x30 field binoculars
var lean_target := 0.0  # -1 left, 0 center, +1 right
var lean_val := 0.0
var hold_breath := false
var braced := false
var free_look := false
var free_look_yaw := 0.0
var free_look_pitch := 0.0
var _sway_t := 0.0
var _vault_arc := 0.0
## A man under direct control: out of his own eyes instead of over his shoulder.
var first := false
var _man_at := Vector3.INF  # where he is, without the steps of the physics
var _eye_local := Vector3.INF
var _followed_id := 0
var _man_eye := 1.1
var _arm_len := 0.0  # how far behind him the camera is now
var _shoulder := 1.0
var _ads := 0.0
var _man_fov := 62.0
var _head_off = null  # whose head is hidden
var _binoc_off = null  # whose whole model/rifle is hidden while looking through binoculars
const SHOULDER := Vector3(0.31, 0.05, 1.3)  # right of, over and behind his head
const SIGHT_FOV := [14.0, 8.0]  # 2.5x and ~4.5x against the normal view


## Jump to a view at once (Dev Mode).
func frame(at: Vector3, dist: float, yaw_deg: float, pitch_deg: float) -> void:
	position = at
	distance = dist
	_target_distance = dist
	yaw = yaw_deg
	free_pitch = pitch_deg


## Goes down behind these units and stays with them.
func start_follow(units: Array, kind: String) -> void:
	var f: Array = FOLLOW[kind]
	if _back <= 0.0:
		_back = maxf(_target_distance, MIN_DIST)
		_target_distance = f[0]
		_low_pitch = f[1]
	_glide = null
	_own_turn = kind == "squad"
	_low_eye = f[2]
	_was_at = Vector2(units[0].global_position.x, units[0].global_position.z)
	follow = units[0]
	follow_men = units


func _follow_point() -> Vector3:
	if follow_men.size() < 2:
		return follow.global_position
	var sum := Vector3.ZERO
	for u in follow_men:
		sum += u.global_position
	return sum / follow_men.size()


## While he walks the view swings slowly round behind him; when a wall comes between, it rises.
func _follow_turn(delta: float) -> void:
	var p := Vector2(follow.global_position.x, follow.global_position.z)
	var go := p - _was_at
	_was_at = p
	if not _own_turn and not get_tree().paused and go.length() > 0.5 * delta and go.length() < 3.0:
		var want := rad_to_deg(atan2(-go.x, -go.y))
		yaw += wrapf(want - yaw, -180.0, 180.0) * (1.0 - exp(-delta * 1.3))
	_lift_t -= delta
	if _lift_t <= 0.0 and blocked.is_valid():
		_lift_t = 0.15
		var to := _follow_point() + Vector3.UP * (_low_eye + 0.3)
		if blocked.call(cam.global_position, to):
			_lift_want = minf(_lift_want + 6.0, 60.0 - _low_pitch)
		elif _lift_want > 0.0 and not blocked.call(global_position + _arm(_low_pitch + _lift_want - 6.0), to):
			_lift_want = maxf(0.0, _lift_want - 6.0)
	_lift = lerpf(_lift, _lift_want, 1.0 - exp(-delta * 4.0))


func _arm(pitch_deg: float) -> Vector3:
	var y := deg_to_rad(yaw)
	var p := deg_to_rad(pitch_deg)
	return Vector3(sin(y) * cos(p), sin(p), cos(y) * cos(p)) * distance


## Slides over to a place instead of jumping there.
func glide_to(p: Vector3) -> void:
	follow = null
	_glide = Vector2(p.x, p.z)


## The ground (a flat sheet at the camera's own height) under a point of the screen.
func _under(screen: Vector2) -> Variant:
	var from := cam.project_ray_origin(screen)
	var dir := cam.project_ray_normal(screen)
	if dir.y > -0.02:
		return null
	return from + dir * ((global_position.y - from.y) / dir.y)


func set_free(on: bool) -> void:
	free = on
	free_pitch = pitch
	if not on:
		_target_distance = maxf(_target_distance, MIN_DIST)


func drive_look(rel: Vector2) -> void:
	var is_man: bool = drive != null and is_instance_valid(drive) and not drive.has_method("is_tank") and not drive.has_method("is_field_gun")
	var is_aa: bool = drive != null and is_instance_valid(drive) and drive.has_method("is_spaa") and drive.is_spaa()
	var k: float = (0.13 * clampf(_man_fov / 62.0, 0.16, 1.0)) if is_man else (0.13 if not sight else 0.12 * float(SIGHT_FOV[sight_zoom]) / 45.0)
	var spd_k := float(Settings.game.get("camera_speed", 1.0))
	if free_look:
		if is_man:
			free_look_yaw = clampf(free_look_yaw - rel.x * k * spd_k, -95.0, 95.0)
			free_look_pitch = clampf(free_look_pitch - rel.y * k, -38.0, 38.0)
		else:
			free_look_yaw = wrapf(free_look_yaw - rel.x * k * spd_k, -180.0, 180.0)
			free_look_pitch = clampf(free_look_pitch - rel.y * k, -30.0, 42.0)
		return
	drive_yaw -= rel.x * k * spd_k
	var min_p := (-80.0 if first else -42.0) if is_man else (-35.0 if not sight else -12.0)
	var max_p := 74.0 if is_aa else (52.0 if is_man else 28.0)
	drive_pitch = clampf(drive_pitch - rel.y * k, min_p, max_p)


func man_zoom_factor() -> float:
	if drive == null or (not sight and not binoc):
		return 1.0
	var base := 68.0 if (first or binoc) else 58.0
	return clampf(base / maxf(_man_fov, 5.0), 1.0, 12.0)


func drive_zoom(step: int) -> void:
	if sight:
		sight_zoom = clampi(sight_zoom + step, 0, SIGHT_FOV.size() - 1)
	else:
		drive_dist = clampf(drive_dist * (0.88 if step > 0 else 1.14), 7.0, 32.0)


func _drive_cam(delta: float) -> void:
	var t = drive
	position = Vector3(t.global_position.x, position.y, t.global_position.z)
	if terrain != null:
		position.y = lerpf(position.y, terrain.height_at(position.x, position.z), minf(1.0, delta * 6.0))
	if not free_look and not get_tree().paused:
		free_look_yaw = lerpf(free_look_yaw, 0.0, 1.0 - exp(-delta * 11.0))
		free_look_pitch = lerpf(free_look_pitch, 0.0, 1.0 - exp(-delta * 11.0))
	var eff_yaw := drive_yaw + free_look_yaw
	var eff_pitch := clampf(drive_pitch + free_look_pitch, -72.0, 74.0)
	var y := deg_to_rad(eff_yaw)
	var p := deg_to_rad(eff_pitch)
	var look := Vector3(-sin(y) * cos(p), sin(p), -cos(y) * cos(p))
	var is_man: bool = not t.has_method("is_tank") and not t.has_method("is_field_gun")
	var is_fg: bool = t.has_method("is_field_gun")
	if is_man:
		_man_cam(delta, t, look, Vector3(cos(y), 0.0, -sin(y)))
		return
	if sight:
		cam.fov = SIGHT_FOV[sight_zoom]
		cam.near = 0.05
		var eye: Vector3 = t.sight_position()
		cam.global_transform = Transform3D(Basis(), eye).looking_at(eye + look, Vector3.UP)
		_apply_drive_shake(0.35)
		return
	cam.fov = 50.0
	cam.near = 0.1
	var pivot: Vector3 = (t.aim_point() + Vector3(0.0, 0.75, 0.0)) if is_fg else (t.global_position + Vector3(0.0, 2.6, 0.0))
	var eff_dist := clampf(drive_dist, 4.8, 16.0) if is_fg else drive_dist
	var eye2 := pivot - look * eff_dist + Vector3(0.0, 0.65 if is_fg else 1.2, 0.0)
	if terrain != null:
		var g: float = terrain.height_at(eye2.x, eye2.z) + 0.6
		eye2.y = maxf(eye2.y, g)
	cam.global_transform = Transform3D(Basis(), eye2).looking_at(eye2 + look, Vector3.UP)
	_apply_drive_shake(0.75)


var _sight_eye := Vector3.INF


## One man: over his shoulder, closer when he aims, out of his own eyes, or through his telescope.
func _man_cam(delta: float, t, look: Vector3, right_v: Vector3) -> void:
	var still := get_tree().paused
	focus_zoom = sight and (sight_zoom > 0 or hold_breath)
	if not still:
		lean_val = lerpf(lean_val, clampf(lean_target, -1.0, 1.0), 1.0 - exp(-delta * 11.0))
		_sway_t += delta
	var at: Vector3 = t.render_position()
	var scope: bool = sight and (str(t.role) == "sniper" or str(t.weapon.get("name", "")).to_upper().contains("ZF"))
	var own_eyes: bool = (first or scope or binoc) and t.is_active() and not t.is_down()
	if _followed_id != t.get_instance_id() or _man_at.distance_to(at) > 0.5:
		_followed_id = t.get_instance_id()
		_man_at = at
		_eye_local = Vector3.INF
		_sight_eye = Vector3.INF
		_ads = 0.0
	elif not still:
		_man_at = at if own_eyes else _man_at.lerp(at, 1.0 - exp(-delta * 32.0))
	if t.is_active():
		t.glide(_man_at)
	if sight and t.is_mortar() and t.is_active() and t.battle.soldier_mode != null:
		# What the observer sees with his glasses: the place the rounds should fall on, from above and a little short.
		_mask_head(null)
		var spot: Vector3 = t.battle.soldier_mode.mortar_point()
		var flat_look := (look * Vector3(1.0, 0.0, 1.0)).normalized()
		cam.fov = 44.0
		cam.near = 0.1
		cam.global_transform = Transform3D(Basis(), spot - flat_look * 30.0 + Vector3(0.0, 19.0, 0.0)).looking_at(spot, Vector3.UP)
		return
	_mask_binoc(t if binoc and t.is_active() and not t.is_down() else null)
	_mask_head(t if own_eyes and not binoc else null)
	if own_eyes:
		# The head goes up and down with the run: most of it, not all. Behind the sights the eye is where the sights are.
		# Filter only the animated head offset. Mouse look and the interpolated root stay direct.
		var offset: Vector3 = t.model.eye_world() - _man_at
		if _eye_local == Vector3.INF:
			_eye_local = offset
		elif not still:
			_eye_local = _eye_local.lerp(offset, 1.0 - exp(-delta * 16.0))
		var eye := _eye_local
		# While the rifle is up, use the same two samples as the arm solver.
		var held: Vector3 = t.model.hold.drawn_eye()
		if held != Vector3.INF and not binoc:
			var anchor: Vector3 = t.model.global_transform * held - _man_at
			eye = eye.lerp(anchor, smoothstep(0.0, 1.0, t.model.hold._view))
		_ads = move_toward(_ads, 1.0 if sight and not scope and not binoc else 0.0, delta * 5.0)
		_man_eye = eye.y
		var loose := Vector3(eye.x, _man_eye, eye.z) + (look * Vector3(1.0, 0.0, 1.0)).normalized() * 0.05
		var target_fov: float = 11.5 if binoc else ((6.2 if focus_zoom else 11.0) if scope else ((24.0 if focus_zoom else 36.0) if sight else 68.0))
		_man_fov = lerpf(_man_fov, target_fov, 1.0 - exp(-delta * 13.0))
		cam.fov = _man_fov
		cam.near = 0.035
		var from := _man_at + loose.lerp(eye, smoothstep(0.0, 1.0, _ads))
		# When looking steep down in 1P, keep eye slightly over chest so own webbing, legs & boots frame cleanly!
		if not binoc and drive_pitch < -45.0:
			var down_k := clampf((-drive_pitch - 45.0) / 32.0, 0.0, 1.0)
			var flat_f := Vector3(-sin(deg_to_rad(drive_yaw)), 0.0, -cos(deg_to_rad(drive_yaw)))
			from -= flat_f * (0.05 * down_k)
		# Organic 1P camera stride headbob + wounded limp + fence vault arc
		var cam_bob_roll := 0.0
		var is_wounded: bool = float(t.health) < 55.0 or not t.open_wounds.is_empty()
		var is_vaulting: bool = t.has_method("is_vaulting") and t.is_vaulting()
		if not still:
			_vault_arc = lerpf(_vault_arc, 1.0 if is_vaulting else 0.0, 1.0 - exp(-delta * 12.0))
		if not binoc and not still:
			var m_spd: float = float(t.model._speed_s)
			var m_ph: float = float(t.model._phase)
			var bob_k: float = clampf(m_spd / 1.5, 0.0, 1.4) * (0.15 if sight else 1.0) * (0.45 if braced else 1.0)
			var limp_bias: float = (0.65 * maxf(0.0, sin(m_ph))) if is_wounded else 0.0
			from.y += (absf(sin(m_ph)) * 0.022 + 0.018 * limp_bias) * bob_k + _vault_arc * 0.14
			from += right_v * (cos(m_ph) * 0.012 * bob_k)
			cam_bob_roll = cos(m_ph) * (0.55 + (1.35 if is_wounded else 0.0)) * bob_k + _vault_arc * 6.5
		if absf(lean_val) > 0.01:
			var lean_dir := right_v * signf(lean_val)
			var lean_dist := _free(from, lean_dir, absf(lean_val) * 0.38)
			from += lean_dir * lean_dist
		# Keep weapon/body aligned to drive_yaw while free_look turns only the head/camera!
		var wy := deg_to_rad(drive_yaw)
		var wp := deg_to_rad(drive_pitch)
		var weap_look := Vector3(-sin(wy) * cos(wp), sin(wp), -cos(wy) * cos(wp))
		t.model.view_look = weap_look
		t.model.view_ads = 0.0 if (binoc or free_look) else _ads
		t.model.view_lean = lean_val
		t.model.view_braced = braced
		t.model.view_breath = hold_breath
		t.model.view_wounded = is_wounded
		t.model.view_grenade = clampf(float(t.throw_windup), 0.0, 1.0)
		if t.battle != null and t.battle.soldier_mode != null:
			t.model.view_melee = float(t.battle.soldier_mode.melee_flash_t)
			t.model.view_inspect = float(t.battle.soldier_mode.inspect_t)
			t.model.view_bandage = 1.0 if (t.battle.soldier_mode._busy == "bandage" or str(t.act).begins_with("tie_")) else 0.0
		else:
			t.model.view_melee = 0.0
			t.model.view_inspect = 0.0
			t.model.view_bandage = 0.0
		if not binoc and _ads > 0.0 and t.model.hold._view > 0.9 and t.model.hold.mode in ["aim", "rest_aim", "prone_aim", "ready"]:
			# Along his look from the place behind the sights, nudged slightly forward/up so rear sights & hands read cleanly.
			var gun: Transform3D = t.model.gun_mi.global_transform
			var look_b := Basis.looking_at(look, Vector3.UP)
			var behind: Vector3 = gun.origin + look_b * (t.model.view_point() * gun.basis.get_scale()) + look_b * Vector3(0.0, 0.012, -0.025) - _man_at
			_sight_eye = behind if _sight_eye == Vector3.INF or _sight_eye.distance_to(behind) > 0.3 else _sight_eye.lerp(behind, 1.0 - exp(-delta * 22.0))
			from = from.lerp(_man_at + _sight_eye, smoothstep(0.3, 1.0, _ads))
			if absf(lean_val) > 0.01:
				var ld2 := right_v * signf(lean_val)
				from += ld2 * _free(from, ld2, absf(lean_val) * 0.36)
		else:
			_sight_eye = Vector3.INF
		# Prevent 1st-person camera from clipping through nearby walls, sandbags or tree trunks
		var anchor_body := _man_at + Vector3(0.0, clampf(from.y - _man_at.y, 0.22, 1.08), 0.0)
		var delta_cam := from - anchor_body
		var cam_dist := delta_cam.length()
		if cam_dist > 0.02:
			var clamped_d := _free(anchor_body, delta_cam / cam_dist, cam_dist)
			from = anchor_body + (delta_cam / cam_dist) * clamped_d
		# Subtle breathing sway in ADS/binoc (strongly damped by hold_breath and braced cover rest)
		var sway_look := look
		if (sight or binoc) and not still:
			var sway_amp := 0.0042 * (0.25 if hold_breath else 1.0) * (0.45 if braced else 1.0)
			sway_look = (look + right_v * (sin(_sway_t * 1.45) * sway_amp) + Vector3.UP * (cos(_sway_t * 1.05) * sway_amp * 0.85)).normalized()
		cam.global_transform = Transform3D(Basis(), from).looking_at(from + sway_look * 40.0, Vector3.UP)
		var total_roll := (-lean_val * 8.5) + cam_bob_roll
		if absf(total_roll) > 0.02:
			cam.rotate_object_local(Vector3.FORWARD, deg_to_rad(total_roll))
		_apply_drive_shake(0.30)
		return
	_eye_local = Vector3.INF
	# Lying down he stretches back from his elbows: the camera rises a little and goes behind his boots, or he is not in the picture.
	var flat: bool = t.is_active() and not t.is_down() and t.body_height() < 0.6
	var high: float = 0.3 if t.is_down() or not t.is_active() else (0.74 if flat else t.body_height() * 0.93)
	_man_eye = lerpf(_man_eye, high, 1.0 - exp(-delta * 9.0))
	var target_fov_ots: float = (23.0 if focus_zoom else 34.0) if sight else 58.0
	_man_fov = lerpf(_man_fov, target_fov_ots, 1.0 - exp(-delta * 12.0))
	cam.fov = _man_fov
	cam.near = 0.06
	var head := _man_at + Vector3(0.0, _man_eye, 0.0)
	# Out to the shoulder, then back: keep player shoulder, helmet & rifle framed on the left during 2.5x OTS ADS zoom.
	var want_side := SHOULDER.x * (1.28 if sight else 1.0) + lean_val * 0.48
	var side_dir := right_v * (1.0 if want_side >= 0.0 else -1.0)
	var free_side := _free(head, side_dir, absf(want_side)) * (1.0 if want_side >= 0.0 else -1.0)
	_shoulder = lerpf(_shoulder, free_side, 1.0 - exp(-delta * 14.0))
	var pivot_m := head + right_v * _shoulder + Vector3(0.0, -0.05 if sight else SHOULDER.y, 0.0)
	var room := _free(pivot_m, -look, (1.65 if flat else (1.58 if focus_zoom else 1.48)) if sight else (2.2 if flat else SHOULDER.z))
	_arm_len = room if room < _arm_len else lerpf(_arm_len, room, 1.0 - exp(-delta * 5.0))
	var eye_ots := pivot_m - look * _arm_len
	if terrain != null:
		eye_ots.y = maxf(eye_ots.y, terrain.height_at(eye_ots.x, eye_ots.z) + 0.16)
	cam.global_transform = Transform3D(Basis(), eye_ots).looking_at(pivot_m + look * 40.0, Vector3.UP)
	if absf(lean_val) > 0.01:
		cam.rotate_object_local(Vector3.FORWARD, deg_to_rad(-lean_val * 4.5))
	_apply_drive_shake(0.55)


## How far one gets that way before a wall, vehicle or trunk, up to `most`.
func _free(from: Vector3, way: Vector3, most: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(from, from + way * (most + 0.14), 1 | 4 | 8)
	q.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return most if hit.is_empty() else maxf(0.0, from.distance_to(hit["position"]) - 0.14)


func _mask_binoc(t) -> void:
	if t == _binoc_off:
		return
	if _binoc_off != null and is_instance_valid(_binoc_off) and _binoc_off.model != null:
		_binoc_off.model.visible = true
	_binoc_off = t
	if t != null and t.model != null:
		t.model.visible = false


func _mask_head(t) -> void:
	if t == _head_off:
		return
	if _head_off != null and is_instance_valid(_head_off) and _head_off.model != null:
		_head_off.model.hide_head(false)
		_head_off.model.view_look = Vector3.INF
	_head_off = t
	if t != null:
		t.model.hide_head(true)


func _apply_drive_shake(scale_k: float) -> void:
	if _trauma > 0.001 and not get_tree().paused and VfxConfig.shake_enabled:
		var sh := _trauma * _trauma * scale_k
		cam.h_offset = sin(_shake_t * 2.1 + 0.5) * VfxConfig.SHAKE_MAX_OFFSET_M * sh * 0.55
		cam.v_offset = cos(_shake_t * 2.5 + 1.2) * VfxConfig.SHAKE_MAX_OFFSET_M * sh * 0.55
		cam.rotate_object_local(Vector3.FORWARD, deg_to_rad(sin(_shake_t * 1.7) * VfxConfig.SHAKE_MAX_ROLL_DEG * sh * 0.7))
	else:
		cam.h_offset = 0.0
		cam.v_offset = 0.0


## Back to the commander's view after driving: same direction, above the tank.
func end_drive() -> void:
	free_look = false
	free_look_yaw = 0.0
	free_look_pitch = 0.0
	_mask_binoc(null)
	_mask_head(null)
	_man_at = Vector3.INF
	if drive != null and is_instance_valid(drive):
		position = Vector3(drive.global_position.x, position.y, drive.global_position.z)
		yaw = drive_yaw
	drive = null
	sight = false
	cam.fov = diorama_fov
	distance = maxf(distance, 30.0)
	_update_cam()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	cam = Camera3D.new()
	cam.fov = diorama_fov
	cam.far = 3200.0
	add_child(cam)
	cam.current = true
	_update_cam()


func _process(delta: float) -> void:
	# Real time, so the camera keeps its pace when the spectator speeds the battle up.
	delta = delta / maxf(Engine.time_scale, 0.01)
	if not get_tree().paused and _trauma > 0.0:
		_trauma = maxf(0.0, _trauma - VfxConfig.SHAKE_DECAY_PER_S * delta)
		_shake_t += delta * 24.0
	if orbit:
		yaw += 4.0 * delta
		pitch = 32.0
		_update_cam()
		return
	if drive != null:
		if is_instance_valid(drive):
			_drive_cam(delta)
			return
		end_drive()
	var speed := float(Settings.game.get("camera_speed", 1.0))
	var move := Vector2.ZERO
	if Input.is_action_pressed("cam_forward"):
		move.y -= 1.0
	if Input.is_action_pressed("cam_back"):
		move.y += 1.0
	if Input.is_action_pressed("cam_left"):
		move.x -= 1.0
	if Input.is_action_pressed("cam_right"):
		move.x += 1.0
	# Mouse at the edge of the window pans too (can be turned off in the options).
	if follow == null and bool(Settings.game.get("edge_pan", true)) and DisplayServer.window_is_focused():
		var mp := get_viewport().get_mouse_position()
		var vs := get_viewport().get_visible_rect().size
		var inside := mp.x >= 0.0 and mp.y >= 0.0 and mp.x <= vs.x and mp.y <= vs.y
		if inside and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			if mp.x < 4.0:
				move.x -= 1.0
			elif mp.x > vs.x - 5.0:
				move.x += 1.0
			if mp.y < 4.0:
				move.y -= 1.0
			elif mp.y > vs.y - 5.0:
				move.y += 1.0
	move = move.limit_length(1.0)
	if move != Vector2.ZERO:
		follow = null
		_glide = null
	if follow != null and (not is_instance_valid(follow) or not follow.visible):
		follow = null
	var turn := Input.get_axis("cam_rot_right", "cam_rot_left")
	if turn != 0.0:
		_own_turn = true
	_yaw_vel = lerpf(_yaw_vel, turn * 95.0 * speed, 1.0 - exp(-delta * (9.0 if turn != 0.0 else 12.0)))
	yaw += _yaw_vel * delta
	var y := deg_to_rad(yaw)
	var fwd := Vector3(-sin(y), 0.0, -cos(y))
	var right := Vector3(cos(y), 0.0, -sin(y))
	var pace := maxf(distance, 8.0) * 0.9 * speed * (2.0 if Input.is_key_pressed(KEY_SHIFT) else 1.0)
	_vel = _vel.lerp(move * pace, 1.0 - exp(-delta * (10.0 if move != Vector2.ZERO else 12.0)))
	position += (right * _vel.x - fwd * _vel.y) * delta
	if _glide != null:
		var left: Vector2 = _glide - Vector2(position.x, position.z)
		var step := left * (1.0 - exp(-delta * 7.0))
		position += Vector3(step.x, 0.0, step.y)
		if left.length() < 0.5:
			_glide = null
	if follow != null:
		var fp := _follow_point()
		if _back > 0.0:
			_follow_turn(delta)
		position.x = lerpf(position.x, fp.x, minf(1.0, delta * 6.0))
		position.z = lerpf(position.z, fp.z, minf(1.0, delta * 6.0))
	_low = move_toward(_low, 1.0 if _back > 0.0 else 0.0, delta * 1.6)
	if _back <= 0.0:
		_lift_want = 0.0
	if _mmb_dragging and not Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
		_mmb_dragging = false  # let go over a panel
	var pinned = null
	if _zoom_at != null and follow == null and _glide == null and absf(distance - _target_distance) > 0.05:
		pinned = _under(_zoom_at)
	else:
		_zoom_at = null
	distance = lerpf(distance, _target_distance, minf(1.0, delta * WorldMetrics.CAM_ZOOM_SMOOTH))
	if pinned != null:
		_update_cam()
		var now = _under(_zoom_at)
		if now != null:
			position += (pinned - now) * Vector3(1.0, 0.0, 1.0)
	var lim: float = terrain.HALF - 2.0 if terrain != null else 148.0
	position.x = clampf(position.x, -lim, lim)
	position.z = clampf(position.z, -lim, lim)
	if terrain != null:
		position.y = lerpf(position.y, terrain.height_at(position.x, position.z), minf(1.0, delta * 4.0))
	_update_cam()


func _unhandled_input(event: InputEvent) -> void:
	if orbit or drive != null:
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			_mmb_dragging = event.pressed
			_mmb_last = event.position
			return
		if event.pressed:
			var max_d := _max_zoom_distance() if _back <= 0.0 else FOLLOW_FAR
			if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				_zoom_at = event.position
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				_target_distance = maxf(FREE_MIN_DIST if free else (FOLLOW_NEAR if _back > 0.0 else MIN_DIST), _target_distance * 0.85)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_target_distance = minf(max_d, _target_distance * 1.17)
	elif event is InputEventMouseMotion and _mmb_dragging:
		var rel: Vector2 = event.position - _mmb_last
		_mmb_last = event.position
		if free:
			if event.shift_pressed:
				yaw -= rel.x * 0.25
				free_pitch = clampf(free_pitch + rel.y * 0.2, 3.0, 89.0)
				return
		elif not event.shift_pressed:
			yaw -= rel.x * 0.28 * float(Settings.game.get("camera_speed", 1.0))
			if _back > 0.0:
				_own_turn = true
				_low_pitch = clampf(_low_pitch + rel.y * 0.2, 9.0, 70.0)
			return
		# Shift: the ground under the mouse comes along with it.
		var a = _under(event.position - rel)
		var b = _under(event.position)
		if a != null and b != null:
			position += (a - b) * Vector3(1.0, 0.0, 1.0)
		follow = null
		_glide = null


func _max_zoom_distance() -> float:
	if terrain == null:
		return 280.0
	return clampf(terrain.HALF * WorldMetrics.CAM_MAX_DIST_MULT, 260.0, StrategicConfig.MAX_STRATEGIC_ZOOM_DIST)


func _update_cam() -> void:
	var y := deg_to_rad(yaw)
	# Strictly locked top-down Defilade diorama pitch (38°..56°): NEVER drops to horizontal eye-level.
	var max_d := _max_zoom_distance()
	pitch = WorldMetrics.pitch_for_distance(distance, max_d)
	var p := deg_to_rad(clampf(pitch, WorldMetrics.CAM_PITCH_MIN, WorldMetrics.CAM_PITCH_MAX))
	var low := smoothstep(0.0, 1.0, _low)
	if free:
		pitch = free_pitch
		p = deg_to_rad(free_pitch)
	elif low > 0.0:
		pitch = lerpf(rad_to_deg(p), _low_pitch + _lift, low)
		p = deg_to_rad(pitch)
	cam.fov = diorama_fov
	cam.position = Vector3(sin(y) * cos(p), sin(p), cos(y) * cos(p)) * distance
	if low > 0.0 and not free and terrain != null:  # never under the ground behind him
		cam.position.y = maxf(cam.position.y, terrain.height_at(position.x + cam.position.x, position.z + cam.position.z) + 0.8 - position.y)
	cam.near = clampf(distance * 0.015, 0.05 if free else 0.25, 2.5)
	if cam.is_inside_tree():
		cam.look_at(global_position + Vector3.UP * (0.6 if free else _low_eye * low), Vector3.UP)
		# Subtle trauma² camera shake on Camera3D only (never affects mouse raycast or UI; frozen when PAUSED)
		if _trauma > 0.001 and not get_tree().paused and VfxConfig.shake_enabled:
			var sh := _trauma * _trauma
			cam.h_offset = sin(_shake_t * 1.9 + 0.7) * VfxConfig.SHAKE_MAX_OFFSET_M * sh
			cam.v_offset = cos(_shake_t * 2.3 + 1.4) * VfxConfig.SHAKE_MAX_OFFSET_M * sh
			cam.rotate_object_local(Vector3.FORWARD, deg_to_rad(sin(_shake_t * 1.5) * VfxConfig.SHAKE_MAX_ROLL_DEG * sh))
		else:
			cam.h_offset = 0.0
			cam.v_offset = 0.0
