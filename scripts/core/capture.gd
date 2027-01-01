class_name Capture
extends Node
## Capture-point battle (the long five-flag mode).
##
## - A flag only moves when somebody pulls the rope: one or two men stand at the pole and haul
##   (Soldier.flag_job). Two are faster. An enemy flag comes down first, then your own goes up.
##   Whoever hauls does not shoot; under fire he lets go, and the flag stays where it was.
##   Standing in the circle takes nothing; it only tells who is there.
## - Each side starts with victory points. While the enemy holds more flags, yours bleed away;
##   every man and tank lost costs a little too. At zero the side has lost the battle.
## - Command points come in all the time, faster for every flag held, and buy reinforcements
##   that march in from your own map edge.
## - The AI plans for both sides the same way: each squad gets a flag to take or hold.

const START_VP := 500.0
const START_CP := 200.0
const TIME_LIMIT := 40.0 * 60.0
const BLEED_PER_FLAG := 0.1  # victory points per second for each flag the enemy holds more
const HOIST := 28.0  # seconds one man needs to raise a flag to the top
const TWO_MEN := 1.75  # how much faster two are
const LOWER := 1.6  # how much faster it comes down than it goes up
const HANDS := 2  # room at the rope
const PULL := FlagConfig.PULL
const ROPE_Z := FlagConfig.ROPE_Z
const POLE_LOW := 2.4
const POLE_TOP := 7.6
const MAX_MEN := 64
const MAX_TANKS := 6
const LOSS_MAN := 1.0
const LOSS_TANK := 8.0

var battle
var max_tanks := MAX_TANKS
var max_men := MAX_MEN
var max_guns := 6
var start_vp := START_VP
## Which commander of each side has the word (Skirmish); 0 where a side has only one.
var seat := [0, 0]
var flags: Array = []
var vp := [START_VP, START_VP]
var cp := [START_CP, START_CP]
var queue: Array = []  # reinforcements on their way: {team, item, eta, total}
var bought := [0, 0]
var _tick := 0.0
var _plan_timer := [3.0, 3.0]
var _ai_wish := [null, null]
var _ai_wait := [20.0, 20.0]
var _label_counts := [{}, {}]
var _warned := [false, false]


class Flag:
	var letter := ""
	var pos := Vector3.ZERO
	var radius := 18.0
	var owner := -1
	var progress := 0.0  # +1 fully German, -1 fully Soviet
	var present := [0, 0]
	var crew := [[], []]  # the men sent to the rope, both sides
	var pulling := -1  # whose men have it in their hands right now
	var pace := 0.0  # progress per second while it moves
	var rope := 0.0  # metres of rope that have gone through their hands
	var hinted := false
	var locked := false  # out of the game for now: nobody can turn it
	var node: Node3D
	var pole_rig: FlagPoleRig
	var cloth: MeshInstance3D
	var ring: MeshInstance3D
	var label: Label3D

	func contested() -> bool:
		return present[0] > 0 and present[1] > 0

	## Flies at the top for this side: nothing left to do.
	func flies(team: int) -> bool:
		return owner == team and absf(progress) >= 1.0

	## Seconds until the men at the rope are done with it.
	func left(team: int) -> float:
		var way := progress if team == 0 else -progress
		var rate := pace if pulling == team and pace > 0.0 else 1.0 / HOIST
		if way < 0.0:
			return -way / rate + LOWER / rate if pulling == team else (-way / LOWER + 1.0) / rate
		return (1.0 - way) / rate


func setup(b) -> void:
	battle = b
	for f in battle.map_def["flags"]:
		var fl := Flag.new()
		fl.letter = f[0]
		var p: Vector2 = f[1]
		fl.pos = mast_ground(Vector3(p.x, 0.0, p.y))
		fl.radius = 26.0 if flags.size() == battle.map_def["flags"].size() / 2 else 18.0
		flags.append(fl)
	# A and B start German, D and E Soviet; the middle one is open.
	var n := flags.size()
	for i in range(n):
		var fl: Flag = flags[i]
		if i < n / 2:
			fl.owner = 0
			fl.progress = 1.0
		elif i > n / 2:
			fl.owner = 1
			fl.progress = -1.0
		_build_flag(fl)
		_paint(fl)


func catalog(team: int) -> Array:
	var all: Array = battle.factions[battle.FACTION_IDS[team]].get("reinforcements", [])
	var fb: Dictionary = battle.get_tree().get_meta("front_battle", {})
	var kinds: Dictionary = fb.get("kinds", {})
	var out: Array = []
	for e in Era.only(all):
		if kinds.has(team) and e.has("tank") and not (e["tank"] in kinds[team]):
			continue
		out.append(e)
	return out


func owned(team: int) -> int:
	var k := 0
	for f in flags:
		if f.owner == team:
			k += 1
	return k


func men_count(team: int) -> int:
	var n := 0
	for s in battle.soldiers:
		if s.team == team and s.cmdr == seat[team] and s.role != "crew" and (s.is_active() or s.is_down()):
			n += 1
	for q in queue:
		if q["team"] == team and q["cmdr"] == seat[team] and (q["item"].has("slots") or (not q["item"].has("tank") and not q["item"].has("field_gun"))):
			n += _slots(team, q["item"]).size()
	return n


func tank_count(team: int) -> int:
	var n: int = battle.active_tanks(team).filter(func(t): return t.cmdr == seat[team]).size()
	for q in queue:
		if q["team"] == team and q["cmdr"] == seat[team] and (q["item"].has("tank") or q["item"].has("transport")):
			n += 1
	return n


## Tanks and assault guns of a side, those on the way included: what has a real gun and carries nobody.
func armour(team: int) -> int:
	var is_arm := func(d: Dictionary) -> bool: return float(d.get("gun", {}).get("caliber", 0.0)) >= 37.0 and not d.has("indirect_mortar") and not d.has("rocket_artillery")
	var n: int = battle.active_tanks(team).filter(func(t): return is_arm.call(t.def)).size()
	for q in queue:
		if q["team"] == team and q["item"].has("tank") and is_arm.call(battle.vehicle_defs.get(str(q["item"]["tank"]), {})):
			n += 1
	return n


## Why an item cannot be bought right now ("" if it can).
func cannot_buy(team: int, item: Dictionary) -> String:
	if battle.game_over:
		return "battle over"
	if cp[team] < float(item["cost"]):
		return "not enough command points"
	if item.has("transport"):
		if tank_count(team) >= max_tanks:
			return "tank limit reached"
		if men_count(team) + _slots(team, item).size() > max_men:
			return "troop limit reached"
	elif item.has("tank"):
		if tank_count(team) >= max_tanks:
			return "tank limit reached"
	elif item.has("field_gun"):
		if battle.active_field_guns(team).filter(func(g): return g.cmdr == seat[team]).size() >= max_guns:
			return "field gun limit reached"
	elif men_count(team) + _slots(team, item).size() > max_men:
		return "troop limit reached"
	return ""


func buy(team: int, item: Dictionary) -> bool:
	if cannot_buy(team, item) != "":
		return false
	cp[team] -= float(item["cost"])
	var t := float(item.get("arrive", 30))
	if battle.MAP_HALF >= 300.0:
		t *= 0.3  # the rest of the wait is the march from the edge of the map
	queue.append({"team": team, "cmdr": seat[team], "item": item, "eta": t, "total": t})
	bought[team] += 1
	battle.log_event("%s: %s on the way" % [battle.team_name(team), item["name"]])
	return true


func _slots(team: int, item: Dictionary) -> Array:
	var s = item["slots"] if item.has("slots") else []
	if s is String:
		return battle.factions[battle.FACTION_IDS[team]]["squad"]
	return s


func on_loss(team: int, is_tank: bool) -> void:
	vp[team] = maxf(0.0, vp[team] - (LOSS_TANK if is_tank else LOSS_MAN))


func _physics_process(delta: float) -> void:
	if battle == null or not battle.ready_done or battle.game_over:
		return
	haul(delta)
	hurry(delta)
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.5
		_update_flags(0.5)
		_economy(0.5)
	for q in queue.duplicate():
		q["eta"] -= delta
		if q["eta"] <= 0.0:
			queue.erase(q)
			battle.spawning = int(q.get("cmdr", 0))
			_arrive(q["team"], q["item"])
			battle.spawning = 0
	for team in range(2):
		if battle.commander_teams().has(team):
			_plan_timer[team] -= delta
			if _plan_timer[team] <= 0.0:
				_plan_timer[team] = 8.0
				plan(team)
				_ai_buy(team)
	_check_end()


func _update_flags(dt: float) -> void:
	for f in flags:
		f.present = [0, 0]
	for s in battle.soldiers:
		if s.role == "crew" or not s.is_active():
			continue
		for f in flags:
			var d: Vector3 = s.global_position - f.pos
			if d.x * d.x + d.z * d.z < f.radius * f.radius:
				f.present[s.team] += 1
	for t in battle.tanks:
		if not t.is_active() or t.crew_alive() == 0:
			continue
		for f in flags:
			var d2: Vector3 = t.global_position - f.pos
			if d2.x * d2.x + d2.z * d2.z < f.radius * f.radius:
				f.present[t.team] += 2
	for team in battle.commander_teams():
		_man_ropes(team)
	if not battle.autobattle and not battle.spectator and not battle.as_soldier:
		_hint()
	for f in flags:
		_paint(f)


# ---------------------------------------------------------------- at the rope

## The nearest place to p where a mast can stand and both men can get to the rope.
func mast_ground(p: Vector3) -> Vector3:
	var g = battle.grid
	for ring in range(0, 40):
		for k in range(1 if ring == 0 else 20):
			var q := p + Vector3(cos(TAU * k / 20.0), 0.0, sin(TAU * k / 20.0)) * ring * 0.5
			if [Vector3.ZERO, Vector3(0.9, 0, 0), Vector3(-0.9, 0, 0), Vector3(0, 0, 0.9), Vector3(0, 0, -0.9)].all(func(o): return g.is_walkable_world(q + o)):
				return battle.terrain.on_ground(q)
	return battle.terrain.on_ground(p)

## Where the man of that place stands: on the windward side, clear of the cloth.
func rope_spot(f: Flag, slot: int, size := 0.7) -> Vector3:
	var out: Vector3 = -FlagConfig.default_config().wind_base_dir
	out.y = 0.0
	out = out.normalized()
	var side := out.rotated(Vector3.UP, deg_to_rad(-72.0 if slot == 0 else 72.0))
	return f.pos + out * FlagPoleRig.ROPE_OUT + side * ROPE_Z * size


func rope_at(f: Flag) -> Vector3:
	var out: Vector3 = -FlagConfig.default_config().wind_base_dir
	out.y = 0.0
	return f.pos + out.normalized() * FlagPoleRig.ROPE_OUT


## Is there anything to do for this side at that flag?
func open_for(f: Flag, team: int) -> bool:
	if f.locked or not flags.has(f) or f.flies(team):
		return false
	return not (charges() and f.owner != 1 - team)


## At the dumps of a raid they set charges instead.
func charges() -> bool:
	return false


## Sends up to two of these men to the flag, those best fit for it. Returns who has the job.
func send(f: Flag, team: int, men: Array, from_player: bool) -> Array:
	if not open_for(f, team):
		return []
	_tidy(f)
	var crew: Array = f.crew[team]
	var fit: Array = men.filter(func(s): return is_instance_valid(s) and not s.has_method("is_tank") and s.can_haul() and not crew.has(s))
	if from_player:  # those picked now take the place of others he sent before
		var room := HANDS - crew.size()
		for s in crew.duplicate():
			if room < fit.size() and room < HANDS and not men.has(s):
				s.leave_flag()
				room += 1
	fit.sort_custom(func(a, b): return _unfit(a, f) < _unfit(b, f))
	for s in fit:
		if crew.size() >= HANDS:
			break
		var slot := 0 if crew.is_empty() or crew[0].flag_slot == 1 else 1
		if s.take_flag(f, slot, from_player):
			crew.append(s)
	return crew.duplicate()


func _unfit(s, f: Flag) -> float:
	var d: float = s.global_position.distance_to(f.pos)
	if s.role in ["mg", "sniper", "medic", "atr", "mortar", "leader"] or s._heavy_weapon():
		d += 25.0
	return d + s.suppression * 0.3 + (15.0 if s.wounded else 0.0)


func _tidy(f: Flag) -> void:
	for team in range(2):
		f.crew[team] = f.crew[team].filter(func(s): return is_instance_valid(s) and s.is_active() and s.flag_job == f)


## Every frame: whoever has the rope in his hands moves the flag.
func haul(dt: float) -> void:
	for f in flags.duplicate():
		if f.locked:
			f.pulling = -1
			continue
		var hands := [0, 0]
		for team in range(2):
			for s in f.crew[team]:
				if is_instance_valid(s) and s.is_active() and s.flag_job == f and s.hauling:
					hands[team] += 1
		f.pulling = -1
		if (hands[0] > 0) == (hands[1] > 0):
			continue  # nobody, or both sides at the same rope
		var team := 0 if hands[0] > 0 else 1
		var dir := 1.0 if team == 0 else -1.0
		var was: float = f.progress
		f.pulling = team
		f.pace = (TWO_MEN if hands[team] > 1 else 1.0) / HOIST * (LOWER if was * dir < 0.0 else 1.0)
		var now := clampf(was + dir * f.pace * dt, -1.0, 1.0)
		if was * now < 0.0:
			now = 0.0  # it is down: off the rope, the other one on
		f.progress = now
		f.rope += absf(now - was) * (POLE_TOP - POLE_LOW)
		var before_owner: int = f.owner
		if f.owner == 0 and f.progress <= 0.0:
			f.owner = -1
		elif f.owner == 1 and f.progress >= 0.0:
			f.owner = -1
		if f.owner != 0 and f.progress >= 1.0:
			f.owner = 0
		elif f.owner != 1 and f.progress <= -1.0:
			f.owner = 1
		if f.pole_rig != null:
			f.pole_rig.set_capture_state(_colours(f), absf(f.progress))
			f.pole_rig.pull(f.rope)
		if f.owner != before_owner:
			_flag_changed(f, before_owner)
			if battle.game_over:
				return


## The squad leaders of the computer: two men to the rope, once the place is ours for the moment.
func _man_ropes(team: int) -> void:
	for f in flags:
		_tidy(f)
		if not open_for(f, team) or f.crew[team].size() >= HANDS or f.present[team] == 0:
			continue
		if f.present[1 - team] > 0 and f.present[team] < f.present[1 - team] * 1.5:
			continue  # first the enemy in the circle, then the flag
		var near: Array = []
		for s in battle.active_soldiers(team):
			var d := Vector2(s.global_position.x - f.pos.x, s.global_position.z - f.pos.z).length()
			if d < f.radius and battle.ai_led(s) and s.can_haul() and s.flag_job == null and s.suppression < 20.0 and not s.is_mortar():
				near.append(s)
		if near.size() < 4 and not f.crew[team].is_empty():
			continue  # somebody has to keep watch
		if near.is_empty():
			continue
		near.sort_custom(func(a, b): return _unfit(a, f) < _unfit(b, f))
		send(f, team, near.slice(0, HANDS if near.size() >= 4 else 1), false)


## Our men stand under a flag that nobody is hauling: once per flag, say what to do.
func _hint() -> void:
	var me: int = battle.player_team
	for f in flags:
		if f.hinted or f.present[me] == 0 or not open_for(f, me) or not f.crew[me].is_empty():
			continue
		f.hinted = true
		battle.hud.flash(L.t("Pick one or two men and right-click the dump to set the charges") if charges() \
			else L.tf("Pick one or two men and right-click flag %s to raise ours", [f.letter]))


func _flag_changed(f: Flag, before: int) -> void:
	if f.owner < 0:
		battle.log_event("%s lost flag %s" % [battle.team_name(before), f.letter])
	else:
		battle.log_event("%s captured flag %s" % [battle.team_name(f.owner), f.letter])
		if f.owner == battle.player_team and not battle.spectator:
			battle.hud.flash(L.tf("Flag %s captured", [f.letter]))
			if battle.hud.has_method("push_alert"):
				battle.hud.push_alert("SECTOR %s CAPTURED" % f.letter, "OBJECTIVE SECURED · CLICK TO JUMP", f.pos, UiKit.C_GOOD)
	if before == battle.player_team and not battle.spectator:
		battle.hud.flash(L.tf("Flag %s lost", [f.letter]))
		if battle.hud.has_method("push_alert"):
			battle.hud.push_alert("SECTOR %s LOST" % f.letter, "ENEMY TOOK POSITION · CLICK TO JUMP", f.pos, UiKit.C_BAD)


## Command points a second.
func income(team: int) -> float:
	return 1.0 + 0.25 * owned(team)


func _economy(dt: float) -> void:
	var o := [owned(0), owned(1)]
	for team in range(2):
		# Most of the income is the same for both: losing ground must not mean losing the war.
		cp[team] += income(team) * dt
		var diff: int = o[1 - team] - o[team]
		if diff > 0:
			var bleed := BLEED_PER_FLAG * diff
			if o[1 - team] == flags.size():
				bleed += 0.2  # holding every flag finishes it sooner
			vp[team] = maxf(0.0, vp[team] - bleed * dt)
		if vp[team] < start_vp * 0.25 and not _warned[team]:
			_warned[team] = true
			battle.log_event("%s is close to defeat" % battle.team_name(team))


func _check_end() -> void:
	var loser := -1
	if vp[0] <= 0.0 and vp[1] <= 0.0:
		loser = 0 if owned(0) < owned(1) else 1
	elif vp[0] <= 0.0:
		loser = 0
	elif vp[1] <= 0.0:
		loser = 1
	if loser >= 0:
		battle.end_battle(1 - loser, "%s ran out of victory points." % battle.team_name(loser))
		return
	if battle.sim_time >= TIME_LIMIT:
		var w := 0 if vp[0] > vp[1] else (1 if vp[1] > vp[0] else -1)
		battle.end_battle(w, "Time is up.")


## What the top of the screen shows; see Operation.board.
func board(team: int) -> Array:
	return [str(int(vp[team])), "TICKETS", str(int(vp[1 - team])), "ENEMY", vp[team] / start_vp, vp[1 - team] / start_vp]


func task(team: int) -> String:
	return "⚑ %d OF %d FLAGS HELD" % [owned(team), flags.size()]


func time_left() -> float:
	return maxf(0.0, TIME_LIMIT - battle.sim_time)


# ---------------------------------------------------------------- reinforcements

## Where reinforcements march in: our map edge, level with the flag we hold that is closest to it.
func arrival_point(team: int) -> Vector3:
	var home_x: float = -battle.SPAWN_X if team == 0 else battle.SPAWN_X
	var z := 0.0
	var best := INF
	for f in flags:
		if f.owner == team and absf(f.pos.x - home_x) < best:
			best = absf(f.pos.x - home_x)
			z = f.pos.z
	z += _lane(team)
	return Vector3(signf(home_x) * minf(battle.rear_x(team), absf(home_x)), 0.0, z)


func _lane(_team: int) -> float:
	return 0.0


## Where they come onto the map: the edge behind `rally`, on ground from which they can get there.
func entry_point(rally: Vector3, back: Vector3) -> Vector3:
	var side := back.cross(Vector3.UP)
	var half: float = battle.MAP_HALF - 14.0
	for dz in [0.0, 24.0, -24.0, 50.0, -50.0, 85.0, -85.0]:
		var p: Vector3 = rally + side * dz
		p.x = clampf(p.x, -half, half)
		p.z = clampf(p.z, -half, half)
		var far := INF
		if absf(back.x) > 0.01:
			far = minf(far, (signf(back.x) * half - p.x) / back.x)
		if absf(back.z) > 0.01:
			far = minf(far, (signf(back.z) * half - p.z) / back.z)
		var c: Vector2i = battle.grid.nearest_walkable(battle.grid.world_to_cell(p + back * maxf(far, 0.0)))
		if c.x < 0:
			continue
		var at: Vector3 = battle.grid.cell_to_world(c)
		if not battle.grid.find_path(at, rally).is_empty():
			return battle.terrain.on_ground(at)
	return rally


## On the way in: [{"u", "goal", "back", "sent", "n"}].
var coming: Array = []
const HEADLONG := 3.0  # what nobody watches marches this many times as fast
const GUN_IN := 5.0  # m/s, a gun: as if behind a lorry


## Units that have just come over the edge go to `rally`, each keeping his place among the others.
## The computer's squads and tanks have their own orders; its guns do not.
func send_in(units: Array, rally: Vector3, back: Vector3, lead: bool) -> void:
	var c := Vector3.ZERO
	for u in units:
		c += u.global_position / units.size()
	if c.distance_to(rally) < 25.0:
		return
	for u in units:
		var goal: Vector3 = rally + (u.global_position - c).limit_length(14.0)
		var gun: bool = u.has_method("is_field_gun")
		coming.append({"u": u, "goal": goal, "back": back, "sent": not (lead or gun), "led": lead or gun, "from": u.global_position, "t": 0.0})


## A march behind one's own lines is nothing to wait for: out of the picture, and with no enemy about, it goes
## quicker. In the picture everybody walks as always.
func hurry(delta: float) -> void:
	var orders := 0
	for r in coming.duplicate():
		var u = r["u"]
		if not is_instance_valid(u) or not u.is_active() or (u.global_position - r["goal"]).dot(r["back"]) < 8.0 or _in_contact(u):
			coming.erase(r)
			continue
		if not r["sent"]:
			if orders < 2:
				orders += 1
				r["sent"] = true
				if not (_man(u) and (u.manned_gun != null or u.riding_vehicle != null)):
					u.order_move(battle.terrain.on_ground(battle.clamp_to_map(r["goal"])), false, false)
			continue
		r["t"] += delta
		if r["led"] and r["t"] > 4.0:
			r["t"] = -INF
			if u.global_position.distance_to(r["from"]) < 3.0:  # the word did not reach him
				r["t"] = 0.0
				r["sent"] = false
				continue
		if battle.on_screen(u.global_position) and DisplayServer.get_name() != "headless":
			continue
		_slip(u, delta)


## Further along his own route, without the cost of walking there.
func _slip(u, delta: float) -> void:
	if (_man(u) and (u.manned_gun != null or u.riding_vehicle != null)) or u.path_index >= u.path.size():
		return
	var gun: bool = u.has_method("is_field_gun")
	var pace: float = GUN_IN if gun else (HEADLONG - 1.0) * (u._cur_vel_speed if _man(u) else absf(u.speed))
	var to: Vector3 = u.path[u.path_index] - u.global_position
	to.y = 0.0
	var step := to.limit_length(minf(pace * delta, maxf(0.0, to.length() - 0.8)))
	if step.length_squared() < 0.000001:
		return
	for m in ([u] + u.crew if gun else [u]):
		if not is_instance_valid(m):
			continue
		var p: Vector3 = m.global_position + step
		p.y += battle.terrain.h(p) - battle.terrain.h(m.global_position)
		m.global_position = p


func _man(u) -> bool:
	return not u.has_method("is_tank") and not u.has_method("is_field_gun")


func _in_contact(u) -> bool:
	if _man(u) and (u.target != null or u.suppression > 1.0):
		return true
	if (Engine.get_physics_frames() + u.get_instance_id()) % 30 != 0:
		return false
	return battle.active_soldiers(1 - u.team).any(func(e): return e.global_position.distance_squared_to(u.global_position) < 19600.0)


func _arrive(team: int, item: Dictionary) -> void:
	var ours: bool = team == battle.player_team and battle.spawning == 0 and not battle.spectator and not battle.as_soldier
	var rally := arrival_point(team)
	var back := Vector3(-1.0 if team == 0 else 1.0, 0.0, 0.0)
	var at := entry_point(rally, back) if battle.MAP_HALF >= 300.0 else rally
	var edge := at != rally
	var lead: bool = team == battle.player_team and battle.spawning == 0 and not battle.autobattle and not battle.as_soldier  # nobody else gives them orders
	var label := _label(team, item)
	if item.has("transport"):
		var t = battle.spawn_tank(team, str(item["transport"]), at.z, edge)
		var sq: int = battle.spawn_squad(team, _slots(team, item), t.global_position if t != null else at, label)
		if t != null:
			for s in battle.squad_members(team, sq):
				t.embark_soldier(s, true)
			send_in([t], rally, back, lead)
		battle.log_event("%s: %s arrived mounted" % [battle.team_name(team), battle.squad_name(team, sq)])
		if ours:
			battle.hud.flash("%s arrived mounted in %s" % [battle.squad_name(team, sq), t.short_name if t != null else "transport"])
		return
	if item.has("tank"):
		var t = battle.spawn_tank(team, str(item["tank"]), at.z, edge)
		if t != null:
			send_in([t], rally, back, lead)
			battle.log_event("%s arrived" % t.display_name)
			if ours:
				battle.hud.flash(L.tf("%s marching in from our edge", [t.display_name]))
		return
	if item.has("field_gun"):
		var fg = battle.spawn_field_gun(team, str(item["field_gun"]), at)
		if fg != null:
			send_in([fg] + fg.crew, rally, back, lead)
			battle.log_event("%s arrived" % fg.display_name)
			if ours:
				battle.hud.flash(L.tf("%s marching in from our edge", [fg.display_name]))
		return
	var sq: int = battle.spawn_squad(team, _slots(team, item), at, label)
	send_in(battle.squad_members(team, sq), rally, back, lead)
	battle.log_event("%s: %s arrived" % [battle.team_name(team), battle.squad_name(team, sq)])
	if ours:
		battle.hud.flash(L.tf("%s marching in from our edge", [battle.squad_name(team, sq)]))


func _label(team: int, item: Dictionary) -> String:
	var key: String = item["id"]
	if key == "rifle":
		return ""  # rifle squads take the next number of the faction's own names
	var c: Dictionary = _label_counts[team]
	c[key] = int(c.get(key, 0)) + 1
	return "%s %d" % [item.get("label", item["name"]), c[key]]


## Adaptive Combined-Arms AI commander: buys infantry, specialists, mounted mechanized squads,
## towed field guns, tanks, flamethrowers, rocket artillery, SPAA and supply trucks based on battlefield needs!
func _ai_buy(team: int) -> void:
	_ai_wait[team] -= 8.0
	if _ai_wait[team] > 0.0:
		return
	var cat := catalog(team)
	if cat.is_empty():
		return
	if _ai_wish[team] == null:
		var foe := 1 - team
		var foe_tanks: int = battle.active_tanks(foe).size()
		var my_tanks_list: Array = battle.active_tanks(team)
		var my_tanks: int = tank_count(team)
		var my_guns: int = battle.active_field_guns(team).size()
		var foe_air: bool = battle.support != null and battle.support.has_method("has_recent_airstrike") and battle.support.has_recent_airstrike(foe)
		var my_spaa := 0
		var my_arty := 0
		var my_supply := 0
		var my_flame := 0
		var low_ammo_veh := false
		var my_arm := armour(team)
		var short := maxi(0, armour(foe) - my_arm)  # tanks we are behind the enemy
		for tk in my_tanks_list:
			if tk.is_spaa(): my_spaa += 1
			if tk.is_rocket_artillery() or tk.is_indirect_mortar(): my_arty += 1
			if tk.is_supply_truck(): my_supply += 1
			if tk.is_flamethrower(): my_flame += 1
			if not tk.is_unarmed() and tk.ammo_total() <= 6:
				low_ammo_veh = true
		for q in queue:
			if int(q["team"]) != team:
				continue
			var qi: Dictionary = q["item"]
			if qi.has("field_gun"):
				my_guns += 1
			elif qi.has("tank"):
				var qtd: Dictionary = battle.vehicle_defs.get(str(qi["tank"]), {})
				if bool(qtd.get("spaa", false)): my_spaa += 1
				if qtd.has("rocket_artillery") or qtd.has("indirect_mortar"): my_arty += 1
				if float(qtd.get("supply_radius", 0.0)) > 0.0: my_supply += 1
				if qtd.has("flamethrower"): my_flame += 1
		var my_eng := 0
		var my_obs := 0
		for s in battle.active_soldiers(team):
			if s.role == "engineer": my_eng += 1
			elif s.role == "observer": my_obs += 1
		var inf_weights := {
			"rifle": 2.8, "patrol": 0.85, "assault": 1.9, "shock": 1.85,
			"panzergrenadier": 1.9, "guards": 1.9, "mg": 1.7,
			"sniper": 0.75, "medics": 0.75, "mortar": 0.85, "mortar_med": 0.85,
			"atr": 0.45 + 0.65 * foe_tanks, "panzerjaeger": 0.55 + 0.85 * foe_tanks,
			"pioniere": 1.45 if my_eng < 3 else 0.25, "sappers": 1.45 if my_eng < 3 else 0.25,
			"observer": 1.25 if my_obs == 0 else 0.0,
		}
		var total := 0.0
		var pick: Array = []
		for item in cat:
			var iid: String = str(item.get("id", ""))
			var w := 0.0
			if item.has("transport"):
				# Mounted mechanized / motorized squads rush objectives in halftracks & scout cars!
				# Lorries and halftracks leave room for tanks.
				if not battle.no_tanks and my_tanks < (max_tanks if my_arm >= 3 else max_tanks - 2) and men_count(team) + _slots(team, item).size() <= max_men:
					w = 2.1 if owned(team) <= owned(foe) else 1.25
			elif item.has("field_gun"):
				if my_guns < 3:
					var fg_id := str(item["field_gun"])
					if fg_id in ["pak36", "pak40", "m45_at", "zis3"]:
						w = 0.75 + 0.85 * float(foe_tanks)
					elif fg_id in ["flak38", "aa37"]:
						w = 0.55 + (2.4 if foe_air else 0.25 * float(foe_tanks))
					else:
						w = 0.85
			elif item.has("tank"):
				if not battle.no_tanks and my_tanks < max_tanks:
					var tk_k := str(item["tank"])
					var td: Dictionary = battle.vehicle_defs.get(tk_k, {})
					if bool(td.get("supply_radius", 0.0) > 0.0):
						w = 1.2 if (my_supply == 0 and (my_arty > 0 or low_ammo_veh)) else 0.0
					elif bool(td.get("unarmed", false)):
						w = 0.0  # unarmed solo transports not bought without troops (AI uses mot_*/mech_* mounted cards)
					elif bool(td.get("spaa", false)):
						w = (3.2 if foe_air else 0.65) if my_spaa == 0 else 0.0
					elif td.has("rocket_artillery") or td.has("indirect_mortar"):
						w = 1.35 if my_arty == 0 else 0.0
					elif td.has("flamethrower"):
						w = 1.25 if my_flame == 0 else 0.0
					elif int(td.get("transport_cap", 0)) >= 4 and float(td.get("gun", {}).get("caliber", 20.0)) < 30.0:
						w = 0.55 if short == 0 else 0.15  # recon MG carriers
					else:
						# Full combined-arms armor pool (light/medium/heavy tanks, tank destroyers & assault guns)
						var cal_m := float(td.get("gun", {}).get("caliber", 45.0))
						w = 1.35 + (0.65 if (foe_tanks >= 2 and cal_m >= 75.0) else 0.0)
						# Tanks are answered with tanks, and the Red Army of 1941 had more of them than anybody.
						# When behind, rather two light ones soon than a heavy one late.
						w *= (1.0 + 1.7 * short) * (1.6 if my_arm == 0 else 1.0) * (1.6 if team == 1 else 1.0)
						if short > 0:
							w *= clampf(300.0 / float(item["cost"]), 0.5, 1.3)
			else:
				w = float(inf_weights.get(iid, 1.0))
				if iid in ["medics", "mortar", "mortar_med", "sniper"] and _has_support(team, iid):
					w = 0.0
			w *= _taste(team, item)
			if short > 0 and not (item.has("tank") and w > 1.2):
				w /= 1.0 + 0.6 * short
			if w > 0.0 and cannot_buy(team, item) == "":
				# Slight preference for items we can actually afford soon
				if cp[team] >= float(item["cost"]):
					w *= 1.15
			if w > 0.0:
				pick.append([item, w])
				total += w
		if total > 0.0:
			var r := randf() * total
			for pw in pick:
				r -= float(pw[1])
				if r <= 0.0:
					_ai_wish[team] = pw[0]
					break
	var wish = _ai_wish[team]
	if wish == null:
		return
	var why := cannot_buy(team, wish)
	if why == "":
		buy(team, wish)
		_ai_wish[team] = null
		_ai_wait[team] = _ai_pause(team)
	elif why != "not enough command points":
		_ai_wish[team] = null


func _ai_pause(team: int) -> float:
	return [34.0, 22.0, 13.0][battle.difficulty] if team != battle.player_team else 22.0


## How much this commander likes what he could buy.
func _taste(_team: int, _item: Dictionary) -> float:
	return 1.0


func _has_support(team: int, id: String) -> bool:
	var role: String = {"medics": "medic", "mortar": "mortar", "mortar_med": "mortar", "sniper": "sniper"}.get(id, "")
	if role == "":
		return false
	if queue.any(func(q): return q["team"] == team and q["item"].get("id", "") == id):
		return true
	return battle.commanders.any(func(c): return c.team == team and _is_support(c, role))


## A squad with nobody in it who could storm a flag: medics, a mortar, a sniper, an anti-tank rifle.
func _is_support(c, role := "") -> bool:
	var men: Array = battle.squad_members(c.team, c.squad)
	if men.is_empty() or men.size() > 4:
		return false
	if role != "":
		return men.any(func(s): return s.role == role or role == "mortar" and s.is_mortar())
	return men.any(func(s): return s.role in ["medic", "sniper"] or s.is_mortar() or s.is_atr())


# ---------------------------------------------------------------- AI planning

## Give every squad of the team a flag: take the nearest ones we do not hold, help where a
## flag of ours is under attack, otherwise hold the front.
func plan(team: int) -> void:
	var home_x: float = -battle.SPAWN_X if team == 0 else battle.SPAWN_X
	var coms: Array = []
	for c in battle.commanders:
		if c.team == team and not battle.squad_members(team, c.squad).is_empty():
			coms.append(c)
	if coms.is_empty():
		return
	var helpers := coms.filter(func(c): return _is_support(c))
	if helpers.size() < coms.size():
		coms = coms.filter(func(c): return not helpers.has(c))
	else:
		helpers = []
	var threatened: Array = []
	var targets: Array = []
	var mine: Array = []
	for f in flags:
		if f.owner == team:
			mine.append(f)
			if f.present[1 - team] > 0 or absf(f.progress) < 0.95:
				threatened.append(f)
		else:
			targets.append(f)
	# Both armies should contest the open objective before trying to
	# outflank each other on wide maps with asymmetric flag positions.
	targets.sort_custom(func(a, b):
		if (a.owner < 0) != (b.owner < 0):
			return a.owner < 0
		return absf(a.pos.x - home_x) < absf(b.pos.x - home_x))
	# Only the next line of flags: no running deep behind the enemy while our own are open.
	if not targets.is_empty():
		var near: float = absf(targets[0].pos.x - home_x)
		targets = targets.filter(func(f): return absf(f.pos.x - home_x) < near + 110.0)
	var goals: Array = threatened + targets
	# Our flag nearest the enemy is the front: keep someone on it.
	mine.sort_custom(func(a, b): return absf(a.pos.x - home_x) > absf(b.pos.x - home_x))
	if goals.is_empty():
		goals = mine.slice(0, 2)
	var k := clampi(ceili(coms.size() / 2.0), 1, goals.size())
	var active: Array = goals.slice(0, k)
	var cap := {}
	for f in active:
		cap[f.letter] = ceili(coms.size() / float(k))
	if coms.size() >= 3 and not mine.is_empty() and not active.has(mine[0]):
		active.append(mine[0])
		cap[mine[0].letter] = 1
	# Squads keep their flag while it is still a goal (no running back and forth).
	var load := {}
	var free: Array = []
	for c in coms:
		var g = c.flag_goal
		var keep := false
		for f in active:
			if g != null and (g as Vector3).distance_to(f.pos) < 1.0 and int(load.get(f.letter, 0)) < int(cap[f.letter]):
				load[f.letter] = int(load.get(f.letter, 0)) + 1
				keep = true
		if not keep:
			free.append(c)
	for c in free:
		var best = null
		var best_score := INF
		var cpos: Vector3 = _centroid(battle.squad_members(team, c.squad))
		for f in active:
			if int(load.get(f.letter, 0)) >= int(cap[f.letter]):
				continue
			var score: float = cpos.distance_to(f.pos) + 120.0 * int(load.get(f.letter, 0))
			if f.owner < 0 and threatened.is_empty() and not load.has(f.letter):
				score -= battle.MAP_HALF * 2.0
			if score < best_score:
				best_score = score
				best = f
		if best != null:
			load[best.letter] = int(load.get(best.letter, 0)) + 1
			if c.flag_goal == null or (c.flag_goal as Vector3).distance_to(best.pos) > 1.0:
				c.set_flag(best.pos, best.radius, best.letter)
	# Those who support go where most of the others are going.
	var main: Flag = active[0]
	for f in active:
		if int(load.get(f.letter, 0)) > int(load.get(main.letter, 0)):
			main = f
	for c in helpers:
		if c.flag_goal == null or not active.any(func(f): return f.pos.distance_to(c.flag_goal) < 1.0):
			c.set_flag(main.pos, main.radius, main.letter)
	# Role-aware Combined-Arms AI positioning for all vehicles (tanks, mechanized transports, SPAA, rocket/mortar arty, supply)
	var back_dir := Vector3(-1.0 if team == 0 else 1.0, 0.0, 0.0)
	var front_flag: Flag = mine[0] if not mine.is_empty() else main
	var enemy_cluster = null
	var best_ec := 0
	var vis_foes: Array = battle.visible_enemies(team)
	for e in vis_foes:
		if not is_instance_valid(e) or not e.is_active():
			continue
		var cnt := 1
		for o in vis_foes:
			if o != e and is_instance_valid(o) and o.global_position.distance_to(e.global_position) < 22.0:
				cnt += 1
		if cnt > best_ec:
			best_ec = cnt
			enemy_cluster = e.global_position
	for t in battle.active_tanks(team):
		if t.manual or not battle.ai_led(t):
			continue
		var tf: Flag = active[0]
		var near := INF
		for f in active:
			var d: float = t.global_position.distance_to(f.pos)
			if d < near:
				near = d
				tf = f
		if t.is_rocket_artillery() or t.is_indirect_mortar():
			# Keep indirect rocket launchers & SP mortars 125-170m behind the front line and bombard spotted enemy clusters/contested flags!
			var standoff := 155.0 if t.is_rocket_artillery() else 120.0
			var fire_spot: Vector3 = battle.clamp_to_map(front_flag.pos + back_dir * standoff + Vector3(0.0, 0.0, clampf(t.global_position.z - front_flag.pos.z, -55.0, 55.0)))
			t.capture_goal = fire_spot
			if t.global_position.distance_to(fire_spot) > 38.0 and t.barrage_left <= 0:
				t.order_move(fire_spot, false, false)
			elif t.barrage_goal == null and t.barrage_left <= 0 and t.barrage_salvo_cd <= 0.0:
				var b_tgt = enemy_cluster if (enemy_cluster != null and best_ec >= 2) else (tf.pos if tf.owner != team else null)
				if b_tgt != null:
					var d_b: float = t.global_position.distance_to(b_tgt)
					if d_b >= 55.0 and d_b <= 360.0:
						t.order_barrage(b_tgt)
		elif t.is_spaa():
			# SPAA escorts 55m behind the active front line to umbrella friendly units against Stuka/IL-2 raids
			t.capture_goal = battle.clamp_to_map(front_flag.pos + back_dir * 55.0)
		elif t.is_supply_truck():
			# Supply trucks actively drive to allied rocket launchers or low-ammo vehicles to top them up!
			var needy = null
			var best_nd := INF
			for a in battle.active_tanks(team):
				if a == t or a.is_unarmed():
					continue
				if a.is_rocket_artillery() or a.is_indirect_mortar() or a.ammo_total() < 12 or (a.is_flamethrower() and a.flame_fuel < 120):
					var d_a: float = t.global_position.distance_to(a.global_position)
					if d_a < best_nd:
						best_nd = d_a
						needy = a
			var sup_spot: Vector3 = battle.clamp_to_map(needy.global_position + back_dir * 8.5) if needy != null else battle.clamp_to_map(front_flag.pos + back_dir * 65.0)
			if t.global_position.distance_to(sup_spot) > 12.0:
				t.order_move(sup_spot, false, false)
		else:
			t.capture_goal = tf.pos

	# AI Field Guns: push emplaced guns out of spawn edge to defensive overwatch spots behind the forward held flag!
	var fg_idx := 0
	for fg in battle.active_field_guns(team):
		if not is_instance_valid(fg) or not fg.is_active() or fg.towed_by != null or not battle.ai_led(fg):
			continue
		var z_off := (float(fg_idx % 3) - 1.0) * 28.0
		fg_idx += 1
		var gun_spot: Vector3 = battle.clamp_to_map(front_flag.pos + back_dir * 34.0 + Vector3(0.0, 0.0, z_off))
		if fg.global_position.distance_to(gun_spot) > 36.0 and fg.push_goal == null and fg.target == null:
			fg.order_move(gun_spot, false, false)


func flag_at(p: Vector3) -> Flag:
	for f in flags:
		if Vector2(p.x - f.pos.x, p.z - f.pos.z).length() < f.radius:
			return f
	return null


func _centroid(men: Array) -> Vector3:
	var c := Vector3.ZERO
	if men.is_empty():
		return c
	for s in men:
		c += s.global_position
	return c / men.size()


# ---------------------------------------------------------------- visuals

func _build_flag(f: Flag) -> void:
	var n := Node3D.new()
	n.name = "Flag_" + f.letter
	battle.world_root.add_child(n)
	n.global_position = f.pos
	f.node = n

	# Physical Verlet cloth flagpole rig connected to capture progress (0.0 -> 1.0)
	var fcfg := FlagConfig.default_config()
	fcfg.pole_height = 8.0
	fcfg.hoist_min_y = POLE_LOW
	fcfg.hoist_max_y = POLE_TOP
	fcfg.flag_height = 1.48
	fcfg.pole_radius = 0.055
	var init_fac := "GERMAN" if f.owner == 0 else ("SOVIET" if f.owner == 1 else "NEUTRAL")
	f.pole_rig = FlagPoleRig.new()
	n.add_child(f.pole_rig)
	f.pole_rig.setup(fcfg, init_fac, absf(f.progress), true, false)
	f.pole_rig.haul_rope()
	f.cloth = f.pole_rig.cloth
	# The capture circle on the ground.
	f.ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = f.radius - 0.35
	tm.outer_radius = f.radius
	tm.rings = 48
	tm.ring_segments = 4
	f.ring.mesh = tm
	f.ring.scale = Vector3(1.0, 0.15, 1.0)
	f.ring.position = Vector3(0, 0.35, 0)
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.no_depth_test = false
	f.ring.material_override = rm
	f.ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(f.ring)
	f.label = Label3D.new()
	f.label.text = f.letter
	f.label.font_size = 96
	f.label.pixel_size = 0.02
	f.label.outline_size = 18
	f.label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	f.label.no_depth_test = true
	f.label.fixed_size = false
	f.label.position = Vector3(0, 9.6, 0)
	if battle.as_soldier:  # one man sees the flag, not the signs of the staff's map
		f.ring.visible = false
		f.label.visible = false
	n.add_child(f.label)


func side_color(team: int) -> Color:
	if team < 0:
		return Color(0.85, 0.85, 0.8)
	return Color(0.62, 0.68, 0.72) if team == 0 else Color(0.78, 0.18, 0.14)


func _paint(f: Flag) -> void:
	if f.pole_rig == null:
		return
	var c := side_color(f.owner)
	var held := absf(f.progress)
	var lead := 0 if f.progress > 0.0 else 1
	f.pole_rig.set_capture_state(_colours(f), held)
	var ring_c := side_color(f.owner if f.owner >= 0 else (lead if held > 0.02 else -1))
	ring_c.a = 0.55 if f.contested() else 0.35
	if f.contested():
		ring_c = Color(1.0, 0.8, 0.2, 0.6)
	(f.ring.material_override as StandardMaterial3D).albedo_color = ring_c
	f.label.modulate = c


## Whose colours are on the rope.
func _colours(f: Flag) -> String:
	if is_zero_approx(f.progress):
		return "NEUTRAL"
	return "GERMAN" if f.progress > 0.0 else "SOVIET"
