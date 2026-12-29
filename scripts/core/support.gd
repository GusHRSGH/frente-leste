class_name Support
extends Node
## Off-map fire support: mortar and howitzer barrages and smoke, bought with command points.
##
## An officer has to see the target: he calls it in over the radio, the battery fires one
## ranging round, the officer corrects, and then the salvo comes down spread over the area.
## Every round whistles in a second and a half before it lands. Smoke clouds block sight
## (battle.smokes, read by has_los) but not bullets or blast.
##
## Outside the capture mode there are no command points, so the support has its own
## small budget that fills up slowly.

const OBSERVE_RANGE := 700.0
const START_POINTS := 120.0
const INCOME := 0.5  # points a second, when there is no capture mode

var battle
var pts := [START_POINTS, START_POINTS]
## Fire missions under way: {team, item, point, phase, t, left, observer, name}
var missions: Array = []
## Rounds in the air: {t, pos, item, team, whistled}
var _incoming: Array = []
## The item the player picked in the panel, waiting for a click on the map.
var pending = null
var _ai_timer := [20.0, 20.0]


func setup(b) -> void:
	battle = b


func catalog(team: int) -> Array:
	var base: Array = battle.factions[battle.FACTION_IDS[team]].get("support", []).duplicate()
	# Always offer Parachute Illumination Flares (especially vital for DUSK/NIGHT combat)
	var has_flare := false
	for it in base:
		if it.has("flare"):
			has_flare = true
			break
	if not has_flare:
		base.append({
			"name": "Illumination Flare",
			"cost": 35,
			"rounds": 2,
			"delay": 6.0,
			"spread": 26.0,
			"interval": 1.4,
			"flare": {"life": 36.0, "r": 75.0},
		})
	return base


func points(team: int) -> float:
	if battle.capture != null:
		return float(battle.capture.cp[team])
	return float(pts[team])


func _spend(team: int, cost: float) -> void:
	if battle.capture != null:
		battle.capture.cp[team] -= cost
	else:
		pts[team] -= cost


func busy(team: int) -> bool:
	for m in missions:
		if m["team"] == team:
			return true
	return false


## The dedicated Artillery Observer (or officer) who can see the spot best, or null.
func observer_for(team: int, point: Vector3):
	var best = null
	var best_score := OBSERVE_RANGE
	for s in battle.active_soldiers(team):
		if s.role != "officer" and s.role != "observer":
			continue
		var d: float = s.global_position.distance_to(point)
		var sc := d - (220.0 if s.role == "observer" else 0.0)
		if d < OBSERVE_RANGE and sc < best_score and battle.has_los(s.observer_eye(), point + Vector3(0.0, 1.0, 0.0)):
			best = s
			best_score = sc
	return best


func has_officer(team: int) -> bool:
	for s in battle.active_soldiers(team):
		if s.role == "officer" or s.role == "observer":
			return true
	return false


## "" when the team can call this item now (on `point`, when given), else why not.
func cannot_call(team: int, item: Dictionary, point = null) -> String:
	if points(team) < float(item["cost"]):
		return "not enough command points"
	if busy(team):
		return "a fire mission is already under way"
	if not has_officer(team):
		return "no officer left to call it in"
	if point != null and observer_for(team, point) == null:
		return "no officer can see that spot"
	return ""


func call_fire(team: int, item: Dictionary, point: Vector3) -> String:
	var why := cannot_call(team, item, point)
	if why != "":
		return why
	var obs = observer_for(team, point)
	_spend(team, float(item["cost"]))
	var is_arty_obs: bool = obs != null and obs.role == "observer"
	var delay_mult := 0.65 if is_arty_obs else 1.0
	missions.append({"team": team, "item": item, "point": point, "phase": "radio",
		"t": float(item.get("delay", 25.0)) * delay_mult * randf_range(0.85, 1.15), "left": int(item.get("rounds", 8)),
		"observer": obs, "obs_bonus": is_arty_obs})
	battle.log_event("%s calls in %s%s" % [obs.display_name, item["name"], " (OBSERVER BONUS)" if is_arty_obs else ""])
	obs.speech_timer = 2.5  # on the radio
	return ""


## The player clicked on the map with an item picked: call it there.
func player_click(point: Vector3) -> void:
	var item: Dictionary = pending
	pending = null
	var why := call_fire(battle.player_team, item, point)
	if why != "":
		if battle.sound != null:
			battle.sound.play_ui("click", -8.0)
		battle.hud.flash(L.t(why))
	else:
		if battle.sound != null:
			battle.sound.play_ui("radio", -4.5)
		battle.hud.flash(L.tf("%s on the way", [L.w(str(item["name"]))]))


func _physics_process(delta: float) -> void:
	if battle == null or not battle.ready_done or battle.game_over:
		return
	if battle.capture == null:
		for team in [0, 1]:
			pts[team] = minf(pts[team] + INCOME * delta, 600.0)
	_run_missions(delta)
	_run_incoming(delta)
	if not battle.smokes.is_empty():
		var keep: Array = []
		for sm in battle.smokes:
			if float(sm["until"]) > battle.sim_time:
				keep.append(sm)
		battle.smokes = keep
	if not battle.active_flares.is_empty():
		var keep_f: Array = []
		for fl in battle.active_flares:
			if float(fl["until"]) > battle.sim_time:
				keep_f.append(fl)
		battle.active_flares = keep_f
	for team in [0, 1]:
		if team != battle.player_team or battle.autobattle:
			_ai_timer[team] -= delta
			if _ai_timer[team] <= 0.0:
				_ai_timer[team] = randf_range(8.0, 14.0)
				_ai_think(team)


func _run_missions(delta: float) -> void:
	var keep: Array = []
	for m in missions:
		m["t"] -= delta
		var item: Dictionary = m["item"]
		var p: Vector3 = m["point"]
		if m["t"] > 0.0:
			keep.append(m)
			continue
		match m["phase"]:
			"radio":
				if item.has("smoke") or item.has("flare"):
					m["phase"] = "salvo"
					m["t"] = 0.0
				else:
					# One round to range in on: it lands off the mark.
					var err := float(item.get("error", 40.0)) * randf_range(0.6, 1.0)
					var off := Vector3(err, 0.0, 0.0).rotated(Vector3.UP, randf() * TAU)
					_shoot(m, p + off)
					m["phase"] = "adjust"
					m["t"] = 7.0
				if m["team"] == battle.player_team:
					battle.hud.flash(L.tf("%s: shot, over", [L.w(str(item["name"]))]))
			"adjust":
				# The officer still sees the spot: a good correction; if not, a rough one.
				var obs = m["observer"]
				var good: bool = obs != null and is_instance_valid(obs) and obs.is_active() \
					and battle.has_los(obs.observer_eye(), p + Vector3(0.0, 1.0, 0.0))
				var bonus_m := 0.60 if bool(m.get("obs_bonus", false)) else 1.0
				var err2 := float(item.get("error", 40.0)) * (0.15 if good else 0.6) * bonus_m
				m["point"] = p + Vector3(randfn(0.0, err2), 0.0, randfn(0.0, err2))
				m["phase"] = "salvo"
				m["t"] = 0.0
			"salvo":
				var spread := float(item.get("spread", 30.0))
				var r := spread * sqrt(randf())
				_shoot(m, p + Vector3(r, 0.0, 0.0).rotated(Vector3.UP, randf() * TAU))
				m["left"] -= 1
				m["t"] = float(item.get("interval", 1.2)) * randf_range(0.5, 1.5)
		if m["phase"] == "salvo" and m["left"] <= 0:
			continue
		keep.append(m)
	missions = keep


func _shoot(m: Dictionary, p: Vector3) -> void:
	p = battle.terrain.on_ground(battle.clamp_to_map(p))
	var flight := randf_range(1.8, 2.6)
	_incoming.append({"t": flight, "pos": p, "item": m["item"], "team": m["team"], "whistled": false})


func _run_incoming(delta: float) -> void:
	if _incoming.is_empty():
		return
	var keep: Array = []
	for r in _incoming:
		r["t"] -= delta
		var item: Dictionary = r["item"]
		if not r["whistled"] and r["t"] < 1.6:
			r["whistled"] = true
			battle.sound.play("whistle", r["pos"] + Vector3(0.0, 8.0, 0.0), -2.0 if not item.has("smoke") else -6.0)
		if r["t"] > 0.0:
			keep.append(r)
			continue
		_land(r["pos"], item, int(r["team"]))
	_incoming = keep


func _land(p: Vector3, item: Dictionary, team: int) -> void:
	if item.has("flare"):
		var fl: Dictionary = item["flare"]
		var life := float(fl.get("life", 36.0))
		var rad := float(fl.get("r", 75.0))
		if battle.vfx != null and battle.vfx.has_method("spawn_flare"):
			battle.vfx.spawn_flare(p, life, rad)
		battle.sound.play("whistle", p + Vector3(0.0, 22.0, 0.0), -5.0)
		battle.active_flares.append({"pos": p, "r": rad, "until": battle.sim_time + life})
		if battle.hud != null and battle.hud.has_method("push_alert") and team == battle.player_team:
			battle.hud.push_alert("ILLUMINATION FLARE BURNING", "SECTOR LIT FOR %dS · CLICK TO JUMP" % int(life), p, UiKit.C_ACCENT, 6.0)
		return
	if item.has("smoke"):
		var sm: Dictionary = item["smoke"]
		var life := float(sm.get("life", 60.0))
		var rad := float(sm.get("r", 9.0))
		battle.fx.smoke_screen(p, life, rad)
		battle.fx.dust_puff(p, 1.5)
		battle.sound.impact("dirt", p, 2.0)
		battle.smokes.append({"pos": p + Vector3(0.0, 2.0, 0.0), "r": rad, "until": battle.sim_time + life})
		return
	var he: Dictionary = (item["he"] as Dictionary).duplicate()
	he["struct_power"] = float(item.get("struct", 300.0))
	he["struct_radius"] = 2.5 + float(item.get("caliber", 80.0)) / 40.0
	he["fire"] = 0.25
	battle.blast(p + Vector3(0.0, 0.1, 0.0), he, team, null)
	if float(item.get("caliber", 80.0)) >= 100.0:
		battle.sound.explosion(p, true, 8.0)
		battle.fx.explosion(p)


# ---------------------------------------------------------------- AI

## The AI calls fire on bunched enemy infantry or a machine gun its officers can see,
## never close to its own men, and keeps some points for reinforcements.
func _ai_think(team: int) -> void:
	if busy(team):
		return
	var cat := catalog(team)
	if cat.is_empty():
		return
	var foes: Array = battle.visible_enemies(team)
	var best_p = null
	var best_score := 0.0
	for e in foes:
		if e.has_method("is_tank"):
			continue
		var n := 0
		var c: Vector3 = Vector3.ZERO
		for o in foes:
			if not o.has_method("is_tank") and o.global_position.distance_to(e.global_position) < 15.0:
				n += 1
				c += o.global_position
		c /= float(maxi(n, 1))
		var score := float(n) + (1.5 if e.role == "mg" else 0.0)
		if score > best_score:
			var own_near := false
			for f in battle.active_soldiers(team):
				if f.global_position.distance_to(c) < 45.0:
					own_near = true
					break
			if not own_near:
				best_score = score
				best_p = c
	if best_p == null or best_score < 2.5:
		return
	# Big guns for a big target; the mortars otherwise.
	var pick = null
	for item in cat:
		if item.has("smoke") or item.has("flare"):
			continue
		var big := float(item.get("caliber", 80.0)) >= 100.0
		if big and best_score < 4.0:
			continue
		# In the capture mode the points also buy the reinforcements: keep enough for a squad.
		var reserve := 170.0 if battle.capture != null else 0.0
		if points(team) - float(item["cost"]) < reserve:
			continue
		if pick == null or float(item["cost"]) > float(pick["cost"]):
			pick = item
	if pick != null and randf() < 0.6:
		if call_fire(team, pick, best_p) == "":
			_ai_timer[team] = randf_range(80.0, 120.0)
