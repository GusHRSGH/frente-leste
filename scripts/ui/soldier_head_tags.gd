class_name SoldierHeadTags
extends CanvasLayer
## Minimalist fixed-pixel-size overhead soldier UI ("PVT. MULLER · RECARREGANDO").
## Replaces oversized 3D billboard texts with a crisp frosted dark-glass pill above each helmet,
## automatically fading out in strategic zoom-out so only squad icons remain visible.

var battle = null
var _canvas: Control
var _name_cache: Dictionary = {}
var _draw_acc := 0.0


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_on_draw)
	add_child(_canvas)


func _process(delta: float) -> void:
	if battle == null or not is_instance_valid(battle):
		return
	if battle.background:
		visible = false
		return
	visible = true
	if battle.camera_rig != null and float(battle.camera_rig.distance) > SoldierMoveConfig.HEAD_TAG_MAX_CAM_DIST:
		return
	_draw_acc += delta
	if _draw_acc >= 0.033:
		_draw_acc = 0.0
		_canvas.queue_redraw()


func _short_name(s) -> String:
	var id: int = s.get_instance_id()
	if _name_cache.has(id):
		return str(_name_cache[id])
	var full := str(s.display_name).strip_edges() if "display_name" in s else ""
	var res := "SOLDADO"
	if full != "":
		var parts := full.split(" ", false)
		res = ("%s %s" % [parts[0], parts[parts.size() - 1]]).to_upper() if parts.size() >= 2 else full.to_upper()
	_name_cache[id] = res
	return res


func _action_info(s) -> Dictionary:
	# Returns {"text": String, "color": Color, "important": bool}
	if s.state == s.State.DOWN:
		return {"text": "FERIDO", "color": Color(0.92, 0.32, 0.28), "important": true}
	if s.state == s.State.PANIC:
		return {"text": "EM PÂNICO", "color": Color(0.95, 0.30, 0.25), "important": true}
	if s.state == s.State.RETREATING:
		return {"text": "RECUANDO", "color": Color(0.92, 0.56, 0.26), "important": true}
	if s.reload_timer > 0.0:
		return {"text": "RECARREGANDO", "color": Color(0.92, 0.64, 0.24), "important": true}
	if s.is_pinned() or s.suppression > 35.0:
		return {"text": "SOB FOGO", "color": Color(0.88, 0.36, 0.30), "important": true}
	if s.is_moving():
		var mode_str := "AVANÇANDO"
		if "move_mode" in s:
			if s.move_mode == "sprint":
				mode_str = "CORRENDO"
			elif s.move_mode == "tactical":
				mode_str = "TÁTICO"
		return {"text": mode_str, "color": Color(0.86, 0.87, 0.89), "important": false}
	if s.target != null:
		return {"text": "ENGAJANDO", "color": Color(0.94, 0.54, 0.28), "important": true}
	if s.current_cover() != null:
		return {"text": "EM COBERTURA", "color": Color(0.36, 0.78, 0.45), "important": false}
	return {"text": "PRONTO", "color": Color(0.64, 0.67, 0.72), "important": false}


func _on_draw() -> void:
	if battle == null or battle.camera_rig == null or battle.camera_rig.cam == null:
		return
	var cam: Camera3D = battle.camera_rig.cam
	var cam_dist: float = float(battle.camera_rig.distance)
	if cam_dist > SoldierMoveConfig.HEAD_TAG_MAX_CAM_DIST:
		return
	var zoom_alpha := 1.0 - smoothstep(SoldierMoveConfig.HEAD_TAG_FADE_START, SoldierMoveConfig.HEAD_TAG_MAX_CAM_DIST, cam_dist)
	if zoom_alpha <= 0.02:
		return

	var font := ThemeDB.fallback_font
	var fsize := SoldierMoveConfig.HEAD_TAG_FONT_SIZE
	var vp_rect := _canvas.get_viewport_rect()

	for s in battle.soldiers:
		if not is_instance_valid(s) or s.state == s.State.DEAD:
			continue
		if s.team != battle.player_team:
			continue
		var act := _action_info(s)
		# Keep screen super clean: at medium zoom show selected or active-action soldiers
		if not s.selected and not bool(act["important"]) and cam_dist > 54.0:
			continue
		var head_world: Vector3 = s.global_position + Vector3(0.0, SoldierMoveConfig.HEAD_TAG_HEIGHT_OFFSET, 0.0)
		if cam.is_position_behind(head_world):
			continue
		var sp := cam.unproject_position(head_world)
		if not vp_rect.has_point(sp):
			continue

		var nm := _short_name(s)
		var act_txt: String = str(act["text"])
		var act_col: Color = act["color"]
		var line := "%s · %s" % [nm, act_txt]
		var sz := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize)
		var pad_x := 6.0
		var pad_y := 2.5
		var dot_w := 7.0
		var box_w := sz.x + pad_x * 2.0 + dot_w
		var box_h := float(fsize) + pad_y * 2.0 + 2.0
		var r := Rect2(sp.x - box_w * 0.5, sp.y - box_h - 4.0, box_w, box_h)

		var a := zoom_alpha * (1.0 if s.selected else 0.84)
		var bg := Color(0.059, 0.067, 0.078, 0.72 * a)
		var border := Color(0.92, 0.62, 0.24, 0.55 * a) if s.selected else Color(1.0, 1.0, 1.0, 0.16 * a)
		_canvas.draw_rect(r, bg, true)
		_canvas.draw_rect(r, border, false, 1.0)
		# Status dot
		_canvas.draw_circle(Vector2(r.position.x + pad_x + 2.0, r.position.y + box_h * 0.5), 2.3, Color(act_col.r, act_col.g, act_col.b, a))
		# Name (off-white) + separator + Action (state-tinted) on the same single crisp line
		var nm_str := nm + " · "
		var nm_w := font.get_string_size(nm_str, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
		var tx := r.position.x + pad_x + dot_w
		var ty := r.position.y + box_h - pad_y - 2.0
		_canvas.draw_string(font, Vector2(tx, ty), nm_str, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.92, 0.91, 0.89, a))
		_canvas.draw_string(font, Vector2(tx + nm_w, ty), act_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(act_col.r, act_col.g, act_col.b, a))
