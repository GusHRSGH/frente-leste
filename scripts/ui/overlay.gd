extends Node3D
## In-world information layer (keeps working while paused):
## - cover preview around the cursor while soldiers are selected (Defilade-style):
##   green = protected from known threats, yellow = partial, grey = not facing the threat;
##   tall marker = high cover (soldier leans out), short = low cover (fires over it)
## - "?" markers where enemies were last seen or heard, fading with age
## - path lines for selected soldiers

const PREVIEW_RADIUS := 7.0
const POOL := 90

var battle
var _cover_pool: Array = []
var _cover_mats := {}
var _low_mesh: BoxMesh
var _high_mesh: BoxMesh
var _threat_labels := {}
var _path_mesh: ImmediateMesh
var _path_inst: MeshInstance3D
var _path_mat: StandardMaterial3D
var _debug_gen := false
var _debug_node: MeshInstance3D = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_low_mesh = BoxMesh.new()
	_low_mesh.size = Vector3(0.35, 0.08, 0.35)
	_high_mesh = BoxMesh.new()
	_high_mesh.size = Vector3(0.35, 0.35, 0.35)
	for key in ["good", "partial", "none"]:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.no_depth_test = true
		m.albedo_color = {"good": Color(0.35, 0.95, 0.4, 0.85), "partial": Color(1.0, 0.85, 0.25, 0.8),
			"none": Color(0.7, 0.7, 0.7, 0.35)}[key]
		_cover_mats[key] = m
	for i in range(POOL):
		var mi := MeshInstance3D.new()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_cover_pool.append(mi)
	_path_mesh = ImmediateMesh.new()
	_path_inst = MeshInstance3D.new()
	_path_inst.mesh = _path_mesh
	_path_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_path_mat = StandardMaterial3D.new()
	_path_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_path_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_path_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.45)
	_path_mat.no_depth_test = true
	add_child(_path_inst)
	if OS.get_cmdline_user_args().has("--debug-gen"):
		_debug_gen = true


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		_debug_gen = not _debug_gen
		if _debug_node != null:
			_debug_node.visible = _debug_gen
		elif _debug_gen:
			_build_debug_zones()
		if battle != null:
			battle.log_event("Debug procedural (F3): %s" % ("ATIVO" if _debug_gen else "DESLIGADO"))


func _build_debug_zones() -> void:
	if battle == null or battle.terrain == null or battle.terrain.zone_map == null:
		return
	var zm: ZoneMap = battle.terrain.zone_map
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sh in zm.shapes:
		var col: Color = ZoneMap.RULES[sh["zone"]]["color"]
		var kind: String = sh["kind"]
		if kind == "rect":
			var r: Rect2 = sh["rect"]
			_add_debug_quad(st, r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), col)
		elif kind == "circle":
			var c: Vector2 = sh["center"]
			var rad: float = float(sh["r"])
			var segs := 16
			for i in range(segs):
				var a0 := TAU * float(i) / float(segs)
				var a1 := TAU * float(i + 1) / float(segs)
				var p0 := c + Vector2(cos(a0), sin(a0)) * rad
				var p1 := c + Vector2(cos(a1), sin(a1)) * rad
				_add_debug_tri(st, c, p0, p1, col)
		elif kind == "seg":
			var a: Vector2 = sh["a"]
			var b: Vector2 = sh["b"]
			var n := (b - a).normalized().orthogonal() * float(sh["w"]) * 0.5
			_add_debug_quad(st, a - n, a + n, b + n, b - n, col)
	for rej in zm.rejections:
		var p: Vector2 = rej["pos"]
		_add_debug_quad(st, p + Vector2(-1.5, -1.5), p + Vector2(1.5, -1.5), p + Vector2(1.5, 1.5), p + Vector2(-1.5, 1.5), Color(1.0, 0.1, 0.8, 0.85))
	# Overlay hierarchical RoadNetwork segments (Level 1 gold, Level 2 yellow, Level 3 cream, Level 4 pale green)
	if battle.terrain.road_net != null:
		var rcols := {
			RoadNetwork.Level.MAIN: Color(1.0, 0.62, 0.12, 0.85),
			RoadNetwork.Level.SECONDARY: Color(0.95, 0.90, 0.25, 0.78),
			RoadNetwork.Level.STREET: Color(0.95, 0.95, 0.92, 0.72),
			RoadNetwork.Level.PATH: Color(0.55, 0.92, 0.55, 0.65),
		}
		for seg in battle.terrain.road_net.segments:
			var a: Vector2 = seg["a"]
			var b: Vector2 = seg["b"]
			var n := (b - a).normalized().orthogonal() * (float(seg["w"]) * 0.5)
			var rc: Color = rcols.get(int(seg["level"]), Color(0.8, 0.8, 0.8, 0.7))
			_add_debug_quad(st, a - n, a + n, b + n, b - n, rc)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_debug_node = MeshInstance3D.new()
	_debug_node.mesh = st.commit()
	_debug_node.material_override = mat
	_debug_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_debug_node.visible = _debug_gen
	add_child(_debug_node)


func _add_debug_tri(st: SurfaceTool, a: Vector2, b: Vector2, c: Vector2, col: Color) -> void:
	for p in [a, b, c]:
		var y: float = battle.terrain.height_at(p.x, p.y) + 1.15
		st.set_color(col)
		st.add_vertex(Vector3(p.x, y, p.y))


func _add_debug_quad(st: SurfaceTool, a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color) -> void:
	_add_debug_tri(st, a, b, c, col)
	_add_debug_tri(st, a, c, d, col)


func _process(_delta: float) -> void:
	if battle == null or not battle.ready_done:
		return
	if _debug_gen and _debug_node == null:
		_build_debug_zones()
	_update_cover_preview()
	_update_threat_markers()
	_update_paths()


func _mouse_ground():
	var cam: Camera3D = battle.camera_rig.cam
	return battle.mouse_ground(get_viewport().get_mouse_position())


func _update_cover_preview() -> void:
	var used := 0
	var center = _mouse_ground() if not battle.selected.is_empty() and not battle.autobattle else null
	if center != null:
		var team: int = battle.player_team
		var threats: Array = battle.threat_positions(team)
		if threats.is_empty():
			threats = [Vector3(battle.enemy_side_x(team), 0.0, center.z)]
		var cc: Vector2i = battle.grid.world_to_cell(center)
		var r := ceili(PREVIEW_RADIUS)
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				if used >= POOL:
					break
				var c := cc + Vector2i(dx, dy)
				if not battle.cover.by_cell.has(c):
					continue
				var cp = battle.cover.by_cell[c]
				if cp.pos.distance_to(center) > PREVIEW_RADIUS:
					continue
				var prot: float = battle.cover.protection(cp, threats)
				var key := "good" if prot >= 0.75 else ("partial" if prot > 0.0 else "none")
				var high: bool = prot > 0.0 and battle.cover.is_high_against(cp, threats[0])
				var mi: MeshInstance3D = _cover_pool[used]
				mi.mesh = _high_mesh if high else _low_mesh
				mi.material_override = _cover_mats[key]
				mi.position = cp.pos + Vector3(0.0, 0.2 if high else 0.06, 0.0)
				mi.visible = true
				used += 1
	for i in range(used, POOL):
		_cover_pool[i].visible = false


func _update_threat_markers() -> void:
	var team: int = battle.player_team
	var lk: Dictionary = battle.last_known[team]
	var alive := {}
	if not battle.autobattle:
		for e in lk.keys():
			if not is_instance_valid(e) or not e.is_active() or battle.is_visible_to(team, e):
				continue
			var info: Dictionary = lk[e]
			var age: float = battle.sim_time - float(info["time"])
			if age > 20.0:
				continue
			alive[e] = true
			var l: Label3D = _threat_labels.get(e)
			if l == null:
				l = Label3D.new()
				l.text = "?"
				l.font_size = 64
				l.outline_size = 12
				l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				l.no_depth_test = true
				l.fixed_size = true
				l.pixel_size = 0.0003
				add_child(l)
				_threat_labels[e] = l
			l.position = info["pos"] + Vector3(0.0, 1.2, 0.0)
			l.modulate = Color(1.0, 0.3, 0.25, clampf(1.0 - age / 20.0, 0.15, 1.0))
	for e in _threat_labels.keys():
		if not alive.has(e):
			_threat_labels[e].queue_free()
			_threat_labels.erase(e)


var _chevron_t := 0.0
var _chevron_mat: StandardMaterial3D = null


func _ensure_chevron_mat() -> StandardMaterial3D:
	if _chevron_mat == null:
		_chevron_mat = StandardMaterial3D.new()
		_chevron_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_chevron_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_chevron_mat.vertex_color_use_as_albedo = true
		_chevron_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_chevron_mat.no_depth_test = false
	return _chevron_mat


func _add_chevron(verts: PackedVector3Array, cols: PackedColorArray, pos: Vector3, dir: Vector3, sz: float, col: Color) -> void:
	var f := Vector3(dir.x, 0.0, dir.z).normalized()
	if f.length_squared() < 0.01:
		f = Vector3(1.0, 0.0, 0.0)
	var r := Vector3(-f.z, 0.0, f.x)
	var tip := pos + f * (sz * 0.65)
	var left_o := pos - f * (sz * 0.45) - r * (sz * 0.68)
	var right_o := pos - f * (sz * 0.45) + r * (sz * 0.68)
	var mid_i := pos + f * (sz * 0.10)
	var left_i := pos - f * (sz * 0.65) - r * (sz * 0.44)
	var right_i := pos - f * (sz * 0.65) + r * (sz * 0.44)
	for tri in [
		[tip, left_o, left_i], [tip, left_i, mid_i],
		[tip, mid_i, right_i], [tip, right_i, right_o],
	]:
		for v in tri:
			verts.append(v)
			cols.append(col)


func _add_ring_slot(verts: PackedVector3Array, cols: PackedColorArray, center: Vector3, rad: float, col: Color, segs: int = 12) -> void:
	var r_in := rad * 0.72
	for i in range(segs):
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var p0 := center + Vector3(cos(a0) * r_in, 0.0, sin(a0) * r_in)
		var p1 := center + Vector3(cos(a0) * rad, 0.0, sin(a0) * rad)
		var p2 := center + Vector3(cos(a1) * rad, 0.0, sin(a1) * rad)
		var p3 := center + Vector3(cos(a1) * r_in, 0.0, sin(a1) * r_in)
		for v in [p0, p1, p2, p0, p2, p3]:
			verts.append(v)
			cols.append(col)


func _add_shield_icon(verts: PackedVector3Array, cols: PackedColorArray, center: Vector3, fwd: Vector3, col: Color) -> void:
	# Compact tactical cover shield chevron floating slightly in front of a covered ghost slot
	var f := Vector3(fwd.x, 0.0, fwd.z).normalized()
	var r := Vector3(-f.z, 0.0, f.x)
	var c := center + f * 0.62 + Vector3(0.0, 0.04, 0.0)
	var top := c + f * 0.28
	var fl := c + f * 0.14 - r * 0.24
	var fr := c + f * 0.14 + r * 0.24
	var bot := c - f * 0.22
	for v in [top, fl, bot, top, bot, fr]:
		verts.append(v)
		cols.append(col)


func _update_paths() -> void:
	_path_mesh.clear_surfaces()
	if not get_tree().paused:
		_chevron_t += 0.055
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var up := Vector3(0.0, 0.11, 0.0)

	# 1. Curved world-space tactical chevron trails following real pathfinding
	# (one per squad: ten of them side by side only cover the ground)
	var trailed := {}
	for s in battle.selected:
		if not is_instance_valid(s):
			continue
		var pts: Array[Vector3] = []
		pts.append(battle.terrain.on_ground(s.global_position) + up)
		if s.is_moving():
			for i in range(s.path_index, s.path.size()):
				pts.append(battle.terrain.on_ground(s.path[i]) + up)
		elif s.has_method("is_tank") and s.order_goal != null:
			pts.append(battle.terrain.on_ground(s.order_goal) + up)
		for w in s.waypoints:
			pts.append(battle.terrain.on_ground(w) + up)
		if pts.size() < 2:
			continue

		# Semantic order color: amber move (#E09138), soft red assault (#E52525), green cover/defend (#58C171)
		var base_col := Color("#E09138")
		if "move_mode" in s:
			var mm: String = str(s.move_mode)
			if mm == "assault" or ("target" in s and s.target != null):
				base_col = Color("#E52525")
			elif mm == "tactical" or ("pending_cover" in s and s.pending_cover != null):
				base_col = Color("#58C171")

		var accum := 0.0
		var chev_step := 2.4
		var trail: bool = not ("squad_id" in s) or not trailed.has(s.squad_id)
		if trail and "squad_id" in s:
			trailed[s.squad_id] = true
		for k in range(pts.size() - 1 if trail else 0):
			var a: Vector3 = pts[k]
			var b: Vector3 = pts[k + 1]
			var seg := b - a
			var slen := seg.length()
			if slen < 0.25:
				continue
			var dir := seg / slen
			var d := fmod(accum, chev_step)
			if d > 0.01:
				d = chev_step - d
			while d < slen:
				var p := a + dir * d
				p.y = battle.terrain.height_at(p.x, p.z) + 0.11
				var pulse := 0.62 + 0.38 * sin(_chevron_t * 3.2 - (accum + d) * 0.55)
				var c := Color(base_col.r, base_col.g, base_col.b, clampf(0.88 * pulse, 0.35, 0.95))
				_add_chevron(verts, cols, p, dir, 0.62, c)
				d += chev_step
			accum += slen

	# 2. RMB Drag Ghost Formation Preview + Facing Arrow + Green Cover Shield Detection
	if battle.rdrag_line.size() == 2:
		var a: Vector3 = battle.rdrag_line[0]
		var b: Vector3 = battle.rdrag_line[1]
		var men: Array = []
		var veh: Array = []
		for u in battle.selected:
			if is_instance_valid(u) and u.is_active():
				(veh if u.has_method("is_tank") else men).append(u)
		var slots: Dictionary = battle.formation(men, veh, (a + b) * 0.5, false, a, b)
		var ab := b - a
		ab.y = 0.0
		var face_dir := Vector3(ab.z, 0.0, -ab.x).normalized() if ab.length() > 0.2 else Vector3(1, 0, 0)
		for u in slots.keys():
			var sp: Vector3 = battle.terrain.on_ground(slots[u]) + up
			var wdir: Vector3 = u.watch_dir if ("watch_dir" in u and u.watch_dir.length_squared() > 0.01) else face_dir
			var has_cov := false
			if battle.cover != null and battle.cover.has_method("nearest_free"):
				var cspot = battle.cover.nearest_free(sp, sp + wdir * 25.0, 2.4)
				has_cov = (cspot != null)
			var slot_col := Color("#58C171") if has_cov else Color("#E09138")
			slot_col.a = 0.90
			var rad := 0.85 if u.has_method("is_tank") else 0.45
			_add_ring_slot(verts, cols, sp, rad, slot_col, 14)
			_add_chevron(verts, cols, sp + wdir * (rad + 0.35), wdir, 0.48, slot_col)
			if has_cov:
				_add_shield_icon(verts, cols, sp, wdir, Color(0.345, 0.757, 0.443, 0.95))

	if verts.is_empty():
		return
	_path_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _ensure_chevron_mat())
	for i in range(verts.size()):
		_path_mesh.surface_set_color(cols[i])
		_path_mesh.surface_add_vertex(verts[i])
	_path_mesh.surface_end()
