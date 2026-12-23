class_name FrontlineOverlay
extends MeshInstance3D
## Pure GPU rendering layer for the continuous FrontlineSolver:
## - Reads signed scalar field F(x, y) in [-1 (RED), +1 (BLUE)] from FrontlineSolver
## - Dual threshold: F > +threshold (BLUE), F < -threshold (RED), clean No-Man's-Land in between
## - Constant screen-space border thickness via fwidth() + smoothstep()
## - Soft translucent interior tint (~18%), stronger inner border glow, thin luminous white edge,
##   subtle pulsing in contested regions, and automatic zoom-fade at tactical close-up.

const FRONTLINE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

uniform sampler2D influence_tex : filter_linear, repeat_disable;
uniform float threshold = 0.16;
uniform float tint_alpha = 0.30;
uniform float zoom_fade = 1.0;
uniform float border_px = 2.6;
uniform vec3 col_blue = vec3(0.118, 0.420, 1.0);
uniform vec3 col_red = vec3(0.900, 0.145, 0.145);

void fragment() {
	vec2 sg = texture(influence_tex, UV).rg;
	float val = sg.r * 2.0 - 1.0;        // -1 (RED) .. 0 (neutral) .. +1 (BLUE)
	float contested = sg.g;

	float abs_v = abs(val);
	float d = abs_v - threshold;         // >0 inside territory, 0 on frontline, <0 no-man's-land
	float fw = max(fwidth(val), 0.0025);

	// Keep central No-Man's-Land 100% clean showing real terrain
	if (d < -fw * (border_px + 2.0)) {
		discard;
	}

	vec3 side_col = (val >= 0.0) ? col_blue : col_red;
	vec3 rim_col = (val >= 0.0) ? vec3(0.68, 0.92, 1.0) : vec3(1.0, 0.72, 0.70);
	float pulse = 1.0 + contested * 0.28 * sin(TIME * 5.0);

	// 1. Vivid translucent interior tint (~30%) unaffected by scene fog
	float inside = smoothstep(-fw, fw * 1.4, d);
	// 2. Concentrated inner colored glow right along the frontline edge
	float inner_glow = exp(-max(d, 0.0) / max(fw * 14.0, 0.042)) * inside;
	// 3. Crisp luminous colored/white outer border line
	float line_w = fw * border_px;
	float edge_line = 1.0 - smoothstep(line_w * 0.30, line_w * 1.10, abs(d));

	vec3 rgb = mix(side_col * 1.15, mix(rim_col, vec3(1.0), 0.55), edge_line * 0.92);
	float a = inside * (tint_alpha + inner_glow * 0.30) + edge_line * 0.94;
	a = clamp(a * pulse * zoom_fade, 0.0, 0.96);

	ALBEDO = rgb;
	ALPHA = a;
}
"""

var battle
var config: FrontlineConfig
var solver: FrontlineSolver
var _half := 150.0
var _img: Image
var _tex: ImageTexture
var _mat: ShaderMaterial
var _acc := 0.0
var _initialized := false
const STEP_S := 0.12  # the line creeps: this often is enough
var _step := 0.0
var _stale := 0.0  # seconds it has not been kept up
var _headless := DisplayServer.get_name() == "headless"


func setup(b, half_size: float, cfg: FrontlineConfig = null) -> void:
	battle = b
	_half = half_size
	config = cfg if cfg != null else FrontlineConfig.default_config()

	# Align home edge axis with MapBlueprint spawns (or West=BLUE / East=RED on classic maps)
	var pteam: int = int(battle.player_team) if battle != null else 0
	var blue_sp := Vector2(-_half, 0.0) if pteam == 0 else Vector2(_half, 0.0)
	var red_sp := -blue_sp
	if battle != null and battle.terrain != null and battle.terrain.blueprint != null and battle.terrain.blueprint.spawns.size() >= 2:
		var s0: Vector2 = battle.terrain.blueprint.spawns[0]["pos"]
		var s1: Vector2 = battle.terrain.blueprint.spawns[1]["pos"]
		blue_sp = s0 if pteam == 0 else s1
		red_sp = s1 if pteam == 0 else s0

	solver = FrontlineSolver.new()
	solver.setup(config, _half, battle.terrain if battle != null else null, blue_sp, red_sp)

	# Terrain-hugging overlay mesh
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

	var res := config.grid_res
	_img = Image.create(res, res, false, Image.FORMAT_RG8)
	_tex = ImageTexture.create_from_image(_img)

	var sh := Shader.new()
	sh.code = FRONTLINE_SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mat.set_shader_parameter("influence_tex", _tex)
	_mat.set_shader_parameter("threshold", config.frontline_threshold)
	_mat.set_shader_parameter("tint_alpha", config.tint_alpha)
	_mat.set_shader_parameter("border_px", config.border_px)
	_mat.set_shader_parameter("col_blue", Vector3(config.blue_color.r, config.blue_color.g, config.blue_color.b))
	_mat.set_shader_parameter("col_red", Vector3(config.red_color.r, config.red_color.g, config.red_color.b))
	material_override = _mat

	solver.solve(_collect_emitters(), true)
	_upload_texture()
	_initialized = true


func _process(delta: float) -> void:
	if not _initialized or battle == null:
		return
	# Close to the ground it has faded out: nothing to work out or draw.
	var zf := 0.0
	if battle.camera_rig != null:
		zf = clampf((float(battle.camera_rig.distance) - 85.0) / 140.0, 0.0, 1.0)
	visible = zf > 0.0
	if not visible or _headless:
		_stale += delta
		return
	_mat.set_shader_parameter("zoom_fade", zf)
	_acc += delta
	_step += delta
	if _acc >= (1.0 / config.update_hz) or _stale > 0.0:
		_acc = 0.0
		solver.solve(_collect_emitters(), _stale > 2.0)
	if _step < STEP_S and _stale <= 0.0:
		return
	solver.step_temporal(_step)
	_step = 0.0
	_stale = 0.0
	_upload_texture()


func _collect_emitters() -> Array:
	var out: Array = []
	if battle == null:
		return out
	var pteam: int = int(battle.player_team)
	for u in battle.soldiers:
		if u != null and is_instance_valid(u) and u.is_alive():
			out.append({"pos": Vector2(u.global_position.x, u.global_position.z), "side": 1 if int(u.team) == pteam else -1, "kind": "unit"})
	for tk in battle.tanks:
		if tk != null and is_instance_valid(tk) and tk.state == "active":
			out.append({"pos": Vector2(tk.global_position.x, tk.global_position.z), "side": 1 if int(tk.team) == pteam else -1, "kind": "tank"})
	if battle.capture != null:
		for f in battle.capture.flags:
			if int(f.owner) >= 0:
				out.append({"pos": Vector2(f.pos.x, f.pos.z), "side": 1 if int(f.owner) == pteam else -1, "kind": "sector"})
	return out


func _upload_texture() -> void:
	var res := config.grid_res
	for gz in range(res):
		for gx in range(res):
			var i := gz * res + gx
			var r := clampf(solver.display_field[i] * 0.5 + 0.5, 0.0, 1.0)
			var g := clampf(solver.contested_field[i], 0.0, 1.0)
			_img.set_pixel(gx, gz, Color(r, g, 0.0, 1.0))
	_tex.update(_img)
