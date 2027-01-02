class_name BridgeBuilder
extends RefCounted
## A village timber bridge as carpenters built them in 1941: round piles driven in pairs, a cap beam on
## each pair, five logs lengthwise, planks nailed across, two tracks of boards for the wheels, and a
## rail of poles. Every piece has its own length, tilt and age. All of it is one mesh per wood.

const TEX := "res://assets/textures/architecture/"
static var _mats := {}


static func build(parent: Node3D, half_w: float, half_l: float, bed: float, seed_: int, broken := false) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var sawn := SurfaceTool.new()
	sawn.begin(Mesh.PRIMITIVE_TRIANGLES)
	var round_ := SurfaceTool.new()
	round_.begin(Mesh.PRIMITIVE_TRIANGLES)
	var len_ := half_l * 2.0
	# Planks across, with gaps and uneven ends.
	var z := -half_l - 0.4
	while z < half_l + 0.4:
		var w := rng.randf_range(0.2, 0.28)
		if not (broken and absf(z) < half_l * 0.3) and rng.randf() > 0.012:
			var worn := rng.randf_range(0.62, 1.05)
			_box(sawn, Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.012, 0.012), rng.randf_range(-0.012, 0.012), rng.randf_range(-0.006, 0.006))),
					Vector3(rng.randf_range(-0.05, 0.05), 0.07 + rng.randf_range(-0.008, 0.008), z + w * 0.5)),
				Vector3(half_w * 2.0 + rng.randf_range(-0.06, 0.24), 0.08, w - rng.randf_range(0.012, 0.035)), Color(worn, worn * 0.97, worn * 0.93), 0, rng)
		z += w
	# Boards for the wheels, butted end to end.
	for sx in [-1.0, 1.0]:
		for k in range(3):
			var at := -half_l - 0.35 - rng.randf() * 1.4
			while at < half_l + 0.35:
				var l := rng.randf_range(2.8, 4.2)
				var a := maxf(at, -half_l - 0.35)
				var e := minf(at + l, half_l + 0.35)
				if e - a > 0.4 and not (broken and absf((a + e) * 0.5) < half_l * 0.35):
					var worn := rng.randf_range(0.72, 1.12)
					_box(sawn, Transform3D(Basis.from_euler(Vector3(0.0, rng.randf_range(-0.006, 0.006), 0.0)), Vector3(sx * half_w * 0.46 + (k - 1) * 0.235, 0.135 + rng.randf_range(-0.004, 0.006), (a + e) * 0.5)),
						Vector3(0.215, 0.05, e - a - 0.02), Color(worn * 1.03, worn, worn * 0.95), 2, rng)
				at += l
	# Kerb logs hold the planks down.
	for sx in [-1.0, 1.0]:
		_log(round_, Vector3(sx * (half_w - 0.14), 0.2, -half_l - 0.3), Vector3(sx * (half_w - 0.14), 0.2, half_l + 0.3), 0.1, 0.085, 0.86, rng)
	# Logs lengthwise under the deck.
	for k in range(5):
		var x := lerpf(-half_w + 0.35, half_w - 0.35, k / 4.0)
		_log(round_, Vector3(x, -0.12, -half_l - 0.7), Vector3(x + rng.randf_range(-0.06, 0.06), -0.12, half_l + 0.7), 0.155, 0.135, rng.randf_range(0.55, 0.75), rng)
	# Pairs of piles, their cap and the cross-braces.
	var rows := maxi(2, roundi(len_ / 4.6))
	for r in range(rows):
		var pz := lerpf(-half_l + 1.6, half_l - 1.6, r / float(maxi(1, rows - 1)))
		_log(round_, Vector3(-half_w - 0.35, -0.4, pz), Vector3(half_w + 0.35, -0.4, pz), 0.15, 0.14, 0.6, rng)
		for sx in [-1.0, 0.0, 1.0]:
			var px: float = sx * (half_w - 0.35)
			_log(round_, Vector3(px + sx * 0.32, bed - 0.8, pz + rng.randf_range(-0.05, 0.05)), Vector3(px, -0.3, pz), 0.18, 0.15, rng.randf_range(0.42, 0.55), rng)
		for sx in [-1.0, 1.0]:
			_log(round_, Vector3(sx * (half_w - 0.2), -1.35, pz + 0.17 * sx), Vector3(-sx * (half_w - 0.4), -0.5, pz + 0.17 * sx), 0.06, 0.05, 0.6, rng)
	# The rail: posts, a hand pole, a knee pole, braces outward.
	var posts := maxi(4, roundi(len_ / 2.2) + 1)
	for sx in [-1.0, 1.0]:
		var x: float = sx * (half_w + 0.02)
		var tops: Array = []
		for i in range(posts):
			var pz := lerpf(-half_l, half_l, i / float(posts - 1)) + rng.randf_range(-0.06, 0.06)
			var lean := Vector3(rng.randf_range(-0.03, 0.03), 0.0, rng.randf_range(-0.03, 0.03))
			var top := Vector3(x, 1.02 + rng.randf_range(-0.03, 0.04), pz) + lean
			_log(round_, Vector3(x, -0.3, pz), top, 0.065, 0.055, rng.randf_range(0.75, 0.95), rng)
			_log(round_, Vector3(x + sx * 0.4, -0.36, pz), Vector3(x, 0.55, pz), 0.04, 0.035, 0.75, rng)
			tops.append(top)
		for i in range(posts - 1):
			if broken and i == posts / 2:
				continue
			for down in [0.05, 0.5]:
				var d := Vector3(0.0, -float(down), 0.0)
				_log(round_, tops[i] + d + Vector3(0.0, 0.0, -0.12), tops[i + 1] + d + Vector3(0.0, 0.0, 0.12), 0.045, 0.04, rng.randf_range(0.8, 1.0), rng)
	# Log cribs hold the bank at both ends; earth ramps up to the deck.
	for sz in [-1.0, 1.0]:
		for k in range(6):
			_log(round_, Vector3(-half_w - 0.7, -0.28 - k * 0.27, sz * (half_l + 0.55 + k * 0.02)), Vector3(half_w + 0.7, -0.28 - k * 0.27, sz * (half_l + 0.55 + k * 0.02)), 0.14, 0.135, rng.randf_range(0.5, 0.68), rng)
		for sx in [-1.0, 1.0]:
			for k in range(6):
				_log(round_, Vector3(sx * (half_w + 0.6), -0.28 - k * 0.27, sz * (half_l + 0.4)), Vector3(sx * (half_w + 1.0), -0.42 - k * 0.27, sz * (half_l + 3.0)), 0.13, 0.12, rng.randf_range(0.5, 0.68), rng)
	for pair in [[sawn, "fence_wood"], [round_, "round"]]:
		var mi := MeshInstance3D.new()
		pair[0].generate_tangents()
		mi.mesh = pair[0].commit()
		mi.material_override = _mat(pair[1])
		parent.add_child(mi)
	# Solid bridge deck + curb rail colliders so bullets/grenades hit the bridge instead of passing into the river!
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	if not broken:
		var dcs := CollisionShape3D.new()
		var dbx := BoxShape3D.new()
		dbx.size = Vector3(half_w * 2.0, 0.24, half_l * 2.0 + 0.8)
		dcs.shape = dbx
		dcs.position = Vector3(0.0, 0.02, 0.0)
		body.add_child(dcs)
	for sx in [-1.0, 1.0]:
		var rcs := CollisionShape3D.new()
		var rbx := BoxShape3D.new()
		rbx.size = Vector3(0.22, 0.95, half_l * 2.0)
		rcs.shape = rbx
		rcs.position = Vector3(sx * (half_w + 0.02), 0.55, 0.0)
		body.add_child(rcs)
	parent.add_child(body)


static func _mat(kind: String) -> StandardMaterial3D:
	if _mats.has(kind):
		return _mats[kind]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(1.08, 1.12, 1.12) if kind == "fence_wood" else Color(1.0, 0.99, 0.94)  # greyed by the weather
	m.albedo_texture = load(TEX + "fence_wood_albedo.png")
	m.normal_enabled = true
	m.normal_texture = load(TEX + "fence_wood_normal.png")
	m.roughness = 0.92
	m.metallic_specular = 0.2
	_mats[kind] = m
	return m


## A board; along: 0 = its length lies on x, 2 = on z. The grain runs that way.
static func _box(st: SurfaceTool, t: Transform3D, s: Vector3, c: Color, along: int, rng: RandomNumberGenerator) -> void:
	var off := Vector2(rng.randf(), rng.randf())
	st.set_color(c)
	for f in [[Vector3.UP, 0, 2], [Vector3.DOWN, 0, 2], [Vector3.RIGHT, 2, 1], [Vector3.LEFT, 2, 1], [Vector3.BACK, 0, 1], [Vector3.FORWARD, 0, 1]]:
		var n: Vector3 = f[0]
		var u := Vector3.ZERO
		u[f[1]] = 1.0
		var v := n.cross(u)
		var h := s * 0.5
		var ps: Array = []
		for q in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			ps.append((n + u * q.x + v * q.y) * h)
		st.set_normal((t.basis * n).normalized())
		for i in [0, 2, 1, 0, 3, 2]:
			var p: Vector3 = ps[i]
			var side: float = p[2 - along] + p.y
			st.set_uv(Vector2(side * 0.9, p[along] * 0.45) + off)
			st.add_vertex(t * p)


static func _log(st: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float, tone: float, rng: RandomNumberGenerator) -> void:
	const N := 9
	var d := b - a
	var l := d.length()
	d /= l
	var u := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := d.cross(u)
	var off := rng.randf()
	st.set_color(Color(tone, tone * 0.97, tone * 0.92))
	for k in range(N):
		var pts: Array = []
		for e in [k, k + 1]:
			var ang: float = TAU * float(e) / N
			var n := u * cos(ang) + v * sin(ang)
			pts.append([n, a + n * r0, b + n * r1, e / float(N)])
		for i in [[0, 1], [1, 2], [1, 1], [0, 1], [0, 2], [1, 2]]:
			var p: Array = pts[i[0]]
			st.set_normal(p[0])
			st.set_uv(Vector2(p[3] * 0.8 + off, (0.0 if i[1] == 1 else l) * 0.5))
			st.add_vertex(p[i[1]])
		for cap in [[a, r0, -d, 1], [b, r1, d, 2]]:
			st.set_normal(cap[2])
			var tri := [cap[0], pts[0][cap[3]], pts[1][cap[3]]]
			if cap[3] == 2:
				tri = [cap[0], pts[1][2], pts[0][2]]
			for q in tri:
				st.set_uv(Vector2(0.5, 0.5) + Vector2((q - cap[0]).dot(u), (q - cap[0]).dot(v)))
				st.add_vertex(q)
