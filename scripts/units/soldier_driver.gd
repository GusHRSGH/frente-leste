class_name SoldierDriver
extends Node
## Direct control of any friendly infantry soldier (T, Gates of Hell / Men of War style):
##  - WASD: move (Shift: sprint), Z/X/C: Stand / Crouch / Prone
##  - Mouse: aim freely; LMB: fire weapon (hold for SMG/MG), RMB: precision aim / Sniper Scope
##  - V: out of his own eyes or over his shoulder, SPACE: over a low wall
##  - R: reload, G: throw grenade at crosshair, Tab: next squadmate, T / ESC: exit direct control

const MASK := 1 | 2 | 4 | 8

var battle
var soldier = null
var aim_point := Vector3.ZERO
var aim_hit = null
var recoil := 0.0  # visual & angular recoil kick (decays smoothly)
var scripted := false
var _fire_held := false
## Soldier mode: he is this man and nobody else, so no key lets go of him and being hit does not either.
var bound := false
var _pending := 0.0  # a click while his weapon was not up yet: he shoots as soon as it is
var _breath_exhausted := false
var braced := false
var hold_breath := false


func active() -> bool:
	return soldier != null and is_instance_valid(soldier)


func has_scope() -> bool:
	if not active():
		return false
	if str(soldier.role) == "sniper":
		return true
	var wn := str(soldier.weapon.get("name", "")).to_upper()
	return wn.contains("ZF") or wn.contains("PU") or wn.contains("SCOP")


func take(s) -> void:
	if battle.driver != null and battle.driver.active():
		battle.driver.release()
	if active():
		release()
	soldier = s
	s.set_manual(true)
	var rig = battle.camera_rig
	rig.follow = null
	rig.drive = s
	rig.drive_yaw = rad_to_deg(atan2(-s.facing.x, -s.facing.z))
	rig.drive_pitch = -4.0
	rig.sight = false
	rig.sight_zoom = 0
	recoil = 0.0
	_fire_held = false
	_capture_mouse(true)
	if bound:
		return
	battle._select([s], false)
	battle.hud.flash(L.tf("Direct control: %s", [s.display_name]))
	battle.log_event("You take direct control of %s" % s.display_name)


func release() -> void:
	if soldier != null and is_instance_valid(soldier):
		soldier.set_manual(false)
	soldier = null
	_fire_held = false
	recoil = 0.0
	if battle != null and battle.camera_rig != null:
		battle.camera_rig.end_drive()
	_capture_mouse(false)


func _capture_mouse(on: bool) -> void:
	if DisplayServer.get_name() == "headless" or scripted:
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE


func _cycle_squadmate(dir: int) -> void:
	if not active():
		return
	var sq: Array = battle.active_soldiers(soldier.team).filter(func(x): return x.squad_id == soldier.squad_id and x.role != "crew")
	if sq.size() <= 1:
		return
	var idx := sq.find(soldier)
	var next_s = sq[posmod(idx + dir, sq.size())]
	if next_s != soldier:
		if battle.sound != null:
			battle.sound.play_ui("click", -7.0)
		take(next_s)


func _process(delta: float) -> void:
	if soldier == null:
		return
	if bound and is_instance_valid(soldier) and not soldier.is_active():
		_fire_held = false
		_keep_mouse()
		return
	if not is_instance_valid(soldier) or not soldier.is_active():
		var nm: String = soldier.display_name if is_instance_valid(soldier) else ""
		release()
		if nm != "":
			battle.hud.flash(L.tf("%s is down", [nm]))
		return
	var want_capture := _keep_mouse()
	recoil = maxf(0.0, recoil - delta * 6.5)
	_update_aim()
	if scripted or get_tree().paused:
		return
	if bound and battle.soldier_mode != null and battle.soldier_mode.radial_open:
		_fire_held = false
		_pending = 0.0
		soldier.manual_move_dir = Vector3.ZERO
		return
	var mv := Vector2.ZERO
	if Input.is_action_pressed("cam_forward"):
		mv.y += 1.0
	if Input.is_action_pressed("cam_back"):
		mv.y -= 1.0
	if Input.is_action_pressed("cam_left"):
		mv.x -= 1.0
	if Input.is_action_pressed("cam_right"):
		mv.x += 1.0
	var y_rad := deg_to_rad(battle.camera_rig.drive_yaw)
	var fwd := Vector3(-sin(y_rad), 0.0, -cos(y_rad))
	var right := Vector3(cos(y_rad), 0.0, -sin(y_rad))
	var world_dir := (fwd * mv.y + right * mv.x)
	if world_dir.length_squared() > 0.001:
		world_dir = world_dir.normalized()
	soldier.manual_move_dir = world_dir
	var moving := world_dir.length_squared() > 0.01
	var shift_held := Input.is_key_pressed(KEY_SHIFT)
	var rig = battle.camera_rig
	# Stamina & hold-breath (Shift: sprint when moving out of ADS; hold breath when ADS)
	var wants_sprint: bool = shift_held and moving and not rig.sight and not rig.binoc and soldier.stamina > 0.05
	soldier.manual_sprint = wants_sprint
	if soldier.stamina <= 0.04:
		_breath_exhausted = true
	elif soldier.stamina >= 0.25:
		_breath_exhausted = false
	hold_breath = shift_held and (rig.sight or rig.binoc) and not _breath_exhausted and not moving
	if wants_sprint:
		soldier.stamina = maxf(0.0, soldier.stamina - delta * 0.16)
	elif hold_breath:
		soldier.stamina = maxf(0.0, soldier.stamina - delta * 0.22)
	else:
		var rec_rate := 0.24 if (not moving and soldier.posture >= soldier.Posture.CROUCH) else 0.16
		soldier.stamina = minf(1.0, soldier.stamina + delta * rec_rate)
	# Automatic cover weapon rest (braced) when stationary prone or behind cover
	braced = not moving and (soldier.posture == soldier.Posture.PRONE or soldier.current_cover() != null or soldier._cover_top > 0.35)
	rig.braced = braced
	rig.hold_breath = hold_breath
	rig.free_look = want_capture and Input.is_key_pressed(KEY_ALT) and not rig.sight and not rig.binoc
	# Manual lean Q / E (E yields to drag/tow in SoldierBattle when near downed mate/gun)
	var want_lean := 0.0
	if not rig.binoc and (not bound or (not battle.soldier_mode.radial_open and not battle.soldier_mode.map_open)):
		if Input.is_key_pressed(KEY_Q):
			want_lean -= 1.0
		if Input.is_key_pressed(KEY_E) and (not bound or not battle.soldier_mode.e_has_action()):
			want_lean += 1.0
	rig.lean_target = want_lean
	soldier.manual_aim_point = aim_point
	soldier.manual_sight = rig.sight and not rig.binoc
	soldier.manual_facing = fwd
	if _pending > 0.0:
		_pending -= delta
		if _try_fire(false):
			_pending = 0.0
	if _fire_held and want_capture:
		_try_fire(true)


## The pointer belongs to the view, except while a menu or radial wheel is open.
func _keep_mouse() -> bool:
	var want: bool = not battle.hud.menu_open() and not (bound and battle.soldier_mode.wants_cursor())
	if DisplayServer.get_name() != "headless" and not scripted and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED) != want:
		_capture_mouse(want)
	return want


func _try_fire(held: bool) -> bool:
	if not active() or get_tree().paused:
		return false
	if soldier.has_method("is_vaulting") and soldier.is_vaulting():
		return false
	var wtype := str(soldier.weapon.get("type", "rifle"))
	var is_auto := wtype in ["smg", "mg"]
	if held and not is_auto:
		return false
	var ads: bool = battle.camera_rig.sight
	if soldier.is_mortar():
		return not held and battle.soldier_mode != null and battle.soldier_mode.drop_round()
	var fired: bool = soldier.manual_fire_at(aim_point, ads)
	if fired:
		var kick := (0.24 if wtype == "smg" else (0.34 if wtype == "mg" else 0.62)) * (0.55 if braced else 1.0)
		recoil = clampf(recoil + kick, 0.0, 2.2)
		battle.camera_rig.drive_pitch = clampf(battle.camera_rig.drive_pitch + kick * (0.42 if ads else 0.72), -40.0, 45.0)
		battle.camera_rig.add_trauma(0.11 if is_auto else 0.17, soldier.global_position)
		if bound and battle.soldier_mode != null and battle.soldier_mode.has_method("on_player_shot"):
			battle.soldier_mode.on_player_shot()
	return fired


func _update_aim() -> void:
	var cam: Camera3D = battle.camera_rig.cam
	if not cam.is_inside_tree():
		return
	var c := cam.get_viewport().get_visible_rect().size * 0.5
	var from := cam.project_ray_origin(c)
	var dir := cam.project_ray_normal(c)
	var ex: Array[RID] = [soldier.get_rid()]
	# Past himself: in 1st-person stay right in front of the eye so close walls/sandbags are NEVER skipped!
	var skip := 0.08 if battle.camera_rig.first else maxf(0.12, (soldier.head_position() - from).dot(dir) + 0.10)
	var q := PhysicsRayQueryParameters3D.create(from + dir * skip, from + dir * 700.0, MASK, ex)
	q.hit_from_inside = true
	var hit: Dictionary = soldier.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		aim_point = from + dir * 700.0
		aim_hit = null
	else:
		aim_point = hit["position"]
		var col = hit["collider"]
		aim_hit = col if col != null and (col.has_method("is_tank") or col.has_method("take_hit")) else null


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
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if bound and battle.soldier_mode != null:
					if battle.soldier_mode.binoc_open:
						if event.pressed:
							battle.soldier_mode.binoc_spot()
						return true
					if battle.soldier_mode.build_mode != "":
						if event.pressed:
							battle.soldier_mode.place_build()
						return true
				_fire_held = event.pressed
				if event.pressed and not _try_fire(false):
					_pending = 1.4
			MOUSE_BUTTON_RIGHT:
				if event.pressed:
					if bound and battle.soldier_mode != null:
						if battle.soldier_mode.binoc_open:
							battle.soldier_mode.toggle_binoc(false)
							return true
						if battle.soldier_mode.build_mode != "":
							battle.soldier_mode.cancel_build()
							return true
					rig.sight = not rig.sight
					if battle.sound != null:
						battle.sound.play_ui("optic" if has_scope() else "click", -6.5)
			MOUSE_BUTTON_MIDDLE:
				if event.pressed and bound and battle.soldier_mode != null:
					battle.soldier_mode.melee_strike()
			MOUSE_BUTTON_WHEEL_UP:
				if event.pressed:
					rig.drive_zoom(1)
			MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					rig.drive_zoom(-1)
		return true
	if event is InputEventKey and event.pressed and not event.echo:
		if not bound and (event.keycode == KEY_ESCAPE or event.is_action_pressed("drive_tank")):
			release()
			return true
		match event.keycode:
			KEY_V:
				rig.first = not rig.first
				return true
			KEY_SPACE:
				soldier.manual_vault()
				return true
			KEY_Z:
				soldier.forced_posture = 0
				soldier.posture = 0
				return true
			KEY_X:
				soldier.forced_posture = 1
				soldier.posture = 1
				return true
			KEY_C:
				soldier.forced_posture = 2
				soldier.posture = 2
				return true
			KEY_R:
				soldier.manual_reload()
				return true
			KEY_G:
				if soldier.can_throw_now():
					soldier.manual_throw_grenade(aim_point)
				else:
					battle.hud.flash("No grenades ready")
				return true
			KEY_TAB when not bound:
				_cycle_squadmate(1)
				return true
		for a in ["cam_forward", "cam_back", "cam_left", "cam_right", "cam_rot_left", "cam_rot_right", "follow"]:
			if event.is_action_pressed(a):
				return true
	return false
