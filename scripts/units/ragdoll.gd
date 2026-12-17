extends RefCounted
## A light ragdoll by Verlet integration: one particle per joint, distance constraints for
## the bones and a braced torso, simple joint limits, collision with the terrain height.
## A hit pushes the struck joint along the bullet; a blast throws the whole body.
## Once the body has stopped moving it freezes, and then it costs nothing.
## Works headless (no physics server involved), and is deterministic for a given start.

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
const RADIUS := [0.11, 0.12, 0.1, 0.06, 0.045, 0.04, 0.06, 0.045, 0.04, 0.07, 0.055, 0.05, 0.07, 0.055, 0.05]
const MASS := [3.0, 3.0, 1.2, 1.0, 0.7, 0.4, 1.0, 0.7, 0.4, 1.6, 1.0, 0.6, 1.6, 1.0, 0.6]
const GRAVITY := 9.8

var p := PackedVector3Array()
var q := PackedVector3Array()  # previous positions
var _cons: Array = []  # [a, b, rest, stiffness]
var _ground: Callable
var frozen := false
var t := 0.0
var _still := 0.0
## Muscle tone 0..1: a wounded man is not a sack; a dead one is.
var tone := 0.0
## Optional pose to pull towards while there is tone (local offsets from the pelvis).
var _ref := PackedVector3Array()


func setup(points: PackedVector3Array, vel: Vector3, ground: Callable) -> void:
	p = points.duplicate()
	q = PackedVector3Array()
	q.resize(N)
	for i in range(N):
		q[i] = p[i] - vel / 30.0
	_ground = ground
	var torso := [PELVIS, CHEST, SH_L, SH_R, HIP_L, HIP_R]
	for i in range(torso.size()):
		for j in range(i + 1, torso.size()):
			_link(torso[i], torso[j], 1.0)
	_link(CHEST, HEAD, 1.0)
	_link(SH_L, HEAD, 0.6)
	_link(SH_R, HEAD, 0.6)
	_link(SH_L, EL_L, 1.0)
	_link(EL_L, HA_L, 1.0)
	_link(SH_R, EL_R, 1.0)
	_link(EL_R, HA_R, 1.0)
	_link(HIP_L, KN_L, 1.0)
	_link(KN_L, FT_L, 1.0)
	_link(HIP_R, KN_R, 1.0)
	_link(KN_R, FT_R, 1.0)
	_ref = PackedVector3Array()
	for i in range(N):
		_ref.append(p[i] - p[PELVIS])


func _link(a: int, b: int, k: float) -> void:
	_cons.append([a, b, p[a].distance_to(p[b]), k])


## Velocity change at one joint (and a little at its neighbours).
func impulse(joint: int, dv: Vector3) -> void:
	q[joint] -= dv / 30.0
	for c in _cons:
		if c[0] == joint:
			q[c[1]] -= dv * 0.35 / 30.0
		elif c[1] == joint:
			q[c[0]] -= dv * 0.35 / 30.0


## The same push for the whole body (a blast).
func push_all(dv: Vector3) -> void:
	for i in range(N):
		q[i] -= dv * (0.85 + 0.3 * fposmod(float(i) * 0.618, 1.0)) / 30.0


func step(dt: float) -> void:
	if frozen:
		return
	t += dt
	var sub := 2
	var h := dt / float(sub)
	for s in range(sub):
		var moved := 0.0
		for i in range(N):
			var cur := p[i]
			var vel := (cur - q[i]) * 0.985
			q[i] = cur
			p[i] = cur + vel + Vector3(0.0, -GRAVITY, 0.0) * h * h
			moved += vel.length_squared()
		for it in range(6):
			for c in _cons:
				var a: int = c[0]
				var b: int = c[1]
				var d := p[b] - p[a]
				var l := d.length()
				if l < 1e-5:
					continue
				var wa := 1.0 / float(MASS[a])
				var wb := 1.0 / float(MASS[b])
				var diff := (l - float(c[2])) / (l * (wa + wb)) * float(c[3])
				p[a] += d * diff * wa
				p[b] -= d * diff * wb
			_limits()
			_collide()
		if tone > 0.0:
			_hold_pose(h)
		if s == sub - 1:
			if moved < 0.00002 * N:
				_still += dt
			else:
				_still = 0.0
	if (_still > 0.5 and t > 0.8) or t > 7.0:
		frozen = true


func _collide() -> void:
	for i in range(N):
		var r: float = RADIUS[i]
		var g: float = _ground.call(p[i].x, p[i].z) + r
		if p[i].y < g:
			p[i].y = g
			# Friction: kill most of the sliding.
			var v := p[i] - q[i]
			q[i].x = p[i].x - v.x * 0.35
			q[i].z = p[i].z - v.z * 0.35
			if q[i].y < p[i].y:
				q[i].y = p[i].y + (p[i].y - q[i].y) * 0.0


## Knees bend only forward, elbows only one way, the head stays on the neck.
func _limits() -> void:
	var up := (p[CHEST] - p[PELVIS]).normalized()
	var right := (p[HIP_R] - p[HIP_L]).normalized()
	var fwd := right.cross(up).normalized()  # body forward (-Z of the model at rest)
	for leg in [[HIP_L, KN_L, FT_L], [HIP_R, KN_R, FT_R]]:
		var hp: Vector3 = p[leg[0]]
		var kn: Vector3 = p[leg[1]]
		var ft: Vector3 = p[leg[2]]
		var mid := (hp + ft) * 0.5
		var off := kn - mid
		var along := off.dot(fwd)
		if along < -0.01:
			p[leg[1]] -= fwd * (along + 0.01) * 0.5
		# Never fold the leg completely
		var dmin := 0.25
		var hf := ft - hp
		if hf.length() < dmin:
			p[leg[2]] = hp + hf.normalized() * dmin
	for arm in [[SH_L, EL_L, HA_L], [SH_R, EL_R, HA_R]]:
		var sh: Vector3 = p[arm[0]]
		var ha: Vector3 = p[arm[2]]
		var sd := ha - sh
		if sd.length() < 0.12:
			p[arm[2]] = sh + sd.normalized() * 0.12


## A wounded man's muscles fight the fall a little: pull the limbs towards the reference pose.
func _hold_pose(h: float) -> void:
	var k := clampf(tone * h * 6.0, 0.0, 0.5)
	for i in range(N):
		if i == PELVIS:
			continue
		var want := p[PELVIS] + _ref[i]
		p[i] = p[i].lerp(want, k * 0.3)


func pelvis_speed() -> float:
	return (p[PELVIS] - q[PELVIS]).length() * 30.0
