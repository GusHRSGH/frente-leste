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
