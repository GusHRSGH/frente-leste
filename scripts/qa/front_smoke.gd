extends SceneTree
## The rules of the grand campaign, in memory: godot --headless --path . --script res://scripts/qa/front_smoke.gd
const Model = preload("res://scripts/core/front_model.gd")
var bad := 0

func ok(what: String, good: bool) -> void:
	if not good:
		bad += 1
	print("PASS  " if good else "FAIL  ", what)

func sound(m) -> bool:
	for u in m.units:
		if u.men <= 0:
			continue
		if Model.sea(Model.cell(u.p)) or m.land[Model.cell(u.p)] != u.team:
			return false
		for v in m.units:
			if v.men > 0 and v.team != u.team and v.p.distance_to(u.p) < Model.CONTACT - 9.0:
				return false
	return true

func _init() -> void:
	var m = Model.new()
	m.new_game(0, 0)
	ok("every formation starts on its own ground", sound(m))
	ok("both sides are supplied", m.units.all(func(u): return m.supplied(u, m.network(u.team))))
	# A march is only laid out by plan(), and go() does exactly that
	var i: int = m.at(m.points[9])
	var before := var_to_str(m.snapshot())
	var way: Dictionary = m.plan(i, m.units[i].p + Vector2(40.0, 30.0))
	ok("a plan changes nothing", var_to_str(m.snapshot()) == before)
	ok("a plan moves the block", not way.stay)
	m.go(way)
	ok("the march ends where the plan said", m.units[i].p == way.end)
	ok("the front ends up as the plan showed it", m.land == way.land)
	ok("marching uses up the turn", m.units[i].mp < 1.0 and m.log.is_empty())
	# Nobody fights before he is in contact
	var a: int = m.at(m.points[25])
	var d: int = m.at(m.points[26])
	ok("no attack from afar", not m.can_attack(a, d))
	m.units[a].p = m.units[d].p + Vector2(-120.0, 0.0)
	way = m.plan(a, m.units[d].p + Vector2(60.0, 0.0))
	ok("a march through the enemy stops at him", way.contact == d and way.end.distance_to(m.units[d].p) >= Model.CONTACT - 1.0)
	ok("and there it is in contact", m.go(way) == d and m.can_attack(a, d))
	var men: Array = [m.units[a].men, m.units[d].men]
	m.engage(a, d, 0, [5, 9], [1, 2])
	ok("casualties are taken off", m.units[a].men == men[0] - 5 and m.units[d].men == men[1] - 9)
	ok("the beaten side falls back", m.units[d].p.distance_to(m.units[a].p) > Model.CONTACT)
	# Encirclement: a formation whose road home is closed runs dry
	m.new_game(0, 0)
	d = m.at(m.points[26])
	for c in Model.N * Model.N:
		var far: float = Model.mid(c).distance_to(m.units[d].p)
		if far > 60.0 and far < 110.0:
			m.land[c] = 0
	m.settle(m.land)
	m._nets = [null, null]
	ok("a ring round it cuts it off", not m.supplied(m.units[d], m.network(1)))
	ok("but it keeps the ground it stands on", m.land[Model.cell(m.units[d].p)] == 1)
	ok("and it is weaker", m.factors(d, {"p": m.units[d].p + Vector2(-50, 0), "attacks": true}).any(func(e): return e[0] == "Cut off"))
	# Losses of a battle in 3D
	ok("a won battle costs less than a lost one", Model.toll(0.3, true, false, 1) < Model.toll(0.3, false, true, 1))
	ok("two sectors cost as much as one", is_equal_approx(Model.toll(0.5, false, true, 2) * 2.0, Model.toll(0.5, false, true, 1)))
	# Halves and saves
	m.new_game(1, 1)
	i = m.units.find(m.units.filter(func(u): return u.team == 1)[0])
	men = [m.units[i].men, m.units.size()]
	var half: int = m.split(i)
	ok("a formation splits", half >= 0 and m.units[i].men + m.units[half].men == men[0])
	m.units[half].ap = 1
	m.merge(half, i)
	ok("and comes together again", m.units[i].men == men[0])
	var file := ConfigFile.new()
	file.set_value("atlas", "state", m.snapshot())
	var again := ConfigFile.new()
	again.parse(file.encode_to_text())
	var r = Model.new()
	ok("a save comes back the same", r.restore(again.get_value("atlas", "state")) and r.land == m.land and r.units[0].p == m.units[0].p)
	# A save from the days of marching from city to city
	var old: Dictionary = m.snapshot().duplicate(true)
	old.version = 2
	old.erase("land")
	old["owner"] = range(64).map(func(n): return 0 if n % 8 < 4 else 1)
	for u in old.units:
		u["n"] = m.city(u.p)
		u.erase("p")
		u.erase("mp")
	ok("an older save is carried over", r.restore(old) and r.units[0].p == r.points[m.city(m.units[0].p)] and r.held(0) == 0 and r.held(7) == 1)
	# Twelve turns with nobody at the player's side
	for s in 2:
		m.new_game(s, 1 - s)
		var longest := 0
		var fine := true
		for _t in 12:
			var t0 := Time.get_ticks_msec()
			m.enemy_turn()
			longest = maxi(longest, Time.get_ticks_msec() - t0)
			fine = fine and sound(m)
			if m.result != "":
				break
		ok("%s, the enemy's turns: %d turns, the longest %d ms, %s" % [Model.TITLES[s], m.turn, longest, m.result], fine)
	print("ALL PASS" if bad == 0 else "%d FAILED" % bad)
	quit(bad)
