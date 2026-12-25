class_name FieldKit
extends RefCounted
## What a man carries over his uniform, so that no two of a squad look alike: leaves in the helmet band,
## a rolled shelter quarter, a spade, stick grenades in the belt, ammunition belts round the neck.
## Every piece hangs on a bone of BodyMesh.bone_table(); places are metres on the body at rest, facing -Z.

const LEAVES := 1
const ROLL := 2
const SPADE := 4
const GRENADES := 8
const BELTS := 16  # machine gun belts round the neck; a bag of pans for the DP
const TIN := 32
const DRUM := 64  # a drum magazine in its pouch

const PELVIS := 1
const SPINE := 2
const CHEST := 3
const HEAD := 5
const CLOTH := 0.0
const LEATHER := 2.0
const METAL := 3.0


## Which pieces this man has: what his job needs, and what he picked up on the way.
static func pick(lk: Dictionary, rng: RandomNumberGenerator) -> int:
	var role := String(lk.get("role", ""))
	if role == "crew" or String(lk.get("rank", "")) == "officer":
		return 0
	var soviet: bool = lk.get("soviet", false)
	var weapon := String(lk.get("weapon", ""))
	var helmet := String(lk.get("head", "")).begins_with("helmet")
	var k := 0
	if helmet and rng.randf() < (0.5 if role == "sniper" else 0.26) and role != "medic":
		k |= LEAVES
	if role != "medic" and rng.randf() < (0.4 if not soviet else 0.0):
		k |= ROLL
	if rng.randf() < 0.45:
		k |= SPADE
	if role in ["rifleman", "assistant"] and rng.randf() < 0.3:
		k |= GRENADES
	if role == "assistant" or (role == "mg" and rng.randf() < 0.5):
		k |= BELTS
	if rng.randf() < 0.3:
		k |= TIN
	if soviet and weapon == "smg":
		k |= DRUM
	return k


static func build(mb, kit: int, soviet: bool) -> void:
	var canvas := Color(0.42, 0.39, 0.27) if soviet else Color(0.33, 0.34, 0.27)
	var strap := Color(0.27, 0.17, 0.09) if soviet else Color(0.13, 0.11, 0.1)
	var wood := Color(0.33, 0.24, 0.15)
	if kit & LEAVES:
		_leaves(mb, soviet)
	if kit & ROLL:
		# The shelter quarter, rolled and buckled to the straps between the shoulders and the belt.
		var at := Vector3(0.0, 1.19, 0.125)
		_roll(mb, at, 0.33, 0.05, Color(0.25, 0.25, 0.15), CHEST)
		for sx: float in [-0.095, 0.095]:
			mb.cyl(Transform3D(Basis(Vector3.BACK, PI / 2), at + Vector3(sx, 0.0, 0.0)), 0.056, 0.056, 0.02, 9, strap, LEATHER, CHEST)
	if kit & TIN:
		var at := Vector3(-0.07, 1.0, 0.165) if soviet else Vector3(0.07, 0.965, 0.165)
		mb.box(Transform3D(Basis(), at), Vector3(0.1, 0.12, 0.05), Color(0.24, 0.25, 0.19), METAL, PELVIS)
		mb.box(Transform3D(Basis(), at + Vector3(0.0, 0.02, 0.0)), Vector3(0.106, 0.012, 0.056), Color(0.17, 0.18, 0.14), METAL, PELVIS)
		mb.box(Transform3D(Basis(), at), Vector3(0.018, 0.126, 0.058), strap, LEATHER, PELVIS)
	if kit & SPADE:
		var b := Basis(Vector3.RIGHT, 0.12)
		var at := Vector3(-0.235, 0.9, 0.05)
		mb.box(Transform3D(b, at), Vector3(0.022, 0.19, 0.15), strap if not soviet else canvas, LEATHER if not soviet else CLOTH, PELVIS)
		mb.cyl(Transform3D(b, at + b * Vector3(-0.004, -0.2, 0.0)), 0.013, 0.013, 0.24, 6, wood, LEATHER, PELVIS)
		mb.cyl(Transform3D(b, at + b * Vector3(-0.004, -0.32, 0.0)), 0.02, 0.016, 0.03, 6, wood, LEATHER, PELVIS)
	if kit & GRENADES:
		if soviet:  # a canvas pouch with two of them
			mb.box(Transform3D(Basis(Vector3.UP, -0.5), Vector3(0.17, 0.95, -0.17)), Vector3(0.1, 0.13, 0.05), canvas, CLOTH, PELVIS)
			mb.box(Transform3D(Basis(Vector3.UP, -0.5), Vector3(0.17, 0.99, -0.174)), Vector3(0.106, 0.05, 0.056), canvas.darkened(0.15), CLOTH, PELVIS)
		else:  # handles down behind the belt
			for i in range(2):
				var b := Basis(Vector3.BACK, 0.28 + 0.1 * i) * Basis(Vector3.RIGHT, -0.06)
				var at := Vector3(0.05 + 0.055 * i, 1.13, -0.222)
				mb.cyl(Transform3D(b, at), 0.027, 0.027, 0.075, 8, Color(0.25, 0.28, 0.22), METAL, SPINE)
				mb.cyl(Transform3D(b, at + b * Vector3(0.0, -0.13, 0.0)), 0.011, 0.012, 0.19, 6, wood, LEATHER, SPINE)
	if kit & BELTS:
		if soviet:  # the round bag of DP pans on the hip
			mb.cyl(Transform3D(Basis(Vector3.BACK, PI / 2) * Basis(Vector3.UP, 0.2), Vector3(0.27, 0.9, 0.02)), 0.125, 0.125, 0.07, 14, canvas, CLOTH, PELVIS)
			_band(mb, [Vector3(0.25, 1.02, 0.02), Vector3(0.14, 1.2, -0.2), Vector3(-0.06, 1.38, -0.165), Vector3(-0.12, 1.455, -0.02),
				Vector3(-0.05, 1.36, 0.13), Vector3(0.14, 1.15, 0.17), Vector3(0.25, 1.02, 0.04)], 0.032, canvas.darkened(0.2), CLOTH, 0)
		else:
			_band(mb, [Vector3(-0.1, 1.455, 0.03), Vector3(-0.115, 1.42, -0.12), Vector3(-0.07, 1.28, -0.205), Vector3(0.03, 1.13, -0.225), Vector3(0.09, 1.08, -0.215)], 0.05, Color(0.45, 0.34, 0.15), METAL, 16)
			_band(mb, [Vector3(0.1, 1.455, 0.03), Vector3(0.115, 1.42, -0.12), Vector3(0.08, 1.27, -0.21), Vector3(-0.02, 1.16, -0.232), Vector3(-0.09, 1.12, -0.22)], 0.05, Color(0.42, 0.32, 0.14), METAL, 16)
			_band(mb, [Vector3(-0.1, 1.455, 0.03), Vector3(0.0, 1.43, 0.1), Vector3(0.1, 1.455, 0.03)], 0.05, Color(0.44, 0.33, 0.15), METAL, 9)
	if kit & DRUM:
		mb.cyl(Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(-0.245, 0.97, -0.06)), 0.088, 0.088, 0.075, 12, canvas, CLOTH, PELVIS)
		mb.box(Transform3D(Basis(), Vector3(-0.248, 1.02, -0.06)), Vector3(0.086, 0.09, 0.15), canvas.darkened(0.12), CLOTH, PELVIS)


## Twigs with leaves pushed under a band round the helmet: they break its outline from every side.
static func _leaves(mb, soviet: bool) -> void:
	var cen := Vector3(0.0, 1.655, -0.065)
	var band := Color(0.1, 0.1, 0.09)
	for i in range(16):
		var a := TAU * i / 16.0
		var n := Vector3(sin(a), 0.0, cos(a))
		mb.box(Transform3D(Basis(Vector3.UP, a), cen + Vector3(n.x * 0.112, 0.0, n.z * 0.137)), Vector3(0.05, 0.014, 0.006), band, CLOTH, HEAD)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5 if soviet else 9
	for i in range(46):
		var a := rng.randf() * TAU
		var up := rng.randf_range(-0.01, 0.075)
		var k := sqrt(maxf(0.05, 1.0 - pow(up / 0.115, 2.0)))
		var out := Vector3(sin(a), 0.0, cos(a))
		var at := cen + Vector3(out.x * 0.114 * k, up, out.z * 0.139 * k)
		var tip := (out * rng.randf_range(0.5, 1.1) + Vector3.UP * rng.randf_range(0.1, 1.0) + Vector3(rng.randf_range(-0.6, 0.6), 0.0, rng.randf_range(-0.6, 0.6))).normalized()
		var side := tip.cross(out).normalized()
		if side.length_squared() < 0.1:
			side = tip.cross(Vector3.UP).normalized()
		var l := rng.randf_range(0.045, 0.085)
		var w := l * rng.randf_range(0.28, 0.4)
		var g := rng.randf_range(0.75, 1.25)
		var col := Color(0.27 * g, 0.34 * g, 0.13 * g) if rng.randf() < 0.8 else Color(0.42 * g, 0.36 * g, 0.18 * g)
		var nn := side.cross(tip).normalized()
		if nn.dot(out + Vector3.UP) < 0.0:
			nn = -nn
		for flip in [1.0, -1.0]:  # seen from both sides
			var v0: int = mb.vert(at, nn * flip, col.darkened(0.25), CLOTH, HEAD)
			var v1: int = mb.vert(at + tip * l * 0.5 + side * w, nn * flip, col, CLOTH, HEAD)
			var v2: int = mb.vert(at + tip * l, nn * flip, col.lightened(0.1), CLOTH, HEAD)
			var v3: int = mb.vert(at + tip * l * 0.5 - side * w, nn * flip, col, CLOTH, HEAD)
			if flip > 0.0:
				mb.quad(v0, v1, v2, v3)
			else:
				mb.quad(v3, v2, v1, v0)


static func _roll(mb, at: Vector3, length: float, r: float, col: Color, bone: int) -> void:
	var b := Basis(Vector3.BACK, PI / 2)
	mb.cyl(Transform3D(b, at), r, r, length, 10, col, CLOTH, bone)
	for s: float in [-1.0, 1.0]:  # the spiral of the cloth at each end
		mb.cyl(Transform3D(b, at + Vector3(s * length * 0.5, 0.0, 0.0)), r * 0.72, r * 0.72, 0.012, 8, col.darkened(0.3), CLOTH, bone)


## A flat strap along a path; with `teeth` it is a cartridge belt, one box for each few rounds.
static func _band(mb, path: Array, w: float, col: Color, id: float, teeth: int) -> void:
	var cv := Curve3D.new()
	for i in range(path.size()):
		var a: Vector3 = path[maxi(i - 1, 0)]
		var b: Vector3 = path[mini(i + 1, path.size() - 1)]
		cv.add_point(path[i], (a - b) / 6.0, (b - a) / 6.0)
	var l := cv.get_baked_length()
	var n := teeth if teeth > 0 else 14
	for i in range(n):
		var p := cv.sample_baked(l * (i + 0.5) / n)
		var d := (cv.sample_baked(minf(l * (i + 1.0) / n, l)) - cv.sample_baked(l * i / n)).normalized()
		var out := Vector3(p.x, 0.0, p.z + 0.03).normalized()
		if p.y > 1.42:
			out = Vector3.UP
		var side := d.cross(out).normalized()
		out = side.cross(d).normalized()
		var bone := CHEST if p.y > 1.2 else SPINE
		if teeth > 0:
			mb.box(Transform3D(Basis(side, d, side.cross(d)), p), Vector3(w, l / n * 0.62, 0.013), col if i % 2 == 0 else col.darkened(0.18), id, bone)
			mb.box(Transform3D(Basis(side, d, side.cross(d)), p + side * w * 0.42), Vector3(w * 0.28, l / n * 0.4, 0.011), Color(0.45, 0.27, 0.16), id, bone)
		else:
			mb.box(Transform3D(Basis(side, d, side.cross(d)), p), Vector3(w, l / n * 1.08, 0.008), col, id, bone)
