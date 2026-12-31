class_name RadialOrderMenu
extends CanvasLayer
## Tactical RMB Radial Order Wheel (Defilade frosted dark-glass aesthetic).
## Hold RMB (>220ms) to open centered at cursor; drag to slice & release RMB (or LMB click)
## to execute; release in center or press ESC to cancel.

signal order_chosen(order_id: String, world_pos: Vector3)
signal cancelled()

const TacticalIcons = preload("res://scripts/ui/tactical_icons.gd")
const BASE_SLICES := StringsEN.RADIAL_ORDERS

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
	if get_parent() != null and "sound" in get_parent() and get_parent().sound != null:
		get_parent().sound.play_ui("click", -10.0)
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


## What the ghosts show while the wheel is open: the slice under the hand, a plain move before that.
func ghost_order() -> String:
	return String(_active_slices()[hovered_idx]["id"]) if hovered_idx >= 0 else "auto_cover"


func update_cursor(mouse_pos: Vector2) -> void:
	if not is_open:
		return
	var d := mouse_pos - center_screen
	var dist := d.length()
	var next_idx := -1
	if dist >= SoldierMoveConfig.RADIAL_INNER_RADIUS:
		var n := BASE_SLICES.size()
		var ang := fposmod(atan2(d.y, d.x) + PI * 0.5 + PI / n, TAU)
		next_idx = clampi(int(floor(ang / (TAU / n))), 0, n - 1)
	if next_idx != hovered_idx:
		hovered_idx = next_idx
		if hovered_idx >= 0 and get_parent() != null and "sound" in get_parent() and get_parent().sound != null:
			get_parent().sound.play_ui("click", -13.0)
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
		arr[arr.size() - 1] = {"id": "occupy", "label": StringsEN.RADIAL_OCCUPY_LABEL, "sub": StringsEN.RADIAL_OCCUPY_SUB, "accent": Color(0.45, 0.82, 0.65)}
	return arr


func _show_ground_marker(pos: Vector3, parent: Node3D) -> void:
	if parent == null:
		return
	if _ground_marker == null or not is_instance_valid(_ground_marker):
		_ground_marker = MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.16
		tm.outer_radius = 0.20
		tm.rings = 24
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
	var font: Font = UiKit.sans()
	var step := TAU / slices.size()

	# Soft outer halo shadow behind the wheel for clean contrast on bright maps
	_canvas.draw_circle(center_screen + Vector2(0, 2.0), r_out + 4.0, Color(0.0, 0.0, 0.0, 0.28 * ease_k))

	# Draw the frosted dark-glass radial wedges with clean tactical SVG icons
	for i in range(slices.size()):
		var a0 := -PI * 0.5 - step * 0.5 + float(i) * step
		var a1 := a0 + step
		var is_hov := (i == hovered_idx)
		var sid: String = str(slices[i]["id"])
		var accent: Color = slices[i]["accent"]
		var bg := Color(0.058, 0.068, 0.080, 0.86)
		if is_hov:
			bg = Color(0.11, 0.13, 0.15, 0.95).lerp(accent, 0.22)
		var pts := PackedVector2Array()
		var segs := 12
		var ro := r_out + (6.0 if is_hov else 0.0)
		for k in range(segs + 1):
			var a := lerpf(a0 + 0.022, a1 - 0.022, float(k) / float(segs))
			pts.append(center_screen + Vector2(cos(a), sin(a)) * ro)
		for k in range(segs, -1, -1):
			var a := lerpf(a0 + 0.022, a1 - 0.022, float(k) / float(segs))
			pts.append(center_screen + Vector2(cos(a), sin(a)) * (r_in + 3.0))
		_canvas.draw_colored_polygon(pts, bg)
		var border_col := accent if is_hov else Color(1.0, 1.0, 1.0, 0.16)
		_canvas.draw_polyline(pts, border_col, 1.8 if is_hov else 1.0, true)

		# Crisp SVG icon + label + sub-label centered in the wedge
		var amid := (a0 + a1) * 0.5
		var r_mid := (r_in + ro) * 0.52
		var p_mid := center_screen + Vector2(cos(amid), sin(amid)) * r_mid
		var icon_col := accent.lightened(0.15) if is_hov else Color(0.92, 0.91, 0.88, 0.94)
		TacticalIcons.draw(_canvas, sid, p_mid + Vector2(0.0, -13.0), 9.5 if is_hov else 8.5, icon_col, true)

		var lbl: String = str(slices[i]["label"])
		var sub: String = str(slices[i]["sub"])
		var sz := font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
		var sub_sz := font.get_string_size(sub, HORIZONTAL_ALIGNMENT_CENTER, -1, 8)
		var txt_col := Color(0.98, 0.97, 0.94) if is_hov else Color(0.88, 0.87, 0.84, 0.92)
		_canvas.draw_string(font, p_mid + Vector2(-sz.x * 0.5, 7.0), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, txt_col)
		_canvas.draw_string(font, p_mid + Vector2(-sub_sz.x * 0.5, 17.0), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, accent if is_hov else Color(0.58, 0.61, 0.65, 0.86))

	# Center cancel / active-preview hub
	_canvas.draw_circle(center_screen, r_in, Color(0.052, 0.060, 0.070, 0.92))
	var hub_border: Color = slices[hovered_idx]["accent"] if hovered_idx >= 0 else Color(1.0, 1.0, 1.0, 0.22)
	_canvas.draw_arc(center_screen, r_in, 0.0, TAU, 32, hub_border, 1.3, true)
	var c_txt := StringsEN.RADIAL_CANCEL if hovered_idx < 0 else str(slices[hovered_idx]["label"])
	var c_sz := font.get_string_size(c_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 9)
	_canvas.draw_string(font, center_screen - Vector2(c_sz.x * 0.5, -3.5), c_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, hub_border.lightened(0.2) if hovered_idx >= 0 else Color(0.72, 0.74, 0.78))
