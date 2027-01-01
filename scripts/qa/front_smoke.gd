extends SceneTree
## The rules of the grand campaign, in memory: godot --headless --path . --script res://scripts/qa/front_smoke.gd
const Command = preload("res://scripts/core/front_command.gd")
const Model = preload("res://scripts/core/front_model.gd")
var bad := 0

func ok(what: String, good: bool) -> void:
	if not good:
		bad += 1
	print("PASS  " if good else "FAIL  ", what)

func _init() -> void:
	var m = Model.new()
	for s in 2:
		m.new_game(s, s, 1)
		ok("%s: everybody starts on his own land" % Model.TITLES[s], m.units.all(func(u): return not Model.sea(Model.cell(u.p)) and m.land[Model.cell(u.p)] == u.team))
		ok("  supplied, near a depot and not in contact", m.units.all(func(u): return m.supplied(u, m.network(u.team)) and not m.depot_of(u).is_empty()) and m.fights.is_empty())
		ok("  every city can be reached", range(64).all(func(n): return not m.route(0, m.points[n]).is_empty()))
	# The country: what the printed map says is what the rules know
	m.new_game(0, 0, 1)
	var at := func(city: String) -> Vector2: return m.points[Model.NAMES.find(city)]
	ok("Minsk was Soviet in 1941, Warsaw was not", m.held(Model.NAMES.find("Minsk")) == 1 and m.held(Model.NAMES.find("Warsaw")) == 0)
	ok("a great city makes a battle in a city", m.country(at.call("Kyiv")).town == 2)
	ok("more woods round Bryansk than round Kharkiv", m.country(at.call("Bryansk") + Vector2(-25, 0)).woods > m.country(at.call("Kharkiv") + Vector2(40, 40)).woods)
	var kyiv: Dictionary = m.country(at.call("Kyiv"))
	ok("the 3D map is told everything it needs", ["woods", "fields", "town", "marsh"].all(func(k): return kyiv.has(k)))
	# Marching
	var i: int = m.units.find(m.units.filter(func(u): return u.team == 0 and not u.arm and u.p.y > 560.0)[0])
	var from: Vector2 = m.units[i].p
	m.units[i].pose = 1
	m.order([i], from + Vector2(-60, 0))
	ok("an order lays out a way and nobody has moved yet", not m.units[i].route.is_empty() and m.units[i].p == from)
	var due: float = m.eta(i, m.units[i].route)
	var how: Dictionary = m.means(i, m.units[i].route)
	ok("the way is told in kilometres", how.rail + how.road + how.land > 40.0)
	var took := 0
	while not m.units[i].route.is_empty() and took < 200:
		m.step()
		took += 1
	ok("he arrives about when he said (%.0f h, %d h)" % [due, took], took < 200 and absf(took - due) <= maxf(4.0, due * 0.35))
	# A battle, and what a battle in 3D does to it
	m.new_game(0, 0, 3)
	m.auto = [true, true]
	while m.fights.is_empty() and m.hour < 200:
		m.step()
	ok("sooner or later they fight", not m.fights.is_empty())
	if not m.fights.is_empty():
		var f = m.fights[0]
		var a: int = f.a[0]
		var men: Array = [m.units[a].men, m.units[f.d].men]
		ok("a battle can be led", m.can_lead(f) and not m.platoon(a).is_empty())
		m.led(f, a, m.units[a].team, [0.4, 0.4], [[], []])
		ok("the dead are taken off both sides", m.units[a].men < men[0] and m.units[f.d].men < men[1])
		ok("and it is not led twice in an hour", f not in m.fights or not m.can_lead(f))
	ok("a won battle costs less than a lost one", Model.toll(0.3, true, false) < Model.toll(0.3, false, true))
	# Halves
	m.new_game(1, 1, 1)
	i = m.units.find(m.units.filter(func(u): return u.team == 1)[0])
	var whole: int = m.units[i].men
	var half: int = m.split(i)
	ok("a formation splits", half >= 0 and m.units[i].men + m.units[half].men == whole)
	if half >= 0:
		m.merge(half, i)
		ok("and comes together again", m.units[i].men == whole)
	# What is attached to a company
	m.units[i]["attachments"] = ["ot34", "zis3", "ot34"]
	half = m.split(i)
	if half >= 0:
		ok("attachments go with one half, not with both", m.units[i].attachments.size() + m.units[half].attachments.size() == 3)
		m.merge(half, i)
		ok("and are all there when it comes together", m.units[i].attachments.size() == 3)
	m.lose_support(i, ["ot34"])
	ok("one lost in battle is gone, the others stay", m.units[i].attachments.size() == 2 and m.units[i].attachments.count("ot34") == 1)
	m.units[i].erase("attachments")
	var shop: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/factions.json"))
	for s in 2:
		m.scenario = s
		for t in 2:
			var known := {}
			for e in shop[["germany", "soviet"][t]].reinforcements:
				known[e.id] = float(e.get("era", 1941))
			ok("everything side %d can attach in %d exists by then" % [t, [1941, 1944][s]], m.support_for(t).size() >= 3 and m.support_for(t).all(func(e): return known.get(e.id, 9999.0) <= m.stamp().year + (m.stamp().month - 1) / 12.0 + m.stamp().day / 372.0))
	m.scenario = 1
	# Repairs give tanks back, for a price, and not without end
	m.new_game(1, 1, 1)
	for k in m.units.size():
		if m.units[k].tanks > 20 and m.depot(k) >= 0 and not m.engaged(k):
			var u = m.units[k]
			u.kinds[u.kinds.keys()[0]] -= 10
			m._count(u)
			u.ammo = 30.0
			m.stock[u.team] = [50, 50, 50, 50, 50]
			var had: int = u.tanks
			ok("a refit repairs four tanks", m.repair_company(k) and u.tanks == had + 4 and u.ammo == 100.0)
			m._count(u)
			ok("and they stay", u.tanks == had + 4)
			var left: int = m.stock[u.team][0]
			ok("not twice at once, and nothing is charged for a refusal", not m.repair_company(k) and u.tanks == had + 4 and m.stock[u.team][0] == left)
			var xp: float = u.xp
			ok("decorating raises experience", m.promote_company(k) and u.xp > xp)
			ok("support is bought and paid for", m.attach_support(k, 0) and u.attachments == [m.support_for(u.team)[0].id] and m.stock[u.team][0] == left - int(m.support_for(u.team)[0].cost[0]))
			break
	# Saves: the campaign goes on exactly as it would have
	m.auto = [true, true]
	for _h in 60:
		m.step()
	var file := ConfigFile.new()
	file.set_value("atlas", "state", m.snapshot())
	var again := ConfigFile.new()
	again.parse(file.encode_to_text())
	var r = Model.new()
	ok("a save comes back", r.restore(again.get_value("atlas", "state")) and r.land == m.land and r.hour == m.hour)
	r.auto = [true, true]
	for _h in 24:
		m.step()
		r.step()
	# (the ways are looked up afresh after loading, so an order given that hour may go round the other side of a wood)
	var men_of := func(x) -> int: return x.units.reduce(func(sum, u): return sum + u.men, 0)
	ok("and the war goes on much the same", r.hour == m.hour and absf(men_of.call(r) - men_of.call(m)) < men_of.call(m) * 0.05)
	# Saves from the days of turns, with and without free marching
	for version in [3, 2]:
		m.new_game(0, 0, 1)
		var old: Dictionary = {"version": version, "scenario": 0, "side": 0, "turn": 4, "result": "", "units": [], "sites": m.sites.duplicate(true), "stock": m.stock.duplicate(true)}
		if version == 3:
			old["land"] = m.land.duplicate()
		else:
			old["owner"] = range(64).map(func(n): return m.held(n))
		for u in m.units:
			var v := {"team": u.team, "men": u.men, "tanks": u.tanks, "rank": 0, "id": u.id, "army": u.army, "fuel": 80.0, "ammo": 80.0, "food": 80.0, "morale": 80.0, "arm": u.arm, "cmd": u.cmd}
			if version == 3:
				v["p"] = u.p
			else:
				v["n"] = m.city(u.p)
			old.units.append(v)
		var fine: bool = r.restore(old)
		if fine:
			for _h in 30:
				r.step()
		ok("a save of version %d is carried over and runs" % version, fine and r.hour > 40)
	_armies(m, r)
	# Nobody leaves the land, and an hour is short
	for s in 2:
		m.new_game(s, s, 5)
		m.auto = [true, true]
		var longest := 0
		var dry := true
		for _h in 300:
			var t0 := Time.get_ticks_msec()
			m.step()
			longest = maxi(longest, Time.get_ticks_msec() - t0)
			dry = dry and m.units.all(func(u): return u.men <= 0 or not Model.sea(Model.cell(u.p)))
			if m.result != "":
				break
		ok("%s for %d hours: nobody in the sea, the longest hour %d ms" % [Model.TITLES[s], m.hour, longest], dry and longest < 400)
	print("ALL PASS" if bad == 0 else "%d FAILED" % bad)
	quit(bad)


## The armies: their lines, offensives, retreats, rings, and what high command says.
func _armies(m, r) -> void:
	for s in 2:
		m.new_game(s, s, 1, 2)
		ok("%s: ten armies, and each of them has men and a line" % Model.TITLES[s], m.armies.size() == 10 and range(10).all(func(k): return Command.who(m, k).size() >= 2 and m.armies[k].line.size() > 1))
	m.new_game(0, 0, 1, 2)
	var k: int = m.armies.find(m.armies.filter(func(a): return a.led)[0])
	var a: Dictionary = m.armies[k]
	ok("the player leads one army and no other", m.armies.filter(func(x): return x.led).size() == 1 and range(m.units.size()).all(func(i): return m.leads(i) == (m.units[i].army == k)))
	var mid: Vector2 = Command.along(a.line, Command.length(a.line) * 0.5)[0]
	ok("a short scratch on the map is no offensive", not Command.add_arrow(m, k, PackedVector2Array([mid, mid + Vector2(4, 0)])))
	ok("an arrow into enemy country is", Command.add_arrow(m, k, PackedVector2Array([mid, mid + Vector2(70, 10), mid + Vector2(140, 20)])))
	ok("a line to fall back to runs through our own country", Command.set_back(m, k, PackedVector2Array([a.line[0] + Vector2(-70, 0), mid + Vector2(-70, 0), a.line[-1] + Vector2(-70, 0)])) and not Command.set_back(m, k, PackedVector2Array([mid + Vector2(90, -60), mid + Vector2(90, 60)])))
	for _h in 12:
		m.step()
	ok("nobody attacks before the word is given", a.plan == "hold" and m.fights.all(func(f): return not f.a.any(func(i): return m.leads(i))))
	ok("the offensive is launched", Command.launch(m, k) and a.plan == "attack")
	for _h in 72:
		m.step()
	ok("and it gains ground or fights for it", a.plan != "attack" or a.arrows.any(func(x): return x.got > 0.0) or m.fights.any(func(f): return f.a.any(func(i): return m.leads(i))))
	m.trust = 80.0
	var had: int = m.stock[0][0]
	ok("high command grants stores, for some of its confidence", Command.ask(m, "stores") and m.stock[0][0] > had and m.trust < 80.0)
	ok("and not twice in a row", not Command.ask(m, "stores"))
	ok("it goes into the save and comes back", r.restore(m.snapshot()) and r.cmd == m.cmd and r.armies.size() == 10 and r.armies[k].arrows.size() == a.arrows.size() and r.armies[k].back == a.back and r.trust == m.trust)
	m.new_game(0, 0, 8, 2)
	r.new_game(0, 0, 2, 2)
	r.step()
	for c in r.land.size():
		r.land[c] = 0 if c % r.N < r.N / 2 else 1
	r._fresh()
	r.network(0)
	r.new_game(0, 0, 8, 2)
	ok("a new war has nothing of the one before it", str(r.units) == str(m.units))
	# A ring: one division with the enemy all round it
	m.new_game(0, 0, 1, 2)
	var i: int = m.units.find(m.units.filter(func(u): return u.team == 1)[0])
	var at: Vector2 = m.units[i].p
	for c in m.land.size():
		if m.land[c] == 1 and m.mid(c).distance_to(at) > 22.0 and m.mid(c).distance_to(at) < 120.0:
			m.land[c] = 0
	m._fresh()
	for _h in 30:
		m.step()
	ok("who is surrounded is known to be", m.units[i].men <= 0 or m.units[i].cut > 0 or m.supplied(m.units[i], m.network(1)))
	m.new_game(0, 0, 1, -1)
	ok("the whole front can be led too", range(5).all(func(j): return m.armies[j].led) and range(5, 10).all(func(j): return not m.armies[j].led))
