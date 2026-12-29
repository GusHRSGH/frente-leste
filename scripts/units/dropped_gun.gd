extends MeshInstance3D
## A weapon that left someone's hands: it falls with the speed it had, one end first if it
## was held that way, tips over onto its side and stays there.

const STEP := 1.0 / 60.0
const Ragdoll = preload("res://scripts/units/ragdoll.gd")

var _a := Vector3.ZERO  # butt
var _b := Vector3.ZERO  # muzzle
var _qa := Vector3.ZERO
var _qb := Vector3.ZERO
var _up := Vector3.UP
var _len := 1.0
var _butt := 0.3
var _size := 1.0
var _still := 0.0
var _t := 0.0
var _heard := false
var _ground: Callable
var _block: Callable
var _sound = null


func start(xf: Transform3D, def: Dictionary, vel: Vector3, body_size: float, ground: Callable, block: Callable, snd) -> void:
	_size = body_size
	_butt = float(def.get("butt", 0.35)) * _size
	_len = _butt + float(def.get("muzzle", 0.75)) * _size
	var b := xf.basis.orthonormalized()
	_a = xf.origin + b.z * _butt
	_b = _a - b.z * _len
	_up = b.y
	_qa = _a - vel * STEP
	_qb = _b - vel * 0.8 * STEP
	_ground = ground
	_block = block
	_sound = snd
	_show()


func _physics_process(delta: float) -> void:
	if not _ground.is_valid():
		set_physics_process(false)
		return
	_t += delta
	var a0 := _a
	var b0 := _b
	var r := 0.03 * _size
	var ga: float = minf(float(_ground.call(_a.x, _a.z)) + r, _a.y + 0.05)
	var gb: float = minf(float(_ground.call(_b.x, _b.z)) + r, _b.y + 0.05)
	var touching := false
	for s in range(maxi(1, roundi(delta / STEP))):
		var g := Vector3(0.0, -9.8 * _size * 1.15 * STEP * STEP, 0.0)
		var na := _a + (_a - _qa) * 0.995 + g
		var nb := _b + (_b - _qb) * 0.995 + g
		_qa = _a
		_qb = _b
		for it in range(3):
			var d := nb - na
			var fix := d * (0.5 * (d.length() - _len) / maxf(d.length(), 0.001))
			na += fix
			nb -= fix
			if na.y < ga:
				na.y = ga
				_qa = Vector3(na.x - (na.x - _qa.x) * 0.7, na.y, na.z - (na.z - _qa.z) * 0.7)
				touching = true
			if nb.y < gb:
				nb.y = gb
				_qb = Vector3(nb.x - (nb.x - _qb.x) * 0.7, nb.y, nb.z - (nb.z - _qb.z) * 0.7)
				touching = true
		_a = na
		_b = nb
	if _block.is_valid():
		for end in range(2):
			var hit: Array = _block.call(a0 if end == 0 else b0, _a if end == 0 else _b, r)
			if not hit.is_empty():
				touching = true
				if end == 0:
					_a = hit[0]
					_qa = _a
				else:
					_b = hit[0]
					_qb = _b
	if touching:
		if not _heard:
			_heard = true
			if _sound != null:
				_sound.foley("gunfall", _a, -6.0)
		# Over onto its flat side.
		var axis := (_b - _a).normalized()
		var flat := axis.cross(Vector3.UP)
		if flat.length() > 0.2:
			flat = flat.normalized() * (1.0 if flat.dot(_up) >= 0.0 else -1.0)
			_up = _up.lerp(flat, 1.0 - exp(-delta * 9.0)).normalized()
	_show()
	_still = _still + delta if maxf(a0.distance_to(_a), b0.distance_to(_b)) < 0.0015 else 0.0
	if (_still > 0.7) or _t > 6.0:
		set_physics_process(false)


func _show() -> void:
	var z := (_a - _b).normalized()
	var x := _up.cross(z)
	if x.length() < 0.01:
		x = z.cross(Vector3.RIGHT)
	x = x.normalized()
	global_transform = Transform3D(Basis(x, z.cross(x), z).scaled(Vector3.ONE * _size), _a - z * _butt)
