class_name Capture
extends Node
## Capture-point battle (the long five-flag mode).
##
## - A flag turns toward whichever side has men (or a crewed tank) inside its circle and the
##   other side has none. With both sides inside it is contested and does not move.
##   Taking an enemy flag means first pulling it down to neutral, then raising your own.
## - Each side starts with victory points. While the enemy holds more flags, yours bleed away;
##   every man and tank lost costs a little too. At zero the side has lost the battle.
## - Command points come in all the time, faster for every flag held, and buy reinforcements
##   that march in from your own map edge.
## - The AI plans for both sides the same way: each squad gets a flag to take or hold.

const START_VP := 500.0
const START_CP := 200.0
const TIME_LIMIT := 40.0 * 60.0
const BLEED_PER_FLAG := 0.1  # victory points per second for each flag the enemy holds more
const CAP_RATE := 0.035  # one man takes a neutral flag in ~28 s; six men in ~15 s
const MAX_MEN := 60
const MAX_TANKS := 4
const LOSS_MAN := 1.0
const LOSS_TANK := 8.0

var battle
var max_tanks := MAX_TANKS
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
	var locked := false  # out of the game for now: nobody can turn it
	var node: Node3D
	var pole_rig: FlagPoleRig
	var cloth: MeshInstance3D
	var ring: MeshInstance3D
	var label: Label3D

	func contested() -> bool:
		return present[0] > 0 and present[1] > 0


func setup(b) -> void:
	battle = b
	for f in battle.map_def["flags"]:
		var fl := Flag.new()
		fl.letter = f[0]
		var p: Vector2 = f[1]
		fl.pos = battle.terrain.on_ground(Vector3(p.x, 0.0, p.y))
		fl.radius = 26.0 if p.length() < 1.0 else 18.0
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
	if battle.get_tree().get_meta("front_battle", {}).get("year", 1941) >= 1944:  # the light tanks are long gone
		return all.filter(func(e): return not e.has("tank") or e["tank"] in ["pz3", "pz4", "t34", "kv1"])
	return all


func owned(team: int) -> int:
	var k := 0
	for f in flags:
		if f.owner == team:
			k += 1
	return k


func men_count(team: int) -> int:
	var n := 0
	for s in battle.soldiers:
		if s.team == team and s.role != "crew" and (s.is_active() or s.is_down()):
			n += 1
	for q in queue:
		if q["team"] == team and not q["item"].has("tank"):
			n += _slots(team, q["item"]).size()
	return n


func tank_count(team: int) -> int:
	var n: int = battle.active_tanks(team).size()
	for q in queue:
		if q["team"] == team and q["item"].has("tank"):
			n += 1
	return n


## Why an item cannot be bought right now ("" if it can).
func cannot_buy(team: int, item: Dictionary) -> String:
	if battle.game_over:
		return "battle over"
	if cp[team] < float(item["cost"]):
		return "not enough command points"
	if item.has("tank"):
		if tank_count(team) >= max_tanks:
			return "tank limit reached"
	elif men_count(team) + _slots(team, item).size() > MAX_MEN:
		return "troop limit reached"
	return ""


func buy(team: int, item: Dictionary) -> bool:
	if cannot_buy(team, item) != "":
		return false
	cp[team] -= float(item["cost"])
	var t := float(item.get("arrive", 30))
	queue.append({"team": team, "item": item, "eta": t, "total": t})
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
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.5
		_update_flags(0.5)
		_economy(0.5)
	for q in queue.duplicate():
		q["eta"] -= delta
		if q["eta"] <= 0.0:
			queue.erase(q)
			_arrive(q["team"], q["item"])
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
	for f in flags:
		if f.locked:
			continue
		var before_owner: int = f.owner
		if f.present[0] > 0 and f.present[1] == 0:
			f.progress = minf(1.0, f.progress + _rate(f.present[0]) * dt)
		elif f.present[1] > 0 and f.present[0] == 0:
			f.progress = maxf(-1.0, f.progress - _rate(f.present[1]) * dt)
		elif f.present[0] == 0 and f.present[1] == 0:
			# Left alone, a half-taken flag slowly returns to whoever held it.
			var rest := 0.0 if f.owner < 0 else (1.0 if f.owner == 0 else -1.0)
			f.progress = move_toward(f.progress, rest, 0.01 * dt)
		if f.owner == 0 and f.progress <= 0.0:
			f.owner = -1
		elif f.owner == 1 and f.progress >= 0.0:
			f.owner = -1
		if f.owner != 0 and f.progress >= 1.0:
			f.owner = 0
		elif f.owner != 1 and f.progress <= -1.0:
			f.owner = 1
		if f.owner != before_owner:
			_flag_changed(f, before_owner)
			if battle.game_over:
				return
		_paint(f)


func _flag_changed(f: Flag, before: int) -> void:
	if f.owner < 0:
		battle.log_event("%s lost flag %s" % [battle.team_name(before), f.letter])
	else:
		battle.log_event("%s captured flag %s" % [battle.team_name(f.owner), f.letter])
		if f.owner == battle.player_team and not battle.spectator:
			battle.hud.flash(L.tf("Flag %s captured", [f.letter]))
	if before == battle.player_team and not battle.spectator:
		battle.hud.flash(L.tf("Flag %s lost", [f.letter]))


func _rate(n: int) -> float:
	return CAP_RATE * minf(1.0 + 0.2 * (n - 1), 2.0)


func _economy(dt: float) -> void:
	var o := [owned(0), owned(1)]
	for team in range(2):
		# Most of the income is the same for both: losing ground must not mean losing the war.
		cp[team] += (1.0 + 0.25 * o[team]) * dt
		var diff: int = o[1 - team] - o[team]
		if diff > 0:
			var bleed := BLEED_PER_FLAG * diff
			if o[1 - team] == flags.size():
				bleed += 0.2  # holding every flag finishes it sooner
			vp[team] = maxf(0.0, vp[team] - bleed * dt)
		if vp[team] < START_VP * 0.25 and not _warned[team]:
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
	return [str(int(vp[team])), "TICKETS", str(int(vp[1 - team])), "ENEMY", vp[team] / START_VP, vp[1 - team] / START_VP]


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
	return Vector3(home_x, 0.0, z)


func _arrive(team: int, item: Dictionary) -> void:
	var at := arrival_point(team)
	var label := _label(team, item)
	if item.has("tank"):
		var t = battle.spawn_tank(team, str(item["tank"]), at.z)
		if t != null:
			battle.log_event("%s arrived" % t.display_name)
			if team == battle.player_team and not battle.spectator:
				battle.hud.flash(L.tf("%s arrived", [t.display_name]))
		return
	var sq: int = battle.spawn_squad(team, _slots(team, item), at, label)
	battle.log_event("%s: %s arrived" % [battle.team_name(team), battle.squad_name(team, sq)])
	if team == battle.player_team and not battle.spectator:
		battle.hud.flash(L.tf("%s arrived", [battle.squad_name(team, sq)]))


func _label(team: int, item: Dictionary) -> String:
	var key: String = item["id"]
	if key == "rifle":
		return ""  # rifle squads take the next number of the faction's own names
	var c: Dictionary = _label_counts[team]
	c[key] = int(c.get(key, 0)) + 1
	return "%s %d" % [item.get("label", item["name"]), c[key]]


## The AI picks something it wants and saves up for it.
func _ai_buy(team: int) -> void:
	_ai_wait[team] -= 8.0
	if _ai_wait[team] > 0.0:
		return
	var cat := catalog(team)
	if cat.is_empty():
		return
	if _ai_wish[team] == null:
		var weights := {"rifle": 3.0, "assault": 2.0, "mg": 2.0, "sniper": 0.8, "medics": 0.8, "mortar": 0.9,
			"atr": 0.4 + 0.5 * tank_count(1 - team)}
		var total := 0.0
		var pick: Array = []
		for item in cat:
			var w: float = weights.get(item["id"], 0.0)
			if item.has("tank"):
				w = 1.6 if tank_count(team) < max_tanks - 1 else 0.0
				if battle.no_tanks:
					w = 0.0
			pick.append([item, w])
			total += w
		var r := randf() * total
		for pw in pick:
			r -= pw[1]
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
		_ai_wait[team] = [40.0, 25.0, 15.0][battle.difficulty] if team != battle.player_team else 25.0
	elif why != "not enough command points":
		_ai_wish[team] = null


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
	targets.sort_custom(func(a, b): return absf(a.pos.x - home_x) < absf(b.pos.x - home_x))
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
			if score < best_score:
				best_score = score
				best = f
		if best != null:
			load[best.letter] = int(load.get(best.letter, 0)) + 1
			if c.flag_goal == null or (c.flag_goal as Vector3).distance_to(best.pos) > 1.0:
				c.set_flag(best.pos, best.radius, best.letter)
	# Tanks follow the busiest goal of the moment.
	for t in battle.active_tanks(team):
		var tf: Flag = active[0]
		var near := INF
		for f in active:
			var d: float = t.global_position.distance_to(f.pos)
			if d < near:
				near = d
				tf = f
		t.capture_goal = tf.pos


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
	fcfg.hoist_min_y = 2.0
	fcfg.hoist_max_y = 7.6
	fcfg.flag_width = 2.4
	fcfg.flag_height = 1.48
	fcfg.pole_radius = 0.08
	var init_fac := "GERMAN" if f.owner == 0 else ("SOVIET" if f.owner == 1 else "NEUTRAL")
	f.pole_rig = FlagPoleRig.new()
	n.add_child(f.pole_rig)
	f.pole_rig.setup(fcfg, init_fac, absf(f.progress), true, false)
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
	var fac := "NEUTRAL"
	if f.owner == 0 or (f.owner < 0 and f.progress > 0.05):
		fac = "GERMAN"
	elif f.owner == 1 or (f.owner < 0 and f.progress < -0.05):
		fac = "SOVIET"
	f.pole_rig.set_capture_state(fac, held)
	var ring_c := side_color(f.owner if f.owner >= 0 else (lead if held > 0.02 else -1))
	ring_c.a = 0.55 if f.contested() else 0.35
	if f.contested():
		ring_c = Color(1.0, 0.8, 0.2, 0.6)
	(f.ring.material_override as StandardMaterial3D).albedo_color = ring_c
	f.label.modulate = c
