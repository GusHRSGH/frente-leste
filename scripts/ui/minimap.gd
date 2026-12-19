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
	# Upper-right tilted 45° isometric diamond matching the telephoto board angle
	pivot_offset = Vector2(SIZE * 0.5, SIZE * 0.5)
	rotation = deg_to_rad(45.0)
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
	draw_rect(Rect2(Vector2(-3, -3), Vector2(SIZE + 6, SIZE + 6)), Color(0.05, 0.05, 0.04, 0.85))
	draw_texture_rect(_tex, Rect2(Vector2.ZERO, Vector2(SIZE, SIZE)), false, Color(1, 1, 1, 0.92))
	var me: int = battle.player_team
	var col_me := Color(0.55, 0.85, 1.0)
	var col_foe := Color(1.0, 0.35, 0.28)
	# Flags.
	if battle.capture != null:
		for f in battle.capture.flags:
			var c: Color = battle.capture.side_color(f.owner)
			var mp := _to_map(f.pos)
			var r: float = f.radius / (_half * 2.0) * SIZE
			draw_arc(mp, r, 0.0, TAU, 24, Color(1.0, 0.8, 0.2) if f.contested() else c, 1.5)
			draw_string(_font, mp + Vector2(-4, 5), f.letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, c)
	# Men: ours always, the enemy only while someone of ours sees him.
	for s in battle.soldiers:
		if not s.is_active():
			continue
		var mine: bool = s.team == me
		if not mine and not (battle.spectator or battle.is_visible_to(me, s)):
			continue
		var c2 := col_me if mine else col_foe
		if mine and s.selected:
			c2 = Color(1.0, 1.0, 0.6)
		draw_rect(Rect2(_to_map(s.global_position) - Vector2(1.5, 1.5), Vector2(3, 3)), c2)
	for t in battle.tanks:
		if not t.is_active():
			continue
		var mine2: bool = t.team == me
		if not mine2 and not (battle.spectator or battle.is_visible_to(me, t)):
			continue
		var c3 := col_me if mine2 else col_foe
		if mine2 and t.selected:
			c3 = Color(1.0, 1.0, 0.6)
		var tp := _to_map(t.global_position)
		draw_rect(Rect2(tp - Vector2(4, 4), Vector2(8, 8)), c3)
		draw_rect(Rect2(tp - Vector2(4, 4), Vector2(8, 8)), Color(0, 0, 0, 0.8), false, 1.0)
	# The camera: where it is and which way it looks.
	var rig = battle.camera_rig
	var cp := _to_map(rig.position)
	var y := deg_to_rad(rig.yaw)
	var fwd := Vector2(-sin(y), -cos(y))
	var span := clampf(rig.distance * 1.1, 20.0, 260.0) / (_half * 2.0) * SIZE
	var right := Vector2(fwd.y, -fwd.x)
	var a := cp - fwd * span * 0.5
	var pts := PackedVector2Array([a - right * span * 0.45, a + right * span * 0.45, cp + fwd * span * 0.6 + right * span * 0.8, cp + fwd * span * 0.6 - right * span * 0.8, a - right * span * 0.45])
	draw_polyline(pts, Color(1, 1, 1, 0.75), 1.2)
	draw_rect(Rect2(Vector2.ZERO, Vector2(SIZE, SIZE)), Color(0.8, 0.75, 0.55, 0.6), false, 1.0)
