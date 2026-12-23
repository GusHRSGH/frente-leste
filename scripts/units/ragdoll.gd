extends RefCounted
## A light ragdoll by Verlet integration: one particle per joint. Bones have a fixed length;
## the waist, neck and joints have a range they can move in, limbs do not pass through the
## trunk, and flesh resists: a dead body folds under its own weight, it does not flail.
## Collides with the ground, and with walls and props through `block`.
## Once the body has stopped moving it freezes, and then it costs nothing.

const PELVIS := 0
const CHEST := 1
const HEAD := 2
const SH_L := 3
const EL_L := 4
const HA_L := 5
const SH_R := 6
const EL_R := 7
const HA_R := 8
const HIP_L := 9
const KN_L := 10
const FT_L := 11
const HIP_R := 12
const KN_R := 13
const FT_R := 14
const N := 15
# For a man of full size; everything is multiplied by `size`.
const RADIUS := [0.115, 0.125, 0.1, 0.075, 0.05, 0.035, 0.075, 0.05, 0.035, 0.085, 0.06, 0.05, 0.085, 0.06, 0.05]
const MASS := [3.5, 3.5, 1.3, 1.2, 0.7, 0.4, 1.2, 0.7, 0.4, 2.0, 1.1, 0.6, 2.0, 1.1, 0.6]
const BONES := [[CHEST, HEAD], [SH_L, EL_L], [EL_L, HA_L], [SH_R, EL_R], [EL_R, HA_R], [HIP_L, KN_L], [KN_L, FT_L], [HIP_R, KN_R], [KN_R, FT_R], [PELVIS, CHEST]]
# [a, b, least, most]: how close and how far apart two joints get, as a share of the distance standing.
const REACH := [
	[SH_L, HIP_L, 0.70, 1.05], [SH_R, HIP_R, 0.70, 1.05], [SH_L, HIP_R, 0.76, 1.05], [SH_R, HIP_L, 0.76, 1.05],
	[SH_L, HEAD, 0.82, 1.16], [SH_R, HEAD, 0.82, 1.16], [HEAD, PELVIS, 0.80, 1.02],
	[HIP_L, FT_L, 0.45, 1.0], [HIP_R, FT_R, 0.45, 1.0], [SH_L, HA_L, 0.36, 1.0], [SH_R, HA_R, 0.36, 1.0],
	[KN_L, CHEST, 0.54, 1.03], [KN_R, CHEST, 0.54, 1.03],
]
# How far the legs slide out again once he is down (share of the standing distance, hip to foot and knee to chest).
const SLACK := {FT_L: 0.74, FT_R: 0.82, KN_L: 0.72, KN_R: 0.66}
# [a, b, metres]: two parts of the body that cannot be in the same place.
const APART := [
	[HA_L, CHEST, 0.17], [HA_R, CHEST, 0.17], [HA_L, PELVIS, 0.17], [HA_R, PELVIS, 0.17], [EL_L, CHEST, 0.22], [EL_R, CHEST, 0.22],
	[EL_L, PELVIS, 0.19], [EL_R, PELVIS, 0.19], [KN_L, KN_R, 0.14], [FT_L, FT_R, 0.12], [HA_L, HEAD, 0.16], [HA_R, HEAD, 0.16],
	[FT_L, KN_R, 0.12], [FT_R, KN_L, 0.12],
]
const LIMP := [HEAD, EL_L, HA_L, EL_R, HA_R]
const STEP := 1.0 / 90.0
const ITER := 4
const LOOSEN_S := 0.45  # what the pose had bent further than this is let go of gently

var p := PackedVector3Array()
var q := PackedVector3Array()  # previous positions
var frozen := false
var t := 0.0
var size := 1.0
## Seconds in which the legs give way: 0 = switched off, more = he sinks.
var give := 0.0
var landed := -1.0  # when the trunk reached the ground
var min_time := 0.8
var tossed := false  # thrown by a blast: for a moment he may go upwards
## Vector3 from, Vector3 to, radius -> [] or [position, normal]
var block := Callable()
var _ground: Callable
var _g := 9.8
var _acc := 0.0
var _still := 0.0
var _floor := PackedFloat32Array()
var _at := PackedVector3Array()  # where the ground was last felt
var _w := PackedFloat32Array()
var _r := PackedFloat32Array()
var _ca := PackedInt32Array()
var _cb := PackedInt32Array()
var _lo := PackedFloat32Array()
var _hi := PackedFloat32Array()
var _lo0 := PackedFloat32Array()
var _hi0 := PackedFloat32Array()
var _lo1 := PackedFloat32Array()
var _hi1 := PackedFloat32Array()
var _slack: Array = []  # [constraint, distance it opens to]


## `standing` holds the same joints of the body at attention, for the ranges of the joints.
func setup(points: PackedVector3Array, standing: PackedVector3Array, vel: Vector3, ground: Callable, body_size: float) -> void:
	p = points.duplicate()
	q = PackedVector3Array()
	q.resize(N)
	size = body_size
	# The men are miniatures and move in real time, so weight has to look right at their size.
	_g = 9.8 * size * 1.15
	_ground = ground
	for i in range(N):
		q[i] = p[i] - vel * STEP
		_w.append(1.0 / float(MASS[i]))
		_r.append(float(RADIUS[i]) * size)
		_floor.append(0.0)
	for pair in [[PELVIS, HIP_L], [PELVIS, HIP_R], [HIP_L, HIP_R], [CHEST, SH_L], [CHEST, SH_R], [SH_L, SH_R]] + BONES:
		var d := p[pair[0]].distance_to(p[pair[1]])
		_link(pair[0], pair[1], d, d)
	for c in REACH:
		var n: float = standing[c[0]].distance_to(standing[c[1]])
		_link(c[0], c[1], n * float(c[2]), n * float(c[3]))
		var leg: int = c[1] if SLACK.has(c[1]) else c[0]
		if SLACK.has(leg) and float(c[2]) < 0.65:
			_slack.append([_lo.size() - 1, n * float(SLACK[leg])])
	for c in APART:
		_link(c[0], c[1], float(c[2]) * size, 1000.0)


func _link(a: int, b: int, lo: float, hi: float) -> void:
	var d := p[a].distance_to(p[b])
	_ca.append(a)
	_cb.append(b)
	_lo1.append(lo)
	_hi1.append(hi)
	_lo0.append(minf(lo, d))
	_hi0.append(maxf(hi, d))
	_lo.append(minf(lo, d))
	_hi.append(maxf(hi, d))


## Velocity change at one joint, in m/s, and part of it at its neighbours.
func impulse(joint: int, dv: Vector3) -> void:
	q[joint] -= dv * STEP
	for c in BONES:
		if c[0] == joint:
			q[c[1]] -= dv * 0.4 * STEP
		elif c[1] == joint:
			q[c[0]] -= dv * 0.4 * STEP


## The same push for the whole body (a blast); the side towards it gets a little more.
func push_all(dv: Vector3) -> void:
	tossed = true
	var c := p[PELVIS]
	var d := dv.normalized()
	for i in range(N):
		q[i] -= dv * (1.0 - 0.35 * clampf((p[i] - c).dot(d) / (0.5 * size), -1.0, 1.0)) * STEP


func velocity(i: int) -> Vector3:
	return (p[i] - q[i]) / STEP


func step(dt: float) -> void:
	if frozen:
		return
	_acc += dt
	if _acc < STEP * 0.99:
		return
	var from := p.duplicate()
	for i in range(N):
		var f := float(_ground.call(p[i].x, p[i].z)) + _r[i]
		if f - p[i].y > 0.12 * size:
			# A step in the ground (a doorway, the side of a trench) stops him like a wall.
			if _at.size() == N:
				p[i] = Vector3(_at[i].x, p[i].y, _at[i].z)
				q[i] = p[i]
				f = _floor[i]
			f = minf(f, p[i].y + 0.05 * size)
		_floor[i] = f
	_at = p.duplicate()
	if t < LOOSEN_S + 0.1:
		var e := smoothstep(0.0, LOOSEN_S, t)
		for k in range(_ca.size()):
			_lo[k] = lerpf(_lo0[k], _lo1[k], e)
			_hi[k] = lerpf(_hi0[k], _hi1[k], e)
	if landed >= 0.0:
		# Nothing holds the legs drawn up any more: their weight straightens them out.
		for s in _slack:
			var k: int = s[0]
			_lo[k] = maxf(_lo[k], minf(_lo[k] + dt * 0.16 * size, float(s[1])))
	while _acc >= STEP * 0.99:
		_acc -= STEP
		t += STEP
		_substep()
	var moved := 0.0
	for i in range(N):
		moved = maxf(moved, from[i].distance_squared_to(p[i]))
	if block.is_valid() and moved > 1e-7:
		_walls(from)
	if tossed and velocity(PELVIS).y < 0.0:
		tossed = false
	if landed < 0.0 and p[PELVIS].y < _floor[PELVIS] + 0.07 * size and p[CHEST].y < _floor[CHEST] + 0.22 * size:
		landed = t
	_still = _still + dt if moved < 0.000004 else 0.0
	if (_still > 0.4 and t > min_time and (landed >= 0.0 or _still > 1.5)) or t > 7.0:
		frozen = true


func _substep() -> void:
	# Flesh resists: joints lose their swing much faster than the body loses its fall.
	for c in BONES:
		var a: int = c[0]
		var b: int = c[1]
		var rel := ((p[b] - q[b]) - (p[a] - q[a])) * 0.045
		q[b] += rel
		q[a] -= rel * (_w[a] / (_w[a] + _w[b]))
	# The arms and the head drop at once, the trunk sinks as the legs give way.
	var held := lerpf(0.3, 1.0, smoothstep(0.0, give, t)) if give > 0.0 else 1.0
	# Once down he only loses energy: nothing swings back up.
	var keep := 0.996 if landed < 0.0 else lerpf(0.98, 0.93, clampf((t - landed) / 0.25, 0.0, 1.0))
	for i in range(N):
		var cur := p[i]
		if cur.y > q[i].y and not tossed:
			q[i].y = lerpf(q[i].y, cur.y, 0.5)
		p[i] = cur + (cur - q[i]) * keep - Vector3(0.0, _g * (1.0 if i in LIMP else held) * STEP * STEP, 0.0)
		q[i] = cur
	for it in range(ITER):
		for k in range(_ca.size()):
			var a := _ca[k]
			var b := _cb[k]
			var d := p[b] - p[a]
			var l2 := d.length_squared()
			var lo := _lo[k]
			var hi := _hi[k]
			if l2 >= lo * lo and l2 <= hi * hi:
				continue
			var l := sqrt(l2)
			if l < 1e-5:
				continue
			d *= (l - (lo if l < lo else hi)) / (l * (_w[a] + _w[b]))
			p[a] += d * _w[a]
			p[b] -= d * _w[b]
		_knees()
	for i in range(N):
		if p[i].y < _floor[i]:
			p[i].y = _floor[i]
			# He lies where he falls: hardly any sliding, no bounce.
			q[i] = Vector3(p[i].x - (p[i].x - q[i].x) * 0.55, p[i].y, p[i].z - (p[i].z - q[i].z) * 0.55)


## A knee bends one way only, and the hip does not go far backwards.
func _knees() -> void:
	var firm := 0.3 * smoothstep(0.0, 0.5, t)
	var right := (p[HIP_R] - p[HIP_L]).normalized()
	var fwd := right.cross((p[CHEST] - p[PELVIS]).normalized())
	for leg in [HIP_L, HIP_R]:
		var hp := p[leg]
		var kn := p[leg + 1]
		var ft := p[leg + 2]
		var front := right.cross((ft - hp).normalized()).normalized()
		var along := (kn - (hp + ft) * 0.5).dot(front)
		if along < 0.012 * size:
			# A leg folded double has the foot at the hip and no clear front.
			var clear := smoothstep(0.35, 0.6, hp.distance_to(ft) / size)
			var fix := front * minf(0.012 * size - along, 0.05 * size) * firm * clear
			_shift(leg + 1, fix)
			_shift(leg, fix * -0.5)
			_shift(leg + 2, fix * -0.5)
		var back := maxf((kn - hp).dot(fwd) + 0.13 * size, -0.05 * size)
		if back < 0.0:
			_shift(leg + 1, fwd * -back * firm)
			_shift(leg, fwd * back * firm * 0.5)


## Moves a joint without giving it speed.
func _shift(i: int, by: Vector3) -> void:
	p[i] += by
	q[i] += by


## Walls, sandbags and other solids: what moved into one stops at its face.
func _walls(from: PackedVector3Array) -> void:
	for i in range(N):
		if from[i].distance_squared_to(p[i]) < 1e-7:
			continue
		var hit: Array = block.call(from[i], p[i], _r[i])
		if hit.is_empty():
			continue
		var n: Vector3 = hit[1]
		var v := p[i] - q[i]
		p[i] = hit[0]
		v = (v - n * minf(0.0, v.dot(n))) * 0.6
		q[i] = p[i] - v


func pelvis_speed() -> float:
	return velocity(PELVIS).length()
