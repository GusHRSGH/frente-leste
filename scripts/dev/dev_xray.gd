class_name DevXray
extends Node3D
## Dev Mode overlays on the battlefield:
## - cover X-ray: a little wall on every covered side of every cover point, tall for high
##   cover; green = protects against the enemies on the field, yellow = partly, red = useless
## - lines of fire: green when the muzzle has a clear line, red when something is in the way
## - shots: where each bullet ended (red = man, magenta = the shooter's own cover, grey = the rest)
## - AI mind: what each man knows, is aiming at, and why he picked his cover

const RANGE := 38.0
const SHOT_LIFE := 2.5

var battle
var show_cover := true
var show_lines := false
var show_shots := true
var show_minds := false
var view_team := 0
var _cover_mesh := ImmediateMesh.new()
var _line_mesh := ImmediateMesh.new()
var _cover_t := 0.0
var _shots: Array = []  # [from, to, colour, age]
var _canvas: Control
var _drawn_cover := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = true
	for m in [_cover_mesh, _line_mesh]:
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-2000, -200, -2000), Vector3(4000, 400, 4000))
		add_child(mi)
	var cl := CanvasLayer.new()
	cl.layer = 41
	add_child(cl)
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_minds)
	cl.add_child(_canvas)


func clear_shots() -> void:
	_shots.clear()


func on_shot(shooter, origin: Vector3, impact: Vector3, victim) -> void:
	var c := Color(0.8, 0.8, 0.8)
	if victim != null:
		c = Color(1.0, 0.2, 0.15)
	elif origin.distance_to(impact) < DevScenarios.OWN_COVER_M:
		c = Color(1.0, 0.2, 1.0)
	_shots.append([origin, impact, c, 0.0])
	if _shots.size() > 80:
		_shots.pop_front()


func _process(delta: float) -> void:
	if battle == null or not battle.ready_done:
		return
	_cover_t -= delta / maxf(Engine.time_scale, 0.01)
	if _cover_t <= 0.0:
		_cover_t = 0.25
		_draw_cover()
	if not get_tree().paused:
		for i in range(_shots.size() - 1, -1, -1):
			_shots[i][3] += delta
			if _shots[i][3] > SHOT_LIFE:
				_shots.remove_at(i)
	_draw_lines()
	_canvas.visible = show_minds or battle.dev.eyes >= 0
	if _canvas.visible:
		_canvas.queue_redraw()


func _draw_cover() -> void:
	_cover_mesh.clear_surfaces()
	_drawn_cover = 0
	if not show_cover:
		return
	var enemies: Array = battle.active_soldiers(1 - view_team).map(func(e): return e.global_position)
	var focus: Vector3 = battle.camera_rig.position
	var began := false
	for cp in battle.cover.points:
		if Vector2(cp.pos.x - focus.x, cp.pos.z - focus.z).length() > RANGE:
			continue
		if not began:
			_cover_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			began = true
		_drawn_cover += 1
		var col := Color(0.45, 0.7, 1.0, 0.45)  # nobody to hide from yet
		if not enemies.is_empty():
			var prot: float = battle.cover.protection(cp, enemies)
			col = Color(0.95, 0.25, 0.2, 0.4) if prot < 0.34 else (Color(1.0, 0.82, 0.2, 0.5) if prot < 0.8 else Color(0.25, 0.95, 0.35, 0.55))
		if cp.reserved_by != null and is_instance_valid(cp.reserved_by):
			col.a = 0.95
		for k in range(cp.dirs.size()):
			var d: Vector3 = cp.dirs[k]
			var side := d.cross(Vector3.UP) * 0.14
			var a: Vector3 = cp.pos + d * 0.36 - side
			var b: Vector3 = cp.pos + d * 0.36 + side
			var up := Vector3.UP * (1.3 if cp.high[k] else 0.5)
			_cover_mesh.surface_set_color(col)
			for v in [a, b, b + up, a, b + up, a + up]:
				_cover_mesh.surface_add_vertex(v)
	if began:
		_cover_mesh.surface_end()


func _draw_lines() -> void:
	_line_mesh.clear_surfaces()
	var segs: Array = []
	if show_shots:
		for s in _shots:
			var c: Color = s[2]
			c.a = 1.0 - s[3] / SHOT_LIFE
			segs.append([s[0], s[1], Color(c, c.a * 0.55)])
			for ax in [Vector3(0.15, 0, 0), Vector3(0, 0.15, 0), Vector3(0, 0, 0.15)]:
				segs.append([s[1] - ax, s[1] + ax, c])
	if show_lines:
		for s in battle.soldiers:
			if not is_instance_valid(s) or not s.is_active() or s.target == null or not is_instance_valid(s.target):
				continue
			var from: Vector3 = s.eye_position() - Vector3(0.0, 0.1, 0.0)
			var to: Vector3 = s.target.global_position + Vector3(0.0, 0.8, 0.0) if s.target.has_method("is_tank") else s.target.aim_point()
			var clear: bool = battle.has_los_solid(from, to)
			segs.append([from, to, Color(0.3, 1.0, 0.4, 0.5) if clear else Color(1.0, 0.3, 0.2, 0.5)])
	if segs.is_empty():
		return
	_line_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for g in segs:
		_line_mesh.surface_set_color(g[2])
		_line_mesh.surface_add_vertex(g[0])
		_line_mesh.surface_add_vertex(g[1])
	_line_mesh.surface_end()


## The man whose whole reasoning is shown: the selected one, or the nearest to the mouse.
func focus_man():
	for s in battle.selected:
		if is_instance_valid(s) and "cover_debug" in s:
			return s
	var cam: Camera3D = battle.camera_rig.cam
	var m: Vector2 = get_viewport().get_mouse_position()
	var best = null
	var bd := 60.0
	for s in battle.soldiers:
		if is_instance_valid(s) and s.is_alive() and not cam.is_position_behind(s.global_position):
			var d := cam.unproject_position(s.global_position).distance_to(m)
			if d < bd:
				bd = d
				best = s
	return best


func mind_lines(s, full: bool) -> Array:
	var out: Array = []
	var threats: Array = battle.threat_positions(s.team)
	var cp = s.current_cover()
	var post: String = ["STAND", "CROUCH", "PRONE"][s.posture]
	out.append("%s  %s" % [str(s.display_name).get_slice(" ", str(s.display_name).get_slice_count(" ") - 1).to_upper(), s.status_text()])
	out.append("%s  supp %d  moral %d" % [post, int(s.suppression), int(s.morale)])
	if cp == null:
		out.append("no cover")
	else:
		out.append("cover %d%%  %s" % [int(100.0 * battle.cover.protection(cp, threats)),
			"UP TO SHOOT" if s.peeking() else ("hidden" if s.exposed_h() <= 0.05 else "%d cm showing" % int(s.exposed_h() * 100.0))])
	if not full:
		return out
	out.append("seen by %d enemies" % battle.dev.scenarios.exposure(s))
	if s.target != null and is_instance_valid(s.target):
		var how := "straight"
		if s._stand_choice:
			how = "stands up"
		elif s._lean_choice != Vector3.ZERO:
			how = "leans out"
		out.append("target %s  %dm  %s" % [s.target.display_name, int(s.global_position.distance_to(s.target.global_position)), how])
	elif s.suppress_pos != null:
		out.append("suppressing  %dm" % int(s.global_position.distance_to(s.suppress_pos)))
	else:
		out.append("no target  (%d known)" % threats.size())
	out.append("ammo %d+%d" % [s.ammo_mag, s.ammo_reserve])
	var dbg: Dictionary = s.cover_debug
	if not dbg.is_empty():
		out.append("last cover search %.0fs ago: %d options" % [battle.sim_time - float(dbg["time"]), dbg["count"]])
		if dbg["picked"] == null:
			out.append("  none really hid him")
		else:
			out.append("  score %.1f, protection %d%%, %.0fm away" % [dbg["score"], int(100.0 * dbg["prot"]), dbg["dist"]])
			if dbg["skipped"] > 0:
				out.append("  %d better ones failed the ray" % dbg["skipped"])
	return out


## What a side remembers about enemies it cannot see right now.
func _draw_memory(cam: Camera3D, font: Font) -> void:
	var lk: Dictionary = battle.last_known[battle.dev.eyes]
	for e in lk:
		if not is_instance_valid(e) or not e.is_active() or battle.is_visible_to(battle.dev.eyes, e):
			continue
		var age: float = battle.sim_time - float(lk[e]["time"])
		var p: Vector3 = lk[e]["pos"]
		if age > 20.0 or cam.is_position_behind(p):
			continue
		var at := cam.unproject_position(p)
		var c := Color(1.0, 0.75, 0.3, 1.0 - age / 25.0)
		_canvas.draw_arc(at, 9.0, 0.0, TAU, 20, c, 2.0)
		_canvas.draw_string(font, at + Vector2(-3, 4), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, c)
		_canvas.draw_string(font, at + Vector2(13, 4), "%ds ago" % int(age), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, c)


func _draw_minds() -> void:
	var cam: Camera3D = battle.camera_rig.cam
	var font: Font = UiKit.mono()
	if battle.dev.eyes >= 0:
		_draw_memory(cam, font)
	if not show_minds:
		return
	var man = focus_man()
	for s in battle.soldiers:
		if not is_instance_valid(s) or not s.is_alive() or cam.is_position_behind(s.global_position):
			continue
		if cam.global_position.distance_to(s.global_position) > 130.0:
			continue
		_draw_box(font, cam.unproject_position(s.global_position + Vector3(0.0, 1.7, 0.0)), mind_lines(s, s == man), s == man, s.team)
	if man == null or man.cover_debug.is_empty():
		return
	for c in man.cover_debug["top"]:
		if cam.is_position_behind(c[1]):
			continue
		var p := cam.unproject_position(c[1])
		var picked: bool = man.cover_debug["picked"] != null and man.cover_debug["picked"].is_equal_approx(c[1])
		var col := Color(0.4, 1.0, 0.5) if picked else Color(1.0, 0.95, 0.7)
		_canvas.draw_circle(p, 3.0, col)
		_canvas.draw_string(font, p + Vector2(5, 4), "%.1f" % c[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)


func _draw_box(font: Font, at: Vector2, lines: Array, full: bool, team: int) -> void:
	var fs := 12 if full else 10
	var w := 0.0
	for l in lines:
		w = maxf(w, font.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	var h := lines.size() * (fs + 3.0) + 6.0
	var r := Rect2(at.x - w * 0.5 - 5.0, at.y - h, w + 10.0, h)
	_canvas.draw_rect(r, Color(0.04, 0.05, 0.06, 0.86 if full else 0.6))
	_canvas.draw_rect(Rect2(r.position, Vector2(3, h)), Color(0.36, 0.72, 1.0) if team == battle.player_team else Color(0.95, 0.36, 0.28))
	for i in range(lines.size()):
		_canvas.draw_string(font, r.position + Vector2(8, (i + 1) * (fs + 3.0)), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiKit.C_ACCENT if i == 0 else UiKit.C_TEXT)
