class_name UnitIcon
## The small white silhouettes that stand for squads and tanks on the battle screen, taken from the models
## the game fields (tools/unit_icons.gd, then tools/unit_icons.py), and the portraits of the squad cards
## (tools/unit_faces.gd).

const DIR := "res://assets/ui/unit_icons/"
const ASPECT := 2.6

static var _cache := {}


static func tex(id: String) -> Texture2D:
	if not _cache.has(id):
		var p := DIR + id + ".png"
		_cache[id] = load(p) if ResourceLoader.exists(p) else null
	return _cache[id]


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


## The man who stands for the squad: face_de_rifle, face_su_medic...
static func face_for(men: Array, team: int) -> Texture2D:
	var id := for_men(men, team)
	return tex("face_" + (("de_" if team == 0 else "su_") + "medic" if id == "medic" else id))


## Drawn into the height given, from `at` to the right (or to the left of it).
static func draw(on: CanvasItem, id: String, at: Vector2, h: float, c: Color, to_left := false) -> void:
	var t := tex(id)
	if t == null:
		return
	var size := Vector2(h * ASPECT, h)
	on.draw_texture_rect(t, Rect2(at - (Vector2(size.x, 0) if to_left else Vector2.ZERO), size), false, c)
