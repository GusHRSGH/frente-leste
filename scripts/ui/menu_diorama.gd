class_name MenuDiorama
extends Node3D
## Live 3D Main Menu diorama scene (Defilade-inspired realistic military miniature aesthetic):
## - Telephoto camera (FOV 23 deg, pitch ~35 deg) with subtle breathing & tilt-shift DoF
## - Asymmetric composition (focal trench at ~58% horizontal, leaving left third dark for UI)
## - Horseshoe defensive trench lined with timber planks, exterior sandbags, radio mast,
##   warm flickering lantern, animated idle AI soldiers, winding communication trench,
##   dense swaying golden-hour grass, and framing Poly Haven trees.

@export var camera_fov := 23.0
@export var camera_pitch_deg := 34.5
@export var dof_focus_dist := 25.5
@export var dof_blur_amount := 0.22

var _cam: Camera3D
var _lantern: OmniLight3D
var _soldiers: Array = []
var _t := 0.0
var _cam_base_pos := Vector3(-1.4, 14.8, 20.6)
var _cam_target := Vector3(-1.8, 0.3, -0.5)


func _ready() -> void:
	_setup_env_and_lights()
	_build_ground_and_trench()
	_build_sandbags_and_mast()
	_spawn_soldiers()
	_build_grass_and_trees()
	_setup_camera()


func _setup_env_and_lights() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.11, 0.14, 0.19)
	sm.sky_horizon_color = Color(0.42, 0.31, 0.20)
	sm.ground_bottom_color = Color(0.08, 0.09, 0.07)
	sm.ground_horizon_color = Color(0.22, 0.18, 0.13)
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.32, 0.25, 0.18)
	env.fog_density = 0.012
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.18

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	# Low grazing golden-hour sun casting long cool shadows
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.78, 0.48)
	sun.light_energy = 2.15
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.directional_shadow_max_distance = 80.0
	sun.rotation_degrees = Vector3(-15.0, -52.0, 0.0)
	add_child(sun)

	# Warm lantern inside the horseshoe trench edge for dramatic focal contrast
	_lantern = OmniLight3D.new()
	_lantern.light_color = Color(1.0, 0.62, 0.26)
	_lantern.light_energy = 3.2
	_lantern.omni_range = 6.8
	_lantern.omni_attenuation = 1.6
	_lantern.shadow_enabled = true
	_lantern.position = Vector3(-0.9, 0.65, 1.35)
	add_child(_lantern)


func _build_ground_and_trench() -> void:
	# Undulating 80x80m terrain mesh with carved horseshoe dugout + winding communication trench
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 64
	var half := 32.0
	var step := (half * 2.0) / float(n)
	var h_fn := func(x: float, z: float) -> float:
		var y := sin(x * 0.12) * 0.28 + cos(z * 0.15) * 0.22
		# Main circular/horseshoe dugout at (0.6, 0.2), radius ~2.6m
		var d_pit := Vector2(x - 0.6, z - 0.2).length()
		if d_pit < 3.1:
			y -= 1.05 * (1.0 - smoothstep(1.9, 3.1, d_pit))
		elif d_pit < 4.5:
			y += 0.28 * (1.0 - absf(d_pit - 3.7) / 0.8)
		# Winding communication trench snaking back-left into the blurred distance
		if z < -1.2 and z > -26.0:
			var tx := 0.6 + sin(z * 0.22) * 2.8 + (z + 1.2) * 0.18
			var dt := absf(x - tx)
			if dt < 1.35:
				y -= 0.95 * (1.0 - smoothstep(0.6, 1.35, dt))
			elif dt < 2.4:
				y += 0.22 * (1.0 - absf(dt - 1.85) / 0.55)
		return y

	var verts: Array = []
	for iz in range(n + 1):
		var row: Array = []
		var wz := -half + float(iz) * step
		for ix in range(n + 1):
			var wx := -half + float(ix) * step
			row.append(Vector3(wx, h_fn.call(wx, wz), wz))
		verts.append(row)

	for iz in range(n):
		for ix in range(n):
			var v00: Vector3 = verts[iz][ix]
			var v10: Vector3 = verts[iz][ix + 1]
			var v01: Vector3 = verts[iz + 1][ix]
			var v11: Vector3 = verts[iz + 1][ix + 1]
			for tri in [[v00, v10, v11], [v00, v11, v01]]:
				for v: Vector3 in tri:
					var dirt := clampf((-v.y + 0.05) * 1.1, 0.0, 1.0)
					var col := Color(0.28, 0.30, 0.16).lerp(Color(0.14, 0.11, 0.08), dirt)
					st.set_color(col)
					st.set_uv(Vector2(v.x * 0.2, v.z * 0.2))
					st.add_vertex(v)
	st.generate_normals()

	var gmat := StandardMaterial3D.new()
	gmat.vertex_color_use_as_albedo = true
	gmat.roughness = 0.96
	if ResourceLoader.exists("res://assets/textures/world/steppe_meadow_01.jpg"):
		gmat.albedo_texture = load("res://assets/textures/world/steppe_meadow_01.jpg")
	var gmi := MeshInstance3D.new()
	gmi.mesh = st.commit()
	gmi.material_override = gmat
	add_child(gmi)

	# Interior timber revetment planks & posts lining the horseshoe dugout
	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.28, 0.20, 0.13)
	wood_mat.roughness = 0.92
	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.16, 1.25, 0.16)
	var plank_mesh := BoxMesh.new()
	plank_mesh.size = Vector3(0.68, 0.22, 0.08)
	var pit_c := Vector3(0.6, -0.55, 0.2)
	for k in range(22):
		var ang := -0.35 + (TAU - 0.95) * float(k) / 21.0
		var pos := pit_c + Vector3(cos(ang) * 2.25, 0.0, sin(ang) * 2.25)
		var post := MeshInstance3D.new()
		post.mesh = post_mesh
		post.material_override = wood_mat
		post.position = pos
		post.rotation.y = -ang
		add_child(post)
		for row in range(3):
			var pl := MeshInstance3D.new()
			pl.mesh = plank_mesh
			pl.material_override = wood_mat
			pl.position = pit_c + Vector3(cos(ang) * 2.32, -0.35 + row * 0.28, sin(ang) * 2.32)
			pl.rotation.y = -ang + PI * 0.5
			add_child(pl)


func _build_sandbags_and_mast() -> void:
	var bag_mat := StandardMaterial3D.new()
	bag_mat.albedo_color = Color(0.50, 0.44, 0.32)
	bag_mat.roughness = 0.95
	var bag_mesh := BoxMesh.new()
	bag_mesh.size = Vector3(0.62, 0.20, 0.34)
	var pit_c := Vector3(0.6, 0.12, 0.2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1941
	for layer in range(2):
		for k in range(24):
			var ang := -0.35 + (TAU - 0.95) * float(k) / 23.0 + layer * 0.11
			var rad := 2.75 + layer * 0.14 + rng.randf_range(-0.08, 0.08)
			var bag := MeshInstance3D.new()
			bag.mesh = bag_mesh
			bag.material_override = bag_mat
			bag.position = pit_c + Vector3(cos(ang) * rad, layer * 0.19, sin(ang) * rad)
			bag.rotation = Vector3(rng.randf_range(-0.06, 0.06), -ang + PI * 0.5 + rng.randf_range(-0.1, 0.1), rng.randf_range(-0.05, 0.05))
			add_child(bag)

	# Central radio/field-phone mast & crossbars
	var metal_mat := StandardMaterial3D.new()
	metal_mat.albedo_color = Color(0.32, 0.33, 0.31)
	metal_mat.metallic = 0.35
	metal_mat.roughness = 0.65
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.035
	pm.bottom_radius = 0.055
	pm.height = 4.2
	pole.mesh = pm
	pole.material_override = metal_mat
	pole.position = Vector3(0.85, 1.2, -0.15)
	add_child(pole)
	for h in [2.35, 2.85]:
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.85, 0.04, 0.04)
		bar.mesh = bm
		bar.material_override = metal_mat
		bar.position = Vector3(0.85, h, -0.15)
		bar.rotation.y = 0.45
		add_child(bar)

	# Glowing lantern prop on trench lip
	var lmesh := CylinderMesh.new()
	lmesh.top_radius = 0.09
	lmesh.bottom_radius = 0.11
	lmesh.height = 0.24
	var lmat := StandardMaterial3D.new()
	lmat.albedo_color = Color(1.0, 0.72, 0.30)
	lmat.emission_enabled = true
	lmat.emission = Color(1.0, 0.58, 0.20)
	lmat.emission_energy_multiplier = 3.5
	var lmi := MeshInstance3D.new()
	lmi.mesh = lmesh
	lmi.material_override = lmat
	lmi.position = Vector3(-0.9, 0.35, 1.35)
	add_child(lmi)


func _spawn_soldiers() -> void:
	# Place 4 of our AI 3D rigged soldiers idling inside the horseshoe trench
	var spots := [
		["res://assets/models/soldiers/su_officer.glb", Vector3(0.25, -0.82, 0.55), 0.7],
		["res://assets/models/soldiers/su_rifleman.glb", Vector3(1.45, -0.82, 0.75), -0.6],
		["res://assets/models/soldiers/su_rifleman_pilotka.glb", Vector3(-0.25, -0.82, -0.45), 2.1],
		["res://assets/models/soldiers/su_medic.glb", Vector3(1.15, -0.82, -0.75), -2.2],
	]
	for sp in spots:
		if not ResourceLoader.exists(sp[0]):
			continue
		var ps: PackedScene = load(sp[0])
		if ps == null:
			continue
		var inst := ps.instantiate() as Node3D
		inst.position = sp[1]
		inst.rotation.y = sp[2]
		add_child(inst)
		_soldiers.append({"node": inst, "base_y": float(sp[1].y), "base_yaw": float(sp[2]), "phase": _soldiers.size() * 1.7})


func _build_grass_and_trees() -> void:
	# Dense tall swaying golden-hour grass framing the trench
	var sc := Scenery.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4141
	var xforms: Array = []
	var colors: Array = []
	var c_base := Color(0.22, 0.25, 0.11)
	var c_gold := Color(0.54, 0.45, 0.19)
	for _i in range(8500):
		var x := rng.randf_range(-24.0, 24.0)
		var z := rng.randf_range(-22.0, 18.0)
		if Vector2(x - 0.6, z - 0.2).length() < 3.2:
			continue
		if z < -1.2 and absf(x - (0.6 + sin(z * 0.22) * 2.8 + (z + 1.2) * 0.18)) < 1.8:
			continue
		var y := sin(x * 0.12) * 0.28 + cos(z * 0.15) * 0.22
		var s := rng.randf_range(0.85, 1.85)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.9, 1.55), s))
		xforms.append(Transform3D(b, Vector3(x, y - 0.04, z)))
		colors.append(c_base.lerp(c_gold, rng.randf() * 0.78))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = sc._tuft_mesh(0.62)
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, colors[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = sc.sway_material(0.22, 0.0, false)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

	# Sparse Poly Haven trees & shrubs framing the far right/left edges without blocking UI
	var bush := FoliageLib.get_mesh("shrub_01")
	if bush != null:
		for bp in [Vector3(5.8, 0.0, 1.6), Vector3(-4.6, 0.0, 0.8), Vector3(6.4, 0.0, -4.5)]:
			var bmi := MeshInstance3D.new()
			bmi.mesh = bush
			bmi.position = bp
			bmi.scale = Vector3(1.5, 1.5, 1.5)
			add_child(bmi)
	var pine := FoliageLib.get_mesh("pine_tree_01")
	if pine != null:
		for tp in [Vector3(10.5, 0.0, -7.5), Vector3(-9.2, 0.0, -10.0)]:
			var tmi := MeshInstance3D.new()
			tmi.mesh = pine
			tmi.position = tp
			tmi.scale = Vector3(0.85, 0.85, 0.85)
			add_child(tmi)


func _setup_camera() -> void:
	_cam = Camera3D.new()
	_cam.fov = camera_fov
	_cam.far = 160.0
	# Tilt-shift miniature Depth of Field focused tightly on the horseshoe trench
	var attr := CameraAttributesPractical.new()
	attr.dof_blur_far_enabled = true
	attr.dof_blur_far_distance = dof_focus_dist + 3.0
	attr.dof_blur_far_transition = 7.0
	attr.dof_blur_near_enabled = true
	attr.dof_blur_near_distance = maxf(2.0, dof_focus_dist - 4.5)
	attr.dof_blur_near_transition = 6.0
	attr.dof_blur_amount = dof_blur_amount
	_cam.attributes = attr
	add_child(_cam)
	_cam.look_at_from_position(_cam_base_pos, _cam_target, Vector3.UP)
	_cam.current = true


func _process(delta: float) -> void:
	_t += delta
	# Subtle organic breathing of the telephoto lens
	if _cam != null:
		var sway := Vector3(sin(_t * 0.28) * 0.14, sin(_t * 0.41) * 0.06, cos(_t * 0.23) * 0.10)
		_cam.look_at_from_position(_cam_base_pos + sway, _cam_target, Vector3.UP)
	# Gentle warm lantern flicker
	if _lantern != null:
		_lantern.light_energy = 3.0 + sin(_t * 7.3) * 0.22 + cos(_t * 13.1) * 0.12
	# Subtle idle soldier sway/look
	for s in _soldiers:
		var n: Node3D = s["node"]
		var ph: float = s["phase"]
		n.rotation.y = float(s["base_yaw"]) + sin(_t * 0.55 + ph) * 0.14
