class_name FlagClothPhysics
extends MeshInstance3D
## Real-time Verlet cloth simulation for military flags:
## - Subdivided grid (18x11) with Structural, Shear (diagonal), and Bend (skip-1) constraints
## - Per-triangle aerodynamic wind force proportional to dot(normal, relative_wind)
## - Shared global wind + low-frequency gusts + Simplex turbulence + gravity + damping
## - Dynamic hoist pinning on left edge (col == 0) + cylindrical collision against the pole
## - Per-frame smooth vertex normal recalculation + DoubleSide matte linen shader with backlit SSS
## - Distance-based LOD update throttling for dozens of simultaneous flags in RTS mode

const CLOTH_SHADER := """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D flag_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D back_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float sss_strength = 0.42;

void fragment() {
	// The back has its own print: the hoist stays on the pole and the emblem reads the right way
	vec3 col = FRONT_FACING ? texture(flag_tex, UV).rgb : texture(back_tex, UV).rgb;
	ALBEDO = col;
	ROUGHNESS = 0.90;
	SPECULAR = 0.08;
	// Warm sunlit subsurface translucency through woven linen/cotton
	BACKLIGHT = col * vec3(1.15, 0.92, 0.68) * sss_strength;
}
"""

var config: FlagConfig
var always_full_lod := false
var hoist_top_y := 4.15  # animated by FlagPoleRig during capture raising/lowering

var _cols := 18
var _rows := 11
var _pos := PackedVector3Array()
var _prev := PackedVector3Array()
var _norms := PackedVector3Array()
var _uvs := PackedVector2Array()
var _indices := PackedInt32Array()
var _constraints: Array = []  # [a, b, rest_len, stiffness]
var _mesh: ArrayMesh
var _mat: ShaderMaterial
var _noise := FastNoiseLite.new()
var _t := 0.0
var _acc := 0.0
var _phase := 0.0
var _faction := "NEUTRAL"
var _wide := 1.65


func setup(cfg: FlagConfig, faction: String, start_hoist_y: float, full_lod := false) -> void:
	config = cfg if cfg != null else FlagConfig.default_config()
	always_full_lod = full_lod
	hoist_top_y = start_hoist_y
	_cols = config.grid_cols
	_rows = config.grid_rows
	_phase = randf() * TAU
	_noise.seed = 194155 + int(_phase * 100.0)
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_noise.frequency = 0.75

	_faction = faction
	_wide = config.flag_height * FlagTextureProvider.ratio(faction)
	_init_grid()
	_build_constraints()
	_mesh = ArrayMesh.new()
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	var sh := Shader.new()
	sh.code = CLOTH_SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	material_override = _mat
	set_faction(faction)

	# Pre-warm 18 frames so flag already waves naturally on frame 1
	for _i in range(18):
		_step_verlet(config.fixed_dt)
	_rebuild_mesh()
	var s := FlagTextureProvider.settings()
	if s != null:
		s.changed.connect(func(): set_faction(_faction))


func set_faction(faction: String) -> void:
	_faction = faction
	_mat.set_shader_parameter("flag_tex", FlagTextureProvider.get_texture(faction))
	_mat.set_shader_parameter("back_tex", FlagTextureProvider.get_texture(faction, true))
	var wide := config.flag_height * FlagTextureProvider.ratio(faction)
	if not is_equal_approx(wide, _wide):  # another nation's flag has other proportions
		_wide = wide
		_init_grid()
		_build_constraints()


func _init_grid() -> void:
	var n := _cols * _rows
	_pos.resize(n)
	_prev.resize(n)
	_norms.resize(n)
	_uvs.resize(n)
	var dx := _wide / float(_cols - 1)
	var dy := config.flag_height / float(_rows - 1)
	var wind_dir := config.wind_base_dir.normalized()
	var pole_off := config.pole_radius + 0.02

	for r in range(_rows):
		for c in range(_cols):
			var i := r * _cols + c
			var along := pole_off + float(c) * dx
			var p := Vector3(wind_dir.x * along, hoist_top_y - float(r) * dy, wind_dir.z * along)
			_pos[i] = p
			_prev[i] = p
			_norms[i] = Vector3(0, 0, 1)
			_uvs[i] = Vector2(float(c) / float(_cols - 1), float(r) / float(_rows - 1))

	var idx_arr := PackedInt32Array()
	idx_arr.resize((_cols - 1) * (_rows - 1) * 6)
	var k := 0
	for r in range(_rows - 1):
		for c in range(_cols - 1):
			var a := r * _cols + c
			var b := a + 1
			var d := a + _cols
			var e := d + 1
			idx_arr[k] = a; idx_arr[k + 1] = b; idx_arr[k + 2] = e
			idx_arr[k + 3] = a; idx_arr[k + 4] = e; idx_arr[k + 5] = d
			k += 6
	_indices = idx_arr


func _build_constraints() -> void:
	_constraints.clear()
	var dx := _wide / float(_cols - 1)
	var dy := config.flag_height / float(_rows - 1)
	var diag := sqrt(dx * dx + dy * dy)

	for r in range(_rows):
		for c in range(_cols):
			var i := r * _cols + c
			# Structural (horizontal & vertical)
			if c + 1 < _cols:
				_constraints.append([i, i + 1, dx, 1.0])
			if r + 1 < _rows:
				_constraints.append([i, i + _cols, dy, 1.0])
			# Shear (diagonals for woven firmness)
			if c + 1 < _cols and r + 1 < _rows:
				_constraints.append([i, i + _cols + 1, diag, 0.72])
				_constraints.append([i + 1, i + _cols, diag, 0.72])
			# Bend (skip-1 for broad natural heavy-cloth folds)
			if c + 2 < _cols:
				_constraints.append([i, i + 2, dx * 2.0, 0.45])
			if r + 2 < _rows:
				_constraints.append([i, i + _cols * 2, dy * 2.0, 0.45])


func _process(delta: float) -> void:
	if config == null or _pos.is_empty():
		return
	var dt := minf(delta, 0.04)
	_t += dt

	# Distance-based LOD throttling (full 60 Hz in Main Menu & close RTS)
	var step_rate := config.fixed_dt
	if not always_full_lod:
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			var d := global_position.distance_to(cam.global_position)
			if d > config.lod_mid_dist:
				step_rate = 1.0 / 12.0
			elif d > config.lod_full_dist:
				step_rate = 1.0 / 24.0

	_acc += dt
	if _acc < step_rate:
		return
	var sim_dt := minf(_acc, 0.033)
	_acc = 0.0
	_step_verlet(sim_dt)
	_rebuild_mesh()


func _step_verlet(dt: float) -> void:
	var n := _cols * _rows
	var dt2 := dt * dt
	var damp := config.damping
	var grav := Vector3(0.0, config.gravity, 0.0)

	# Shared global wind + slow gust wave
	var base_dir := config.wind_base_dir.normalized()
	var gust := 0.5 + 0.5 * sin(_t * 0.85 + _phase) * cos(_t * 0.37 + _phase * 0.7)
	var wind_mag := config.wind_strength + gust * config.gust_strength
	var wind_vec := base_dir * wind_mag
	var cross_dir := base_dir.cross(Vector3.UP).normalized()

	# 1. Per-triangle aerodynamic lift/drag forces proportional to dot(normal, relative_wind)
	var aero := PackedVector3Array()
	aero.resize(n)
	aero.fill(Vector3.ZERO)
	for k in range(0, _indices.size(), 3):
		var ia := _indices[k]; var ib := _indices[k + 1]; var ic := _indices[k + 2]
		var pa := _pos[ia]; var pb := _pos[ib]; var pc := _pos[ic]
		var tri_n := (pb - pa).cross(pc - pa)
		var area := tri_n.length()
		if area < 0.00001:
			continue
		var nrm := tri_n / area
		var avg_vel := ((_pos[ia] - _prev[ia]) + (_pos[ib] - _prev[ib]) + (_pos[ic] - _prev[ic])) / (3.0 * maxf(0.004, dt))
		var rel_w := wind_vec - avg_vel
		var f := nrm * (nrm.dot(rel_w) * area * 4.2) + rel_w * (area * 1.15)
		aero[ia] += f; aero[ib] += f; aero[ic] += f

	# 2. Verlet integration with Simplex turbulence perpendicular to the cloth
	var dy := config.flag_height / float(_rows - 1)
	var pole_off := config.pole_radius + 0.02
	for r in range(_rows):
		for c in range(_cols):
			var i := r * _cols + c
			if c == 0:
				# Left hoist edge pinned dynamically to halyard rope
				var pin := Vector3(base_dir.x * pole_off, hoist_top_y - float(r) * dy, base_dir.z * pole_off)
				_pos[i] = pin
				_prev[i] = pin
				continue
			var cur := _pos[i]
			var vel := (cur - _prev[i]) * damp
			var fly_k := float(c) / float(_cols - 1)
			var turb := _noise.get_noise_2d(float(c) * 0.45 - _t * 3.4, float(r) * 0.4 + _t * 1.1) * config.turbulence_strength * (0.35 + fly_k * 0.95)
			var acc_v := grav + aero[i] + cross_dir * turb
			_prev[i] = cur
			_pos[i] = cur + vel + acc_v * dt2

	# 3. Iterative constraint relaxation + cylindrical pole collision
	var pole_r := config.pole_radius + 0.018
	for _it in range(config.constraint_iterations):
		for con in _constraints:
			var a: int = con[0]; var b: int = con[1]
			var rest: float = con[2]; var stiff: float = con[3]
			var delta_v := _pos[b] - _pos[a]
			var dist := delta_v.length()
			if dist < 0.0001:
				continue
			var diff := ((dist - rest) / dist) * stiff
			var pin_a := (a % _cols) == 0
			var pin_b := (b % _cols) == 0
			if not pin_a and not pin_b:
				var corr := delta_v * (diff * 0.5)
				_pos[a] += corr
				_pos[b] -= corr
			elif pin_a and not pin_b:
				_pos[b] -= delta_v * diff
			elif not pin_a and pin_b:
				_pos[a] += delta_v * diff

		# Cylindrical collision against the mast so cloth never clips through the pole
		for i in range(n):
			if (i % _cols) == 0:
				continue
			var p := _pos[i]
			var flat := Vector2(p.x, p.z)
			var flen := flat.length()
			if flen < pole_r:
				var push := (flat / maxf(0.001, flen)) if flen > 0.001 else Vector2(base_dir.x, base_dir.z).normalized()
				_pos[i] = Vector3(push.x * pole_r, p.y, push.y * pole_r)


func _rebuild_mesh() -> void:
	# Recalculate smooth vertex normals for realistic sunlit folds & deep crease shadows
	var n := _pos.size()
	_norms.fill(Vector3.ZERO)
	for k in range(0, _indices.size(), 3):
		var ia := _indices[k]; var ib := _indices[k + 1]; var ic := _indices[k + 2]
		var fn := (_pos[ib] - _pos[ia]).cross(_pos[ic] - _pos[ia])
		_norms[ia] += fn; _norms[ib] += fn; _norms[ic] += fn
	for i in range(n):
		var nl := _norms[i].length()
		_norms[i] = (_norms[i] / nl) if nl > 0.0001 else Vector3.UP

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _pos
	arrays[Mesh.ARRAY_NORMAL] = _norms
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	arrays[Mesh.ARRAY_INDEX] = _indices
	_mesh.clear_surfaces()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
