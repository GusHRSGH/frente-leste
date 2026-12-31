class_name Wardrobe
extends RefCounted
## Who wears what in the summer of 1941. A uniform is an item (ItemDb, slot "uniform"); here stands what
## it looks like and who is given it. A squad was dressed by one depot, so the draw is made for the squad
## first (`company`) and then for the man (`issue`): sailors, border guards and scouts come together.
##
## SUITS   coat, legs   colour of the cloth (linear), null = as the body was painted
##         kind         0 plain, 1 amoeba suit, 2 shirt sleeves, 3 shelter quarter as a poncho, 4 sailor's jumper, 5 drill suit
##         collar       1 = the dark green collar of the M36
##         bare         share of men with rolled sleeves, instead of the usual
## Sources and what was left out (German printed smocks came in 1942): docs/sistemas/INVENTARIO.md.

const BodyMesh := preload("res://scripts/units/body_mesh.gd")
const STONE := Color(0.031, 0.035, 0.038)  # trousers of the first war years
const BLACK := Color(0.0088, 0.0092, 0.0098)
## Arms of service, in the order the shader knows them (DE_ARM, SU_ARM in body_mesh.gd).
const ARMS := {
	"de": ["", "infantry", "pioneers", "medical", "artillery", "supply", "armour", "armoured_infantry"],
	"su": ["", "infantry", "engineers", "medical", "artillery", "armour", "border", "cavalry"],
}
const SUITS := {
	# --- Germany
	"de_tunic": {"legs": STONE, "coat": Color(0.040, 0.048, 0.035), "collar": 1},
	"de_tunic40": {"coat": Color(0.052, 0.055, 0.037), "legs": Color(0.043, 0.049, 0.035)},
	"de_tunic_old": {"coat": Color(0.082, 0.083, 0.057), "legs": Color(0.050, 0.052, 0.043), "collar": 1},
	"de_drill": {"kind": 5, "coat": Color(0.068, 0.076, 0.053), "legs": Color(0.062, 0.069, 0.049)},
	"de_shirt": {"kind": 2, "coat": Color(0.080, 0.086, 0.080), "legs": STONE, "bare": 0.85},
	"de_shirt_white": {"kind": 2, "coat": Color(0.160, 0.152, 0.126), "legs": Color(0.046, 0.050, 0.038), "bare": 0.85},
	"de_poncho": {"kind": 3, "legs": STONE, "bare": 0.0},
	"de_panzer": {"bare": 0.0, "coat": BLACK, "legs": BLACK},
	"de_panzer_old": {"bare": 0.0, "coat": Color(0.0165, 0.0172, 0.0178), "legs": Color(0.0150, 0.0158, 0.0165)},
	"de_stug": {"bare": 0.0, "coat": Color(0.045, 0.051, 0.036), "legs": Color(0.043, 0.049, 0.035)},  # the same cut in field grey
	"de_panzer_drill": {"kind": 5, "coat": Color(0.058, 0.065, 0.047), "legs": Color(0.054, 0.060, 0.044)},
	# --- Soviet Union
	"su_tunic": {},
	"su_tunic_old": {"coat": Color(0.175, 0.146, 0.088), "legs": Color(0.110, 0.090, 0.052)},
	"su_tunic_green": {"coat": Color(0.072, 0.072, 0.033), "legs": Color(0.060, 0.056, 0.028)},
	"su_tunic_wool": {"coat": Color(0.070, 0.051, 0.028), "legs": Color(0.056, 0.042, 0.025)},
	"su_amoeba": {"kind": 1, "bare": 0.0},
	"su_border": {"coat": Color(0.088, 0.072, 0.037), "legs": Color(0.0105, 0.0175, 0.028)},
	"su_navy": {"kind": 4, "coat": Color(0.0085, 0.0115, 0.0165), "legs": Color(0.008, 0.0105, 0.015), "bare": 0.3},
	"su_blue": {"legs": Color(0.0095, 0.0155, 0.025)},  # commanders' dark blue breeches
	"su_steel": {"coat": Color(0.041, 0.046, 0.051), "legs": Color(0.0095, 0.0155, 0.025)},  # tank officers, 1935-41
	"su_overall": {},
	"su_overall_blue": {"coat": Color(0.0170, 0.0235, 0.031), "legs": Color(0.0150, 0.0210, 0.0275)},
	"su_overall_black": {"coat": Color(0.014, 0.016, 0.018), "legs": Color(0.013, 0.015, 0.017)},
	"su_overall_khaki": {"coat": Color(0.092, 0.075, 0.042), "legs": Color(0.080, 0.065, 0.037)},
}
## What a depot had: [share, uniforms and their shares, headgear and its shares]. "" = by his job.
const COMPANIES := {
	"de": {
		"line": [0.66, {"de_tunic": 5, "de_tunic40": 4, "de_tunic_old": 2, "de_shirt": 0.5}, {"helmet": 6.6, "helmet_band": 1.3, "helmet_leaf": 0.9, "fieldcap": 1.2}],
		"hot_day": [0.14, {"de_shirt": 4, "de_shirt_white": 2.5, "de_tunic": 2, "de_tunic40": 2}, {"helmet": 7, "helmet_band": 1.6, "fieldcap": 1.4}],
		"drill": [0.09, {"de_drill": 6, "de_tunic40": 2, "de_shirt": 1}, {"helmet": 7.4, "helmet_band": 1.4, "fieldcap": 1.2}],
		"rain": [0.11, {"de_poncho": 5, "de_tunic": 2.5, "de_tunic40": 2.5}, {"helmet": 6, "helmet_leaf": 2.6, "helmet_band": 1.4}],
	},
	"su": {
		"line": [0.74, {"su_tunic": 4, "su_tunic_old": 3, "su_tunic_green": 2.5, "su_tunic_wool": 1.2}, {"helmet": 3.7, "helmet36": 1.9, "pilotka": 4.4}],
		"scouts": [0.10, {"su_amoeba": 7, "su_tunic": 2, "su_tunic_green": 1}, {"helmet": 3.2, "helmet36": 1.2, "pilotka": 5.6}],
		"border": [0.11, {"su_border": 7, "su_tunic": 2, "su_tunic_old": 1}, {"helmet36": 2.8, "helmet": 2.2, "capgreen": 5.0}],
		"sailors": [0.05, {"su_navy": 8, "su_tunic": 2}, {"sailorcap": 5.5, "helmet": 2.7, "helmet36": 1.8}],
	},
}
const CREW := {
	"de": [{"de_panzer": 5, "de_panzer_old": 3, "de_panzer_drill": 1.2}, {"beret": 5, "blackcap": 5}],
	"su": [{"su_overall": 4, "su_overall_blue": 3, "su_overall_black": 2.2, "su_overall_khaki": 2}, {"tanker": 1}],
}


## Who rides in what, by model: [clothes, arm]. "tunic" = field dress like the infantry's, "wrap" = the Panzer
## cut in field grey, "black", "overall". Not in the list: black for the Germans, overalls for the Soviets.
const VEHICLES := {
	"stug3": ["wrap", "artillery"], "brummbar": ["wrap", "artillery"], "marder2": ["wrap", "armour"],
	"opel_blitz": ["tunic", "supply"], "kubelwagen": ["tunic", "infantry"], "horch70": ["tunic", "artillery"], "sdkfz7_1": ["tunic", "artillery"],
	"panzerwerfer": ["tunic", "artillery"], "sdkfz250": ["tunic", "armoured_infantry"], "sdkfz251": ["tunic", "armoured_infantry"],
	"sdkfz251_2": ["tunic", "armoured_infantry"], "sdkfz251_9": ["tunic", "armour"], "sdkfz251_16": ["tunic", "pioneers"],
	"zis5": ["tunic", "infantry"], "studebaker": ["tunic", "infantry"], "gaz67": ["tunic", "infantry"], "gaz_aaa_4m": ["tunic", "artillery"],
	"bm13_katyusha": ["tunic", "artillery"], "bm13_zis6": ["tunic", "artillery"], "m3_scout": ["tunic", "infantry"], "m3_halftrack": ["tunic", "infantry"],
}


static func vehicle(def: Dictionary) -> Array:
	return VEHICLES.get(String(def.get("model", "")), ["black", "armour"])


static func _draw(shares: Dictionary, u: float) -> String:
	var all := 0.0
	for k in shares:
		all += float(shares[k])
	for k in shares:
		u -= float(shares[k]) / all
		if u <= 0.0:
			return k
	return shares.keys()[-1]


## The depot of one squad. `late`: 1944 and after, when the border troops and the old helmets are gone.
static func company(side: String, number: int, late := false) -> String:
	var r := RandomNumberGenerator.new()
	r.seed = number * 6151 + (17 if side == "de" else 71)
	r.randi()
	var shares := {}
	for k in COMPANIES[side]:
		shares[k] = COMPANIES[side][k][0]
	var out := _draw(shares, r.randf())
	return "line" if late and out == "border" else out


## What this man wears: {"suit": item, "head": item or ""}. "" leaves the hat of his job.
static func dress(side: String, role: String, rank: String, depot: String, number: int, late := false, arm := "") -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = number * 4973 + 11
	r.randi()
	var a := r.randf()
	var b := r.randf()
	var day := Era.now()
	if side == "su" and arm == "armour" and role != "crew":  # a tank commander without his overalls
		return {"suit": "su_steel" if day < 1941.585 else "su_blue", "head": "su_tanker"}
	if role == "crew" and arm == "wrap":
		return {"suit": "de_stug", "head": "de_fieldcap"}
	if role == "crew":
		return {"suit": _draw(CREW[side][0], a), "head": side + "_" + _draw(CREW[side][1], b)}
	if role == "officer" and rank == "officer":
		if side == "de":
			return {"suit": "de_tunic", "head": "" if b < 0.7 else ("de_helmet" if b < 0.86 else "de_fieldcap")}
		return {"suit": "su_border" if depot == "border" else "su_blue",
			"head": "su_capgreen" if depot == "border" else ("" if b < 0.7 else ("su_helmet" if b < 0.86 else "su_pilotka"))}
	var c: Array = COMPANIES[side][depot]
	var suit := _draw(c[1], a)
	if side == "de" and day > 1942.5 and day < 1945.5 and suit in ["de_tunic", "de_tunic_old"] and fposmod(a * 7.13, 1.0) < 0.75:
		suit = "de_tunic40"  # the green collars wore out
	if role == "medic":  # the red cross stays in sight
		return {"suit": "de_tunic40" if suit == "de_poncho" else ("su_tunic" if suit in ["su_amoeba", "su_navy"] else suit), "head": ""}
	if role == "sniper" and side == "su":
		suit = "su_amoeba"
	var head := side + "_" + _draw(c[2], b)
	if late and head == "su_helmet36":
		head = "su_helmet"
	if role == "sniper" and side == "de" and a < 0.7:
		head = "de_helmet_leaf"
	return {"suit": suit, "head": head}


static func bare(suit: String, usual: float) -> float:
	return float(SUITS.get(suit, {}).get("bare", usual))


## What is sewn on it: arm of service + 16 * rank + 256 * style; 0 = nothing. Read by `badge` in body_mesh.gd.
## German rank: 1 Gefreiter, 2 Obergefreiter, 3 Unteroffizier, 4 officer. Soviet: 1-4 triangles, 5-7 lieutenants,
## 8-9 captain and major, 10 political officer. The Red Army hid its colours on 1 August 1941 and wore
## shoulder boards from 1943 on. Sources: docs/sistemas/UNIFORMES.md.
static func badge(side: String, suit: String, arm: String, rank: String, number: int, date := -1.0) -> int:
	var kind := int(SUITS.get(suit, {}).get("kind", 0))
	if kind != 0 or suit in ["de_drill", "de_panzer_drill"] or suit.begins_with("su_overall"):
		return 0
	if date < 0.0:
		date = Era.now()
	var u := fposmod(number * 0.7548777, 1.0)
	var a := maxi(1, ARMS[side].find("border" if suit == "su_border" else arm))
	if side == "de":
		var r := 0
		match rank:
			"officer": r = 4
			"nco": r = 3
			"corporal": r = 1 if u < 0.6 else 2
			_: r = 0 if u < 0.62 else (1 if u < 0.90 else 2)
		var style := 1 if int(SUITS.get(suit, {}).get("collar", 0)) == 1 else 2
		if suit.begins_with("de_panzer"):
			style = 3
		elif suit == "de_stug":
			style = 4
		return a + 16 * r + 256 * style
	var s := 0
	match rank:
		"officer": s = 6 if u < 0.62 else (5 if u < 0.84 else 10)
		"nco": s = 2 if u < 0.7 else 3
		"corporal": s = 1
	if date > 1945.5:  # the sandbox knows no date; its men wear the summer of 1941
		date = 1941.5
	if s == 10 and date > 1942.78:  # no more political officers beside the commander
		s = 6
	return a + 16 * s + 256 * (5 if date < 1941.585 else (6 if date < 1943.1 else 7))


## The arm of service a job belongs to.
static func arm_of(side: String, role: String, slot_arm := "") -> String:
	if slot_arm != "":
		return slot_arm
	match role:
		"engineer":
			return "pioneers" if side == "de" else "engineers"
		"medic":
			return "medical"
		"observer", "radio_op":
			return "artillery"
		"crew":
			return "armour"
	return "infantry"


## 1 = ankle boots and puttees, 2 = ankle boots and canvas gaiters, 0 = high boots. The shares are ours.
static func low_boots(suit: String, number: int) -> int:
	var u := fposmod(number * 0.5698403, 1.0)
	if suit in ["su_tunic", "su_tunic_old", "su_tunic_green", "su_tunic_wool"]:
		return 1 if u < 0.42 else 0
	if suit in ["de_tunic", "de_tunic40", "de_drill", "de_shirt"]:
		return 2 if u < (0.45 if Era.now() > 1942.9 and Era.now() < 1945.5 else 0.07) else 0
	return 0


## Colours and cut of his uniform on the shader of the body.
static func paint(mi: MeshInstance3D, suit: String, number: int, sewn := 0) -> void:
	var s: Dictionary = SUITS.get(suit, {})
	for k in ["coat", "legs"]:
		var c: Color = s.get(k, Color(0, 0, 0, 0))
		mi.set_instance_shader_parameter(k + "_dye", Vector4(c.r, c.g, c.b, 0.0 if not s.has(k) else 0.88))
	mi.set_instance_shader_parameter("suit", Vector4(float(s.get("kind", 0)), float(s.get("collar", 0)) + 2.0 * float(low_boots(suit, number)), float(sewn), fposmod(number * 0.6180339, 1.0)))
