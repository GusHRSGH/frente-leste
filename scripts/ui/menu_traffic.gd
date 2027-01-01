class_name MenuTraffic
extends Node3D
## The vehicles behind the main menu: a tank halted beside the road, and what drives by between the two
## files of the march. The same models as in the battle, at their real size, with turning tracks and the
## commander in his hatch. They pass, the road is quiet for a while, and they come again.

const TankModel := preload("res://scripts/vehicles/tank_model.gd")
const EDGE := 36.0  # past this nobody sees them
## What may drive by: [speed in m/s, metres between two of them, German, Soviet].
const COLUMNS := {
	"tanks": [3.0, 13.0, ["pz3", "pz4", "pz3"], ["t34", "t34", "kv1"]],
	"light": [3.6, 11.5, ["pz38t", "pz38t", "pz2"], ["bt7", "t26", "bt7"]],
	"lorries": [4.4, 12.5, ["opel_blitz", "opel_blitz", "opel_blitz"], ["zis5", "zis5", "zis5"]],
	"scouts": [5.2, 13.0, ["sdkfz222", "kubelwagen", "horch70"], ["ba10", "t40", "ba10"]],
}
const HALTED := [["pz3", "pz4", "pz38t"], ["t34", "kv1", "bt7"]]

var height_fn: Callable
var road_fn: Callable  # z of the middle of the road at x
var _way := 1.0
var _run: Array = []  # {"m", "hold", "x", "dust", "eng"}
var _pace := 0.0
var _loop := 0.0
var _halted: Node3D
## The tank at rest answers too: its turret comes round a little when the mouse is on it, and when it is
## taken the engine starts and the gun swings out over the track guard.
var heed := false
var _awake := false
var _rest_yaw := 0.0
var _yaw := 0.0
var _yaw_v := 0.0
var _side := 1.0  # the side the viewer is on
var _motor: AudioStreamPlayer3D
var _fumes: CPUParticles3D
var _hum := 0.0
const MOTOR := {"pz3": "pz3", "pz4": "pz4", "pz38t": "pz38", "t34": "t34", "kv1": "kv", "bt7": "bt"}


## what: a key of COLUMNS, or "" for an empty road. halt: x, z and heading of the tank at rest.
func setup(german: bool, heights: Callable, road: Callable, what: String, halt: Vector3, dusty: Color) -> void:
	height_fn = heights
	road_fn = road
	_way = 1.0 if german else -1.0
	var side := 0 if german else 1
	var defs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/vehicles.json"))
	var fac: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/factions.json"))["germany" if german else "soviet"]
	var low := int(Settings.video.get("quality", 1)) == 0
	if halt != Vector3.ZERO:
		var kinds: Array = HALTED[side]
		var kind: String = kinds[randi() % kinds.size()]
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--menu-tank="):
				kind = a.get_slice("=", 1)
		var hold := _vehicle(defs[kind], fac, 100 + randi() % 90)
		var m: Node3D = hold.get_child(0)
		_halted = m
		m.set_hatch_open(true)
		_rest_yaw = randf_range(-0.12, 0.12)
		_yaw = _rest_yaw
		m.set_aim(_yaw, 0.02)
		hold.rotation.y = halt.z
		_settle(hold, Vector3(halt.x, 0.0, halt.y), 0.0, 1.9)
		_motor = AudioStreamPlayer3D.new()
		var run: AudioStreamOggVorbis = load("res://assets/audio/field/run_%s_idle_01.ogg" % MOTOR.get(kind, "pz3")).duplicate()
		run.loop = true
		_motor.stream = run
		_motor.bus = "Ambient"
		_motor.unit_size = 7.0
		_motor.volume_db = -40.0
		hold.add_child(_motor)
		_fumes = _dust(hold, float(defs[kind]["length"]), Color(0.34, 0.33, 0.32))
		_fumes.emitting = false
	if what == "":
		return
	var c: Array = COLUMNS[what]
	_pace = c[0]
	var kinds: Array = c[2 + side]
	var n := 2 if low else kinds.size()
	_loop = EDGE * 2.0 + float(c[1]) * n + 14.0
	for i in n:
		var def: Dictionary = defs[kinds[i]]
		var hold := _vehicle(def, fac, 210 + i * 3)
		var m: Node3D = hold.get_child(0)
		m.set_hatch_open(i != 1)
		m.set_aim(0.0, 0.03)
		var e := {"m": m, "hold": hold, "x": -15.0 - i * float(c[1]), "dust": null, "eng": null}
		if dusty.a > 0.0:
			e["dust"] = _dust(hold, float(def["length"]), dusty)
		e["eng"] = _engine(hold, what)
		_run.append(e)
		_step(e, 0.0)


## Taken, or left again.
func wake(on: bool) -> void:
	if _halted == null or on == _awake:
		return
	_awake = on
	if on:
		_motor.play(randf() * _motor.stream.get_length())


func _stir(delta: float) -> void:
	var to := _rest_yaw + _side * (0.62 if _awake else (0.24 if heed else 0.0))
	_yaw_v = move_toward(_yaw_v, clampf((to - _yaw) * 2.2, -0.42, 0.42), delta * 0.9)
	_yaw += _yaw_v * delta
	_hum = move_toward(_hum, 1.0 if _awake else 0.0, delta * (1.1 if _awake else 0.5))
	_halted.set_aim(_yaw, 0.02 - 0.05 * _hum)
	_fumes.emitting = _hum > 0.05 and _hum < 0.98
	_motor.volume_db = lerpf(-40.0, -7.0, sqrt(_hum))
	_motor.pitch_scale = lerpf(0.72, 1.0, _hum)
	if _hum == 0.0 and _motor.playing:
		_motor.stop()
	_halted.position.y = sin(Time.get_ticks_msec() * 0.055) * 0.0022 * _hum  # she trembles


## Where a man can sit on the side of the halted tank with his legs over the edge: [place, outwards], or [].
func seat(towards: Vector3) -> Array:
	if _halted == null:
		return []
	var hull := _halted.find_child("Hull*", true, false) as MeshInstance3D  # TankModel._part
	if hull == null:
		return []
	var xf := hull.global_transform
	var out := xf.basis.x.normalized()
	if out.dot(towards - xf.origin) < 0.0:
		out = -out
	_side = -1.0 if out.dot(xf.basis.x) > 0.0 else 1.0
	var ahead := -xf.basis.z.normalized()
	var faces := hull.mesh.get_faces()
	var best := []
	for along in [0.55, 0.25, 0.85, -0.05]:
		var top := {}  # height of the steel, by distance from the middle
		for k in range(0, faces.size(), 3):
			var a := xf * faces[k] - xf.origin
			var b := xf * faces[k + 1] - xf.origin
			var c := xf * faces[k + 2] - xf.origin
			for step in range(7, 18):
				var at := Vector2(step * 0.1, along)
				var pa := Vector2(a.dot(out), a.dot(ahead))
				var pb := Vector2(b.dot(out), b.dot(ahead))
				var pc := Vector2(c.dot(out), c.dot(ahead))
				if maxf(pa.x, maxf(pb.x, pc.x)) < at.x or minf(pa.x, minf(pb.x, pc.x)) > at.x:
					continue
				if Geometry2D.point_is_inside_triangle(at, pa, pb, pc):
					top[step] = maxf(top.get(step, -9.0), (a.y + b.y + c.y) / 3.0)
		var edge := 0
		for step in top:
			if float(top[step]) > 0.45:
				edge = maxi(edge, step)
		if edge > 0:
			var y: float = top[edge]
			for step in range(edge - 3, edge):
				y = maxf(y, top.get(step, y))
			best = [xf.origin + out * (edge * 0.1 - 0.14) + ahead * along + Vector3.UP * y, out]
			break
	return best


func _vehicle(def: Dictionary, fac: Dictionary, number: int) -> Node3D:
	var hold := Node3D.new()
	hold.scale = Vector3.ONE / WorldMetrics.VEHICLE_SCALE  # the battle draws them smaller than life
	add_child(hold)
	var m := TankModel.new()
	m.height_fn = func(p: Vector3) -> float: return height_fn.call(p.x, p.z)
	hold.add_child(m)
	m.build(def, fac, number)
	return hold


## Sits it on the ground under its two ends.
func _settle(hold: Node3D, at: Vector3, yaw_from_road: float, half: float) -> void:
	var yaw := hold.rotation.y if yaw_from_road == 0.0 else yaw_from_road
	var ahead := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var f := at + ahead * half
	var b := at - ahead * half
	var hf: float = height_fn.call(f.x, f.z)
	var hb: float = height_fn.call(b.x, b.z)
	hold.position = Vector3(at.x, (hf + hb) * 0.5, at.z)
	hold.rotation = Vector3(atan2(hf - hb, half * 2.0), yaw, 0.0)


func _physics_process(delta: float) -> void:
	if _halted != null:
		_stir(delta)
		_halted.tick(delta, 0.0)
	for e in _run:
		_step(e, delta)


func _step(e: Dictionary, delta: float) -> void:
	e["x"] = float(e["x"]) + _pace * delta
	if float(e["x"]) > EDGE + 4.0:
		e["x"] = float(e["x"]) - _loop
	var x: float = float(e["x"]) * _way
	var hold: Node3D = e["hold"]
	var here := absf(x) < EDGE
	if hold.visible != here:
		hold.visible = here
		if e["dust"] != null:
			e["dust"].emitting = here
	var eng: AudioStreamPlayer3D = e["eng"]
	if not here:
		if eng.playing:
			eng.stop()
		return
	if not eng.playing and eng.is_inside_tree():
		eng.play(randf() * eng.stream.get_length())
	var z: float = road_fn.call(x)
	var ahead := Vector2(_way, (float(road_fn.call(x + _way * 0.5)) - z) * 2.0)
	_settle(hold, Vector3(x, 0.0, z), atan2(-ahead.x, -ahead.y), 1.9)
	e["m"].tick(delta, _pace)


func _engine(hold: Node3D, what: String) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	var st: AudioStreamOggVorbis = load("res://assets/audio/field/%s_01.ogg" % {"tanks": "diesel" if _way < 0.0 else "petrol", "light": "petrol"}.get(what, "light")).duplicate()
	st.loop = true
	p.stream = st
	p.bus = "Ambient"
	p.unit_size = 5.0
	p.max_distance = 60.0
	p.volume_db = -9.0 if what in ["tanks", "light"] else -14.0
	p.attenuation_filter_cutoff_hz = 3200.0
	p.pitch_scale = randf_range(0.94, 1.05)
	hold.add_child(p)
	return p


## What the tracks throw up, left hanging over the road.
func _dust(hold: Node3D, length: float, tone: Color) -> CPUParticles3D:
	var d := CPUParticles3D.new()
	d.position = Vector3(0.0, 0.3, length * 0.5) * WorldMetrics.VEHICLE_SCALE
	d.amount = 26
	d.lifetime = 4.2
	d.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	d.emission_box_extents = Vector3(0.8, 0.08, 0.35)
	d.direction = Vector3(0.0, 0.7, 1.0)
	d.spread = 30.0
	d.gravity = Vector3(0.10, 0.05, 0.0)
	d.initial_velocity_min = 0.3
	d.initial_velocity_max = 0.9
	d.angle_max = 360.0
	d.scale_amount_min = 1.0
	d.scale_amount_max = 1.9
	var grow := Curve.new()
	grow.max_value = 2.0
	grow.add_point(Vector2(0.0, 0.5))
	grow.add_point(Vector2(1.0, 1.8))
	d.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.24), Color(1, 1, 1, 0.0)])
	d.color_ramp = fade
	var q := QuadMesh.new()
	var mat := StandardMaterial3D.new()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(tone, 1.0)
	mat.albedo_texture = load("res://assets/textures/vfx/vfx_smoke.png")
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = 0.7
	q.material = mat
	d.mesh = q
	hold.add_child(d)
	return d
