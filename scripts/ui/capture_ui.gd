class_name CaptureUi
extends Control
## Capture-mode screen: the flag bar at the top (victory points, the five flags, time left,
## command points) and the reinforcements panel.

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
	if panel.visible:
		_rebuild_list()


func _build_panel() -> void:
	panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.07, 0.06, 0.9)
	sb.border_color = UiKit.C_ACCENT
	sb.set_border_width_all(1)
	sb.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", sb)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)
	var title := UiKit.label(L.tf("Reinforcements (%s)", [Settings.key_name("reinforce")]), 18, UiKit.C_TEXT)
	v.add_child(title)
	_cp_label = UiKit.label("", 15, UiKit.C_ACCENT)
	v.add_child(_cp_label)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 4)
	v.add_child(_list)
	_queue_label = UiKit.label("", 13, UiKit.C_DIM)
	v.add_child(_queue_label)
	var hint := UiKit.label(L.t("They march in from your edge of the map."), 12, UiKit.C_DIM)
	v.add_child(hint)


func _rebuild_list() -> void:
	for c in _list.get_children():
		c.queue_free()
	_buttons.clear()
	var team: int = battle.player_team
	for item in capture.catalog(team):
		var size_txt := ""
		if item.has("tank"):
			size_txt = L.t("tank")
		else:
			size_txt = L.tf("%d men", [capture._slots(team, item).size()])
		var b := UiKit.button("", 15, 330.0)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var it: Dictionary = item
		b.pressed.connect(func():
			if capture.buy(battle.player_team, it):
				battle.hud.flash(L.tf("%s on the way", [L.w(str(it["name"]))]))
			_update_panel())
		_list.add_child(b)
		_buttons.append([b, item, size_txt])
	_update_panel()


func _update_panel() -> void:
	var team: int = battle.player_team
	_cp_label.text = L.tf("Command points: %d", [int(capture.cp[team])])
	for e in _buttons:
		var b: Button = e[0]
		var item: Dictionary = e[1]
		var why := capture.cannot_buy(team, item)
		b.text = "%-20s %4d  %s" % [L.w(str(item["name"])), int(item["cost"]), e[2]]
		b.disabled = why != ""
		b.tooltip_text = L.t(why) if why != "" else L.tf("Arrives in about %d s", [int(item.get("arrive", 30))])
	var q: Array[String] = []
	for it in capture.queue:
		if it["team"] == team:
			q.append(L.tf("%s: %d s", [L.w(str(it["item"]["name"])), ceili(it["eta"])]))
	_queue_label.text = (L.t("On the way:") + "\n  " + "\n  ".join(q)) if not q.is_empty() else ""
	var vs := get_viewport_rect().size
	# Above the minimap, below the event log.
	panel.position = Vector2(vs.x - panel.size.x - 16.0, maxf(150.0, vs.y - 14.0 - Minimap.SIZE - 12.0 - panel.size.y))


func _process(delta: float) -> void:
	queue_redraw()
	_refresh -= delta
	if panel.visible and _refresh <= 0.0:
		_refresh = 0.25
		_update_panel()


func _draw() -> void:
	if capture == null:
		return
	# Avoid overlapping top-center bar when DioramaHud is active!
	if battle != null and battle.hud != null and battle.hud.diorama_hud != null:
		return
	var vs := get_viewport_rect().size
	var x0 := (vs.x - BAR_W) * 0.5
	var y0 := 10.0
	# Victory points: German bar grows from the middle to the left, Soviet to the right.
	var half := BAR_W * 0.5 - 6.0
	var vp0: float = capture.vp[0] / Capture.START_VP
	var vp1: float = capture.vp[1] / Capture.START_VP
	draw_rect(Rect2(x0, y0, BAR_W, 46), Color(0.05, 0.05, 0.04, 0.72))
	draw_rect(Rect2(x0 + 4 + half * (1.0 - vp0), y0 + 4, half * vp0, 6), C_DE)
	draw_rect(Rect2(x0 + BAR_W * 0.5 + 2, y0 + 4, half * vp1, 6), C_SU)
	draw_string(_font, Vector2(x0 + 6, y0 + 40), "%d" % ceili(capture.vp[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, C_DE)
	draw_string(_font, Vector2(x0 + BAR_W - 46, y0 + 40), "%4d" % ceili(capture.vp[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, C_SU)
	# Flags.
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
	# Time left and our command points.
	var t: float = capture.time_left()
	var info := "%02d:%02d" % [int(t) / 60, int(t) % 60]
	if not battle.spectator:
		info += "   " + L.tf("CP %d", [int(capture.cp[battle.player_team])]) + "   " + L.tf("%s reinforcements", [Settings.key_name("reinforce")])
	var w := _font.get_string_size(info, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	draw_string(_font, Vector2((vs.x - w) * 0.5, y0 + 66), info, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.93, 0.92, 0.88))
