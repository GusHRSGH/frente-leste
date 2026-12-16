extends Node3D
## Battle controller for Milestone 1: squad vs squad in a village.
## Owns the map, cover map, soldiers, visibility (fog of war), shooting and player input.
##
## Command-line (after "--"):
##   --autobattle      both sides AI, prints a summary and quits (headless testing)
##   --seconds=N       autobattle duration in simulated seconds (default 240)
##   --seed=N          fixed random seed
##   --play-soviet     player controls the Soviet squad
##   --test-orders     at 1 s, select the player squad and order it into the village
##   --shots=a,b,c     save screenshots at these simulated seconds, then quit
##   --cam=x,z,dist,yaw  initial camera placement

const NavGrid = preload("res://scripts/world/nav_grid.gd")
const CoverMap = preload("res://scripts/world/cover_map.gd")
const Village = preload("res://scripts/world/village.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const Soldier = preload("res://scripts/units/soldier.gd")
const Commander = preload("res://scripts/ai/squad_commander.gd")
const CameraRig = preload("res://scripts/camera_rig.gd")
const Hud = preload("res://scripts/ui/hud.gd")
const Fx = preload("res://scripts/fx/fx.gd")
const Overlay = preload("res://scripts/ui/overlay.gd")
const Sound = preload("res://scripts/fx/sound.gd")
const Grenade = preload("res://scripts/combat/grenade.gd")

const MASK_WORLD := 1
const MASK_UNITS := 2
const FACTION_IDS := ["germany", "soviet"]

var grid
var cover
var terrain
var squad_count := 3
const MAP_HALF := 150.0
const VIEW_RANGE := 90.0
const SPAWN_X := 135.0
const LANES := [-45.0, 0.0, 45.0]
var fx
var sound
var hud
var camera_rig
var world_root: Node3D
var units_root: Node3D
var soldiers: Array = []
var weapons: Dictionary = {}
var factions: Dictionary = {}
var grenade_defs: Dictionary = {}
var live_grenades: Array = []
var last_team_grenade := [-100.0, -100.0]
var covering_fire_until := [-100.0, -100.0]
var _rescue_timer := 0.0
var player_team := 0
var autobattle := false
var autobattle_seconds := 240.0
var sim_time := 0.0
var visible_to: Array = [{}, {}]
var last_known: Array = [{}, {}]
var vis_timer := 0.0
var commanders: Array = []
var selected: Array = []
var event_log: Array = []
var ready_done := false
var game_over := false
var winner := -1
var stats := {"shots": [0, 0], "hits": [0, 0], "kills": [0, 0], "fled": [0, 0], "engaged": [0, 0], "covered": [0, 0], "grenades": [0, 0], "blasts": [0, 0], "throwbacks": [0, 0], "gkills": [0, 0], "gwounds": [0, 0], "downed": [0, 0], "rescued": [0, 0], "bled_out": [0, 0], "surrendered": [0, 0]}
var _dragging := false
var _drag_start := Vector2.ZERO
var _space: PhysicsDirectSpaceState3D
var test_orders := false
var test_grenade := false
var test_rescue := false
var test_vault := false
var _orders_sent := false
var shot_times: Array = []
var shot_dir := "user://"
var cam_override := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	randomize()
	for a in OS.get_cmdline_user_args():
		if a == "--autobattle":
			autobattle = true
		elif a.begins_with("--seconds="):
			autobattle_seconds = float(a.get_slice("=", 1))
		elif a.begins_with("--seed="):
			seed(int(a.get_slice("=", 1)))
		elif a == "--play-soviet":
			player_team = 1
		elif a == "--test-orders":
			test_orders = true
		elif a == "--test-grenade":
			test_grenade = true
		elif a == "--test-rescue":
			test_rescue = true
		elif a == "--test-vault":
			test_vault = true
		elif a.begins_with("--shots="):
			for t in a.get_slice("=", 1).split(","):
				shot_times.append(float(t))
		elif a.begins_with("--shot-dir="):
			shot_dir = a.get_slice("=", 1)
		elif a.begins_with("--cam="):
			cam_override = a.get_slice("=", 1)
	weapons = _load_json("res://data/weapons.json")
	factions = _load_json("res://data/factions.json")
	grenade_defs = _load_json("res://data/grenades.json")

	world_root = Node3D.new()
	world_root.name = "World"
	world_root.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world_root)
	_setup_environment()
	terrain = Terrain.new()
	terrain.generate(1941)
	terrain.build(world_root)
	grid = NavGrid.new()
	Village.new().build(world_root, grid, terrain)
	grid.apply_terrain(terrain)
	units_root = Node3D.new()
	units_root.name = "Units"
	world_root.add_child(units_root)
	fx = Fx.new()
	fx.name = "Fx"
	world_root.add_child(fx)
	sound = Sound.new()
	sound.name = "Sound"
	world_root.add_child(sound)
	camera_rig = CameraRig.new()
	add_child(camera_rig)
	camera_rig.position = Vector3(-115.0 if player_team == 0 else 115.0, 0.0, 0.0)
	camera_rig.distance = 75.0
	camera_rig.terrain = terrain
	if cam_override != "":
		var c := cam_override.split(",")
		camera_rig.position = Vector3(float(c[0]), 0.0, float(c[1]))
		camera_rig.distance = float(c[2])
		if c.size() > 3:
			camera_rig.yaw = float(c[3])
	hud = Hud.new()
	hud.battle = self
	add_child(hud)
	var overlay = Overlay.new()
	overlay.battle = self
	add_child(overlay)

	# Physics bodies need a couple of frames before rays can hit them.
	await get_tree().physics_frame
	await get_tree().physics_frame
	_space = get_world_3d().direct_space_state
	cover = CoverMap.new()
	cover.build(_space, grid, terrain)
	_spawn_team(0)
	_spawn_team(1)
	for sq in range(squad_count):
		var enemy_ai = Commander.new(self, 1 - player_team, sq)
		if not autobattle:
			enemy_ai.timer = 10.0 + sq * 4.0  # the enemy waits a little before moving out
		commanders.append(enemy_ai)
		if autobattle:
			commanders.append(Commander.new(self, player_team, sq))
	log_event("Cover points generated from map geometry: %d" % cover.points.size())
	log_event("You command a %s platoon (3 squads). The enemy is somewhere to the %s." % [
		team_name(player_team), "east" if player_team == 0 else "west"])
	ready_done = true
	if autobattle:
		_self_test()
	elif not test_orders and shot_times.is_empty():
		# Deployment phase: the battle starts paused so the player can place the squad.
		get_tree().paused = true
		hud.set_paused(true, "DEPLOYMENT - give orders, then press SPACE to start")


func _load_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	var data = JSON.parse_string(f.get_as_text())
	return data if data is Dictionary else {}


func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.36, 0.38, 0.40)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.58, 0.64)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.40, 0.42, 0.45)
	env.fog_density = 0.0011
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.85
	env.adjustment_contrast = 1.08
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -35.0, 0.0)
	sun.light_color = Color(0.9, 0.92, 1.0)
	sun.light_energy = 0.9
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 260.0
	add_child(sun)


func _spawn_team(team: int) -> void:
	var f: Dictionary = factions[FACTION_IDS[team]]
	var squad: Array = f["squad"]
	var x := -SPAWN_X if team == 0 else SPAWN_X
	var used := {}
	for sq in range(squad_count):
		var lane: float = LANES[sq]
		for i in range(squad.size()):
			var slot: Dictionary = squad[i]
			var z := lane + (i - squad.size() / 2.0) * 2.4
			var pos := Vector3(x + randf_range(-1.5, 1.5) + (i % 2) * 2.0 * signf(-x), 0.0, z)
			pos = grid.cell_to_world(grid.nearest_walkable(grid.world_to_cell(pos)))
			pos.y = terrain.h(pos)
			var s = Soldier.new()
			s.name = "%s_%d_%d" % [FACTION_IDS[team], sq, i]
			s.squad_id = sq
			units_root.add_child(s)
			s.setup(self, team, i, f, slot, weapons[slot["weapon"]], _make_name(f, slot, used), pos)
			soldiers.append(s)


func squad_name(team: int, sq: int) -> String:
	var names: Array = factions[FACTION_IDS[team]].get("squad_names", ["1st Squad", "2nd Squad", "3rd Squad"])
	return names[sq] if sq < names.size() else "Squad %d" % (sq + 1)


func squad_members(team: int, sq: int) -> Array:
	var out: Array = []
	for s in soldiers:
		if s.team == team and s.squad_id == sq and s.is_active():
			out.append(s)
	return out


## Where the mouse points on the ground (real terrain, not a flat plane).
func mouse_ground(pos: Vector2):
	var cam: Camera3D = camera_rig.cam
	var from := cam.project_ray_origin(pos)
	var dir := cam.project_ray_normal(pos)
	if _space != null:
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * 600.0, MASK_WORLD)
		var hit := _space.intersect_ray(q)
		if not hit.is_empty():
			return hit["position"]
	if absf(dir.y) < 0.001:
		return null
	return from + dir * (-from.y / dir.y)


func _make_name(f: Dictionary, slot: Dictionary, used: Dictionary) -> String:
	var ranks: Dictionary = f["ranks"]
	var rank: String = ranks["officer"] if slot["role"] == "officer" else ranks["default"]
	var firsts: Array = f["first_names"]
	var lasts: Array = f["last_names"]
	for i in range(50):
		var nm := "%s %s %s" % [rank, firsts.pick_random(), lasts.pick_random()]
		if not used.has(nm):
			used[nm] = true
			return nm
	return "%s %d" % [rank, used.size()]


# ---------------------------------------------------------------- queries used by soldiers & AI

func team_name(team: int) -> String:
	return factions[FACTION_IDS[team]]["display"]


func enemy_side_x(team: int) -> float:
	return SPAWN_X - 5.0 if team == 0 else -(SPAWN_X - 5.0)


func clamp_to_map(p: Vector3) -> Vector3:
	var lim := MAP_HALF - 1.5
	return Vector3(clampf(p.x, -lim, lim), 0.0, clampf(p.z, -lim, lim))


func active_soldiers(team: int) -> Array:
	var out: Array = []
	for s in soldiers:
		if s.team == team and s.is_active():
			out.append(s)
	return out


func has_los(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, MASK_WORLD)
	return _space.intersect_ray(q).is_empty()


func is_visible_to(team: int, e) -> bool:
	return visible_to[team].has(e)


func visible_enemies(team: int) -> Array:
	var out: Array = []
	for e in visible_to[team].keys():
		if is_instance_valid(e) and e.is_active():
			out.append(e)
	return out


## Positions of enemies this team has seen or heard in the last 20 seconds.
func threat_positions(team: int) -> Array:
	var out: Array = []
	var lk: Dictionary = last_known[team]
	for e in lk.keys():
		if not is_instance_valid(e) or not e.is_active():
			continue
		var info: Dictionary = lk[e]
		if sim_time - float(info["time"]) < 20.0:
			out.append(info["pos"])
	return out


func latest_threat_pos(team: int, from: Vector3, max_range: float, max_age := 12.0):
	var best = null
	var best_t := -INF
	var lk: Dictionary = last_known[team]
	for e in lk.keys():
		if not is_instance_valid(e) or not e.is_active():
			continue
		var info: Dictionary = lk[e]
		var t := float(info["time"])
		var p: Vector3 = info["pos"]
		if sim_time - t < max_age and t > best_t and from.distance_to(p) < max_range:
			best_t = t
			best = p
	return best


## Nearest dead soldier carrying ammo this soldier can use.
func find_ammo_body(s, r: float):
	var best = null
	var best_d := r
	for o in soldiers:
		if not o.is_dead() or o.total_ammo() <= 0 or o.ammo_type() != s.ammo_type():
			continue
		var d: float = o.global_position.distance_to(s.global_position)
		if d < best_d:
			best_d = d
			best = o
	return best


func friend_near(s, pos: Vector3, r: float) -> bool:
	for o in soldiers:
		if o == s or o.team != s.team or not o.is_active():
			continue
		if o.global_position.distance_to(pos) < r:
			return true
	return false


func officer_near(s, r: float) -> bool:
	for o in soldiers:
		if o != s and o.team == s.team and o.role == "officer" and o.is_active():
			if o.global_position.distance_to(s.global_position) < r:
				return true
	return false


func time_string() -> String:
	return "%02d:%02d" % [int(sim_time) / 60, int(sim_time) % 60]


func log_event(text: String) -> void:
	var line := "[%s] %s" % [time_string(), text]
	event_log.append(line)
	if autobattle:
		print(line)


# ---------------------------------------------------------------- simulation

func _physics_process(delta: float) -> void:
	if not ready_done or get_tree().paused:
		return
	sim_time += delta
	vis_timer -= delta
	if vis_timer <= 0.0:
		vis_timer = 0.25
		_update_visibility()
	for c in commanders:
		c.update(delta)
	_rescue_timer -= delta
	if _rescue_timer <= 0.0:
		_rescue_timer = 1.0
		_assign_rescues()
	for s in soldiers:
		if s.is_active() and not threat_positions(s.team).is_empty() and Engine.get_physics_frames() % 15 == 0:
			stats["engaged"][s.team] += 1
			if s.current_cover() != null:
				stats["covered"][s.team] += 1
	if test_orders and not _orders_sent and sim_time > 1.0:
		_orders_sent = true
		_select(active_soldiers(player_team), false)
		_command(camera_rig.cam.unproject_position(Vector3(-15.0, 0.0, 2.0)))
		Input.warp_mouse(camera_rig.cam.unproject_position(Vector3(-19.0, 0.0, 6.0)))
		print("[test] ordered %d soldiers; moving: %d" % [selected.size(), selected.filter(func(x): return x.is_moving()).size()])
	if test_grenade and not _orders_sent and sim_time > 0.5:
		_orders_sent = true
		var s0 = active_soldiers(player_team)[3]
		var ok: bool = s0.start_throw(s0.global_position + Vector3(14.0, 0.0, 1.0), true)
		print("[test] grenade throw started: %s" % ok)
	if test_vault and not _orders_sent and sim_time > 0.5:
		_orders_sent = true
		var v = active_soldiers(player_team)[0]
		v.global_position = Vector3(-20.5, 0.0, 1.5)
		v.order_move(Vector3(-20.5, 0.0, 6.5), false, true)
		v.say("grenade_incoming", false)
		print("[test] vault path: %s" % v.path)
	if test_rescue and not _orders_sent and sim_time > 0.5:
		_orders_sent = true
		var w = active_soldiers(player_team)[2]
		w.global_position += Vector3(6.0, 0.0, 0.0)
		w._go_down(null)
		print("[test] %s is down: %s" % [w.display_name, w.is_down()])
	if not game_over:
		_check_end()
	if autobattle and (sim_time >= autobattle_seconds or (game_over and sim_time > 1.0)):
		_finish_autobattle()


func _update_visibility() -> void:
	for team in range(2):
		var vis := {}
		var mine := active_soldiers(team)
		for e in active_soldiers(1 - team):
			var firing: bool = sim_time - e.last_fired_time < 1.0
			for s in mine:
				var d: float = s.global_position.distance_to(e.global_position)
				var r: float = VIEW_RANGE * e.concealment_factor()
				if s.role == "sniper":
					r *= 1.5  # telescopic sight
				if firing:
					r = maxf(r, 220.0)
				if d > r:
					continue
				var eye: Vector3 = s.observer_eye()
				if has_los(eye, e.head_position()) or has_los(eye, e.aim_point()):
					vis[e] = true
					break
			if vis.has(e):
				last_known[team][e] = {"pos": e.global_position, "time": sim_time}
		visible_to[team] = vis
	for e in soldiers:
		if e.team != player_team:
			e.set_seen(autobattle or e.is_dead() or visible_to[player_team].has(e))


## Someone shot near a soldier of listener_team: they now roughly know where the shooter is.
func report_heard(listener_team: int, shooter) -> void:
	var lk: Dictionary = last_known[listener_team]
	if lk.has(shooter) and sim_time - float(lk[shooter]["time"]) < 0.5:
		return
	var noise := Vector3(randf_range(-3.0, 3.0), 0.0, randf_range(-3.0, 3.0))
	if visible_to[listener_team].has(shooter):
		noise = Vector3.ZERO
	lk[shooter] = {"pos": shooter.global_position + noise, "time": sim_time}


func fire_shot(shooter, origin: Vector3, aim: Vector3, spread_deg: float) -> void:
	var w: Dictionary = shooter.weapon
	var dir := (aim - origin).normalized()
	var yaw := deg_to_rad(randfn(0.0, spread_deg))
	var pitch := deg_to_rad(randfn(0.0, spread_deg * 0.6))
	dir = dir.rotated(Vector3.UP, yaw)
	var right := dir.cross(Vector3.UP)
	if right.length() > 0.01:
		dir = dir.rotated(right.normalized(), pitch)
	var end := origin + dir * float(w["range"])
	var excl: Array[RID] = []
	for s in soldiers:
		if s.team == shooter.team:
			excl.append(s.get_rid())
	var q := PhysicsRayQueryParameters3D.create(origin, end, MASK_WORLD | MASK_UNITS, excl)
	var hit := _space.intersect_ray(q)
	var impact := end
	var victim = null
	stats["shots"][shooter.team] += 1
	if not hit.is_empty():
		impact = hit["position"]
		var c = hit["collider"]
		if c is Soldier and c.is_alive():
			victim = c
	if victim != null:
		stats["hits"][shooter.team] += 1
		# Hit location: head kills, torso may kill, limbs wound.
		var head: bool = impact.y > victim.global_position.y + victim.body_height() - 0.3
		var dmg := float(w["damage"])
		if not head:
			dmg *= randf_range(0.2, 0.45) if randf() < 0.4 else randf_range(0.55, 1.0)
		victim.take_hit(dmg, head, shooter)
		fx.blood_spray(impact, dir)
	elif not hit.is_empty():
		fx.impact(impact)
		if randf() < 0.4:
			sound.play("impact", impact, -10.0)
	sound.shot(w.get("type", "rifle"), origin)
	fx.muzzle_flash(origin + dir * 0.6)
	for s in soldiers:
		if s.team == shooter.team or not s.is_active() or s == victim:
			continue
		var d := _dist_point_segment(s.aim_point(), origin, impact)
		if d < 2.5:
			s.add_suppression(float(w["suppression"]) * (1.0 - d / 2.5), origin)
			if s.team == player_team and d < 1.5:
				sound.near_miss(s.aim_point())
			report_heard(s.team, shooter)
	if victim != null:
		report_heard(victim.team, shooter)
	fx.tracer(origin, impact)


func _dist_point_segment(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


func on_soldier_died(s, killer) -> void:
	if killer != null and is_instance_valid(killer) and killer.team == s.team:
		log_event("%s killed by friendly grenade" % s.display_name)
		killer = null
	elif killer != null and is_instance_valid(killer):
		stats["kills"][killer.team] += 1
		killer.on_kill()
		log_event("%s killed by %s" % [s.display_name, killer.display_name])
	else:
		log_event("%s killed" % s.display_name)
	fx.blood_pool(s.global_position)
	selected.erase(s)
	s.selected = false
	for o in soldiers:
		if o.team == s.team and o != s:
			o.on_friend_died(s)


func on_soldier_down(s, by) -> void:
	stats["downed"][s.team] += 1
	if by != null and is_instance_valid(by) and by.team != s.team:
		by.on_kill()
	log_event("%s is down!" % s.display_name)
	selected.erase(s)
	s.selected = false
	for o in soldiers:
		if o.team == s.team and o != s and o.is_active() and o.global_position.distance_to(s.global_position) < 25.0:
			o.morale -= 5.0


## A prisoner talks: his comrades' current positions become known to the captors.
func on_soldier_surrendered(s) -> void:
	stats["surrendered"][s.team] += 1
	selected.erase(s)
	s.selected = false
	log_event("%s surrenders!" % s.display_name)
	var captors: int = 1 - s.team
	var n := 0
	for e in active_soldiers(s.team):
		last_known[captors][e] = {"pos": e.global_position, "time": sim_time}
		n += 1
	if n > 0:
		log_event("The prisoner talks: %d enemy positions revealed" % n)
	for o in active_soldiers(s.team):
		if o.global_position.distance_to(s.global_position) < 30.0:
			o.morale -= 4.0


func request_covering_fire(team: int) -> void:
	covering_fire_until[team] = sim_time + 10.0


## Each wounded man without help gets the nearest comrade able to go (with some hesitation).
func _assign_rescues() -> void:
	for d in soldiers:
		if not d.is_down() or d.rescuer != null:
			continue
		var best = null
		var best_d := 25.0
		for s in active_soldiers(d.team):
			if not s.can_rescue():
				continue
			var dist: float = s.global_position.distance_to(d.global_position)
			if s.role == "medic" and dist < 45.0:
				dist = 0.0  # this is his job
			if s.role == "mg" or s.role == "sniper":
				dist += 10.0  # the gunner keeps the gun firing if anyone else can go
			if dist < best_d:
				best_d = dist
				best = s
		if best != null and (best.role == "medic" or randf() < 0.6):
			best.start_rescue(d)
	# Medics also bandage walking wounded when it is quiet around them.
	for m in soldiers:
		if m.role != "medic" or not m.can_rescue() or m.suppression > 20.0:
			continue
		var pick = null
		var pick_d := 20.0
		for w in active_soldiers(m.team):
			if w == m or w.rescuer != null or w.health >= w.max_health * 0.75:
				continue
			var dist: float = m.global_position.distance_to(w.global_position)
			if dist < pick_d:
				pick_d = dist
				pick = w
		if pick != null:
			m.start_patch(pick)


func on_soldier_fled(s) -> void:
	stats["fled"][s.team] += 1
	log_event("%s fled the battlefield" % s.display_name)
	selected.erase(s)
	s.selected = false


func _check_end() -> void:
	for team in range(2):
		if active_soldiers(team).is_empty():
			game_over = true
			winner = 1 - team
			log_event("%s squad is destroyed or routed. %s win." % [team_name(team), team_name(winner)])
			var msg := "VICTORY" if winner == player_team else "DEFEAT"
			hud.show_end("%s  -  press R to restart" % msg)
			return


# ---------------------------------------------------------------- headless testing

func _process(_delta: float) -> void:
	if shot_times.is_empty() or not ready_done:
		return
	if sim_time >= float(shot_times[0]):
		shot_times.pop_front()
		var img := get_viewport().get_texture().get_image()
		var path := "%s/shot_%03d.png" % [shot_dir, int(sim_time)]
		img.save_png(path)
		print("[test] screenshot %s" % path)
		if shot_times.is_empty():
			get_tree().quit()


func _self_test() -> void:
	var p: PackedVector3Array = grid.find_path(Vector3(-34, 0, 0), Vector3(34, 0, 0))
	print("[test] path west->east: %d waypoints" % p.size())
	var inside: PackedVector3Array = grid.find_path(Vector3(-34, 0, 0), Vector3(-12.5, 0, -10.5))
	var over: PackedVector3Array = grid.find_path(Vector3(-20.5, 0, 1.5), Vector3(-20.5, 0, 5.5))
	var climbs := 0
	for q in over:
		if grid.is_vault(grid.world_to_cell(q)):
			climbs += 1
	print("[test] path over low wall: %d waypoints, %d on the wall" % [over.size(), climbs])
	print("[test] path into house A: %d waypoints" % inside.size())
	var high := 0
	for cp in cover.points:
		if cp.high.has(true):
			high += 1
	print("[test] cover points: %d (with high cover: %d)" % [cover.points.size(), high])


func _finish_autobattle() -> void:
	set_physics_process(false)
	print("==== AUTOBATTLE SUMMARY (%.0f s simulated) ====" % sim_time)
	for team in range(2):
		print("%-10s alive %d | shots %d | hits %d | kills %d | fled %d | downed %d, rescued %d, bled out %d, surrendered %d" % [
			team_name(team), active_soldiers(team).size(), stats["shots"][team], stats["hits"][team],
			stats["kills"][team], stats["fled"][team], stats["downed"][team], stats["rescued"][team], stats["bled_out"][team], stats["surrendered"][team]])
	for team in range(2):
		var e: int = stats["engaged"][team]
		print("%-10s time in cover while enemy known: %d%% | grenades thrown %d, blasts %d, thrown back %d, killed %d, hurt %d" % [
			team_name(team), 100 * stats["covered"][team] / maxi(e, 1), stats["grenades"][team], stats["blasts"][team], stats["throwbacks"][team], stats["gkills"][team], stats["gwounds"][team]])
	for s in soldiers:
		if s.is_active():
			print("  %-28s %-6s pos(%5.1f,%5.1f) %-14s morale %3d ammo %d/%d visible_foes %d threats %d" % [
				s.display_name, s.role, s.global_position.x, s.global_position.z, s.status_text(), int(s.morale),
				s.ammo_mag, s.ammo_reserve, visible_enemies(s.team).size(), threat_positions(s.team).size()])
	print("winner: %s" % (team_name(winner) if winner >= 0 else "none (time limit)"))
	get_tree().quit()


# ---------------------------------------------------------------- player input

func _unhandled_input(event: InputEvent) -> void:
	if not ready_done or autobattle:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE:
				get_tree().paused = not get_tree().paused
				hud.set_paused(get_tree().paused)
			KEY_Z:
				_set_posture(Soldier.Posture.STAND)
			KEY_X:
				_set_posture(Soldier.Posture.CROUCH)
			KEY_C:
				_set_posture(Soldier.Posture.PRONE)
			KEY_V:
				_set_posture(-1)
			KEY_H:
				var all_hold := true
				for s in selected:
					all_hold = all_hold and s.hold_position
				for s in selected:
					s.hold_position = not all_hold
			KEY_F1:
				hud.toggle_help()
			KEY_R:
				get_tree().paused = false
				get_tree().reload_current_scene()
			KEY_ESCAPE:
				_select([], false)
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9:
				_select_by_number(event.keycode - KEY_1, event.shift_pressed)
			KEY_QUOTELEFT:
				_select(active_soldiers(player_team), false)
			KEY_G:
				_order_grenade(get_viewport().get_mouse_position())
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_dragging = true
				_drag_start = event.position
			else:
				_dragging = false
				hud.set_drag(Rect2(), false)
				if _drag_start.distance_to(event.position) < 6.0:
					_click_select(event.position, event.shift_pressed)
				else:
					_box_select(Rect2(_drag_start, event.position - _drag_start).abs(), event.shift_pressed)
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_command(event.position)
	elif event is InputEventMouseMotion and _dragging:
		hud.set_drag(Rect2(_drag_start, event.position - _drag_start).abs(), true)


var _last_number := -1
var _last_number_time := -10.0


## Number keys select a soldier; pressing the same number twice centres the camera on him.
## Keys 1-3 select a whole squad; pressing twice centres the camera on it.
func _select_by_number(i: int, add: bool) -> void:
	if i >= squad_count:
		return
	var men := squad_members(player_team, i)
	if men.is_empty():
		return
	var now := Time.get_ticks_msec() / 1000.0
	if _last_number == i and now - _last_number_time < 0.4:
		var c := Vector3.ZERO
		for m in men:
			c += m.global_position
		c /= men.size()
		camera_rig.position = Vector3(c.x, 0.0, c.z)
	_last_number = i
	_last_number_time = now
	_select(men, add)


func _set_posture(p: int) -> void:
	for s in selected:
		s.forced_posture = p


func _select(list: Array, add: bool) -> void:
	if not add:
		for s in selected:
			s.selected = false
		selected.clear()
	for s in list:
		if not selected.has(s):
			selected.append(s)
			s.selected = true


func _screen_pick(pos: Vector2, team: int, only_seen: bool):
	var cam: Camera3D = camera_rig.cam
	var best = null
	var best_d := 30.0
	for s in soldiers:
		if s.team != team or not s.is_active():
			continue
		if only_seen and not s.seen:
			continue
		if cam.is_position_behind(s.aim_point()):
			continue
		var d := cam.unproject_position(s.aim_point()).distance_to(pos)
		if d < best_d:
			best_d = d
			best = s
	return best


func _click_select(pos: Vector2, add: bool) -> void:
	var s = _screen_pick(pos, player_team, false)
	_select([s] if s != null else [], add)


func _box_select(rect: Rect2, add: bool) -> void:
	var cam: Camera3D = camera_rig.cam
	var list: Array = []
	for s in active_soldiers(player_team):
		if not cam.is_position_behind(s.aim_point()) and rect.has_point(cam.unproject_position(s.aim_point())):
			list.append(s)
	_select(list, add)


func _command(pos: Vector2) -> void:
	if selected.is_empty():
		return
	var enemy = _screen_pick(pos, 1 - player_team, true)
	if enemy != null:
		for s in selected:
			s.focus_target = enemy
		log_event("Focus fire on %s" % enemy.display_name)
		return
	var g = mouse_ground(pos)
	if g == null:
		return
	var point := clamp_to_map(g)
	fx.move_marker(terrain.on_ground(point))
	var n := selected.size()
	var cols := ceili(sqrt(n)) if n <= 12 else 6
	for i in range(n):
		var s = selected[i]
		var off := Vector3((i % cols - (cols - 1) * 0.5) * 2.2, 0.0, (i / cols - (n - 1) / cols * 0.5) * 2.2)
		s.focus_target = null
		s.order_move(clamp_to_map(point + off), true, true)


# ---------------------------------------------------------------- grenades

func grenade_def_for(s) -> Dictionary:
	return grenade_defs.get(s.faction.get("grenade", ""), {})


## A team throws at most one grenade every few seconds (squad discipline,
## and so a whole squad never empties its pouches at the same target).
func team_may_throw(team: int) -> bool:
	return sim_time - last_team_grenade[team] > 5.0


## Plan an arc from the thrower's hand to `to`. Returns the flight time, or -1.0 if blocked.
func plan_throw(s, to: Vector3) -> float:
	to = terrain.on_ground(to)
	var from: Vector3 = s.global_position + Vector3(0.0, 1.7, 0.0)
	var d := from.distance_to(to)
	for t in [0.75 + d * 0.035, 1.0 + d * 0.05, 1.3 + d * 0.06]:
		if Grenade.arc_clear(self, from, to, t):
			return t
	return -1.0


func spawn_grenade(s, to: Vector3, flight_time: float) -> void:
	to = terrain.on_ground(to)
	var gd := grenade_def_for(s)
	var from: Vector3 = s.global_position + Vector3(0.0, 1.7, 0.0)
	var g = Grenade.new()
	world_root.add_child(g)
	var fuse: float = float(gd.get("fuse", 4.0)) + randf_range(-0.3, 0.3)
	g.setup(self, gd, s, from, Grenade.launch_velocity(from, to, flight_time), fuse)
	live_grenades.append(g)
	last_team_grenade[s.team] = sim_time
	stats["grenades"][s.team] += 1


## Shot while winding up: the pin is already out and the grenade drops at his feet.
func drop_grenade(s) -> void:
	var gd := grenade_def_for(s)
	var from: Vector3 = s.global_position + Vector3(0.0, 1.2, 0.0)
	var g = Grenade.new()
	world_root.add_child(g)
	var v := Vector3(randf_range(-1.0, 1.0), 0.5, randf_range(-1.0, 1.0))
	g.setup(self, gd, s, from, v, float(gd.get("fuse", 4.0)) * randf_range(0.5, 0.9))
	live_grenades.append(g)
	log_event("%s drops his grenade!" % s.display_name)


func grenade_landed(g) -> void:
	var p: Vector3 = g.global_position
	var nearest := INF
	for s in soldiers:
		if s.is_active() and s.team != g.team:
			nearest = minf(nearest, s.global_position.distance_to(p))
	if autobattle and OS.get_cmdline_user_args().has("--log-grenades"):
		print("[grenade] landed %.1f m from nearest enemy" % nearest)
	for s in soldiers:
		if not s.is_active():
			continue
		var d: float = s.global_position.distance_to(p)
		if d > 9.0:
			continue
		# They notice it if they can see it land, or it is right next to them.
		if d < 3.0 or has_los(s.observer_eye(), p + Vector3(0.0, 0.2, 0.0)):
			s.notice_grenade(g)


func explode(g) -> void:
	live_grenades.erase(g)
	var p: Vector3 = g.global_position + Vector3(0.0, 0.15, 0.0)
	var gd: Dictionary = g.def
	var radius := float(gd.get("radius", 9.0))
	var sup_r := float(gd.get("suppress_radius", 16.0))
	var thrower = g.thrower if is_instance_valid(g.thrower) else null
	fx.explosion(p)
	sound.play("explosion", p, 6.0)
	stats["blasts"][g.team] += 1
	for s in soldiers.duplicate():
		if not s.is_active() and not s.is_down():
			continue
		var d: float = s.global_position.distance_to(p)
		if d > sup_r:
			continue
		# Walls stop blast and fragments: count how much of the body is exposed.
		var exposed := 0.0
		for q in [s.head_position(), s.aim_point(), s.global_position + Vector3(0.0, 0.2, 0.0)]:
			if has_los(p, q):
				exposed += 1.0 / 3.0
		var sup := 95.0 * (1.0 - d / sup_r)
		s.add_suppression(sup * (0.5 + 0.5 * exposed), p)
		if exposed <= 0.0 or d > radius:
			continue
		var dmg := float(gd.get("damage", 180.0)) * pow(1.0 - d / radius, 2.0) * exposed
		if s.posture == Soldier.Posture.PRONE and d > 1.5:
			dmg *= 0.45  # fragments fly up and out; lying flat is the drill
		s.take_blast(dmg, d / radius, p, thrower)
		if s.is_dead() or s.is_down():
			stats["gkills"][g.team] += 1
		else:
			stats["gwounds"][g.team] += 1
		if thrower != null and s.team != g.team:
			report_heard(s.team, thrower)


func _order_grenade(pos: Vector2) -> void:
	if selected.is_empty():
		return
	var g = mouse_ground(pos)
	if g == null:
		return
	var point: Vector3 = terrain.on_ground(clamp_to_map(g))
	var best = null
	var best_d := INF
	for s in selected:
		if not s.can_throw_now():
			continue
		var d: float = s.global_position.distance_to(point)
		if d < best_d and d <= float(grenade_def_for(s).get("max_throw", 25.0)):
			best = s
			best_d = d
	if best == null:
		log_event("No one selected can throw a grenade there")
		return
	if not best.start_throw(point, true):
		log_event("%s has no clear throw" % best.display_name)
