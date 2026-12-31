class_name LivingLight
extends Node
## The light of a battle does not stand still: the sun goes on along its way and the sky with it, the shade of
## clouds drifts over the field, fires and flares throw shadows that move with them, lamps are lit in the
## dark (blackout lamps on vehicles, an oil lamp behind some windows) and in a storm there is lightning.
## Weather makes it. How much of it casts shadows follows the shadow setting (SHADED).

const COURSE := 1500.0          # seconds of battle for the whole way of the sun (EnvironmentController.WAY)
const SUN_STEP := 2.0
const SHADED := [0, 1, 3]       # fires and flares with shadows at once, by the shadow setting
const SHADE_REACH := 130.0      # nobody sees the shadow of a fire further from the camera than this
const LAMP_OUT := 7.0           # a vehicle that has stood this long puts its lamps out
const WARM := Color(1.0, 0.80, 0.50)

var battle
var ctrl: EnvironmentController
var dark := 0.0                 # 0 by day, 1 in the night: when lamps are lit
var _lamp_at := {}
var _clouds: ShaderMaterial
var _drift := Vector2.ZERO
var _sun_t := 0.0
var _pick_t := 0.0
var _car_t := 0.0
var _shaded: Array = []         # lights that cast shadows now
var _cars := {}                 # vehicle id -> {"tank", "lamps", "spot", "still", "k"}
var _homes: Array = []          # {"b", "light", "k"}
var _bolt: DirectionalLight3D
var _bolt_t := 0.0
var _strokes: Array = []        # [when, how strong]
var _next_bolt := 20.0


static func setup(weather) -> LivingLight:
	var l := LivingLight.new()
	l.name = "LivingLight"
	l.battle = weather.battle
	l.ctrl = weather.env_ctrl
	l.process_mode = Node.PROCESS_MODE_PAUSABLE
	weather.add_child(l)
	return l


func _ready() -> void:
	_lamp_at = JSON.parse_string(FileAccess.get_file_as_string("res://data/vehicle_lamps.json"))
	_make_clouds()
	_step_sun()
	_choose_homes()


func course() -> float:
	return clampf(float(battle.sim_time) / COURSE, 0.0, 1.0)


# ---------------------------------------------------------------- sun and clouds

func _step_sun() -> void:
	var k := course()
	ctrl.advance(k)
	match ctrl.current_time:
		"NIGHT": dark = 1.0
		"DUSK": dark = smoothstep(0.15, 0.7, k)
		"DAWN": dark = 1.0 - smoothstep(0.0, 0.25, k)
		_: dark = 0.0
	if _clouds != null:
		var deep: float = {"DAY": 0.30, "DAWN": 0.24, "DUSK": 0.24, "NIGHT": 0.15}.get(ctrl.current_time, 0.3)
		if battle.weather.raining:
			deep = 0.16  # one closed ceiling
		elif ctrl.current_biome == "WINTER":
			deep = 0.18
		_clouds.set_shader_parameter("deep", deep)
		_clouds.set_shader_parameter("gleam", deep * 0.42)


func _make_clouds() -> void:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = int(battle.map_seed)
	n.frequency = 0.011
	n.fractal_octaves = 4
	n.domain_warp_enabled = true
	n.domain_warp_amplitude = 24.0
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.generate_mipmaps = true
	tex.noise = n
	_clouds = ShaderMaterial.new()
	_clouds.shader = load("res://assets/shaders/cloud_shade.gdshader")
	_clouds.render_priority = -120  # over the ground and what stands on it, under smoke, water and signs
	_clouds.set_shader_parameter("banks", tex)
	var q := QuadMesh.new()
	q.size = Vector2(2.0, 2.0)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = _clouds
	mi.custom_aabb = AABB(Vector3.ONE * -5000.0, Vector3.ONE * 10000.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# ---------------------------------------------------------------- fires that throw shadows

## The strongest fires near the camera cast shadows. One that has them keeps them until another is clearly
## stronger, and shadows come and go softly.
func _pick_fires(delta: float) -> void:
	var tier := clampi(int(Settings.video.get("shadows", 2)), 0, 2)
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var seen := []
	for l: OmniLight3D in battle.vfx.glowing():
		var d := l.global_position.distance_to(cam.global_position)
		if d > SHADE_REACH + l.omni_range or l.light_energy < 0.3 or not cam.is_position_in_frustum(l.global_position) and d > l.omni_range * 2.5:
			continue
		seen.append([l.light_energy * l.omni_range / maxf(d, 8.0) * (1.6 if l in _shaded else 1.0), l])
	seen.sort_custom(func(a, b): return a[0] > b[0])
	var chosen := seen.slice(0, SHADED[tier]).map(func(e): return e[1])
	for l in _shaded.duplicate():
		if not is_instance_valid(l):
			_shaded.erase(l)
		elif not l in chosen:
			l.shadow_opacity = maxf(0.0, l.shadow_opacity - delta * 2.0)
			if l.shadow_opacity <= 0.0 or tier == 0:
				l.shadow_enabled = false
				_shaded.erase(l)
	for l in chosen:
		if not l in _shaded:
			l.omni_shadow_mode = OmniLight3D.SHADOW_CUBE
			l.shadow_bias = 0.05
			l.shadow_normal_bias = 1.2
			l.shadow_blur = 1.6
			l.shadow_opacity = 0.0
			l.shadow_enabled = true
			_shaded.append(l)
		l.shadow_opacity = minf(0.92, l.shadow_opacity + delta * 2.0)


# ---------------------------------------------------------------- lamps in the dark

## Blackout lamps: a slit of light at the lamp itself and a weak pool on the road ahead. Lit on the march, out
## as soon as there is an enemy to shoot at, or when the vehicle has stood for a while.
func _tend_cars(delta: float) -> void:
	for t in battle.tanks:
		if not is_instance_valid(t) or t.model == null or not is_instance_valid(t.model) or not _lamp_at.has(str(t.def.get("model", ""))):
			continue
		var id: int = t.get_instance_id()
		var on: bool = dark > 0.3 and t.state == "active" and not t.on_fire and t.target == null and t.crew_alive() > 0
		if not _cars.has(id):
			if not on or not t.is_moving() or t.model.body == null:
				continue
			_cars[id] = _fit_lamps(t)
		var c: Dictionary = _cars[id]
		c["still"] = 0.0 if t.is_moving() else c["still"] + delta
		c["k"] = move_toward(c["k"], 1.0 if on and c["still"] < LAMP_OUT else 0.0, delta * 2.5)
	for id in _cars.keys():
		var c: Dictionary = _cars[id]
		if not is_instance_valid(c["spot"]):
			_cars.erase(id)
			continue
		c["spot"].visible = c["k"] > 0.01
		c["spot"].light_energy = 5.0 * c["k"]
		for g in c["lamps"]:
			if is_instance_valid(g):
				g.visible = c["k"] > 0.01


static var _slit: Mesh


func _fit_lamps(t) -> Dictionary:
	if _slit == null:
		var q := QuadMesh.new()
		q.size = Vector2(0.11, 0.026)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(2.6, 2.0, 1.15)
		q.material = m
		_slit = q
	var glows := []
	var mid := Vector3.ZERO
	var at: Array = _lamp_at[str(t.def["model"])]
	for p in at:
		var g := MeshInstance3D.new()
		g.mesh = _slit
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.position = Vector3(p[0], p[1], p[2] - 0.012)
		g.rotation.y = PI
		t.model.body.add_child(g)
		glows.append(g)
		mid += g.position / at.size()
	var s := SpotLight3D.new()
	s.light_color = WARM
	s.spot_range = 13.0
	s.spot_angle = 31.0
	s.spot_angle_attenuation = 1.4
	s.spot_attenuation = 1.1
	s.light_specular = 0.2
	s.distance_fade_enabled = true
	s.distance_fade_begin = 120.0
	s.distance_fade_length = 30.0
	s.position = mid + Vector3(0.0, 0.0, -0.1)
	s.rotation.x = deg_to_rad(-11.0)
	t.model.body.add_child(s)
	return {"tank": t, "lamps": glows, "spot": s, "still": 0.0, "k": 0.0}


## Three houses in ten have somebody at home with a lamp lit.
func _choose_homes() -> void:
	if battle.structures == null:
		return
	for b in battle.structures.buildings:
		if b.shell == null or b.model_key in ["", "kolkhoz_barn", "church_01"]:
			continue
		if absi(hash(Vector2i(b.position.x * 10.0, b.position.z * 10.0))) % 10 >= 3:
			continue
		var panes: Array = b.openings.filter(func(o): return o[1] < 0.8)
		if panes.is_empty():
			continue
		var at: Vector2 = panes[0][0]
		var l := OmniLight3D.new()
		l.light_color = WARM
		l.omni_range = 4.2
		l.omni_attenuation = 1.3
		l.light_specular = 0.1
		l.visible = false
		l.distance_fade_enabled = true
		l.distance_fade_begin = 110.0
		l.distance_fade_length = 30.0
		add_child(l)
		l.global_position = Vector3(at.x, b.floor_y + 1.1, at.y).lerp(Vector3(b.position.x, b.floor_y + 1.1, b.position.z), 0.12)
		_homes.append({"b": b, "light": l, "k": 0.0, "out": false, "seed": randf() * 100.0})


## A shell close by and the lamp goes out for good.
func startle(at: Vector3) -> void:
	for h in _homes:
		if not h["out"] and is_instance_valid(h["b"]) and h["b"].position.distance_to(at) < 48.0:
			h["out"] = true


func _tend_homes(delta: float) -> void:
	for h in _homes:
		var b = h["b"]
		if h["out"] and h["k"] <= 0.0:
			continue
		if not is_instance_valid(b) or b.wreck != null or b.burning or b.burnt:
			h["out"] = true
		var was: float = h["k"]
		h["k"] = move_toward(was, 0.0 if h["out"] else smoothstep(0.1, 0.6, dark), delta * 1.6)
		if h["k"] <= 0.0 and was <= 0.0:
			continue
		var live: float = h["k"] * (0.94 + 0.06 * sin(Time.get_ticks_msec() * 0.004 + h["seed"]))
		h["light"].visible = h["k"] > 0.0
		h["light"].light_energy = 0.85 * live
		if is_instance_valid(b) and is_instance_valid(b.shell):
			b.shell.set_instance_shader_parameter("lamp", live)


# ---------------------------------------------------------------- lightning

## A storm: two or three strokes in one flash, and the thunder rolls in seconds later (AmbienceController.storm).
func strike() -> void:
	if _bolt == null:
		_bolt = DirectionalLight3D.new()
		_bolt.light_color = Color(0.74, 0.82, 1.0)
		_bolt.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
		_bolt.shadow_opacity = 0.9
		add_child(_bolt)
	_bolt.shadow_enabled = int(Settings.video.get("shadows", 2)) >= 2
	_bolt.rotation_degrees = Vector3(randf_range(-62.0, -38.0), randf() * 360.0, 0.0)
	_bolt_t = 0.0
	_strokes = [[0.0, randf_range(0.5, 0.8)], [randf_range(0.09, 0.14), 1.0]]
	if randf() < 0.5:
		_strokes.append([randf_range(0.26, 0.40), randf_range(0.35, 0.6)])


func _storm(delta: float) -> void:
	_next_bolt -= delta
	if _next_bolt <= 0.0:
		_next_bolt = randf_range(22.0, 70.0)
		strike()
		if battle.sound != null and battle.sound.ambience != null:
			battle.sound.ambience.storm(randf_range(1.4, 4.5))
	if _strokes.is_empty():
		return
	_bolt_t += delta
	var k := 0.0
	for s in _strokes:
		if _bolt_t >= s[0]:
			k = maxf(k, s[1] * exp(-(_bolt_t - s[0]) * 9.0))
	if _bolt_t > 0.9:
		_strokes = []
		k = 0.0
	var night := ctrl.current_time == "NIGHT"
	_bolt.visible = k > 0.01
	_bolt.light_energy = k * (1.1 if night else 1.15)
	ctrl.env.background_energy_multiplier = 1.0 + k * (3.5 if night else 0.9)


# ----------------------------------------------------------------

func _process(delta: float) -> void:
	if battle == null or battle.vfx == null:
		return
	_sun_t -= delta
	if _sun_t <= 0.0:
		_sun_t = SUN_STEP
		_step_sun()
	var wind: Vector3 = battle.vfx.get_wind_vector()
	_drift += Vector2(wind.x, wind.z) * 1.7 * delta
	_clouds.set_shader_parameter("drift", _drift)
	_pick_t += delta
	if _pick_t >= 0.1:
		_pick_fires(_pick_t)
		_pick_t = 0.0
	_car_t += delta
	if _car_t >= 0.1:
		if dark > 0.0 or not _cars.is_empty():
			_tend_cars(_car_t)
		if dark > 0.0:
			_tend_homes(_car_t)
		_car_t = 0.0
	if battle.weather.raining and ctrl.current_biome != "WINTER":
		_storm(delta)
