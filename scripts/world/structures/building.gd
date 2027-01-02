class_name Building
extends Node3D
## One building, fence run or field work, made of pieces that can be destroyed one by one.
## Each piece has hit points, a collision box (bullets, sight, cover) and a footprint on
## the walkability grid. What is drawn is a list of drawing operations, each tied to a
## piece: when a piece goes, its drawing goes with it and rubble takes its place.
## Three meshes: the detailed one up close, a plain one far away, and the roof (hidden
## when the camera comes close, so the player can see inside).

const MASK_WORLD := 1
const DETAIL_RANGE := 95.0

var structures  # the Structures manager
var kind := ""
var label := ""
## Inside of the building (world xz), for garrison orders and the roof.
var footprint := Rect2()
var floor_y := 0.0
var has_interior := false
var pieces: Array = []
var ops: Array = []
var plants: Array = []  # [node, piece]: trees drawn by OrganicTrees, gone when their trunk is
var roof := ""  # "thatch", "plank", "iron", "" (none)
var roof_gone := false
var burning := false
var burn_left := 0.0
var burnt := false
var walls_total := 0
var walls_lost := 0
var dirty := true
var soot := 0.0
var fire_nodes: Array = []
var roof_hidden := false
# A house with a room (HouseRoom): its walls may stand at any angle.
var room_half := Vector2.ZERO
var room_th := 0.0
var doors: Array = []        # [outside, inside] of each door
var stations: Array = []     # a CoverPoint at every window
var floor_spots: Array = []  # CoverPoints in the middle of the room
var openings: Array = []     # [place on the map, radius] to keep clear in front of doors and windows
var shell: MeshInstance3D = null
var inner: Node3D = null
var cut_mat: ShaderMaterial = null
var model_key := ""
var model_k := 1.0
var walls_body: StaticBody3D = null
var wreck: HouseWreck = null  # there once a shell has hit it
var _open := false


## Somebody looks at the room from within: the house keeps its roof, and the panes let him see out.
func look_out(on: bool) -> void:
	if shell == null or cut_mat == null or wreck != null or _open or _within == on:
		return
	_within = on
	cut_mat.set_shader_parameter("cut_y", 100000.0 if on else floor_y + 1.0)
	shell.material_override = cut_mat if on else null


var _within := false


## Take the roof off while there is somebody to see.
func set_open(on: bool) -> void:
	if shell == null or _open == on:
		return
	_open = on
	if wreck != null:
		wreck.set_open(on)
		return
	inner.visible = on
	shell.material_override = cut_mat if on else null

var _mi_detail: MeshInstance3D
var _mi_low: MeshInstance3D
var _mi_roof: MeshInstance3D


func setup(mgr, k: String, centre: Vector3) -> void:
	structures = mgr
	kind = k
	position = centre
	floor_y = centre.y
	_mi_detail = _make_mi()
	_mi_detail.visibility_range_end = DETAIL_RANGE
	_mi_detail.visibility_range_end_margin = 6.0
	_mi_low = _make_mi()
	_mi_low.visibility_range_begin = DETAIL_RANGE
	_mi_low.visibility_range_begin_margin = 6.0
	_mi_low.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_mi_roof = _make_mi()


func _make_mi() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.material_override = structures.material
	add_child(mi)
	return mi


## A solid piece. opts: nav ("block", "vault", "none"), soft (tanks drive over it),
## tank_block (only tanks are stopped), body (false: nothing for bullets to hit),
## wall (counts towards the roof caving in), roof, burn (straw: catches fire), hp.
func add_piece(c: Vector3, s: Vector3, piece_kind: String, opts := {}) -> int:
	var hp := float(opts.get("hp", structures.hp_for(piece_kind)))
	var yaw := float(opts.get("yaw", 0.0))
	var p := {"c": c, "s": s, "yaw": yaw, "kind": piece_kind, "hp": hp, "max": hp, "alive": true,
		"nav": str(opts.get("nav", "block")), "soft": bool(opts.get("soft", false)),
		"tank_block": bool(opts.get("tank_block", false)), "wall": bool(opts.get("wall", false)),
		"roof": bool(opts.get("roof", false)), "burn": bool(opts.get("burn", false)),
		"rubble": opts.get("rubble", "auto"), "body": null, "col": opts.get("col", Color(0.5, 0.5, 0.5))}
	var idx := pieces.size()
	pieces.append(p)
	if bool(opts.get("body", true)):
		var body := PieceBody.new()
		body.building = self
		body.idx = idx
		body.collision_layer = MASK_WORLD
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = s
		shape.shape = box
		body.add_child(shape)
		add_child(body)
		body.global_position = c
		if absf(yaw) > 0.0001:
			body.rotation.y = yaw
		p["body"] = body
	if p["wall"]:
		walls_total += 1
	structures.register_piece(self, idx)
	return idx


## Draw something. fn(geo) adds the geometry; piece: the piece it belongs to (-1: always);
## lod: 0 close only, 1 close and far, 2 far only; layer "main" or "roof";
## deps: optional Array of piece indices that MUST ALL be alive (prevents floating windows/frames!).
func add_op(fn: Callable, piece := -1, lod := 0, layer := "main", deps: Array = []) -> void:
	ops.append({"fn": fn, "piece": piece, "lod": lod, "layer": layer, "deps": deps})
	dirty = true


## A plain box tied to a piece, drawn close and far.
func add_box_op(c: Vector3, s: Vector3, col: Color, piece := -1, grime := 0.0, lod := 1, layer := "main") -> void:
	add_op(func(g): g.box_at(c, s, col, grime), piece, lod, layer)


func piece_alive(i: int) -> bool:
	return i < 0 or (i < pieces.size() and bool(pieces[i]["alive"]))


func _op_alive(op: Dictionary) -> bool:
	if not piece_alive(int(op["piece"])):
		return false
	var deps: Array = op.get("deps", [])
	if not deps.is_empty():
		if roof_gone:
			return false
		for d in deps:
			var di := int(d)
			if di >= 0 and not piece_alive(di):
				return false
	return true


func rebuild() -> void:
	dirty = false
	if wreck != null:
		wreck.set_soot(soot)
	for pl in plants:
		pl[0].visible = piece_alive(pl[1])
	var gd: Geo = Geo.new()
	var gl: Geo = Geo.new()
	var gr: Geo = Geo.new()
	for g in [gd, gl, gr]:
		g.offset = position
		var t := 1.0 - soot * 0.6
		g.tint = Color(t, t * 0.97, t * 0.94)
	for op in ops:
		if not _op_alive(op):
			continue
		if op["layer"] == "roof":
			if roof_gone:
				continue
			op["fn"].call(gr)
			continue
		var lod := int(op["lod"])
		if lod <= 1:
			op["fn"].call(gd)
		if lod >= 1:
			op["fn"].call(gl)
	_mi_detail.mesh = gd.to_mesh()
	_mi_low.mesh = gl.to_mesh()
	_mi_roof.mesh = gr.to_mesh()
	_mi_roof.visible = not roof_gone and not roof_hidden


func set_roof_hidden(h: bool) -> void:
	if h == roof_hidden:
		return
	roof_hidden = h
	_mi_roof.visible = not roof_gone and not roof_hidden


## Is this point inside the building (on the floor, within the walls)?
func contains(p: Vector3, grow := 0.0) -> bool:
	if room_half != Vector2.ZERO:
		var q := Vector2(p.x - position.x, p.z - position.z)
		var max_r := room_half.length() + grow + 0.5
		if q.length_squared() > max_r * max_r:
			return false
		q = q.rotated(-room_th)
		return absf(q.x) < room_half.x + grow and absf(q.y) < room_half.y + grow
	return has_interior and footprint.has_point(Vector2(p.x, p.z))


func centre() -> Vector3:
	return Vector3(footprint.get_center().x, floor_y, footprint.get_center().y) if footprint.size != Vector2.ZERO else position
