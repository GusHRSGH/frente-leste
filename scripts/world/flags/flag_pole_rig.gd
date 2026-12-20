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
	var diff := target_y - cloth.hoist_top_y
	var max_step := config.hoist_speed * minf(delta, 0.05)
	cloth.hoist_top_y += clampf(diff, -max_step, max_step)
