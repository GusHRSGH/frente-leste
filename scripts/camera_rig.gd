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
	var k: float = 0.13 if not sight else 0.12 * float(SIGHT_FOV[sight_zoom]) / 45.0
	drive_yaw -= rel.x * k * float(Settings.game.get("camera_speed", 1.0))
	var min_p := -40.0 if is_man else (-35.0 if not sight else -12.0)
	var max_p := 74.0 if is_aa else (45.0 if is_man else 28.0)
	drive_pitch = clampf(drive_pitch - rel.y * k, min_p, max_p)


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
	var y := deg_to_rad(drive_yaw)
	var p := deg_to_rad(drive_pitch)
	var look := Vector3(-sin(y) * cos(p), sin(p), -cos(y) * cos(p))
	var is_man: bool = not t.has_method("is_tank") and not t.has_method("is_field_gun")
	var is_fg: bool = t.has_method("is_field_gun")
	if is_man:
		var right_v := Vector3(cos(y), 0.0, -sin(y))
		var p_idx: int = int(t.posture) if "posture" in t else 0
		var eye_h := 0.42 if p_idx == 2 else (1.02 if p_idx == 1 else 1.48)
		var is_sniper: bool = str(t.role) == "sniper" or str(t.weapon.get("name", "")).to_upper().contains("ZF") or str(t.weapon.get("name", "")).to_upper().contains("PU")
		if sight:
			cam.fov = (12.0 if sight_zoom == 0 else 7.5) if is_sniper else 32.0
			cam.near = 0.05
			var eye_m: Vector3 = t.global_position + Vector3(0.0, eye_h, 0.0) + look * (0.35 if is_sniper else -0.55) + right_v * (0.0 if is_sniper else 0.28)
			cam.global_transform = Transform3D(Basis(), eye_m).looking_at(eye_m + look * 40.0, Vector3.UP)
			_apply_drive_shake(0.30)
			return
		# Crisp Over-the-Shoulder third-person infantry camera
		cam.fov = 52.0
		cam.near = 0.08
		var pivot_m: Vector3 = t.global_position + Vector3(0.0, eye_h + 0.14, 0.0) + right_v * 0.46
		var eye_ots := pivot_m - look * 2.65
		if terrain != null:
			eye_ots.y = maxf(eye_ots.y, terrain.height_at(eye_ots.x, eye_ots.z) + 0.35)
		cam.global_transform = Transform3D(Basis(), eye_ots).looking_at(pivot_m + look * 28.0, Vector3.UP)
		_apply_drive_shake(0.55)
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
