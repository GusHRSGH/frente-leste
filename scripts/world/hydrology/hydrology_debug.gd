class_name HydrologyDebug
extends Node3D
## Optional 3D hydrology debug overlay (toggle with F4; OFF by default during gameplay).
## Renders river centerline, variable width edges, floodplain outline, tributaries,
## bridges (amber) and fords (cyan).

var _visible_state := false
var _holder: Node3D


func build(parent: Node3D, hydro: Hydrology) -> void:
	name = "HydrologyDebug"
	parent.add_child(self)
	_holder = Node3D.new()
	_holder.visible = _visible_state
	add_child(_holder)
	if hydro == null or hydro.river_nodes.size() < 2:
		return

	var y := hydro.water_y + 1.4
	var im := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.no_depth_test = true

	im.surface_begin(Mesh.PRIMITIVE_LINES, mat)
	# River centerline (bright cyan) + variable bank edges (yellow) + floodplain (green)
	for i in range(hydro.river_nodes.size() - 1):
		var a: Vector2 = hydro.river_nodes[i]["pos"]
		var b: Vector2 = hydro.river_nodes[i + 1]["pos"]
		im.surface_set_color(Color(0.2, 0.85, 1.0))
		im.surface_add_vertex(Vector3(a.x, y, a.y))
		im.surface_add_vertex(Vector3(b.x, y, b.y))

		var seg := (b - a).normalized()
		var perp := Vector2(-seg.y, seg.x)
		var wa := float(hydro.river_nodes[i]["width"]) * 0.5
		var wb := float(hydro.river_nodes[i + 1]["width"]) * 0.5
		var fa := float(hydro.river_nodes[i]["flood_w"])
		var fb := float(hydro.river_nodes[i + 1]["flood_w"])
		for s in [-1.0, 1.0]:
			var sf: float = float(s)
			im.surface_set_color(Color(0.95, 0.80, 0.25))
			im.surface_add_vertex(Vector3(a.x + perp.x * wa * sf, y, a.y + perp.y * wa * sf))
			im.surface_add_vertex(Vector3(b.x + perp.x * wb * sf, y, b.y + perp.y * wb * sf))
			im.surface_set_color(Color(0.35, 0.85, 0.45))
			im.surface_add_vertex(Vector3(a.x + perp.x * fa * sf, y, a.y + perp.y * fa * sf))
			im.surface_add_vertex(Vector3(b.x + perp.x * fb * sf, y, b.y + perp.y * fb * sf))

	# Tributaries (blue)
	for trib in hydro.tributaries:
		var tn: Array = trib["nodes"]
		for i in range(tn.size() - 1):
			var a: Vector2 = tn[i]["pos"]
			var b: Vector2 = tn[i + 1]["pos"]
			im.surface_set_color(Color(0.35, 0.60, 1.0))
			im.surface_add_vertex(Vector3(a.x, y, a.y))
			im.surface_add_vertex(Vector3(b.x, y, b.y))

	# Crossings (amber for bridges, cyan for fords)
	for cr in hydro.crossings:
		var cp: Vector2 = cr["pos"]
		var col := Color(1.0, 0.62, 0.15) if str(cr["kind"]) == "bridge" else Color(0.25, 0.95, 0.85)
		im.surface_set_color(col)
		im.surface_add_vertex(Vector3(cp.x - 4.0, y + 0.5, cp.y))
		im.surface_add_vertex(Vector3(cp.x + 4.0, y + 0.5, cp.y))
		im.surface_add_vertex(Vector3(cp.x, y + 0.5, cp.y - 4.0))
		im.surface_add_vertex(Vector3(cp.x, y + 0.5, cp.y + 4.0))
	im.surface_end()

	var mi := MeshInstance3D.new()
	mi.mesh = im
	_holder.add_child(mi)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F4:
		_visible_state = not _visible_state
		if _holder != null:
			_holder.visible = _visible_state
