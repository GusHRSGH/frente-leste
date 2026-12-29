class_name Weather
extends Node
## Time of day and weather: sky, sun, fog, rain, and how far men can see.
## Presets: 1 golden evening, 2 misty morning (the mist lifts as the battle goes on),
## 3 overcast with rain. 0 = pick one at random.

const NAMES := ["Random", "Golden evening", "Misty morning", "Overcast and rain", "Moonlit night"]

var battle
var preset := 1
var env: Environment
var sun: DirectionalLight3D
var sky_mat: ProceduralSkyMaterial
var env_ctrl: EnvironmentController = null
## Multiplies every spotting range (mist and rain hide men).
var visibility := 1.0
var raining := false
var time_key := "DAY"  # DAWN, DAY, DUSK or NIGHT, as the light is
var rain: CPUParticles3D
var _t := 0.0
var _lift_logged := false
var _fog0 := 0.0
var _fog1 := 0.0
var _vis0 := 1.0
var _vis1 := 1.0
var _lift_time := 0.0
var _cam_rig: Node3D = null


static func pick(choice: int) -> int:
	if choice >= 1 and choice <= 4:
		return choice
	return randi_range(1, 3)


func setup(parent: Node, choice: int) -> void:
	preset = pick(choice)
	env = Environment.new()
	sky_mat = ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	var we := WorldEnvironment.new()
	we.environment = env
	parent.add_child(we)
	sun = DirectionalLight3D.new()
	parent.add_child(sun)

	env_ctrl = EnvironmentController.new()
	env_ctrl.bind(env, sky_mat, sun)

	# Resolve Time-of-Day & Biome from generated MapBlueprint if present, else map classic preset
	time_key = "DAY"
	var biome_key := "SUMMER"  # June to August 1941
	var is_rain := false
	if battle != null and "terrain" in battle and battle.terrain != null and battle.terrain.blueprint != null:
		time_key = str(battle.terrain.blueprint.params.get("time", "DAY")).to_upper()
		biome_key = str(battle.terrain.blueprint.params.get("biome", "AUTUMN")).to_upper()
		if preset == 3 or str(battle.map_id) == "rasputitsa_1941":
			is_rain = true
		elif preset == 4:
			time_key = "NIGHT"
	else:
		match preset:
			1:
				time_key = "DAY"
			2:
				time_key = "DAWN"
			3:
				time_key = "DUSK"
				is_rain = true
			4:
				time_key = "NIGHT"
	raining = is_rain
	visibility = 0.44 if time_key == "NIGHT" else (0.82 if is_rain else 1.0)
	env_ctrl.apply_in_game(time_key, biome_key, is_rain)
	# Automatically activate authentic 1941-42 Winter Whitewash on all vehicles/guns & snow smocks on infantry!
	var is_win := biome_key == "WINTER"
	var tm_scr := load("res://scripts/vehicles/tank_model.gd")
	if tm_scr != null:
		tm_scr.set_winter_whitewash(0.92 if is_win else 0.0)
	var bm_scr := load("res://scripts/units/body_mesh.gd")
	if bm_scr != null:
		bm_scr.set_winter_coat(0.88 if is_win else 0.0)
	_fog0 = env.fog_density
	_fog1 = _fog0
	_lift_time = 0.0


## Public helper to switch time/biome presets at runtime (e.g. from Map Generator or debug)
func apply_preset(hour_key: String, biome_key: String = "AUTUMN", is_rain: bool = false) -> void:
	if env_ctrl != null:
		time_key = hour_key.to_upper()
		raining = is_rain
		visibility = 0.44 if time_key == "NIGHT" else (0.82 if is_rain else 1.0)
		env_ctrl.apply_in_game(time_key, biome_key, is_rain)
		var is_win := biome_key.to_upper() == "WINTER"
		var tm_scr := load("res://scripts/vehicles/tank_model.gd")
		if tm_scr != null:
			tm_scr.set_winter_whitewash(0.92 if is_win else 0.0)
		var bm_scr := load("res://scripts/units/body_mesh.gd")
		if bm_scr != null:
			bm_scr.set_winter_coat(0.88 if is_win else 0.0)
		if battle != null and battle.terrain != null and battle.terrain.get("material") is ShaderMaterial:
			(battle.terrain.material as ShaderMaterial).set_shader_parameter("wet", 1.0 if is_rain else 0.0)


func _sun_dir(elevation: float, azimuth: float) -> void:
	# azimuth 0 = light coming from the west (from the German side), 180 = from the east.
	sun.rotation_degrees = Vector3(-elevation, 90.0 - azimuth, 0.0)


func _evening() -> void:
	_sun_dir(13.0, 10.0)
	sun.light_color = Color(1.0, 0.84, 0.66)
	sun.light_energy = 1.4
	sky_mat.sky_top_color = Color(0.30, 0.40, 0.58)
	sky_mat.sky_horizon_color = Color(0.96, 0.66, 0.40)
	sky_mat.ground_horizon_color = Color(0.70, 0.52, 0.38)
	sky_mat.ground_bottom_color = Color(0.18, 0.16, 0.13)
	sky_mat.sky_curve = 0.12
	sky_mat.sun_angle_max = 8.0
	env.ambient_light_color = Color(0.45, 0.52, 0.66)
	env.ambient_light_energy = 0.6
	env.ambient_light_sky_contribution = 0.25
	env.fog_light_color = Color(0.74, 0.66, 0.58)
	env.fog_density = 0.0008
	env.adjustment_saturation = 1.15
	env.adjustment_contrast = 1.08
	visibility = 1.0
	_fog0 = env.fog_density
	_fog1 = _fog0


func _morning() -> void:
	_sun_dir(9.0, 175.0)
	sun.light_color = Color(0.98, 0.90, 0.80)
	sun.light_energy = 0.75
	sky_mat.sky_top_color = Color(0.52, 0.60, 0.70)
	sky_mat.sky_horizon_color = Color(0.86, 0.86, 0.84)
	sky_mat.ground_horizon_color = Color(0.80, 0.80, 0.78)
	sky_mat.ground_bottom_color = Color(0.30, 0.31, 0.30)
	sky_mat.sky_curve = 0.2
	sky_mat.sun_angle_max = 14.0
	env.ambient_light_energy = 0.75
	env.fog_light_color = Color(0.80, 0.82, 0.83)
	env.fog_sun_scatter = 0.25
	env.fog_density = 0.0020
	env.fog_sky_affect = 0.8
	env.fog_height = 4.0
	env.fog_height_density = 0.012
	env.adjustment_saturation = 0.8
	env.adjustment_contrast = 1.0
	# The mist burns off over the first minutes.
	_fog0 = 0.0020
	_fog1 = 0.0010
	_vis0 = 0.55
	_vis1 = 0.95
	_lift_time = 300.0
	visibility = _vis0


func _rain() -> void:
	_sun_dir(55.0, 60.0)
	sun.light_color = Color(0.80, 0.84, 0.92)
	sun.light_energy = 0.6
	sun.shadow_opacity = 0.6
	sky_mat.sky_top_color = Color(0.30, 0.32, 0.35)
	sky_mat.sky_horizon_color = Color(0.50, 0.52, 0.54)
	sky_mat.ground_horizon_color = Color(0.45, 0.46, 0.47)
	sky_mat.ground_bottom_color = Color(0.18, 0.19, 0.19)
	sky_mat.sun_angle_max = 0.0
	sky_mat.sun_curve = 0.0
	env.ambient_light_energy = 0.75
	env.fog_light_color = Color(0.46, 0.48, 0.51)
	env.fog_density = 0.0022
	env.fog_sky_affect = 0.9
	env.adjustment_saturation = 0.85
	env.adjustment_contrast = 1.12
	visibility = 0.75
	_fog0 = env.fog_density
	_fog1 = _fog0
	raining = true


## Rain falls around the camera; wet ground is darker and shinier.
func dress(camera_rig: Node3D, terrain_mat: Material) -> void:
	_cam_rig = camera_rig
	if not raining:
		return
	if terrain_mat is ShaderMaterial:
		terrain_mat.set_shader_parameter("wet", 1.0)
	elif terrain_mat is StandardMaterial3D:
		terrain_mat.albedo_color = Color(0.85, 0.86, 0.88)
		terrain_mat.roughness = 0.55
		terrain_mat.metallic_specular = 0.6
	rain = CPUParticles3D.new()
	var drop := BoxMesh.new()
	drop.size = Vector3(0.0025, 0.26, 0.0025)
	rain.mesh = drop
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.75, 0.80, 0.86, 0.075)
	rain.material_override = m
	rain.amount = 1200
	rain.lifetime = 1.4
	rain.preprocess = 1.4
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(52.0, 1.0, 52.0)
	rain.direction = Vector3(0.35, -1.0, 0.12)
	rain.spread = 2.0
	rain.gravity = Vector3.ZERO
	rain.initial_velocity_min = 24.0
	rain.initial_velocity_max = 28.0
	rain.local_coords = false
	rain.position = Vector3(0.0, 28.0, 0.0)
	camera_rig.add_child(rain)


func display_name() -> String:
	return NAMES[preset]


func _process(delta: float) -> void:
	_t += delta
	if env_ctrl != null and _cam_rig != null and is_instance_valid(_cam_rig) and "distance" in _cam_rig:
		var m_half := 150.0
		if battle != null and "terrain" in battle and battle.terrain != null:
			m_half = float(battle.terrain.HALF)
		env_ctrl.update_for_camera(float(_cam_rig.distance), m_half)
	if _lift_time > 0.0:
		var k := clampf(_t / _lift_time, 0.0, 1.0)
		k = k * k * (3.0 - 2.0 * k)
		env.fog_density = lerpf(_fog0, _fog1, k)
		env.fog_height_density = lerpf(0.012, 0.0, k)
		visibility = lerpf(_vis0, _vis1, k)
		sun.light_energy = lerpf(0.75, 1.05, k)
		if k > 0.5 and not _lift_logged and battle != null:
			_lift_logged = true
			battle.log_event("The morning mist is lifting")
	if rain != null:
		# Hide rain streaks while paused so white vertical lines never freeze in mid-air
		rain.visible = not get_tree().paused
		# Keep the rain over what the camera looks at, at any zoom.
		var cam: Camera3D = get_viewport().get_camera_3d()
		if cam != null:
			var ground: float = rain.get_parent().global_position.y
			var top := maxf(cam.global_position.y, ground + 20.0)
			var h := top - ground
			rain.emission_box_extents = Vector3(55.0, h * 0.5, 55.0)
			rain.global_position = Vector3(rain.get_parent().global_position.x, ground + h * 0.5 + 12.0, rain.get_parent().global_position.z)
