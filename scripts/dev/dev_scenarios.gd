class_name DevScenarios
extends Node
## Dev Mode: one-click cover situations, repeated with fixed seeds and graded with numbers.
## Blue is always the team under test (its men in or near cover); red shoots at it.
## Nobody has a squad commander unless the scenario says so: what is measured is each
## soldier's own sense of cover.

signal run_done(result: Dictionary)
signal all_done(results: Array)

const X := -20.0  # blue line; red stands to the east
const OWN_COVER_M := 2.6  # a bullet that stops this close to the muzzle hit the shooter's own cover
const TRENCH_Z := 90.0

## props: [prop id, x, z, yaw]; blue / red: [unit, x, z, seconds until it appears]
const LIST := [
	{"id": "open", "label": "OPEN FIELD (CONTROL)", "props": [], "blue": [["rifle_sq", X, 0.0, 0.0]], "red": [["rifle_sq", 22.0, 0.0, 0.0]]},
	{"id": "sandbags", "label": "SANDBAGS", "props": [["sandbags", X + 1.3, -5.4, 90], ["sandbags", X + 1.3, 0.0, 90], ["sandbags", X + 1.3, 5.4, 90]],
		"blue": [["rifle_sq", X - 2.0, 0.0, 0.0]], "red": [["rifle_sq", 22.0, 0.0, 0.0]]},
	{"id": "crates", "label": "CRATES (HIGH, LEAN OUT)", "props": [["crates", X + 1.3, -5.4, 90], ["crates", X + 1.3, 0.0, 90], ["crates", X + 1.3, 5.4, 90]],
		"blue": [["rifle_sq", X - 2.0, 0.0, 0.0]], "red": [["rifle_sq", 22.0, 0.0, 0.0]]},
	{"id": "wall_mg", "label": "LOW WALL vs MG", "props": [["wall", X + 1.3, -5.0, 90], ["wall", X + 1.3, 0.0, 90], ["wall", X + 1.3, 5.0, 90]],
		"blue": [["rifle_sq", X - 2.0, 0.0, 0.0]], "red": [["mg_team", 25.0, 0.0, 0.0], ["mg_team", 25.0, 10.0, 0.0]]},
	{"id": "corner", "label": "HIGH WALL CORNERS", "props": [["high_wall", X + 1.3, -6.0, 90], ["high_wall", X + 1.3, 0.0, 90], ["high_wall", X + 1.3, 6.0, 90]],
		"blue": [["rifle_sq", X - 2.0, 0.0, 0.0]], "red": [["rifle_sq", 22.0, 0.0, 0.0]]},
	{"id": "window", "label": "WINDOWS", "props": [["window_wall", X + 1.3, -4.0, 90], ["window_wall", X + 1.3, 0.0, 90], ["window_wall", X + 1.3, 4.0, 90]],
		"blue": [["rifle_sq", X - 2.0, 0.0, 0.0]], "red": [["rifle_sq", 22.0, 0.0, 0.0]]},
	{"id": "trench", "label": "TRENCH", "props": [], "trench": true,
		"blue": [["rifle_sq", X, TRENCH_Z, 0.0]], "red": [["rifle_sq", 22.0, TRENCH_Z, 0.0]]},
	{"id": "foxhole", "label": "DUG IN", "props": [], "dug": 1.0,
		"blue": [["rifle_sq", X, 0.0, 0.0]], "red": [["rifle_sq", 22.0, 0.0, 0.0]]},
	{"id": "scrape", "label": "DUG IN, HALF DONE", "props": [], "dug": 0.5,
		"blue": [["rifle_sq", X, 0.0, 0.0]], "red": [["rifle_sq", 22.0, 0.0, 0.0]]},
	{"id": "flank", "label": "FLANKED BEHIND SANDBAGS", "props": [["sandbags", X + 1.3, -5.4, 90], ["sandbags", X + 1.3, 0.0, 90], ["sandbags", X + 1.3, 5.4, 90], ["sandbags", X - 3.0, 10.0, 0]],
		"blue": [["rifle_sq", X - 2.0, 0.0, 0.0]], "red": [["mg_team", 22.0, 0.0, 0.0], ["rifle_sq", X - 2.0, 42.0, 10.0]]},
	{"id": "advance", "label": "ADVANCE UNDER FIRE", "advance": true,
		"props": [["sandbags", X + 8.0, -4.0, 90], ["wall", X + 8.0, 4.0, 90], ["wall", X + 18.0, -3.0, 90], ["crates", X + 18.0, 5.0, 90], ["sandbags", X + 28.0, 0.0, 90]],
		"blue": [["rifle_sq", X - 6.0, 0.0, 0.0], ["rifle_sq", X - 6.0, 12.0, 0.0]], "red": [["rifle_sq", 26.0, 0.0, 0.0]]},
]

var battle
var running := false
var status := ""
var results: Array = []
var _cancel := false
var _trench_dug := false
var _live := false
var _def: Dictionary = {}
var _t0 := 0.0
var _probe := 0.0
var _m := {}
var _late: Array = []


static func find(id: String) -> Dictionary:
	for d in LIST:
		if d["id"] == id:
			return d
	return {}


func stop() -> void:
	_cancel = true


## Runs each scenario `runs` times (seeds 1..runs) for `seconds` of battle.
func run(ids: Array, runs: int, seconds: float) -> void:
	if running:
		return
	running = true
	_cancel = false
	results.clear()
	for id in ids:
		var d := find(id)
		if d.is_empty():
			push_error("[Dev] unknown scenario '%s'" % id)
			continue
		var acc: Array = []
		for r in range(runs):
			status = "%s  %d/%d" % [d["label"], r + 1, runs]
			acc.append(await _one(d, r + 1, seconds))
			if _cancel:
				break
		var res := _merge(d, acc)
		results.append(res)
		run_done.emit(res)
		if _cancel:
			break
	running = false
	status = "Stopped" if _cancel else "Done"
	all_done.emit(results)


## Puts a scenario on the field without grading it, to watch or play.
func place(id: String) -> void:
	if running:
		return
	await _build(find(id), 1)


func _one(d: Dictionary, run_seed: int, seconds: float) -> Dictionary:
	await _build(d, run_seed)
	_m = {"start": battle.active_soldiers(0).size(), "red_start": battle.active_soldiers(1).size(), "ticks": 0, "cover": 0, "exposed": 0, "stand": 0,
		"shots": 0, "hits": 0, "own": 0, "red_shots": 0, "red_hits": 0, "moves": 0, "last_cp": {}}
	for l in _late:
		_m["red_start"] += 6 if l[0] == "rifle_sq" else 3
	_t0 = battle.sim_time
	_live = true
	while battle.sim_time - _t0 < seconds and not _cancel:
		await get_tree().physics_frame
		if battle.active_soldiers(0).is_empty() or (battle.active_soldiers(1).is_empty() and _late.is_empty()):
			break
	_live = false
	var n := maxf(1.0, _m["ticks"])
	return {"alive": battle.active_soldiers(0).size(), "start": _m["start"], "red_alive": battle.active_soldiers(1).size(), "red_start": _m["red_start"],
		"cover": _m["cover"] / n, "exposed": _m["exposed"] / n, "stand": _m["stand"] / n, "shots": _m["shots"], "hits": _m["hits"], "own": _m["own"],
		"red_shots": _m["red_shots"], "red_hits": _m["red_hits"], "moves": _m["moves"], "secs": battle.sim_time - _t0}


func _merge(d: Dictionary, acc: Array) -> Dictionary:
	var sum := {}
	for a in acc:
		for k in a:
			sum[k] = float(sum.get(k, 0.0)) + float(a[k])
	var n := maxf(1.0, acc.size())
	var surv: float = sum["alive"] / maxf(1.0, sum["start"])
	var kill: float = 1.0 - sum["red_alive"] / maxf(1.0, sum["red_start"])
	var waste: float = sum["own"] / maxf(1.0, sum["shots"])
	return {"id": d["id"], "label": d["label"], "runs": acc.size(), "survived": surv, "enemy_down": kill, "in_cover": sum["cover"] / n,
		"exposed": sum["exposed"] / n, "standing": sum["stand"] / n, "wasted": waste, "shots": int(sum["shots"]), "hits": int(sum["hits"]),
		"red_shots": int(sum["red_shots"]), "red_hits": int(sum["red_hits"]), "moves": sum["moves"] / n,
		# Living counts most, then hurting the enemy, then not shooting up one's own wall.
		"grade": int(roundf(50.0 * surv + 35.0 * kill + 15.0 * (1.0 - waste)))}


func _build(d: Dictionary, run_seed: int) -> void:
	await clear_field()
	seed(run_seed * 7919)
	if d.get("trench", false) and not _trench_dug:
		_dig_trench()
		for i in range(3):
			await get_tree().physics_frame
		battle.cover.rebuild_area(battle._space, battle.grid, battle.terrain, Vector3(X, 0.0, TRENCH_Z), 13.0)
	for p in d["props"]:
		battle.sandbox_ctrl.spawn_prop(p[0], Vector3(p[1], 0.0, p[2]), deg_to_rad(p[3]))
	for i in range(5):  # the props' cover points need two physics steps
		await get_tree().physics_frame
	battle.camera_rig.follow = null
	if battle.cam_override == "":  # behind blue's shoulder, looking at the enemy
		battle.camera_rig.frame(Vector3(X + 3.0, 0.0, float(d["blue"][0][2])), 20.0, -55.0, 24.0)
	_late.clear()
	_def = d
	for team in range(2):
		for u in d["blue" if team == 0 else "red"]:
			if u[3] > 0.0:
				_late.append(u)
			else:
				_spawn(team, u)
	battle.commanders.clear()
	if d.has("dug"):
		for s in battle.active_soldiers(0):
			if s.order_dig(false) == "":
				var h = s.hole
				s.stop()
				s.digging = true
				battle.foxholes.dig(h, float(d["dug"]))
				s.global_position = h.pos
				s.stop_digging()
		for i in range(6):
			await get_tree().physics_frame
		for s in battle.active_soldiers(0):
			s._set_cover(battle.cover.point_near(s.global_position))
	if d.get("advance", false):
		for sq in range(battle.team_squads[0]):
			battle.commanders.append(battle.Commander.new(battle, 0, sq))
	_t0 = battle.sim_time
	battle.get_tree().paused = false


func _spawn(team: int, u: Array) -> void:
	battle.spawn_sandbox_squad(team, u[0], Vector3(u[1], 0.0, u[2]))
	if team == 1:
		battle.commanders.clear()
		for s in battle.soldiers:
			if s.team == 1:
				s.hold_position = true


func _dig_trench() -> void:
	_trench_dug = true
	for k in range(-9, 10):
		# Between two rows of the 1 m ground grid: a floor two rows wide with a steep lip.
		battle.terrain.deform(Vector3(X + 0.5, 0.0, TRENCH_Z + k), 1.5, 0.34)
	battle.grid.apply_terrain_area(battle.terrain, Vector3(X, 0.0, TRENCH_Z), 14.0)


## Everybody and everything placed is gone; the field is ready for the next run.
func clear_field() -> void:
	battle._select([], false)
	battle.commanders.clear()
	battle.live_grenades.clear()
	battle.fire_zones.clear()
	battle.foxholes.clear()
	if battle.vfx != null:
		battle.vfx._columns.clear()
	for t in range(2):
		battle.visible_to[t].clear()
		battle.visible_tanks[t].clear()
		battle.last_known[t].clear()
		battle.tank_spotted[t].clear()
		battle.team_squads[t] = 0
		battle.squad_labels[t].clear()
		battle.covering_fire_until[t] = -100.0
		battle.last_team_grenade[t] = -100.0
	battle.camera_rig.follow = null
	var gone: Array = battle.soldiers + battle.tanks
	var wrecks: Array = battle.open_wreck_ground(battle.tanks)
	battle.soldiers.clear()
	battle.tanks.clear()
	for u in gone:
		if is_instance_valid(u):
			u.queue_free()
	battle.game_over = false
	if battle.dev != null:
		battle.dev.xray.clear_shots()
		battle.dev.build.on_field_cleared()
	await battle.sandbox_ctrl.clear_props(wrecks)


func on_shot(shooter, origin: Vector3, impact: Vector3, victim) -> void:
	if not _live:
		return
	if shooter.team == 0:
		_m["shots"] += 1
		if victim != null:
			_m["hits"] += 1
		elif origin.distance_to(impact) < OWN_COVER_M:
			_m["own"] += 1
	else:
		_m["red_shots"] += 1
		if victim != null:
			_m["red_hits"] += 1


func _physics_process(delta: float) -> void:
	if battle == null or get_tree().paused:
		return
	for i in range(_late.size() - 1, -1, -1):
		if battle.sim_time - _t0 >= float(_late[i][3]):
			_spawn(1, _late[i])
			_late.remove_at(i)
	if not _live:
		return
	_probe -= delta
	if _probe > 0.0:
		return
	_probe = 0.25
	for s in battle.active_soldiers(0):
		_m["ticks"] += 1
		var cp = s.current_cover()
		if cp != null:
			_m["cover"] += 1
			var last = _m["last_cp"].get(s)
			if last != null and last != cp.cell:
				_m["moves"] += 1
			_m["last_cp"][s] = cp.cell
		if s.posture == s.Posture.STAND:
			_m["stand"] += 1
		if exposure(s) > 0:
			_m["exposed"] += 1


## How many enemies could hit his chest right now.
func exposure(s) -> int:
	var n := 0
	for e in battle.active_soldiers(1 - s.team):
		if battle.has_los_solid(e.eye_position(), s.aim_point()):
			n += 1
	return n
