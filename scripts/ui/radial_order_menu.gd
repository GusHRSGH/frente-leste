class_name RadialOrderMenu
extends CanvasLayer
## Tactical RMB Radial Order Wheel (Defilade frosted dark-glass aesthetic).
## Hold RMB (>140ms) to open centered at cursor; drag to slice & release RMB (or LMB click)
## to execute; release in center or press ESC to cancel.

signal order_chosen(order_id: String, world_pos: Vector3)
signal cancelled()

const BASE_SLICES := [
	{"id": "auto_cover", "label": "AUTO COVER", "sub": "COBERTURA", "accent": Color(0.35, 0.76, 0.44)},
	{"id": "attack",     "label": "ATACAR",     "sub": "ASSALTO",   "accent": Color(0.88, 0.34, 0.28)},
	{"id": "sprint",     "label": "SPRINT",     "sub": "RÁPIDO",    "accent": Color(0.92, 0.62, 0.24)},
	{"id": "tactical",   "label": "TÁTICO",     "sub": "LENTO",     "accent": Color(0.78, 0.82, 0.88)},
	{"id": "defend",     "label": "DEFENDER",   "sub": "MANTER",    "accent": Color(0.34, 0.66, 0.96)},
	{"id": "retreat",    "label": "RECUAR",     "sub": "FLANQUEAR", "accent": Color(0.75, 0.56, 0.88)},
]

var is_open := false
var center_screen := Vector2.ZERO
var target_world := Vector3.ZERO
var hovered_idx := -1
var _over_building := false
var _open_anim := 0.0
var _canvas: Control
var _ground_marker: MeshInstance3D = null


func _ready() -> void:
	layer = 85
	process_mode = Node.PROCESS_MODE_ALWAYS
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_on_draw)
	add_child(_canvas)
	visible = false


func open_at(screen_pos: Vector2, world_pos: Vector3, over_building := false, world_parent: Node3D = null) -> void:
	center_screen = screen_pos
	target_world = world_pos
	_over_building = over_building
	hovered_idx = -1
	_open_anim = 0.0
	is_open = true
	visible = true
	_show_ground_marker(world_pos, world_parent)
	_canvas.queue_redraw()


func close_cancel() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	_hide_ground_marker()
	cancelled.emit()


func confirm_current() -> bool:
	if not is_open:
		return false
	var chosen := hovered_idx
	is_open = false
	visible = false
	_hide_ground_marker()
	if chosen < 0:
		cancelled.emit()
		return false
	var slices := _active_slices()
	var oid: String = str(slices[chosen]["id"])
	order_chosen.emit(oid, target_world)
	return true


func update_cursor(mouse_pos: Vector2) -> void:
	if not is_open:
		return
	var d := mouse_pos - center_screen
	var dist := d.length()
	var next_idx := -1
	if dist >= SoldierMoveConfig.RADIAL_INNER_RADIUS:
		var ang := fposmod(atan2(d.y, d.x) + PI * 0.5 + PI / 6.0, TAU)
		next_idx = clampi(int(floor(ang / (TAU / 6.0))), 0, 5)
	if next_idx != hovered_idx:
		hovered_idx = next_idx
		_canvas.queue_redraw()


func _process(delta: float) -> void:
	if not is_open:
		return
	var rdt := delta / maxf(Engine.time_scale, 0.01)
	if _open_anim < 1.0:
		_open_anim = minf(1.0, _open_anim + rdt * 9.5)
		_canvas.queue_redraw()


func _active_slices() -> Array:
	var arr := BASE_SLICES.duplicate(true)
	if _over_building:
		arr[5] = {"id": "occupy", "label": "OCUPAR", "sub": "PRÉDIO", "accent": Color(0.45, 0.82, 0.65)}
	return arr


func _show_ground_marker(pos: Vector3, parent: Node3D) -> void:
	if parent == null:
		return
	if _ground_marker == null or not is_instance_valid(_ground_marker):
		_ground_marker = MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.55
		tm.outer_radius = 0.72
		tm.rings = 16
		tm.ring_segments = 6
		_ground_marker.mesh = tm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.92, 0.64, 0.24, 0.85)
		mat.no_depth_test = true
		_ground_marker.material_override = mat
		_ground_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(_ground_marker)
	_ground_marker.global_position = pos + Vector3(0.0, 0.12, 0.0)
	_ground_marker.visible = true


func _hide_ground_marker() -> void:
	if _ground_marker != null and is_instance_valid(_ground_marker):
		_ground_marker.visible = false


func _on_draw() -> void:
	if not is_open:
		return
	var ease_k := 1.0 - pow(1.0 - _open_anim, 3.0)
	var r_in := SoldierMoveConfig.RADIAL_INNER_RADIUS * ease_k
	var r_out := SoldierMoveConfig.RADIAL_OUTER_RADIUS * ease_k
	var slices := _active_slices()
	var font := ThemeDB.fallback_font
	var step := TAU / 6.0

	# Draw 6 frosted dark-glass radial wedges
	for i in range(6):
		var a0 := -PI * 0.5 - step * 0.5 + float(i) * step
		var a1 := a0 + step
		var is_hov := (i == hovered_idx)
		var accent: Color = slices[i]["accent"]
		var bg := Color(0.067, 0.075, 0.086, 0.82)
		if is_hov:
			bg = Color(0.12, 0.14, 0.16, 0.92).lerp(accent, 0.24)
		var pts := PackedVector2Array()
		var segs := 10
		for k in range(segs + 1):
			var a := lerpf(a0 + 0.025, a1 - 0.025, float(k) / float(segs))
			pts.append(center_screen + Vector2(cos(a), sin(a)) * (r_out + (6.0 if is_hov else 0.0)))
		for k in range(segs, -1, -1):
			var a := lerpf(a0 + 0.025, a1 - 0.025, float(k) / float(segs))
			pts.append(center_screen + Vector2(cos(a), sin(a)) * (r_in + 3.0))
		_canvas.draw_colored_polygon(pts, bg)
		var border_col := accent if is_hov else Color(1.0, 1.0, 1.0, 0.18)
		_canvas.draw_polyline(pts, border_col, 1.8 if is_hov else 1.0, true)

		# Slice label + sub-label
		var amid := (a0 + a1) * 0.5
		var r_txt := (r_in + r_out) * 0.52
		var p_txt := center_screen + Vector2(cos(amid), sin(amid)) * r_txt
		var lbl: String = str(slices[i]["label"])
		var sub: String = str(slices[i]["sub"])
		var sz := font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_CENTER, -1, 11)
		var sub_sz := font.get_string_size(sub, HORIZONTAL_ALIGNMENT_CENTER, -1, 9)
		var txt_col := Color(0.98, 0.97, 0.94) if is_hov else Color(0.86, 0.85, 0.82, 0.92)
		_canvas.draw_string(font, p_txt - Vector2(sz.x * 0.5, 0.0), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, txt_col)
		_canvas.draw_string(font, p_txt - Vector2(sub_sz.x * 0.5, -12.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, accent if is_hov else Color(0.58, 0.60, 0.64, 0.85))

	# Center cancel hub
	_canvas.draw_circle(center_screen, r_in, Color(0.055, 0.062, 0.072, 0.88))
	_canvas.draw_arc(center_screen, r_in, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, 0.22), 1.2, true)
	var c_txt := "CANCELAR" if hovered_idx < 0 else str(slices[hovered_idx]["label"])
	var c_sz := font.get_string_size(c_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 9)
	_canvas.draw_string(font, center_screen - Vector2(c_sz.x * 0.5, -3.5), c_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.72, 0.74, 0.78))
