class_name CampaignCountry
extends RefCounted
## The country the grand campaign is fought over: how high it lies, its towns, rivers, roads and provinces.
## Everything is written by tools/campaign_relief.py, over the same square as the rules (front_model.gd):
## one unit of the map is one metre of the 3D world, and 1.38 kilometres of Russia.

const LO := -20.0
const SPAN := 1210.0
const PX := 2048  # of the heights

static var towns: Array = []  # {name, p, size 1-4, city: its number in the rules or -1}
static var rivers: Array = []
static var roads: Array = []
static var provinces: Array = []  # {name, p, city, size, area, next, wood, marsh, high}, numbered from 1 on the map
static var cells := PackedInt32Array()  # whose province each square of the rules is
static var relief: ImageTexture  # in metres of the 3D world, water below nothing
static var _h := PackedFloat32Array()
static var _ids: Image


static func load_all() -> void:
	if not towns.is_empty():
		return
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/campaign_country.json"))
	for t in d.towns:
		towns.append({"name": str(t.name), "p": Vector2(t.p[0], t.p[1]), "size": int(t.size), "city": int(t.city)})
	for r in d.rivers:
		rivers.append({"p": _line(r.p), "w": PackedFloat32Array(r.w)})
	for r in d.roads:
		roads.append({"p": _line(r.p), "main": bool(r.main)})
	for p in d.provinces:
		provinces.append({"name": str(p.name), "p": Vector2(p.p[0], p.p[1]), "city": int(p.city), "size": int(p.size), "area": float(p.area), "next": PackedInt32Array(p.next),
			"wood": float(p.wood), "marsh": float(p.marsh), "high": float(p.high)})
	cells = PackedInt32Array(d.cells)
	var im := Image.create_from_data(PX, PX, false, Image.FORMAT_RH, FileAccess.get_file_as_bytes("res://data/campaign_relief.bin").decompress(PX * PX * 2, FileAccess.COMPRESSION_DEFLATE))
	im.convert(Image.FORMAT_RF)
	_h = im.get_data().to_float32_array()
	relief = ImageTexture.create_from_image(im)
	_ids = (load("res://assets/campaign/provinces.png") as Texture2D).get_image()
	if _ids.is_compressed():
		_ids.decompress()


static func _line(a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in a:
		out.append(Vector2(q[0], q[1]))
	return out


static func height(p: Vector2) -> float:
	var q := ((p - Vector2(LO, LO)) / SPAN * PX - Vector2(0.5, 0.5)).clamp(Vector2.ZERO, Vector2(PX - 1.001, PX - 1.001))
	var x := int(q.x)
	var y := int(q.y)
	var fx := q.x - x
	var fy := q.y - y
	var i := y * PX + x
	var j := i + (PX if y < PX - 1 else 0)
	var e := 1 if x < PX - 1 else 0
	return lerpf(lerpf(_h[i], _h[i + e], fx), lerpf(_h[j], _h[j + e], fx), fy)


## The same, never under the water.
static func ground(p: Vector2) -> float:
	return maxf(height(p), 0.0)


static func at(p: Vector2, up := 0.0) -> Vector3:
	return Vector3(p.x, ground(p) + up, p.y)


## The province under a place, 0 if nobody fights there.
static func province(p: Vector2) -> int:
	var q := (p - Vector2(LO, LO)) / SPAN
	if q.x < 0.0 or q.y < 0.0 or q.x >= 1.0 or q.y >= 1.0:
		return 0
	var c := _ids.get_pixelv(Vector2i(q * Vector2(_ids.get_size())))
	return roundi(c.r * 255.0) + roundi(c.g * 255.0) * 256


## Who holds each province: whoever stands in it alone, else whoever holds most of its ground.
static func owners(m) -> PackedByteArray:
	var n := provinces.size() + 1
	var us := PackedInt32Array()
	us.resize(n)
	for c in cells.size():
		if not m.sea(c):
			us[cells[c]] += 1 if m.land[c] == 1 else -1
	var stands := PackedInt32Array()
	stands.resize(n)
	for u in m.units:
		if u.men > 0:
			stands[cells[m.cell(u.p)]] |= 1 << int(u.team)
	var out := PackedByteArray()
	out.resize(n)
	for k in n:
		if stands[k] == 1 or stands[k] == 2:
			out[k] = stands[k] - 1
		elif us[k] != 0:
			out[k] = 1 if us[k] > 0 else 0
		else:  # a sliver without a square of its own
			out[k] = _nearest(m, provinces[k - 1].p) if k > 0 else 0
	return out


## The holder of the dry square closest to a place.
static func _nearest(m, p: Vector2) -> int:
	var best := INF
	var who := 0
	for y in range(-3, 4):
		for x in range(-3, 4):
			var c: int = m.cell(p + Vector2(x, y) * 10.0)
			var d: float = m.mid(c).distance_to(p)
			if not m.sea(c) and d < best:
				best = d
				who = m.land[c]
	return who
