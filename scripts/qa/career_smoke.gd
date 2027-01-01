extends SceneTree
## Lives a few careers of the soldier mode without playing the battles: their outcomes are drawn by lot.
## godot --headless --path . -s res://scripts/qa/career_smoke.gd   ("CAREERS PASS")
const Model := preload("res://scripts/core/front_model.gd")
const Career := preload("res://scripts/core/soldier_career.gd")

var bad := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		print("FAIL ", what)


func _init() -> void:
	seed(7)
	_service_records()
	for run in 4:
		_live(run % 2, int(run in [1, 2]), ["another", "wounded", "one", "another"][run], ["consequence", "war", "free", "war"][run], run)
	print("CAREERS PASS" if bad == 0 else "%d FAILED" % bad)
	quit(int(bad > 0))


func _service_records() -> void:
	var m = Model.new()
	m.new_game(0, 0, 1, -1)
	var c = Career.new()
	var recruit: Dictionary = c.candidates(m, 0, 42)[0]
	recruit.role = "rifle"
	c.enlist(m, recruit, {"death": "another", "obey": "consequence"})
	var old: Dictionary = c.snapshot()
	old.v = 1
	old.erase("next_id")
	old.squad = old.squad.map(func(s): return {"role": s.role, "name": s.name, "battles": s.battles})
	old.squad[1].name = old.squad[2].name
	check(c.restore(old), "read legacy service records")
	var a: Dictionary = c.squad[1]
	var b: Dictionary = c.squad[2]
	check(a.id != b.id and not old.squad[1].has("id"), "distinct IDs, legacy save preserved")
	var outcome := {"status": "fit", "heir": {}, "fallen": [], "winner": 0, "kills": 0,
		"rescued": 0, "captured": 0, "obeyed": 1, "ignored": 0, "mates": [
			{"id": b.id, "name": b.name, "alive": true, "rescues": 1},
			{"id": a.id, "name": a.name, "alive": false, "kills": 2}]}
	c.after_battle({"fight": 999, "pair": [c.unit, c.unit], "soldier_outcome": outcome})
	check(c.memorial.size() == 1 and c.memorial[0].record.id == a.id and c.memorial[0].kills == 2, "the right man is buried")
	check(b.rescues == 1 and b.missions.size() == 1 and Career.training_bonus(b) >= 5, "a rescue stays on his record")
	var replacement: Dictionary = c.squad.back()
	check(replacement.id > 7 and replacement.missions.is_empty() and Career.training_bonus(replacement) == 0, "fresh replacement")
	var resumed = Career.new()
	check(resumed.restore(c.snapshot()) and resumed.squad == c.squad and resumed.memorial == c.memorial, "records survive save and load")
	print("Service records checked")


func _live(op: int, side: int, death: String, obey: String, run: int) -> void:
	var m = Model.new()
	m.new_game(op, side, 100 + run, -1)
	var c = Career.new()
	var men: Array = c.candidates(m, side, 40 + run)
	check(men.size() == 6, "six men")
	for w in men:
		check(w["unit"] >= 0 and m.units[w["unit"]].team == side and w["name"].length() > 4, "a man of ours")
		check(w["role"] != "tank" or w["kind"] != "", "a tank for the tank man")
	c.enlist(m, men[run % 6], {"death": death, "obey": obey})
	var first := -1
	var n := 0
	var idle := 0
	while c.status != "over" and m.result == "" and n < 14:
		m.step()
		idle += 1
		var what: String = c.hour()
		if what != "battle" and c.status == "fit" and idle > 192 and idle % 12 == 0 and c.lend() and c.battle_here() != null:
			what = "battle"
		if what != "battle":
			continue
		if first < 0:
			first = m.hour
		idle = 0
		n += 1
		var b: Dictionary = c.battle_config(c.battle_here())
		var need: String = {"mortar": "mortar", "atr": "atr", "tank": c.kind, "medic": "medics"}.get(c.role, "rifle")
		check(int(b["roster"][side].get(need, 0)) > 0, "a place for him: " + need)
		check(b["soldier"]["mates"].size() >= 2, "comrades")
		var r := randf()
		var men_out: Array = c.squad.map(func(s): return {"name": s["name"], "role": s["role"], "alive": randf() > 0.2, "kills": 0})
		var o := {"status": "fit", "kills": randi() % 9, "obeyed": randi() % 5, "ignored": randi() % 3, "warned": 0, "rescued": randi() % 2, "downed": 0, "captured": randi() % 2, "secs": 900,
			"fallen": [], "winner": randi() % 2, "how": "", "heir": {}, "mates": men_out}
		if r < 0.3:
			if death == "wounded":
				o["status"] = "hospital"
			elif death == "one":
				o["status"] = "dead"
				o["fallen"] = [{"name": c.tag(), "how": "fell in action", "kills": 2}]
			else:
				o["fallen"] = [{"name": c.tag(), "how": "fell in action", "kills": 1}]
				o["heir"] = {"name": men_out[0]["name"], "role": "rifle"}
		b["soldier_outcome"] = o
		b["outcome"] = [o["winner"], [6, 9], "", [30, 30], [0, 0], [[], []], [[], []], [[], []]]
		if run == 2 and n == 2:
			b.erase("soldier_outcome")
			b.erase("outcome")
		var kept: Dictionary = c.snapshot()
		c = Career.new()
		check(c.restore(kept), "taken up again")
		m = c.m
		c.after_battle(b)
		check(c.trust >= 0 and c.trust <= 100 and c.rank in range(5), "sane")
		check(c.status == "over" or c.squad.size() >= 2, "a squad")
	print("\n== op %d side %d death %s obey %s: %d battles, first after %d h, hour %d, %s, %s, trust %d, %s, %d in memorial" % [op, side, death, obey, c.battles, first, m.hour, c.title(), c.role, c.trust, c.status, c.memorial.size()])
	check(c.battles > 0, "he has fought")
	if run < 2:
		for e in c.diary.slice(0, 22):
			print("  %4d  %s" % [e["h"], e["text"]])
