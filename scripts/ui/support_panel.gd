class_name SupportPanel
extends Control
## The fire support panel (N): mortar and howitzer barrages and smoke. Pick one, then click
## where it should come down; an officer of yours has to see that spot.

var battle
var support: Support
var panel: PanelContainer
var _list: VBoxContainer
var _pts_label: Label
var _state_label: Label
var _buttons: Array = []
var _refresh := 0.0
var _font: Font


func _init(b) -> void:
	battle = b
	support = b.support


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = UiKit.mono()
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
	v.add_child(UiKit.label(L.tf("Fire support (%s)", [Settings.key_name("support")]), 18, UiKit.C_TEXT))
	_pts_label = UiKit.label("", 15, UiKit.C_ACCENT)
	v.add_child(_pts_label)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 4)
	v.add_child(_list)
	_state_label = UiKit.label("", 13, UiKit.C_DIM)
	v.add_child(_state_label)
	v.add_child(UiKit.label(L.t("Then click the target. An officer must see it."), 12, UiKit.C_DIM))
	for item in support.catalog(battle.player_team):
		var b := UiKit.button("", 15, 330.0)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var it: Dictionary = item
		b.pressed.connect(func():
			support.pending = it
			panel.visible = false
			battle.hud.flash(L.tf("%s: click the target (right click cancels)", [L.w(str(it["name"]))])))
		_list.add_child(b)
		_buttons.append([b, item])
	panel.visible = false


func toggle_panel() -> void:
	if battle.spectator:
		return
	panel.visible = not panel.visible
	if panel.visible:
		support.pending = null
		_update_panel()


func _update_panel() -> void:
	var team: int = battle.player_team
	_pts_label.text = L.tf("Command points: %d", [int(support.points(team))])
	for e in _buttons:
		var b: Button = e[0]
		var item: Dictionary = e[1]
		var why := support.cannot_call(team, item)
		b.text = "%-22s %4d" % [L.w(str(item["name"])), int(item["cost"])]
		b.disabled = why != ""
		b.tooltip_text = L.t(why) if why != "" else L.tf("Lands about %d s after the call", [int(item.get("delay", 25))])
	var st := ""
	for m in support.missions:
		if m["team"] == team:
			var phase: String = m["phase"]
			if phase == "radio":
				st = L.tf("%s: the battery is laying the guns", [L.w(str(m["item"]["name"]))])
			elif phase == "adjust":
				st = L.tf("%s: correcting from the ranging round", [L.w(str(m["item"]["name"]))])
			else:
				st = L.tf("%s: firing, %d rounds left", [L.w(str(m["item"]["name"])), int(m["left"])])
	_state_label.text = st
	var vs := get_viewport_rect().size
	panel.position = Vector2(vs.x - panel.size.x - 16.0, maxf(150.0, vs.y - 14.0 - Minimap.SIZE - 12.0 - panel.size.y))


func _process(delta: float) -> void:
	_refresh -= delta
	if panel.visible and _refresh <= 0.0:
		_refresh = 0.25
		_update_panel()
	queue_redraw()


## While a target is being picked: a circle on the mouse the size of the barrage, green
## when an officer sees the spot, red when no one does.
func _draw() -> void:
	if support.pending == null:
		return
	var mp := get_viewport().get_mouse_position()
	var g = battle.mouse_ground(mp)
	if g == null:
		return
	var item: Dictionary = support.pending
	var ok: bool = support.observer_for(battle.player_team, g) != null
	var col := Color(0.4, 1.0, 0.4, 0.9) if ok else Color(1.0, 0.35, 0.3, 0.9)
	var cam: Camera3D = battle.camera_rig.cam
	var r := float(item.get("spread", 30.0))
	var pts := PackedVector2Array()
	for i in range(33):
		var a := TAU * i / 32.0
		var wp: Vector3 = battle.terrain.on_ground(g + Vector3(cos(a) * r, 0.0, sin(a) * r))
		if cam.is_position_behind(wp):
			return
		pts.append(cam.unproject_position(wp))
	draw_polyline(pts, col, 2.0)
	draw_string(_font, mp + Vector2(16, -8), L.w(str(item["name"])) if ok else L.t("no officer can see that spot"), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)
