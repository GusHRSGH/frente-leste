class_name MenuTable
extends Node3D
## The map table of the command post, where the officers argue over the sector map.

const AT := Vector3(0.40, 0.0, 0.62)  # x and z of the table; y comes from TOP
const SIZE := Vector2(2.02, 1.24)
const TOP := 0.0  # height of the table's face: the men stand on the floor below

var wood: Material
var metal: Material
var olive: Material
var floor_y := -0.75
var _into: Node3D = self  # what _box and _cyl add to
var _things := {}  # the loose things on the table, by name
var dial: OmniLight3D  # behind the scale of the field set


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


## The loose things: where they stand (x right, z towards the camera), turned how far.
const THINGS := {
	"field_radio": [Vector3(0.24, 0.0, -0.48), 0.10],
	"headphones": [Vector3(0.205, 0.236, -0.47), 0.35],
	"telephone": [Vector3(0.52, 0.0, -0.545), -0.18],
	"mug": [Vector3(0.93, 0.0, -0.10), 0.7],
	"ash_tin": [Vector3(-0.92, 0.0, 0.03), 0.0],
	"field_glasses": [Vector3(0.30, 0.0, 0.02), 0.65],
	"map_case": [Vector3(-0.50, 0.0, -0.02), 0.45],
}
const DIAL := Vector3(-0.052, 0.118, 0.119)  # the lit scale, in the set's own axes


## The whip aerial and the glowing scale of a field set; gives the light behind the scale.
static func light_radio(set_: Node3D, steel: Material) -> OmniLight3D:
	var whip := MeshInstance3D.new()
	var wm := CylinderMesh.new()
	wm.top_radius = 0.0012
	wm.bottom_radius = 0.003
	wm.height = 1.15
	whip.mesh = wm
	whip.material_override = steel
	whip.position = Vector3(0.15, 0.80, -0.06)
	whip.rotation.z = -0.05
	set_.add_child(whip)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.albedo_color = Color(0.20, 0.10, 0.03, 1.0)
	var face := MeshInstance3D.new()
	var fm := CylinderMesh.new()
	fm.top_radius = 0.054
	fm.bottom_radius = 0.054
	fm.height = 0.0004
	face.mesh = fm
	face.material_override = glow
	face.position = DIAL
	face.rotation.x = PI * 0.5
	set_.add_child(face)
	var shine := OmniLight3D.new()
	shine.light_color = Color(1.0, 0.62, 0.26)
	shine.light_energy = 0.10
	shine.omni_range = 0.55
	shine.position = DIAL + Vector3(0.0, 0.0, 0.09)
	set_.add_child(shine)
	return shine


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


func _build_things() -> void:
	for id in THINGS:
		_thing(id)
		_into.position = THINGS[id][0]
		_into.rotation.y = THINGS[id][1]
		var mi := MeshInstance3D.new()
		mi.mesh = post(id)
		_into.add_child(mi)
	(_things["headphones"] as Node3D).rotation.x = -PI * 0.5 + 0.2
	dial = light_radio(_things["field_radio"], metal)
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


## A map that does not lie quite flat: its corners lift a little.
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
	m.emission_enabled = true
	m.emission_texture = tex
	m.emission_energy_multiplier = 0.06
	return m
