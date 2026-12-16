extends Node3D
## Isometric-style camera: WASD/arrows pan, Q/E rotate, mouse wheel zoom.
## Keeps working while the game is paused.

var cam: Camera3D
var yaw := 45.0
var pitch := 55.0
var distance := 40.0
var terrain = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	cam = Camera3D.new()
	cam.fov = 35.0
	cam.far = 900.0
	add_child(cam)
	cam.current = true
	_update_cam()


func _process(delta: float) -> void:
	var move := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		move.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		move.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		move.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		move.x += 1.0
	if Input.is_key_pressed(KEY_Q):
		yaw += 70.0 * delta
	if Input.is_key_pressed(KEY_E):
		yaw -= 70.0 * delta
	var y := deg_to_rad(yaw)
	var fwd := Vector3(-sin(y), 0.0, -cos(y))
	var right := Vector3(cos(y), 0.0, -sin(y))
	position += (right * move.x - fwd * move.y) * distance * 0.9 * delta
	position.x = clampf(position.x, -148.0, 148.0)
	position.z = clampf(position.z, -148.0, 148.0)
	if terrain != null:
		position.y = lerpf(position.y, terrain.height_at(position.x, position.z), minf(1.0, delta * 4.0))
	_update_cam()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = maxf(12.0, distance * 0.9)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = minf(220.0, distance * 1.1)


func _update_cam() -> void:
	var y := deg_to_rad(yaw)
	var p := deg_to_rad(pitch)
	cam.position = Vector3(sin(y) * cos(p), sin(p), cos(y) * cos(p)) * distance
	if cam.is_inside_tree():
		cam.look_at(global_position, Vector3.UP)
