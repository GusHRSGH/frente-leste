class_name GroundPlan
extends RefCounted
## The fine drawing of the ground on a generated map, at about half a metre a pixel: the heights and
## colours of the terrain are too coarse (2 m) for a cart track or a bed of potatoes.
## R: roads, 0.5 at the edge of the carriageway, more towards the middle (4 m of ground from 0 to 1).
## G: earth trodden bare in farmyards, at gates and round barns. B: dug garden beds.
## A: direction of the rows in the beds (heading / PI).

const PX := 2048

var tex: ImageTexture
var img: Image
var _d := PackedByteArray()
var _half := 600.0
var _k := 1.0  # pixels a metre


## Trodden, dug or driven over here? 0 to 1.
func worn_at(x: float, z: float) -> float:
	var c := img.get_pixel(clampi(int((x + _half) * _k), 0, PX - 1), clampi(int((z + _half) * _k), 0, PX - 1))
	return maxf(maxf(c.g, c.b), smoothstep(0.3, 0.5, c.r))


func build(layout: Dictionary, half: float) -> void:
	_half = half
	_k = PX / (half * 2.0)
	_d.resize(PX * PX * 4)
	var rnet: RoadNetwork = layout["road_network"]
	for sg in rnet.segments:
		_road(sg["a"], sg["b"], float(sg["w"]) * 0.5)
	for q in layout.get("plots", []):
		_plot(q)
	img = Image.create_from_data(PX, PX, false, Image.FORMAT_RGBA8, _d)
	tex = ImageTexture.create_from_image(img)
	_d = PackedByteArray()


func _span(a: float, b: float) -> Vector2i:
	return Vector2i(maxi(0, floori((a + _half) * _k)), mini(PX - 1, ceili((b + _half) * _k)))


func _road(a: Vector2, b: Vector2, hw: float) -> void:
	var g := hw + 2.0
	var xs := _span(minf(a.x, b.x) - g, maxf(a.x, b.x) + g)
	var zs := _span(minf(a.y, b.y) - g, maxf(a.y, b.y) + g)
	var ab := b - a
	var l2 := maxf(ab.length_squared(), 0.001)
	var m := 1.0 / _k
	for iz in range(zs.x, zs.y + 1):
		for ix in range(xs.x, xs.y + 1):
			var p := Vector2((ix + 0.5) * m - _half, (iz + 0.5) * m - _half)
			var d := p.distance_to(a + ab * clampf((p - a).dot(ab) / l2, 0.0, 1.0))
			if d < g:
				var i := (iz * PX + ix) * 4
				_d[i] = maxi(_d[i], int(clampf(0.5 + (hw - d) * 0.25, 0.0, 1.0) * 255.0))


## An oval of bare earth, softening outwards.
func _bare(c: Vector2, u: Vector2, rx: float, rz: float, power: float) -> void:
	var g := maxf(rx, rz)
	var xs := _span(c.x - g, c.x + g)
	var zs := _span(c.y - g, c.y + g)
	var m := 1.0 / _k
	for iz in range(zs.x, zs.y + 1):
		for ix in range(xs.x, xs.y + 1):
			var p := Vector2((ix + 0.5) * m - _half, (iz + 0.5) * m - _half) - c
			var q := Vector2(p.dot(u) / rx, p.dot(u.orthogonal()) / rz)
			var v := clampf((1.0 - pow(pow(absf(q.x), 3.0) + pow(absf(q.y), 3.0), 0.3333)) * 2.6, 0.0, 1.0) * power
			var i := (iz * PX + ix) * 4 + 1
			_d[i] = maxi(_d[i], int(v * 255.0))


func _bed(q: Dictionary, x0: float, x1: float, y0: float, y1: float, power: float) -> void:
	var c := SettlementGen.on(q, (x0 + x1) * 0.5, (y0 + y1) * 0.5)
	var u: Vector2 = q["u"]
	var n: Vector2 = q["n"]
	var hx := (x1 - x0) * 0.5
	var hy := (y1 - y0) * 0.5
	var g := hx + hy
	var xs := _span(c.x - g, c.x + g)
	var zs := _span(c.y - g, c.y + g)
	var m := 1.0 / _k
	var a := int(fposmod(u.angle(), PI) / PI * 255.0)
	for iz in range(zs.x, zs.y + 1):
		for ix in range(xs.x, xs.y + 1):
			var p := Vector2((ix + 0.5) * m - _half, (iz + 0.5) * m - _half) - c
			var e := minf(hx - absf(p.dot(u)), hy - absf(p.dot(n)))
			if e <= 0.0:
				continue
			var i := (iz * PX + ix) * 4
			_d[i + 2] = int(clampf(e * 1.6, 0.0, 1.0) * power * 255.0)
			_d[i + 3] = a


func _plot(q: Dictionary) -> void:
	var u: Vector2 = q["u"]
	match str(q["kind"]):
		"church":
			_bare(SettlementGen.on(q, 0.0, SettlementGen.GREEN * 0.4), u, 13.0, 6.5, 0.75)
			_bare(SettlementGen.on(q, 0.0, SettlementGen.GREEN + 4.0), u, 3.0, 7.0, 0.9)
		"green":
			_bare(SettlementGen.on(q, 0.0, 5.0), u, 10.0, 6.0, 0.7)
		"kolkhoz":
			_bare(SettlementGen.on(q, 0.0, 15.0), u, 27.0, 17.0, 1.0)
		_:
			var gate: float = q["gate"]
			var yard: float = q["yard"]
			_bare(SettlementGen.on(q, gate, 0.0), u, 2.6, 5.0, 1.0)
			# The yard is worn out to the fences, thinner behind the house and in the corners.
			_bare(SettlementGen.on(q, gate * 0.5, yard * 0.5), u, float(q["w"]) * 0.4, yard * 0.6, 0.9)
			_bare(SettlementGen.on(q, 0.0, yard * 0.72), u, float(q["w"]) * 0.47, yard * 0.36, 0.62)
			var sh: Vector2 = q["shed"][0]
			_bare(SettlementGen.on(q, sh.x, sh.y), u, 4.2, 4.0, 0.85)
			var h: Vector2 = q["house"]
			_bare(SettlementGen.on(q, h.x, h.y), u, 5.0, 4.6, 0.62)
			# The path down the middle of the garden to the fields.
			for i in range(8):
				_bare(SettlementGen.on(q, gate * 0.25, lerpf(yard, float(q["d"]), i / 7.0)), u, 0.9, 2.6, 0.75)
			for b in q["beds"]:
				_bed(q, b["x0"], gate * 0.25 - 0.45, b["y0"], b["y1"], 1.0)
				_bed(q, gate * 0.25 + 0.45, b["x1"], b["y0"], b["y1"], 1.0)
