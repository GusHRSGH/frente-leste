class_name FieldGun
extends AnimatableBody3D
## Emplaced, crewed, pushable, towable & capturable WWII Field Gun (AT, AA, Heavy MG).
## Spawns real physical Soldier crewmen behind the gun shield; when unmanned, any allied
## or enemy squad can re-crew/capture it, and prime movers (Opel Blitz, ZiS-5, Sd.Kfz. 251)
## can hook and tow it at road speed across the battlefield.

const Shell = preload("res://scripts/combat/shell.gd")
const TankModel = preload("res://scripts/vehicles/tank_model.gd")
const BodyMesh = preload("res://scripts/units/body_mesh.gd")
const WeaponMesh = preload("res://scripts/units/weapon_mesh.gd")
const HQ_DIR := "res://assets/models/vehicles/"
const SCALE := WorldMetrics.VEHICLE_SCALE

var battle
var team := 0
## Which commander of the side leads it (Skirmish); 0 is the player on his side.
var cmdr := 0
var kind := "pak36"
var def: Dictionary = {}
var short_name := "PaK 36"
var display_name := "PaK 36"
var number := 1
var state := "active"  # "active" | "destroyed"
var hp := 260.0
var max_hp := 260.0
var heading := 0.0
var gun_yaw := 0.0
var gun_pitch := 0.0
var recoil_z := 0.0
var selected := false
var seen := true
var hold_position := false
var roe := 0
var kills := 0
var last_fired_time := -100.0
var reload_left := 0.0
var clip_left := 0
var loaded := "AP"
var ammo: Dictionary = {}
var mg_ammo := 0
var mg_burst_left := 0
var mg_fire_cd := 0.0
var _think_t := 0.2

var target = null
var focus_target = null
var push_goal = null
var order_goal = null
var waypoints: Array = []
var path := PackedVector3Array()
var path_index := 0
var end_facing = null         # which way the muzzle is to point once there
var _turn_goal = null
var move_mode := "jog"
var squad_id := -1
var forced_posture := -1
var facing := Vector3(0.0, 0.0, -1.0)
var watch_dir := Vector3.ZERO
var _reaction_delay := 0.0
var manual := false
var manual_aim := Vector3.ZERO
var manual_fire_held := false
var manual_steer := 0.0
var speed := 0.0
var _manual_fire := false
var want_round := "AP"
var ambush_dir := Vector3.ZERO
var ambush_half_arc := 0.0
var turret_yaw: float:
	get:
		return gun_yaw
	set(v):
		gun_yaw = v

## What a mounted machine gun fires, in the shape of a soldier's weapon.
var weapon: Dictionary:
	get:
		return battle.weapons.get(str(def.get("mg", {}).get("weapon_id", "mg34")), {})

var crew: Array = []          # live Soldier instances manning this gun
var towed_by = null           # Tank/truck towing this gun
var passengers: Array = []    # unused compatibility stub

var root_node: Node3D
var carriage_node: Node3D
var shield_node: Node3D
var gun_node: Node3D
var muzzle_socket: Node3D
var aa_aim_pos := Vector3.ZERO
var aa_lock_until := -10.0
var _gun_rest_pos := Vector3.ZERO
var _ring: MeshInstance3D
var _paint_mats: Array = []
var hq := false
static var _paint_shader: Shader


func _ready() -> void:
	sync_to_physics = false


func setup(b, t: int, k: String, d: Dictionary, pos: Vector3, num: int, spawn_crew := true) -> void:
	sync_to_physics = false
	battle = b
	team = t
	kind = k
	def = d
	number = num
	short_name = str(d.get("short", k))
	display_name = "%s #%d" % [short_name, num]
	portable = bool(d.get("portable", false))
	max_hp = float(d.get("hp", 260.0))
	hp = max_hp
	heading = -PI * 0.5 if team == 0 else PI * 0.5
	collision_layer = 4
	collision_mask = 0
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.9, 1.35, 2.8) * SCALE
	col.shape = box
	col.position = Vector3(0.0, 0.72 * SCALE, 0.3 * SCALE)
	add_child(col)

	if is_mg():
		mg_ammo = int(d.get("mg", {}).get("ammo", 1500))
	else:
		var am: Dictionary = d.get("gun", {}).get("ammo", {})
		for ak in am.keys():
			ammo[ak] = int(am[ak]["count"])
		clip_left = int(d.get("gun", {}).get("clip", 0))
		if ammo.has("AP") and int(ammo["AP"]) > 0:
			loaded = "AP"
			ammo["AP"] -= 1
		elif ammo.has("HE") and int(ammo["HE"]) > 0:
			loaded = "HE"
			ammo["HE"] -= 1

	_build_visuals()
	var y: float = battle.terrain.h(pos)
	global_position = Vector3(pos.x, y, pos.z)
	rotation.y = heading
	_align_to_terrain()
	if spawn_crew:
		_spawn_initial_crew()


func _build_visuals() -> void:
	root_node = Node3D.new()
	# What men carry is as big as in their hands.
	size = WorldMetrics.SOLDIER_SCALE if bool(def.get("portable", false)) else SCALE
	root_node.scale = Vector3.ONE * size
	add_child(root_node)

	var glb_path := HQ_DIR + kind + ".glb"
	if not ResourceLoader.exists(glb_path):
		push_error("[FieldGun] Missing HQ model GLB: " + glb_path)
		return
	var sc: PackedScene = load(glb_path)
	if sc == null:
		push_error("[FieldGun] Failed to load HQ model GLB: " + glb_path)
		return
	var inst := sc.instantiate()
	var pmat := _make_paint_material()
	var meshes: Dictionary = {}
	for n in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		meshes[mi.name] = mi
	inst.queue_free()

	carriage_node = Node3D.new()
	carriage_node.name = "Carriage"
	root_node.add_child(carriage_node)
	shield_node = Node3D.new()
	shield_node.name = "Shield"
	root_node.add_child(shield_node)
	gun_node = Node3D.new()
	gun_node.name = "Gun"
	var gy := float(def.get("gun_y", 0.85))
	gun_node.position = Vector3(0.0, gy, 0.0)
	_gun_rest_pos = gun_node.position
	shield_node.add_child(gun_node)

	for mname in meshes.keys():
		var src: MeshInstance3D = meshes[mname]
		if mname == "Folded":
			_folded = src.mesh  # the mount as it is carried on a back
			continue
		var dst := MeshInstance3D.new()
		dst.name = mname
		dst.mesh = src.mesh
		if pmat != null:
			dst.material_override = pmat
		dst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if mname == "Hull" or mname == "Carriage":
			carriage_node.add_child(dst)
		elif mname == "Shield":
			shield_node.add_child(dst)
		elif mname == "Gun":
			gun_node.add_child(dst)
		else:
			carriage_node.add_child(dst)
	hq = not meshes.is_empty()
	if def.has("weapon_model"):
		# The very weapon he has on his shoulder when they move.
		var wm: Dictionary = WeaponMesh.get_weapon(String(def["weapon_model"]), "mg")
		_weapon = MeshInstance3D.new()
		_weapon.name = "Weapon"
		_weapon.mesh = _without_bipod(wm)
		if not wm.get("hq", false):
			_weapon.material_override = BodyMesh.material()
		gun_node.add_child(_weapon)

	# Canonical 3D MuzzleSocket strictly on the actual frontmost barrel vertex ring!
	var tip := Vector3(0.0, 0.0, float(def.get("muzzle_z", -2.2)))
	if _weapon != null:
		tip = Vector3(0.0, 0.02, -0.89)
	elif meshes.has("Gun") and (meshes["Gun"] as MeshInstance3D).mesh != null:
		var faces := (meshes["Gun"] as MeshInstance3D).mesh.get_faces()
		if not faces.is_empty():
			var min_z := INF
			for v in faces:
				if v.z < min_z:
					min_z = v.z
			var sx := 0.0
			var sy := 0.0
			var cnt := 0
			for v in faces:
				if v.z <= min_z + 0.06:
					sx += v.x
					sy += v.y
					cnt += 1
			if cnt > 0:
				tip = Vector3(sx / float(cnt), sy / float(cnt), min_z)
	muzzle_socket = Node3D.new()
	muzzle_socket.name = "MuzzleSocket"
	muzzle_socket.position = tip
	gun_node.add_child(muzzle_socket)

	# Crisp tactical ground selection ring
	_ring = MeshInstance3D.new()
	var tor := TorusMesh.new()
	var wide := 0.80 if is_mg() else 1.45
	tor.inner_radius = wide - 0.05
	tor.outer_radius = wide
	tor.rings = 40
	tor.ring_segments = 6
	_ring.mesh = tor
	_ring.scale = Vector3(1.0, 0.1, 1.0)
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.94, 0.50, 0.24, 0.85)
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring.material_override = rm
	_ring.position = Vector3(0.0, 0.08, 0.2)
	_ring.visible = false
	add_child(_ring)


## The bipod comes off when the weapon sits on a mount.
static func _without_bipod(wm: Dictionary) -> Mesh:
	return wm["parts"]["Body"] if wm.has("parts") and wm["parts"].has("Body") else wm["mesh"]


func _make_paint_material() -> ShaderMaterial:
	if _paint_shader == null:
		_paint_shader = Shader.new()
		_paint_shader.code = TankModel.PAINT_SHADER
	var stem := HQ_DIR + kind
	var sm := ShaderMaterial.new()
	sm.shader = _paint_shader
	for p: String in ["col", "nrm", "orm"]:
		var fpath: String = "%s_%s.webp" % [stem, p]
		if ResourceLoader.exists(fpath):
			sm.set_shader_parameter(p, load(fpath))
	sm.set_shader_parameter("dust", 0.7)
	sm.set_shader_parameter("whitewash", TankModel._winter_whitewash)
	BodyMesh.add_filled(sm)
	sm.set_shader_parameter("tint", Vector3(0.60, 0.60, 0.58))  # out in the weather, not fresh from the works
	_paint_mats.append(sm)
	TankModel._live_paint_mats.append(weakref(sm))
	return sm


func _spawn_initial_crew() -> void:
	var n_crew := int(def.get("crew", 3))
	var slots: Array = []
	var side_w := "kar98k" if team == 0 else "mosin"
	var smg_w := "mp40" if team == 0 else "ppsh41"
	var arm := "infantry" if is_mg() else ("armour" if team == 0 and kind.begins_with("pak") else "artillery")  # Panzerjäger wore pink
	for i in range(n_crew):
		# Infantrymen in field uniform; "crew" only keeps the squad commanders' hands off them.
		slots.append({"role": "crew", "dress": "rifleman", "arm": arm, "weapon": smg_w if i == 0 and not is_mg() else side_w})
	var sq_id: int = battle.spawn_squad(team, slots, global_position + Vector3(0, 0, 1.5), short_name + " Crew", hull_forward())
	var men: Array = battle.squad_members(team, sq_id)
	for s in men:
		assign_crewman(s)


# ---------------------------------------------------------------- queries

func is_field_gun() -> bool:
	return true


func is_mg() -> bool:
	return bool(def.get("is_mg", false))


func is_active() -> bool:
	return state == "active" and crew_alive() > 0


func is_alive() -> bool:
	return state == "active"


func is_unmanned() -> bool:
	return state == "active" and crew_alive() == 0


func is_moving() -> bool:
	return push_goal != null or towed_by != null


func crew_needed() -> int:
	return maxi(0, int(def.get("crew", 3)) - crew_alive())


func crew_alive() -> int:
	var n := 0
	for s in crew:
		if is_instance_valid(s) and s.is_active():
			n += 1
	return n


func hull_forward() -> Vector3:
	return Vector3(-sin(heading), 0.0, -cos(heading))


func gun_forward() -> Vector3:
	if gun_node != null and gun_node.is_inside_tree():
		return (-gun_node.global_transform.basis.z).normalized()
	var a := heading + gun_yaw
	return Vector3(-sin(a), sin(gun_pitch), -cos(a)).normalized()


func aim_point() -> Vector3:
	return global_position + Vector3(0.0, 0.9 * SCALE, 0.0)


func head_position() -> Vector3:
	return global_position + Vector3(0.0, 1.18 * SCALE, 0.0)


func observer_eye() -> Vector3:
	return global_position + Vector3(0.0, 1.35 * SCALE, 0.0)


func muzzle_world_position() -> Vector3:
	if muzzle_socket != null and muzzle_socket.is_inside_tree():
		return muzzle_socket.global_position
	var mz := float(def.get("muzzle_z", -2.2))
	if gun_node != null and gun_node.is_inside_tree():
		return gun_node.global_transform * Vector3(0.0, 0.0, mz)
	return aim_point() + gun_forward() * absf(mz) * SCALE


func muzzle_position() -> Vector3:
	return muzzle_world_position()


func gun_direction() -> Vector3:
	return gun_forward()


func turret_forward() -> Vector3:
	return gun_forward()


func sight_position() -> Vector3:
	var dir_f := gun_forward()
	return aim_point() + Vector3(0.0, 0.42, 0.0) + dir_f * 0.25


func is_spaa() -> bool:
	return kind in ["flak38", "aa37"]


func is_flamethrower() -> bool:
	return false


func is_rocket_artillery() -> bool:
	return false


func is_indirect_mortar() -> bool:
	return false


func can_move() -> bool:
	return false


func kmh() -> float:
	return 0.0


func ammo_total() -> int:
	if is_mg():
		return mg_ammo
	var tot := 0
	for k in ammo.keys():
		tot += int(ammo[k])
	return tot + (1 if loaded != "" else 0)


func set_manual(on: bool) -> void:
	manual = on
	manual_fire_held = false
	_manual_fire = false
	manual_steer = 0.0
	if on:
		push_goal = null
		order_goal = null
		waypoints.clear()


func request_fire() -> void:
	_manual_fire = true


func fire_block() -> String:
	if state != "active":
		return "gun destroyed"
	if crew_alive() <= 0:
		return "no gunner"
	if is_mg():
		return "" if mg_ammo > 0 else "out of ammunition"
	if loaded == "":
		return "loading" if ammo_total() > 0 else "out of ammunition"
	return ""


func select_round(r: String) -> void:
	if is_mg():
		return
	if not def.get("gun", {}).get("ammo", {}).has(r):
		return
	want_round = r
	if loaded != "" and loaded != r and int(ammo.get(r, 0)) > 0:
		ammo[loaded] = int(ammo.get(loaded, 0)) + 1
		loaded = ""
		reload_left = float(def.get("gun", {}).get("reload", 3.5)) * 0.75


func pen_at(am_def: Dictionary, dist: float) -> float:
	var p100 := float(am_def.get("pen_100", am_def.get("pen", 50.0)))
	var p500 := float(am_def.get("pen_500", p100 * 0.72))
	var t := clampf((dist - 100.0) / 400.0, 0.0, 1.0)
	return maxf(4.0, lerpf(p100, p500, t))


func _can_penetrate(tgt_tk, dist: float) -> bool:
	if is_mg() or tgt_tk == null:
		return false
	var rk := loaded if loaded != "" else want_round
	var am_def: Dictionary = def.get("gun", {}).get("ammo", {}).get(rk, {})
	if am_def.is_empty():
		return rk == "HE"
	var front_arm := float(tgt_tk.def.get("armor", {}).get("hull", {}).get("front", [40.0])[0])
	return pen_at(am_def, dist) >= front_arm * 0.85


func set_ambush_sector(world_pt: Vector3, half_arc_deg := 35.0) -> void:
	var d := world_pt - global_position
	d.y = 0.0
	if d.length_squared() < 0.1:
		return
	ambush_dir = d.normalized()
	ambush_half_arc = deg_to_rad(clampf(half_arc_deg, 10.0, 75.0))
	watch_dir = ambush_dir
	hold_position = true
	push_goal = null
	order_goal = null
	waypoints.clear()


func clear_ambush_sector() -> void:
	ambush_dir = Vector3.ZERO
	ambush_half_arc = 0.0


func in_ambush_sector(world_pt: Vector3) -> bool:
	if ambush_half_arc <= 0.001 or ambush_dir.length_squared() < 0.1:
		return true
	var d := world_pt - global_position
	d.y = 0.0
	if d.length_squared() < 0.01:
		return true
	return ambush_dir.dot(d.normalized()) >= cos(ambush_half_arc)


func concealment_factor() -> float:
	return 0.62 if ambush_half_arc > 0.001 else 1.0


func aim_at_air_target(air_pos: Vector3) -> void:
	aa_aim_pos = air_pos
	aa_lock_until = battle.sim_time + 0.65


func is_aimed_at_air(air_pos: Vector3) -> bool:
	var to := (air_pos - muzzle_world_position()).normalized()
	return gun_forward().dot(to) >= cos(deg_to_rad(22.0))


func can_tow_me(veh) -> bool:
	if state != "active" or not bool(def.get("towable", true)) or towed_by != null:
		return false
	if veh == null or not is_instance_valid(veh) or not veh.can_tow():
		return false
	return team == veh.team or is_unmanned()


func status_text() -> String:
	if state != "active":
		return "Destroyed"
	if towed_by != null and is_instance_valid(towed_by):
		return "Towed by %s" % towed_by.short_name
	if is_unmanned():
		return "Unmanned (RMB to crew)"
	if push_goal != null:
		return "Pushing gun"
	if target != null and is_instance_valid(target):
		return "Engaging %s" % str(target.display_name)
	return "Emplaced (%d crew)" % crew_alive()


func ammo_summary() -> String:
	if is_mg():
		return "%d RDS" % mg_ammo
	return "AP %d  HE %d" % [int(ammo.get("AP", 0)), int(ammo.get("HE", 0))]


# ---------------------------------------------------------------- crew & towing

func assign_crewman(s) -> bool:
	if state != "active" or s == null or not is_instance_valid(s) or not s.is_active():
		return false
	if crew.has(s):
		return true
	if crew_alive() >= int(def.get("crew", 3)):
		return false
	var was_unmanned := is_unmanned()
	if was_unmanned:
		cmdr = s.cmdr
	if was_unmanned and s.team != team:
		team = s.team
		if battle.hud != null and team == battle.player_team and not battle.as_soldier:
			battle.hud.flash("CAPTURED %s!" % display_name.to_upper())
	elif was_unmanned and battle.hud != null and team == battle.player_team and not battle.as_soldier:
		battle.hud.flash("RE-CREWED %s" % display_name.to_upper())
	s.stop()
	s.waypoints.clear()
	s.manned_gun = self
	s.crew_gun_target = null
	crew.append(s)
	return true


func release_crewman(s) -> void:
	_unload(s)
	crew.erase(s)
	if is_instance_valid(s):
		s.manned_gun = null


func hook_to(veh) -> bool:
	if not can_tow_me(veh):
		return false
	stop()
	towed_by = veh
	veh.towed_gun = self
	team = veh.team
	cmdr = veh.cmdr
	# Embark gun crew into prime mover if seats are available so they travel safely with the gun!
	for s in crew.duplicate():
		if is_instance_valid(s) and s.is_active():
			s.manned_gun = null
			if veh.can_board(s):
				veh.embark_soldier(s)
	battle.sound.foley("metal", global_position, -3.0)
	if team == battle.player_team and battle.hud != null:
		battle.hud.flash("%s HOOKED %s" % [veh.short_name, short_name])
	return true


func unhook() -> void:
	var veh = towed_by
	towed_by = null
	if veh != null and is_instance_valid(veh):
		if veh.towed_gun == self:
			veh.towed_gun = null
		# Unload any crew riding in the prime mover right back onto the gun!
		var re_assigned := 0
		for s in veh.passengers.duplicate():
			if re_assigned >= int(def.get("crew", 3)):
				break
			if is_instance_valid(s) and s.is_active():
				veh.disembark_one(s)
				assign_crewman(s)
				re_assigned += 1
		heading = veh.heading
	rotation.y = heading
	_align_to_terrain()
	battle.sound.foley("metal", global_position, -3.0)


func order_move(goal: Vector3, _take_cover := false, _from_player := true) -> void:
	if not is_active() or towed_by != null:
		return
	clear_ambush_sector()
	push_goal = battle.terrain.on_ground(battle.clamp_to_map(goal))
	order_goal = push_goal
	focus_target = null
	end_facing = null
	_turn_goal = null
	path_index = 0
	# Wheels need the room of a vehicle; what is carried goes where a man goes.
	path = PackedVector3Array() if portable else battle.vgrid.find_path(global_position, push_goal)
	if path.is_empty():
		path = battle.grid.find_path(global_position, push_goal)
	if path.is_empty():
		path = PackedVector3Array([push_goal])
	_walk_try = 0.0


func stop() -> void:
	push_goal = null
	order_goal = null
	path = PackedVector3Array()
	path_index = 0


## There: on to the next point, or the muzzle round to where it was wanted.
func _reached() -> void:
	var way = end_facing
	stop()
	if not waypoints.is_empty():
		order_move(waypoints.pop_front())
		end_facing = way
	elif way != null:
		end_facing = null
		_turn_goal = atan2(-way.x, -way.z)


# ---------------------------------------------------------------- moving it

var portable := false         # taken apart and carried (sMG 34 on its Lafette)
var size := SCALE
var carried := false          # on their shoulders right now
var pushing := 0.0            # metres a second the crew walks it along
var _work := 0.0              # seconds left of taking it apart or setting it up
var _walk_try := 0.0
var _folded: Mesh
var _weapon: MeshInstance3D
var _gunner = null
var _mate = null
var _pack: BoneAttachment3D
const WORK_S := 1.5


## The gun is taken off its mount: one man shoulders it, the other has the mount on his back.
func _lift() -> void:
	carried = true
	root_node.visible = false
	_gunner = crew[0]
	_gunner.model.set_weapon(String(def["weapon_model"]), "mg")
	_gunner.model.sling(String(battle.weapons.find_key(_gunner.weapon)))
	_mate = crew[1] if crew.size() > 1 else null
	if _mate != null and _folded != null:
		_pack = BoneAttachment3D.new()
		_pack.bone_idx = _mate.model.CHEST
		_mate.model.skel.add_child(_pack)
		var mi := MeshInstance3D.new()
		mi.mesh = _folded
		mi.material_override = _paint_mats[0]
		mi.position = Vector3(0.0, 0.02, 0.21)
		_pack.add_child(mi)
	battle.sound.foley("metal", global_position, -8.0)
	_walk()


func _walk() -> void:
	for i in range(crew.size()):
		var s = crew[i]
		s.gun_walk = true
		s.move_mode = "jog"
		var back := Vector3.ZERO
		if i > 0 and path.size() > 0:
			back = (global_position - push_goal) * Vector3(1, 0, 1)
			back = back.normalized() * 0.9 * i
		s.order_move(battle.clamp_to_map(push_goal + back), false, false)
		s.gun_walk = false


## He gets his own rifle back.
func _unload(s) -> void:
	if s == _gunner:
		if is_instance_valid(s) and s.model != null:
			if is_instance_valid(s.model._fallen_gun):
				s.model._fallen_gun.queue_free()
			else:
				s.model.set_weapon(String(s.weapon.get("name", "")), String(s.weapon.get("type", "rifle")))
				s.model.sling("")
		_gunner = null
	if s == _mate:
		if is_instance_valid(_pack):
			_pack.queue_free()
		_pack = null
		_mate = null


func _put_down() -> void:
	carried = false
	var g = _gunner
	if g != null and is_instance_valid(g):
		var way: Vector3 = end_facing if end_facing != null else g.facing
		heading = atan2(-way.x, -way.z)
		var at: Vector3 = g.global_position + way.normalized() * _spots()[0].z * size
		if battle.grid.is_walkable_world(at):
			global_position = battle.terrain.on_ground(at)
	_unload(_gunner)
	_unload(_mate)
	for s in crew:
		if is_instance_valid(s):
			s.stop()
	gun_yaw = 0.0
	gun_pitch = 0.0
	root_node.visible = true
	_work = WORK_S
	_apply_pose()
	battle.sound.foley("metal", global_position, -6.0)


## true: they are at that and at nothing else.
func _tick_portable(delta: float) -> bool:
	if carried:
		if crew.is_empty() or _gunner == null or not crew.has(_gunner):
			# The man with the gun is hit: it lies where he fell. If one is left he takes it up again.
			_put_down()
			return false
		global_position = battle.terrain.on_ground(_gunner.global_position)
		heading = atan2(-_gunner.facing.x, -_gunner.facing.z)
		rotation.y = heading
		if push_goal == null:
			_put_down()
			return true
		var d := Vector2(_gunner.global_position.x - push_goal.x, _gunner.global_position.z - push_goal.z).length()
		if d < 0.9:
			if waypoints.is_empty():
				_put_down()
				stop()
			else:
				_reached()
				_walk()
		elif not _gunner.is_moving():
			_walk_try += delta
			if _walk_try > 5.0:
				_put_down()
				stop()
			elif fmod(_walk_try, 1.0) < delta:
				_walk()
		return true
	if _work > 0.0:
		_work -= delta
		if _work <= 0.0 and push_goal != null and not crew.is_empty():
			_lift()
		return true
	if push_goal != null:
		_work = WORK_S
		battle.sound.foley("metal", global_position, -8.0)
		return true
	return false


## Where the crew stands to the gun (its own measures): behind it, feeding it, or to push it.
func _spots() -> Array:
	if is_mg():
		return [Vector3(0.0, 0.0, 0.66), Vector3(-0.56, 0.0, 0.52), Vector3(0.70, 0.0, 1.10)]
	return [Vector3(-0.62, 0.0, 0.92), Vector3(0.62, 0.0, 0.92), Vector3(0.0, 0.0, 1.52)]


## What a man at the gun does with his body and hands (Soldier._model_pose).
func crew_pose(s, p: Dictionary) -> void:
	if carried:
		return
	var i := crew.find(s)
	if i < 0:
		return
	for k in ["act", "act_t", "rest", "rise", "hidden", "corner", "reload_t"]:
		p.erase(k)
	p["gun"] = "slung"
	var along := Basis(Vector3.UP, heading + gun_yaw)
	var mid: Vector3 = root_node.global_position
	if s.gun_pace > 0.05:
		p["pose"] = "stand"
		if pushing > 0.05:
			# Bent to it, hands on the trail or the handle.
			p["bend"] = 0.42
			var sp: Vector3 = _spots()[mini(i, 2)]
			var grips := []
			for side in [-1.0, 1.0]:
				grips.append({"at": mid + along * (Vector3(sp.x + 0.17 * side, 1.02, sp.z - 0.62) * size), "r": 0.03, "axis": along.x * side, "to": -along.z})
			p["grips"] = grips
		return
	p["pose"] = "kneel"
	if _work > 0.0:
		var grips := []
		var t: float = battle.sim_time * 3.1 + i * 1.7
		for side in [-1.0, 1.0]:
			grips.append({"at": mid + along * (Vector3(0.10 * side + 0.05 * sin(t + side), 0.62 + 0.10 * sin(t * 0.8 + side * 1.3), 0.22) * size), "r": 0.03, "axis": along.x * side, "to": -along.z})
		p["grips"] = grips
		p["bend"] = 0.3
	elif is_mg() and i == 0 and gun_node != null:
		var gx := gun_node.global_transform
		var b := gx.basis.orthonormalized()
		if def.has("weapon_model"):
			# Right hand round the pistol grip, the left on the stock, cheek near it.
			p["grips"] = [{"at": gx * Vector3(-0.005, -0.015, 0.235), "r": 0.022, "axis": b.x, "to": -b.y},
				{"at": gx * Vector3(0.0, -0.075, 0.030), "r": 0.018, "axis": -b.y, "to": -b.z}]
		else:
			p["grips"] = [{"at": gx * Vector3(-0.065, 0.0, 0.38), "r": 0.018, "axis": -b.y, "to": -b.z},
				{"at": gx * Vector3(0.065, 0.0, 0.38), "r": 0.018, "axis": -b.y, "to": -b.z}]
		p["bend"] = 0.18
	elif is_mg() and i == 1:
		var gx2 := gun_node.global_transform
		var b2 := gx2.basis.orthonormalized()
		var firing: bool = float(battle.sim_time) - last_fired_time < 0.4
		var j := 0.012 * sin(battle.sim_time * 40.0) if firing else 0.0
		p["grips"] = [{"at": gx2 * Vector3(-0.30, -0.10 + j, -0.02), "r": 0.02, "axis": b2.z, "to": b2.x},
			{"at": gx2 * Vector3(-0.17, -0.02 + j, -0.06), "r": 0.02, "axis": b2.z, "to": b2.x}]


func set_selected(v: bool) -> void:
	selected = v
	if _ring != null:
		_ring.visible = v


func on_kill(_victim = null) -> void:
	kills += 1


func pose_there(_cp, _forced, _threats) -> int:
	return 1


# ---------------------------------------------------------------- damage

func take_blast(origin: Vector3, dmg: float, radius: float, _from_team: int) -> void:
	if state != "active":
		return
	var d: float = global_position.distance_to(origin)
	if d > radius:
		return
	var mult := clampf(1.0 - d / maxf(radius, 0.1), 0.15, 1.0)
	hp -= dmg * mult * 0.65
	if hp <= 0.0:
		_destroy()


func take_shell_hit(dmg: float) -> void:
	if state != "active":
		return
	hp -= dmg
	if hp <= 0.0:
		_destroy()


func shell_hit(p: Vector3, _normal: Vector3, _dir: Vector3, sh) -> Dictionary:
	if state != "active":
		return {"result": "nonpen", "armor": 8.0, "pen": 0.0}
	var cal := float(sh.caliber) if "caliber" in sh else 45.0
	var dmg := maxf(80.0, cal * 3.5)
	take_shell_hit(dmg)
	# Splash damage / suppression to crew behind the shield
	for s in crew.duplicate():
		if is_instance_valid(s) and s.is_active():
			if randf() < 0.55:
				s.take_hit(randf_range(45.0, 120.0), false, sh.shooter if "shooter" in sh else null)
			else:
				s.add_suppression(55.0, p)
	return {"result": "pen", "armor": float(def.get("shield_armor", 10.0)), "pen": cal}


func _destroy() -> void:
	state = "destroyed"
	if towed_by != null:
		unhook()
	for s in crew.duplicate():
		if is_instance_valid(s):
			s.manned_gun = null
	crew.clear()
	for sm in _paint_mats:
		sm.set_shader_parameter("scorch", 0.92)
		sm.set_shader_parameter("heat", 0.25)
	if battle.fx != null:
		battle.fx.explosion(global_position)
	if battle.sound != null:
		battle.sound.explosion(global_position, false, 2.0)
	set_selected(false)


# ---------------------------------------------------------------- simulation

func _physics_process(delta: float) -> void:
	if _ring != null:
		_ring.visible = selected and state == "active"
	if state != "active":
		return
	# Prune dead/downed/detached crewmen
	var live_crew: Array = []
	for s in crew:
		if is_instance_valid(s) and s.is_active() and s.manned_gun == self:
			live_crew.append(s)
	crew = live_crew

	# Smooth recoil recovery on gun barrel
	recoil_z = move_toward(recoil_z, 0.0, delta * 1.45)
	if gun_node != null:
		gun_node.position = _gun_rest_pos + Vector3(0.0, 0.0, recoil_z)

	# Being towed behind a truck / halftrack
	if towed_by != null:
		if not is_instance_valid(towed_by) or not towed_by.is_active():
			unhook()
		else:
			var back: Vector3 = -towed_by.hull_forward()
			var tow_dist: float = float(towed_by.def.get("length", 5.4)) * 0.5 * SCALE + 2.95 * SCALE
			var desired: Vector3 = battle.terrain.on_ground(towed_by.global_position + back * tow_dist)
			global_position = global_position.lerp(desired, clampf(delta * 12.0, 0.0, 1.0))
			# Face trail legs toward prime mover (gun barrel trails behind!)
			heading = wrapf(towed_by.heading + PI, -PI, PI)
			gun_yaw = move_toward(gun_yaw, 0.0, delta * 3.0)
			_apply_pose()
		return

	pushing = 0.0
	if portable and _tick_portable(delta):
		if not carried:
			_position_crew(delta)
		return
	_position_crew(delta)
	if crew.is_empty():
		return

	# Slow crew push movement (or facing rotation)
	if push_goal != null:
		if path_index >= path.size():
			path = PackedVector3Array([push_goal])
			path_index = 0
		var last := path_index == path.size() - 1
		var to: Vector3 = path[path_index] - global_position
		to.y = 0.0
		var d := to.length()
		if d < (0.35 if last else 0.6):
			path_index += 1
			if last:
				_reached()
		else:
			var want_h := atan2(-to.x, -to.z)
			var diff := wrapf(want_h - heading, -PI, PI)
			heading = wrapf(heading + clampf(diff, -delta * 1.25, delta * 1.25), -PI, PI)
			if absf(diff) < 0.45:
				var spd := float(def.get("push_speed", 1.4)) * (0.7 + 0.3 * float(crew.size()) / maxf(1.0, float(def.get("crew", 3))))
				pushing = spd
				var nxt := global_position + hull_forward() * minf(spd * delta, d)
				global_position = Vector3(nxt.x, battle.terrain.h(nxt), nxt.z)
			gun_yaw = move_toward(gun_yaw, 0.0, delta * 2.0)
			_apply_pose()
			return

	if _turn_goal != null and not manual:
		var left := wrapf(float(_turn_goal) - heading, -PI, PI)
		heading = wrapf(heading + clampf(left, -delta * 0.9, delta * 0.9), -PI, PI)
		gun_yaw = move_toward(gun_yaw, 0.0, delta * 2.0)
		if absf(left) < 0.02:
			_turn_goal = null
		_apply_pose()
		return

	# Direct Control 2.0: player aims & fires emplaced FieldGun / AA / MG directly!
	if manual:
		if absf(manual_steer) > 0.05:
			heading = wrapf(heading - manual_steer * delta * 1.15, -PI, PI)
		_aim_toward(manual_aim, delta, is_spaa())
		if is_mg():
			if mg_fire_cd > 0.0:
				mg_fire_cd -= delta
			if (manual_fire_held or _manual_fire) and mg_fire_cd <= 0.0 and mg_ammo > 0:
				_manual_fire = false
				mg_fire_cd = 60.0 / maxf(float(def.get("mg", {}).get("rpm", 650.0)), 120.0)
				mg_ammo -= 1
				var mz := muzzle_world_position()
				recoil_z = 0.05
				battle.fire_shot(self, mz, manual_aim, 0.6)
				if battle.fx != null:
					battle.fx.muzzle_flash(mz, gun_forward(), muzzle_socket)
				last_fired_time = battle.sim_time
		else:
			if reload_left > 0.0:
				reload_left -= delta
				if reload_left <= 0.0:
					var rk := want_round if int(ammo.get(want_round, 0)) > 0 else ("AP" if int(ammo.get("AP", 0)) > 0 else "HE")
					if int(ammo.get(rk, 0)) > 0:
						loaded = rk
						ammo[rk] = int(ammo[rk]) - 1
			if (_manual_fire or (manual_fire_held and is_spaa())) and loaded != "":
				_manual_fire = false
				_fire_cannon(manual_aim)
		_apply_pose()
		return

	# Target acquisition & combat (AA mode elevates barrel skyward toward enemy aircraft!)
	if kind in ["flak38", "aa37"] and float(battle.sim_time) < aa_lock_until:
		_aim_toward(aa_aim_pos, delta, true)
		_apply_pose()
		return
	_think_t -= delta
	if _think_t <= 0.0:
		_think_t = 0.35
		_pick_target()

	if target == null and ambush_half_arc > 0.001 and ambush_dir.length_squared() > 0.1:
		_aim_toward(aim_point() + ambush_dir * 45.0, delta, false)

	if is_mg():
		_tick_mg(delta)
	else:
		_tick_cannon(delta)
	_apply_pose()


## They keep to their places at the gun, and walk there: nobody is ever set down on the spot.
func _position_crew(delta: float) -> void:
	var offsets := _spots()
	var yaw_basis := Basis(Vector3.UP, heading + gun_yaw)
	var fwd := Vector3(-sin(heading + gun_yaw), 0.0, -cos(heading + gun_yaw))
	for i in range(crew.size()):
		var s = crew[i]
		var off: Vector3 = offsets[mini(i, offsets.size() - 1)] * size
		var wp: Vector3 = global_position + yaw_basis * off
		var to: Vector3 = (wp - s.global_position) * Vector3(1, 0, 1)
		var d := to.length()
		if d > 9.0:
			s.global_position = battle.terrain.on_ground(wp)
			d = 0.0
		var pace := 0.0
		if d > 0.02:
			pace = minf(d / maxf(delta, 0.001), maxf(1.15, pushing * 1.5) if d > 0.12 else maxf(0.5, pushing * 1.5))
			var at: Vector3 = s.global_position + to / d * pace * delta
			s.global_position = Vector3(at.x, battle.terrain.h(at), at.z)
		s.gun_pace = maxf(pushing, pace if d > 0.12 else 0.0)
		s.facing = to.normalized() if d > 0.45 and pushing < 0.05 else fwd
		if is_mg() and i == 1 and s.gun_pace < 0.05:
			s.facing = fwd.rotated(Vector3.UP, -0.75)  # turned to the feed
		s.posture = s.Posture.STAND if s.gun_pace > 0.05 else s.Posture.CROUCH


func _apply_pose() -> void:
	rotation.y = heading
	_align_to_terrain()
	if shield_node != null:
		shield_node.rotation.y = gun_yaw
	if gun_node != null:
		gun_node.rotation.x = gun_pitch


func _align_to_terrain() -> void:
	if battle == null or battle.terrain == null:
		return
	var n: Vector3 = battle.terrain.normal_at(global_position.x, global_position.z)
	var up := Vector3.UP.lerp(n, 0.75).normalized()
	var fwd := Vector3(-sin(heading), 0.0, -cos(heading)).slide(up).normalized()
	if fwd.length_squared() > 0.01:
		facing = fwd
		var right := fwd.cross(up).normalized()
		var gp := global_position
		global_transform = Transform3D(Basis(right, up, -fwd), gp)


func _pick_target() -> void:
	if roe == 2:
		target = null
		return
	if focus_target != null and is_instance_valid(focus_target) and focus_target.is_active():
		target = focus_target
		return
	focus_target = null
	var max_r := float(def.get("mg", {}).get("range", 210.0)) if is_mg() else float(def.get("gun", {}).get("range", 280.0))
	var best = null
	var best_score := -INF
	var foe_team := 1 - team
	# AT / AA cannons prioritize enemy tanks first
	if not is_mg():
		for tk in battle.visible_enemy_tanks(team):
			var d := global_position.distance_to(tk.global_position)
			if d > max_r or not in_ambush_sector(tk.global_position) or not battle.tank_los(observer_eye(), tk):
				continue
			var sc := 200.0 - d * 0.4
			if sc > best_score:
				best_score = sc
				best = tk
	if best == null:
		for s in battle.visible_enemies(team):
			var d := global_position.distance_to(s.global_position)
			if d > max_r or not in_ambush_sector(s.global_position) or not battle.has_los(observer_eye(), s.aim_point()):
				continue
			var sc := 100.0 - d * 0.4
			if sc > best_score:
				best_score = sc
				best = s
	target = best


func _aim_toward(tgt_pos: Vector3, delta: float, air_mode := false) -> bool:
	var to := tgt_pos - aim_point()
	var horiz := Vector2(to.x, to.z)
	var want_world_yaw := atan2(-to.x, -to.z)
	var rel_yaw := wrapf(want_world_yaw - heading, -PI, PI)
	var arc := deg_to_rad(float(def.get("arc_deg", 30.0)))
	if arc < PI * 0.95 and absf(rel_yaw) > arc:
		# Crew pivots the whole gun carriage toward the target!
		var step_h := clampf(rel_yaw, -delta * 0.65, delta * 0.65)
		heading = wrapf(heading + step_h, -PI, PI)
		rel_yaw = wrapf(want_world_yaw - heading, -PI, PI)
	var clamped_yaw := clampf(rel_yaw, -arc, arc)
	var yaw_spd := (2.8 if air_mode else 1.8) if arc > PI * 0.9 else 0.95
	gun_yaw = move_toward(gun_yaw, clamped_yaw, delta * yaw_spd)
	var max_p := deg_to_rad(75.0) if air_mode else deg_to_rad(42.0)
	var want_pitch := clampf(atan2(to.y, maxf(horiz.length(), 0.5)), deg_to_rad(-8.0), max_p)
	var pitch_spd := 2.4 if air_mode else 1.1
	gun_pitch = move_toward(gun_pitch, want_pitch, delta * pitch_spd)
	return absf(wrapf(want_world_yaw - (heading + gun_yaw), -PI, PI)) < deg_to_rad(5.5)


func _tick_cannon(delta: float) -> void:
	if reload_left > 0.0:
		reload_left -= delta
		if reload_left <= 0.0:
			var want := "AP" if (target != null and is_instance_valid(target) and target.has_method("is_tank")) else "HE"
			if int(ammo.get(want, 0)) <= 0:
				want = "HE" if want == "AP" else "AP"
			if int(ammo.get(want, 0)) > 0:
				loaded = want
				ammo[want] = int(ammo[want]) - 1
	if target == null or not is_instance_valid(target) or not target.is_active():
		target = null
		return
	var on_target := _aim_toward(target.aim_point(), delta)
	if not on_target or reload_left > 0.0 or loaded == "":
		return
	_fire_cannon(target.aim_point())


func _fire_cannon(tgt_pos: Vector3) -> void:
	var gdef: Dictionary = def["gun"]
	var am: Dictionary = gdef["ammo"].get(loaded, {})
	if am.is_empty():
		return
	var muzzle := muzzle_world_position()
	var dir := (tgt_pos - muzzle).normalized()
	var vel := float(am.get("velocity", 750.0))
	var d := muzzle.distance_to(tgt_pos)
	dir.y += 0.5 * 9.8 * (d / maxf(vel, 80.0)) / maxf(d, 1.0)
	var disp := deg_to_rad(float(gdef.get("dispersion", 0.5)) * 0.12)
	dir = (dir + Vector3(randfn(0.0, disp), randfn(0.0, disp * 0.6), randfn(0.0, disp))).normalized()

	var sh := Shell.new()
	battle.add_child(sh)
	sh.setup(battle, self, muzzle, dir * vel, loaded, am, float(gdef.get("caliber", 45.0)))
	last_fired_time = battle.sim_time
	recoil_z = clampf(float(gdef.get("caliber", 45.0)) / 180.0, 0.16, 0.42)
	if battle.fx != null:
		var cal_v := float(gdef.get("caliber", 45.0))
		battle.fx.muzzle_blast(muzzle, dir, 1.05 if cal_v >= 70.0 else 0.65, muzzle_socket)
		var g_under := Vector3(muzzle.x, battle.terrain.h(muzzle), muzzle.z)
		battle.fx.dust_puff(g_under, 1.15 if cal_v >= 70.0 else 0.72)
	if battle.sound != null:
		battle.sound.cannon(float(gdef.get("caliber", 45.0)), muzzle)
	loaded = ""
	if gdef.has("clip"):
		clip_left -= 1
		if clip_left <= 0:
			clip_left = int(gdef["clip"])
			reload_left = float(gdef.get("clip_reload", 2.5))
		else:
			reload_left = float(gdef.get("reload", 0.35))
	else:
		reload_left = float(gdef.get("reload", 4.0))


func _tick_mg(delta: float) -> void:
	mg_fire_cd -= delta
	if target == null or not is_instance_valid(target) or not target.is_active():
		target = null
		return
	var on_target := _aim_toward(target.aim_point(), delta)
	if not on_target or mg_fire_cd > 0.0 or mg_ammo <= 0:
		return
	var mdef: Dictionary = def["mg"]
	if mg_burst_left <= 0:
		mg_burst_left = int(mdef.get("burst", 8))
	var muzzle := muzzle_world_position()
	var tgt_p: Vector3 = target.aim_point()
	var dir := (tgt_p - muzzle).normalized()
	dir = (dir + Vector3(randfn(0.0, 0.018), randfn(0.0, 0.014), randfn(0.0, 0.018))).normalized()
	mg_ammo -= 1
	mg_burst_left -= 1
	last_fired_time = battle.sim_time
	recoil_z = 0.05
	if battle.fx != null:
		battle.fx.tracer(muzzle, muzzle + dir * minf(muzzle.distance_to(tgt_p) + 6.0, 140.0))
		battle.fx.muzzle_flash(muzzle, dir, muzzle_socket)
	if battle.sound != null:
		var wid := str(mdef.get("weapon_id", "mg34"))
		battle.sound.shot(battle.weapons.get(wid, {"name": "MG 34", "type": "mg"}), muzzle)
	# Direct hit + heavy suppression on target & nearby foes
	var dist := muzzle.distance_to(tgt_p)
	var hit_p := clampf(0.28 - dist * 0.001, 0.04, 0.28)
	if target.has_method("take_hit") and randf() < hit_p:
		target.take_hit(float(mdef.get("damage", 35.0)), false, self)
	elif target.has_method("add_suppression"):
		target.add_suppression(float(mdef.get("suppress", 24.0)) * 0.42, muzzle)
	mg_fire_cd = 60.0 / maxf(float(mdef.get("rpm", 650.0)), 120.0)
	if mg_burst_left <= 0:
		mg_fire_cd += randf_range(0.55, 0.95)
