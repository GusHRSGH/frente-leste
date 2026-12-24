class_name FowOverlay
extends Node3D
## Two-layer radial Fog of War overlay matching the diorama aesthetic:
## - Explored/out-of-vision areas are darkened (~55% charcoal wash) while keeping terrain readable.
## - Friendly squads, tanks and held flags carve smooth circular vision bubbles with soft radial feather.
## Fully parameterizable: vision_radius, tank_radius, feather, darkness.

@export var vision_radius := 58.0
@export var tank_radius := 72.0
@export var flag_radius := 42.0
@export var feather := 18.0
@export var darkness := 0.54
@export var enabled := true

const MAX_CIRCLES := 48

const FOW_SHADER := """
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled;

// One sheet over the screen; the depth says which ground each pixel shows, so the circles lie
// right on hills and in valleys too.
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

uniform int circle_count = 0;
uniform vec4 circles[48];
uniform float feather = 18.0;
uniform float darkness = 0.54;
uniform float board_half = 300.0;

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

void fragment() {
	float depth = texture(depth_tex, SCREEN_UV).r;
	if (depth <= 0.0) {
		discard;
	}
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(view.xyz / view.w, 1.0)).xyz;
	if (abs(world_pos.x) > board_half || abs(world_pos.z) > board_half) {
		discard;
	}
	float vis = 0.0;
	for (int i = 0; i < circle_count; i++) {
		vec4 c = circles[i];
		float d = length(world_pos.xz - c.xy);
		float v = 1.0 - smoothstep(max(1.0, c.z - feather), c.z + feather * 0.45, d);
		vis = max(vis, v);
		if (vis >= 0.99) break;
	}
	float alpha = (1.0 - vis) * darkness;
	ALBEDO = vec3(0.055, 0.062, 0.072);
	ALPHA = alpha;
}
"""

var battle
var _mat: ShaderMaterial
var _mi: MeshInstance3D
var _acc := 0.0


func setup(b) -> void:
	battle = b
	var half: float = float(battle.MAP_HALF)
	process_mode = Node.PROCESS_MODE_ALWAYS  # troops are moved about while paused too
	var sh := Shader.new()
	sh.code = FOW_SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mat.set_shader_parameter("board_half", half)
	_mat.set_shader_parameter("feather", feather)
	_mat.set_shader_parameter("darkness", darkness)
	_mi = MeshInstance3D.new()
	_mi.mesh = QuadMesh.new()
	_mi.extra_cull_margin = 16384.0
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.sorting_offset = 10.0
	add_child(_mi)
	_refresh_circles()


func _process(delta: float) -> void:
	if battle == null or _mat == null:
		return
	_mi.visible = enabled and not battle.spectator
	if not _mi.visible:
		return
	_acc += delta
	if _acc < 0.12:
		return
	_acc = 0.0
	_refresh_circles()


func _refresh_circles() -> void:
	var list: Array[Vector4] = []
	var team: int = int(battle.player_team)
	# Cluster friendly soldiers by squad so each squad opens a clean circular vision bubble
	var sq_pos := {}
	var sq_cnt := {}
	for u in battle.soldiers:
		if u == null or not is_instance_valid(u) or not u.is_alive() or int(u.team) != team:
			continue
		var sid := int(u.squad_id)
		sq_pos[sid] = sq_pos.get(sid, Vector3.ZERO) + u.global_position
		sq_cnt[sid] = int(sq_cnt.get(sid, 0)) + 1
	for sid in sq_pos:
		if list.size() >= MAX_CIRCLES:
			break
		var avg: Vector3 = sq_pos[sid] / float(sq_cnt[sid])
		list.append(Vector4(avg.x, avg.z, vision_radius, 1.0))
	# Friendly tanks
	for tk in battle.tanks:
		if list.size() >= MAX_CIRCLES:
			break
		if tk != null and is_instance_valid(tk) and tk.is_alive() and int(tk.team) == team:
			list.append(Vector4(tk.global_position.x, tk.global_position.z, tank_radius, 1.0))
	# Held capture flags
	if battle.capture != null:
		for f in battle.capture.flags:
			if list.size() >= MAX_CIRCLES:
				break
			if int(f.owner) == team:
				list.append(Vector4(f.pos.x, f.pos.z, flag_radius, 1.0))
	# Pad to MAX_CIRCLES
	var count := list.size()
	while list.size() < MAX_CIRCLES:
		list.append(Vector4.ZERO)
	_mat.set_shader_parameter("circle_count", count)
	_mat.set_shader_parameter("circles", list)
	_mat.set_shader_parameter("feather", feather)
	_mat.set_shader_parameter("darkness", darkness)
