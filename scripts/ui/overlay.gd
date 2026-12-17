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


func _process(_delta: float) -> void:
	if battle == null or not battle.ready_done:
		return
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


func _update_paths() -> void:
	_path_mesh.clear_surfaces()
	var lines := PackedVector3Array()
	var up := Vector3(0.0, 0.12, 0.0)
	for s in battle.selected:
		if not is_instance_valid(s):
			continue
		var prev: Vector3 = s.global_position + Vector3(0.0, 0.08, 0.0)
		if s.is_moving():
			for i in range(s.path_index, s.path.size()):
				var p: Vector3 = battle.terrain.on_ground(s.path[i]) + up
				lines.append(prev)
				lines.append(p)
				prev = p
		elif s.has_method("is_tank") and s.order_goal != null:
			prev = battle.terrain.on_ground(s.order_goal) + up
		# Queued waypoints: straight legs, with a small cross at each point.
		for w in s.waypoints:
			var q: Vector3 = battle.terrain.on_ground(w) + up
			lines.append(prev)
			lines.append(q)
			lines.append(q + Vector3(-0.5, 0, -0.5))
			lines.append(q + Vector3(0.5, 0, 0.5))
			lines.append(q + Vector3(-0.5, 0, 0.5))
			lines.append(q + Vector3(0.5, 0, -0.5))
			prev = q
	# Right-drag preview: the line and where each man will stand.
	if battle.rdrag_line.size() == 2:
		var a: Vector3 = battle.rdrag_line[0]
		var b: Vector3 = battle.rdrag_line[1]
		lines.append(battle.terrain.on_ground(a) + up)
		lines.append(battle.terrain.on_ground(b) + up)
		var men: Array = []
		var veh: Array = []
		for u in battle.selected:
			if is_instance_valid(u) and u.is_active():
				(veh if u.has_method("is_tank") else men).append(u)
		var slots: Dictionary = battle.formation(men, veh, (a + b) * 0.5, false, a, b)
		for u in slots.keys():
			var q2: Vector3 = battle.terrain.on_ground(slots[u]) + up
			lines.append(q2 + Vector3(0, 0, 0))
			lines.append(q2 + Vector3(0, 1.2, 0))
	if lines.is_empty():
		return
	_path_mesh.surface_begin(Mesh.PRIMITIVE_LINES, _path_mat)
	for v in lines:
		_path_mesh.surface_add_vertex(v)
	_path_mesh.surface_end()
