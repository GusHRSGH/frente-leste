class_name Era
extends RefCounted
## The date of the battle, and what had reached the front by then. Dates are years with the month as a
## fraction (June 1941 = 1941.42). In data/factions.json "era" is when a unit first fought here, "until" when it
## was gone from the front line, and "before" says what the same card was until a given date. Sources: docs/sistemas/ARSENAL_DATAS.md.

const YEARS := [1941.5, 1941.9, 1942.9, 1943.9, 1944.9]
const NAMES := ["Summer 1941", "Autumn 1941", "1942", "1943", "1944"]
## weapon: [the date it came, what the man carried until then]
const GUNS := {
	"ppsh41": [1941.75, "ppd40"],
	"mosin_pu": [1942.75, "mosin_pe"],
	"pps43": [1943.0, "ppsh41"],
	"mg42": [1942.4, "mg34"],
	"g43": [1943.8, "kar98k"],
	"stg44": [1943.9, "mp40"],
}

## tank: [when it was gone, what stood in its place]
const HEIRS := {
	"pz38t": [1942.5, "pz3"], "pz38t_c": [1942.5, "pz3"], "pz2": [1943.0, "pz3"], "pz3_f": [1942.5, "pz3"], "pz3": [1943.8, "pz4_h"],
	"pz4": [1943.3, "pz4_h"], "t26": [1942.5, "t60"], "bt7": [1942.5, "t34"], "t40": [1942.5, "t60"], "t60": [1943.6, "su76"],
	"kv1": [1943.8, "su85"], "kv2": [1941.95, "kv1"],
}


## The date of the battle that is running, or of the one being set up.
static func now() -> float:
	var ml = Engine.get_main_loop()
	if not ml is SceneTree:
		return YEARS[0]
	var fb: Dictionary = ml.get_meta("front_battle", {})
	if fb.has("year"):  # the campaign has its own calendar
		return float(fb["year"])
	var st = ml.root.get_node_or_null("Settings")
	if st == null:
		return YEARS[0]
	if st.battle.get("sandbox", false):  # the test ground has everything
		return 1946.0
	var y := float(st.battle.get("year", YEARS[0]))
	# Snow and the autumn mud are not a summer's battle.
	return maxf(y, YEARS[1]) if str(st.battle.get("map", "")) in ["winter_steppe", "rasputitsa_1941"] else y


static func has(item: Dictionary, date := -1.0) -> bool:
	if date < 0.0:
		date = now()
	return float(item.get("era", 1941)) <= date and (date < float(item.get("until", 9999)) or date > 1945.5)


static func gun(id: String, date := -1.0) -> String:
	if date < 0.0:
		date = now()
	while GUNS.has(id) and date < float(GUNS[id][0]):
		id = GUNS[id][1]
	return id


static func tank(id: String, date := -1.0) -> String:
	if date < 0.0:
		date = now()
	while HEIRS.has(id) and date >= float(HEIRS[id][0]) and date < 1945.5:
		id = HEIRS[id][1]
	return id


## The same army with the tanks of that date.
static func roster(r: Dictionary, date := -1.0) -> Dictionary:
	var out := {}
	for id in r:
		out[tank(id, date)] = int(out.get(tank(id, date), 0)) + int(r[id])
	return out


## The card as it was on that date.
static func item(e: Dictionary, date := -1.0) -> Dictionary:
	if e.has("before") and (now() if date < 0.0 else date) < float(e["before"]["until"]):
		return e.merged(e["before"], true)
	return e


## Everything of a list from factions.json that existed on that date.
static func only(all: Array, date := -1.0) -> Array:
	return all.filter(func(e): return has(e, date)).map(func(e): return item(e, date))


## Where a date stands in YEARS, for the choice in the menu.
static func index(date: float) -> int:
	for i in YEARS.size():
		if date <= float(YEARS[i]) + 0.01:
			return i
	return YEARS.size() - 1
