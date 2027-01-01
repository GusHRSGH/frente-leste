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
	for run in 4:
		_live(run % 2, int(run in [1, 2]), ["another", "wounded", "one", "another"][run], ["consequence", "war", "free", "war"][run], run)
	print("CAREERS PASS" if bad == 0 else "%d FAILED" % bad)
	quit(int(bad > 0))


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
