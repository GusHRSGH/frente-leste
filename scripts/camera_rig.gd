extends Node3D
## Isometric-style camera: WASD/arrows pan, Q/E rotate, mouse wheel zoom (keys from Settings).
## Zoomed right in (down to ~3 m) it flattens to eye level, and it can follow one man.
## Keeps working while the game is paused.

@export var diorama_fov := 25.0
var cam: Camera3D
var yaw := 45.0
var pitch := 39.0
var distance := 62.0
var terrain = null
## Slow circle around the map (the battle behind the main menu).
var orbit := false
## A soldier (or tank) the camera keeps centred on; panning lets go of him.
var follow = null
const MIN_DIST := 3.0
## Direct control of a tank: the camera rides behind it (or looks through the gunner's
## sight), turned by the mouse; the gun follows where it looks.
var drive = null
var drive_yaw := 0.0  # degrees, same sense as yaw: the view looks along (-sin, -cos)
var drive_pitch := -6.0  # degrees, negative looks down
var drive_dist := 13.0
var sight := false
var sight_zoom := 0  # 0: low power, 1: high power
const SIGHT_FOV := [14.0, 8.0]  # 2.5x and ~4.5x against the normal view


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
	if follow != null and (not is_instance_valid(follow) or not follow.visible):
		follow = null
	if Input.is_action_pressed("cam_rot_left"):
		yaw += 70.0 * speed * delta
	if Input.is_action_pressed("cam_rot_right"):
		yaw -= 70.0 * speed * delta
	var y := deg_to_rad(yaw)
	var fwd := Vector3(-sin(y), 0.0, -cos(y))
	var right := Vector3(cos(y), 0.0, -sin(y))
	position += (right * move.x - fwd * move.y) * maxf(distance, 8.0) * 0.9 * speed * delta
	if follow != null:
		var fp: Vector3 = follow.global_position
		position.x = lerpf(position.x, fp.x, minf(1.0, delta * 6.0))
		position.z = lerpf(position.z, fp.z, minf(1.0, delta * 6.0))
	var lim: float = terrain.HALF - 2.0 if terrain != null else 148.0
	position.x = clampf(position.x, -lim, lim)
	position.z = clampf(position.z, -lim, lim)
	if terrain != null:
		position.y = lerpf(position.y, terrain.height_at(position.x, position.z), minf(1.0, delta * 4.0))
	_update_cam()


func _unhandled_input(event: InputEvent) -> void:
	if orbit or drive != null:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = maxf(MIN_DIST, distance * (0.85 if distance < 16.0 else 0.9))
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var far: float = 280.0 if terrain == null else clampf(terrain.HALF * 3.8, 320.0, StrategicConfig.MAX_STRATEGIC_ZOOM_DIST)
			distance = minf(far, distance * (1.18 if distance < 16.0 else 1.1))


func _update_cam() -> void:
	var y := deg_to_rad(yaw)
	# Close in, the view comes down towards eye level and looks at the men, not the ground.
	var close := clampf((16.0 - distance) / 13.0, 0.0, 1.0)
	var p := deg_to_rad(lerpf(pitch, 19.0, close * close * (3.0 - 2.0 * close)))
	var look := Vector3(0.0, 1.1 * close, 0.0)
	cam.position = look + Vector3(sin(y) * cos(p), sin(p), cos(y) * cos(p)) * distance
	cam.near = 0.05 if distance < 10.0 else 0.1
	if terrain != null and close > 0.0:
		# Never below the ground behind the camera.
		var g: float = terrain.height_at(position.x + cam.position.x, position.z + cam.position.z) + 0.5
		if position.y + cam.position.y < g:
			cam.position.y = g - position.y
	if cam.is_inside_tree():
		cam.look_at(global_position + look, Vector3.UP)
