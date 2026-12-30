class_name SoldierHeadTags
extends CanvasLayer
## Over the heads: only what matters. A small symbol while a man is wounded, in panic, falling
## back, out of ammunition, pinned, suppressed or reloading; nothing over a man who is fine.
## His name shows with the mouse on him, when he is the only one selected, or from very close.

const TacticalIcons = preload("res://scripts/ui/tactical_icons.gd")

const NAME_DIST := 32.0
const C_BAD := Color(0.94, 0.34, 0.28)
const C_WARN := Color(0.95, 0.70, 0.28)

var battle = null
var _canvas: Control
var _name_cache: Dictionary = {}
var _redraw_acc := 0.0


func _ready() -> void:
	layer = 2
	process_mode = Node.PROCESS_MODE_ALWAYS
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_on_draw)
	add_child(_canvas)


func _process(delta: float) -> void:
	if battle == null or not is_instance_valid(battle):
		return
	visible = not battle.background and battle.camera_rig != null and float(battle.camera_rig.distance) <= SoldierMoveConfig.HEAD_TAG_MAX_CAM_DIST
	if visible:
		_redraw_acc += delta
		if _redraw_acc >= 0.033:
			_redraw_acc = 0.0
			_canvas.queue_redraw()


func _short_name(s) -> String:
	var id: int = s.get_instance_id()
	if _name_cache.has(id):
		return str(_name_cache[id])
	var full := str(s.display_name).strip_edges() if "display_name" in s else ""
	var res := StringsEN.TAG_SOLDIER_FALLBACK
	if full != "":
		var parts := full.split(" ", false)
		res = "%s %s" % [parts[0], parts[parts.size() - 1]] if parts.size() >= 2 else full
	_name_cache[id] = res
	return res


## What is wrong with him: {id, color, minor}, or {} when nothing is.
static func trouble(s) -> Dictionary:
	if s.state == s.State.DOWN:
		return {"id": "wounded", "color": C_BAD}
	if s.state == s.State.PANIC:
		return {"id": "panic", "color": C_BAD}
	if s.state == s.State.RETREATING:
		return {"id": "retreat", "color": C_WARN}
	if s.total_ammo() <= 0 and s.role != "medic":
		return {"id": "ammo", "color": C_BAD}
	if s.is_pinned():
		return {"id": "pinned", "color": C_BAD}
	if s.suppression > 35.0:
		return {"id": "pinned", "color": C_WARN}
	if s.wounded:
		return {"id": "wounded", "color": C_WARN, "minor": true}
	if s.reload_timer > 0.0:
		return {"id": "reload", "color": C_WARN, "minor": true}
	return {}


## Clean military-tactical SVG symbol inside a soft frosted-glass medallion.
static func draw_mark(on: CanvasItem, c: Vector2, r: float, mark: Dictionary, a: float, disc := true) -> void:
	var col: Color = Color(mark["color"], a)
	if disc:
		var rad := r * 1.65
		on.draw_circle(c + Vector2(0, 1.4), rad, Color(0.0, 0.0, 0.0, 0.42 * a))
		on.draw_circle(c, rad, Color(0.055, 0.064, 0.076, 0.84 * a))
		on.draw_arc(c, rad, 0.0, TAU, 24, Color(col, 0.82 * a), 1.15, true)
	var id := str(mark["id"])
	if not TacticalIcons.draw(on, id, c, r * 0.92, col, true):
		OrderCursor.glyph(on, id, c, r * 0.85, col)


func _on_draw() -> void:
	if battle == null or battle.camera_rig == null or battle.camera_rig.cam == null:
		return
	var cam: Camera3D = battle.camera_rig.cam
	var cam_dist: float = float(battle.camera_rig.distance)
	var a := 1.0 - smoothstep(SoldierMoveConfig.HEAD_TAG_FADE_START, SoldierMoveConfig.HEAD_TAG_MAX_CAM_DIST, cam_dist)
	if a <= 0.02:
		return
	var font: Font = UiKit.sans()
	var vp := _canvas.get_viewport_rect()
	var mouse := _canvas.get_local_mouse_position()
	var on_ui: bool = _canvas.get_viewport().gui_get_hovered_control() != null
	var r := clampf(6.0 * 60.0 / cam_dist, 5.0, 8.0)
	var hovered = null
	var best := 24.0
	var men: Array = []
	for s in battle.soldiers:
		if not is_instance_valid(s) or not (s.is_active() or s.is_down()):
			continue
		if not s.visible or s.riding_vehicle != null or s.manned_gun != null:
			continue
		var hostile: bool = s.team != battle.player_team
		if hostile and (not s.seen or not s.visible or not s.is_active() or cam_dist > 85.0):
			continue
		var h_off: float = SoldierMoveConfig.HEAD_TAG_HEIGHT_OFFSET
		if "posture" in s and s.posture == s.Posture.PRONE:
			h_off = 0.68
		elif "posture" in s and s.posture == s.Posture.CROUCH:
			h_off = 1.38
		var head: Vector3 = s.global_position + Vector3(0.0, h_off, 0.0)
		if cam.is_position_behind(head):
			continue
		var p := cam.unproject_position(head)
		if not vp.has_point(p):
			continue
		if hostile:
			# Crisp downward hostile chevron with dark outline
			var tip := p - Vector2(0, 8)
			var chevron := PackedVector2Array([tip + Vector2(-4.8, -4.6), tip, tip + Vector2(4.8, -4.6)])
			_canvas.draw_polyline(chevron, Color(0.05, 0.025, 0.02, 0.85 * a), 4.0, true)
			_canvas.draw_polyline(chevron, Color(0.96, 0.38, 0.30, a), 2.0, true)
			continue
		if s.selected or cam_dist < 65.0:
			var pos := p - Vector2(0, 4)
			var rad_o := 4.4 if s.selected else 3.0
			var core_c := Color(0.95, 0.72, 0.28, a) if s.selected else (Color(0.56, 0.84, 0.98, 0.92 * a) if s.cmdr == 0 else Color(Skirmish.COLOURS[s.cmdr], 0.92 * a))
			_canvas.draw_circle(pos + Vector2(0, 0.8), rad_o, Color(0.02, 0.03, 0.04, 0.75 * a))
			_canvas.draw_circle(pos, rad_o - 1.4, core_c)
			if s.selected:
				_canvas.draw_arc(pos, rad_o + 1.4, 0.0, TAU, 16, Color(0.95, 0.72, 0.28, 0.55 * a), 1.0, true)
		if s.cmdr != 0:
			continue  # an ally's man is his own business
		men.append([s, p])
		var d := p.distance_to(mouse)
		if d < best and not on_ui:
			best = d
			hovered = s
	var taken: Array = []
	for m in men:
		var s = m[0]
		var top: Vector2 = m[1] - Vector2(0, 11)
		var mark := trouble(s)
		# Seen from higher up, only the serious things, or those of the men selected.
		if not mark.is_empty() and (cam_dist < 60.0 or s.selected or not mark.has("minor")):
			draw_mark(_canvas, top - Vector2(0, r * 1.6), r, mark, a)
			top.y -= r * 3.4
		if s != hovered and not (s.selected and battle.selected.size() == 1) and cam_dist > NAME_DIST:
			continue
		var nm := _short_name(s)
		var w := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var box := Rect2(top.x - w * 0.5 - 5, top.y - 16, w + 10, 16)
		if s != hovered and taken.any(func(q): return (q as Rect2).intersects(box)):
			continue
		taken.append(box)
		_canvas.draw_rect(Rect2(box.position + Vector2(0, 1.5), box.size), Color(0.0, 0.0, 0.0, 0.36))
		_canvas.draw_rect(box, Color(0.055, 0.064, 0.076, 0.84))
		_canvas.draw_rect(box, Color(0.94, 0.63, 0.25, 0.65) if s.selected else Color(1.0, 1.0, 1.0, 0.16), false, 1.0)
		_canvas.draw_string(font, Vector2(box.position.x + 5, box.end.y - 4), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.95, 0.68, 0.28) if s.selected else Color(0.93, 0.92, 0.89))
