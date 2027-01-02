class_name SoldierBattle
extends Node
## Soldier mode, in the field: the player is one man of his side and the computer leads everybody, his own squad too.
## This node picks the man out of the ranks and gives him and his comrades their names, turns what the squad's
## commander (squad_commander.gd) decides into orders a sergeant gives him, watches whether he keeps to them, and
## settles what happens when he is hit. SoldierCareer decides who he is; what came of the battle goes back to it in
## front_battle["soldier_outcome"]. Loose test: --as-soldier [--soldier-role=ID --soldier-rank=N --soldier-death=ID].

const ROLES := ["rifle", "mg", "medic", "atr", "mortar", "gun", "tank"]
const SAY := {
	"move": ["On your feet! To %s!", "Forward to %s, and keep your distance!", "We go for %s. Stay with me!"],
	"hold": ["This is ours now. Hold %s!", "Spread out and watch your front. We hold %s.", "Nobody gives up a metre here. %s stays ours!"],
	"engage": ["Contact! Into cover and shoot!", "There they are! Fire!", "Down! Pick your man and fire!"],
	"retreat": ["Back! Back to me!", "Out of here! Fall back!", "We cannot stay! Get back!"],
	"ambush": ["Quiet. Nobody fires before I do.", "Heads down. Let them come."],
}
const SHORT := {"move": "Move up to %s", "hold": "Hold %s", "engage": "Fight from cover, near the squad", "retreat": "Fall back with the squad", "ambush": "Stay hidden, hold your fire"}
const SCOLD := ["%s! Where are you going? Back here!", "%s! Get back to the squad!", "%s, damn it, stay with us!"]
const MISSED := ["They got %s.", "%s is dead. Oh God.", "%s... He had letters in his pocket.", "Not %s. Not him."]
const THANKS := ["Thank you, %s. I thought that was it.", "You came back for me, %s.", "I owe you one, %s."]
const BACK_UP := ["Up you get, %s. It is only flesh.", "You will live, %s. Come on!", "There, %s. Can you walk?"]
const FAR_OFF := 42.0  # metres from the squad, and outside the place he was sent to: that is not where he belongs
const PATIENCE := 22.0

var battle
var cfg := {}
var team := 0
var role := "rifle"
var man = null
var ride = null  # the tank or gun he serves, null on foot
var who := ""  # his name as it hangs over his head
var mates: Array = []  # {"s": node, "name":, "role":}
var squad := -1
var order := {"kind": "", "pos": Vector3.ZERO, "r": 20.0, "name": ""}
var prompts: Array = []  # [key, what it does], for the screen
var down := false
var ended := ""  # why he takes no further part: "dead", "hospital"; "" while he fights
var tally := {"kills": 0, "obeyed": 0, "ignored": 0, "warned": 0, "rescued": 0, "downed": 0, "captured": 0, "secs": 0.0, "fallen": [], "merit": 0, "missions_done": 0, "missions_failed": 0, "trust_delta": 0}
var squad_order := "own"  # a sergeant's word to his men: own, follow, hold, attack
var show_squad := 0.0
var contact := false
var mortar_range := 120.0
var notice := ""
var notice_t := 0.0
var map_open := false
var enemy_pings: Array = []  # [{pos: Vector3, kind: String, by: String, ttl: float, max_ttl: float}]
var _ping_scan_t := 0.0

# Stage 2: live merit/trust, dynamic micro-missions & tactical radial wheel (T)
var trust_live: float = 45.0
var merit: int = 0
var merit_feed: Array = []  # [{text, delta_merit, delta_trust, col, t, max_t}]
var mission: Dictionary = {}
var _mission_cd: float = 4.0
var _mission_seq: int = 0
var _mission_kills0: int = 0
var _mission_pings0: int = 0
var _mission_rescues0: int = 0
var _mission_shots: int = 0
var _mission_hold_t: float = 0.0
var _mission_start_dist: float = 40.0
var _last_kills_awarded: int = 0
var _spot_total: int = 0
var radial_open: bool = false
var radial_hover: int = -1
var radial_anim: float = 0.0
var _radial_center: Vector2 = Vector2.ZERO
var _radial_cd: float = 0.0
var _ammo_share_cd: float = 0.0
var _spot_merit_cd: float = 0.0
var _affirm_cd: float = 0.0

# Stage 3: binoculars, quick weapon swap, bayonet melee & 1P field construction
var binoc_open: bool = false
var binoc_range_m: int = 0
var _binoc_merit_cd: float = 0.0
var _melee_cd: float = 0.0
var melee_flash_t: float = 0.0
var build_mode: String = ""  # "", "sandbags", "mine_at", "mine_ap"
var build_charges: Dictionary = {"sandbags": 3, "mine_at": 2, "mine_ap": 3}
var build_pos: Vector3 = Vector3.ZERO
var build_valid: bool = false
var _build_ghost: Node3D = null
var _build_ghost_mat: StandardMaterial3D = null
var _build_ghost_kind: String = ""

# Stage 4 / 1P Immersion: weapon inspect [I], directional fire arcs, shell-shock & live squad banter
var inspect_t: float = 0.0
var shell_shock: float = 0.0
var threat_arcs: Array = []  # [{pos: Vector3, kind: String, t: float, max_t: float}]
var _banter_cd: float = 0.0
var _kill_streak: int = 0
var _kill_streak_t: float = 0.0

var _t := 0.0
var _away := 0.0
var _in := 0.0
var _out := 0.0
var _busy := ""  # what he does without the player's hands: flag, dig, bandage
var _busy_t := 0.0
var _wait := 0.0
var _lost_ride := 0.0
var _tow_t := 0  # frames until he looks for a better place again
var _tow_to = null
var _kills0 := 0
var _ride_kills0 := 0
var _helper_t := 0.0
var _was_dead := {}
var _was_down := {}
var _next: Node = null
var _panel: Control = null
var _hud: SoldierHud
var _sky: ShaderMaterial
var _lamp: OmniLight3D
var _rng := RandomNumberGenerator.new()


func start(c: Dictionary) -> void:
	_rng.randomize()
	cfg = c.duplicate(true)
	for a in OS.get_cmdline_user_args():
		for k in ["role", "death", "obey"]:
			if a.begins_with("--soldier-%s=" % k):
				cfg[k] = a.get_slice("=", 1)
		if a.begins_with("--soldier-rank="):
			cfg["rank"] = int(a.get_slice("=", 1))
	team = battle.player_team
	role = str(cfg.get("role", "rifle"))
	trust_live = clampf(float(cfg.get("trust", 45.0)), 0.0, 100.0)
	merit = 0
	merit_feed.clear()
	mission.clear()
	_mission_cd = 4.0
	_strip_screen()
	_open_sky()
	battle.soldier_driver.bound = true
	battle.driver.bound = true
	battle.camera_rig.distance = 12.0
	battle.camera_rig._target_distance = 12.0
	_enlist()
	if man == null and ride == null:
		battle.hud.flash("There is nobody left to be")
		return
	_say_notice("%s, %s" % [who, battle.squad_name(team, squad) if squad >= 0 and ride == null else (ride.display_name if ride != null else "")], 6.0)


## The staff's screen goes; what one man sees stays.
func _strip_screen() -> void:
	var hud = battle.hud
	if battle.minimap != null and is_instance_valid(battle.minimap) and battle.minimap._tex == null and battle.minimap.has_method("_bake"):
		battle.minimap._bake()
	for n in [battle.minimap, battle.order_cursor, battle.follow_view, hud.bar, hud.diorama_hud, hud.capture_ui, hud.support_panel, battle.overlay, battle.head_tags, battle.ghosts, hud.log_label, hud.help_label, hud._alert_box]:
		if n != null and is_instance_valid(n):
			n.visible = false
			n.process_mode = Node.PROCESS_MODE_DISABLED
	for n in battle.world_root.get_children():
		if n is FowOverlay or n is MarchTrail:
			n.process_mode = Node.PROCESS_MODE_DISABLED
			for v in [n] + n.find_children("*", "Node3D", true, false):
				if v is Node3D:
					v.visible = false
	_hud = SoldierHud.new()
	_hud.sb = self
	_hud.battle = battle
	hud.add_child(_hud)
	hud.move_child(_hud, 0)


## From down here one sees the sky, and out of a dark room the eye makes more of the little light there is.
func _open_sky() -> void:
	var env: Environment = battle.weather.env
	if env == null or env.sky == null:
		return
	_sky = ShaderMaterial.new()
	_sky.shader = load("res://assets/shaders/menu_sky.gdshader")
	_tint_sky()
	env.sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.sky.sky_material = _sky
	if battle.terrain.material is ShaderMaterial:
		battle.terrain.material.set_shader_parameter("low_eye", 1.0)
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color(0.80, 0.84, 0.92)
	_lamp.light_energy = 0.0
	_lamp.omni_range = 7.0
	_lamp.omni_attenuation = 0.6
	_lamp.light_specular = 0.0
	_lamp.shadow_enabled = false
	add_child(_lamp)


func _tint_sky() -> void:
	var was: ProceduralSkyMaterial = battle.weather.sky_mat
	var sun: Color = battle.weather.sun.light_color * clampf(battle.weather.sun.light_energy, 0.1, 1.0)
	_sky.set_shader_parameter("top", was.sky_top_color)
	_sky.set_shader_parameter("horizon", was.sky_horizon_color)
	_sky.set_shader_parameter("glow", was.sky_horizon_color.lerp(sun, 0.55) * 0.8)
	_sky.set_shader_parameter("cloud_dark", was.sky_top_color.lerp(was.sky_horizon_color, 0.5) * 0.55)
	_sky.set_shader_parameter("cover", 0.85 if battle.weather.raining else 0.58)
	_sky.set_shader_parameter("stars", 0.0)


# ---------------------------------------------------------------- who he is

func leads() -> bool:
	return int(cfg.get("rank", 0)) >= 4 and ride == null


func _enlist() -> void:
	var name_: String = str(cfg.get("name", ""))
	if role == "tank":
		var tanks: Array = battle.active_tanks(team).filter(func(t): return not t.is_unarmed())
		var kind := str(cfg.get("kind", ""))
		tanks.sort_custom(func(a, b): return int(str(a.kind).begins_with(kind)) > int(str(b.kind).begins_with(kind)))
		if not tanks.is_empty():
			_board(tanks[0], name_)
			return
		role = "rifle"
	if role == "gun":
		var guns: Array = battle.field_guns.filter(func(g): return is_instance_valid(g) and g.team == team and not g.is_mg() and not g.is_spaa() and g.crew_alive() > 0)
		if not guns.is_empty():
			var g = guns[0]
			var s = g.crew.filter(func(x): return is_instance_valid(x) and x.is_active())[0]
			_become(s, name_, true)
			_serve(g)
			var near = _gun_place()
			if near != null:
				_tow(near)
			return
		role = "rifle"
	var men: Array = battle.active_soldiers(team).filter(func(s): return s.role != "crew" and s.riding_vehicle == null and s.manned_gun == null)
	var led := {}
	for s in men:
		if s.role == "officer":
			led[s.squad_id] = true
	var want: String = "officer" if int(cfg.get("rank", 0)) >= 4 and role == "rifle" else str({"rifle": "rifleman"}.get(role, role))
	var fit: Array = men.filter(func(s): return s.role == want)
	if want in ["rifleman", "officer", "mg", "medic"]:  # in a whole squad rather than in some small team
		var whole: Array = fit.filter(func(s): return led.has(s.squad_id) and battle.squad_members(team, s.squad_id).size() >= 7)
		if not whole.is_empty():
			fit = whole
	if fit.is_empty():
		fit = men
	if not fit.is_empty():
		_become(fit[fit.size() / 2] if want == "rifleman" else fit[0], name_, true)


## He is this man from now on. fresh: at the start of the battle, when his comrades get their names too.
func _become(s, name_: String, fresh := false) -> void:
	man = s
	squad = s.squad_id
	if name_ != "":
		s.display_name = name_
	who = s.display_name
	_kills0 = s.kills
	if fresh:
		_name_mates()
	_take(s)


func _take(s) -> void:
	ride = null
	battle.driver.tank = null
	battle.soldier_driver.take(s)
	var f = _next_flag()
	if f != null:  # he looks where the battalion is going
		var way: Vector3 = f.pos - s.global_position
		battle.camera_rig.drive_yaw = rad_to_deg(atan2(-way.x, -way.z))
	if s.is_mortar():
		mortar_range = clampf(120.0, float(s.weapon.get("min_range", 50.0)) + 5.0, float(s.weapon["range"]))


## His comrades out of the career; whoever is missing there keeps the name he came with.
func _name_mates() -> void:
	mates = []
	var left: Array = cfg.get("mates", []).duplicate(true)
	for s in battle.soldiers:
		if s.team != team or s.squad_id != squad or s == man:
			continue
		var pick := -1
		for i in left.size():
			if str(left[i]["role"]) == str(s.role):
				pick = i
				break
		var service_id := 0
		if pick >= 0:
			var record: Dictionary = left[pick]
			service_id = int(record.get("id", 0))
			s.training = record.get("skill", "")
			s.training_rate = 1.0 + SoldierCareer.training_bonus(record) / 100.0
			s.display_name = str(left[pick]["name"])
			s.experience = clampf(0.3 + 0.08 * float(left[pick].get("battles", 0)), 0.2, 0.95)
			left.remove_at(pick)
		mates.append({"s": s, "id": service_id, "name": str(s.display_name), "role": str(s.role)})


func _board(t, name_: String) -> void:
	ride = t
	squad = -1
	_ride_kills0 = int(t.kills)
	var seat = null
	for want in ["gunner", "commander", "loader", "driver"]:
		for c in t.crew:
			if seat == null and c["alive"] and str(c["home"]) == want:
				seat = c
	if seat == null:
		seat = t.crew[0]
	if name_ != "":
		seat["name"] = name_
	who = str(seat["name"])
	var left: Array = cfg.get("mates", []).duplicate(true)
	mates = []
	for c in t.crew:
		if c == seat:
			continue
		var record: Dictionary = left.pop_front() if not left.is_empty() else {}
		c["name"] = str(record.get("name", c["name"]))
		mates.append({"s": null, "crew": c, "id": record.get("id", 0), "name": str(c["name"]), "role": str(c["title"])})
	battle.driver.take(t)


func _serve(g) -> void:
	ride = g
	battle.soldier_driver.release()
	battle.driver.take(g)
	battle.camera_rig.drive_pitch = -4.0


## A gun does not walk with the attack: it is towed from one place with a view to the next.
func _gun_place():
	if ride == null or not is_instance_valid(ride) or not ride.has_method("is_field_gun"):
		return null
	var f = _next_flag()
	if f == null or f.owner == team:
		return null
	var goal: Vector3 = f.pos
	var from: Vector3 = (ride.global_position - goal) * Vector3(1.0, 0.0, 1.0)
	var far := from.length()
	if far < 175.0 and battle.has_los_solid(ride.global_position + Vector3.UP * 0.8, goal + Vector3.UP * 1.3, [ride.get_rid()]):
		return null
	for r: float in [130.0, 150.0, 115.0, 170.0]:
		if r > far:
			continue
		for a: float in [0.0, 0.2, -0.2, 0.4, -0.4, 0.62, -0.62, 0.85, -0.85]:
			var p: Vector3 = battle.terrain.on_ground(battle.clamp_to_map(goal + from.normalized().rotated(Vector3.UP, a) * r))
			if not battle.grid.is_walkable_world(p) or battle.grid.rooms.any(func(q): return q.contains(p)):
				continue
			var eye: Vector3 = p + Vector3.UP * 0.8
			var way: Vector3 = (goal - p).normalized()
			if [-0.25, 0.0, 0.25].all(func(t): return battle.has_los_solid(eye, eye + way.rotated(Vector3.UP, t) * 22.0)) and battle.has_los_solid(eye, goal + Vector3.UP * 1.3) \
					and battle.active_soldiers(1 - team).all(func(s): return s.global_position.distance_to(p) > 75.0):
				return p
	return null


func _tow(p: Vector3) -> void:
	var g = ride
	g.stop()
	g.global_position = p
	var way: Vector3 = (order["pos"] if order["kind"] != "" else _next_flag().pos) - p
	g.heading = atan2(-way.x, -way.z)
	g.gun_yaw = 0.0
	g._align_to_terrain()
	battle.camera_rig.drive_yaw = rad_to_deg(g.heading)
	_say_notice("The gun has been towed forward.", 4.0)


func _seat() -> Dictionary:
	if ride == null or not ride.has_method("is_tank"):
		return {}
	for c in ride.crew:
		if str(c["name"]) == who:
			return c
	return {}


func surname(n: String) -> String:
	return n.get_slice(" ", n.get_slice_count(" ") - 1)


## Who gives him his orders: the sergeant, or whoever has taken the squad over.
func leader():
	var best = null
	for s in battle.squad_members(team, squad):
		if s == man or not s.is_active():
			continue
		if s.role == "officer":
			return s
		if best == null or s.experience > best.experience:
			best = s
	return best


# ---------------------------------------------------------------- what goes on

var _steel_t := 0.0
var _steel := {}  # material: how it was


## At arm's length against a low sun the steel of the weapons is a mirror; the sun knows no specular setting of its own.
## `dark`: the MG 34 has its shine painted into the picture as well.
func _dull(gun: MeshInstance3D, dark: float) -> void:
	if gun == null or gun.mesh == null:
		return
	for k in gun.mesh.get_surface_count():
		var mat = gun.mesh.surface_get_material(k)
		if mat is StandardMaterial3D and not _steel.has(mat):
			_steel[mat] = [mat.metallic, mat.metallic_specular, mat.albedo_color]
			mat.metallic *= 0.25
			mat.metallic_specular *= 0.35
			mat.albedo_color = mat.albedo_color * Color(dark, dark, dark)


func _exit_tree() -> void:
	_clear_build_ghost()
	for mat in _steel:
		mat.metallic = _steel[mat][0]
		mat.metallic_specular = _steel[mat][1]
		mat.albedo_color = _steel[mat][2]


func _process(delta: float) -> void:
	if battle == null or battle.game_over or get_tree().paused:
		return
	tally["secs"] += delta
	_steel_t -= delta
	if _steel_t <= 0.0:
		_steel_t = 6.0
		for s in battle.soldiers:
			if is_instance_valid(s) and s.model != null:
				_dull(s.model.gun_mi, 0.42 if str(s.weapon.get("name", "")).begins_with("MG") else 1.0)
	if _lamp != null:
		var eye: Vector3 = battle.camera_rig.cam.global_position
		var inside: bool = battle.grid.rooms.any(func(r): return r.contains(eye))
		_lamp.global_position = eye + Vector3(0.0, 0.5, 0.0)
		_lamp.light_energy = move_toward(_lamp.light_energy, 0.55 if inside else 0.0, delta * 0.6)
	notice_t -= delta
	show_squad = maxf(0.0, show_squad - delta)
	_tick_pings(delta)
	_tick_stage2(delta)
	if ended != "":
		_wait -= delta
		return
	if _next != null:
		_hand_over(delta)
		return
	if ride != null:
		_riding(delta)
	elif man != null:
		_walking(delta)
	_t -= delta
	if _t <= 0.0:
		_t = 0.5
		if _sky != null:
			_tint_sky()
		contact = contact or not battle.visible_enemies(team).is_empty()
		_hear_orders()
		_watch_mates()
		_sergeant()
	_keeping(delta)
	_offer()


func _walking(delta: float) -> void:
	if not is_instance_valid(man):
		_fallen("killed")
		return
	if man.is_dead():
		_fallen("fell in action")
		return
	if man.is_down():
		if not down:
			down = true
			tally["downed"] += 1
			_busy = ""
			_say_notice("You are hit. Hold on, they will come for you.", 6.0)
		_helper_t -= delta
		if _helper_t <= 0.0:
			_helper_t = 1.5
			_call_help()
		return
	if down:
		down = false
		man.set_manual(true)
		_say_notice("You can stand. You are weaker than before.", 5.0)
		var by = leader()
		if by != null:
			speak(by, BACK_UP.pick_random() % surname(who), 3)
	# He shoots as badly as anybody under fire, but his legs do what the player says.
	man.morale = maxf(man.morale, 42.0)
	if man.state in [man.State.PANIC, man.State.RETREATING]:
		man.state = man.State.IDLE
	tally["kills"] = int(tally.get("kills_before", 0)) + man.kills - _kills0
	if int(tally["kills"]) > _last_kills_awarded:
		var dk: int = int(tally["kills"]) - _last_kills_awarded
		_last_kills_awarded = int(tally["kills"])
		_award_merit(15 * dk, dk, "ENEMY DOWN" if dk == 1 else "%d ENEMIES DOWN" % dk, Color(0.95, 0.72, 0.30))
		_kill_streak += dk
		_kill_streak_t = 14.0
		_squad_banter("streak" if _kill_streak >= 3 else "kill")
	if man.is_mortar():
		man.mortar_setup = 0.0 if man.is_moving() or man.manual_move_dir.length_squared() > 0.01 else man.mortar_setup + delta
	_wade(delta)
	if _busy != "":
		_at_work(delta)


func _wade(_delta: float) -> void:
	var w := 0.0
	if battle.river != null:
		w = clampf(battle.river.water_over(battle.terrain, man.global_position.x, man.global_position.z) * 0.9, 0.0, 0.6)
	man._slow_ground = w


func _riding(delta: float) -> void:
	var tank: bool = is_instance_valid(ride) and ride.has_method("is_tank")
	if tank:
		var c := _seat()
		if ride.is_active():
			tally["kills"] = int(tally.get("kills_before", 0)) + int(ride.kills) - _ride_kills0
			if not c.is_empty() and not c["alive"]:
				_fallen("was killed in his tank")
			return
		_lost_ride += delta
		for s in battle.soldiers:
			if is_instance_valid(s) and s.display_name == who and s.team == team:
				battle.driver.tank = null
				battle.camera_rig.drive = s
				if s.is_dead():
					man = s
					_take_loss_of_ride()
					_fallen("fell beside his tank")
				elif _lost_ride > 3.2 or s.is_down():
					_take_loss_of_ride()
					man = s
					squad = s.squad_id
					s.own_tank = null
					_kills0 = s.kills
					_take(s)
					_say_notice("The tank is lost. Get away from it!", 5.0)
				return
		if _lost_ride > 2.0:
			_take_loss_of_ride()
			_fallen("burned with his tank")
		return
	# A gun: he is a man beside it, and can be hit like one.
	if man != null and is_instance_valid(man) and (man.is_down() or man.is_dead()) or not is_instance_valid(ride) or not ride.is_active():
		_take_loss_of_ride()
		if is_instance_valid(man):
			_take(man)
		return
	tally["kills"] = int(tally.get("kills_before", 0)) + man.kills - _kills0 + int(ride.get("kills") if "kills" in ride else 0) - _ride_kills0


func _take_loss_of_ride() -> void:
	tally["kills_before"] = int(tally["kills"])
	if battle.driver.active():
		battle.driver.release()
	battle.driver.tank = null
	ride = null
	_lost_ride = 0.0
	battle.camera_rig.distance = 12.0


## The nearest man with his hands free runs to him.
func _call_help() -> void:
	if man.rescuer != null:
		return
	var best = null
	var near := 70.0
	for s in battle.active_soldiers(team):
		if s != man and s.can_rescue() and s.riding_vehicle == null and s.manned_gun == null:
			var d: float = s.global_position.distance_to(man.global_position) - (25.0 if s.role == "medic" else 0.0)
			if d < near:
				near = d
				best = s
	if best != null:
		best.start_rescue(man)


# ---------------------------------------------------------------- orders

func _commander():
	for c in battle.commanders:
		if c.team == team and c.squad == squad:
			return c
	return null


func _place_name(letter: String) -> String:
	if letter == "":
		return "this ground"
	if letter.length() > 1:
		return letter
	return ("line %s" if battle.mode in ["breakthrough", "defence"] else "flag %s") % letter


func _centre() -> Vector3:
	var c := Vector3.ZERO
	var n := 0
	for s in battle.squad_members(team, squad):
		if s != man:
			c += s.global_position
			n += 1
	return c / n if n > 0 else (man.global_position if man != null else Vector3.ZERO)


func _hear_orders() -> void:
	var kind := ""
	var pos := Vector3.ZERO
	var r := 24.0
	var what := ""
	if ride != null and ride.has_method("is_tank"):
		var goal = _next_flag()
		if goal != null:
			kind = "hold" if goal.owner == team else "move"
			pos = goal.pos
			r = goal.radius + 20.0
			what = _place_name(goal.letter)
	else:
		var c = _commander()
		if c != null:
			match c.mode:
				"engage", "retreat", "ambush":
					kind = c.mode
					pos = _centre()
					r = 30.0
				_:
					if c.flag_goal != null:
						pos = c.flag_goal
						r = c.flag_radius + 8.0
						what = _place_name(c.flag_letter)
						var f = battle.capture.flag_at(pos) if battle.capture != null else null
						kind = "hold" if f != null and f.owner == team or _centre().distance_to(pos) < r else "move"
		else:
			var f2 = _next_flag()
			if f2 != null:
				kind = "hold" if f2.owner == team else "move"
				pos = f2.pos
				r = f2.radius + 20.0
				what = _place_name(f2.letter)
	if kind == "":
		return
	if kind == order["kind"] and what == order["name"]:
		order["pos"] = pos
		return
	_settle()
	order = {"kind": kind, "pos": pos, "r": r, "name": what}
	battle.sound.play_ui("click", -14.0)
	var by = leader()
	if by != null and ride == null and not leads():
		var line: String = SAY[kind].pick_random()
		speak(by, line % what if "%s" in line else line, 5)
		battle.signal_group(battle.squad_members(team, squad).filter(func(s): return s != man), {"move": "signal_advance", "engage": "signal_point", "retreat": "signal_rally"}.get(kind, ""))


func _next_flag():
	if battle.capture == null or battle.capture.flags.is_empty():
		return null
	for f in battle.capture.flags:
		if not f.locked and f.owner != team:
			return f
	for f in battle.capture.flags:
		if not f.locked:
			return f
	return null


func order_text() -> String:
	if order["kind"] == "":
		return ""
	var t: String = SHORT[order["kind"]]
	return t % order["name"] if "%s" in t else t


## The last order is over: did he keep to it?
func _settle() -> void:
	if _in + _out > 12.0:
		if _in >= _out:
			tally["obeyed"] += 1
			_award_merit(20, 3, "ORDER CARRIED OUT", Color(0.54, 0.82, 0.58))
		else:
			tally["ignored"] += 1
			_award_merit(0, -3, "OUT OF POSITION", Color(0.92, 0.36, 0.28))
	_in = 0.0
	_out = 0.0


# ---------------------------------------------------------------- Stage 2: commander, merit, missions & radial wheel

func commander_info() -> Dictionary:
	var portrait := "res://assets/ui/unit_portraits/de_observer.jpg" if team == 0 else "res://assets/ui/unit_portraits/su_observer.jpg"
	if not ResourceLoader.exists(portrait):
		portrait = "res://assets/ui/unit_portraits/de_assault.png" if team == 0 else "res://assets/ui/unit_portraits/su_assault.png"
	if leads():
		return {"name": "BATTALION HQ", "rank": "COMMAND", "portrait": portrait}
	var ldr = leader()
	if ldr != null and is_instance_valid(ldr):
		var nm := str(ldr.display_name)
		var rnk := "OFC" if str(ldr.role) == "officer" else "SL"
		return {"name": nm.to_upper(), "rank": rnk, "portrait": portrait}
	return {"name": "SECTOR COMMAND", "rank": "HQ", "portrait": portrait}


func _award_merit(pts: int, trust_d: int, reason: String, col := Color(0.94, 0.68, 0.30)) -> void:
	var td := trust_d
	if td < 0 and str(cfg.get("obey", "")) == "free":
		td = 0
	merit += maxi(0, pts)
	tally["merit"] = merit
	if td != 0:
		trust_live = clampf(trust_live + float(td), 0.0, 100.0)
		tally["trust_delta"] = int(tally["trust_delta"]) + td
	if pts > 0 or td != 0:
		merit_feed.append({
			"text": reason,
			"delta_merit": pts,
			"delta_trust": td,
			"col": col,
			"t": 3.8,
			"max_t": 3.8,
		})
		if merit_feed.size() > 3:
			merit_feed.pop_front()


func on_player_shot() -> void:
	if contact:
		_mission_shots += 1


func _tick_stage2(delta: float) -> void:
	_radial_cd = maxf(0.0, _radial_cd - delta)
	_ammo_share_cd = maxf(0.0, _ammo_share_cd - delta)
	_spot_merit_cd = maxf(0.0, _spot_merit_cd - delta)
	_affirm_cd = maxf(0.0, _affirm_cd - delta)
	_binoc_merit_cd = maxf(0.0, _binoc_merit_cd - delta)
	_melee_cd = maxf(0.0, _melee_cd - delta)
	melee_flash_t = maxf(0.0, melee_flash_t - delta)
	inspect_t = maxf(0.0, inspect_t - delta)
	shell_shock = maxf(0.0, shell_shock - delta * 0.38)
	_banter_cd = maxf(0.0, _banter_cd - delta)
	_kill_streak_t = maxf(0.0, _kill_streak_t - delta)
	if _kill_streak_t <= 0.0:
		_kill_streak = 0
	if not threat_arcs.is_empty():
		var keep_a: Array = []
		for ta in threat_arcs:
			ta["t"] = float(ta["t"]) - delta
			if float(ta["t"]) > 0.0:
				keep_a.append(ta)
		threat_arcs = keep_a
	if radial_open:
		radial_anim = minf(1.0, radial_anim + delta * 9.5)
	else:
		radial_anim = 0.0
	if binoc_open:
		_tick_binoc()
	if build_mode != "":
		_update_build_ghost()
	if not merit_feed.is_empty():
		var keep: Array = []
		for tf in merit_feed:
			tf["t"] = float(tf["t"]) - delta
			if float(tf["t"]) > 0.0:
				keep.append(tf)
		merit_feed = keep
	if ended == "" and _next == null and ride == null and man != null and is_instance_valid(man):
		_tick_mission(delta)


func _tick_mission(delta: float) -> void:
	if mission.is_empty():
		_mission_cd -= delta
		if _mission_cd <= 0.0 and (order["kind"] != "" or contact):
			_roll_mission()
		return
	var st := str(mission.get("state", "active"))
	if st != "active":
		mission["state_t"] = float(mission.get("state_t", 0.0)) - delta
		if float(mission["state_t"]) <= 0.0:
			mission.clear()
			_mission_cd = 6.0
		return
	var mid := str(mission["id"])
	var done := false
	var my_pos := here()
	match mid:
		"rescue_mate":
			var rescued_now := int(tally["rescued"]) - _mission_rescues0
			mission["progress"] = clampf(float(rescued_now), 0.0, 1.0)
			if rescued_now > 0:
				done = true
			else:
				var still_down := false
				for m in mates:
					var s = m.get("s")
					if s != null and is_instance_valid(s) and s.is_down():
						still_down = true
						mission["pos"] = s.global_position
						break
				if not still_down:
					mission.clear()
					_mission_cd = 4.0
					return
		"advance_point":
			var tgt: Vector3 = mission["pos"]
			var d := my_pos.distance_to(tgt)
			var denom := maxf(10.0, _mission_start_dist - 14.0)
			mission["progress"] = clampf((_mission_start_dist - d) / denom, 0.0, 1.0)
			mission["sub"] = "%d m to go" % maxi(0, roundi(d / WorldMetrics.VEHICLE_SCALE))
			if d <= 16.0:
				done = true
		"hold_position":
			var tgt_h: Vector3 = mission["pos"]
			var in_zone := my_pos.distance_to(tgt_h) <= float(order.get("r", 26.0)) + 10.0
			if in_zone:
				var mult := 1.35 if cover_state() in ["full", "half"] else 1.0
				_mission_hold_t += delta * mult
			mission["progress"] = clampf(_mission_hold_t / 12.0, 0.0, 1.0)
			mission["sub"] = "In position · %d%%" % roundi(float(mission["progress"]) * 100.0) if in_zone else "Get back to the sector"
			if _mission_hold_t >= 12.0:
				done = true
		"spot_threat":
			var spotted := _spot_total - _mission_pings0
			var killed := int(tally["kills"]) - _mission_kills0
			mission["progress"] = 1.0 if (spotted > 0 or killed > 0) else 0.15
			if spotted > 0 or killed > 0:
				done = true
		"suppress_enemy":
			var dk := int(tally["kills"]) - _mission_kills0
			mission["progress"] = 1.0 if dk > 0 else clampf(float(_mission_shots) / 5.0, 0.0, 1.0)
			mission["sub"] = "Shots %d/5 or 1 kill" % mini(_mission_shots, 5)
			if dk > 0 or _mission_shots >= 5:
				done = true
		"dig_in":
			var cs := cover_state()
			if cs in ["full", "half"] or man.digging:
				_mission_hold_t += delta
			mission["progress"] = clampf(_mission_hold_t / 4.0, 0.0, 1.0)
			mission["sub"] = "In cover %.1fs / 4.0s" % minf(_mission_hold_t, 4.0)
			if _mission_hold_t >= 4.0:
				done = true
	if done:
		_complete_mission()


func _roll_mission() -> void:
	_mission_seq += 1
	_mission_kills0 = int(tally["kills"])
	_mission_pings0 = _spot_total
	_mission_rescues0 = int(tally["rescued"])
	_mission_shots = 0
	_mission_hold_t = 0.0
	var my_pos := here()
	# Priority 1: downed mate nearby
	for m in mates:
		var s = m.get("s")
		if s != null and is_instance_valid(s) and s.is_down() and s.global_position.distance_to(my_pos) <= 55.0:
			mission = {"id": "rescue_mate", "title": "RESCUE %s" % surname(str(m["name"])).to_upper(), "sub": "Get close and press [F]", "icon": "wounded", "progress": 0.0, "pos": s.global_position, "time_left": 55.0, "max_time": 55.0, "merit_reward": 40, "trust_reward": 6, "state": "active", "state_t": 0.0}
			return
	var cycle := _mission_seq % 4
	var okind := str(order.get("kind", ""))
	if cycle == 0 and okind == "move" and my_pos.distance_to(order["pos"]) > 18.0:
		var tp: Vector3 = order["pos"]
		_mission_start_dist = maxf(20.0, my_pos.distance_to(tp))
		mission = {"id": "advance_point", "title": "ADVANCE TO %s" % str(order["name"]).to_upper(), "sub": "Follow the sergeant's line", "icon": "move", "progress": 0.0, "pos": tp, "time_left": 75.0, "max_time": 75.0, "merit_reward": 35, "trust_reward": 5, "state": "active", "state_t": 0.0}
	elif cycle == 1 or (not contact and okind == "hold"):
		var hp: Vector3 = order["pos"] if okind != "" else my_pos
		mission = {"id": "dig_in", "title": "TAKE COVER", "sub": "Get behind cover or dig in [H]", "icon": "cover_full", "progress": 0.0, "pos": hp, "time_left": 45.0, "max_time": 45.0, "merit_reward": 25, "trust_reward": 4, "state": "active", "state_t": 0.0}
	elif cycle == 2:
		mission = {"id": "spot_threat", "title": "SPOT THE ENEMY", "sub": "Use [Y] Binoculars or [T] Radio to spot", "icon": "radial_spot", "progress": 0.0, "pos": order["pos"] if okind != "" else my_pos, "merit_reward": 30, "trust_reward": 4, "state": "active", "state_t": 0.0}
	elif contact:
		mission = {"id": "suppress_enemy", "title": "SUPPRESS ENEMY POSITION", "sub": "Shots 0/5 or 1 kill", "icon": "radial_cover", "progress": 0.0, "pos": order["pos"] if okind != "" else my_pos, "time_left": 65.0, "max_time": 65.0, "merit_reward": 35, "trust_reward": 5, "state": "active", "state_t": 0.0}
	else:
		var fp: Vector3 = order["pos"] if okind != "" else my_pos
		mission = {"id": "hold_position", "title": "HOLD THE SECTOR", "sub": "Hold position · 0%", "icon": "defend", "progress": 0.0, "pos": fp, "time_left": 65.0, "max_time": 65.0, "merit_reward": 30, "trust_reward": 4, "state": "active", "state_t": 0.0}


func _complete_mission() -> void:
	if mission.is_empty():
		return
	mission["progress"] = 1.0
	mission["state"] = "done"
	mission["state_t"] = 4.0
	var mr := int(mission["merit_reward"])
	var tr := int(mission["trust_reward"])
	mission["sub"] = "COMPLETE · +%d MERIT · +%d TRUST" % [mr, tr]
	tally["missions_done"] = int(tally["missions_done"]) + 1
	_award_merit(mr, tr, "TASK: " + str(mission["title"]), Color(0.54, 0.82, 0.58))
	if battle != null and battle.sound != null:
		battle.sound.play_ui("click", -8.0)
	var by = leader()
	if by != null and is_instance_valid(by):
		speak(by, "Good work, %s! Keep it up!" % surname(who), 4)


func _fail_mission() -> void:
	if mission.is_empty():
		return
	mission["state"] = "failed"
	mission["state_t"] = 3.5
	mission["sub"] = "OUT OF TIME"
	tally["missions_failed"] = int(tally["missions_failed"]) + 1
	_award_merit(0, -2, "TASK FAILED", Color(0.92, 0.36, 0.28))


# ---------------------------------------------------------------- Stage 3: binoculars, weapon swap, bayonet melee & 1P build

func e_has_action() -> bool:
	if ride != null and _tow_to != null and not ride.has_method("is_tank"):
		return true
	if man != null and ride == null and man.is_active():
		if man.rescuing != null:
			return true
		var w = _near_mate()
		if w != null and w.is_down():
			return true
	return false


func toggle_binoc(force := -1) -> void:
	if ride != null or down or ended != "" or _next != null or man == null or not is_instance_valid(man):
		return
	var next_v: bool = (not binoc_open) if force < 0 else (force > 0)
	if next_v == binoc_open:
		return
	binoc_open = next_v
	if battle.camera_rig != null:
		battle.camera_rig.binoc = binoc_open
		if binoc_open:
			battle.camera_rig.sight = false
	if binoc_open:
		cancel_build()
		if battle.sound != null:
			battle.sound.play_ui("optic", -7.0)
	elif battle.sound != null:
		battle.sound.play_ui("click", -10.0)


func _tick_binoc() -> void:
	if not binoc_open or battle == null or battle.camera_rig == null or battle.camera_rig.cam == null:
		return
	if down or ended != "" or ride != null or map_open:
		toggle_binoc(0)
		return
	var cam: Camera3D = battle.camera_rig.cam
	if not cam.is_inside_tree():
		return
	var c: Vector2 = cam.get_viewport().get_visible_rect().size * 0.5
	var from: Vector3 = cam.project_ray_origin(c)
	var dir: Vector3 = cam.project_ray_normal(c)
	var q := PhysicsRayQueryParameters3D.create(from + dir * 0.4, from + dir * 420.0, 1 | 2 | 4 | 8, [man.get_rid()])
	var hit: Dictionary = man.get_world_3d().direct_space_state.intersect_ray(q)
	var dist_u: float = from.distance_to(hit["position"]) if not hit.is_empty() else 350.0
	binoc_range_m = roundi(dist_u / WorldMetrics.VEHICLE_SCALE)


func binoc_spot() -> void:
	if not binoc_open or man == null or not is_instance_valid(man):
		return
	var cam: Camera3D = battle.camera_rig.cam
	var c: Vector2 = cam.get_viewport().get_visible_rect().size * 0.5
	var from: Vector3 = cam.project_ray_origin(c)
	var dir: Vector3 = cam.project_ray_normal(c)
	var q := PhysicsRayQueryParameters3D.create(from + dir * 0.4, from + dir * 360.0, 1 | 2 | 4 | 8, [man.get_rid()])
	var hit: Dictionary = man.get_world_3d().direct_space_state.intersect_ray(q)
	var spot_pos: Vector3 = hit["position"] if not hit.is_empty() else (from + dir * 180.0)
	var pkind := "inf"
	var real_enemy := false
	var col = hit.get("collider", null)
	if col != null and is_instance_valid(col) and "team" in col and int(col.team) != team:
		real_enemy = true
		spot_pos = col.global_position
		pkind = "tank" if col.has_method("is_tank") else ("gun" if col.has_method("is_field_gun") else "inf")
	else:
		var best_d := 24.0
		for e in battle.active_soldiers(1 - team) + battle.active_tanks(1 - team):
			if is_instance_valid(e):
				var dd: float = e.global_position.distance_to(spot_pos)
				if dd < best_d:
					best_d = dd
					real_enemy = true
					spot_pos = e.global_position
					pkind = "tank" if e.has_method("is_tank") else ("gun" if e.has_method("is_field_gun") else "inf")
	add_enemy_ping(spot_pos, pkind, surname(who), 24.0)
	_spot_total += 1
	var rng_m := roundi(man.global_position.distance_to(spot_pos) / WorldMetrics.VEHICLE_SCALE)
	speak(man, "Target spotted at %d m!" % rng_m if real_enemy else "Marked sector at %d m!" % rng_m, 4)
	if real_enemy and _binoc_merit_cd <= 0.0:
		_binoc_merit_cd = 12.0
		_award_merit(8, 1, "BINOCULAR SPOT", Color(0.94, 0.72, 0.34))
	if battle.sound != null:
		battle.sound.play_ui("optic", -8.0)


func _near_body_weapon():
	var b = _near_body()
	if b == null or man == null or not is_instance_valid(man):
		return null
	var primary = b.inv.worn.get("primary")
	if primary == null:
		return null
	var my_p = man.inv.worn.get("primary")
	if my_p != null and str(my_p.id) == str(primary.id):
		return null
	return [b, primary]


func swap_body_weapon() -> bool:
	var pair = _near_body_weapon()
	if pair == null:
		return false
	var b = pair[0]
	var item = pair[1]
	var wname := str(ItemDb.T.get(item.id, {}).get("name", item.id))
	b.inv.lift(item)
	man.swap_gun(item)
	man._loot_body_full(b)
	_say_notice("Picked up %s." % wname, 3.0)
	if battle.sound != null:
		battle.sound.play_ui("click", -8.0)
	return true


func melee_strike() -> bool:
	if _melee_cd > 0.0 or ride != null or down or ended != "" or man == null or not is_instance_valid(man) or not man.is_active():
		return false
	if binoc_open:
		toggle_binoc(0)
	if build_mode != "":
		cancel_build()
	_melee_cd = 0.85
	melee_flash_t = 0.42
	man.stamina = maxf(0.0, man.stamina - 0.14)
	if battle.camera_rig != null:
		battle.camera_rig.add_trauma(0.22, man.global_position)
	if battle.sound != null:
		battle.sound.play_ui("click", -6.0)
	var fwd := Vector3(-sin(deg_to_rad(battle.camera_rig.drive_yaw)), 0.0, -cos(deg_to_rad(battle.camera_rig.drive_yaw))).normalized()
	var best = null
	var best_d := 2.65
	for e in battle.active_soldiers(1 - team):
		if not is_instance_valid(e):
			continue
		var diff: Vector3 = e.global_position - man.global_position
		diff.y = 0.0
		var dd: float = diff.length()
		if dd < best_d and (dd < 0.8 or diff.normalized().dot(fwd) > 0.30):
			best_d = dd
			best = e
	if best != null:
		var was_alive: bool = best.is_active()
		best.take_hit(95.0, man.global_position, man)
		if was_alive and not best.is_active():
			_award_merit(20, 2, "BAYONET KILL", Color(0.94, 0.42, 0.30))
		_say_notice("Bayonet strike!", 1.6)
		return true
	return false


func start_inspect() -> void:
	if ride != null or down or ended != "" or binoc_open or radial_open or map_open or man == null or not is_instance_valid(man):
		return
	inspect_t = 2.8
	if battle.sound != null:
		battle.sound.play_ui("click", -11.0)


func on_threat(from_pos: Vector3, kind: String, power: float) -> void:
	var is_hit := (kind == "hit")
	var dur := 1.75 if is_hit else 1.15
	threat_arcs.append({"pos": from_pos, "kind": kind, "t": dur, "max_t": dur})
	if threat_arcs.size() > 6:
		threat_arcs.pop_front()
	if is_hit or power >= 22.0:
		shell_shock = clampf(shell_shock + (0.65 if is_hit else 0.42), 0.0, 1.0)
		if battle.camera_rig != null:
			battle.camera_rig.add_trauma(0.45 if is_hit else 0.28, here())
		if power >= 24.0:
			_squad_banter("shell")


func _squad_banter(kind: String) -> void:
	if _banter_cd > 0.0 or battle == null or man == null or not is_instance_valid(man):
		return
	var mates_near: Array = battle.squad_members(team, squad).filter(func(s): return s != man and is_instance_valid(s) and s.is_active() and s.global_position.distance_to(man.global_position) < 42.0)
	if mates_near.is_empty():
		return
	var speaker = mates_near.pick_random()
	var sn := surname(who)
	var line := ""
	match kind:
		"kill":
			var lines := ["Nice shooting, %s!", "Got him! Good shot, %s!", "That's one down, %s!", "Keep it up, %s!"]
			line = lines.pick_random() % sn
		"streak":
			var lines2 := ["%s is clearing the whole line!", "Look at %s go! Give 'em hell!", "Hell of a rifleman, %s!"]
			line = lines2.pick_random() % sn
		"shell":
			var lines3 := ["Get down! Incoming!", "Stay in the dirt!", "Heads down — heavy fire!"]
			line = lines3.pick_random()
	if line != "":
		_banter_cd = 9.0
		speak(speaker, line, 4)


func cycle_build_mode() -> void:
	if ride != null or down or ended != "" or _next != null or man == null or not is_instance_valid(man):
		return
	if binoc_open:
		toggle_binoc(0)
	if battle.camera_rig != null:
		battle.camera_rig.sight = false
	var order_b := ["sandbags", "mine_at", "mine_ap", ""]
	var idx := order_b.find(build_mode)
	var next_m := ""
	for step in range(1, order_b.size() + 1):
		var cand: String = order_b[(idx + step) % order_b.size()]
		if cand == "" or int(build_charges.get(cand, 0)) > 0:
			next_m = cand
			break
	build_mode = next_m
	if build_mode == "":
		_clear_build_ghost()
	else:
		_update_build_ghost()
	if battle.sound != null:
		battle.sound.play_ui("click", -10.0)


func cancel_build() -> void:
	build_mode = ""
	build_valid = false
	_clear_build_ghost()


func _clear_build_ghost() -> void:
	if _build_ghost != null and is_instance_valid(_build_ghost):
		_build_ghost.queue_free()
	_build_ghost = null
	_build_ghost_mat = null
	_build_ghost_kind = ""


func _apply_ghost_mat(n: Node, mat: StandardMaterial3D) -> void:
	if n is MeshInstance3D:
		(n as MeshInstance3D).material_override = mat
		(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for ch in n.get_children():
		_apply_ghost_mat(ch, mat)


func _update_build_ghost() -> void:
	if build_mode == "" or man == null or not is_instance_valid(man) or ride != null or down or map_open:
		_clear_build_ghost()
		return
	var y_rad := deg_to_rad(battle.camera_rig.drive_yaw)
	var fwd := Vector3(-sin(y_rad), 0.0, -cos(y_rad)).normalized()
	var dist_f := 3.0 if build_mode == "sandbags" else 1.85
	var raw_p: Vector3 = battle.clamp_to_map(man.global_position + fwd * dist_f)
	build_pos = battle.terrain.on_ground(raw_p)
	var in_room: bool = battle.grid.rooms.any(func(r): return r.contains(build_pos))
	var clear_way: bool = battle.has_los_solid(man.global_position + Vector3.UP * 0.9, build_pos + Vector3.UP * 0.5, [man.get_rid()])
	build_valid = battle.grid.is_walkable_world(build_pos) and not in_room and clear_way and int(build_charges.get(build_mode, 0)) > 0
	if _build_ghost == null or not is_instance_valid(_build_ghost) or _build_ghost_kind != build_mode:
		_clear_build_ghost()
		_build_ghost = Node3D.new()
		_build_ghost_kind = build_mode
		_build_ghost_mat = StandardMaterial3D.new()
		_build_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_build_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		_build_ghost_mat.emission_enabled = true
		_build_ghost_mat.emission_energy_multiplier = 0.55
		_build_ghost_mat.roughness = 0.7
		if build_mode == "sandbags":
			var sb_path := "res://assets/models/props/world/sandbags_a.glb"
			var loaded := false
			if ResourceLoader.exists(sb_path):
				var ps := load(sb_path) as PackedScene
				if ps != null:
					var inst := ps.instantiate() as Node3D
					if inst != null:
						inst.scale = Vector3.ONE * 0.76
						_build_ghost.add_child(inst)
						loaded = true
			if not loaded:
				for row in range(3):
					var cnt := 4 if row % 2 == 0 else 3
					for i in range(cnt):
						var mi := MeshInstance3D.new()
						var cm := CapsuleMesh.new()
						cm.radius = 0.14
						cm.height = 0.64
						mi.mesh = cm
						mi.rotation.z = PI * 0.5
						mi.position = Vector3((float(i) - float(cnt - 1) * 0.5) * 0.64, 0.14 + float(row) * 0.24, 0.0)
						_build_ghost.add_child(mi)
		else:
			var mi2 := MeshInstance3D.new()
			var cm2 := CylinderMesh.new()
			cm2.top_radius = 0.24 if build_mode == "mine_at" else 0.10
			cm2.bottom_radius = cm2.top_radius
			cm2.height = 0.10 if build_mode == "mine_at" else 0.18
			mi2.mesh = cm2
			mi2.position = Vector3(0.0, cm2.height * 0.5, 0.0)
			_build_ghost.add_child(mi2)
		_apply_ghost_mat(_build_ghost, _build_ghost_mat)
		battle.world_root.add_child(_build_ghost)
	_build_ghost.global_position = build_pos
	_build_ghost.rotation = Vector3(0.0, atan2(-fwd.x, -fwd.z), 0.0)
	if _build_ghost_mat != null:
		var col := Color(0.28, 0.90, 0.46, 0.54) if build_valid else Color(0.94, 0.26, 0.22, 0.54)
		_build_ghost_mat.albedo_color = col
		_build_ghost_mat.emission = Color(col.r, col.g, col.b)


func place_build() -> bool:
	if build_mode == "" or not build_valid or man == null or not is_instance_valid(man) or battle.engineering == null:
		return false
	var y_rad := deg_to_rad(battle.camera_rig.drive_yaw)
	var fwd := Vector3(-sin(y_rad), 0.0, -cos(y_rad)).normalized()
	var ok := false
	match build_mode:
		"sandbags":
			battle.engineering.build_sandbags(man, build_pos, fwd)
			ok = true
			_award_merit(10, 1, "SANDBAGS BUILT", Color(0.88, 0.74, 0.44))
		"mine_at":
			if not battle.engineering.plant_mine(man, "at", build_pos):
				battle.engineering.place_sandbox_mine(team, "at", build_pos)
			ok = true
			_award_merit(10, 1, "AT MINE PLANTED", Color(0.94, 0.56, 0.24))
		"mine_ap":
			if not battle.engineering.plant_mine(man, "ap", build_pos):
				battle.engineering.place_sandbox_mine(team, "ap", build_pos)
			ok = true
			_award_merit(8, 1, "AP MINE PLANTED", Color(0.92, 0.42, 0.26))
	if ok:
		build_charges[build_mode] = maxi(0, int(build_charges.get(build_mode, 1)) - 1)
		if battle.sound != null:
			battle.sound.play_ui("click", -8.0)
		if int(build_charges.get(build_mode, 0)) <= 0:
			cancel_build()
	return ok


func wants_cursor() -> bool:
	return pointer() or radial_open


func radial_slices() -> Array:
	return [
		{"id": "spot", "label": "SPOT ENEMY", "sub": "Mark on map", "icon": "radial_spot", "accent": Color(0.96, 0.42, 0.28)},
		{"id": "cover_fire", "label": "COVERING FIRE", "sub": "Suppress target", "icon": "radial_cover", "accent": Color(0.94, 0.70, 0.28)},
		{"id": "smoke", "label": "SMOKE", "sub": "Screen the advance", "icon": "radial_smoke", "accent": Color(0.76, 0.82, 0.88)},
		{"id": "medic", "label": "MEDIC", "sub": "Call for help", "icon": "radial_medic", "accent": Color(0.92, 0.36, 0.30)},
		{"id": "ammo", "label": "AMMO", "sub": "Ask a comrade", "icon": "radial_ammo", "accent": Color(0.86, 0.74, 0.44)},
		{"id": "affirm", "label": "FOLLOW ME" if leads() else "UNDERSTOOD", "sub": "Acknowledge orders", "icon": "radial_affirm", "accent": Color(0.46, 0.82, 0.56)},
	]


func open_radial() -> void:
	if radial_open or map_open or down or ended != "" or _next != null or ride != null:
		return
	radial_open = true
	radial_hover = -1
	radial_anim = 0.0
	var vp: Vector2 = battle.get_viewport().get_visible_rect().size
	_radial_center = vp * 0.5
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		Input.warp_mouse(_radial_center)
	if battle.sound != null:
		battle.sound.play_ui("click", -12.0)


func close_radial(confirm: bool) -> void:
	if not radial_open:
		return
	var chosen := radial_hover
	radial_open = false
	radial_hover = -1
	if DisplayServer.get_name() != "headless" and not battle.hud.menu_open() and not pointer():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if confirm and chosen >= 0:
		execute_radial(chosen)


func update_radial_hover(screen_pos: Vector2) -> void:
	if not radial_open:
		return
	var vp: Vector2 = battle.get_viewport().get_visible_rect().size
	_radial_center = vp * 0.5
	var d := screen_pos - _radial_center
	var k := clampf(vp.y / 900.0, 0.75, 2.5)
	if d.length() < 34.0 * k:
		radial_hover = -1
		return
	var n := 6
	var ang := fposmod(atan2(d.y, d.x) + PI * 0.5 + PI / float(n), TAU)
	var next_idx := clampi(int(floor(ang / (TAU / float(n)))), 0, n - 1)
	if next_idx != radial_hover:
		radial_hover = next_idx
		if battle.sound != null:
			battle.sound.play_ui("click", -14.0)


func execute_radial(idx: int) -> void:
	var slices := radial_slices()
	if idx < 0 or idx >= slices.size() or man == null or not is_instance_valid(man):
		return
	var oid := str(slices[idx]["id"])
	var aim_pt: Vector3 = battle.soldier_driver.aim_point if battle.soldier_driver != null else (man.global_position + man.facing * 35.0)
	var ldr = leader()
	var mates_live: Array = battle.squad_members(team, squad).filter(func(s): return s != man and is_instance_valid(s) and s.is_active())
	match oid:
		"spot":
			var tgt = battle.soldier_driver.aim_hit if battle.soldier_driver != null else null
			var real_enemy := false
			var ppos: Vector3 = aim_pt
			var pkind := "inf"
			if tgt != null and is_instance_valid(tgt) and "team" in tgt and int(tgt.team) != team:
				real_enemy = true
				ppos = tgt.global_position
				pkind = "tank" if tgt.has_method("is_tank") else ("gun" if tgt.has_method("is_field_gun") else "inf")
			else:
				var best_d := 28.0
				for e in battle.visible_enemies(team):
					if is_instance_valid(e):
						var dd: float = e.global_position.distance_to(aim_pt)
						if dd < best_d:
							best_d = dd
							real_enemy = true
							ppos = e.global_position
							pkind = "tank" if e.has_method("is_tank") else ("gun" if e.has_method("is_field_gun") else "inf")
			add_enemy_ping(ppos, pkind, surname(who), 18.0)
			_spot_total += 1
			man.do_act("signal_point")
			speak(man, "Enemy spotted! Marked on the map!" if real_enemy else "Watch that sector!", 4)
			if real_enemy and _spot_merit_cd <= 0.0:
				_spot_merit_cd = 10.0
				_award_merit(5, 1, "CONTACT SPOTTED", Color(0.96, 0.48, 0.28))
			if battle.sound != null:
				battle.sound.play_ui("click", -9.0)
		"cover_fire":
			man.do_act("signal_advance")
			speak(man, "Covering fire on that sector!", 4)
			var fire_at: Vector3 = aim_pt
			var n_sup := 0
			for s in mates_live:
				if s.global_position.distance_to(man.global_position) <= 45.0:
					var to_dir: Vector3 = (fire_at - s.global_position)
					to_dir.y = 0.0
					if to_dir.length_squared() > 0.1:
						s.facing = to_dir.normalized()
					n_sup += 1
			if ldr != null and is_instance_valid(ldr):
				speak(ldr, "We've got you covered! Move!" if n_sup > 0 else "Keep your head down!", 3)
			_say_notice("Covering fire requested." if n_sup > 0 else "Nobody close enough to cover you.", 2.6)
		"smoke":
			speak(man, "Smoke it!", 4)
			var thrown := false
			var to_aim: Vector3 = aim_pt - man.global_position
			to_aim.y = 0.0
			var smoke_pt: Vector3 = man.global_position + (to_aim.normalized() * minf(to_aim.length(), 22.0) if to_aim.length() > 1.0 else man.facing * 14.0)
			smoke_pt = battle.terrain.on_ground(battle.clamp_to_map(smoke_pt))
			if man.can_throw_smoke():
				thrown = man.start_smoke_throw(smoke_pt)
			if not thrown:
				for s in mates_live:
					if s.global_position.distance_to(man.global_position) <= 40.0 and s.can_throw_smoke():
						var d2: Vector3 = smoke_pt - s.global_position
						d2.y = 0.0
						var sp2: Vector3 = s.global_position + (d2.normalized() * minf(d2.length(), 22.0) if d2.length() > 1.0 else s.facing * 12.0)
						sp2 = battle.terrain.on_ground(battle.clamp_to_map(sp2))
						if s.start_smoke_throw(sp2):
							speak(s, "Smoke out!", 4)
							thrown = true
							break
			if not thrown:
				_say_notice("No smoke left — use the cover!", 2.8)
		"medic":
			speak(man, "Medic! We need help here!", 5)
			var hurt_mate = null
			var best_d := 60.0
			for s in battle.soldiers:
				if s.team == team and is_instance_valid(s) and s.is_down() and s.global_position.distance_to(man.global_position) < best_d:
					best_d = s.global_position.distance_to(man.global_position)
					hurt_mate = s
			var target_p = hurt_mate if hurt_mate != null else (man if man.health < 90.0 else null)
			var med = null
			var md := 65.0
			for s in mates_live:
				var d: float = s.global_position.distance_to(man.global_position) - (22.0 if s.role == "medic" else 0.0)
				if d < md:
					md = d
					med = s
			if med != null:
				speak(med, "Coming! Hold on!", 4)
				if target_p != null and med.can_rescue() and target_p.is_down():
					med.start_rescue(target_p)
				else:
					med.order_move(battle.clamp_to_map(man.global_position), true, false)
			else:
				_say_notice("No medic nearby.", 2.4)
		"ammo":
			if _ammo_share_cd > 0.0:
				_say_notice("Ammo was just shared (%ds)." % ceili(_ammo_share_cd), 2.2)
				return
			var helper = null
			var bd := 20.0
			for s in mates_live:
				var dd: float = s.global_position.distance_to(man.global_position)
				if dd < bd:
					bd = dd
					helper = s
			if helper != null:
				var add_n := maxi(10, int(man.weapon.get("mag", 5)) * 2)
				man.ammo_reserve += add_n
				_ammo_share_cd = 45.0
				speak(man, "I need ammo!", 4)
				speak(helper, "Take these clips!", 4)
				_say_notice("+%d rounds from %s." % [add_n, surname(helper.display_name)], 3.0)
			else:
				_say_notice("Get within 20 m of the squad to ask for ammo.", 2.8)
		"affirm":
			if leads():
				give("follow")
			else:
				man.do_act("signal_rally")
				speak(man, "Understood! On my way!", 4)
				if _affirm_cd <= 0.0:
					_affirm_cd = 30.0
					for s in mates_live:
						if s.global_position.distance_to(man.global_position) <= 25.0:
							s.morale = minf(100.0, s.morale + 8.0)
				if ldr != null and is_instance_valid(ldr):
					speak(ldr, "Well done! Keep the pace!", 3)


func here() -> Vector3:
	if ride != null and is_instance_valid(ride):
		return ride.global_position
	return man.global_position if man != null and is_instance_valid(man) else battle.camera_rig.position


## Cached topographic texture for the foldable 1941 paper tactical map (M).
func map_texture() -> Texture2D:
	if battle != null and battle.minimap != null and is_instance_valid(battle.minimap):
		if battle.minimap._tex == null and battle.minimap.has_method("_bake"):
			battle.minimap._bake()
		return battle.minimap._tex
	return null


## Register a temporary enemy contact ping seen/called out by the squad.
func add_enemy_ping(world_pos: Vector3, kind: String, by := "", ttl := 14.0) -> void:
	var pkind := kind if kind in ["tank", "gun", "inf"] else "inf"
	for pg in enemy_pings:
		if str(pg["kind"]) == pkind and (pg["pos"] as Vector3).distance_to(world_pos) < 12.0:
			pg["pos"] = world_pos
			pg["ttl"] = maxf(float(pg["ttl"]), ttl)
			pg["max_ttl"] = maxf(float(pg["max_ttl"]), ttl)
			if by != "":
				pg["by"] = by
			return
	enemy_pings.append({"pos": world_pos, "kind": pkind, "by": by, "ttl": ttl, "max_ttl": ttl})
	if enemy_pings.size() > 10:
		enemy_pings.pop_front()


func _tick_pings(delta: float) -> void:
	if not enemy_pings.is_empty():
		var keep: Array = []
		for pg in enemy_pings:
			pg["ttl"] = float(pg["ttl"]) - delta
			if float(pg["ttl"]) > 0.0:
				keep.append(pg)
		enemy_pings = keep
	_ping_scan_t -= delta
	if _ping_scan_t > 0.0 or battle == null or man == null or not is_instance_valid(man):
		return
	_ping_scan_t = 2.0
	var my_pos: Vector3 = here()
	for s in battle.squad_members(team, squad):
		if s == man or not is_instance_valid(s) or not s.is_active():
			continue
		if s.global_position.distance_to(my_pos) > 65.0:
			continue
		var tgt = s.target
		if tgt == null or not is_instance_valid(tgt) or not tgt.is_active():
			continue
		if not battle.is_visible_to(team, tgt):
			continue
		var pkind := "tank" if tgt.has_method("is_tank") else ("gun" if tgt.has_method("is_field_gun") else "inf")
		add_enemy_ping(tgt.global_position, pkind, surname(s.display_name), 11.0)


## Current cover quality behind the controlled soldier for the HUD shield badge.
func cover_state() -> String:
	if man == null or not is_instance_valid(man) or ride != null:
		return ""
	if man._high_cover() or man.hidden_by_cover():
		return "full"
	if man.current_cover() != null or man._cover_top > 0.35 or man.posture == man.Posture.PRONE:
		return "half"
	return "open"


func _keeping(delta: float) -> void:
	if order["kind"] == "" or down or ended != "" or ride != null or leads() or man == null or not is_instance_valid(man):
		return
	var at := here()
	var with_them: bool = at.distance_to(_centre()) < FAR_OFF or battle.squad_members(team, squad).size() < 2
	var in_place: bool = at.distance_to(order["pos"]) < float(order["r"]) + 6.0
	# Ahead of the others on the way there is no disobedience either.
	var ahead: bool = order["kind"] == "move" and at.distance_to(order["pos"]) < _centre().distance_to(order["pos"]) + 10.0
	if with_them or in_place or ahead or man.rescuing != null:
		_in += delta
		_away = maxf(0.0, _away - delta * 2.0)
		return
	_out += delta
	_away += delta
	if _away > PATIENCE:
		_away = 0.0
		tally["warned"] += 1
		if str(cfg.get("obey", "consequence")) == "free":
			return
		var by = leader()
		if by != null:
			speak(by, SCOLD.pick_random() % surname(who), 5)
		_say_notice("You have left your squad. This will be remembered." if cfg.get("obey", "") != "war" else "You have left your squad. Men are shot for this.", 5.0)


# ---------------------------------------------------------------- comrades

func speak(s, text: String, weight := 3) -> void:
	if battle.soldier_chat != null and s != null and is_instance_valid(s):
		battle.soldier_chat.speak(s, text, weight)


func _watch_mates() -> void:
	for m in mates:
		var s = m.get("s")
		if s == null or not is_instance_valid(s):
			continue
		if s.is_dead() and not _was_dead.has(s.get_instance_id()):
			_was_dead[s.get_instance_id()] = true
			m["confirmed_dead"] = true
			if man != null and is_instance_valid(man) and man.is_active() and s.global_position.distance_to(man.global_position) < 60.0:
				var near: Array = battle.squad_members(team, squad).filter(func(o): return o != man and o.global_position.distance_to(s.global_position) < 30.0)
				if not near.is_empty():
					speak(near.pick_random(), MISSED.pick_random() % surname(m["name"]), 4)


func mate_alive(m: Dictionary) -> bool:
	if m.has("crew"):
		return bool(m["crew"]["alive"])
	return m["s"] != null and is_instance_valid(m["s"]) and not m["s"].is_dead()


## A sergeant's own squad. He says where, they see to it themselves how.
func _sergeant() -> void:
	if not leads() or squad_order == "own":
		return
	var c = _commander()
	if c != null:
		c.held = true
	if squad_order != "follow" or man == null or not man.is_active():
		return
	var back: Vector3 = -man.facing
	var side: Vector3 = man.facing.cross(Vector3.UP)
	var i := 0
	for s in battle.squad_members(team, squad):
		if s == man or not s.can_haul() or s.is_pinned():
			continue
		i += 1
		var spot: Vector3 = man.global_position + back * (2.5 + 1.6 * (i / 2)) + side * (1.8 + 1.4 * (i / 2)) * (1.0 if i % 2 == 0 else -1.0)
		if s.global_position.distance_to(spot) > 5.0:
			s.order_move(battle.clamp_to_map(spot), false, false)


func give(what: String) -> void:
	squad_order = what
	var men: Array = battle.squad_members(team, squad).filter(func(s): return s != man)
	var c = _commander()
	if c != null:
		c.held = what != "own"
	match what:
		"follow":
			speak(man, "Follow me!", 5)
			man.do_act("signal_rally")
		"hold":
			speak(man, "Stay here! Into cover!", 5)
			man.do_act("signal_spread")
			for s in men:
				var cp = battle.cover.find_cover(s, s.global_position, 9.0, battle.threat_positions(team), s.global_position + man.facing * 30.0, battle)
				if cp != null:
					s.move_to_cover(cp, false)
				else:
					s.stop()
		"attack":
			speak(man, "Over there! Go!", 5)
			man.do_act("signal_point")
			var at: Vector3 = battle.clamp_to_map(battle.soldier_driver.aim_point)
			for s in men:
				var cp = battle.cover.find_cover(s, at, 14.0, battle.threat_positions(team), at + man.facing * 30.0, battle)
				if cp != null:
					s.move_to_cover(cp, false)
				else:
					s.order_move(battle.clamp_to_map(at + Vector3(_rng.randf_range(-6, 6), 0, _rng.randf_range(-6, 6))), true, false)
		"own":
			speak(man, "You know what to do!", 4)


# ---------------------------------------------------------------- what his hands can do

func _near_mate():
	var best = null
	var d := 2.3
	for s in battle.soldiers:
		if s == man or s.team != team or not is_instance_valid(s) or s.rescuer != null and (s.rescuer == man or s.rescuer.manual or s.rescuer.rescue_phase == "treat"):
			continue
		if s.is_down() or (role == "medic" and s.is_active() and s.health < 70.0 and not s.is_moving()):
			var k: float = s.global_position.distance_to(man.global_position) - (1.0 if s.is_down() else 0.0)
			if k < d:
				d = k
				best = s
	return best


func _near_body():
	for o in battle.soldiers:
		if is_instance_valid(o) and o.is_dead() and not o.scavenged and o.global_position.distance_to(man.global_position) < 1.9:
			return o
	return null


func _near_gun():
	for g in battle.field_guns:
		if is_instance_valid(g) and g.is_active() and g.global_position.distance_to(man.global_position) < 4.2 and (g.is_unmanned() or g.team == team and g.crew_alive() < int(g.def.get("crew", 3))):
			return g
	return null


func _near_flag():
	if battle.capture == null:
		return null
	for f in battle.capture.flags:
		if f.pos.distance_to(man.global_position) < 5.0 and battle.capture.open_for(f, team):
			return f
	return null


## What F and E would do here, for the line at the bottom of the screen.
func _offer() -> void:
	prompts = []
	if ended != "" or _next != null or battle.game_over:
		return
	if down:
		prompts.append(["K", "give up"])
		return
	if ride != null:
		if not ride.has_method("is_tank"):
			prompts.append(["F", "leave the gun"])
			_tow_t -= 1
			if _tow_t <= 0:
				_tow_t = 90
				_tow_to = _gun_place() if battle.visible_enemies(team).all(func(e): return e.global_position.distance_to(ride.global_position) > 90.0) else null
			if _tow_to != null:
				prompts.append(["E", "have it towed forward"])
		return
	if man == null or not man.is_active():
		return
	if _busy != "":
		prompts.append(["WASD", "break off"])
		return
	if man.rescuing != null:
		prompts.append(["E" if man.rescue_phase == "drag" else "WASD", "let go" if man.rescue_phase == "drag" else "break off"])
		if man.rescue_phase == "drag":
			prompts.append(["F", "bandage him here"])
		return
	var w = _near_mate()
	if w != null:
		prompts.append(["F", "bandage %s" % surname(w.display_name)])
		if w.is_down():
			prompts.append(["E", "drag him away"])
	elif _near_flag() != null:
		prompts.append(["F", "raise the flag"])
	elif _near_gun() != null:
		prompts.append(["F", "man the gun"])
	elif _near_body() != null:
		prompts.append(["F", "loot ammo & gear"])
		var bw = _near_body_weapon()
		if bw != null:
			var wn := str(ItemDb.T.get(bw[1].id, {}).get("name", bw[1].id))
			prompts.append(["L", "take %s" % wn])
	elif man._needs_support() and not man._supported() and contact and not man.is_moving():
		prompts.append(["C", "lie down behind the weapon"])
	if not man.open_wounds.is_empty() and man.inv.count("bandage") > 0:
		prompts.append(["B", "bandage yourself"])


func _act() -> void:
	if ride != null:
		if not ride.has_method("is_tank"):
			var g = ride
			_take_loss_of_ride()
			g.release_crewman(man)
			_take(man)
		return
	if man == null or not man.is_active():
		return
	if man.rescuing != null and man.rescue_phase == "drag":
		var w0 = man.rescuing
		man.manual_let_go()
		_treat(w0)
		return
	var w = _near_mate()
	if w != null:
		_treat(w)
		return
	var f = _near_flag()
	if f != null:
		_lend("flag")
		if not man.take_flag(f, 0, true):
			_hands_back()
		return
	var gun = _near_gun()
	if gun != null and gun.assign_crewman(man):
		_kills0 = man.kills
		_ride_kills0 = int(gun.get("kills") if "kills" in gun else 0)
		tally["kills_before"] = int(tally["kills"])
		_serve(gun)
		return
	var b = _near_body()
	if b != null:
		man._loot_body_full(b)


func _treat(w) -> void:
	if man.manual_treat(w):
		_was_down[w] = true


## He does something by himself for a moment; a step or a shot takes him back.
func _lend(what: String) -> void:
	_busy = what
	_busy_t = 0.0
	man.set_manual(false)


func _hands_back() -> void:
	if _busy == "":
		return
	_busy = ""
	man.stop_digging()
	man.leave_flag()
	man.set_manual(true)


func _at_work(delta: float) -> void:
	_busy_t += delta
	var wants: bool = ["cam_forward", "cam_back", "cam_left", "cam_right"].any(func(a): return Input.is_action_pressed(a)) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var done := false
	match _busy:
		"flag":
			done = man.flag_job == null
			if done and _busy_t > 3.0:
				tally["captured"] += 1
				_award_merit(35, 5, "FLAG CAPTURED", Color(0.54, 0.82, 0.58))
		"dig":
			done = not man.digging
		"bandage":
			if not str(man.act).begins_with("tie_") and _busy_t > 0.3:
				done = man.open_wounds.is_empty() or not man._tend_wound([], battle.sim_time) and _busy_t > 2.0
	if done or wants and _busy_t > 0.4:
		_hands_back()


## Called by the driver: the round goes down the tube.
func drop_round() -> bool:
	if man == null or not man.is_mortar():
		return false
	var why: String = man.manual_mortar(mortar_point())
	if why != "":
		_say_notice(why, 1.5)
	return why == ""


func mortar_point() -> Vector3:
	var y := deg_to_rad(battle.camera_rig.drive_yaw)
	var p: Vector3 = man.global_position + Vector3(-sin(y), 0.0, -cos(y)) * mortar_range
	return battle.terrain.on_ground(battle.clamp_to_map(p))


# ---------------------------------------------------------------- keys

## The pointer is free while a sheet lies on the screen.
func pointer() -> bool:
	return _panel != null and is_instance_valid(_panel)


func handle_input(event: InputEvent) -> bool:
	if radial_open:
		if event is InputEventKey and not event.pressed and event.keycode == KEY_T:
			close_radial(true)
			return true
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			close_radial(false)
			return true
		if event is InputEventMouseMotion:
			update_radial_hover(event.position)
			return true
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT:
				close_radial(true)
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				close_radial(false)
			return true
		return true
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if binoc_open:
			toggle_binoc(0)
			return true
		if build_mode != "":
			cancel_build()
			return true
		if map_open:
			map_open = false
			battle.sound.play_ui("click", -12.0)
			return true
		if not battle.game_over:
			battle.hud.toggle_pause_menu()
			return true
	if battle.hud.menu_open() or pointer() or battle.game_over:
		return false
	if event is InputEventKey and event.pressed and not event.echo:
		if down:
			if event.keycode == KEY_K and man != null and man.is_down():
				man._die(null)
			return true
		if ended != "" or _next != null:
			return true
		match event.keycode:
			KEY_T:
				open_radial()
				return true
			KEY_Y:
				toggle_binoc()
				return true
			KEY_J:
				cycle_build_mode()
				return true
			KEY_U:
				melee_strike()
				return true
			KEY_L:
				swap_body_weapon()
				return true
			KEY_I:
				start_inspect()
				return true
			KEY_M:
				map_open = not map_open
				battle.sound.play_ui("click", -10.0)
				return true
			KEY_F:
				_act()
				return true
			KEY_E:
				if ride != null and _tow_to != null and not ride.has_method("is_tank"):
					_tow(_tow_to)
					_tow_to = null
				elif man != null and ride == null and man.is_active():
					if man.rescuing != null:
						man.manual_let_go()
					else:
						var w = _near_mate()
						if w != null and w.is_down() and man.manual_drag(w):
							_was_down[w] = true
				return true
			KEY_B:
				if man != null and ride == null and _busy == "" and man.is_active() and not man.open_wounds.is_empty():
					if man.posture == man.Posture.PRONE:
						man.posture = man.Posture.CROUCH
					_lend("bandage")
				return true
			KEY_H:
				if man != null and ride == null and _busy == "" and man.is_active():
					_lend("dig")
					var why: String = man.order_dig(true)
					if why != "":
						_say_notice(why, 2.0)
						_hands_back()
				return true
			KEY_TAB:
				show_squad = 6.0 if show_squad <= 0.0 else 0.0
				return true
			KEY_1, KEY_2, KEY_3, KEY_4:
				if leads():
					give(["follow", "hold", "attack", "own"][event.keycode - KEY_1])
					return true
		if event.is_action_pressed("drive_tank"):
			return true
	if ended != "" or _next != null:
		if event is InputEventMouseMotion:
			battle.camera_rig.drive_look(event.relative)
		return true
	if event is InputEventMouseButton and event.pressed and man != null and ride == null and man.is_mortar() and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		mortar_range = clampf(mortar_range + (6.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -6.0), float(man.weapon.get("min_range", 50.0)) + 2.0, float(man.weapon["range"]) - 2.0)
		return true
	if map_open and event is InputEventMouseButton:
		return true
	if ride != null:
		return battle.driver.handle_input(event)
	if _busy != "" and not event is InputEventMouseMotion:
		return true
	return battle.soldier_driver.handle_input(event)


# ---------------------------------------------------------------- hit for good

func _fallen(how: String) -> void:
	if ended != "" or _next != null or battle.game_over:
		return
	_settle()
	down = false
	_busy = ""
	tally["kills_before"] = int(tally["kills"])
	battle.camera_rig.first = false
	match str(cfg.get("death", "another")):
		"another":
			tally["fallen"].append({"name": who, "how": how, "kills": int(tally["kills"])})
			var heir = _heir()
			if heir != null:
				_next = heir
				_wait = 4.5
				_say_notice("%s %s." % [who, how], 4.5)
				return
			_out_of_it("dead", how)
		"one":
			tally["fallen"].append({"name": who, "how": how, "kills": int(tally["kills"])})
			_out_of_it("dead", how)
		_:
			_out_of_it("hospital", how)


## Who goes on in his place: a comrade of the squad, else anybody near.
func _heir():
	if ride != null and is_instance_valid(ride) and ride.has_method("is_tank") and ride.is_active():
		for c in ride.crew:
			if c["alive"] and not c["out"]:
				return ride
	var best = null
	var top := INF
	for s in battle.active_soldiers(team):
		if s == man or s.riding_vehicle != null or s.manned_gun != null:
			continue
		var d: float = s.global_position.distance_to(here()) + (0.0 if s.squad_id == squad else 120.0)
		if d < top:
			top = d
			best = s
	return best


func _hand_over(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	var n = _next
	_next = null
	if not is_instance_valid(n) or not n.is_active():
		n = _heir()
		if n == null:
			_out_of_it("dead", "")
			return
	var heir_id := 0
	if n.has_method("is_tank"):
		for c in n.crew:
			if c["alive"] and not c["out"]:
				who = str(c["name"])
				for mate in mates:
					if mate.get("crew") == c:
						heir_id = int(mate.get("id", 0))
				break
		mates = mates.filter(func(m): return m.get("id") != heir_id if heir_id > 0 else m["name"] != who)
	else:
		if ride != null:
			_take_loss_of_ride()
		var same: bool = n.squad_id == squad
		role = {"rifleman": "rifle", "officer": "rifle", "assistant": "rifle", "sniper": "rifle"}.get(str(n.role), str(n.role))
		_become(n, "")
		if same:
			for mate in mates:
				if mate.get("s") == n:
					heir_id = int(mate.get("id", 0))
			mates = mates.filter(func(m): return m.get("s") != n)
		else:
			cfg["mates"] = []
			_name_mates()
	cfg["name"] = who
	tally["heir"] = {"name": who, "role": "tank" if ride != null else role, "id": heir_id}
	order["kind"] = ""
	_say_notice("You are %s now." % who, 5.0)


func _out_of_it(how: String, why: String) -> void:
	ended = how
	tally["how"] = why
	_wait = 3.0
	get_tree().create_timer(3.0).timeout.connect(_ask_to_leave)


func _ask_to_leave() -> void:
	if battle.game_over or pointer():
		return
	var v := _sheet("The battle goes on without you", "%s %s." % [who, tally["how"]] if ended == "dead" else "%s is carried to the rear. The wound will keep him out of the line for a while." % who)
	v.add_child(_button("Leave the field", true, func():
		_close_sheet()
		battle.end_battle(standing(), "The battle was fought to its end")))
	v.add_child(_button("Watch the rest", false, func():
		_close_sheet()
		battle.soldier_driver.bound = false
		battle.soldier_driver.release()
		battle.driver.tank = null
		var on = _heir()
		if on != null:
			battle.camera_rig.start_follow([on], "tank" if on.has_method("is_tank") else "man")
		battle.set_speed(2.0)))


## Who is winning, for a battle that is not watched to its end: 0, 1, or -1 when it could go either way.
func standing() -> int:
	var now := [0.0, 0.0]
	for s in battle.soldiers:
		if s.is_active():
			now[s.team] += 1.0
	for t in battle.tanks:
		if is_instance_valid(t) and t.is_active():
			now[t.team] += 7.0
	var op = battle.capture
	if op is Operation and op.kind in ["breakthrough", "defence"]:
		now[1 - op.attacker] *= [1.5, 1.05, 0.75][clampi(op.line, 0, 2)]
	if now[0] > now[1] * 1.2:
		return 0
	return 1 if now[1] > now[0] * 1.2 else -1


# ---------------------------------------------------------------- the end

func battle_over() -> void:
	_settle()
	var out := {"status": "fit", "kills": int(tally["kills"]), "obeyed": tally["obeyed"], "ignored": tally["ignored"], "warned": tally["warned"], "rescued": tally["rescued"],
		"downed": tally["downed"], "captured": tally["captured"], "secs": int(tally["secs"]), "fallen": tally["fallen"], "winner": battle.winner, "how": str(tally.get("how", "")), "heir": tally.get("heir", {}), "mates": [],
		"merit": merit, "missions_done": int(tally["missions_done"]), "missions_failed": int(tally["missions_failed"]), "trust_delta": int(tally["trust_delta"])}
	if ended != "":
		out["status"] = ended
	elif down:
		out["status"] = "hospital"
	elif tally["downed"] > 0:
		out["status"] = "hurt"
	for m in mates:
		var present := is_instance_valid(m.get("s"))
		if not present and not m.has("crew") and not m.get("confirmed_dead", false):
			continue
		out["mates"].append({"id": m.get("id", 0), "name": m["name"], "role": m["role"],
			"alive": mate_alive(m), "kills": int(m["s"].kills) if present else 0,
			"rescues": m.get("rescues", 0), "wounds": m.get("wounds", 0) + int(present and m["s"].is_down())})
	if get_tree().has_meta("front_battle"):
		get_tree().get_meta("front_battle")["soldier_outcome"] = out
	if battle.headless_test:
		return
	get_tree().create_timer(3.0).timeout.connect(_after_action.bind(out))


func _after_action(o: Dictionary) -> void:
	_close_sheet()
	var won: int = -1 if battle.winner < 0 else int(battle.winner == team)
	var v := _sheet(["The field is lost", "The field is ours", "Nobody won today"][won], battle.end_reason)
	var dead: Array = o["mates"].filter(func(m): return not m["alive"])
	for p in [["Enemies put out of action", str(o["kills"])], ["Orders carried out", "%d of %d" % [o["obeyed"], o["obeyed"] + o["ignored"]]], ["Field Merit earned", "+%d" % int(o.get("merit", 0))], ["Squad tasks completed", str(int(o.get("missions_done", 0)))], ["Comrades you saved", str(o["rescued"])], ["Flags raised", str(o["captured"])]]:
		if p[1] == "0 of 0":
			continue
		var h := HBoxContainer.new()
		var a := UiKit.label(p[0], 17, UiKit.C_DIM)
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(a)
		h.add_child(UiKit.label(p[1], 17))
		v.add_child(h)
	for f in o["fallen"]:
		v.add_child(UiKit.label("%s %s." % [f["name"], f["how"]], 16, UiKit.C_BAD))
	if not dead.is_empty():
		var l := UiKit.label("Missing from the squad: " + ", ".join(dead.map(func(m): return surname(m["name"]))), 16, UiKit.C_BAD)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 440
		v.add_child(l)
	v.add_child(_button("Carry on", true, func(): battle.go_to_menu()))


func _sheet(head: String, text: String) -> VBoxContainer:
	_close_sheet()
	_panel = UiKit.panel(0.92)
	var v := UiKit.vbox(12)
	_panel.add_child(v)
	v.add_child(UiKit.title(head, 28))
	var l := UiKit.label(text, 17, UiKit.C_DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 440
	v.add_child(l)
	battle.hud.add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	return v


func _button(text: String, strong: bool, what: Callable) -> Button:
	var b: Button = UiKit.accent_button(text, 17, 300.0) if strong else UiKit.button(text, 17, 300.0)
	b.pressed.connect(what)
	return b


func _close_sheet() -> void:
	if pointer():
		_panel.queue_free()
	_panel = null


# ---------------------------------------------------------------- for the others

func _say_notice(text: String, secs: float) -> void:
	notice = text
	notice_t = secs


## Somebody is on his feet again. If it was the player's doing he is thanked for it.
func on_recovered(s, by) -> void:
	for mate in mates:
		if mate.get("s") == by:
			mate["rescues"] = int(mate.get("rescues", 0)) + 1
		if mate.get("s") == s:
			mate["wounds"] = int(mate.get("wounds", 0)) + 1
	if by == man and s != man:
		tally["rescued"] += 1
		_award_merit(30, 4, "COMRADE SAVED", Color(0.54, 0.82, 0.58))
		speak(s, THANKS.pick_random() % surname(who), 4)


## An enemy the player can see with his own eyes is drawn, whether or not the side has reported him yet.
func sees(e) -> bool:
	var cam: Camera3D = battle.camera_rig.cam
	if cam == null or not cam.is_inside_tree():
		return false
	var at: Vector3 = e.global_position + Vector3(0.0, 0.7, 0.0)
	var from := cam.global_position
	var far := from.distance_to(at)
	if far > 260.0 or (at - from).dot(-cam.global_transform.basis.z) < far * 0.55:
		return false
	return battle.has_los(from, at)


func phase() -> String:
	var op = battle.capture
	if battle.game_over:
		return "It is over"
	if not contact:
		return "The march up"
	if op is Operation:
		match op.kind:
			"breakthrough", "defence":
				return ("Attack on line %s" if op.attacker == team else "Defence of line %s") % "ABC"[clampi(op.line, 0, 2)]
			"meeting":
				return "Meeting engagement"
	return "In contact"


func clock() -> float:
	return float(battle.capture.clock) if battle.capture is Operation else -1.0
