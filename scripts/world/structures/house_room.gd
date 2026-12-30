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
	"log_izba_a": {"walls": Vector2(2.1, 3.0), "stove": 0.95,
		"doors": [["f", 0.77, 1.1]],
		"windows": [["f", -1.02], ["r", 1.94], ["r", -1.9], ["b", -1.04], ["l", -1.87], ["l", 1.9]]},
	"log_izba_b": {"walls": Vector2(2.1, 3.0), "stove": 0.95,
		"doors": [["f", 0.77, 1.1]],
		"windows": [["f", -1.02], ["r", 1.94], ["r", -1.9], ["b", -1.04], ["l", -1.87], ["l", 1.9]]},
	"log_izba_c": {"walls": Vector2(2.1, 3.0), "stove": 0.95,
		"doors": [["f", 0.77, 1.1]],
		"windows": [["f", -1.02], ["r", 1.94], ["r", -1.9], ["b", -1.04], ["l", -1.87], ["l", 1.9]]},
}
# On the map, in metres, against men 1.26 m tall as the rules see them.
const SILL := 0.78
const HEAD := 1.4
const TOP := 1.9
const THICK := 0.2
const GAP := 0.85   # width of a window for bullets and eyes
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
	var log_house := key.begins_with("log")
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.33, 0.25, 0.17) if log_house else Color(0.62, 0.59, 0.52)
	wall_mat.roughness = 0.95
	if log_house and ResourceLoader.exists(PLANKS):
		wall_mat.albedo_texture = load(PLANKS)
		wall_mat.albedo_color = Color(1.5, 1.3, 1.08)
		wall_mat.uv1_triplanar = true
		wall_mat.uv1_scale = Vector3(0.8, 0.8, 0.8)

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
				gaps.append([w[1] * k - GAP * 0.5, w[1] * k + GAP * 0.5, SILL])
		gaps.sort_custom(func(p, q): return p[0] < q[0])
		var from := -ln
		for g in gaps + [[ln, ln, -1.0]]:
			if g[0] > from + 0.02:
				_wall(body, inner, wall_mat, o, along, at, from, g[0], -1.0, TOP)
			if g[2] > 0.0:
				_wall(body, inner, wall_mat, o, along, at, g[0], g[1], -1.0, g[2])
			if g[2] >= 0.0:
				_wall(body, null, wall_mat, o, along, at, g[0], g[1], HEAD, TOP)
			from = g[1]
	# The ceiling and the loft under the roof.
	for part in [[Vector3(half.x * 2.3, 0.3, half.y * 2.3), TOP + 0.15], [Vector3(half.x * 1.7, 1.2, half.y * 1.1), TOP + 0.9]]:
		_box(body, null, null, part[0], Vector3(0, part[1], 0))
	# The stove every one of these houses is built round.
	var stove := Vector3(plan["stove"] * k, 0.45, -half.y + 0.55)
	_box(body, inner, wall_mat, Vector3(0.8, 0.95, 0.8), stove)
	for n in [body, inner]:
		n.get_child(-1).set_meta("stove", true)

	_floor(b, terrain, half, th, c, log_house)

	var w2 := func(p: Vector2) -> Vector3:
		var q := c + p.rotated(th)
		return Vector3(q.x, terrain.height_at(q.x, q.y), q.y)
	for d in plan["doors"]:
		var o := _out(d[0])
		var p: Vector2 = o * half + Vector2(absf(o.y), absf(o.x)) * float(d[1]) * k
		b.doors.append([w2.call(p + o * 1.1), w2.call(p - o * 0.45)])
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
			if absf(p.x) > half.x - 0.5 or absf(p.y) > half.y - 0.5 or p.distance_to(Vector2(stove.x, stove.z)) < 0.8:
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
			_open_shaders[kind].code = kind.code.replace("void fragment() {", "uniform float cut_y = 0.0;\nvoid fragment() {\n	if ((MODEL_MATRIX * vec4(lpos, 1.0)).y > cut_y) { discard; }")
		b.cut_mat.shader = _open_shaders[kind]
	elif src != null:
		b.cut_mat.set_shader_parameter("tex", src.albedo_texture)
		b.cut_mat.set_shader_parameter("tint", src.albedo_color)
	b.cut_mat.set_shader_parameter("cut_y", gy + CUT)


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
		inner.add_child(mi)


## Floor boards, laid over the ground as it is.
static func _floor(b: Building, terrain, half: Vector2, th: float, c: Vector2, boards: bool) -> void:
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
	if ResourceLoader.exists(PLANKS):
		m.albedo_texture = load(PLANKS)
		m.albedo_color = Color(1.25, 1.12, 0.95) if boards else Color(1.5, 1.4, 1.25)
	mi.material_override = m
	b.add_child(mi)
