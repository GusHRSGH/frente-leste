class_name Platoon
extends Capture
## Platoon against platoon: each side picks its army with points before the battle and keeps what is
## left as a reserve. It shares the buying, queueing and arriving of Capture, without the flags.
##
## - Deployment (the pause the battle opens with): a card is placed with a click, anywhere in our own
##   zone, and an order inside the zone moves the men there at once.
## - Once the battle runs, a card calls the unit in from our map edge.
## - The enemy starts with an army worth the same as the one the player picked, and has the same reserve.

const BUDGET := 1500
const DEFAULT := {
	0: {"rifle": 2, "mg": 1, "medics": 1, "pz3": 1, "pz2": 1},
	1: {"rifle": 2, "mg": 1, "medics": 1, "t34": 1, "t40": 1},
}

## Is the player still laying out the army?
var deploying := false
## The card in hand, waiting for a click on the ground.
var placing = null


static func default_roster(team: int, mode := "platoon", date := -1.0) -> Dictionary:
	if mode == "armour":
		return Era.roster({"pz4": 1, "pz3": 3, "pz38t": 2} if team == 0 else {"t34": 3, "bt7": 1, "t26": 2}, date)
	return Era.roster(DEFAULT[team], date)


## Points a roster costs; items the side does not have count for nothing.
static func cost_of(cat: Array, roster: Dictionary) -> int:
	var n := 0
	for item in cat:
		n += int(item["cost"]) * int(roster.get(item["id"], 0))
	return n


## What a side fields when nobody picks: riflemen first, then a mix, never over the limits.
static func random_roster(cat: Array, points: int, with_tanks: bool) -> Dictionary:
	var out := {}
	var men := 0
	var armour := 0
	var left := points
	var weights := {"rifle": 3.0, "patrol": 0.8, "assault": 2.0, "mg": 2.0, "atr": 1.0, "mortar": 1.0, "sniper": 0.8, "medics": 0.7,
		"pioniere": 0.9, "sappers": 0.9, "panzerjaeger": 0.9, "tank_hunters": 0.9, "observer": 0.7, "panzergrenadier": 1.2, "guards": 1.2, "shtrafbat": 1.0, "mortar_med": 0.7}
	var tank_weights := {"opel_blitz": 0.35, "zis5": 0.35, "sdkfz251": 0.75, "sdkfz222": 0.85, "ba10": 0.85,
		"stug3": 1.35, "marder2": 1.15, "su76": 1.15, "su85": 1.35, "pz4_h": 1.4, "panther": 1.15, "tiger1": 0.95, "t34_85": 1.4, "is2": 0.95}
	while true:
		var pool: Array = []
		var total := 0.0
		for item in cat:
			var w: float = weights.get(item["id"], 0.0)
			if item.has("tank"):
				w = float(tank_weights.get(item["id"], 1.3)) if with_tanks and armour < 3 and men >= 10 else 0.0
			elif men + item_men(item) > MAX_MEN or int(out.get(item["id"], 0)) >= (3 if item["id"] == "rifle" else 2):
				w = 0.0
			if out.is_empty():
				w = 1.0 if item["id"] == "rifle" else 0.0  # there is always a squad to hold the ground
			if w > 0.0 and int(item["cost"]) <= left:
				pool.append([item, w])
				total += w
		if pool.is_empty():
			return out
		var r := randf() * total
		var pick: Dictionary = pool[-1][0]
		for pw in pool:
			r -= pw[1]
			if r <= 0.0:
				pick = pw[0]
				break
		out[pick["id"]] = int(out.get(pick["id"], 0)) + 1
		left -= int(pick["cost"])
		if pick.has("tank"):
			armour += 1
		else:
			men += item_men(pick)
	return out


static func random_tanks(cat: Array, points: int, most: int) -> Dictionary:
	var out := {}
	for _i in range(most):
		var left := points
		var pool: Array = cat.filter(func(it): return it.has("tank") and int(it["cost"]) <= left)
		if pool.is_empty():
			break
		var it: Dictionary = pool.pick_random()
		out[it["id"]] = int(out.get(it["id"], 0)) + 1
		points -= int(it["cost"])
	return out


static func item_men(item: Dictionary) -> int:
	if item.has("slots"):
		return 10 if item["slots"] is String else (item["slots"] as Array).size()
	if item.has("tank") or item.has("field_gun"):
		return 0
	return 0


func setup(b) -> void:
	battle = b
	cp = [0.0, 0.0]


## Both armies on their start lines. roster: what the player picked ({id: how many}).
func deploy(roster: Dictionary) -> void:
	var p: int = battle.player_team
	var e := 1 - p
	var spent := _bill(p, roster)
	cp[p] = float(maxi(0, BUDGET - spent))
	var share: float = [0.8, 1.0, 1.2][battle.difficulty]
	cp[e] = cp[p] * share
	_field(p, roster)
	_field(e, _sent(e, random_roster(catalog(e), int(spent * share), not battle.no_tanks)))
	_reserves()


## What a grand campaign attached to a side's company: paid for there, whatever the shop here sells.
func _attached(team: int) -> Array:
	return battle.get_tree().get_meta("front_battle", {}).get("attached", {}).get(team, [])


## Everything a side can field: the shop, and what its company brings along.
func armoury(team: int) -> Array:
	var out := catalog(team)
	var brought := _attached(team)
	for item in battle.factions[battle.FACTION_IDS[team]].get("reinforcements", []):
		if item["id"] in brought and not out.any(func(e): return e["id"] == item["id"]):
			out.append(Era.item(item))
	return out


## What a roster costs here. The company's own attachments are paid for already.
func _bill(team: int, roster: Dictionary) -> int:
	var rest := roster.duplicate()
	for id in _attached(team):
		rest[id] = maxi(0, int(rest.get(id, 0)) - 1)
	return cost_of(catalog(team), rest)


## The men a grand campaign sent to this battle, if one did.
func _sent(team: int, otherwise: Dictionary) -> Dictionary:
	return battle.get_tree().get_meta("front_battle", {}).get("roster", {}).get(team, otherwise)


## The reserve a grand campaign's formation has behind it, against the usual.
func _reserves() -> void:
	var share: Array = battle.get_tree().get_meta("front_battle", {}).get("reserve", [1.0, 1.0])
	for t in 2:
		cp[t] *= float(share[t])


## The armies meet: they start just beyond rifle range of each other, not a two minute walk apart.
const MEET := 150.0


func _line_x() -> float:
	return minf(battle.SPAWN_X, MEET)


## Where a side's army stands at the start, and which way it looks.
func start_of(team: int) -> Vector3:
	return Vector3(-_line_x() if team == 0 else _line_x(), 0.0, 0.0)


func look_of(team: int) -> Vector3:
	return Vector3.RIGHT if team == 0 else Vector3.LEFT


func _field(team: int, roster: Dictionary) -> void:
	var foot: Array = []
	var mech: Array = []
	var armour: Array = []
	var guns: Array = []
	for item in armoury(team):
		for k in range(int(roster.get(item["id"], 0))):
			if item.has("transport"):
				mech.append(item)
			elif item.has("tank"):
				armour.append(item)
			elif item.has("field_gun"):
				guns.append(item)
			else:
				foot.append(item)
	var at := start_of(team)
	var fwd := look_of(team)
	var across := Vector3(absf(fwd.z), 0.0, absf(fwd.x))
	for i in range(foot.size()):
		# Two ranks: squads in front, small teams behind the gaps between them.
		var row := i % 2
		var z := (i - (foot.size() - 1) * 0.5) * 17.0
		battle.spawn_squad(team, _slots(team, foot[i]), at - fwd * 14.0 * row + across * z, _label(team, foot[i]), fwd)
	for i in range(mech.size()):
		var z := (i - (mech.size() - 1) * 0.5) * 24.0
		var t = _tank_at(team, str(mech[i]["transport"]), at + fwd * 12.0 + across * z)
		var sq: int = battle.spawn_squad(team, _slots(team, mech[i]), t.global_position if t != null else (at + across * z), _label(team, mech[i]), fwd)
		if t != null:
			for s in battle.squad_members(team, sq):
				t.embark_soldier(s, true)
	for i in range(armour.size()):
		var z := (i - (armour.size() - 1) * 0.5) * 26.0
		_tank_at(team, str(armour[i]["tank"]), at + fwd * 16.0 + across * z)
	for i in range(guns.size()):
		var z := (i - (guns.size() - 1) * 0.5) * 22.0
		battle.spawn_field_gun(team, str(guns[i]["field_gun"]), at + fwd * 6.0 + across * z)


## The nearest spot where a tank does not stand in a tree, a house or another tank.
func _clear_of_trees(at: Vector3) -> Vector3:
	var trees: Array = battle.terrain.layout.get("tree_spots", [])
	for ring in range(6):
		for k in range(1 if ring == 0 else 8):
			var p := at + Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 8.0) * ring * 3.0
			var v := Vector2(p.x, p.z)
			if battle.vgrid.is_walkable(battle.vgrid.world_to_cell(p)) and not trees.any(func(q): return v.distance_to(q) < 3.6) \
					and not battle.tanks.any(func(o): return is_instance_valid(o) and o.global_position.distance_to(p) < 5.0):
				return p
	return at


func _tank_at(team: int, kind: String, at: Vector3):
	at = _clear_of_trees(at)
	var t = battle.spawn_tank(team, kind, at.z)
	if t != null:
		put_tank(t, at)
		var fwd := look_of(team)
		t.rotation.y = atan2(-fwd.x, -fwd.z)
	return t


## Sets a tank down on the nearest ground it can drive from.
func put_tank(t, at: Vector3) -> void:
	var best = null
	for ring in range(0, 8):
		for k in range(maxi(1, ring * 6)):
			var p: Vector3 = at + Vector3.RIGHT.rotated(Vector3.UP, TAU * k / maxf(1.0, ring * 6.0)) * ring * 4.0
			p = battle.clamp_to_map(p)
			var c: Vector2i = battle.vgrid.world_to_cell(p)
			if not battle.vgrid.is_walkable(c):
				continue
			if battle.tanks.any(func(o): return o != t and is_instance_valid(o) and o.global_position.distance_to(p) < 9.0):
				continue
			best = p
			break
		if best != null:
			break
	if best == null:
		return
	t.stop()
	t.order_goal = null
	t.global_position = Vector3(best.x, battle.terrain.h(best), best.z)
	t.home_x = best.x
	t.lane_z = best.z
	t._align(1.0)


# ---------------------------------------------------------------- the player's zone

## The line (x) where our zone ends.
func zone_x() -> float:
	return minf(_line_x() - 12.0, battle.MAP_HALF * 0.6) * (-1.0 if battle.player_team == 0 else 1.0)


func in_zone(p: Vector3) -> bool:
	return (p.x - zone_x()) * look_of(battle.player_team).x <= 0.0


## A card was clicked. Returns why not, or "".
func pick(item: Dictionary) -> String:
	var why := cannot_buy(battle.player_team, item)
	if why != "":
		return why
	if deploying:
		placing = item
	else:
		buy(battle.player_team, item)
	return ""


## The player clicked the ground with a card in hand. keep: hold on to the card for another one.
func place(p: Vector3, keep: bool) -> void:
	var item: Dictionary = placing
	if not in_zone(p):
		battle.hud.flash(L.t("Outside your deployment zone"))
		return
	var team: int = battle.player_team
	cp[team] -= float(item["cost"])
	bought[team] += 1
	if item.has("transport"):
		var t = _tank_at(team, str(item["transport"]), p)
		var sq: int = battle.spawn_squad(team, _slots(team, item), t.global_position if t != null else p, _label(team, item), look_of(team))
		if t != null:
			for s in battle.squad_members(team, sq):
				t.embark_soldier(s, true)
			battle._select([t], false)
		else:
			battle._select(battle.squad_members(team, sq), false)
	elif item.has("tank"):
		var t = _tank_at(team, str(item["tank"]), p)
		if t != null:
			battle._select([t], false)
	elif item.has("field_gun"):
		var fg = battle.spawn_field_gun(team, str(item["field_gun"]), p)
		if fg != null:
			battle._select([fg], false)
	else:
		var sq: int = battle.spawn_squad(team, _slots(team, item), p, _label(team, item), look_of(team))
		battle._select(battle.squad_members(team, sq), false)
	if not keep or cannot_buy(team, item) != "":
		placing = null


## An order given while deploying: whoever is sent inside our zone is there at once.
## Returns the units that still have to walk.
func set_down(slots: Dictionary) -> Dictionary:
	var rest := {}
	for u in slots.keys():
		var p: Vector3 = slots[u]
		if not in_zone(p):
			rest[u] = p
		elif u.has_method("is_tank"):
			put_tank(u, p)
		elif u.has_method("is_field_gun"):
			u.stop()
			u.global_position = battle.terrain.on_ground(p)
			for s in u.crew:
				s.global_position = battle.terrain.on_ground(p)
		else:
			var c: Vector2i = battle.grid.nearest_walkable(battle.grid.world_to_cell(p))
			if c.x < 0:
				continue
			if c != battle.grid.world_to_cell(p):
				p = battle.grid.cell_to_world(c)
			u.set_down_at(battle.terrain.on_ground(p))
	return rest


func begin() -> void:
	deploying = false
	placing = null


# ---------------------------------------------------------------- the battle

func arrival_point(team: int) -> Vector3:
	# Behind our own men, not at the far end of the line.
	var men: Array = battle.active_soldiers(team)
	var z := clampf(_centroid(men).z, -battle.MAP_HALF * 0.6, battle.MAP_HALF * 0.6) if not men.is_empty() else 0.0
	return Vector3((-1.0 if team == 0 else 1.0) * minf(battle.rear_x(team), battle.SPAWN_X), 0.0, z)


func on_loss(_team: int, _is_tank: bool) -> void:
	pass


func reserve_coming(team: int) -> bool:
	return queue.any(func(q): return q["team"] == team and not q["item"].has("tank"))


func _physics_process(delta: float) -> void:
	if battle == null or not battle.ready_done or battle.game_over:
		return
	for q in queue.duplicate():
		q["eta"] -= delta
		if q["eta"] <= 0.0:
			queue.erase(q)
			_arrive(q["team"], q["item"])
	hurry(delta)
	_tick -= delta
	if _tick <= 0.0:
		_tick = 8.0
		for team in battle.commander_teams():
			if cp[team] > 0.0:
				_ai_buy(team)
