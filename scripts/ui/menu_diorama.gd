class_name MenuDiorama
extends Node3D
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
	env.glow_intensity = 0.38
	env.glow_bloom = 0.12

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
		Color(0.41, 0.36, 0.26),
		Color(0.36, 0.32, 0.23),
		Color(0.45, 0.39, 0.28),
	]
	var bag_mats: Array = []
	for col in bag_tones:
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = 0.96
		bag_mats.append(m)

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

	# Central radio/field-phone mast & crossbars
	var metal_mat := StandardMaterial3D.new()
	metal_mat.albedo_color = Color(0.30, 0.31, 0.29)
	metal_mat.metallic = 0.38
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
	# 4 AI 3D rigged soldiers idling inside the horseshoe trench with distinct tactical roles
	var spots := [
		{"path": "res://assets/models/soldiers/su_officer.glb", "pos": Vector3(0.30, -0.82, 0.45), "yaw": 2.45, "role": "radio", "speed": 0.92, "phase": 0.3},
		{"path": "res://assets/models/soldiers/su_rifleman.glb", "pos": Vector3(1.50, -0.82, 0.65), "yaw": -0.55, "role": "lookout_a", "speed": 1.07, "phase": 2.1},
		{"path": "res://assets/models/soldiers/su_rifleman_pilotka.glb", "pos": Vector3(-0.35, -0.82, -0.45), "yaw": 2.15, "role": "lookout_b", "speed": 0.86, "phase": 4.0},
		{"path": "res://assets/models/soldiers/su_medic.glb", "pos": Vector3(1.15, -0.82, -0.75), "yaw": -2.25, "role": "ready", "speed": 1.14, "phase": 5.6},
	]
	for sp in spots:
		if not ResourceLoader.exists(sp["path"]):
			continue
		var ps: PackedScene = load(sp["path"])
		if ps == null:
			continue
		var inst := ps.instantiate() as Node3D
		inst.position = sp["pos"]
		inst.rotation.y = sp["yaw"]
		add_child(inst)
		_setup_soldier_animation(inst, sp)


## Connects embedded AnimationPlayer clips (if present) or captures Skeleton3D bones for procedural idle.
## --- ONDE PLUGAR CLIPES EXTERNOS (.glb / .fbx do Mixamo) ---
## Se você importar um clipe de idle do Mixamo para o soldado, basta adicionar o AnimationPlayer
## com a animação chamada "idle" (ou qualquer nome) na cena do soldado: o bloco abaixo detecta
## automaticamente e toca com speed_scale + offset aleatório dessincronizado.
func _setup_soldier_animation(inst: Node3D, sp: Dictionary) -> void:
	var anim_player := _find_animation_player(inst)
	var has_clip := false
	if anim_player != null:
		var anims := anim_player.get_animation_list()
		if not anims.is_empty():
			var clip := anims[0]
			for a in anims:
				if str(a).to_lower().contains("idle"):
					clip = a
					break
			anim_player.play(clip)
			anim_player.speed_scale = float(sp["speed"])
			anim_player.seek(fmod(float(sp["phase"]) * 0.7, maxf(0.1, anim_player.current_animation_length)), true)
			has_clip = true

	var skel := _find_skeleton(inst)
	var bones := {}
	var rest_rots := {}
	if skel != null:
		for bname in ["pelvis", "spine", "chest", "neck", "head", "upper_arm_l", "upper_arm_r", "forearm_l", "forearm_r", "thigh_l", "thigh_r"]:
			var idx := skel.find_bone(bname)
			if idx >= 0:
				bones[bname] = idx
				rest_rots[bname] = skel.get_bone_pose_rotation(idx)

	_soldiers.append({
		"node": inst,
		"skel": skel,
		"bones": bones,
		"rest_rots": rest_rots,
		"has_clip": has_clip,
		"role": sp["role"],
		"speed": float(sp["speed"]),
		"base_pos": sp["pos"],
		"base_yaw": float(sp["yaw"]),
		"phase": float(sp["phase"]),
	})


func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n as Skeleton3D
	for c in n.get_children():
		var found := _find_skeleton(c)
		if found != null:
			return found
	return null


func _find_animation_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n as AnimationPlayer
	for c in n.get_children():
		var found := _find_animation_player(c)
		if found != null:
			return found
	return null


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

	# Framing Poly Haven trees & shrubs kept STRICTLY outside the trench exclusion zone (>= 7.5 m)
	var bush := FoliageLib.get_mesh("shrub_01")
	if bush != null:
		for bp in [Vector3(9.2, 0.0, 2.8), Vector3(-7.8, 0.0, 1.8), Vector3(8.8, 0.0, -5.8)]:
			if _vegetation_mask(bp.x, bp.z) < 0.99:
				continue
			var bmi := MeshInstance3D.new()
			bmi.mesh = bush
			bmi.position = Vector3(bp.x, _ground_height(bp.x, bp.z) - 0.05, bp.z)
			bmi.scale = Vector3(1.05, 1.05, 1.05)
			add_child(bmi)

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
	_t += delta
	# Subtle organic breathing of the telephoto lens
	if _cam != null:
		var sway := Vector3(sin(_t * 0.28) * 0.14, sin(_t * 0.41) * 0.06, cos(_t * 0.23) * 0.10)
		_cam.look_at_from_position(_cam_base_pos + sway, _cam_target, Vector3.UP)
	# Gentle warm lantern flicker
	if _lantern != null:
		_lantern.light_energy = 2.05 + sin(_t * 7.3) * 0.16 + cos(_t * 13.1) * 0.09

	# Desynchronized tactical idle animation for the 4 soldiers
	for s in _soldiers:
		if bool(s["has_clip"]):
			continue
		var t: float = _t * float(s["speed"]) + float(s["phase"])
		var role: String = s["role"]
		var node: Node3D = s["node"]
		var skel: Skeleton3D = s["skel"]
		var bones: Dictionary = s["bones"]
		var rest: Dictionary = s["rest_rots"]

		# Subtle weight shift between legs
		var shift := sin(t * 0.55) * 0.025
		var base_p: Vector3 = s["base_pos"]
		node.position = Vector3(base_p.x + shift, base_p.y, base_p.z)

		if skel != null and not bones.is_empty():
			# Breathing in spine/chest
			var breath := sin(t * 1.45) * 0.032
			if bones.has("spine"):
				skel.set_bone_pose_rotation(bones["spine"], (rest["spine"] as Quaternion) * Quaternion(Vector3.RIGHT, breath * 0.6))
			if bones.has("chest"):
				var torso_yaw := sin(t * 0.42) * (0.10 if role.begins_with("lookout") else 0.05)
				skel.set_bone_pose_rotation(bones["chest"], (rest["chest"] as Quaternion) * Quaternion.from_euler(Vector3(breath, torso_yaw, shift * 0.8)))
			# Head & neck scanning the horizon or glancing toward mast/comrade
			var head_yaw := 0.0
			var head_pitch := 0.0
			if role == "radio":
				head_yaw = sin(t * 0.65) * 0.24
				head_pitch = -0.14 + sin(t * 0.9) * 0.07  # glancing up at radio mast
			elif role == "lookout_a":
				head_yaw = sin(t * 0.48) * 0.36 + sin(t * 1.1) * 0.06
				head_pitch = 0.03 * sin(t * 0.7)
			elif role == "lookout_b":
				head_yaw = cos(t * 0.44) * 0.34
				head_pitch = -0.02 + 0.04 * sin(t * 0.6)
			else:  # ready / weapon adjust
				head_yaw = sin(t * 0.58) * 0.20
				head_pitch = 0.08 + sin(t * 0.85) * 0.05
			if bones.has("neck"):
				skel.set_bone_pose_rotation(bones["neck"], (rest["neck"] as Quaternion) * Quaternion.from_euler(Vector3(head_pitch * 0.4, head_yaw * 0.4, 0.0)))
			if bones.has("head"):
				skel.set_bone_pose_rotation(bones["head"], (rest["head"] as Quaternion) * Quaternion.from_euler(Vector3(head_pitch * 0.6, head_yaw * 0.6, 0.0)))
			# Subtle arm/shoulder micro-adjustment by role
			if bones.has("upper_arm_r"):
				var arm_x := (0.28 + sin(t * 0.9) * 0.05) if role == "radio" else (0.10 + sin(t * 0.75) * 0.04)
				skel.set_bone_pose_rotation(bones["upper_arm_r"], (rest["upper_arm_r"] as Quaternion) * Quaternion(Vector3.RIGHT, arm_x))
			if bones.has("upper_arm_l"):
				var arm_l := 0.08 + cos(t * 0.72) * 0.035
				skel.set_bone_pose_rotation(bones["upper_arm_l"], (rest["upper_arm_l"] as Quaternion) * Quaternion(Vector3.RIGHT, arm_l))
		else:
			# Fallback if model has no Skeleton3D
			node.rotation.y = float(s["base_yaw"]) + sin(t * 0.55) * 0.14
			node.scale.y = 1.0 + sin(t * 1.45) * 0.008
