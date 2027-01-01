extends RefCounted
## Squad-level AI. It does not cheat: it only knows what its soldiers have seen or heard.
## advance: bounding overwatch (half the squad moves between covers, half watches)
## engage:  MG + part of the squad hold and suppress, a maneuver team flanks
## retreat: half the squad falls back behind smoke while the other half fires; it rallies on the nearest
##          friendly squad and comes back with it
## ambush:  seen but not seen by them: weapons quiet until they are close, then everybody at once
## Squads help each other: when one is fighting, another that is free goes round the side (_send_round).

var battle
var team := 0
var timer := 1.0
var mode := "advance"
var bound_group := 0
var flank_timer := 4.0
var flank_side := 1.0
var initial_count := 0
var last_contact = null
var squad := 0
var lane_z := 0.0
## Difficulty: how often the squad re-thinks and how soon it sends a flank team.
var think_interval := 3.0
var flank_interval := 10.0
## Capture mode: the flag this squad must take or hold (null in the other modes).
var flag_goal = null
var flag_radius := 18.0
var flag_letter := ""
## A sergeant played by the player has his own orders for them (SoldierBattle).
var held := false

## Another squad has them pinned: this one goes round to here and strikes from the side.
var round_goal = null
var round_until := 0.0
var round_for = null
## A squad is on its way round: hold them with fire and do not rush.
var helped_until := 0.0
var _spring_at := 0.0
var _no_ambush := 0.0
## Where to look for men who were here a moment ago.
var _search: Array = []
var _rally = null
var _rallied := 0.0
var _back_half := 0
var _smoke_at := -100.0
const SPRING := 26.0   # metres at which an ambush opens fire


func set_flag(p: Vector3, r: float, letter: String) -> void:
	flag_goal = p
	flag_radius = r
	flag_letter = letter
	last_contact = null
	battle.log_event("%s: heading for flag %s" % [battle.team_name(team) + " " + battle.squad_name(team, squad), letter])


func _init(b, t: int, sq := 0) -> void:
	battle = b
	team = t
	squad = sq
	lane_z = battle.lane_for(t, sq)
	initial_count = battle.squad_members(team, squad).size()
	flank_side = 1.0 if randf() < 0.5 else -1.0


func update(delta: float) -> void:
	timer -= delta
	flank_timer -= delta
	if timer > 0.0 or held:
		return
	timer = think_interval
	var men: Array = battle.squad_members(team, squad)
	if men.is_empty():
		return
	var own: Array = []
	for s in men:
		own.append(s.global_position)
	var own_c := _centroid(own)
	# Only enemies near this squad matter to it; others are another squad's fight.
	var threats: Array = []
	for t in battle.threat_positions(team):
		if own_c.distance_to(t) < 110.0:
			threats.append(t)
	if not threats.is_empty():
		last_contact = _centroid(threats)
	elif last_contact == null and flag_goal == null:
		# Nobody near us: go and help where the platoon has contact.
		var p = battle.latest_threat_pos(team, own_c, 140.0, 20.0)
		if p != null:
			last_contact = p
	var avg_morale := 0.0
	for s in men:
		avg_morale += s.morale
	avg_morale /= men.size()
	var new_mode := "advance"
	var near := INF
	for t in threats:
		near = minf(near, own_c.distance_to(t))
	var beaten: bool = threats.size() >= men.size() * 1.6 and men.size() <= ceili(initial_count * 0.55)
	if beaten or (men.size() <= ceili(initial_count * 0.3) and threats.size() > men.size()) or avg_morale < 32.0:
		new_mode = "retreat"
	elif mode == "retreat" and (avg_morale < 55.0 or near < 60.0 or battle.sim_time < _rallied):
		new_mode = "retreat"  # stay back until the men have recovered and contact is broken
	elif not threats.is_empty():
		new_mode = "ambush" if _may_ambush(men, threats, near) else "engage"
	if mode == "ambush" and new_mode != "ambush":
		_spring(men, new_mode == "engage")
	if new_mode != mode:
		var verb := new_mode
		if mode == "retreat" and new_mode == "advance":
			verb = "regroups and advances again"
			_counter()
		elif new_mode == "ambush":
			verb = "lies in wait"
			_spring_at = battle.sim_time + 40.0
		mode = new_mode
		battle.log_event("%s: %s" % [battle.team_name(team) + " " + battle.squad_name(team, squad), verb])
		battle.signal_group(men, {"engage": "signal_point", "retreat": "signal_rally"}.get(mode, ""))
	for s in men:
		if s.flag_job != null and mode == "retreat":
			s.leave_flag()
		if s.digging and (mode == "retreat" or (flag_goal != null and s.global_position.distance_to(flag_goal) > flag_radius * 1.2)):
			s.stop_digging()  # the squad moves on
	match mode:
		"advance":
			_advance(men)
		"ambush":
			_lie_in_wait(men, threats)
		"engage":
			_send_round(own_c, threats)
			_engage(men, threats)
		"retreat":
			_retreat(men, threats)


func _controllable(s) -> bool:
	return not s.manual and s.state != s.State.PANIC and s.state != s.State.RETREATING and not s.is_pinned() and not s.hold_position and s.rescuing == null and s.throw_windup <= 0.0 and s.role != "sniper" and not s.digging and s.flag_job == null


## The machine gun is down and has something to shoot at: it stays and covers the others.
func _covering(s) -> bool:
	return s._needs_support() and not s.is_moving() and (s.target != null or s.suppress_pos != null) and s.suppression < 60.0


const MARCH_LEG := 55.0
const MARCH_SAFE := 150.0  # an enemy known within this, or a flag to take within it: careful again
var _leg := Vector3.INF


## Far from any enemy nobody creeps from cover to cover: the squad trots along together, in a loose
## column, and only spreads into bounds for the last stretch.
func _march(men: Array) -> bool:
	if flag_goal == null or last_contact != null:
		return false
	var c := Vector3.ZERO
	for s in men:
		c += s.global_position / men.size()
	var left: float = c.distance_to(flag_goal)
	var safe := MARCH_SAFE
	var f = battle.capture.flag_at(flag_goal) if battle.capture != null else null
	if f != null and f.owner == team:
		safe = flag_radius + 25.0
	if left < safe or battle.threat_positions(team).any(func(t): return c.distance_to(t) < MARCH_SAFE):
		_leg = Vector3.INF
		return false
	if _leg != Vector3.INF and c.distance_to(_leg) > 16.0 and men.any(func(s): return s.is_moving()):
		return true
	var dir: Vector3 = flag_goal - c
	dir.y = 0.0
	dir = dir.normalized()
	_leg = c + dir * minf(MARCH_LEG, left)
	var movers: Array = []
	for s in men:
		if s.manual or s.state == s.State.PANIC or s.state == s.State.RETREATING or s.is_pinned() or s.hold_position or s.rescuing != null or s.digging or s.flag_job != null:
			continue
		movers.append(s)
	# Spread in a genuine open-field tactical Wedge / Staggered Skirmish instead of a narrow single file!
	var fkind: int = FormationManager.Kind.WEDGE if (squad % 2 == 0) else FormationManager.Kind.SKIRMISH
	var slots: Dictionary = FormationManager.compute_slots(movers, _leg, dir, fkind, 3.3, battle.cover, squad * 97 + team * 31)
	for s in movers:
		var slot: Dictionary = slots.get(s, {})
		var spot: Vector3 = slot.get("pos", _leg)
		s.order_move(battle.clamp_to_map(spot), false, false)
	return true


func _advance(men: Array) -> void:
	if round_goal != null:
		if _go_round(men):
			return
	if _march(men):
		return
	for s in men:
		if s.is_moving() and s.role != "sniper" and s.rescuing == null and s.flag_job == null:
			return  # wait until the bounding group is in position
	bound_group = 1 - bound_group
	# Head for the last place the enemy was seen; otherwise sweep down our lane.
	var objective := Vector3(battle.enemy_side_x(team), 0.0, lane_z)
	var bound := 24.0  # long bounds while nothing is known
	if last_contact != null:
		objective = last_contact
		bound = 12.0
	var own_c := Vector3.ZERO
	for s in men:
		own_c += s.global_position
	own_c /= men.size()
	if flag_goal != null:
		# Capture mode: the flag comes first; a contact only matters if it is on the way.
		if last_contact == null or (last_contact as Vector3).distance_to(flag_goal) > 60.0:
			objective = flag_goal
			bound = 30.0 if own_c.distance_to(flag_goal) > 80.0 else 14.0
			last_contact = null
		if own_c.distance_to(flag_goal) < flag_radius * 0.7:
			_hold_flag(men)
			return
	if own_c.distance_to(objective) < 24.0 and last_contact != null and _look_about(men, objective):
		return
	if own_c.distance_to(objective) < 8.0:
		# Reached it and found nobody: search a random spot on the far half of the map.
		last_contact = Vector3(randf_range(-110.0, 110.0), 0.0, clampf(lane_z + randf_range(-50.0, 50.0), -130.0, 130.0))
		objective = last_contact
		battle.log_event("%s %s: searching the area" % [battle.team_name(team), battle.squad_name(team, squad)])
	var movers: Array = men.filter(func(s): return s.squad_index % 2 == bound_group and _controllable(s) and not _covering(s))
	var given: bool = battle.signal_group(men, "signal_spread" if bound > 20.0 and randf() < 0.3 else "signal_advance")
	battle.after_signal(movers, given, _bound.bind(objective, bound))


## Half the squad goes forward to its next cover. A man lying behind another taps his shoulder first.
func _bound(movers: Array, objective: Vector3, bound: float) -> void:
	var fallback := objective
	for s in movers:
		if not _controllable(s):
			continue
		var dir: Vector3 = objective - s.global_position
		dir.y = 0.0
		var goal: Vector3 = s.global_position + dir.normalized() * minf(bound, dir.length())
		goal = battle.clamp_to_map(goal)
		var cp = battle.cover.find_cover(s, goal, 6.0, [], fallback, battle)
		if cp != null:
			s.move_to_cover(cp, false)
		else:
			s.order_move(goal, true, false)
		if s.act == "":
			for m in battle.squad_members(team, squad):
				if not movers.has(m) and not m.is_moving() and m.global_position.distance_to(s.global_position) < 1.8:
					s.do_act("tap_shoulder")
					break


## On the flag: spread out into cover inside the circle, facing the enemy's side.
func _hold_flag(men: Array) -> void:
	var enemy_dir := Vector3(battle.enemy_side_x(team), 0.0, flag_goal.z)
	var threats: Array = battle.threat_positions(team)
	for s in men:
		if not _controllable(s) or s.is_moving():
			continue
		var d: float = s.global_position.distance_to(flag_goal)
		if d < flag_radius * 0.85 and s.current_cover() != null:
			continue
		# AI Field Engineers fortify held flags with sandbags & AT mines when safe from direct contact!
		if s.role == "engineer" and d < flag_radius * 0.9 and not threats.any(func(t): return s.global_position.distance_to(t) < 52.0) and battle.engineering != null:
			var mine_id := "mine_at_de" if team == 0 else "mine_at_su"
			if s.inv != null and s.inv.count(mine_id) > 0 and randf() < 0.35:
				var fdir: Vector3 = enemy_dir - s.global_position
				fdir.y = 0.0
				fdir = fdir.normalized() if fdir.length_squared() > 0.1 else Vector3(1.0 if team == 0 else -1.0, 0.0, 0.0)
				if s.start_eng_job("mine_at", s.global_position + fdir * randf_range(4.0, 8.0)):
					continue
			elif battle.engineering.sandbags.size() < 12 and randf() < 0.28:
				var fdir2: Vector3 = enemy_dir - s.global_position
				fdir2.y = 0.0
				fdir2 = fdir2.normalized() if fdir2.length_squared() > 0.1 else Vector3(1.0 if team == 0 else -1.0, 0.0, 0.0)
				if s.start_eng_job("sandbags", s.global_position + fdir2 * 2.5):
					continue
		if d < flag_radius * 0.85 and s.dig_tired < battle.sim_time and not threats.any(func(t): return s.global_position.distance_to(t) < 60.0):
			# Open ground to be held and nobody about: spades out, one man in three keeps watch.
			if s.squad_index % 3 != 0 or s.dig_watch > 25.0:
				if s.order_dig(false) == "":
					continue
			else:
				s.dig_watch += think_interval
				continue
		var spot: Vector3 = flag_goal + Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * flag_radius * 0.55
		var cp = battle.cover.find_cover(s, spot, flag_radius * 0.5, threats, enemy_dir, battle)
		if cp != null and cp.pos.distance_to(flag_goal) < flag_radius * 0.95:
			s.move_to_cover(cp, false)
		elif d > flag_radius * 0.8:
			s.order_move(battle.clamp_to_map(spot), true, false)


func _engage(men: Array, threats: Array) -> void:
	var enemy_c := _centroid(threats)
	var own: Array = []
	for s in men:
		own.append(s.global_position)
	var own_c := _centroid(own)
	var to_enemy := enemy_c - own_c
	to_enemy.y = 0.0
	var dist := to_enemy.length()
	to_enemy = to_enemy.normalized() if dist > 0.1 else Vector3(1, 0, 0)

	var maneuver: Array = []
	var max_maneuver := maxi(1, men.size() / 3)
	for s in men:
		if (s.role == "rifleman" or s.role == "smg") and _controllable(s) and s.morale > 50.0 and s.total_ammo() > 0 and maneuver.size() < max_maneuver:
			maneuver.append(s)

	# Base of fire: get into cover facing the enemy, close in if too far.
	for s in men:
		if maneuver.has(s) or not _controllable(s) or s.is_moving() or _covering(s):
			continue
		if dist > 40.0:
			var goal: Vector3 = battle.clamp_to_map(s.global_position + to_enemy * 10.0)
			var cp = battle.cover.find_cover(s, goal, 6.0, threats, enemy_c, battle)
			if cp != null:
				s.move_to_cover(cp, false)
		elif s.protection_against(threats) < 0.45:
			var cp2 = battle.cover.find_cover(s, s.global_position, 9.0, threats, enemy_c, battle)
			if cp2 != null:
				s.move_to_cover(cp2, false)

	# Maneuver team: flank to a covered position off the enemy's front, then assault.
	if battle.sim_time < helped_until:
		return  # another squad is going round: keep their heads down until it is there
	if flank_timer <= 0.0 and not maneuver.is_empty():
		flank_timer = flank_interval
		var perp := to_enemy.cross(Vector3.UP) * flank_side
		var flank_goal: Vector3 = enemy_c - to_enemy * minf(dist * 0.6, 22.0) + perp * 14.0
		flank_goal = battle.clamp_to_map(flank_goal)
		var in_place := true
		for s in maneuver:
			if s.global_position.distance_to(flank_goal) > 10.0:
				in_place = false
		var goal := flank_goal
		var verb := "flanking " + ("left" if flank_side > 0.0 else "right")
		if in_place:
			# Already on the flank: close in on the enemy from there.
			goal = battle.clamp_to_map(enemy_c + (flank_goal - enemy_c).normalized() * 3.0)
			verb = "assaulting"
		var moved := 0
		for s in maneuver:
			if s.is_moving():
				continue
			var cp = battle.cover.find_cover(s, goal, 8.0, threats, enemy_c, battle)
			if cp == null or cp.pos.distance_to(s.global_position) < 1.5:
				continue
			if s.move_to_cover(cp, false):
				moved += 1
		if moved > 0:
			if verb == "assaulting":
				battle.sound.cry("warcry", maneuver[0])
			battle.signal_group(men, "signal_flank")
			battle.log_event("%s: %d men %s" % [battle.team_name(team) + " " + battle.squad_name(team, squad), moved, verb])
		elif not in_place:
			flank_side = -flank_side


func _mean(men: Array) -> Vector3:
	return _centroid(men.map(func(s): return s.global_position))


# ---------------------------------------------------------------- squads together

## The nearest squad with nothing to do comes round the side of the enemy this one is fighting.
func _send_round(own_c: Vector3, threats: Array) -> void:
	if battle.sim_time < helped_until or threats.is_empty():
		return
	var enemy_c := _centroid(threats)
	var fwd := enemy_c - own_c
	fwd.y = 0.0
	if fwd.length() < 25.0 or fwd.length() > 100.0:
		return
	fwd = fwd.normalized()
	var best = null
	var best_d := 150.0
	for c in battle.commanders:
		if c == self or c.team != team or c.mode != "advance" or c.round_goal != null or c.helped_until > battle.sim_time:
			continue
		var them: Array = battle.squad_members(team, c.squad)
		if them.size() < 4:
			continue
		var d: float = own_c.distance_to(_mean(them))
		if d < best_d:
			best = c
			best_d = d
	if best == null:
		return
	var side := fwd.cross(Vector3.UP)
	var rel: Vector3 = _mean(battle.squad_members(team, best.squad)) - enemy_c
	if rel.dot(side) < 0.0:
		side = -side
	best.round_goal = battle.clamp_to_map(enemy_c + side * 34.0 - fwd * 6.0)
	best.round_for = enemy_c
	best.round_until = battle.sim_time + 60.0
	best._leg = Vector3.INF
	helped_until = battle.sim_time + 45.0
	battle.request_covering_fire(team)
	battle.log_event("%s holds them, %s goes round" % [battle.team_name(team) + " " + battle.squad_name(team, squad), battle.squad_name(team, best.squad)])


## On the way round: at a trot, spread out, no stopping to fight on the way in.
func _go_round(men: Array) -> bool:
	var c := _mean(men)
	if battle.sim_time > round_until or c.distance_to(round_goal) < 9.0:
		if battle.sim_time <= round_until:
			last_contact = round_for  # in place: now at them from the side
			flank_timer = 0.0
		round_goal = null
		return false
	if men.any(func(s): return s.is_moving()):
		return true
	var movers: Array = men.filter(func(s): return _controllable(s))
	var dir: Vector3 = round_goal - c
	dir.y = 0.0
	var slots: Dictionary = FormationManager.compute_slots(movers, round_goal, dir.normalized(), FormationManager.Kind.SKIRMISH, 3.0, battle.cover, squad * 97 + team * 31)
	for s in movers:
		s.order_move(battle.clamp_to_map((slots.get(s, {}) as Dictionary).get("pos", round_goal)), true, false)
	battle.signal_group(men, "signal_flank")
	return true


# ---------------------------------------------------------------- ambush

func _may_ambush(men: Array, threats: Array, near: float) -> bool:
	var now: float = battle.sim_time
	if mode == "engage" or mode == "retreat" or now < _no_ambush or round_goal != null:
		return false
	for s in men:
		if now - s.last_suppressed_time < 6.0 or now - s.last_hit_time < 8.0:
			_no_ambush = now + 20.0
			return false
	if men.filter(func(s): return battle.visible_to[1 - team].has(s)).size() > men.size() / 5:
		_no_ambush = now + 10.0
		return false
	if mode != "ambush":
		if near < SPRING + 6.0 or near > 115.0:
			return false
		if randf() > 0.8:
			_no_ambush = now + 25.0
			return false
		return true
	return near > SPRING and now < _spring_at


func _lie_in_wait(men: Array, threats: Array) -> void:
	var enemy_c := _centroid(threats)
	for s in men:
		s.roe = s.Roe.HOLD
		if not _controllable(s):
			continue
		if s.current_cover() == null and not s.is_moving():
			var cp = battle.cover.find_cover(s, s.global_position, 8.0, threats, enemy_c, battle)
			if cp != null:
				s.move_to_cover(cp, false)
				continue
		elif s.is_moving() and s.pending_cover == null:
			s.stop()
		s.forced_posture = s.Posture.PRONE if s.current_cover() == null else s.Posture.CROUCH


## Everybody at once.
func _spring(men: Array, fire: bool) -> void:
	_no_ambush = battle.sim_time + 45.0
	for s in men:
		s.roe = s.Roe.FREE
		s.forced_posture = -1
		if fire:
			s.shocked_until = -1.0
			s._near_at = battle.sim_time
			s.think_timer = randf_range(0.0, 0.25)
	if fire:
		battle.log_event("%s: ambush!" % [battle.team_name(team) + " " + battle.squad_name(team, squad)])
		if not men.is_empty():
			battle.sound.shout("contact", men[0])


# ---------------------------------------------------------------- searching

## They were here a moment ago. Pairs look behind the nearest covers while the rest watch.
func _look_about(men: Array, at: Vector3) -> bool:
	if _search.is_empty():
		if at.distance_to(_searched) < 20.0:
			return false
		_searched = at
		var from: float = randf() * TAU
		for i in 3:
			var p: Vector3 = battle.clamp_to_map(at + Vector3(cos(from + i * TAU / 3.0), 0.0, sin(from + i * TAU / 3.0)) * randf_range(13.0, 20.0))
			var cp = battle.cover.find_cover(men[0], p, 7.0, [], at, battle)
			_search.append(cp.pos if cp != null else p)
		battle.log_event("%s: searching the area" % [battle.team_name(team) + " " + battle.squad_name(team, squad)])
	var next: Vector3 = _search.pop_back()
	var pair: Array = men.filter(func(s): return _controllable(s) and not s._needs_support() and not s.is_moving() and s.role != "medic")
	pair.sort_custom(func(a, b): return a.global_position.distance_squared_to(next) < b.global_position.distance_squared_to(next))
	for i in mini(3, pair.size()):
		pair[i].order_move(battle.clamp_to_map(next + Vector3(randf_range(-1.6, 1.6), 0.0, randf_range(-1.6, 1.6))), true, false)
	if _search.is_empty():
		last_contact = null if flag_goal != null else last_contact
	return true

var _searched := Vector3.INF


# ---------------------------------------------------------------- falling back

## Back to the nearest friendly squad that is out of it, or some way towards the own side.
func _find_rally(own_c: Vector3, threats: Array) -> Vector3:
	var home: float = -battle.SPAWN_X if team == 0 else battle.SPAWN_X
	var away := own_c - _centroid(threats) if not threats.is_empty() else Vector3(home - own_c.x, 0.0, 0.0)
	away.y = 0.0
	away = away.normalized()
	var best := own_c + (away + Vector3(signf(home - own_c.x), 0.0, 0.0)).normalized() * 45.0
	var best_d := 130.0
	for c in battle.commanders:
		if c == self or c.team != team or c.mode == "retreat":
			continue
		var them: Array = battle.squad_members(team, c.squad)
		if them.size() < 3:
			continue
		var p := _mean(them)
		var d := own_c.distance_to(p)
		if d > 18.0 and d < best_d and (p - own_c).normalized().dot(away) > 0.1:
			best = p + away * 8.0
			best_d = d
	return battle.clamp_to_map(best)


## Recovered: back at them, together with whoever is near.
func _counter() -> void:
	_rally = null
	last_contact = _lost_at
	initial_count = maxi(4, battle.squad_members(team, squad).size() + 1)  # what is left is the squad now
	battle.request_covering_fire(team)

var _lost_at = null


func _retreat(men: Array, threats: Array) -> void:
	var c := _mean(men)
	if _rally == null:
		_rally = _find_rally(c, threats)
		_lost_at = _centroid(threats) if not threats.is_empty() else last_contact
		_rallied = battle.sim_time + 14.0
	if c.distance_to(_rally) > 14.0 and not threats.is_empty():
		_rallied = battle.sim_time + 10.0
		_fall_back(men, threats)
		return
	_hold_rally(men, threats)


## By halves: these run, those fire. The first to go leaves smoke between them and the enemy.
func _fall_back(men: Array, threats: Array) -> void:
	var enemy_c := _centroid(threats)
	if battle.sim_time - _smoke_at > 25.0:
		for s in men:
			if _controllable(s) and s.can_throw_smoke():
				var to: Vector3 = enemy_c - s.global_position
				to.y = 0.0
				if s.start_smoke_throw(battle.clamp_to_map(s.global_position + to.normalized() * clampf(to.length() * 0.4, 7.0, 13.0))):
					_smoke_at = battle.sim_time
					break
	if men.any(func(s): return s.is_moving()):
		return
	_back_half = 1 - _back_half
	battle.request_covering_fire(team)
	for s in men:
		if not _controllable(s) or (men.size() > 3 and s.squad_index % 2 != _back_half):
			continue
		var to: Vector3 = _rally - s.global_position
		to.y = 0.0
		var goal: Vector3 = battle.clamp_to_map(s.global_position + to.normalized() * minf(22.0, to.length()))
		var cp = battle.cover.find_cover(s, goal, 8.0, threats, enemy_c, battle)
		if cp != null:
			s.move_to_cover(cp, false)
		else:
			s.order_move(goal, true, false)


func _hold_rally(men: Array, threats: Array) -> void:
	var home: float = -battle.SPAWN_X if team == 0 else battle.SPAWN_X
	if threats.is_empty():
		for s in men:
			if _controllable(s) and not s.is_moving() and s.global_position.distance_to(_rally) > 14.0:
				s.order_move(battle.clamp_to_map(_rally + Vector3(randf_range(-6.0, 6.0), 0.0, randf_range(-6.0, 6.0))), true, false)
		return
	for s in men:
		if not _controllable(s) or s.is_moving():
			continue
		if absf(s.global_position.x - home) < 8.0:
			continue
		var back: float = signf(home - s.global_position.x) * minf(30.0, absf(home - s.global_position.x))
		var goal: Vector3 = battle.clamp_to_map(Vector3(s.global_position.x + back, 0.0, s.global_position.z))
		var cp = battle.cover.find_cover(s, goal, 10.0, threats, Vector3(battle.enemy_side_x(team), 0, 0), battle)
		if cp != null:
			s.move_to_cover(cp, false)
		else:
			s.order_move(goal, true, false)


func _centroid(points: Array) -> Vector3:
	var c := Vector3.ZERO
	if points.is_empty():
		return c
	for p in points:
		c += p
	return c / points.size()
