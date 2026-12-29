class_name UnitIcon
## The small white silhouettes that stand for squads and tanks on the battle screen, taken from the models
## the game fields (tools/unit_icons.gd, then tools/unit_icons.py), and the portraits of the squad cards
## (tools/unit_faces.gd).

const DIR := "res://assets/ui/unit_icons/"
const PORTRAIT_DIR := "res://assets/ui/unit_portraits/"
const ASPECT := 2.6

static var _cache := {}
static var _portrait_cache := {}


static func tex(id: String) -> Texture2D:
	if not _cache.has(id):
		var p := DIR + id + ".png"
		_cache[id] = load(p) if ResourceLoader.exists(p) else null
	return _cache[id]


static func _base_tank_id(id: String) -> String:
	for pref in ["pz38t", "pz2", "pz3", "pz4", "t26", "bt7", "t40", "t60", "t34", "kv1"]:
		if id == pref or id.begins_with(pref + "_"):
			return pref
	if id.begins_with("kv1"):
		return "kv1"
	return id


## Dark 2D chiaroscuro portrait for any infantry class or tank (replaces raw 3D renders on cards).
static func portrait(id: String) -> Texture2D:
	var key := id
	if _portrait_cache.has(key):
		return _portrait_cache[key]
	var candidates := [PORTRAIT_DIR + key + ".png", PORTRAIT_DIR + key + ".jpg"]
	var bt := _base_tank_id(key)
	if bt != key:
		candidates.append(PORTRAIT_DIR + bt + ".png")
		candidates.append(PORTRAIT_DIR + bt + ".jpg")
	for p in candidates:
		if ResourceLoader.exists(p):
			var t := load(p) as Texture2D
			_portrait_cache[key] = t
			return t
	_portrait_cache[key] = null
	return null


static func portrait_for_tank(tank) -> Texture2D:
	var side := "de_" if int(tank.team) == 0 else "su_"
	var k := str(tank.kind)
	var mdl := str(tank.def.get("model", ""))
	for cand in [side + k, k, side + mdl, mdl]:
		var cs := str(cand)
		if cs == "" or cs == side:
			continue
		var p_png: String = PORTRAIT_DIR + cs + ".png"
		var p_jpg: String = PORTRAIT_DIR + cs + ".jpg"
		if ResourceLoader.exists(p_png) or ResourceLoader.exists(p_jpg):
			return portrait(cs)
	var t := portrait(k)
	if t == null:
		t = portrait(mdl)
	return t


static func portrait_for_gun(fg) -> Texture2D:
	var k := str(fg.kind)
	var side_def := "de_" if str(fg.def.get("side", "germany")) == "germany" else "su_"
	var side_cur := "de_" if int(fg.team) == 0 else "su_"
	for cand in [side_def + k, side_cur + k, k]:
		var p_jpg: String = PORTRAIT_DIR + cand + ".jpg"
		if ResourceLoader.exists(p_jpg):
			return portrait(cand)
	return null


static func for_tank(tank) -> String:
	var k := str(tank.kind)
	if tex(k) != null:
		return k
	var mdl := str(tank.def.get("model", ""))
	if mdl != "" and tex(mdl) != null:
		return mdl
	return "pz4" if int(tank.team) == 0 else "t34"


## What a squad is, from what its men carry (guaranteed to match an existing white silhouette PNG).
static func for_men(men: Array, team: int) -> String:
	var side := "de_" if team == 0 else "su_"
	var n := {}
	for s in men:
		var k: String = str(s.role)
		if s.is_mortar():
			k = "mortar"
		elif s.is_atr():
			k = "at"
		elif k == "rifleman" and str(s.weapon.get("type", "")) == "smg":
			k = "smg"
		n[k] = int(n.get(k, 0)) + 1
	if n.has("engineer"):
		return side + "smg"
	if n.has("observer") or n.has("radio_op"):
		return side + "sniper"
	if n.has("mortar"):
		return side + "mortar"
	if n.has("at"):
		return side + "at"
	if n.has("sniper") and men.size() <= 3:
		return side + "sniper"
	if int(n.get("medic", 0)) * 2 >= men.size():
		return "medic"
	if n.has("mg") and men.size() <= 5:
		return side + "mg"
	if int(n.get("smg", 0)) * 2 >= men.size():
		return side + "smg"
	return side + "rifle"


## Specific portrait key for a squad (maps specialized Wave 1 classes to their dedicated 2D portraits).
static func portrait_id_for_men(men: Array, team: int) -> String:
	var side := "de_" if team == 0 else "su_"
	var n := {}
	var has_med_mortar := false
	var has_late_at := false
	var has_pg_gear := false
	var vet_sum := 0.0
	for s in men:
		var k: String = str(s.role)
		var wid := str(s.weapon.get("id", ""))
		vet_sum += float(s.experience)
		if wid == "grw34" or wid == "pm37":
			has_med_mortar = true
		if wid == "panzerfaust" or wid == "ptrs41":
			has_late_at = true
		if wid == "stg44" or wid == "mg42":
			has_pg_gear = true
		if s.is_mortar():
			k = "mortar"
		elif s.is_atr():
			k = "at"
		n[k] = int(n.get(k, 0)) + 1
	var vet_avg := vet_sum / maxf(1.0, float(men.size()))
	if n.has("engineer"):
		return "de_pioniere" if team == 0 else "su_sappers"
	if n.has("observer") or n.has("radio_op"):
		return side + "observer"
	if has_med_mortar:
		return side + "mortar_med"
	if has_late_at:
		return "de_panzerjaeger" if team == 0 else "su_tank_hunters"
	if team == 0 and has_pg_gear and men.size() >= 6:
		return "de_panzergrenadier"
	if team == 1 and men.size() >= 6 and vet_avg >= 0.72:
		return "su_guards"
	if team == 1 and men.size() >= 10 and vet_avg <= 0.14:
		return "su_shtrafbat"
	var id := for_men(men, team)
	return (side + "medic") if id == "medic" else id


## Dark 2D shadowed portrait representing the squad: de_rifle, su_medic, de_pioniere, su_guards...
static func face_for(men: Array, team: int) -> Texture2D:
	var pid := portrait_id_for_men(men, team)
	var p := portrait(pid)
	if p != null:
		return p
	var fallback := for_men(men, team)
	var fpid := (("de_" if team == 0 else "su_") + "medic") if fallback == "medic" else fallback
	p = portrait(fpid)
	if p != null:
		return p
	return tex("face_" + fpid)


## Drawn into the height given, from `at` to the right (or to the left of it).
static func draw(on: CanvasItem, id: String, at: Vector2, h: float, c: Color, to_left := false) -> void:
	var t := tex(id)
	if t == null:
		return
	var size := Vector2(h * ASPECT, h)
	on.draw_texture_rect(t, Rect2(at - (Vector2(size.x, 0) if to_left else Vector2.ZERO), size), false, c)
