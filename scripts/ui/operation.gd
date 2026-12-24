extends Control
## The grand campaign: the staff's paperwork round the map on the command post's table. The map and
## its blocks are CampaignBoard, the rules are front_model.gd. Every sheet is written again whenever
## something changes (refresh).

signal leave
signal battle(config)

const Model := preload("res://scripts/core/front_model.gd")
const COUNTRY := ["Germany", "Soviet Union"]
const STORES := ["Steel", "Oil", "Food", "Men", "Industry"]
const WHAT_FOR := ["Quicker supply, more oil and food", "Quicker supply along the rails", "Quicker supply by road", "Steel and industry; delivers tanks", "Recruits; delivers men",
	"+6 strength from this city", "Morale recovers faster", "+15 strength in defence", "Marches from here cost less fuel", "No extra fuel in winter"]
const MONTH := ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
const PLAIN := {"ă": "a", "â": "a", "ș": "s", "ț": "t", "ś": "s", "ł": "l", "ó": "o", "ö": "o", "ž": "z", "ż": "z", "ć": "c", "ń": "n", "š": "s", "ū": "u", "ė": "e", "ü": "u"}
const SLOT := "user://ostfront_atlas_v2.cfg"

var diorama: MenuDiorama  # set before it enters the tree
var board: CampaignBoard
var m = Model.new()
var screen := "setup"
var selected := -1
var target := -1
var focus_city := -1
var mode := ""
var save_available := false
var preview_s := 0
var preview_side := 0
var old_game
var overwrite := false
var phase := 0
var scores := [0, 0]
var way := {}  # the march laid out on the map, not yet confirmed
var reach := {}  # where the selected formation can get to
var locked := false
var busy := false  # the enemy is giving his orders
var news: Array = []  # lines of the telegram

var _k := 1.0  # screen height against 900
var _sheet: PanelContainer
var _body: VBoxContainer
var _date: PanelContainer
var _wire: PanelContainer
var _tip: PanelContainer
var _hint: Label
var _drag := false
var _hold := -1  # the block the mouse is pulling
var _pressed_at := Vector2.ZERO


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	board = CampaignBoard.new()
	board.m = m
	board.table = diorama.table
	diorama.show_board(board)
	tree_exiting.connect(func():
		if is_instance_valid(diorama):
			diorama.show_board(null))
	var cf := ConfigFile.new()
	if cf.load(SLOT) == OK:
		old_game = cf.get_value("atlas", "state", {})
		save_available = m.restore(old_game)
	if get_tree().has_meta("front_return"):
		var data = get_tree().get_meta("front_return")
		get_tree().remove_meta("front_return")
		if m.restore(data.snapshot):
			selected = data.attacker
			target = data.defender
			scores = data.scores
			phase = data.phase
			screen = "battle"
			board.go_to(m.units[target].p, true)
			if data.has("outcome"):
				resolve_sector(data.outcome)
			else:
				m.note = "Engagement broken off. No losses recorded."
	if screen == "setup":
		m.new_game(0, 0)
	_measure()
	resized.connect(_measure)


func _measure() -> void:
	_k = clampf(size.y / 900.0, 0.7, 3.0)
	for old in [_sheet, _date, _wire, _tip, _hint]:
		if old != null:
			old.queue_free()
	_hint = Label.new()
	_hint.add_theme_font_override("font", UiKit.typed())
	_hint.add_theme_font_size_override("font_size", _px(15))
	_hint.add_theme_color_override("font_color", Color(0.93, 0.90, 0.82))
	_hint.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.03, 0.9))
	_hint.add_theme_constant_override("outline_size", _px(6))
	_hint.mouse_filter = MOUSE_FILTER_IGNORE
	var strip := StyleBoxFlat.new()
	strip.bg_color = Color(0.07, 0.05, 0.04, 0.72)
	strip.set_content_margin_all(_px(5))
	strip.content_margin_left = _px(12)
	strip.content_margin_right = _px(12)
	_hint.add_theme_stylebox_override("normal", strip)
	add_child(_hint)
	_date = _paper("card", 18)
	_wire = _paper("telegram", 20)
	_sheet = _paper("sheet", 26)
	_sheet.mouse_filter = MOUSE_FILTER_STOP
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", _px(7))
	_sheet.add_child(_body)
	_tip = _paper("card", 14)
	_tip.visible = false
	refresh()


func _px(v: float) -> int:
	return maxi(1, roundi(v * _k))


func _paper(kind: String, pad: int) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.sheet_style(kind, _px(pad)))
	p.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(p)
	return p


# ---------------------------------------------------------------- the campaign

func refresh(hops: Array = []) -> void:
	reach = m.field(selected) if screen == "map" and selected >= 0 and mode == "" and m.idle(selected) else {}
	if board.is_node_ready():
		board.refresh(selected if screen != "setup" else -1, hops)
		if way.is_empty():
			board.show_ghost(-1)
		else:
			board.show_ghost(selected, way["end"])
	_mark()
	_write()


## What the crayon has to know.
func _mark() -> void:
	board.ink.chosen = selected if screen == "map" else -1
	board.ink.way = way if screen == "map" else {}
	board.ink.focus = focus_city if screen in ["map", "industry"] else -1
	board.ink.mode = mode
	board.ink.colour(reach)
	board.redraw()


func persist() -> void:
	old_game = m.snapshot().duplicate(true)
	if screen == "battle" and phase > 0:
		old_game["pending"] = [selected, target, phase, scores.duplicate()]
	save_available = true
	var cf := ConfigFile.new()
	cf.set_value("atlas", "state", old_game)
	if cf.save(SLOT) != OK:
		m.note = "Save failed. Keep the campaign open."


func begin(resume := false) -> void:
	if resume:
		if not m.restore(old_game.duplicate(true)):
			return
	else:
		m.new_game(preview_s, preview_side)
	screen = "map"
	mode = ""
	way = {}
	selected = -1
	focus_city = -1
	overwrite = false
	news = []
	board.clear()
	if resume and old_game.has("pending"):
		var contact = old_game.pending
		selected = contact[0]
		target = contact[1]
		phase = contact[2]
		scores = contact[3]
		screen = "battle"
	board.dist = 1.12
	board.centre = _front_middle()
	if m.turn == 0:
		m.note = "Pull one of your blocks to where it should go. Nothing moves until you confirm."
	persist()
	refresh()


## The middle of our own formations: where the player wants to look first.
func _front_middle() -> Vector2:
	var sum := Vector2.ZERO
	var n := 0
	for u in m.units:
		if u.team == m.side and u.men > 0:
			sum += u.p
			n += 1
	return sum / maxi(1, n) + Vector2(70.0 if m.side == 0 else -70.0, 0.0)


func back() -> void:
	if locked or busy:
		return
	if screen == "battle" and phase > 0:
		m.note = "Finish the engagement first."
	elif screen in ["battle", "industry"]:
		screen = "map"
		mode = ""
	elif screen == "map" and not way.is_empty():
		way = {}
		m.note = ""
	elif screen == "map" and mode != "":
		mode = ""
	elif screen == "map" and selected >= 0:
		selected = -1
	elif screen == "map":
		screen = "setup"
		preview_s = m.scenario
		preview_side = m.side
		m.new_game(preview_s, preview_side)
		board.clear()
		selected = -1
	else:
		leave.emit()
		return
	refresh()


func commit_moves() -> void:
	var hops: Array = m.moves.duplicate(true)
	m.moves.clear()
	mode = ""
	way = {}
	persist()
	refresh(hops)


## Lays a march out on the map without ordering it yet.
func propose(p: Vector2) -> void:
	if reach.is_empty():
		m.note = "It has done all it can this turn."
		refresh()
		return
	m.note = ""
	way = m.plan(selected, p, reach)
	if way["stay"] and way["contact"] >= 0:  # already face to face
		var j: int = way["contact"]
		way = {}
		start_contact(j)
		return
	if way["stay"]:
		way = {}
		m.note = "It cannot get any closer to there."
	refresh()


func confirm() -> void:
	if way.is_empty() or busy or board.marching:
		return
	var foe: int = m.go(way)
	focus_city = -1
	commit_moves()
	if foe >= 0 and m.can_attack(selected, foe):
		busy = true
		while board.marching:
			await get_tree().process_frame
		busy = false
		start_contact(foe)


func start_contact(j: int) -> void:
	target = j
	scores = [0, 0]
	phase = 0
	screen = "battle"
	mode = ""
	m.note = ""
	way = {}
	board.go_to(m.units[j].p, true)
	refresh()


func sectors() -> int:
	return 2 if phase > 0 or m.units[selected].men + m.units[target].men >= 11000 else 1


func resolve_sector(outcome: Array) -> void:
	var w = outcome[0]
	var parts := sectors()
	if w in [0, 1]:
		scores[w] += 1
	# The men on the field stand for the whole formation: it loses in proportion.
	var dead := [0, 0]
	var lost := [0, 0]
	for i in [selected, target]:
		var u = m.units[i]
		var k: int = u.team
		dead[k] = roundi(u.men * m.toll(outcome[1][k] / float(maxi(1, outcome[3][k])), w == k, w == 1 - k, parts))
		lost[k] = roundi(u.tanks * m.toll(outcome[2][k] / float(maxi(1, outcome[4][k])), w == k, w == 1 - k, parts))
	phase += 1
	if phase >= parts:
		var win := -1
		if scores[0] != scores[1]:
			win = 0 if scores[0] > scores[1] else 1
		m.log.clear()
		m.engage(selected, target, win, dead, lost)
		screen = "map"
		phase = 0
		_report()
		if _sheet != null:
			commit_moves()
		else:  # called while still being set up: the first refresh draws it
			m.moves.clear()
			persist()
	else:
		for i in [selected, target]:
			var u = m.units[i]
			u.men = maxi(1, u.men - dead[u.team])
			u.tanks = maxi(0, u.tanks - lost[u.team])
		m.note = "Sector %s. The division lost %d men and %d tanks, the enemy %d and %d. One more to go." % ["won" if w == m.side else ("lost" if w == 1 - m.side else "undecided"), dead[m.side], lost[m.side], dead[1 - m.side], lost[1 - m.side]]
		persist()


## Writes the engagements of the last phase down for the telegram.
func _report() -> void:
	news = []
	for e in m.log:
		var ours: bool = e.attacker == m.side
		var how := "no decision"
		if e.winner >= 0:
			how = ({"taken": "taken", "besieged": "under siege", "surrounded": "surrounded"}.get(e.end, e.end) if e.winner == m.side else "attack failed") if ours else ("held" if e.winner == m.side else {"besieged": "garrison holds on", "surrounded": "surrounded"}.get(e.end, "driven back"))
		news.append([e.at.left(1).to_upper() + e.at.substr(1), how, e.winner == m.side, int(e.dead[m.side]), int(e.dead[1 - m.side])])


func ready_units() -> Array:
	var out: Array = []
	for i in m.units.size():
		var u = m.units[i]
		if u.team == m.side and m.idle(i):
			out.append(i)
	return out


func end_turn() -> void:
	busy = true
	selected = -1
	way = {}
	focus_city = -1
	m.note = "The enemy is giving his orders..."
	refresh()
	await get_tree().create_timer(0.45).timeout
	m.log.clear()
	m.enemy_turn()
	_report()
	busy = false
	commit_moves()


func action(id: String) -> void:
	if locked or busy:
		return
	if id == "back":
		back()
		return
	elif id == "resume":
		begin(true)
		return
	elif id == "start":
		if save_available and not overwrite:
			overwrite = true
		else:
			begin()
			return
	elif id.begins_with("s:") or id.begins_with("f:"):
		if id[0] == "s":
			preview_s = int(id.right(1))
		else:
			preview_side = int(id.right(1))
		m.new_game(preview_s, preview_side)
		board.clear()
		overwrite = false
	elif id == "end" and m.result == "":
		end_turn()
		return
	elif id == "next":
		var free := ready_units()
		if not free.is_empty():
			var after := free.filter(func(i): return i > selected)
			selected = after[0] if not after.is_empty() else free[0]
			mode = ""
			way = {}
			m.note = ""
			_near_city()
			board.go_to(m.units[selected].p)
	elif id == "industry":
		screen = "industry"
	elif id.begins_with("build:"):
		m.build(focus_city, int(id.get_slice(":", 1)))
		persist()
	elif id == "reinforce":
		m.reinforce(selected)
		persist()
	elif id == "split":
		way = {}
		if m.split(selected) >= 0:
			commit_moves()
			return
	elif id == "merge":
		way = {}
		mode = "" if mode == id else id
		m.note = "Click the formation beside it that takes it in." if mode != "" else ""
	elif id == "confirm":
		confirm()
		return
	elif id == "cancel":
		way = {}
	elif id == "auto":
		m.log.clear()
		m.engage(selected, target)
		_report()
		phase = 0
		screen = "map"
		commit_moves()
		return
	elif id in ["fight", "watch"]:
		_to_battle(id == "watch")
		return
	elif id == "fit":
		board.show_all()
	elif id == "front":
		board.dist = 1.12
		board.centre = _front_middle()
	refresh()


## Leaves for the field: the first sector is a fight for the town itself, the second one platoon
## against platoon beside it. The same city always gives the same ground.
func _to_battle(watching: bool) -> void:
	locked = true
	var armour := [0, 0]
	var army := {}
	for k in [selected, target]:
		var u = m.units[k]
		armour[u.team] = mini(2, u.tanks)
		var r := {"rifle": 2, "mg": 1, "medics": 1}
		var tanks: Array = [["pz3", "pz2"], ["t34", "t40"]][u.team] if m.scenario == 0 else [["pz4", "pz3"], ["t34", "t34"]][u.team]
		for t in tanks.slice(0, armour[u.team]):
			r[t] = int(r.get(t, 0)) + 1
		army[u.team] = r
	var n: int = m.city(m.units[target].p)
	battle.emit({"mode": "platoon" if phase == 1 else "crossing", "map": "eastern_sector_1941", "seed": 1941 + n * 7 + phase, "weather": 0, "squads": 2, "difficulty": 1, "side": m.side, "spectator": watching,
		"year": 1941 if m.scenario == 0 else 1944, "tanks": armour.max() > 0, "armour": armour, "roster": army, "attacker": selected, "defender": target, "snapshot": m.snapshot().duplicate(true), "scores": scores, "phase": phase})


# ---------------------------------------------------------------- the mouse

func _gui_input(event: InputEvent) -> void:
	if locked or not event is InputEventMouse:
		return
	var open: bool = screen == "map" and not busy and not board.marching and m.result == ""
	if event is InputEventMouseMotion:
		if event.button_mask & (MOUSE_BUTTON_MASK_MIDDLE | MOUSE_BUTTON_MASK_LEFT):
			if event.position.distance_to(_pressed_at) > 7.0:
				_drag = true
			if _drag and _hold >= 0 and open:  # the block comes along with the mouse
				if selected != _hold or not way.is_empty() or mode != "":
					selected = _hold
					way = {}
					mode = ""
					focus_city = -1
					refresh()
				board.show_ghost(selected, board.under(event.position))
			elif _drag:
				board.drag(event.position - event.relative, event.position)
		_point(event.position)
		return
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if event.pressed:
			board.zoom_by(0.87 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.15, event.position)
		return
	if event.pressed:
		_pressed_at = event.position
		_drag = false
		var i := board.unit_at(event.position) if open and event.button_index == MOUSE_BUTTON_LEFT else -1
		_hold = i if i >= 0 and m.units[i].team == m.side and m.idle(i) else -1
		return
	var pulled := _hold
	_hold = -1
	if not open:
		return
	if _drag:
		if pulled >= 0 and event.button_index == MOUSE_BUTTON_LEFT:
			propose(board.under(event.position))
		return
	if event.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return
	var p := board.under(event.position)
	var i := board.unit_at(event.position)
	var ours: bool = i >= 0 and m.units[i].team == m.side
	if mode == "merge" and selected >= 0:
		if ours and m.can_merge(selected, i):
			m.merge(selected, i)
			selected = i
			commit_moves()
			return
		m.note = "Choose one of our formations beside it."
		refresh()
	elif not way.is_empty() and p.distance_to(way["end"] + Vector2(0.0, -9.0)) < 26.0:
		confirm()  # a second click on the pale block
	elif ours and event.button_index == MOUSE_BUTTON_LEFT:
		selected = i
		way = {}
		m.note = ""
		_near_city()
		refresh()
	elif selected >= 0:
		propose(m.units[i].p if i >= 0 and not ours else p)
	else:
		focus_city = board.city_at(event.position)
		m.note = ""
		refresh()


## The city of ours the selected formation stands in: it can be built up from its sheet.
func _near_city() -> void:
	focus_city = m.city(m.units[selected].p, 45.0)
	if focus_city >= 0 and m.held(focus_city) != m.side:
		focus_city = -1


## The card beside the mouse: what is there and what a click would do.
func _point(at: Vector2) -> void:
	var i := board.unit_at(at) if screen in ["map", "industry"] and not busy else -1
	var n := board.city_at(at) if screen in ["map", "industry"] and not busy else -1
	_tip.visible = (i >= 0 or n >= 0) and not _drag
	if not _tip.visible:
		return
	for c in _tip.get_children():
		_tip.remove_child(c)
		c.queue_free()
	var box := UiKit.vbox(_px(3))
	_tip.add_child(box)
	if i >= 0:
		var u = m.units[i]
		box.add_child(_t(m.title(i), 17, UiKit.C_BLUE if u.team == 0 else UiKit.C_RED))
		box.add_child(_t("%d men%s" % [u.men, ", %d tanks" % u.tanks if u.tanks > 0 else ""], 14))
		box.add_child(_t(m.place(u.p) + ("   dug in" if u.get("hold", false) else ""), 13, UiKit.C_DIM))
	if n >= 0:
		box.add_child(_t(m.NAMES[n] + ("   objective" if n in m.objectives else ""), 17 if i < 0 else 14))
		if i < 0:
			box.add_child(_t("Held by us" if m.held(n) == m.side else "In enemy hands", 14, UiKit.C_DIM))
		if not m.sites[n].is_empty() and m.held(n) == m.side:
			box.add_child(_t(", ".join(m.sites[n].map(func(k): return m.PROJECTS[k])), 13, UiKit.C_DIM))
	if i >= 0 and m.units[i].team != m.side and selected >= 0:
		var o: Array = m.odds(selected, i)
		box.add_child(_t("%d against %d.  Click to plan the attack" % o, 14, UiKit.C_GOOD if o[0] > o[1] else UiKit.C_BAD))
	elif i >= 0 and m.units[i].team == m.side and i != selected and m.idle(i):
		box.add_child(_t("Click it, or pull it where it should go", 14, UiKit.C_GOOD))
	_tip.reset_size()
	var p := at + Vector2(22.0, 18.0) * _k
	p.x = minf(p.x, _sheet.position.x - _tip.size.x - 8.0)
	p.y = minf(p.y, size.y - _tip.size.y - 8.0)
	_tip.position = p


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo or screen != "map" or busy:
		return
	match event.keycode:
		KEY_TAB:
			action("next")
		KEY_F:
			action("fit" if board.dist < 1.6 else "front")
		KEY_ENTER, KEY_KP_ENTER:
			action("end" if way.is_empty() else "confirm")
		_:
			return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if screen == "setup" or locked:
		return
	var way := Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)), float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	if way != Vector2.ZERO:
		board.centre += way * delta * 620.0 * board.dist
		board._hold()


# ---------------------------------------------------------------- the paperwork

func _t(text: String, sz := 16, col := UiKit.C_TEXT, wrap := false) -> Label:
	var l := UiKit.label(text, _px(sz), col)
	l.mouse_filter = MOUSE_FILTER_IGNORE
	if wrap:
		_wrap(l)
	return l


## Breaks the text at the width of the order sheet.
func _wrap(l: Label) -> void:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(_px(332), 0)


func _head(text: String, sz := 27) -> Label:
	for k in PLAIN:  # the stencils were cut without accents
		text = text.replace(k, PLAIN[k])
	var l := UiKit.title(text, _px(sz))
	if text.length() * sz > 440:
		_wrap(l)
	return l


func _rule() -> Control:
	var r := ColorRect.new()
	r.color = Color(0.20, 0.15, 0.10, 0.45)
	r.custom_minimum_size = Vector2(0, maxi(1, _px(1)))
	return r


func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, _px(h))
	return c


func _fill() -> Control:
	var c := Control.new()
	c.size_flags_vertical = SIZE_EXPAND_FILL
	return c


func _btn(id: String, text: String, strong := false, enabled := true, sz := 16) -> Button:
	var b: Button = UiKit.accent_button(text, _px(sz), 0.0) if strong else UiKit.button(text, _px(sz), 0.0)
	b.disabled = not enabled
	b.focus_mode = FOCUS_NONE
	b.name = id.replace(":", "_")
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.pressed.connect(func(): action(id))
	return b


func _row(kids: Array, sep := 8) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", _px(sep))
	for c in kids:
		r.add_child(c)
	return r


## A name at the left, its value at the right.
func _pair(a: String, b: String, col := UiKit.C_TEXT, sz := 15) -> HBoxContainer:
	var l := _t(a, sz, UiKit.C_DIM)
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	return _row([l, _t(b, sz, col)])


func _choice(id: String, text: String, on: bool) -> Button:
	var b := _btn(id, ("[x]  " if on else "[ ]  ") + text)
	if on:
		b.add_theme_color_override("font_color", UiKit.C_ACCENT)
	return b


func _gauge(what: String, v: int) -> Control:
	var l := _t(what, 14, UiKit.C_DIM)
	l.custom_minimum_size = Vector2(_px(104), 0)
	var bar := ProgressBar.new()
	bar.value = v
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, _px(11))
	bar.size_flags_horizontal = SIZE_EXPAND_FILL
	bar.size_flags_vertical = SIZE_SHRINK_CENTER
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.20, 0.15, 0.10, 0.16)
	box.border_color = Color(0.20, 0.15, 0.10, 0.6)
	box.set_border_width_all(1)
	var fill := StyleBoxFlat.new()
	fill.bg_color = UiKit.C_BAD if v < 30 else Color(0.22, 0.19, 0.15)
	bar.add_theme_stylebox_override("background", box)
	bar.add_theme_stylebox_override("fill", fill)
	var n := _t(str(v), 14, UiKit.C_BAD if v < 30 else UiKit.C_TEXT)
	n.custom_minimum_size = Vector2(_px(30), 0)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return _row([l, bar, n])


func _write() -> void:
	if _sheet == null:
		return
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	match screen:
		"setup": _setup_sheet()
		"battle": _battle_sheet()
		"industry": _industry_sheet()
		_:
			if way.is_empty():
				_orders_sheet()
			else:
				_march_sheet()
	var w := _px(388)
	_sheet.position = Vector2(size.x - w - _px(14), _px(14))
	_sheet.custom_minimum_size = Vector2(w, size.y - _px(28))
	_sheet.reset_size()
	_write_date()
	_write_wire()
	_hint.visible = screen != "setup"
	_hint.text = "" if screen == "setup" else ("ENTER  confirm the march     ESC  cancel     CLICK  somewhere else to compare" if not way.is_empty() else "PULL A BLOCK  plan its march     DRAG  move the map     WHEEL  zoom     TAB  next     F  whole front")
	_hint.reset_size()
	_hint.position = Vector2(_px(18), size.y - _hint.size.y - _px(10))
	_tip.visible = false


func _write_date() -> void:
	for c in _date.get_children():
		_date.remove_child(c)
		c.queue_free()
	var d: Dictionary = m.stamp()
	var v := UiKit.vbox(_px(1))
	v.add_child(_t("Operation " + m.TITLES[m.scenario], 14, UiKit.C_DIM))
	v.add_child(_head("%d %s %d" % [d.day, MONTH[d.month - 1], d.year], 23))
	v.add_child(_t("%s, turn %d of 120" % ["Night" if m.turn % 2 else "Morning", mini(m.turn + 1, 120)], 15))
	_date.add_child(v)
	_date.reset_size()
	_date.position = Vector2(_px(18), _px(14))


## The telegram: what the last phase brought, or the last word from the staff.
func _write_wire() -> void:
	for c in _wire.get_children():
		_wire.remove_child(c)
		c.queue_free()
	_wire.visible = screen != "setup" and (not news.is_empty() or m.note != "")
	if not _wire.visible:
		return
	var v := UiKit.vbox(_px(3))
	_wire.add_child(v)
	if not news.is_empty():
		v.add_child(_t("REPORTS", 13, UiKit.C_DIM))
		for e in news.slice(0, 6):
			var a := _t("%s: %s" % [e[0], e[1]], 15, UiKit.C_GOOD if e[2] else UiKit.C_BAD)
			a.custom_minimum_size = Vector2(_px(212), 0)
			v.add_child(_row([a, _t("lost %d, enemy %d" % [e[3], e[4]], 14)]))
		if news.size() > 6:
			v.add_child(_t("and %d more" % (news.size() - 6), 14, UiKit.C_DIM))
	if m.note != "" :
		var l := _t(m.note, 15, UiKit.C_TEXT, true)
		l.custom_minimum_size = Vector2(_px(400), 0)
		v.add_child(l)
	_wire.reset_size()
	_wire.position = Vector2(_px(18), size.y - _wire.get_combined_minimum_size().y - _px(46))


func _setup_sheet() -> void:
	_body.add_child(_head("Grand campaign", 30))
	_body.add_child(_t("Move your divisions freely and bend the front. Fight the battles yourself, watch them, or leave them to the staff.", 15, UiKit.C_DIM, true))
	_body.add_child(_gap(4))
	_body.add_child(_t("OPERATION", 14, UiKit.C_DIM))
	for k in 2:
		_body.add_child(_choice("s:%d" % k, ["Barbarossa, June 1941", "Bagration, June 1944"][k], preview_s == k))
	_body.add_child(_gap(4))
	_body.add_child(_t("YOUR SIDE", 14, UiKit.C_DIM))
	for k in 2:
		_body.add_child(_choice("f:%d" % k, COUNTRY[k], preview_side == k))
	_body.add_child(_gap(4))
	_body.add_child(_rule())
	_body.add_child(_t("ORDERS", 14, UiKit.C_DIM))
	_body.add_child(_t(("Take %s, %s and %s within 60 days." if preview_side == preview_s else "Keep the enemy from holding %s, %s and %s together for 60 days.") % m.objectives.map(func(n): return m.NAMES[n]), 17, UiKit.C_TEXT, true))
	_body.add_child(_fill())
	if save_available:
		_body.add_child(_btn("resume", "Continue saved campaign", true))
	_body.add_child(_btn("start", "Replace the saved campaign?" if overwrite else "Start new campaign", not save_available or overwrite))
	_body.add_child(_btn("back", "Back"))


func _stores() -> void:
	var r := HBoxContainer.new()
	for j in 5:
		var v := UiKit.vbox(0)
		v.size_flags_horizontal = SIZE_EXPAND_FILL
		v.add_child(_t(STORES[j], 12, UiKit.C_DIM))
		v.add_child(_t(str(m.stock[m.side][j]), 19))
		r.add_child(v)
	_body.add_child(r)


func _orders_sheet() -> void:
	if m.result != "":
		_body.add_child(_head(m.result, 44))
		_body.add_child(_t("The operation is over after %d turns." % m.turn, 17, UiKit.C_TEXT, true))
		_body.add_child(_fill())
		_body.add_child(_btn("back", "Back to the operations", true))
		return
	_body.add_child(_t("TAKE ALL THREE" if m.side == m.scenario else "DO NOT LOSE ALL THREE", 14, UiKit.C_DIM))
	for n in m.objectives:
		var ours: bool = m.held(n) == m.side
		_body.add_child(_pair(m.NAMES[n], "ours" if ours else "enemy", UiKit.C_GOOD if ours else UiKit.C_BAD, 16))
	_body.add_child(_rule())
	if selected >= 0 and m.units[selected].men > 0:
		var u = m.units[selected]
		_body.add_child(_head(m.title(selected), 25))
		_body.add_child(_t("Col. %s, at %s" % [u.cmd, m.place(u.p)], 15, UiKit.C_DIM))
		_body.add_child(_t("%d men%s" % [u.men, ",  %d tanks" % u.tanks if u.tanks > 0 else ""], 18))
		if not m.idle(selected):
			_body.add_child(_t("Nothing left to do this turn", 16, UiKit.C_BAD))
		_body.add_child(_gap(2))
		for g in [["March left", roundi(u.mp * 100.0)], ["Fuel", u.fuel], ["Ammunition", u.ammo], ["Food", u.food], ["Morale", u.morale]]:
			_body.add_child(_gauge(g[0], g[1]))
		var fed: bool = m.supplied(u, m.network(m.side))
		_body.add_child(_t("Supplies get through." if fed else "CUT OFF: no road home, supplies are running out.", 15, UiKit.C_GOOD if fed else UiKit.C_BAD, true))
		_body.add_child(_gap(2))
		if not reach.is_empty():
			_body.add_child(_t("The green ground is within reach. Pull the block or click a place to see the march first.", 15, UiKit.C_TEXT, true))
		var a := _btn("split", "Detach half", false, u.ap > 0 and u.men >= 600 and u.rank < 3, 14)
		var b := _btn("merge", "Combine", mode == "merge", u.ap > 0, 14)
		_body.add_child(_row([a, b]))
		if m.depot(selected) >= 0:
			_body.add_child(_btn("reinforce", "Reinforce here", false, true, 14))
	else:
		_body.add_child(_head("Your orders", 25))
		var free := ready_units().size()
		_body.add_child(_t("%d of your formations can still move or attack. They carry brass studs." % free if free > 0 else "Every formation has its orders. End the turn.", 16, UiKit.C_TEXT, true))
		if free > 0:
			_body.add_child(_t("Pull a block where it should go. You will see the new front before you confirm.", 16, UiKit.C_TEXT, true))
		if focus_city >= 0:
			_body.add_child(_rule())
			_body.add_child(_head(m.NAMES[focus_city], 21))
			var has: Array = m.sites[focus_city].map(func(k): return m.PROJECTS[k])
			_body.add_child(_t("Ours" if m.held(focus_city) == m.side else "In enemy hands", 15, UiKit.C_DIM))
			if not has.is_empty() and m.held(focus_city) == m.side:
				_body.add_child(_t("Built: " + ", ".join(has), 15, UiKit.C_TEXT, true))
	_body.add_child(_fill())
	if focus_city >= 0 and m.held(focus_city) == m.side:
		_body.add_child(_btn("industry", "Build in " + m.NAMES[focus_city], false, true, 15))
	_body.add_child(_rule())
	_stores()
	var left := ready_units().size()
	_body.add_child(_btn("next", "Next formation  (%d)" % left, false, left > 0, 15))
	_body.add_child(_btn("end", "The enemy moves..." if busy else "End turn", true, not busy, 20))


## The march laid out on the map: what it costs, what it brings and whom it meets.
func _march_sheet() -> void:
	var u = m.units[selected]
	var foe: int = way["contact"]
	_body.add_child(_t("PLANNED ATTACK" if foe >= 0 else "PLANNED MARCH", 14, UiKit.C_DIM))
	_body.add_child(_head(m.title(selected), 25))
	var goal: String = m.place(way["end"])
	_body.add_child(_t("To " + goal, 18, UiKit.C_TEXT, true))
	if way["aim"] >= 0 and foe < 0:
		_body.add_child(_t("%s is too far to reach this turn." % m.title(way["aim"]), 15, UiKit.C_BAD, true))
	elif way["short"] and foe < 0:
		_body.add_child(_t("This is as far as it gets this turn.", 15, UiKit.C_DIM, true))
	_body.add_child(_rule())
	_body.add_child(_gauge("March left", clampi(roundi((u.mp - way["part"]) * 100.0), 0, 100)))
	_body.add_child(_gauge("Fuel left", maxi(0, u.fuel - ceili(m.cost(selected) * way["part"]))))
	_body.add_child(_rule())
	_body.add_child(_t("THE FRONT AFTERWARDS", 14, UiKit.C_DIM))
	if not way["cities"].is_empty():
		_body.add_child(_t("Takes " + ", ".join(way["cities"].map(func(n): return m.NAMES[n])), 17, UiKit.C_GOOD, true))
	var gain: int = way["gain"] * 100
	_body.add_child(_pair("Ground", ("+%d km²" % gain) if gain > 0 else ("%d km²" % gain if gain < 0 else "no change"), UiKit.C_GOOD if gain > 0 else UiKit.C_TEXT, 16))
	for j in way["cut"]:
		_body.add_child(_t("Cuts off " + m.title(j), 16, UiKit.C_GOOD, true))
	if not way["fed"]:
		_body.add_child(_t("It would have no road home: supplies stop.", 16, UiKit.C_BAD, true))
	if foe >= 0:
		var here: Vector2 = u.p
		u.p = way["end"]
		var o: Array = m.odds(selected, foe)
		u.p = here
		_body.add_child(_rule())
		_body.add_child(_t("Meets " + m.title(foe), 17, UiKit.C_RED if m.units[foe].team == 1 else UiKit.C_BLUE, true))
		_body.add_child(_pair("Strength", "%d against %d" % o, UiKit.C_GOOD if o[0] > o[1] else UiKit.C_BAD, 16))
		_body.add_child(_t("You decide about the battle once it gets there.", 14, UiKit.C_DIM, true))
	else:
		_body.add_child(_t("No enemy in the way, as far as we know.", 14, UiKit.C_DIM, true))
	_body.add_child(_fill())
	_body.add_child(_btn("confirm", "Confirm", true, true, 20))
	_body.add_child(_btn("cancel", "Cancel"))


func _industry_sheet() -> void:
	_body.add_child(_head("Build in " + m.NAMES[focus_city], 24))
	_stores()
	_body.add_child(_rule())
	for j in 10:
		if j in m.sites[focus_city]:
			_body.add_child(_t("[x]  %s, built" % m.PROJECTS[j], 14, UiKit.C_GOOD))
			continue
		var price: Array = []
		var enough := true
		for k in 5:
			if m.COST[j][k] > 0:
				price.append("%d %s" % [m.COST[j][k], STORES[k].to_lower()])
			enough = enough and m.stock[m.side][k] >= m.COST[j][k]
		var b := _btn("build:%d" % j, m.PROJECTS[j], false, enough, 14)
		b.tooltip_text = WHAT_FOR[j]
		var v := UiKit.vbox(0)
		v.add_child(b)
		v.add_child(_t(WHAT_FOR[j], 12))
		v.add_child(_t(", ".join(price), 11, UiKit.C_DIM if enough else UiKit.C_BAD, true))
		_body.add_child(v)
	_body.add_child(_fill())
	_body.add_child(_btn("back", "Back to the map", true))


func _battle_sheet() -> void:
	var o: Array = m.odds(selected, target)
	_body.add_child(_t("IN CONTACT", 14, UiKit.C_DIM))
	var spot: String = m.place(m.units[target].p)
	_body.add_child(_head(spot.left(1).to_upper() + spot.substr(1), 30))
	if sectors() > 1:
		_body.add_child(_t("Sector %d of 2: %s" % [phase + 1, "the strongpoint" if phase == 0 else "the open flank"], 16))
	if phase > 0:
		_body.add_child(_t("First sector " + ("won" if scores[m.side] > 0 else ("lost" if scores[1 - m.side] > 0 else "undecided")), 16, UiKit.C_GOOD if scores[m.side] > 0 else UiKit.C_BAD))
	_body.add_child(_rule())
	for j in 2:
		var k: int = [selected, target][j]
		var u = m.units[k]
		_body.add_child(_t(["WE ATTACK WITH", "THE ENEMY HOLDS WITH"][j], 13, UiKit.C_DIM))
		_body.add_child(_t(m.title(k), 19, UiKit.C_BLUE if u.team == 0 else UiKit.C_RED))
		_body.add_child(_t("%d men%s" % [u.men, ",  %d tanks" % u.tanks if u.tanks > 0 else ""], 15))
		var other: int = [target, selected][j]
		for e in m.factors(k, {"p": m.units[other].p, "attacks": j == 1}):
			_body.add_child(_pair(e[0], "%+d" % roundi(e[1]) if e[0] != "Men and tanks" else str(roundi(e[1])), UiKit.C_BAD if e[1] < -0.5 else UiKit.C_TEXT, 13))
		_body.add_child(_pair("Strength", str(o[j]), UiKit.C_TEXT, 17))
		_body.add_child(_gap(4))
	var better: bool = o[0] > o[1]
	_body.add_child(_rule())
	_body.add_child(_t("On paper %s." % ("we are stronger" if better else "the enemy is stronger, but a battle you lead can still be won"), 16, UiKit.C_GOOD if better else UiKit.C_BAD, true))
	_body.add_child(_fill())
	_body.add_child(_btn("fight", "Lead the battle", true, true, 20))
	_body.add_child(_btn("watch", "Watch the battle"))
	_body.add_child(_btn("auto", "Leave it to the staff"))
	_body.add_child(_t("The staff will %s: the stronger side wins." % ("win" if better else "fail"), 13, UiKit.C_DIM, true))
	if phase == 0:
		_body.add_child(_btn("back", "Hold here, no attack", false, true, 14))
