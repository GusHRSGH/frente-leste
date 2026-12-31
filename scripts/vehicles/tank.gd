extends AnimatableBody3D
## A tank. Everything that happens to it is simulated piece by piece:
##  - armour: every plate has a thickness and a slope; a shell's penetration
##    (which falls with range) is compared with the plate's effective
##    thickness along the shell's path. Steep angles make shells ricochet.
##  - inside: crew members and modules (engine, fuel, ammunition, transmission,
##    gun, radio) are boxes in the hull. A penetrating shell flies through
##    them, its explosive filler bursts, and spall from the plate sprays a cone
##    of fragments. Each crewman is wounded or killed on his own.
##  - consequences: no driver = no movement until someone changes seats, no
##    loader = slow reload, a hit fuel tank burns, a hit ammo rack can cook off.
##  - crews bail out when the tank burns or can neither move nor fight.
## The AI is "automatic": the tank escorts its squad, picks targets, stops to
## fire, angles its armour and keeps away from enemy infantry at close range.

const TankModel = preload("res://scripts/vehicles/tank_model.gd")
const Shell = preload("res://scripts/combat/shell.gd")

const MASK_WORLD := 1
const MASK_UNITS := 2
const MASK_VEHICLE := 4
const GRAVITY := 9.8
const STATION_ORDER := ["commander", "gunner", "driver", "loader", "radio"]

var battle
var team := 0
## Which commander of the side leads it (Skirmish); 0 is the player on his side.
var cmdr := 0
var def: Dictionary = {}
var kind := ""
var faction: Dictionary = {}
var display_name := ""
var short_name := ""
var number := 0
var lane_z := 0.0
var home_x := 0.0

# motion
var heading := 0.0  # yaw of the hull (radians); forward is -Z rotated by heading
var speed := 0.0
var path := PackedVector3Array()
var path_index := 0
var reverse_move := false
var smoke_charges := 2      # defensive hull smoke dischargers (Nebelkerzen / TDA)
var _smoke_cd := 0.0
var _reverse_pullback_t := 0.0
var order_goal = null  # player's move order
var waypoints: Array = []  # queued move points (Shift + right click)
var hold_position := false
var halt_timer := 0.0
var ride := VehicleRide.new(self)  # passengers getting in, sitting and getting out
var stuck_timer := 0.0
var _met_tank := false
var _detour := false  # driving round something before going on to order_goal
var _last_goal = null
var _ground_n := Vector3.UP
var _y := 0.0

# weapons
var turret_yaw := 0.0
var gun_pitch := 0.0
var target = null
var focus_target = null
var shots_at_target := 0
var ammo := {}
var loaded := ""
var want_round := "AP"
var reload_left := 0.0
var weapon: Dictionary = {}  # the MG currently firing (read by battle.fire_shot)
var coax_def: Dictionary = {}
var hull_def: Dictionary = {}
var coax_cool := 0.0
var coax_burst := 0
var coax_ammo := 0
var hull_cool := 0.0
var hull_burst := 0
var hull_ammo := 0
var hull_target = null
var last_mg_socket: Node3D = null  # exact MG socket for anchored muzzle flash sync
var mg_target = null
var last_fired_time := -100.0
var think_timer := 0.0
var aim_time := 0.0
var range_error := 0.0

# crew and damage
var crew: Array = []
var modules: Array = []
var track_broken := [false, false]
var track_repair := 0.0
var gun_state := 0  # 0 ok, 1 damaged, 2 destroyed
var turret_jammed := false
var vision_damage := {}
var on_fire := false
var fire_left := 0.0
var nerve := 100.0
var buttoned := false
var has_gunner := false  # a five-man crew: the commander only commands
var clip_left := 0  # autocannon rounds left in the magazine
var last_smallarms := -100.0
var last_hit_time := -100.0
var shock_timer := 0.0
var state := "active"  # active / knocked_out / abandoned
var fate := ""
var seen := true
var selected := false
var roe: int = 0  # 0=FIRE FREE, 1=RETURN FIRE, 2=HOLD FIRE
var kills := 0
var hits_taken := 0
var pens_taken := 0
var experience := 0.5
var clear_shot := true
var blocked_time := 0.0
var test_dummy := false  # armour test: never bails out, never moves
# Direct control: the player drives (WASD) and lays the gun (mouse) himself.
var manual := false
var drive_throttle := 0.0  # -1 (reverse) .. 1 (full ahead)
var drive_steer := 0.0  # -1 left .. 1 right
var manual_aim = null  # the world point under the player's crosshair
var _manual_fire := false
var manual_coax_fire := false

# nodes
var model
var hull_shape: CollisionShape3D
var turret_shape: CollisionShape3D
var status_label: Label3D
var ring: MeshInstance3D
var ring_mat: StandardMaterial3D
var engine_sound: AudioStreamPlayer3D
var track_sound: AudioStreamPlayer3D  # the loop on the move, tracks and all
## Whose engine and tracks each vehicle is heard with (tools/audio/engines.py). Those not here run on wheels.
const RUNS_AS := {
	"t34": "t34", "t34_40": "t34", "t34_85": "t34", "ot34": "t34", "su85": "t34", "kv1": "kv", "kv1_40": "kv", "kv1e": "kv", "kv2": "kv",
	"is2": "is", "isu152": "is", "bt7": "bt", "bt7_35": "bt", "t26": "t26", "t26_33": "t26", "t40": "t60", "t60": "t60", "su76": "t60",
	"zsu37": "t60", "pz2": "pz2", "pz2_f": "pz2", "pz38t": "pz38", "pz38t_c": "pz38", "marder2": "pz2", "pz3": "pz3", "pz3_f": "pz3",
	"stug3": "pz3", "pz4": "pz4", "pz4_f": "pz4", "pz4_h": "pz4", "wirbelwind": "pz4", "brummbar": "pz4", "panther": "pz5", "tiger1": "pz6",
}
var _real_drive := false
const IDLE_DB := -14.0
const DRIVE_DB := -3.0
var _rev_speed := 0.0
var _audio_gear := 0
var _audio_heading := 0.0
var fire_fx: Node3D
var smoke_fx: Node3D
var _cook_in := -1.0  # seconds until the burning charges set off the shells
var _cook_by = null
var turret_fate := ""  # what the explosion did to it
var force_fate := ""  # for tests
var _charred := 0.0  # how far the paint has burnt
var _track_dist := 0.0
var _rut_from := []  # where each track last left its mark
var _exhaust_t := 0.0
# Wave 2 transport, tank riders, supply truck & towing
var passengers: Array = []   # embarked live Soldiers
var towed_gun = null         # Wave 3 towed FieldGun hooked behind trucks/halftracks
var supply_left := 0         # mobile field ammo supply charges (Opel Blitz / ZiS-5 / Studebaker)
var _supply_tick := 0.0
# Wave 4 special vehicle mechanics (flamethrower, field rocket launcher, SP mortar, SPAA)
var flame_fuel := 0
var _flame_t := 0.0
var _flame_sfx_t := 0.0
var _flame_active := false
var barrage_goal = null      # Vector3 ground target for field rocket / SP mortar barrage
var barrage_left := 0        # rockets remaining in active salvo
var barrage_cd := 0.0        # per-rocket / per-mortar-round interval timer
var barrage_salvo_cd := 0.0  # full rack reload cooldown after a rocket salvo
var aa_lock_until := -10.0
var aa_aim_pos := Vector3.ZERO
var _aa_barrel_idx := 0
var _rocket_slot_idx := 0
var traits: TankTraits


func setup(b, t: int, k: String, d: Dictionary, f: Dictionary, num: int, pos: Vector3, crew_names: Array) -> void:
	battle = b
	team = t
	kind = k
	def = d
	faction = f
	number = num
	short_name = d.get("short", k)
	display_name = "%s #%d" % [short_name, num]
	experience = randf_range(0.35, 0.75) if team == 0 else randf_range(0.3, 0.75)
	heading = -PI * 0.5 if team == 0 else PI * 0.5  # face the enemy (east for team 0)
	home_x = pos.x
	lane_z = pos.z
	var am: Dictionary = d.get("gun", {}).get("ammo", {})
	for key in am.keys():
		ammo[key] = int(am[key]["count"])
	supply_left = int(d.get("supply_charges", 12 if bool(d.get("supply_truck", false)) else 0))
	if d.has("flamethrower"):
		flame_fuel = int((d["flamethrower"] as Dictionary).get("fuel", 320))
	coax_def = battle.weapons.get(d.get("coax", ""), {})
	hull_def = battle.weapons.get(d.get("hull_mg", ""), {})
	coax_ammo = int(coax_def.get("reserve", 0)) + int(coax_def.get("mag", 0))
	hull_ammo = int(hull_def.get("reserve", 0)) + int(hull_def.get("mag", 0))
	var i := 0
	for c in d["crew"]:
		var p: Array = c["pos"]
		crew.append({
			"name": crew_names[i] if i < crew_names.size() else "Crewman %d" % i,
			"title": c["title"], "home": c["station"], "seat": c["station"],
			"pos": Vector3(p[0], p[1], p[2]), "health": 100.0, "alive": true, "moving": 0.0, "out": false,
		})
		i += 1
	for m in d["modules"]:
		var mp: Array = m["pos"]
		var ms: Array = m["size"]
		modules.append({"id": m["id"], "pos": Vector3(mp[0], mp[1], mp[2]), "size": Vector3(ms[0], ms[1], ms[2]), "state": 0})
	# The gun breech sits in the turret, just behind the mantlet.
	var tp: Array = d["turret"]["pos"]
	var ts: Array = d["turret"]["size"]
	modules.append({"id": "gun", "pos": Vector3(tp[0], tp[1] + 0.35, tp[2] - ts[2] * 0.2), "size": Vector3(0.35, 0.35, 0.9), "state": 0})
	for v in d.get("vision", []):
		vision_damage[v["id"]] = 0
	for c in d["crew"]:
		if c["station"] == "gunner":
			has_gunner = true
	clip_left = int(d.get("gun", {}).get("clip", 0))
	if ammo.has("AP") and int(ammo["AP"]) > 0:
		loaded = "AP"
		ammo["AP"] -= 1
	elif ammo.has("HE") and int(ammo["HE"]) > 0:
		loaded = "HE"
		ammo["HE"] -= 1
	else:
		loaded = ""
	traits = TankTraits.new(self)
	_build()
	_y = battle.terrain.h(pos)
	global_position = Vector3(pos.x, _y, pos.z)
	_align(1.0)


# ---------------------------------------------------------------- queries

func is_active() -> bool:
	return state == "active"


func is_alive() -> bool:
	return state == "active"


func is_tank() -> bool:
	return true


func is_moving() -> bool:
	return absf(speed) > 0.5


func is_unarmed() -> bool:
	return bool(def.get("unarmed", false))


func is_casemate() -> bool:
	return bool(def.get("casemate", false))


func is_supply_truck() -> bool:
	return bool(def.get("supply_truck", false))


func is_flamethrower() -> bool:
	return def.has("flamethrower")


func is_rocket_artillery() -> bool:
	return def.has("rocket_artillery")


func is_indirect_mortar() -> bool:
	return def.has("indirect_mortar")


func is_spaa() -> bool:
	return bool(def.get("spaa", false))


func has_barrage_order() -> bool:
	return is_rocket_artillery() or is_indirect_mortar()


func aim_at_air_target(air_pos: Vector3) -> void:
	aa_aim_pos = air_pos
	aa_lock_until = battle.sim_time + 0.65


func is_aimed_at_air(air_pos: Vector3) -> bool:
	if not is_active() or gun_state >= 2 or not gun_manned():
		return false
	var mz := muzzle_position()
	var to := (air_pos - mz).normalized()
	return gun_direction().dot(to) >= cos(deg_to_rad(26.0))


func order_barrage(world_pos: Vector3) -> void:
	if not has_barrage_order() or not is_active():
		return
	var g: Vector3 = battle.terrain.on_ground(battle.clamp_to_map(world_pos))
	barrage_goal = g
	stop()
	order_goal = null
	hold_position = true
	if is_rocket_artillery():
		var rdef: Dictionary = def["rocket_artillery"]
		var avail: int = int(ammo.get("HE", 0)) + (1 if loaded == "HE" else 0)
		if avail <= 0:
			if team == battle.player_team and battle.hud != null:
				battle.hud.flash("%s: OUT OF ROCKETS (RESUPPLY NEEDED)" % short_name)
			barrage_goal = null
			return
		if barrage_salvo_cd > 0.0:
			if team == battle.player_team and battle.hud != null:
				battle.hud.flash("%s: RELOADING RACK (%ds)" % [short_name, ceili(barrage_salvo_cd)])
			return
		barrage_left = mini(int(rdef.get("salvo", 12)), avail)
		barrage_cd = 0.25
		if team == battle.player_team and battle.hud != null:
			battle.hud.flash("%s: FIRING %d-ROCKET SALVO!" % [short_name, barrage_left])
	elif is_indirect_mortar():
		barrage_cd = 0.35
		if team == battle.player_team and battle.hud != null:
			battle.hud.flash("%s: INDIRECT MORTAR BARRAGE ON TARGET" % short_name)


func can_tow() -> bool:
	return bool(def.get("can_tow", false)) and towed_gun == null and is_active()


func transport_capacity() -> int:
	return int(def.get("transport_cap", 0))


func free_seats() -> int:
	return maxi(0, transport_capacity() - passengers.size())


func is_open_rider() -> bool:
	return bool(def.get("open_riders", false))


func can_board(s) -> bool:
	if state == "abandoned":
		return can_recrew(s)
	return is_active() and not on_fire and s != null and is_instance_valid(s) and s.is_active() and s.team == team and free_seats() > 0


## Where a man sits on the deck of a tank (his feet, model metres). Vehicles men sit inside have `seats` (VehicleRide).
func seat_deck(idx: int) -> Vector3:
	if def.has("seat_box"):
		var sb: Array = def["seat_box"]
		var side_s := -float(sb[0]) if idx % 2 == 0 else float(sb[0])
		return Vector3(side_s, float(sb[1]), float(sb[2]) + float(idx / 2) * float(sb[3]))
	var side_t := -0.78 if idx % 2 == 0 else 0.78
	return Vector3(side_t, float(def.get("hull_height", 1.5)) + 0.04, 0.65 + float(idx / 2) * 0.62)


## Left standing but sound enough to be worth going back to: no fire, and it can still roll or shoot.
func can_recrew(s) -> bool:
	if state != "abandoned" or on_fire or s == null or not is_instance_valid(s) or not s.is_active() or s.team != team or model == null or not model.hq:
		return false
	if (is_unarmed() or gun_state >= 2) and (module_state("engine") >= 2 or module_state("transmission") >= 2):
		return false
	return ride.men.size() < _empty_posts().size()


func _empty_posts() -> Array:
	return crew.filter(func(c): return c["out"] or not c["alive"])


## He has dropped in through the hatch: one of the crew from now on. With two aboard it fights again.
func take_post(s) -> void:
	var posts := _empty_posts()
	if posts.is_empty() or not is_instance_valid(s):
		return
	posts.sort_custom(func(a, b): return STATION_ORDER.find(a["home"]) < STATION_ORDER.find(b["home"]))
	var c: Dictionary = posts[0]
	c["name"] = s.display_name
	c["health"] = s.health
	c["alive"] = true
	c["out"] = false
	c["moving"] = 0.0
	c["seat"] = c["home"]
	battle.absorb_soldier(s)
	if state == "abandoned":
		cmdr = s.cmdr
	if state == "abandoned" and crew_alive() >= mini(2, crew.size()):
		state = "active"
		fate = ""
		nerve = 55.0
		shock_timer = 0.0
		battle.on_tank_retaken(self)


## seated: he is in his place at once (men who arrive mounted); otherwise he walks to a door and climbs in.
func embark_soldier(s, seated := false) -> bool:
	if not can_board(s) or passengers.has(s) or ride.men.has(s):
		return false
	if state == "abandoned":
		s.stop()
		s.waypoints.clear()
		s.board_target = null
		s.collision_mask = 0
		s.leaving = self  # from here on VehicleRide moves him
		ride.man_up(s)
		model.set_hatch_open(true, false)
		return true
	s.stop()
	s.waypoints.clear()
	s.riding_vehicle = self
	s.board_target = null
	s.collision_layer = 2 if is_open_rider() or not seated else 0
	s.collision_mask = 0
	s.posture = s.Posture.CROUCH
	passengers.append(s)
	ride.board(s, seated)
	battle.sound.foley("cloth", global_position, -4.0)
	if team == battle.player_team and battle.hud != null:
		battle.hud.flash("%s BOARDED %s (%d/%d)" % [s.display_name, short_name, passengers.size(), transport_capacity()])
	return true


func disembark_one(s) -> void:
	if not passengers.has(s):
		return
	passengers.erase(s)
	if not is_instance_valid(s):
		return
	s.riding_vehicle = null
	s.visible = true
	s.collision_layer = 2
	s.collision_mask = 1
	var back := -hull_forward()
	if absf(speed) / SCALE > VehicleRide.JUMP_BELOW:
		speed = move_toward(speed, 0.0, 0.5)
	var drop: Vector3 = _drop_place(global_position + back * (float(def.get("length", 5.0)) * 0.5 * SCALE + 0.7))
	if s.is_active() and ride.leave(s, drop, false):
		return
	ride.forget(s)
	s.global_position = drop
	s.facing = hull_forward()


func _drop_place(p: Vector3) -> Vector3:
	var drop: Vector3 = battle.terrain.on_ground(battle.clamp_to_map(p))
	if battle.grid != null:
		var cell: Vector2i = battle.grid.nearest_walkable(battle.grid.world_to_cell(drop), {})
		if cell.x >= 0:
			drop = battle.terrain.on_ground(battle.grid.cell_to_world(cell))
	return drop


func disembark_all(emergency := false) -> void:
	if passengers.is_empty():
		return
	var list := passengers.duplicate()
	passengers.clear()
	var back := -hull_forward()
	var right := back.cross(Vector3.UP).normalized()
	for i in range(list.size()):
		var s = list[i]
		if not is_instance_valid(s):
			continue
		s.riding_vehicle = null
		s.visible = true
		s.collision_layer = 2
		s.collision_mask = 1
		var side := -1.0 if i % 2 == 0 else 1.0
		var rank := i / 2
		var drop: Vector3 = global_position + back * (float(def.get("length", 5.0)) * 0.5 * SCALE + 0.8 + float(rank) * 0.95) + right * (side * (1.1 + float(rank) * 0.35))
		drop = _drop_place(drop)
		if not (s.is_active() and ride.leave(s, drop, emergency)):
			ride.forget(s)
			s.global_position = drop
			s.facing = hull_forward()
		if emergency and s.is_active():
			s.add_suppression(35.0, global_position)
	battle.sound.foley("cloth", global_position, -2.0)
	if not emergency and team == battle.player_team and battle.hud != null:
		battle.hud.flash("%s DISEMBARKED %d TROOPS" % [short_name, list.size()])


func _update_passengers(_delta: float) -> void:
	if not passengers.is_empty():
		if state != "active" or on_fire:
			disembark_all(true)
		else:
			for s in passengers.duplicate():
				if not is_instance_valid(s):
					passengers.erase(s)
				elif not s.is_active():
					disembark_one(s)  # hit on board: his comrades set him down
				else:
					s.posture = s.Posture.CROUCH
	if ride.holds():
		halt_timer = maxf(halt_timer, 0.2)


func _update_supply_truck(delta: float) -> void:
	if not is_supply_truck() or supply_left <= 0 or state != "active" or absf(speed) > 1.2:
		return
	_supply_tick -= delta
	if _supply_tick > 0.0:
		return
	_supply_tick = 2.2
	var rad: float = float(def.get("supply_radius", 14.0))
	var did_any := false
	for s in battle.active_soldiers(team):
		if supply_left <= 0:
			break
		if s.global_position.distance_to(global_position) > rad:
			continue
		var max_res: int = int(s.weapon.get("reserve", 60))
		var refilled := false
		if s.ammo_reserve < max_res and s._feed != "":
			s.inv.add(s._feed, mini(max_res - s.ammo_reserve, maxi(int(s.weapon.get("mag", 5)) * 2, 12)))
			refilled = true
		if s.grenades < 2:
			s.inv.add(s.grenade_kind(), 1)
			refilled = true
		if s.smoke_grenades < 1:
			s.smoke_grenades = 1
			refilled = true
		if s.inv.count("bandage") < 2:
			s.inv.add("bandage", 1)
			refilled = true
		if refilled:
			supply_left -= 1
			did_any = true
	for tk in battle.active_tanks(team):
		if supply_left <= 0:
			break
		if tk == self or tk.is_unarmed():
			continue
		if tk.global_position.distance_to(global_position) > rad + 2.5:
			continue
		var am_def: Dictionary = tk.def.get("gun", {}).get("ammo", {})
		var ref_tk := false
		for ak in am_def.keys():
			var cap_a: int = int(am_def[ak]["count"])
			if int(tk.ammo.get(ak, 0)) < cap_a:
				var add_n := 8 if tk.is_rocket_artillery() else 4
				tk.ammo[ak] = mini(cap_a, int(tk.ammo.get(ak, 0)) + add_n)
				ref_tk = true
		if tk.is_flamethrower():
			var fcap: int = int((tk.def["flamethrower"] as Dictionary).get("fuel", 320))
			if tk.flame_fuel < fcap:
				tk.flame_fuel = mini(fcap, tk.flame_fuel + 80)
				ref_tk = true
		if tk.is_rocket_artillery() and tk.barrage_salvo_cd > 4.0:
			tk.barrage_salvo_cd = maxf(0.0, tk.barrage_salvo_cd - 14.0)
			ref_tk = true
		if ref_tk:
			supply_left -= 1
			did_any = true
			if tk.has_method("_callout"):
				tk._callout(tk.global_position + Vector3(0.0, 2.0, 0.0), "AMMO RESUPPLIED", Color(0.45, 0.88, 0.56), 0.95)
	if did_any:
		battle.sound.foley("mag", global_position, -4.0)


func crew_alive() -> int:
	var n := 0
	for c in crew:
		if c["alive"] and not c["out"]:
			n += 1
	return n


func manned(station: String) -> bool:
	for c in crew:
		if c["alive"] and c["seat"] == station and c["moving"] <= 0.0:
			return true
	return false


## Who lays the main gun: a separate gunner in the five-man tanks (Pz III, Pz IV, KV-1),
## the commander himself everywhere else.
func gun_manned() -> bool:
	return manned("gunner") if has_gunner else manned("commander")


func _crew_at(station: String) -> Variant:
	for c in crew:
		if c["alive"] and c["seat"] == station:
			return c
	return null


func module_state(id: String) -> int:
	var worst := 0
	for m in modules:
		if m["id"] == id:
			worst = maxi(worst, m["state"])
	return worst


func can_move() -> bool:
	return is_active() and not track_broken[0] and not track_broken[1] and module_state("engine") < 2 \
		and module_state("transmission") < 2 and manned("driver")


func can_fire() -> bool:
	if is_unarmed():
		return false
	return is_active() and gun_state < 2 and gun_manned() and (loaded != "" or ammo_total() > 0)


func ammo_total() -> int:
	var n := 0
	for k in ammo.keys():
		n += ammo[k]
	return n


func hull_forward() -> Vector3:
	return -global_transform.basis.z


func turret_forward() -> Vector3:
	if model != null and model.turret != null and model.turret.is_inside_tree():
		return (-model.turret.global_transform.basis.z).normalized()
	return (global_transform.basis * Basis(Vector3.UP, turret_yaw)) * Vector3(0, 0, -1)


func _turret_pivot_local() -> Vector3:
	var tp: Array = def["turret"]["pos"]
	return Vector3(tp[0], tp[1], tp[2])


func _gun_pivot_local() -> Vector3:
	if model != null and model.has_method("gun_pivot_local_in_tank"):
		return model.gun_pivot_local_in_tank()
	return (_turret_pivot_local() + Vector3(0, 0.35, 0)) * SCALE


func muzzle_position() -> Vector3:
	if model != null and model.has_method("muzzle_world_position") and model.is_inside_tree():
		return model.muzzle_world_position()
	var gb := Basis(Vector3.UP, turret_yaw) * Basis(Vector3.RIGHT, gun_pitch)
	var local := (_turret_pivot_local() + Basis(Vector3.UP, turret_yaw) * Vector3(0, 0.35, 0) + gb * Vector3(0, 0, -float(def["muzzle"]))) * SCALE
	return global_transform * local


func observer_eye() -> Vector3:
	var tp := _turret_pivot_local()
	var h: float = def["turret"]["size"][1]
	return global_transform * ((tp + Vector3(0.0, h + 0.45, 0.0)) * SCALE)


func head_position() -> Vector3:
	var tp := _turret_pivot_local()
	var h: float = def["turret"]["size"][1]
	return global_transform * ((tp + Vector3(0.0, h + 0.08, 0.0)) * SCALE)


## A point just above the engine deck: with head_position, what an observer looks for.
func deck_point() -> Vector3:
	var hh: float = def["hull_height"]
	return global_transform * (Vector3(0.0, hh + 0.08, float(def["length"]) * 0.3) * SCALE)


func aim_point() -> Vector3:
	return global_transform * Vector3(0.0, float(def["hull_height"]) * 0.7 * SCALE, 0.0)


func center() -> Vector3:
	return aim_point()


## Where a rifleman aims to blind the tank: the nearest vision slit or the commander's head.
func vision_target(from: Vector3) -> Vector3:
	var best := aim_point()
	var best_d := INF
	for v in def.get("vision", []):
		var p := _vision_global(v)
		var out := (p - global_position)
		out.y = 0.0
		var cand := p + out.normalized() * 0.15
		var d := cand.distance_to(from)
		if d < best_d:
			best_d = d
			best = cand
	return best


func _vision_global(v: Dictionary) -> Vector3:
	var p: Array = v["pos"]
	var lp := Vector3(p[0], p[1], p[2])
	if lp.y > float(def["hull_height"]) - 0.05:
		lp = _rotate_turret(lp)
	return global_transform * (lp * SCALE)


func _rotate_turret(lp: Vector3) -> Vector3:
	var piv := _turret_pivot_local()
	return piv + Basis(Vector3.UP, turret_yaw) * (lp - piv)


## Multiplier on the distance at which enemies spot this tank: it is big and loud.
var ambush_dir := Vector3.ZERO
var ambush_half_arc := 0.0
var manual_fire_held := false


func set_ambush_sector(world_pt: Vector3, half_arc_deg := 35.0) -> void:
	var d := world_pt - global_position
	d.y = 0.0
	if d.length_squared() < 0.1:
		return
	ambush_dir = d.normalized()
	ambush_half_arc = deg_to_rad(clampf(half_arc_deg, 10.0, 75.0))
	stop()
	order_goal = null
	waypoints.clear()
	hold_position = true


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
	var f := 1.9 * traits.profile()
	if is_moving():
		f *= 1.25
	elif ambush_half_arc > 0.001:
		f *= 0.65
	return f


## How far the crew can see, and in which directions.
func view_range() -> float:
	var r := 140.0 if not buttoned and manned("commander") else 75.0
	r *= float(def.get("recon_mult", 1.0))
	var dmg := 0
	for k in vision_damage.keys():
		dmg += vision_damage[k]
	r *= maxf(0.35, 1.0 - dmg * 0.15)
	if not manned("commander"):
		r *= 0.75
	return r


func can_see_dir(to: Vector3) -> bool:
	if not buttoned and manned("commander"):
		return true
	to.y = 0.0
	if to.length() < 0.1:
		return true
	to = to.normalized()
	var tf := turret_forward()
	tf.y = 0.0
	var hf := hull_forward()
	hf.y = 0.0
	if vision_damage.get("gunsight", 0) < 2 and tf.normalized().dot(to) > cos(deg_to_rad(40.0)):
		return true
	if vision_damage.get("commander", 0) < 2 and tf.normalized().dot(to) > cos(deg_to_rad(80.0)):
		return true
	if vision_damage.get("driver", 0) < 2 and hf.normalized().dot(to) > cos(deg_to_rad(45.0)):
		return true
	return false


func status_text() -> String:
	if state == "knocked_out":
		return "KNOCKED OUT" + (" (%s)" % fate if fate != "" else "")
	if state == "abandoned":
		return "ABANDONED"
	if state == "home":
		return "GOT HOME"
	var parts: Array[String] = []
	if on_fire:
		parts.append("ON FIRE")
	if track_broken[0] or track_broken[1]:
		parts.append("TRACK OFF" + (" (repair %d%%)" % int(track_repair * 100.0 / 35.0) if track_repair > 0.0 else ""))
	if module_state("engine") == 2:
		parts.append("ENGINE DEAD")
	elif module_state("engine") == 1:
		parts.append("engine hit")
	if module_state("transmission") == 2:
		parts.append("TRANSMISSION")
	if gun_state == 2:
		parts.append("GUN DESTROYED")
	elif gun_state == 1:
		parts.append("gun damaged")
	if turret_jammed:
		parts.append("TURRET JAMMED")
	if not manned("driver"):
		parts.append("no driver")
	if not manned("commander"):
		parts.append("no gunner")
	if traits.words() != "":
		parts.append(traits.words())
	if parts.is_empty():
		if reload_left > 0.0:
			parts.append("loading %s" % want_round)
		elif target != null:
			parts.append("engaging")
		elif is_moving():
			parts.append("moving")
		else:
			parts.append("ready")
	if is_supply_truck():
		parts.append("SUPPLY %d" % supply_left)
	if is_flamethrower():
		parts.append("FLAMING" if _flame_active else "FLAME %d" % flame_fuel)
	if is_rocket_artillery():
		if barrage_left > 0:
			parts.append("FIRING SALVO (%d)" % barrage_left)
		elif barrage_salvo_cd > 0.0:
			parts.append("RELOADING RACK %ds" % ceili(barrage_salvo_cd) if traits.may_reload_rack() else "PULL BACK TO RELOAD")
		else:
			parts.append("ROCKETS READY")
	if is_indirect_mortar():
		parts.append("MORTAR BARRAGE" if barrage_goal != null else "INDIRECT MORTAR")
	if is_spaa():
		parts.append("ENGAGING AIR" if battle.sim_time < aa_lock_until else "SPAA READY")
	if towed_gun != null and is_instance_valid(towed_gun):
		parts.append("TOWING")
	var res := ", ".join(parts)
	if roe == 2:
		res += " [HOLD FIRE]"
	elif roe == 1:
		res += " [RET FIRE]"
	return res


## Rules of Engagement check for tank main gun & machine guns.
func roe_allows_fire(tgt = null) -> bool:
	if manual:
		return true
	if tgt != null and tgt == focus_target:
		return true
	if ambush_half_arc > 0.001 and tgt != null and is_instance_valid(tgt):
		if not in_ambush_sector(tgt.global_position):
			return false
	if roe == 0:
		return true
	if roe == 2:
		return false
	# roe == 1 (RETURN FIRE): engage if hit/fired upon recently or enemy is point-blank (<25m)
	if battle.sim_time - last_hit_time < 10.0 or battle.sim_time - last_smallarms < 6.0:
		return true
	if tgt != null and is_instance_valid(tgt) and global_position.distance_to(tgt.global_position) < 25.0:
		return true
	return false


# ---------------------------------------------------------------- orders

func order_move(goal: Vector3, _take_cover := false, _from_player := true) -> bool:
	clear_ambush_sector()
	order_goal = goal
	hold_position = false
	end_facing = null
	_turn_goal = null
	return _plan_to(goal, false)


## Which way the front is to point once there (set after the order), null = as it comes.
var end_facing = null


## The place ordered is reached: on to the next one, or turn the front where it was wanted.
func _reached() -> void:
	order_goal = null
	hold_position = true
	var way = end_facing
	if not waypoints.is_empty():
		order_move(waypoints.pop_front())
		end_facing = way
		return
	stop()
	if way != null:
		end_facing = null
		_turn_toward(atan2(-way.x, -way.z), 0.0)


func stop() -> void:
	path = PackedVector3Array()
	path_index = 0


func _plan_to(goal: Vector3, reverse: bool) -> bool:
	var p: PackedVector3Array = battle.vgrid.find_path(global_position, goal)
	if p.is_empty():
		return false
	path = p
	path_index = 0
	reverse_move = reverse
	_last_goal = goal
	return true


# ---------------------------------------------------------------- simulation

func _physics_process(delta: float) -> void:
	if battle == null or not battle.ready_done or battle.get_tree().paused:
		return
	if model != null:
		model.snap_sync()
	_update_crew(delta)
	_update_cook(delta)
	_update_fire(delta)
	if state != "active":
		speed = move_toward(speed, 0.0, 6.0 * delta)
		_update_visuals(delta)
		return
	traits.update(delta)
	shock_timer = maxf(0.0, shock_timer - delta)
	halt_timer = maxf(0.0, halt_timer - delta)
	_smoke_cd = maxf(0.0, _smoke_cd - delta)
	_reverse_pullback_t = maxf(0.0, _reverse_pullback_t - delta)
	buttoned = battle.sim_time - last_smallarms < 15.0 or battle.sim_time - last_hit_time < 25.0 \
		or _enemy_infantry_near(35.0) or vision_damage.get("commander", 0) >= 2
	think_timer -= delta
	if think_timer <= 0.0:
		think_timer = 0.5
		if manual:
			_manual_think()
		else:
			_think()
	if manual:
		_manual_drive(delta)
		_manual_gun(delta)
		_machine_guns(delta)
		_update_passengers(delta)
		_update_supply_truck(delta)
		if towed_gun != null and is_instance_valid(towed_gun) and towed_gun.has_method("update_tow"):
			towed_gun.update_tow(self, delta)
		_repair(delta)
		_check_bail()
		_update_visuals(delta)
		return
	if not test_dummy:
		_drive(delta)
	_aim_and_fire(delta)
	_machine_guns(delta)
	_update_flamethrower(delta)
	_update_rocket_artillery(delta)
	_update_indirect_mortar(delta)
	_update_passengers(delta)
	_update_supply_truck(delta)
	if towed_gun != null and is_instance_valid(towed_gun) and towed_gun.has_method("update_tow"):
		towed_gun.update_tow(self, delta)
	_repair(delta)
	_check_bail()
	_update_visuals(delta)


func _update_crew(delta: float) -> void:
	for c in crew:
		if c["moving"] > 0.0:
			c["moving"] -= delta
	if state != "active":
		return
	# Somebody takes over an empty vital station (gunner first, then driver).
	for station in STATION_ORDER:
		if _crew_at(station) != null:
			continue
		var has := false
		for x in def["crew"]:
			if x["station"] == station:
				has = true
		if not has:
			continue
		var idx := STATION_ORDER.find(station)
		var pick = null
		var pick_cur := idx
		for c in crew:
			if not c["alive"] or c["moving"] > 0.0:
				continue
			var cur := STATION_ORDER.find(c["seat"])
			if cur > pick_cur:
				pick_cur = cur
				pick = c
		if pick != null:
			pick["seat"] = station
			pick["moving"] = randf_range(5.0, 8.0) * (1.4 if pick["health"] < 50.0 else 1.0)
			battle.log_event("%s: %s takes over as %s" % [display_name, pick["name"], _station_word(station)])


func _station_word(s: String) -> String:
	match s:
		"commander":
			return "commander" if has_gunner else "gunner"
		"radio":
			return "radio operator"
	return s


func _think() -> void:
	if test_dummy:
		return
	_hd_timer -= 0.5
	# A crew that got shaken settles down again once nobody has hit them for a while.
	if battle.sim_time - last_hit_time > 30.0 and nerve < 75.0 and nerve >= 12.0:
		nerve = minf(75.0, nerve + 0.6 * (0.6 + experience))
	_pick_target()
	_plan_movement()


## Targets: enemy tanks first (the one that can hurt us most), then infantry.
func _pick_target() -> void:
	if is_unarmed():
		target = null
		mg_target = null
		return
	if roe == 2 and (focus_target == null or not is_instance_valid(focus_target) or not focus_target.is_active()):
		target = null
		mg_target = null
		return
	var best = null
	var best_score := INF
	var rng := 500.0
	var tanks: Array = battle.visible_enemy_tanks(team)
	for e in tanks:
		var d: float = global_position.distance_to(e.global_position)
		if d > rng or not _gun_los(e) or (battle.sim_time < float(_unreachable.get(e, 0.0)) and e != focus_target):
			continue
		var score := d
		if e == focus_target:
			score -= 1000.0
		if e.can_fire():
			score -= 120.0
		if _can_penetrate(e, d):
			score -= 150.0  # shoot the one we can actually hurt
		if e == target:
			score -= 40.0  # keep on the same target: the gunner has its range
		if score < best_score:
			best_score = score
			best = e
	if best == null:
		for e in battle.visible_enemies(team):
			var d: float = global_position.distance_to(e.global_position)
			if d > 350.0 or not can_see_dir(e.global_position - global_position):
				continue
			var score := d
			if e == focus_target:
				score -= 1000.0
			if e.role == "mg":
				score -= 30.0
			if e == target:
				score -= 70.0  # stay on the man we are already laid on
			if score < best_score and battle.has_los(observer_eye(), e.aim_point(), [get_rid()]):
				best_score = score
				best = e
	if best != target:
		# Swinging to a target next to the old one costs little; a new one means a new lay.
		var small_swing: bool = target != null and is_instance_valid(target) and best != null \
			and target.global_position.distance_to(best.global_position) < 25.0 and not best.has_method("is_tank")
		target = best
		shots_at_target = 0
		if small_swing:
			aim_time = maxf(aim_time, 0.5)
		else:
			aim_time = 1.2 + (1.0 - experience) * 1.6
			if not manned("loader"):
				aim_time += 1.0
			elif has_gunner and manned("commander"):
				aim_time *= 0.75  # the commander spots and hands the target over
			range_error = randf_range(-0.12, 0.12) * (1.4 - experience)
	mg_target = null
	if target != null and not target.has_method("is_tank"):
		mg_target = target
	if target != null:
		want_round = "AP" if target.has_method("is_tank") or ammo.get("HE", 0) <= 0 else "HE"
		# AP in the breech, infantry in the sights and no enemy tank around: swap for HE.
		var tank_threat = null
		for e in battle.last_known[team].keys():
			if is_instance_valid(e) and e.has_method("is_tank") and e.is_active() and battle.sim_time - float(battle.last_known[team][e]["time"]) < 8.0:
				tank_threat = e
		if tank_threat != null:
			want_round = "AP"
		if loaded != "" and loaded != want_round and ammo.get(want_round, 0) > 0 and reload_left <= 0.0 and gun_state < 2:
			# Wrong round in the breech: unload it and load the right one.
			ammo[loaded] += 1
			loaded = ""
			reload_left = float(def["gun"]["reload"]) * 0.8


func _gun_los(e) -> bool:
	var from := head_position() + Vector3(0.0, 0.1, 0.0)
	return battle.tank_los(from, e, [get_rid()])


func _enemy_infantry_near(r: float) -> bool:
	for e in battle.visible_enemies(team):
		if e.global_position.distance_to(global_position) < r:
			return true
	return false


func _friends_near(r: float) -> int:
	var n := 0
	for s in battle.active_soldiers(team):
		if s.global_position.distance_to(global_position) < r:
			n += 1
	return n


## Pops defensive hull smoke dischargers (Nebelkerzen / TDA) in front of the threat to screen a reverse withdrawal.
func deploy_defensive_smoke(threat_pos = null) -> bool:
	if state != "active" or smoke_charges <= 0 or _smoke_cd > 0.0:
		return false
	smoke_charges -= 1
	_smoke_cd = 16.0
	var dir := hull_forward()
	if threat_pos != null:
		var to_t: Vector3 = (threat_pos as Vector3) - global_position
		to_t.y = 0.0
		if to_t.length_squared() > 1.0:
			dir = to_t.normalized()
	var right := dir.cross(Vector3.UP).normalized()
	var launch_y := (float(def["hull_height"]) + 0.55) * SCALE
	var orig_l := global_position + Vector3(0.0, launch_y, 0.0) - right * 0.65
	var orig_r := global_position + Vector3(0.0, launch_y, 0.0) + right * 0.65
	var p1: Vector3 = battle.clamp_to_map(global_position + dir * 8.2 - right * 3.1)
	var p2: Vector3 = battle.clamp_to_map(global_position + dir * 8.8 + right * 3.1)
	if battle.vfx != null and battle.vfx.has_method("launch_smoke_canister"):
		battle.vfx.launch_smoke_canister(orig_l, battle.terrain.on_ground(p1), 5.2, 24.0, team, "SMOKE SCREEN!")
		battle.vfx.launch_smoke_canister(orig_r, battle.terrain.on_ground(p2), 5.2, 24.0, team, "")
	else:
		battle.deploy_smoke_screen(p1, 5.2, 24.0, team, "SMOKE SCREEN!")
		battle.deploy_smoke_screen(p2, 5.2, 24.0, team, "")
	battle.log_event("%s launches defensive smoke canisters (%d left)" % [display_name, smoke_charges])
	return true


## Where to drive: escort the squad, stop to shoot, angle the armour, back away
## from infantry that gets too close, retreat in tactical reverse when crippled.
func _plan_movement() -> void:
	if not can_move():
		stop()
		return
	if is_unarmed():
		if order_goal != null:
			if global_position.distance_to(order_goal) < 4.0 and (path.is_empty() or not waypoints.is_empty() or stuck_timer > 1.5):
				_reached()
			elif path.is_empty():
				_plan_to(order_goal, false)
		return
	if barrage_goal != null or barrage_left > 0:
		stop()
		return
	var target_tank = target if target != null and target.has_method("is_tank") else null
	# AI Mechanized/Motorized transports: rush toward objective and auto-dismount embarked infantry near combat or flag!
	if not passengers.is_empty() and battle.ai_led(self):
		var near_foe: bool = _enemy_infantry_near(62.0) or (target_tank != null and global_position.distance_to(target_tank.global_position) < 95.0)
		var near_flag: bool = capture_goal != null and global_position.distance_to(capture_goal) < 44.0
		var under_fire: bool = float(battle.sim_time) - last_hit_time < 4.5
		if near_foe or near_flag or under_fire:
			stop()
			disembark_all(false)
			return
		if capture_goal != null:
			if path.is_empty() or _last_goal == null or (_last_goal as Vector3).distance_to(capture_goal) > 14.0:
				_plan_to(capture_goal, false)
			return
	if is_rocket_artillery() or is_indirect_mortar():
		if order_goal != null:
			if global_position.distance_to(order_goal) < 5.0 and path.is_empty():
				_reached()
			elif path.is_empty():
				_plan_to(order_goal, false)
		return
	# Crippled, critically hit or shaken: pop defensive smoke & pull back in TACTICAL REVERSE (front armor toward threat!).
	var shaken := nerve < 45.0 or _reverse_pullback_t > 0.0 or (fate == "retreating" and nerve < 62.0)
	var out_of_ordnance := (ammo_total() <= 0 and loaded == "" and flame_fuel <= 0)
	if (gun_state >= 2 or out_of_ordnance) or shaken:
		var threat = battle.latest_threat_pos(team, global_position, 280.0, 22.0)
		if threat == null and target_tank != null:
			threat = target_tank.global_position
		if threat != null and smoke_charges > 0 and _smoke_cd <= 0.0:
			deploy_defensive_smoke(threat)
		var back_dir := Vector3(home_x - global_position.x, 0.0, 0.0)
		if threat != null:
			back_dir = global_position - (threat as Vector3)
			back_dir.y = 0.0
		back_dir = back_dir.normalized() if back_dir.length_squared() > 1.0 else Vector3(-1.0 if team == 0 else 1.0, 0.0, 0.0)
		var pull_dist := 34.0 if _reverse_pullback_t > 0.0 and gun_state < 2 else 65.0
		var goal_rev: Vector3 = battle.clamp_to_map(global_position + back_dir * pull_dist)
		if global_position.distance_to(goal_rev) > 8.0 and (path.is_empty() or not reverse_move or _last_goal == null or (_last_goal as Vector3).distance_to(goal_rev) > 12.0):
			var keep_front := threat != null and global_position.distance_to(threat) < 240.0
			if _plan_to(goal_rev, keep_front):
				if fate != "retreating":
					fate = "retreating"
					battle.log_event("%s reverses tactically keeping frontal armor to the threat" % display_name)
					_callout(global_position + Vector3(0.0, 1.5, 0.0), "TACTICAL REVERSE", Color(0.92, 0.74, 0.34), 0.92)
		return
	if fate == "retreating":
		fate = ""
		battle.log_event("%s returns to the fight" % display_name)
	# Enemy infantry closing in without our own infantry around: back away.
	var close_inf := false
	for e in battle.visible_enemies(team):
		if e.global_position.distance_to(global_position) < 22.0:
			close_inf = true
	if close_inf and _friends_near(25.0) < 2 and (path.is_empty() or not reverse_move):
		var away := Vector3(home_x, 0.0, global_position.z) - global_position
		away.y = 0.0
		var goal: Vector3 = battle.clamp_to_map(global_position + away.normalized() * 25.0)
		if _plan_to(goal, true):
			battle.log_event("%s backs away from enemy infantry" % display_name)
		return
	if order_goal != null:
		if global_position.distance_to(order_goal) < 4.0 and (path.is_empty() or not waypoints.is_empty() or stuck_timer > 1.5):
			_reached()
		elif path.is_empty():
			_plan_to(order_goal, false)
		return
	if hold_position:
		if target_tank != null:
			_angle_hull(target_tank)
		return
	# A tank in our sights: stop and fight; if our gun cannot hurt its front, move to its flank.
	if target_tank != null:
		var d: float = global_position.distance_to(target_tank.global_position)
		if _moving_up:
			if clear_shot and blocked_time <= 0.0:
				_moving_up = false  # it opened up on the way: fight from here
				_moved_up = 0
			elif path.is_empty():
				_moving_up = false
			else:
				return
		if blocked_time > 2.5 and can_move():
			# The muzzle sees only the ground in front: move to where the gun clears it.
			blocked_time = 0.0
			_moved_up += 1
			if _moved_up > 3:
				# No way to get at that one from around here: leave it and get on with the battle.
				_moved_up = 0
				_unreachable[target_tank] = battle.sim_time + 15.0
				return
			if _plan_to(_clear_spot(target_tank), false):
				_moving_up = true
				battle.log_event("%s moves up for a clear shot" % display_name)
			return
		# The fastest tank goes round if our guns cannot hurt the enemy front; the others hold and shoot.
		if _can_penetrate(target_tank, d) or d < 110.0 or not _is_flanker():
			if _hd_goal != null and not path.is_empty():
				return  # still rolling into the hull-down spot
			_hd_goal = null
			if _seek_hull_down(target_tank):
				return
			stop()
			_angle_hull(target_tank)
			return
		var tf: Vector3 = target_tank.hull_forward()
		var to_me: Vector3 = (global_position - target_tank.global_position).normalized()
		var side := signf(tf.cross(Vector3.UP).dot(to_me))
		if side == 0.0:
			side = 1.0
		var flank: Vector3 = target_tank.global_position + tf.cross(Vector3.UP) * side * 70.0 - tf * 20.0
		flank = battle.clamp_to_map(flank)
		if path.is_empty() or _last_goal == null or (_last_goal as Vector3).distance_to(flank) > 25.0:
			if _plan_to(flank, false):
				battle.log_event("%s manoeuvres for a flank shot" % display_name)
		return
	# Escort: stay with (a little ahead of) our squad, or push down the lane.
	var goal := _escort_goal()
	if (goal - global_position).length() < 10.0:
		stop()
		return
	if path.is_empty() or _last_goal == null or (_last_goal as Vector3).distance_to(goal) > 12.0:
		_plan_to(goal, false)


var _moving_up := false
var _moved_up := 0
var _unreachable := {}  # enemy tank: until when it is not worth aiming at


## The nearest place ahead or to the side from which the gun reaches that tank over the ground.
func _clear_spot(e) -> Vector3:
	var to: Vector3 = e.global_position - global_position
	to.y = 0.0
	to = to.normalized()
	var lat := to.cross(Vector3.UP)
	var tp: Array = e.def["turret"]["pos"]
	var ts: Array = e.def["turret"]["size"]
	var at: Vector3 = e.global_transform * (Vector3(tp[0], float(tp[1]) + float(ts[1]) * 0.45, tp[2]) * SCALE)
	var up: float = (float(def["turret"]["pos"][1]) + 0.4) * SCALE
	var best: Vector3 = battle.clamp_to_map(global_position + to * 18.0)
	var best_cost := INF
	for f in [0.0, 6.0, 12.0, 18.0, 26.0, 34.0, 44.0]:
		for l in [0.0, 8.0, -8.0, 16.0, -16.0, 26.0, -26.0]:
			var cost: float = f + absf(l) * 1.2
			if cost < 5.0 or cost >= best_cost:
				continue
			var p: Vector3 = battle.clamp_to_map(global_position + to * f + lat * l)
			if not battle.vgrid.is_walkable(battle.vgrid.world_to_cell(p)):
				continue
			p.y = battle.terrain.h(p)
			if _clear_to(p + Vector3.UP * up, at, e):
				best = p
				best_cost = cost
	return best


var _hd_goal = null
var _hd_timer := 0.0


## Hull down: look for a spot close by where our gun clears the crest but the
## enemy sees only our turret. Both sides use it, so the ground is shared fairly.
func _seek_hull_down(e) -> bool:
	if _hd_timer > 0.0 or not can_move():
		return false
	_hd_timer = 10.0
	var to: Vector3 = e.global_position - global_position
	to.y = 0.0
	if to.length() < 1.0:
		return false
	to = to.normalized()
	var lat := to.cross(Vector3.UP)
	var etp: Array = e.def["turret"]["pos"]
	var ets: Array = e.def["turret"]["size"]
	var their_turret: Vector3 = e.global_transform * (Vector3(etp[0], float(etp[1]) + float(ets[1]) * 0.45, etp[2]) * SCALE)
	var their_eye: Vector3 = e.observer_eye()
	var muzzle_h: float = (float(def["turret"]["pos"][1]) + 0.4) * SCALE
	var hull_h: float = float(def["hull_height"]) * 0.6 * SCALE
	var space := get_world_3d().direct_space_state
	var best = null
	var best_score := -INF
	for f in [-10.0, -6.0, -3.0, 0.0, 3.0, 6.0]:
		for l in [-6.0, 0.0, 6.0]:
			var p: Vector3 = global_position + to * f + lat * l
			p.y = battle.terrain.h(p)
			if not battle.vgrid.is_walkable(battle.vgrid.world_to_cell(p)):
				continue
			var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * muzzle_h, their_turret, MASK_WORLD)
			if not space.intersect_ray(q).is_empty():
				continue  # our gun would only hit the ground
			var score := -(absf(f) + absf(l)) * 0.15
			var q2 := PhysicsRayQueryParameters3D.create(their_eye, p + Vector3.UP * hull_h, MASK_WORLD)
			if not space.intersect_ray(q2).is_empty():
				score += 10.0  # hull hidden from them
			if score > best_score:
				best_score = score
				best = p
	if best == null or (best as Vector3).distance_to(global_position) < 2.0:
		return false
	var back: bool = (best - global_position).dot(to) < 0.0
	if _plan_to(best, back):
		_hd_goal = best
		if best_score > 5.0:
			battle.log_event("%s moves into a hull-down position" % display_name)
		return true
	return false


func _is_flanker() -> bool:
	var best = null
	var best_v := -1.0
	for t in battle.active_tanks(team):
		if not t.can_move():
			continue
		var v: float = t.def["speed_field"]
		if v > best_v or (v == best_v and t.number < best.number):
			best_v = v
			best = t
	return best == self and battle.active_tanks(team).size() > 1


## Capture mode: the flag the AI wants this tank to support (null otherwise).
var capture_goal = null


func _escort_goal() -> Vector3:
	var dir := 1.0 if team == 0 else -1.0
	if capture_goal != null:
		return _capture_escort(capture_goal, dir)
	if battle.capture is Operation and battle.capture.tanks_wait():
		return global_position  # his post, until told otherwise
	var men: Array = []
	for s in battle.active_soldiers(team):
		if s.squad_id >= 0 and absf(s.global_position.z - lane_z) < 40.0:
			men.append(s)
	var threat = battle.latest_threat_pos(team, global_position, 220.0, 20.0)
	if men.is_empty():
		var x := global_position.x + dir * 25.0
		if threat != null:
			x = threat.x - dir * 90.0
		return battle.clamp_to_map(Vector3(x, 0.0, lane_z))
	var c := Vector3.ZERO
	var front := -INF
	for s in men:
		c += s.global_position
		front = maxf(front, s.global_position.x * dir)
	c /= men.size()
	# Hang back a little behind the leading men once contact is made: overwatch.
	var x2: float = (front - (15.0 if threat != null else -5.0)) * dir
	return battle.clamp_to_map(Vector3(x2, 0.0, lane_z))


## Support the infantry going for a flag: stay a little behind the men near it, or wait
## short of the flag (on our side of it) until they get there.
func _capture_escort(flag: Vector3, dir: float) -> Vector3:
	var men: Array = []
	for s in battle.active_soldiers(team):
		if s.squad_id >= 0 and s.global_position.distance_to(flag) < 70.0:
			men.append(s)
	var back := Vector3(-dir, 0.0, 0.0)
	if men.is_empty():
		return battle.clamp_to_map(flag + back * 45.0)
	var c := Vector3.ZERO
	for s in men:
		c += s.global_position
	c /= men.size()
	var threat = battle.latest_threat_pos(team, global_position, 220.0, 20.0)
	return battle.clamp_to_map(c + back * (18.0 if threat != null else 6.0))


func _can_penetrate(e, d: float) -> bool:
	var ap: Dictionary = def.get("gun", {}).get("ammo", {}).get("AP", {})
	if ap.is_empty():
		return false
	var pen := pen_at(ap, d)
	var to_me: Vector3 = global_position - e.global_position
	to_me.y = 0.0
	to_me = to_me.normalized()
	var facing: float = e.hull_forward().dot(to_me)
	var arm: Dictionary = e.def["armor"]["hull"]
	var plate: Array = arm["front"] if facing > 0.6 else (arm["rear"] if facing < -0.6 else arm["side"])
	var cosang := cos(deg_to_rad(float(plate[1]))) * maxf(0.4, absf(facing) if absf(facing) > 0.6 else sqrt(1.0 - facing * facing))
	return pen * 0.95 > float(plate[0]) / maxf(cosang, 0.2)


## Present the front, turned ~25 degrees: the plate gets thicker along the shell's path.
func _angle_hull(e) -> void:
	if turret_jammed:
		return
	var to: Vector3 = e.global_position - global_position
	to.y = 0.0
	var want := atan2(-to.x, -to.z)
	var their: Dictionary = e.def.get("gun", {}).get("ammo", {}).get("AP", {})
	var d := to.length()
	var my_front: Array = def["armor"]["hull"]["front"]
	# Angle hull ~22 degrees when their AP gun threatens our frontal armor (maximizes effective thickness & ricochets).
	if not their.is_empty() and pen_at(their, d) > float(my_front[0]) * 0.72:
		want += deg_to_rad(22.0) * (1.0 if fposmod(number, 2) == 0 else -1.0)
	_turn_toward(want, 0.5)


var _turn_goal = null


func _turn_toward(yaw: float, _dt: float) -> void:
	_turn_goal = yaw


static func pen_at(ap: Dictionary, d: float) -> float:
	var p100 := float(ap.get("pen100", 0.0))
	var p500 := float(ap.get("pen500", p100))
	var per_m := (p100 - p500) / 400.0
	return maxf(p500 * 0.4, p100 - per_m * (d - 100.0))


# ---------------------------------------------------------------- direct control

## The player takes the tank over (or hands it back to the crew).
func set_manual(on: bool) -> void:
	manual = on
	drive_throttle = 0.0
	drive_steer = 0.0
	manual_aim = null
	_manual_fire = false
	manual_coax_fire = false
	stop()
	order_goal = null
	waypoints.clear()
	target = null
	focus_target = null
	mg_target = null
	halt_timer = 0.0
	_turn_goal = null
	_hd_goal = null


func request_fire() -> void:
	_manual_fire = true


## Why the gun cannot fire right now ("" if it can): for the panel.
func fire_block() -> String:
	if gun_state >= 2:
		return "gun destroyed"
	if not gun_manned():
		return "no gunner"
	if loaded == "":
		return "loading" if ammo_total() > 0 else "out of ammunition"
	return ""


## The player picked a round: if another one is in the breech, the loader swaps it.
func select_round(r: String) -> void:
	if is_unarmed() or not def.get("gun", {}).get("ammo", {}).has(r):
		return
	want_round = r
	if loaded != "" and loaded != r and ammo.get(r, 0) > 0 and gun_state < 2:
		ammo[loaded] += 1
		loaded = ""
		reload_left = float(def["gun"]["reload"]) * 0.8
		if def["gun"].has("clip"):
			clip_left = int(def["gun"]["clip"])
			reload_left = float(def["gun"]["clip_reload"])


## The gunner's sight: in the turret face, left of the gun.
func sight_position() -> Vector3:
	if model != null and model.has_method("sight_world_position") and model.is_inside_tree():
		return model.sight_world_position()
	var ts: Array = def["turret"]["size"]
	var lp := (_turret_pivot_local() + Vector3(-0.32, 0.42, -float(ts[2]) * 0.5 - 0.12)) * SCALE
	return global_transform * _rotate_turret(lp)


## Where the gun actually points (it lags behind the crosshair while the turret swings).
func gun_direction() -> Vector3:
	if model != null and model.has_method("muzzle_world_direction") and model.is_inside_tree():
		return model.muzzle_world_direction()
	return (global_transform.basis * Basis(Vector3.UP, turret_yaw) * Basis(Vector3.RIGHT, gun_pitch)) * Vector3(0, 0, -1)


## Driven by the player, the crew still works the coaxial MG: it fires at infantry
## the gun happens to be laid on.
func _manual_think() -> void:
	mg_target = null
	if coax_def.is_empty():
		return
	var best_dot := 0.992
	var coax_pos: Vector3 = model.coax_world_position() if (model != null and model.has_method("coax_world_position") and model.is_inside_tree()) else muzzle_position()
	var fwd := gun_direction()
	for e in battle.visible_enemies(team):
		var to: Vector3 = e.aim_point() - coax_pos
		if to.length() > float(coax_def["range"]):
			continue
		var dot := fwd.dot(to.normalized())
		if dot > best_dot and battle.has_los(coax_pos, e.aim_point(), [get_rid()]):
			best_dot = dot
			mg_target = e


func _manual_drive(delta: float) -> void:
	_drive(delta)


func _manual_gun(delta: float) -> void:
	if is_unarmed():
		return
	_load_gun(delta)
	var traverse := maxf(deg_to_rad(120.0), deg_to_rad(float(def["traverse"])) * 2.0) if is_spaa() else deg_to_rad(float(def["traverse"]))
	if not gun_manned() or turret_jammed:
		traverse = 0.0
	if manual_aim != null:
		var aim: Vector3 = manual_aim
		var d := muzzle_position().distance_to(aim)
		if not is_flamethrower() and not is_rocket_artillery() and not is_indirect_mortar():
			var t := d / _round_velocity(loaded if loaded != "" else want_round)
			aim.y += 0.5 * GRAVITY * t * t
		var local: Vector3 = global_transform.affine_inverse() * aim
		var rel := local - _gun_pivot_local()
		var want_yaw := atan2(-rel.x, -rel.z)
		var max_elev := deg_to_rad(75.0) if is_spaa() else (deg_to_rad(32.0) if is_rocket_artillery() else deg_to_rad(20.0))
		var want_pitch := clampf(atan2(rel.y, maxf(0.1, Vector2(rel.x, rel.z).length())), deg_to_rad(-8.0), max_elev)
		var dy := wrapf(want_yaw - turret_yaw, -PI, PI)
		turret_yaw = wrapf(turret_yaw + clampf(dy, -traverse * delta, traverse * delta), -PI, PI)
		if is_casemate():
			var arc := deg_to_rad(float(def.get("gun_arc_deg", 12.0)))
			turret_yaw = clampf(turret_yaw, -arc, arc)
		if gun_manned():
			var p_rate := deg_to_rad(95.0) if is_spaa() else deg_to_rad(18.0)
			gun_pitch = move_toward(gun_pitch, want_pitch, p_rate * delta)
	if model != null:
		model.set_aim(turret_yaw, gun_pitch)
	# Direct Control 2.0 support for Rocket Artillery, SP Mortar, Flamethrower & Rapid-Fire SPAA!
	if is_rocket_artillery() and _manual_fire:
		_manual_fire = false
		if manual_aim != null and int(ammo.get("HE", 0)) > 0:
			var rdef: Dictionary = def["rocket_artillery"]
			ammo["HE"] = int(ammo["HE"]) - 1
			var slots: Array[Vector3] = model.muzzle_world_positions() if (model != null and model.has_method("muzzle_world_positions")) else [muzzle_position()]
			var slot_i := posmod(_rocket_slot_idx, maxi(1, slots.size()))
			_rocket_slot_idx += 1
			var mz: Vector3 = slots[slot_i]
			var bb: Vector3 = model.backblast_world_position(slot_i) if (model != null and model.has_method("backblast_world_position")) else (mz - gun_direction() * 1.5)
			var ldir := gun_direction()
			if battle.vfx != null:
				battle.vfx.cloud(VfxManager.JET, bb, Vector3(0.95, 2.8, 0.95), {"col": Color(1.0, 0.74, 0.34), "life": 0.44, "dir": -ldir, "vel": -ldir * 3.4, "dense": 3.8, "fire": 1.75, "instant": true})
			if battle.support != null:
				battle.support.spawn_ballistic_rocket(mz, battle.terrain.on_ground(manual_aim), rdef, team, 88.0, 34.0, ldir)
			last_fired_time = battle.sim_time
		return
	if is_indirect_mortar() and _manual_fire:
		_manual_fire = false
		if manual_aim != null and int(ammo.get("HE", 0)) > 0:
			ammo["HE"] = int(ammo["HE"]) - 1
			if battle.support != null:
				battle.support.spawn_ballistic_mortar(muzzle_position(), battle.terrain.on_ground(manual_aim), def["indirect_mortar"], team, 58.0, 48.0)
			last_fired_time = battle.sim_time
		return
	if is_flamethrower() and (manual_fire_held or _manual_fire) and flame_fuel > 0:
		_manual_fire = false
		_flame_t -= delta
		if _flame_t <= 0.0 and manual_aim != null:
			_flame_t = 0.065
			flame_fuel = maxi(0, flame_fuel - 2)
			var nozzles: Array[Vector3] = model.flame_world_positions() if (model != null and model.has_method("flame_world_positions")) else [muzzle_position()]
			var aim_f: Vector3 = manual_aim
			var fdef: Dictionary = def["flamethrower"]
			for nz in nozzles:
				var d_v := aim_f - nz
				var d_len := clampf(d_v.length(), 2.5, 28.0)
				var fdir := d_v.normalized()
				var end_p := nz + fdir * d_len
				if battle.vfx != null:
					battle.vfx.cloud(VfxManager.JET, nz, Vector3(1.6, d_len, 1.6), {"col": Color(1.0, 0.52, 0.10), "life": 0.14, "dir": fdir, "dense": 4.2, "fire": 1.80, "boil": 6.5, "instant": true})
					battle.vfx.cloud(VfxManager.PUFF, end_p, Vector3.ONE * 1.8, {"col": Color(1.0, 0.46, 0.09), "life": 0.18, "dense": 3.5, "fire": 1.50, "instant": true})
				battle.blast(end_p, {"damage": float(fdef.get("dps", 125.0)) * 0.08, "radius": float(fdef.get("burn_r", 4.5)), "suppress_radius": 9.0, "own_audio": true}, team, self)
		return
	if _manual_fire or (manual_fire_held and is_spaa() and loaded != ""):
		_manual_fire = false
		if fire_block() == "":
			_fire_main(muzzle_position() + gun_direction() * 200.0)


# ---------------------------------------------------------------- driving

const SCALE := WorldMetrics.VEHICLE_SCALE
const ROAD_MARCH := 0.6  # of the top speed: what a column keeps up on a dirt road


func _on_road() -> bool:
	var net = battle.terrain.road_net
	return net != null and net.distance_to_road(Vector2(global_position.x, global_position.z), RoadNetwork.Level.STREET) < 0.3


## Real speed, for the instruments.
func kmh() -> float:
	return absf(speed) / SCALE * 3.6

func _drive(delta: float) -> void:
	var mobile := can_move() and not test_dummy
	var engine_ok := module_state("engine") == 0 and module_state("transmission") == 0
	# The data holds real speeds; the world is a model of VEHICLE_SCALE, and so is the way he covers in it.
	var max_v: float = float(def["speed_field"]) * SCALE
	var on_rd := _on_road()
	if on_rd:
		# speed_road is what the works promised on a highway: only a man at the levers wrings it out of her.
		max_v = maxf(max_v, float(def["speed_road"]) * SCALE * (1.0 if manual else ROAD_MARCH))
	else:
		var zn: String = battle.terrain.zone_at(global_position.x, global_position.z)
		if zn == "field":
			max_v *= 0.9
		# Rasputitsa mud & deep winter snow penalize wheeled trucks/armored cars far harder than tracked tanks!
		var is_muddy: bool = (battle.weather != null and battle.weather.raining) or zn == "swamp"
		var is_snowy: bool = battle.terrain != null and battle.terrain.blueprint != null and str(battle.terrain.blueprint.params.get("biome", "")).to_upper() == "WINTER"
		if is_muddy or is_snowy:
			var g_d: Dictionary = def.get("gear", {})
			if bool(g_d.get("wheeled", false)):
				max_v *= 0.54 if is_muddy else 0.66
			elif bool(g_d.get("halftrack", false)):
				max_v *= 0.78 if is_muddy else 0.84
			else:
				max_v *= traits.ground_speed(is_muddy, is_snowy)
	var back_v: float = float(def["reverse"]) * SCALE
	if not engine_ok:
		max_v *= 0.5
	var want_v := 0.0
	var want_yaw = null
	if manual:
		if mobile:
			want_v = drive_throttle * (max_v if drive_throttle >= 0.0 else back_v)
			# Steering: full rate on the spot (neutral steer or one track braked), a little
			# less at speed; reversing, the hull swings the way the stick says, like a car.
			var rate_m := deg_to_rad(float(def["turn_rate"])) * (0.6 if not engine_ok else 1.0)
			rate_m *= lerpf(1.0, 0.7, clampf(absf(speed) / maxf(max_v, 1.0), 0.0, 1.0))
			var sgn := -1.0 if speed < -0.3 else 1.0
			heading = wrapf(heading - drive_steer * sgn * rate_m * delta, -PI, PI)
	elif mobile and halt_timer <= 0.0 and path_index < path.size():
		var tgt: Vector3 = path[path_index]
		var to := tgt - global_position
		to.y = 0.0
		var dist := to.length()
		var last := path_index == path.size() - 1
		# Cut the corner to the next point only if the straight line there is clear;
		# otherwise drive on to this point first (or we nose into what the path went round).
		var reached: bool = (dist < 0.5 or (dist < 2.0 and absf(wrapf(atan2(-to.x, -to.z) + (PI if reverse_move else 0.0) - heading, -PI, PI)) > 0.5)) if last else (dist < 1.2 or (dist < 3.5 and battle.vgrid.segment_clear(global_position, path[path_index + 1])))
		if reached:
			path_index += 1
			if path_index >= path.size():
				stop()
		else:
			var yaw := atan2(-to.x, -to.z)
			if reverse_move:
				yaw = wrapf(yaw + PI, -PI, PI)
			want_yaw = yaw
			var diff := absf(wrapf(yaw - heading, -PI, PI))
			var v := max_v if not reverse_move else back_v
			want_v = v * clampf(1.0 - diff / deg_to_rad(50.0), 0.0, 1.0)
			if last:
				want_v = minf(want_v, maxf(0.9, dist * 0.8))
			if reverse_move:
				want_v = -want_v
	elif mobile and _turn_goal != null:
		want_yaw = _turn_goal
	if want_yaw != null:
		var diff2 := wrapf(float(want_yaw) - heading, -PI, PI)
		var rate := traits.turn_rate(deg_to_rad(float(def["turn_rate"])) * (0.6 if not engine_ok else 1.0), absf(diff2) > 0.03, delta)
		rate = maxf(rate, 0.05)
		heading = wrapf(heading + clampf(diff2, -rate * delta, rate * delta), -PI, PI)
		if absf(diff2) < 0.02 and _turn_goal != null and path_index >= path.size():
			_turn_goal = null
	# Uphill slows; obstacles and other tanks stop us.
	var fwd := Vector3(-sin(heading), 0.0, -cos(heading))
	var probe: Vector3 = global_position + fwd * signf(want_v) * (float(def["length"]) * 0.5 * SCALE + 1.5)
	if want_v != 0.0:
		if not battle.vgrid.is_walkable_world(probe) and battle.vgrid.is_walkable_world(global_position):
			want_v = 0.0
			stuck_timer += delta
		for o in battle.tanks:
			if o == self:
				continue
			var rel: Vector3 = o.global_position - global_position
			rel.y = 0.0
			if rel.length() < 7.0 and rel.normalized().dot(fwd * signf(want_v)) > 0.5:
				want_v = 0.0
				stuck_timer += delta
				_met_tank = true
	if stuck_timer > 4.0:
		stuck_timer = 0.0
		if _last_goal != null and not manual:
			# Try a little to the side.
			# Nose to nose with another tank, both keep to their own right and pass each other.
			var side := fwd.cross(Vector3.UP) * (8.0 if _met_tank or randf() < 0.5 else -8.0)
			_met_tank = false
			_plan_to(battle.clamp_to_map(global_position + side - fwd * 3.0), false)
			_detour = order_goal != null
	if _detour and path_index >= path.size() and not manual:
		_detour = false  # round the obstacle: on to where we were sent
		if order_goal != null:
			_plan_to(order_goal, false)
	var grade: float = (battle.terrain.h(global_position + fwd * 2.0) - battle.terrain.h(global_position - fwd * 2.0)) / 4.0
	if want_v > 0.0 and grade > 0.05:
		want_v *= clampf(1.0 - grade * 3.0, 0.3, 1.0)
	var acc := (1.3 * traits.pull() if absf(want_v) > absf(speed) else 3.5 * traits.brake()) * SCALE
	if traits.bogged > 0.0:
		want_v = 0.0
	speed = move_toward(speed, want_v, acc * delta)
	if absf(speed) > 0.01:
		var step := fwd * speed * delta
		var np: Vector3 = global_position + step
		if battle.vgrid.is_walkable_world(np) or not battle.vgrid.is_walkable_world(global_position):
			global_position = Vector3(np.x, global_position.y, np.z)
			model.roll_wheels(speed * delta / SCALE)
			_crush_check()
		else:
			# Clipping the corner of something: slide along it. If that is no way out, count as stuck.
			var slid := false
			for part: Vector3 in [Vector3(step.x, 0.0, 0.0), Vector3(0.0, 0.0, step.z)]:
				if part.length() > step.length() * 0.25 and battle.vgrid.is_walkable_world(global_position + part):
					global_position += part
					speed *= 0.97
					model.roll_wheels(speed * delta / SCALE)
					slid = true
					break
			if not slid:
				speed = 0.0
				stuck_timer += delta * 2.0 if not manual else 0.0
	_align(delta)


## Sit on the terrain: pitch and roll from the ground under the four corners.
func _align(delta: float) -> void:
	var L: float = def["length"] * 0.42 * SCALE
	var W: float = def["width"] * 0.42 * SCALE
	var fwd := Vector3(-sin(heading), 0.0, -cos(heading))
	var right := Vector3(cos(heading), 0.0, -sin(heading))
	var p: Vector3 = global_position
	var hf: float = battle.terrain.h(p + fwd * L)
	var hr: float = battle.terrain.h(p - fwd * L)
	var hl: float = battle.terrain.h(p - right * W)
	var hri: float = battle.terrain.h(p + right * W)
	var y := (hf + hr + hl + hri) * 0.25 + 0.05  # the tracks lie on the grass, not in the soil
	var f3 := (fwd * 2.0 * L + Vector3(0.0, hf - hr, 0.0)).normalized()
	var r3 := (right * 2.0 * W + Vector3(0.0, hri - hl, 0.0)).normalized()
	var n := r3.cross(f3).normalized()
	if n.y < 0.0:
		n = -n
	var k := clampf(delta * 8.0, 0.0, 1.0)
	_ground_n = _ground_n.lerp(n, k).normalized()
	_y = lerpf(_y, y, k)
	var fproj := (fwd - _ground_n * fwd.dot(_ground_n)).normalized()
	var back := -fproj
	var x := _ground_n.cross(back).normalized()
	global_transform = Transform3D(Basis(x, _ground_n, back), Vector3(p.x, _y, p.z))


## Enemy soldiers under the tracks are crushed; friends jump aside.
func _crush_check() -> void:
	if absf(speed) < 0.6:
		return
	var inv := global_transform.affine_inverse()
	var hl: float = def["length"] * 0.5 * SCALE + 0.2
	var hw: float = def["width"] * 0.5 * SCALE + 0.15
	if battle.structures != null:
		battle.structures.crush(global_transform, hl, hw)
	# Heavy/medium tracked tanks physically knock down trees in their path!
	var g_cr: Dictionary = def.get("gear", {})
	if not bool(g_cr.get("wheeled", false)) and not bool(g_cr.get("halftrack", false)):
		OrganicTrees.knock_down_trees(global_position + hull_forward() * (hl * 0.65), maxf(2.0, hw * 1.15), hull_forward(), battle)
	if not battle.foxholes.holes.is_empty():
		battle.foxholes.crush(global_transform, hl, hw)
	for s in battle.soldiers:
		if not (s.is_active() or s.is_down()):
			continue
		var lp: Vector3 = inv * s.global_position
		if absf(lp.x) < hw and absf(lp.z) < hl:
			if s.team != team:
				battle.log_event("%s is crushed under %s" % [s.display_name, display_name])
				s.take_blast(500.0, 0.0, global_position, self)
			else:
				s.global_position += global_transform.basis.x * signf(lp.x if lp.x != 0.0 else 1.0) * (hw - absf(lp.x) + 0.5)


# ---------------------------------------------------------------- gunnery

func _aim_and_fire(delta: float) -> void:
	if is_unarmed():
		return
	if is_rocket_artillery() or is_indirect_mortar():
		return
	if is_flamethrower() and def.get("gun", {}).get("caliber", 0) <= 20:
		# Pure flame vehicles (Sd.Kfz. 251/16) fire via _update_flamethrower, not kinetic shells
		return
	_load_gun(delta)
	_aim_ai(delta)


func _load_gun(delta: float) -> void:
	if reload_left > 0.0 and gun_state < 2:
		var rate := 1.0
		if not manned("loader"):
			rate = 0.42  # the gunner loads for himself
		if shock_timer > 0.0:
			rate *= 0.3
		var lc = _crew_at("loader")
		if lc != null and lc["health"] < 50.0:
			rate *= 0.7
		reload_left -= delta * rate
		if reload_left <= 0.0:
			if ammo.get(want_round, 0) > 0:
				loaded = want_round
			else:
				for k in ammo.keys():
					if ammo[k] > 0:
						loaded = k
						break
			if loaded != "":
				ammo[loaded] -= 1
	elif loaded == "" and ammo_total() > 0 and gun_state < 2:
		reload_left = float(def["gun"]["reload"])


func _aim_ai(delta: float) -> void:
	if target != null and (not is_instance_valid(target) or not target.is_active()):
		target = null
	var aim_at = null
	var air_mode: bool = is_spaa() and float(battle.sim_time) < aa_lock_until
	if air_mode:
		target = null
		aim_at = aa_aim_pos
	elif target != null and battle.is_visible_to(team, target):
		aim_at = _lead_point(target)
	var traverse := maxf(deg_to_rad(145.0), deg_to_rad(float(def["traverse"])) * 2.5) if air_mode else deg_to_rad(float(def["traverse"]))
	if not gun_manned():
		traverse *= 0.0
	if turret_jammed:
		traverse = 0.0
	if aim_at != null:
		var local: Vector3 = global_transform.affine_inverse() * aim_at
		var piv := _gun_pivot_local()
		var rel := local - piv
		var want_yaw := atan2(-rel.x, -rel.z)
		var horiz := Vector2(rel.x, rel.z).length()
		var max_elev := deg_to_rad(75.0) if is_spaa() else deg_to_rad(20.0)
		var want_pitch := clampf(atan2(rel.y, horiz), deg_to_rad(-8.0), max_elev)
		var dy := wrapf(want_yaw - turret_yaw, -PI, PI)
		turret_yaw = wrapf(turret_yaw + clampf(dy, -traverse * delta, traverse * delta), -PI, PI)
		var need_hull_turn := turret_jammed
		if is_casemate():
			var arc := deg_to_rad(float(def.get("gun_arc_deg", 12.0)))
			turret_yaw = clampf(turret_yaw, -arc, arc)
			if absf(want_yaw) > arc * 0.85:
				need_hull_turn = true
		var pitch_rate := deg_to_rad(125.0) if air_mode else (deg_to_rad(42.0) if is_spaa() else deg_to_rad(8.0))
		gun_pitch = move_toward(gun_pitch, want_pitch, pitch_rate * delta)
		if model != null:
			model.set_aim(turret_yaw, gun_pitch)
		if air_mode:
			return
		if need_hull_turn and absf(dy) > 0.05 and can_move() and not is_moving():
			_turn_toward(heading + want_yaw, delta)
		aim_time -= delta
		if OS.get_cmdline_user_args().has("--debug-tanks") and Engine.get_physics_frames() % 30 == 0:
			print("[tank] %s t=%.0f tgt=%s d=%.0f yawerr=%.3f pitcherr=%.3f aim_time=%.1f loaded=%s reload=%.1f speed=%.1f halt=%.1f gunner=%s" % [display_name, battle.sim_time, target.display_name, global_position.distance_to(target.global_position), wrapf(want_yaw - turret_yaw, -PI, PI), want_pitch - gun_pitch, aim_time, loaded, reload_left, speed, halt_timer, manned("commander")])
		var on_target := absf(wrapf(want_yaw - turret_yaw, -PI, PI)) < (0.045 if is_spaa() else 0.012) and absf(want_pitch - gun_pitch) < (0.045 if is_spaa() else 0.01)
		var main_gun_job: bool = target.has_method("is_tank") or is_spaa() or float(def.get("gun", {}).get("caliber", 50)) <= 20.0 or (loaded == "HE" and global_position.distance_to(target.global_position) > 60.0)
		if target.has_method("is_tank"):
			blocked_time = 0.0 if clear_shot else blocked_time + delta
		if on_target and main_gun_job and (clear_shot or not target.has_method("is_tank")) and aim_time <= 0.0 and loaded != "" and gun_state < 2 and gun_manned() and roe_allows_fire(target):
			if is_moving():
				halt_timer = 3.0  # short halt to fire
			elif absf(speed) < 0.3:
				_fire_main(aim_at)
	else:
		# Nothing to shoot: turret back to the front, slowly.
		turret_yaw = move_toward(turret_yaw, 0.0, traverse * 0.4 * delta)
		gun_pitch = move_toward(gun_pitch, 0.0, deg_to_rad(4.0) * delta)
		if model != null:
			model.set_aim(turret_yaw, gun_pitch)


## Where to point the gun: the target's centre, plus lead for movement and
## the gunner's estimate of the drop at his estimate of the range.
func _lead_point(e) -> Vector3:
	var p: Vector3 = e.aim_point() if e.has_method("is_tank") else e.global_position + Vector3(0.0, 0.4 if loaded == "HE" else 0.9, 0.0)
	if e.has_method("is_tank"):
		p = _tank_aim(e)
	var d := muzzle_position().distance_to(p)
	var v := _round_velocity(loaded if loaded != "" else want_round)
	var t := d / v
	if e.has_method("is_tank") and e.is_moving():
		var lead: Vector3 = e.hull_forward() * e.speed * t * randf_range(0.6, 1.2)
		p += lead
	var est := d * (1.0 + range_error)
	var te := est / v
	p.y += 0.5 * GRAVITY * te * te
	return p


## Pick a part of the enemy tank the gun can actually see: hull (or the tracks,
## if the gun cannot get through), else the turret when the hull is hidden by the ground.
func _tank_aim(e) -> Vector3:
	var cands: Array = []
	if not _can_penetrate(e, global_position.distance_to(e.global_position)):
		cands.append(_track_aim(e))
	cands.append(e.aim_point())
	var tp: Array = e.def["turret"]["pos"]
	var ts: Array = e.def["turret"]["size"]
	cands.append(e.global_transform * (Vector3(tp[0], float(tp[1]) + float(ts[1]) * 0.45, tp[2]) * SCALE))
	# Hull down: only the top of the turret shows over the crest.
	cands.append(e.global_transform * (Vector3(tp[0], float(tp[1]) + float(ts[1]) * 0.8, tp[2]) * SCALE))
	var from := muzzle_position()
	for c in cands:
		if _clear_to(from, c, e):
			clear_shot = true
			return c
	clear_shot = false
	if OS.get_cmdline_user_args().has("--debug-clear") and Engine.get_physics_frames() % 60 == 0:
		var q := PhysicsRayQueryParameters3D.create(from, cands[cands.size() - 1], MASK_WORLD | MASK_VEHICLE, [get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		print("[clear] %s -> %s from=%s to=%s hit=%s at=%s me=%s" % [display_name, e.display_name, from.snapped(Vector3.ONE * 0.1), (cands[cands.size() - 1] as Vector3).snapped(Vector3.ONE * 0.1), hit.get("collider"), (hit.get("position", Vector3.ZERO) as Vector3).snapped(Vector3.ONE * 0.1), global_position.snapped(Vector3.ONE * 0.1)])
	return cands[cands.size() - 1]


func _clear_to(from: Vector3, to: Vector3, e) -> bool:
	var ex: Array[RID] = [get_rid()]
	var q := PhysicsRayQueryParameters3D.create(from, to, MASK_WORLD | MASK_VEHICLE, ex)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or hit["collider"] == e


func _track_aim(e) -> Vector3:
	var L: float = e.def["length"]
	var W: float = e.def["width"]
	var tt: float = e.def["track_top"]
	var best: Vector3 = e.aim_point()
	var best_d := INF
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var lp := Vector3(sx * (W * 0.5 - 0.22), tt * 0.5, sz * L * 0.5)
			var gp: Vector3 = e.global_transform * (lp * SCALE)
			var d: float = gp.distance_to(global_position)
			if d < best_d:
				best_d = d
				best = gp
	return best


func _round_velocity(r: String) -> float:
	var am: Dictionary = def["gun"]["ammo"]
	if am.has(r):
		return float(am[r]["velocity"])
	return 700.0


func _fire_main(aim_at: Vector3) -> void:
	# Ensure the 3D turret & gun barrel transform match exact physics turret_yaw/gun_pitch BEFORE sampling muzzle
	if model != null:
		model.snap_sync()
		model.set_aim(turret_yaw, gun_pitch)
	var muzzle := muzzle_position()
	var barrel_dir := gun_direction()
	var aim_dir := (aim_at - muzzle).normalized()
	# Keep shot locked to the visual turret/barrel axis (never fire sideways out of a turning turret)
	var dir := barrel_dir if barrel_dir.dot(aim_dir) < 0.992 else aim_dir
	# Dispersion in mrad: the gun itself, the gunner, his state and the sight.
	var sigma: float = float(def["gun"]["dispersion"]) + 0.3 + (1.0 - experience) * 1.2
	var g = _crew_at("commander")
	if g != null and g["health"] < 50.0:
		sigma *= 1.5
	if vision_damage.get("gunsight", 0) >= 1:
		sigma *= 1.5 + vision_damage["gunsight"] * 0.5
	if gun_state == 1:
		sigma *= 1.6
	if target != null and target.is_moving():
		sigma *= 1.6
	if manual:
		# The player lays the gun himself; no stabiliser: firing on the move is a gamble.
		sigma *= 0.8
		if is_moving():
			sigma *= 3.0 + absf(speed) / SCALE * 0.5
	sigma *= traits.sigma(target)
	if manual or (target != null and target.has_method("is_tank")):
		sigma *= SCALE  # the target is a model to scale: the spread that a real gun has against a real tank
	var yaw := randfn(0.0, sigma) * 0.001
	var pitch := randfn(0.0, sigma) * 0.001
	dir = dir.rotated(Vector3.UP, yaw)
	var right := dir.cross(Vector3.UP)
	if right.length() > 0.01:
		dir = dir.rotated(right.normalized(), pitch)
	var am: Dictionary = def["gun"]["ammo"][loaded]
	var loaded_dbg := loaded
	var s = Shell.new()
	battle.world_root.add_child(s)
	s.setup(battle, self, muzzle, dir * float(am["velocity"]), loaded, am, float(def["gun"]["caliber"]))
	if OS.get_cmdline_user_args().has("--debug-shots") and target != null and target.has_method("is_tank"):
		var me := display_name
		var tn: String = target.display_name
		var dist := global_position.distance_to(target.global_position)
		var tmov: bool = target.is_moving()
		var mymov := is_moving()
		var tgt_node = target
		var aim_rel: Vector3 = target.global_transform.affine_inverse() * aim_at
		s.on_result = func(r):
			var imp: Vector3 = s.global_position
			var irel: Vector3 = tgt_node.global_transform.affine_inverse() * imp if is_instance_valid(tgt_node) else Vector3.ZERO
			print("[shot] %s -> %s d=%.0f %s target_moving=%s me_moving=%s => %s aim_local=%s impact_local=%s" % [me, tn, dist, loaded_dbg, tmov, mymov, r.get("result", "?"), aim_rel.snapped(Vector3(0.1,0.1,0.1)), irel.snapped(Vector3(0.1,0.1,0.1))])
	if manual and OS.get_cmdline_user_args().has("--debug-shots"):
		var aim_dbg = manual_aim
		var mz := muzzle
		s.on_result = func(r):
			print("[manual shot] from=%s aim=%s => %s at %s" % [mz.snapped(Vector3.ONE * 0.1), (aim_dbg as Vector3).snapped(Vector3.ONE * 0.1) if aim_dbg != null else "-", r.get("result", "?"), s.global_position.snapped(Vector3.ONE * 0.1)])
	battle.on_tank_fired(self, muzzle, barrel_dir)
	var multi_b: int = int(def.get("multi_barrel", 1))
	if multi_b >= 2 and battle.fx != null and model != null and model.has_method("muzzle_world_positions"):
		var bpos: Array[Vector3] = model.muzzle_world_positions()
		for bi in range(1, mini(multi_b, bpos.size())):
			var tip_b: Vector3 = bpos[bi]
			battle.fx.tracer(tip_b, aim_at + Vector3(randf_range(-1.2, 1.2), randf_range(-0.5, 0.7), randf_range(-1.2, 1.2)))
			battle.fx.muzzle_flash(tip_b, barrel_dir, model.muzzle_socket_at(bi))
	if model != null and model.has_method("kick_recoil"):
		model.kick_recoil(clampf(float(def["gun"]["caliber"]) / 260.0, 0.14, 0.36))
	if model != null:
		traits.recoil()
	loaded = ""
	reload_left = float(def["gun"]["reload"])
	if def["gun"].has("clip"):
		# Autocannon: a magazine of rounds at the cyclic rate, then a magazine change.
		clip_left -= 1
		if clip_left <= 0:
			clip_left = int(def["gun"]["clip"])
			reload_left = float(def["gun"]["clip_reload"])
	last_fired_time = battle.sim_time
	shots_at_target += 1
	# Watching the fall of shot: the next estimate is better.
	range_error *= randf_range(0.2, 0.5)
	if target != null and target.has_method("is_tank"):
		want_round = "AP"


## Coax MG (follows the turret & gun elevation) and hull MG (fixed front glacis ball-mount,
## ±18° horizontal / ±15° vertical arc) against infantry.
func _machine_guns(delta: float) -> void:
	if is_unarmed():
		return
	coax_cool -= delta
	hull_cool -= delta
	if model != null and not model.turret_off:
		model.set_aim(turret_yaw, gun_pitch)
	if not coax_def.is_empty() and gun_manned() and not (model != null and model.turret_off) and coax_ammo > 0 and coax_cool <= 0.0:
		if manual and manual_coax_fire:
			var coax_pos_m: Vector3 = model.coax_world_position() if (model != null and model.has_method("coax_world_position") and model.is_inside_tree()) else muzzle_position()
			var gdir_m := gun_direction()
			last_mg_socket = model.coax_socket if model != null else null
			_fire_mg_point(coax_def, coax_pos_m, coax_pos_m + gdir_m * float(coax_def["range"]))
			coax_ammo -= 1
			coax_cool = float(coax_def["interval"])
		elif mg_target != null and is_instance_valid(mg_target) and mg_target.is_active() \
				and battle.is_visible_to(team, mg_target) and roe_allows_fire(mg_target):
			var coax_pos: Vector3 = model.coax_world_position() if (model != null and model.has_method("coax_world_position") and model.is_inside_tree()) else muzzle_position()
			var to: Vector3 = mg_target.aim_point() - coax_pos
			var d := to.length()
			var tf_h := turret_forward()
			tf_h.y = 0.0
			var to_h := Vector3(to.x, 0.0, to.z)
			var gdir := gun_direction()
			# Coaxial MG is rigidly mounted alongside the main cannon: require tight horizontal & barrel alignment + clear LOS
			if d > 0.5 and d < float(coax_def["range"]) \
					and tf_h.length_squared() > 0.01 and to_h.length_squared() > 0.01 \
					and tf_h.normalized().dot(to_h.normalized()) > 0.996 \
					and gdir.dot(to / d) > 0.985 \
					and battle.has_los(coax_pos, mg_target.aim_point(), [get_rid()]):
				last_mg_socket = model.coax_socket if model != null else null
				_fire_mg(coax_def, coax_pos, mg_target)
				coax_ammo -= 1
				coax_burst -= 1
				if coax_burst <= 0:
					coax_burst = int(coax_def["burst"])
					coax_cool = float(coax_def["burst_pause"]) * randf_range(0.8, 1.5)
				else:
					coax_cool = float(coax_def["interval"])
	if hull_def.is_empty() or not manned("radio") or hull_ammo <= 0 or hull_cool > 0.0 or not roe_allows_fire(hull_target):
		return
	var hull_pos := _hull_mg_pos()
	# Validate existing hull_target on EVERY shot (arc, elevation, range & LOS) so the bow MG
	# never fires sideways or backwards through the hull when the tank turns or targets flank.
	if hull_target != null:
		if not is_instance_valid(hull_target) or not hull_target.is_active() \
				or not battle.is_visible_to(team, hull_target) \
				or not _in_hull_mg_arc(hull_pos, hull_target.aim_point()):
			hull_target = null
	if hull_target == null:
		var best_d := float(hull_def["range"])
		for e in battle.visible_enemies(team):
			var d2: float = hull_pos.distance_to(e.aim_point())
			if d2 < best_d and _in_hull_mg_arc(hull_pos, e.aim_point()):
				best_d = d2
				hull_target = e
		if hull_target == null:
			hull_cool = 0.5
			return
	last_mg_socket = model.hull_mg_socket if model != null else null
	_fire_mg(hull_def, hull_pos, hull_target)
	hull_ammo -= 1
	hull_burst -= 1
	if hull_burst <= 0:
		hull_burst = int(hull_def["burst"])
		hull_cool = float(hull_def["burst_pause"]) * randf_range(0.8, 1.6)
	else:
		hull_cool = float(hull_def["interval"])


func _in_hull_mg_arc(hull_pos: Vector3, aim_pt: Vector3) -> bool:
	var to := aim_pt - hull_pos
	var d := to.length()
	if d < 1.5 or d > float(hull_def["range"]):
		return false
	var hf: Vector3 = model.hull_mg_world_direction() if (model != null and model.has_method("hull_mg_world_direction") and model.is_inside_tree()) else hull_forward()
	var hf_h := Vector3(hf.x, 0.0, hf.z)
	var to_h := Vector3(to.x, 0.0, to.z)
	if hf_h.length_squared() < 0.01 or to_h.length_squared() < 0.01:
		return false
	# Realistic WWII ball-mount cone: ±18° horizontal (cos 18° ≈ 0.951) and ±15° vertical
	if hf_h.normalized().dot(to_h.normalized()) < 0.95:
		return false
	if absf(to.y) / maxf(to_h.length(), 0.01) > 0.27:
		return false
	return battle.has_los(hull_pos, aim_pt, [get_rid()])


# ---------------------------------------------------------------- Wave 4 special vehicle weapons

## Vehicular Flamethrower (Sd.Kfz. 251/16 Flammpanzerwagen & OT-34 ATO-41):
## Streams a tight collimated roaring jet of liquid fire starting 0.000m flush at the steel nozzle(s)!
func _update_flamethrower(delta: float) -> void:
	_flame_active = false
	if not is_flamethrower() or state != "active" or flame_fuel <= 0 or gun_state >= 2 or not gun_manned():
		return
	var fdef: Dictionary = def["flamethrower"]
	var rng: float = minf(float(fdef.get("range", 32.0)), 32.0)
	var arc_rad := deg_to_rad(float(fdef.get("arc_deg", 14.0)))
	var dual: bool = bool(fdef.get("dual", false))
	var los_orig := global_position + Vector3(0.0, 1.35, 0.0)
	# Pick closest enemy with STRICT direct unobstructed LOS (NEVER shoot flame through houses or walls!)
	var pick = null
	var best_d := rng
	for e in battle.soldiers:
		if not is_instance_valid(e) or not e.is_active() or e.team == team or not roe_allows_fire(e):
			continue
		var d: float = global_position.distance_to(e.global_position)
		if d < best_d:
			var loc: Vector3 = global_transform.affine_inverse() * e.global_position
			var wy := atan2(-loc.x, -loc.z)
			if absf(wy) <= maxf(arc_rad, deg_to_rad(38.0)) or arc_rad >= PI * 0.95:
				if battle.has_los(los_orig, e.aim_point(), [get_rid()]):
					best_d = d
					pick = e
	if pick == null and battle.get("field_guns") != null:
		for fg in battle.field_guns:
			if is_instance_valid(fg) and fg.is_active() and fg.team != team and roe_allows_fire(fg):
				var d: float = global_position.distance_to(fg.global_position)
				if d < best_d and battle.has_los(los_orig, fg.aim_point(), [get_rid()]):
					best_d = d
					pick = fg
	if pick == null:
		return
	var aim_pt: Vector3 = pick.global_position + Vector3(0.0, 0.55, 0.0)
	var loc_t: Vector3 = global_transform.affine_inverse() * aim_pt
	var wy_t := atan2(-loc_t.x, -loc_t.z)
	if dual and model != null:
		var tr_rad := deg_to_rad(float(def.get("traverse", 48.0)))
		turret_yaw = wrapf(turret_yaw + clampf(wrapf(wy_t - turret_yaw, -PI, PI), -tr_rad * delta, tr_rad * delta), -PI, PI)
		model.snap_sync()
		model.set_aim(turret_yaw, 0.0)
		if absf(wrapf(wy_t - turret_yaw, -PI, PI)) > deg_to_rad(14.0):
			return
	else:
		# Fixed hull ATO-41 (OT-34): smoothly pivot hull toward target before firing so flame NEVER bends sideways!
		if absf(wy_t) > arc_rad:
			if can_move() and not is_moving():
				_turn_toward(heading + wy_t, delta)
			return
		if model != null:
			model.snap_sync()
	var nozzles: Array[Vector3] = model.flame_world_positions() if (model != null and model.has_method("flame_world_positions")) else [muzzle_position()]
	if nozzles.is_empty():
		return
	# Verify clear LOS from the actual steel nozzle itself so flame never clips through corners
	if not battle.has_los(nozzles[0], aim_pt, [get_rid()]):
		return
	_flame_active = true
	_flame_t -= delta
	_flame_sfx_t -= delta
	if _flame_sfx_t <= 0.0:
		_flame_sfx_t = 0.55
		if battle.sound != null:
			battle.sound.play("explosion", nozzles[0].lerp(aim_pt, 0.35), -8.0)
	if _flame_t > 0.0:
		return
	_flame_t = 0.065
	flame_fuel = maxi(0, flame_fuel - 2)
	# Seamless single continuous raymarched volumetric JET from 0.000m flush at brass nozzle to target (ZERO seams, ZERO polka-dots, only 3 slots/nozzle!)
	var stream_scale := 0.74 if dual else 1.0
	if battle.vfx != null:
		for nz in nozzles:
			var to_t := aim_pt - nz
			var dist_f := clampf(to_t.length(), 2.5, 28.0)
			var dir_f := to_t / maxf(0.01, to_t.length())
			battle.vfx.flash(nz + dir_f * 0.35, Color(1.0, 0.70, 0.24), 3.2, 10.0, 0.12)
			# 1. Full-length seamless roaring outer liquid-fire jet from nozzle tip all the way into target
			battle.vfx.cloud(VfxManager.JET, nz, Vector3(1.75 * stream_scale, dist_f * 1.04, 1.75 * stream_scale), {
				"col": Color(1.0, 0.52, 0.10), "life": 0.14, "dir": dir_f,
				"vel": dir_f * 1.6 + Vector3(0.0, 0.25, 0.0),
				"dense": 4.2, "fire": 1.80, "boil": 6.5, "grow": 1.08, "grain": 0.42, "instant": true,
			})
			# 2. High-pressure white-gold ignition core rooted 0.000m inside nozzle throat
			battle.vfx.cloud(VfxManager.JET, nz, Vector3(0.84 * stream_scale, dist_f * 0.46, 0.84 * stream_scale), {
				"col": Color(1.0, 0.94, 0.58), "life": 0.12, "dir": dir_f,
				"vel": dir_f * 2.2,
				"dense": 4.6, "fire": 2.25, "boil": 9.0, "grow": 1.06, "grain": 0.55, "instant": true,
			})
			# 3. Fiery rolling splash blossom right at target impact + light translucent warm-grey rising haze
			battle.vfx.cloud(VfxManager.PUFF, aim_pt + Vector3(0.0, 0.35, 0.0), Vector3.ONE * (1.95 * stream_scale), {
				"col": Color(1.0, 0.46, 0.09), "life": 0.18, "vel": Vector3(0.0, 0.85, 0.0),
				"dense": 3.5, "fire": 1.50, "boil": 4.5, "grow": 1.32, "instant": true,
			})
			if randf() < 0.28:
				battle.vfx.cloud(VfxManager.PUFF, aim_pt + Vector3(0.0, 0.95, 0.0), Vector3.ONE * (1.35 * stream_scale), {
					"col": Color(0.56, 0.53, 0.49), "life": 0.75, "vel": Vector3(0.0, 1.5, 0.0),
					"dense": 0.62, "fire": 0.08, "grow": 1.5, "wind": 0.35,
				})
	# Apply lethal AoE fire & extreme suppression at target impact zone!
	var burn_r: float = float(fdef.get("burn_r", 4.5))
	# Ignite nearby wooden/thatch buildings when flamethrower stream hits them!
	if battle.structures != null and battle.structures.has_method("ignite_near"):
		battle.structures.ignite_near(aim_pt, burn_r + 3.0, true)
	var dmg: float = float(fdef.get("dps", 125.0)) * 0.08
	var sup: float = float(fdef.get("suppress", 90.0)) * 0.10
	for e in battle.soldiers:
		if not is_instance_valid(e) or not e.is_active() or e.team == team:
			continue
		if e.global_position.distance_to(aim_pt) <= burn_r:
			e.add_suppression(sup, global_position)
			e.take_blast(dmg, 0.0, aim_pt, self)
			if battle.vfx != null and battle.vfx.has_method("man_alight"):
				battle.vfx.man_alight(e, 3.0)
	if battle.get("field_guns") != null:
		for fg in battle.field_guns:
			if is_instance_valid(fg) and fg.is_active() and fg.team != team and fg.global_position.distance_to(aim_pt) <= burn_r + 1.5:
				fg.take_blast(aim_pt, dmg * 1.4, burn_r, team)
	for tk in battle.active_tanks(1 - team):
		if is_instance_valid(tk) and tk.global_position.distance_to(aim_pt) <= burn_r + 1.5:
			if float(tk.def.get("armor", {}).get("hull", {}).get("front", [40])[0]) <= 20.0:
				tk.on_fire = true
				tk.fire_left = maxf(tk.fire_left, 8.0)


## Field Rocket Launcher Vehicle (BM-13N Katyusha / Panzerwerfer 42):
## Elevates physical launch rails/tubes and fires screaming parabolic rockets strictly from each rail/tube slot + rear backblast!
func _update_rocket_artillery(delta: float) -> void:
	if not is_rocket_artillery() or state != "active" or gun_state >= 2 or not gun_manned():
		return
	if barrage_salvo_cd > 0.0 and traits.may_reload_rack():
		barrage_salvo_cd = maxf(0.0, barrage_salvo_cd - delta)
	var rdef: Dictionary = def["rocket_artillery"]
	var is_katy := str(def.get("model", "")) in ["bm13_katyusha", "bm13_zis6"]
	var rest_pitch := 0.0 if is_katy else deg_to_rad(10.0)
	var fire_pitch := deg_to_rad(10.0) if is_katy else deg_to_rad(26.0)
	# Auto-acquire spotted enemy cluster if FIRE FREE, idle, stationary & rack loaded
	if barrage_goal == null and barrage_left <= 0 and barrage_salvo_cd <= 0.0 and roe == 0 and absf(speed) < 0.4:
		var avail: int = int(ammo.get("HE", 0)) + (1 if loaded == "HE" else 0)
		if avail >= 4:
			var min_r: float = float(rdef.get("min_range", 50.0))
			var max_r: float = float(rdef.get("max_range", 390.0))
			var best_e = null
			var best_cnt := 0
			for e in battle.visible_enemies(team):
				if not is_instance_valid(e) or not e.is_active():
					continue
				var d: float = global_position.distance_to(e.global_position)
				if d < min_r or d > max_r:
					continue
				var cnt := 1
				for o in battle.visible_enemies(team):
					if o != e and is_instance_valid(o) and o.global_position.distance_to(e.global_position) < 22.0:
						cnt += 1
				if cnt > best_cnt:
					best_cnt = cnt
					best_e = e
			if best_e != null:
				barrage_goal = battle.terrain.on_ground(best_e.global_position)
				barrage_left = mini(int(rdef.get("salvo", 10)), avail)
				barrage_cd = 0.6
	if barrage_goal != null and barrage_left <= 0 and barrage_salvo_cd <= 0.0:  # asked for while the rack was being filled
		barrage_left = mini(int(rdef.get("salvo", 12)), int(ammo.get("HE", 0)) + (1 if loaded == "HE" else 0))
		barrage_cd = 0.25
		if barrage_left <= 0:
			barrage_goal = null
	if barrage_goal == null or barrage_left <= 0:
		if model != null:
			gun_pitch = move_toward(gun_pitch, rest_pitch, deg_to_rad(16.0) * delta)
			model.set_aim(turret_yaw, gun_pitch)
		return
	var g: Vector3 = barrage_goal
	var loc: Vector3 = global_transform.affine_inverse() * g
	var want_yaw := atan2(-loc.x, -loc.z)
	var traverse := deg_to_rad(float(def.get("traverse", 20.0)))
	if is_casemate():
		var arc := deg_to_rad(float(def.get("gun_arc_deg", 18.0)))
		turret_yaw = clampf(turret_yaw + clampf(want_yaw - turret_yaw, -traverse * delta, traverse * delta), -arc, arc)
		if absf(want_yaw) > arc * 0.9 and can_move():
			_turn_toward(heading + want_yaw, delta)
	else:
		var dy := wrapf(want_yaw - turret_yaw, -PI, PI)
		turret_yaw = wrapf(turret_yaw + clampf(dy, -traverse * delta, traverse * delta), -PI, PI)
	gun_pitch = move_toward(gun_pitch, fire_pitch, deg_to_rad(32.0) * delta)
	if model != null:
		model.snap_sync()
		model.set_aim(turret_yaw, gun_pitch)
	if absf(wrapf(want_yaw - turret_yaw, -PI, PI)) > 0.24 or absf(gun_pitch - fire_pitch) > 0.14:
		return
	barrage_cd -= delta
	if barrage_cd > 0.0:
		return
	barrage_cd = float(rdef.get("interval", 0.30))
	barrage_left -= 1
	if int(ammo.get("HE", 0)) > 0:
		ammo["HE"] = int(ammo["HE"]) - 1
	elif loaded == "HE":
		loaded = ""
	var sp: float = float(rdef.get("spread", 28.0))
	var ang := randf() * TAU
	var rr := sqrt(randf()) * sp
	var imp: Vector3 = battle.terrain.on_ground(battle.clamp_to_map(g + Vector3(cos(ang) * rr, 0.0, sin(ang) * rr)))
	var slots: Array[Vector3] = model.muzzle_world_positions() if (model != null and model.has_method("muzzle_world_positions")) else [muzzle_position()]
	var slot_i := posmod(_rocket_slot_idx, maxi(1, slots.size()))
	_rocket_slot_idx += 1
	var mz: Vector3 = slots[slot_i]
	var bb: Vector3 = model.backblast_world_position(slot_i) if (model != null and model.has_method("backblast_world_position")) else (mz - gun_direction() * 1.6)
	var ldir: Vector3 = gun_direction()
	# Authentic Katyusha / Nebelwerfer rear backblast plume out the tail of the rail/tube + crisp front ignition flash!
	if battle.vfx != null:
		var fl_arr: Array = rdef.get("rocket", {}).get("flame", [1.0, 0.50, 0.12])
		var fcol := Color(float(fl_arr[0]), float(fl_arr[1]), float(fl_arr[2]))
		battle.vfx.flash(mz, fcol, 3.8, 12.0, 0.14)
		battle.vfx.cloud(VfxManager.JET, bb, Vector3(0.95, 2.85, 0.95), {
			"col": Color(1.0, 0.74, 0.34), "life": 0.46, "dir": -ldir, "vel": -ldir * 3.4,
			"dense": 3.8, "fire": 1.75, "grow": 1.55, "instant": true,
		})
		battle.vfx.cloud(VfxManager.PUFF, bb - ldir * 0.55, Vector3.ONE * 1.55, {
			"col": Color(0.78, 0.75, 0.70), "life": 2.10, "vel": -ldir * 2.4 + Vector3(0.0, 0.85, 0.0),
			"dense": 2.2, "fire": 0.16, "grow": 2.1, "wind": 0.35, "instant": true,
		})
	if battle.support != null and battle.support.has_method("spawn_ballistic_rocket"):
		battle.support.spawn_ballistic_rocket(mz, imp, rdef, team, 88.0, 34.0, ldir)
	last_fired_time = battle.sim_time
	if barrage_left <= 0:
		barrage_goal = null
		barrage_salvo_cd = float(rdef.get("reload_salvo", 42.0))
		traits.after_salvo()


## Self-Propelled Indirect Mortar (Sd.Kfz. 251/2 Granatwerfer 81mm):
## Rotates mount toward target and lobs high-arc mortar bombs strictly out of the GrW 34 tube mouth!
func _update_indirect_mortar(delta: float) -> void:
	if not is_indirect_mortar() or state != "active" or gun_state >= 2 or not gun_manned():
		return
	var mdef: Dictionary = def["indirect_mortar"]
	if barrage_cd > 0.0:
		barrage_cd = maxf(0.0, barrage_cd - delta)
	var avail: int = int(ammo.get("HE", 0)) + (1 if loaded == "HE" else 0)
	if avail <= 0:
		barrage_goal = null
		return
	var tgt_p = barrage_goal
	var min_r: float = float(mdef.get("min_range", 32.0))
	var max_r: float = float(mdef.get("max_range", 310.0))
	if tgt_p == null and roe == 0 and absf(speed) < 0.4:
		var best_d := max_r
		for e in battle.visible_enemies(team):
			if not is_instance_valid(e) or not e.is_active():
				continue
			var d: float = global_position.distance_to(e.global_position)
			if d >= min_r and d < best_d:
				best_d = d
				tgt_p = battle.terrain.on_ground(e.global_position)
	if tgt_p == null:
		return
	var g: Vector3 = tgt_p
	var dist := global_position.distance_to(g)
	if dist < min_r or dist > max_r:
		return
	var loc_m: Vector3 = global_transform.affine_inverse() * g
	var want_yaw := atan2(-loc_m.x, -loc_m.z)
	var arc := deg_to_rad(float(def.get("gun_arc_deg", 24.0)))
	var trav := deg_to_rad(float(def.get("traverse", 30.0)))
	turret_yaw = clampf(turret_yaw + clampf(want_yaw - turret_yaw, -trav * delta, trav * delta), -arc, arc)
	if absf(want_yaw) > arc * 0.9 and can_move() and not is_moving():
		_turn_toward(heading + want_yaw, delta)
	if model != null:
		model.snap_sync()
		model.set_aim(turret_yaw, 0.0)
	if absf(wrapf(want_yaw - turret_yaw, -PI, PI)) > 0.35:
		return
	if barrage_cd > 0.0:
		return
	barrage_cd = float(mdef.get("reload", 4.2))
	if int(ammo.get("HE", 0)) > 0:
		ammo["HE"] = int(ammo["HE"]) - 1
	elif loaded == "HE":
		loaded = ""
	var sp: float = float(mdef.get("spread", 11.5))
	var ang := randf() * TAU
	var rr := sqrt(randf()) * sp
	var imp: Vector3 = battle.terrain.on_ground(battle.clamp_to_map(g + Vector3(cos(ang) * rr, 0.0, sin(ang) * rr)))
	var mz := muzzle_position()
	if battle.support != null and battle.support.has_method("spawn_ballistic_mortar"):
		battle.support.spawn_ballistic_mortar(mz, imp, mdef, team, 58.0, 48.0)
	last_fired_time = battle.sim_time


func _hull_mg_pos() -> Vector3:
	if model != null and model.has_method("hull_mg_world_position") and model.is_inside_tree():
		return model.hull_mg_world_position()
	var L: float = def["length"]
	var hh: float = def["hull_height"]
	var rx := -0.48
	for c in def.get("crew", []):
		if str(c.get("station", "")) == "radio":
			rx = float(c["pos"][0])
			break
	return global_transform * (Vector3(rx, hh - 0.28, -L * 0.42) * SCALE)


func _fire_mg(w: Dictionary, origin: Vector3, e) -> void:
	_fire_mg_point(w, origin, e.aim_point())


func _fire_mg_point(w: Dictionary, origin: Vector3, aim_pt: Vector3) -> void:
	weapon = w
	var spread: float = float(w["spread"]) * (1.3 - experience * 0.5)
	if is_moving():
		spread *= 2.2
	if buttoned and not manual:
		spread *= 2.0  # aiming through a slit or the MG's own small sight
	elif manual:
		spread *= 0.85
	battle.fire_shot(self, origin, aim_pt, spread)
	last_fired_time = battle.sim_time


func vet_level() -> int:
	if kills >= 7:
		return 3
	if kills >= 4:
		return 2
	if kills >= 2:
		return 1
	return 0


func on_kill() -> void:
	var prev_v := vet_level()
	kills += 1
	var new_v := vet_level()
	if new_v > prev_v:
		experience = minf(1.0, experience + 0.14)
		nerve = minf(100.0, nerve + 15.0)
		var titles := ["", "★ VETERAN CREW", "★★ TANK ACE", "★★★ PANZER ACE" if team == 0 else "★★★ GUARD ACE"]
		battle.log_event("%s promoted to %s (%d kills)" % [display_name, titles[new_v], kills])
		_callout(global_position + Vector3(0, 3.6, 0), titles[new_v], Color(0.96, 0.80, 0.30), 1.10)


# ---------------------------------------------------------------- damage

## Collision point -> which plate was hit, how thick and how steep along the shell's path.
func hit_info(point: Vector3, normal: Vector3, dir: Vector3) -> Dictionary:
	var inv := global_transform.affine_inverse()
	var lp: Vector3 = inv * point / SCALE  # plates, crew and modules are given in real metres
	var hh: float = def["hull_height"]
	var part := "turret" if lp.y > hh + 0.02 else "hull"
	var frame: Basis = global_transform.basis
	if part == "turret":
		frame = frame * Basis(Vector3.UP, turret_yaw)
	var fi := frame.inverse()
	var ln: Vector3 = (fi * normal).normalized()
	var ld: Vector3 = (fi * dir).normalized()
	var facet := "side"
	if ln.y > 0.7:
		facet = "top"
	elif ln.y < -0.7:
		facet = "bottom"
	elif absf(ln.z) >= absf(ln.x):
		facet = "front" if ln.z < 0.0 else "rear"
	var plate: Array = def["armor"][part][facet]
	var t := float(plate[0])
	var s := deg_to_rad(float(plate[1]))
	var n_eff := Vector3.UP
	match facet:
		"front":
			n_eff = Vector3(0.0, sin(s), -cos(s))
		"rear":
			n_eff = Vector3(0.0, sin(s), cos(s))
		"side":
			n_eff = Vector3(signf(ln.x) * cos(s), sin(s), 0.0)
		"bottom":
			n_eff = Vector3.DOWN
	var cos_t := clampf(-ld.dot(n_eff), 0.0, 1.0)
	# Track zone: low on the side, or the corners of the nose and tail.
	var W: float = def["width"]
	var track := false
	if part == "hull" and lp.y < float(def["track_top"]) + 0.1:
		if facet == "side" or absf(lp.x) > W * 0.5 - 0.45:
			track = true
	# Mantlet: the centre of the turret front.
	var tlp := _turret_pivot_local()
	var mantlet := part == "turret" and facet == "front" and absf((Basis(Vector3.UP, -turret_yaw) * (lp - tlp)).x) < 0.3
	return {"local": lp, "dir": (inv.basis * dir).normalized(), "part": part, "facet": facet,
		"thick": t, "cos": cos_t, "angle": rad_to_deg(acos(cos_t)), "track": track, "mantlet": mantlet,
		"side": 0 if lp.x < 0.0 else 1}


## A shell hit. Returns a dictionary: result = ricochet / nonpen / pen (+ details for the log).
func shell_hit(point: Vector3, normal: Vector3, dir: Vector3, shell) -> Dictionary:
	var info := hit_info(point, normal, dir)
	var pen: float = shell.current_pen()
	var cal: float = shell.caliber
	var kind_s: String = shell.round_kind
	hits_taken += 1
	last_hit_time = battle.sim_time
	var res := {"result": "nonpen", "facet": "%s %s" % [info["part"], info["facet"]], "angle": info["angle"], "eff": 0.0, "pen": pen}
	if state != "active":
		res["result"] = "wreck"
		_wreck_hit(shell)
		return res
	if info["track"]:
		var p_break := 0.85 if kind_s == "AP" else 0.65
		if cal < 20.0:
			p_break = 0.06  # a rifle bullet rarely parts a track link
		if not track_broken[info["side"]] and randf() < p_break:
			_break_track(info["side"])
			res["track"] = true
		pen -= 10.0  # road wheels and track links soak part of it
	pen = traits.plates(info, pen, cal, kind_s)
	var t: float = info["thick"]
	var angle: float = info["angle"]
	var overmatch := cal / maxf(t, 1.0)
	var p_rico := 0.0
	if angle > 72.0:
		p_rico = 1.0
	elif angle > 55.0:
		p_rico = (angle - 55.0) / 17.0
	if overmatch > 2.5:
		p_rico *= 0.25
	elif overmatch > 1.6:
		p_rico *= 0.6
	if kind_s != "HE" and randf() < p_rico:
		res["result"] = "ricochet"
		traits.mark(point, normal, dir, cal, "ricochet")
		battle.log_tank_hit(shell, self, res)
		_callout(point, "RICOCHET · %d°" % roundi(angle), Color(0.96, 0.78, 0.32), 1.0)
		_shock(2.0, 3.0)
		return res
	var eff := t / maxf(info["cos"], 0.05)
	res["eff"] = eff
	var roll := pen * randfn(1.0, 0.05)
	traits.mark(point, normal, dir, cal, "pen" if roll > eff else ("burst" if kind_s == "HE" else "dent"))
	if roll > eff:
		res["result"] = "pen"
		pens_taken += 1
		battle.log_tank_hit(shell, self, res)
		_callout(point, "PENETRATION · %d MM" % roundi(eff), Color(0.98, 0.56, 0.22), 1.05)
		_penetration(info, roll - eff, cal, shell)
	else:
		battle.log_tank_hit(shell, self, res)
		_callout(point, "NO PEN · %d/%d MM" % [roundi(pen), roundi(eff)], Color(0.76, 0.80, 0.86), 0.95)
		_non_penetration(info, kind_s, cal)
	return res


func _callout(world_pos: Vector3, text: String, col: Color, size_mult := 1.0) -> void:
	if battle != null and "overlay" in battle and battle.overlay != null and battle.overlay.has_method("spawn_callout"):
		battle.overlay.spawn_callout(world_pos, text, col, size_mult)


func _non_penetration(info: Dictionary, kind_s: String, cal: float) -> void:
	_shock(1.5, 5.0)
	if info["mantlet"] and randf() < (0.35 if kind_s == "AP" else 0.2):
		_damage_gun(1)
	var lp: Vector3 = info["local"]
	for v in def.get("vision", []):
		var vp := _rotate_turret(Vector3(v["pos"][0], v["pos"][1], v["pos"][2])) if float(v["pos"][1]) > float(def["hull_height"]) - 0.05 else Vector3(v["pos"][0], v["pos"][1], v["pos"][2])
		if vp.distance_to(lp) < (0.9 if kind_s == "HE" else 0.5) and randf() < 0.5:
			_damage_vision(v["id"])
	if kind_s == "HE" and not buttoned:
		var cdr = _crew_at("commander")
		if cdr != null and randf() < 0.25:
			_wound(cdr, randf_range(30.0, 90.0), "shell splinters")


## Inside the hull: the shell's path, the burst of its filler, and spall.
func _penetration(info: Dictionary, residual: float, cal: float, shell) -> void:
	var entry: Vector3 = info["local"]
	var dir: Vector3 = info["dir"]
	var t: float = info["thick"]
	_shock(4.0, 22.0 + randf() * 15.0)
	var kind_s: String = shell.round_kind
	if info["mantlet"]:
		_damage_gun(2 if randf() < 0.6 else 1)
	if kind_s == "HE":
		# A small HE round through thin plate: blast and fragments right behind it.
		_burst(entry + dir * 0.3, 1.4, 90.0, 0.4, shell)
		_spall(entry, dir, 3, 1.8, shell)
		return
	if cal < 20.0:
		# An anti-tank rifle bullet: it goes through, but all it does inside is along its own path.
		_shell_path(entry, dir, clampf(0.8 + residual / 10.0, 0.8, 2.5), shell, true)
		_spall(entry, dir, 1 + int(t / 15.0), 1.2, shell)
		if state == "active" and crew_alive() == 0:
			_knock_out("crew killed", shell.shooter)
		return
	var travel := clampf(1.0 + residual / 8.0, 1.0, float(def["length"]))
	_shell_path(entry, dir, travel, shell)
	var filler := float(shell.ammo_def.get("filler", 0.0))
	if filler > 0.0:
		var at := entry + dir * minf(travel, randf_range(0.5, 1.3))
		_burst(at, 1.3 + filler, 140.0 * filler + 40.0, 0.55 * filler + 0.2, shell)
	_spall(entry, dir, 3 + int(t / 8.0), 2.3, shell)
	if state == "active" and crew_alive() == 0:
		_knock_out("crew killed", shell.shooter)


func _shell_path(entry: Vector3, dir: Vector3, length: float, shell, small := false) -> void:
	var hits: Array = []
	for c in crew:
		if not c["alive"]:
			continue
		var d := _seg_box(entry, dir, length, _crew_pos(c), Vector3(0.5, 0.8, 0.5))
		if d >= 0.0:
			hits.append([d, c])
	for m in modules:
		var d2 := _seg_box(entry, dir, length, _module_pos(m), m["size"])
		if d2 >= 0.0:
			hits.append([d2, m])
	hits.sort_custom(func(a, b): return a[0] < b[0])
	for h in hits:
		var x = h[1]
		if x.has("title"):
			_wound(x, randf_range(60.0, 160.0) if small else randf_range(110.0, 220.0), "the bullet" if small else "the shell", shell.shooter)
		elif small:
			_damage_module(x, 2 if randf() < 0.25 else 1, 0.35, shell)
		else:
			_damage_module(x, 2, 0.8, shell)


func _burst(at: Vector3, radius: float, dmg: float, mod_chance: float, shell) -> void:
	for c in crew:
		if not c["alive"]:
			continue
		var d := _crew_pos(c).distance_to(at)
		if d < radius:
			_wound(c, dmg * (1.0 - d / radius) * randf_range(0.6, 1.3), "the burst", shell.shooter)
	for m in modules:
		if _module_pos(m).distance_to(at) < radius * 0.8 and randf() < mod_chance:
			_damage_module(m, 2 if randf() < 0.5 else 1, 0.55, shell)


func _spall(entry: Vector3, dir: Vector3, n: int, length: float, shell) -> void:
	for i in range(n):
		var d := dir
		var axis := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
		d = d.rotated(axis, randf_range(0.0, deg_to_rad(35.0))).rotated(dir, randf() * TAU).normalized()
		var best_d := INF
		var best = null
		for c in crew:
			if not c["alive"]:
				continue
			var hd := _seg_box(entry, d, length, _crew_pos(c), Vector3(0.45, 0.75, 0.45))
			if hd >= 0.0 and hd < best_d:
				best_d = hd
				best = c
		for m in modules:
			var hm := _seg_box(entry, d, length, _module_pos(m), m["size"])
			if hm >= 0.0 and hm < best_d:
				best_d = hm
				best = m
		if best == null:
			continue
		if best.has("title"):
			_wound(best, randf_range(20.0, 60.0), "spall", shell.shooter if shell != null else null)
		elif randf() < 0.3:
			_damage_module(best, 1, 0.3, shell)


func _crew_pos(c: Dictionary) -> Vector3:
	var p: Vector3 = c["pos"]
	if p.y > float(def["hull_height"]) - 0.1:
		return _rotate_turret(p)
	return p


func _module_pos(m: Dictionary) -> Vector3:
	var p: Vector3 = m["pos"]
	if p.y > float(def["hull_height"]) - 0.1:
		return _rotate_turret(p)
	return p


## Distance along the segment to the box, or -1 if it misses (slab test).
static func _seg_box(o: Vector3, d: Vector3, length: float, c: Vector3, size: Vector3) -> float:
	var tmin := 0.0
	var tmax := length
	var lo := c - size * 0.5
	var hi := c + size * 0.5
	for a in range(3):
		if absf(d[a]) < 0.00001:
			if o[a] < lo[a] or o[a] > hi[a]:
				return -1.0
		else:
			var t1 := (lo[a] - o[a]) / d[a]
			var t2 := (hi[a] - o[a]) / d[a]
			if t1 > t2:
				var tt := t1
				t1 = t2
				t2 = tt
			tmin = maxf(tmin, t1)
			tmax = minf(tmax, t2)
			if tmin > tmax:
				return -1.0
	return tmin


func _wound(c: Dictionary, dmg: float, what: String, by = null) -> void:
	if not c["alive"]:
		return
	c["health"] -= dmg
	if c["health"] <= 0.0:
		c["health"] = 0.0
		c["alive"] = false
		battle.stats["crew_killed"][team] += 1
		battle.log_event("%s: %s (%s) killed by %s" % [display_name, c["name"], c["title"].to_lower(), what])
		nerve -= 15.0
		if by != null and is_instance_valid(by) and by.team != team:
			by.on_kill()
	else:
		battle.log_event("%s: %s (%s) wounded by %s" % [display_name, c["name"], c["title"].to_lower(), what])
		nerve -= 6.0


func _damage_module(m: Dictionary, level: int, fire_mult: float, shell) -> void:
	var before: int = m["state"]
	m["state"] = maxi(before, level)
	var changed: bool = m["state"] > before
	var id: String = m["id"]
	var shooter = shell.shooter if shell != null and is_instance_valid(shell.shooter) else null
	if changed and state == "active" and not manual and can_move():
		var tpos = shooter.global_position if shooter != null and is_instance_valid(shooter) else null
		if smoke_charges > 0 and _smoke_cd <= 0.0:
			deploy_defensive_smoke(tpos)
		_reverse_pullback_t = maxf(_reverse_pullback_t, 7.5)
	match id:
		"engine":
			if changed:
				battle.log_event("%s: engine %s" % [display_name, "destroyed" if m["state"] == 2 else "damaged"])
				_callout(global_position + Vector3(0, 1.0, 0), "ENGINE DESTROYED" if m["state"] == 2 else "ENGINE HIT", Color(0.95, 0.42, 0.22), 1.05)
			if randf() < (0.35 if m["state"] == 2 else 0.12) * fire_mult * (0.8 if _engine_kind() == "diesel" else 1.4):
				_start_fire("engine", shooter)
		"fuel":
			if changed:
				battle.log_event("%s: fuel tank hit" % display_name)
				_callout(global_position + Vector3(0, 1.0, 0), "FUEL TANK HIT", Color(0.96, 0.45, 0.20), 1.0)
			if randf() < 0.65 * fire_mult + 0.15:
				_start_fire("fuel", shooter)
		"ammo":
			if changed:
				battle.log_event("%s: ammunition rack hit" % display_name)
			if state == "knocked_out" and fate == "ammunition explosion":
				return
			if randf() < 0.35 * fire_mult + 0.08:
				_cook_off(shooter)
			elif randf() < 0.3:
				_start_fire("ammunition", shooter)
		"transmission":
			if changed:
				battle.log_event("%s: transmission %s" % [display_name, "wrecked" if m["state"] == 2 else "damaged"])
				_callout(global_position + Vector3(0, 1.0, 0), "TRANSMISSION HIT", Color(0.92, 0.62, 0.25), 0.98)
		"gun":
			_damage_gun(m["state"])
		"radio_set":
			if before == 0:
				battle.log_event("%s: radio destroyed" % display_name)


func _damage_gun(level: int) -> void:
	if level <= gun_state:
		return
	gun_state = level
	for m in modules:
		if m["id"] == "gun":
			m["state"] = maxi(m["state"], level)
	battle.log_event("%s: main gun %s" % [display_name, "destroyed" if level >= 2 else "damaged"])
	_callout(global_position + Vector3(0, 1.2, 0), "MAIN GUN DESTROYED" if level >= 2 else "GUN DAMAGED", Color(0.95, 0.38, 0.24), 1.05)
	if level >= 2:
		loaded = ""
		reload_left = 0.0
	if randf() < 0.25 and not turret_jammed:
		turret_jammed = true
		battle.log_event("%s: turret ring jammed" % display_name)
		_callout(global_position + Vector3(0, 1.4, 0), "TURRET JAMMED", Color(0.96, 0.54, 0.22), 1.05)


func _damage_vision(id: String) -> void:
	if vision_damage.get(id, 0) >= 2:
		return
	vision_damage[id] = vision_damage.get(id, 0) + 1
	var what := {"driver": "driver's visor", "commander": "commander's vision blocks", "gunsight": "gun sight"}
	battle.log_event("%s: %s" % [display_name, what.get(id, id) + (" smashed" if vision_damage[id] >= 2 else " cracked")])


func _break_track(side: int) -> void:
	track_broken[side] = true
	track_repair = 0.0
	model.break_track(side)
	traits.track_broken(side)
	battle.log_event("%s: %s track broken - immobilised!" % [display_name, "left" if side == 0 else "right"])
	_callout(global_position + Vector3(0, 0.6, 0), "TRACK BROKEN · IMMOBILISED", Color(0.95, 0.68, 0.26), 1.0)
	stop()


func _shock(t: float, nerve_loss: float) -> void:
	shock_timer = maxf(shock_timer, t)
	nerve -= nerve_loss * (1.2 - experience * 0.5)


func _start_fire(where: String, by) -> void:
	if on_fire:
		return
	on_fire = true
	fire_left = randf_range(40.0, 90.0)
	battle.log_event("%s is on fire! (%s)" % [display_name, where])
	fire_fx = battle.fx.fire(self, Vector3(0.0, float(def["hull_height"]) - 0.1, float(def["length"]) * 0.25) * SCALE)
	if state == "active":
		_bail_out("fire", by)


func _cook_off(by) -> void:
	if fate == "ammunition explosion":
		return
	battle.log_event("%s: AMMUNITION COOKS OFF!" % display_name)
	_callout(global_position + Vector3(0, 1.6, 0), "AMMO RACK · COOK-OFF!", Color(1.0, 0.30, 0.16), 1.28)
	for c in crew:
		if c["alive"] and not c["out"]:
			c["alive"] = false
			c["health"] = 0.0
			battle.stats["crew_killed"][team] += 1
	# Either the shells go off with the hit, or the powder burns first and roars out of the hatch.
	_cook_by = by
	_cook_in = 0.0 if randf() < 0.4 else randf_range(0.9, 2.6)
	on_fire = true
	fire_left = randf_range(60.0, 120.0)
	if _cook_in > 0.0:
		battle.vfx.hatch_jets(self, _cook_in)
	if state != "knocked_out":
		_knock_out("ammunition explosion", by)
	fate = "ammunition explosion"


func _update_cook(delta: float) -> void:
	if _cook_in < 0.0:
		return
	_cook_in -= delta
	if _cook_in > 0.0:
		return
	_cook_in = -1.0
	var p: Vector3 = global_transform * ((_turret_pivot_local() + Vector3(0, 0.4, 0)) * SCALE)
	battle.sound.tank_destroyed(p, true)
	battle.blast(p, {"damage": 120.0, "radius": 8.0, "suppress_radius": 25.0, "own_audio": true, "own_fx": true}, team, null, self)
	var luck := randf()
	turret_fate = "thrown" if luck < 0.55 else ("askew" if luck < 0.85 else "stays")
	if force_fate != "":
		turret_fate = force_fate
	if turret_shape != null:
		turret_shape.disabled = turret_fate == "thrown"
	battle.vfx.detonate_tank(self, turret_fate)
	_charred = maxf(_charred, 0.45)
	if not (track_broken[0] or track_broken[1]) and randf() < 0.6:
		var side := randi() % 2
		track_broken[side] = true
		model.break_track(side)
	if fire_fx != null:
		fire_fx.queue_free()
	var flames := (_turret_pivot_local() - Vector3(0.0, 0.25, 0.0)) * SCALE  # out of the empty turret ring
	if turret_fate != "thrown":  # or out of the open hatch
		flames = to_local(model.hatch_place()) - Vector3(0.0, 0.15, 0.0)
	fire_fx = battle.fx.fire(self, flames)
	fire_fx.scale = Vector3.ONE * 1.3


func _update_fire(delta: float) -> void:
	if not on_fire:
		return
	fire_left -= delta
	_charred = minf(0.95, _charred + delta / 38.0)
	model.scorch(_charred, minf(1.0, fire_left / 20.0))
	for c in crew:
		if c["alive"] and not c["out"]:
			c["health"] -= 12.0 * delta
			if c["health"] <= 0.0:
				c["alive"] = false
				battle.stats["crew_killed"][team] += 1
				battle.log_event("%s: %s burns to death" % [display_name, c["name"]])
	if state != "knocked_out" and randf() < 0.012 * delta * 30.0 / 30.0:
		_cook_off(null)
		return
	if fire_left <= 0.0:
		on_fire = false
		model.scorch(_charred, 0.0)
		if fire_fx != null:
			fire_fx.queue_free()
			fire_fx = null
		if smoke_fx == null:
			smoke_fx = battle.fx.smoke_column(self, Vector3(0.0, float(def["hull_height"]), 0.0) * SCALE)


## Small-arms fire: sparks, the crew buttons up, and vision slits can be smashed.
func bullet_hit(point: Vector3, dir: Vector3, shooter) -> void:
	last_smallarms = battle.sim_time
	battle.fx.sparks(point, -dir)
	if state != "active":
		return
	var lp: Vector3 = global_transform.affine_inverse() * point / SCALE
	if not buttoned:
		var cv := _rotate_turret(Vector3(0.0, 0.0, 0.0))
		for v in def.get("vision", []):
			if v["id"] == "commander":
				cv = _rotate_turret(Vector3(v["pos"][0], v["pos"][1], v["pos"][2]))
		if lp.distance_to(cv) < 0.55 and randf() < 0.45:
			var cdr = _crew_at("commander")
			if cdr != null:
				_wound(cdr, randf_range(60.0, 130.0), shooter.display_name if shooter != null and is_instance_valid(shooter) else "a bullet", shooter)
				buttoned = true
				return
	for v in def.get("vision", []):
		var vp := Vector3(v["pos"][0], v["pos"][1], v["pos"][2])
		if vp.y > float(def["hull_height"]) - 0.05:
			vp = _rotate_turret(vp)
		if lp.distance_to(vp) < 0.3 and randf() < 0.3:
			_damage_vision(v["id"])
			return


## Blast next to the tank (grenade, bundle charge, HE shell on the ground).
func blast_hit(p: Vector3, def_b: Dictionary, by) -> void:
	if state != "active":
		return
	var inv := global_transform.affine_inverse()
	var lp: Vector3 = inv * p / SCALE
	var L: float = def["length"]
	var W: float = def["width"]
	var hh: float = def["hull_height"]
	# Distance from the blast to the hull box.
	var q := Vector3(clampf(lp.x, -W * 0.5, W * 0.5), clampf(lp.y, 0.0, hh), clampf(lp.z, -L * 0.5, L * 0.5))
	var gap := lp.distance_to(q) * SCALE
	var cpen := float(def_b.get("contact_pen", 3.0))
	traits.splinters(gap, lp.y > hh, by)
	if gap > 1.6:
		return
	last_hit_time = battle.sim_time
	var power := cpen * clampf(1.0 - gap / 1.6, 0.0, 1.0)
	_shock(2.0, power * 1.5)
	# Tracks: the charge goes off on or right beside the running gear.
	if lp.y < float(def["track_top"]) + 0.4 and absf(lp.x) > W * 0.5 - 0.6 and power > 8.0 and randf() < 0.85:
		var side := 0 if lp.x < 0.0 else 1
		if not track_broken[side]:
			_break_track(side)
	# On the deck: the thin top plate over the engine.
	if lp.y > hh - 0.2 and power > float(def["armor"]["hull"]["top"][0]):
		battle.log_event("%s: charge blows in the engine deck" % display_name)
		for m in modules:
			if m["id"] == "engine" and absf(lp.z - m["pos"].z) < 1.6:
				_damage_module(m, 2, 1.0, null)
		_spall(q, Vector3.DOWN, 4, 1.6, null)
	elif power > float(def["armor"]["hull"]["side"][0]) and absf(lp.x) >= W * 0.5 - 0.1:
		battle.log_event("%s: charge breaches the side" % display_name)
		_spall(q, Vector3(-signf(lp.x), 0, 0), 5, 2.0, null)
	# Fragments and blast through open hatches and slits.
	if power > 4.0:
		for v in def.get("vision", []):
			if _vision_global(v).distance_to(p) < 1.5 and randf() < 0.6:
				_damage_vision(v["id"])
	if not buttoned and power > 6.0:
		var cdr = _crew_at("commander")
		if cdr != null:
			_wound(cdr, randf_range(20.0, 80.0), "the blast", by)


## Burning liquid splashed on the tank.
func molotov_hit(p: Vector3, by) -> void:
	if state != "active":
		return
	var lp: Vector3 = global_transform.affine_inverse() * p / SCALE
	var L: float = def["length"]
	var hh: float = def["hull_height"]
	_shock(2.0, 12.0)
	vision_damage["driver"] = maxi(vision_damage.get("driver", 0), 1)
	if lp.z > L * 0.05 and lp.y > hh - 0.4:
		# Over the engine deck: it runs through the louvres.
		if randf() < 0.55:
			battle.log_event("%s: burning fuel pours into the engine bay" % display_name)
			_start_fire("engine bay", by)
			return
	elif not buttoned and lp.y > hh - 0.1 and randf() < 0.3:
		var cdr = _crew_at("commander")
		if cdr != null:
			_wound(cdr, randf_range(40.0, 90.0), "burning fuel", by)
	battle.log_event("%s is splashed with burning fuel" % display_name)
	if randf() < 0.15:
		_start_fire("hull", by)


func _wreck_hit(shell) -> void:
	if shell != null and shell.round_kind == "AP" and not on_fire and randf() < 0.1:
		on_fire = true
		fire_left = randf_range(30.0, 60.0)
		fire_fx = battle.fx.fire(self, Vector3(0.0, float(def["hull_height"]) - 0.1, 0.0) * SCALE)


# ---------------------------------------------------------------- crew decisions

func _repair(delta: float) -> void:
	if not (track_broken[0] or track_broken[1]) or crew_alive() < 2:
		return
	# Only when nobody is shooting at them: the crew has to get out to do it.
	if battle.sim_time - last_hit_time < 12.0 or battle.sim_time - last_smallarms < 8.0 or _enemy_infantry_near(80.0):
		return
	track_repair += delta
	if track_repair >= 35.0:
		for side in range(2):
			if track_broken[side]:
				track_broken[side] = false
				model.repair_track(side)
		track_repair = 0.0
		battle.log_event("%s: the crew has fixed the track" % display_name)


func _check_bail() -> void:
	if state != "active" or test_dummy:
		return
	var alive := crew_alive()
	if alive == 0:
		_knock_out("crew killed", null)
		return
	var reason := ""
	if nerve < 12.0:
		reason = "crew's nerve breaks"
	elif not can_fire() and not can_move() and shock_timer <= 0.0:
		reason = "can neither move nor fight"
	elif alive == 1 and def["crew"].size() > 2:
		reason = "only one man left"
	if reason != "":
		_bail_out(reason, null)


func _bail_out(reason: String, by) -> void:
	if state != "active":
		return
	if test_dummy:
		return
	state = "abandoned"
	fate = reason
	battle.sound.shout("bail", self)
	target = null
	stop()
	battle.log_event("%s: crew bails out (%s)" % [display_name, reason])
	if battle.hud != null and battle.hud.has_method("push_alert"):
		var is_ours: bool = (team == battle.player_team)
		battle.hud.push_alert(
			"%s ABANDONED" % display_name,
			"%s · CLICK TO JUMP" % reason,
			global_position,
			UiKit.C_BAD if is_ours else UiKit.C_ACCENT
		)
	battle.on_tank_lost(self, by)
	var hatch_y := (float(def["hull_height"]) + 0.4) * SCALE
	var side_dir := 1.0
	var threat = battle.latest_threat_pos(team, global_position, 300.0, 30.0)
	if threat != null:
		var rel: Vector3 = global_transform.affine_inverse() * threat
		side_dir = -signf(rel.x) if rel.x != 0.0 else 1.0
	var k := 0
	for c in crew:
		if not c["alive"]:
			continue
		var off := Vector3(side_dir * (float(def["width"]) * 0.5 * SCALE + 0.9), 0.0, -0.8 + k * 0.9)
		var p: Vector3 = global_transform * off
		p.y = hatch_y
		battle.spawn_crewman(self, c, p, k * 0.75, side_dir)
		c["out"] = true
		k += 1
	model.set_hatch_open(true, false)
	disembark_all(true)  # nobody stays sitting in a vehicle its crew has left


## Off the map: the tank got home.
func leave_field() -> void:
	stop()
	state = "home"
	selected = false
	target = null
	collision_layer = 0
	visible = false
	global_position.y -= 60.0
	set_physics_process(false)
	set_process(false)


func _knock_out(reason: String, by) -> void:
	if state == "knocked_out":
		return
	var was_active := state == "active"
	state = "knocked_out"
	fate = reason
	disembark_all(true)
	if towed_gun != null and is_instance_valid(towed_gun) and towed_gun.has_method("unhook"):
		towed_gun.unhook()
	towed_gun = null
	if reason != "ammunition explosion":
		battle.sound.tank_destroyed(global_position + Vector3.UP, false)
	target = null
	stop()
	battle.log_event("%s KNOCKED OUT (%s)" % [display_name, reason])
	if battle.hud != null and battle.hud.has_method("push_alert"):
		var is_ours: bool = (team == battle.player_team)
		battle.hud.push_alert(
			"%s DESTROYED" % display_name,
			"%s · CLICK TO JUMP" % reason,
			global_position,
			UiKit.C_BAD if is_ours else UiKit.C_GOOD
		)
	if was_active:
		battle.on_tank_lost(self, by)
	model.set_hatch_open(true, false)  # nobody stands in it any more
	battle.vfx.on_tank_destroyed(self)
	if not on_fire:
		_charred = maxf(_charred, 0.12)
		model.scorch(_charred)
		if smoke_fx == null:
			smoke_fx = battle.fx.smoke_column(self, Vector3(0.0, float(def["hull_height"]) * 0.9, 0.0) * SCALE)



## For the armour test range: put everything back as new.
func reset_for_test() -> void:
	state = "active"
	fate = ""
	nerve = 100.0
	track_broken = [false, false]
	gun_state = 0
	turret_jammed = false
	on_fire = false
	for c in crew:
		c["alive"] = true
		c["health"] = 100.0
		c["seat"] = c["home"]
		c["moving"] = 0.0
		c["out"] = false
	for m in modules:
		m["state"] = 0
	for k in vision_damage.keys():
		vision_damage[k] = 0
	if turret_shape != null:
		turret_shape.disabled = false
	if fire_fx != null:
		fire_fx.queue_free()
		fire_fx = null


# ---------------------------------------------------------------- visuals

func _build() -> void:
	collision_layer = MASK_VEHICLE
	collision_mask = 0
	sync_to_physics = false
	var L: float = def["length"]
	var W: float = def["width"]
	var hh: float = def["hull_height"]
	var bs := BoxShape3D.new()
	bs.size = Vector3(W, hh - 0.15, L) * SCALE  # what is hit is what is seen
	hull_shape = CollisionShape3D.new()
	hull_shape.shape = bs
	hull_shape.position = Vector3(0.0, (hh + 0.15) * 0.5 * SCALE, 0.0)
	add_child(hull_shape)
	var ts: Array = def["turret"]["size"]
	var tb := BoxShape3D.new()
	tb.size = Vector3(ts[0], ts[1], ts[2]) * SCALE
	turret_shape = CollisionShape3D.new()
	turret_shape.shape = tb
	add_child(turret_shape)
	model = TankModel.new()
	model.height_fn = func(p: Vector3) -> float: return battle.terrain.h(p)
	add_child(model)
	model.build(def, faction, number)
	_sync_turret_shape()
	ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = maxf(L, W) * 0.55 * SCALE
	tm.outer_radius = maxf(L, W) * 0.55 * SCALE + 0.06
	ring.mesh = tm
	ring.scale = Vector3(1.0, 0.05, 1.0)
	ring_mat = StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = Color(0.94, 0.50, 0.24)
	ring.material_override = ring_mat
	ring.position = Vector3(0.0, 0.1, 0.0)
	ring.visible = false
	add_child(ring)
	status_label = Label3D.new()
	status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	status_label.no_depth_test = true
	status_label.fixed_size = true
	status_label.pixel_size = 0.0007
	status_label.font_size = 22
	status_label.outline_size = 8
	status_label.position = Vector3(0.0, hh * SCALE + 1.3, 0.0)
	add_child(status_label)
	_setup_drive_audio()


func _setup_drive_audio() -> void:
	_audio_heading = heading
	engine_sound = AudioStreamPlayer3D.new()
	engine_sound.bus = "SFX"
	# Tracked vehicles have two loops of a real tank, standing and on the move with its tracks; one fades into the other.
	_real_drive = not bool(def.get("gear", {}).get("wheeled", false))
	var voice := "run_" + str(RUNS_AS.get(kind, "half" if def.get("gear", {}).get("halftrack", false) else "pz3"))
	engine_sound.stream = battle.sound.engine_stream(voice + "_idle" if _real_drive else _engine_kind())
	engine_sound.unit_size = 32.0
	engine_sound.max_db = -9.0 if _real_drive else -6.0
	engine_sound.max_distance = 420.0
	engine_sound.volume_db = -13.0
	add_child(engine_sound)
	if engine_sound.stream != null:
		engine_sound.play(randf() * engine_sound.stream.get_length())
	track_sound = AudioStreamPlayer3D.new()
	track_sound.bus = "SFX"
	track_sound.stream = battle.sound.engine_stream(voice + "_drive") if _real_drive else null
	track_sound.unit_size = 36.0
	track_sound.max_db = 0.0  # room to grow as the tank comes near
	track_sound.max_distance = 420.0
	track_sound.volume_db = -60.0
	add_child(track_sound)
	if track_sound.stream != null:
		track_sound.play(randf() * track_sound.stream.get_length())


## The engine revs under load and drops on an upshift. Track speed follows
## actual travel, including a pivot where the hull stays in the same place.
func _update_drive_audio(delta: float) -> void:
	if engine_sound == null:
		return
	var yaw_rate := absf(angle_difference(_audio_heading, heading)) / maxf(delta, 0.001)
	_audio_heading = heading
	if state != "active" or module_state("engine") >= 2 or (not seen and team != battle.player_team):
		engine_sound.stop()
		track_sound.stop()
		_rev_speed = 0.0
		_audio_gear = 0
		return
	if not engine_sound.playing and engine_sound.stream != null:
		engine_sound.play()
	var pivot := minf(2.5, yaw_rate * float(def.get("width", 2.2)) * 0.5)
	var turning := clampf(pivot / 1.3, 0.0, 1.0)
	var v := absf(speed) / SCALE + pivot
	var pull := clampf((v - _rev_speed) * 0.6, 0.0, 1.0)
	_rev_speed = lerpf(_rev_speed, v, 1.0 - exp(-delta * 1.6))
	# Hysteresis keeps the motor from hunting between two gears on slopes.
	var step := maxf(1.8, float(def.get("speed_road", 10.0)) * 0.25)
	if _audio_gear < 3 and v > step * (_audio_gear + 1):
		_audio_gear += 1
	elif _audio_gear > 0 and v < step * (_audio_gear - 0.18):
		_audio_gear -= 1
	var revs := 0.86 + minf(0.42, v / step * 0.23 - _audio_gear * 0.14) + pull * 0.16
	var response := 1.0 - exp(-delta * 8.0)
	engine_sound.pitch_scale = lerpf(engine_sound.pitch_scale, revs, 1.0 - exp(-delta * 4.2))
	engine_sound.volume_db = lerpf(engine_sound.volume_db, -13.0 + minf(8.0, v * 1.8 + pull * 4.0 + turning * 2.5), response)
	if _real_drive:
		_mix_drive(v, pull, turning, response)


## Standing and moving are two recordings of the same tank: the first gives way to the second as it gathers speed.
func _mix_drive(v: float, pull: float, turning: float, response: float) -> void:
	var r := clampf(v / maxf(2.0, float(def.get("speed_road", 10.0)) * 0.45), 0.0, 1.0)
	var on := clampf(r * 1.25 + turning * 0.35, 0.0, 1.0)
	engine_sound.pitch_scale = lerpf(engine_sound.pitch_scale, 0.97 + 0.10 * r + 0.28 * pull, response * 0.5)
	engine_sound.volume_db = lerpf(engine_sound.volume_db, IDLE_DB + linear_to_db(maxf(cos(on * PI * 0.5), 0.01)) + pull * 3.0, response)
	track_sound.pitch_scale = lerpf(track_sound.pitch_scale, 0.84 + 0.18 * r + 0.08 * pull + 0.05 * turning, response * 0.5)
	var gain := lerpf(db_to_linear(track_sound.volume_db), sin(on * PI * 0.5) * db_to_linear(DRIVE_DB), response)
	track_sound.volume_db = linear_to_db(maxf(gain, 0.001))
	if on > 0.02 and not track_sound.playing and track_sound.stream != null:
		track_sound.play(randf() * track_sound.stream.get_length())
	elif on <= 0.02 and track_sound.volume_db < -48.0:
		track_sound.stop()


## The T-34, KV, SU-85 and IS-2 ran on diesel; light vehicles and trucks used smaller engines.
func _engine_kind() -> String:
	var n := display_name.to_upper()
	if n.contains("T-34") or n.contains("KV") or n.contains("IS-2") or n.contains("SU-85") or n.contains("ISU"):
		return "diesel"
	for s in ["T-26", "T-40", "T-60", "38(T)", "PZ II ", "PANZER II ", "BLITZ", "ZIS-5", "222", "BA-10", "251", "MARDER", "SU-76"]:
		if (n + " ").contains(s):
			return "light"
	return "petrol"


func _sync_turret_shape() -> void:
	var ts: Array = def["turret"]["size"]
	var piv := _turret_pivot_local()
	turret_shape.transform = Transform3D(Basis(Vector3.UP, turret_yaw), piv * SCALE) * Transform3D(Basis(), Vector3(0.0, float(ts[1]) * 0.5 * SCALE, 0.0))


func set_seen(b: bool) -> void:
	seen = b
	visible = b or state != "active"


func _update_visuals(_delta: float) -> void:
	_sync_turret_shape()
	model.set_aim(turret_yaw, gun_pitch)
	model.crew_now = crew
	model.crew_active = state == "active"
	model.tick(_delta, speed / SCALE if state == "active" else 0.0)
	model.capture_sync(turret_yaw, gun_pitch)
	ride.tick(_delta)
	if state == "active" and absf(speed) > 0.25 and battle != null and battle.battle_scars != null:
		var fwd := Vector3(-sin(heading), 0.0, -cos(heading))
		var hw := float(def.get("width", 2.2)) * 0.44 * SCALE
		# Under the rear end, where the track lets go of the ground.
		var tail := global_position - fwd * float(def["length"]) * 0.3 * SCALE * signf(speed)
		var at := [Vector2(tail.x - fwd.z * hw, tail.z + fwd.x * hw), Vector2(tail.x + fwd.z * hw, tail.z - fwd.x * hw)]
		if _rut_from.is_empty() or _rut_from[0].distance_to(at[0]) > 4.0:
			_rut_from = at
		elif maxf(_rut_from[0].distance_to(at[0]), _rut_from[1].distance_to(at[1])) > 0.45:
			for i in 2:
				battle.battle_scars.lay_rut(_rut_from[i], at[i], hw)
			_rut_from = at
		_track_dist += absf(speed) * _delta
		if _track_dist >= BattleScarsConfig.TRACK_STAMP_SPACING_M:
			_track_dist = 0.0
			if "vfx" in battle and battle.vfx != null:
				battle.vfx.emit_track_dust(global_position, fwd, hw, speed)
	if state == "active" and battle != null and "vfx" in battle and battle.vfx != null and module_state("engine") < 2:
		var is_moving_now := absf(speed) > 0.35 or absf(drive_throttle) > 0.1
		_exhaust_t -= _delta
		if _exhaust_t <= 0.0:
			_exhaust_t = randf_range(0.2, 0.3) if is_moving_now else randf_range(0.42, 0.7)
			var fwd_e := Vector3(-sin(heading), 0.0, -cos(heading))
			var back_e := -fwd_e
			var right_e := Vector3(-fwd_e.z, 0.0, fwd_e.x).normalized()
			var L_e: float = float(def.get("length", 5.0)) * WorldMetrics.VEHICLE_SCALE
			var W_e: float = float(def.get("width", 2.4)) * WorldMetrics.VEHICLE_SCALE
			var hh_e: float = float(def.get("hull_height", 1.5)) * WorldMetrics.VEHICLE_SCALE
			var ekind := _engine_kind()
			var load_e := clampf(absf(speed) / maxf(float(def.get("speed_field", 5.0)) * WorldMetrics.VEHICLE_SCALE, 1.0), 0.18, 1.0)
			if absf(drive_throttle) > 0.1:
				load_e = maxf(load_e, 0.72)
			# Real rear exhaust pipe locations: twin rear pipes on T-34/KV-1 diesel, rear muffler pipe on German/light tanks
			if ekind == "diesel":
				for side_e: float in [-1.0, 1.0]:
					var ex_p := global_position + back_e * (L_e * 0.50) + right_e * (side_e * W_e * 0.24) + Vector3(0.0, hh_e * 0.56, 0.0)
					battle.vfx.emit_exhaust(ex_p, back_e, ekind, load_e)
			else:
				var ex_p2 := global_position + back_e * (L_e * 0.51) + Vector3(0.0, hh_e * 0.50, 0.0)
				battle.vfx.emit_exhaust(ex_p2, back_e, ekind, load_e)
	var cdr_alive: bool = _crew_at("commander") != null and _crew_at("commander")["home"] == "commander"
	if state == "active":
		model.set_hatch_open(not buttoned, cdr_alive)
	ring.visible = selected and state == "active" and not manual
	_update_drive_audio(_delta)
	# Tactical world-space badge rendered by DioramaHud
	status_label.visible = false
	var col := Color(0.6, 0.9, 1.0) if team == battle.player_team else Color(1.0, 0.55, 0.45)
	var txt := L.tf("%s  crew %d/%d", [display_name, crew_alive(), crew.size()])
	txt += "\n" + L.parts(status_text(), ", ")
	if state != "active":
		col = Color(0.7, 0.7, 0.7)
	status_label.text = txt
	status_label.modulate = col
