class_name MarchTrail
extends Node3D
## The way the selected will go, as the marks they are about to leave: small boot prints for a squad, track
## marks for a tank, faint on the ground along the real path. Each one goes when he treads on it. One trail per
## squad; over the last steps the others show theirs. The spacing tells the pace: long at a run, short when sneaking.

const MOST := 1400  # prints at once
const PER_TRAIL := 170
const LAST_STEPS := 4  # what the rest of the squad show of their own way
const MOVE := Color(0.97, 0.90, 0.74)
const ASSAULT := Color(0.95, 0.52, 0.42)
const SNEAK := Color(0.72, 0.92, 0.70)
const LOOK := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform bool track = false;
varying flat float strength;
varying flat vec3 tint;

float oval(vec2 p, vec2 r) { return (length(p / r) - 1.0) * min(r.x, r.y); }
void vertex() {
	strength = INSTANCE_CUSTOM.x;
	tint = COLOR.rgb;
}
void fragment() {
	float d;
	if (track) {
		vec2 q = abs(UV - 0.5) - vec2(0.42, 0.17);
		d = max(q.x, q.y);
	} else {
		// Sole, waist and heel of a left boot, toe up
		vec2 p = UV - vec2(0.5);
		float sole = oval(p - vec2(0.02, -0.17), vec2(0.165, 0.27));
		float waist = oval(p - vec2(-0.01, 0.06), vec2(0.105, 0.16));
		float heel = oval(p - vec2(-0.01, 0.33), vec2(0.12, 0.125));
		d = min(min(sole, waist), heel);
		d = max(d, 0.018 - abs(p.y - 0.185));  // the step in front of the heel
	}
	float soft = max(fwidth(d), 0.012);
	// Seen through grass and wheat, but not through a house or a hill
	vec4 q = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	float gap = -VERTEX.z + q.z / q.w;
	ALBEDO = tint;
	ALPHA = (1.0 - smoothstep(-soft, soft, d)) * strength * (1.0 - smoothstep(2.2, 3.2, gap));
}
"""

var battle
var _mm := {}  # "boot" / "track" -> MultiMesh
var _cache := {}  # unit -> {key, marks, at}
var _acc := 1.0


func _init(b) -> void:
	battle = b
	name = "MarchTrail"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	var sh := Shader.new()
	sh.code = LOOK
	for kind in ["boot", "track"]:
		var quad := PlaneMesh.new()
		quad.size = Vector2.ONE
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("track", kind == "track")
		quad.material = mat
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = quad
		mm.instance_count = MOST
		mm.visible_instance_count = 0
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-2000, -200, -2000), Vector3(4000, 600, 4000))
		add_child(mi)
		_mm[kind] = mm


func _process(delta: float) -> void:
	if battle == null or not battle.ready_done:
		return
	_acc += delta / maxf(Engine.time_scale, 0.01)
	if _acc < 0.2:
		return
	_acc = 0.0
	_lay()


## Life size close by; from far away just big enough to be made out.
func _boot() -> float:
	return snappedf(clampf(0.0062 * battle.camera_rig.distance, 0.32, 1.1), 0.08)


func _lay() -> void:
	var n := {"boot": 0, "track": 0}
	# With a whole company selected each shows only the next stretch of its way
	var trails := {}
	for s in battle.selected:
		if is_instance_valid(s):
			trails[s if (s.has_method("is_tank") or s.has_method("is_field_gun")) else s.squad_id] = true
	var each := clampi(480 / maxi(1, trails.size()), 50, PER_TRAIL)
	var now := {}
	var led := {}
	if not battle.game_over:
		for s in battle.selected:
			if not is_instance_valid(s) or not s.is_active():
				continue
			var tank: bool = s.has_method("is_tank") or s.has_method("is_field_gun")
			var first: bool = tank or not led.has(s.squad_id)
			var way := _way(s, tank)
			if way.size() < 2:
				continue
			if first and not tank:
				led[s.squad_id] = true
			var t := _trail(s, way, tank, PER_TRAIL if first else LAST_STEPS)
			now[s] = t
			_put(n, "track" if tank else "boot", t["marks"], int(t["at"]), _colour(s, tank), (0.42 if tank else 0.62) if first else 0.45, true, each)
	_cache = now
	# The line drawn with the right button: where each will stand and which way he will look.
	if battle.rdrag_line.size() == 2:
		var plan: Dictionary = battle.plan_move((battle.rdrag_line[0] + battle.rdrag_line[1]) * 0.5, battle.armed_order, false, battle.rdrag_line[0], battle.rdrag_line[1])
		for u in plan.keys():
			var face: Vector3 = plan[u].get("face", Vector3.FORWARD)
			var marks := []
			if u.has_method("is_tank") or u.has_method("is_field_gun"):
				for k in range(-3, 4):
					_links(marks, plan[u]["pos"] + face.normalized() * 0.6 * k, face, u, 0.6)
			else:
				_foot(marks, plan[u]["pos"], face, _boot(), -1.0, 0, 0.45)
				_foot(marks, plan[u]["pos"], face, _boot(), 1.0, 0, 0.45)
			_put(n, "track" if (u.has_method("is_tank") or u.has_method("is_field_gun")) else "boot", marks, 0, SNEAK if plan[u].get("cover", false) else MOVE, 0.8, false)
	for k in _mm:
		_mm[k].visible_instance_count = n[k]


func _colour(s, tank: bool) -> Color:
	if tank:
		return MOVE
	match str(s.move_mode):
		"assault":
			return ASSAULT
		"tactical":
			return SNEAK
	return MOVE


## The whole path from its beginning: the prints must not shift while he walks.
func _way(s, tank: bool) -> PackedVector3Array:
	var out := PackedVector3Array()
	if s.is_moving() and s.path.size() > 0:
		for p in s.path:
			out.append(p)
		if out.size() == 1:
			out.insert(0, s.global_position)
	elif tank and s.order_goal != null:
		out.append(s.global_position)
		out.append(s.order_goal)
	elif not s.waypoints.is_empty():
		out.append(s.global_position)
	for w in s.waypoints:
		out.append(w)
	return out


func _trail(s, way: PackedVector3Array, tank: bool, most: int) -> Dictionary:
	var size := _boot()
	var pace := 1.0
	if not tank:
		pace = 1.4 if s.move_mode == "sprint" else (0.75 if s.move_mode == "tactical" else 1.0)
	var key := [way.size(), way[way.size() - 1], way[1] if way.size() > 2 else Vector3.ZERO, size, pace, most]
	var t: Dictionary = _cache.get(s, {})
	if t.is_empty() or t["key"] != key:
		t = {"key": key, "marks": _tread(s, _rounded(way), tank, size, pace, most), "at": 0}
	# Those behind him are gone.
	var marks: Array = t["marks"]
	var here: Vector3 = s.global_position
	var best := INF
	var near: int = t["at"]
	for i in range(t["at"], mini(marks.size(), int(t["at"]) + 60) if near > 0 else marks.size()):
		var d := Vector2(marks[i].origin.x - here.x, marks[i].origin.z - here.z).length_squared()
		if d < best:
			best = d
			near = i
	var reach := 3.2 if tank else 0.7
	while near < marks.size() and Vector2(marks[near].origin.x - here.x, marks[near].origin.z - here.z).length() < reach:
		near += 1
	t["at"] = near
	return t


## Corners cut twice: men walk in curves.
func _rounded(way: PackedVector3Array) -> PackedVector3Array:
	for k in range(2):
		var out := PackedVector3Array([way[0]])
		for i in range(way.size() - 1):
			var a := way[i]
			var b := way[i + 1]
			var cut := minf(0.25, 1.6 / maxf(a.distance_to(b), 0.01))
			if i > 0:
				out.append(a.lerp(b, cut))
			if i < way.size() - 2:
				out.append(b.lerp(a, cut))
		out.append(way[way.size() - 1])
		way = out
	return way


## Laid from the goal back to the start, so that they stay where they are; returned in marching order.
func _tread(s, way: PackedVector3Array, tank: bool, size: float, pace: float, most: int) -> Array:
	var gap := (0.62 + size * 0.75) * pace
	if tank:
		gap = maxf(0.5, size * 0.9)
	var marks := []
	var left := gap * 0.5
	var k := 0
	for i in range(way.size() - 1, 0, -1):
		var a := way[i]
		var b := way[i - 1]
		var seg := Vector3(b.x - a.x, 0.0, b.z - a.z)
		var l := seg.length()
		while left < l and k < most:
			var p := a + seg / l * left
			if tank:
				_links(marks, p, -seg / l, s, gap)
			else:
				_foot(marks, p, -seg / l, size, -1.0 if k % 2 == 0 else 1.0, k, 0.30)
			k += 1
			left += gap
		left -= l
		if k >= most:
			break
	marks.reverse()
	return marks


func _foot(marks: Array, p: Vector3, dir: Vector3, size: float, side: float, k: int, apart: float) -> void:
	var f := Vector3(dir.x, 0.0, dir.z).normalized()
	var right := Vector3(-f.z, 0.0, f.x)
	var turn := -side * (0.12 + 0.08 * sin(k * 2.4))  # toes out, no two steps alike
	marks.append(_lying(p + right * side * size * apart, f.rotated(Vector3.UP, turn), Vector2(size * -side, size)))


func _links(marks: Array, p: Vector3, dir: Vector3, tank, gap: float) -> void:
	var f := Vector3(dir.x, 0.0, dir.z).normalized()
	var right := Vector3(-f.z, 0.0, f.x)
	var w: float = float(tank.def.get("width", 2.4))
	for side in [-1.0, 1.0]:
		marks.append(_lying(p + right * side * w * 0.40, f, Vector2(0.42, gap)))


## Flat on the slope, the toe ahead.
func _lying(p: Vector3, f: Vector3, size: Vector2) -> Transform3D:
	var t = battle.terrain
	var right := Vector3(-f.z, 0.0, f.x)
	var e := 0.4
	var up_f: float = t.height_at(p.x + f.x * e, p.z + f.z * e) - t.height_at(p.x - f.x * e, p.z - f.z * e)
	var up_r: float = t.height_at(p.x + right.x * e, p.z + right.z * e) - t.height_at(p.x - right.x * e, p.z - right.z * e)
	var ff := Vector3(f.x, up_f / (2.0 * e), f.z).normalized()
	var rr := Vector3(right.x, up_r / (2.0 * e), right.z).normalized()
	return Transform3D(Basis(rr * size.x, rr.cross(ff).normalized(), -ff * size.y), Vector3(p.x, t.height_at(p.x, p.z) + 0.05, p.z))


func _put(n: Dictionary, kind: String, marks: Array, from: int, c: Color, strength: float, fade := true, most := MOST) -> void:
	var mm: MultiMesh = _mm[kind]
	var i: int = n[kind]
	var lin := c.srgb_to_linear()
	for k in range(from, mini(marks.size(), from + most)):
		if i >= MOST:
			break
		mm.set_instance_transform(i, marks[k])
		mm.set_instance_color(i, lin)
		mm.set_instance_custom_data(i, Color(strength * (minf(1.0, 0.3 + 0.2 * (k - from)) if fade else 1.0), 0.0, 0.0, 0.0))
		i += 1
	n[kind] = i
