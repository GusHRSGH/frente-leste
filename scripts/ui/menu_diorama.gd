class_name MenuDiorama
extends Node3D
const WeaponMesh = preload("res://scripts/units/weapon_mesh.gd")
## Live 3D Main Menu diorama scene (Defilade-inspired realistic military miniature aesthetic):
## - Telephoto camera (FOV 23 deg, pitch ~35 deg) with subtle breathing & tilt-shift DoF
## - Asymmetric composition (focal trench at ~58% horizontal, leaving left third dark for UI)
## - Strict circular & communication-trench exclusion mask (zero vegetation inside dugout/sandbags)
## - Realistic alpha-cutout crossed/curved grass cards with Simplex clustering & diagonal wind shader
##   (automatically loads external .glb / .png if placed at the configured paths below)
## - Desynchronized skeletal tactical idle animation for the 4 soldiers (with Mixamo .glb/.fbx hook)
## - Rounded irregular sandbags & caged amber-glass trench lantern

@export var camera_fov := 23.0
@export var camera_pitch_deg := 34.5
@export var dof_focus_dist := 25.5
@export var dof_blur_amount := 0.22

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

var _cam: Camera3D
var _lantern: OmniLight3D
var _flag_rig: FlagPoleRig
var _animators: Array = []
var _anim_cfg: SoldierAnimConfig
var _t := 0.0
var _cam_base_pos := Vector3(-1.4, 14.8, 20.6)
var _cam_target := Vector3(-1.8, 0.3, -0.5)
# Lightweight menu trench combat choreography (pooled puffs, tracers, crouch/duck & return-fire timers)
var _combat_soldiers: Array = []  # [{node, base_y, duck, recoil, state_t, phase, fire_dir}]
var _menu_vfx: Array = []         # pooled lightweight particles/tracers
var _menu_flash_light: OmniLight3D = null
var _menu_flash_life := 0.0
var _incoming_timer := 1.4
var _menu_rng := RandomNumberGenerator.new()
var _modal_throttled := false
var _throttle_acc := 0.0


func set_modal_throttled(on: bool) -> void:
	_modal_throttled = on


func _ready() -> void:
	_setup_env_and_lights()
	_build_ground_and_trench()
	_build_sandbags_and_mast()
	_spawn_soldiers()
	_build_grass_and_trees()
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

	# Warm localized lantern inside the horseshoe trench edge (soft amber, no white blowout)
	_lantern = OmniLight3D.new()
	_lantern.light_color = Color(1.0, 0.60, 0.24)
	_lantern.light_energy = 2.15
	_lantern.omni_range = 5.6
	_lantern.omni_attenuation = 1.85
	_lantern.shadow_enabled = true
	_lantern.position = Vector3(-0.9, 0.52, 1.35)
	add_child(_lantern)


## Returns 0.0 inside trench/sandbags/comm-trench, ramps 0..1 across transition band, 1.0 outside.
func _vegetation_mask(x: float, z: float) -> float:
	var d_pit := Vector2(x - TRENCH_CENTER.x, z - TRENCH_CENTER.y).length()
	if d_pit < TRENCH_EXCLUSION_RADIUS:
		return 0.0
	var pit_m := clampf((d_pit - TRENCH_EXCLUSION_RADIUS) / TRENCH_TRANSITION_WIDTH, 0.0, 1.0)
	# Communication trench exclusion + transition
	var comm_m := 1.0
	if z < -1.0 and z > -26.5:
		var tx := 0.6 + sin(z * 0.22) * 2.8 + (z + 1.2) * 0.18
		var dt := absf(x - tx)
		if dt < 2.05:
			return 0.0
		comm_m = clampf((dt - 2.05) / 0.85, 0.0, 1.0)
	return minf(pit_m, comm_m)


func _ground_height(x: float, z: float) -> float:
	var y := sin(x * 0.12) * 0.28 + cos(z * 0.15) * 0.22
	var d_pit := Vector2(x - TRENCH_CENTER.x, z - TRENCH_CENTER.y).length()
	if d_pit < 3.1:
		y -= 1.05 * (1.0 - smoothstep(1.9, 3.1, d_pit))
	elif d_pit < 4.5:
		y += 0.28 * (1.0 - absf(d_pit - 3.7) / 0.8)
	if z < -1.2 and z > -26.0:
		var tx := 0.6 + sin(z * 0.22) * 2.8 + (z + 1.2) * 0.18
		var dt := absf(x - tx)
		if dt < 1.35:
			y -= 0.95 * (1.0 - smoothstep(0.6, 1.35, dt))
		elif dt < 2.4:
			y += 0.22 * (1.0 - absf(dt - 1.85) / 0.55)
	return y


func _build_ground_and_trench() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 64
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
	var pit_c := Vector3(TRENCH_CENTER.x, -0.55, TRENCH_CENTER.y)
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
		Color(0.86, 0.80, 0.68),
		Color(0.76, 0.71, 0.60),
		Color(0.92, 0.85, 0.72),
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
	for layer in range(3):
		var count := 24 if layer < 2 else 18
		for k in range(count):
			if layer == 2 and rng.randf() < 0.32:
				continue
			var ang := -0.35 + (TAU - 0.95) * float(k) / float(count - 1) + layer * 0.13 + rng.randf_range(-0.04, 0.04)
			var rad := 2.72 + layer * 0.10 + rng.randf_range(-0.08, 0.08)
			var bag := MeshInstance3D.new()
			bag.mesh = bag_mesh
			bag.material_override = bag_mats[rng.randi() % bag_mats.size()]
			bag.position = pit_c + Vector3(cos(ang) * rad, layer * 0.145 + rng.randf_range(-0.015, 0.015), sin(ang) * rad)
			bag.rotation = Vector3(
				rng.randf_range(-0.11, 0.11),
				-ang + PI * 0.5 + rng.randf_range(-0.16, 0.16),
				rng.randf_range(-0.09, 0.09)
			)
			bag.scale = Vector3(rng.randf_range(0.90, 1.14), rng.randf_range(0.88, 1.12), rng.randf_range(0.92, 1.12))
			add_child(bag)

	# Offset radio/flag mast to rear-right edge of dugout for clean flag clearance (no soldier clipping)
	var mast_xz := Vector2(1.72, -1.62)
	var metal_mat := StandardMaterial3D.new()
	metal_mat.albedo_color = Color(0.30, 0.31, 0.29)
	metal_mat.metallic = 0.38
	metal_mat.roughness = 0.65
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.035
	pm.bottom_radius = 0.055
	pm.height = 4.6
	pole.mesh = pm
	pole.material_override = metal_mat
	pole.position = Vector3(mast_xz.x, 1.4, mast_xz.y)
	add_child(pole)
	for h in [2.65, 3.15]:
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.85, 0.04, 0.04)
		bar.mesh = bm
		bar.material_override = metal_mat
		bar.position = Vector3(mast_xz.x, h, mast_xz.y)
		bar.rotation.y = 0.45
		add_child(bar)

	# Physical Verlet campaign flag hoisted high on the mast with clean clearance above all soldiers
	var fcfg := FlagConfig.default_config()
	fcfg.pole_height = 4.6
	fcfg.hoist_max_y = 4.35
	fcfg.hoist_min_y = 2.05
	fcfg.flag_width = 1.55
	fcfg.flag_height = 0.96
	fcfg.pole_radius = 0.055
	fcfg.wind_base_dir = Vector3(0.92, 0.08, 0.38)
	fcfg.wind_strength = 12.0
	fcfg.gust_strength = 5.5
	var menu_fac := fcfg.menu_faction
	if menu_fac == "LAST_PLAYED":
		menu_fac = "GERMAN" if int(Settings.battle.get("side", 0)) == 0 else "SOVIET"
	_flag_rig = FlagPoleRig.new()
	_flag_rig.position = Vector3(mast_xz.x, -0.82, mast_xz.y)
	add_child(_flag_rig)
	_flag_rig.setup(fcfg, menu_fac, 1.0, false, true)

	# Detailed dark-metal caged trench lantern with warm amber glass (no pure-white blowout)
	_build_lantern_prop(Vector3(-0.9, 0.20, 1.35))


func _build_lantern_prop(pos: Vector3) -> void:
	var root := Node3D.new()
	root.position = pos
	add_child(root)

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


func _spawn_soldiers() -> void:
	# 4 AI 3D rigged soldiers driven by SoldierAnimator with distinct tactical roles & social glances
	_anim_cfg = SoldierAnimConfig.default_config()
	var spots := [
		# Positioned crouched/braced behind the sandbag parapet actually gripping rifles in combat cover
		{"path": "res://assets/models/soldiers/su_officer.glb", "pos": Vector3(-0.35, -0.82, -1.20), "yaw": 2.95, "state": SoldierAnimator.State.AIM, "seed": 19411, "dir": Vector3(-0.2, 0.05, -1.0), "wpn": "ppsh"},
		{"path": "res://assets/models/soldiers/su_rifleman.glb", "pos": Vector3(1.85, -0.82, -0.25), "yaw": -1.75, "state": SoldierAnimator.State.COVER, "seed": 19412, "dir": Vector3(0.95, 0.04, -0.35), "wpn": "mosin"},
		{"path": "res://assets/models/soldiers/su_rifleman_pilotka.glb", "pos": Vector3(-0.95, -0.82, -0.28), "yaw": 1.85, "state": SoldierAnimator.State.AIM, "seed": 19413, "dir": Vector3(-0.92, 0.04, -0.38), "wpn": "mosin"},
		{"path": "res://assets/models/soldiers/su_medic.glb", "pos": Vector3(1.25, -0.82, 1.18), "yaw": -0.65, "state": SoldierAnimator.State.CROUCH, "seed": 19414, "dir": Vector3(0.75, 0.04, 0.65), "wpn": "mosin"},
	]
	_menu_rng.seed = 194199
	_menu_flash_light = OmniLight3D.new()
	_menu_flash_light.light_color = Color(1.0, 0.72, 0.36)
	_menu_flash_light.omni_range = 4.2
	_menu_flash_light.shadow_enabled = false
	_menu_flash_light.visible = false
	add_child(_menu_flash_light)
	for sp in spots:
		if not ResourceLoader.exists(sp["path"]):
			continue
		var ps: PackedScene = load(sp["path"])
		if ps == null:
			continue
		var inst := ps.instantiate() as Node3D
		var p: Vector3 = sp["pos"]
		p.y = _ground_height(p.x, p.z)
		inst.position = p
		inst.rotation.y = sp["yaw"]
		add_child(inst)

		# Attach real 3D rifle/SMG to WeaponSocket_R in chest/parapet firing position
		var wdef := WeaponMesh.get_weapon(str(sp.get("wpn", "mosin")), "smg" if str(sp.get("wpn", "")) == "ppsh" else "rifle")
		if wdef.has("mesh") and wdef["mesh"] != null:
			var w_sock := Node3D.new()
			w_sock.name = "WeaponSocket_R"
			w_sock.position = Vector3(0.14, 1.16, -0.26)
			w_sock.rotation = Vector3(-0.06, 0.08, 0.0)
			inst.add_child(w_sock)
			var wmi := MeshInstance3D.new()
			wmi.mesh = wdef["mesh"]
			w_sock.add_child(wmi)

		var anim := SoldierAnimator.new()
		add_child(anim)
		anim.height_fn = Callable(self, "_ground_height")
		anim.setup(inst, int(sp["state"]), int(sp["seed"]), _anim_cfg)
		anim.micro_action_started.connect(_on_soldier_micro_action)
		_animators.append(anim)
		_combat_soldiers.append({
			"node": inst, "base_y": p.y, "duck": _menu_rng.randf_range(0.12, 0.35),
			"target_duck": 0.18, "recoil": 0.0, "state_t": _menu_rng.randf_range(0.6, 2.4),
			"burst_left": 0, "burst_cd": 0.0, "fire_dir": (sp["dir"] as Vector3).normalized(),
		})


## Subtle social interaction: when one soldier shifts posture or checks gear, nearby comrades
## occasionally glance toward him after a natural 0.5s..1.2s delay.
func _on_soldier_micro_action(actor: Node3D, world_pos: Vector3, _action: String) -> void:
	for a in _animators:
		var sa: SoldierAnimator = a
		if sa.root_node != actor:
			sa.notify_comrade_motion(world_pos)


## Generates a 256x256 RGBA alpha-cutout texture of fine curved dry steppe grass blades
## (dark roots -> olive/straw mid -> golden sunlit tips).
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

	for _i in range(11500):
		var x := rng.randf_range(-24.0, 24.0)
		var z := rng.randf_range(-22.0, 18.0)
		var mask := _vegetation_mask(x, z)
		if mask <= 0.001:
			continue
		# Smooth density drop in the transition band just outside the sandbags
		if mask < 1.0 and rng.randf() > mask * 0.85:
			continue
		# Simplex clumping: dense tufts & natural thin patches
		var clump := (noise.get_noise_2d(x, z) + 1.0) * 0.5
		if rng.randf() > lerpf(0.28, 1.0, clump):
			continue
		var y := _ground_height(x, z)
		var s := rng.randf_range(0.75, 1.45) * lerpf(0.42, 1.0, mask)
		var h_s := s * rng.randf_range(0.85, 1.45) * lerpf(0.75, 1.2, clump)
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

	# Framing background pines ONLY (removed straight row of green broad-leaf shrubs left of trench!)
	var pine := FoliageLib.get_mesh("pine_tree_01")
	if pine != null:
		for tp in [Vector3(11.0, 0.0, -7.8), Vector3(-9.5, 0.0, -10.2)]:
			if _vegetation_mask(tp.x, tp.z) < 0.99:
				continue
			var tmi := MeshInstance3D.new()
			tmi.mesh = pine
			tmi.position = Vector3(tp.x, _ground_height(tp.x, tp.z) - 0.08, tp.z)
			tmi.scale = Vector3(0.85, 0.85, 0.85)
			add_child(tmi)


func _setup_camera() -> void:
	_cam = Camera3D.new()
	_cam.fov = camera_fov
	_cam.far = 160.0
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
	if _modal_throttled:
		_throttle_acc += delta
		if _throttle_acc < 0.05:
			return
		delta = _throttle_acc
		_throttle_acc = 0.0
	_t += delta
	# Subtle organic breathing of the telephoto lens
	if _cam != null:
		var sway := Vector3(sin(_t * 0.28) * 0.14, sin(_t * 0.41) * 0.06, cos(_t * 0.23) * 0.10)
		_cam.look_at_from_position(_cam_base_pos + sway, _cam_target, Vector3.UP)
	# Gentle warm lantern flicker
	if _lantern != null:
		_lantern.light_energy = 2.05 + sin(_t * 7.3) * 0.16 + cos(_t * 13.1) * 0.09

	# High-fluidity layered skeletal animation (springs, breathing, Look-At, social glances)
	var cpos := _cam.global_position if _cam != null else Vector3.ZERO
	for a in _animators:
		(a as SoldierAnimator).tick_standalone(delta, cpos)
	_tick_trench_combat(delta)


func _tick_trench_combat(delta: float) -> void:
	var dt := minf(delta, 0.05)
	if _menu_flash_life > 0.0:
		_menu_flash_life -= dt
		if _menu_flash_life <= 0.0 and _menu_flash_light != null:
			_menu_flash_light.visible = false

	# 1. Periodic incoming distant enemy tracers + sandbag dust/spark impacts
	_incoming_timer -= dt
	if _incoming_timer <= 0.0:
		_incoming_timer = _menu_rng.randf_range(1.35, 2.75)
		var ang := _menu_rng.randf_range(-2.6, -0.5)
		var impact := Vector3(TRENCH_CENTER.x + cos(ang) * 2.85, 0.25, TRENCH_CENTER.y + sin(ang) * 2.85)
		var src := impact + Vector3(cos(ang) * 26.0, 2.2, sin(ang) * 26.0)
		_spawn_menu_tracer(src, impact, Color(1.0, 0.72, 0.34, 0.92))
		_spawn_menu_puff(impact, Color(0.58, 0.48, 0.34, 0.78), 0.36, 1.4, 0.65, Vector3(0.0, 1.4, 0.0), false)
		_spawn_menu_puff(impact + Vector3(0, 0.06, 0), Color(1.0, 0.76, 0.32, 0.95), 0.20, 0.4, 0.14, Vector3(0.0, 0.8, 0.0), true)
		# Nearby trench soldiers flinch/duck quickly behind the sandbags!
		for cs in _combat_soldiers:
			var n: Node3D = cs["node"]
			if n.position.distance_to(impact) < 3.6:
				cs["target_duck"] = 0.42
				cs["state_t"] = _menu_rng.randf_range(0.85, 1.55)
				cs["burst_left"] = 0

	# 2. Desynchronized cover combat loop for the 4 trench soldiers (peek -> aim -> short burst -> duck)
	for cs in _combat_soldiers:
		var n: Node3D = cs["node"]
		cs["state_t"] = float(cs["state_t"]) - dt
		if float(cs["state_t"]) <= 0.0:
			if float(cs["target_duck"]) > 0.25:
				# Rise up to parapet to aim & return fire
				cs["target_duck"] = _menu_rng.randf_range(0.08, 0.16)
				cs["burst_left"] = _menu_rng.randi_range(2, 4)
				cs["burst_cd"] = 0.25
				cs["state_t"] = _menu_rng.randf_range(1.6, 2.8)
			else:
				# Crouch back down into cover
				cs["target_duck"] = _menu_rng.randf_range(0.28, 0.40)
				cs["state_t"] = _menu_rng.randf_range(1.2, 2.4)
		if int(cs["burst_left"]) > 0:
			cs["burst_cd"] = float(cs["burst_cd"]) - dt
			if float(cs["burst_cd"]) <= 0.0:
				cs["burst_left"] = int(cs["burst_left"]) - 1
				cs["burst_cd"] = _menu_rng.randf_range(0.14, 0.24)
				cs["recoil"] = 0.12
				var fdir: Vector3 = cs["fire_dir"]
				var muzzle := n.position + Vector3(0.0, 1.25 - float(cs["duck"]), 0.0) + fdir * 0.55
				_spawn_menu_puff(muzzle, Color(1.0, 0.72, 0.28, 0.95), 0.24, 1.2, 0.06, Vector3.ZERO, true)
				_spawn_menu_puff(muzzle + fdir * 0.15, Color(0.75, 0.73, 0.70, 0.30), 0.18, 0.65, 0.45, fdir * 0.8 + Vector3(0, 0.4, 0), false)
				if _menu_rng.randf() < 0.45:
					_spawn_menu_tracer(muzzle, muzzle + fdir * 24.0, Color(1.0, 0.86, 0.46, 0.90))
				if _menu_flash_light != null:
					_menu_flash_light.position = muzzle
					_menu_flash_light.light_energy = 2.4
					_menu_flash_light.visible = true
					_menu_flash_life = 0.06

		# Smooth damped crouch/duck & shoulder recoil
		cs["duck"] = lerpf(float(cs["duck"]), float(cs["target_duck"]), clampf(dt * 7.5, 0.0, 1.0))
		cs["recoil"] = maxf(0.0, float(cs["recoil"]) - dt * 0.85)
		n.position.y = float(cs["base_y"]) - float(cs["duck"])
		n.rotation.x = -float(cs["recoil"]) * 0.55

	# 3. Step lightweight menu VFX
	var keep: Array = []
	for v in _menu_vfx:
		v["life"] = float(v["life"]) - dt
		var mi: MeshInstance3D = v["mi"]
		if float(v["life"]) <= 0.0:
			mi.queue_free()
			continue
		mi.position += (v["vel"] as Vector3) * dt
		var g: float = float(v["grow"])
		if g != 0.0:
			mi.scale += Vector3(g, g, g) * dt
		keep.append(v)
	_menu_vfx = keep


func _spawn_menu_puff(pos: Vector3, col: Color, sz: float, grow: float, life: float, vel: Vector3, glow: bool) -> void:
	if _menu_vfx.size() > 36:
		return
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(sz, sz)
	mi.mesh = qm
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = col
	if ResourceLoader.exists("res://assets/textures/vfx/vfx_smoke.png"):
		m.albedo_texture = load("res://assets/textures/vfx/vfx_smoke.png")
	if glow:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	add_child(mi)
	_menu_vfx.append({"mi": mi, "vel": vel, "grow": grow, "life": life})


func _spawn_menu_tracer(a: Vector3, b: Vector3, col: Color) -> void:
	if _menu_vfx.size() > 36:
		return
	var d := b - a
	var dist := d.length()
	if dist < 1.0:
		return
	var dir := d / dist
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.03, 0.03, 2.2)
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = col
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.position = a + dir * 1.1
	mi.look_at(b, Vector3.UP)
	_menu_vfx.append({"mi": mi, "vel": dir * 140.0, "grow": 0.0, "life": minf(0.25, dist / 140.0)})
