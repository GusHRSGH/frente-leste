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
var _puff_mesh: QuadMesh
var _puff_smoke: StandardMaterial3D
var _puff_dust: StandardMaterial3D
var _puff_fire: StandardMaterial3D
var _soft_tex: GradientTexture2D
## Craters and scorch marks stay for the whole battle (oldest removed past the cap).
var _decals: Array = []
const MAX_DECALS := 160


func _ready() -> void:
	_tracer_mat = _unshaded(Color(1.0, 0.85, 0.45, 0.9))
	_dust_mat = _unshaded(Color(0.55, 0.5, 0.42, 0.6))
	_blood_mat = StandardMaterial3D.new()
	_blood_mat.albedo_color = Color(0.45, 0.02, 0.02)
	_pool_mat = StandardMaterial3D.new()
	_pool_mat.albedo_color = Color(0.13, 0.02, 0.015)
	_pool_mat.roughness = 0.35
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
	_puff_mesh = QuadMesh.new()
	_puff_mesh.size = Vector2(1.0, 1.0)
	_puff_smoke = _soft_mat(Color(0.22, 0.20, 0.18, 0.9), false)
	_puff_dust = _soft_mat(Color(0.52, 0.46, 0.36, 0.6), false)
	_puff_fire = _soft_mat(Color(1.0, 0.55, 0.18, 0.9), true)


## Round, soft-edged sprite: smoke, dust and flames are camera-facing quads with it.
func _soft_texture() -> GradientTexture2D:
	if _soft_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.3, Color(1, 1, 1, 0.6))
		g.add_point(0.65, Color(1, 1, 1, 0.18))
		_soft_tex = GradientTexture2D.new()
		_soft_tex.gradient = g
		_soft_tex.fill = GradientTexture2D.FILL_RADIAL
		_soft_tex.fill_from = Vector2(0.5, 0.5)
		_soft_tex.fill_to = Vector2(0.5, 0.0)
		_soft_tex.width = 64
		_soft_tex.height = 64
	return _soft_tex


## Lit smoke (takes the colour of the evening sun or the grey rain light), or
## glowing additive flames.
func _soft_mat(c: Color, glow: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _soft_texture()
	m.albedo_color = c
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.shadows_disabled = true
	if glow:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_color = c
	else:
		m.roughness = 1.0
		m.disable_receive_shadows = true
	return m


## A soft puff that grows and fades away.
func _puff(mat: Material, p: Vector3, size: float, life: float, vel: Vector3, grow: float) -> void:
	var m := MeshInstance3D.new()
	m.mesh = _puff_mesh
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	m.global_position = p
	m.scale = Vector3(size, size, size)
	m.rotation.z = randf() * TAU
	_items.append({"node": m, "life": life, "life0": life, "vel": vel, "grow": grow})


func _keep_decal(n: Node3D) -> void:
	_decals.append(n)
	if _decals.size() > MAX_DECALS:
		var old: Node = _decals.pop_front()
		if is_instance_valid(old):
			old.queue_free()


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
	if length < 1.2:
		return
	var dir := d / length
	if absf(dir.dot(Vector3.UP)) > 0.98:
		return
	# Short ballistic tracer segment (1.6m..3.2m) traveling from muzzle to impact — NEVER a full-map line!
	var seg_len := clampf(randf_range(1.6, 3.2), 1.4, length * 0.45)
	var speed := 210.0
	var travel := maxf(0.5, length - seg_len * 0.5)
	var life := clampf(travel / speed, 0.03, 0.55)
	var start_pos := a + dir * (seg_len * 0.5)
	var m := _spawn(_tracer_mesh, _tracer_mat, start_pos, life, dir * speed)
	m.look_at(b, Vector3.UP)
	m.scale = Vector3(0.75, 0.75, seg_len)


func muzzle_flash(p: Vector3, dir: Vector3 = Vector3.ZERO) -> void:
	var dur := randf_range(0.04, 0.065)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.76, 0.42)
	light.light_energy = randf_range(1.8, 2.6)
	light.omni_range = 2.8
	light.shadow_enabled = false
	add_child(light)
	light.global_position = p
	_lights.append({"node": light, "life": dur})
	# Crisp local muzzle flash quad strictly attached at MuzzleSocket
	var sz := randf_range(0.16, 0.28)
	var flash_pos := p + (dir.normalized() * 0.08 if dir.length_squared() > 0.01 else Vector3.ZERO)
	_puff(_puff_fire, flash_pos, sz, dur, Vector3.ZERO, 1.8)


func impact(p: Vector3) -> void:
	_puff(_puff_dust, p + Vector3(0, 0.15, 0), 0.5, 0.6, Vector3(0.0, 0.7, 0.0), 1.6)


## A spadeful of earth thrown forward onto the bank.
func spadeful(p: Vector3, dir: Vector3) -> void:
	for i in range(5):
		var v := dir * randf_range(0.5, 1.1) + Vector3(randf_range(-0.35, 0.35), randf_range(0.1, 0.7), randf_range(-0.35, 0.35))
		var m := _spawn(_blood_mesh, _dirt_mat, p + Vector3(randf_range(-0.08, 0.08), 0.0, randf_range(-0.08, 0.08)), 0.45, v)
		m.scale = Vector3.ONE * randf_range(0.5, 1.1)
	_puff(_puff_dust, p + dir * 0.3, 0.22, 0.5, dir * 0.4 + Vector3(0.0, 0.2, 0.0), 1.2)


## A small, discreet spray where the bullet hits.
func blood_spray(p: Vector3, dir: Vector3) -> void:
	for i in range(3):
		var v := dir * randf_range(0.8, 2.0) + Vector3(randf_range(-0.6, 0.6), randf_range(0.3, 1.2), randf_range(-0.6, 0.6))
		var m := _spawn(_blood_mesh, _blood_mat, p, 0.35, v)
		m.scale = Vector3.ONE * 0.45


var _blood_pool_tex: Texture2D = null

## Single unified organic blood pool decal (PNG irregular splatter, realistic dark burgundy,
## wet sheen that gradually dries matte, aligned to terrain normal, ZERO duplicate red halo).
func blood_pool(p: Vector3, ground_normal: Vector3 = Vector3.UP) -> void:
	# Blood washes away in rivers — never leave a fixed blood pool on flowing water!
	var par := get_parent()
	if par != null and "river" in par and par.river != null:
		var ws: String = par.river.water_state_at(p.x, p.z)
		if ws == "deep" or ws == "ford":
			return
	if _blood_pool_tex == null:
		if ResourceLoader.exists("res://assets/textures/fx/blood_pool.png"):
			_blood_pool_tex = load("res://assets/textures/fx/blood_pool.png")
	var m := MeshInstance3D.new()
	var qm := QuadMesh.new()
	var sz := randf_range(0.75, 1.18)
	qm.size = Vector2(sz, sz * randf_range(0.82, 1.15))
	qm.orientation = PlaneMesh.FACE_Y
	m.mesh = qm
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = _blood_pool_tex
	# Deep realistic burgundy (#5C0D0C) — never neon pink, never pure purple/black
	mat.albedo_color = Color(0.92, 0.88, 0.88, 0.92) if _blood_pool_tex != null else Color(0.36, 0.05, 0.048, 0.88)
	mat.roughness = 0.32
	mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	var n := ground_normal.normalized() if ground_normal.length_squared() > 0.01 else Vector3.UP
	m.global_position = p + n * 0.018
	var yaw_b := Basis(Vector3.UP, randf() * TAU)
	m.basis = Basis(Quaternion(Vector3.UP, n)) * yaw_b
	m.scale = Vector3(0.28, 1.0, 0.28)
	var tw := m.create_tween()
	tw.set_parallel(true)
	tw.tween_property(m, "scale", Vector3(1.0, 1.0, 1.0), randf_range(3.2, 5.5)).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(mat, "roughness", 0.82, 18.0)
	tw.tween_property(mat, "albedo_color", Color(0.58, 0.50, 0.50, 0.88), 18.0)
	_keep_decal(m)


## Dust kicked up when a man throws himself down or a body hits the ground.
func dust_puff(p: Vector3, size: float) -> void:
	_puff(_puff_dust, p + Vector3(0, 0.1, 0), size * 0.7, 0.9, Vector3(0.0, 0.25, 0.0), 1.3)
	_puff(_puff_dust, p + Vector3(randf_range(-0.3, 0.3), 0.05, randf_range(-0.3, 0.3)), size * 0.5, 0.7, Vector3(randf_range(-0.3, 0.3), 0.15, randf_range(-0.3, 0.3)), 1.5)


## A breath of vapour in the cold, damp morning air.
func breath(p: Vector3, dir: Vector3) -> void:
	_puff(_puff_breath(), p, 0.05, 0.8, dir * 0.3 + Vector3(0, 0.06, 0), 0.22)


var _breath_mat: StandardMaterial3D
func _puff_breath() -> StandardMaterial3D:
	if _breath_mat == null:
		_breath_mat = _soft_mat(Color(0.9, 0.92, 0.95, 0.18), false)
	return _breath_mat


func explosion(p: Vector3, caliber: String = "artillery") -> void:
	var par := get_parent()
	var in_water := false
	if par != null and "river" in par and par.river != null:
		var ws: String = par.river.water_state_at(p.x, p.z)
		in_water = (ws == "deep" or ws == "ford")
	if not in_water and par != null and "battle_scars" in par and par.battle_scars != null:
		par.battle_scars.stamp_crater(p, caliber)
	if par != null and "vfx" in par and par.vfx != null:
		par.vfx.contextual_explosion(p, caliber)
		return
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.7, 0.35)
	light.light_energy = 8.0
	light.omni_range = 12.0
	add_child(light)
	light.global_position = p + Vector3(0.0, 0.6, 0.0)
	_lights.append({"node": light, "life": 0.14})
	# Fireball, then a column of dirty smoke and a low ring of dust.
	for i in range(4):
		_puff(_puff_fire, p + Vector3(randf_range(-0.5, 0.5), randf_range(0.3, 1.2), randf_range(-0.5, 0.5)), 1.6, 0.22, Vector3(0, 2.0, 0), 9.0)
	for i in range(12):
		var v := Vector3(randf_range(-1.8, 1.8), randf_range(2.0, 5.0), randf_range(-1.8, 1.8))
		_puff(_puff_smoke, p + Vector3(randf_range(-0.8, 0.8), 0.6, randf_range(-0.8, 0.8)), randf_range(2.2, 3.4), randf_range(3.5, 6.0), v, randf_range(1.2, 2.0))
	for i in range(8):
		var a := TAU * i / 8.0
		var v2 := Vector3(cos(a), 0.15, sin(a)) * randf_range(3.0, 5.0)
		_puff(_puff_dust, p + Vector3(0, 0.4, 0), 1.4, randf_range(1.2, 2.0), v2, 1.5)
	for i in range(10):
		var v := Vector3(randf_range(-6, 6), randf_range(3.0, 8.0), randf_range(-6, 6))
		_spawn(_blood_mesh, _dirt_mat, p, 0.9, v)  # flying earth clods (fall with gravity)
	# The crater stays: a scorched disc and clods of earth thrown around it.
	var crater := Node3D.new()
	add_child(crater)
	crater.global_position = p
	var m := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = randf_range(1.0, 1.4)
	cm.bottom_radius = cm.top_radius
	cm.height = 0.01
	cm.radial_segments = 10
	m.mesh = cm
	m.material_override = _scorch_mat
	m.position = Vector3(0, -0.12, 0)
	m.rotation.y = randf() * TAU
	crater.add_child(m)
	for i in range(7):
		var c := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var k := randf_range(0.12, 0.3)
		bm.size = Vector3(k, k * 0.6, k)
		c.mesh = bm
		c.material_override = _dirt_mat
		var a2 := randf() * TAU
		var r := randf_range(1.0, 2.4)
		c.position = Vector3(cos(a2) * r, -0.05, sin(a2) * r)
		c.rotation = Vector3(randf(), randf() * TAU, randf())
		crater.add_child(c)
	_keep_decal(crater)


## Big gun: flash, a blast of smoke and dust thrown up around the muzzle.
func muzzle_blast(p: Vector3, dir: Vector3) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.7, 0.35)
	light.light_energy = 6.0
	light.omni_range = 9.0
	add_child(light)
	light.global_position = p
	_lights.append({"node": light, "life": 0.08})
	_puff(_puff_fire, p + dir * 0.5, 1.6, 0.08, Vector3.ZERO, 12.0)
	for i in range(8):
		var v := dir * randf_range(2.0, 7.0) + Vector3(randf_range(-1.5, 1.5), randf_range(0.0, 1.2), randf_range(-1.5, 1.5))
		_puff(_puff_smoke, p, randf_range(1.0, 1.6), randf_range(1.2, 2.2), v, randf_range(1.2, 2.2))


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
		_puff(_puff_smoke, p + outward * 0.3, 0.8, randf_range(0.8, 1.5), outward * 1.5 + Vector3(0, 1, 0), 1.8)


func shell_dirt(p: Vector3) -> void:
	for i in range(6):
		var v := Vector3(randf_range(-2.5, 2.5), randf_range(2.0, 6.0), randf_range(-2.5, 2.5))
		_spawn(_blood_mesh, _dirt_mat, p, 0.8, v)
	for i in range(5):
		_puff(_puff_dust, p + Vector3(0, 0.3, 0), 1.3, randf_range(1.0, 1.8), Vector3(randf_range(-1.5, 1.5), 1.6, randf_range(-1.5, 1.5)), 1.8)


## Flames and black smoke attached to a burning vehicle; free the node to put it out.
func fire(parent: Node3D, offset: Vector3) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	root.position = offset
	var flames := _flames(22, Vector3(0.7, 0.1, 0.8), 0.8, 0.75)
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
	smoke.mesh = _puff_mesh
	smoke.material_override = _soft_mat(Color(1, 1, 1, 1), false)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(c.r, c.g, c.b, 0.0))
	ramp.set_color(1, Color(c.r * 1.3, c.g * 1.3, c.b * 1.3, 0.0))
	ramp.add_point(0.1, Color(c.r, c.g, c.b, c.a))
	ramp.add_point(0.6, Color(c.r * 1.2, c.g * 1.2, c.b * 1.2, c.a * 0.6))
	smoke.color_ramp = ramp
	smoke.amount = int(26 * rate)
	smoke.lifetime = 8.0
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 0.5
	smoke.direction = Vector3.UP
	smoke.spread = 12.0
	smoke.gravity = Vector3(0.7, 0.7, 0.25)
	smoke.initial_velocity_min = 1.2
	smoke.initial_velocity_max = 2.2
	smoke.angle_min = 0.0
	smoke.angle_max = 360.0
	smoke.scale_amount_min = 1.6
	smoke.scale_amount_max = 2.6
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.5))
	grow.add_point(Vector2(1, 3.0))
	smoke.scale_amount_curve = grow
	smoke.local_coords = false
	return smoke


## Camera-facing flames that glow (additive), yellow at the base, red and gone at the top.
func _flames(amount: int, box: Vector3, life: float, size: float) -> CPUParticles3D:
	var f := CPUParticles3D.new()
	f.mesh = _puff_mesh
	f.material_override = _soft_mat(Color(1, 1, 1, 1), true)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.75, 0.3, 0.45))
	ramp.set_color(1, Color(0.5, 0.08, 0.02, 0.0))
	ramp.add_point(0.4, Color(0.95, 0.38, 0.08, 0.35))
	f.color_ramp = ramp
	f.amount = amount
	f.lifetime = life
	f.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	f.emission_box_extents = box
	f.direction = Vector3.UP
	f.spread = 15.0
	f.gravity = Vector3(0, 2.5, 0)
	f.initial_velocity_min = 0.8
	f.initial_velocity_max = 2.2
	f.angle_min = 0.0
	f.angle_max = 360.0
	f.scale_amount_min = size * 0.7
	f.scale_amount_max = size * 1.3
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 1.0))
	shrink.add_point(Vector2(1, 0.3))
	f.scale_amount_curve = shrink
	f.local_coords = false
	return f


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
	var flames := _flames(16, Vector3(1.2, 0.05, 1.2), 0.65, 0.6)
	holder.add_child(flames)
	var tw := create_tween()
	tw.tween_interval(life)
	tw.tween_callback(holder.queue_free)


## A smoke shell's cloud: a dozen big soft puffs of white-grey smoke low over the ground,
## drifting slowly downwind and thinning out towards the end of its life. (Big sprites of
## their own size: the scale of a CPUParticles3D particle does not reach a billboard.)
func smoke_screen(p: Vector3, life: float, radius: float) -> void:
	var mat := _soft_mat(Color(0.88, 0.88, 0.85, 0.72), false)
	# Puffs seen from above cut into the ground: fade them out where they touch it.
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = 4.0
	var drift := Vector3(0.25, 0.03, 0.08)
	for i in range(12):
		var qm := QuadMesh.new()
		var size := radius * randf_range(1.1, 1.7)
		qm.size = Vector2(size, size)
		var m := MeshInstance3D.new()
		m.mesh = qm
		m.material_override = mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
		var off := Vector3(randfn(0.0, radius * 0.4), randf_range(0.3, 0.8) * radius * 0.5, randfn(0.0, radius * 0.4))
		m.global_position = p + off
		var l := life * randf_range(0.8, 1.05)
		_items.append({"node": m, "life": l, "life0": l, "vel": drift * randf_range(0.6, 1.4), "grow": 0.004, "keep_vel": true})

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
		if it.has("life0"):
			# Puffs slow down as they spread, and fade out over their life.
			if not it.has("keep_vel"):
				it["vel"] = v * (1.0 - minf(0.9, delta * 1.2))
			var age := clampf(1.0 - it["life"] / float(it["life0"]), 0.0, 1.0)
			n.transparency = age * age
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
