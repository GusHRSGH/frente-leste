class_name Minimap
extends Control
## Tactical diamond minimap (top-right): high-definition topographic terrain with contour lines,
## roads, buildings, smooth GPU-synced continuous frontline texture, directional tank markers,
## upright sector labels, combat pings, and projected camera frustum.
## Click or drag LMB to pan camera; RMB sends selected units directly.

const SIZE := 164.0
const RES := 224  # crisp topographic resolution per side
const FL_REFRESH_S := 0.22

var battle
var _tex: ImageTexture
var _fl_img: Image = null
var _fl_tex: ImageTexture = null
var _fl_acc := 0.0
var _half := 150.0
var _dragging := false
var _font: Font
var _pings: Array = []  # [{pos: Vector3, col: Color, age: float, dur: float}]
var _pulse_t := 0.0
var needs_research := false


func _init(b) -> void:
	battle = b


func _ready() -> void:
	_half = battle.MAP_HALF
	_font = UiKit.mono()
	custom_minimum_size = Vector2(SIZE, SIZE)
	size = Vector2(SIZE, SIZE)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_bake()
	_refresh_frontline_tex()


func ping(world_pos: Vector3, col := Color(1.0, 0.78, 0.32, 0.95), duration := 0.85) -> void:
	_pings.append({"pos": world_pos, "col": col, "age": 0.0, "dur": duration})
	if _pings.size() > 18:
		_pings.pop_front()


## Topographic terrain map: directional relief shading, subtle elevation contours, roads and roofs.
func _bake() -> void:
	var img := Image.create(RES, RES, false, Image.FORMAT_RGB8)
	var t = battle.terrain
	var road_net = t.road_net if (t != null and "road_net" in t) else null
	var is_win: bool = t != null and t.blueprint != null and str(t.blueprint.params.get("biome", "")) == "WINTER"
	var step := _half * 2.0 / float(RES)
	for iy in range(RES):
		var z := -_half + (float(iy) + 0.5) * step
		for ix in range(RES):
			var x := -_half + (float(ix) + 0.5) * step
			var c: Color = t._color(x, z)
			if is_win:
				# Crisp winter topographic snowfield palette with contrasting dark frozen-mud roads!
				var rw_m: float = t.road_coverage(x, z)
				c = Color(0.76, 0.82, 0.89).lerp(Color(0.38, 0.33, 0.28), clampf(rw_m * 0.92, 0.0, 0.92))
			var h: float = t.height_at(x, z)
			var dh: float = t.height_at(x - 1.6, z - 1.6) - t.height_at(x + 1.6, z + 1.6)
			c = c.lightened(clampf(dh * 0.14, 0.0, 0.36)) if dh > 0.0 else c.darkened(clampf(-dh * 0.14, 0.0, 0.36))
			# Subtle military topographic contour lines every 2.5m elevation
			var cf := fposmod(h, 2.5)
			if cf < 0.11 or cf > 2.39:
				c = c.darkened(0.11)
			# Crisp roads overlaid from RoadNetwork
			if road_net != null:
				var rd: float = road_net.distance_to_road(Vector2(x, z), RoadNetwork.Level.SECONDARY)
				if rd < 2.2:
					c = c.lerp(Color(0.42, 0.37, 0.31) if is_win else Color(0.58, 0.53, 0.42), 0.58)
			img.set_pixel(ix, iy, c.lightened(0.06 if is_win else 0.10))
	# Buildings with dark crisp roof edge
	if battle.structures != null:
		for b in battle.structures.buildings:
			if b.footprint.size == Vector2.ZERO:
				continue
			var r: Rect2 = b.footprint.grow(0.55)
			var y0 := maxi(0, floori((r.position.y + _half) / step))
			var y1 := mini(RES, ceili((r.end.y + _half) / step))
			var x0 := maxi(0, floori((r.position.x + _half) / step))
			var x1 := mini(RES, ceili((r.end.x + _half) / step))
			for iy in range(y0, y1):
				for ix in range(x0, x1):
					var is_edge := (ix == x0 or ix == x1 - 1 or iy == y0 or iy == y1 - 1)
					img.set_pixel(ix, iy, Color(0.16, 0.14, 0.12) if is_edge else Color(0.42, 0.34, 0.27))
	_tex = ImageTexture.create_from_image(img)


## Builds a smooth high-res RGBA texture from FrontlineSolver (no blocky squares!):
## soft translucent BLUE/RED territory tint + crisp continuous luminous frontline edge.
func _refresh_frontline_tex() -> void:
	if battle == null or battle.frontline_overlay == null:
		return
	var fo: FrontlineOverlay = battle.frontline_overlay
	if fo.solver == null or fo.solver.display_field.is_empty():
		return
	var solver: FrontlineSolver = fo.solver
	var g_n: int = solver.res
	if g_n <= 1 or solver.display_field.size() != g_n * g_n:
		return
	if _fl_img == null or _fl_img.get_width() != g_n:
		_fl_img = Image.create(g_n, g_n, false, Image.FORMAT_RGBA8)
	var thr: float = fo.config.frontline_threshold if fo.config != null else 0.16
	var col_b: Color = fo.config.blue_color if fo.config != null else Color("#1E6BFF")
	var col_r: Color = fo.config.red_color if fo.config != null else Color("#E52525")
	var rim_b := Color(0.65, 0.90, 1.0)
	var rim_r := Color(1.0, 0.70, 0.68)
	var field := solver.display_field
	var cont := solver.contested_field
	var band := 0.055
	for gz in range(g_n):
		var row := gz * g_n
		for gx in range(g_n):
			var fv: float = field[row + gx]
			var d := absf(fv) - thr
			if d < -band:
				_fl_img.set_pixel(gx, gz, Color(0, 0, 0, 0))
				continue
			var is_blue := fv >= 0.0
			var base_c := col_b if is_blue else col_r
			var rim_c := rim_b if is_blue else rim_r
			var inside := clampf((d + band * 0.5) / band, 0.0, 1.0)
			var edge := 1.0 - clampf(absf(d) / (band * 0.78), 0.0, 1.0)
			var c_val: float = cont[row + gx] if row + gx < cont.size() else 0.0
			var rgb := base_c.lerp(rim_c, edge * 0.85)
			var alpha := inside * 0.25 + edge * (0.72 + c_val * 0.18)
			_fl_img.set_pixel(gx, gz, Color(rgb.r, rgb.g, rgb.b, clampf(alpha, 0.0, 0.92)))
	if _fl_tex == null:
		_fl_tex = ImageTexture.create_from_image(_fl_img)
	else:
		_fl_tex.update(_fl_img)


func _to_map(p: Vector3) -> Vector2:
	return Vector2((p.x + _half) / (_half * 2.0), (p.z + _half) / (_half * 2.0)) * SIZE


func _to_world(m: Vector2) -> Vector3:
	return Vector3(m.x / SIZE * _half * 2.0 - _half, 0.0, m.y / SIZE * _half * 2.0 - _half)


func _process(delta: float) -> void:
	var rdt := delta / maxf(Engine.time_scale, 0.01)
	_pulse_t += rdt
	_fl_acc += rdt
	if _fl_acc >= FL_REFRESH_S:
		_fl_acc = 0.0
		_refresh_frontline_tex()
	# Advance & prune combat pings
	if not _pings.is_empty():
		var keep: Array = []
		for pg in _pings:
			pg["age"] = float(pg["age"]) + rdt
			if float(pg["age"]) < float(pg["dur"]):
				keep.append(pg)
		_pings = keep
	var vs := get_viewport_rect().size
	pivot_offset = Vector2(SIZE * 0.5, SIZE * 0.5)
	var cam_yaw := float(battle.camera_rig.yaw) if (battle != null and battle.camera_rig != null) else 45.0
	rotation = deg_to_rad(cam_yaw)
	scale = Vector2(0.95, 0.95)
	position = Vector2(vs.x - SIZE - 42.0, 74.0)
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
		battle.move_order(battle.clamp_to_map(_to_world(event.position)), event.shift_pressed)
		accept_event()


func _look_at(m: Vector2) -> void:
	var w := _to_world(Vector2(clampf(m.x, 0.0, SIZE), clampf(m.y, 0.0, SIZE)))
	battle.camera_rig.glide_to(w)


## Draws upright screen-aligned text inside the rotated diamond minimap.
func _draw_upright_text(pos: Vector2, txt: String, font_size: int, col: Color) -> void:
	var sz := _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
	draw_set_transform(pos, -rotation, Vector2.ONE)
	draw_string(_font, Vector2(-sz.x * 0.5 + 1.0, sz.y * 0.32 + 1.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0, 0, 0, 0.85))
	draw_string(_font, Vector2(-sz.x * 0.5, sz.y * 0.32), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw() -> void:
	# Outer tactical slab shadow + double diorama bezel
	draw_rect(Rect2(Vector2(-5, -5), Vector2(SIZE + 10, SIZE + 10)), Color(0.048, 0.055, 0.066, 0.95))
	draw_texture_rect(_tex, Rect2(Vector2.ZERO, Vector2(SIZE, SIZE)), false, Color(1, 1, 1, 0.96))

	# Smooth bilinear Frontline overlay texture (exact match to 3D continuous frontline!)
	if _fl_tex != null:
		draw_texture_rect(_fl_tex, Rect2(Vector2.ZERO, Vector2(SIZE, SIZE)), false, Color(1, 1, 1, 0.92))

	# Subtle tactical grid hairlines (3x3 reference grid)
	for gi: int in [1, 2]:
		var gpos: float = SIZE * float(gi) / 3.0
		draw_line(Vector2(gpos, 0.0), Vector2(gpos, SIZE), Color(1.0, 1.0, 1.0, 0.06), 1.0)
		draw_line(Vector2(0.0, gpos), Vector2(SIZE, gpos), Color(1.0, 1.0, 1.0, 0.06), 1.0)

	# Dynamic river spline, bridges & fords
	if "river" in battle and battle.river != null and battle.river.points.size() >= 2:
		var rpts := PackedVector2Array()
		for rp in battle.river.points:
			rpts.append(_to_map(Vector3(rp.x, 0.0, rp.y)))
		var rw := maxf(3.2, battle.river.half_width * 2.0 / (_half * 2.0) * SIZE)
		draw_polyline(rpts, Color(0.12, 0.24, 0.32, 0.90), rw + 1.4, true)
		draw_polyline(rpts, Color(0.22, 0.44, 0.56, 0.88), rw, true)
		for br in battle.river.bridges:
			var bp: Vector2 = _to_map(Vector3((br["pos"] as Vector2).x, 0.0, (br["pos"] as Vector2).y))
			draw_rect(Rect2(bp - Vector2(4.2, 2.6), Vector2(8.4, 5.2)), Color(0.76, 0.66, 0.48, 0.96))
		for fd in battle.river.fords:
			var fp: Vector2 = _to_map(Vector3((fd["pos"] as Vector2).x, 0.0, (fd["pos"] as Vector2).y))
			draw_circle(fp, 3.0, Color(0.62, 0.70, 0.68, 0.80))

	var me: int = battle.player_team
	var col_me := Color("#1E6BFF").lightened(0.25)
	var col_foe := Color("#E52525").lightened(0.14)
	var col_sel := Color("#E09138").lightened(0.10)

	# Capture flags with contested pulse & upright letters
	if battle.capture != null:
		for f in battle.capture.flags:
			var c: Color = battle.capture.side_color(f.owner)
			var mp := _to_map(f.pos)
			var r: float = clampf(f.radius / (_half * 2.0) * SIZE, 7.5, 20.0)
			var is_cont: bool = f.contested()
			var ring_col := Color("#E09138") if is_cont else c
			if is_cont:
				var pr := r + 2.0 + sin(_pulse_t * 6.5) * 2.0
				draw_arc(mp, pr, 0.0, TAU, 24, Color(0.95, 0.62, 0.20, 0.45), 1.4, true)
			draw_circle(mp, r, Color(ring_col.r, ring_col.g, ring_col.b, 0.14))
			draw_arc(mp, r, 0.0, TAU, 28, ring_col, 1.8, true)
			_draw_upright_text(mp, f.letter, 11, Color("#EAE8E2"))

	# Infantry dots with crisp dark halo for instant readability over bright fields
	for s in battle.soldiers:
		if not s.is_active():
			continue
		var mine: bool = s.team == me
		if not mine and not (battle.spectator or battle.is_visible_to(me, s)):
			continue
		var c2: Color = col_sel if (mine and s.selected) else ((col_me if s.cmdr == 0 else Skirmish.COLOURS[s.cmdr]) if mine else col_foe)
		var sp := _to_map(s.global_position)
		draw_circle(sp, 2.3, Color(0.0, 0.0, 0.0, 0.72))
		draw_circle(sp, 1.6, c2)

	# Directional tank markers: oriented hull box + live turret gun barrel line!
	for t in battle.tanks:
		if not t.is_active():
			continue
		var mine2: bool = t.team == me
		if not mine2 and not (battle.spectator or battle.is_visible_to(me, t)):
			continue
		var c3: Color = col_sel if (mine2 and t.selected) else ((col_me if t.cmdr == 0 else Skirmish.COLOURS[t.cmdr]) if mine2 else col_foe)
		var tp := _to_map(t.global_position)
		var hf: Vector3 = t.hull_forward()
		var hd := Vector2(hf.x, hf.z)
		if hd.length_squared() < 0.001:
			hd = Vector2(0.0, -1.0)
		else:
			hd = hd.normalized()
		var hp := Vector2(-hd.y, hd.x)
		var poly := PackedVector2Array([
			tp + hd * 4.6 - hp * 3.0,
			tp + hd * 4.6 + hp * 3.0,
			tp - hd * 4.6 + hp * 3.0,
			tp - hd * 4.6 - hp * 3.0,
		])
		var outline := poly.duplicate()
		outline.append(poly[0])
		draw_colored_polygon(poly, c3)
		draw_polyline(outline, Color(0.0, 0.0, 0.0, 0.90), 1.2, true)
		var tf: Vector3 = t.turret_forward()
		var td := Vector2(tf.x, tf.z)
		if td.length_squared() > 0.001:
			td = td.normalized()
			draw_line(tp, tp + td * 7.8, Color(0.0, 0.0, 0.0, 0.85), 2.6)
			draw_line(tp, tp + td * 7.4, c3.lightened(0.35), 1.4)

	# Animated combat pings (tank cannon shots, penetrations, ricochets, knockouts)
	for pg in _pings:
		var k: float = clampf(float(pg["age"]) / maxf(float(pg["dur"]), 0.05), 0.0, 1.0)
		var mp3 := _to_map(pg["pos"])
		var pcol: Color = pg["col"]
		pcol.a *= (1.0 - k) * (1.0 - k)
		var prad := lerpf(3.0, 15.0, k)
		draw_arc(mp3, prad, 0.0, TAU, 24, pcol, 1.6, true)

	# Projected camera frustum trapezoid on ground (exact visible viewport area)
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null:
		var vs := get_viewport_rect().size
		var corners := [Vector2(0, 0), Vector2(vs.x, 0), Vector2(vs.x, vs.y), Vector2(0, vs.y)]
		var poly_cam := PackedVector2Array()
		for sp_c in corners:
			var ro := cam.project_ray_origin(sp_c)
			var rd := cam.project_ray_normal(sp_c)
			if absf(rd.y) > 0.001:
				var t_hit := -ro.y / rd.y
				if t_hit > 0.0 and t_hit < 3000.0:
					var wp := ro + rd * t_hit
					var mp2 := _to_map(wp)
					mp2.x = clampf(mp2.x, 0.0, SIZE)
					mp2.y = clampf(mp2.y, 0.0, SIZE)
					poly_cam.append(mp2)
		if poly_cam.size() == 4:
			poly_cam.append(poly_cam[0])
			draw_polyline(poly_cam, Color(0.0, 0.0, 0.0, 0.45), 2.4, true)
			draw_polyline(poly_cam, Color(0.95, 0.94, 0.90, 0.90), 1.2, true)

	# North indicator (upright at map-north top edge)
	_draw_upright_text(Vector2(SIZE * 0.5, 9.0), "N", 10, Color("#E09138"))

	# Crisp double diorama frame
	draw_rect(Rect2(Vector2.ZERO, Vector2(SIZE, SIZE)), Color(1.0, 1.0, 1.0, 0.28), false, 1.2)
	draw_rect(Rect2(Vector2(-3.5, -3.5), Vector2(SIZE + 7, SIZE + 7)), Color(0.05, 0.06, 0.07, 0.96), false, 2.2)
	if needs_research:
		draw_rect(Rect2(Vector2.ZERO, Vector2(SIZE, SIZE)), Color(0.06, 0.07, 0.08, 0.72))
		_draw_upright_text(Vector2(SIZE * 0.5, SIZE * 0.5), "NEEDS RESEARCH", 10, Color("#8E9299"))
