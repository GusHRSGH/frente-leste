extends RefCounted
## Sleeves rolled up to the elbow. The body's own sleeve is cut off, a cuff of its own cloth is wound round the
## end of it, and a bare arm grows out of the drawn hand. data/bare_arms.json: tools/sleeve_cloth.py.
const BodyMesh = preload("res://scripts/units/body_mesh.gd")

# Kinds of sleeve: 0 = buttoned at the wrist, 1 = turned up below the elbow, 2 = rolled above it.
const CUT := [0.0, 1.062, 1.192]  # where the sleeve ends, in metres up the resting man
const DEEP := [0.0, 0.046, 0.054]  # how broad the roll is
const ELBOW := 1.135
const AXIS := 0.185
const TURN := 28  # steps round the arm

static var _data := {}
static var _bodies := {}
static var _arms := {}


static func data(id: String) -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/bare_arms.json"))
	return _data.get(id, {})


## His face's tone over that of the drawn hands.
static func skin(id: String) -> Color:
	var s: Array = data(id).get("skin", [1.0, 1.0, 1.0])
	return Color(s[0], s[1], s[2])


## Every rolled sleeve of one army made at once, while the battle is still loading: the first man of a
## kind would otherwise cost a tenth of a second in the middle of the fight.
static func warm(side: String) -> void:
	for id in BodyMesh.EYES:
		if String(id).begins_with(side) and not "_officer" in id:
			for kind in [1, 2]:
				body(BodyMesh.handless(id), id, kind, false)
				body(BodyMesh.hq_body_lod1(id), id + "_lod1", kind, true)
	for kind in [1, 2]:
		arms(kind)


## The body with its sleeves rolled. `key` is the name of the pictures (body, or body + "_lod1").
static func body(from: ArrayMesh, key: String, kind: int, far: bool) -> ArrayMesh:
	var name := "%s:%d" % [key, kind]
	if _bodies.has(name):
		return _bodies[name]
	if from == null or data(key).is_empty():
		return from
	var arr := from.surface_get_arrays(0)
	var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var col: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var tri: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var per := bones.size() / pos.size()
	var cut: float = CUT[kind]
	var keep := PackedInt32Array()
	var low := {}
	var ring := [PackedVector3Array(), PackedVector3Array()]
	for i in range(0, tri.size(), 3):
		var a := tri[i]
		var b := tri[i + 1]
		var c := tri[i + 2]
		var under := int(pos[a].y < cut) + int(pos[b].y < cut) + int(pos[c].y < cut)
		if under == 0 or col[a].a + col[b].a + col[c].a < 1.5 or absf(pos[a].x) < 0.10:
			keep.append_array([a, b, c])
			continue
		if under == 3:
			if far and uv[a].x < 0.0395 and uv[a].y < 0.0375:
				keep.append_array([a, b, c])  # the simple hands stay on the men in the distance
			continue
		keep.append_array([a, b, c])
		var side := 0 if pos[a].x < 0.0 else 1
		for e in [[a, b], [b, c], [c, a]]:
			var p := pos[e[0]]
			var q := pos[e[1]]
			if (p.y < cut) != (q.y < cut):
				ring[side].append(p.lerp(q, (cut - p.y) / (q.y - p.y)))
		for v in [a, b, c]:
			if pos[v].y < cut:
				low[v] = side
	# How far the sleeve stands off the arm all round, smoothed.
	var wide := [PackedFloat32Array(), PackedFloat32Array()]
	for side in range(2):
		wide[side] = _round(ring[side], -AXIS if side == 0 else AXIS)
	for v: int in low:
		var side: int = low[v]
		var ax := -AXIS if side == 0 else AXIS
		var t := atan2(pos[v].z, pos[v].x - ax)
		var r := _at(wide[side], t) - 0.003
		pos[v] = Vector3(ax + cos(t) * r, cut, sin(t) * r)
	var add := {"p": PackedVector3Array(), "uv": PackedVector2Array(), "b": PackedInt32Array(), "w": PackedFloat32Array(), "t": PackedInt32Array()}
	var cloth: Array = data(key)["cloth"]
	for side in range(2):
		_cuff(add, side, kind, wide[side], cloth, pos.size(), 12 if far else TURN)
		if far:
			_far_arm(add, side, cut + 0.01, pos.size())
	_join(arr, pos, keep, add, per)
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, from.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
	out.surface_set_material(0, from.surface_get_material(0))
	_bodies[name] = out
	return out


static func _round(pts: PackedVector3Array, ax: float) -> PackedFloat32Array:
	var r := PackedFloat32Array()
	r.resize(TURN)
	for p in pts:
		var k := int(floorf(fposmod(atan2(p.z, p.x - ax), TAU) / TAU * TURN)) % TURN
		r[k] = maxf(r[k], Vector2(p.x - ax, p.z).length())
	for go in range(TURN):  # fill what no edge crossed
		for k in range(TURN):
			if r[k] <= 0.0:
				r[k] = maxf(r[(k + 1) % TURN], r[(k + TURN - 1) % TURN])
	for go in range(4):
		var was := r.duplicate()
		for k in range(TURN):
			r[k] = clampf((was[(k + TURN - 1) % TURN] + was[k] * 2.0 + was[(k + 1) % TURN]) * 0.25, 0.045, 0.072)
	return r


static func _at(r: PackedFloat32Array, t: float) -> float:
	var f := fposmod(t, TAU) / TAU * TURN - 0.5
	var k := int(floorf(f))
	return lerpf(r[posmod(k, TURN)], r[posmod(k + 1, TURN)], f - k)


## A back-and-forth walk over the patch of plain cloth, so that no seam of the picture shows.
static func _fold(x: float, r: float) -> float:
	return absf(fposmod(x + r, r * 4.0) - r * 2.0) - r


# The cuff from the sleeve down, over the edge and up inside: metres out from the sleeve, share of its breadth.
const ROLL := [[-0.002, -0.06], [0.0035, 0.0], [0.0068, 0.07], [0.0074, 0.20], [0.0048, 0.30], [0.0080, 0.40], [0.0088, 0.55], [0.0056, 0.66], [0.0082, 0.76],
	[0.0078, 0.90], [0.0040, 0.985], [-0.001, 1.0], [-0.0045, 0.93], [-0.006, 0.5], [-0.006, 0.0]]


static func _cuff(add: Dictionary, side: int, kind: int, wide: PackedFloat32Array, cloth: Array, first: int, turn: int) -> void:
	var ax := -AXIS if side == 0 else AXIS
	var from: int = first + add["p"].size()
	var fa: int = (BodyMesh.HA_L if side == 0 else BodyMesh.HA_R) - 1
	var n := ROLL.size()
	for i in range(turn + 1):
		var t := TAU * i / turn
		var tilt := 0.004 * sin(t + side * 2.0) + 0.0022 * sin(t * 3.0 + kind)
		for j in range(n):
			var down: float = ROLL[j][1]
			# Rolled cloth sits closer to the arm than the loose sleeve above it.
			var r := lerpf(_at(wide, t), 0.0495, 0.55 * clampf(down, 0.0, 1.0)) + float(ROLL[j][0]) + 0.0012 * sin(t * 5.0 + j * 1.7)
			var y: float = CUT[kind] + 0.012 + tilt * (1.0 - 0.4 * down) - down * float(DEEP[kind])
			add["p"].append(Vector3(ax + cos(t) * r, y, sin(t) * r))
			add["uv"].append(Vector2(cloth[0] + _fold(t * 0.05 * cloth[3], cloth[2]), cloth[1] + _fold((down + j * 0.02) * DEEP[kind] * cloth[3], cloth[2])))
			add["b"].append_array([fa - 1, fa])
			var on := 1.0 if kind == 2 else 0.0
			add["w"].append_array([on, 1.0 - on])
	for i in range(turn):
		for j in range(n - 1):
			var a := from + i * n + j
			add["t"].append_array([a, a + 1, a + n, a + 1, a + n + 1, a + n])


## How thick the bare arm is at a height: out to the side, front to back.
static func _girth(y: float) -> Vector2:
	const K := [[0.90, 0.0215, 0.0285], [0.9643, 0.0217, 0.0290], [1.00, 0.0262, 0.0325], [1.045, 0.0338, 0.0385], [1.085, 0.0378, 0.0412], [1.115, 0.0372, 0.0402],
		[1.14, 0.0358, 0.0392], [1.17, 0.0372, 0.0402], [1.24, 0.0392, 0.0432]]
	for k in range(1, K.size()):
		if y <= K[k][0]:
			var f := smoothstep(0.0, 1.0, (y - K[k - 1][0]) / (K[k][0] - K[k - 1][0]))
			return Vector2(lerpf(K[k - 1][1], K[k][1], f), lerpf(K[k - 1][2], K[k][2], f))
	return Vector2(0.0392, 0.0432)


static func _limb(t: float, y: float, sx: float) -> Vector3:
	var g := _girth(y)
	var c := cos(t)
	var s := sin(t)
	var r := 1.0 / sqrt(c * c / (g.x * g.x) + s * s / (g.y * g.y))
	r += 0.0045 * exp(-pow((y - ELBOW) / 0.016, 2.0)) * pow(maxf(s, 0.0), 6.0)  # the point of the elbow
	r += 0.0035 * exp(-pow((y - 1.085) / 0.035, 2.0)) * pow(maxf(c * sx * 0.6 - s * 0.8, 0.0), 2.0)  # the muscle over the thumb
	r -= 0.0016 * exp(-pow((y - 1.03) / 0.05, 2.0)) * pow(maxf(-c * sx, 0.0), 4.0)  # hollow between the sinews
	return Vector3(sx * AXIS + c * r, y, s * r)


static func _bend(y: float) -> float:
	return smoothstep(ELBOW - 0.035, ELBOW + 0.035, y)


static func _far_arm(add: Dictionary, side: int, top: float, first: int) -> void:
	var sx := -1.0 if side == 0 else 1.0
	var fa: int = (BodyMesh.HA_L if side == 0 else BodyMesh.HA_R) - 1
	var from: int = first + add["p"].size()
	for i in range(9):
		for j in range(6):
			var y := lerpf(0.878, top, j / 5.0)
			add["p"].append(_limb(TAU * i / 8.0, y, sx))
			add["uv"].append(Vector2(0.015, 0.015))
			add["b"].append_array([fa - 1, fa])
			add["w"].append_array([_bend(y), 1.0 - _bend(y)])
	for i in range(8):
		for j in range(5):
			var a := from + i * 6 + j
			add["t"].append_array([a, a + 6, a + 1, a + 1, a + 6, a + 7])


static func _normals(p: PackedVector3Array, t: PackedInt32Array, first: int) -> PackedVector3Array:
	var sum := {}
	for i in range(0, t.size(), 3):
		var a := p[t[i] - first]
		var b := p[t[i + 1] - first]
		var c := p[t[i + 2] - first]
		var n := (c - a).cross(b - a)
		for v: Vector3 in [a, b, c]:
			var k := v.snapped(Vector3.ONE * 0.00002)
			sum[k] = (sum.get(k, Vector3.ZERO) as Vector3) + n
	var out := PackedVector3Array()
	for v in p:
		out.append((sum.get(v.snapped(Vector3.ONE * 0.00002), Vector3.UP) as Vector3).normalized())
	return out


static func _join(arr: Array, pos: PackedVector3Array, keep: PackedInt32Array, add: Dictionary, per: int) -> void:
	var p: PackedVector3Array = add["p"]
	var first := pos.size()
	var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	nrm.append_array(_normals(p, add["t"], first))
	arr[Mesh.ARRAY_NORMAL] = nrm
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var col: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var pic: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2]
	var tan: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT]
	for i in range(p.size()):
		for k in range(per):
			bones.append(add["b"][i * 2 + k] if k < 2 else 0)
			w.append(add["w"][i * 2 + k] if k < 2 else 0.0)
		col.append(Color(p[i].x * 0.5 + 0.5, p[i].y * 0.5, p[i].z + 0.5, 1.0))
		pic.append(Vector2(p[i].x, p[i].y))
		var n := nrm[first + i]
		var t := n.cross(Vector3.UP)
		t = t.normalized() if t.length() > 0.05 else Vector3.RIGHT
		tan.append_array([t.x, t.y, t.z, 1.0])
	pos.append_array(p)
	keep.append_array(add["t"])
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	uv.append_array(add["uv"])
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = pic
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = w
	arr[Mesh.ARRAY_TANGENT] = tan
	arr[Mesh.ARRAY_INDEX] = keep


## The drawn hands with the arm that belongs to them, up into the rolled sleeve. The arm starts on the very ring of
## points the hand ends with; hands.gdshader paints it (UV.x below zero; UV2 = the angle and the height).
static func arms(kind: int) -> ArrayMesh:
	if _arms.has(kind):
		return _arms[kind]
	var top: float = CUT[kind] + 0.012
	var hand: ArrayMesh = load("res://assets/models/soldiers/hands.res")
	var arr := hand.surface_get_arrays(0)
	var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var tri: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var uv2 := PackedVector2Array()
	uv2.resize(pos.size())
	for side in range(2):
		var sx := -1.0 if side == 0 else 1.0
		var fa: int = (BodyMesh.HA_L if side == 0 else BodyMesh.HA_R) - 1
		var rim := {}
		for i in range(pos.size()):
			if pos[i].x * sx > 0.0 and pos[i].y > 0.9640:
				rim[fposmod(atan2(pos[i].z, pos[i].x - sx * AXIS), TAU)] = i
		var turns := rim.keys()
		turns.sort()
		var ring := []
		for t: float in turns:
			if ring.is_empty() or t - float(ring[-1]) > 0.02:
				ring.append(t)
		var from := pos.size()
		var n := ring.size()
		const ROWS := 22
		for i in range(n + 1):
			var t: float = ring[i % n] + (TAU if i == n else 0.0)
			var at := pos[rim[ring[i % n]]]
			var n0 := nrm[rim[ring[i % n]]]
			for j in range(ROWS):
				var y := lerpf(at.y, top, j / (ROWS - 1.0))
				var p := _limb(t, y, sx)
				var near := 1.0 - smoothstep(0.0, 0.035, y - at.y)
				p = p.lerp(Vector3(at.x, y, at.z), near)
				var side_n := _limb(t + 0.04, y, sx) - _limb(t - 0.04, y, sx)
				var up_n := _limb(t, y + 0.004, sx) - _limb(t, y - 0.004, sx)
				var out_n := up_n.cross(side_n).normalized()
				if out_n.dot(Vector3(cos(t), 0.0, sin(t))) < 0.0:
					out_n = -out_n
				pos.append(p)
				nrm.append(out_n.slerp(n0.normalized(), near).normalized())
				uv.append(Vector2(-1.0 if sx < 0.0 else -2.0, 0.0))
				uv2.append(Vector2(t if sx > 0.0 else PI - t, y))
				bones.append_array([fa - 1, fa, 0, 0])
				w.append_array([_bend(y), 1.0 - _bend(y), 0.0, 0.0])
		for i in range(n):
			for j in range(ROWS - 1):
				var a := from + i * ROWS + j
				tri.append_array([a, a + ROWS, a + 1, a + 1, a + ROWS, a + ROWS + 1])
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = w
	arr[Mesh.ARRAY_INDEX] = tri
	arr[Mesh.ARRAY_TANGENT] = null
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_arms[kind] = out
	return out
