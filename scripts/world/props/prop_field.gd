class_name PropField
extends Node3D
## The solid dressing of the map: fences, sandbags, crates, carts, wrecks, haystacks.
## Drawn as MultiMeshes (one per kind and 96 m square), while each prop also registers
## boxes with Structures, so it gives cover, blocks the way, takes damage, burns and is
## flattened by tanks like any other piece of the map. A broken prop is hidden from its
## MultiMesh and leaves splinters or a heap.

const CHUNK := 96.0
const WW2 := "res://assets/models/props/ww2/"
const AI := "res://assets/models/props/world/"
const SC := WorldMetrics.BUILDING_VISUAL_SCALE

## f: file; s: scale; hp: kind of piece in Structures.HP ("" = nothing to hit, only drawn);
## nav: block, vault or none; soft: tanks drive over it; tall: least height of the box, so
## a man behind it counts as covered; fit: box size relative to the model (x, y, z);
## far: drawn up to this many metres; shade: casts a shadow; lay: leans with the ground.
const KINDS := {
	"ammo_su": {"f": WW2 + "ammo_crates_su.glb", "hp": "plank", "nav": "vault", "soft": true, "tall": 0.50, "far": 110.0},
	"ammo_de": {"f": WW2 + "ammo_crates_de.glb", "hp": "plank", "nav": "vault", "soft": true, "tall": 0.50, "far": 110.0},
	"ammo_open": {"f": WW2 + "ammo_open.glb", "hp": "", "far": 90.0, "lay": true},
	"crate": {"f": WW2 + "crate_single.glb", "hp": "plank", "nav": "vault", "soft": true, "tall": 0.50, "far": 120.0},
	"crate_stack": {"f": WW2 + "crate_stack.glb", "hp": "plank", "nav": "block", "soft": true, "tall": 0.96, "far": 150.0},
	"drums": {"f": WW2 + "drums.glb", "hp": "plank", "nav": "vault", "soft": true, "tall": 0.72, "far": 120.0},
	"jerrycans": {"f": WW2 + "jerrycans.glb", "hp": "", "far": 80.0},
	"hedgehog": {"f": WW2 + "hedgehog.glb", "s": 0.95, "hp": "hedgehog", "nav": "block", "tank": true, "fit": Vector3(0.6, 0.9, 0.6), "far": 190.0},
	"revetment": {"f": WW2 + "revetment.glb", "hp": "log", "nav": "vault", "soft": true, "tall": 0.80, "far": 130.0},
	"duckboard": {"f": WW2 + "duckboard.glb", "hp": "", "far": 80.0, "lay": true, "shade": false},
	"ladder": {"f": WW2 + "trench_ladder.glb", "hp": "", "far": 80.0},
	"firewood": {"f": WW2 + "firewood.glb", "hp": "logpile", "nav": "vault", "soft": true, "tall": 0.78, "fit": Vector3(0.72, 1.0, 0.8), "far": 130.0},
	"barrels": {"f": WW2 + "yard_barrels.glb", "hp": "plank", "nav": "block", "soft": true, "far": 90.0},
	"barrel": {"f": WW2 + "barrel_one.glb", "hp": "plank", "nav": "vault", "soft": true, "far": 90.0},
	"shed": {"f": WW2 + "shed.glb", "s": 0.76, "hp": "log", "nav": "block", "fit": Vector3(0.8, 0.8, 0.78), "far": 330.0},
	"shed_wattle": {"f": WW2 + "shed_wattle.glb", "s": 0.76, "hp": "log", "nav": "block", "fit": Vector3(0.8, 0.8, 0.78), "far": 330.0},
	"dung": {"f": WW2 + "dung.glb", "hp": "earth", "nav": "vault", "soft": true, "fit": Vector3(0.75, 0.4, 0.8), "far": 130.0},
	"yard_well": {"f": WW2 + "yard_well.glb", "hp": "log", "nav": "block", "soft": true, "fit": Vector3(0.6, 0.45, 0.85), "far": 170.0},
	"chopping_block": {"f": WW2 + "chopping_block.glb", "hp": "", "far": 80.0},
	"grindstone": {"f": WW2 + "grindstone.glb", "hp": "plank", "nav": "none", "soft": true, "far": 80.0},
	"notice_board": {"f": WW2 + "notice_board.glb", "hp": "plank", "nav": "block", "soft": true, "far": 130.0},
	"harrow": {"f": WW2 + "harrow.glb", "hp": "", "far": 100.0},
	"gate": {"f": WW2 + "gate.glb", "hp": "plank", "nav": "vault", "soft": true, "tall": 0.90, "fit": Vector3(0.96, 1.0, 0.28), "far": 180.0},
	"fence_picket": {"f": WW2 + "fence_picket.glb", "hp": "plank", "nav": "vault", "soft": true, "tall": 0.84, "fit": Vector3(1.0, 1.0, 0.26), "far": 200.0, "run": 3.0},
	"trough": {"f": WW2 + "trough.glb", "hp": "plank", "nav": "vault", "soft": true, "far": 100.0},
	"bench": {"f": WW2 + "bench.glb", "hp": "", "far": 80.0},
	"beehives": {"f": WW2 + "beehives.glb", "hp": "plank", "nav": "vault", "soft": true, "far": 120.0},
	"outhouse": {"f": WW2 + "outhouse.glb", "hp": "plank", "nav": "block", "soft": true, "far": 170.0},
	"cellar": {"f": WW2 + "cellar.glb", "hp": "earth", "nav": "block", "fit": Vector3(0.75, 0.9, 0.75), "far": 180.0},
	"crosses": {"f": WW2 + "crosses.glb", "hp": "", "far": 130.0},
	"pole": {"f": WW2 + "telegraph_pole.glb", "hp": "trunk", "nav": "none", "soft": true, "fit": Vector3(0.2, 1.0, 0.8), "far": 320.0},
	"pole_broken": {"f": WW2 + "telegraph_broken.glb", "hp": "", "far": 260.0},
	"rubble": {"f": WW2 + "brick_rubble.glb", "hp": "rubble", "nav": "vault", "soft": true, "tall": 0.62, "fit": Vector3(0.6, 0.6, 0.6), "far": 150.0},
	"burnt_beams": {"f": WW2 + "burnt_beams.glb", "hp": "", "far": 150.0},
	"fallen_log": {"f": WW2 + "fallen_log.glb", "hp": "deadwood", "nav": "vault", "soft": true, "tall": 0.56, "fit": Vector3(0.95, 0.85, 0.4), "far": 130.0, "lay": true},
	"burnt_house": {"f": WW2 + "burnt_house.glb", "hp": "rubble", "nav": "block", "mesh_body": true, "fit": Vector3(0.72, 1.0, 0.72), "far": 300.0},
	"tent": {"f": WW2 + "tent.glb", "hp": "", "far": 130.0},
	"stretcher": {"f": WW2 + "stretcher.glb", "s": 0.62, "hp": "", "far": 90.0, "lay": true},
	"grave_de": {"f": WW2 + "grave_de.glb", "s": 0.62, "hp": "", "far": 130.0, "lay": true},
	"grave_su": {"f": WW2 + "grave_su.glb", "s": 0.62, "hp": "", "far": 130.0, "lay": true},
	"refugee_cart": {"f": WW2 + "refugee_cart.glb", "hp": "plank", "nav": "block", "soft": true, "tall": 0.86, "fit": Vector3(0.62, 0.85, 0.85), "far": 200.0, "lay": true},
	"refugee_goods": {"f": WW2 + "refugee_goods.glb", "s": 0.62, "hp": "", "far": 110.0, "lay": true},
	"torn_trunk": {"f": WW2 + "torn_trunk.glb", "hp": "deadwood", "nav": "vault", "soft": true, "tall": 0.72, "fit": Vector3(0.8, 0.55, 0.4), "far": 220.0},
	"truck": {"f": WW2 + "truck_wreck.glb", "hp": "wreck", "nav": "block", "tank": true, "fit": Vector3(0.6, 0.85, 0.95), "far": 240.0, "lay": true},
	"wreck_t26": {"f": WW2 + "wreck_t26.glb", "s": 0.66, "hp": "wreck", "nav": "block", "tank": true, "fit": Vector3(0.55, 0.85, 0.62), "far": 260.0, "lay": true},
	"wreck_bt7": {"f": WW2 + "wreck_bt7.glb", "s": 0.66, "hp": "wreck", "nav": "block", "tank": true, "fit": Vector3(0.45, 0.82, 0.7), "far": 260.0, "lay": true},
	"wreck_pz38t": {"f": WW2 + "wreck_pz38t.glb", "s": 0.66, "hp": "wreck", "nav": "block", "tank": true, "fit": Vector3(0.55, 0.72, 0.6), "far": 260.0, "lay": true},
	"fence_plank": {"f": WW2 + "fence_plank_a.glb", "hp": "plank", "nav": "vault", "soft": true, "fit": Vector3(1.0, 1.0, 0.28), "far": 200.0, "run": 3.0},
	"fence_plank_b": {"f": WW2 + "fence_plank_b.glb", "hp": "plank", "nav": "vault", "soft": true, "tall": 0.86, "fit": Vector3(1.0, 1.0, 0.22), "far": 200.0, "run": 3.0},
	"fence_wattle": {"f": WW2 + "fence_wattle.glb", "hp": "wattle", "nav": "vault", "soft": true, "tall": 0.88, "fit": Vector3(1.0, 1.0, 0.28), "far": 190.0, "run": 3.0},
	"fence_pole": {"f": WW2 + "fence_pole.glb", "hp": "wattle", "nav": "vault", "soft": true, "tall": 0.84, "fit": Vector3(1.0, 1.0, 0.24), "far": 190.0, "run": 3.0},
	"stone_wall": {"f": WW2 + "stone_wall.glb", "hp": "stone", "nav": "vault", "soft": true, "tall": 0.80, "fit": Vector3(1.0, 1.0, 0.78), "far": 190.0, "run": 3.0},
	"wire": {"f": WW2 + "wire.glb", "hp": "wire", "nav": "vault", "soft": true, "nobody": true, "tall": 0.58, "far": 130.0, "run": 3.0},
	"sandbags": {"f": AI + "sandbags_a.glb", "s": 0.76, "hp": "sandbag", "nav": "vault", "soft": true, "tall": 0.76, "fit": Vector3(0.95, 0.96, 0.65), "far": 170.0, "run": 3.2},
	"sandbags_b": {"f": AI + "sandbags_b.glb", "s": 0.76, "hp": "sandbag", "nav": "vault", "soft": true, "tall": 0.76, "fit": Vector3(0.95, 0.96, 0.65), "far": 170.0, "run": 3.2},
	"cart": {"f": AI + "cart_a.glb", "hp": "plank", "nav": "block", "soft": true, "tall": 0.86, "fit": Vector3(0.7, 0.85, 0.8), "far": 170.0, "lay": true},
	"cart_b": {"f": AI + "cart_b.glb", "hp": "plank", "nav": "block", "soft": true, "tall": 0.86, "fit": Vector3(0.7, 0.85, 0.8), "far": 170.0, "lay": true},
	"haystack": {"f": AI + "haystack_a.glb", "s": 0.72, "hp": "straw", "nav": "block", "soft": true, "burn": true, "tall": 1.6, "fit": Vector3(0.75, 0.9, 0.75), "far": 280.0},
	"haystack_b": {"f": AI + "haystack_a.glb", "s": 0.85, "hp": "straw", "nav": "block", "soft": true, "burn": true, "tall": 1.6, "fit": Vector3(0.75, 0.9, 0.75), "far": 280.0},
	"logs": {"f": AI + "logs_a.glb", "hp": "logpile", "nav": "vault", "soft": true, "tall": 0.78, "far": 170.0, "lay": true},
	"bunker": {"f": AI + "bunker_a.glb", "s": 0.9, "hp": "earth", "nav": "block", "tank": true, "fit": Vector3(0.85, 0.85, 0.8), "far": 260.0},
	"ruin_wall": {"f": AI + "ruin_wall.glb", "s": 0.85, "hp": "brick", "nav": "block", "mesh_body": true, "fit": Vector3(0.85, 1.0, 0.55), "far": 260.0},
	"ruin_a": {"f": AI + "brick_ruin_a.glb", "s": 0.85, "hp": "rubble", "nav": "block", "mesh_body": true, "fit": Vector3(0.72, 1.0, 0.72), "far": 330.0},
	"ruin_b": {"f": AI + "brick_ruin_b.glb", "s": 0.85, "hp": "rubble", "nav": "block", "mesh_body": true, "fit": Vector3(0.72, 1.0, 0.72), "far": 330.0},
	"factory_ruin": {"f": AI + "factory_ruin.glb", "s": 0.9, "hp": "rubble", "nav": "block", "mesh_body": true, "fit": Vector3(0.75, 1.0, 0.75), "far": 400.0},
	"tractor": {"f": "res://assets/models/props/tractor.glb", "hp": "wreck", "nav": "block", "tank": true, "fit": Vector3(0.8, 0.8, 0.9), "far": 170.0},
	"well": {"f": "res://assets/models/props/well.glb", "s": 0.62, "hp": "well", "nav": "block", "fit": Vector3(0.5, 0.35, 0.6), "far": 230.0},
}

const TINT := {"plank": Color(0.3, 0.24, 0.17), "wattle": Color(0.28, 0.22, 0.15), "sandbag": Color(0.4, 0.35, 0.24),
	"stone": Color(0.4, 0.38, 0.35), "brick": Color(0.4, 0.22, 0.16), "straw": Color(0.45, 0.37, 0.18)}

var structures
var terrain
var grid
var count := {}
var snowed := false   # a winter map: snow lies on whatever faces up
var _queue := {}      # "chunk|kind" -> Array of props
var _buildings := {}  # chunk -> Building


func setup(mgr, ground, nav_grid) -> void:
	name = "PropField"
	structures = mgr
	terrain = ground
	grid = nav_grid


static var _snow: ShaderMaterial = null


## Snow on top of things: drawn over their own material wherever the surface looks at the sky.
static func snow_cover() -> ShaderMaterial:
	if _snow == null:
		var sh := Shader.new()
		sh.code = """
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_never;
varying vec3 at;
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float n(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1.0, 0.0)), f.x), mix(h(i + vec2(0.0, 1.0)), h(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float patchy = n(at.xz * 1.7) * 0.6 + n(at.xz * 6.5) * 0.4;
	ALBEDO = vec3(0.80, 0.84, 0.89) * (0.92 + 0.08 * patchy);
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	ALPHA = smoothstep(0.38, 0.72, up + (patchy - 0.5) * 0.55) * 0.94;
}
"""
		_snow = ShaderMaterial.new()
		_snow.shader = sh
	return _snow


## The same over everything below a node (the houses).
static func snow_over(node: Node) -> void:
	for g in node.find_children("*", "GeometryInstance3D", true, false):
		if g is MeshInstance3D or g is MultiMeshInstance3D:
			(g as GeometryInstance3D).material_overlay = snow_cover()


static func known(kind: String) -> bool:
	return KINDS.has(kind) and ResourceLoader.exists(KINDS[kind]["f"])


## Half the ground it takes (x, z), in metres.
static func half_size(kind: String) -> Vector2:
	var m := PropLib.mesh_from(KINDS[kind]["f"])
	if m == null:
		return Vector2.ONE
	var s := m.get_aabb().size * float(KINDS[kind].get("s", SC)) * 0.5
	return Vector2(s.x, s.z)


## One prop at p; ang: heading of its long side (x) on the map; its front is to the left of
## that, i.e. at +z when ang is 0.
func put(kind: String, p: Vector2, ang: float, size := 1.0) -> bool:
	if not known(kind):
		return false
	var k: Dictionary = KINDS[kind]
	var sc := float(k.get("s", SC)) * size
	var b := Basis(Vector3.UP, -ang)
	if k.get("lay", false):
		var n: Vector3 = terrain.normal_at(p.x, p.y)
		var axis := Vector3.UP.cross(n)
		if axis.length() > 0.01:
			b = Basis(axis.normalized(), Vector3.UP.angle_to(n)) * b
	var o := Vector3(p.x, terrain.height_at(p.x, p.y) - 0.03, p.y)
	_add(kind, Transform3D(b.scaled(Vector3.ONE * sc), o), ang, sc)
	return true


## One module of a fence, wall or sandbag line, from a to b, following the ground.
func span(kind: String, a: Vector2, b: Vector2) -> void:
	if not known(kind):
		return
	var k: Dictionary = KINDS[kind]
	var pa := Vector3(a.x, terrain.height_at(a.x, a.y), a.y)
	var pb := Vector3(b.x, terrain.height_at(b.x, b.y), b.y)
	var sc := float(k.get("s", SC))
	var d := pb - pa
	var flat := Vector2(d.x, d.z)
	var ang := flat.angle()
	# Uprights stay upright: the module is sheared along the slope, not tilted.
	var x := d / float(k["run"])
	var z := Vector3(-sin(ang), 0.0, cos(ang)) * sc
	_add(kind, Transform3D(Basis(x, Vector3(0, sc, 0), z), (pa + pb) * 0.5 - Vector3(0, 0.03, 0)), ang, sc)


func module_length(kind: String) -> float:
	return float(KINDS[kind]["run"]) * float(KINDS[kind].get("s", SC)) if known(kind) else 2.0


func _add(kind: String, xf: Transform3D, ang: float, sc: float) -> void:
	var k: Dictionary = KINDS[kind]
	var ch := Vector2i(floori(xf.origin.x / CHUNK), floori(xf.origin.z / CHUNK))
	var key := [ch, kind]
	if not _queue.has(key):
		_queue[key] = []
	var prop := {"kind": kind, "xf": xf, "mm": null, "i": (_queue[key] as Array).size(), "alive": true, "b": null, "pieces": []}
	_queue[key].append(prop)
	count[kind] = int(count.get(kind, 0)) + 1
	var hp := str(k["hp"])
	if hp == "":
		return
	var b: Building
	if k.get("burn", false):
		b = structures.new_building("haystack", xf.origin)  # fire takes the whole Building, so one each
	else:
		if not _buildings.has(ch):
			var c := (Vector2(ch) + Vector2(0.5, 0.5)) * CHUNK
			_buildings[ch] = structures.new_building("props", Vector3(c.x, terrain.height_at(c.x, c.y), c.y))
		b = _buildings[ch]
	prop["b"] = b
	var bb := PropLib.mesh_from(k["f"]).get_aabb()
	var fit: Vector3 = k.get("fit", Vector3.ONE)
	var ex: float = maxf(0.12, bb.size.x * fit.x * xf.basis.x.length())
	var ez: float = maxf(0.12, bb.size.z * fit.z * sc)
	# Use true above-ground visual top (bb.end.y) so buried posts (min.y < 0) never create invisible air walls!
	var vis_top: float = bb.end.y if bb.end.y > 0.05 else bb.size.y
	var vis_h: float = maxf(0.15, vis_top * fit.y * sc - 0.03)
	var ey := maxf(vis_h, float(k.get("tall", 0.0)))
	var solid: bool = not k.get("nobody", false) and str(k["nav"]) != "none"
	if k.get("mesh_body", false):
		solid = false
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		var tri := ConcavePolygonShape3D.new()
		var faces := PropLib.mesh_from(k["f"]).get_faces()
		for i in range(faces.size()):
			faces[i] = xf * faces[i]
		tri.backface_collision = true
		tri.set_faces(faces)
		cs.shape = tri
		body.add_child(cs)
		add_child(body)
		prop["body"] = body
	# Transform mesh AABB center offset into world space so asymmetric GLBs align 1:1 with their colliders!
	var bb_c := bb.get_center()
	var world_c := xf * Vector3(bb_c.x, 0.0, bb_c.z)
	var c := Vector3(world_c.x, terrain.height_at(world_c.x, world_c.z) + ey * 0.5, world_c.z)
	# Single accurately oriented PieceBody (zero AABB corner bloat, zero diagonal HP weakness!).
	var idx := b.add_piece(c, Vector3(ex, ey, ez), hp, {
		"nav": str(k["nav"]), "soft": bool(k.get("soft", false)), "tank_block": bool(k.get("tank", false)),
		"burn": bool(k.get("burn", false)), "body": solid, "col": TINT.get(hp, Color(0.25, 0.2, 0.15)),
		"hp": structures.hp_for(hp), "yaw": -ang,
	})
	b.pieces[idx]["prop"] = prop
	b.pieces[idx]["owner"] = self
	prop["pieces"].append(idx)


## Everything has been placed: draw it.
func finish() -> void:
	for key in _queue:
		Loading.beat()
		var k: Dictionary = KINDS[key[1]]
		var list: Array = _queue[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = PropLib.mesh_from(k["f"])
		mm.instance_count = list.size()
		for i in range(list.size()):
			mm.set_instance_transform(i, list[i]["xf"])
			list[i]["mm"] = mm
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.visibility_range_end = float(k["far"]) + CHUNK * 0.7
		if not k.get("shade", true):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if snowed:
			mi.material_overlay = snow_cover()
		add_child(mi)
	_queue.clear()


## A piece of this prop is gone: the whole prop goes with it.
func on_gone(prop: Dictionary, from: Vector3, crushed: bool) -> void:
	if not prop["alive"]:
		return
	prop["alive"] = false
	if prop.has("body"):
		(prop["body"] as StaticBody3D).queue_free()
	if prop["mm"] != null:
		var o: Vector3 = (prop["xf"] as Transform3D).origin
		(prop["mm"] as MultiMesh).set_instance_transform(prop["i"], Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), o - Vector3(0, 2, 0)))
	for i in prop["pieces"]:
		structures.destroy_piece(prop["b"], i, from, crushed)
