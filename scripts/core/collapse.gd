extends RefCounted
## How a battle ends before the last man is dead. A side that has lost most of what it brought,
## with nobody coming, breaks: men with the enemy on top of them put their hands up, the rest run
## for their own edge. When both sides are spent and nothing happens, the weaker one pulls out.

const EARLY := 90.0        # nobody breaks before this
const TANK := 5.0          # a tank with a crew counts for this many men
const BREAK_AI := 0.36     # share left at which a side gives up ...
const BREAK_PLAYER := 0.2  # ... later for the player, who may have a plan
const BREAK_LONG := 0.17   # one man's battle is meant to last: both sides hold out longer
const ODDS := 1.5          # and only against a clearly stronger enemy
const QUIET := 75.0        # no loss for so long, and both worn down: it is over
const RUN := 32.0          # seconds the beaten side has to get away before the curtain

var battle
var broken := -1
var _left := 0.0
var _tick := 0.0
var _losses := 0
var _last_loss := 0.0
var _warned := false
var _reason := ""


func setup(b) -> void:
	battle = b


## [what is left, what there ever was]
func strength(team: int) -> Array:
	var now: float = battle._infantry_count(team)
	var ever := 0.0
	for s in battle.soldiers:
		if s.team == team and s.role != "crew":
			ever += 1.0
	for t in battle.tanks:
		if is_instance_valid(t) and t.team == team:
			ever += TANK
			if t.is_active() and t.crew_alive() > 0:
				now += TANK
	return [now, maxf(1.0, ever)]


func update(delta: float) -> void:
	if battle.game_over:
		return
	if broken >= 0:
		_left -= delta
		if _left <= 0.0 or not battle.active_soldiers(broken).any(func(s): return s.withdrawing):
			battle.end_battle(1 - broken, _reason)
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 2.0
	var a := strength(0)
	var b := strength(1)
	var gone := int(a[1] - a[0] + b[1] - b[0])
	if gone != _losses:
		_losses = gone
		_last_loss = battle.sim_time
	if battle.sim_time < (840.0 if battle.as_soldier else EARLY) or gone == 0:
		return
	var st := [a, b]
	for team in 2:
		if _coming(team):
			continue
		var mine: float = st[team][0]
		var share: float = mine / st[team][1]
		var mine_player: bool = team == battle.player_team and not battle.spectator and not battle.as_soldier
		if st[1 - team][0] < mine * ODDS:
			continue
		if share <= (BREAK_PLAYER if mine_player else (BREAK_LONG if battle.as_soldier else BREAK_AI)):
			_break(team, "%s broke and fled the field." % battle.team_name(team))
			return
		if mine_player and share <= BREAK_AI and not _warned:
			_warned = true
			battle.hud.flash("YOUR FORCE IS CLOSE TO BREAKING")
	if _coming(0) or _coming(1) or battle.sim_time - _last_loss < QUIET:
		return
	if a[0] / a[1] < 0.6 and b[0] / b[1] < 0.6:
		if absf(a[0] - b[0]) <= 2.0:
			battle.end_battle(-1, "Both sides are spent. Nobody can go on.")
		else:
			var weak := 0 if a[0] < b[0] else 1
			_break(weak, "%s is spent and leaves the field." % battle.team_name(weak))
	else:
		_seek(0 if a[0] > b[0] else 1)


## More men on the road: nobody gives up yet.
func _coming(team: int) -> bool:
	return battle.capture != null and battle.capture.reserve_coming(team) or battle.platoon != null and battle.platoon.reserve_coming(team)


## The fight has gone to sleep: the stronger side is told roughly where the enemy went.
func _seek(team: int) -> void:
	var foes: Array = battle.active_soldiers(1 - team)
	if foes.is_empty():
		return
	var at: Vector3 = foes.pick_random().global_position + Vector3(randf_range(-20.0, 20.0), 0.0, randf_range(-20.0, 20.0))
	for c in battle.commanders:
		if c.team == team and c.flag_goal == null:
			c.last_contact = at
	_last_loss = battle.sim_time - QUIET * 0.5


func _break(team: int, why: String) -> void:
	broken = team
	_reason = why
	_left = RUN
	battle.log_event("%s: the force breaks" % battle.team_name(team))
	battle.commanders = battle.commanders.filter(func(c): return c.team != team)
	var foes: Array = battle.active_soldiers(1 - team)
	for s in battle.active_soldiers(team):
		var near := foes.any(func(e): return e.global_position.distance_to(s.global_position) < 28.0)
		if near and s.role != "officer" and randf() < 0.65 and s.riding_vehicle == null and s.manned_gun == null and not s.manual:
			s.give_up()
		else:
			if not s.manual:
				s.withdraw()
	for t in battle.active_tanks(team):
		t.order_move(battle.clamp_to_map(Vector3(signf(t.home_x) * (battle.MAP_HALF - 8.0) if "home_x" in t else (-1.0 if team == 0 else 1.0) * (battle.MAP_HALF - 8.0), 0.0, t.global_position.z)), false, false)
	var ours: bool = team == battle.player_team
	battle.hud.flash("YOUR FORCE IS BROKEN" if ours else "THE ENEMY BREAKS AND RUNS")
