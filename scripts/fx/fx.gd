extends Node3D
## Short-lived combat effects: tracers, dust, blood. Placeholder art for Milestone 1.

var _items: Array = []
var _lights: Array = []
var _tracer_mat: StandardMaterial3D
var _dust_mat: StandardMaterial3D
var _blood_mat: StandardMaterial3D
var _pool_mat: StandardMaterial3D
var _marker_mat: StandardMaterial3D
var _smoke_mat: StandardMaterial3D
var _dirt_mat: StandardMaterial3D
var _scorch_mat: StandardMaterial3D
var _tracer_mesh: BoxMesh
var _dust_mesh: SphereMesh
var _blood_mesh: BoxMesh


func _ready() -> void:
	_tracer_mat = _unshaded(Color(1.0, 0.85, 0.45, 0.9))
	_dust_mat = _unshaded(Color(0.55, 0.5, 0.42, 0.6))
	_blood_mat = StandardMaterial3D.new()
	_blood_mat.albedo_color = Color(0.45, 0.02, 0.02)
	_pool_mat = StandardMaterial3D.new()
	_pool_mat.albedo_color = Color(0.25, 0.01, 0.01)
	_pool_mat.roughness = 0.3
	_marker_mat = _unshaded(Color(1.0, 1.0, 1.0, 0.8))
	_smoke_mat = _unshaded(Color(0.32, 0.29, 0.25, 0.55))
	_dirt_mat = StandardMaterial3D.new()
	_dirt_mat.albedo_color = Color(0.16, 0.13, 0.09)
	_scorch_mat = StandardMaterial3D.new()
	_scorch_mat.albedo_color = Color(0.07, 0.06, 0.05)
	_scorch_mat.roughness = 1.0
	_tracer_mesh = BoxMesh.new()
	_tracer_mesh.size = Vector3(0.035, 0.035, 1.0)
	_dust_mesh = SphereMesh.new()
	_dust_mesh.radius = 0.15
	_dust_mesh.height = 0.3
	_blood_mesh = BoxMesh.new()
	_blood_mesh.size = Vector3(0.06, 0.06, 0.06)


func _unshaded(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = c
	return m


func _spawn(mesh: Mesh, mat: Material, pos: Vector3, life: float, vel := Vector3.ZERO, grow := 0.0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	m.global_position = pos
	_items.append({"node": m, "life": life, "vel": vel, "grow": grow})
	return m


func tracer(a: Vector3, b: Vector3) -> void:
	var d := b - a
	var length := d.length()
	if length < 0.5:
		return
	var dir := d / length
	if absf(dir.dot(Vector3.UP)) > 0.98:
		return
	var m := _spawn(_tracer_mesh, _tracer_mat, a + d * 0.5, 0.06)
	m.look_at(b, Vector3.UP)
	m.scale = Vector3(1.0, 1.0, length)


func muzzle_flash(p: Vector3) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.75, 0.4)
	light.light_energy = 2.5
	light.omni_range = 4.0
	light.shadow_enabled = false
	add_child(light)
	light.global_position = p
	_lights.append({"node": light, "life": 0.05})


func impact(p: Vector3) -> void:
	_spawn(_dust_mesh, _dust_mat, p, 0.35, Vector3(0.0, 0.6, 0.0), 2.0)


func blood_spray(p: Vector3, dir: Vector3) -> void:
	for i in range(6):
		var v := dir * randf_range(1.0, 3.0) + Vector3(randf_range(-1, 1), randf_range(0.5, 2.0), randf_range(-1, 1))
		_spawn(_blood_mesh, _blood_mat, p, 0.6, v)


func blood_pool(p: Vector3) -> void:
	var m := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	var r := randf_range(0.5, 0.9)
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = 0.01
	m.mesh = cm
	m.material_override = _pool_mat
	add_child(m)
	m.global_position = Vector3(p.x, p.y + 0.012, p.z)


func explosion(p: Vector3) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.7, 0.35)
	light.light_energy = 8.0
	light.omni_range = 10.0
	add_child(light)
	light.global_position = p + Vector3(0.0, 0.6, 0.0)
	_lights.append({"node": light, "life": 0.12})
	var flash := _spawn(_dust_mesh, _unshaded(Color(1.0, 0.8, 0.45, 0.9)), p, 0.09, Vector3.ZERO, 14.0)
	flash.scale = Vector3(3.0, 3.0, 3.0)
	for i in range(14):
		var v := Vector3(randf_range(-3, 3), randf_range(1.0, 5.0), randf_range(-3, 3))
		var m := _spawn(_dust_mesh, _smoke_mat, p + Vector3(randf_range(-0.4, 0.4), 0.2, randf_range(-0.4, 0.4)), randf_range(0.9, 1.8), v, randf_range(2.0, 4.0))
		m.scale = Vector3(1.5, 1.5, 1.5)
	for i in range(10):
		var v := Vector3(randf_range(-6, 6), randf_range(3.0, 8.0), randf_range(-6, 6))
		_spawn(_blood_mesh, _dirt_mat, p, 0.9, v)  # flying earth clods (fall with gravity)
	var m := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.1
	cm.bottom_radius = 1.1
	cm.height = 0.01
	m.mesh = cm
	m.material_override = _scorch_mat
	add_child(m)
	m.global_position = Vector3(p.x, p.y - 0.13, p.z)


## Big gun: flash, a blast of smoke and dust thrown up around the muzzle.
func muzzle_blast(p: Vector3, dir: Vector3) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.7, 0.35)
	light.light_energy = 6.0
	light.omni_range = 9.0
	add_child(light)
	light.global_position = p
	_lights.append({"node": light, "life": 0.08})
	var flash := _spawn(_dust_mesh, _unshaded(Color(1.0, 0.8, 0.4, 0.95)), p + dir * 0.4, 0.07, Vector3.ZERO, 10.0)
	flash.scale = Vector3(2.5, 2.5, 2.5)
	for i in range(8):
		var v := dir * randf_range(2.0, 7.0) + Vector3(randf_range(-1.5, 1.5), randf_range(0.0, 1.2), randf_range(-1.5, 1.5))
		var m := _spawn(_dust_mesh, _smoke_mat, p, randf_range(0.8, 1.6), v, randf_range(2.0, 3.5))
		m.scale = Vector3(1.3, 1.3, 1.3)


func sparks(p: Vector3, n: Vector3) -> void:
	var mat := _unshaded(Color(1.0, 0.85, 0.4, 1.0))
	for i in range(5):
		var v := (n * randf_range(1.0, 4.0) + Vector3(randf_range(-2, 2), randf_range(0.5, 3.0), randf_range(-2, 2)))
		var m := _spawn(_blood_mesh, mat, p, randf_range(0.15, 0.35), v)
		m.scale = Vector3(0.5, 0.5, 0.5)


## A shell punching through: a bright flash and a puff from the hole.
func penetration(p: Vector3, outward: Vector3) -> void:
	sparks(p, outward)
	sparks(p, outward)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.3)
	light.light_energy = 5.0
	light.omni_range = 5.0
	add_child(light)
	light.global_position = p + outward * 0.5
	_lights.append({"node": light, "life": 0.1})
	for i in range(4):
		var m := _spawn(_dust_mesh, _smoke_mat, p + outward * 0.3, randf_range(0.6, 1.2), outward * 1.5 + Vector3(0, 1, 0), 2.5)
		m.scale = Vector3(0.8, 0.8, 0.8)


func shell_dirt(p: Vector3) -> void:
	for i in range(6):
		var v := Vector3(randf_range(-2.5, 2.5), randf_range(2.0, 6.0), randf_range(-2.5, 2.5))
		_spawn(_blood_mesh, _dirt_mat, p, 0.8, v)
	for i in range(4):
		var m := _spawn(_dust_mesh, _dust_mat, p + Vector3(0, 0.2, 0), randf_range(0.6, 1.2), Vector3(randf_range(-1, 1), 1.5, randf_range(-1, 1)), 3.0)
		m.scale = Vector3(1.4, 1.4, 1.4)


## Flames and black smoke attached to a burning vehicle; free the node to put it out.
func fire(parent: Node3D, offset: Vector3) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	root.position = offset
	var flames := CPUParticles3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.25
	fm.height = 0.5
	fm.radial_segments = 6
	fm.rings = 3
	flames.mesh = fm
	flames.material_override = _unshaded(Color(1.0, 0.5, 0.12, 0.85))
	flames.amount = 30
	flames.lifetime = 0.7
	flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	flames.emission_box_extents = Vector3(0.7, 0.1, 0.8)
	flames.direction = Vector3.UP
	flames.spread = 15.0
	flames.gravity = Vector3(0, 2.0, 0)
	flames.initial_velocity_min = 1.0
	flames.initial_velocity_max = 2.5
	flames.scale_amount_min = 0.8
	flames.scale_amount_max = 1.8
	flames.local_coords = false
	root.add_child(flames)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.2)
	light.light_energy = 2.5
	light.omni_range = 9.0
	light.position = Vector3(0, 1.0, 0)
	root.add_child(light)
	root.add_child(_smoke(Color(0.08, 0.08, 0.08, 0.55), 1.6))
	return root


func smoke_column(parent: Node3D, offset: Vector3) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	root.position = offset
	root.add_child(_smoke(Color(0.25, 0.24, 0.23, 0.4), 0.8))
	return root


func _smoke(c: Color, rate: float) -> CPUParticles3D:
	var smoke := CPUParticles3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 6
	sm.rings = 3
	smoke.mesh = sm
	smoke.material_override = _unshaded(c)
	smoke.amount = int(24 * rate)
	smoke.lifetime = 6.0
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 0.5
	smoke.direction = Vector3.UP
	smoke.spread = 12.0
	smoke.gravity = Vector3(0.6, 0.8, 0.2)
	smoke.initial_velocity_min = 1.2
	smoke.initial_velocity_max = 2.2
	smoke.scale_amount_min = 1.0
	smoke.scale_amount_max = 2.6
	smoke.local_coords = false
	return smoke


## Ammunition explosion: the turret is torn off and lands next to the hull.
func throw_turret(model, tank: Node3D) -> void:
	var t: Node3D = model.turret
	if t == null:
		return
	var xf := t.global_transform
	t.get_parent().remove_child(t)
	add_child(t)
	t.global_transform = xf
	var land: Vector3 = tank.global_position + Vector3(randf_range(-4, 4), 0.0, randf_range(-4, 4))
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(t, "global_position:x", land.x, 1.6)
	tw.tween_property(t, "global_position:z", land.z, 1.6)
	tw.tween_property(t, "rotation", t.rotation + Vector3(randf_range(-2.5, 2.5), randf_range(-3, 3), randf_range(2.0, 3.0)), 1.6)
	var up := create_tween()
	up.tween_property(t, "global_position:y", xf.origin.y + 9.0, 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	up.tween_property(t, "global_position:y", land.y + 0.4, 0.9).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


## A pool of burning fuel on the ground.
func fire_patch(p: Vector3, life: float) -> void:
	var holder := Node3D.new()
	add_child(holder)
	holder.global_position = p
	var flames := CPUParticles3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.2
	fm.height = 0.4
	fm.radial_segments = 6
	fm.rings = 3
	flames.mesh = fm
	flames.material_override = _unshaded(Color(1.0, 0.5, 0.12, 0.85))
	flames.amount = 20
	flames.lifetime = 0.6
	flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	flames.emission_box_extents = Vector3(1.2, 0.05, 1.2)
	flames.direction = Vector3.UP
	flames.spread = 15.0
	flames.gravity = Vector3(0, 2.0, 0)
	flames.initial_velocity_min = 0.8
	flames.initial_velocity_max = 2.0
	holder.add_child(flames)
	var tw := create_tween()
	tw.tween_interval(life)
	tw.tween_callback(holder.queue_free)


func move_marker(p: Vector3) -> void:
	var tm := TorusMesh.new()
	tm.inner_radius = 0.5
	tm.outer_radius = 0.6
	var m := _spawn(tm, _marker_mat, p + Vector3(0, 0.05, 0), 0.7)
	m.scale = Vector3(1.0, 0.1, 1.0)


func _process(delta: float) -> void:
	var keep: Array = []
	for it in _items:
		var n: MeshInstance3D = it["node"]
		it["life"] -= delta
		if it["life"] <= 0.0:
			n.queue_free()
			continue
		var v: Vector3 = it["vel"]
		n.global_position += v * delta
		if n.mesh == _blood_mesh:
			it["vel"] = v + Vector3(0.0, -9.8, 0.0) * delta
		var g: float = it["grow"]
		if g != 0.0:
			n.scale += Vector3(g, g, g) * delta
		keep.append(it)
	_items = keep
	var keep_l: Array = []
	for l in _lights:
		l["life"] -= delta
		if l["life"] <= 0.0:
			l["node"].queue_free()
		else:
			keep_l.append(l)
	_lights = keep_l
