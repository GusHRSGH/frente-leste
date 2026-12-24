class_name MenuDiorama
extends Node3D
## The command post behind the main menu, in our own trench: MenuCrew are the men in it, MenuTable
## the map table with the papers that are the menu. The camera begins high above the post and comes
## down to the table (descend). Every start draws one of three hours: evening, night, dawn.

enum {EVENING, NIGHT, DAWN}
## sky top, sky horizon, sun colour, sun energy, sun height, ambient colour and energy, fog colour,
## fog start and end, lantern, lamp over the table, fill in the dugout, exposure
const HOURS := [
	{"top": Color(0.24, 0.33, 0.47), "hor": Color(0.86, 0.60, 0.36), "sun": Color(1.0, 0.77, 0.50), "sun_e": 3.1, "sun_h": -23.0, "amb": Color(0.62, 0.62, 0.66), "amb_e": 1.7,
		"fog": Color(0.62, 0.45, 0.31), "fog0": 30.0, "fog1": 95.0, "lantern": 0.7, "lamp": 0.35, "fill": 1.7, "exp": 1.12},
	{"top": Color(0.030, 0.045, 0.085), "hor": Color(0.10, 0.12, 0.18), "sun": Color(0.52, 0.66, 1.0), "sun_e": 1.5, "sun_h": -42.0, "amb": Color(0.30, 0.40, 0.62), "amb_e": 1.25,
		"fog": Color(0.055, 0.075, 0.12), "fog0": 24.0, "fog1": 80.0, "lantern": 1.5, "lamp": 0.85, "fill": 1.3, "exp": 1.15},
	{"top": Color(0.42, 0.50, 0.60), "hor": Color(0.80, 0.74, 0.70), "sun": Color(1.0, 0.86, 0.76), "sun_e": 1.25, "sun_h": -13.0, "amb": Color(0.70, 0.76, 0.84), "amb_e": 2.4,
		"fog": Color(0.66, 0.69, 0.73), "fog0": 16.0, "fog1": 52.0, "lantern": 0.8, "lamp": 0.4, "fill": 2.6, "exp": 1.06},
]


## --- ONDE TROCAR A VEGETAÇÃO POR ASSET EXTERNO (.glb OU .png) ---
## 1) Se você colocar um modelo 3D de capim seco aqui, ele será instanciado automaticamente:
@export_file("*.glb", "*.gltf") var external_grass_glb := "res://assets/models/foliage/grass_dry.glb"
## 2) Ou, se preferir apenas trocar a textura alpha-cutout dos grass cards, cole o PNG aqui:
@export_file("*.png", "*.webp") var external_grass_texture := "res://assets/textures/grass_dry_cards.png"
## ----------------------------------------------------------------

const TRENCH_CENTER := Vector2(0.6, 0.2)
const TRENCH_INNER_RADIUS := 2.25
const TRENCH_WALL_THICKNESS := 0.85
const TRENCH_SAFETY_MARGIN := 0.55
const TRENCH_EXCLUSION_RADIUS := TRENCH_INNER_RADIUS + TRENCH_WALL_THICKNESS + TRENCH_SAFETY_MARGIN  # 3.65 m
const TRENCH_TRANSITION_WIDTH := 1.0  # 3.65 m -> 4.65 m smooth height/density ramp

## The camera: high over the post, and at the table.
const HIGH_POS := Vector3(-1.05, 9.6, 15.2)
const HIGH_AT := Vector3(-0.95, 0.1, -0.8)
const HIGH_FOV := 27.0
const DESCENT := 3.4  # seconds

var hour := EVENING
var table: MenuTable
var crew: MenuCrew
var _cam: Camera3D
var _attr: CameraAttributesPractical
var _lantern: OmniLight3D
var _lamp: SpotLight3D
var _horizon_flash: OmniLight3D
var _flag_rig: FlagPoleRig
var _t := 0.0
var _down := 0.0  # 0 high over the post, 1 at the table
var _down_to := 0.0
var _parallax := Vector2.ZERO
var _flash_life := 0.0
var _modal_throttled := false
var _throttle_acc := 0.0

signal arrived  # the camera is at the table

var board: CampaignBoard  # the grand campaign, while it lies on the table
var _board_u := 0.0  # 0 the camera sits at the table, 1 it leans over the campaign map
var _lantern_prop: Node3D
var _reading: SpotLight3D


## Lays the grand campaign out on the table, or clears it away (null).
func show_board(b: CampaignBoard) -> void:
	if board != null:
		board.queue_free()
	board = b
	table.set_campaign(b != null)
	var aside := Vector3(-0.30, 0.0, 0.0) if b != null else Vector3.ZERO
	_lantern_prop.position = MenuTable.AT + Vector3(-0.56, 0.0, -0.44) + aside
	_lantern.position = MenuTable.AT + Vector3(-0.56, 0.36, -0.30) + aside
	_reading.visible = b != null
	if b != null:
		table.add_child(b)


func set_modal_throttled(on: bool) -> void:
	_modal_throttled = on


## Down to the table, or back up. at_once: without the way there.
func descend(to_table: bool, at_once := false) -> void:
	_down_to = 1.0 if to_table else 0.0
	if at_once:
		_down = _down_to


func at_table() -> bool:
	return _down >= 1.0


## A gun far away: its flash over the horizon (MenuSound lets the thunder follow).
func flash() -> void:
	_flash_life = 0.3


func _ready() -> void:
	hour = randi() % 3
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--menu-hour="):
			hour = clampi(int(a.get_slice("=", 1)), 0, 2)
	_setup_env_and_lights()
	_build_ground_and_trench()
	_build_sandbags_and_mast()
	_build_command_post_interior()
	crew = MenuCrew.new()
	add_child(crew)
	crew.setup(_is_german_side(), _floor_height)
	_build_grass_and_trees()
	_build_living_atmosphere()
	_setup_camera()


func _setup_env_and_lights() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sky.sky_material = sm
	env.sky = sky

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	# Low grazing golden-hour sun casting long cool shadows (centralized via EnvironmentController)
	var sun := DirectionalLight3D.new()
	add_child(sun)
	EnvironmentController.apply_menu_trench(env, sm, sun)
	var h: Dictionary = HOURS[hour]
	sm.sky_top_color = h["top"]
	sm.sky_horizon_color = h["hor"]
	sm.ground_horizon_color = (h["hor"] as Color).darkened(0.35)
	sun.light_color = h["sun"]
	sun.light_energy = h["sun_e"]
	sun.rotation_degrees = Vector3(h["sun_h"], -52.0, 0.0)
	env.ambient_light_color = h["amb"]
	env.ambient_light_energy = h["amb_e"]
	env.ambient_light_sky_contribution = 0.3
	env.fog_light_color = h["fog"]
	env.fog_depth_begin = h["fog0"]
	env.fog_depth_end = h["fog1"]
	env.tonemap_exposure = h["exp"]

	# Warm localized lantern inside the horseshoe trench edge (soft amber illuminating map table & duckboards)
	_lantern = OmniLight3D.new()
	_lantern.light_color = Color(1.0, 0.58, 0.22)
	_lantern.light_energy = h["lantern"]
	_lantern.omni_range = 6.8
	_lantern.omni_attenuation = 1.1
	_lantern.shadow_enabled = true
	_lantern.position = MenuTable.AT + Vector3(-0.56, 0.36, -0.30)
	add_child(_lantern)

	# A lamp on the post beside the table, so that the papers can be read at any hour.
	_lamp = SpotLight3D.new()
	_lamp.light_color = Color(1.0, 0.80, 0.56)
	_lamp.light_energy = h["lamp"]
	_lamp.spot_range = 4.5
	_lamp.spot_angle = 52.0
	_lamp.spot_angle_attenuation = 0.6
	_lamp.spot_attenuation = 0.8
	_lamp.shadow_enabled = true
	_lamp.position = MenuTable.AT + Vector3(-0.75, 1.75, -0.55)
	add_child(_lamp)
	_lamp.look_at_from_position(_lamp.position, MenuTable.AT + Vector3(0.12, 0.0, 0.08), Vector3.UP)

	# Over the campaign map: a hooded lamp, so that every block can be read at any hour.
	_reading = SpotLight3D.new()
	_reading.light_color = Color(1.0, 0.86, 0.66)
	_reading.light_energy = 1.45
	_reading.spot_range = 5.0
	_reading.spot_angle = 40.0
	_reading.spot_angle_attenuation = 0.7
	_reading.spot_attenuation = 0.6
	_reading.shadow_enabled = true
	_reading.visible = false
	add_child(_reading)
	_reading.look_at_from_position(MenuTable.AT + Vector3(-0.55, 2.3, -0.55), MenuTable.AT + Vector3(0.10, 0.0, 0.05), Vector3.UP)

	# Soft cool twilight sky-fill inside dugout & comm trench so shadowed left walls stay rich & readable (never crushed #000000!)
	var cool_fill := OmniLight3D.new()
	cool_fill.light_color = Color(0.46, 0.60, 0.84)
	cool_fill.light_energy = h["fill"]
	cool_fill.omni_range = 15.0
	cool_fill.omni_attenuation = 1.25
	cool_fill.shadow_enabled = false
	cool_fill.position = Vector3(TRENCH_CENTER.x - 1.8, 2.4, TRENCH_CENTER.y + 0.8)
	add_child(cool_fill)

	# Distant subtle horizon artillery flash glow (pulses softly far away in bokeh background)
	_horizon_flash = OmniLight3D.new()
	_horizon_flash.light_color = Color(1.0, 0.56, 0.24)
	_horizon_flash.light_energy = 0.0
	_horizon_flash.omni_range = 28.0
	_horizon_flash.shadow_enabled = false
	_horizon_flash.position = Vector3(7.0, 5.5, -17.0)
	add_child(_horizon_flash)


## Returns 0.0 inside trench/sandbags/comm-trench, ramps 0..1 across transition band, 1.0 outside.
func _vegetation_mask(x: float, z: float) -> float:
	var d_pit := Vector2(x - TRENCH_CENTER.x, z - TRENCH_CENTER.y).length()
	if d_pit < TRENCH_EXCLUSION_RADIUS:
		return 0.0
	var pit_m := clampf((d_pit - TRENCH_EXCLUSION_RADIUS) / TRENCH_TRANSITION_WIDTH, 0.0, 1.0)
	if Vector2(x, z).distance_to(MenuCrew.PIT_AT) < 1.35:
		return 0.0
	# Communication trench exclusion + transition
	var comm_m := 1.0
	if z < -1.0 and z > -26.5:
		var tx := 0.6 + sin(z * 0.22) * 2.8 + (z + 1.2) * 0.18
		var dt := absf(x - tx)
		if dt < 2.05:
			return 0.0
		comm_m = clampf((dt - 2.05) / 0.85, 0.0, 1.0)
	return minf(pit_m, comm_m)


## X of the communication-trench centerline at depth z (single source shared by terrain, mask & props).
func _comm_x(z: float) -> float:
	return 0.6 + sin(z * 0.22) * 2.8 + (z + 1.2) * 0.18


## Angle (around TRENCH_CENTER) where the communication trench crosses the pit ring.
func _comm_gap_angle() -> float:
	var z := -1.2
	while z > -8.0:
		var d := Vector2(_comm_x(z) - TRENCH_CENTER.x, z - TRENCH_CENTER.y)
		if d.length() >= 2.3:
			return atan2(d.y, d.x)
		z -= 0.05
	return -1.74


func _ground_height(x: float, z: float) -> float:
	var y := sin(x * 0.12) * 0.28 + cos(z * 0.15) * 0.22
	var d_pit := Vector2(x - TRENCH_CENTER.x, z - TRENCH_CENTER.y).length()
	if d_pit < 3.1:
		y -= 1.05 * (1.0 - smoothstep(1.9, 3.1, d_pit))
	elif d_pit < 4.5:
		y += 0.28 * (1.0 - absf(d_pit - 3.7) / 0.8)
	var dig := Vector2(x, z).distance_to(MenuCrew.PIT_AT)
	if dig < 1.5:  # the hole somebody is digging, and the earth round it
		y += 0.16 * exp(-pow((dig - 0.95) / 0.28, 2.0)) - 0.42 * (1.0 - smoothstep(0.35, 0.80, dig))
	if z < -1.2 and z > -26.0:
		var tx := 0.6 + sin(z * 0.22) * 2.8 + (z + 1.2) * 0.18
		var dt := absf(x - tx)
		if dt < 1.35:
			y -= 0.95 * (1.0 - smoothstep(0.6, 1.35, dt))
		elif dt < 2.4:
			y += 0.22 * (1.0 - absf(dt - 1.85) / 0.55)
	return y


## Where a man stands: on the duckboards inside the post, on the ground elsewhere.
func _floor_height(x: float, z: float) -> float:
	var y := _ground_height(x, z)
	return y + 0.06 if Vector2(x, z).distance_to(TRENCH_CENTER) < 1.9 else y


func _build_ground_and_trench() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 160
	var half := 32.0
	var step := (half * 2.0) / float(n)
	var verts: Array = []
	for iz in range(n + 1):
		var row: Array = []
		var wz := -half + float(iz) * step
		for ix in range(n + 1):
			var wx := -half + float(ix) * step
			row.append(Vector3(wx, _ground_height(wx, wz), wz))
		verts.append(row)

	for iz in range(n):
		for ix in range(n):
			var v00: Vector3 = verts[iz][ix]
			var v10: Vector3 = verts[iz][ix + 1]
			var v01: Vector3 = verts[iz + 1][ix]
			var v11: Vector3 = verts[iz + 1][ix + 1]
			for tri in [[v00, v10, v11], [v00, v11, v01]]:
				for v: Vector3 in tri:
					var dirt := maxf(clampf((-v.y + 0.05) * 1.1, 0.0, 1.0), 1.0 - smoothstep(1.0, 1.4, Vector2(v.x, v.z).distance_to(MenuCrew.PIT_AT)))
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

	# Dense rustic horizontal timber/log revetment lining the circular command dugout
	# Opening gap centered directly at the communication trench mouth (angle ~ -1.72 rad, going -Z/-X)
	var wood_mat := MaterialLibrary.get_triplanar_material("wood", Color(0.56, 0.44, 0.32), 0.75)
	var post_mesh := CylinderMesh.new()
	post_mesh.top_radius = 0.09
	post_mesh.bottom_radius = 0.11
	post_mesh.height = 1.32
	post_mesh.radial_segments = 7
	var plank_mesh := BoxMesh.new()
	plank_mesh.size = Vector3(0.64, 0.25, 0.10)
	var pit_c := Vector3(TRENCH_CENTER.x, -0.52, TRENCH_CENTER.y)
	# Gap angle computed from the REAL communication-trench path (was hardcoded & ~0.4 rad off -> blocked mouth)
	var GAP_CENTER := _comm_gap_angle()
	const GAP_HALF := 0.42
	var arc_start := GAP_CENTER + GAP_HALF
	var arc_span := TAU - GAP_HALF * 2.0
	for k in range(28):
		var ang := arc_start + arc_span * float(k) / 27.0
		var pos := pit_c + Vector3(cos(ang) * 2.22, 0.0, sin(ang) * 2.22)
		var post := MeshInstance3D.new()
		post.mesh = post_mesh
		post.material_override = wood_mat
		post.position = pos
		post.rotation.y = -ang
		add_child(post)
		for row in range(4):
			var pl := MeshInstance3D.new()
			pl.mesh = plank_mesh
			pl.material_override = wood_mat
			pl.position = pit_c + Vector3(cos(ang) * 2.30, -0.44 + row * 0.26, sin(ang) * 2.30)
			pl.rotation.y = -ang + PI * 0.5
			add_child(pl)

	# Timber revetment walls & wooden duckboards continuing straight into the communication trench (open walkway!)
	var comm_plank := BoxMesh.new()
	comm_plank.size = Vector3(0.98, 0.22, 0.08)
	var comm_slat := BoxMesh.new()
	comm_slat.size = Vector3(1.05, 0.05, 0.30)
	var comm_post := CylinderMesh.new()
	comm_post.top_radius = 0.07
	comm_post.bottom_radius = 0.085
	comm_post.height = 0.98
	comm_post.radial_segments = 6
	var ci := 0
	var cz := -1.2
	# Start exactly where the corridor leaves the round pit (just outside the ring revetment)
	while cz > -6.0 and Vector2(_comm_x(cz) - TRENCH_CENTER.x, cz - TRENCH_CENTER.y).length() < 2.45:
		cz -= 0.05
	while ci < 18:
		ci += 1
		var cx := _comm_x(cz)
		var cz2 := cz - 0.4
		var cx2 := _comm_x(cz2)
		var ctan := Vector2(cx2 - cx, cz2 - cz).normalized()
		var cperp := Vector2(-ctan.y, ctan.x)
		var cyaw := atan2(-ctan.x, -ctan.y)
		var gy := _ground_height(cx, cz)
		# Duckboard floor plank
		var cfl := MeshInstance3D.new()
		cfl.mesh = comm_slat
		cfl.material_override = wood_mat
		cfl.position = Vector3(cx, gy + 0.03, cz)
		cfl.rotation.y = cyaw
		add_child(cfl)
		# Left & right timber revetment walls
		# Revetment sits INSIDE the cut (below the rim) so it never reads as a floating fence
		for side_v in [-1.0, 1.0]:
			var sv: float = float(side_v)
			var wx := cx + cperp.x * sv * 0.62
			var wz := cz + cperp.y * sv * 0.62
			var wpost := MeshInstance3D.new()
			wpost.mesh = comm_post
			wpost.material_override = wood_mat
			wpost.position = Vector3(wx, gy + 0.40, wz)
			add_child(wpost)
			for row in range(3):
				var cpl := MeshInstance3D.new()
				cpl.mesh = comm_plank
				cpl.material_override = wood_mat
				cpl.position = Vector3(wx - cperp.x * sv * 0.05, gy + 0.14 + float(row) * 0.23, wz - cperp.y * sv * 0.05)
				cpl.rotation.y = cyaw + PI * 0.5
				add_child(cpl)
		cz -= 0.95

	# Subtle warm lantern glow inside the communication trench bend so the corridor reads with depth (never pure black!)
	var comm_light := OmniLight3D.new()
	comm_light.light_color = Color(0.86, 0.62, 0.36)
	comm_light.light_energy = 1.15
	comm_light.omni_range = 7.5
	comm_light.omni_attenuation = 1.3
	comm_light.shadow_enabled = false
	comm_light.position = Vector3(_comm_x(-4.6), _ground_height(_comm_x(-4.6), -4.6) + 0.75, -4.6)
	add_child(comm_light)

	# Wooden duckboard floor slats covering the muddy circular trench bottom
	var slat_m := BoxMesh.new()
	slat_m.size = Vector3(0.22, 0.06, 2.8)
	for si in range(-5, 6):
		var slat := MeshInstance3D.new()
		slat.mesh = slat_m
		slat.material_override = wood_mat
		var sx := float(si) * 0.30
		var max_z := sqrt(maxf(0.2, 1.85 * 1.85 - sx * sx))
		slat.scale = Vector3(1.0, 1.0, clampf(max_z / 1.4, 0.35, 1.05))
		slat.position = Vector3(TRENCH_CENTER.x + sx, _ground_height(TRENCH_CENTER.x + sx, TRENCH_CENTER.y) + 0.03, TRENCH_CENTER.y)
		add_child(slat)


## Rounded pillow-shaped sandbag mesh (no sharp brick edges)
func _build_sandbag_mesh() -> ArrayMesh:
	var cap := CapsuleMesh.new()
	cap.radius = 0.16
	cap.height = 0.68
	cap.radial_segments = 10
	cap.rings = 4
	var arr := cap.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in range(verts.size()):
		var v := verts[i]
		# Proper +90 deg Z rotation (determinant +1, preserves outward face winding)
		var along := -v.y
		var bulge := 1.0 + 0.14 * cos(clampf(along / 0.34, -1.0, 1.0) * PI * 0.5)
		var nx := along
		var ny := v.x * 0.60 * bulge
		var nz := v.z * 1.12 * bulge
		if ny < -0.06:
			ny = lerpf(ny, -0.075, 0.55)
		verts[i] = Vector3(nx, ny, nz)
	arr[Mesh.ARRAY_VERTEX] = verts
	var st := SurfaceTool.new()
	st.create_from_arrays(arr)
	st.generate_normals()
	return st.commit()


func _build_sandbags_and_mast() -> void:
	var bag_mesh := _build_sandbag_mesh()
	var bag_tones := [
		Color(0.76, 0.64, 0.44),
		Color(0.66, 0.55, 0.37),
		Color(0.84, 0.71, 0.48),
	]
	var bag_mats: Array = []
	for col in bag_tones:
		# Matte woven burlap texture + normal map (roughness 0.94 — eliminates smooth "pillow" look)
		var sm := MaterialLibrary.get_triplanar_material("sandbag", col, 2.25)
		if sm is BaseMaterial3D:
			(sm as BaseMaterial3D).roughness = 0.94
			(sm as BaseMaterial3D).metallic = 0.0
		bag_mats.append(sm)

	var pit_c := Vector3(TRENCH_CENTER.x, -0.02, TRENCH_CENTER.y)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1941
	var SB_GAP_CENTER := _comm_gap_angle()
	const SB_GAP_HALF := 0.48
	var sb_start := SB_GAP_CENTER + SB_GAP_HALF
	var sb_span := TAU - SB_GAP_HALF * 2.0
	for layer in range(4):
		var count := 26 if layer < 2 else (20 if layer == 2 else 14)
		for k in range(count):
			if layer >= 2 and rng.randf() < (0.24 if layer == 2 else 0.45):
				continue
			var ang := sb_start + sb_span * float(k) / float(count - 1) + layer * 0.06 + rng.randf_range(-0.03, 0.03)
			var rad := 2.66 + layer * 0.08 + rng.randf_range(-0.07, 0.07)
			var bag := MeshInstance3D.new()
			bag.mesh = bag_mesh
			bag.material_override = bag_mats[rng.randi() % bag_mats.size()]
			bag.position = pit_c + Vector3(cos(ang) * rad, layer * 0.14 + rng.randf_range(-0.015, 0.015), sin(ang) * rad)
			bag.rotation = Vector3(
				rng.randf_range(-0.11, 0.11),
				-ang + PI * 0.5 + rng.randf_range(-0.16, 0.16),
				rng.randf_range(-0.09, 0.09)
			)
			bag.scale = Vector3(rng.randf_range(0.92, 1.14), rng.randf_range(0.88, 1.12), rng.randf_range(0.92, 1.12))
			add_child(bag)

	# Detailed field radio antenna mast with crossbars, 3 tensioned steel guy wires & radio junction box
	var mast_xz := Vector2(1.72, -1.62)
	var metal_mat := StandardMaterial3D.new()
	metal_mat.albedo_color = Color(0.28, 0.30, 0.28)
	metal_mat.metallic = 0.45
	metal_mat.roughness = 0.58
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.035
	pm.bottom_radius = 0.062
	pm.height = 4.8
	pole.mesh = pm
	pole.material_override = metal_mat
	pole.position = Vector3(mast_xz.x, 1.5, mast_xz.y)
	add_child(pole)
	for h in [2.35, 2.85, 3.35]:
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.95 if h < 3.0 else 0.65, 0.04, 0.04)
		bar.mesh = bm
		bar.material_override = metal_mat
		bar.position = Vector3(mast_xz.x, h, mast_xz.y)
		bar.rotation.y = 0.45 + (0.78 if h > 3.0 else 0.0)
		add_child(bar)

	# 3 tensioned guy wires anchored to wooden stakes outside the sandbag rim
	var wire_mat := StandardMaterial3D.new()
	wire_mat.albedo_color = Color(0.20, 0.21, 0.22)
	wire_mat.metallic = 0.65
	wire_mat.roughness = 0.45
	var anchor_top := Vector3(mast_xz.x, 3.15, mast_xz.y)
	for g_ang in [0.45, 3.35, 4.75]:
		var gx := mast_xz.x + cos(float(g_ang)) * 3.1
		var gz := mast_xz.y + sin(float(g_ang)) * 3.1
		var anchor_bot := Vector3(gx, _ground_height(gx, gz) + 0.08, gz)
		var seg := anchor_bot - anchor_top
		var wmi := MeshInstance3D.new()
		var wm := CylinderMesh.new()
		wm.top_radius = 0.009
		wm.bottom_radius = 0.009
		wm.height = seg.length()
		wmi.mesh = wm
		wmi.material_override = wire_mat
		wmi.position = (anchor_top + anchor_bot) * 0.5
		wmi.basis = Basis(Quaternion(Vector3.UP, seg.normalized()))
		add_child(wmi)

	# Physical Verlet campaign flag hoisted high on the mast with clean clearance above all soldiers
	var fcfg := FlagConfig.default_config()
	fcfg.pole_height = 4.8
	fcfg.hoist_max_y = 4.45
	fcfg.hoist_min_y = 2.15
	fcfg.flag_height = 0.96
	fcfg.pole_radius = 0.062
	# Across the view and strong enough to hold the cloth open, so that the emblem can be read
	fcfg.wind_base_dir = Vector3(0.98, 0.10, 0.12)
	fcfg.wind_strength = 21.0
	fcfg.gust_strength = 6.0
	fcfg.gravity = -6.0
	var menu_fac := "GERMAN" if _is_german_side() else "SOVIET"
	if fcfg.menu_faction != "LAST_PLAYED" and fcfg.menu_faction != "":
		menu_fac = fcfg.menu_faction
	_flag_rig = FlagPoleRig.new()
	_flag_rig.position = Vector3(mast_xz.x, -0.82, mast_xz.y)
	add_child(_flag_rig)
	_flag_rig.setup(fcfg, menu_fac, 1.0, false, true)

	# Detailed dark-metal caged trench lantern resting on the command map crate
	_build_lantern_prop(MenuTable.AT + Vector3(-0.56, 0.0, -0.44))


## Builds authentic command-post interior: map table crate, field radio, ammo boxes, jerrycan & tripod MG!
func _build_command_post_interior() -> void:
	var crate_mat := MaterialLibrary.get_triplanar_material("wood", Color(0.58, 0.48, 0.34), 0.95)
	var olive_mat := StandardMaterial3D.new()
	olive_mat.albedo_color = Color(0.24, 0.27, 0.19)
	olive_mat.roughness = 0.78
	var gunmetal := StandardMaterial3D.new()
	gunmetal.albedo_color = Color(0.16, 0.17, 0.18)
	gunmetal.metallic = 0.65
	gunmetal.roughness = 0.48

	# 1. The map table: what lies on it is the menu
	table = MenuTable.new()
	table.floor_y = _floor_height(MenuTable.AT.x, MenuTable.AT.z)
	table.wood = crate_mat
	table.metal = gunmetal
	table.olive = olive_mat
	add_child(table)

	# 3. Stacked wooden ammo crates & metal fuel jerrycan
	for cp in [
		[Vector3(2.05, -0.62, -0.62), Vector3(0.78, 0.38, 0.42), 1.25],
		[Vector3(2.03, -0.28, -0.60), Vector3(0.68, 0.30, 0.38), 1.10],
		[Vector3(-0.62, -0.62, -1.42), Vector3(0.84, 0.42, 0.46), -0.35],
	]:
		var cmi := MeshInstance3D.new()
		var cbm := BoxMesh.new()
		cbm.size = cp[1]
		cmi.mesh = cbm
		cmi.material_override = crate_mat
		cmi.position = cp[0]
		cmi.rotation.y = float(cp[2])
		add_child(cmi)

	# 4. Tripod-mounted Heavy Machine Gun (Maxim / MG34) aimed out over front-right sandbags
	var mg_root := Node3D.new()
	mg_root.position = Vector3(2.15, 0.12, 1.38)
	mg_root.rotation.y = -0.68
	add_child(mg_root)
	# Tripod legs
	for la in [-0.55, 0.55, 3.14]:
		var leg := MeshInstance3D.new()
		var lm := CylinderMesh.new()
		lm.top_radius = 0.02; lm.bottom_radius = 0.02; lm.height = 0.65
		leg.mesh = lm
		leg.material_override = gunmetal
		leg.position = Vector3(cos(float(la)) * 0.20, -0.18, sin(float(la)) * 0.20)
		leg.rotation = Vector3(sin(float(la)) * 0.48, 0.0, -cos(float(la)) * 0.48)
		mg_root.add_child(leg)
	# Receiver, cooling jacket barrel & ammo box
	var recv := MeshInstance3D.new()
	var rv_m := BoxMesh.new(); rv_m.size = Vector3(0.14, 0.16, 0.52)
	recv.mesh = rv_m; recv.material_override = gunmetal; recv.position = Vector3(0, 0.16, 0)
	mg_root.add_child(recv)
	var brl := MeshInstance3D.new()
	var br_m := CylinderMesh.new(); br_m.top_radius = 0.042; br_m.bottom_radius = 0.048; br_m.height = 0.78
	brl.mesh = br_m; brl.material_override = gunmetal
	brl.position = Vector3(0, 0.17, 0.58); brl.rotation.x = PI * 0.5
	mg_root.add_child(brl)
	var abox := MeshInstance3D.new()
	var ab_m := BoxMesh.new(); ab_m.size = Vector3(0.14, 0.22, 0.26)
	abox.mesh = ab_m; abox.material_override = olive_mat; abox.position = Vector3(-0.18, 0.10, 0.04)
	mg_root.add_child(abox)


func _build_lantern_prop(pos: Vector3) -> void:
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	_lantern_prop = root

	var iron_mat := StandardMaterial3D.new()
	iron_mat.albedo_color = Color(0.11, 0.11, 0.12)
	iron_mat.metallic = 0.65
	iron_mat.roughness = 0.55

	# Metal fuel base
	var base := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.085
	bm.bottom_radius = 0.105
	bm.height = 0.075
	base.mesh = bm
	base.material_override = iron_mat
	base.position.y = 0.038
	root.add_child(base)

	# Warm amber glass globe (controlled emission so it stays rich amber, not clipped white)
	var glass := MeshInstance3D.new()
	var gm := CylinderMesh.new()
	gm.top_radius = 0.068
	gm.bottom_radius = 0.072
	gm.height = 0.145
	glass.mesh = gm
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.88, 0.52, 0.18, 0.92)
	gmat.roughness = 0.22
	gmat.emission_enabled = true
	gmat.emission = Color(1.0, 0.55, 0.16)
	gmat.emission_energy_multiplier = 1.45
	glass.material_override = gmat
	glass.position.y = 0.145
	root.add_child(glass)

	# Dark top cap / chimney hood
	var cap := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.032
	cm.bottom_radius = 0.098
	cm.height = 0.065
	cap.mesh = cm
	cap.material_override = iron_mat
	cap.position.y = 0.245
	root.add_child(cap)

	# 4 dark protective cage struts around the glass
	var strut_m := CylinderMesh.new()
	strut_m.top_radius = 0.008
	strut_m.bottom_radius = 0.008
	strut_m.height = 0.165
	for i in range(4):
		var a := i * PI * 0.5 + 0.35
		var st := MeshInstance3D.new()
		st.mesh = strut_m
		st.material_override = iron_mat
		st.position = Vector3(cos(a) * 0.084, 0.148, sin(a) * 0.084)
		root.add_child(st)


func _is_german_side() -> bool:
	return int(Settings.battle.get("side", 0)) == 0


## Subtle social interaction: when one soldier shifts posture or checks gear, nearby comrades
## occasionally glance toward him after a natural 0.5s..1.2s delay.
func _build_grass_cards_texture() -> ImageTexture:
	if external_grass_texture != "" and ResourceLoader.exists(external_grass_texture):
		var ext := load(external_grass_texture)
		if ext is Texture2D:
			return ext
	var w := 256
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 194107

	var c_root := Color(0.16, 0.14, 0.08, 1.0)
	var c_mid := Color(0.46, 0.42, 0.21, 1.0)
	var c_tip := Color(0.76, 0.64, 0.30, 1.0)

	# 20 slender curved grass blades of varying heights & leans
	for _b in range(20):
		var x0 := rng.randf_range(16.0, float(w - 16))
		var blade_h := rng.randf_range(140.0, 242.0)
		var base_half_w := rng.randf_range(2.2, 4.4)
		var bend := rng.randf_range(-46.0, 46.0)
		var tint := rng.randf_range(0.84, 1.14)
		var dry_mix := rng.randf_range(0.0, 0.45)
		for iy in range(int(blade_h)):
			var t := float(iy) / blade_h  # 0 at root (bottom), 1 at tip (top)
			var py := h - 1 - iy
			var cx := x0 + bend * t * t
			var hw := maxf(0.65, base_half_w * (1.0 - pow(t, 1.25)))
			var col := c_root.lerp(c_mid, clampf(t * 1.5, 0.0, 1.0))
			if t > 0.45:
				col = col.lerp(c_tip, (t - 0.45) / 0.55)
			col = col.lerp(Color(0.64, 0.50, 0.22, 1.0), dry_mix * t)
			col.r = clampf(col.r * tint, 0.0, 1.0)
			col.g = clampf(col.g * tint, 0.0, 1.0)
			col.b = clampf(col.b * tint, 0.0, 1.0)
			var x_min := maxi(0, int(floor(cx - hw)))
			var x_max := mini(w - 1, int(ceil(cx + hw)))
			for px in range(x_min, x_max + 1):
				var edge := 1.0 - clampf((absf(float(px) - cx) - (hw - 0.8)) / 1.1, 0.0, 1.0)
				if edge > 0.05:
					var old := img.get_pixel(px, py)
					if edge >= old.a:
						img.set_pixel(px, py, Color(col.r, col.g, col.b, edge))

	return ImageTexture.create_from_image(img)


## Builds a 4-card crossed & gently curved quad cluster with upward-facing normals for soft golden-hour shading.
func _build_grass_card_cluster_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var up_n := Vector3(0.0, 1.0, 0.0)
	var card_angles := [0.0, 0.78, 1.57, 2.36]
	var card_offsets := [
		Vector2(0.0, 0.0),
		Vector2(0.07, -0.05),
		Vector2(-0.06, 0.06),
		Vector2(0.05, 0.07),
	]
	var segs_y := 3
	var w_half := 0.34
	var h_total := 0.68

	for c_idx in range(card_angles.size()):
		var ang: float = card_angles[c_idx]
		var off: Vector2 = card_offsets[c_idx]
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var perp := Vector3(-sin(ang), 0.0, cos(ang))
		var curve := 0.14 if (c_idx % 2 == 0) else -0.12
		for sy in range(segs_y):
			var t0 := float(sy) / float(segs_y)
			var t1 := float(sy + 1) / float(segs_y)
			var y0 := t0 * h_total
			var y1 := t1 * h_total
			var bend0 := perp * (curve * t0 * t0)
			var bend1 := perp * (curve * t1 * t1)
			var base_p := Vector3(off.x, 0.0, off.y)
			var p00 := base_p - dir * w_half + Vector3(0, y0, 0) + bend0
			var p10 := base_p + dir * w_half + Vector3(0, y0, 0) + bend0
			var p01 := base_p - dir * w_half + Vector3(0, y1, 0) + bend1
			var p11 := base_p + dir * w_half + Vector3(0, y1, 0) + bend1
			var uv00 := Vector2(0.0, 1.0 - t0)
			var uv10 := Vector2(1.0, 1.0 - t0)
			var uv01 := Vector2(0.0, 1.0 - t1)
			var uv11 := Vector2(1.0, 1.0 - t1)
			for tri in [
				[p00, uv00, p10, uv10, p11, uv11],
				[p00, uv00, p11, uv11, p01, uv01],
			]:
				st.set_normal(up_n)
				st.set_uv(tri[1])
				st.add_vertex(tri[0])
				st.set_normal(up_n)
				st.set_uv(tri[3])
				st.add_vertex(tri[2])
				st.set_normal(up_n)
				st.set_uv(tri[5])
				st.add_vertex(tri[4])
	return st.commit()


func _build_grass_shader_material(tex: Texture2D) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D grass_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float alpha_scissor : hint_range(0.1, 0.9) = 0.45;
uniform float wind_strength = 0.16;
uniform float wind_speed = 1.15;

varying vec3 v_inst_col;

void vertex() {
	v_inst_col = COLOR.rgb;
	// Root anchored at UV.y == 1.0; only upper blades bend in slow diagonal wind waves
	float h = clamp(1.0 - UV.y, 0.0, 1.0);
	float bend_k = h * h;
	vec3 world_pos = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float wave = sin(TIME * wind_speed + world_pos.x * 0.28 + world_pos.z * 0.22);
	float gust = cos(TIME * (wind_speed * 0.63) + world_pos.x * 0.14 - world_pos.z * 0.19) * 0.45;
	float disp = (wave + gust) * wind_strength * bend_k;
	VERTEX.x += disp;
	VERTEX.z += disp * 0.65;
	// Soft upward-biased normal so crossed cards blend seamlessly in golden hour light
	NORMAL = normalize(vec3(0.0, 1.0, 0.0));
}

void fragment() {
	vec4 t = texture(grass_tex, UV);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	// Darken roots slightly for grounded ambient occlusion
	float root_ao = mix(0.62, 1.12, clamp(1.0 - UV.y, 0.0, 1.0));
	ALBEDO = t.rgb * v_inst_col * root_ao;
	ROUGHNESS = 0.88;
	SPECULAR = 0.12;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("grass_tex", tex)
	return mat


func _try_load_external_grass_mesh() -> Mesh:
	if external_grass_glb == "" or not ResourceLoader.exists(external_grass_glb):
		return null
	var ps := load(external_grass_glb)
	if ps is PackedScene:
		var inst := (ps as PackedScene).instantiate()
		var mesh := _find_first_mesh(inst)
		inst.queue_free()
		return mesh
	return null


func _find_first_mesh(n: Node) -> Mesh:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		return (n as MeshInstance3D).mesh
	for c in n.get_children():
		var m := _find_first_mesh(c)
		if m != null:
			return m
	return null


func _build_grass_and_trees() -> void:
	# Simplex noise for natural organic clumping instead of uniform scattering
	var noise := FastNoiseLite.new()
	noise.seed = 1941
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = 0.14

	var rng := RandomNumberGenerator.new()
	rng.seed = 4141
	var xforms: Array = []
	var colors: Array = []

	# Natural steppe palette: dry gold, burnt straw, muted olive
	var pal := [
		Color(0.96, 0.84, 0.56),
		Color(0.84, 0.72, 0.44),
		Color(0.70, 0.74, 0.46),
		Color(0.78, 0.62, 0.36),
	]

	for _i in range(24000):
		var x := rng.randf_range(-24.0, 24.0)
		var z := rng.randf_range(-22.0, 18.0)
		var mask := _vegetation_mask(x, z)
		if mask <= 0.001:
			continue
		if mask < 1.0 and rng.randf() > mask * 0.90:
			continue
		# Continuous golden sea of tall steppe grass (zero bald patches!)
		var clump := (noise.get_noise_2d(x, z) + 1.0) * 0.5
		if rng.randf() > lerpf(0.66, 1.0, clump):
			continue
		var y := _ground_height(x, z)
		var s := rng.randf_range(0.85, 1.55) * lerpf(0.45, 1.0, mask)
		var h_s := s * rng.randf_range(0.90, 1.48) * lerpf(0.80, 1.22, clump)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, h_s, s))
		xforms.append(Transform3D(b, Vector3(x, y - 0.03, z)))
		var c0: Color = pal[rng.randi() % pal.size()]
		var c1: Color = pal[rng.randi() % pal.size()]
		colors.append(c0.lerp(c1, rng.randf()))

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var ext_mesh := _try_load_external_grass_mesh()
	var mi := MultiMeshInstance3D.new()
	if ext_mesh != null:
		mm.mesh = ext_mesh
	else:
		mm.mesh = _build_grass_card_cluster_mesh()
		var tex := _build_grass_cards_texture()
		mi.material_override = _build_grass_shader_material(tex)

	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, colors[i])
	mi.multimesh = mm
	# Disable shadow casting on thin grass blades to avoid harsh dark ground noise
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

	# Framing dark autumn trees/bushes around the outer edges (Defilade diorama silhouette)
	var tree_pls: Array = []
	for spec in [
		[Vector3(8.6, 0.0, 4.2), 0.72, "broadleaf_wide", Color(0.24, 0.28, 0.14)],
		[Vector3(10.8, 0.0, -6.5), 0.95, "broadleaf_wide", Color(0.42, 0.30, 0.12)],
		[Vector3(-6.2, 0.0, 3.8), 0.65, "broadleaf_slim", Color(0.22, 0.25, 0.13)],
		[Vector3(-8.8, 0.0, -9.5), 1.05, "conifer", Color(0.14, 0.22, 0.12)],
	]:
		var tp: Vector3 = spec[0]
		var sc_t: float = float(spec[1])
		var xf_t := Transform3D(Basis(Vector3.UP, tp.x).scaled(Vector3.ONE * sc_t), Vector3(tp.x, _ground_height(tp.x, tp.z) - 0.1, tp.z))
		tree_pls.append({"xf": xf_t, "species": spec[2], "color": spec[3]})
	OrganicTrees.populate(self, tree_pls, "autumn")


func _build_living_atmosphere() -> void:
	# Soft radial circular glow texture so dust motes / embers are smooth orbs (NEVER hard squares!)
	var orb_tex := GradientTexture2D.new()
	orb_tex.width = 32
	orb_tex.height = 32
	orb_tex.fill = GradientTexture2D.FILL_RADIAL
	orb_tex.fill_from = Vector2(0.5, 0.5)
	orb_tex.fill_to = Vector2(0.5, 0.0)
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(1.0, 0.90, 0.64, 0.95), Color(1.0, 0.66, 0.26, 0.38), Color(1.0, 0.50, 0.12, 0.0)])
	grad.offsets = PackedFloat32Array([0.0, 0.42, 1.0])
	orb_tex.gradient = grad

	# 1. Golden sunbeam dust motes & warm embers drifting slowly over the trench
	var dust := CPUParticles3D.new()
	dust.position = Vector3(TRENCH_CENTER.x, 1.8, TRENCH_CENTER.y)
	dust.amount = 42
	dust.lifetime = 8.5
	dust.preprocess = 5.0
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(9.5, 2.5, 7.5)
	dust.direction = Vector3(0.85, 0.22, 0.25).normalized()
	dust.spread = 28.0
	dust.gravity = Vector3(0.08, 0.04, 0.02)
	dust.initial_velocity_min = 0.22
	dust.initial_velocity_max = 0.58
	dust.scale_amount_min = 0.65
	dust.scale_amount_max = 1.45
	var dqm := QuadMesh.new()
	dqm.size = Vector2(0.075, 0.075)
	var dmat := StandardMaterial3D.new()
	dmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	dmat.albedo_texture = orb_tex
	dmat.albedo_color = Color(1.0, 0.80, 0.44, 0.62)
	dmat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA  # not in front of the lens
	dmat.distance_fade_min_distance = 1.5
	dmat.distance_fade_max_distance = 4.0
	dqm.material = dmat
	dust.mesh = dqm
	add_child(dust)

	# 2. Soft distant battlefield smoke column rising on the blurred horizon
	var smoke := CPUParticles3D.new()
	smoke.position = Vector3(7.5, 0.2, -16.5)
	smoke.amount = 22
	smoke.lifetime = 9.0
	smoke.preprocess = 6.0
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 1.4
	smoke.direction = Vector3(0.55, 1.0, 0.15).normalized()
	smoke.spread = 18.0
	smoke.gravity = Vector3(0.35, 0.25, 0.1)
	smoke.initial_velocity_min = 1.2
	smoke.initial_velocity_max = 2.2
	smoke.scale_amount_min = 2.2
	smoke.scale_amount_max = 5.5
	var sqm := QuadMesh.new()
	sqm.size = Vector2(1.4, 1.4)
	var smat := StandardMaterial3D.new()
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.albedo_color = Color(0.16, 0.14, 0.13, 0.30)
	if ResourceLoader.exists("res://assets/textures/vfx/smoke_puff.png"):
		smat.albedo_texture = load("res://assets/textures/vfx/smoke_puff.png")
	sqm.material = smat
	smoke.mesh = sqm
	add_child(smoke)

	# 3. Occasional drifting dry autumn leaves carried by wind (soft oval leaf mask)
	var leaves := CPUParticles3D.new()
	leaves.position = Vector3(-5.0, 3.2, -2.0)
	leaves.amount = 10
	leaves.lifetime = 7.0
	leaves.preprocess = 4.0
	leaves.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	leaves.emission_box_extents = Vector3(4.0, 2.0, 6.0)
	leaves.direction = Vector3(1.0, -0.22, 0.25).normalized()
	leaves.spread = 22.0
	leaves.gravity = Vector3(0.2, -0.18, 0.05)
	leaves.initial_velocity_min = 1.4
	leaves.initial_velocity_max = 2.6
	leaves.angular_velocity_min = -45.0
	leaves.angular_velocity_max = 45.0
	var lqm := QuadMesh.new()
	lqm.size = Vector2(0.085, 0.048)
	var lmat := StandardMaterial3D.new()
	lmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	lmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lmat.albedo_texture = orb_tex
	lmat.albedo_color = Color(0.68, 0.42, 0.16, 0.85)
	lmat.roughness = 0.88
	lqm.material = lmat
	leaves.mesh = lqm
	add_child(leaves)


func _setup_camera() -> void:
	_cam = Camera3D.new()
	_cam.near = 0.05
	_cam.far = 160.0
	_attr = CameraAttributesPractical.new()
	_attr.dof_blur_far_enabled = true
	_attr.dof_blur_near_enabled = true
	_cam.attributes = _attr
	add_child(_cam)
	_place_camera()
	_cam.current = true


func _place_camera() -> void:
	var u := _down * _down * _down * (_down * (_down * 6.0 - 15.0) + 10.0)  # slow out, slow in
	var sway := Vector3(sin(_t * 0.28) * 0.12, sin(_t * 0.41) * 0.05, cos(_t * 0.23) * 0.08) * lerpf(1.0, 0.06, u)
	var par := Vector3(_parallax.x * 0.34, -_parallax.y * 0.18, 0.0) * lerpf(1.0, 0.10, u)
	var pos := HIGH_POS.lerp(MenuTable.EYE, u)
	pos.y += sin(u * PI) * 0.9  # over the sandbags
	_cam.fov = lerpf(HIGH_FOV, MenuTable.FOV, u)
	_cam.look_at_from_position(pos + sway + par, HIGH_AT.lerp(MenuTable.LOOK, u) + par * 0.4, Vector3.UP)
	var focus := pos.distance_to(HIGH_AT.lerp(MenuTable.LOOK, u))
	_attr.dof_blur_far_distance = focus + lerpf(4.5, 1.6, u)
	_attr.dof_blur_far_transition = lerpf(8.0, 5.0, u)
	_attr.dof_blur_near_distance = maxf(0.2, focus - lerpf(5.0, 1.4, u))
	_attr.dof_blur_near_transition = lerpf(6.0, 0.4, u)
	_attr.dof_blur_amount = lerpf(0.14, 0.05, u)
	if _board_u > 0.0 and board != null and board.is_inside_tree():
		var b := smoothstep(0.0, 1.0, _board_u)
		var e := board.eye()
		_cam.fov = lerpf(_cam.fov, CampaignBoard.FOV, b)
		_cam.look_at_from_position((pos + sway + par).lerp(e[0], b), (HIGH_AT.lerp(MenuTable.LOOK, u) + par * 0.4).lerp(e[1], b), Vector3.UP)
	_attr.dof_blur_far_enabled = _board_u <= 0.0
	_attr.dof_blur_near_enabled = _board_u <= 0.0


func _process(delta: float) -> void:
	if _modal_throttled:
		_throttle_acc += delta
		if _throttle_acc < 0.05:
			return
		delta = _throttle_acc
		_throttle_acc = 0.0
	_t += delta
	var vs := get_viewport().get_visible_rect().size
	var mp := get_viewport().get_mouse_position()
	if vs.x > 1.0 and vs.y > 1.0:
		var to := Vector2((mp.x / vs.x - 0.5) * 2.0, (mp.y / vs.y - 0.5) * 2.0).clamp(-Vector2.ONE, Vector2.ONE)
		_parallax = _parallax.lerp(to, clampf(delta * 2.6, 0.0, 1.0))
	if _down != _down_to:
		_down = move_toward(_down, _down_to, delta / DESCENT)
		if _down == 1.0:
			arrived.emit()
	_board_u = move_toward(_board_u, 1.0 if board != null else 0.0, delta / 0.9)
	_place_camera()
	_lantern.light_energy = float(HOURS[hour]["lantern"]) * (1.0 + sin(_t * 7.3) * 0.06 + cos(_t * 13.1) * 0.035)
	_flash_life = maxf(0.0, _flash_life - delta)
	_horizon_flash.light_energy = _flash_life / 0.3 * (9.0 if hour == NIGHT else 4.0)
