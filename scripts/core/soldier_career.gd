class_name SoldierCareer
extends RefCounted
## One man's war in the grand campaign. The staffs of both sides lead the armies (front_model.gd with both sides on
## auto); his division marches and fights where they send it, and when it is in a battle he is in it
## (soldier_battle.gd). Here is what stays of him between battles: his name and rank, his sergeant's trust, the men of
## his squad, the dead, and the diary. The page that shows it is scripts/ui/soldier_page.gd.

const Model := preload("res://scripts/core/front_model.gd")
const SLOT := "user://ostfront_soldier.cfg"
const RANKS := [["Schütze", "Oberschütze", "Gefreiter", "Obergefreiter", "Unteroffizier"], ["Krasnoarmeyets", "Yefreitor", "Mladshiy serzhant", "Serzhant", "Starshiy serzhant"]]
const RANKS_EN := ["Private", "Senior private", "Lance corporal", "Corporal", "Sergeant"]
const SHORT := [["Schtz.", "Oschtz.", "Gefr.", "Ogefr.", "Uffz."], ["Kr-ts.", "Yefr.", "Ml.Sgt.", "Sgt.", "St.Sgt."]]
const ROLE_NAME := {"rifle": "Rifleman", "mg": "Machine-gunner", "medic": "Medic", "atr": "Anti-tank rifleman", "mortar": "Mortarman", "gun": "Gunner of an anti-tank gun", "tank": "Tank gunner"}
const ROLE_TEXT := {
	"rifle": "Rifle, grenades and a spade. Walks in front and holds what is taken.",
	"mg": "Carries the squad's machine gun. Lie down behind it: standing, it hits nothing.",
	"medic": "Bandages before bullets. Gets men back on their feet under fire.",
	"atr": "One heavy bullet at a time, into the sides of light tanks.",
	"mortar": "Lobs small bombs over the heads of his own. Set the tube up, find the range, fire.",
	"gun": "Serves a gun that stops tanks and cannot run away.",
	"tank": "Drives, aims and fires a tank. The whole field shoots at it."}
const DEATHS := {"another": ["Another man takes over", "When you die, a comrade of the battalion goes on. Your name goes to the memorial."],
	"wounded": ["Wounded, and back again", "You are never killed. A bad hit means weeks in hospital while the front moves on."],
	"one": ["One life", "When you die, the story is over."]}
const OBEYS := {"free": ["Your own war", "Orders are advice. Nobody asks where you were."],
	"consequence": ["Orders matter", "Leave your squad and you lose your sergeant's trust, and promotion with it. Success excuses a lot."],
	"war": ["The rigour of war", "Arrest, a penal battalion, or worse, for those who walk away."]}
## What trust a rank asks for, and how many battles.
const STEPS := [[0, 0], [52, 2], [60, 4], [68, 7], [76, 11]]
const TRADES := [["baker", "farmhand", "railwayman", "carpenter", "miner", "post clerk", "locksmith", "student", "typesetter", "barge hand", "schoolteacher", "butcher's boy", "forester", "clockmaker"],
	["tractor driver", "miner", "metalworker", "schoolteacher", "collective farmer", "railway fitter", "student", "fisherman", "lumberjack", "carpenter", "weaver", "bookkeeper", "shepherd", "stoker"]]
const HOMES := [["Bremen", "Dresden", "a village near Passau", "Kassel", "Breslau", "Königsberg", "Hamburg", "the Ruhr", "Nuremberg", "a farm in Pomerania", "Leipzig", "Stuttgart", "Magdeburg", "the Black Forest"],
	["Ryazan", "a village near Poltava", "Gorky", "Sverdlovsk", "Kazan", "Leningrad", "Tambov", "the Kuban", "Ivanovo", "Arkhangelsk", "Saratov", "a kolkhoz near Gomel", "Tula", "Omsk"]]
const STORIES := [[
	"His brother fell in France. His mother made him promise to write every Sunday, and so far he has.",
	"He was to be married in August. The leave was cancelled on the twentieth of June.",
	"He has never fired at a man. He has told nobody.",
	"He volunteered to get out of his father's shop and has missed it since the first week.",
	"He learned a few words of Russian from a prisoner of the last war who worked on the farm.",
	"He carries a mouth organ and knows four tunes. The squad has asked him to learn a fifth.",
	"He walked through Poland in '39 and says little about it.",
	"He counts telegraph poles on the march. Yesterday he got to eleven hundred.",
	"His daughter was born in May. He has a photograph, and he has shown it to everyone twice.",
	"The doctor passed him in four minutes. He still coughs at night."], [
	"His village lies two days' march behind the front, and the front is moving.",
	"He taught children to read until Sunday. He has the class register in his pack.",
	"He lied about his age at the recruiting office. Nobody looked twice.",
	"His three brothers serve too. He had a letter from one of them in spring.",
	"He can shoot: his father hunted for the fur trade and took him along.",
	"He keeps a little earth from the yard at home in a tobacco tin.",
	"He fought in the snow in Finland and lost two toes there.",
	"His wife works at the same plant he left. She makes shells now.",
	"He writes verses and hides them from the sergeant. The sergeant has read them all.",
	"He was born in the famine year and eats slowly, to the last crumb."]]
const SCENE := [["Rifle", "foot"], ["Armoured", "tanks"]]

var m  # the front
var who := {}  # name, age, home, trade, story
var side := 0
var role := "rifle"
var kind := ""  # of his tank
var unit := 0  # which formation of the front
var rules := {"death": "another", "obey": "consequence"}
var rank := 0
var trust := 45
var merit := 0
var medals: Array = []  # earned historical medal IDs
var pending_event: Dictionary = {}  # active camp/march narrative vignette
var battles := 0
var kills := 0
var wounds := 0
var saved := 0
var flags := 0
var squad: Array = []  # Active service records. IDs are never reused within a career.
var next_service_id := 1
var memorial: Array = []  # [{name, h, text, you}]
var diary: Array = []  # [{h, text, good}]
var status := "fit"  # fit, hospital, arrest, over
var until := 0  # the hour he comes back
var penal := 0  # battles he still has to fight in a penal unit
var seen_fights := {}  # the ones he sat out: {their key: hour}
var last := ""  # what came of the last battle, for the page
var since := 0  # the hour of his last battle
var _rng := RandomNumberGenerator.new()


const TRAINING := {
	"first_aid": ["Field medicine", "Finishes first aid sooner."],
	"aim": ["Quick sighting", "Takes aim sooner before firing."],
	"reload": ["Weapon drill", "Reloads his weapon faster."],
	"steady": ["Under fire", "Recovers from suppression faster."],
	"crew": ["Crewman", "Serves at his assigned station."],
}

const MEDAL_NAMES := {
	"ek2": ["Iron Cross 2nd Class", "Medal for Courage"],
	"assault": ["Infantry Assault Badge", "Medal for Battle Merit"],
	"wound": ["Wound Badge (Black)", "Red Wound Stripe"],
	"ek1": ["Iron Cross 1st Class", "Order of the Red Star"],
	"clasp": ["Close Combat Clasp", "Guards Badge"],
}

const CAMP_EVENTS := [
	{
		"id": "rations",
		"title": "REPLACEMENTS IN THE RAIN",
		"text": "Two soaked replacements from the depot sit shivering by the ditch with empty breadbags before the night march.",
		"choices": [
			{"label": "Share your rations and dry tobacco", "merit": 15, "trust": 3, "saved": 0, "log": "Shared rations with the new boys in the rain. The sergeant nodded once."},
			{"label": "Keep your kit dry for tomorrow's fight", "merit": 0, "trust": 0, "saved": 0, "log": "Kept his rations close. Out here every man looks after his own."},
		],
	},
	{
		"id": "night_watch",
		"title": "FORWARD LISTENING POST",
		"text": "The sergeant needs a volunteer to crawl fifty metres past the wire and listen for engines in the fog.",
		"choices": [
			{"label": "Volunteer for the forward post", "merit": 20, "trust": 4, "saved": 0, "log": "Took the forward listening post in the fog. Came back cold, with the sergeant's respect."},
			{"label": "Stay on the regular trench watch", "merit": 0, "trust": 1, "saved": 0, "log": "Stood his regular turn on the parapet until dawn."},
		],
	},
	{
		"id": "straggler",
		"title": "WOUNDED STRAGGLER BY THE ROAD",
		"text": "On the march you pass a limping rifleman from another company sitting against a milestone with a soaked bandage.",
		"choices": [
			{"label": "Haul him to the battalion aid cart", "merit": 25, "trust": 5, "saved": 1, "log": "Carried a wounded straggler to the aid cart before rejoining the column."},
			{"label": "Point him toward the rear dressing station", "merit": 0, "trust": -1, "saved": 0, "log": "Left the straggler by the milestone; the column could not wait."},
		],
	},
	{
		"id": "rifle_drill",
		"title": "MUD IN THE BREECH",
		"text": "Fine dust and rain have caked every bolt in the squad. You have half an hour before the whistles blow.",
		"choices": [
			{"label": "Help strip and oil the squad's weapons", "merit": 15, "trust": 3, "saved": 0, "log": "Cleaned and oiled bolts with the squad before the whistle."},
			{"label": "Catch thirty minutes of sleep in the ditch", "merit": 0, "trust": 0, "saved": 0, "log": "Slept with his helmet over his eyes until the order to move."},
		],
	},
	{
		"id": "supply_wreck",
		"title": "BURNT SUPPLY LORRY",
		"text": "A shelled ammunition truck smokes beside the orchard. Two intact crates of clips and bandages sit in the tailgate.",
		"choices": [
			{"label": "Run out and salvage the crates", "merit": 25, "trust": 3, "saved": 0, "log": "Pulled intact ammunition and bandages from a burning lorry."},
			{"label": "Leave it — the wreck could still cook off", "merit": 0, "trust": 1, "saved": 0, "log": "Kept clear of the burning supply lorry. Smart men live longer."},
		],
	},
	{
		"id": "scouting",
		"title": "SMOKE ON THE HORIZON",
		"text": "Dust plumes rise beyond the birch ridge. An officer asks who has sharp eyes to climb the ruined belfry.",
		"choices": [
			{"label": "Climb the belfry and sketch the column", "merit": 20, "trust": 4, "saved": 0, "log": "Climbed the ruined belfry and reported the enemy column's bearing."},
			{"label": "Watch from the treeline below", "merit": 5, "trust": 1, "saved": 0, "log": "Kept watch from the treeline as the dust settled on the ridge."},
		],
	},
	{
		"id": "inspection",
		"title": "THE LIEUTENANT'S INSPECTION",
		"text": "During kit check the youngest recruit is missing his entrenching spade. The lieutenant's jaw tightens.",
		"choices": [
			{"label": "Lend him yours and take the reprimand", "merit": 15, "trust": 4, "saved": 0, "log": "Covered for a young recruit at kit inspection. The squad remembered."},
			{"label": "Keep eyes front and say nothing", "merit": 0, "trust": -1, "saved": 0, "log": "Stood silent at inspection while the recruit caught extra fatigue."},
		],
	},
]


func medal_name(mid: String) -> String:
	var pair: Array = MEDAL_NAMES.get(mid, [mid, mid])
	return str(pair[clampi(side, 0, 1)])


func _check_medals() -> void:
	var checks := [
		["ek2", merit >= 80 or kills >= 8 or flags >= 2],
		["assault", battles >= 3 and kills >= 5],
		["wound", wounds >= 1],
		["ek1", merit >= 200 or kills >= 18 or saved >= 4],
		["clasp", battles >= 6 and merit >= 260],
	]
	for pair in checks:
		var mid: String = str(pair[0])
		if bool(pair[1]) and mid not in medals:
			medals.append(mid)
			var mname := medal_name(mid)
			write("Decorated with the %s." % mname, 1)
			last += " Decorated: %s." % mname


func roll_camp_event() -> void:
	if status != "fit" or not pending_event.is_empty():
		return
	var ev: Dictionary = CAMP_EVENTS[_rng.randi() % CAMP_EVENTS.size()]
	pending_event = ev.duplicate(true)


func resolve_event(choice_idx: int) -> String:
	if pending_event.is_empty():
		return ""
	var choices: Array = pending_event.get("choices", [])
	if choice_idx < 0 or choice_idx >= choices.size():
		return ""
	var ch: Dictionary = choices[choice_idx]
	var dm := int(ch.get("merit", 0))
	var dt := int(ch.get("trust", 0))
	var ds := int(ch.get("saved", 0))
	merit += maxi(0, dm)
	if rules.get("obey", "consequence") != "free" or dt > 0:
		trust = clampi(trust + dt, 0, 100)
	saved += maxi(0, ds)
	var log_txt := str(ch.get("log", ""))
	if log_txt != "":
		write(log_txt, 1 if (dm > 0 or dt > 0) else (0 if dt == 0 else -1))
	pending_event.clear()
	_check_medals()
	return log_txt


func _register(s: Dictionary, legacy := false) -> void:
	var id := next_service_id
	next_service_id += 1
	var job: String = s.get("role", "crew")
	var skills := ["aim", "reload", "steady"]
	var skill: String = {"officer": "steady", "medic": "first_aid", "assistant": "reload", "mg": "aim",
		"rifleman": skills[id % skills.size()]}.get(job, "crew")
	s.merge({"id": id, "skill": skill, "joined": -1 if legacy else m.hour, "unit_name": m.title(unit),
		"missions": [], "kills": 0, "rescues": 0, "wounds": 0, "battles": 0, "role": job})


static func training_bonus(s: Dictionary) -> int:
	if s.get("skill", "crew") == "crew":
		return 0
	return mini(15, int(s["battles"]) * 3 + int(s.get("rescues", 0)) * 2)



static func names(team: int) -> Array:
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/factions.json"))
	var f: Dictionary = all[["germany", "soviet"][team]]
	return [f["first_names"], f["last_names"]]


func _name(team: int) -> String:
	var n := names(team)
	return "%s %s" % [n[0][_rng.randi() % n[0].size()], n[1][_rng.randi() % n[1].size()]]


## Six men who could be his, out of divisions that stand at the front today. model: a fresh campaign.
func candidates(model, team: int, dice: int) -> Array:
	_rng.seed = dice
	var foot: Array = []
	var armour: Array = []
	for i in model.units.size():
		var u = model.units[i]
		if u.team != team or u.men <= 0 or u.p.distance_to(model._along(model.lines[model.scenario], 0.5)[0]) > 900.0 or not _near_front(model, i, 90.0):
			continue
		(armour if u.arm else foot).append(i)
	if foot.is_empty():
		foot = range(model.units.size()).filter(func(i): return model.units[i].team == team)
	var out: Array = []
	var used := {}
	for r in ["rifle", "mg", "tank", "medic", "mortar" if _rng.randf() < 0.5 else "atr", "gun"]:
		var pool: Array = armour if r == "tank" and not armour.is_empty() else foot
		if r == "tank" and armour.is_empty():
			r = "rifle"
		var i: int = pool[_rng.randi() % pool.size()]
		var story: int = _rng.randi() % STORIES[team].size()
		while used.has(story):
			story = (story + 1) % STORIES[team].size()
		used[story] = true
		var c := {"name": _name(team), "age": _rng.randi_range(19, 31), "home": HOMES[team][_rng.randi() % HOMES[team].size()], "trade": TRADES[team][_rng.randi() % TRADES[team].size()],
			"story": STORIES[team][story], "role": r, "unit": i, "kind": ""}
		if "farm" in str(c["home"]) or "village" in str(c["home"]) or "kolkhoz" in str(c["home"]):
			c["trade"] = ["farmhand", "collective farmer"][team]
		if r == "tank":
			c["kind"] = _tank_of(model, i)
		out.append(c)
	return out


func _near_front(model, i: int, far: float) -> bool:
	for e in model.units:
		if e.team != model.units[i].team and e.men > 0 and e.p.distance_to(model.units[i].p) < far:
			return true
	return false


## The tank most of them there have: nobody is picked for the rare one.
func _tank_of(model, i: int) -> String:
	var best := ""
	var park: Dictionary = model.units[i].kinds
	for k in park:
		if best == "" or park[k] > park[best]:
			best = k
	return best


func enlist(model, c: Dictionary, how: Dictionary) -> void:
	m = model
	m.auto = [true, true]
	side = m.side
	who = {"name": c["name"], "age": c["age"], "home": c["home"], "trade": c["trade"], "story": c["story"]}
	role = c["role"]
	kind = c["kind"]
	unit = c["unit"]
	rules = how.duplicate()
	_rng.randomize()
	_fill_squad()
	write("Joined the %s as %s. %s" % [m.title(unit), _a(ROLE_NAME[role].to_lower()), _squad_line()], 0)


func _a(t: String) -> String:
	return ("an " if t.left(1) in ["a", "e", "i", "o", "u"] else "a ") + t


func _squad_line() -> String:
	if squad.is_empty():
		return ""
	var boss: Array = squad.filter(func(s): return s["role"] == "officer")
	if not boss.is_empty():
		return "%s leads the squad." % boss[0]["name"]
	return "The others are %s." % ", ".join(squad.slice(0, 4).map(func(s): return s["name"].get_slice(" ", 1)))


## Who ought to be there besides him, by role, as the battle will put them on the field.
func _places() -> Array:
	match role:
		"tank":
			return ["commander", "driver", "loader"]
		"gun":
			return ["crew", "crew", "crew"]
		"mortar", "atr":
			return ["rifleman", "rifleman"]
	var all := ["officer", "rifleman", "rifleman", "rifleman", "rifleman", "mg", "assistant", "medic"]
	all.erase({"mg": "mg", "medic": "medic"}.get(role, "officer" if rank >= 4 else "rifleman"))
	return all


## Fills the gaps with men from the depot. Returns their names.
func _fill_squad() -> Array:
	var want := _places()
	for s in squad:
		if want.has(s["role"]):
			want.erase(s["role"])
	var fresh: Array = []
	for r in want:
		var n := _name(side)
		squad.append({"name": n, "role": r, "battles": _rng.randi_range(1, 4) if battles == 0 and _rng.randf() < 0.5 or r in ["officer", "commander"] else 0})
		_register(squad.back())
		fresh.append(n)
	return fresh


func write(text: String, good: int) -> void:
	diary.append({"h": m.hour, "text": text, "good": good})
	if diary.size() > 80:
		diary = diary.slice(-80)


func title() -> String:
	return "%s %s" % [RANKS[side][rank], who["name"]]


## What hangs over his head in the battle.
func tag() -> String:
	return "%s %s" % [SHORT[side][rank], who["name"]]


func division() -> String:
	return ("Penal company, " if penal > 0 else "") + m.title(unit)


# ---------------------------------------------------------------- the days between

## After every hour of the front. Returns what has happened to him: "", "back", "battle", "moved", "end".
func hour() -> String:
	if status == "over" or m.result != "":
		return "end"
	var out := ""
	var u = m.units[unit]
	if u.men <= 0:
		var was: String = m.title(unit)
		unit = _another_division()
		write("The %s is no more. What is left of the battalion marches with the %s now." % [was, m.title(unit)], -1)
		out = "moved"
	if status != "fit" and m.hour >= until:
		write("Back with the battalion, %s. %s" % [m.where(m.units[unit].p), _who_is_left()] if status == "hospital" else "Let out of the cells. Nobody says a word about it.", 0)
		status = "fit"
		out = "back"
	if status == "fit" and battle_here() != null:
		return "battle"
	if m.hour % 24 == 12 and _rng.randf() < 0.34 and (diary.is_empty() or m.hour - int(diary[-1]["h"]) > 20):
		write(_quiet_day(), 0)
	return out


func _who_is_left() -> String:
	var old: Array = squad.filter(func(s): return s["battles"] >= 2)
	if old.is_empty():
		return "Hardly a face he knows."
	return "%s %s still there." % [" and ".join(old.slice(0, 2).map(func(s): return s["name"].get_slice(" ", 1))), "are" if old.size() > 1 else "is"]


func _quiet_day() -> String:
	var u = m.units[unit]
	var mate: String = squad[_rng.randi() % squad.size()]["name"].get_slice(" ", 1) if not squad.is_empty() else "somebody"
	var out: Array = ["Cleaned the weapon twice. %s cut hair for the whole squad, badly." % mate, "Mail came. Nothing for %s, who pretended not to mind." % mate, "Slept four hours under a cart. The best night this week."]
	if m.sky >= 2:
		out = ["Rain. Everything is wet, the bread too.", "Marched through mud to the ankles. %s lost a boot and went back for it." % mate]
	elif u.p.distance_to(u.was) > 1.0 or not u.route.is_empty():
		out = ["On the march all day, %s. Dust in the teeth." % m.where(u.p), "Thirty kilometres today. %s sang until the sergeant told him to save his breath." % mate, "Passed burnt-out lorries by the road, %s. Nobody asked whose." % m.where(u.p)]
	elif u.food < 25.0:
		out = ["The field kitchen did not come again. %s found potatoes." % mate]
	elif u.dig > 40.0:
		out = ["Dug. The trench reaches to the chest now, %s." % m.where(u.p), "Quiet in the line. %s is teaching the new man to play cards." % mate]
	return out[_rng.randi() % out.size()]


## The nearest formation of his side that has men and an enemy before it.
func _another_division() -> int:
	var best := -1
	var top := INF
	for i in m.units.size():
		var u = m.units[i]
		if u.team != side or u.men < 1500 or (role == "tank") != bool(u.arm) and best >= 0:
			continue
		var d: float = u.p.distance_to(m.units[unit].p) + (0.0 if _near_front(m, i, 110.0) else 200.0) + (0.0 if (role == "tank") == bool(u.arm) else 300.0)
		if d < top:
			top = d
			best = i
	if best < 0:
		best = unit
	if role == "tank" and m.units[best].arm:
		kind = _tank_of(m, best)
	return best


## The fight his division is in, if his battalion can be sent into it now.
func battle_here():
	var f = m.fight_of(unit)
	if f == null or not m.can_lead(f) or m.units[unit].men <= 0:
		return null
	if seen_fights.get(_key(f), -999) > m.hour - 18 or m.hour - since < 30 and battles > 0:
		return null
	return f


func _key(f) -> String:
	return "%d:%d" % [f.d, f.since]


## The battalion stays in reserve this time.
func sit_out() -> void:
	var f = battle_here()
	if f == null:
		return
	seen_fights[_key(f)] = m.hour
	write("The battalion lay in reserve while the others fought %s." % m.where(m.units[f.d].p), 0)


## Ten days without a fight: the battalion is lent to whoever needs it.
func lend() -> bool:
	var best := -1
	var top := INF
	for f in m.fights:
		if not m.can_lead(f):
			continue
		for i in f.a + [f.d]:
			if m.units[i].team != side or m.units[i].men < 1500 or (role == "tank") != bool(m.units[i].arm):
				continue
			var d: float = m.units[i].p.distance_to(m.units[unit].p)
			if d < top:
				top = d
				best = i
	if best < 0:
		return false
	write("Loaded on lorries in the night. The battalion is lent to the %s, %s." % [m.title(best), m.where(m.units[best].p)], 0)
	unit = best
	if role == "tank":
		kind = _tank_of(m, best)
	return true


# ---------------------------------------------------------------- another job

func courses() -> Array:
	if status != "fit" or penal > 0:
		return []
	return ROLE_NAME.keys().filter(func(r): return r != role)


func why_not(r: String) -> String:
	var need: int = {"rifle": 0, "medic": 40, "mg": 45, "atr": 45, "mortar": 50, "gun": 52, "tank": 60}[r]
	if trust < need:
		return "asks for trust %d" % need
	if r == "tank" and not m.units.any(func(u): return u.team == side and u.arm and u.men > 1500):
		return "no tanks left"
	return ""


func transfer(r: String) -> void:
	if why_not(r) != "":
		return
	var days: int = {"rifle": 1, "medic": 5, "mg": 3, "atr": 3, "mortar": 5, "gun": 6, "tank": 9}[r]
	var was := role
	role = r
	if (r == "tank") != (was == "tank"):
		unit = _another_division()
	squad = []
	_fill_squad()
	status = "hospital"  # away from the front, all the same
	until = m.hour + days * 24
	kind = _tank_of(m, unit) if r == "tank" else ""
	write("Sent on a course: %s from now on. %d days behind the front, then the %s." % [ROLE_NAME[r].to_lower(), days, m.title(unit)], 1)
	away = "course"


var away := ""  # course or hospital, for the words on the page


# ---------------------------------------------------------------- into battle and out of it

## What the battle needs to know, for main.gd. f: the fight.
func battle_config(f) -> Dictionary:
	var ours_attack: bool = m.units[f.d].team != side
	var i: int = unit if ours_attack else f.a[0]
	if not ours_attack:
		for a in f.a:
			if m._worth(m.units[a]) > m._worth(m.units[i]):
				i = a
	var j: int = f.d
	var o: Array = m.odds(f.a, j)
	var b := {"roster": {}, "attached": {}, "kinds": {}, "veterans": {}, "xp": [0.0, 0.0], "nerve": [0.0, 0.0], "reserve": [1.0, 1.0], "armour": [0, 0]}
	for k in [i, j]:
		var u = m.units[k]
		var army: Dictionary = m.platoon(k)
		if u.men > 3000:
			army["rifle"] = maxi(int(army.get("rifle", 0)), 3)
		b["kinds"][u.team] = u.kinds.keys().filter(func(q): return u.kinds[q] > 0)
		b["attached"][u.team] = u.get("attachments", []).duplicate()
		if u.team == side:
			_his_own(army, b)
		b["roster"][u.team] = army
		for q in b["kinds"][u.team]:
			b["armour"][u.team] += int(army.get(q, 0))
		b["xp"][u.team] = u.xp / 100.0
		b["nerve"][u.team] = u.morale / 100.0
		b["reserve"][u.team] = clampf((o[0] if k == i else o[1]) / ((o[0] + o[1]) * 0.5), 0.6, 1.5)
		b["veterans"][u.team] = []
	var spot: Vector2 = m.units[j].p
	var n: int = m.city(spot)
	var st: Dictionary = m.stamp()
	var hr: int = st.hour
	b.merge({"mode": "meeting" if m.units[j].dig < 8.0 else ("breakthrough" if ours_attack else "defence"),
		"map": "winter_steppe" if st.month >= 11 or st.month <= 3 else ("rasputitsa_1941" if m.sky >= 2 else "eastern_sector_1941"),
		"seed": 1941 + n * 7 + m.hour / 6, "weather": 4 if hr >= 22 or hr < 5 else (3 if m.sky >= 2 else (2 if hr < 9 or hr >= 20 else 1)),
		"squads": 2, "difficulty": 1, "side": side, "spectator": false, "year": st.year + (st.month - 1) / 12.0 + st.day / 372.0, "tanks": b["armour"].max() > 0, "country": m.country(spot),
		"pair": [i, j], "fight": m.fights.find(f), "snapshot": m.snapshot().duplicate(true),
		"soldier": {"name": tag(), "role": role, "rank": rank, "kind": kind, "death": rules["death"], "obey": rules["obey"], "trust": trust, "merit_total": merit, "mates": squad.duplicate(true)}})
	return b


## Sees to it that there is a place for him on the field.
func _his_own(army: Dictionary, b: Dictionary) -> void:
	var date: float = m.stamp().year + (m.stamp().month - 1) / 12.0
	var need: String = {"mortar": "mortar", "atr": "atr", "gun": [("pak40" if date >= 1942.8 else "pak36"), ("zis3" if date >= 1942.2 else "m45_at")][side], "medic": "medics", "tank": kind}.get(role, "")
	if need == "":
		return
	if int(army.get(need, 0)) < 1:
		army[need] = 1
	if role == "tank" and need not in b["kinds"][side]:
		b["kinds"][side].append(need)


## What the battle has done to the front and to him. data: what came back from main.gd.
func after_battle(data: Dictionary) -> void:
	var f = m.fights[data["fight"]] if data["fight"] < m.fights.size() else null
	since = m.hour
	var o: Dictionary = data.get("soldier_outcome", {})
	var place: String = m.where(m.units[data["pair"][1]].p)
	if f != null and data.has("outcome"):
		var x: Array = data["outcome"]
		var share := [0.0, 0.0]
		for t in 2:
			share[t] = x[1][t] / float(maxi(1, x[3][t]))
		if x.size() > 7:
			for i in data["pair"]:
				m.lose_support(i, x[7][m.units[i].team])
		var lean: float = f.tilt
		m.led(f, data["pair"][0], x[0], share, x[5], [[], []])
		if f in m.fights:  # one battalion of a division: it moves the scales a little, it does not decide the day
			f.tilt = clampf(lean + (f.tilt - lean) * 0.45, -99.0, 99.0)
	if o.is_empty():
		if f != null:
			seen_fights[_key(f)] = m.hour
		last = "The battalion was pulled out before it was decided."
		write("In action %s. Pulled out before it was decided." % place, 0)
		if rules["obey"] != "free":
			trust = maxi(0, trust - 3)
		return
	battles += 1
	var won: int = -1 if int(o["winner"]) < 0 else int(int(o["winner"]) == side)
	var got := int(o["kills"])
	for d in o["fallen"]:
		got -= int(d["kills"])
		_bury(str(d["name"]), str(d["how"]), place, true, int(d["kills"]))
	kills += maxi(0, got)
	saved += int(o["rescued"])
	flags += int(o["captured"])
	var words: String = "%s %s." % [["Beaten", "Won the field", "Fought to a standstill"][won], place]
	if int(o["kills"]) > 0:
		words += " %d of the enemy." % int(o["kills"])
	if int(o["rescued"]) > 0:
		words += " Brought %d back on their feet." % int(o["rescued"])
	if int(o["captured"]) > 0:
		words += " Raised the flag himself."
	write(words, [-1, 1, 0][won])
	last = words
	# The men he lay beside.
	var dead: Array = []
	var pending := squad.duplicate()
	for mate in o["mates"]:
		for s in pending:
			# Old returns have names only. Never match reinforcements with an empty ID.
			if mate.has("id"):
				if s["id"] != mate["id"]:
					continue
			elif s["name"] != mate["name"]:
				continue
			s["battles"] += 1
			for key in ["kills", "rescues", "wounds"]:
				s[key] += int(mate.get(key, 0))
			s["missions"].append({"h": m.hour, "place": place, "won": won,
				"kills": int(mate.get("kills", 0)), "rescues": int(mate.get("rescues", 0)),
				"wounds": int(mate.get("wounds", 0)), "fell": not mate["alive"]})
			if not mate["alive"]:
				dead.append(s)
			pending.erase(s)
			break
	for s in dead:
		squad.erase(s)
		_bury(str(s["name"]), "fell in action", place, false, s["kills"])
		memorial.back()["record"] = s.duplicate(true)
	if not dead.is_empty():
		write(_mourn(dead), -1)
	if str(o["status"]) == "dead":
		status = "over"
		last = "%s %s, %s." % [who["name"], o["how"] if str(o["how"]) != "" else "fell in action", place]
		return
	if not o["heir"].is_empty():
		_step_into(o["heir"])
	else:
		_judge(o, won, place)
	if str(o["status"]) == "hurt":
		wounds += 1
		write("Wounded, bandaged and sent back to the line.", 0)
	elif str(o["status"]) == "hospital":
		wounds += 1
		status = "hospital"
		away = "hospital"
		until = m.hour + _rng.randi_range(6, 13) * 24
		write("Carried to the field hospital. The doctor says %d days." % ((until - m.hour) / 24), -1)
		last += " You are in hospital."
	var fresh := _fill_squad()
	if not dead.is_empty() and not fresh.is_empty():
		write("%s came from the depot to take %s. The boots are still clean." % [" and ".join(fresh.slice(0, 2)), "their places" if dead.size() > 1 else "his place"], 0)
	_check_medals()
	if status == "fit" and pending_event.is_empty():
		roll_camp_event()


func _bury(name_: String, how: String, place: String, you: bool, their: int) -> void:
	memorial.append({"name": name_, "h": m.hour, "text": "%s, %s" % [how, place], "you": you, "kills": their})


func _mourn(dead: Array) -> String:
	var n: Array = dead.map(func(s): return s["name"].get_slice(" ", 1))
	if n.size() > 2:
		return "%s and %s are dead. Half the squad sits in silence." % [", ".join(n.slice(0, n.size() - 1)), n[-1]]
	var old: bool = dead.any(func(s): return s["battles"] >= 4)
	return "%s %s dead. %s" % [" and ".join(n), "are" if n.size() > 1 else "is", "He had been there from the beginning." if old and n.size() == 1 else "We buried them by the road." if n.size() > 1 else "We buried him by the road."]


## The player's man is dead and a comrade goes on. He starts with his own name and a clean sheet.
func _step_into(h: Dictionary) -> void:
	var name_ := _bare(str(h["name"]))
	squad = squad.filter(func(s): return s["id"] != h["id"] if h.has("id") else s["name"] != name_ and s["name"] != str(h["name"]))
	who = {"name": name_, "age": _rng.randi_range(19, 33), "home": HOMES[side][_rng.randi() % HOMES[side].size()], "trade": TRADES[side][_rng.randi() % TRADES[side].size()], "story": STORIES[side][_rng.randi() % STORIES[side].size()]}
	role = str(h["role"])
	if role not in ROLE_NAME:
		role = "rifle"
	rank = maxi(0, rank - 2)
	trust = 45
	penal = 0
	var keep := _places()
	squad = squad.filter(func(s):
		var ok: bool = keep.has(s["role"])
		keep.erase(s["role"])
		return ok)
	write("%s goes on where the other stopped. A %s from %s, %d years old." % [name_, who["trade"], who["home"], who["age"]], 0)
	last += " You are %s now." % name_


func _bare(n: String) -> String:
	for all in SHORT:
		for s in all:
			if n.begins_with(s + " "):
				return n.substr(s.length() + 1)
	return n.substr(n.find(". ") + 2) if ". " in n else n


## What his sergeant thinks of him now.
func _judge(o: Dictionary, won: int, place: String) -> void:
	var ill: int = int(o["ignored"])
	var mdone: int = int(o.get("missions_done", 0))
	var m_pts: int = int(o.get("merit", 0))
	if m_pts > 0:
		merit += m_pts
	if mdone > 0:
		write("Completed %d field task%s for his commander (+%d merit)." % [mdone, "" if mdone == 1 else "s", m_pts], 1)
	var gain: int = mini(int(o["kills"]), 8) + int(o["rescued"]) * 3 + int(o["captured"]) * 4 + (3 if won == 1 else 0) + mini(int(o["obeyed"]), 5) + mini(mdone * 3, 9)
	if rules["obey"] == "free":
		ill = 0
	var bold: bool = ill > 0 and (int(o["captured"]) > 0 or int(o["kills"]) >= 8) and won == 1
	if bold:
		write("He went his own way and it worked. The sergeant swore at him and then shook his hand.", 1)
		ill = 0
	trust = clampi(trust + mini(gain, 16) - ill * (9 if rules["obey"] == "war" else 6), 0, 100)
	if rules["obey"] == "war" and ill >= 2 and str(o["status"]) != "hospital":
		if penal > 0 or trust < 8:
			if penal > 0 and ill >= 3:
				status = "over"
				last = "%s left his post once too often. The court sat for ten minutes." % who["name"]
				write("Court martial. The end of his war.", -1)
				return
			penal = maxi(penal, 2)
		elif trust < 25:
			penal = 3
			rank = 0
			write("Reduced to the ranks and sent to a penal company. Three battles, if he lives that long.", -1)
			last += " You have been sent to a penal company."
			return
		else:
			status = "arrest"
			away = "arrest"
			until = m.hour + 72
			write("Arrested for leaving his post %s. Three days on bread and water." % place, -1)
			last += " You are under arrest."
			return
	elif rules["obey"] == "consequence" and ill >= 2 and trust < 20 and rank > 0:
		rank -= 1
		write("Reduced to %s. \"Nobody can rely on you\", the lieutenant said." % RANKS[side][rank], -1)
		return
	if penal > 0:
		penal -= 1
		if penal == 0:
			trust = maxi(trust, 40)
			write("He has paid, they say. Back to the battalion, with his name cleared.", 1)
		return
	if rank < 4 and trust >= STEPS[rank + 1][0] and battles >= STEPS[rank + 1][1]:
		rank += 1
		write("Promoted to %s.%s" % [RANKS[side][rank], " He leads the squad now." if rank == 4 else ""], 1)
		last += " You have been promoted to %s." % RANKS[side][rank]
		if rank == 4:
			for s in squad:
				if s["role"] == "officer" and role == "rifle":
					write("%s takes over another squad. \"Look after them\", was all he said." % s["name"], 0)
					squad.erase(s)
					break


# ---------------------------------------------------------------- kept on disk

const KEPT := ["who", "side", "role", "kind", "unit", "rules", "rank", "trust", "battles", "kills", "wounds", "saved", "flags", "squad", "memorial", "diary", "status", "until", "penal", "seen_fights", "last", "since", "away"]


func snapshot() -> Dictionary:
	var d := {"v": 2, "front": m.snapshot(), "next_id": next_service_id, "merit": merit, "medals": medals.duplicate(), "pending_event": pending_event.duplicate(true)}
	for k in KEPT:
		d[k] = get(k)
	return d.duplicate(true)


func restore(d) -> bool:
	if not d is Dictionary or d.get("v") not in [1, 2]:
		return false
	for k in KEPT:
		if not d.has(k):
			return false
	m = Model.new()
	if not m.restore(d["front"]):
		return false
	m.auto = [true, true]
	for k in KEPT:
		var value = d[k]
		set(k, value.duplicate(true) if value is Array or value is Dictionary else value)
	if unit < 0 or unit >= m.units.size():
		return false
	next_service_id = int(d.get("next_id", 1))
	if d["v"] == 2 and not d.has("next_id"):
		return false
	if d["v"] == 1:
		for s in squad:
			_register(s, true)
	merit = int(d.get("merit", 0))
	medals = (d.get("medals", []) as Array).duplicate()
	pending_event = (d.get("pending_event", {}) as Dictionary).duplicate(true)
	_rng.randomize()
	return true


func save() -> bool:
	if FileAccess.file_exists(SLOT) and not FileAccess.file_exists(SLOT + ".v1.bak") and saved_game().get("v") == 1:
		if DirAccess.copy_absolute(ProjectSettings.globalize_path(SLOT), ProjectSettings.globalize_path(SLOT + ".v1.bak")) != OK:
			return false
	var cf := ConfigFile.new()
	cf.set_value("soldier", "state", snapshot())
	return cf.save(SLOT) == OK


static func saved_game() -> Dictionary:
	var cf := ConfigFile.new()
	return cf.get_value("soldier", "state", {}) if cf.load(SLOT) == OK else {}
