class_name HouseWreck
extends Node3D
## What shells do to a village house. The house is one model, so the damage is cut into it: every hit
## that is strong enough takes a bite out of the walls or the roof, and behind the bite stands a real wall
## with a thickness, broken where the model is broken. Sight, bullets, cover and the way in follow the hole.
## A house that has lost too much of its walls drops its own roof into the room.
## Nothing here exists until the first hit. Space: the house's own axes, metres, y from the ground.

const MAX_HOLES := 16
const STEP := 0.25       # size of the bricks the broken wall is made of
const FALLS_AT := 0.2    # share of the walls gone when the roof comes down
const INSET := 0.13       # the broken wall stands this far behind the face of the model
const COURSE := 0.17      # one log on top of another

const DAMAGE := """
uniform mat4 to_house;
uniform vec4 holes[16];
uniform int hole_n = 0;
uniform float cut_y = 1000.0;
uniform int part = 0; // 0 the whole house, 1 its walls, 2 the roof that fell
uniform float soot = 0.0;
uniform float seed = 0.0;
uniform float course = 0.0; // height of one log; 0: a clay wall
uniform vec2 walls = vec2(2.0);
uniform float wall_top = 1.9;
uniform float jag = 1.0;          // how often they go up and down
uniform float ragged = 0.6;        // how unevenly the walls stand once the roof is down
uniform vec4 spires[2];            // xz from, xz to: belfry and dome
uniform vec2 spire_y = vec2(1000.0);
uniform int only_spire = -1;       // this mesh is the falling belfry (0) or dome (1)
uniform float stack_y = 1000.0; // the chimney is gone above this
varying vec3 hp;
float hv(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
float hn(vec3 p) {
	vec3 i = floor(p); vec3 f = smoothstep(vec3(0.0), vec3(1.0), p - i);
	return mix(mix(mix(hv(i), hv(i + vec3(1,0,0)), f.x), mix(hv(i + vec3(0,1,0)), hv(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hv(i + vec3(0,0,1)), hv(i + vec3(1,0,1)), f.x), mix(hv(i + vec3(0,1,1)), hv(i + vec3(1,1,1)), f.x), f.y), f.z);
}
// Below 1 inside a hole, growing with the distance from it.
float to_hole(vec3 p) {
	float d = 9.0;
	for (int i = 0; i < hole_n; i++) { d = min(d, distance(p, holes[i].xyz) / holes[i].w); }
	if (course > 0.0 && p.y < wall_top) { // every log breaks where it likes
		return d + (hv(vec3(floor(p.y / course), floor(seed), 3.0)) - 0.5) * 0.62 + (hn(p * vec3(30.0, 60.0, 30.0)) - 0.5) * 0.16;
	}
	return d + (hn(p * 5.0) - 0.5) * 0.34 + (hn(p * 17.0) - 0.5) * 0.14;
}
float brink(vec3 p) {
	float a = p.x + p.z * 1.7;
	return wall_top + 0.1 - ragged * abs(sin(a * 1.3 * jag + seed) * sin(a * 3.1 * jag + seed * 2.0)) + (hn(p * 9.0) - 0.5) * 0.06;
}
bool in_spire(int i, vec3 p) {
	return p.y > spire_y[i] && p.x > spires[i].x && p.z > spires[i].y && p.x < spires[i].z && p.z < spires[i].w;
}
bool gone(vec3 p) {
	if (only_spire >= 0) { return !in_spire(only_spire, p) || (hole_n > 0 && to_hole(p) < 0.55); }
	if (p.y > cut_y || p.y > stack_y) { return true; }
	if (part == 1 && (p.y > min(brink(p), wall_top - 0.38) || (p.y > wall_top - 0.7 && (abs(p.x) > walls.x + 0.1 || abs(p.z) > walls.y + 0.1)))) { return true; }
	if (part == 2 && (p.y < wall_top || in_spire(0, p) || in_spire(1, p))) { return true; }
	return hole_n > 0 && to_hole(p) < 1.0;
}
vec3 marks(vec3 p) {
	float near_hole = hole_n > 0 ? 1.0 - smoothstep(1.0, 1.7, to_hole(p)) : 0.0;
	float black = clamp(near_hole * 0.62 + soot * (0.55 + 0.45 * hn(p * 1.7)), 0.0, 0.92);
	return mix(vec3(1.0), vec3(0.11, 0.095, 0.08), black);
}
"""
const PLAIN := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
DAMAGE
void vertex() { hp = (to_house * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	if (gone(hp)) { discard; }
	ALBEDO = texture(tex, UV).rgb * tint.rgb * marks(hp) * (FRONT_FACING ? 1.0 : 0.4);
	NORMAL_MAP = texture(nrm, UV).rgb;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
}
"""
## Broken wall, beams and rubble. Vertex alpha: 1 timber, 0.5 brick, 0 clay.
const BROKEN := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D wood : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D clay : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brick : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float cut_y = 1000.0;
uniform float soot = 0.0;
varying vec3 p;
varying vec3 n;
void vertex() { p = VERTEX; n = NORMAL; }
vec3 tri(sampler2D t, float s) {
	vec3 w = pow(abs(n), vec3(4.0)); w /= w.x + w.y + w.z;
	return texture(t, p.zy * s).rgb * w.x + texture(t, p.xz * s).rgb * w.y + texture(t, p.xy * s).rgb * w.z;
}
void fragment() {
	if (p.y > cut_y) { discard; }
	vec3 t = COLOR.a > 0.75 ? tri(wood, 0.9) : (COLOR.a > 0.25 ? tri(brick, 1.1) : tri(clay, 0.55));
	float l = dot(t, vec3(0.33));
	ALBEDO = COLOR.rgb * (0.45 + 1.1 * l) * mix(1.0, 0.3, soot);
	ROUGHNESS = 0.96;
	SPECULAR = 0.1;
}
"""
const CLAY := preload("res://assets/textures/world/khata_clay_wall_01.jpg")
const BRICKS := preload("res://assets/textures/houses/brick_col.webp")
static var _shaders := {}
static var _broken: Shader = null
static var _roofs := {}

var house: Building
var structures
var plan: Dictionary
var k := 1.0
var half := Vector2.ONE
var peak := 3.0
var logs := false
var brick := false
var TOP := HouseRoom.TOP    # of the walls
var HEAD := HouseRoom.HEAD  # of the doors and windows
var thick := 0.22           # of the broken wall
var ragged := 0.6
var jag := 1.0
var holes: Array[Vector4] = []
var fallen := false
var lost := 0.0  # share of the walls

var _mat: ShaderMaterial
var _back: ShaderMaterial
var _sides := {}     # side -> MeshInstance3D
var _bodies := {}    # side -> StaticBody3D
var _beams: MeshInstance3D
var _side_lost := {"f": 0.0, "b": 0.0, "r": 0.0, "l": 0.0}
var _todo: Array = []  # sides to rebuild, one a frame
var _breaches: Array[Vector3] = []
var _seed := 0.0
var _belfry_hurt := 0.0
var _spires: Array[MeshInstance3D] = []
var _foot := 0.0  # where the model's own ground lies


## The first hit must not wait for shaders and pictures.
static func warm() -> void:
	_damage_material(PropLib.house_material())
	_broken_material()


static func _broken_material() -> ShaderMaterial:
	if _broken == null:
		_broken = Shader.new()
		_broken.code = BROKEN
	var m := ShaderMaterial.new()
	m.shader = _broken
	m.set_shader_parameter("wood", load(HouseRoom.PLANKS))
	m.set_shader_parameter("clay", CLAY)
	m.set_shader_parameter("brick", BRICKS)
	return m


## An explosion near a house: p in the world, power at its middle, radius: how far it reaches walls.
static func blast(structures_, b: Building, p: Vector3, power: float, radius: float) -> void:
	if b.wreck == null:
		var q := (Vector2(p.x, p.z) - Vector2(b.position.x, b.position.z)).rotated(-b.room_th)
		var out := Vector2(maxf(0.0, absf(q.x) - b.room_half.x), maxf(0.0, absf(q.y) - b.room_half.y)).length()
		if _left(power, out, radius) < 200.0:
			return
		var w := HouseWreck.new()
		b.add_child(w)
		w._begin(structures_, b)
		b.wreck = w
	b.wreck.hit(p, power, radius)


static func _left(power: float, d: float, radius: float) -> float:
	return power * pow(clampf(1.0 - d / radius, 0.0, 1.0), 1.4)


func _begin(structures_, b: Building) -> void:
	structures = structures_
	house = b
	plan = HouseRoom.PLAN[b.model_key]
	k = b.model_k
	logs = str(plan.get("of", "clay")) == "log"
	brick = str(plan.get("of", "clay")) == "brick"
	TOP = plan.get("top", TOP)
	HEAD = plan.get("head", HEAD)
	if brick:
		thick = 0.42
		ragged = 1.7
		jag = 0.3
	half = plan["walls"] * k
	rotation.y = -b.room_th
	_seed = fposmod(b.position.x * 3.7 + b.position.z * 1.9, 40.0)
	var to_house := global_transform.affine_inverse() * b.shell.global_transform
	_foot = to_house.origin.y
	peak = (to_house * b.shell.mesh.get_aabb()).end.y
	_mat = _damage_material(b.shell.mesh.surface_get_material(0))
	_mat.set_shader_parameter("to_house", Projection(to_house))
	_mat.set_shader_parameter("seed", _seed)
	_mat.set_shader_parameter("course", COURSE if logs else 0.0)
	_mat.set_shader_parameter("walls", half)
	_mat.set_shader_parameter("wall_top", TOP)
	_mat.set_shader_parameter("ragged", ragged)
	_mat.set_shader_parameter("jag", jag)
	if plan.has("spires"):
		var rects: Array = []
		for sp in plan["spires"]:
			rects.append(Vector4(sp[0].x - sp[1], sp[0].y - sp[1], sp[0].x + sp[1], sp[0].y + sp[1]) * k)
		_mat.set_shader_parameter("spires", rects)
		_mat.set_shader_parameter("spire_y", Vector2(plan["spires"][0][2], plan["spires"][1][2]) * k)
	b.shell.material_override = _mat
	_back = _broken_material()
	for c in b.inner.get_children():
		if not c.has_meta("stove"):
			c.queue_free()
	b.inner.visible = true
	# The walls were a few long boxes: from now on every side has its own, cut to what still stands.
	for c in b.walls_body.get_children():
		if c.has_meta("wall"):
			c.queue_free()
	for s in ["f", "b", "r", "l"]:
		var mi := MeshInstance3D.new()
		mi.material_override = _back
		mi.visibility_range_end = 150.0
		add_child(mi)
		_sides[s] = mi
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.set_meta("house", b)
		add_child(body)
		_bodies[s] = body
		_solid(s)
		_todo.append(s)
	_beams = MeshInstance3D.new()
	_beams.material_override = _back
	_beams.visibility_range_end = 150.0
	add_child(_beams)
	_todo.append("beams")


static func _damage_material(own: Material) -> ShaderMaterial:
	var out := ShaderMaterial.new()
	var decl := DAMAGE
	if own is ShaderMaterial:
		out = own.duplicate()
		var kind: Shader = (own as ShaderMaterial).shader
		if not _shaders.has(kind):
			var sh := Shader.new()
			sh.code = kind.code.replace("void vertex() {", decl + "void vertex() {\n	hp = (to_house * vec4(VERTEX, 1.0)).xyz;") \
				.replace("void fragment() {", "void fragment() {\n	if (gone(hp)) { discard; }").replace("ALBEDO = c * tint", "ALBEDO = marks(hp) * c * tint")
			_shaders[kind] = sh
		out.shader = _shaders[kind]
		return out
	if not _shaders.has("plain"):
		var sh := Shader.new()
		sh.code = PLAIN.replace("DAMAGE", decl)
		_shaders["plain"] = sh
	out.shader = _shaders["plain"]
	var src := own as BaseMaterial3D
	if src != null:
		out.set_shader_parameter("tex", src.albedo_texture)
		out.set_shader_parameter("nrm", src.normal_texture)
		out.set_shader_parameter("tint", src.albedo_color)
	return out


func hit(at: Vector3, power: float, radius: float) -> void:
	var p := to_local(at)
	var q := Vector2(p.x, p.z)
	var c := Vector3.ZERO
	var side := ""
	if p.y > TOP - 0.05 and absf(p.x) < half.x + 0.5 and absf(p.z) < half.y + 0.5:
		if fallen:
			return
		c = Vector3(p.x, minf(p.y, peak - 0.25), p.z)  # through the thatch
	else:
		# The wall it went off against: the nearest one.
		var best := INF
		for s in _sides:
			var o := HouseRoom._out(s)
			var a := _along(s)
			var w: Vector2 = o * _at(s) + a * clampf(q.dot(a), -_len(s), _len(s))
			if q.distance_to(w) < best:
				best = q.distance_to(w)
				side = s
				c = Vector3(w.x, clampf(p.y, 0.3, TOP - 0.1), w.y)
	var left := _left(power, p.distance_to(c), radius)
	if left < 200.0:
		return
	var r := (0.62 if logs else (0.52 if brick else 0.74)) * sqrt(left / 900.0)
	if side == "":
		r *= 1.35
		if plan.has("spires") and p.z > (plan["spires"][0][0].y - plan["spires"][0][1]) * k:
			_belfry_hurt += r
	if side == "" and plan.has("stove"):
		_mat.set_shader_parameter("stack_y", _roof_at(0.0) + 0.3)
	var grown := false
	for i in holes.size():  # a second hit on the same place opens it wider
		var h := holes[i]
		var hc := Vector3(h.x, h.y, h.z)
		if hc.distance_to(c) < h.w * 0.7 or holes.size() >= MAX_HOLES:
			var nr := minf(1.9, pow(pow(h.w, 3.0) + pow(r, 3.0), 1.0 / 3.0) + 0.05)
			hc = hc.lerp(c, 0.35)
			holes[i] = Vector4(hc.x, hc.y, hc.z, nr)
			c = hc
			r = nr
			grown = true
			break
	if not grown:
		holes.append(Vector4(c.x, c.y, c.z, r))
	_show_holes()
	for s in _sides:
		if absf(Vector2(c.x, c.z).dot(HouseRoom._out(s)) - _at(s)) < r + 0.1:
			_solid(s)
			_todo.erase(s)
			_todo.push_front(s)  # what was hit is what is looked at
	lost = 0.0
	for s in _side_lost:
		lost += _side_lost[s] * _len(s) / (2.0 * (half.x + half.y))
	_debris(c, r, at)
	if side != "":
		_heap(c, r, side)
		_open_way(side)
	var w := to_global(c)
	structures.queue_cover(Vector3(w.x, house.floor_y, w.z), r + 3.0)
	if not fallen and (lost > (FALLS_AT if not brick else 0.27) or (plan.has("spires") and (_belfry_hurt > 2.6 or _side_lost["f"] > 0.5))):
		structures.collapse_roof(house, false)


func _show_holes() -> void:
	var list := holes.duplicate()
	while list.size() < MAX_HOLES:
		list.append(Vector4(0, -99, 0, 0.01))
	_mat.set_shader_parameter("holes", list)
	_mat.set_shader_parameter("hole_n", holes.size())


func set_open(on: bool) -> void:
	_mat.set_shader_parameter("cut_y", HouseRoom.CUT if on else 1000.0)
	_back.set_shader_parameter("cut_y", HouseRoom.CUT if on else 1000.0)
	for m in _spires:
		m.visible = not on


func set_soot(v: float) -> void:
	_mat.set_shader_parameter("soot", v)
	_back.set_shader_parameter("soot", v)


func _process(_delta: float) -> void:
	if _todo.is_empty():
		return
	var next: String = _todo.pop_front()
	if next == "beams":
		_frame()
	else:
		_draw_side(next)


# ---------------------------------------------------------------- the walls

func _along(s: String) -> Vector2:
	var o := HouseRoom._out(s)
	return Vector2(absf(o.y), absf(o.x))


func _len(s: String) -> float:
	return half.x if s in ["f", "b"] else half.y


func _at(s: String) -> float:
	return half.y if s in ["f", "b"] else half.x


func _brink(p: Vector3) -> float:
	if not fallen:
		return TOP + 0.05 if logs else TOP - 0.2
	var a := p.x + p.z * 1.7
	var jagged := TOP + 0.05 - ragged * absf(sin(a * 1.3 * jag + _seed) * sin(a * 3.1 * jag + _seed * 2.0))
	# Match shader gone() cap (wall_top - 0.38) so ruined walls never leave an invisible upper rim!
	return minf(jagged, TOP - 0.38)


static func _rag(v: Vector3) -> float:
	return fposmod(sin(v.dot(Vector3(12.9898, 78.233, 37.719))) * 43758.5453, 1.0)


func _stands(s: String, a: float, y: float) -> bool:
	var m := HouseRoom._out(s) * _at(s) + _along(s) * a
	var p := Vector3(m.x, y, m.y)
	if y > _brink(p) + (STEP * 0.25 if not logs else 0.0):
		return false
	# Match shader to_hole() noise expansion so shell openings never have invisible solid rims!
	var bite := 1.04 + 0.16 * _rag(p)
	if logs:
		bite = 1.02 - (_rag(Vector3(floorf(y / COURSE), floorf(_seed), 3.0)) - 0.5) * 0.58
	for h in holes:
		if p.distance_to(Vector3(h.x, h.y, h.z)) < h.w * bite:
			return false
	return true


func _in_opening(s: String, a: float, y: float) -> bool:
	var win_gap: float = HouseRoom.GAP * clampf(k / 0.72, 0.72, 1.28)
	for d in plan["doors"]:
		if d[0] == s and absf(a - d[1] * k) < d[2] * k * 0.5 and y < HEAD:
			return true
	for w in plan["windows"]:
		if w[0] == s and absf(a - w[1] * k) < win_gap * 0.5 and y > HouseRoom.SILL and y < HEAD:
			return true
	return false


## What stops bullets, eyes and blast: half-metre columns in three rows, joined where they stand together.
func _solid(s: String) -> void:
	var body: StaticBody3D = _bodies[s]
	for c in body.get_children():
		c.free()
	var ln := _len(s)
	var o := HouseRoom._out(s)
	var gone := 0
	var all := 0
	var n := ceili(ln * 2.0 / 0.3)
	var w := ln * 2.0 / n
	var rows := [[-1.0, HouseRoom.SILL], [HouseRoom.SILL, HEAD], [HEAD, TOP]]
	if HEAD - HouseRoom.SILL > 1.0:
		var mid_y := (HEAD + HouseRoom.SILL) * 0.5
		rows = [[-1.0, HouseRoom.SILL], [HouseRoom.SILL, mid_y], [mid_y, HEAD], [HEAD, TOP]]
	for row in rows:
		var mid: float = (maxf(0.1, row[0]) + row[1]) * 0.5
		var from := -1
		for i in n + 1:
			var a := -ln + (i + 0.5) * w
			var there := i < n and not _in_opening(s, a, mid)
			if there:
				all += 1
				if not _stands(s, a, mid):
					gone += 1
					there = false
			if there and from < 0:
				from = i
			elif not there and from >= 0:
				var m := o * _at(s) + _along(s) * (-ln + (from + i) * 0.5 * w)
				var size := _along(s) * (i - from) * w + o.abs() * HouseRoom.THICK
				HouseRoom._box(body, null, null, Vector3(size.x, row[1] - row[0], size.y), Vector3(m.x, (row[0] + row[1]) * 0.5, m.y))
				from = -1
	_side_lost[s] = float(gone) / maxf(1.0, all)


## A log wall is drawn log by log, each broken off at its own place.
func _draw_logs(s: String) -> void:
	var g := Geo.new()
	var o2 := HouseRoom._out(s)
	var a2 := _along(s)
	var o := Vector3(o2.x, 0, o2.y)
	var al := Vector3(a2.x, 0, a2.y)
	var ln := _len(s) - INSET
	var n := ceili(ln * 2.0 / 0.08)
	for j in range(-2, ceili((TOP + 0.05) / COURSE)):
		var y := (j + 0.5) * COURSE
		var from := INF
		for i in n + 1:
			var a := -ln + ln * 2.0 * i / n
			var there := i < n and _stands(s, a, y) and not _in_opening(s, a, y)
			if there and from == INF:
				from = a
			elif not there and from != INF:
				if fallen and a - from < 0.4:
					from = INF
					continue
				var p0 := o * (_at(s) - INSET) + al * from + Vector3.UP * y
				var p1 := p0 + al * (a - from)
				var c := Color(0.25, 0.19, 0.13, 1.0).darkened(0.35 * _rag(Vector3(j, i, _at(s))))
				g.log_between(p0, p1, COURSE * 0.53, c, 7)
				for e in [[p0, -al, from > -ln + 0.05], [p1, al, i < n]]:
					if e[2]:
						_splinters(g, e[0], e[1], o)
				from = INF
	_sides[s].mesh = g.to_mesh()


## The torn end of a log: pale wood pulled out in points.
func _splinters(g: Geo, at: Vector3, dir: Vector3, o: Vector3) -> void:
	for i in 4:
		var side := Basis(dir, (i + randf()) * TAU / 4.0) * Vector3.UP
		var across := side.cross(dir) * randf_range(0.03, 0.05)
		var root := at + side * COURSE * 0.28 - dir * 0.02
		var tip := root + dir * randf_range(0.03, 0.17) + side * randf_range(-0.03, 0.02)
		var c := Color(0.52, 0.39, 0.25, 1.0).darkened(randf() * 0.4)
		for q in [across, -across]:
			g.tri_o(root + across, root - across, tip, c, c, c, q + o * 0.01 + side)
			g.tri_o(root + across - side * COURSE * 0.5, root - across - side * COURSE * 0.5, tip, c, c, c, dir + side * 0.01)


func _draw_side(s: String) -> void:
	if logs:
		_draw_logs(s)
		return
	var g := Geo.new()
	var o2 := HouseRoom._out(s)
	var a2 := _along(s)
	var o := Vector3(o2.x, 0, o2.y)
	var al := Vector3(a2.x, 0, a2.y)
	var ln := _len(s) - INSET
	var face := o * (_at(s) - INSET)
	var nx := ceili(ln * 2.0 / STEP)
	var sx := ln * 2.0 / nx
	var y0 := -0.35
	var ny := ceili((TOP + 0.1 - y0) / STEP)
	var there: Array = []
	for i in nx:
		var col := PackedByteArray()
		for j in ny:
			var a := -ln + (i + 0.5) * sx
			var y := y0 + (j + 0.5) * STEP
			col.append(1 if _stands(s, a, y) and not _in_opening(s, a, y) else 0)
		there.append(col)
	var is_there := func(i: int, j: int) -> bool:
		return i >= 0 and i < nx and j >= 0 and j < ny and there[i][j] == 1
	# A corner of the grid is pushed about only where the wall is broken next to it.
	var pt := func(i: int, j: int, deep: float) -> Vector3:
		var rough: bool = not (is_there.call(i, j) and is_there.call(i - 1, j) and is_there.call(i, j - 1) and is_there.call(i - 1, j - 1))
		var v := face + al * (-ln + i * sx) + Vector3.UP * (y0 + j * STEP) - o * deep
		if rough and i > 0 and i < nx:
			var r1 := _rag(Vector3(i, j, _at(s))) - 0.5
			var r2 := _rag(Vector3(j, i, ln)) - 0.5
			v += al * r1 * STEP * 0.55 + Vector3.UP * r2 * STEP * 0.5 - o * deep * r1 * 0.3
		if fallen:
			v.y = minf(v.y, maxf(_brink(v), v.y - STEP * 0.85))
		return v
	var plaster := Color(0.40, 0.31, 0.22, 1.0) if logs else Color(0.52, 0.48, 0.41, 0.0)
	var core := Color(0.50, 0.37, 0.23, 1.0) if logs else Color(0.36, 0.27, 0.18, 0.0)
	if brick:
		plaster = Color(0.55, 0.52, 0.46, 0.0)
		core = Color(0.40, 0.19, 0.125, 0.5)
	for j in ny:
		var i := 0
		while i < nx:
			if there[i][j] == 0:
				i += 1
				continue
			var e := i + 1
			# Whole stretches are drawn in one go.
			while e < nx and there[e][j] == 1 and is_there.call(e, j + 1) == is_there.call(i, j + 1) and is_there.call(e, j - 1) == is_there.call(i, j - 1) and _plain(there, i, e, j, nx, ny):
				e += 1
			for deep in [0.0, thick]:
				var c := core.lerp(plaster, 0.35) if deep == 0.0 else plaster
				var shade := 0.86 + 0.2 * _rag(Vector3(j, _at(s), 3.0 if logs else 0.0))
				g.quad_o(pt.call(i, j, deep), pt.call(e, j, deep), pt.call(e, j + 1, deep), pt.call(i, j + 1, deep), o if deep == 0.0 else -o, Color(c.r * shade, c.g * shade, c.b * shade, c.a))
			for edge in [[i, j, i, j + 1, -al, is_there.call(i - 1, j)], [e, j, e, j + 1, al, is_there.call(e, j)], [i, j + 1, e, j + 1, Vector3.UP, is_there.call(i, j + 1)], [i, j, e, j, Vector3.DOWN, is_there.call(i, j - 1)]]:
				if not edge[5] and not (edge[4] == -al and i == 0) and not (edge[4] == al and e == nx):
					var t := 0.8 + 0.4 * _rag(Vector3(edge[0], edge[1], 7.0))
					g.quad_o(pt.call(edge[0], edge[1], 0.0), pt.call(edge[2], edge[3], 0.0), pt.call(edge[2], edge[3], thick), pt.call(edge[0], edge[1], thick), edge[4], Color(core.r * t, core.g * t, core.b * t, core.a))
			i = e
	_sides[s].mesh = g.to_mesh()


func _plain(there: Array, i: int, e: int, j: int, nx: int, ny: int) -> bool:
	for x in [i - 1, i, e, e + 1]:
		for y in [j - 1, j, j + 1]:
			if x < 0 or x >= nx or y < 0 or y >= ny:
				continue
			if there[x][y] == 0:
				return false
	return true


## The timber under the roof, seen through its holes: plates, rafters and the ridge, or what is left of them.
func _frame() -> void:
	var g := Geo.new()
	var wood := Color(0.30, 0.22, 0.14, 1.0)
	var long_x := half.x > half.y
	var a := Vector3.RIGHT if long_x else Vector3.BACK
	var b := Vector3.BACK if long_x else Vector3.RIGHT
	var ln := maxf(half.x, half.y)
	var wd := minf(half.x, half.y)
	if not fallen:
		var ridge := _roof_at(0.0)
		var eave := _roof_at(wd)
		g.log_between(-a * ln * 0.55 + Vector3.UP * ridge, a * ln * 0.55 + Vector3.UP * ridge, 0.055, wood, 5)
		for i in 7:
			var x := lerpf(-0.55, 0.55, i / 6.0) * ln
			for side in [-1.0, 1.0]:
				g.log_between(a * x + b * wd * side + Vector3.UP * eave, a * x + Vector3.UP * ridge, 0.04, wood, 5)
		for i in 5:
			var x := lerpf(-0.8, 0.8, i / 4.0) * ln
			g.log_between(a * x - b * wd + Vector3.UP * TOP, a * x + b * wd + Vector3.UP * TOP, 0.06, wood, 5)
	else:
		# Snapped beams lean out of the ruin.
		for i in 7:
			var x := lerpf(-0.85, 0.85, _rag(Vector3(i, _seed, 1.0))) * ln
			var side := 1.0 if i % 2 == 0 else -1.0
			var foot := a * x + b * wd * randf_range(-0.6, 0.3) * side + Vector3.UP * 0.1
			var tip := foot + a * randf_range(-0.9, 0.9) + b * side * randf_range(0.7, 1.5) + Vector3.UP * randf_range(1.0, 2.1)
			g.log_between(foot, tip, randf_range(0.045, 0.07), wood.darkened(randf_range(0.0, 0.45)), 5)
	_beams.mesh = g.to_mesh()


## How high the rafters may lie, so far from the ridge: a hand below the roof of the model itself.
## The model is read once for every kind of house.
func _roof_at(off: float) -> float:
	if plan.has("ridge"):
		return lerpf(float(plan["ridge"]) * k - 0.12, TOP, clampf(off / minf(half.x, half.y), 0.0, 1.0)) + _foot - 0.06
	var key := "%s %.1f" % [house.model_key, off / k]
	if not _roofs.has(key):
		var long_x := half.x > half.y
		var ys: Array[float] = []
		for v in (house.shell.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			if v.y * k > TOP * 0.95 and absf(absf(v.z if long_x else v.x) - off / k) < 0.18 and absf(v.x if long_x else v.z) * k < maxf(half.x, half.y) * 0.6:
				ys.append(v.y)
		ys.sort()
		_roofs[key] = ys[int(ys.size() * 0.3)] if not ys.is_empty() else TOP / k
	return _roofs[key] * k + _foot - 0.13


# ---------------------------------------------------------------- what flies and what stays

func _debris(c: Vector3, r: float, from: Vector3) -> void:
	var vfx = structures.battle.vfx if structures.battle != null and structures.battle.ready_done else null
	if vfx == null:
		return
	vfx.structure_debris(to_global(c), Vector3.ONE * r * 2.2, "log" if logs else ("brick" if brick else "clay"), from)
	if structures.battle.sound != null:
		structures.battle.sound.impact("wood" if logs else "hard", to_global(c), 2.0)


func _heap(c: Vector3, r: float, s: String) -> void:
	var g := Geo.new()
	var o2 := HouseRoom._out(s)
	var o := Vector3(o2.x, 0, o2.y)
	var al := Vector3(_along(s).x, 0, _along(s).y)
	var foot := Vector3(c.x, 0, c.z)
	var ground := func(v: Vector3) -> float:
		var w := to_global(v)
		return structures.terrain.height_at(w.x, w.z) - house.floor_y
	for i in int((30 + 60 * r) * (1.7 if brick else 1.0)):
		var out := randf_range(-0.7, 1.3) * r
		var v := foot + al * randfn(0.0, 0.55) * r + o * out
		var pile := maxf(0.0, 0.34 * r * (1.0 - v.distance_to(foot) / (1.3 * r)))
		v.y = ground.call(v) + pile * randf()
		var turn := Basis.from_euler(Vector3(randf_range(-0.5, 0.5), randf() * TAU, randf_range(-0.5, 0.5)))
		if logs:
			var l := randf_range(0.18, 0.75) * minf(1.2, r + 0.3)
			var dir := (turn * Vector3.RIGHT) * l * 0.5
			g.log_between(v - dir + Vector3.UP * 0.04, v + dir + Vector3.UP * 0.05, randf_range(0.03, 0.075), (Color(0.46, 0.34, 0.22) if randf() < 0.25 else Color(0.22, 0.165, 0.115)).darkened(randf() * 0.4), 6)
		else:
			var size := Vector3(randf_range(0.7, 1.4), randf_range(0.4, 0.9), randf_range(0.6, 1.2)) * lerpf(0.05, 0.19, pow(randf(), 2.2))
			var col := Color(0.44, 0.41, 0.35, 0.0) if randf() < 0.22 else Color(0.27, 0.205, 0.14, 0.0)
			if brick:  # whole bricks and lumps of them
				if randf() < 0.6:
					size = Vector3(0.18, 0.055, 0.085)
				col = Color(0.50, 0.48, 0.43, 0.0) if randf() < 0.2 else Color(0.42, 0.20, 0.135, 0.5)
			_lump(g, Transform3D(turn, v + Vector3.UP * size.y * 0.3), size, col.darkened(randf() * 0.35), 0.85 if brick else 0.5)
	# The dirt it all lies in.
	var earth := Color(0.30, 0.235, 0.165, 0.0) if not logs else Color(0.21, 0.17, 0.125, 0.0)
	var ring: Array = []
	for i in 12:
		var t := i * TAU / 12.0
		var v := foot + al * cos(t) * r * randf_range(1.0, 1.35) + o * (0.3 * r + sin(t) * r * randf_range(0.8, 1.1))
		v.y = ground.call(v) - 0.03
		ring.append(v)
	var top := foot + o * 0.15 * r
	top.y = ground.call(top) + 0.26 * r
	for i in 12:
		var m0: Vector3 = ring[i].lerp(top, 0.5) + Vector3.UP * 0.05 * r
		var m1: Vector3 = ring[(i + 1) % 12].lerp(top, 0.5) + Vector3.UP * 0.05 * r
		g.quad_o(ring[i], ring[(i + 1) % 12], m1, m0, Vector3.UP, earth)
		g.tri_o(m0, m1, top, earth, earth, earth, Vector3.UP)
	var mi := MeshInstance3D.new()
	mi.mesh = g.to_mesh()
	mi.material_override = _back
	mi.visibility_range_end = 110.0
	add_child(mi)


## A broken lump: a box with its corners knocked about.
static func _lump(g: Geo, xf: Transform3D, size: Vector3, col: Color, whole := 0.5) -> void:
	var v: Array = []
	for i in 8:
		v.append(xf * (Vector3(-0.5 if i & 1 == 0 else 0.5, -0.5 if i & 2 == 0 else 0.5, -0.5 if i & 4 == 0 else 0.5) * size * Vector3(randf_range(whole, 1.1), randf_range(maxf(whole, 0.6), 1.1), randf_range(whole, 1.1))))
	for f in [[0, 1, 3, 2], [4, 5, 7, 6], [0, 1, 5, 4], [2, 3, 7, 6], [0, 2, 6, 4], [1, 3, 7, 5]]:
		var mid: Vector3 = (v[f[0]] + v[f[1]] + v[f[2]] + v[f[3]]) * 0.25
		g.quad_o(v[f[0]], v[f[1]], v[f[2]], v[f[3]], mid - xf.origin, col)


# ---------------------------------------------------------------- what the men make of it

## A hole down to the ground is a new door. A window without its wall is no cover any more.
func _open_way(s: String) -> void:
	var ln := _len(s)
	var o := HouseRoom._out(s)
	var from := INF
	var best := Vector2.ZERO
	var a := -ln + 0.1
	while a < ln:
		var free := not _stands(s, a, 0.35) and not _stands(s, a, 0.8) and not _stands(s, a, 1.1)
		if free and from == INF:
			from = a
		if not free and from != INF:
			if a - from > best.y:
				best = Vector2((a + from) * 0.5, a - from)
			from = INF
		a += 0.1
	if best.y > 0.65 and not fallen:
		var m: Vector2 = o * _at(s) + _along(s) * best.x
		var out3 := structures.terrain.on_ground(to_global(Vector3(m.x + o.x * 1.1, 0, m.y + o.y * 1.1))) as Vector3
		var in3 := structures.terrain.on_ground(to_global(Vector3(m.x - o.x * 0.55, 0, m.y - o.y * 0.55))) as Vector3
		if _breaches.all(func(b): return b.distance_to(out3) > 1.0) and structures.grid.in_bounds(structures.grid.world_to_cell(out3)):
			_breaches.append(out3)
			house.doors.append([out3, in3])
	for cp in house.stations.duplicate():
		var q := to_local(cp.pos)
		if absf(Vector2(q.x, q.z).dot(o) - _at(s)) < 0.8 and not _stands(s, Vector2(q.x, q.z).dot(_along(s)), 0.45):
			_drop_cover(cp)


func _drop_cover(cp) -> void:
	house.stations.erase(cp)
	house.floor_spots.erase(cp)
	var cover = structures.battle.cover if structures.battle != null else null
	if cover != null:
		cover.points.erase(cp)
		if cover.indoors.has(cp.cell):
			cover.indoors[cp.cell].erase(cp)


## The roof lets go and lands in the room: the same roof, broken-backed.
func fall() -> void:
	if fallen:
		return
	fallen = true
	var roof := house.shell.duplicate() as MeshInstance3D
	var m := _mat.duplicate() as ShaderMaterial
	m.set_shader_parameter("part", 2)
	m.set_shader_parameter("cut_y", 1000.0)
	roof.material_override = m
	var pivot := Node3D.new()
	add_child(pivot)
	pivot.position.y = TOP
	pivot.add_child(roof)
	roof.global_transform = house.shell.global_transform
	_mat.set_shader_parameter("part", 1)
	_mat.set_shader_parameter("soot", maxf(house.soot, 0.12))
	for c in house.walls_body.get_children():  # ceiling and loft
		if not c.has_meta("stove"):
			c.queue_free()
	for s in _sides:
		_solid(s)
		if not s in _todo:
			_todo.append(s)
	for cp in house.stations + house.floor_spots:
		_drop_cover(cp)
	# Unblock collapsed house cells on NavGrid, update tank grid & rebuild CoverMap!
	if structures != null and structures.grid != null:
		var hc := Vector2(house.position.x, house.position.z)
		var rad := half.length() + 1.2
		for cell in structures.grid.box_cells(house.position, Vector3(rad * 2.0, 1.0, rad * 2.0)):
			var w: Vector3 = structures.grid.cell_to_world(cell)
			var q := (Vector2(w.x, w.z) - hc).rotated(-house.room_th)
			if absf(q.x) < half.x + 0.35 and absf(q.y) < half.y + 0.35:
				structures.grid.unblock_box(w, Vector3(0.1, 1.0, 0.1))
		structures.grid.rooms.erase(house)
		if structures.battle != null and structures.battle.has_method("refresh_vehicle_grid"):
			structures.battle.refresh_vehicle_grid(house.position, rad + 2.0)
		structures.queue_cover(house.position, rad + 3.0)
	for i in (plan.get("spires", []) as Array).size():
		_sink(i, m)
	var lean := Vector3(randf_range(-0.10, 0.10), 0.0, randf_range(-0.10, 0.10))
	var tw := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_property(pivot, "rotation", lean * 0.5, 0.35).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(pivot, "position:y", TOP - 0.18, 0.35).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(pivot, "position:y", 0.12, 0.55).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(pivot, "rotation", lean, 0.55)
	tw.parallel().tween_property(pivot, "scale", Vector3(0.84, 0.72, 0.84), 0.55).set_ease(Tween.EASE_IN)
	tw.tween_property(pivot, "scale", Vector3(0.86, 0.42, 0.86), 0.22).set_ease(Tween.EASE_OUT)
	tw.tween_callback(_landed)
	for f in house.fire_nodes:  # the fire goes down with the roof
		if is_instance_valid(f):
			var ft := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
			ft.tween_interval(0.35)
			ft.tween_property(f, "position:y", house.floor_y - house.position.y + 0.3, 0.55).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


## The belfry, or the dome, goes straight down into the ruin under its own weight and stays there, leaning.
func _sink(i: int, like: ShaderMaterial) -> void:
	var sp: Array = plan["spires"][i]
	var foot := Vector3(sp[0].x, sp[4], sp[0].y) * k  # it turns about the foot of its dome
	var pivot := Node3D.new()
	add_child(pivot)
	pivot.position = foot
	var mi := house.shell.duplicate() as MeshInstance3D
	var m := like.duplicate() as ShaderMaterial
	m.set_shader_parameter("only_spire", i)
	mi.material_override = m
	pivot.add_child(mi)
	mi.global_transform = house.shell.global_transform
	_spires.append(mi)
	# The dome and the last of the bell stage are left on top of the rubble.
	var rest := 1.25 if i == 0 else 0.75
	var lean := Vector3(randf_range(0.22, 0.40), randf_range(-0.3, 0.3), randf_range(0.15, 0.32) * (1.0 if randf() < 0.5 else -1.0))
	var t := 1.5 if i == 0 else 1.0
	var tw := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_property(pivot, "rotation", lean * 0.25, 0.5).set_ease(Tween.EASE_IN)
	tw.tween_property(pivot, "position:y", rest, t).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(pivot, "rotation", lean, t).set_ease(Tween.EASE_IN)
	var b = structures.battle
	if b == null or not b.ready_done or b.vfx == null:
		return
	for j in 4:  # it breaks up as it goes
		tw.parallel().tween_callback(func(): b.vfx.structure_debris(to_global(Vector3(foot.x, TOP * 0.8, foot.z) + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))), Vector3.ONE * 3.0, "brick", to_global(Vector3.ZERO))).set_delay(t * (0.2 + 0.22 * j))
	tw.tween_callback(func(): _rubble(Vector3(foot.x, 0, foot.z), sp[1] * k * 1.25, 1.0 if i == 0 else 0.6))


## A cone of bricks inside the ruin.
func _rubble(at: Vector3, r: float, high: float) -> void:
	var g := Geo.new()
	var base := Color(0.33, 0.245, 0.185, 0.0)
	var n := 16
	var ring: Array = []
	var mid: Array = []
	for i in n:
		var d := Vector3(cos(i * TAU / n), 0, sin(i * TAU / n))
		ring.append(at + d * r * randf_range(0.95, 1.1) + Vector3.UP * 0.03)
		mid.append(at + d * r * randf_range(0.45, 0.6) + Vector3.UP * high * randf_range(0.6, 0.8))
	for i in n:
		var j := (i + 1) % n
		g.quad_o(ring[i], ring[j], mid[j], mid[i], Vector3.UP, base.darkened(randf() * 0.2))
		g.tri_o(mid[i], mid[j], at + Vector3.UP * high, base, base, base, Vector3.UP)
	for i in int(130 * r):
		var a := randf() * TAU
		var q := sqrt(randf()) * r * 1.05
		var turn := Basis.from_euler(Vector3(randf_range(-0.7, 0.7), randf() * TAU, randf_range(-0.7, 0.7)))
		var size := Vector3(0.18, 0.055, 0.085) if randf() < 0.75 else Vector3(0.3, 0.2, 0.25) * randf_range(0.7, 1.5)
		var col := Color(0.52, 0.50, 0.45, 0.0) if randf() < 0.22 else Color(0.42, 0.20, 0.135, 0.5)
		_lump(g, Transform3D(turn, at + Vector3(cos(a) * q, high * (1.0 - q / (r * 1.05)) * 0.95 + 0.05, sin(a) * q)), size, col.darkened(randf() * 0.35), 0.85)
	var mi := MeshInstance3D.new()
	mi.mesh = g.to_mesh()
	mi.material_override = _back
	mi.visibility_range_end = 150.0
	add_child(mi)


func _landed() -> void:
	_frame()
	var b = structures.battle
	if b != null and b.ready_done and b.vfx != null:
		b.vfx.roof_collapse_burst(house.centre(), house.footprint)
		var under: Array = b.soldiers.filter(func(s): return is_instance_valid(s) and s.is_active() and house.contains(s.global_position))
		for i in 3:  # nobody stays under it; a man too shaken to hear the first call hears the next
			for s in under:
				if is_instance_valid(s) and s.is_active() and house.contains(s.global_position):
					s.hold_position = false
					s.order_move(b.grid._door(house, s.global_position)[0], true, false)
			await get_tree().create_timer(2.5, false, true).timeout
