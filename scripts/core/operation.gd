class_name Operation
extends Platoon
## The battles with a mission (see BattleModes): the army is bought and laid out as in Platoon, the
## objectives are flags as in Capture, and each mode has its own rules on top.
##
## It is both battle.capture (flags, minimap, points for fire support) and battle.platoon (cards,
## deployment). Everything happens around the middle of the map, so nobody marches for ten minutes.

const REACH := 320.0  # no start line further out than this
const WAVE_GAP := 170.0
const HOLD_GOAL := 240.0
const MEETING_VP := 150.0
const FUSE := 10.0
const HOUR := {"breakthrough": 600.0, "defence": 600.0, "raid": 900.0, "encircled": 1200.0,
	"crossing": 1800.0, "meeting": 1500.0, "armour": 1200.0}
const LINE_TIME := 330.0  # what a taken line adds to the clock

var kind := ""
var clock := 0.0
## The one who has to do something: takes the lines, raids, breaks out. The other one is in his way.
var attacker := 0
var spent := 0
var wave := 0
var waves := 6
var wave_left := 60.0
var held := [0.0, 0.0]
var line := 0  # breakthrough: the line being fought over
var saved := 0
var needed := 0
var exit_x := 0.0
var exit_goal := Vector3.ZERO
var zone_c := Vector3.ZERO  # deployment circle, when zone_r > 0
var zone_r := 0.0
var _start := [Vector3.ZERO, Vector3.ZERO]
var _look := [Vector3.RIGHT, Vector3.LEFT]
var _wave_size := 1
var _fuses: Array = []  # {flag, left}
var _rule := 0.0
var _think := [2.0, 4.0]
var _pursuit := 150.0
var _posts: Array = []  # encircled: where the men in the way stand
var _woken := false
var _blown := 0
var _rubble: Node3D


func brief() -> String:
	return str(BattleModes.get_mode(kind).get("brief", ""))


# ---------------------------------------------------------------- setting the scene

func open(b, mode_id: String, roster: Dictionary) -> void:
	kind = mode_id
	setup(b)
	battle.SPAWN_X = minf(battle.SPAWN_X, REACH)
	clock = float(HOUR.get(kind, 0.0))
	var rules := BattleModes.get_mode(kind)
	max_tanks = int(rules.get("tanks", MAX_TANKS))
	var me: int = battle.player_team
	var foe := 1 - me
	attacker = foe if kind in ["hold", "last_stand", "defence"] else me
	var spots := _spots(me)
	var home: Vector3 = spots[0]
	var mid: Vector3 = spots[1]
	var far: Vector3 = spots[2]
	var out := Vector3(-1.0 if me == 0 else 1.0, 0.0, 0.0)  # from the enemy towards home
	spent = _bill(me, roster)
	cp[me] = float(maxi(0, int(rules.get("points", BUDGET)) - spent))
	var share: float = [0.8, 1.0, 1.2][battle.difficulty]
	_look[me] = -out
	_look[foe] = out
	match kind:
		"hold", "last_stand":
			waves = [5, 6, 7][battle.difficulty]
			_add_flag("A", home, 26.0, me)
			_put_side(me, home, 85.0)
			_field(me, roster)
		"breakthrough", "defence":
			var lines: Array = [home, mid, far] if kind == "breakthrough" else [far, mid, home]
			for i in range(3):
				_add_flag("ABC"[i], lines[i], 24.0, 1 - attacker)
				flags[i].locked = i > 0
			var push: Vector3 = _look[attacker]
			_start[attacker] = _ground(lines[0] - push * 235.0)
			_start[1 - attacker] = _ground(lines[0] + push * 12.0)
			if attacker != me:
				zone_c = _start[me] + push * 45.0
				zone_r = 110.0
			_field(me, roster)
			if attacker == me:
				# Every line has its garrison: fewer men in each, on better ground.
				var parts := _split(foe, _army(foe, int(spent * share * 0.95)), [0.4, 0.3, 0.3])
				for i in [2, 1, 0]:
					_start[foe] = _ground(lines[i] + push * 12.0)
					_field(foe, parts[i])
			else:
				_field(foe, _army(foe, int(spent * share * 1.25)))
			cp[foe] = cp[me] * share * (0.6 if attacker == me else 1.2)
		"crossing":
			_add_flag("A", mid, 26.0, -1)
			_start[me] = _ground(mid + out * 200.0)
			_start[foe] = _ground(mid - out * 200.0)
			_field(me, roster)
			_field(foe, _army(foe, int(spent * share)))
			cp[foe] = cp[me] * share
		"meeting":
			_add_flag("A", home, 20.0, me)
			_add_flag("B", mid, 24.0, -1)
			_add_flag("C", far, 20.0, foe)
			vp = [MEETING_VP, MEETING_VP]
			_start[me] = _ground(home + out * 110.0)
			_start[foe] = _ground(far - out * 110.0)
			_field_in_parts(me, roster)
			_field_in_parts(foe, _army(foe, int(spent * share)))
			cp[foe] = cp[me] * share
		"encircled":
			exit_x = clampf(home.x + out.x * 150.0, -battle.MAP_HALF + 25.0, battle.MAP_HALF - 25.0)
			exit_goal = _ground(Vector3(exit_x + out.x * 12.0, 0.0, home.z))
			_add_flag("EXIT", _ground(Vector3(exit_x, 0.0, home.z)), 16.0, me)
			flags[0].locked = true
			_look[me] = out  # home is behind the enemy
			_look[foe] = -out
			_put_side(me, far, 75.0)
			_field(me, roster)
			_posts = [mid, home]
			var n := 0
			for r in _split(foe, _army(foe, int(spent * share * 0.45)), [0.5, 0.5]):
				_start[foe] = _ground(_posts[n] + out * 14.0)
				_field(foe, r)
				n += 1
			_start[foe] = _ground(far - out * 210.0)
			_look[foe] = out
			cp[me] = 0.0
			needed = maxi(1, ceili(battle._infantry_count(me) * 0.5))
		"raid":
			var side := out.cross(Vector3.UP)
			var dumps: Array = [far, far - out * 45.0 + side * 105.0, far - out * 45.0 - side * 105.0]
			var guards := _split(foe, _army(foe, int(spent * share * 0.7)), [0.4, 0.3, 0.3])
			_rubble = Node3D.new()
			battle.world_root.add_child(_rubble)
			for i in range(3):
				_add_flag("ABC"[i], _ground(dumps[i]), 13.0, foe)
				_stack_dump(flags[i].pos, foe)
				_start[foe] = flags[i].pos - out * 9.0
				_field(foe, guards[i])
			_start[foe] = _ground(far - out * 190.0)
			_start[me] = _ground(far + out * 190.0)
			_field(me, roster)
		"armour":
			_open_field()
			_field(me, roster)
			_field(foe, _army(foe, int(spent * share)))
			cp[foe] = cp[me] * share
	_reserves()


## Three places in a line from our side to theirs: the flags of the map nearest its middle.
func _spots(me: int) -> Array:
	var all: Array = []
	for f in battle.map_def.get("flags", []):
		all.append(f[1])
	all.sort_custom(func(a, b): return absf(a.y) < absf(b.y))
	var line3: Array = all.slice(0, 3)
	var land: Dictionary = battle.map_def.get("country", {})
	if int(land.get("town", 0)) == 2:
		line3 = _thick_of_it(true)
	elif float(land.get("woods", 0.0)) > 0.45 and int(land.get("town", 0)) <= 0:
		line3 = _thick_of_it(false)
	if line3.size() < 3:
		var w: float = battle.SPAWN_X * 0.45
		line3 = [Vector2(-w, 0.0), Vector2.ZERO, Vector2(w, 0.0)]
	line3.sort_custom(func(a, b): return a.x < b.x)
	if me == 1:
		line3.reverse()
	return line3.map(func(p): return _ground(Vector3(p.x, 0.0, p.y)))


## In a forest nobody fights for a village, and in a city nobody fights for a meadow: three places in a
## line where the trees, or the houses, stand thickest.
func _thick_of_it(houses: bool) -> Array:
	var woods: Array = battle.map_def.get("woods", [])
	var plots: Array = battle.map_def.get("plots", [])
	var hyd = battle.map_def.get("hydrology", null)
	var best := Vector2.INF
	var most := -INF
	for cx in range(-180, 181, 30):
		for cz in range(-420, 421, 30):
			var score := -absf(cx) * 0.02 - absf(cz) * 0.01
			for i in range(-9, 10):
				for k in range(-3, 4):
					var p := Vector2(cx + i * 25.0, cz + k * 25.0)
					if hyd != null and hyd.is_water(p, 2.0):
						score -= 2.0
					elif not houses and woods.any(func(w): return w.has_point(p)):
						score += 1.0
			for q in plots:
				var d: Vector2 = ((q["p"] as Vector2) - Vector2(cx, cz)).abs()
				if houses:
					if d.x < 170.0 and d.y < 75.0:
						score += 2.0
				elif d.x < 240.0 and d.y < 90.0:
					score -= 3.0
			if score > most:
				most = score
				best = Vector2(cx, cz)
	var step := Vector2(105.0 if houses else 130.0, 0.0)
	return [best - step, best, best + step]


## The nearest place there a man can stand.
func _ground(p: Vector3) -> Vector3:
	p = battle.clamp_to_map(p)
	var c: Vector2i = battle.grid.nearest_walkable(battle.grid.world_to_cell(p))
	if c.x >= 0:
		p = battle.grid.cell_to_world(c)
	return battle.terrain.on_ground(p)


func _put_side(team: int, at: Vector3, r: float) -> void:
	_start[team] = at
	zone_c = at
	zone_r = r


func _add_flag(letter: String, at: Vector3, radius: float, owner: int) -> void:
	var f := Flag.new()
	f.letter = letter
	f.pos = mast_ground(at)
	f.radius = radius
	f.owner = owner
	f.progress = 0.0 if owner < 0 else (1.0 if owner == 0 else -1.0)
	flags.append(f)
	_build_flag(f)
	_paint(f)


## A field where tanks have room: the armies stand north and south of it, so the river stays aside.
func _open_field() -> void:
	var best := Vector3.ZERO
	var best_open := -1
	for cx in [0.0, -140.0, 140.0, -220.0, 220.0, -300.0, 300.0]:
		if absf(cx) > battle.MAP_HALF - 90.0:
			continue
		for cz in [0.0, -120.0, 120.0]:
			var open := 0
			for i in range(-5, 6):
				for k in range(-11, 12):
					var p := Vector3(cx + i * 14.0, 0.0, clampf(cz + k * 18.0, -battle.MAP_HALF + 10.0, battle.MAP_HALF - 10.0))
					if battle.vgrid.is_walkable(battle.vgrid.world_to_cell(p)):
						open += 1
			# He who has the middle of the map has the better view: a slight wish for it.
			open -= int(absf(cx) * 0.02 + absf(cz) * 0.02)
			if open > best_open:
				best_open = open
				best = Vector3(cx, 0.0, cz)
	var me: int = battle.player_team
	var gap := minf(270.0, battle.MAP_HALF - absf(best.z) - 20.0)
	_start[me] = battle.terrain.on_ground(best + Vector3(0.0, 0.0, gap))
	_start[1 - me] = battle.terrain.on_ground(best - Vector3(0.0, 0.0, gap))
	_look[me] = Vector3.FORWARD
	_look[1 - me] = Vector3.BACK
	_posts = [battle.terrain.on_ground(best)]
	zone_c = _start[me]
	zone_r = 70.0


## What the enemy brings for that many points.
func _army(team: int, points: int) -> Dictionary:
	if kind == "armour":
		return random_tanks(catalog(team), points, max_tanks - 1)
	return _sent(team, random_roster(catalog(team), points, not battle.no_tanks))


## Deals an army into parts of about these shares of its worth, riflemen first.
func _split(team: int, roster: Dictionary, shares: Array) -> Array:
	var parts: Array = []
	var cost: Array = []
	for _s in shares:
		parts.append({})
		cost.append(0.0)
	for item in armoury(team):
		for _k in range(int(roster.get(item["id"], 0))):
			var to := 0
			for i in range(shares.size()):
				if cost[i] / shares[i] < cost[to] / shares[to]:
					to = i
			parts[to][item["id"]] = int(parts[to].get(item["id"], 0)) + 1
			cost[to] += float(item["cost"])
	return parts


## Meeting engagement: the vanguard is on the field, the rest is still on the road.
func _field_in_parts(team: int, roster: Dictionary) -> void:
	var parts := _split(team, roster, [0.45, 0.3, 0.25])
	_field(team, parts[0])
	for i in [1, 2]:
		for item in armoury(team):
			for _k in range(int(parts[i].get(item["id"], 0))):
				queue.append({"team": team, "cmdr": seat[team], "item": item, "eta": 120.0 * i, "total": 120.0 * i})


func _stack_dump(at: Vector3, team: int) -> void:
	var pf := PropField.new()
	battle.world_root.add_child(pf)
	pf.setup(battle.structures, battle.terrain, battle.grid)
	var ammo := "ammo_de" if team == 0 else "ammo_su"
	for e in [[ammo, 3.2, 0.0], [ammo, 3.0, 1.3], ["crate_stack", 4.6, 2.3], ["drums", 4.4, 3.4], [ammo, 5.2, 4.3], ["ammo_open", 3.6, 5.3]]:
		pf.put(e[0], Vector2(at.x + cos(e[2]) * e[1], at.z + sin(e[2]) * e[1]), float(e[2]) + 0.4)
	pf.finish()


# ---------------------------------------------------------------- the player's zone and the road in

func start_of(team: int) -> Vector3:
	return _start[team]


func look_of(team: int) -> Vector3:
	return _look[team]


func zone_x() -> float:
	return _start[battle.player_team].x + _look[battle.player_team].x * 40.0


func in_zone(p: Vector3) -> bool:
	if zone_r > 0.0:
		return Vector2(p.x - zone_c.x, p.z - zone_c.z).length() <= zone_r
	return super.in_zone(p)


func arrival_point(team: int) -> Vector3:
	if zone_r > 0.0 and team == battle.player_team and kind != "armour":
		return _ground(zone_c - _look[team] * (zone_r + 70.0))  # up the road from the rear
	return _start[team]


func _arrive(team: int, item: Dictionary) -> void:
	var fwd: Vector3 = _look[team]
	var rally := _ground(arrival_point(team) + fwd.cross(Vector3.UP) * randf_range(-45.0, 45.0))
	var at := entry_point(rally, -fwd.normalized())
	var lead: bool = team == battle.player_team and not battle.autobattle and not battle.as_soldier
	var who := str(item["name"])
	if item.has("tank"):
		var t = _tank_at(team, str(item["tank"]), at)
		if t != null:
			who = t.display_name
			send_in([t], rally, -fwd.normalized(), lead)
	else:
		var sq: int = battle.spawn_squad(team, _slots(team, item), at, _label(team, item), fwd)
		who = battle.squad_name(team, sq)
		send_in(battle.squad_members(team, sq), rally, -fwd.normalized(), lead)
	battle.log_event("%s: %s arrived" % [battle.team_name(team), who])
	if team == battle.player_team and not battle.spectator and not battle.as_soldier:
		battle.hud.flash(L.tf("%s arrived", [who]))


func cannot_buy(team: int, item: Dictionary) -> String:
	if kind == "encircled" and team == attacker:
		return "surrounded: nothing gets through"
	if kind == "armour" and not item.has("tank"):
		return "tanks only in this battle"
	return super.cannot_buy(team, item)


# ---------------------------------------------------------------- the rules

func _physics_process(delta: float) -> void:
	if battle == null or not battle.ready_done or battle.game_over:
		return
	super._physics_process(delta)
	haul(delta)
	if battle.game_over:
		return
	_rule -= delta
	if _rule <= 0.0:
		_rule += 0.5
		_update_flags(0.5)
		_rules(0.5)
	if battle.game_over:
		return
	for team in battle.commander_teams():
		_think[team] -= delta
		if _think[team] <= 0.0:
			_think[team] = 8.0
			plan(team)


func _rules(dt: float) -> void:
	var me: int = battle.player_team
	var foe := 1 - me
	if clock > 0.0:
		clock = maxf(0.0, clock - dt)
	match kind:
		"hold", "last_stand":
			_waves(dt, me, foe)
		"breakthrough", "defence":
			cp[1 - attacker] += (1.3 if battle.as_soldier else 0.6) * dt
			if battle.as_soldier:
				cp[attacker] += 1.3 * dt  # fresh men keep coming: an attack of a quarter of an hour
				cp[battle.player_team] += 0.3 * dt  # nobody leads his side by hand
			if beaten(attacker):
				_end(1 - attacker, "The attack is broken.")
			elif clock <= 0.0 and flags[line].present[attacker] == 0:
				_end(1 - attacker, "The attack ran out of time on line %s." % flags[line].letter)
			elif beaten(1 - attacker):
				_end(attacker, "The defence has collapsed.")
		"crossing":
			for team in range(2):
				cp[team] += 0.5 * dt
			var f: Flag = flags[0]
			if f.owner >= 0 and not f.contested():
				held[f.owner] += dt
				if held[f.owner] >= HOLD_GOAL:
					_end(f.owner, "%s held the objective long enough." % battle.team_name(f.owner))
			if clock <= 0.0:
				_end(_ahead(held), "Time is up.")
			_check_beaten()
		"meeting":
			if battle.as_soldier:
				for team in range(2):
					cp[team] += 0.4 * dt
			var a := owned(0)
			var b := owned(1)
			if a != b:
				var under := 0 if a < b else 1
				vp[under] = maxf(0.0, vp[under] - (0.13 if battle.as_soldier else 0.22) * absi(a - b) * dt)
			for team in range(2):
				if vp[team] <= 0.0 and not battle.game_over:
					_end(1 - team, "%s lost the ground that mattered." % battle.team_name(team))
			if clock <= 0.0:
				_end(_ahead(vp), "Time is up.")
			_check_beaten()
		"encircled":
			_breakout(dt, me, foe)
		"raid":
			_raid(dt, me, foe)
		"armour":
			for team in range(2):
				if tank_count(team) == 0:
					_end(1 - team, "%s has no tanks left." % battle.team_name(team))
					return
			if clock <= 0.0:
				_end(_ahead([tank_count(0), tank_count(1)]), "Time is up.")


func _end(w: int, why: String) -> void:
	battle.end_battle(w, why)


func _ahead(score: Array) -> int:
	return -1 if is_equal_approx(score[0], score[1]) else (0 if score[0] > score[1] else 1)


## No infantry worth the name left, and none on the road.
func beaten(team: int) -> bool:
	if reserve_coming(team):
		return false
	var mine: int = battle._infantry_count(team)
	var theirs: int = battle._infantry_count(1 - team)
	return mine == 0 or (mine <= 3 and theirs >= 5 and theirs >= mine * 3)


func _check_beaten() -> void:
	for team in range(2):
		if not battle.game_over and beaten(team):
			_end(1 - team, "%s infantry is destroyed or routed." % battle.team_name(team))


## Hold the Line and Last Stand.
func _waves(dt: float, me: int, foe: int) -> void:
	if flags[0].owner == foe:
		_lost_the_village(foe, "The enemy has the village.")
		return
	if beaten(me) and battle._infantry_count(foe) > 0:
		_lost_the_village(foe, "Nobody is left to hold the village.")
		return
	wave_left -= dt
	var left: int = battle._infantry_count(foe)
	var broken := wave > 0 and left <= maxi(1, int(_wave_size * 0.2))
	if broken and wave >= waves and kind == "hold":
		_end(me, "The last wave is broken. The village holds.")
		return
	if broken and wave_left > 30.0:
		wave_left = 30.0
		cp[me] += 130.0
		_say("Wave %d broken. +130 points" % wave)
	if wave_left > 0.0 or (kind == "hold" and wave >= waves):
		return
	wave += 1
	wave_left = WAVE_GAP
	var points := spent * float([0.8, 1.0, 1.2][battle.difficulty]) * (0.32 + 0.11 * wave)
	var ang := randf_range(-1.15, 1.15)
	var dir: Vector3 = (_look[me] as Vector3).rotated(Vector3.UP, ang)
	_start[foe] = _ground(zone_c + dir * 235.0)
	_look[foe] = -dir
	var before: int = battle._infantry_count(foe)
	if before < 50:
		_field(foe, _army(foe, int(points)))
	_wave_size = maxi(1, battle._infantry_count(foe))
	_say("Wave %d coming from the %s" % [wave, compass(dir)])
	plan(foe)


func _lost_the_village(foe: int, why: String) -> void:
	if kind == "last_stand":
		var done := maxi(0, wave - 1)
		var best := int(Settings.records.get("last_stand", 0))
		if done > best and not battle.autobattle:
			Settings.records["last_stand"] = done
			Settings.save()
			why += " New record: %d waves broken." % done
		else:
			why += " Waves broken: %d. Best: %d." % [done, maxi(best, done)]
	_end(foe, why)


static func compass(d: Vector3) -> String:
	# North is -z, as on the minimap.
	var names := ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"]
	return names[posmod(roundi(atan2(d.z, d.x) / (TAU / 8.0)), 8)]


func _breakout(dt: float, me: int, foe: int) -> void:
	var side: float = _look[me].x
	for s in battle.active_soldiers(me):
		if s.role != "crew" and (s.global_position.x - exit_x) * side > 0.0:
			saved += 1
			battle.selected.erase(s)
			s.leave_field()
	for t in battle.active_tanks(me):
		if (t.global_position.x - exit_x) * side > 0.0:
			battle.selected.erase(t)
			t.leave_field()
	var left: int = battle._infantry_count(me)
	if saved >= needed and clock > 120.0:
		clock = 120.0
		_say("Enough men are home. Two minutes to bring in the rest")
	if saved >= needed and left == 0:
		_end(me, "%d men are home." % saved)
	elif saved + left < needed:
		_end(me if saved >= needed else foe, "Too few men are left to break out. %d got home." % saved)
	elif clock <= 0.0:
		_end(me if saved >= needed else foe, "The ring has closed. %d men got home." % saved)
	if battle.game_over:
		return
	_pursuit -= dt
	if _pursuit <= 0.0:
		_pursuit = 170.0
		if battle._infantry_count(foe) < 45:
			_field(foe, _army(foe, int(maxf(150.0, spent * 0.22 * float([0.8, 1.0, 1.2][battle.difficulty])))))
			_say("The enemy is closing in from behind")


func _raid(dt: float, me: int, foe: int) -> void:
	for e in _fuses.duplicate():
		e["left"] -= dt
		if e["left"] <= 0.0:
			_fuses.erase(e)
			_blow(e["flag"], me, foe)
	if battle.game_over:
		return
	if clock <= 0.0 and _fuses.is_empty():
		_end(foe, "Dawn is here and the dumps still stand.")
	elif beaten(me) and _fuses.is_empty():
		_end(foe, "The raiders are finished.")


func _blow(f: Flag, me: int, foe: int) -> void:
	flags.erase(f)
	if is_instance_valid(f.node):
		f.node.queue_free()
	_blown += 1
	# The dump goes up in one big blast and a few after it.
	battle.blast(f.pos + Vector3.UP * 0.6, {"radius": 15.0, "suppress_radius": 45.0, "damage": 320.0, "struct_radius": 9.0, "fire": 0.3}, me, null)
	for k in range(3):
		var a := randf() * TAU
		var p: Vector3 = battle.terrain.on_ground(f.pos + Vector3(cos(a), 0.0, sin(a)) * 4.5)
		get_tree().create_timer(0.5 + k * 0.7, false).timeout.connect(func():
			if is_instance_valid(battle) and not battle.game_over:
				battle.fx.explosion(p)
				battle.sound.explosion(p, false))
	battle.fx.smoke_column(_rubble, f.pos + Vector3.UP * 0.5)
	if _blown >= 3:
		_end(me, "All three dumps are gone.")
		return
	_say("Dump %s is gone. %d to go" % [f.letter, 3 - _blown])
	if not _woken:
		_woken = true
		_field(foe, _army(foe, int(spent * 0.4 * float([0.8, 1.0, 1.2][battle.difficulty]))))
		_say("Dump %s is gone. The enemy is awake: more men are coming" % f.letter)


func charges() -> bool:
	return kind == "raid"


func _flag_changed(f: Flag, before: int) -> void:
	match kind:
		"raid":
			if before != attacker and f.owner < 0:
				f.locked = true
				_fuses.append({"flag": f, "left": FUSE})
				_say("Charges set at dump %s. Get clear!" % f.letter)
		"breakthrough", "defence":
			if f.owner == attacker:
				f.locked = true
				if line >= 2:
					_end(attacker, "All three lines are taken.")
					return
				line += 1
				flags[line].locked = false
				clock += LINE_TIME
				cp[attacker] += 200.0
				# The next men of both sides come up behind the new line.
				_start[attacker] = _ground(f.pos - _look[attacker] * 60.0)
				_start[1 - attacker] = _ground(flags[line].pos + _look[attacker] * 90.0)
				_say("Line %s has fallen. Next: line %s" % [f.letter, flags[line].letter])
				for team in battle.commander_teams():
					plan(team)
		"encircled", "armour":
			pass
		_:
			super._flag_changed(f, before)


func on_loss(team: int, is_tank: bool) -> void:
	if kind == "meeting":
		vp[team] = maxf(0.0, vp[team] - (4.0 if is_tank else 0.5))


func _say(text: String) -> void:
	battle.log_event(text)
	if not battle.background:
		battle.hud.flash(text)


# ---------------------------------------------------------------- what the AI goes for

## [place, radius, letter, how many squads at most]
func _goals(team: int) -> Array:
	var out: Array = []
	match kind:
		"hold", "last_stand", "crossing":
			out.append([flags[0].pos, flags[0].radius, "A", 99])
		"breakthrough", "defence":
			for i in range(line, 3 if team != attacker else line + 1):
				out.append([flags[i].pos, flags[i].radius, flags[i].letter, 99])
		"encircled":
			if team == attacker:
				out.append([exit_goal, 10.0, "EXIT", 99])
			else:
				for i in range(_posts.size()):
					out.append([_posts[i], 30.0, "post %d" % (i + 1), 2])
				var men: Array = battle.active_soldiers(attacker)
				if not men.is_empty():
					out.append([_ground(_centroid(men)), 30.0, "the pocket", 99])
		"raid":
			for f in flags:
				if not f.locked:
					out.append([f.pos, f.radius * 0.8 if team == attacker else 22.0, f.letter, 99])
			if team == attacker and out.size() > 1:
				var c := _centroid(battle.active_soldiers(team))
				out.sort_custom(func(a, b): return a[0].distance_to(c) < b[0].distance_to(c))
				out = [out[0]]  # one dump at a time, all together
			elif out.is_empty() and team != attacker:
				out.append([_start[attacker], 40.0, "the raiders", 99])
			elif out.is_empty():
				out.append([_start[team], 25.0, "home", 99])
		"armour":
			out.append([_posts[0], 40.0, "", 99])
	return out


## Where the infantry stays put, or goes the other way, the player's tanks do not wander off alone.
func tanks_wait() -> bool:
	return kind in ["hold", "last_stand", "defence", "encircled", "armour"]


func plan(team: int) -> void:
	if kind == "meeting":
		super.plan(team)
		return
	var goals := _goals(team)
	if goals.is_empty():
		return
	var load := []
	for _g in goals:
		load.append(0)
	var free: Array = []
	for c in battle.commanders:
		if c.team != team or battle.squad_members(team, c.squad).is_empty():
			continue
		var kept := false
		for i in range(goals.size()):
			# A goal that moves (the pocket) is followed, but not at every step.
			if c.flag_goal != null and c.flag_letter == goals[i][2] and (c.flag_goal as Vector3).distance_to(goals[i][0]) < 35.0 and load[i] < goals[i][3]:
				load[i] += 1
				kept = true
				break
		if not kept:
			free.append(c)
	for c in free:
		var at := _centroid(battle.squad_members(team, c.squad))
		var best := -1
		var best_score := INF
		for i in range(goals.size()):
			if load[i] >= goals[i][3]:
				continue
			var score: float = at.distance_to(goals[i][0]) + 90.0 * load[i]
			if score < best_score:
				best_score = score
				best = i
		if best >= 0:
			load[best] += 1
			c.set_flag(goals[best][0], goals[best][1], goals[best][2])
	for t in battle.active_tanks(team):
		var near: Array = goals[0]
		for g in goals:
			if t.global_position.distance_to(g[0]) < t.global_position.distance_to(near[0]):
				near = g
		t.capture_goal = near[0]
		if kind == "encircled" and team == attacker:
			t.capture_goal = null
			t.order_move(exit_goal, false, false)


# ---------------------------------------------------------------- what the screen shows

static func clock_text(s: float) -> String:
	return "%02d:%02d" % [int(s) / 60, int(s) % 60]


## [our number, its caption, their number, its caption, our bar 0..1, their bar 0..1]; -1: no bar.
func board(team: int) -> Array:
	var foe := 1 - team
	var men: int = battle._infantry_count(team)
	match kind:
		"hold":
			return [str(men), "OUR MEN", "%d/%d" % [wave, waves], "WAVE", -1.0, float(wave) / waves]
		"last_stand":
			return [str(men), "OUR MEN", str(wave), "WAVE", -1.0, -1.0]
		"breakthrough", "defence":
			return [str(men), "OUR MEN", clock_text(clock), "TIME LEFT", -1.0, clampf(clock / 600.0, 0.0, 1.0)]
		"crossing":
			return [clock_text(held[team]), "WE HELD IT", clock_text(held[foe]), "ENEMY", held[team] / HOLD_GOAL, held[foe] / HOLD_GOAL]
		"encircled":
			return ["%d/%d" % [saved, needed], "MEN HOME", clock_text(clock), "TIME LEFT", clampf(float(saved) / needed, 0.0, 1.0), -1.0]
		"raid":
			return ["%d/3" % _blown, "DUMPS BLOWN", clock_text(clock), "TIME LEFT", _blown / 3.0, -1.0]
		"armour":
			return [str(tank_count(team)), "OUR TANKS", str(tank_count(foe)), "ENEMY", -1.0, -1.0]
	return [str(ceili(vp[team])), "TICKETS", str(ceili(vp[foe])), "ENEMY", vp[team] / MEETING_VP, vp[foe] / MEETING_VP]


func task(team: int) -> String:
	match kind:
		"hold", "last_stand":
			if kind == "hold" and wave >= waves:
				return "HOLD THE VILLAGE: THIS IS THE LAST WAVE"
			return "HOLD THE VILLAGE: NEXT WAVE IN %d S" % ceili(wave_left)
		"breakthrough", "defence":
			return ("TAKE LINE %s" if team == attacker else "HOLD LINE %s") % flags[line].letter
		"crossing":
			return "HOLD THE OBJECTIVE FOR %s" % clock_text(HOLD_GOAL)
		"encircled":
			return "GET YOUR MEN PAST THE EXIT LINE"
		"raid":
			for e in _fuses:
				return "FUSE BURNING AT DUMP %s: %d S" % [e["flag"].letter, ceili(e["left"])]
			return "SEND TWO MEN TO A DUMP TO SET THE CHARGES"
		"armour":
			return "DESTROY THE ENEMY TANKS"
	return "HOLD MORE FLAGS THAN THE ENEMY"
