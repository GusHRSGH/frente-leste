class_name TankDriver
extends Node
## Direct control of one of our tanks (Fatia 2):
##  - W/S throttle and reverse, A/D steer (the camera keys, while driving).
##  - The mouse turns the view; the turret follows the crosshair at its real traverse speed
##    and the gunner sets the range on his sight.
##  - LMB fires the main gun, RMB the gunner's sight (wheel: magnification), 1/2/3 the round.
##  - The drive key or ESC hands the tank back to its crew.
## The crew still works the machine guns, loads and changes seats when someone is hit.

const MASK := 1 | 2 | 4

var battle
var tank = null
var aim_point := Vector3.ZERO
var aim_normal := Vector3.UP
var aim_hit = null  # what the crosshair is on (a tank, a soldier or null)
## --test-drive: the test sets throttle, steering and the view itself.
var scripted := false
## Soldier mode: this is his place, no key gets him out of it.
var bound := false


func active() -> bool:
	return tank != null and is_instance_valid(tank)


func take(t) -> void:
	if active():
		release()
	tank = t
	t.set_manual(true)
	var rig = battle.camera_rig
	rig.follow = null
	rig.drive = t
	rig.drive_yaw = rad_to_deg(t.heading + t.turret_yaw)
	rig.drive_pitch = -6.0
	rig.sight = false
	_capture_mouse(true)
	if bound:
		return
	battle._select([t], false)
	battle.hud.flash(L.tf("You command %s", [t.display_name]))
	battle.log_event("You take command of %s" % t.display_name)


func release() -> void:
	if tank != null and is_instance_valid(tank):
		tank.set_manual(false)
	tank = null
	battle.camera_rig.end_drive()
	_capture_mouse(false)


func _capture_mouse(on: bool) -> void:
	if DisplayServer.get_name() == "headless" or scripted:
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE


## The rounds this gun has, in the order of the number keys.
func rounds() -> Array:
	if not active():
		return []
	if tank.has_method("is_mg") and tank.is_mg():
		return ["MG"]
	var g_ammo: Dictionary = tank.def.get("gun", {}).get("ammo", {})
	var out: Array = []
	for k in ["AP", "HE", "APCR", "SMOKE"]:
		if g_ammo.has(k):
			out.append(k)
	for k in g_ammo.keys():
		if not out.has(k):
			out.append(k)
	return out


func _process(_delta: float) -> void:
	if tank == null:
		return
	if not is_instance_valid(tank) or not tank.is_active():
		var nm: String = tank.display_name if is_instance_valid(tank) else ""
		release()
		if nm != "" and not bound:
			battle.hud.flash(L.tf("%s is out of action", [nm]))
		return
	# The pause menu needs the pointer.
	var want_capture: bool = not battle.hud.menu_open() and not (bound and battle.soldier_mode.pointer())
	if DisplayServer.get_name() != "headless" and not scripted:
		var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		if captured != want_capture:
			_capture_mouse(want_capture)
	if scripted:
		_update_aim()
		return
	var thr := 0.0
	if Input.is_action_pressed("cam_forward"):
		thr += 1.0
	if Input.is_action_pressed("cam_back"):
		thr -= 1.0
	var steer := 0.0
	if Input.is_action_pressed("cam_left"):
		steer -= 1.0
	if Input.is_action_pressed("cam_right"):
		steer += 1.0
	if tank.has_method("is_tank"):
		tank.drive_throttle = thr
		tank.drive_steer = steer
		tank.manual_coax_fire = want_capture and (Input.is_key_pressed(KEY_SPACE) or Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE))
	elif "manual_steer" in tank:
		tank.manual_steer = steer
	if "manual_fire_held" in tank:
		tank.manual_fire_held = want_capture and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if battle.camera_rig != null:
		battle.camera_rig.free_look = want_capture and Input.is_key_pressed(KEY_ALT) and not battle.camera_rig.sight
	_update_aim()


## The crosshair is the centre of the screen: what is under it is what the gun is laid on.
func _update_aim() -> void:
	var cam: Camera3D = battle.camera_rig.cam
	if not cam.is_inside_tree():
		return
	var c := cam.get_viewport().get_visible_rect().size * 0.5
	var from := cam.project_ray_origin(c)
	var dir := cam.project_ray_normal(c)
	var ex: Array[RID] = [tank.get_rid()]
	var q := PhysicsRayQueryParameters3D.create(from + dir * 0.3, from + dir * 1200.0, MASK, ex)
	var hit: Dictionary = tank.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		aim_point = from + dir * 1200.0
		aim_normal = Vector3.UP
		aim_hit = null
	else:
		aim_point = hit["position"]
		aim_normal = hit["normal"]
		var col = hit["collider"]
		aim_hit = col if col != null and (col.has_method("is_tank") or col.has_method("take_hit")) else null
	if battle.camera_rig != null and battle.camera_rig.free_look:
		return
	tank.manual_aim = aim_point


## Called by the battle before its own input handling; true when the event was used here.
func handle_input(event: InputEvent) -> bool:
	if not active():
		return false
	if battle.hud.menu_open():
		return false
	var rig = battle.camera_rig
	if event is InputEventMouseMotion:
		rig.drive_look(event.relative)
		return true
	if event is InputEventMouseButton:
		if event.pressed:
			match event.button_index:
				MOUSE_BUTTON_LEFT:
					var why: String = tank.fire_block()
					if why != "":
						battle.hud.flash(L.t(why))
					tank.request_fire()
				MOUSE_BUTTON_RIGHT:
					rig.sight = not rig.sight
					if battle.sound != null:
						battle.sound.play_ui("optic", -6.0)
				MOUSE_BUTTON_WHEEL_UP:
					rig.drive_zoom(1)
				MOUSE_BUTTON_WHEEL_DOWN:
					rig.drive_zoom(-1)
		return true
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			# Space fires coaxial MG manually while driving (do not toggle game pause).
			return true
		if not bound and (event.keycode == KEY_ESCAPE or event.is_action_pressed("drive_tank")):
			release()
			return true
		if event.keycode >= KEY_1 and event.keycode <= KEY_4:
			var r := rounds()
			var i: int = event.keycode - KEY_1
			if i < r.size():
				tank.select_round(r[i])
				if battle.sound != null:
					battle.sound.play_ui("breech", -4.5)
				battle.hud.flash(L.tf("Load %s", [L.w(str(r[i]))]))
			return true
		# Driving keys are read every frame; keep them from panning or rotating anything.
		for a in ["cam_forward", "cam_back", "cam_left", "cam_right", "cam_rot_left", "cam_rot_right", "follow"]:
			if event.is_action_pressed(a):
				return true
	return false
