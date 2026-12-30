class_name BattleModes
extends RefCounted
## Every way a battle can be fought, for the menu and for the battle itself.
## army: "pick" the player lays out an army bought with points, "tanks" the same with tanks only,
##       "" the fixed squads of the old modes.
## points / tanks: what the army may cost and how many tanks a side may have, where it is not the usual.

const LIST: Array[Dictionary] = [
	{"id": "platoon", "name": "Platoon Battle", "army": "pick",
		"brief": "Two platoons, one field. Break the enemy before he breaks you."},
	{"id": "capture", "name": "Capture Points", "army": "",
		"brief": "Five flags, reinforcements and a long fight for the ground."},
	{"id": "hold", "name": "Hold the Line", "army": "pick",
		"brief": "Dig in around the village. The enemy attacks in waves, each from a new direction and each stronger."},
	{"id": "last_stand", "name": "Last Stand", "army": "pick",
		"brief": "The same village and no relief coming. How many waves can you break?"},
	{"id": "breakthrough", "name": "Breakthrough", "army": "pick",
		"brief": "Take three lines in a row before time runs out. Every line taken buys time and men."},
	{"id": "defence", "name": "Defence in Depth", "army": "pick",
		"brief": "Three lines to give up slowly. Outnumbered, make the enemy run out of time."},
	{"id": "crossing", "name": "The Crossing", "army": "pick",
		"brief": "One objective in the middle of the map. Hold it alone for four minutes in all."},
	{"id": "meeting", "name": "Meeting Engagement", "army": "pick",
		"brief": "Both armies arrive piece by piece and run into each other. Three flags decide it."},
	{"id": "encircled", "name": "Encircled", "army": "pick",
		"brief": "You are cut off behind enemy lines. Bring half of your men home, with the enemy ahead and behind."},
	{"id": "raid", "name": "Raid", "army": "pick",
		"brief": "Blow up three supply dumps behind the enemy front and mind the fuse. The first blast wakes everyone."},
	{"id": "armour", "name": "Armour Clash", "army": "tanks", "points": 2600, "tanks": 7,
		"brief": "Tanks against tanks on open ground. No infantry, no excuses."},
]


## Set up on a page of its own (SkirmishPage), so it is not in LIST.
const VERSUS := {"id": "versus", "name": "Skirmish", "army": "",
	"brief": "Up to three commanders a side, each with points and troops of his own. Take the flags and hold them."}


static func get_mode(id: String) -> Dictionary:
	if id == "versus":
		return VERSUS
	for m in LIST:
		if m["id"] == id:
			return m
	return {}


## Is it one of the modes run by Operation?
static func is_operation(id: String) -> bool:
	return id not in ["platoon", "capture", "versus"] and not get_mode(id).is_empty()
