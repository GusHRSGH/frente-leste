extends Node3D
## The battle's effects, by what happened. Tracers, flashes and marks are drawn here; whatever smokes,
## burns or flies is a volume or a solid piece of the VfxManager.

var battle = null

var _items: Array = []
var _lights: Array = []
var _tracer_mat: StandardMaterial3D
var _marker_mat: StandardMaterial3D
var _tracer_mesh: BoxMesh
var _puff_mesh: QuadMesh
var _puff_fire: StandardMaterial3D
var _soft_tex: GradientTexture2D
## Craters and scorch marks stay for the whole battle (oldest removed past the cap).
var _decals: Array = []
const MAX_DECALS := 160


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	process_priority = 50  # ALWAYS run after TankModel/SoldierModel render interpolation for 0.000m flash sync!
	_tracer_mat = _unshaded(Color(1.0, 0.85, 0.45, 0.9))
	_marker_mat = _unshaded(Color(1.0, 1.0, 1.0, 0.8))
	_tracer_mesh = BoxMesh.new()
	_tracer_mesh.size = Vector3(0.035, 0.035, 1.0)
	_puff_mesh = QuadMesh.new()
	_puff_mesh.size = Vector2(1.0, 1.0)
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
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true  # without it every sprite is a metre wide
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


## Heavy luminous anti-aircraft tracer bolt scaled cleanly by caliber (7.62mm Maxim / 20mm Flakvierling / 37mm 61-K)!
func aa_tracer(a: Vector3, b: Vector3, caliber_mm := 20.0, start_offset := 0.0) -> void:
	var d := b - a
	var length := d.length()
	if length < 2.0:
		return
	var dir := d / length
	var seg_len := clampf(lerpf(4.8, 7.6, clampf((caliber_mm - 7.62) / 30.0, 0.0, 1.0)), 4.4, length * 0.42)
	var speed := 62.0
	var off := clampf(start_offset, 0.0, maxf(0.0, length - seg_len))
	var travel := maxf(1.0, length - off - seg_len * 0.5)
	var life := clampf(travel / speed, 0.18, 1.15)
	var start_pos := a + dir * (off + seg_len * 0.48)
	var m := _spawn(_tracer_mesh, _tracer_mat, start_pos, life, dir * speed)
	if not _items.is_empty():
		_items[_items.size() - 1]["skip_first_move"] = true
	var up_v := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.96 else Vector3.RIGHT
	m.look_at(b, up_v)
	var w := 2.4 if caliber_mm < 12.0 else (3.6 if caliber_mm < 30.0 else 4.6)
	m.scale = Vector3(w, w, seg_len)


func muzzle_flash(p: Vector3, dir: Vector3 = Vector3.ZERO, anchor: Node3D = null) -> void:
	var valid_anc: Node3D = anchor if (anchor != null and is_instance_valid(anchor)) else null
	var dur := randf_range(0.045, 0.070)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.80, 0.46)
	light.light_energy = randf_range(1.1, 1.55)
	light.omni_range = 1.65
	light.shadow_enabled = false
	add_child(light)
	var anc_off := valid_anc.global_transform.affine_inverse() * p if valid_anc != null else Vector3.ZERO
	light.global_position = p
	_lights.append({"node": light, "life": dur, "anchor": valid_anc, "anchor_off": anc_off})
	# Crisp local muzzle flash quad strictly anchored to MuzzleSocket/weapon
	var sz := randf_range(0.28, 0.44)
	var flash_pos := p + (dir.normalized() * 0.08 if dir.length_squared() > 0.01 else Vector3.ZERO)
	_puff(_puff_fire, flash_pos, sz, dur, Vector3.ZERO, 1.6)
	if valid_anc != null and not _items.is_empty():
		var last_it: Dictionary = _items[_items.size() - 1]
		last_it["anchor"] = valid_anc
		last_it["anchor_off"] = valid_anc.global_transform.affine_inverse() * flash_pos
	if dir.length_squared() > 0.01 and battle.vfx._far(p) < 60.0:
		battle.vfx.cloud(VfxManager.JET, p, Vector3(0.16, randf_range(0.30, 0.48), 0.16), {
			"life": dur * 1.4, "col": Color(0.4, 0.3, 0.2), "dense": 3.0, "fire": 1.6, "dir": dir, "boil": 6.0, "grain": 5.0,
			"anchor": valid_anc, "anchor_off": anc_off,
		})


var _blood_pool_tex: Texture2D = null

## Single unified organic blood pool decal (PNG irregular splatter, realistic dark burgundy,
## wet sheen that gradually dries matte, aligned to terrain normal, ZERO duplicate red halo).
func blood_pool(p: Vector3, ground_normal: Vector3 = Vector3.UP) -> void:
	# Blood washes away in rivers — never leave a fixed blood pool on flowing water!
	if battle.river != null:
		var ws: String = battle.river.water_state_at(p.x, p.z)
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


## A breath of vapour in the cold, damp morning air.
func breath(p: Vector3, dir: Vector3) -> void:
	if battle.vfx._far(p) < 16.0:
		battle.vfx.cloud(VfxManager.PUFF, p, Vector3.ONE * 0.05, {"life": 0.7, "col": Color(0.55, 0.56, 0.58), "dense": 0.22, "grow": 3.0, "vel": dir * 0.3 + Vector3(0.0, 0.06, 0.0)})


## A bullet in the ground, masonry, wood or steel armor.
func impact(p: Vector3, normal := Vector3.UP, mat_kind := "earth") -> void:
	battle.vfx.bullet_impact(p, normal, mat_kind)


## A spadeful of earth thrown forward onto the bank.
func spadeful(p: Vector3, dir: Vector3) -> void:
	for i in 6:
		battle.vfx.bit(p + Vector3(randf_range(-0.08, 0.08), 0.0, randf_range(-0.08, 0.08)), randf_range(0.03, 0.08),
			dir * randf_range(0.5, 1.1) + Vector3(randf_range(-0.35, 0.35), randf_range(0.6, 1.5), randf_range(-0.35, 0.35)), "earth", 2.0)
	battle.vfx.dust(p + dir * 0.3, 0.4, 0.8, dir * 0.4)


func blood_spray(p: Vector3, dir: Vector3, heavy := false) -> void:
	battle.vfx.flesh_hit(p, dir, heavy)


## Dust kicked up when a man throws himself down, a body hits the ground or a wall gives way.
func dust_puff(p: Vector3, size: float) -> void:
	var is_win: bool = battle != null and "terrain" in battle and battle.terrain != null and battle.terrain.blueprint != null and str(battle.terrain.blueprint.params.get("biome", "")) == "WINTER"
	if is_win:
		# Soft pale powder-snow puff when diving prone in snow (never a fuzzy brown mud blob over winter soldiers!)
		battle.vfx.cloud(VfxManager.PUFF, p, Vector3.ONE * (size * 0.85), {
			"col": Color(0.84, 0.89, 0.95), "life": 0.65, "vel": Vector3(0.0, 0.45, 0.0), "dense": 0.42, "grow": 0.8,
		})
		return
	battle.vfx.dust(p, size * 1.2, 1.0 + size * 0.5)


## k: how big, against a 105 mm shell. Left out, the kind decides.
func explosion(p: Vector3, caliber: String = "artillery", k := -1.0) -> void:
	battle.vfx.contextual_explosion(p, caliber, k)


func muzzle_blast(p: Vector3, dir: Vector3, k := 1.0, anchor: Node3D = null) -> void:
	battle.vfx.gun_blast(p, dir, k, anchor)


func sparks(p: Vector3, n: Vector3) -> void:
	for i in 6:
		battle.vfx.spark(p, randf_range(0.04, 0.08), randf_range(0.15, 0.35), n * randf_range(1.0, 4.0) + Vector3(randf_range(-2, 2), randf_range(0.5, 3.0), randf_range(-2, 2)))


func shell_dirt(p: Vector3) -> void:
	battle.vfx.dirt_burst(p)


## Flames and sculpted volumetric smoke on something that burns; free the node to put it out, scale it for size.
func fire(parent: Node3D, offset: Vector3) -> Node3D:
	return _burner(parent, offset, Vector2(9.6, 12.8), Color(0.026, 0.028, 0.033), 6.2, 1.15)


func smoke_column(parent: Node3D, offset: Vector3) -> Node3D:
	return _burner(parent, offset, Vector2(3.8, 8.8), Color(0.24, 0.23, 0.22), 2.4, 0.0)


func _burner(parent: Node3D, offset: Vector3, size: Vector2, col: Color, dense: float, blaze: float) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	root.position = offset
	battle.vfx.carry(root, size, col, dense, blaze)
	return root


## A pool of burning fuel on the ground.
func fire_patch(p: Vector3, life: float) -> void:
	var root := _burner(self, p, Vector2(4.2, 5.0), Color(0.10, 0.095, 0.09), 4.0, 1.0)
	var tw := create_tween()
	tw.tween_interval(life)
	tw.tween_callback(root.queue_free)


## A smoke shell's cloud, low over the ground: it spreads for a few seconds and thins out at the end.
func smoke_screen(p: Vector3, life: float, radius: float) -> void:
	for k in 2:
		battle.vfx.cloud(VfxManager.SCREEN, p + Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)) * radius * 0.35 * k - Vector3(0.0, 0.4, 0.0), Vector3(2.3, 0.95, 2.3) * radius * (1.0 - 0.25 * k),
			{"life": life * (1.05 - 0.15 * k), "col": Color(0.86, 0.86, 0.84), "dense": 5.0, "grow": 1.35, "wind": 0.03, "drag": 0.3, "boil": 0.45, "grain": 0.75 / radius})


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
		var anc = it.get("anchor", null)
		if anc != null and is_instance_valid(anc):
			n.global_position = (anc as Node3D).global_transform * (it["anchor_off"] as Vector3)
		else:
			if bool(it.get("skip_first_move", false)):
				it["skip_first_move"] = false
			else:
				var v: Vector3 = it["vel"]
				n.global_position += v * delta
				if it.has("life0") and not it.has("keep_vel"):
					it["vel"] = v * (1.0 - minf(0.9, delta * 1.2))
		var g: float = it["grow"]
		if g != 0.0:
			n.scale += Vector3(g, g, g) * delta
		if it.has("life0"):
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
			var lanc = l.get("anchor", null)
			if lanc != null and is_instance_valid(lanc):
				(l["node"] as OmniLight3D).global_position = (lanc as Node3D).global_transform * (l["anchor_off"] as Vector3)
			keep_l.append(l)
	_lights = keep_l
