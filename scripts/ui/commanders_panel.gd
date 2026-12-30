class_name CommandersPanel
extends Control
## Skirmish: who commands on both sides, top left under the menu buttons. Of the enemy it only
## tells the name and what he has lost, not what he has.

const W := 236.0
const ROW := 17.0

var battle
var _rows: Array = []
var _acc := 1.0


func _init(b) -> void:
	battle = b
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2(10, 42)


func _process(delta: float) -> void:
	if battle.game_over:
		visible = false
	_acc += delta
	if _acc < 1.0:
		return
	_acc = 0.0
	visible = not battle.game_over and battle.capture is Skirmish and battle.seats[0].size() + battle.seats[1].size() > 2
	if not visible:
		return
	_rows.clear()
	for team in [battle.player_team, 1 - battle.player_team]:
		for c in battle.seats[team].size():
			_rows.append([team, c, battle.capture.tally(team, c)])
	queue_redraw()


func _draw() -> void:
	var font: Font = UiKit.mono()
	var h := _rows.size() * ROW + 12.0
	draw_rect(Rect2(0, 0, W, h), Color(0.058, 0.068, 0.080, 0.74))
	draw_rect(Rect2(0, 0, W, h), Color(1, 1, 1, 0.14), false, 1.0)
	var y := 4.0
	for r in _rows:
		var ours: bool = r[0] == battle.player_team
		var s: Dictionary = battle.seats[r[0]][r[1]]
		var t: Dictionary = r[2]
		if not ours and r[1] == 0:
			draw_line(Vector2(8, y + 2), Vector2(W - 8, y + 2), Color(1, 1, 1, 0.16), 1.0)
			y += 4.0
		var col: Color = Skirmish.COLOURS[r[1]] if ours else UiKit.C_BAD
		draw_rect(Rect2(6, y + 4, 3, ROW - 6), col)
		draw_string(font, Vector2(14, y + 13), L.t("YOU") if s["human"] else str(s["name"]), HORIZONTAL_ALIGNMENT_LEFT, 104, 11, UiKit.C_TEXT)
		var right: String = L.tf("%d men  %d tk", [t["men"], t["tanks"]]) if ours or battle.spectator else L.tf("lost %d", [t["lost"]])
		draw_string(font, Vector2(118, y + 13), right, HORIZONTAL_ALIGNMENT_RIGHT, W - 126, 11, UiKit.C_DIM)
		y += ROW
