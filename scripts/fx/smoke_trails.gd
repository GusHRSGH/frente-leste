extends Node3D
## Dust and smoke that hang along a path as one body: behind the tracks, out of the exhaust, after a smoke
## canister. Each is a row of points drawn as a single volume (assets/shaders/volume_trail.gdshader);
## never a string of separate puffs. VfxManager owns it and hands it its light, clock and wind.

const SHADER := preload("res://assets/shaders/volume_trail.gdshader")
const MOST := 16  # points of one trail, as in the shader
const POOL := 68
const STEPS := [12, 22, 30]  # by quality
const TAPS := [1, 1, 2]

var mats: Array = []  # for the light and the clock
var _slots: Array = []


func setup(noise: Texture3D, quality: int) -> void:
	var cube := BoxMesh.new()
	for _i in POOL:
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.render_priority = 2
		m.set_shader_parameter("noise", noise)
		m.set_shader_parameter("steps", STEPS[quality])
		m.set_shader_parameter("taps", TAPS[quality])
		var mi := MeshInstance3D.new()
		mi.mesh = cube
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		mats.append(m)
		_slots.append({"on": false, "mi": mi, "mat": m, "pts": []})


## More of it at `at`. The trail of this kind that ended close by goes on, or a new one begins.
## more: reach (how far the last bit may lie), way (it must lie along this line), gap, life, size, grow (times its
## size at the end), span (for how long this one is fed, if that is less than its life), col, dense, flat, tracks (half their distance), vel, wind, drag, grain, boil, much.
func feed(kind: String, at: Vector3, more: Dictionary) -> void:
	var s = _going_on(kind, at, float(more.get("reach", 2.5)), more.get("way", Vector3.ZERO))
	if s == null:
		s = _start(kind, more)
		if s == null:
			return
	s["fed"] = 0.0
	var tip: Vector3 = s["tip"]
	# So that the whole path fits into the points there are
	var gap: float = maxf(float(more.get("gap", 0.6)), float(s["pace"]) * float(more.get("span", more["life"])) / (MOST - 3))
	if not s["pts"].is_empty():
		s["run"] += tip.distance_to(at)
	s["tip"] = at
	if not s["pts"].is_empty() and s["run"] < gap and s["since"] < float(more.get("span", more["life"])) / (MOST - 3):
		return
	if s["since"] > 0.01:
		s["pace"] = lerpf(s["pace"], s["run"] / s["since"], 0.5)
	s["run"] = 0.0
	s["since"] = 0.0
	s["pts"].push_front({"at": at, "vel": more.get("vel", Vector3.ZERO), "age": 0.0, "life": more["life"], "r": more["size"], "much": more.get("much", 1.0)})
	if s["pts"].size() > MOST:
		s["pts"].pop_back()


func clear_all() -> void:
	for s in _slots:
		_stop(s)


func _stop(s: Dictionary) -> void:
	s["on"] = false
	s["pts"] = []
	s["mi"].visible = false


func _going_on(kind: String, at: Vector3, reach: float, way: Vector3):
	var best = null
	var top := reach
	for s in _slots:
		if not s["on"] or s["kind"] != kind or s["fed"] > 1.2:
			continue
		var d: Vector3 = at - s["tip"]
		if way != Vector3.ZERO and (d - way * d.dot(way)).length() > 0.34:
			continue
		if d.length() < top:
			top = d.length()
			best = s
	return best


func _start(kind: String, more: Dictionary):
	for s in _slots:
		if s["on"]:
			continue
		s.merge({"on": true, "kind": kind, "pts": [], "tip": Vector3.ZERO, "fed": 0.0, "run": 0.0, "since": 0.0, "pace": 0.0, "grow": more.get("grow", 2.0),
			"swell": more.get("swell", 0.0), "come": more.get("come", 0.22), "stay": more.get("stay", 0.25), "tracks": more.get("tracks", 0.0),
			"wind": more.get("wind", 0.2), "drag": more.get("drag", 1.5), "drift": Vector3(randf(), randf(), randf()) * 40.0, "blow": more.get("drift", 0.12), "flat": more.get("flat", 1.0)}, true)
		var c: Color = (more["col"] as Color).srgb_to_linear()
		var m: ShaderMaterial = s["mat"]
		m.set_shader_parameter("tint", Vector3(c.r, c.g, c.b))
		m.set_shader_parameter("dense", more.get("dense", 2.0))
		m.set_shader_parameter("grain", more.get("grain", 0.4))
		m.set_shader_parameter("lumps", more.get("lumps", 0.45))
		m.set_shader_parameter("soft", more.get("soft", 0.46))
		m.set_shader_parameter("flat_k", s["flat"])
		m.set_shader_parameter("boil", more.get("boil", 0.6))
		return s
	return null


func tick(dt: float, wind: Vector3) -> void:
	for s in _slots:
		if not s["on"]:
			continue
		s["fed"] += dt
		s["since"] += dt
		s["drift"] += wind * s["blow"] * dt
		var pts: Array = s["pts"]
		for p in pts:
			p["age"] += dt
			p["vel"] = (p["vel"] as Vector3).lerp(wind * s["wind"] + Vector3(0.0, p["vel"].y * 0.7, 0.0), minf(1.0, dt * s["drag"]))
			p["at"] += p["vel"] * dt
		while not pts.is_empty() and pts[-1]["age"] >= pts[-1]["life"]:
			pts.pop_back()
		if pts.is_empty():
			_stop(s)
			continue
		var a := PackedVector4Array()
		var b := PackedVector4Array()
		a.resize(MOST)
		b.resize(MOST)
		var lo := Vector3.INF
		var hi := -Vector3.INF
		for i in pts.size():
			var p: Dictionary = pts[i]
			var u: float = p["age"] / p["life"]
			var r: float = p["r"] * lerpf(1.0, s["grow"], 1.0 - (1.0 - u) * (1.0 - u))
			if s["swell"] > 0.0:
				r *= lerpf(0.22, 1.0, 1.0 - exp(-p["age"] * 3.0 / s["swell"]))
			var k: float = p["much"] * smoothstep(0.0, s["come"], p["age"]) * (1.0 - smoothstep(s["stay"], 1.0, u))
			var side: float = s["tracks"] * (1.0 - smoothstep(0.05, 0.45, u))
			var at: Vector3 = p["at"]
			a[i] = Vector4(at.x, at.y, at.z, r)
			b[i] = Vector4(k, u, side, 0.0)
			var e := Vector3(r + side, r * s["flat"], r + side)
			lo = lo.min(at - e)
			hi = hi.max(at + e)
		var m: ShaderMaterial = s["mat"]
		m.set_shader_parameter("pts", a)
		m.set_shader_parameter("more", b)
		m.set_shader_parameter("count", pts.size())
		m.set_shader_parameter("box_lo", lo)
		m.set_shader_parameter("box_hi", hi)
		m.set_shader_parameter("drift", s["drift"])
		var mi: MeshInstance3D = s["mi"]
		mi.global_transform = Transform3D(Basis.from_scale(hi - lo), (lo + hi) * 0.5)
		mi.visible = true
