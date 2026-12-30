class_name FrontlineOverlay
extends MeshInstance3D
## Pure GPU rendering layer for the continuous FrontlineSolver:
## - Reads signed scalar field F(x, y) in [-1 (RED), +1 (BLUE)] from FrontlineSolver
## - Dual threshold: F > +threshold (BLUE), F < -threshold (RED), clean No-Man's-Land in between
## - Drawn on whatever ground each pixel shows, with a border equally thick everywhere
## - Soft translucent interior tint (~18%), stronger inner border glow, thin luminous white edge,
##   subtle pulsing in contested regions, and automatic zoom-fade at tactical close-up.

const FRONTLINE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled, shadows_disabled;

// One sheet over the whole screen: for each pixel the depth says which point of the ground is there,
// so the colour lies on hills and valleys alike and nothing can poke through it.
uniform sampler2D influence_tex : filter_linear, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform float half_size = 150.0;
uniform float threshold = 0.16;
uniform float tint_alpha = 0.30;
uniform float zoom_fade = 1.0;
uniform float border_px = 2.6;
uniform vec3 col_blue = vec3(0.118, 0.420, 1.0);
uniform vec3 col_red = vec3(0.900, 0.145, 0.145);

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

float field(vec2 uv) {
	return texture(influence_tex, uv).r * 2.0 - 1.0;  // -1 (RED) .. 0 (neutral) .. +1 (BLUE)
}

void fragment() {
	float depth = texture(depth_tex, SCREEN_UV).r;
	if (depth <= 0.0) {
		discard;  // sky
	}
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	view.xyz /= view.w;
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz;
	if (abs(world.x) > half_size || abs(world.z) > half_size) {
		discard;
	}
	vec2 uv = world.xz / (half_size * 2.0) + 0.5;
	float val = field(uv);
	float contested = texture(influence_tex, uv).g;
	// How much the field changes from one pixel to the next: keeps the line equally thick everywhere.
	float e = 1.0 / float(textureSize(influence_tex, 0).x);
	vec2 grad = vec2(field(uv + vec2(e, 0.0)) - field(uv - vec2(e, 0.0)), field(uv + vec2(0.0, e)) - field(uv - vec2(0.0, e))) / (4.0 * e * half_size);
	float metres_px = -view.z * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float fw = max(length(grad) * metres_px, 0.0012);

	float d = abs(val) - threshold;         // >0 inside territory, 0 on frontline, <0 no-man's-land
	// Keep central No-Man's-Land 100% clean showing real terrain
	if (d < -fw * (border_px + 2.0)) {
		discard;
	}

	vec3 side_col = (val >= 0.0) ? col_blue : col_red;
	vec3 rim_col = (val >= 0.0) ? vec3(0.68, 0.92, 1.0) : vec3(1.0, 0.72, 0.70);
	float pulse = 1.0 + contested * 0.28 * sin(TIME * 5.0);

	float inside = smoothstep(-fw, fw * 1.4, d);
	float inner_glow = exp(-max(d, 0.0) / max(fw * 14.0, 0.042)) * inside;
	float line_w = fw * border_px;
	float edge_line = 1.0 - smoothstep(line_w * 0.30, line_w * 1.10, abs(d));

	vec3 rgb = mix(side_col * 1.15, mix(rim_col, vec3(1.0), 0.55), edge_line * 0.92);
	float a = inside * (tint_alpha + inner_glow * 0.30) + edge_line * 0.94;
	ALBEDO = rgb;
	ALPHA = clamp(a * pulse, 0.0, 0.96) * zoom_fade;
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
const SHOW_FROM := 0.72  # share of the greatest camera distance
const SHOW_FULL := 0.9
var _initialized := false
const STEP_S := 0.12  # the line creeps: this often is enough
var _step := 0.0
var _task := -1  # the solver at work on another core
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

	mesh = QuadMesh.new()
	extra_cull_margin = 16384.0
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The battle opens paused: it has to follow the zoom then too, or it stays switched on.
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

	var res := config.grid_res
	_img = Image.create(res, res, false, Image.FORMAT_RG8)
	_tex = ImageTexture.create_from_image(_img)

	var sh := Shader.new()
	sh.code = FRONTLINE_SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mat.set_shader_parameter("influence_tex", _tex)
	_mat.set_shader_parameter("half_size", _half)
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
		# Only right out at the end of the zoom, where the map is read as a whole.
		var far: float = battle.camera_rig._max_zoom_distance()
		zf = smoothstep(far * SHOW_FROM, far * SHOW_FULL, float(battle.camera_rig.distance))
	visible = zf > 0.0
	if _headless:
		return
	if _task != -1:
		_stale += delta
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	if not visible:
		# Keep solver gently updated (~1.8 Hz) while zoomed in so the diamond minimap stays live
		_stale += delta
		if _stale >= 0.55:
			# 25 ms of sums: on another core, or the picture hitches twice a second.
			var who := _collect_emitters()
			var dt := _stale
			_stale = 0.0
			_task = WorkerThreadPool.add_task(func():
				solver.solve(who, false)
				solver.step_temporal(dt))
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


func _exit_tree() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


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
