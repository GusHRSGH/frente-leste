class_name Skirmish
extends Capture
## Up to three commanders a side round the same flags, any of them the computer.
##
## - Every commander has points, troops and limits of his own (Soldier/Tank/FieldGun.cmdr); the victory
##   points and the flags belong to the side. The player is always commander 0 of his side.
## - cp[team] is the purse of whoever has the word (seat[team]): the player on his side, between two
##   decisions of the computer. The others keep theirs in battle.seats.
## - The computer commanders of a side share one plan for the flags, so an ally does not run after
##   the same one as you do, and each buys what he likes (STYLES).

const LEVELS := ["Easy", "Normal", "Hard", "Veteran"]
const LEVEL_SAYS := ["Green troops, slow decisions and a fifth less income", "Plays by the same rules as you", "Quick decisions and seasoned troops, the same income as you",
	"Never lets go: the best troops, the fastest decisions and a quarter more income"]
const LEVEL_PAY := [0.8, 1.0, 1.0, 1.25]
const STYLES := ["Balanced", "Infantry", "Armour", "Guns"]
const NAMES := [["Hptm. Brandt", "Oblt. Kessler", "Maj. Vogt", "Hptm. Lindner", "Oblt. Ahrens", "Maj. Steinbach", "Hptm. Riedel", "Oblt. Gerlach", "Maj. Falkner"],
	["Kpt. Orlov", "Lt. Sokolov", "Maj. Grishin", "Kpt. Kovalenko", "Lt. Tarasov", "Maj. Belov", "Kpt. Zaitsev", "Lt. Litvinov", "Maj. Gromov"]]
const SQUADS := 2  # rifle squads each starts with
const MEN := [64, 40, 28]  # most men a commander leads, by how many the bigger side has
const TANKS := [6, 4, 3]
const GUNS := [6, 4, 3]
const COLOURS := [Color(0.50, 0.74, 0.94), Color(0.47, 0.80, 0.60), Color(0.82, 0.76, 0.44)]

var _pay := 1.0
var _loss := 1.0
var _started := [0, 0]


## Who fights: b["seats"] = [[{"level", "style"}...], [...]], German side first. Without it, one against one.
## In the player's side the first one is the player himself (when he plays).
static func seats_from(b: Dictionary, player_team: int, watching: bool) -> Array:
	var want: Array = b.get("seats", [[{}], [{}]])
	var out := [[], []]
	var draw := randi() % 3  # which three of the names are here today
	for team in 2:
		var list: Array = want[team] if want.size() > team else [{}]
		for c in clampi(list.size(), 1, 3):
			var human: bool = team == player_team and c == 0 and not watching
			var d: Dictionary = list[c]
			out[team].append({"human": human, "level": 1 if human else clampi(int(d.get("level", 1)), 0, 3),
				"style": clampi(int(d.get("style", 0)), 0, 3), "name": NAMES[team][c + 3 * draw], "cp": 0.0, "wish": null, "wait": 14.0 + 7.0 * c})
	return out


## "2x3:hard" from the command line.
static func seats_of_text(text: String) -> Array:
	var sizes := text.get_slice(":", 0).split("x")
	var level := {"easy": 0, "hard": 2, "veteran": 3}.get(text.get_slice(":", 1), 1) as int
	var out := [[], []]
	for team in 2:
		for c in clampi(int(sizes[mini(team, sizes.size() - 1)]), 1, 3):
			out[team].append({"level": level, "style": c})
	return out


func setup(b) -> void:
	super.setup(b)
	var set_up: Dictionary = b.versus
	var most := maxi(b.seats[0].size(), b.seats[1].size()) - 1
	max_men = MEN[most]
	max_tanks = TANKS[most]
	max_guns = GUNS[most]
	_loss = 1.0 / float(most + 1)  # three times the men must not mean a third of the battle
	_pay = float(set_up.get("income", 1.0))
	start_vp = float(set_up.get("vp", START_VP))
	vp = [start_vp, start_vp]
	for team in 2:
		for s in b.seats[team]:
			s["cp"] = float(set_up.get("cp", 300))
		cp[team] = b.seats[team][0]["cp"]
		_ai_wait[team] = b.seats[team][0]["wait"]


func income(team: int) -> float:
	return _income_of(team, seat[team])


func _income_of(team: int, c: int) -> float:
	return super.income(team) * _pay * float(LEVEL_PAY[battle.seats[team][c]["level"]])


func on_loss(team: int, is_tank: bool) -> void:
	vp[team] = maxf(0.0, vp[team] - (LOSS_TANK if is_tank else LOSS_MAN) * _loss)


func _economy(dt: float) -> void:
	super._economy(dt)
	for team in 2:
		for c in battle.seats[team].size():
			if c != seat[team]:
				battle.seats[team][c]["cp"] += _income_of(team, c) * dt


## Commander c gets the word: his purse, his plans, his limits.
func _turn(team: int, c: int) -> void:
	if c == seat[team]:
		return
	var was: Dictionary = battle.seats[team][seat[team]]
	was["cp"] = cp[team]
	was["wish"] = _ai_wish[team]
	was["wait"] = _ai_wait[team]
	seat[team] = c
	var now: Dictionary = battle.seats[team][c]
	cp[team] = now["cp"]
	_ai_wish[team] = now["wish"]
	_ai_wait[team] = now["wait"]


func purse(team: int, c: int) -> float:
	return cp[team] if c == seat[team] else float(battle.seats[team][c]["cp"])


func _ai_buy(team: int) -> void:
	for c in battle.seats[team].size():
		if not battle.seats[team][c]["human"]:
			_turn(team, c)
			super._ai_buy(team)
	_turn(team, 0)


## One of the computer commanders of a side decides something with his own points (fire support).
func lend(team: int, what: Callable) -> void:
	var free := range(battle.seats[team].size()).filter(func(c): return not battle.seats[team][c]["human"])
	if free.is_empty():
		return
	_turn(team, free.pick_random())
	what.call(team)
	_turn(team, 0)


func _ai_pause(team: int) -> float:
	return [34.0, 22.0, 13.0, 8.0][battle.seats[team][seat[team]]["level"]]


func _taste(team: int, item: Dictionary) -> float:
	var gun: bool = item.has("field_gun") or str(item.get("id", "")).begins_with("mortar") or str(item.get("id", "")) in ["mg", "atr"]
	var armour: bool = item.has("tank")
	match int(battle.seats[team][seat[team]]["style"]):
		1:
			return 0.4 if armour else (0.8 if gun else 1.7)
		2:
			return 2.4 if armour else 0.7
		3:
			return 2.6 if gun else 0.75
	return 1.0


## Each commander's men come in on their own stretch of the edge.
func _lane(team: int) -> float:
	var n: int = battle.seats[team].size()
	return (battle.spawning - (n - 1) * 0.5) * 46.0


## What a commander has and what it cost him so far.
func tally(team: int, c: int) -> Dictionary:
	var d := {"men": 0, "tanks": 0, "lost": 0, "tanks_lost": 0, "kills": 0}
	for s in battle.soldiers:
		if not is_instance_valid(s) or s.team != team or s.cmdr != c:
			continue
		d["kills"] += s.kills
		if s.role == "crew":
			continue
		d["men" if s.is_active() or s.is_down() else "lost"] += 1
	for t in battle.tanks:
		if is_instance_valid(t) and t.team == team and t.cmdr == c:
			d["kills"] += t.kills
			d["tanks" if t.is_active() else "tanks_lost"] += 1
	for g in battle.field_guns:
		if is_instance_valid(g) and g.team == team and g.cmdr == c:
			d["kills"] += g.kills
	return d
