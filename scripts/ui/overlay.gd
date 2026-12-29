extends Node3D
## In-world information layer (keeps working while paused):
## - cover preview around the cursor while soldiers are selected (Defilade-style):
##   green = protected from known threats, yellow = partial, grey = not facing the threat;
##   tall marker = high cover (soldier leans out), short = low cover (fires over it)
## - "?" markers where enemies were last seen or heard, fading with age
## The way they will go is drawn by MarchTrail.

const PREVIEW_RADIUS := 7.0
const POOL := 90

var battle
var _cover_pool: Array = []
var _cover_mats := {}
var _low_mesh: BoxMesh
var _high_mesh: BoxMesh
var _threat_labels := {}
var _garrison_labels := {}   # Building -> Label3D showing active garrison count & windows
var _garrison_acc := 0.0
var _callouts: Array = []  # floating world-space ballistic / combat callout badges
var _debug_gen := false
var _debug_node: MeshInstance3D = null
var _ambush_im: ImmediateMesh = null
var _ambush_mi: MeshInstance3D = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Crisp tactical shield markers: low horizontal bunker bar (half cover) vs tall vertical shield post (full cover)
	_low_mesh = BoxMesh.new()
	_low_mesh.size = Vector3(0.42, 0.14, 0.14)
	_high_mesh = BoxMesh.new()
	_high_mesh.size = Vector3(0.42, 0.44, 0.14)
	for key in ["good", "partial", "none"]:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.no_depth_test = true
		m.albedo_color = {"good": Color(0.28, 0.94, 0.46, 0.90), "partial": Color(0.98, 0.80, 0.24, 0.86),
			"none": Color(0.68, 0.72, 0.76, 0.34)}[key]
		_cover_mats[key] = m
	for i in range(POOL):
		var mi := MeshInstance3D.new()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_cover_pool.append(mi)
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


func _process(delta: float) -> void:
	if battle == null or not battle.ready_done:
		return
	if _debug_gen and _debug_node == null:
		_build_debug_zones()
	_update_cover_preview()
	_update_threat_markers()
	_update_garrison_badges(delta)
	_update_callouts(delta)
	_update_ambush_cones()


## Renders translucent 3D tactical Ambush Sector-of-Fire cones on the terrain for selected units.
func _update_ambush_cones() -> void:
	if battle == null or battle.terrain == null:
		return
	if _ambush_mi == null:
		_ambush_im = ImmediateMesh.new()
		_ambush_mi = MeshInstance3D.new()
		_ambush_mi.mesh = _ambush_im
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.vertex_color_use_as_albedo = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.no_depth_test = false
		_ambush_mi.material_override = mat
		_ambush_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_ambush_mi)
	_ambush_im.clear_surfaces()
	var cones: Array = []
	for u in battle.selected:
		if not is_instance_valid(u) or not u.is_active():
			continue
		if "ambush_half_arc" in u and float(u.ambush_half_arc) > 0.001 and (u.ambush_dir as Vector3).length_squared() > 0.1:
			var r_cone := 90.0 if (u.has_method("is_tank") or u.has_method("is_field_gun")) else 48.0
			cones.append([u.global_position, u.ambush_dir, float(u.ambush_half_arc), r_cone])
	if cones.is_empty():
		return
	_ambush_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for cn in cones:
		var orig: Vector3 = cn[0]
		var dir: Vector3 = cn[1]
		var ha: float = cn[2]
		var rad: float = cn[3]
		var base_a := atan2(dir.x, dir.z)
		var segs := 14
		var p0 := Vector3(orig.x, battle.terrain.h(orig) + 0.18, orig.z)
		for k in range(segs):
			var a0 := base_a - ha + (2.0 * ha) * float(k) / float(segs)
			var a1 := base_a - ha + (2.0 * ha) * float(k + 1) / float(segs)
			var q0 := orig + Vector3(sin(a0) * rad, 0.0, cos(a0) * rad)
			var q1 := orig + Vector3(sin(a1) * rad, 0.0, cos(a1) * rad)
			q0.y = battle.terrain.h(q0) + 0.18
			q1.y = battle.terrain.h(q1) + 0.18
			_ambush_im.surface_set_color(Color(0.96, 0.72, 0.22, 0.20))
			_ambush_im.surface_add_vertex(p0)
			_ambush_im.surface_set_color(Color(0.96, 0.72, 0.22, 0.05))
			_ambush_im.surface_add_vertex(q0)
			_ambush_im.surface_set_color(Color(0.96, 0.72, 0.22, 0.05))
			_ambush_im.surface_add_vertex(q1)
	_ambush_im.surface_end()
	_ambush_im.surface_begin(Mesh.PRIMITIVE_LINES)
	for cn in cones:
		var orig: Vector3 = cn[0]
		var dir: Vector3 = cn[1]
		var ha: float = cn[2]
		var rad: float = cn[3]
		var base_a := atan2(dir.x, dir.z)
		var p0 := Vector3(orig.x, battle.terrain.h(orig) + 0.22, orig.z)
		var col_e := Color(0.98, 0.78, 0.26, 0.85)
		for side_a: float in [base_a - ha, base_a + ha]:
			var prev := p0
			for s_i in range(1, 7):
				var rr := rad * float(s_i) / 6.0
				var q := orig + Vector3(sin(side_a) * rr, 0.0, cos(side_a) * rr)
				q.y = battle.terrain.h(q) + 0.22
				_ambush_im.surface_set_color(col_e)
				_ambush_im.surface_add_vertex(prev)
				_ambush_im.surface_set_color(col_e)
				_ambush_im.surface_add_vertex(q)
				prev = q
		var segs := 14
		for k in range(segs):
			var a0 := base_a - ha + (2.0 * ha) * float(k) / float(segs)
			var a1 := base_a - ha + (2.0 * ha) * float(k + 1) / float(segs)
			var q0 := orig + Vector3(sin(a0) * rad, 0.0, cos(a0) * rad)
			var q1 := orig + Vector3(sin(a1) * rad, 0.0, cos(a1) * rad)
			q0.y = battle.terrain.h(q0) + 0.22
			q1.y = battle.terrain.h(q1) + 0.22
			_ambush_im.surface_set_color(Color(0.98, 0.78, 0.26, 0.55))
			_ambush_im.surface_add_vertex(q0)
			_ambush_im.surface_set_color(Color(0.98, 0.78, 0.26, 0.55))
			_ambush_im.surface_add_vertex(q1)
	_ambush_im.surface_end()


## Spawns a crisp Gates-of-Hell-style floating combat callout above a world impact point.
func spawn_callout(world_pos: Vector3, text: String, col: Color, size_mult := 1.0, life := 2.3) -> void:
	if battle == null or battle.autobattle:
		return
	var l := Label3D.new()
	l.text = text.to_upper()
	l.font = UiKit.mono()
	l.font_size = roundi(28.0 * size_mult)
	l.outline_size = 11
	l.outline_modulate = Color(0.02, 0.025, 0.03, 0.98)
	l.modulate = col
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.render_priority = 24
	l.outline_render_priority = 23
	l.fixed_size = true
	l.pixel_size = 0.00024
	# Stagger slightly if another callout just spawned near the same vehicle
	var offset_y := 1.45
	for c in _callouts:
		if is_instance_valid(c["node"]) and (c["node"] as Label3D).global_position.distance_to(world_pos + Vector3(0.0, offset_y, 0.0)) < 1.3:
			offset_y += 0.55
	l.position = world_pos + Vector3(randf_range(-0.35, 0.35), offset_y, randf_range(-0.35, 0.35))
	add_child(l)
	_callouts.append({"node": l, "age": 0.0, "life": life, "rise": 0.95})
	while _callouts.size() > 28:
		var old: Dictionary = _callouts.pop_front()
		if is_instance_valid(old["node"]):
			old["node"].queue_free()


func _update_callouts(delta: float) -> void:
	if _callouts.is_empty():
		return
	var paused := get_tree().paused
	var kept: Array = []
	for c in _callouts:
		var l: Label3D = c["node"]
		if not is_instance_valid(l):
			continue
		if not paused:
			c["age"] = float(c["age"]) + delta
			l.position.y += float(c["rise"]) * delta * maxf(0.25, 1.0 - float(c["age"]) / float(c["life"]))
		var frac := float(c["age"]) / maxf(float(c["life"]), 0.01)
		if frac >= 1.0:
			l.queue_free()
			continue
		var alpha := 1.0 if frac < 0.62 else clampf(1.0 - (frac - 0.62) / 0.38, 0.0, 1.0)
		l.modulate.a = alpha
		l.outline_modulate.a = alpha * 0.94
		kept.append(c)
	_callouts = kept


func _mouse_ground():
	var cam: Camera3D = battle.camera_rig.cam
	return battle.mouse_ground(get_viewport().get_mouse_position())


func _update_cover_preview() -> void:
	var used := 0
	var direct: bool = (battle.driver != null and battle.driver.active()) or (battle.soldier_driver != null and battle.soldier_driver.active())
	var center = _mouse_ground() if not direct and not battle.selected.is_empty() and not battle.autobattle else null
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


## Crisp tactical garrison badge above occupied buildings (e.g. "[GARRISON · 4/6]").
func _update_garrison_badges(delta: float) -> void:
	_garrison_acc += delta
	if _garrison_acc < 0.25:
		return
	_garrison_acc = 0.0
	var direct: bool = (battle.driver != null and battle.driver.active()) or (battle.soldier_driver != null and battle.soldier_driver.active())
	var counts := {}  # Building -> [friendly_n, enemy_visible_n]
	if not direct and not battle.autobattle and battle.structures != null:
		var pteam: int = battle.player_team
		for s in battle.soldiers:
			if not is_instance_valid(s) or not s.is_active():
				continue
			var b = s._in_house if ("_in_house" in s and s._in_house != null) else null
			if b == null and s.current_cover() != null and s.current_cover().room != null:
				b = s.current_cover().room
			if b == null or not is_instance_valid(b) or not b.has_interior:
				continue
			if s.team != pteam and not battle.is_visible_to(pteam, s):
				continue
			if not counts.has(b):
				counts[b] = [0, 0]
			if s.team == pteam:
				counts[b][0] = int(counts[b][0]) + 1
			else:
				counts[b][1] = int(counts[b][1]) + 1
	for b in counts.keys():
		var fn: int = int(counts[b][0])
		var en: int = int(counts[b][1])
		var l: Label3D = _garrison_labels.get(b)
		if l == null:
			l = Label3D.new()
			l.font = UiKit.mono()
			l.font_size = 24
			l.outline_size = 6
			l.outline_modulate = Color(0.03, 0.035, 0.04, 0.94)
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			l.no_depth_test = true
			l.fixed_size = true
			l.pixel_size = 0.00020
			add_child(l)
			_garrison_labels[b] = l
		var slots: int = maxi(1, b.stations.size())
		var c: Vector3 = b.centre()
		l.position = Vector3(c.x, c.y + 2.75, c.z)
		if fn > 0 and en > 0:
			l.text = "CONTESTED · %d vs %d" % [fn, en]
			l.modulate = Color(0.98, 0.78, 0.28, 0.95)
		elif fn > 0:
			l.text = "GARRISON · %d/%d" % [fn, slots]
			l.modulate = Color(0.55, 0.84, 1.0, 0.94)
		else:
			l.text = "ENEMY GARRISON · %d" % en
			l.modulate = Color(0.96, 0.36, 0.30, 0.94)
	for b in _garrison_labels.keys():
		if not counts.has(b) or not is_instance_valid(b):
			if is_instance_valid(_garrison_labels[b]):
				_garrison_labels[b].queue_free()
			_garrison_labels.erase(b)
