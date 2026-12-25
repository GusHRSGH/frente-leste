extends SceneTree
## Builds many maps on paper (no 3D) and says how good they are. With OUT set, also draws each one:
## godot --headless --path . -s res://tools/map_audit.gd   (env FROM, COUNT, OUT = folder/prefix)

const COL := {"wheat": Color(0.78, 0.66, 0.3), "pasture": Color(0.5, 0.62, 0.32), "fallow_mud": Color(0.45, 0.34, 0.24), "orchard": Color(0.3, 0.5, 0.22)}


func _initialize() -> void:
	var from := int(OS.get_environment("FROM")) if OS.has_environment("FROM") else 1
	var count := int(OS.get_environment("COUNT")) if OS.has_environment("COUNT") else 10
	var out := OS.get_environment("OUT")
	if OS.has_environment("COUNTRY"):  # e.g. {"woods":0.8,"town":0}
		WorldPipeline.country = str_to_var(OS.get_environment("COUNTRY"))
	var bad := 0
	var sum := 0.0
	for s in range(from, from + count):
		var t := Time.get_ticks_msec()
		var m := WorldPipeline.make_showcase(s)
		var v: Dictionary = m["validation"]
		sum += float(v["score"])
		if not v["ok"]:
			bad += 1
		print("seed %d score %s try %d %d ms %s %s %s" % [s, v["score"], v["attempt"], Time.get_ticks_msec() - t, v["errors"], v["warnings"], v["stats"]])
		if out != "":
			_draw_map(m, "%s%d.png" % [out, s])
	print("AUDIT maps=%d bad=%d mean=%.1f" % [count, bad, sum / count])
	quit()


func _draw_map(m: Dictionary, path: String) -> void:
	const PX := 1500
	var k := PX / 1200.0
	var img := Image.create(PX, PX, false, Image.FORMAT_RGB8)
	img.fill(Color(0.56, 0.62, 0.42))
	for pc in m["parcels"]:
		_poly(img, pc["poly"], COL[pc["kind"]] * (0.92 + 0.16 * fposmod(pc["area"] * 0.013, 1.0)), k)
	for w in m["woods"]:
		_poly(img, ParcelGen._oval(w), Color(0.2, 0.33, 0.17), k)
	var hy: HydrologyGen = m["hydrology"]
	for p in Geometry2D.offset_polyline(PackedVector2Array(hy.river_spline), hy.river_half_width):
		_poly(img, p, Color(0.3, 0.45, 0.6), k)
	for h in m["hedges"]:
		_line(img, h[0], h[1], 3.0, Color(0.22, 0.36, 0.16), k)
	for r in m["road_network"].lines:
		for i in range(r["pts"].size() - 1):
			_line(img, r["pts"][i], r["pts"][i + 1], float(r["w"]) + 0.8, Color(0.86, 0.8, 0.66), k)
	for q in m["plots"]:
		_poly(img, q["poly"], {"house": Color(0.62, 0.55, 0.38), "burnt": Color(0.4, 0.33, 0.28), "church": Color(0.75, 0.7, 0.6), "kolkhoz": Color(0.66, 0.5, 0.4)}.get(q["kind"], Color(0.6, 0.7, 0.45)), k)
		for b in q.get("beds", []):
			_poly(img, PackedVector2Array([SettlementGen.on(q, b["x0"], b["y0"]), SettlementGen.on(q, b["x1"], b["y0"]), SettlementGen.on(q, b["x1"], b["y1"]), SettlementGen.on(q, b["x0"], b["y1"])]), Color(0.34, 0.4, 0.2), k)
		for i in range(4):
			_line(img, q["poly"][i], q["poly"][(i + 1) % 4], 0.8, Color(0.25, 0.2, 0.15), k)
	for e in m["plan"]:
		var hs: Vector2 = {"modular_house": Vector2(3.0, 1.9), "modular_barn": Vector2(5.0, 3.0), "modular_church": Vector2(5.0, 6.0)}.get(e["t"], Vector2(2, 2))
		var a := float(e["yaw"]) + PI
		var box := PackedVector2Array()
		for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			box.append(e["c"] + (c * hs).rotated(a))
		_poly(img, box, Color(0.55, 0.12, 0.08), k)
	for p in m["war"]["pits"]:
		_line(img, p[0], p[0] + p[1] * 1.5, 2.0, Color(0.05, 0.05, 0.05), k)
	for p in m["war"]["props"]:
		_line(img, p[1], p[1] + Vector2(1, 0), 2.5, Color(0.5, 0.1, 0.6), k)
	for c in m["war"]["craters"]:
		_line(img, c[0], c[0] + Vector2(0.5, 0), c[1] * 2.0, Color(0.25, 0.2, 0.15), k)
	for f in m["flags"]:
		_line(img, f[1], f[1] + Vector2(0.1, 0), 7.0, Color(0.95, 0.15, 0.1), k)
	img.save_png(path)


func _poly(img: Image, poly: PackedVector2Array, col: Color, k: float) -> void:
	var r := ParcelGen._box(poly)
	for y in range(maxi(0, int((r.position.y + 600.0) * k)), mini(img.get_height() - 1, int((r.end.y + 600.0) * k)) + 1):
		for x in range(maxi(0, int((r.position.x + 600.0) * k)), mini(img.get_width() - 1, int((r.end.x + 600.0) * k)) + 1):
			if Geometry2D.is_point_in_polygon(Vector2(x / k - 600.0, y / k - 600.0), poly):
				img.set_pixel(x, y, col)


func _line(img: Image, a: Vector2, b: Vector2, w: float, col: Color, k: float) -> void:
	var u := (b - a).normalized() * w * 0.5
	if u == Vector2.ZERO:
		return
	var n := u.orthogonal()
	_poly(img, PackedVector2Array([a - u + n, b + u + n, b + u - n, a - u - n]), col, k)
