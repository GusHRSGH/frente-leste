class_name UnitCards
extends Control
## Unit cards (bottom left): one card per squad and per tank of the player's side.
## A squad card shows its number key, name, what it is doing, one dot per man
## (white = fighting fit, yellow = pinned, red = down) and a morale bar.
## A tank card shows its crew, ammunition and damage. Click a card to select the unit
## (Shift adds), click it twice to centre the camera on it.

const CARD := Vector2(232, 48)
const GAP := 5.0
const C_BG := Color(0.06, 0.06, 0.05, 0.78)
const C_SEL := Color(0.85, 0.75, 0.40)

var battle
var _font: Font
var _rects: Array = []  # [Rect2, number index]
var rows_height := 0.0


func _init(b) -> void:
	battle = b


func _ready() -> void:
	_font = UiKit.mono()
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	queue_redraw()


## Cards are drawn in columns from the bottom up; returns how many cards there are.
func _layout(count: int) -> Array:
	var vs := get_viewport_rect().size
	var per_col := maxi(1, int((vs.y * 0.42) / (CARD.y + GAP)))
	var out: Array = []
	for i in range(count):
		var col := i / per_col
		var row := i % per_col
		var rows_in_col := mini(per_col, count - col * per_col)
		var y := vs.y - 12.0 - (rows_in_col - row) * (CARD.y + GAP)
		out.append(Rect2(Vector2(12.0 + col * (CARD.x + GAP), y), CARD))
	rows_height = 0.0 if count == 0 else (mini(per_col, count)) * (CARD.y + GAP)
	return out


func _units() -> Array:
	var out: Array = []
	var team: int = battle.player_team
	for sq in range(battle.team_squads[team]):
		out.append(["squad", sq])
	var k := 0
	for t in battle.tanks:
		if t.team == team:
			out.append(["tank", t])
			k += 1
	return out


func _gui_input(event: InputEvent) -> void:
	if battle.autobattle:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for r in _rects:
			if (r[0] as Rect2).has_point(event.position):
				battle._select_by_number(int(r[1]), event.shift_pressed)
				accept_event()
				return


func _has_point(p: Vector2) -> bool:
	for r in _rects:
		if (r[0] as Rect2).has_point(p):
			return true
	return false


func _draw() -> void:
	if battle == null or not battle.ready_done:
		return
	var units := _units()
	var rects := _layout(units.size())
	_rects.clear()
	for i in range(units.size()):
		var r: Rect2 = rects[i]
		_rects.append([r, i])
		if units[i][0] == "squad":
			_squad_card(r, int(units[i][1]), i)
		else:
			_tank_card(r, units[i][1], i)


func _squad_card(r: Rect2, sq: int, idx: int) -> void:
	var team: int = battle.player_team
	var men: Array = []
	for s in battle.soldiers:
		if s.team == team and s.squad_id == sq and s.role != "crew":
			men.append(s)
	var active := 0
	var sel := false
	var mor := 0.0
	var pinned := 0
	var moving := 0
	var covered := 0
	for s in men:
		if s.is_active():
			active += 1
			mor += s.morale
			if s.is_pinned():
				pinned += 1
			if s.is_moving():
				moving += 1
			if s.current_cover() != null:
				covered += 1
			if s.selected:
				sel = true
	var gone := active == 0
	draw_rect(r, C_BG if not gone else Color(0.05, 0.05, 0.05, 0.5))
	draw_rect(r, C_SEL if sel else Color(0.5, 0.5, 0.45, 0.35), false, 1.5 if sel else 1.0)
	var tc := Color(0.93, 0.92, 0.88) if not gone else Color(0.5, 0.5, 0.5)
	draw_string(_font, r.position + Vector2(6, 15), "%d %s" % [idx + 1, L.w(battle.squad_name(team, sq))], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 70, 13, tc)
	var state := "lost"
	if not gone:
		if pinned * 2 >= active:
			state = "pinned"
		elif moving * 2 >= active:
			state = "moving"
		elif not battle.threat_positions(team).is_empty() and _in_contact(men):
			state = "fighting"
		elif covered * 2 >= active:
			state = "in cover"
		else:
			state = "waiting"
	var sc: Color = {"pinned": Color(1.0, 0.8, 0.3), "fighting": Color(1.0, 0.55, 0.4), "lost": Color(0.6, 0.6, 0.6)}.get(state, Color(0.7, 0.85, 0.7))
	var st := L.w(state)
	var sw := _font.get_string_size(st, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	draw_string(_font, Vector2(r.end.x - sw - 6, r.position.y + 15), st, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, sc)
	# One dot per man.
	var x := r.position.x + 8.0
	for s in men:
		var c := Color(0.92, 0.92, 0.88)
		if s.is_dead() or not (s.is_active() or s.is_down()):
			c = Color(0.25, 0.25, 0.25)
		elif s.is_down():
			c = Color(0.95, 0.3, 0.25)
		elif s.is_pinned():
			c = Color(1.0, 0.8, 0.3)
		draw_circle(Vector2(x, r.position.y + 28), 3.2, c)
		x += 9.0
	# Morale.
	var m := mor / maxf(1.0, active) / 100.0
	draw_rect(Rect2(r.position + Vector2(6, 38), Vector2(r.size.x - 12, 4)), Color(0.2, 0.2, 0.18))
	draw_rect(Rect2(r.position + Vector2(6, 38), Vector2((r.size.x - 12) * m, 4)), Color(0.3, 0.7, 0.35).lerp(Color(0.9, 0.3, 0.2), 1.0 - m))


func _in_contact(men: Array) -> bool:
	for s in men:
		if s.is_active() and s.target != null:
			return true
	return false


func _tank_card(r: Rect2, t, idx: int) -> void:
	var gone: bool = not t.is_active()
	draw_rect(r, C_BG if not gone else Color(0.05, 0.05, 0.05, 0.5))
	draw_rect(r, C_SEL if t.selected else Color(0.5, 0.5, 0.45, 0.35), false, 1.5 if t.selected else 1.0)
	var tc := Color(0.93, 0.92, 0.88) if not gone else Color(0.5, 0.5, 0.5)
	draw_string(_font, r.position + Vector2(6, 15), "%d %s" % [idx + 1, t.display_name], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 12, 13, tc)
	var x := r.position.x + 8.0
	for c in t.crew:
		var col := Color(0.92, 0.92, 0.88)
		if not c["alive"]:
			col = Color(0.25, 0.25, 0.25)
		elif c["out"]:
			col = Color(0.6, 0.6, 0.6)
		elif float(c["health"]) < 60.0:
			col = Color(1.0, 0.8, 0.3)
		draw_rect(Rect2(x - 3, r.position.y + 24, 7, 7), col)
		x += 10.0
	var ammo := "AP %d  HE %d" % [t.ammo.get("AP", 0), t.ammo.get("HE", 0)]
	draw_string(_font, Vector2(r.position.x + 58, r.position.y + 31), ammo, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.8, 0.8, 0.75))
	var status: String = L.parts(t.status_text(), ", ")
	draw_string(_font, r.position + Vector2(6, 44), status, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 12, 11, Color(0.75, 0.75, 0.7) if not gone else Color(0.9, 0.4, 0.3))
