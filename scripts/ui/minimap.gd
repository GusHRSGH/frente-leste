class_name Minimap
extends Control
## Minimap (bottom right): ground, flags, our men and tanks, the enemies we can see right
## now, and where the camera looks. Click or drag on it to move the camera.
## North is up: x grows to the right, z grows downward.

const SIZE := 152.0
const RES := 160  # pixels of the ground picture per side

var battle
var _tex: ImageTexture
var _half := 150.0
var _dragging := false
var _font: Font
var needs_research := false  # optional config flag: shows "NEEDS RESEARCH" overlay if locked


func _init(b) -> void:
	battle = b


func _ready() -> void:
	_half = battle.MAP_HALF
	_font = UiKit.mono()
	custom_minimum_size = Vector2(SIZE, SIZE)
	size = Vector2(SIZE, SIZE)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_bake()


## The ground picture: terrain colours, lit from the north-west so hills and the ravine show.
func _bake() -> void:
	var img := Image.create(RES, RES, false, Image.FORMAT_RGB8)
	var t = battle.terrain
	var step := _half * 2.0 / RES
	for iy in range(RES):
		for ix in range(RES):
			var x := -_half + (ix + 0.5) * step
			var z := -_half + (iy + 0.5) * step
			var c: Color = t._color(x, z)
			var dh: float = t.height_at(x - 1.5, z - 1.5) - t.height_at(x + 1.5, z + 1.5)
			c = c.lightened(clampf(dh * 0.12, 0.0, 0.4)) if dh > 0.0 else c.darkened(clampf(-dh * 0.12, 0.0, 0.4))
			img.set_pixel(ix, iy, c.lightened(0.15))
	# Houses and barns of the generated maps, as dark roofs.
	if battle.structures != null:
		for b in battle.structures.buildings:
			if b.footprint.size == Vector2.ZERO:
				continue
			var r: Rect2 = b.footprint.grow(0.6)
			for iy in range(maxi(0, floori((r.position.y + _half) / step)), mini(RES, ceili((r.end.y + _half) / step))):
				for ix in range(maxi(0, floori((r.position.x + _half) / step)), mini(RES, ceili((r.end.x + _half) / step))):
					img.set_pixel(ix, iy, Color(0.36, 0.3, 0.24))
	_tex = ImageTexture.create_from_image(img)


func _to_map(p: Vector3) -> Vector2:
	return Vector2((p.x + _half) / (_half * 2.0), (p.z + _half) / (_half * 2.0)) * SIZE


func _to_world(m: Vector2) -> Vector3:
	return Vector3(m.x / SIZE * _half * 2.0 - _half, 0.0, m.y / SIZE * _half * 2.0 - _half)


func _process(_delta: float) -> void:
	var vs := get_viewport_rect().size
	# Upper-right isometric diamond synced to main camera yaw (~45°)
	pivot_offset = Vector2(SIZE * 0.5, SIZE * 0.5)
	var cam_yaw := float(battle.camera_rig.yaw) if (battle != null and battle.camera_rig != null) else 45.0
	rotation = deg_to_rad(cam_yaw)
	scale = Vector2(0.95, 0.95)
	position = Vector2(vs.x - SIZE - 62.0, 96.0)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		if event.pressed:
			_look_at(event.position)
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_look_at(event.position)
		accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		# Right click on the map: send the selected units there.
		battle.command_world(battle.clamp_to_map(_to_world(event.position)), event.shift_pressed)
		accept_event()


func _look_at(m: Vector2) -> void:
	var w := _to_world(Vector2(clampf(m.x, 0.0, SIZE), clampf(m.y, 0.0, SIZE)))
	battle.camera_rig.position = Vector3(w.x, battle.camera_rig.position.y, w.z)


func _draw() -> void:
	# Double crisp diorama diamond border (dark outer slab + crisp thin inner white bezel)
	draw_rect(Rect2(Vector2(-4, -4), Vector2(SIZE + 8, SIZE + 8)), Color(0.055, 0.062, 0.072, 0.94))
	draw_texture_rect(_tex, Rect2(Vector2.ZERO, Vector2(SIZE, SIZE)), false, Color(1, 1, 1, 0.94))
	# Frontline territory tint synced from FrontlineSolver (BLUE / RED)
	if "frontline_solver" in battle and battle.frontline_solver != null:
		var fs = battle.frontline_solver
		if "field_tex" in fs and fs.field_tex != null:
			# Subtle left/right territory overlay from solver field grid
			var g_n: int = int(fs.RES) if "RES" in fs else 0
			if g_n > 0 and "display_field" in fs and fs.display_field.size() == g_n * g_n:
				var stride := maxi(4, g_n / 20)
				var cell_px := SIZE / float(g_n) * float(stride)
				for gz in range(0, g_n, stride):
					for gx in range(0, g_n, stride):
						var fv: float = fs.display_field[gz * g_n + gx]
						if fv > 0.14:
							draw_rect(Rect2(float(gx) / float(g_n) * SIZE, float(gz) / float(g_n) * SIZE, cell_px, cell_px), Color(0.118, 0.420, 1.0, 0.22))
						elif fv < -0.14:
							draw_rect(Rect2(float(gx) / float(g_n) * SIZE, float(gz) / float(g_n) * SIZE, cell_px, cell_px), Color(0.898, 0.145, 0.145, 0.22))
	# Dynamic river spline, bridges & fords rendered cleanly on the diamond minimap
	if "river" in battle and battle.river != null and battle.river.points.size() >= 2:
		var rpts := PackedVector2Array()
		for rp in battle.river.points:
			rpts.append(_to_map(Vector3(rp.x, 0.0, rp.y)))
		draw_polyline(rpts, Color(0.18, 0.36, 0.46, 0.85), maxf(3.0, battle.river.half_width * 2.0 / (_half * 2.0) * SIZE))
		for br in battle.river.bridges:
			var bp: Vector2 = _to_map(Vector3((br["pos"] as Vector2).x, 0.0, (br["pos"] as Vector2).y))
			draw_rect(Rect2(bp - Vector2(4.0, 2.5), Vector2(8.0, 5.0)), Color(0.74, 0.64, 0.48, 0.95))
		for fd in battle.river.fords:
			var fp: Vector2 = _to_map(Vector3((fd["pos"] as Vector2).x, 0.0, (fd["pos"] as Vector2).y))
			draw_circle(fp, 3.2, Color(0.62, 0.68, 0.66, 0.78))
	var me: int = battle.player_team
	var col_me := Color("#1E6BFF").lightened(0.28)
	var col_foe := Color("#E52525").lightened(0.12)
	# Flags.
	if battle.capture != null:
		for f in battle.capture.flags:
			var c: Color = battle.capture.side_color(f.owner)
			var mp := _to_map(f.pos)
			var r: float = f.radius / (_half * 2.0) * SIZE
			draw_arc(mp, r, 0.0, TAU, 24, Color("#E09138") if f.contested() else c, 1.6)
			draw_string(_font, mp + Vector2(-4, 5), f.letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#EAE8E2"))
	# Men: ours always, the enemy only while someone of ours sees him.
	for s in battle.soldiers:
		if not s.is_active():
			continue
		var mine: bool = s.team == me
		if not mine and not (battle.spectator or battle.is_visible_to(me, s)):
			continue
		var c2 := col_me if mine else col_foe
		if mine and s.selected:
			c2 = Color("#E09138")
		draw_rect(Rect2(_to_map(s.global_position) - Vector2(1.5, 1.5), Vector2(3, 3)), c2)
	for t in battle.tanks:
		if not t.is_active():
			continue
		var mine2: bool = t.team == me
		if not mine2 and not (battle.spectator or battle.is_visible_to(me, t)):
			continue
		var c3 := col_me if mine2 else col_foe
		if mine2 and t.selected:
			c3 = Color("#E09138")
		var tp := _to_map(t.global_position)
		draw_rect(Rect2(tp - Vector2(3.5, 3.5), Vector2(7, 7)), c3)
		draw_rect(Rect2(tp - Vector2(3.5, 3.5), Vector2(7, 7)), Color(0, 0, 0, 0.85), false, 1.0)
	# Projected camera frustum trapezoid on ground (exact visible viewport area)
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null:
		var vs := get_viewport_rect().size
		var corners := [Vector2(0, 0), Vector2(vs.x, 0), Vector2(vs.x, vs.y), Vector2(0, vs.y)]
		var poly := PackedVector2Array()
		for sp in corners:
			var ro := cam.project_ray_origin(sp)
			var rd := cam.project_ray_normal(sp)
			if absf(rd.y) > 0.001:
				var t_hit := -ro.y / rd.y
				if t_hit > 0.0 and t_hit < 3000.0:
					var wp := ro + rd * t_hit
					var mp2 := _to_map(wp)
					mp2.x = clampf(mp2.x, 0.0, SIZE)
					mp2.y = clampf(mp2.y, 0.0, SIZE)
					poly.append(mp2)
		if poly.size() == 4:
			poly.append(poly[0])
			draw_polyline(poly, Color(0.95, 0.94, 0.90, 0.88), 1.3)
	# Crisp double inner border
	draw_rect(Rect2(Vector2.ZERO, Vector2(SIZE, SIZE)), Color(1.0, 1.0, 1.0, 0.24), false, 1.2)
	draw_rect(Rect2(Vector2(-3, -3), Vector2(SIZE + 6, SIZE + 6)), Color(0.06, 0.07, 0.08, 0.95), false, 2.0)
	if needs_research:
		draw_rect(Rect2(Vector2.ZERO, Vector2(SIZE, SIZE)), Color(0.06, 0.07, 0.08, 0.72))
		draw_string(_font, Vector2(22, SIZE * 0.5 + 4), "NEEDS RESEARCH", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#8E9299"))
