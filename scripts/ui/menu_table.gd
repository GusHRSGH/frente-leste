class_name MenuTable
extends Node3D
## The map table of the command post. The papers on it are the main menu: an order to fight, forms,
## photographs, a telegram with the news. A paper lifts under the mouse (or the arrow keys) and a
## click or ENTER takes it. Each is a sheet with its text printed into a texture once.

signal chosen(id: String)
signal hovered(id: String)

const AT := Vector3(0.40, 0.0, 0.62)  # x and z of the table; y comes from TOP
const SIZE := Vector2(2.02, 1.24)
const TOP := 0.0  # height of the table's face: the men stand on the floor below
const EYE := Vector3(0.36, 1.16, 2.06)
const LOOK := Vector3(0.38, 0.319, 0.24)  # over the table one sees the whole column go by
const FOV := 58.0
const PX := 1500.0  # texture pixels per metre of paper

## id, middle on the table (x right, y towards the camera), size, turn (degrees), kind of paper
const PAPERS := [
	["news", Vector2(0.72, -0.36), Vector2(0.44, 0.27), -5.0, "telegram"],
	["wiki", Vector2(-0.80, -0.40), Vector2(0.27, 0.085), 3.0, "card"],
	["credits", Vector2(-0.79, -0.295), Vector2(0.27, 0.085), -2.0, "card"],
	["dev", Vector2(-0.81, -0.19), Vector2(0.27, 0.085), 1.5, "card"],
	["quit", Vector2(0.85, 0.42), Vector2(0.23, 0.11), -4.0, "card"],
	["options", Vector2(0.83, 0.22), Vector2(0.27, 0.15), 5.0, "card"],
	["watch", Vector2(0.50, 0.36), Vector2(0.38, 0.33), 4.0, "photo_run"],
	["sandbox", Vector2(0.10, 0.40), Vector2(0.38, 0.33), -3.0, "photo_kneel"],
	["custom", Vector2(-0.31, 0.37), Vector2(0.36, 0.30), 2.5, "card"],
	["play", Vector2(-0.74, 0.31), Vector2(0.46, 0.38), -3.5, "sheet"],
]

var wood: Material
var metal: Material
var olive: Material
var floor_y := -0.75
var active := false  # listens to the mouse
var _items := {}
var _over := ""
var _hand := Vector2.ZERO  # where on the paper under the mouse, -1..1 from its middle
var taken := ""  # the paper whose page is open: it stays in the hand
var _keys := false  # the last choice was made with the keyboard: the mouse waits until it moves
var _stamp: MeshInstance3D
var _into: Node3D = self  # what _box and _cyl add to
var _things := {}  # the loose things on the table, by name
var _sector: MeshInstance3D


func _ready() -> void:
	position = Vector3(AT.x, TOP, AT.z)
	_build_table()
	_build_things()


func _box(size: Vector3, at: Vector3, mat: Material, turn := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = at
	mi.rotation.y = turn
	_into.add_child(mi)
	return mi


func _cyl(r0: float, r1: float, h: float, at: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r0
	cm.bottom_radius = r1
	cm.height = h
	cm.radial_segments = 16
	mi.mesh = cm
	mi.material_override = mat
	mi.position = at
	mi.rotation = rot
	_into.add_child(mi)
	return mi


func _plain(c: Color, rough := 0.8, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metallic
	return m


func _build_table() -> void:
	var n := 7
	var d := SIZE.y / n
	for i in range(n):
		_box(Vector3(SIZE.x + sin(i * 7.3) * 0.02, 0.045, d - 0.006), Vector3(sin(i * 3.1) * 0.008, -0.0235, -SIZE.y * 0.5 + (i + 0.5) * d), wood)
	var leg := -floor_y - 0.045
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(Vector3(0.09, leg, 0.09), Vector3(sx * (SIZE.x * 0.5 - 0.12), -0.045 - leg * 0.5, sz * (SIZE.y * 0.5 - 0.10)), wood)
		_box(Vector3(0.06, 0.10, SIZE.y - 0.2), Vector3(sx * (SIZE.x * 0.5 - 0.12), -0.12, 0.0), wood)
	for sz in [-1.0, 1.0]:
		_box(Vector3(SIZE.x - 0.24, 0.10, 0.05), Vector3(0.0, -0.12, sz * (SIZE.y * 0.5 - 0.10)), wood)
	# The sector map covers most of it.
	var m := _paper_mesh(Vector2(1.84, 1.15), 0.002)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _paper_material(load("res://assets/ui/menu/map_sector.jpg"))
	mi.position = Vector3(0.0, 0.002, 0.0)
	add_child(mi)
	_sector = mi


## The loose things: where they stand (x right, z towards the camera), turned how far, and where they
## stand while the grand campaign lies on the table (none = put away).
const THINGS := {
	"field_radio": [Vector3(0.24, 0.0, -0.48), 0.10, Vector3(0.99, 0.0, -0.47)],
	"headphones": [Vector3(0.205, 0.236, -0.47), 0.35, Vector3(0.96, 0.236, -0.47)],
	"telephone": [Vector3(0.52, 0.0, -0.545), -0.18, null],
	"mug": [Vector3(0.93, 0.0, -0.10), 0.7, Vector3(-0.93, 0.0, 0.05)],
	"ash_tin": [Vector3(-0.92, 0.0, 0.03), 0.0, null],
	"field_glasses": [Vector3(0.30, 0.0, 0.02), 0.65, Vector3(-0.92, 0.0, 0.34)],
	"map_case": [Vector3(-0.50, 0.0, -0.02), 0.45, null],
}
const DIAL := Vector3(-0.052, 0.118, 0.119)  # the lit scale, in the set's own axes


static func post(id: String) -> Mesh:
	var m := PropLib.mesh_from("res://assets/models/props/post/%s.glb" % id)
	if m != null:
		for s in range(m.get_surface_count()):
			m.surface_set_material(s, material())
	return m


static var _mat: ShaderMaterial = null


## The props' own material, less rusty and with a sheen on paint and metal: here one sees them close.
static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = PropLib.material().duplicate()
		_mat.set_shader_parameter("near", 1.0)
	return _mat


func _thing(id: String) -> void:
	_into = Node3D.new()
	add_child(_into)
	_things[id] = _into


## Clears the table for the grand campaign: the papers go, the loose things move to its edges.
func set_campaign(on: bool) -> void:
	_sector.visible = not on
	for id in _items:
		_items[id]["mi"].visible = not on
	for id in _things:
		var where = THINGS[id][2] if THINGS.has(id) and on else (THINGS[id][0] if THINGS.has(id) else null)
		_things[id].visible = where != null or not on
		if where != null:
			_things[id].position = where


func _build_things() -> void:
	for id in THINGS:
		_thing(id)
		_into.position = THINGS[id][0]
		_into.rotation.y = THINGS[id][1]
		var mi := MeshInstance3D.new()
		mi.mesh = post(id)
		_into.add_child(mi)
	(_things["headphones"] as Node3D).rotation.x = -PI * 0.5 + 0.2
	_into = _things["field_radio"]
	_cyl(0.0012, 0.003, 1.15, Vector3(0.15, 0.80, -0.06), metal, Vector3(0.0, 0.0, -0.05))
	var dial := StandardMaterial3D.new()  # the scale glows from behind
	dial.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dial.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dial.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	dial.albedo_color = Color(0.20, 0.10, 0.03, 1.0)
	_cyl(0.054, 0.054, 0.0004, DIAL, dial, Vector3(PI * 0.5, 0.0, 0.0))
	var shine := OmniLight3D.new()
	shine.light_color = Color(1.0, 0.62, 0.26)
	shine.light_energy = 0.10
	shine.omni_range = 0.55
	shine.position = DIAL + Vector3(0.0, 0.0, 0.09)
	_into.add_child(shine)
	_thing("pencils")  # one side's colour each
	for p in [[Vector3(0.02, 0.0045, 0.02), 0.7, Color(0.42, 0.05, 0.04)], [Vector3(0.07, 0.0045, 0.06), 0.45, Color(0.05, 0.10, 0.28)]]:
		var dir := Vector3(cos(p[1]), 0.0, -sin(p[1]))
		var rot := Basis(Quaternion(Vector3.UP, dir)).get_euler()
		_cyl(0.0038, 0.0038, 0.15, p[0], _plain(p[2], 0.35), rot)
		_cyl(0.0008, 0.0038, 0.016, p[0] + dir * 0.083, _plain(Color(0.60, 0.44, 0.28)), rot)
	_thing("rounds")
	var brass := _plain(Color(0.50, 0.36, 0.15), 0.32, 0.9)
	for c in [Vector3(-0.90, 0.007, -0.545), Vector3(0.90, 0.007, -0.545), Vector3(-0.955, 0.007, 0.20), Vector3(0.955, 0.007, 0.05)]:
		var turn: float = c.x * 2.0
		_cyl(0.0062, 0.0062, 0.056, c, brass, Vector3(PI * 0.5, turn, 0.0))
		_cyl(0.0015, 0.0042, 0.026, c + Vector3(sin(turn), 0.0, cos(turn)) * 0.041, _plain(Color(0.40, 0.24, 0.15), 0.4, 0.8), Vector3(PI * 0.5, turn, 0.0))
	_into = self


# ---------------------------------------------------------------- papers

## A sheet that does not lie quite flat: its corners lift a little.
func _paper_mesh(size: Vector2, lift: float, way := 1.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 12
	for iy in range(n + 1):
		for ix in range(n + 1):
			var u := float(ix) / n
			var v := float(iy) / n
			var a := absf(u * 2.0 - 1.0)
			var b := absf(v * 2.0 - 1.0)
			var y := lift * (pow(a, 4.0) * 0.5 + pow(b, 4.0) * 0.3 + 2.4 * pow(clampf(((u if way > 0.0 else 1.0 - u) + v - 1.45) / 0.55, 0.0, 1.0), 2.0))
			st.set_uv(Vector2(u, v))
			st.add_vertex(Vector3((u - 0.5) * size.x, y, (v - 0.5) * size.y))
	for iy in range(n):
		for ix in range(n):
			var i := iy * (n + 1) + ix
			for k in [i, i + 1, i + n + 2, i, i + n + 2, i + n + 1]:
				st.add_index(k)
	st.generate_normals()
	return st.commit()


func _paper_material(tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.albedo_color = Color(0.74, 0.72, 0.68)
	m.roughness = 0.95
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.emission_enabled = true  # never too dark to read
	m.emission_texture = tex
	m.emission_energy_multiplier = 0.06
	return m


## Lays the papers out. content: id -> Control filled in at PX pixels per metre.
func lay(content: Dictionary) -> void:
	for id in _items:
		_items[id]["mi"].queue_free()
	_items.clear()
	var level := 0
	for p in PAPERS:
		if not content.has(p[0]):
			continue
		level += 1
		var size: Vector2 = p[2]
		var mi := MeshInstance3D.new()
		mi.mesh = _paper_mesh(size, 0.007, 1.0 if level % 2 else -1.0)
		var base := Vector3(p[1].x, 0.004 + level * 0.0012, p[1].y)
		mi.position = base
		mi.rotation.y = deg_to_rad(p[3])
		add_child(mi)
		_items[p[0]] = {"mi": mi, "base": base, "yaw": deg_to_rad(p[3]), "size": size, "up": 0.0, "vel": 0.0, "tilt": Vector2.ZERO, "aside": Vector2.ZERO}
		_print(mi, content[p[0]], p[4], size)


## Prints a Control onto the paper's texture.
func _print(mi: MeshInstance3D, what: Control, kind: String, size: Vector2) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(size * PX)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.disable_3d = true
	vp.transparent_bg = false
	add_child(vp)
	var bg := TextureRect.new()
	bg.texture = load("res://assets/ui/menu/%s.jpg" % ("sheet" if kind.begins_with("photo") else kind))
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.size = vp.size
	bg.modulate = Color(1.05, 1.04, 1.02) if kind.begins_with("photo") else Color.WHITE
	vp.add_child(bg)
	what.size = vp.size
	vp.add_child(what)
	if DisplayServer.get_name() == "headless":
		return
	mi.material_override = _paper_material(bg.texture)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not is_instance_valid(mi) or not is_instance_valid(vp):
		return
	var im := vp.get_texture().get_image()
	vp.queue_free()
	if im == null or im.is_empty():
		return
	im.generate_mipmaps()
	mi.material_override = _paper_material(ImageTexture.create_from_image(im))


# ---------------------------------------------------------------- choosing

func _process(delta: float) -> void:
	for id in _items:
		var it: Dictionary = _items[id]
		# A light spring: it comes up quickly, a little too far, and settles.
		var held: bool = active and id == _over
		var to := 1.0 if held or id == taken else 0.0
		var left := minf(delta, 0.05)
		while left > 0.0:
			var dt := minf(left, 0.008)
			left -= dt
			it["vel"] += ((to - it["up"]) * (190.0 if held else 120.0) - it["vel"] * (17.0 if held else 20.0)) * dt
			it["up"] += it["vel"] * dt
		var u: float = maxf(it["up"], 0.0)
		var soft := 1.0 - exp(-delta * 11.0)
		it["tilt"] = (it["tilt"] as Vector2).lerp(_hand if held else Vector2.ZERO, soft)
		# The neighbours make room.
		var away := Vector2.ZERO
		if active and _over != "" and not held and _items.has(_over):
			var d := Vector2(it["base"].x, it["base"].z) - Vector2(_items[_over]["base"].x, _items[_over]["base"].z)
			away = d.normalized() * 0.012 * clampf(1.0 - (d.length() - 0.15) / 0.40, 0.0, 1.0)
		it["aside"] = (it["aside"] as Vector2).lerp(away, soft)
		var mi: MeshInstance3D = it["mi"]
		mi.position = it["base"] + Vector3(0.0, 0.055, 0.030) * u + Vector3(it["aside"].x, 0.0, it["aside"].y)
		mi.rotation = Vector3(0.16 * u + it["tilt"].y * 0.09, lerpf(it["yaw"], 0.0, u * 0.7), -it["tilt"].x * 0.09)
		mi.scale = Vector3.ONE * (1.0 + 0.05 * u)
		if mi.material_override != null:
			(mi.material_override as StandardMaterial3D).emission_energy_multiplier = 0.06 + 0.16 * u


## Which paper lies under this point of the screen ("" = none).
func at(screen: Vector2) -> String:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return ""
	var hit = Plane(Vector3.UP, TOP + 0.01).intersects_ray(cam.project_ray_origin(screen), cam.project_ray_normal(screen))
	if hit == null:
		return ""
	var ids := _items.keys()
	ids.reverse()  # the last one laid is on top
	for id in ids:
		var it: Dictionary = _items[id]
		var q: Vector3 = (hit - position - it["base"]).rotated(Vector3.UP, -float(it["yaw"]))
		if absf(q.x) < it["size"].x * 0.5 and absf(q.z) < it["size"].y * 0.5:
			_hand = Vector2(q.x / it["size"].x, q.z / it["size"].y) * 2.0
			return id
	return ""


func point_at(id: String) -> void:
	if id == _over:
		return
	_over = id
	hovered.emit(id)


func pointed() -> String:
	return _over


## Where a paper is on the screen.
func on_screen(id: String) -> Vector2:
	return get_viewport().get_camera_3d().unproject_position(position + _items[id]["base"])


func _unhandled_input(ev: InputEvent) -> void:
	if not active:
		return
	if ev is InputEventMouseMotion:
		point_at(at(ev.position))
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if _over != "" else Input.CURSOR_ARROW)
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		point_at(at(ev.position))
		if _over != "":
			chosen.emit(_over)
	elif ev is InputEventKey and ev.pressed and not ev.echo:
		match ev.keycode:
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				if _over != "":
					chosen.emit(_over)
					get_viewport().set_input_as_handled()
			KEY_LEFT:
				_step(Vector2.LEFT)
			KEY_RIGHT:
				_step(Vector2.RIGHT)
			KEY_UP:
				_step(Vector2.UP)
			KEY_DOWN:
				_step(Vector2.DOWN)


## The nearest paper in that direction.
func _step(dir: Vector2) -> void:
	if not _items.has(_over):
		point_at("play")
		return
	var from := Vector2(_items[_over]["base"].x, _items[_over]["base"].z)
	var best := ""
	var cost := INF
	for id in _items:
		if id == _over:
			continue
		var d := Vector2(_items[id]["base"].x, _items[id]["base"].z) - from
		var along := d.dot(dir)
		if along < 0.03:
			continue
		var c := along + absf(d.dot(dir.orthogonal())) * 2.0
		if c < cost:
			cost = c
			best = id
	if best != "":
		point_at(best)
	get_viewport().set_input_as_handled()


## The red stamp on a paper that was signed.
func stamp(id: String, text: String) -> void:
	var it: Dictionary = _items[id]
	_stamp = MeshInstance3D.new()
	var tm := Label3D.new()
	tm.text = text
	tm.font = UiKit.stencil()
	tm.font_size = 96
	tm.pixel_size = 0.00052
	tm.modulate = Color(0.66, 0.08, 0.06, 0.92)
	tm.outline_size = 0
	tm.shaded = false
	tm.rotation = Vector3(-PI * 0.5, 0.22, 0.0)
	tm.position = Vector3(0.05, 0.012, 0.125)
	_stamp.add_child(tm)
	it["mi"].add_child(_stamp)
	_stamp.scale = Vector3.ONE * 2.0
	create_tween().tween_property(_stamp, "scale", Vector3.ONE, 0.09)
