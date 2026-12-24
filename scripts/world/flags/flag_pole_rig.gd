class_name FlagPoleRig
extends Node3D
## Complete physical flagpole rig:
## - Optional mast cylinder + finial pulley bracket at top + fine halyard rope + lower tie cleat
## - Embedded FlagClothPhysics with Verlet simulation
## - Smooth dynamic raising/lowering connected directly to capture progress (0.0 -> 1.0),
##   cleanly swapping texture at neutral (0.0) while cloth reacts with real drag & inertia.

var config: FlagConfig
var cloth: FlagClothPhysics
var _current_faction := "NEUTRAL"
var _desired_faction := "NEUTRAL"
var _target_hoist_y := 4.15
const ROPE_OUT := 0.13  # how far from the mast the strand is that the men haul on
var _strand: StandardMaterial3D
var _bare := false  # nobody's flag: an empty mast


## The other strand of the rope, on the windward side, for men to haul on.
func haul_rope() -> void:
	_bare = true
	for c in get_children():  # out here the mast is a trimmed spruce, grey from the weather
		if c is MeshInstance3D and (c as MeshInstance3D).mesh is CylinderMesh and ((c as MeshInstance3D).mesh as CylinderMesh).height >= config.pole_height:
			var wood := StandardMaterial3D.new()
			wood.albedo_color = Color(0.46, 0.41, 0.34)
			wood.roughness = 0.95
			(c as MeshInstance3D).material_override = wood
	var out := -Vector3(config.wind_base_dir.x, 0.0, config.wind_base_dir.z).normalized() * ROPE_OUT
	var img := Image.create(4, 16, false, Image.FORMAT_RGB8)  # twisted hemp
	for y in range(16):
		for x in range(4):
			img.set_pixel(x, y, Color(0.66, 0.58, 0.43) if (x * 4 + y) % 16 < 10 else Color(0.36, 0.30, 0.21))
	_strand = StandardMaterial3D.new()
	_strand.albedo_texture = ImageTexture.create_from_image(img)
	_strand.roughness = 0.96
	var long := config.hoist_max_y - 0.45
	_strand.uv1_scale = Vector3(1.0, long / 0.09, 1.0)
	var m := CylinderMesh.new()
	m.top_radius = 0.011
	m.bottom_radius = 0.011
	m.height = long
	m.radial_segments = 6
	m.rings = 1
	m.cap_top = false
	m.cap_bottom = false
	var rope := MeshInstance3D.new()
	rope.mesh = m
	rope.material_override = _strand
	rope.position = out + Vector3(0.0, 0.45 + long * 0.5, 0.0)
	add_child(rope)
	# What is left over lies in rings at the foot of the mast.
	for i in range(3):
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.085 + 0.012 * i
		tm.outer_radius = tm.inner_radius + 0.022
		tm.rings = 14
		tm.ring_segments = 5
		ring.mesh = tm
		ring.material_override = _strand
		ring.position = out * 1.5 + Vector3(0.015 * i, 0.02 + 0.017 * i, -0.012 * i)
		add_child(ring)
	cloth.visible = _current_faction != "NEUTRAL"


## So many metres of rope have run through their hands: the twist of the strand goes along.
func pull(metres: float) -> void:
	if _strand != null:
		_strand.uv1_offset.y = -fposmod(metres / 0.09, 1.0)


func setup(cfg: FlagConfig, initial_faction: String, initial_progress := 1.0, build_pole := true, full_lod := false) -> void:
	config = cfg if cfg != null else FlagConfig.default_config()
	_current_faction = initial_faction.to_upper()
	_desired_faction = _current_faction
	_target_hoist_y = lerpf(config.hoist_min_y, config.hoist_max_y, clampf(initial_progress, 0.0, 1.0))

	var metal_mat := StandardMaterial3D.new()
	metal_mat.albedo_color = Color(0.24, 0.25, 0.23)
	metal_mat.metallic = 0.45
	metal_mat.roughness = 0.62

	var rope_mat := StandardMaterial3D.new()
	rope_mat.albedo_color = Color(0.62, 0.56, 0.44)
	rope_mat.roughness = 0.96

	# 1. Mast pole (optional when attaching to an existing mast like the Menu trench radio pole)
	if build_pole:
		var pole := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = config.pole_radius * 0.72
		pm.bottom_radius = config.pole_radius
		pm.height = config.pole_height
		pole.mesh = pm
		pole.material_override = metal_mat
		pole.position.y = config.pole_height * 0.5
		add_child(pole)

	# 2. Top pulley finial & bracket
	var pulley := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = config.pole_radius * 1.15
	sm.height = config.pole_radius * 2.1
	pulley.mesh = sm
	pulley.material_override = metal_mat
	pulley.position.y = config.hoist_max_y + 0.14
	add_child(pulley)

	# 3. Fine halyard rope running parallel to the mast + lower tie-off cleat
	var wind_dir := config.wind_base_dir.normalized()
	var rope_off := Vector3(wind_dir.x, 0.0, wind_dir.z).normalized() * (config.pole_radius + 0.015)
	var rope := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 0.008
	rm.bottom_radius = 0.008
	rm.height = config.hoist_max_y - 0.6
	rope.mesh = rm
	rope.material_override = rope_mat
	rope.position = rope_off + Vector3(0.0, 0.6 + (config.hoist_max_y - 0.6) * 0.5, 0.0)
	add_child(rope)

	var cleat := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.04, 0.14, 0.04)
	cleat.mesh = cm
	cleat.material_override = metal_mat
	cleat.position = rope_off * 1.1 + Vector3(0.0, 1.05, 0.0)
	add_child(cleat)

	# 4. Verlet cloth flag attached to the halyard
	cloth = FlagClothPhysics.new()
	add_child(cloth)
	cloth.setup(config, _current_faction, _target_hoist_y, full_lod)


## Updates target capture state (faction: "GERMAN"|"SOVIET"|"NEUTRAL", progress: 0..1).
func set_capture_state(faction: String, progress_01: float) -> void:
	_desired_faction = faction.to_upper()
	_target_hoist_y = lerpf(config.hoist_min_y, config.hoist_max_y, clampf(progress_01, 0.0, 1.0))


func _process(delta: float) -> void:
	if cloth == null or config == null:
		return
	var target_y := _target_hoist_y
	# If faction changed, pull down to neutral first before swapping texture & raising
	if _desired_faction != _current_faction:
		target_y = config.hoist_min_y
		if absf(cloth.hoist_top_y - config.hoist_min_y) < 0.08:
			_current_faction = _desired_faction
			cloth.set_faction(_current_faction)
			if _bare:
				cloth.visible = _current_faction != "NEUTRAL"
	var diff := target_y - cloth.hoist_top_y
	var max_step := config.hoist_speed * minf(delta, 0.05)
	cloth.hoist_top_y += clampf(diff, -max_step, max_step)
