class_name CoverLab
extends Node
## Dev Mode, first piece: repeatable cover scenarios with numbers instead of impressions.
## Run (battle scene directly, the menu does not forward it): res://scenes/main.tscn -- --sandbox --map=sandbox_flat --dev-cover=open|sandbags|crates --seed=N --seconds=45
## Six Germans behind the prop against six Soviets standing in the open 42 m away. Nobody gets
## squad orders, so what is measured is each soldier's own cover sense and shooting.

const LINE_X := -20.0
const ENEMY_X := 22.0
const OWN_COVER_M := 2.6  # a bullet that stops this close to the muzzle hit the shooter's own cover

var battle
var kind := "sandbags"
var seconds := 45.0
var _on := false
var _ticks := 0
var _in_cover := 0
var _exposed := 0
var _shots := [0, 0]
var _own_cover := [0, 0]
var _hits := [0, 0]
var _own_suppressing := [0, 0]  # of those, blind suppressive fire at a remembered position
var _peeks := {"stand": 0, "lean": 0, "plain": 0}


func setup(b, scenario: String, secs: float) -> void:
	battle = b
	kind = scenario
	seconds = secs


func start() -> void:
	if kind != "open":
		for k in range(3):
			battle.sandbox_ctrl.spawn_prop(kind, Vector3(LINE_X + 1.3, 0.0, -5.4 + 5.4 * k), PI * 0.5)
		await get_tree().physics_frame
		await get_tree().physics_frame
	battle.spawn_sandbox_squad(0, "rifle_sq", Vector3(LINE_X, 0.0, 0.0))
	battle.spawn_sandbox_squad(1, "rifle_sq", Vector3(ENEMY_X, 0.0, 0.0))
	for s in battle.soldiers:
		if s.team == 1:
			s.hold_position = true
	battle.get_tree().paused = false
	_on = true


func on_shot(shooter, origin: Vector3, impact: Vector3, victim) -> void:
	if not _on:
		return
	_shots[shooter.team] += 1
	if victim != null:
		_hits[shooter.team] += 1
	elif origin.distance_to(impact) < OWN_COVER_M:
		_own_cover[shooter.team] += 1
		if shooter.target == null:
			_own_suppressing[shooter.team] += 1
	if shooter.team == 0:
		_peeks["stand" if shooter.peek_stand else ("lean" if shooter.lean != Vector3.ZERO else "plain")] += 1


func _physics_process(_delta: float) -> void:
	if not _on:
		return
	for s in battle.soldiers:
		if s.team == 0 and s.is_active():
			_ticks += 1
			if s.current_cover() != null:
				_in_cover += 1
			if s.posture == 0:
				_exposed += 1
	if battle.sim_time >= seconds:
		_on = false
		_report()


func _report() -> void:
	var alive := [battle.active_soldiers(0).size(), battle.active_soldiers(1).size()]
	print("COVER_LAB=" + JSON.stringify({
		"scenario": kind, "cover_points": battle.cover.points.size(),
		"in_cover_pct": snappedf(100.0 * _in_cover / maxf(1.0, _ticks), 0.1),
		"standing_pct": snappedf(100.0 * _exposed / maxf(1.0, _ticks), 0.1),
		"de_shots": _shots[0], "de_hits": _hits[0], "de_own_cover": _own_cover[0], "de_own_suppressing": _own_suppressing[0], "de_peeks": _peeks,
		"su_shots": _shots[1], "su_hits": _hits[1], "alive_de": alive[0], "alive_su": alive[1]}))
	get_tree().quit()
