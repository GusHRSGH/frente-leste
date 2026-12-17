extends Node3D
## Isometric-style camera: WASD/arrows pan, Q/E rotate, mouse wheel zoom (keys from Settings).
## Zoomed right in (down to ~3 m) it flattens to eye level, and it can follow one man.
## Keeps working while the game is paused.

var cam: Camera3D
var yaw := 45.0
var pitch := 55.0
var distance := 40.0
var terrain = null
## Slow circle around the map (the battle behind the main menu).
var orbit := false
## A soldier (or tank) the camera keeps centred on; panning lets go of him.
var follow = null
const MIN_DIST := 3.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	cam = Camera3D.new()
	cam.fov = 35.0
	cam.far = 900.0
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
	if orbit:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = maxf(MIN_DIST, distance * (0.85 if distance < 16.0 else 0.9))
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var far: float = 220.0 if terrain == null else clampf(220.0 * terrain.HALF / 150.0, 220.0, 340.0)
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
