extends Node3D
## Side-by-side validation showcase for all 9 newly generated Trellis 2 soldiers + fluid locomotion/IK.
## Run with: Godot_v4.3-stable_win64_console.exe --path . res://scripts/debug/soldier_showcase.tscn

const SoldierModel = preload("res://scripts/units/soldier_model.gd")

const LINEUP := [
	{"id": "de_rifleman", "soviet": false, "role": "rifleman", "rank": "private", "weapon": "rifle", "pose": "stand", "gun": "aim", "moving": false, "speed": 0.0, "label": "DE RIFLEMAN (AIM)"},
	{"id": "de_officer", "soviet": false, "role": "officer", "rank": "officer", "weapon": "smg", "pose": "stand", "gun": "carry", "moving": true, "speed": 1.65, "label": "DE OFFICER (WALK)"},
	{"id": "de_medic", "soviet": false, "role": "medic", "rank": "private", "weapon": "pistol", "pose": "stand", "gun": "carry", "moving": true, "speed": 3.55, "label": "DE MEDIC (RUN)"},
	{"id": "de_crew", "soviet": false, "role": "crew", "rank": "private", "weapon": "smg", "pose": "crouch", "gun": "low", "moving": false, "speed": 0.0, "label": "DE CREW (CROUCH)"},
	{"id": "su_rifleman", "soviet": true, "role": "rifleman", "rank": "private", "weapon": "rifle", "pose": "stand", "gun": "carry", "moving": true, "speed": 4.9, "label": "SU RIFLEMAN (SPRINT)"},
	{"id": "su_rifleman_pilotka", "soviet": true, "role": "rifleman", "rank": "private", "weapon": "rifle", "head": "pilotka", "pose": "stand", "gun": "aim", "moving": false, "speed": 0.0, "label": "SU PILOTKA (FIRE)"},
	{"id": "su_officer", "soviet": true, "role": "officer", "rank": "officer", "weapon": "smg", "pose": "stand", "gun": "carry", "moving": false, "speed": 0.0, "label": "SU OFFICER (IDLE)"},
	{"id": "su_medic", "soviet": true, "role": "medic", "rank": "private", "weapon": "rifle", "pose": "stand", "gun": "carry", "moving": true, "speed": 3.4, "label": "SU MEDIC (RUN)"},
	{"id": "su_crew", "soviet": true, "role": "crew", "rank": "private", "weapon": "pistol", "pose": "crouch", "gun": "aim", "moving": true, "speed": 1.4, "label": "SU CREW (CR-WALK)"},
]

var _models: Array = []
var _cam: Camera3D
var _t := 0.0
var _shot_stage := 0
var _out_dir := "C:/Users/Diplomat 2/.gemini/antigravity/brain/1ecc1a3d-9370-4d4b-8074-46251198a6b1"


func _terrain_h(x: float, z: float) -> float:
	# Gentle continuous slope to validate Foot IK & sole alignment without hiding shins
	return clampf(x * 0.055, -0.35, 0.35)


func _ready() -> void:
	# Golden-hour directional sun + realistic matte sky (zero excessive bloom)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.56, 0.58, 0.56)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.68, 0.70, 0.66)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_hdr_threshold = 1.65
	env.glow_intensity = 0.25
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.65
	sun.light_color = Color(1.0, 0.93, 0.80)
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-34.0, -32.0, 0.0)
	add_child(sun)

	# Build sloped/cratered ground mesh matching _terrain_h
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := 14.0
	var steps := 48
	for iz in range(steps):
		for ix in range(steps):
			var x0 := -half + (2.0 * half * ix) / steps
			var x1 := -half + (2.0 * half * (ix + 1)) / steps
			var z0 := -half + (2.0 * half * iz) / steps
			var z1 := -half + (2.0 * half * (iz + 1)) / steps
			var p00 := Vector3(x0, _terrain_h(x0, z0), z0)
			var p10 := Vector3(x1, _terrain_h(x1, z0), z0)
			var p01 := Vector3(x0, _terrain_h(x0, z1), z1)
			var p11 := Vector3(x1, _terrain_h(x1, z1), z1)
			st.add_vertex(p00); st.add_vertex(p10); st.add_vertex(p11)
			st.add_vertex(p00); st.add_vertex(p11); st.add_vertex(p01)
	st.generate_normals()
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.28, 0.31, 0.20)
	gmat.roughness = 0.95
	var gmi := MeshInstance3D.new()
	gmi.mesh = st.commit()
	gmi.material_override = gmat
	add_child(gmi)

	# Spawn all 9 Trellis 2 soldier archetypes side by side
	var spacing := 1.15
	var start_x := -0.5 * float(LINEUP.size() - 1) * spacing
	for i in range(LINEUP.size()):
		var spec: Dictionary = LINEUP[i]
		var sm := SoldierModel.new()
		var fac := {"id": "soviet" if spec["soviet"] else "germany", "soviet": spec["soviet"]}
		var extra := {"rank": spec["rank"], "seed": 19410 + i * 37}
		sm.build(fac, spec["weapon"], spec["role"], extra)
		# Explicitly bind the exact Trellis 2 archetype GLB for showcase inspection
		var exact_mesh := sm.BodyMesh.hq_body(spec["id"])
		if exact_mesh != null and sm.meshes.size() > 0:
			sm.meshes[0].mesh = exact_mesh
		sm.height_fn = Callable(self, "_terrain_h")
		var sx := start_x + float(i) * spacing
		var sz := 0.0
		sm.position = Vector3(sx, _terrain_h(sx, sz), sz)
		# Face slightly towards camera so front + side stride are both clearly readable
		sm.rotation.y = PI + (0.28 if spec["moving"] else 0.08)
		add_child(sm)
		_models.append({"node": sm, "spec": spec})

		var lbl := Label3D.new()
		lbl.text = spec["label"]
		lbl.font_size = 24
		lbl.pixel_size = 0.0045
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.position = Vector3(sx, _terrain_h(sx, sz) + 1.58, sz)
		add_child(lbl)

	_cam = Camera3D.new()
	_cam.fov = 28.0
	add_child(_cam)
	_cam.look_at_from_position(Vector3(0.0, 2.35, 13.0), Vector3(0.0, 0.72, 0.0), Vector3.UP)


func _process(delta: float) -> void:
	_t += delta
	for i in range(_models.size()):
		var entry: Dictionary = _models[i]
		var sm: Node3D = entry["node"]
		var spec: Dictionary = entry["spec"]
		var p := {
			"pose": spec["pose"],
			"gun": spec["gun"],
			"moving": spec["moving"],
			"speed": spec["speed"],
			"suppression": 0.0,
			"morale": 85.0,
			"aim_pitch": 0.0,
		}
		if spec["label"].ends_with("(FIRE)") and fmod(_t, 0.9) < delta * 1.5:
			sm.on_fire()
		sm.animate(delta, p)

	if _shot_stage == 0 and _t >= 1.1:
		_shot_stage = 1
		var img := get_viewport().get_texture().get_image()
		img.save_png(_out_dir + "/print_trellis2_showcase_lineup.png")
		print("[SHOWCASE] Saved lineup screenshot.")
		# Move camera close to running/sprinting & aiming soldiers for detail/stride check
		_cam.look_at_from_position(Vector3(-0.3, 1.45, 4.2), Vector3(-0.3, 0.65, 0.0), Vector3.UP)
	elif _shot_stage == 1 and _t >= 1.9:
		_shot_stage = 2
		var img2 := get_viewport().get_texture().get_image()
		img2.save_png(_out_dir + "/print_trellis2_showcase_closeup.png")
		print("[SHOWCASE] Saved closeup screenshot.")
		get_tree().quit()
