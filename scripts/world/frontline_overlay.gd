class_name FrontlineOverlay
extends MeshInstance3D
## Dynamic territorial Frontline system (Defilade-inspired):
## - Continuous 128x128 Influence Map updated at 6 Hz with smooth temporal lerp
## - Terrain/obstacle-warped influence (hugs hills, rivers & hedgerows instead of perfect circles)
## - GPU fragment shader using fwidth() + smoothstep() for crisp constant-pixel-width isolines:
##   translucent BLUE / RED interior tint, 100% clean no-man's land, inner colored glow,
##   luminous thin white outer contour, and subtle pulsing in contested zones.

const FRONTLINE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

uniform sampler2D influence_tex : filter_linear, repeat_disable;
uniform float threshold = 0.24;
uniform float tint_alpha = 0.20;
uniform float zoom_fade = 1.0;
uniform float border_px = 2.2;
uniform vec3 col_blue = vec3(0.36, 0.62, 0.96);
uniform vec3 col_red = vec3(0.92, 0.44, 0.26);

void fragment() {
	vec2 sg = texture(influence_tex, UV).rg;
	float val = sg.r * 2.0 - 1.0;        // -1 (RED) .. 0 (neutral) .. +1 (BLUE)
	float contested = sg.g;              // 0..1 conflict intensity

	float abs_v = abs(val);
	float d = abs_v - threshold;         // >0 inside territory, 0 on frontline, <0 no-man's land
	float fw = max(fwidth(val), 0.003);

	// Clean no-man's land outside the isoline
	if (d < -fw * (border_px + 2.0)) {
		discard;
	}

	vec3 side_col = (val >= 0.0) ? col_blue : col_red;
	float pulse = 1.0 + contested * 0.35 * sin(TIME * 5.2);

	// 1. Translucent interior territory tint (~16-20%)
	float inside = smoothstep(-fw, fw * 1.5, d);
	// 2. Soft inner colored glow just inside the border
	float inner_glow = exp(-max(d, 0.0) / max(fw * 14.0, 0.045)) * inside;
	// 3. Crisp constant-screen-width luminous white outer line right on the isoline
	float line_w = fw * border_px;
	float white_line = 1.0 - smoothstep(line_w * 0.35, line_w * 1.15, abs(d));

	vec3 rgb = mix(side_col, vec3(0.97, 0.98, 1.0), white_line * 0.88);
	float a = inside * (tint_alpha + inner_glow * 0.24) + white_line * 0.86;
	a = clamp(a * pulse * zoom_fade, 0.0, 0.95);

	ALBEDO = rgb;
	ALPHA = a;
}
"""

var battle
var _res := StrategicConfig.FRONTLINE_GRID_RES
var _half := 150.0
var _cur := PackedFloat32Array()
var _tgt := PackedFloat32Array()
var _contested := PackedFloat32Array()
var _warp := PackedFloat32Array()
var _img: Image
var _tex: ImageTexture
var _mat: ShaderMaterial
var _acc := 0.0
var _initialized := false


func setup(b, half_size: float) -> void:
	battle = b
	_half = half_size
	var n := _res * _res
	_cur.resize(n); _cur.fill(0.0)
	_tgt.resize(n); _tgt.fill(0.0)
	_contested.resize(n); _contested.fill(0.0)
	_warp.resize(n)

	# Precompute subtle organic distortion from terrain relief + Simplex noise
	var noise := FastNoiseLite.new()
	noise.seed = 4141
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.fractal_octaves = 3
	noise.frequency = 0.065
	for gz in range(_res):
		for gx in range(_res):
			var wx := lerpf(-_half, _half, float(gx) / float(_res - 1))
			var wz := lerpf(-_half, _half, float(gz) / float(_res - 1))
			var w := noise.get_noise_2d(float(gx), float(gz)) * 0.16
			if battle != null and battle.terrain != null:
				w += clampf(battle.terrain.height_at(wx, wz) * 0.012, -0.08, 0.08)
			_warp[gz * _res + gx] = w

	# Conformal terrain-hugging mesh so the frontline drapes cleanly over hills and valleys
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 64
	var step := (_half * 2.0) / float(segs)
	var verts: Array = []
	for iz in range(segs + 1):
		var row: Array = []
		var wz := -_half + float(iz) * step
		for ix in range(segs + 1):
			var wx := -_half + float(ix) * step
			var wy := 0.45
			if battle != null and battle.terrain != null:
				wy = battle.terrain.height_at(wx, wz) + 0.55
			row.append(Vector3(wx, wy, wz))
		verts.append(row)
	for iz in range(segs):
		for ix in range(segs):
			var u0 := float(ix) / float(segs); var u1 := float(ix + 1) / float(segs)
			var v0 := float(iz) / float(segs); var v1 := float(iz + 1) / float(segs)
			var p00: Vector3 = verts[iz][ix]
			var p10: Vector3 = verts[iz][ix + 1]
			var p01: Vector3 = verts[iz + 1][ix]
			var p11: Vector3 = verts[iz + 1][ix + 1]
			for tri in [
				[p00, Vector2(u0, v0), p10, Vector2(u1, v0), p11, Vector2(u1, v1)],
				[p00, Vector2(u0, v0), p11, Vector2(u1, v1), p01, Vector2(u0, v1)],
			]:
				st.set_uv(tri[1]); st.add_vertex(tri[0])
				st.set_uv(tri[3]); st.add_vertex(tri[2])
				st.set_uv(tri[5]); st.add_vertex(tri[4])
	mesh = st.commit()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_img = Image.create(_res, _res, false, Image.FORMAT_RG8)
	_tex = ImageTexture.create_from_image(_img)

	var sh := Shader.new()
	sh.code = FRONTLINE_SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mat.set_shader_parameter("influence_tex", _tex)
	_mat.set_shader_parameter("threshold", StrategicConfig.FRONTLINE_THRESHOLD)
	_mat.set_shader_parameter("tint_alpha", StrategicConfig.FRONTLINE_TINT_ALPHA)
	_mat.set_shader_parameter("border_px", StrategicConfig.FRONTLINE_BORDER_PX)
	_mat.set_shader_parameter("col_blue", Vector3(StrategicConfig.FRONTLINE_BLUE_COLOR.r, StrategicConfig.FRONTLINE_BLUE_COLOR.g, StrategicConfig.FRONTLINE_BLUE_COLOR.b))
	_mat.set_shader_parameter("col_red", Vector3(StrategicConfig.FRONTLINE_RED_COLOR.r, StrategicConfig.FRONTLINE_RED_COLOR.g, StrategicConfig.FRONTLINE_RED_COLOR.b))
	material_override = _mat

	# Compute initial frontline immediately so frame 1 already shows territory borders
	_recompute_targets()
	for i in range(n):
		_cur[i] = _tgt[i]
	# Zoom-based visual LOD: full crisp frontline at strategic zoom-out, subtle/clear at tactical close-up
	if _mat != null and battle.camera_rig != null:
		var zf := clampf((float(battle.camera_rig.distance) - 85.0) / 140.0, 0.0, 1.0)
		_mat.set_shader_parameter("zoom_fade", zf)
	_upload_texture()
	_initialized = true


func _process(delta: float) -> void:
	if not _initialized or battle == null:
		return
	_acc += delta
	var period := 1.0 / StrategicConfig.FRONTLINE_UPDATE_HZ
	if _acc >= period:
		_acc = 0.0
		_recompute_targets()
	# Smooth temporal interpolation for gradual border expansion/retreat
	var k := minf(1.0, delta * StrategicConfig.FRONTLINE_LERP_SPEED)
	var n := _res * _res
	for i in range(n):
		_cur[i] = lerpf(_cur[i], _tgt[i], k)
	# Zoom-based visual LOD: full crisp frontline at strategic zoom-out, subtle/clear at tactical close-up
	if _mat != null and battle.camera_rig != null:
		var zf := clampf((float(battle.camera_rig.distance) - 85.0) / 140.0, 0.0, 1.0)
		_mat.set_shader_parameter("zoom_fade", zf)
	_upload_texture()


func _recompute_targets() -> void:
	var n := _res * _res
	var pos_inf := PackedFloat32Array(); pos_inf.resize(n); pos_inf.fill(0.0)
	var neg_inf := PackedFloat32Array(); neg_inf.resize(n); neg_inf.fill(0.0)
	var pteam: int = int(battle.player_team)

	# Gather emitters: soldiers (grouped lightly), tanks (stronger), capture flags (strongest)
	var emitters: Array = []
	for u in battle.soldiers:
		if u != null and is_instance_valid(u) and u.is_alive():
			emitters.append([u.global_position.x, u.global_position.z, 1 if int(u.team) == pteam else -1, _half * 0.24, 0.22])
	for tk in battle.tanks:
		if tk != null and is_instance_valid(tk) and tk.state == "active":
			emitters.append([tk.global_position.x, tk.global_position.z, 1 if int(tk.team) == pteam else -1, _half * 0.30, 0.55])
	if battle.capture != null:
		for f in battle.capture.flags:
			if int(f.owner) >= 0:
				emitters.append([f.pos.x, f.pos.z, 1 if int(f.owner) == pteam else -1, _half * 0.34, 0.95])

	for em in emitters:
		var ex: float = em[0]; var ez: float = em[1]
		var sign_v: int = em[2]
		var rad: float = em[3]; var str_v: float = em[4]
		var inv_r2 := 1.0 / maxf(1.0, rad * rad)
		var gx0 := clampi(int(floor(((ex - rad) + _half) / (_half * 2.0) * float(_res - 1))), 0, _res - 1)
		var gx1 := clampi(int(ceil(((ex + rad) + _half) / (_half * 2.0) * float(_res - 1))), 0, _res - 1)
		var gz0 := clampi(int(floor(((ez - rad) + _half) / (_half * 2.0) * float(_res - 1))), 0, _res - 1)
		var gz1 := clampi(int(ceil(((ez + rad) + _half) / (_half * 2.0) * float(_res - 1))), 0, _res - 1)
		for gz in range(gz0, gz1 + 1):
			var wz := lerpf(-_half, _half, float(gz) / float(_res - 1))
			var dz2 := (wz - ez) * (wz - ez)
			for gx in range(gx0, gx1 + 1):
				var wx := lerpf(-_half, _half, float(gx) / float(_res - 1))
				var d2 := (wx - ex) * (wx - ex) + dz2
				if d2 < rad * rad:
					var f := 1.0 - d2 * inv_r2
					var add := f * f * str_v
					var idx := gz * _res + gx
					if sign_v > 0:
						pos_inf[idx] += add
					else:
						neg_inf[idx] += add

	for i in range(n):
		var raw := clampf(pos_inf[i] - neg_inf[i], -1.0, 1.0)
		if absf(raw) > 0.04:
			raw = clampf(raw + _warp[i] * signf(raw), -1.0, 1.0)
		_tgt[i] = raw
		_contested[i] = clampf(minf(pos_inf[i], neg_inf[i]) * 2.2, 0.0, 1.0)


func _upload_texture() -> void:
	for gz in range(_res):
		for gx in range(_res):
			var i := gz * _res + gx
			var r := clampf(_cur[i] * 0.5 + 0.5, 0.0, 1.0)
			var g := clampf(_contested[i], 0.0, 1.0)
			_img.set_pixel(gx, gz, Color(r, g, 0.0, 1.0))
	_tex.update(_img)
