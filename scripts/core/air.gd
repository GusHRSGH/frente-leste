class_name AirWar
extends Node3D
## The sky over the battle. Called aircraft fly in from their own side, attack with what they carry, may miss, may be
## hit, turn away or come down; fighters of both sides turn up by themselves, look for each other, and an attack that
## meets them may never reach its target. Every machine flies: it can only turn so fast, banks to do it, gains speed
## going down and loses it going up.

const TankModel = preload("res://scripts/vehicles/tank_model.gd")
const BodyMesh = preload("res://scripts/units/body_mesh.gd")

## v: cruise m/s (about three quarters of the real figure, the field being small), turn: rad/s, roll: rad/s.
const KINDS := {
	"stuka": {"model": "ju87_stuka", "name": "Ju 87", "hp": 360.0, "v": 62.0, "turn": 0.42, "roll": 1.5, "rear": true},
	"il2": {"model": "il2_sturmovik", "name": "Il-2", "hp": 460.0, "v": 68.0, "turn": 0.46, "roll": 1.6, "rear": true},
	"bf109": {"model": "bf109f", "name": "Bf 109", "hp": 170.0, "v": 90.0, "turn": 0.86, "roll": 3.4, "cal": 15.0},
	"la5": {"model": "la5", "name": "La-5", "hp": 190.0, "v": 86.0, "turn": 0.88, "roll": 3.3, "cal": 20.0},
	"i16": {"model": "i16", "name": "I-16", "hp": 150.0, "v": 74.0, "turn": 1.12, "roll": 3.8, "cal": 7.6},
	"he111": {"model": "he111", "name": "He 111", "hp": 640.0, "v": 56.0, "turn": 0.16, "roll": 0.6, "rear": true},
}
const SMOKE_LIFE := 6.0
const SMOKE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
float h(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float n(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	vec2 p = vec2(UV.x * 0.22, UV.y * 2.2);
	float a = n(p + vec2(0.0, TIME * 0.25)) * 0.55 + n(p * 2.3 - vec2(TIME * 0.2, 0.0)) * 0.30 + n(p * 5.1) * 0.15;
	float e = abs(UV.y * 2.0 - 1.0);
	float body = smoothstep(1.0, 0.25, e + (a - 0.5) * 0.9);
	ALBEDO = COLOR.rgb * (0.7 + 0.6 * a);
	ALPHA = COLOR.a * body * smoothstep(0.10, 0.62, a + 0.22 * (1.0 - e));
}
"""
const FIGHTERS := ["bf109", "la5", "i16"]
const AWAY := 640.0  # from the middle of the field: gone
const MAX_WRECKS := 3

const DISC_SHADER := """
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled, specular_disabled;
uniform float speed = 1.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float blade = 0.5 + 0.5 * cos(3.0 * atan(p.y, p.x) - TIME * 7.0);
	ALBEDO = mix(vec3(0.035), vec3(0.20, 0.16, 0.06), smoothstep(0.90, 0.95, r));
	ALPHA = smoothstep(1.0, 0.97, r) * smoothstep(0.10, 0.22, r) * (1.0 - 0.55 * smoothstep(0.86, 0.96, r)) * (0.10 + 0.20 * blade * blade * blade) * speed;
}
"""


class Craft:
	var node: Node3D
	var kind := ""
	var def := {}
	var team := 0
	var item := {}
	var pos := Vector3.ZERO
	var fwd := Vector3.FORWARD
	var speed := 60.0
	var roll := 0.0
	var hp := 100.0
	var hp0 := 100.0
	var state := "in"
	var t := 0.0        # in this state
	var age := 0.0
	var target := Vector3.ZERO
	var dir_in := Vector3.FORWARD
	var side := 1.0
	var passes := 0
	var foe: Craft = null
	var burst := 0.0
	var cool := 0.0
	var gun_t := 0.0
	var rear_t := 0.0
	var smoke_t := 0.0
	var flak_t := 0.0
	var shaken := 0.0   # flak and tracer around the cockpit spoil the aim
	var rockets := 0
	var loaded := false
	var life := 60.0
	var dodge := Vector3.ZERO
	var dodge_t := 0.0
	var fate := ""
	var vel := Vector3.ZERO
	var props: Array = []
	var discs: Array = []
	var engine: AudioStreamPlayer3D = null
	var sang := false
	var last_d := INF
	var dead := false
	var mat: ShaderMaterial = null
	var seat := 0       # place in a formation
	var lead: Craft = null


var battle
var support
var planes: Array = []
var _bombs: Array = []
var _chutes: Array = []
var _wrecks: Array = []
var _ribbons: Array = []
var _next := 70.0
static var _smoke: ShaderMaterial
static var _paint := {}
static var _shader: Shader
static var _disc: ShaderMaterial
static var _glass: StandardMaterial3D
## What has happened in the sky, for the tests and the report after the battle.
var tally := {"strikes": 0, "bombs": 0, "turned_back": 0, "shot_down": 0, "dogfights": 0, "chutes": 0}


func setup(b, s) -> void:
	battle = b
	support = s
	_next = randf_range(45.0, 100.0)


func attacking(team: int) -> bool:
	return planes.any(func(a): return a.team == team and a.kind in ["stuka", "il2"])


func clear_all() -> void:
	for a: Craft in planes:
		if is_instance_valid(a.node):
			a.node.queue_free()
	planes.clear()
	for x in _bombs + _chutes + _wrecks:
		if is_instance_valid(x["node"]):
			x["node"].queue_free()
	_bombs.clear()
	_chutes.clear()
	_wrecks.clear()
	for x in _ribbons:
		x["mi"].queue_free()
	_ribbons.clear()


# ---------------------------------------------------------------- who flies

func strike(team: int, item: Dictionary, point: Vector3) -> Node3D:
	var adef: Dictionary = item.get("airstrike", {})
	var kind := str(adef.get("kind", "stuka"))
	var tgt: Vector3 = battle.terrain.on_ground(battle.clamp_to_map(point))
	var a := _spawn(kind, team, tgt, 560.0, 104.0 if kind == "stuka" else 58.0)
	a.item = item
	a.loaded = true
	a.rockets = int(adef.get("rockets", 4)) if kind == "il2" else 0
	tally["strikes"] += 1
	if team == battle.player_team:
		_alert("JU-87 STUKA DIVING!" if kind == "stuka" else "IL-2 STURMOVIK STRAFE!", "CLOSE AIR SUPPORT ON TARGET", tgt, UiKit.C_ACCENT)
	else:
		_alert("ENEMY AIRCRAFT!", "TAKE COVER", tgt, UiKit.C_BAD)
	if not _sandbox() and _flying_weather():
		# The other side's fighters may be about, and ours may be with it.
		var hunters := planes.any(func(p): return p.team != team and p.kind in FIGHTERS and not p.dead)
		if not hunters and randf() < 0.38:
			var h := _spawn(_fighter(1 - team), 1 - team, tgt, 300.0, 96.0)
			if randf() < 0.6:  # out of the sun, on to his tail
				h.pos = a.pos - a.fwd * 150.0 + a.fwd.cross(Vector3.UP) * h.side * 85.0 + Vector3.UP * 34.0
				h.fwd = (a.pos + a.fwd * 60.0 - h.pos).normalized()
				_place(h, 0.0)
			if randf() < 0.45:
				_spawn(_fighter(team), team, tgt, 610.0, 112.0)
	return a.node


## Fighters meet over the field.
func dogfight(at: Vector3, pairs := 1) -> void:
	tally["dogfights"] += 1
	for team in [0, 1]:
		var first: Craft = null
		for k in pairs:
			var a := _spawn(_fighter(team), team, at, 400.0 + 50.0 * k, 56.0 + 8.0 * k)
			a.life = randf_range(48.0, 75.0)
			if first == null:
				first = a
	_alert("AIRCRAFT OVERHEAD", "FIGHTERS OF BOTH SIDES", at, UiKit.C_ACCENT)


func bombers() -> void:
	var at := Vector3(randf_range(-60.0, 60.0), 0.0, randf_range(-70.0, 70.0))
	var first: Craft = null
	for k in 3:
		var a := _spawn("he111", 0, at, 560.0, 92.0)
		a.seat = k
		a.state = "cross"
		if first == null:
			first = a
		else:
			a.lead = first
			a.pos = first.pos + _seat(first, k)
			a.fwd = first.fwd
			_place(a, 0.0)
	if randf() < 0.55:
		for k in 1 + randi() % 2:
			_spawn(_fighter(1), 1, at, 420.0 + 60.0 * k, 104.0)


func _seat(first: Craft, k: int) -> Vector3:
	var right := first.fwd.cross(Vector3.UP).normalized()
	return -first.fwd * 26.0 + right * (27.0 if k == 1 else -27.0) + Vector3(0.0, -2.0, 0.0)


func _fighter(team: int) -> String:
	if team == 0:
		return "bf109"
	return "i16" if Era.now() < 1942.75 else "la5"  # the La-5 came over Stalingrad


func _sandbox() -> bool:
	return battle.is_sandbox or bool(battle.get("background"))


func _flying_weather() -> bool:
	return battle.weather == null or (str(battle.weather.time_key) != "NIGHT" and not battle.weather.raining)


func _spawn(kind: String, team: int, tgt: Vector3, out: float, alt: float) -> Craft:
	var a := Craft.new()
	a.kind = kind
	a.def = KINDS[kind]
	a.team = team
	a.target = tgt
	a.side = 1.0 if randf() < 0.5 else -1.0
	a.dir_in = Vector3(1.0 if team == 0 else -1.0, 0.0, 0.0).rotated(Vector3.UP, randf_range(-0.55, 0.55))
	a.hp0 = float(a.def["hp"])
	a.hp = a.hp0
	a.speed = float(a.def["v"])
	a.fwd = a.dir_in
	a.pos = tgt - a.dir_in * out
	a.pos.y = tgt.y + alt
	a.life = randf_range(40.0, 60.0)
	if kind in FIGHTERS:
		a.state = "hunt"
	_build(a)
	planes.append(a)
	_place(a, 0.0)
	return a


func _build(a: Craft) -> void:
	var mdl := str(a.def["model"])
	var n := Node3D.new()
	n.name = "Plane_" + a.kind
	add_child(n)
	a.node = n
	var sc: PackedScene = load("res://assets/models/vehicles/%s.glb" % mdl)
	var inst := sc.instantiate()
	n.add_child(inst)
	if not _paint.has(mdl):
		_paint[mdl] = _skin(mdl)
	a.mat = _paint[mdl]
	if _glass == null:
		_glass = StandardMaterial3D.new()
		_glass.albedo_color = Color(0.30, 0.38, 0.42, 0.34)
		_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass.roughness = 0.08
		_glass.metallic_specular = 0.9
		_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
		_disc = ShaderMaterial.new()
		_disc.shader = Shader.new()
		_disc.shader.code = DISC_SHADER
	for m: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		if m.name == "Glass":
			m.material_override = _glass
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			continue
		m.material_override = a.mat
		if str(m.name).begins_with("Prop"):
			a.props.append(m)
			var bb := m.mesh.get_aabb()
			var r := maxf(maxf(-bb.position.x, bb.end.x), maxf(-bb.position.y, bb.end.y))
			var d := MeshInstance3D.new()
			var q := QuadMesh.new()
			q.size = Vector2.ONE * r * 2.0
			d.mesh = q
			d.material_override = _disc
			d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.get_parent().add_child(d)
			d.position = m.position
			m.visible = false
			a.discs.append(d)
	if battle.sound != null and battle.sound.bank != null:
		var st = battle.sound.bank.pick_stream("field/plane_drone")
		if st != null:
			st.loop = true
			var p := AudioStreamPlayer3D.new()
			p.stream = st
			p.bus = "SFX"
			p.unit_size = 26.0
			p.max_distance = 900.0
			p.volume_db = -9.0 if a.kind != "he111" else -5.0
			p.pitch_scale = (1.12 if a.kind in FIGHTERS else 0.94) * randf_range(0.97, 1.03)
			p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
			n.add_child(p)
			p.play(randf() * st.get_length())
			a.engine = p


static func _skin(mdl: String) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = TankModel.PAINT_SHADER
	var sm := ShaderMaterial.new()
	sm.shader = _shader
	for p: String in ["col", "nrm", "orm"]:
		sm.set_shader_parameter(p, load("res://assets/models/vehicles/%s_%s.webp" % [mdl, p]))
	sm.set_shader_parameter("dust", 0.0)
	BodyMesh.add_filled(sm)
	sm.set_shader_parameter("tint", Vector3.ONE)
	sm.set_shader_parameter("gain", 1.22)
	return sm


# ---------------------------------------------------------------- each step

func update(delta: float) -> void:
	_director(delta)
	for i in range(planes.size() - 1, -1, -1):
		var a: Craft = planes[i]
		if not is_instance_valid(a.node):
			planes.remove_at(i)
			continue
		a.age += delta
		a.t += delta
		a.shaken = maxf(0.0, a.shaken - delta * 0.35)
		var gone := false
		if a.dead:
			gone = _fall(a, delta)
		else:
			_fly(a, delta)
			_rear_gun(a, delta)
			_flak(a, delta)
			gone = Vector2(a.pos.x, a.pos.z).length() > maxf(AWAY, battle.MAP_HALF + 380.0) and a.t > 2.0 and a.state in ["out", "cross", "flee"]
		_trail(a, delta)
		_hear(a)
		for p: MeshInstance3D in a.props:
			if p.visible:
				p.rotate_object_local(Vector3.BACK, delta * 5.0)
		if gone:
			a.node.queue_free()
			planes.remove_at(i)
	_run_bombs(delta)
	_run_chutes(delta)
	_run_ribbons(delta)
	for i in range(_wrecks.size() - 1, -1, -1):
		_wrecks[i]["t"] -= delta
		if _wrecks[i]["t"] <= 0.0 and is_instance_valid(_wrecks[i]["smoke"]):
			_wrecks[i]["smoke"].queue_free()


func _director(delta: float) -> void:
	if _sandbox():
		return
	_next -= delta
	if _next > 0.0:
		return
	_next = randf_range(95.0, 180.0)
	if not _flying_weather() or planes.size() > 2:
		return
	var at := Vector3(randf_range(-70.0, 70.0), 0.0, randf_range(-80.0, 80.0))
	at = battle.terrain.on_ground(battle.clamp_to_map(at))
	var k := randf()
	if k < 0.55:
		dogfight(at, 2 if randf() < 0.35 else 1)
	elif k < 0.80:
		var team := randi() % 2
		for j in 2:  # a pair looking for somebody
			var a := _spawn(_fighter(team), team, at, 420.0 + 45.0 * j, 60.0 + 8.0 * j)
			a.life = randf_range(14.0, 22.0)
	else:
		bombers()


func _go(a: Craft, state: String) -> void:
	a.state = state
	a.t = 0.0


## Turn towards `want` as fast as the machine can, bank into it, and move.
func _steer(a: Craft, want: Vector3, delta: float, hard := 1.0, top := 0.0) -> void:
	want = want.normalized()
	# The ground is coming up: nothing else matters.
	if not a.dead and a.fwd.y < -0.05 and not a.state in ["dive", "pull", "run"]:
		var left := (_over(a) - 14.0) / maxf(-a.fwd.y * a.speed, 0.1)
		if left < 2.4:
			want = (Vector3(a.fwd.x, 0.0, a.fwd.z).normalized() + Vector3.UP * 0.5).normalized()
			hard = maxf(hard, 1.0 + (2.4 - left) * 1.3)
	var before := a.fwd
	var ang := a.fwd.angle_to(want)
	if ang > 0.0005:
		var axis := a.fwd.cross(want)
		axis = axis.normalized() if axis.length_squared() > 0.000001 else Vector3.UP
		var weak := lerpf(0.6, 1.0, clampf(a.hp / a.hp0 * 2.0, 0.0, 1.0))
		# The stick is eased over: the last few degrees come slowly.
		var rate: float = float(a.def["turn"]) * hard * weak * clampf(ang * 4.0, 0.12, 1.0)
		a.fwd = a.fwd.rotated(axis, minf(ang, rate * delta)).normalized()
	var right := a.fwd.cross(Vector3.UP)
	right = right.normalized() if right.length_squared() > 0.0001 else Vector3.RIGHT
	var yaw := (a.fwd - before).dot(right) / maxf(delta, 0.0001)
	var bank := clampf(atan(yaw * a.speed / 9.81), -1.35, 1.35)
	a.roll = move_toward(a.roll, bank, float(a.def["roll"]) * delta)
	var v: float = top if top > 0.0 else float(a.def["v"])
	v *= lerpf(0.78, 1.0, clampf(a.hp / a.hp0 * 1.6, 0.0, 1.0))
	a.speed += (-9.81 * a.fwd.y + (v - a.speed) * 0.42) * delta
	a.speed = clampf(a.speed, float(a.def["v"]) * 0.62, float(a.def["v"]) * 1.65)
	a.pos += a.fwd * a.speed * delta
	_place(a, delta)


func _place(a: Craft, _delta: float) -> void:
	var up := Vector3.UP if absf(a.fwd.y) < 0.985 else Vector3.RIGHT
	a.node.global_transform = Transform3D(Basis.looking_at(a.fwd, up).rotated(a.fwd, a.roll), a.pos)
	a.vel = a.fwd * a.speed


func _over(a: Craft) -> float:
	return a.pos.y - battle.terrain.h(a.pos)


func _flat(a: Craft, to: Vector3) -> float:
	return Vector2(to.x - a.pos.x, to.z - a.pos.z).length()


## Level, at a height over the field, heading along `dir`.
func _cruise(a: Craft, dir: Vector3, alt: float, delta: float, hard := 1.0) -> void:
	dir.y = 0.0
	dir = dir.normalized() if dir.length_squared() > 0.001 else a.fwd
	var climb := clampf((alt - _over(a)) * 0.018, -0.32, 0.36)
	_steer(a, dir + Vector3.UP * climb, delta, hard)


func _fly(a: Craft, delta: float) -> void:
	if a.kind in FIGHTERS:
		_fighter_flies(a, delta)
		return
	if a.state == "cross":
		if a.lead != null and not a.lead.dead and a.lead.hp > 0.0 and planes.has(a.lead):
			var at := a.lead.pos + _seat(a.lead, a.seat)
			_steer(a, a.lead.fwd * 90.0 + (at - a.pos), delta, 1.0, a.lead.speed + clampf((at - a.pos).dot(a.lead.fwd), -8.0, 8.0))
		else:
			_cruise(a, a.dir_in, 92.0, delta)
		return
	if a.state in ["out", "flee"]:
		_cruise(a, -a.dir_in + Vector3.UP * 0.0 + a.dir_in.cross(Vector3.UP) * a.side * 0.5, 62.0 if a.state == "out" else 34.0, delta, 1.25)
		return
	if a.kind == "stuka":
		_stuka(a, delta)
	else:
		_il2(a, delta)


func _wobble(a: Craft) -> Vector3:
	# Somebody behind, or bursts around: the pilot weaves, and pays for it with his aim.
	var hunted := planes.any(func(p): return p.foe == a and not p.dead and p.pos.distance_to(a.pos) < 190.0)
	if not hunted and a.shaken < 0.4:
		return Vector3.ZERO
	return a.fwd.cross(Vector3.UP).normalized() * sin(a.age * 1.9 + a.side) * 0.42


func _stuka(a: Craft, delta: float) -> void:
	var d := _flat(a, a.target)
	match a.state:
		"in":
			_cruise(a, a.target - a.pos + _wobble(a) * d, 104.0, delta)
			if d < 70.0:
				_go(a, "dive")
				if battle.sound != null:
					battle.sound.stuka_dive(a.pos.lerp(a.target, 0.6))
		"dive":
			# Over the nose and down, sixty degrees and more.
			_steer(a, a.target - a.pos, delta, 3.4, 92.0)
			if _over(a) < 58.0 or a.t > 5.0:
				_release(a)
				_go(a, "pull")
		"pull":
			var ahead := Vector3(a.fwd.x, 0.0, a.fwd.z).normalized()
			_steer(a, ahead + Vector3.UP * 0.42, delta, 4.0, 74.0)
			if a.t > 3.2:
				_go(a, "out")


## The bomb leaves with the aircraft's speed and falls where the aim, the flak and luck send it.
func _release(a: Craft) -> void:
	if not a.loaded:
		return
	a.loaded = false
	tally["bombs"] += 1
	var off := randf_range(0.0, 1.0)
	var err := 2.0 + 7.0 * off * off + a.shaken * 11.0 + (1.0 - a.hp / a.hp0) * 12.0
	var aim: Vector3 = a.target + Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * err
	aim = battle.terrain.on_ground(battle.clamp_to_map(aim))
	var belly: Node3D = a.node.find_child("Bomb", true, false)
	var from: Vector3 = belly.global_position if belly != null else a.pos + Vector3.DOWN
	var n := Node3D.new()
	add_child(n)
	n.global_position = from
	if belly != null:
		belly.reparent(n, true)
		belly.position = Vector3.ZERO
	var vy := a.vel.y
	var h := maxf(from.y - aim.y, 2.0)
	var fall := (vy + sqrt(vy * vy + 2.0 * 9.81 * h)) / 9.81  # vy is negative in a dive
	fall = maxf(fall, 0.25)
	var v := Vector3((aim.x - from.x) / fall, vy, (aim.z - from.z) / fall)
	var adef: Dictionary = a.item.get("airstrike", {})
	_bombs.append({"node": n, "vel": v, "team": a.team, "item": {"caliber": 250, "struct": float(a.item.get("struct", 2000.0)),
		"he": {"damage": float(adef.get("bomb_dmg", 650.0)), "radius": float(adef.get("bomb_radius", 20.0)), "suppress_radius": float(adef.get("suppress_radius", 52.0))}}})
	if battle.sound != null:
		battle.sound.play("whistle", aim + Vector3(0.0, 14.0, 0.0), -2.0)


func _run_bombs(delta: float) -> void:
	for i in range(_bombs.size() - 1, -1, -1):
		var b: Dictionary = _bombs[i]
		b["vel"].y -= 9.81 * delta
		var n: Node3D = b["node"]
		n.global_position += b["vel"] * delta
		n.look_at(n.global_position + b["vel"], Vector3.UP if absf(b["vel"].normalized().y) < 0.99 else Vector3.RIGHT)
		var p := n.global_position
		if p.y <= battle.terrain.h(p) + 0.2:
			support._land(battle.terrain.on_ground(p), b["item"], b["team"])
			n.queue_free()
			_bombs.remove_at(i)


func _il2(a: Craft, delta: float) -> void:
	var d := _flat(a, a.target)
	match a.state:
		"in":
			_cruise(a, a.target - a.pos + _wobble(a) * d, 52.0, delta, 1.3)
			if d < 270.0:
				_go(a, "run")
		"run":
			var to := a.target + Vector3.UP * 2.0 - a.pos
			_steer(a, to, delta, 1.7)
			var off := a.fwd.angle_to(to)
			if d < 235.0 and d > 62.0 and off < 0.12:
				_il2_fires(a, d, delta)
			if d < 58.0 or _over(a) < 13.0 or a.t > 9.0:
				a.passes += 1
				a.loaded = false
				_go(a, "pull")
		"pull":
			_steer(a, Vector3(a.fwd.x, 0.0, a.fwd.z).normalized() + Vector3.UP * 0.34, delta, 2.6)
			if a.t > 1.8:
				_go(a, "around" if a.passes < 2 and a.hp > a.hp0 * 0.5 else "out")
		"around":
			# Round for a second pass, as the circles of sturmoviks did.
			var w: Vector3 = a.target + a.dir_in * 235.0 + a.dir_in.cross(Vector3.UP) * a.side * 150.0
			if a.t < 4.6:
				_cruise(a, w - a.pos, 56.0, delta, 1.8)
			else:
				_cruise(a, a.target - a.pos, 50.0, delta, 2.1)
				if a.fwd.angle_to(a.target - a.pos) < 0.35 or a.t > 13.0:
					_go(a, "run")


func _il2_fires(a: Craft, d: float, delta: float) -> void:
	a.gun_t -= delta
	var spoil := 2.4 + a.shaken * 9.0
	while a.gun_t <= 0.0:
		a.gun_t += 0.09
		# The strikes walk up to the target and over it.
		var ahead := lerpf(20.0, -22.0, clampf((d - 62.0) / 170.0, 0.0, 1.0))
		var line := Vector3(a.fwd.x, 0.0, a.fwd.z).normalized()
		var aim: Vector3 = battle.terrain.on_ground(battle.clamp_to_map(a.target + line * ahead + line.cross(Vector3.UP) * randfn(0.0, spoil)))
		for s: float in [-1.0, 1.0]:
			var mz := a.node.to_global(Vector3(s * 2.7, -0.22, 3.9 * -1.0))
			if randf() < 0.6:  # not every round in the belt is a tracer
				battle.fx.aa_tracer(mz, aim + Vector3(s * 1.1, 0.0, 0.0), 23.0, 0.0)
			_gun_flame(a, mz, 1.0)
			battle.vfx.flash(mz, Color(1.0, 0.82, 0.42), 2.4, 7.0, 0.06)
		battle.fx.impact(aim, Vector3.UP, "earth")
		battle.sound.cannon(20.0, a.pos)
		battle.blast(aim, {"damage": 95.0, "radius": 4.2, "suppress_radius": 14.0, "struct_power": 110.0, "own_audio": true}, a.team, null)
	var adef: Dictionary = a.item.get("airstrike", {})
	var total := int(adef.get("rockets", 4))
	if a.rockets > 0 and a.passes == 0 and d < 205.0 - 22.0 * float(total - a.rockets):
		var idx := total - a.rockets
		a.rockets -= 1
		var from := a.node.to_global(Vector3((-1.0 if idx % 2 == 0 else 1.0) * (2.75 + 0.5 * float(idx / 2)), -0.7, -2.3))
		var hung: Node3D = a.node.find_child("Rocket%d" % idx, true, false)
		if hung != null:
			from = hung.global_position
			hung.visible = false
		var line := Vector3(a.fwd.x, 0.0, a.fwd.z).normalized()
		var at: Vector3 = battle.terrain.on_ground(battle.clamp_to_map(a.target + line * randfn(0.0, 6.0 + spoil) + line.cross(Vector3.UP) * randfn(0.0, 2.2 + spoil * 0.6)))
		support.spawn_rocket(from, at, {"caliber": 82, "struct": 680,
			"rocket": {"trail_col": [0.88, 0.87, 0.84], "flame": [1.0, 0.55, 0.12]},
			"he": {"damage": float(adef.get("rocket_dmg", 340.0)), "radius": float(adef.get("rocket_radius", 12.0)), "suppress_radius": float(adef.get("suppress_radius", 44.0))}}, a.team, 145.0)


# ---------------------------------------------------------------- fighters

func _fighter_flies(a: Craft, delta: float) -> void:
	if a.state in ["out", "flee"]:
		_cruise(a, -a.dir_in + a.dir_in.cross(Vector3.UP) * a.side * 0.4, 78.0 if a.state == "out" else 30.0, delta, 0.9)
		return
	if a.foe == null or a.foe.dead or not planes.has(a.foe) or a.t > 1.5:
		a.t = 0.0
		a.foe = _pick_foe(a)
	if a.age > a.life and (a.foe == null or a.age > a.life + 25.0):
		_go(a, "out")
		return
	var over := _over(a)
	# Somebody on the tail: break.
	if a.dodge_t > 0.0:
		a.dodge_t -= delta
		var w := a.dodge
		if over < 30.0:
			w.y = maxf(w.y, 0.35)
		_steer(a, w, delta, 1.25)
		return
	for p: Craft in planes:
		if p.foe == a and not p.dead and p.pos.distance_to(a.pos) < 175.0 and p.fwd.dot((a.pos - p.pos).normalized()) > 0.95 and a.fwd.dot(p.fwd) > 0.2:
			if randf() < delta * 1.6:
				a.dodge_t = randf_range(1.1, 2.2)
				a.dodge = (a.fwd.cross(Vector3.UP).normalized() * (1.0 if randf() < 0.5 else -1.0) + a.fwd * 0.25 + Vector3.UP * randf_range(-0.35, 0.65)).normalized()
	if a.foe == null:
		# Nobody about: across the field, low enough to be seen, then home.
		if a.age > 4.0 and _flat(a, a.target) > 150.0 and a.fwd.dot(a.target - a.pos) < 0.0:
			_cruise(a, a.target - a.pos, 48.0, delta, 0.7)
		else:
			_cruise(a, a.fwd if _flat(a, a.target) < 120.0 else a.target - a.pos, 44.0, delta, 0.6)
		return
	var f: Craft = a.foe
	var d := a.pos.distance_to(f.pos)
	var aim := f.pos + f.vel * (d / 560.0)
	if d > 230.0:
		aim = f.pos + f.vel * 0.8 - f.fwd * 40.0 + Vector3.UP * 8.0
	if d < 34.0 or (d < 80.0 and a.fwd.dot(f.fwd) < -0.3):  # too close, or nose to nose
		a.dodge_t = 0.7
		a.dodge = (a.fwd + Vector3.UP * 0.55 + a.fwd.cross(Vector3.UP).normalized() * a.side * 0.6).normalized()
	var want := aim - a.pos
	if over < 26.0:
		want.y = maxf(want.y, want.length() * 0.22)
	elif over > 74.0:
		want.y = minf(want.y, -want.length() * 0.12)
	_steer(a, want, delta, 1.0, float(a.def["v"]) if d > 90.0 else minf(float(a.def["v"]), f.speed + 4.0))
	_fighter_fires(a, f, aim, d, delta)


func _pick_foe(a: Craft) -> Craft:
	var best: Craft = null
	var bs := INF
	for p: Craft in planes:
		if p.team == a.team or p.dead or Vector2(p.pos.x, p.pos.z).length() > battle.MAP_HALF + 280.0:
			continue
		var s := a.pos.distance_to(p.pos)
		if p.state == "flee" and s > 240.0:
			continue
		if p.kind in ["stuka", "il2"]:
			s *= 0.35 if p.loaded else 0.8  # stop the attack first
		if s < bs:
			bs = s
			best = p
	return best


func _fighter_fires(a: Craft, f: Craft, aim: Vector3, d: float, delta: float) -> void:
	a.cool -= delta
	var off := a.fwd.angle_to(aim - a.pos)
	if a.burst <= 0.0:
		if a.cool > 0.0 or d > 215.0 or off > 0.09:
			return
		a.burst = randf_range(0.45, 1.0)
		a.cool = a.burst + randf_range(0.5, 1.2)
	a.burst -= delta
	a.gun_t -= delta
	while a.gun_t <= 0.0:
		a.gun_t += 0.075
		var cal := float(a.def["cal"])
		var mz := a.node.to_global(Vector3(0.28 * (1.0 if randf() < 0.5 else -1.0), 0.25, -3.4))
		var along := a.fwd.slerp((aim - a.pos).normalized(), 0.7)
		var end := mz + along * (d + 60.0) + Vector3(randfn(0.0, 1.0), randfn(0.0, 1.0), randfn(0.0, 1.0)) * d * 0.012
		if randf() < 0.6:
			battle.fx.aa_tracer(mz, end, cal, 0.0)
		_gun_flame(a, mz, 0.7)
		battle.vfx.flash(mz, Color(1.0, 0.84, 0.46), 1.6, 5.0, 0.05)
		if randf() < 0.5:
			if cal >= 15.0:
				battle.sound.cannon(20.0, mz)
			else:
				battle.sound.shot({"name": "DP-28", "type": "mg"}, mz)
		f.shaken = minf(1.0, f.shaken + 0.03)
		if randf() < 0.55 * clampf(1.0 - off / 0.10, 0.0, 1.0) * clampf(1.25 - d / 215.0, 0.0, 1.0):
			battle.vfx.spark(f.pos + Vector3(randf_range(-1.5, 1.5), 0.2, randf_range(-1.5, 1.5)), 0.12, 0.22, f.vel * 0.6 + Vector3.UP * 3.0, Color(1.0, 0.75, 0.35), 3.0)
			hurt(f, (13.0 + cal * 0.8) * (1.0 if f.kind in FIGHTERS else 1.1), str(a.def["name"]))


## The flame at the muzzle of a gun in the wing or the cowling: it stays on the gun.
func _gun_flame(a: Craft, at: Vector3, k: float) -> void:
	battle.vfx.cloud(VfxManager.JET, at, Vector3(0.20, randf_range(0.55, 0.95), 0.20) * k, {"life": 0.06, "col": Color(0.45, 0.32, 0.18), "dense": 3.4,
		"fire": 1.8, "dir": a.fwd, "boil": 8.0, "grain": 3.0, "instant": true, "anchor": a.node, "anchor_off": a.node.to_local(at)})


## The man in the back seat of a Ju 87, an Il-2 or a bomber shoots at whoever is behind.
func _rear_gun(a: Craft, delta: float) -> void:
	if not a.def.has("rear"):
		return
	a.rear_t -= delta
	if a.rear_t > 0.0:
		return
	for p: Craft in planes:
		if p.team == a.team or p.dead or not p.kind in FIGHTERS:
			continue
		var to := p.pos - a.pos
		if to.length() > 170.0 or a.fwd.dot(to.normalized()) > -0.45:
			continue
		a.rear_t = 0.11 if randf() < 0.88 else randf_range(0.7, 1.6)
		var mz := a.node.to_global(Vector3(0.0, 1.35, 1.6))
		battle.fx.aa_tracer(mz, p.pos + Vector3(randfn(0.0, 3.0), randfn(0.0, 2.4), randfn(0.0, 3.0)), 7.9, 0.0)
		if randf() < 0.4:
			battle.sound.shot({"name": "MG 34" if a.team == 0 else "DP-28", "type": "mg"}, mz)
		if randf() < 0.05:
			hurt(p, 11.0, str(a.def["name"]))
		return
	a.rear_t = 0.2


# ---------------------------------------------------------------- fire from the ground

func _flak(a: Craft, delta: float) -> void:
	for fg in battle.field_guns:
		if is_instance_valid(fg) and fg.is_active() and fg.team != a.team and fg.kind in ["flak38", "aa37"]:
			var d: float = fg.global_position.distance_to(a.pos)
			if d < 360.0:
				fg.aim_at_air_target(a.pos + a.vel * clampf(d / 140.0, 0.04, 0.70))
	for tk in battle.active_tanks(1 - a.team):
		if is_instance_valid(tk) and tk.is_spaa() and tk.gun_manned() and tk.gun_state < 2 and tk.roe != 2:
			var d: float = tk.global_position.distance_to(a.pos)
			if d <= float(tk.def.get("aa_range", 380.0)):
				tk.aim_at_air_target(a.pos + a.vel * clampf(d / 140.0, 0.04, 0.70))
	a.flak_t -= delta
	if a.flak_t > 0.0:
		return
	a.flak_t = 0.04
	var dmg := 0.0
	var killer := ""
	var burst := false
	for fg in battle.field_guns:
		if not is_instance_valid(fg) or not fg.is_active() or fg.team == a.team or not fg.kind in ["flak38", "aa37"]:
			continue
		var d: float = fg.global_position.distance_to(a.pos)
		if d >= 360.0:
			continue
		var lead: Vector3 = a.pos + a.vel * clampf(d / 140.0, 0.04, 0.70)
		if not fg.is_aimed_at_air(lead):
			continue
		var cal := float(fg.def.get("gun", {}).get("caliber", 20.0))
		_flak_shot(fg.muzzle_world_position(), lead, cal, 2.6, fg.muzzle_socket)
		dmg += 1.2
		killer = fg.short_name
		burst = true
	for tk in battle.active_tanks(1 - a.team):
		if not is_instance_valid(tk) or not tk.is_spaa() or not tk.gun_manned() or tk.gun_state >= 2 or tk.ammo_total() <= 0 or tk.roe == 2:
			continue
		var d: float = tk.global_position.distance_to(a.pos)
		if d > float(tk.def.get("aa_range", 380.0)):
			continue
		var lead: Vector3 = a.pos + a.vel * clampf(d / 140.0, 0.04, 0.70)
		if not tk.is_aimed_at_air(lead):
			continue
		var cal := float(tk.def.get("gun", {}).get("caliber", 20.0))
		var tips: Array[Vector3] = tk.model.muzzle_world_positions()
		var n := maxi(1, tips.size())
		var many := mini(2, n)
		for k in many:
			var bi := posmod(int(tk._aa_barrel_idx) + k, n)
			_flak_shot(tips[bi], lead, cal, 2.6 if cal >= 30.0 else 3.4, tk.model.muzzle_socket_at(bi))
		tk._aa_barrel_idx = posmod(int(tk._aa_barrel_idx) + many, n)
		dmg += float(tk.def.get("aa_dps", 30.0)) * 0.055
		killer = tk.short_name
		burst = burst or cal >= 20.0
	if dmg <= 0.0:
		return
	a.shaken = minf(1.0, a.shaken + 0.05)
	if burst and randf() < 0.42:
		var fp := a.pos + a.vel * 0.12 + Vector3(randf_range(-1.0, 1.0), randf_range(-0.30, 0.55), randf_range(-1.0, 1.0)).normalized() * randf_range(6.5, 13.0)
		battle.vfx.cloud(VfxManager.PUFF, fp, Vector3.ONE * 1.45, {"col": Color(0.22, 0.22, 0.24), "life": 0.95, "vel": Vector3.ZERO, "dense": 1.65, "fire": 0.0, "grow": 1.55, "instant": true})
		battle.vfx.flash(fp, Color(1.0, 0.84, 0.46), 2.5, 8.0, 0.05)
	hurt(a, dmg, killer)


func _flak_shot(tip: Vector3, lead: Vector3, cal: float, spread: float, socket) -> void:
	var aim := lead + Vector3(randf_range(-spread, spread), randf_range(-spread * 0.65, spread * 0.65), randf_range(-spread, spread))
	var dir := (aim - tip).normalized()
	battle.fx.aa_tracer(tip, aim, cal, 0.0)
	battle.fx.muzzle_flash(tip, dir, socket)
	var w := 0.22 if cal < 12.0 else (0.32 if cal < 30.0 else 0.46)
	battle.vfx.cloud(VfxManager.JET, tip, Vector3(w, w * 4.2, w), {"col": Color(1.0, 0.88, 0.46), "life": 0.11, "dir": dir, "dense": 4.4, "fire": 1.95, "grow": 1.12, "instant": true})
	if randf() < 0.35:
		if cal < 12.0:
			battle.sound.shot({"name": "Maxim", "type": "mg"}, tip)
		else:
			battle.sound.cannon(cal, tip)


# ---------------------------------------------------------------- hit, burning, down

func hurt(a: Craft, dmg: float, by: String) -> void:
	if a.dead:
		return
	a.hp -= dmg
	if a.hp <= 0.0:
		_down(a, by)
	elif (a.hp < a.hp0 * (0.24 if a.kind in FIGHTERS else 0.42) or (a.loaded and a.hp < a.hp0 * 0.65 and randf() < 0.04)) and not a.state in ["flee", "dive", "pull"]:
		# Enough: he jettisons what he carries and goes home on what is left.
		if a.loaded or a.kind in FIGHTERS or a.state in ["in", "run", "around"]:
			if a.loaded:
				tally["turned_back"] += 1
				battle.log_event("%s turned back" % str(a.def["name"]))
				if a.kind in ["stuka", "il2"]:
					_alert("ATTACK BROKEN OFF", "THE AIRCRAFT IS HIT AND TURNS BACK", a.pos, UiKit.C_GOOD if a.team != battle.player_team else UiKit.C_BAD)
			a.loaded = false
			_go(a, "flee")


func _down(a: Craft, by: String) -> void:
	a.dead = true
	a.t = 0.0
	tally["shot_down"] += 1
	var k := randf()
	a.fate = "burst" if k < 0.14 else ("glide" if k < 0.42 else "spin")
	if a.state == "dive":
		a.fate = "spin"
	for i in a.props.size():
		a.props[i].visible = true
		a.discs[i].visible = false
	if a.engine != null:
		a.engine.pitch_scale *= 0.8
	battle.vfx.flash(a.pos, Color(1.0, 0.55, 0.12), 8.0, 32.0, 0.26)
	battle.vfx.cloud(VfxManager.PUFF, a.pos, Vector3.ONE * 3.4, {"col": Color(0.26, 0.22, 0.18), "life": 2.2, "vel": a.vel * 0.2, "dense": 2.6, "fire": 0.88, "grow": 2.0, "instant": true})
	battle.log_event("%s shot down by %s" % [str(a.def["name"]), by])
	_alert("%s SHOT DOWN" % str(a.def["name"]).to_upper(), by.to_upper(), a.pos, UiKit.C_GOOD if a.team != battle.player_team else UiKit.C_BAD)
	if a.fate == "burst":
		battle.sound.explosion(a.pos, true)
		battle.vfx.contextual_explosion(a.pos, "heavy", 0.9)
	elif _over(a) > 30.0 and randf() < 0.7:
		_bail_out(a)


## True once there is nothing left to follow.
func _fall(a: Craft, delta: float) -> bool:
	match a.fate:
		"glide":  # the engine is dead and he holds her as long as he can
			var ahead := Vector3(a.fwd.x, 0.0, a.fwd.z).normalized()
			_steer(a, ahead + Vector3.DOWN * 0.30 + ahead.cross(Vector3.UP) * sin(a.t * 0.8) * 0.12, delta, 0.6, float(a.def["v"]) * 0.7)
		_:
			a.vel.y -= 14.0 * delta
			a.vel *= 1.0 - 0.10 * delta
			a.pos += a.vel * delta
			a.fwd = a.fwd.slerp(a.vel.normalized(), clampf(delta * 2.2, 0.0, 1.0)).normalized()
			a.roll += delta * (3.6 if a.fate == "spin" else 6.0) * a.side
			var up := Vector3.UP if absf(a.fwd.y) < 0.985 else Vector3.RIGHT
			a.node.global_transform = Transform3D(Basis.looking_at(a.fwd, up).rotated(a.fwd, a.roll), a.pos)
	if _over(a) > 0.9 and a.t < 14.0:
		return false
	_crash(a)
	return true


func _crash(a: Craft) -> void:
	var p := Vector3(a.pos.x, battle.terrain.h(a.pos), a.pos.z)
	if a.engine != null:
		a.engine.stop()
	battle.sound.explosion(p, true)
	if (battle.clamp_to_map(p) - Vector3(p.x, 0.0, p.z)).length() > 0.5:
		battle.vfx.contextual_explosion(p, "heavy", 1.2)  # out beyond the field: a flash and smoke
		return
	battle.vfx.contextual_explosion(p, "heavy", 1.55)
	battle.blast(p, {"damage": 240.0, "radius": 11.0, "suppress_radius": 26.0, "struct_power": 520.0, "own_audio": true}, 1 - a.team, null)
	# What is left of her stays where she fell, and burns.
	while _wrecks.size() >= MAX_WRECKS:
		var old: Dictionary = _wrecks.pop_front()
		if is_instance_valid(old["node"]):
			old["node"].queue_free()
	var n := Node3D.new()
	add_child(n)
	var nose := Vector3(a.fwd.x, 0.0, a.fwd.z)
	nose = nose.normalized() if nose.length_squared() > 0.01 else a.dir_in
	n.global_position = p + Vector3(0.0, 0.35 if a.fate == "glide" else 0.0, 0.0)
	var tilt := -0.05 if a.fate == "glide" else -randf_range(0.35, 0.6)
	n.global_basis = Basis.looking_at(nose, Vector3.UP) * Basis(Vector3.RIGHT, tilt) * Basis(Vector3.BACK, a.side * randf_range(0.08, 0.3))
	var inst: Node3D = a.node.get_child(0)
	inst.reparent(n, false)
	inst.transform = Transform3D.IDENTITY
	var burnt: ShaderMaterial = a.mat.duplicate()
	burnt.set_shader_parameter("scorch", 0.55 if a.fate == "glide" else 0.95)
	burnt.set_shader_parameter("dust", 0.5)
	for m: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		if m.name == "Glass" or a.discs.has(m) or str(m.name).begins_with("Rocket") or m.name == "Bomb":
			m.visible = false
		else:
			m.material_override = burnt
	var smoke = battle.fx.smoke_column(n, Vector3(0.0, 0.8, -2.0))
	_wrecks.append({"node": n, "smoke": smoke, "t": 75.0})


func _trail(a: Craft, delta: float) -> void:
	var left := a.hp / a.hp0
	if left > 0.62 and not a.dead:
		return
	var rb = null
	for x in _ribbons:
		if x["craft"] == a:
			rb = x
	if rb == null:
		var mi := MeshInstance3D.new()
		mi.mesh = ImmediateMesh.new()
		mi.material_override = _smoke_paint()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		rb = {"craft": a, "mi": mi, "pts": []}
		_ribbons.append(rb)
	a.smoke_t -= delta
	if a.smoke_t > 0.0:
		return
	a.smoke_t = 0.05
	var dark := clampf(1.0 - left, 0.0, 1.0)
	rb["pts"].append({"p": a.node.to_global(Vector3(0.0, 0.1, -1.0)), "t": 0.0, "k": dark, "f": left < 0.24 or a.dead, "v": Vector3(randf_range(-0.5, 0.5) + 0.8, randf_range(0.3, 1.1), randf_range(-0.5, 0.5))})


static func _smoke_paint() -> ShaderMaterial:
	if _smoke == null:
		_smoke = ShaderMaterial.new()
		_smoke.shader = Shader.new()
		_smoke.shader.code = SMOKE_SHADER
	return _smoke


## The smoke hangs in the air behind them, widens, drifts and thins out, one ribbon to a machine.
func _run_ribbons(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	for i in range(_ribbons.size() - 1, -1, -1):
		var rb: Dictionary = _ribbons[i]
		var pts: Array = rb["pts"]
		for q in pts:
			q["t"] += delta
			q["p"] += q["v"] * delta
		while not pts.is_empty() and pts[0]["t"] > SMOKE_LIFE:
			pts.pop_front()
		var alive: bool = rb["craft"] != null and planes.has(rb["craft"])
		if not alive:
			rb["craft"] = null
		if pts.is_empty() and not alive:
			rb["mi"].queue_free()
			_ribbons.remove_at(i)
			continue
		var im: ImmediateMesh = rb["mi"].mesh
		im.clear_surfaces()
		if pts.size() < 2 or cam == null:
			continue
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		var n := pts.size()
		var run := 0.0
		for k in n:
			var q: Dictionary = pts[k]
			var along: Vector3 = pts[mini(k + 1, n - 1)]["p"] - pts[maxi(k - 1, 0)]["p"]
			var across := along.cross(cam.global_position - q["p"]).normalized()
			var u: float = q["t"] / SMOKE_LIFE
			var w := (0.55 + 3.4 * sqrt(u)) * lerpf(0.65, 1.15, q["k"])
			if k > 0:
				run += q["p"].distance_to(pts[k - 1]["p"])
			var shade := lerpf(0.52, 0.055, q["k"])
			var c := Color(shade, shade * 0.98, shade * 0.95, (1.0 - u) * (1.0 - u) * lerpf(0.55, 0.95, q["k"]) * clampf(float(n - 1 - k) * 0.5 + 0.35, 0.0, 1.0))
			if q["f"] and q["t"] < 0.17:  # the flame streaming back from the engine
				var hot: float = 1.0 - q["t"] / 0.17
				c = c.lerp(Color(1.7, 0.50 + 0.34 * hot, 0.07 + 0.08 * hot, 0.9), minf(1.0, hot * 1.3))
			im.surface_set_color(c)
			im.surface_set_uv(Vector2(run, 0.0))
			im.surface_add_vertex(q["p"] + across * w)
			im.surface_set_color(c)
			im.surface_set_uv(Vector2(run, 1.0))
			im.surface_add_vertex(q["p"] - across * w)
		im.surface_end()


## The rush of an aircraft going over, started so that its loudest moment falls when it is nearest the ear.
func _hear(a: Craft) -> void:
	if battle.sound == null or battle.sound.focus == null or a.dead:
		return
	var ear: Vector3 = battle.sound.focus.global_position
	var to := ear - a.pos
	var near_in := to.dot(a.vel) / maxf(a.vel.length_squared(), 1.0)  # seconds to the closest point
	if a.sang:
		if near_in < -3.0:
			a.sang = false
		return
	if near_in < 0.2 or near_in > 2.1:
		return
	var miss := (a.pos + a.vel * near_in).distance_to(ear)
	if miss > 260.0:
		return
	a.sang = true
	var st = battle.sound.bank.pick_stream("field/plane_pass")
	if st == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = st
	p.bus = "SFX"
	p.unit_size = 60.0
	p.max_distance = 900.0
	p.volume_db = 1.0
	p.pitch_scale = 1.0 if a.kind in FIGHTERS else 0.86
	add_child(p)
	p.global_position = a.pos + a.vel * near_in
	p.finished.connect(p.queue_free)
	p.play(maxf(0.0, 2.2 - near_in))  # the recordings are cut with their peak 2.2 s in


# ---------------------------------------------------------------- the pilot

func _bail_out(a: Craft) -> void:
	tally["chutes"] += 1
	var n := Node3D.new()
	add_child(n)
	n.global_position = a.pos + Vector3.UP * 3.0
	var silk := StandardMaterial3D.new()
	silk.albedo_color = Color(0.74, 0.72, 0.64)
	silk.roughness = 0.9
	silk.cull_mode = BaseMaterial3D.CULL_DISABLED
	var cm := SphereMesh.new()
	cm.radius = 3.2
	cm.height = 2.9
	cm.is_hemisphere = true
	cm.radial_segments = 20
	cm.rings = 6
	var canopy := MeshInstance3D.new()
	canopy.mesh = cm
	canopy.material_override = silk
	canopy.position.y = 6.2
	n.add_child(canopy)
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in 14:
		var g := TAU * i / 14.0
		im.surface_add_vertex(Vector3(cos(g) * 3.15, 6.2, sin(g) * 3.15))
		im.surface_add_vertex(Vector3(cos(g) * 0.16, 1.5, sin(g) * 0.16))
	im.surface_end()
	var lines := MeshInstance3D.new()
	lines.mesh = im
	var lm := StandardMaterial3D.new()
	lm.albedo_color = Color(0.55, 0.53, 0.47)
	lines.material_override = lm
	n.add_child(lines)
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.17, 0.15, 0.12) if a.team == 1 else Color(0.22, 0.23, 0.24)
	cloth.roughness = 0.95
	for part: Array in [[0.17, 0.72, Vector3(0.0, 1.12, 0.0), 0.0], [0.11, 0.24, Vector3(0.0, 1.66, 0.0), 0.0], [0.075, 0.86, Vector3(0.11, 0.42, 0.05), 0.08],
			[0.075, 0.86, Vector3(-0.11, 0.42, -0.04), -0.06], [0.055, 0.62, Vector3(0.22, 1.62, 0.0), -0.35], [0.055, 0.62, Vector3(-0.22, 1.62, 0.0), 0.35]]:
		var cap := CapsuleMesh.new()
		cap.radius = part[0]
		cap.height = maxf(part[1], part[0] * 2.0)
		cap.radial_segments = 10
		cap.rings = 3
		var mi := MeshInstance3D.new()
		mi.mesh = cap
		mi.material_override = cloth
		mi.position = part[2]
		mi.rotation.z = part[3]
		n.add_child(mi)
	_chutes.append({"node": n, "canopy": canopy, "lines": lines, "vel": a.vel * 0.3, "t": 0.0, "down": -1.0, "phase": randf() * TAU})
	battle.log_event("%s: the pilot bailed out" % str(a.def["name"]))


func _run_chutes(delta: float) -> void:
	for i in range(_chutes.size() - 1, -1, -1):
		var c: Dictionary = _chutes[i]
		var n: Node3D = c["node"]
		c["t"] += delta
		if c["down"] >= 0.0:
			c["down"] += delta
			var u := clampf(c["down"] / 2.4, 0.0, 1.0)  # the canopy settles beside him
			c["canopy"].scale = Vector3(1.0 + 0.25 * u, 1.0 - 0.94 * u, 1.0 + 0.1 * u)
			c["canopy"].position = Vector3(3.2 * u, 6.2 * (1.0 - u) + 0.05, 0.0)
			c["lines"].visible = u < 0.15
			if c["down"] > 40.0:
				n.queue_free()
				_chutes.remove_at(i)
			continue
		var open := clampf((c["t"] - 0.5) / 1.1, 0.02, 1.0)
		c["canopy"].scale = Vector3(open, 1.7 - 0.7 * open, open)
		c["lines"].scale = Vector3(open, 1.0, open)
		var v: Vector3 = c["vel"]
		v = v.lerp(Vector3(1.6, lerpf(-22.0, -6.2, open), 0.5), clampf(delta * 1.8, 0.0, 1.0))
		c["vel"] = v
		n.global_position += v * delta
		n.rotation = Vector3(sin(c["t"] * 1.3 + c["phase"]) * 0.13, c["phase"], cos(c["t"] * 1.1) * 0.13)
		if n.global_position.y <= battle.terrain.h(n.global_position):
			n.global_position.y = battle.terrain.h(n.global_position)
			n.rotation = Vector3(0.0, c["phase"], 0.0)
			c["down"] = 0.0


func _alert(title: String, sub: String, at: Vector3, col: Color) -> void:
	if battle.hud != null and battle.hud.has_method("push_alert"):
		battle.hud.push_alert(L.t(title), L.t(sub), at, col, 5.0)
