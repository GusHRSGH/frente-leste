extends Node3D
## The dust an explosion leaves: the blast drives it outwards along the ground, it slows down, stands round the crater
## for some seconds as one uneven bank with a taller heart over the hole, then frays downwind and is gone.
## One burst is one body (assets/shaders/volume_trail.gdshader): a ring of points, a spoke to the middle, a stem up.
## Only drawn: it hides nobody (smoke_bank.gd does).

const SmokeBank := preload("res://scripts/fx/smoke_bank.gd")
const SHADER := preload("res://assets/shaders/volume_trail.gdshader")
const RING := 10
const STEM := 4
const POOL := 20
const STEPS := [12, 20, 30]  # by quality
const TAPS := [1, 1, 2]
const LOW := 0.74

var mats: Array = []  # for the light and the clock
var _slots: Array = []
var _steps := 20


func setup(noise: Texture3D, quality: int) -> void:
	var cube := BoxMesh.new()
	_steps = STEPS[quality]
	for _i in POOL:
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.render_priority = 2
		m.set_shader_parameter("noise", noise)
		m.set_shader_parameter("steps", _steps)
		m.set_shader_parameter("taps", TAPS[quality])
		m.set_shader_parameter("flat_k", LOW)
		var mi := MeshInstance3D.new()
		mi.mesh = cube
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		mats.append(m)
		_slots.append({"on": false, "mi": mi, "mat": m, "age": 0.0, "life": 1.0})


## at: the crater, or where it hit a wall or a tank. k: against a 105 mm shell. fresh: colour as it is thrown up,
## dust: colour of what stays. more: life, tall (height of the heart), wide, dense.
func burst(at: Vector3, k: float, fresh: Color, dust: Color, far: float, more := {}) -> void:
	var s: Dictionary = _slots[0]
	for o in _slots:  # one that is free, or else the one that is nearest its end
		if not o["on"]:
			s = o
			break
		if o["age"] / o["life"] > s["age"] / s["life"]:
			s = o
	var odd: Array = []
	for _i in RING:
		odd.append([randf_range(0.66, 1.25), randf_range(0.72, 1.28), randf_range(-0.22, 0.22)])
	s.merge({"on": true, "age": 0.0, "life": more.get("life", 7.5 + 4.5 * k), "at": at, "k": k, "odd": odd, "turn": randf() * TAU, "drift": Vector3(randf(), randf(), randf()) * 40.0,
		"fresh": fresh.srgb_to_linear(), "dust": dust.srgb_to_linear(), "tall": more.get("tall", 1.0), "wide": more.get("wide", 1.0)}, true)
	var m: ShaderMaterial = s["mat"]
	m.set_shader_parameter("dense", float(more.get("dense", 1.0)) * 1.6 / maxf(0.4, k))
	m.set_shader_parameter("grain", 0.27 / maxf(0.45, k))
	m.set_shader_parameter("lumps", 1.15)
	m.set_shader_parameter("soft", 1.0)
	m.set_shader_parameter("boil", 0.55)
	m.set_shader_parameter("steps", _steps if far < 95.0 else int(_steps * 0.6))


func clear_all() -> void:
	for s in _slots:
		s["on"] = false
		s["mi"].visible = false


func tick(dt: float, wind: Vector3) -> void:
	for s in _slots:
		if not s["on"]:
			continue
		s["age"] += dt
		var t: float = s["age"]
		var u: float = t / s["life"]
		if u >= 1.0:
			s["on"] = false
			s["mi"].visible = false
			continue
		s["drift"] += wind * 0.12 * dt
		var k: float = s["k"]
		var wide: float = s["wide"]
		# Out with the blast, held by the air, then only creeping
		var out: float = k * wide * (0.8 + 4.3 * (1.0 - exp(-t / 0.45)) + 1.3 * (1.0 - exp(-t / 4.0)))
		var r: float = k * (0.8 + 1.5 * (1.0 - exp(-t / 0.8)) + 1.1 * (1.0 - exp(-t / 5.0)))
		var mid: Vector3 = s["at"] + wind * 0.13 * maxf(0.0, t - 0.8)
		var much: float = smoothstep(0.0, 0.18, t) * (1.0 + 1.2 * exp(-t / 1.2)) * (1.0 - smoothstep(0.48, 1.0, u))
		var worn := u * u * 0.8
		var a: Array = []
		var m: Array = []
		for i in RING + 1:
			var o: Array = s["odd"][i % RING]
			var way: float = s["turn"] + (i % RING + o[2]) * TAU / RING
			var q: float = r * o[1]
			var p: Vector3 = mid + Vector3(cos(way), 0.0, sin(way)) * out * o[0]
			a.append(Vector4(p.x, p.y + q * 0.30, p.z, q))
			m.append(Vector4(much * 0.85, worn, 0.0, 0.0))
		var up: float = k * float(s["tall"]) * (4.2 * (1.0 - exp(-t / 0.9)) + 0.12 * t)
		for i in STEM:
			var h := i / float(STEM - 1)
			var p: Vector3 = mid + Vector3(0.0, r * 0.35 + up * h, 0.0) + wind * 0.10 * t * h
			a.append(Vector4(p.x, p.y, p.z, r * lerpf(1.25, 1.1, h) + 0.10 * t * h * k))
			m.append(Vector4(much * lerpf(1.0, 0.75, h), worn, 0.0, 0.0))
		var c: Color = (s["fresh"] as Color).lerp(s["dust"], 1.0 - exp(-t / 1.6))
		s["mat"].set_shader_parameter("tint", Vector3(c.r, c.g, c.b))
		SmokeBank.paint(s["mi"], s["mat"], a, m, LOW, s["drift"])
