extends Node3D
## Smoke pots, grenades and shells as they really work: the pot lies there and burns, giving off thick smoke all
## the while; what has come out creeps downwind along the ground, widens slowly and only then thins out. So the
## screen starts as a jet, becomes a bank, and outlasts the pot.
##
## Everything follows from the age of the pot (battle.sim_time), so what is drawn and what blocks sight are the same.
## Two pots that land close together are drawn as one body (assets/shaders/volume_trail.gdshader).

const SHADER := preload("res://assets/shaders/volume_trail.gdshader")
const MOST := 16  # points of one body, as in the shader
const PUFFS := 7  # of one pot; the eighth point closes its row
const POOL := 12
const STEPS := [14, 22, 34]  # by quality
const TAPS := [1, 1, 2]
const FIRST := 0.30  # radius of the smoke as it leaves the pot
const SPREAD := 9.0  # seconds until most of the widening is done
const LOW := 0.52  # height against width: it lies heavy
const CREEP := 0.13  # of the wind, down in the grass

var mats: Array = []  # for the light and the clock
var _bodies: Array = []


## A pot that starts to burn at `at`. radius: of the bank it makes, burn: how long the pot gives off smoke,
## hang: how long a bit of smoke stays in the air. This is also what main.gd keeps in `smokes` (pos, r, until).
static func pot(at: Vector3, radius: float, burn: float, hang: float, wind: Vector3, now: float) -> Dictionary:
	return {"at": at, "size": radius, "burn": burn, "hang": hang, "wind": wind * CREEP, "t0": now, "turn": randf() * TAU,
		"pos": at, "r": 0.0, "until": now + burn + hang * 0.62}


static func _wide(sm: Dictionary, age: float) -> float:
	return lerpf(FIRST, sm["size"], 1.0 - exp(-age / SPREAD)) + age * 0.02


## Where the thick part of it stands now, for sight.
static func settle(sm: Dictionary, now: float) -> void:
	var t: float = now - float(sm["t0"])
	var oldest: float = minf(t, float(sm["hang"]) * 0.62)
	var youngest: float = maxf(0.0, t - float(sm["burn"]))
	var way: Vector3 = sm["wind"]
	sm["pos"] = sm["at"] + way * (oldest + youngest) * 0.5 + Vector3(0.0, 1.0, 0.0)
	sm["r"] = maxf(0.0, _wide(sm, (oldest + youngest) * 0.5 + (oldest - youngest) * 0.2) * 0.70 + way.length() * (oldest - youngest) * 0.4) * smoothstep(0.0, 2.5, t)


func setup(noise: Texture3D, quality: int) -> void:
	var cube := BoxMesh.new()
	for _i in POOL:
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.render_priority = 2
		m.set_shader_parameter("noise", noise)
		m.set_shader_parameter("steps", STEPS[quality])
		m.set_shader_parameter("taps", TAPS[quality])
		m.set_shader_parameter("dense", 0.80)
		m.set_shader_parameter("soft", 0.95)
		m.set_shader_parameter("grain", 0.23)
		m.set_shader_parameter("lumps", 0.9)
		m.set_shader_parameter("flat_k", LOW)
		m.set_shader_parameter("boil", 0.30)
		var c := Color(0.58, 0.585, 0.575).srgb_to_linear()
		m.set_shader_parameter("tint", Vector3(c.r, c.g, c.b))
		var mi := MeshInstance3D.new()
		mi.mesh = cube
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		mats.append(m)
		_bodies.append({"mi": mi, "mat": m, "pots": [], "drift": Vector3.ZERO})


func add(sm: Dictionary) -> void:
	var free = null
	for b in _bodies:
		if b["pots"].is_empty():
			if free == null:
				free = b
		elif b["pots"].size() == 1:
			var o: Dictionary = b["pots"][0]
			if absf(float(sm["t0"]) - float(o["t0"])) < 6.0 and (sm["at"] as Vector3).distance_to(o["at"]) < 2.2 * float(sm["size"]):
				b["pots"].append(sm)
				return
	if free == null:  # the oldest makes room
		free = _bodies[0]
		for b in _bodies:
			if b["pots"][0]["t0"] < free["pots"][0]["t0"]:
				free = b
	free["pots"] = [sm]
	free["drift"] = Vector3(randf(), randf(), randf()) * 40.0


func clear_all() -> void:
	for b in _bodies:
		b["pots"] = []
		b["mi"].visible = false


## The smoke of one pot, from the oldest bit to the one just coming out.
func _row(sm: Dictionary, now: float, a: Array, m: Array) -> void:
	var t: float = now - float(sm["t0"])
	var hang: float = sm["hang"]
	var burn: float = sm["burn"]
	var gap := hang / (PUFFS - 1)
	var last := int(floor(minf(t, burn) / gap))
	var way: Vector3 = sm["wind"]
	var side := way.cross(Vector3.UP).normalized()
	var born: Array = []
	for k in range(maxi(0, last - PUFFS + 2), last + 1):
		born.append(k * gap)
	if t < burn:
		born.append(t)
	var puffs := 0
	for b in born:
		var age: float = t - b
		if age >= hang:
			continue
		var u := age / hang
		var r := _wide(sm, age)
		# It leaves the pot upwards, bends over and rolls along the ground, a little to one side or the other
		var sway: float = sin(float(sm["turn"]) + b * 1.9) * 0.62 * (r - FIRST)
		var p: Vector3 = sm["at"] + way * age + side * sway + Vector3(0.0, 0.15 + r * 0.24, 0.0)
		a.append(Vector4(p.x, p.y, p.z, r))
		# As thick to look through when it is still narrow
		var much := clampf(2.4 / r, 1.0, 5.0) * (1.0 - smoothstep(0.55, 1.0, u))
		if b == t:
			much *= smoothstep(0.0, 1.2, t) * (1.0 - smoothstep(burn - 2.5, burn, t))
		m.append(Vector4(much, u * u, 0.0, 0.0))
		puffs += 1
	if puffs > 0:  # nothing hangs between one pot and the next but what the banks themselves fill
		a.append(Vector4(a[-1].x, a[-1].y, a[-1].z, 0.05))
		m.append(Vector4.ZERO)


func tick(dt: float, wind: Vector3, now: float) -> void:
	for b in _bodies:
		if b["pots"].is_empty():
			continue
		b["pots"] = b["pots"].filter(func(sm): return now - float(sm["t0"]) < float(sm["burn"]) + float(sm["hang"]))
		var a: Array = []
		var m: Array = []
		for sm in b["pots"]:
			var a1: Array = []
			var m1: Array = []
			_row(sm, now, a1, m1)
			if not a.is_empty():
				a1.reverse()
				m1.reverse()
			a.append_array(a1)
			m.append_array(m1)
		var mi: MeshInstance3D = b["mi"]
		mi.visible = not a.is_empty()
		if a.is_empty():
			continue
		b["drift"] += wind * CREEP * dt
		paint(mi, b["mat"], a, m, LOW, b["drift"])


## Hands one body, a row of points (xyz, radius) with how much is there and how worn it is, to the shader.
static func paint(mi: MeshInstance3D, mat: ShaderMaterial, a: Array, m: Array, low: float, drift: Vector3) -> void:
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for q in a:
		var e := Vector3(q.w, q.w * low, q.w)
		lo = lo.min(Vector3(q.x, q.y, q.z) - e)
		hi = hi.max(Vector3(q.x, q.y, q.z) + e)
	var n := a.size()
	a.resize(MOST)
	m.resize(MOST)
	for i in range(n, MOST):
		a[i] = Vector4.ZERO
		m[i] = Vector4.ZERO
	mat.set_shader_parameter("pts", PackedVector4Array(a))
	mat.set_shader_parameter("more", PackedVector4Array(m))
	mat.set_shader_parameter("count", n)
	mat.set_shader_parameter("box_lo", lo)
	mat.set_shader_parameter("box_hi", hi)
	mat.set_shader_parameter("drift", drift)
	mi.global_transform = Transform3D(Basis.from_scale(hi - lo), (lo + hi) * 0.5)
	mi.visible = true
