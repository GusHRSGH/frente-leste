class_name HouseRoom
extends RefCounted
## Makes the inside of a village house usable. The house itself is one model; here its walls become
## solid boxes with real openings where the model has its door and windows, the room gets a firing
## place at every window and standing room on the floor, and NavGrid learns the way in through the door.
## While men are inside, the model is cut off at chest height so they can be seen (Structures._process).

## Read off the models, in their own metres. walls: half size (x, z). Openings are [side, middle, width];
## sides: "f" +z (the road), "b" -z, "r" +x, "l" -x; the middle is along x or z.
const PLAN := {
	"khata_01": {"walls": Vector2(3.55, 2.1), "stove": 0.3,
		"doors": [["f", -0.43, 0.85], ["r", 0.45, 0.85]],
		"windows": [["f", -2.23], ["f", 2.3], ["r", -1.13], ["b", 2.2], ["l", -0.83], ["l", 0.9]]},
	"khata_02": {"walls": Vector2(3.15, 1.85), "stove": 0.45,
		"doors": [["f", 0.48, 0.85]],
		"windows": [["f", -2.17], ["f", -1.08], ["r", 0.86], ["r", -1.0], ["b", 2.0], ["b", -1.05], ["l", -1.02], ["l", 0.75]]},
	"log_izba_a": {"walls": Vector2(2.1, 3.0), "stove": 0.95, "of": "log",
		"doors": [["f", 0.77, 0.9]],
		"windows": [["f", -0.95], ["r", 1.94], ["r", -1.9], ["b", -1.04], ["l", -1.87], ["l", 1.9]]},
	"log_izba_b": {"walls": Vector2(2.1, 3.0), "stove": -0.6, "of": "log",
		"doors": [["f", -0.77, 0.9]],
		"windows": [["f", 0.95], ["r", 1.6], ["r", -1.6], ["b", 1.04], ["l", -1.87], ["l", 0.6]]},
	"log_izba_c": {"walls": Vector2(2.1, 3.0), "stove": 0.95, "of": "log",
		"doors": [["f", 0.77, 0.9]],
		"windows": [["f", -0.95], ["r", 1.94], ["r", 0.0], ["r", -1.9], ["b", -1.04], ["l", -1.2], ["l", 1.5]]},
	"kolkhoz_barn": {"walls": Vector2(8.3, 4.3), "of": "log", "ridge": 5.6, "earth": true,
		"bulk": [[Vector2(-7.0, 0.0), Vector3(2.0, 1.9, 2.4), "hay"]],
		"doors": [["f", -2.075, 3.4], ["b", -2.075, 3.4]],
		"windows": [["f", -6.225], ["f", 2.075], ["f", 6.225], ["b", -6.225], ["b", 2.075], ["b", 6.225], ["r", -2.1], ["r", 2.1], ["l", -2.1], ["l", 2.1]]},
	# Bigger and of brick: walls to "top", openings to "head"; "spires" are what stands above the roof:
	# [middle, half width, foot, top, where the dome begins], the belfry first; "annex": the altar end, outside the room.
	"church_01": {"walls": Vector2(3.7, 6.4), "of": "brick", "top": 3.2, "head": 2.1, "ridge": 6.5,
		# Closed in the thirties, like most of them, and used by the kolkhoz as a store.
		"bulk": [[Vector2(0.0, -5.6), Vector3(5.8, 1.75, 1.15), "crates"], [Vector2(2.3, -3.2), Vector3(1.9, 1.3, 2.0), "hay"]],
		"spires": [[Vector2(0.0, 4.35), 2.42, 4.75, 14.6, 10.3], [Vector2(0.0, -2.1), 1.75, 5.6, 12.0, 7.9]],
		"annex": [Vector2(0.0, -7.05), Vector2(2.2, 0.68), 3.6],
		"doors": [["f", 0.0, 1.5], ["l", -1.5, 1.2]],
		"windows": [["f", -2.95], ["f", 2.95], ["r", -4.4], ["r", -1.5], ["r", 1.4], ["r", 4.5], ["l", -4.4], ["l", 1.4], ["l", 4.5]]},
}
# On the map, in metres, against men 1.26 m tall as the rules see them.
const SILL := 0.78
const HEAD := 1.4
const TOP := 1.9
const THICK := 0.2
const GAP := 0.58   # width of a window for bullets and eyes (matches actual model panes, zero side shoot-through!)
const CUT := 1.0    # where the model is cut off while men are inside

const PLANKS := "res://assets/textures/architecture/wood_planks_hq_albedo.jpg"

const CUT_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float cut_y = 0.0;
varying float wy;
void vertex() { wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y; }
void fragment() {
	if (wy > cut_y) { discard; }
	ALBEDO = texture(tex, UV).rgb * tint.rgb * (FRONT_FACING ? 1.0 : 0.45);
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
"""
static var _shader: Shader = null
static var _open_shaders := {}


## Outward direction of a side, and where a point on it lies, in the house's own axes.
static func _out(side: String) -> Vector2:
	return {"f": Vector2(0, 1), "b": Vector2(0, -1), "r": Vector2(1, 0), "l": Vector2(-1, 0)}[side]


static func open_up(structures, grid, terrain, entry: Dictionary) -> void:
	var key := str(entry.get("model_key", ""))
	if not PLAN.has(key):
		return
	var plan: Dictionary = PLAN[key]
	var k: float = entry["mul"] * WorldMetrics.BUILDING_VISUAL_SCALE
	var half: Vector2 = plan["walls"] * k
	var c: Vector2 = entry["c"]
	var th: float = entry["th"]
	var gy: float = terrain.height_at(c.x, c.y)
	(entry["body"] as Node).free()

	var b: Building = structures.new_building("house", Vector3(c.x, gy, c.y))
	b.has_interior = true
	b.room_half = half - Vector2.ONE * THICK * 0.5
	b.room_th = th
	var ext := Vector2(absf(cos(th)) * half.x + absf(sin(th)) * half.y, absf(sin(th)) * half.x + absf(cos(th)) * half.y)
	b.footprint = Rect2(c - ext, ext * 2.0)

	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("house", b)
	b.walls_body = body
	b.model_key = key
	b.model_k = k
	b.add_child(body)
	body.rotation.y = -th
	var inner := Node3D.new()  # what is seen of the walls while the house is open
	inner.rotation.y = -th
	inner.visible = false
	b.add_child(inner)
	b.inner = inner
	var log_house := str(plan.get("of", "clay")) == "log"
	b.roof = "plank" if log_house else "thatch"
	var h_scale := clampf(float(entry.get("mul", 1.0)) / 0.92, 0.62, 1.0) if str(entry.get("t", "")) == "modular_shed" else 1.0
	var top: float = float(plan.get("top", TOP)) * h_scale
	var head: float = float(plan.get("head", HEAD)) * h_scale
	var sill: float = SILL * h_scale
	var win_gap: float = GAP * clampf(k / 0.72, 0.72, 1.28)
	var wall_mat := _inside(str(plan.get("of", "clay")), half)

	for side in ["f", "b", "r", "l"]:
		var o := _out(side)
		var along := Vector2(absf(o.y), absf(o.x))
		var ln: float = half.x if absf(o.y) > 0.5 else half.y
		var at: float = half.y if absf(o.y) > 0.5 else half.x
		var gaps: Array = []
		for d in plan["doors"]:
			if d[0] == side:
				gaps.append([d[1] * k - d[2] * k * 0.5, d[1] * k + d[2] * k * 0.5, 0.0])
		for w in plan["windows"]:
			if w[0] == side:
				gaps.append([w[1] * k - win_gap * 0.5, w[1] * k + win_gap * 0.5, sill])
		gaps.sort_custom(func(p, q): return p[0] < q[0])
		var from := -ln
		for g in gaps + [[ln, ln, -1.0]]:
			if g[0] > from + 0.02:
				_wall(body, inner, wall_mat, o, along, at, from, g[0], -1.0, top)
			if g[2] > 0.0:
				_wall(body, inner, wall_mat, o, along, at, g[0], g[1], -1.0, g[2])
			if g[2] >= 0.0:
				_wall(body, null, wall_mat, o, along, at, g[0], g[1], head, top)
			from = g[1]
	# The ceiling and the loft under the roof (tight to wall perimeter: zero invisible overhang).
	var loft := maxf(0.45, (1.2 if not plan.has("ridge") else float(plan["ridge"]) * k - top - 0.4))
	var along_x := half.x > half.y or not plan.has("ridge")
	_box(body, null, null, Vector3(half.x * 2.06, 0.3, half.y * 2.06), Vector3(0, top + 0.15, 0))
	_box(body, null, null, Vector3(half.x * (1.7 if along_x else 1.0), loft, half.y * (1.1 if along_x else 1.7)), Vector3(0, top + 0.3 + loft * 0.5, 0))
	for sp in plan.get("spires", []):
		var tall: float = (sp[3] - sp[2]) * k
		_box(body, null, null, Vector3(sp[1] * 1.7 * k, tall * 0.8, sp[1] * 1.7 * k), Vector3(sp[0].x * k, sp[2] * k + tall * 0.4, sp[0].y * k))
	if plan.has("annex"):
		var an: Array = plan["annex"]
		_box(body, null, null, Vector3(an[1].x * 2.0 * k, an[2] * k + 1.0, an[1].y * 2.0 * k), Vector3(an[0].x * k, an[2] * k * 0.5 - 0.5, an[0].y * k))
	# The stove every one of these houses is built round.
	var filled: Array[Rect2] = []  # where nobody can stand
	if plan.has("stove"):
		var stove := Vector3(plan["stove"] * k, 0.45, -half.y + 0.55)
		_box(body, null, null, Vector3(0.8, 0.95, 0.8), stove)
		inner.add_child(_stove(stove))
		filled.append(Rect2(stove.x - 0.4, stove.z - 0.4, 0.8, 0.8))
		for n in [body, inner]:
			n.get_child(-1).set_meta("stove", true)
	for bk in plan.get("bulk", []):
		_bulk(body, inner, bk[0] * k, bk[1] * k, bk[2])
		filled.append(Rect2(bk[0] * k - Vector2(bk[1].x, bk[1].z) * k * 0.5, Vector2(bk[1].x, bk[1].z) * k))

	_floor(b, terrain, half, th, c, log_house, plan.has("earth"))

	var w2 := func(p: Vector2) -> Vector3:
		var q := c + p.rotated(th)
		return Vector3(q.x, terrain.height_at(q.x, q.y), q.y)
	for d in plan["doors"]:
		var o := _out(d[0])
		var p: Vector2 = o * half + Vector2(absf(o.y), absf(o.x)) * float(d[1]) * k
		var in_depth := clampf(minf(half.x, half.y) * 0.45, 0.55, 0.82)
		b.doors.append([w2.call(p + o * 1.1), w2.call(p - o * in_depth)])
		b.openings.append([c + (p + o * 1.0).rotated(th), 0.9])
	for w in plan["windows"]:
		var o := _out(w[0])
		var p: Vector2 = o * half + Vector2(absf(o.y), absf(o.x)) * float(w[1]) * k - o * 0.55
		var cp := CoverMap.CoverPoint.new()
		cp.pos = w2.call(p)
		cp.cell = grid.world_to_cell(cp.pos)
		cp.room = b
		for a in [-0.7, 0.0, 0.7]:
			var d := o.rotated(a + th)
			cp.dirs.append(Vector3(d.x, 0.0, d.y))
			cp.high.append(false)
		b.stations.append(cp)
		b.openings.append([Vector2(cp.pos.x, cp.pos.z) + o.rotated(th) * 1.3, 0.75])
	var nx := int((half.x - 0.5) / 0.55)
	var nz := int((half.y - 0.5) / 0.55)
	for ix in range(-nx, nx + 1):
		for iz in range(-nz, nz + 1):
			var p := Vector2(ix, iz) * 0.95
			if absf(p.x) > half.x - 0.5 or absf(p.y) > half.y - 0.5 or filled.any(func(r: Rect2): return r.grow(0.35).has_point(p)):
				continue
			var w: Vector3 = w2.call(p)
			if b.stations.any(func(s): return s.pos.distance_to(w) < 0.75) or b.doors.any(func(d): return d[1].distance_to(w) < 0.6):
				continue
			# In the middle of the room the walls cover him on every side, as long as he keeps down.
			var cp := CoverMap.CoverPoint.new()
			cp.pos = w
			cp.cell = grid.world_to_cell(w)
			cp.room = b
			for a in range(8):
				cp.dirs.append(Vector3.RIGHT.rotated(Vector3.UP, a * TAU / 8.0))
				cp.high.append(false)
			b.floor_spots.append(cp)
	grid.rooms.append(b)

	# The same model, cut open.
	var mi: MeshInstance3D = null
	for n in [entry["model"]] + (entry["model"] as Node).find_children("*", "MeshInstance3D", true, false):
		if n is MeshInstance3D:
			mi = n
			break
	b.shell = mi
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CUT_SHADER
	var own := mi.mesh.surface_get_material(0)
	var src := own as BaseMaterial3D
	b.cut_mat = ShaderMaterial.new()
	b.cut_mat.shader = _shader
	if own is ShaderMaterial:
		# The houses that share the props' material: the same shader with the cut added to it.
		b.cut_mat = own.duplicate()
		var kind: Shader = (own as ShaderMaterial).shader
		if not _open_shaders.has(kind):
			_open_shaders[kind] = Shader.new()
			_open_shaders[kind].code = kind.code.replace("void fragment() {", "uniform float cut_y = 0.0;\nvoid fragment() {\n	if ((MODEL_MATRIX * vec4(lpos, 1.0)).y > cut_y || (COLOR.a > 0.29 && COLOR.a < 0.42)) { discard; }  // and no glass: one looks out through the window")
		b.cut_mat.shader = _open_shaders[kind]
	elif src != null:
		b.cut_mat.set_shader_parameter("tex", src.albedo_texture)
		b.cut_mat.set_shader_parameter("tint", src.albedo_color)
	b.cut_mat.set_shader_parameter("cut_y", gy + CUT)


## The walls and the stove as they look from the room: limewash gone grey from the lamp and yellow by the stove,
## or bare logs; where the house is cut open one sees what the wall is made of.
const INSIDE := """
shader_type spatial;
render_mode cull_back;
uniform sampler2D lime : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D planks : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D raw : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float logs = 0.0;
uniform vec2 room = vec2(2.0);
uniform vec3 mouth = vec3(0.0, -9.0, 0.0);
varying vec3 at;
varying vec3 way;
instance uniform vec3 mid = vec3(0.0);
void vertex() { at = VERTEX + mid; way = NORMAL; }
void fragment() {
	vec2 u = abs(way.x) > 0.6 ? at.zy : (abs(way.y) > 0.6 ? at.xz : at.xy);
	float big = texture(grain, u * 0.21 + 0.13).r;
	float fine = texture(grain, u * 1.7).r;
	vec3 c;
	if (abs(way.y) > 0.6 && at.y > 0.6 && mouth.y < -1.0) {
		c = texture(raw, u * 0.7).rgb * 0.62;  // the cut
	} else if (logs > 0.5) {
		float beam = fract(at.y / 0.165);
		float round_ = sqrt(max(0.0, 1.0 - pow(beam * 2.0 - 1.0, 2.0)));
		c = texture(planks, vec2(u.x * 0.55, u.y * 0.9 + floor(at.y / 0.165) * 0.37)).rgb * vec3(0.80, 0.68, 0.54) * mix(0.28, 1.0, round_);
	} else {
		c = texture(lime, vec2(u.x * 0.42, -u.y * 0.62)).rgb * vec3(0.60, 0.565, 0.49);
		c = mix(c, c * vec3(0.62, 0.52, 0.38), smoothstep(0.50, 0.74, big) * 0.6);
		c = mix(c, vec3(0.20, 0.155, 0.105) * (0.7 + 0.6 * fine), (1.0 - smoothstep(0.05, 0.30, at.y + (fine - 0.5) * 0.24)) * 0.75);
	}
	c *= 0.86 + 0.28 * fine;
	// Dark in the corners and along the floor.
	vec2 gap = room - abs(at.xz);
	c *= mix(0.62, 1.0, smoothstep(0.0, 0.5, max(gap.x, gap.y))) * mix(0.6, 1.0, smoothstep(-0.02, 0.28, at.y));
	if (mouth.y > -1.0) {  // soot above the fire hole
		c = mix(c, vec3(0.030, 0.026, 0.023), smoothstep(0.34, 0.06, length((at - mouth) * vec3(1.15, 0.8, 0.7)) + (fine - 0.5) * 0.16) * 0.9);
	}
	ALBEDO = c;
	ROUGHNESS = 0.96;
	SPECULAR = 0.12;
}
"""
static var _inside_shader: Shader = null


static func _inside(of: String, half: Vector2) -> ShaderMaterial:
	if _inside_shader == null:
		_inside_shader = Shader.new()
		_inside_shader.code = INSIDE
	var m := ShaderMaterial.new()
	m.shader = _inside_shader
	const T := "res://assets/textures/houses/"
	m.set_shader_parameter("lime", load(T + "lime_col.webp"))
	m.set_shader_parameter("planks", load(T + "wood_col.webp"))
	m.set_shader_parameter("raw", load(T + {"clay": "clay_col.webp", "log": "wood_col.webp", "brick": "brick_col.webp"}[of]))
	var n := NoiseTexture2D.new()
	n.seamless = true
	n.width = 256
	n.height = 256
	n.generate_mipmaps = true
	n.noise = FastNoiseLite.new()
	n.noise.frequency = 0.02
	m.set_shader_parameter("grain", n)
	m.set_shader_parameter("logs", 1.0 if of == "log" else 0.0)
	m.set_shader_parameter("room", half)
	return m


## The big stove of a village house: whitewashed clay on a plinth, the fire hole with its arch and hearth plate,
## the sleeping ledge behind and the foot of the chimney. `at` is the middle of its place in the room.
static func _stove(at: Vector3) -> Node3D:
	var hold := Node3D.new()
	hold.position = Vector3(at.x, 0.0, at.z)
	var clay := _inside("clay", Vector2(9.0, 9.0))
	clay.set_shader_parameter("mouth", Vector3(0.0, 0.54, 0.40))
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.018, 0.015, 0.013)
	dark.roughness = 1.0
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.085, 0.080, 0.075)
	iron.roughness = 0.6
	iron.metallic = 0.4
	var wood := StandardMaterial3D.new()
	wood.albedo_texture = load("res://assets/textures/houses/wood_col.webp")
	wood.albedo_color = Color(0.62, 0.50, 0.38)
	wood.roughness = 0.95
	wood.uv1_triplanar = true
	# The front is pierced: two cheeks, the arch above, nothing between.
	for p in [[Vector3(0.80, 0.80, 0.46), Vector3(0.0, 0.38, -0.17), clay], [Vector3(0.80, 0.36, 0.34), Vector3(0.0, 0.16, 0.23), clay],
			[Vector3(0.22, 0.44, 0.34), Vector3(-0.29, 0.56, 0.23), clay], [Vector3(0.22, 0.44, 0.34), Vector3(0.29, 0.56, 0.23), clay],
			[Vector3(0.40, 0.14, 0.34), Vector3(0.0, 0.71, 0.23), clay], [Vector3(0.36, 0.34, 0.02), Vector3(0.0, 0.48, 0.075), dark],
			[Vector3(0.86, 0.045, 0.86), Vector3(0.0, 0.80, 0.0), clay], [Vector3(0.44, 0.022, 0.14), Vector3(0.0, 0.352, 0.44), iron],
			[Vector3(0.34, 0.20, 0.30), Vector3(0.18, 0.90, -0.20), clay], [Vector3(0.90, 0.10, 0.90), Vector3(0.0, 0.02, 0.0), clay],
			[Vector3(0.20, 0.10, 0.02), Vector3(0.0, 0.13, 0.402), dark]]:
		_box(null, hold, p[2], p[0], p[1])
	for sx: float in [-1.0, 1.0]:  # the shoulders of the arch
		_box(null, hold, clay, Vector3(0.14, 0.05, 0.33), Vector3(sx * 0.145, 0.635, 0.23))
		(hold.get_child(-1) as Node3D).rotation.z = -sx * 0.75
	for i in 3:  # firewood beside it
		var c := CylinderMesh.new()
		c.top_radius = 0.035
		c.bottom_radius = 0.04
		c.height = 0.42
		var log_ := MeshInstance3D.new()
		log_.mesh = c
		log_.material_override = wood
		log_.position = Vector3(-0.50 - 0.02 * i, 0.06 + 0.062 * i, 0.12 - 0.03 * i)
		log_.rotation = Vector3(PI * 0.5, 0.12 * i, 0.0)
		hold.add_child(log_)
	return hold


static func _wall(body: Node3D, inner: Node3D, mat: Material, o: Vector2, along: Vector2, at: float, a0: float, a1: float, y0: float, y1: float) -> void:
	var m := o * at + along * (a0 + a1) * 0.5
	var s := along * (a1 - a0) + o.abs() * THICK
	_box(body, null, mat, Vector3(s.x, y1 - y0, s.y), Vector3(m.x, (y0 + y1) * 0.5, m.y))
	body.get_child(-1).set_meta("wall", true)
	if inner != null:
		var top := minf(y1, CUT - 0.01)
		m -= o * 0.12  # behind the outer face of the model
		_box(null, inner, mat, Vector3(s.x, top - y0, s.y), Vector3(m.x, (y0 + top) * 0.5, m.y))


static func _box(body: Node3D, inner: Node3D, mat: Material, size: Vector3, pos: Vector3) -> void:
	if body != null:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		cs.position = pos
		body.add_child(cs)
	if inner != null:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.position = pos
		mi.material_override = mat
		if mat is ShaderMaterial:
			mi.set_instance_shader_parameter("mid", pos)  # the pattern runs on from box to box
		inner.add_child(mi)


## What fills a corner of the room: hay in the barn, the altar in the church.
static func _bulk(body: Node3D, inner: Node3D, at: Vector2, size: Vector3, kind: String) -> void:
	_box(body, null, null, size * Vector3(1.0, 0.8, 1.0), Vector3(at.x, size.y * 0.4, at.y))
	body.get_child(-1).set_meta("stove", true)
	var m := StandardMaterial3D.new()
	m.roughness = 0.97
	m.uv1_triplanar = true
	var mi := MeshInstance3D.new()
	if kind == "hay":
		var ball := SphereMesh.new()
		ball.radius = 0.5
		ball.height = 1.0
		ball.radial_segments = 18
		ball.rings = 10
		mi.mesh = ball
		mi.scale = Vector3(size.x * 1.25, size.y * 1.6, size.z * 1.25)
		m.albedo_texture = load("res://assets/textures/houses/straw_col.webp")
		m.albedo_color = Color(0.85, 0.78, 0.55)
		m.uv1_scale = Vector3.ONE * 1.6
	else:
		mi.free()
		var n := maxi(1, roundi(size.x / (size.y * 1.65)))
		for i in n:
			var pile: Node3D = load("res://assets/models/props/ww2/crate_stack.glb").instantiate()
			var s := size.x / n / 2.12
			pile.scale = Vector3(s, size.y / 1.25 * (1.0 - 0.22 * (i % 2)), size.z / 0.85)
			pile.position = Vector3(at.x + (i - (n - 1) * 0.5) * size.x / n, 0.0, at.y)
			pile.set_meta("stove", true)
			inner.add_child(pile)
		return
	mi.material_override = m
	mi.position += Vector3(at.x, 0.0, at.y)
	mi.set_meta("stove", true)
	inner.add_child(mi)


## The floor, laid over the ground as it is: boards or beaten earth.
static func _floor(b: Building, terrain, half: Vector2, th: float, c: Vector2, boards: bool, earth := false) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 6
	for ix in range(n):
		for iz in range(n):
			var q: Array = []
			for o in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				var u: Vector2 = (Vector2(ix, iz) + o) / n
				var p: Vector2 = c + ((u * 2.0 - Vector2.ONE) * half).rotated(th)
				q.append([Vector3(p.x, terrain.height_at(p.x, p.y) + 0.035, p.y) - b.position, u * half * 1.4])
			for i in [0, 1, 2, 0, 2, 3]:
				st.set_normal(Vector3.UP)
				st.set_uv(q[i][1])
				st.add_vertex(q[i][0])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.42, 0.33, 0.24) if boards else Color(0.45, 0.36, 0.27)
	m.roughness = 0.97
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if earth:
		m.albedo_texture = load("res://assets/textures/world/earth_floor_01.jpg")
		m.albedo_color = Color(1.25, 1.38, 1.45)
	elif ResourceLoader.exists(PLANKS):
		m.albedo_texture = load(PLANKS)
		m.albedo_color = Color(1.25, 1.12, 0.95) if boards else Color(1.5, 1.4, 1.25)
	mi.material_override = m
	b.add_child(mi)
