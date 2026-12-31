class_name Wardrobe
extends RefCounted
## Who wears what in the summer of 1941. A uniform is an item (ItemDb, slot "uniform"); here stands what
## it looks like and who is given it. A squad was dressed by one depot, so the draw is made for the squad
## first (`company`) and then for the man (`issue`): sailors, border guards and scouts come together.
##
## SUITS   coat, legs   colour of the cloth (linear), null = as the body was painted
##         kind         0 plain, 1 amoeba suit, 2 shirt sleeves, 3 shelter quarter as a poncho, 4 sailor's jumper
##         collar       1 = the dark green collar of the M36
##         bare         share of men with rolled sleeves, instead of the usual
## Sources and what was left out (German printed smocks came in 1942): docs/sistemas/INVENTARIO.md.

const BodyMesh := preload("res://scripts/units/body_mesh.gd")
const STONE := Color(0.031, 0.035, 0.038)  # trousers of the first war years
const SUITS := {
	# --- Germany
	"de_tunic": {"legs": STONE, "coat": Color(0.040, 0.048, 0.035), "collar": 1},
	"de_tunic40": {"coat": Color(0.052, 0.055, 0.037)},
	"de_tunic_old": {"coat": Color(0.082, 0.083, 0.057), "legs": Color(0.050, 0.052, 0.043), "collar": 1},
	"de_drill": {"coat": Color(0.068, 0.076, 0.053), "legs": Color(0.062, 0.069, 0.049)},
	"de_shirt": {"kind": 2, "coat": Color(0.080, 0.086, 0.080), "legs": STONE, "bare": 0.85},
	"de_shirt_white": {"kind": 2, "coat": Color(0.160, 0.152, 0.126), "legs": Color(0.046, 0.050, 0.038), "bare": 0.85},
	"de_poncho": {"kind": 3, "legs": STONE, "bare": 0.0},
	"de_panzer": {},
	"de_panzer_old": {"coat": Color(0.019, 0.0205, 0.0215), "legs": Color(0.017, 0.018, 0.019)},
	"de_panzer_drill": {"coat": Color(0.058, 0.065, 0.047), "legs": Color(0.054, 0.060, 0.044)},
	# --- Soviet Union
	"su_tunic": {},
	"su_tunic_old": {"coat": Color(0.175, 0.146, 0.088), "legs": Color(0.110, 0.090, 0.052)},
	"su_tunic_green": {"coat": Color(0.072, 0.072, 0.033), "legs": Color(0.060, 0.056, 0.028)},
	"su_tunic_wool": {"coat": Color(0.070, 0.051, 0.028), "legs": Color(0.056, 0.042, 0.025)},
	"su_amoeba": {"kind": 1, "bare": 0.0},
	"su_border": {"coat": Color(0.088, 0.072, 0.037), "legs": Color(0.0105, 0.0175, 0.028)},
	"su_navy": {"kind": 4, "coat": Color(0.0085, 0.0115, 0.0165), "legs": Color(0.008, 0.0105, 0.015), "bare": 0.3},
	"su_blue": {"legs": Color(0.0095, 0.0155, 0.025)},  # commanders' dark blue breeches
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
static func dress(side: String, role: String, rank: String, depot: String, number: int, late := false) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = number * 4973 + 11
	r.randi()
	var a := r.randf()
	var b := r.randf()
	if role == "crew":
		return {"suit": _draw(CREW[side][0], a), "head": side + "_" + _draw(CREW[side][1], b)}
	if role == "officer" and rank == "officer":
		if side == "de":
			return {"suit": "de_tunic", "head": "" if b < 0.7 else ("de_helmet" if b < 0.86 else "de_fieldcap")}
		return {"suit": "su_border" if depot == "border" else "su_blue",
			"head": "su_capgreen" if depot == "border" else ("" if b < 0.7 else ("su_helmet" if b < 0.86 else "su_pilotka"))}
	var c: Array = COMPANIES[side][depot]
	var suit := _draw(c[1], a)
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


## Colours and cut of his uniform on the shader of the body.
static func paint(mi: MeshInstance3D, suit: String, number: int) -> void:
	var s: Dictionary = SUITS.get(suit, {})
	for k in ["coat", "legs"]:
		var c: Color = s.get(k, Color(0, 0, 0, 0))
		mi.set_instance_shader_parameter(k + "_dye", Vector4(c.r, c.g, c.b, 0.0 if not s.has(k) else 0.88))
	mi.set_instance_shader_parameter("suit", Vector4(float(s.get("kind", 0)), float(s.get("collar", 0)), 0.0, fposmod(number * 0.6180339, 1.0)))
