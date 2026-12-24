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
## A soldier (or tank) the camera keeps centred on; panning lets go of him.
var follow = null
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
	var k: float = 0.12 if not sight else 0.12 * float(SIGHT_FOV[sight_zoom]) / 45.0
	drive_yaw -= rel.x * k * float(Settings.game.get("camera_speed", 1.0))
	drive_pitch = clampf(drive_pitch - rel.y * k, -35.0 if not sight else -12.0, 25.0)


func drive_zoom(step: int) -> void:
	if sight:
		sight_zoom = clampi(sight_zoom + step, 0, SIGHT_FOV.size() - 1)
	else:
		drive_dist = clampf(drive_dist * (0.88 if step > 0 else 1.14), 7.0, 32.0)


func _drive_cam(delta: float) -> void:
	var t = drive
	position = Vector3(t.global_position.x, position.y, t.global_position.z)
	if terrain != null:
		position.y = lerpf(position.y, terrain.height_at(position.x, position.z), minf(1.0, delta * 4.0))
	var y := deg_to_rad(drive_yaw)
	var p := deg_to_rad(drive_pitch)
	var look := Vector3(-sin(y) * cos(p), sin(p), -cos(y) * cos(p))
	if sight:
		cam.fov = SIGHT_FOV[sight_zoom]
		cam.near = 0.05
		var eye: Vector3 = t.sight_position()
		cam.global_transform = Transform3D(Basis(), eye).looking_at(eye + look, Vector3.UP)
		return
	cam.fov = 50.0
	cam.near = 0.1
	var pivot: Vector3 = t.global_position + Vector3(0.0, 2.6, 0.0)
	var eye2 := pivot - look * drive_dist + Vector3(0.0, 1.2, 0.0)
	if terrain != null:
		var g: float = terrain.height_at(eye2.x, eye2.z) + 0.6
		eye2.y = maxf(eye2.y, g)
	cam.global_transform = Transform3D(Basis(), eye2).looking_at(eye2 + look, Vector3.UP)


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
	if bool(Settings.game.get("edge_pan", true)) and DisplayServer.window_is_focused():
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
		var fp: Vector3 = follow.global_position
		position.x = lerpf(position.x, fp.x, minf(1.0, delta * 6.0))
		position.z = lerpf(position.z, fp.z, minf(1.0, delta * 6.0))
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
			var max_d := _max_zoom_distance()
			if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				_zoom_at = event.position
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				_target_distance = maxf(FREE_MIN_DIST if free else MIN_DIST, _target_distance * 0.85)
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
	if free:
		pitch = free_pitch
		p = deg_to_rad(free_pitch)
	cam.fov = diorama_fov
	cam.position = Vector3(sin(y) * cos(p), sin(p), cos(y) * cos(p)) * distance
	cam.near = clampf(distance * 0.015, 0.05 if free else 0.25, 2.5)
	if cam.is_inside_tree():
		cam.look_at(global_position + (Vector3.UP * 0.6 if free else Vector3.ZERO), Vector3.UP)
		# Subtle trauma² camera shake on Camera3D only (never affects mouse raycast or UI; frozen when PAUSED)
		if _trauma > 0.001 and not get_tree().paused and VfxConfig.shake_enabled:
			var sh := _trauma * _trauma
			cam.h_offset = sin(_shake_t * 1.9 + 0.7) * VfxConfig.SHAKE_MAX_OFFSET_M * sh
			cam.v_offset = cos(_shake_t * 2.3 + 1.4) * VfxConfig.SHAKE_MAX_OFFSET_M * sh
			cam.rotate_object_local(Vector3.FORWARD, deg_to_rad(sin(_shake_t * 1.5) * VfxConfig.SHAKE_MAX_ROLL_DEG * sh))
		else:
			cam.h_offset = 0.0
			cam.v_offset = 0.0
