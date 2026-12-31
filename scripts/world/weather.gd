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
var drizzle := false  # a thin rain out of a grey sky: wet ground, but nobody sees less far
var _ash: CPUParticles3D
var _ash_thick: CPUParticles3D
var _ash_t := 0.0
var living: LivingLight  # sun on its way, clouds, lamps, lightning
var time_key := "DAY"  # DAWN, DAY, DUSK or NIGHT, as the light is
var rain: CPUParticles3D
var snow_fall: CPUParticles3D
var spindrift: CPUParticles3D
var _vignette_layer: CanvasLayer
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


## Rain or winter blizzard flurries & ground spindrift around the camera; dark filmic vignette on bleak fronts.
func dress(camera_rig: Node3D, terrain_mat: Material) -> void:
	_cam_rig = camera_rig
	living = LivingLight.setup(self)
	var is_win := env_ctrl != null and env_ctrl.current_biome == "WINTER"
	if is_win:
		_dress_winter_storm(camera_rig)
	else:
		_ash = _ash_fall(camera_rig, 150, 26.0)
		_ash_thick = _ash_fall(camera_rig, 420, 17.0)
		_ash_thick.emitting = false
		drizzle = not raining and time_key == "DAY" and hash(int(battle.map_seed) + 7) % 5 < 3
	if not raining and not drizzle:
		return
	if terrain_mat is ShaderMaterial:
		terrain_mat.set_shader_parameter("wet", 0.55 if drizzle else 1.0)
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
	rain.amount = 520 if drizzle else 1200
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


## Ash from whatever is burning over there, turning as it comes down: a little of it everywhere, much of it
## when something burns near the place one is looking at.
func _ash_fall(camera_rig: Node3D, many: int, reach: float) -> CPUParticles3D:
	var a := CPUParticles3D.new()
	var flake := ArrayMesh.new()
	var v := PackedVector3Array([Vector3(-0.011, 0, -0.006), Vector3(0.009, 0.004, -0.009), Vector3(0.012, 0, 0.007), Vector3(-0.007, 0.003, 0.01)])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	flake.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	a.mesh = flake
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	a.material_override = m
	var shades := Gradient.new()
	shades.colors = PackedColorArray([Color(0.05, 0.05, 0.05), Color(0.30, 0.30, 0.29)])
	a.color_initial_ramp = shades
	a.amount = many
	a.lifetime = 9.0
	a.preprocess = 9.0
	a.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	a.emission_box_extents = Vector3(reach, 3.0, reach)
	a.direction = Vector3(0.7, -0.6, 0.25)
	a.spread = 22.0
	a.gravity = Vector3.ZERO
	a.initial_velocity_min = 0.7
	a.initial_velocity_max = 1.5
	a.angular_velocity_min = -160.0
	a.angular_velocity_max = 160.0
	a.particle_flag_rotate_y = true
	a.scale_amount_min = 0.6
	a.scale_amount_max = 1.9
	a.local_coords = false
	a.position = Vector3(0.0, 7.0, 0.0)
	a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	camera_rig.add_child(a)
	return a


## Builds wind-driven diagonal snowfall flurries, low ground-hugging spindrift haze, and subtle dark war-film edge vignette.
func _dress_winter_storm(camera_rig: Node3D) -> void:
	# 1. 3D crossed-quad wind-slanted blizzard snow streaks (NEVER edge-on from overhead OR low angle!)
	var fl_img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for py in range(32):
		for px in range(32):
			var nx := (float(px) - 15.5) / 15.5
			var ny := (float(py) - 15.5) / 15.5
			var d := Vector2(nx * 1.15, ny * 0.92).length()
			var a := clampf(pow(maxf(0.0, 1.0 - d), 1.65), 0.0, 1.0)
			fl_img.set_pixel(px, py, Color(1.0, 1.0, 1.0, a))
	var fl_tex := ImageTexture.create_from_image(fl_img)

	var fst := SurfaceTool.new()
	fst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := 0.013; var hh := 0.042  # flakes, not sleet: the wind stretches them a little
	for plane_i in range(2):
		var c0 := Vector3(-hw, -hh, 0.0) if plane_i == 0 else Vector3(0.0, -hh, -hw)
		var c1 := Vector3(hw, -hh, 0.0) if plane_i == 0 else Vector3(0.0, -hh, hw)
		var c2 := Vector3(hw, hh, 0.0) if plane_i == 0 else Vector3(0.0, hh, hw)
		var c3 := Vector3(-hw, hh, 0.0) if plane_i == 0 else Vector3(0.0, hh, -hw)
		fst.set_uv(Vector2(0, 1)); fst.add_vertex(c0)
		fst.set_uv(Vector2(1, 1)); fst.add_vertex(c1)
		fst.set_uv(Vector2(1, 0)); fst.add_vertex(c2)
		fst.set_uv(Vector2(0, 1)); fst.add_vertex(c0)
		fst.set_uv(Vector2(1, 0)); fst.add_vertex(c2)
		fst.set_uv(Vector2(0, 0)); fst.add_vertex(c3)
	var fl_mesh := fst.commit()

	snow_fall = CPUParticles3D.new()
	snow_fall.mesh = fl_mesh
	var fl_mat := StandardMaterial3D.new()
	fl_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fl_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fl_mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	fl_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	fl_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	fl_mat.albedo_texture = fl_tex
	fl_mat.albedo_color = Color(0.88, 0.92, 0.98, 0.62)
	# Nothing right in front of the lens: a flake there covers half a squad.
	fl_mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	fl_mat.distance_fade_min_distance = 5.0
	fl_mat.distance_fade_max_distance = 11.0
	snow_fall.material_override = fl_mat
	snow_fall.particle_flag_align_y = true
	snow_fall.amount = 2600
	snow_fall.lifetime = 2.0
	snow_fall.preprocess = 2.0
	snow_fall.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	snow_fall.emission_box_extents = Vector3(18.0, 9.5, 18.0)
	snow_fall.direction = Vector3(0.84, -0.44, 0.36)
	snow_fall.spread = 9.0
	snow_fall.gravity = Vector3(1.4, -0.6, 0.6)
	snow_fall.initial_velocity_min = 10.5
	snow_fall.initial_velocity_max = 16.0
	snow_fall.scale_amount_min = 0.70
	snow_fall.scale_amount_max = 1.45
	snow_fall.local_coords = false
	snow_fall.position = Vector3(0.0, 12.0, 0.0)
	camera_rig.add_child(snow_fall)

	# 2. Ultra-delicate horizontal wind-stretched spindrift mist streaks (ZERO solid white cotton balls!)
	var sp_img := Image.create(64, 32, false, Image.FORMAT_RGBA8)
	for py in range(32):
		for px in range(64):
			var nx := (float(px) - 31.5) / 31.5
			var ny := (float(py) - 15.5) / 15.5
			var streak_n := 0.78 + 0.22 * sin(float(px) * 0.35 + float(py) * 0.55)
			var d := Vector2(nx * 0.96, ny * 1.15).length()
			var a := clampf(pow(maxf(0.0, 1.0 - d), 2.8) * streak_n, 0.0, 1.0)
			sp_img.set_pixel(px, py, Color(1.0, 1.0, 1.0, a))
	var sp_tex := ImageTexture.create_from_image(sp_img)

	spindrift = CPUParticles3D.new()
	var sp_quad := QuadMesh.new()
	sp_quad.size = Vector2(11.5, 1.35)
	spindrift.mesh = sp_quad
	var sp_mat := StandardMaterial3D.new()
	sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sp_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sp_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	sp_mat.vertex_color_use_as_albedo = true
	sp_mat.albedo_texture = sp_tex
	sp_mat.albedo_color = Color(0.68, 0.74, 0.82, 1.0)
	spindrift.material_override = sp_mat
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.28, 0.72, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.055), Color(1, 1, 1, 0.042), Color(1, 1, 1, 0.0)])
	spindrift.color_ramp = ramp
	spindrift.amount = 42
	spindrift.lifetime = 3.8
	spindrift.preprocess = 3.8
	spindrift.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	spindrift.emission_box_extents = Vector3(26.0, 0.65, 26.0)
	spindrift.direction = Vector3(0.84, 0.02, 0.36)
	spindrift.spread = 6.0
	spindrift.gravity = Vector3.ZERO
	spindrift.initial_velocity_min = 7.5
	spindrift.initial_velocity_max = 11.5
	spindrift.scale_amount_min = 0.75
	spindrift.scale_amount_max = 1.45
	spindrift.local_coords = false
	spindrift.position = Vector3(0.0, 1.4, 0.0)
	camera_rig.add_child(spindrift)

	# 3. Subtle dark cold-slate cinematic lens vignette strictly behind HUD (layer 5 < HUD layer 20)
	if _vignette_layer == null:
		_vignette_layer = CanvasLayer.new()
		_vignette_layer.layer = 5
		var vr := ColorRect.new()
		vr.set_anchors_preset(Control.PRESET_FULL_RECT)
		vr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var vsh := Shader.new()
		vsh.code = """
shader_type canvas_item;
void fragment() {
	vec2 d = (UV - vec2(0.5)) * vec2(1.12, 1.18);
	float vig = smoothstep(0.46, 1.06, length(d)) * 0.30;
	COLOR = vec4(0.015, 0.022, 0.032, vig);
}
"""
		var vmat := ShaderMaterial.new()
		vmat.shader = vsh
		vr.material = vmat
		_vignette_layer.add_child(vr)
		add_child(_vignette_layer)


func display_name() -> String:
	return NAMES[preset]


func _process(delta: float) -> void:
	_t += delta
	_ash_t -= delta
	if _ash_thick != null and _ash_t <= 0.0 and is_instance_valid(_cam_rig):
		_ash_t = 1.0
		_ash_thick.emitting = battle.vfx.fire_near(_cam_rig.global_position, 38.0)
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
	if snow_fall != null or spindrift != null:
		var paused_now := get_tree().paused
		var cam_w: Camera3D = get_viewport().get_camera_3d()
		var gx := _cam_rig.global_position.x if (_cam_rig != null and is_instance_valid(_cam_rig)) else 0.0
		var gz := _cam_rig.global_position.z if (_cam_rig != null and is_instance_valid(_cam_rig)) else 0.0
		var gy := 0.0
		if battle != null and "terrain" in battle and battle.terrain != null:
			gy = float(battle.terrain.height_at(gx, gz))
		if snow_fall != null:
			snow_fall.visible = not paused_now
			if cam_w != null:
				# Center the blizzard emitter directly 11m ahead of the live camera frustum -> visible driving snow at EVERY zoom & pitch!
				var fwd := -cam_w.global_transform.basis.z
				var box_c := cam_w.global_position + fwd * 17.0 - Vector3(6.5, -2.5, 2.8)
				box_c.y = maxf(box_c.y, gy + 4.5)
				snow_fall.emission_box_extents = Vector3(19.0, 9.5, 19.0)
				snow_fall.global_position = box_c
			else:
				snow_fall.global_position = Vector3(gx - 7.0, gy + 9.0, gz - 3.0)
		if spindrift != null:
			spindrift.visible = not paused_now
			var sp_x := lerpf(gx, cam_w.global_position.x, 0.32) if cam_w != null else gx
			var sp_z := lerpf(gz, cam_w.global_position.z, 0.32) if cam_w != null else gz
			spindrift.global_position = Vector3(sp_x - 8.5, gy + 0.72, sp_z - 3.5)
