class_name SupportPanel
extends Control
## Tactical Fire Support panel (N): dark frosted-glass card with 2D chiaroscuro portraits,
## live battery mission tracker (RADIO -> ADJUSTING -> FIRING), and animated ground barrage ring.

const C_BG := Color(0.064, 0.072, 0.084, 0.90)
const C_SUB := Color(0.042, 0.048, 0.058, 0.94)
const C_BORDER := Color(1.0, 1.0, 1.0, 0.16)
const C_AMBER := Color(0.878, 0.569, 0.220, 1.0)
const C_OK := Color(0.345, 0.757, 0.443, 1.0)
const C_BAD := Color(0.86, 0.28, 0.24, 1.0)
const C_TXT := Color(0.918, 0.910, 0.886, 1.0)
const C_DIM := Color(0.557, 0.573, 0.600, 1.0)

var battle
var support: Support
var panel: PanelContainer
var _list: VBoxContainer
var _pts_label: Label
var _state_label: Label
var _mission_bar: ProgressBar
var _buttons: Array = []
var _refresh := 0.0
var _pulse_t := 0.0
var _font: Font
var _font_sans: Font


func _init(b) -> void:
	battle = b
	support = b.support


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = UiKit.mono()
	_font_sans = UiKit.sans()

	panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_BG
	sb.border_color = C_BORDER
	sb.set_border_width_all(1)
	sb.border_width_top = 2
	sb.border_color = C_BORDER
	sb.set_corner_radius_all(1)
	sb.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", sb)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)

	# Top amber accent rule
	var accent_bar := ColorRect.new()
	accent_bar.color = C_AMBER
	accent_bar.custom_minimum_size = Vector2(0, 2)
	v.add_child(accent_bar)

	# Header row: title + live command points badge
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 12)
	v.add_child(hdr)
	var title := UiKit.label(L.tf("FIRE SUPPORT [%s]", [Settings.key_name("support").to_upper()]), 15, C_TXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)
	_pts_label = UiKit.label("", 13, C_AMBER, true)
	hdr.add_child(_pts_label)

	var sep := ColorRect.new()
	sep.color = Color(1.0, 1.0, 1.0, 0.10)
	sep.custom_minimum_size = Vector2(0, 1)
	v.add_child(sep)

	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 6)
	v.add_child(_list)

	# Live mission status strip
	_state_label = UiKit.label("", 11, C_AMBER, true)
	_state_label.visible = false
	v.add_child(_state_label)
	_mission_bar = ProgressBar.new()
	_mission_bar.custom_minimum_size = Vector2(0, 6)
	_mission_bar.show_percentage = false
	_mission_bar.visible = false
	var bg_b := StyleBoxFlat.new()
	bg_b.bg_color = C_SUB
	var fg_b := StyleBoxFlat.new()
	fg_b.bg_color = C_AMBER
	_mission_bar.add_theme_stylebox_override("background", bg_b)
	_mission_bar.add_theme_stylebox_override("fill", fg_b)
	v.add_child(_mission_bar)

	var hint := UiKit.label("SELECT BATTERY · CLICK TARGET IN OFFICER LOS · RMB CANCELS", 10, C_DIM, true)
	v.add_child(hint)

	for item in support.catalog(battle.player_team):
		var row_btn := _make_support_card(item)
		_list.add_child(row_btn["btn"])
		_buttons.append(row_btn)
	panel.visible = false


func _portrait_for(item: Dictionary) -> Texture2D:
	var id := str(item.get("id", "")).to_lower()
	var nm := str(item.get("name", "")).to_lower()
	var cands: Array[String] = []
	if id == "katyusha" or nm.contains("katyusha"):
		cands.append("res://assets/ui/unit_portraits/support_katyusha.jpg")
	elif id == "nebelwerfer" or nm.contains("nebelwerfer"):
		cands.append("res://assets/ui/unit_portraits/support_nebelwerfer.jpg")
	elif id == "stuka" or nm.contains("stuka"):
		cands.append("res://assets/ui/unit_portraits/support_stuka.jpg")
	elif id == "il2" or nm.contains("sturmovik") or nm.contains("il-2"):
		cands.append("res://assets/ui/unit_portraits/support_il2.jpg")
	elif item.has("smoke") or nm.contains("smoke"):
		cands.append("res://assets/ui/unit_portraits/support_smoke.png")
	elif item.has("flare") or nm.contains("flare"):
		cands.append("res://assets/ui/unit_portraits/support_mortar.png")
	elif nm.contains("howitzer") or nm.contains("105") or nm.contains("122") or float(item.get("caliber", 80.0)) >= 100.0:
		cands.append("res://assets/ui/unit_portraits/support_howitzer.png")
	elif nm.contains("mortar") or nm.contains("81") or nm.contains("82"):
		cands.append("res://assets/ui/unit_portraits/support_mortar.png")
	cands.append("res://assets/ui/unit_portraits/support_barrage.png")
	for path in cands:
		if ResourceLoader.exists(path):
			return load(path) as Texture2D
	return null


func _make_support_card(item: Dictionary) -> Dictionary:
	var b := Button.new()
	b.custom_minimum_size = Vector2(364, 54)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var st_n := StyleBoxFlat.new()
	st_n.bg_color = C_SUB
	st_n.border_color = Color(1.0, 1.0, 1.0, 0.12)
	st_n.set_border_width_all(1)
	st_n.set_content_margin_all(4)
	var st_h := st_n.duplicate() as StyleBoxFlat
	st_h.bg_color = Color(0.11, 0.13, 0.16, 0.96)
	st_h.border_color = C_AMBER
	st_h.border_width_left = 2
	var st_d := st_n.duplicate() as StyleBoxFlat
	st_d.bg_color = Color(0.035, 0.040, 0.046, 0.70)
	b.add_theme_stylebox_override("normal", st_n)
	b.add_theme_stylebox_override("hover", st_h)
	b.add_theme_stylebox_override("pressed", st_h)
	b.add_theme_stylebox_override("disabled", st_d)

	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.add_theme_constant_override("separation", 10)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(hb)

	var tr := TextureRect.new()
	tr.custom_minimum_size = Vector2(46, 46)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.texture = _portrait_for(item)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(tr)

	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.add_theme_constant_override("separation", 2)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(mid)

	var name_lbl := UiKit.label(L.w(str(item["name"])).to_upper(), 13, C_TXT)
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(name_lbl)
	var sub_txt := "%d RDS · SPREAD %dM · %dS DELAY" % [
		int(item.get("rounds", 6)), int(item.get("spread", 25)), int(item.get("delay", 25))
	]
	if item.has("smoke"):
		sub_txt = "SMOKE SCREEN · %dS COVER · %dS DELAY" % [int(item["smoke"].get("life", 60)), int(item.get("delay", 20))]
	elif item.has("flare"):
		sub_txt = "PARACHUTE FLARE · %dS LIGHT · %dS DELAY" % [int(item["flare"].get("life", 36)), int(item.get("delay", 6))]
	elif item.has("rocket"):
		sub_txt = "%d ROCKETS · SPREAD %dM · %dS DELAY" % [int(item.get("rounds", 12)), int(item.get("spread", 48)), int(item.get("delay", 22))]
	elif item.has("airstrike"):
		var ak := str(item["airstrike"].get("kind", "stuka"))
		sub_txt = ("DIVE BOMBER · SC 250 BOMB · %dS DELAY" if ak == "stuka" else "CAS STRAFE · 23MM + 4x RS-82 · %dS DELAY") % [int(item.get("delay", 14))]
	var sub_lbl := UiKit.label(sub_txt, 10, C_DIM, true)
	sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(sub_lbl)

	var cost_lbl := UiKit.label("%d CP" % int(item["cost"]), 13, C_AMBER, true)
	cost_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cost_lbl.custom_minimum_size = Vector2(56, 0)
	cost_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cost_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(cost_lbl)

	var it: Dictionary = item
	b.pressed.connect(func():
		if battle.sound != null:
			battle.sound.play_ui("click", -7.0)
		support.pending = it
		panel.visible = false
		battle.hud.flash(L.tf("%s: click the target (right click cancels)", [L.w(str(it["name"]))])))
	return {"btn": b, "item": item, "name_lbl": name_lbl, "cost_lbl": cost_lbl, "portrait": tr}


func toggle_panel() -> void:
	if battle.spectator:
		return
	panel.visible = not panel.visible
	if battle.sound != null:
		battle.sound.play_ui("click", -8.0)
	if panel.visible:
		support.pending = null
		_update_panel()
		_position_panel.call_deferred()


func _position_panel() -> void:
	if panel == null or not panel.visible:
		return
	var vs := get_viewport_rect().size
	var right_edge := vs.x - 18.0
	if battle != null and battle.hud != null and battle.hud.diorama_hud != null and battle.hud.diorama_hud.visible:
		var dh = battle.hud.diorama_hud
		if dh._build_panel != null and dh._build_panel.visible:
			right_edge = minf(right_edge, dh._build_panel.global_position.x - 18.0)
	panel.reset_size()
	var pw := maxf(panel.size.x, panel.get_combined_minimum_size().x)
	var ph := maxf(panel.size.y, panel.get_combined_minimum_size().y)
	var px := clampf(right_edge - pw, 16.0, maxf(16.0, vs.x - pw - 16.0))
	var py := clampf(vs.y - ph - 120.0, 96.0, maxf(96.0, vs.y - ph - 96.0))
	panel.position = Vector2(px, py)


func _update_panel() -> void:
	var team: int = battle.player_team
	_pts_label.text = "%d CP" % int(support.points(team))
	for e in _buttons:
		var b: Button = e["btn"]
		var item: Dictionary = e["item"]
		var why := support.cannot_call(team, item)
		var ok := why == ""
		b.disabled = not ok
		(e["name_lbl"] as Label).add_theme_color_override("font_color", C_TXT if ok else C_DIM)
		(e["cost_lbl"] as Label).add_theme_color_override("font_color", C_AMBER if ok else C_DIM)
		(e["portrait"] as TextureRect).modulate = Color(1, 1, 1, 1) if ok else Color(0.55, 0.55, 0.55, 0.6)
		b.tooltip_text = L.t(why) if not ok else L.tf("Lands about %d s after the call", [int(item.get("delay", 25))])
	var st := ""
	var prog := 0.0
	for m in support.missions:
		if m["team"] == team:
			var phase: String = m["phase"]
			var mname := L.w(str(m["item"]["name"])).to_upper()
			if phase == "radio":
				var total_d := maxf(float(m["item"].get("delay", 25.0)), 1.0)
				prog = clampf(1.0 - float(m["t"]) / total_d, 0.0, 1.0) * 0.45
				st = "RADIO · %s LAYING GUNS (%dS)" % [mname, ceili(float(m["t"]))]
			elif phase == "adjust":
				prog = 0.55 + clampf(1.0 - float(m["t"]) / 7.0, 0.0, 1.0) * 0.15
				st = "ADJUSTING · %s RANGING ROUND (%dS)" % [mname, ceili(float(m["t"]))]
			else:
				var total_r := maxf(float(m["item"].get("rounds", 8)), 1.0)
				prog = 0.70 + clampf(1.0 - float(m["left"]) / total_r, 0.0, 1.0) * 0.30
				st = "FIRING · %s (%d ROUNDS LEFT)" % [mname, int(m["left"])]
	_state_label.visible = st != ""
	_mission_bar.visible = st != ""
	if st != "":
		_state_label.text = st
		_mission_bar.value = prog * 100.0
	_position_panel()


var _aiming := false


func _process(delta: float) -> void:
	_pulse_t += delta / maxf(Engine.time_scale, 0.01)
	_refresh -= delta
	if panel.visible:
		_position_panel()
		if _refresh <= 0.0:
			_refresh = 0.25
			_update_panel()
	# Once more after it is given or dropped, or the last circle stays on the screen for good.
	if support.pending != null or _aiming:
		_aiming = support.pending != null
		queue_redraw()


## Animated ground barrage zone indicator while placing fire support:
## crisp outer scatter ring + rotating tactical dashes + center impact crosshair + status pill.
func _draw() -> void:
	if support.pending == null:
		return
	var mp := get_viewport().get_mouse_position()
	var g = battle.mouse_ground(mp)
	if g == null:
		return
	var item: Dictionary = support.pending
	var ok: bool = support.observer_for(battle.player_team, g) != null
	var col := C_OK if ok else C_BAD
	var cam: Camera3D = battle.camera_rig.cam
	var r := float(item.get("spread", 30.0))
	var pts := PackedVector2Array()
	for i in range(49):
		var a := TAU * float(i) / 48.0
		var wp: Vector3 = battle.terrain.on_ground(g + Vector3(cos(a) * r, 0.0, sin(a) * r))
		if cam.is_position_behind(wp):
			return
		pts.append(cam.unproject_position(wp))
	# Soft translucent fill + outer crisp ring
	draw_colored_polygon(pts, Color(col.r, col.g, col.b, 0.11))
	draw_polyline(pts, Color(0, 0, 0, 0.55), 3.6, true)
	draw_polyline(pts, col, 2.0, true)

	# Rotating inner dashed ring (60% core impact radius)
	var r_in := r * 0.58
	var spin := _pulse_t * 0.45
	for seg in range(12):
		var a0 := spin + TAU * float(seg) / 12.0
		var a1 := a0 + TAU / 24.0
		var wp0: Vector3 = battle.terrain.on_ground(g + Vector3(cos(a0) * r_in, 0.0, sin(a0) * r_in))
		var wp1: Vector3 = battle.terrain.on_ground(g + Vector3(cos(a1) * r_in, 0.0, sin(a1) * r_in))
		if not cam.is_position_behind(wp0) and not cam.is_position_behind(wp1):
			draw_line(cam.unproject_position(wp0), cam.unproject_position(wp1), Color(col.r, col.g, col.b, 0.72), 1.4, true)

	# Center ground crosshair
	if not cam.is_position_behind(g):
		var cp := cam.unproject_position(g)
		draw_line(cp + Vector2(-9, 0), cp + Vector2(9, 0), col, 1.8)
		draw_line(cp + Vector2(0, -9), cp + Vector2(0, 9), col, 1.8)

	# Frosted dark-glass pill beside cursor
	var lbl := ("%s · %dM" % [L.w(str(item["name"])).to_upper(), int(r)]) if ok else "NO OFFICER LINE OF SIGHT"
	var lsz := _font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
	var pill_r := Rect2(mp + Vector2(16, -24), Vector2(lsz.x + 16, 20))
	draw_rect(pill_r, Color(0.05, 0.06, 0.07, 0.88))
	draw_rect(pill_r, col, false, 1.2)
	draw_string(_font, pill_r.position + Vector2(8, 14), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col.lightened(0.15))
