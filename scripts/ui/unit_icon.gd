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
	var candidates := [PORTRAIT_DIR + key + ".png"]
	var bt := _base_tank_id(key)
	if bt != key:
		candidates.append(PORTRAIT_DIR + bt + ".png")
	for p in candidates:
		if ResourceLoader.exists(p):
			var t := load(p) as Texture2D
			_portrait_cache[key] = t
			return t
	_portrait_cache[key] = null
	return null


static func portrait_for_tank(tank) -> Texture2D:
	var t := portrait(str(tank.kind))
	if t == null:
		t = portrait(str(tank.def.get("model", "")))
	return t


static func for_tank(tank) -> String:
	return str(tank.kind) if tex(str(tank.kind)) != null else str(tank.def.get("model", ""))


## What a squad is, from what its men carry.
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


## Dark 2D shadowed portrait representing the squad: de_rifle, su_medic, de_sniper...
static func face_for(men: Array, team: int) -> Texture2D:
	var id := for_men(men, team)
	var pid := (("de_" if team == 0 else "su_") + "medic") if id == "medic" else id
	var p := portrait(pid)
	if p != null:
		return p
	return tex("face_" + pid)


## Drawn into the height given, from `at` to the right (or to the left of it).
static func draw(on: CanvasItem, id: String, at: Vector2, h: float, c: Color, to_left := false) -> void:
	var t := tex(id)
	if t == null:
		return
	var size := Vector2(h * ASPECT, h)
	on.draw_texture_rect(t, Rect2(at - (Vector2(size.x, 0) if to_left else Vector2.ZERO), size), false, c)
