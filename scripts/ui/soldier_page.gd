extends "res://scripts/ui/operation.gd"
## The grand campaign seen by one man of it. The same map and the same war, but both staffs lead it; the sheet on the
## right is his: who he is, his squad, his diary, and the next fight his battalion is sent into.
## The rules of his career are in scripts/core/soldier_career.gd.

const Career := preload("res://scripts/core/soldier_career.gd")
const WEEKDAYS := ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

var career = Career.new()
var old_career := {}
var picks: Array = []  # the men one may be
var pick := 0
var step_ := 0  # of enlisting: 0 the side, 1 the man, 2 the rules
var how := {"death": "another", "obey": "consequence"}
var sheet := "man"  # man, squad, diary, course
var dossier := {}
var rushing := false  # the days fly by until his next fight
var _rushed := 0
var _dice := 1


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	UiKit.steel = false
	stops = {}
	board = CampaignTheatre.new()
	board.m = m
	diorama.rest(true)
	tree_exiting.connect(func():
		if screen != "setup" and not locked:
			persist()
		UiKit.steel = true
		if is_instance_valid(diorama):
			diorama.rest(false))
	old_career = Career.saved_game()
	save_available = not old_career.is_empty()
	if get_tree().has_meta("front_return"):
		var data: Dictionary = get_tree().get_meta("front_return")
		get_tree().remove_meta("front_return")
		if career.restore(old_career):
			m = career.m
			board.m = m
			screen = "map"
			career.after_battle(data)
			_read = m.news.size()
			persist()
	if screen == "setup":
		m.new_game(0, 0, 1, -1)
		_dice = randi()
	add_child(board)
	_show_front()
	board.modulate.a = 0.0
	create_tween().tween_property(board, "modulate:a", 1.0, 0.7)
	_measure()
	resized.connect(_measure)
	if screen == "map" and career.last != "":
		_say_last.call_deferred()


func _say_last() -> void:
	_despatch("%s\n%s" % ["The war is over for him" if career.status == "over" else "After the battle", career.last])


func persist() -> void:
	_saved = m.hour
	if not career.save():
		m.note = "Save failed."
	save_available = true
	old_career = Career.saved_game()


func _show_front() -> void:
	board.yaw = 0.0
	board.go_to(m.units[career.unit].p if screen != "setup" else _front_middle())
	board.dist = 420.0 if screen != "setup" else 820.0
	board._hold()


func _process(delta: float) -> void:
	if rushing and not locked:
		_rush()
	super(delta)


## An hour has gone by on the map, and for him.
func _hear() -> void:
	_his_hour()
	for e in m.news:
		if e.h == m.hour and e.kind == "event":
			_despatch(e.text)
			set_speed(0)
	_write_wire()


func _his_hour() -> String:
	var what: String = career.hour()
	if what in ["battle", "end"]:
		rushing = false
		set_speed(0)
		board.go_to(m.units[career.unit].p)
		board.dist = minf(board.dist, 380.0)
		persist()
		refresh()
	elif what != "":
		set_speed(0) if not rushing else null
		refresh()
	return what


## Straight on to the next fight: some hours of the war in every picture.
func _rush() -> void:
	for k in 5:
		if m.result != "" or career.status == "over":
			rushing = false
			break
		m.step()
		_rushed += 1
		if career.hour() in ["battle", "end"]:
			rushing = false
			break
		if career.status == "fit" and _rushed > 24 * 8 and _rushed % 12 == 0 and career.lend() and career.battle_here() != null:
			rushing = false
			break
	board.go_to(m.units[career.unit].p)
	if not rushing:
		_t0 = 0.0
		_read = m.news.size()
		board.recolour(true)
		persist()
		refresh()
	else:
		board.refresh([])
		board.redraw()
		for e in _live + _dates:
			if is_instance_valid(e[0]):
				var v = e[1].call()
				if v is bool:
					e[0].visible = v
				elif e[0] is ProgressBar:
					e[0].value = v
				else:
					e[0].text = v


func _deal() -> void:
	m.new_game(preview_s, preview_side, 1, -1)
	picks = career.candidates(m, preview_side, _dice)
	pick = clampi(pick, 0, picks.size() - 1)
	board.clear()
	board.recolour(true)


func back() -> void:
	if locked:
		return
	rushing = false
	if _paper_.visible:
		_paper_.visible = false
		return
	if screen == "setup" and step_ > 0:
		step_ -= 1
		if step_ == 0:
			_show_front()
		refresh()
	elif screen == "map" and sheet != "man":
		sheet = "squad" if sheet == "record" else "man"
		refresh()
	else:
		leave.emit()


func action(id: String) -> void:
	if locked:
		return
	var arg := id.get_slice(":", 1) if ":" in id else ""
	match id.get_slice(":", 0):
		"back":
			back()
			return
		"speed", "layer", "fit":
			super(id)
			return
		"front":
			_show_front()
		"s":
			preview_s = int(arg)
			m.new_game(preview_s, preview_side, 1, -1)
			board.clear()
			board.recolour(true)
		"f":
			preview_side = int(arg)
			m.new_game(preview_s, preview_side, 1, -1)
			board.clear()
			board.recolour(true)
		"resume":
			if not career.restore(old_career):
				return
			m = career.m
			board.m = m
			screen = "map"
			sheet = "man"
			_read = m.news.size()
			board.clear()
			_show_front()
			board.recolour(true)
		"men":
			step_ = 1
			pick = 0
			_deal()
			_look_at_him()
		"others":
			_dice = randi()
			pick = 0
			_deal()
			_look_at_him()
		"pick":
			pick = int(arg)
			_look_at_him()
		"rules":
			step_ = 2
		"death":
			how["death"] = arg
		"obey":
			how["obey"] = arg
		"enlist":
			if save_available and not overwrite:
				overwrite = true
			else:
				_enlist()
				return
		"sheet":
			sheet = arg if sheet != arg else "man"
		"record":
			dossier = {}
			for s in career.squad:
				if s.id == int(arg):
					dossier = s
			for d in career.memorial:
				if d.has("record") and d.record.id == int(arg):
					dossier = d.record
			if not dossier.is_empty():
				sheet = "record"
		"next":
			set_speed(0)
			_rushed = 0
			rushing = true
		"halt_rush":
			rushing = false
			persist()
		"go":
			_into_battle()
			return
		"sit":
			career.sit_out()
			persist()
		"course":
			career.transfer(arg)
			sheet = "man"
			persist()
		"event":
			career.resolve_event(int(arg))
			persist()
		"anew":
			screen = "setup"
			step_ = 0
			overwrite = true
			career = Career.new()
			m = Model.new()
			m.new_game(preview_s, preview_side, 1, -1)
			board.m = m
			board.clear()
			_show_front()
			board.recolour(true)
		_:
			return
	refresh()


func _look_at_him() -> void:
	board.go_to(m.units[picks[pick]["unit"]].p)
	board.dist = 460.0


func _enlist() -> void:
	m.new_game(preview_s, preview_side, randi() % 100000 + 1, -1)
	career = Career.new()
	career.enlist(m, picks[pick], how)
	screen = "map"
	sheet = "man"
	overwrite = false
	speed = 0
	_t0 = 0.0
	_read = m.news.size()
	board.clear()
	_show_front()
	board.recolour(true)
	persist()
	refresh()


func _into_battle() -> void:
	var f = career.battle_here()
	if f == null:
		refresh()
		return
	set_speed(0)
	persist()
	locked = true
	battle.emit(career.battle_config(f))


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo or screen == "setup" or locked:
		return
	match event.keycode:
		KEY_SPACE:
			if _paper_.visible:
				_paper_.visible = false
			elif rushing:
				action("halt_rush")
			elif career.battle_here() == null and career.status != "over":
				set_speed(0 if speed > 0 else _last_speed)
		KEY_1, KEY_2, KEY_3:
			if career.battle_here() == null and career.status != "over":
				set_speed(event.keycode - KEY_0)
		KEY_N:
			if career.battle_here() == null and career.status != "over":
				action("next")
		KEY_ENTER, KEY_KP_ENTER:
			if career.battle_here() != null:
				action("go")
		KEY_TAB:
			action("sheet:squad")
		KEY_J:
			action("sheet:diary")
		KEY_F:
			action("fit" if board.dist < 900.0 else "front")
		_:
			return
	get_viewport().set_input_as_handled()


func set_speed(s: int) -> void:
	super(0 if s > 0 and (career.status == "over" or career.battle_here() != null) else s)


## He gives no orders: a click on a formation only tells what is known of it.
func _click(_b: int, _at: Vector2) -> void:
	pass


func send(_p: Vector2, _line := PackedVector2Array(), _more := false) -> void:
	pass


func _gui_input(event: InputEvent) -> void:
	super(event)
	if not chosen.is_empty():
		chosen = []
		refresh()


# ---------------------------------------------------------------- his papers

func _key() -> String:
	if career == null or career.m == null and screen == "map":
		return ""
	return str([screen, step_, pick, _dice, preview_s, preview_side, how, overwrite, sheet, rushing, m.result] + ([career.status, career.unit, career.diary.size(), career.trust, career.battle_here() != null, career.squad.size(), m.units[career.unit].route.is_empty(), m.engaged(career.unit)] if screen == "map" else []))


func _write() -> void:
	if _sheet == null:
		return
	if screen == "map":
		board.ink.chosen = [career.unit]
	elif step_ > 0 and not picks.is_empty():
		board.ink.chosen = [picks[pick]["unit"]]
	_was = _key()
	_live = []
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	if screen == "setup":
		[_side_sheet, _men_sheet, _rules_sheet][step_].call()
	elif sheet == "record":
		_record_sheet()
	elif sheet == "squad":
		_squad_sheet()
	elif career.status == "over" or m.result != "":
		_over_sheet()
	elif sheet == "diary":
		_diary_sheet()
	elif sheet == "course":
		_course_sheet()
	else:
		_man_sheet()
	var w := _px(388)
	var top := TOP + 10 if screen != "setup" else 10
	_sheet.position = Vector2(size.x - w - _px(10), _px(top))
	_sheet.custom_minimum_size = Vector2(w, size.y - _px(top + 10))
	_sheet.reset_size()
	_write_layers()
	_write_date()
	_write_clock()
	_write_wire()
	_hint.visible = screen != "setup"
	_hint.text = "MIDDLE or WASD  move     WHEEL  zoom     SPACE  clock     N  next fight     TAB  squad     J  diary"
	_hint.reset_size()
	_hint.position = Vector2(_px(10), size.y - _hint.size.y - _px(8))
	_tip.visible = false


func _write_clock() -> void:
	super()
	if _clock != null and is_instance_valid(_clock):
		for c in _clock.get_children():
			if c.tooltip_text == "Switch to turns":
				c.visible = false


func _side_sheet() -> void:
	_body.add_child(_head("A soldier's war", 30))
	_body.add_child(_t("One man out of a division on this map. The staffs lead the armies and your sergeant leads you: where they send the battalion, you fight, on your own two feet.", 15, UiKit.C_DIM, true))
	_body.add_child(_gap(3))
	_body.add_child(_cap("OPERATION"))
	for k in 2:
		_body.add_child(_choice("s:%d" % k, ["Barbarossa, June 1941", "Bagration, June 1944"][k], preview_s == k))
	_body.add_child(_gap(3))
	_body.add_child(_cap("YOUR SIDE"))
	for k in 2:
		_body.add_child(_choice("f:%d" % k, COUNTRY[k], preview_side == k))
	_body.add_child(_fill())
	if save_available:
		var w: Dictionary = old_career.get("who", {})
		_body.add_child(_btn("resume", "Go on as %s" % w.get("name", "before") if old_career.get("status", "") != "over" else "%s: how it ended" % w.get("name", ""), true))
	_body.add_child(_btn("men", "Choose a man", not save_available))
	_body.add_child(_btn("back", "Back to the staff"))


func _men_sheet() -> void:
	_body.add_child(_head("Who are you?", 28))
	_body.add_child(_gap(2))
	for k in picks.size():
		var c: Dictionary = picks[k]
		_body.add_child(_choice("pick:%d" % k, "%s,  %s" % [c["name"], _short_role(c["role"])], pick == k))
	_body.add_child(_gap(4))
	var c: Dictionary = picks[pick]
	_body.add_child(_row([_face(c["role"], preview_side, 96, c["kind"]), _stack([
		_t(c["name"], 20, CampaignKit.AMBER),
		_t("%d years old, %s" % [c["age"], c["trade"]], 14),
		_t("from %s" % c["home"], 14),
		_t(m.title(c["unit"]), 14, UiKit.C_DIM)])], 12))
	_body.add_child(_t(c["story"], 16, UiKit.C_TEXT, true))
	_body.add_child(_rule())
	_body.add_child(_t(Career.ROLE_NAME[c["role"]] + (": " + m.TANK_NAME.get(c["kind"], "") if c["kind"] != "" else ""), 16, CampaignKit.AMBER))
	_body.add_child(_t(Career.ROLE_TEXT[c["role"]], 14, UiKit.C_DIM, true))
	_body.add_child(_fill())
	_body.add_child(_btn("rules", "This is me", true))
	_body.add_child(_row([_btn("others", "Show other men"), _btn("back", "Back")]))


func _short_role(r: String) -> String:
	return {"rifle": "rifleman", "mg": "machine gun", "medic": "medic", "atr": "anti-tank rifle", "mortar": "mortar", "gun": "anti-tank gun", "tank": "tank"}[r]


func _rules_sheet() -> void:
	_body.add_child(_head("Before you go", 28))
	_body.add_child(_cap("IF YOU FALL"))
	for k in Career.DEATHS:
		_body.add_child(_choice("death:" + k, Career.DEATHS[k][0], how["death"] == k))
	_body.add_child(_t(Career.DEATHS[how["death"]][1], 14, UiKit.C_DIM, true))
	_body.add_child(_gap(6))
	_body.add_child(_cap("IF YOU DISOBEY"))
	for k in Career.OBEYS:
		_body.add_child(_choice("obey:" + k, Career.OBEYS[k][0], how["obey"] == k))
	_body.add_child(_t(Career.OBEYS[how["obey"]][1], 14, UiKit.C_DIM, true))
	_body.add_child(_fill())
	_body.add_child(_btn("enlist", "Replace %s?" % old_career.get("who", {}).get("name", "the saved man") if overwrite else "Join the %s" % m.title(picks[pick]["unit"]), true))
	_body.add_child(_btn("back", "Back"))


func _stack(kids: Array) -> VBoxContainer:
	var v := UiKit.vbox(_px(2))
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	for c in kids:
		v.add_child(c)
	return v


## His portrait: the painted card of his kind of man, or of his tank.
func _face(r: String, team: int, px: float, kind := "") -> Control:
	var t := TextureRect.new()
	var look: String = {"atr": "at", "gun": "at", "tank": "rifle"}.get(r, r)
	t.texture = load("res://assets/ui/unit_icons/face_%s_%s.png" % [["de", "su"][team], look])
	for end: String in ["png", "jpg"]:
		var card := "res://assets/ui/unit_portraits/%s_%s.%s" % [["de", "su"][team], kind, end]
		if kind != "" and ResourceLoader.exists(card):
			t.texture = load(card)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.clip_contents = true
	t.custom_minimum_size = Vector2(_px(px), _px(px * 1.15))
	return t


func _man_sheet() -> void:
	var c = career
	_body.add_child(_row([_face(c.role, c.side, 92, c.kind), _stack([
		_t(c.who["name"], 20, CampaignKit.AMBER),
		_t("%s (%s)" % [Career.RANKS[c.side][c.rank], Career.RANKS_EN[c.rank].to_lower()] if c.rank > 0 or c.side == 1 else Career.RANKS[0][0], 14),
		_t(Career.ROLE_NAME[c.role] + (", " + m.TANK_NAME.get(c.kind, "") if c.kind != "" else ""), 14),
		_t(c.division(), 14, UiKit.C_DIM)])], 12))
	_body.add_child(_lv(func(): return _where_now(), 15, UiKit.C_TEXT, true))
	if c.rules["obey"] != "free":
		var g := _gauge("Trust", c.trust)
		g.tooltip_text = "What your sergeant thinks of you. Promotions and courses ask for it."
		_body.add_child(g)
	_body.add_child(_pair("Battles", str(c.battles)))
	_body.add_child(_pair("Enemies put out of action", str(c.kills)))
	if c.merit > 0:
		_body.add_child(_pair("Field Merit", str(c.merit)))
	if c.saved > 0:
		_body.add_child(_pair("Comrades saved", str(c.saved)))
	if c.wounds > 0:
		_body.add_child(_pair("Wounds", str(c.wounds)))
	_body.add_child(_cap("DECORATIONS"))
	if c.medals.is_empty():
		_body.add_child(_t("None awarded yet.", 13, UiKit.C_DIM))
	else:
		for mid in c.medals:
			_body.add_child(_t("★  " + c.medal_name(str(mid)), 14, CampaignKit.AMBER))
	if not c.pending_event.is_empty() and c.status == "fit" and not rushing:
		_body.add_child(_rule())
		_body.add_child(_cap("CAMP EVENT  ·  " + str(c.pending_event.get("title", ""))))
		_body.add_child(_t(str(c.pending_event.get("text", "")), 14, UiKit.C_TEXT, true))
		var chs: Array = c.pending_event.get("choices", [])
		for ci in range(chs.size()):
			_body.add_child(_btn("event:%d" % ci, str(chs[ci].get("label", "Continue")), ci == 0, true, 13))
	_body.add_child(_cap("LAST IN THE DIARY"))
	for e in c.diary.slice(-3):
		_body.add_child(_entry(e))
	_body.add_child(_fill())
	_body.add_child(_row([_btn("sheet:squad", "Squad", false, true, 14), _btn("sheet:diary", "Diary", false, true, 14), _btn("sheet:course", "Transfer", false, c.status == "fit" and c.penal == 0 and not rushing, 14)], 5))
	_body.add_child(_rule())
	var f = c.battle_here()
	if f != null:
		_body.add_child(_battle_box(f))
	elif rushing:
		_body.add_child(_lv(func(): return _date_line(m.hour), 20, CampaignKit.AMBER))
		_body.add_child(_btn("halt_rush", "Stop the clock", true))
	else:
		_body.add_child(_btn("next", "On to the next fight" if c.status == "fit" else "Until he is back, and on to the next fight", true))
		_body.add_child(_t("Or let the clock run and watch the front.", 13, UiKit.C_DIM))
	_body.add_child(_btn("back", "Save and leave", false, true, 14))


func _date_line(h: int) -> String:
	var d: Dictionary = m.stamp(h)
	return "%s, %d %s" % [WEEKDAYS[int(d.get("weekday", 0))], d.day, MONTH[d.month - 1]]


func _where_now() -> String:
	var u = m.units[career.unit]
	if career.status != "fit":
		var days: int = ceili((career.until - m.hour) / 24.0)
		return "%s, %d more day%s" % [{"hospital": "In the field hospital", "course": "On a course behind the front", "arrest": "Under arrest"}.get(career.away, "Away"), maxi(1, days), "" if days <= 1 else "s"]
	if m.engaged(career.unit):
		return "In the line %s. The division is fighting." % m.where(u.p)
	if u.rout > m.hour:
		return "Falling back, %s." % m.where(u.p)
	if not u.route.is_empty():
		return "On the march to %s, now %s." % [m.place(u.route[-1]), m.where(u.p)]
	return "%s %s." % ["Dug in" if u.dig > 40.0 else "Resting", m.where(u.p)]


func _battle_box(f) -> Control:
	var v := UiKit.vbox(_px(6))
	var ours: bool = m.units[f.d].team != career.side
	v.add_child(_t("The battalion goes in", 19, UiKit.C_BAD))
	v.add_child(_t("%s %s. %s" % ["Attack" if ours else "Hold the line", m.where(m.units[f.d].p), m.lie(m.units[f.d].p)], 15, UiKit.C_TEXT, true))
	v.add_child(_btn("go", "Into battle", true, true, 19))
	v.add_child(_btn("sit", "Stay in reserve this time", false, true, 14))
	return v


func _entry(e: Dictionary) -> Control:
	var v := UiKit.vbox(0)
	v.add_child(_t(_date_line(int(e["h"])), 12, CampaignKit.AMBER))
	v.add_child(_t(e["text"], 15, [UiKit.C_BAD, UiKit.C_TEXT, UiKit.C_GOOD][clampi(int(e["good"]), -1, 1) + 1], true))
	return v


func _scroll(kids: Array, sep := 8) -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := UiKit.vbox(_px(sep))
	for c in kids:
		v.add_child(c)
	sc.add_child(v)
	return sc


func _squad_sheet() -> void:
	_body.add_child(_head("The squad" if career.role not in ["tank", "gun"] else "The crew", 28))
	_body.add_child(_cap("SERVICE RECORDS   /   %02d PRESENT" % career.squad.size()))
	var kids: Array = []
	for s in career.squad:
		kids.append(_btn("record:%d" % s.id, "%03d   %s" % [s.id, s.name], false, true, 15))
		kids.append(_pair(_job(s.role), "New arrival" if s.battles == 0 else "%d battle%s" % [s.battles, "" if s.battles == 1 else "s"], UiKit.C_DIM, 14))
		kids.append(_gap(4))
	if not career.memorial.is_empty():
		kids.append(_cap("THE DEAD"))
		for d in career.memorial:
			if d.has("record"):
				kids.append(_btn("record:%d" % d.record.id, "%03d   %s" % [d.record.id, d.name], false, true, 15))
			else:
				kids.append(_t(d["name"] + ("   (you)" if d["you"] else ""), 15, CampaignKit.AMBER if d["you"] else UiKit.C_TEXT))
			kids.append(_t("%s. %s" % [d["text"], _date_line(int(d["h"]))], 12, UiKit.C_DIM, true))
	_body.add_child(_scroll(kids, 3))
	_body.add_child(_btn("sheet:man", "Back", true))


func _job(job: String) -> String:
	return {"mg": "Machine gunner", "assistant": "Ammunition bearer", "crew": "Gun crew"}.get(job, job.capitalize())


func _record_sheet() -> void:
	var s := dossier
	var fallen: bool = s not in career.squad
	var formation := _t(s.unit_name, 14, UiKit.C_TEXT, true)
	formation.custom_minimum_size.x = _px(240)
	var icon: String = s.role if s.role in ["mg", "medic"] else "rifle"
	var skill: Array = Career.TRAINING[s.skill]
	_body.add_child(_cap("SERVICE RECORD   /   %03d" % s.id))
	_body.add_child(_head(s.name, 23))
	_body.add_child(_row([_face(icon, career.side, 76), _stack([
		_t(_job(s.role), 18, CampaignKit.AMBER),
		formation,
		_t("Killed in action" if fallen else "On strength", 14, UiKit.C_BAD if fallen else UiKit.C_GOOD)
	])], 12))
	var kids: Array = []
	if s.joined >= 0:
		kids.append(_pair("Joined", _date_line(s.joined), UiKit.C_DIM, 14))
	kids.append(_rule())
	kids.append(_pair(skill[0], "+%d%%" % Career.training_bonus(s) if s.skill != "crew" else "", CampaignKit.AMBER))
	kids.append(_t(skill[1], 14, UiKit.C_TEXT, true))
	if s.skill != "crew" and not fallen:
		kids.append(_t("Training improves by 3% per battle and 2% per rescue, up to 15%.", 13, UiKit.C_DIM, true))
	kids.append(_cap("SERVICE TOTALS"))
	for pair in [["Battles", s.battles], ["Wounds", s.wounds], ["Comrades saved", s.rescues], ["Enemies put out of action", s.kills]]:
		kids.append(_pair(pair[0], str(pair[1]), UiKit.C_TEXT, 15))
	kids.append(_rule())
	kids.append(_cap("FIELD LOG"))
	if s.missions.is_empty():
		kids.append(_t("No action recorded yet.", 14, UiKit.C_DIM))
	for k in range(s.missions.size() - 1, -1, -1):
		var entry: Dictionary = s.missions[k]
		kids.append(_t(_date_line(entry.h) + "   /   " + ["Defeat", "Victory", "Draw"][entry.won], 14, CampaignKit.AMBER))
		kids.append(_t(entry.place.left(1).to_upper() + entry.place.substr(1) + ("   ·   Killed in action" if entry.fell else ""), 15, UiKit.C_TEXT, true))
		kids.append(_t("Kills  %d    /    Rescues  %d    /    Wounds  %d" % [entry.kills, entry.rescues, entry.wounds], 13, UiKit.C_DIM))
	_body.add_child(_scroll(kids, 6))
	_body.add_child(_btn("sheet:squad", "Back to the unit", true))


func _diary_sheet() -> void:
	_body.add_child(_head("Diary", 28))
	var list: Array = career.diary.duplicate()
	list.reverse()
	_body.add_child(_scroll(list.map(func(e): return _entry(e))))
	_body.add_child(_btn("sheet:man", "Back", true))


func _course_sheet() -> void:
	_body.add_child(_head("Transfer", 28))
	_body.add_child(_t("Another job means some days on a course behind the front, and new faces when you come back.", 14, UiKit.C_DIM, true))
	var kids: Array = []
	for r in career.courses():
		var no: String = career.why_not(r)
		kids.append(_btn("course:" + r, Career.ROLE_NAME[r], false, no == "", 15))
		kids.append(_t(Career.ROLE_TEXT[r] + ("" if no == "" else "  (%s)" % no.capitalize()), 12, UiKit.C_DIM, true))
	_body.add_child(_scroll(kids, 4))
	_body.add_child(_btn("sheet:man", "Back", true))


func _over_sheet() -> void:
	var c = career
	_body.add_child(_head(c.who["name"], 28))
	_body.add_child(_btn("sheet:squad", "Service records"))
	_body.add_child(_t(c.last if c.status == "over" else "The operation is over after %d days. He is alive." % (m.hour / 24), 16, UiKit.C_TEXT, true))
	_body.add_child(_rule())
	for p in [["Rank", Career.RANKS[c.side][c.rank]], ["Battles", str(c.battles)], ["Enemies put out of action", str(c.kills)], ["Comrades saved", str(c.saved)], ["Wounds", str(c.wounds)]]:
		_body.add_child(_pair(p[0], p[1]))
	var kids: Array = [_cap("THE DEAD")] if not c.memorial.is_empty() else []
	for d in c.memorial:
		kids.append(_t("%s, %s. %s" % [d["name"], d["text"], _date_line(int(d["h"]))], 13, CampaignKit.AMBER if d["you"] else UiKit.C_TEXT, true))
	kids.append(_cap("DIARY"))
	var list: Array = c.diary.duplicate()
	list.reverse()
	for e in list:
		kids.append(_entry(e))
	_body.add_child(_scroll(kids))
	_body.add_child(_btn("anew", "Another man", true))
	_body.add_child(_btn("back", "Back to the staff"))
