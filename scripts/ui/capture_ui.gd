class_name CaptureUi
extends Control
## Capture-mode screen & frosted dark-glass Reinforcements panel (B).

const C_BG := Color(0.064, 0.072, 0.084, 0.90)
const C_SUB := Color(0.042, 0.048, 0.058, 0.94)
const C_BORDER := Color(1.0, 1.0, 1.0, 0.16)
const C_AMBER := Color(0.878, 0.569, 0.220, 1.0)
const C_TXT := Color(0.918, 0.910, 0.886, 1.0)
const C_DIM := Color(0.557, 0.573, 0.600, 1.0)

var battle
var capture: Capture
var panel: PanelContainer
var _list: VBoxContainer
var _cp_label: Label
var _queue_label: Label
var _buttons: Array = []
var _refresh := 0.0
var _font: Font

const BAR_W := 520.0
const C_DE := Color(0.62, 0.68, 0.72)
const C_SU := Color(0.80, 0.22, 0.17)


func _init(b) -> void:
	battle = b
	capture = b.capture


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = UiKit.mono()
	_build_panel()
	panel.visible = false


func toggle_panel() -> void:
	if battle.spectator:
		return
	panel.visible = not panel.visible
	if battle.sound != null:
		battle.sound.play_ui("click", -8.0)
	if panel.visible:
		_rebuild_list()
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


func _build_panel() -> void:
	panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_BG
	sb.border_color = C_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(1)
	sb.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", sb)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)

	var top_bar := ColorRect.new()
	top_bar.color = C_AMBER
	top_bar.custom_minimum_size = Vector2(0, 2)
	v.add_child(top_bar)

	var hdr := HBoxContainer.new()
	v.add_child(hdr)
	var title := UiKit.label(L.tf("REINFORCEMENTS [%s]", [Settings.key_name("reinforce").to_upper()]), 15, C_TXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)
	_cp_label = UiKit.label("", 13, C_AMBER, true)
	hdr.add_child(_cp_label)

	var sep := ColorRect.new()
	sep.color = Color(1.0, 1.0, 1.0, 0.10)
	sep.custom_minimum_size = Vector2(0, 1)
	v.add_child(sep)

	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 5)
	v.add_child(_list)
	_queue_label = UiKit.label("", 11, C_AMBER, true)
	v.add_child(_queue_label)
	var hint := UiKit.label("UNITS ADVANCE FROM YOUR FRIENDLY MAP EDGE.", 10, C_DIM, true)
	v.add_child(hint)


func _rebuild_list() -> void:
	for c in _list.get_children():
		c.queue_free()
	_buttons.clear()
	var team: int = battle.player_team
	for item in capture.catalog(team):
		var size_txt := ""
		if item.has("tank"):
			size_txt = "ARMOUR"
		else:
			size_txt = "%d MEN" % capture._slots(team, item).size()
		var b := UiKit.button("", 13, 344.0)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var it: Dictionary = item
		b.pressed.connect(func():
			if capture.buy(battle.player_team, it):
				if battle.sound != null:
					battle.sound.play_ui("radio", -5.0)
				battle.hud.flash(L.tf("%s on the way", [L.w(str(it["name"]))]))
			_update_panel())
		_list.add_child(b)
		_buttons.append([b, item, size_txt])
	_update_panel()


func _update_panel() -> void:
	var team: int = battle.player_team
	_cp_label.text = "%d CP" % int(capture.cp[team])
	for e in _buttons:
		var b: Button = e[0]
		var item: Dictionary = e[1]
		var why := capture.cannot_buy(team, item)
		b.text = "%-22s  %4d CP  ·  %s" % [L.w(str(item["name"])).to_upper(), int(item["cost"]), e[2]]
		b.disabled = why != ""
		b.tooltip_text = L.t(why) if why != "" else L.tf("Arrives in about %d s", [int(item.get("arrive", 30))])
	var q: Array[String] = []
	for it in capture.queue:
		if it["team"] == team and it["cmdr"] == 0:
			q.append("%s · %dS" % [L.w(str(it["item"]["name"])).to_upper(), ceili(it["eta"])])
	_queue_label.visible = not q.is_empty()
	_queue_label.text = ("INBOUND:\n  " + "\n  ".join(q)) if not q.is_empty() else ""
	_position_panel()


func _process(delta: float) -> void:
	queue_redraw()
	_refresh -= delta
	if panel.visible:
		_position_panel()
		if _refresh <= 0.0:
			_refresh = 0.25
			_update_panel()


func _draw() -> void:
	if capture == null:
		return
	if battle != null and battle.hud != null and battle.hud.diorama_hud != null:
		return
	var vs := get_viewport_rect().size
	var x0 := (vs.x - BAR_W) * 0.5
	var y0 := 10.0
	var half := BAR_W * 0.5 - 6.0
	var vp0: float = capture.vp[0] / capture.start_vp
	var vp1: float = capture.vp[1] / capture.start_vp
	draw_rect(Rect2(x0, y0, BAR_W, 46), Color(0.05, 0.05, 0.04, 0.72))
	draw_rect(Rect2(x0 + 4 + half * (1.0 - vp0), y0 + 4, half * vp0, 6), C_DE)
	draw_rect(Rect2(x0 + BAR_W * 0.5 + 2, y0 + 4, half * vp1, 6), C_SU)
	draw_string(_font, Vector2(x0 + 6, y0 + 40), "%d" % ceili(capture.vp[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, C_DE)
	draw_string(_font, Vector2(x0 + BAR_W - 46, y0 + 40), "%4d" % ceili(capture.vp[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, C_SU)
	var n: int = capture.flags.size()
	var fw := 34.0
	var gap := 8.0
	var fx := (vs.x - (n * fw + (n - 1) * gap)) * 0.5
	for i in range(n):
		var f = capture.flags[i]
		var r := Rect2(fx + i * (fw + gap), y0 + 14, fw, 26)
		draw_rect(r, Color(0.12, 0.12, 0.11, 0.9))
		var p: float = f.progress
		if absf(p) > 0.001:
			var c := C_DE if p > 0.0 else C_SU
			if f.owner < 0:
				c = c.darkened(0.35)
			draw_rect(Rect2(r.position.x, r.position.y + r.size.y * (1.0 - absf(p)), r.size.x, r.size.y * absf(p)), c)
		var border := Color(1.0, 0.8, 0.2) if f.contested() else Color(0.9, 0.9, 0.85, 0.5)
		draw_rect(r, border, false, 2.0 if f.contested() else 1.0)
		draw_string(_font, Vector2(r.position.x + 11, r.position.y + 19), f.letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(1, 1, 1))
	var t: float = capture.time_left()
	var info := "%02d:%02d" % [int(t) / 60, int(t) % 60]
	if not battle.spectator:
		info += "   " + L.tf("CP %d", [int(capture.cp[battle.player_team])]) + "   " + L.tf("%s reinforcements", [Settings.key_name("reinforce")])
	var w := _font.get_string_size(info, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	draw_string(_font, Vector2((vs.x - w) * 0.5, y0 + 66), info, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.93, 0.92, 0.88))
