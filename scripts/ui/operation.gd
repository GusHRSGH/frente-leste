extends Control
## The grand campaign: the staff's panels round the map, and the clock.
## The map is CampaignTheatre (scripts/campaign/), the rules are front_model.gd. Time runs for both sides at
## once and can be stopped at any moment; orders are given with or without it. The sheet on the right is
## written again when its subject changes (_key) and its figures are kept up to date in between (_live).

signal leave
signal battle(config)
signal soldier  # he would rather be one man of it (soldier_page.gd)

const Model := preload("res://scripts/core/front_model.gd")
const Command := preload("res://scripts/core/front_command.gd")
const COUNTRY := ["Germany", "Soviet Union"]
const STORES := ["Steel", "Oil", "Food", "Men", "Industry"]
const WHAT_FOR := ["Supplies come here by train and go out to the troops", "Trains run faster through here", "Lorries reach half as far again from here", "Steel and industry; armoured divisions", "Recruits; rifle divisions and drafts",
	"Air support, and aircraft that scout", "Morale recovers faster", "+15 strength in defence", "Marches from here cost less fuel", "Building over the river"]
const MONTH := ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
const PLAIN := {"ă": "a", "â": "a", "ș": "s", "ț": "t", "ś": "s", "ł": "l", "ó": "o", "ö": "o", "ž": "z", "ż": "z", "ć": "c", "ń": "n", "š": "s", "ū": "u", "ė": "e", "ü": "u"}
const SLOT := "user://ostfront_atlas_v2.cfg"
const Country := preload("res://scripts/campaign/campaign_country.gd")
const SPEEDS := [0.0, 1.4, 4.0, 10.0]  # hours of the campaign in a second
const HOW := ["Goes at whoever stands in the way.", "Stops at the enemy and digs in. A dug-in formation is far stronger.", "Half as fast again, day and night. Costs fuel and nerves, and it is weak if caught.", "Gets away from the enemy, even out of a battle."]
const TOP := 58  # how high the bar at the top is
const DRAWS := {"line": "Drag along the front your army should hold.", "arrow": "Drag from your front to where the attack should go. Two arrows that meet make a ring.", "back": "Drag the line behind the front your army could fall back to."}
const ASKED := [["reserves", "A division"], ["stores", "Stores"], ["air", "Bombers"], ["help", "Neighbours attack"]]
const STOPS := [["fight", "Battles"], ["contact", "Contact"], ["event", "News"], ["city", "Cities"], ["arrived", "Arrivals"], ["pocket", "Pockets"], ["command", "Orders"]]

var diorama: MenuDiorama  # set before it enters the tree
var board: CampaignTheatre
var m = Model.new()
var screen := "setup"  # setup, map, city, battle
var chosen: Array = []  # the formations that would obey
var fight = null  # the battle whose sheet lies here
var focus_city := -1
var tab := 0  # of the city's sheet: buildings, divisions
var mode := ""  # merge, scout: what the next click means
var map_layer := "front"  # "front", "supply", "weather"
var save_available := false
var preview_s := 0
var preview_side := 0
var preview_cmd := 2  # which of the five armies the player leads, -1 for all of them
var sel := -1  # the army whose sheet lies here
var preview_turn_based := false
var turn_based := false
var turn_step := 24  # hours executed per turn (6, 12, or 24) in turn-based mode
var _saved_turn_based := false
var _saved_turn_step := 24
var _turn_left := 0
var _turn_snap: Dictionary = {}
var _last_turn_summary := ""
var old_game
var overwrite := false
var locked := false
var speed := 0
var stops := {"fight": false, "contact": false, "event": true, "city": false, "arrived": false, "pocket": true, "command": true}

var _k := 1.0  # screen height against 900
var _t0 := 0.0  # how much of the current hour has gone by
var _last_speed := 1
var _read := 0  # news that have been seen to
var _sheet: PanelContainer
var _body: VBoxContainer
var _date: PanelContainer
var _clock: HBoxContainer
var _alerts: HBoxContainer
var _layers: PanelContainer
var _where: Label
var _turns := {}  # of each alert: which formation it showed last
var _wire: PanelContainer
var _tip: PanelContainer
var _paper_: PanelContainer  # a despatch that wants to be read
var _hint: Label
var _live: Array = []  # [control, what it should show]
var _dates: Array = []
var _was := ""
var _box := Rect2()  # the frame drawn round formations
var _boxing := false
var _drag := false
var _hold := -1  # the block the mouse is pulling
var _button := 0
var _pressed_at := Vector2.ZERO
var _trail := PackedVector2Array()
var _saved := 0


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	UiKit.steel = false
	board = CampaignTheatre.new()
	board.m = m
	diorama.rest(true)
	tree_exiting.connect(func():
		if screen != "setup" and not locked and m.result == "":
			persist()
		UiKit.steel = true
		if is_instance_valid(diorama):
			diorama.rest(false))
	var cf := ConfigFile.new()
	if cf.load(SLOT) == OK:
		old_game = cf.get_value("atlas", "state", {})
		save_available = m.restore(old_game)
		stops.merge(cf.get_value("atlas", "stops_2", {}), true)
		_saved_turn_based = bool(cf.get_value("atlas", "turn_based", false))
		_saved_turn_step = int(cf.get_value("atlas", "turn_step", 24))
		if _saved_turn_step not in [6, 12, 24]:
			_saved_turn_step = 24
		turn_based = _saved_turn_based
		preview_turn_based = _saved_turn_based
		turn_step = _saved_turn_step
	if get_tree().has_meta("front_return"):
		var data = get_tree().get_meta("front_return")
		get_tree().remove_meta("front_return")
		if m.restore(data.snapshot):
			screen = "map"
			chosen = [data.pair[0] if m.units[data.pair[0]].team == m.side else data.pair[1]]
			fight = m.fights[data.fight] if data.fight < m.fights.size() else null
			board.go_to(m.units[data.pair[1]].p, true)
			_read = m.news.size()
			if data.has("outcome") and fight != null:
				resolve(data)
			else:
				m.note = "The battle was broken off. The fighting goes on without you."
				if fight != null:
					screen = "battle"
			persist()
	if screen == "setup":
		m.new_game(0, 0, 1, preview_cmd)
	add_child(board)  # only now: it lays its railways as the rules know them
	if screen == "setup":
		_show_front()
	board.modulate.a = 0.0
	create_tween().tween_property(board, "modulate:a", 1.0, 0.7)
	_measure()
	resized.connect(_measure)


func _measure() -> void:
	_k = clampf(size.y / 900.0, 0.7, 3.0)
	for old in [_sheet, _date, _wire, _tip, _hint, _paper_, _layers]:
		if old != null:
			old.queue_free()
	_hint = _t("", 13, Color(0.72, 0.73, 0.71))
	var strip := StyleBoxFlat.new()
	strip.bg_color = Color(0.03, 0.034, 0.038, 0.66)
	strip.set_content_margin_all(_px(5))
	strip.content_margin_left = _px(12)
	strip.content_margin_right = _px(12)
	_hint.add_theme_stylebox_override("normal", strip)
	add_child(_hint)
	_wire = _plate("panel", 14)
	_layers = _plate("bar", 7)
	_layers.mouse_filter = MOUSE_FILTER_STOP
	_sheet = _plate("panel", 20)
	_sheet.mouse_filter = MOUSE_FILTER_STOP
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", _px(6))
	_sheet.add_child(_body)
	_date = _plate("bar", 6)
	_date.mouse_filter = MOUSE_FILTER_STOP
	_tip = _plate("panel", 13)
	_tip.visible = false
	_paper_ = _plate("panel", 28)
	_paper_.mouse_filter = MOUSE_FILTER_STOP
	_paper_.visible = false
	_was = ""
	board.recolour(true)
	refresh()


func _px(v: float) -> int:
	return maxi(1, roundi(v * _k))


func _plate(kind: String, pad: int) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", CampaignKit.plate(kind, _px(pad)))
	p.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(p)
	return p


# ---------------------------------------------------------------- the campaign

## Something has changed that is not just the time going by.
func refresh() -> void:
	chosen = chosen.filter(func(i): return i < m.units.size() and m.units[i].men > 0)
	if fight != null and fight not in m.fights:
		fight = null
		if screen == "battle":
			screen = "map"
	board.refresh(chosen if screen != "setup" else [])
	board.ink.chosen = chosen if screen != "setup" else []
	board.ink.focus = focus_city if screen in ["map", "city"] else -1
	board.ink.mode = mode
	if sel < 0 or sel >= m.armies.size() or not m.armies[sel].led:
		sel = m.armies.find(m.armies.filter(func(a): return a.led)[0]) if m.armies.any(func(a): return a.led) else -1
	board.ink.army = sel
	board.ink.map_layer = map_layer
	board.ink.turn_based = turn_based
	board.ink.turn_step = turn_step
	board.redraw()
	_write()


## The figures of an hour that has just gone by.
func _tick() -> void:
	board.refresh(chosen)
	board.redraw()
	if m.hour % 3 == 0:
		board.recolour()
	if _key() != _was and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		refresh()
	else:
		for e in _live + _dates:
			if is_instance_valid(e[0]):
				var v = e[1].call()
				if v is bool:
					e[0].visible = v
				elif e[0] is ProgressBar:
					e[0].value = v
				else:
					e[0].text = v


func _process(delta: float) -> void:
	board.tempo = SPEEDS[speed]
	var aside: float = (size.x - _sheet.position.x) / size.x if screen != "map" or _sheet.size.y > size.y * 0.6 else 0.0
	board.margin = lerpf(board.margin, aside, 1.0 - exp(-delta * 5.0))
	if screen == "setup" and not locked:
		board.place(1.0)
	if screen == "setup" or locked:
		return
	var go := Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)), float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	go += Vector2(float(Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_LEFT)), float(Input.is_physical_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_UP)))
	var at := get_local_mouse_position()
	if Settings.game.get("edge_pan", true) and DisplayServer.window_is_focused() and Rect2(Vector2.ZERO, size).has_point(at) and not _drag:
		go += Vector2(float(at.x >= size.x - 2.0) - float(at.x <= 1.0), float(at.y >= size.y - 2.0) - float(at.y <= 1.0))
	if go != Vector2.ZERO:
		board.pan(go.limit_length(1.0) * delta * 0.85)
	board.yaw += (float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q))) * delta * 1.3
	if speed > 0 and m.result == "" and not _paper_.visible:
		_t0 += delta * SPEEDS[speed]
		var n := 0
		while _t0 >= 1.0 and speed > 0 and n < 4:
			_t0 -= 1.0
			n += 1
			m.step()
			if turn_based and _turn_left > 0:
				_turn_left -= 1
			_hear()
			if turn_based and _turn_left <= 0 and speed > 0:
				speed = 0
				_t0 = 0.0
				_finish_turn_summary("")
				persist()
				_write_clock()
				refresh()
				break
		if n > 0:
			_t0 = minf(_t0, 1.0)
			_tick()
			if turn_based:
				_write_clock()
			if m.hour - _saved >= 24 or m.result != "":
				persist()
			if m.result != "":
				_turn_left = 0
				speed = 0
				refresh()
	board.place(_t0 if speed > 0 or _t0 > 0.0 else 1.0)


## What the last hour brought: it may be a reason to stop the clock.
func _hear() -> void:
	if m.news.is_empty():
		return
	var why := ""
	for e in m.news:
		if e.h != m.hour:
			continue
		if e.kind == "event":
			_despatch(e.text)
		var kind: String = e.kind
		if stops.get(kind, false) and (kind != "fight" or true):
			why = kind
			if e.p != null and kind != "event" and board.dist < 700.0 and not _on_map(e.p):
				board.go_to(e.p)
	if why != "":
		var was_turn := turn_based and _turn_left > 0
		_turn_left = 0
		set_speed(0)
		if was_turn:
			_finish_turn_summary(why)
	_write_wire()


func _on_map(p: Vector2) -> bool:
	var at := board.on_screen(p)
	return Rect2(40, _px(TOP + 24), _sheet.position.x - 80, size.y - _px(TOP + 84)).has_point(at)


func set_speed(s: int) -> void:
	if m.result != "" or screen == "setup":
		s = 0
	if speed > 0:
		_last_speed = speed
	speed = s
	_write_clock()


func persist() -> void:
	_saved = m.hour
	old_game = m.snapshot().duplicate(true)
	_saved_turn_based = turn_based
	_saved_turn_step = turn_step
	save_available = true
	var cf := ConfigFile.new()
	cf.set_value("atlas", "state", old_game)
	cf.set_value("atlas", "stops_2", stops)
	cf.set_value("atlas", "turn_based", turn_based)
	cf.set_value("atlas", "turn_step", turn_step)
	if cf.save(SLOT) != OK:
		m.note = "Save failed. Keep the campaign open."


func begin(resume := false) -> void:
	if resume:
		if not m.restore(old_game):
			return
		turn_based = _saved_turn_based
		turn_step = _saved_turn_step
	else:
		m.new_game(preview_s, preview_side, randi() % 100000 + 1, preview_cmd)
		turn_based = preview_turn_based
	screen = "map"
	mode = ""
	sel = -1
	fight = null
	chosen = []
	focus_city = -1
	overwrite = false
	_t0 = 0.0
	_turn_left = 0
	_turn_snap = {}
	_last_turn_summary = ""
	speed = 0
	_read = m.news.size()
	board.clear()
	_show_front()
	board.recolour(true)
	refresh()
	if m.hour == 0:
		if turn_based:
			m.note = "Turn-based mode: plan your orders across the front, then press END TURN (or SPACE) to execute the turn."
		else:
			m.note = ("You lead the %s. It holds its front by itself. Draw an offensive (O), let it prepare, and launch it (G)." % m.armies[sel].name if m.cmd >= 0 else "You lead every army on your side. Each holds its front by itself: draw offensives (O) and launch them (G).")
	persist()
	refresh()


func _show_front() -> void:
	board.yaw = 0.0
	board.go_to(_front_middle())
	board.dist = 560.0 if screen != "setup" else 820.0
	board._hold()


## The middle of our own formations: where the player wants to look first.
func _front_middle() -> Vector2:
	var sum := Vector2.ZERO
	var n := 0
	for u in m.units:
		if m.leads(m.units.find(u)) and u.men > 0:
			sum += u.p
			n += 1
	return sum / maxi(1, n) + Vector2(70.0 if m.side == 0 else -70.0, 0.0)


func back() -> void:
	if locked:
		return
	if _paper_.visible:
		_paper_.visible = false
		return
	if screen in ["battle", "city"]:
		screen = "map"
		fight = null
		focus_city = -1
	elif screen == "map" and mode != "":
		mode = ""
		m.note = ""
	elif screen == "map" and (not chosen.is_empty() or focus_city >= 0):
		chosen = []
		focus_city = -1
	elif screen == "map":
		_turn_left = 0
		set_speed(0)
		if m.result == "":
			persist()
		screen = "setup"
		preview_s = m.scenario
		preview_side = m.side
		preview_turn_based = turn_based
		preview_cmd = m.cmd
		m.new_game(preview_s, preview_side, 1, preview_cmd)
		board.clear()
		board.recolour(true)
	else:
		leave.emit()
		return
	refresh()


func resolve(data: Dictionary) -> void:
	var o: Array = data.outcome
	var share := [0.0, 0.0]
	for t in 2:
		share[t] = o[1][t] / float(maxi(1, o[3][t]))
	var surv: Array = o[6] if o.size() > 6 else [[], []]
	if o.size() > 7:
		for i in data.pair:
			m.lose_support(i, o[7][m.units[i].team])
	m.led(fight, data.pair[0], o[0], share, o[5], surv)
	var ours: bool = o[0] == m.side
	m.note = "Your battle was %s. %s" % ["won" if ours else ("lost" if o[0] == 1 - m.side else "undecided"),
		"It has decided the fight." if fight not in m.fights else "The fight goes on, and it now leans %s." % ("our way" if (fight.tilt > 0.0) == (m.units[data.pair[0]].team == m.side) else "the enemy's way")]


## Our formations without anything to do.
func idle_units() -> Array:
	var out: Array = []
	for i in m.units.size():
		var u = m.units[i]
		if m.leads(i) and u.hand and u.men > 0 and u.route.is_empty() and not m.engaged(i) and u.rout <= m.hour and not u.get("hold", false):
			out.append(i)
	return out


## Orders for the chosen formations: a place, an enemy, or a way drawn by hand.
func send(p: Vector2, line := PackedVector2Array(), more := false) -> void:
	if chosen.is_empty() or p.x < -100.0:
		return
	m.note = ""
	var aim: int = m.order(chosen, p, line, more)
	var way: PackedVector2Array = m.units[chosen[0]].route
	if way.is_empty() and aim < 0:
		m.note = "It is there already, or it is falling back and cannot be reached."
	refresh()


func action(id: String) -> void:
	if locked:
		return
	var arg := int(id.get_slice(":", 1)) if ":" in id else 0
	match id.get_slice(":", 0):
		"back":
			back()
			return
		"soldier":
			soldier.emit()
			return
		"resume":
			begin(true)
			return
		"start":
			if save_available and not overwrite:
				overwrite = true
			else:
				begin()
				return
		"alert":
			var what: String = id.get_slice(":", 1)
			var list: Array = _worries()[what]
			if not list.is_empty():
				var k: int = int(_turns.get(what, -1)) + 1
				_turns[what] = k
				var e = list[k % list.size()]
				screen = "map"
				focus_city = -1
				fight = null
				mode = ""
				if what == "battle":
					fight = e
					screen = "battle"
					chosen = []
				else:
					chosen = [e]
				board.go_to(m.units[e.d if what == "battle" else e].p, board.dist > 700.0)
		"s", "f", "cmd":
			if id.begins_with("s"):
				preview_s = arg
			elif id.begins_with("c"):
				preview_cmd = arg
			else:
				preview_side = arg
			m.new_game(preview_s, preview_side, 1, preview_cmd)
			board.clear()
			board.recolour(true)
			overwrite = false
		"mode":
			preview_turn_based = (arg == 1)
			overwrite = false
		"tstep":
			if arg in [6, 12, 24] and _turn_left <= 0:
				turn_step = arg
				board.ink.turn_step = turn_step
				board.redraw()
				persist()
				_write_date()
				_write_clock()
			return
		"end_turn":
			if turn_based and m.result == "" and not _paper_.visible and _turn_left <= 0:
				_snapshot_turn_start()
				_turn_left = turn_step
				set_speed(3)
				_tick()
			return
		"stop_turn":
			var was_running := _turn_left > 0
			_turn_left = 0
			_t0 = 0.0
			set_speed(0)
			if was_running:
				_finish_turn_summary("halted")
			_tick()
			return
		"toggle_pace":
			turn_based = not turn_based
			preview_turn_based = turn_based
			_turn_left = 0
			_t0 = 0.0
			_turn_snap = {}
			set_speed(0)
			m.note = "Switched to Turn-based command (%dh turns). Plan orders and press END TURN." % turn_step if turn_based else "Switched to Real-time command. Use the clock or SPACE to run."
			persist()
		"layer":
			var layers: Array[String] = ["front", "supply", "weather", "paper"]
			map_layer = layers[clampi(arg, 0, 3)]
			board.ink.map_layer = map_layer
			board.redraw()
			_write_layers()
			return
		"speed":
			if not turn_based:
				set_speed(arg)
			return
		"next":
			var free := idle_units()
			if not free.is_empty():
				var last: int = chosen[-1] if not chosen.is_empty() else -1
				var after := free.filter(func(i): return i > last)
				chosen = [after[0] if not after.is_empty() else free[0]]
				screen = "map"
				mode = ""
				m.note = ""
				focus_city = -1
				board.go_to(m.units[chosen[0]].p)
		"army":
			sel = arg
			chosen = []
			mode = ""
			board.go_to(Command.along(m.armies[sel].line, Command.length(m.armies[sel].line) * 0.5)[0])
		"draw":
			var what: String = id.get_slice(":", 1)
			mode = "" if mode == what else what
			m.note = DRAWS[what] if mode != "" else ""
			chosen = []
			screen = "map"
			fight = null
		"wipe":
			Command.wipe(m, sel)
			m.note = "The plan is wiped off the map. The army holds its front."
		"launch":
			if m.armies[sel].plan == "attack":
				Command.stop(m, sel, "The %s has broken off its offensive.")
			elif not Command.launch(m, sel):
				m.note = "Draw an offensive first (O)."
		"fallback":
			if not Command.fall_back(m, sel):
				m.note = "Draw a line to fall back to first (B)."
		"bold":
			m.armies[sel].bold = arg
		"ask":
			Command.ask(m, id.get_slice(":", 1))
		"rejoin":
			Command.rejoin(m, chosen if not chosen.is_empty() else Command.who(m, sel))
			m.note = "Back under the orders of the army."
		"breakout":
			for i in chosen:
				Command.break_out(m, i)
				m.units[i].hand = true
			m.note = "They try to fight their way out."
		"pose":
			m.set_pose(chosen, arg)
		"halt":
			m.halt(chosen)
		"city":
			screen = "city"
			tab = 0
			_city_here()
		"tab":
			tab = arg
		"build":
			m.build(focus_city, arg)
		"raise":
			m.raise(focus_city, arg)
		"reinforce":
			for i in chosen:
				m.reinforce(i)
		"repair_co":
			if not chosen.is_empty():
				m.repair_company(chosen[0])
		"promote_co":
			if not chosen.is_empty():
				m.promote_company(chosen[0])
		"attach_co":
			if not chosen.is_empty():
				m.attach_support(chosen[0], arg)
		"split":
			var half: int = m.split(chosen[0])
			if half >= 0:
				chosen.append(half)
		"merge":
			mode = "" if mode == "merge" else "merge"
			m.note = "Click the formation beside it that takes it in." if mode != "" else ""
		"scout":
			mode = "" if mode == "scout" else "scout"
			m.note = "Click the country the aircraft should look at. It costs 2 oil." if mode != "" else ""
		"fight":
			fight = m.fights[arg]
			screen = "battle"
			board.go_to(m.units[fight.d].p)
		"lead", "watch":
			_to_battle(id == "watch")
			return
		"breakoff":
			for i in (fight.a if m.units[fight.a[0]].team == m.side else [fight.d]).duplicate():
				m.break_off(i)
				m.set_pose([i], m.RETREAT)
		"stop":
			stops[STOPS[arg][0]] = not stops[STOPS[arg][0]]
		"fit":
			board.show_all()
		"front":
			_show_front()
	refresh()


## Leaves for the field. The armies there are what the two formations really have: their tanks, their
## weapons, how much they have been through and how much of that they can still take.
func _to_battle(watching: bool) -> void:
	set_speed(0)
	locked = true
	persist()
	var i: int = fight.a[0]
	for a in fight.a:
		if m._worth(m.units[a]) > m._worth(m.units[i]):
			i = a
	var j: int = fight.d
	var o: Array = m.odds(fight.a, j)
	var army := {}
	var armour := [0, 0]
	var kinds := {}
	var xp := [0.0, 0.0]
	var nerve := [0.0, 0.0]
	var reserve := [1.0, 1.0]
	var veterans := {}
	var attached := {}
	for k in [i, j]:
		var u = m.units[k]
		army[u.team] = m.platoon(k)
		attached[u.team] = u.get("attachments", []).duplicate()
		kinds[u.team] = u.kinds.keys().filter(func(q): return u.kinds[q] > 0)
		for q in kinds[u.team]:
			armour[u.team] += int(army[u.team].get(q, 0))
		xp[u.team] = u.xp / 100.0
		nerve[u.team] = u.morale / 100.0
		reserve[u.team] = clampf((o[0] if k == i else o[1]) / ((o[0] + o[1]) * 0.5), 0.45, 1.7)
		veterans[u.team] = u.get("company_veterans", []).duplicate(true)
	var spot: Vector2 = m.units[j].p
	var n: int = m.city(spot)
	var town: bool = m.points[n].distance_to(spot) < 30.0
	var kind := "crossing" if town or m.units[j].dig > 50.0 else ("meeting" if m.units[j].dig < 8.0 else "platoon")
	var st_hr: int = m.stamp().hour
	var op_weather: int = 4 if (st_hr >= 22 or st_hr < 5) else (3 if m.sky >= 2 else (2 if st_hr < 9 or st_hr >= 20 else 1))
	# Choose contextual Eastern Front theatre matching campaign weather & season!
	var battle_map := "eastern_sector_1941"
	if m.stamp().month >= 11 or m.stamp().month <= 3:
		battle_map = "winter_steppe"
	elif m.sky >= 2:
		battle_map = "rasputitsa_1941"
	battle.emit({"mode": kind, "map": battle_map, "seed": 1941 + n * 7 + m.hour / 6, "weather": op_weather, "squads": 2, "difficulty": 1, "side": m.side, "spectator": watching,
		"year": m.stamp().year + (m.stamp().month - 1) / 12.0 + m.stamp().day / 372.0, "tanks": armour.max() > 0, "armour": armour, "roster": army, "kinds": kinds, "country": m.country(spot), "xp": xp, "nerve": nerve, "reserve": reserve,
		"veterans": veterans, "attached": attached, "pair": [i, j], "fight": m.fights.find(fight), "snapshot": m.snapshot().duplicate(true)})


# ---------------------------------------------------------------- the mouse

func _gui_input(event: InputEvent) -> void:
	if locked or not event is InputEventMouse or screen == "setup" and not event is InputEventMouseMotion:
		return
	if event is InputEventMouseMotion:
		if _button != 0 and event.position.distance_to(_pressed_at) > 7.0:
			_drag = true
		if _drag:
			if mode in DRAWS and _button in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
				var p := board.under(event.position)
				if _trail.is_empty():
					_trail.append(board.under(_pressed_at))
				if _trail[-1].distance_to(p) > 6.0 and Rect2(-15, -15, 1200, 1200).has_point(p):
					_trail.append(p)
					board.ink.trail = Command.trace(m, _trail[0], p) if mode == "line" else Command.tidy(_trail)
					board.redraw()
			elif _button == MOUSE_BUTTON_MIDDLE or (_button == MOUSE_BUTTON_RIGHT and chosen.is_empty()):
				board.drag(event.position - event.relative, event.position)
			elif _hold >= 0 or _button == MOUSE_BUTTON_RIGHT:  # a way drawn by hand
				if _hold >= 0 and _hold not in chosen:
					chosen = [_hold]
					screen = "map"
					focus_city = -1
					refresh()
				var p := board.under(event.position)
				if _trail.is_empty():
					_trail.append(m.units[chosen[0]].p if _hold >= 0 else board.under(_pressed_at))
				if _trail[-1].distance_to(p) > 7.0:
					_trail.append(p)
					board.ink.trail = _trail
					board.redraw()
				var mean := Vector2.ZERO
				for i in chosen:
					mean += m.units[i].p / chosen.size()
				board.show_ghosts(chosen.map(func(i): return [i, p + (m.units[i].p - mean).limit_length(130.0)]))
			elif _button == MOUSE_BUTTON_LEFT:
				_boxing = true
				_box = Rect2(_pressed_at, event.position - _pressed_at).abs()
				queue_redraw()
		_point(event.position)
		return
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if event.pressed:
			board.zoom_by(0.87 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.15, event.position)
		return
	var open: bool = m.result == "" and screen != "setup"
	if event.pressed:
		if _button != 0:
			return
		_button = event.button_index
		_pressed_at = event.position
		_drag = false
		_trail = PackedVector2Array()
		var i := board.unit_at(event.position) if open and _button == MOUSE_BUTTON_LEFT and mode == "" else -1
		_hold = i if i >= 0 and m.leads(i) else -1
		if event.double_click and _hold >= 0:  # its whole army
			chosen = range(m.units.size()).filter(func(k): return m.leads(k) and m.units[k].men > 0 and m.units[k].army == m.units[_hold].army)
			refresh()
			_button = 0
		return
	if event.button_index != _button:
		return
	_button = 0
	var pulled := _hold
	_hold = -1
	board.ink.trail = PackedVector2Array()
	board.show_ghosts([])
	if _boxing:
		_boxing = false
		queue_redraw()
		var got: Array = []
		for i in m.units.size():
			if m.leads(i) and m.units[i].men > 0 and _box.has_point(board.tokens.spot(i)):
				got.append(i)
		if Input.is_key_pressed(KEY_SHIFT):
			for i in chosen:
				if i not in got:
					got.append(i)
		chosen = got
		screen = "map"
		fight = null
		focus_city = -1
		refresh()
		return
	if not open:
		return
	if _drag and mode in DRAWS:
		_trail.append(board.under(event.position))
		_drawn(_trail)
		_trail = PackedVector2Array()
		return
	if _drag:
		if (pulled >= 0 or event.button_index == MOUSE_BUTTON_RIGHT) and not chosen.is_empty():
			var p := board.under(event.position)
			_trail.append(p)
			var line := _trail
			_trail = PackedVector2Array()
			send(p, line, Input.is_key_pressed(KEY_SHIFT))
		return
	_click(event.button_index, event.position)


## A line has been drawn on the map for the army.
func _drawn(line: PackedVector2Array) -> void:
	var what := mode
	var good := false
	match what:
		"line": good = Command.set_line(m, sel, line)
		"arrow": good = Command.add_arrow(m, sel, line)
		"back": good = Command.set_back(m, sel, line)
	if good:
		m.note = {"line": "The army takes over this stretch of the front.", "arrow": "The spearheads gather behind the arrow. The longer they prepare, the harder they hit.", "back": "The line is being dug. Say when to fall back to it."}[what]
		if what != "arrow" or m.armies[sel].arrows.size() >= Command.MOST:
			mode = ""
	else:
		m.note = {"line": "That is too short, or there is no front there.", "arrow": "Draw it longer. An army can follow three arrows at most.", "back": "Most of it must run through our own country."}[what]
	refresh()


func _click(button: int, at: Vector2) -> void:
	var p := board.under(at)
	var i := board.unit_at(at)
	var ours: bool = i >= 0 and m.leads(i)
	if mode in DRAWS:
		if button == MOUSE_BUTTON_RIGHT:
			mode = ""
			m.note = ""
		else:
			m.note = DRAWS[mode]
	elif i >= 0 and m.units[i].team == m.side and not ours and button == MOUSE_BUTTON_LEFT and not m.engaged(i):
		m.note = "%s belongs to the %s. High command gives it its orders." % [m.title(i), m.armies[m.units[i].army].name]
	elif mode == "merge" and not chosen.is_empty() and button == MOUSE_BUTTON_LEFT:
		mode = ""
		m.note = "Choose one of our formations beside it."
		if ours and m.can_merge(chosen[0], i):
			m.merge(chosen[0], i)
			chosen = [i]
	elif mode == "scout" and button == MOUSE_BUTTON_LEFT:
		mode = ""
		m.note = "Aircraft are over the area for ten hours." if m.scout(p) else ("No flying in this weather." if not m.flying(m.side) else "No airfield of ours reaches that far, or there is no oil.")
	elif button == MOUSE_BUTTON_RIGHT:
		mode = ""
		if not chosen.is_empty():
			send(m.units[i].p if i >= 0 and not ours and board.shown(i) else p, PackedVector2Array(), Input.is_key_pressed(KEY_SHIFT))
			return
	elif ours:
		m.note = ""
		screen = "map"
		fight = null
		if Input.is_key_pressed(KEY_SHIFT):
			if i in chosen:
				chosen.erase(i)
			else:
				chosen.append(i)
		else:
			chosen = [i]
		sel = m.units[i].army
		focus_city = -1
	elif i >= 0 and m.engaged(i) and board.shown(i):
		fight = m.fight_of(i)
		screen = "battle"
	else:
		m.note = ""
		chosen = []
		fight = null
		focus_city = board.city_at(at)
		screen = "city" if focus_city >= 0 and m.held(focus_city) == m.side else "map"
		tab = 0
	refresh()


func _city_here() -> void:
	if focus_city < 0 and not chosen.is_empty():
		focus_city = m.city(m.units[chosen[0]].p, 60.0)
	if focus_city < 0 or m.held(focus_city) != m.side:
		screen = "map"


func _draw() -> void:
	if _boxing:
		draw_rect(_box, Color(0.95, 0.66, 0.28, 0.10))
		draw_rect(_box, Color(0.95, 0.66, 0.28, 0.9), false, 1.5 * _k)


## The card beside the mouse: what is there and what a click would do.
func _point(at: Vector2) -> void:
	var i := board.unit_at(at) if screen != "setup" else -1
	var n := board.city_at(at) if screen != "setup" else -1
	var hot: int = i if i >= 0 and m.units[i].team != m.side and board.shown(i) and not chosen.is_empty() else -1
	if board.ink.aimed != hot:
		board.ink.aimed = hot
		board.redraw()
	var p0 := board.under(at) if screen != "setup" else Vector2.INF
	var land: bool = p0 != Vector2.INF and Rect2(-15, -15, 1200, 1200).has_point(p0) and _on_map(at)
	board.pointed = Country.province(p0) if land else 0
	if _where != null and is_instance_valid(_where):
		_where.text = "%s:  %s" % [Country.provinces[board.pointed - 1].name, m.lie(p0)] if board.pointed > 0 else ""
		_where.reset_size()
		_where.position = Vector2(_layers.position.x + _layers.size.x - _where.size.x - _px(4), _layers.position.y - _where.size.y - _px(4))
	_tip.visible = (i >= 0 or n >= 0 or land and not chosen.is_empty()) and not _drag
	if not _tip.visible:
		return
	for c in _tip.get_children():
		_tip.remove_child(c)
		c.queue_free()
	var box := UiKit.vbox(_px(3))
	_tip.add_child(box)
	if i >= 0:
		var u = m.units[i]
		var col := UiKit.C_BLUE if u.team == 0 else UiKit.C_RED
		if not board.shown(i):
			box.add_child(_t("Last seen %d hours ago" % (m.hour - u.mem[1]), 16, col))
			box.add_child(_t("about %d men" % (roundi(u.mem[2] / 500.0) * 500), 14))
		else:
			box.add_child(_t(m.title(i), 17, col))
			box.add_child(_t("%d men%s" % [u.men, ", %d tanks" % u.tanks if u.tanks > 0 else ""], 14))
			if u.team == m.side:
				box.add_child(_t(m.armies[u.army].name, 13, CampaignKit.AMBER if m.leads(i) else UiKit.C_DIM))
			box.add_child(_t("%s, %s" % [m.grade(i), m.where(u.p)] + (", dug in" if u.dig > 45.0 else ""), 13, UiKit.C_DIM))
			box.add_child(_t(m.lie(u.p), 13, UiKit.C_DIM))
			if u.team == m.side and not u.route.is_empty():
				box.add_child(_t("On the march to %s, about %s" % [m.place(u.route[-1]), _span(m.eta(i, u.route))], 13))
			if hot >= 0:
				var o: Array = m.odds(chosen, i)
				box.add_child(_t("%d against %d.  Right-click to attack" % o, 14, UiKit.C_GOOD if o[0] > o[1] else UiKit.C_BAD))
	if n >= 0:
		box.add_child(_t(m.NAMES[n] + ("   objective" if n in m.objectives else ""), 17 if i < 0 else 14))
		if i < 0:
			box.add_child(_t("Held by us" if m.held(n) == m.side else "In enemy hands", 14, UiKit.C_DIM))
		if m.held(n) == m.side:
			if not m.sites[n].is_empty():
				box.add_child(_t(", ".join(m.sites[n].map(func(k): return m.PROJECTS[k])), 13, UiKit.C_DIM))
			if 0 in m.sites[n]:
				box.add_child(_t("Depot %d%% full" % roundi((1.0 if m.base(n, m.side) else m.store[n] / m.FULL) * 100.0), 13))
			if m.blocked.get(n, 0) > m.hour:
				box.add_child(_t("No trains for %d hours: the track is being repaired" % (m.blocked[n] - m.hour), 13, UiKit.C_BAD))
	if land and i < 0:  # what the country there is like
		box.add_child(_t(m.lie(p0), 13, UiKit.C_DIM))
		if chosen.size() == 1 and m.tracks(m.side)[m.cell(p0)] == 1:
			box.add_child(_t("On our railway", 13, UiKit.C_GOOD))
	_tip.reset_size()
	var p := at + Vector2(22.0, 18.0) * _k
	p.x = minf(p.x, _sheet.position.x - _tip.size.x - 8.0)
	p.y = minf(p.y, size.y - _tip.size.y - 8.0)
	_tip.position = p


func _span(h: float) -> String:
	return "%d hours" % maxi(1, roundi(h)) if h < 36.0 else "%.1f days" % (h / 24.0)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo or screen == "setup" or locked:
		return
	match event.keycode:
		KEY_SPACE:
			if _paper_.visible:
				_paper_.visible = false
			elif turn_based:
				if _turn_left > 0 or speed > 0:
					action("stop_turn")
				else:
					action("end_turn")
			else:
				set_speed(0 if speed > 0 else _last_speed)
		KEY_1, KEY_2, KEY_3:
			if turn_based:
				if _turn_left <= 0:
					var steps: Array[int] = [6, 12, 24]
					action("tstep:%d" % steps[event.keycode - KEY_1])
			else:
				set_speed(event.keycode - KEY_0)
		KEY_TAB:
			action("next")
		KEY_F:
			action("fit" if board.dist < 900.0 else "front")
		KEY_H:
			action("halt")
		KEY_L, KEY_O, KEY_B:
			action("draw:" + {KEY_L: "line", KEY_O: "arrow", KEY_B: "back"}[event.keycode])
		KEY_G:
			action("launch")
		KEY_DELETE, KEY_BACKSPACE:
			action("wipe")
		KEY_Z, KEY_X, KEY_C, KEY_V:
			action("pose:%d" % [KEY_Z, KEY_X, KEY_C, KEY_V].find(event.keycode))
		_:
			return
	get_viewport().set_input_as_handled()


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
	r.color = Color(1.0, 0.96, 0.86, 0.13)
	r.custom_minimum_size = Vector2(0, maxi(1, _px(1)))
	return r


## The head of a part of the sheet: small amber letters and a line to the edge.
func _cap(text: String) -> Control:
	var l := ColorRect.new()
	l.color = Color(0.94, 0.66, 0.30, 0.28)
	l.custom_minimum_size = Vector2(0, maxi(1, _px(1)))
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	l.size_flags_vertical = SIZE_SHRINK_CENTER
	return _row([_t(text, 12, CampaignKit.AMBER), l])


func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, _px(h))
	return c


func _fill() -> Control:
	var c := Control.new()
	c.size_flags_vertical = SIZE_EXPAND_FILL
	return c


func _btn(id: String, text: String, strong := false, enabled := true, sz := 16) -> Button:
	var holds: bool = id.get_slice(":", 0) in ["speed", "layer", "pose", "tab", "tstep", "scout", "merge", "stop", "s", "f", "mode", "cmd", "army", "draw", "bold"]
	var b := CampaignKit.button(text, _px(sz), ("on" if holds else "strong") if strong else "button")
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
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
	return _btn(id, text, on)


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
	box.bg_color = Color(0.02, 0.022, 0.026, 0.9)
	box.border_color = Color(1.0, 0.96, 0.86, 0.14)
	box.set_border_width_all(1)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.74, 0.24, 0.16) if v < 30 else (Color(0.82, 0.58, 0.24) if v < 55 else Color(0.46, 0.60, 0.32))
	bar.add_theme_stylebox_override("background", box)
	bar.add_theme_stylebox_override("fill", fill)
	var n := _t(str(v), 14, UiKit.C_BAD if v < 30 else UiKit.C_TEXT)
	n.custom_minimum_size = Vector2(_px(30), 0)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return _row([l, bar, n])


## A label whose text follows the clock.
func _lv(what: Callable, sz := 16, col := UiKit.C_TEXT, wrap := false) -> Label:
	var l := _t(what.call(), sz, col, wrap)
	_live.append([l, what])
	return l


## A gauge that does the same.
func _dial(what: String, value: Callable) -> Control:
	var g := _gauge(what, roundi(value.call()))
	_live.append([g.get_child(1), value])
	_live.append([g.get_child(2), func(): return str(roundi(value.call()))])
	return g


## What the sheet is about. As long as this stays the same it is not written again.
func _key() -> String:
	var parts: Array = [screen, chosen, focus_city, tab, mode, m.result, overwrite, preview_s, preview_side, preview_turn_based, turn_based, turn_step, _last_turn_summary, m.stock[m.side] if screen == "city" else 0, m.forming.size(), m.fights.size() if screen == "map" else 0]
	for i in chosen:
		parts.append([m.units[i].pose, m.engaged(i), m.units[i].rout > m.hour, m.depot(i), m.units[i].tanks > 0, m.supplied(m.units[i], m.network(m.side))])
	if sel >= 0 and screen == "map" and chosen.is_empty():
		var a: Dictionary = m.armies[sel]
		parts.append([sel, a.plan, a.arrows.size(), a.back.size(), a.bold, m.task, m.trust, Command.ASKS.keys().map(func(w): return Command.refusal(m, w) == ""), Command.who(m, sel).any(func(i): return m.units[i].hand)])
	for i in chosen:
		parts.append(m.units[i].hand)
	parts.append(preview_cmd)
	if fight != null:
		parts.append([m.can_lead(fight), fight.a, fight.d, m.fights.has(fight)])
	for n in m.objectives:
		parts.append(m.held(n))
	return str(parts)


func _write() -> void:
	if _sheet == null:
		return
	_was = _key()
	_live = []
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	match screen:
		"setup": _setup_sheet()
		"battle": _battle_sheet()
		"city": _city_sheet()
		_:
			if m.result != "":
				_end_sheet()
			elif chosen.size() == 1:
				_unit_sheet()
			elif chosen.size() > 1:
				_group_sheet()
			else:
				_front_sheet()
	var w := _px(388)
	var tall: bool = screen != "map" or chosen.size() <= 1 or m.result != ""
	var top := TOP + 10 if screen != "setup" else 10
	_sheet.position = Vector2(size.x - w - _px(10), _px(top))
	_sheet.custom_minimum_size = Vector2(w, size.y - _px(top + 10) if tall else 0.0)
	_sheet.reset_size()
	_write_layers()
	_write_date()
	_write_clock()
	_write_wire()
	_hint.visible = screen != "setup"
	var sp_txt := "SPACE  end turn" if turn_based else "SPACE  clock"
	_hint.text = "RIGHT-CLICK  march or attack     RIGHT-DRAG  draw the way     SHIFT  add" if not chosen.is_empty() else ("DRAG  draw     RIGHT-CLICK or ESC  done" if mode in DRAWS else "CLICK or DRAG  choose     MIDDLE or WASD  move     WHEEL  zoom     Q E  turn     %s" % sp_txt)
	_hint.reset_size()
	_hint.position = Vector2(_px(10), size.y - _hint.size.y - _px(8))
	_tip.visible = false


## The bar across the top: the country, its stores, what has to be taken, what the chief of staff worries about,
## the weather, the date and the clock.
func _write_date() -> void:
	for c in _date.get_children():
		_date.remove_child(c)
		c.queue_free()
	_dates = []
	_date.visible = screen != "setup"
	var row := _row([], 14)
	_date.add_child(row)
	var fac: String = ["GERMAN", "SOVIET"][m.side]
	var flag := TextureRect.new()
	flag.texture = FlagTextureProvider.get_texture(fac)
	flag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	flag.stretch_mode = TextureRect.STRETCH_SCALE
	flag.custom_minimum_size = Vector2(_px(34) * FlagTextureProvider.ratio(fac), _px(34))
	flag.size_flags_vertical = SIZE_SHRINK_CENTER
	flag.modulate = Color(0.86, 0.84, 0.80)
	row.add_child(_gap_w(2))
	row.add_child(flag)
	var v := UiKit.vbox(0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(_head(m.TITLES[m.scenario], 19))
	v.add_child(_dated(func(): return "Day %d of 60" % mini(60, m.hour / 24 + 1) + ("   Turn %d" % (1 + int(m.hour / maxi(1, turn_step))) if turn_based else ""), 12, CampaignKit.DIM))
	row.add_child(v)
	row.add_child(_bar())
	for j in 5:
		var q := _row([CampaignKit.sign_("i_" + ["steel", "oil", "food", "men", "industry"][j], _px(19), Color(0.78, 0.76, 0.69)), _dated(func(): return str(m.stock[m.side][j]), 17)], 5)
		q.tooltip_text = STORES[j]
		q.mouse_filter = MOUSE_FILTER_PASS
		row.add_child(q)
	var tr := _row([CampaignKit.sign_("i_train", _px(19), Color(0.78, 0.76, 0.69)), _dated(func(): return str(m.trains.filter(func(t): return t.team == m.side).size()) if m.hour >= m.halted[m.side] else "0", 17)], 5)
	tr.tooltip_text = "Supply trains on the way"
	tr.mouse_filter = MOUSE_FILTER_PASS
	row.add_child(tr)
	row.add_child(_bar())
	for n in m.objectives:
		var ours: bool = m.held(n) == m.side
		var q := _row([CampaignKit.sign_("i_star", _px(15), UiKit.C_GOOD if ours else CampaignKit.AMBER), _t(m.NAMES[n], 14, UiKit.C_GOOD if ours else CampaignKit.TEXT)], 4)
		q.tooltip_text = "Objective: " + ("ours" if ours else "in enemy hands")
		q.mouse_filter = MOUSE_FILTER_PASS
		row.add_child(q)
	var push := Control.new()
	push.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(push)
	_alerts = _row([], 6)
	_alerts.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(_alerts)
	for e in [["battle", "i_battle", "Battles. Click to look at the next one"], ["cut", "i_cut", "Cut off from supply"], ["low", "i_oil", "Low on fuel, ammunition or food"], ["idle", "i_idle", "Formations without orders"]]:
		var b := CampaignKit.button("0", _px(14), "strong" if e[0] == "cut" else "button", e[1])
		b.tooltip_text = e[2]
		b.pressed.connect(func(): action("alert:" + e[0]))
		_alerts.add_child(b)
		_dates.append([b, func(): return str(_worries()[e[0]].size())])
		_dates.append([b, func(): return not _worries()[e[0]].is_empty()])
		b.text = str(_worries()[e[0]].size())
		b.visible = b.text != "0"
	row.add_child(_bar())
	var w := UiKit.vbox(0)
	w.alignment = BoxContainer.ALIGNMENT_CENTER
	w.add_child(_dated(func(): return str(m.SKIES[m.sky]) + (", night" if m.night() else ""), 14))
	w.add_child(_dated(func(): return "Deep mud" if m.wet > 70.0 else ("Muddy roads" if m.wet > 40.0 else "Dry roads"), 12, CampaignKit.DIM))
	row.add_child(_row([CampaignKit.sign_(["i_clear", "i_cloud", "i_rain", "i_storm"][clampi(m.sky, 0, 3)], _px(24), Color(0.82, 0.80, 0.72)), w], 7))
	row.add_child(_bar())
	v = UiKit.vbox(0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.custom_minimum_size = Vector2(_px(126), 0)
	v.add_child(_dated(func():
		var d: Dictionary = m.stamp()
		return "%d %s %d" % [d.day, MONTH[d.month - 1].left(3).to_upper(), d.year], 18, CampaignKit.AMBER))
	v.add_child(_dated(func(): return "%02d:00" % m.stamp().hour + (("   moving, %d h left" % _turn_left if _turn_left > 0 else "   planning") if turn_based else ""), 13))
	row.add_child(v)
	_clock = _row([], 4)
	_clock.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(_clock)
	row.add_child(_gap_w(2))
	_date.custom_minimum_size = Vector2(size.x, _px(TOP))
	_date.position = Vector2.ZERO
	_date.reset_size()


## What the chief of staff would tell the commander about.
func _worries() -> Dictionary:
	var out := {"battle": [], "cut": [], "low": [], "idle": idle_units()}
	for f in m.fights:
		if m.leads(f.d) or f.a.any(func(i): return m.leads(i)):
			out.battle.append(f)
	for e in board.tokens.list:
		if not e.led:
			continue
		if e.cut:
			out.cut.append(e.i)
		elif e.low:
			out.low.append(e.i)
	return out


func _dated(what: Callable, sz := 14, col := CampaignKit.TEXT) -> Label:
	var l := _t(what.call(), sz, col)
	_dates.append([l, what])
	return l


func _bar() -> Control:
	var r := ColorRect.new()
	r.color = Color(1.0, 0.96, 0.86, 0.12)
	r.custom_minimum_size = Vector2(maxi(1, _px(1)), _px(34))
	r.size_flags_vertical = SIZE_SHRINK_CENTER
	return r


func _gap_w(w: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(_px(w), 0)
	return c


func _key_cap(id: String, icon: String, tip: String, kind: String, text := "") -> Button:
	var b := CampaignKit.button(text, _px(14), kind, icon)
	b.custom_minimum_size = Vector2(_px(34), _px(32))
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER if text == "" else HORIZONTAL_ALIGNMENT_LEFT
	b.tooltip_text = tip
	b.pressed.connect(func(): action(id))
	return b


func _write_clock() -> void:
	if _clock == null or not is_instance_valid(_clock):
		return
	for c in _clock.get_children():
		_clock.remove_child(c)
		c.queue_free()
	_clock.visible = screen != "setup" and m.result == ""
	if not _clock.visible:
		return
	if turn_based:
		for s: int in [6, 12, 24]:
			var b := _key_cap("tstep:%d" % s, "", "Turn length: %d hours" % s, "on" if turn_step == s else "button", "%dh" % s)
			b.disabled = _turn_left > 0
			_clock.add_child(b)
		var run := _turn_left > 0
		_clock.add_child(_key_cap("stop_turn" if run else "end_turn", "t_0" if run else "t_1", "Stop the turn (SPACE)" if run else "Carry out %d hours (SPACE)" % turn_step, "strong", "Stop" if run else "End turn"))
		_clock.add_child(_key_cap("toggle_pace", "", "Switch to real time", "button", "Live"))
	else:
		for k in 4:
			_clock.add_child(_key_cap("speed:%d" % k, "t_%d" % k, ["Stop the clock (SPACE)", "Slow (1)", "Fast (2)", "Very fast (3)"][k], "on" if speed == k else "button"))
		_clock.add_child(_key_cap("toggle_pace", "", "Switch to turns", "button", "Turn"))


## Bottom right: what the map shows, and what lies under the mouse.
func _write_layers() -> void:
	for c in _layers.get_children():
		_layers.remove_child(c)
		c.queue_free()
	_layers.visible = screen != "setup"
	_where = _t("", 13, CampaignKit.TEXT)
	_where.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_where.add_theme_constant_override("outline_size", _px(5))
	_where.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.02, 0.85))
	var row := _row([], 5)
	for k in 4:
		row.add_child(_key_cap("layer:%d" % k, "", ["The front, the objectives and the marches", "Railways in use, depots and how far their lorries reach", "Mud, and how hard the roads are", "The printed sheets of 1944"][k], "on" if map_layer == ["front", "supply", "weather", "paper"][k] else "button", ["Front", "Supply", "Weather", "1944 sheets"][k]))
	row.add_child(_key_cap("fit" if board.dist < 900.0 else "front", "", "The whole front, and back (F)", "button", "Whole map"))
	_layers.add_child(row)
	_where.top_level = true
	_layers.add_child(_where)
	_layers.reset_size()
	_layers.position = Vector2(size.x - _layers.size.x - _px(10) - (size.x - _sheet.position.x if _sheet.custom_minimum_size.y > 0.0 else 0.0), size.y - _layers.size.y - _px(8))


## The telegrams: what has come in lately. A click on one goes to the place.
func _write_wire() -> void:
	for c in _wire.get_children():
		_wire.remove_child(c)
		c.queue_free()
	var list: Array = m.news.filter(func(e): return e.kind != "event" and m.hour - e.h < 48).slice(-5) if screen != "setup" else []
	_wire.visible = screen != "setup" and (not list.is_empty() or m.note != "")
	if not _wire.visible:
		return
	var v := UiKit.vbox(_px(3))
	_wire.add_child(v)
	for e in list:
		var d: Dictionary = m.stamp(e.h)
		var b := Button.new()
		b.flat = true
		b.focus_mode = FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size = Vector2(_px(380), 0)
		b.text = "%d %s %02d:00  %s" % [d.day, MONTH[d.month - 1].left(3), d.hour, e.text]
		b.add_theme_font_override("font", UiKit.sans())
		b.add_theme_font_size_override("font_size", _px(13))
		b.custom_minimum_size.y = UiKit.sans().get_multiline_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, _px(374), _px(13)).y + _px(3)  # a button does not grow with its lines
		var col := UiKit.C_GOOD if e.good > 0 else (UiKit.C_BAD if e.good < 0 else UiKit.C_TEXT)
		for q in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(q, col)
		for q in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(q, StyleBoxEmpty.new())
		if e.p != null:
			b.pressed.connect(func(): board.go_to(e.p, true))
		v.add_child(b)
	if m.note != "":
		if not list.is_empty():
			v.add_child(_rule())
		var l := _t(m.note, 15, UiKit.C_TEXT, true)
		l.custom_minimum_size = Vector2(_px(380), 0)
		v.add_child(l)
	_wire.reset_size()
	_lay_wire.call_deferred()


func _lay_wire() -> void:
	if is_instance_valid(_wire):
		_wire.reset_size()
		_wire.position = Vector2(_px(10), size.y - _wire.size.y - _px(42))


## A despatch from the great world: it is laid on the table and wants to be read.
func _despatch(text: String) -> void:
	for c in _paper_.get_children():
		_paper_.remove_child(c)
		c.queue_free()
	var v := UiKit.vbox(_px(10))
	var d: Dictionary = m.stamp()
	v.add_child(_t("%d %s %d" % [d.day, MONTH[d.month - 1], d.year], 14, UiKit.C_DIM))
	var head := UiKit.title(text.get_slice("\n", 0), _px(26))
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.custom_minimum_size = Vector2(_px(470), 0)
	v.add_child(head)
	v.add_child(_rule())
	var body := _t(text.get_slice("\n", 1), 17, UiKit.C_TEXT, true)
	body.custom_minimum_size = Vector2(_px(470), 0)
	v.add_child(body)
	var b := _btn("read", "Carry on", true, true, 17)
	b.pressed.connect(func(): _paper_.visible = false)
	v.add_child(b)
	_paper_.add_child(v)
	_paper_.visible = true
	_paper_.move_to_front()
	_paper_.reset_size()
	_lay_despatch.call_deferred()


func _lay_despatch() -> void:
	if is_instance_valid(_paper_):
		_paper_.reset_size()
		_paper_.position = Vector2((_sheet.position.x - _paper_.size.x) * 0.5, (size.y - _paper_.size.y) * 0.36)


func _setup_sheet() -> void:
	_body.add_child(_head("Grand campaign", 30))
	var blurb := "Sixty days on the Eastern Front, played in turns. Plan all marches and attacks while paused, then execute each turn simultaneously (6h, 12h or 24h). Lead the battles yourself or leave them to the staff." if preview_turn_based else "Sixty days on the Eastern Front, by the hour. Both sides move at once and you can stop the clock whenever you like. Lead the battles yourself or leave them to the staff."
	_body.add_child(_t(blurb, 15, UiKit.C_DIM, true))
	_body.add_child(_gap(3))
	_body.add_child(_cap("OPERATION"))
	for k in 2:
		_body.add_child(_choice("s:%d" % k, ["Barbarossa, June 1941", "Bagration, June 1944"][k], preview_s == k))
	_body.add_child(_gap(3))
	_body.add_child(_cap("YOUR SIDE"))
	for k in 2:
		_body.add_child(_choice("f:%d" % k, COUNTRY[k], preview_side == k))
	_body.add_child(_gap(3))
	_body.add_child(_cap("YOUR COMMAND"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", _px(6))
	grid.add_theme_constant_override("v_separation", _px(5))
	for k in [0, 1, 2, 3, 4, -1]:
		grid.add_child(_btn("cmd:%d" % k, Command.TITLES[preview_s][preview_side][k] if k >= 0 else "The whole front", preview_cmd == k, true, 13))
	_body.add_child(grid)
	_body.add_child(_t("From north to south. The other armies fight on under high command." if preview_cmd >= 0 else "Every army on your side waits for your orders.", 13, UiKit.C_DIM, true))
	_body.add_child(_gap(3))
	_body.add_child(_cap("COMMAND MODE"))
	_body.add_child(_choice("mode:0", "Real-time (continuous)", not preview_turn_based))
	_body.add_child(_choice("mode:1", "Turn-based (plan & execute)", preview_turn_based))
	_body.add_child(_gap(3))
	_body.add_child(_rule())
	_body.add_child(_cap("ORDERS"))
	_body.add_child(_t(("Take %s, %s and %s within 60 days." if preview_side == preview_s else "Keep the enemy from holding %s, %s and %s together for 60 days.") % m.objectives.map(func(n): return m.NAMES[n]), 17, UiKit.C_TEXT, true))
	_body.add_child(_fill())
	if save_available:
		var saved_mode := "Turn-based" if _saved_turn_based else "Real-time"
		_body.add_child(_btn("resume", "Continue saved (%s)" % saved_mode, true))
	_body.add_child(_btn("start", "Replace the saved campaign?" if overwrite else "Start new campaign", not save_available or overwrite))
	_body.add_child(_btn("soldier", "Fight it as one soldier"))
	_body.add_child(_btn("back", "Back"))


func _end_sheet() -> void:
	_body.add_child(_head(m.result, 44))
	_body.add_child(_t("The operation is over after %d days." % (m.hour / 24), 17, UiKit.C_TEXT, true))
	_body.add_child(_rule())
	for t in [m.side, 1 - m.side]:
		var fell := 0
		var left := 0
		for u in m.units:
			if u.team == t:
				fell += u.fell
				left += int(u.men > 0)
		_body.add_child(_t(COUNTRY[t], 17, UiKit.C_BLUE if t == 0 else UiKit.C_RED))
		_body.add_child(_pair("Formations left", str(left)))
		_body.add_child(_pair("Men lost in battle", str(fell)))
		_body.add_child(_pair("Taken prisoner", str(m.taken[t])))
	_body.add_child(_fill())
	_body.add_child(_btn("back", "Back to the operations", true))


## Captures operational baseline at the start of a turn so end-of-turn summary is exact.
func _snapshot_turn_start() -> void:
	var our_fell := 0
	var foe_fell := 0
	for u in m.units:
		if int(u.team) == int(m.side):
			our_fell += int(u.fell)
		else:
			foe_fell += int(u.fell)
	var our_cities := 0
	for n in 64:
		if int(m.held(n)) == int(m.side):
			our_cities += 1
	_turn_snap = {
		"hour": int(m.hour),
		"turn": 1 + int(m.hour / maxi(1, turn_step)),
		"our_fell": our_fell,
		"foe_fell": foe_fell,
		"our_cities": our_cities,
		"news_n": m.news.size(),
	}


func _finish_turn_summary(halt_why: String) -> void:
	if _turn_snap.is_empty():
		return
	var dh: int = int(m.hour) - int(_turn_snap["hour"])
	var our_fell := 0
	var foe_fell := 0
	for u in m.units:
		if int(u.team) == int(m.side):
			our_fell += int(u.fell)
		else:
			foe_fell += int(u.fell)
	var d_our := maxi(0, our_fell - int(_turn_snap["our_fell"]))
	var d_foe := maxi(0, foe_fell - int(_turn_snap["foe_fell"]))
	var our_cities := 0
	for n in 64:
		if int(m.held(n)) == int(m.side):
			our_cities += 1
	var d_city := our_cities - int(_turn_snap["our_cities"])
	var active_fights := 0
	for f in m.fights:
		if int(m.units[f.d].team) == int(m.side) or int(m.units[f.a[0]].team) == int(m.side):
			active_fights += 1
	var stop_tag := ""
	if halt_why != "":
		var why_map := {"fight": "BATTLE", "contact": "CONTACT", "event": "DESPATCH", "city": "CITY", "arrived": "ARRIVAL", "halted": "HALTED"}
		stop_tag = " - STOPPED (%s)" % str(why_map.get(halt_why, halt_why.to_upper()))
	var city_txt := ""
	if d_city > 0:
		city_txt = "  |  +%d %s taken" % [d_city, "city" if d_city == 1 else "cities"]
	elif d_city < 0:
		city_txt = "  |  %d %s lost" % [-d_city, "city" if d_city == -1 else "cities"]
	_last_turn_summary = "TURN %d (+%dh%s): %d active %s  |  Losses %d ours / %d enemy%s." % [
		int(_turn_snap["turn"]), dh, stop_tag, active_fights, "battle" if active_fights == 1 else "battles", d_our, d_foe, city_txt
	]
	m.note = _last_turn_summary
	_turn_snap = {}


## Nobody is chosen: the army, its plan, and what high command says.
func _front_sheet() -> void:
	if sel < 0:
		return
	var a: Dictionary = m.armies[sel]
	if m.cmd < 0:
		var chips := GridContainer.new()
		chips.columns = 3
		for k in range(m.side * Command.COUNT, m.side * Command.COUNT + Command.COUNT):
			chips.add_child(_btn("army:%d" % k, m.armies[k].name, k == sel, true, 11))
		_body.add_child(chips)
	_body.add_child(_head(a.name, 27))
	_body.add_child(_lv(func():
		var men := 0
		var tanks := 0
		var n := 0
		for i in Command.who(m, sel):
			men += m.units[i].men
			tanks += m.units[i].tanks
			n += 1
		return "%d divisions, %d men, %d tanks" % [n, men, tanks], 15, UiKit.C_DIM))
	_body.add_child(_lv(func(): return _standing(a), 15, UiKit.C_TEXT, true))
	if m.cmd >= 0:
		_body.add_child(_cap("HIGH COMMAND"))
		_body.add_child(_lv(func(): return "No orders at the moment." if m.task.is_empty() else "%s %s. %s left." % ["Take" if m.task.kind == "take" else "Hold", m.NAMES[m.task.city], _span(m.task.due - m.hour)], 16, CampaignKit.AMBER, true))
		_body.add_child(_dial("Confidence", func(): return m.trust))
	_body.add_child(_cap("THE PLAN"))
	_body.add_child(_row([_btn("draw:line", "L  Front", mode == "line", true, 13), _btn("draw:arrow", "O  Offensive", mode == "arrow", a.plan != "back", 13), _btn("draw:back", "B  Fallback", mode == "back", a.plan != "back", 13)], 5))
	if not a.arrows.is_empty():
		_body.add_child(_dial("Preparation", func(): return a.prep))
	if a.back.size() > 1 and a.plan != "back":
		_body.add_child(_dial("Trenches", func(): return a.works * 100.0 / 70.0))
	var row: Array = []
	for k in 3:
		var b := _btn("bold:%d" % k, Command.MANNER[k], a.bold == k, true, 12)
		b.tooltip_text = ["Attacks only with clear superiority", "Attacks when the odds are even or better", "Attacks even against the odds. Costs men"][k]
		row.append(b)
	_body.add_child(_row(row, 5))
	var go := _btn("launch", "G  Break off the offensive" if a.plan == "attack" else "G  Launch the offensive", a.plan != "attack", not a.arrows.is_empty(), 17)
	_body.add_child(go)
	_body.add_child(_row([_btn("fallback", "Fall back", false, a.back.size() > 1 and a.plan != "back", 13), _btn("wipe", "Wipe the plan", false, not a.arrows.is_empty() or a.back.size() > 1, 13)], 5))
	if Command.who(m, sel).any(func(i): return m.units[i].hand):
		_body.add_child(_btn("rejoin", "All back to the plan", false, true, 13))
	if m.cmd >= 0:
		_body.add_child(_cap("ASK HIGH COMMAND FOR"))
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", _px(5))
		grid.add_theme_constant_override("v_separation", _px(5))
		for e in ASKED:
			var no: String = Command.refusal(m, e[0])
			var b := _btn("ask:" + e[0], "%s  -%d" % [e[1], Command.ASKS[e[0]][0]], false, no == "", 12)
			b.tooltip_text = no if no != "" else {"reserves": "A fresh division arrives by train in two days", "stores": "Goods, and full depots behind your front", "air": "Bombers over your battles for two days", "help": "The armies beside yours attack in the same direction"}[e[0]] + ". Costs %d confidence." % Command.ASKS[e[0]][0]
			grid.add_child(b)
		_body.add_child(grid)
	var list: Array = []
	for k in m.fights.size():
		var f = m.fights[k]
		if m.units[f.d].army == sel or f.a.any(func(i): return m.units[i].army == sel):
			list.append([k, f])
	_body.add_child(_cap("BATTLES"))
	if list.is_empty():
		_body.add_child(_t("No fighting at the moment.", 14, UiKit.C_DIM))
	for e in list.slice(0, 3):
		var f = e[1]
		var b := _btn("fight:%d" % e[0], _fight_line(f), false, true, 13)
		_live.append([b, func(): return _fight_line(f).to_upper()])
		_body.add_child(b)
	if list.size() > 3:
		_body.add_child(_t("and %d more on the map" % (list.size() - 3), 13, UiKit.C_DIM))
	for f in m.forming:
		if f.team == m.side and (m.cmd < 0 or f.get("army", -1) == sel):
			_body.add_child(_lv(func(): return "%s in %s: %s" % [m.NEW[f.kind].name, m.NAMES[f.city], _span(f.due - m.hour)], 13, UiKit.C_DIM, true))
	if m.hour < m.halted[m.side]:
		_body.add_child(_t("No trains: the track is broken.", 14, UiKit.C_BAD))
	_body.add_child(_fill())
	_body.add_child(_cap("STOP THE CLOCK FOR"))
	var stop_grid := GridContainer.new()
	stop_grid.columns = 4
	for k in STOPS.size():
		stop_grid.add_child(_btn("stop:%d" % k, STOPS[k][1], stops[STOPS[k][0]], true, 10))
	stop_grid.add_child(_btn("scout", "Air recon", mode == "scout", m.flying(m.side), 10))
	_body.add_child(stop_grid)


## What an army is doing, in a sentence.
func _standing(a: Dictionary) -> String:
	match a.plan:
		"attack":
			var far := 0.0
			var got := 0.0
			for r in a.arrows:
				far += Command.length(r.line)
				got += r.got
			return "On the offensive: %d of %d km." % [roundi(got * m.KM / a.arrows.size()), roundi(far * m.KM / a.arrows.size())]
		"back":
			return "Falling back to its new line."
	if not a.arrows.is_empty():
		return "Preparing to attack." if a.prep < 99.0 else "Ready to attack."
	return "Holding %d km of %s." % [roundi(Command.length(a.line) * m.KM), "a prepared line" if a.fixed else "the front"]


func _fight_line(f) -> String:
	var ours: bool = m.units[f.a[0]].team == m.side
	var lean: float = f.tilt if ours else -f.tilt
	return "%s: %s" % [m.place(m.units[f.d].p), "going well" if lean > 25.0 else ("going badly" if lean < -25.0 else "undecided")]


func _poses() -> void:
	var now := -1
	for i in chosen:
		now = m.units[i].pose if now == -1 or now == m.units[i].pose else -2
	_body.add_child(_cap("ORDERS"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", _px(6))
	grid.add_theme_constant_override("v_separation", _px(5))
	for k in 4:
		var b := _btn("pose:%d" % k, ["Z ", "X ", "C ", "V "][k] + " " + m.POSES[k], now == k, true, 13)
		b.tooltip_text = HOW[k]
		grid.add_child(b)
	_body.add_child(grid)
	if now >= 0:
		_body.add_child(_t(HOW[now], 13, UiKit.C_DIM, true))


func _unit_sheet() -> void:
	var i: int = chosen[0]
	var u = m.units[i]
	_body.add_child(_head(m.title(i), 25))
	_body.add_child(_t("Col. %s" % u.cmd, 15, UiKit.C_DIM))
	_body.add_child(_lv(func(): return "%d men, %s" % [u.men, m.grade(i).to_lower()], 18))
	if u.tanks > 0:
		_body.add_child(_lv(func(): return ", ".join(u.kinds.keys().filter(func(k): return u.kinds[k] > 0).map(func(k): return "%d %s" % [u.kinds[k], m.TANK_NAME[k]])), 14, UiKit.C_TEXT, true))
	elif u.gear != "rifle":
		_body.add_child(_t({"guns": "Many machine guns and mortars", "atr": "Many anti-tank rifles"}[u.gear], 14))
	_body.add_child(_lv(func(): return "%d battles won, %d lost, %d men lost" % [u.won, u.lost, u.fell], 13, UiKit.C_DIM))
	for g in [["Morale", "morale"], ["Ammunition", "ammo"], ["Fuel", "fuel"], ["Food", "food"], ["Dug in", "dig"]]:
		_body.add_child(_dial(g[0], func(): return u[g[1]]))
	_body.add_child(_lv(func(): return _state(i), 15, UiKit.C_TEXT, true))
	var fed: bool = m.supplied(u, m.network(m.side))
	_body.add_child(_lv(func(): return _supply(u), 14, UiKit.C_GOOD if fed else UiKit.C_BAD, true))
	_body.add_child(_rule())
	if m.engaged(i):
		_body.add_child(_btn("fight:%d" % m.fights.find(m.fight_of(i)), "Look at the battle", true, true, 16))
	if u.hand:
		_body.add_child(_row([_btn("rejoin", "Back to the army's plan", true, true, 13)] + ([_btn("breakout", "Break out", true, not m.engaged(i), 13)] if u.cut > 0 else [])))
	else:
		_body.add_child(_lv(func(): return "%s, %s." % [m.armies[u.army].name, "in the spearhead" if u.spear >= 0 else "holding the line"], 13, CampaignKit.AMBER))
		if u.cut > 0:
			_body.add_child(_btn("breakout", "Break out", true, not m.engaged(i), 14))
	if u.rout > m.hour:
		_body.add_child(_t("It is falling back and cannot be reached yet.", 15, UiKit.C_BAD, true))
	else:
		_poses()
	_body.add_child(_fill())
	var here: int = m.city(u.p, 60.0)
	if here >= 0 and m.held(here) == m.side:
		_body.add_child(_btn("city", "The city: " + m.NAMES[here], false, true, 14))
	if m.depot(i) >= 0:
		var more: bool = u.men < u.full or u.tanks < u.full_tanks
		var b := _btn("reinforce", "Take in a draft", false, more and not m.engaged(i), 14)
		b.tooltip_text = "Up to 900 men and 8 tanks. Costs 3 steel, 1 oil, 1 food, 3 men, 2 industry. New men lower its experience."
		_body.add_child(b)
	# Grand Campaign 2.0: Persistent Company Veterans + Between-Battle Refit & Wave 1-4 Attachments!
	var vets: Array = u.get("company_veterans", [])
	var atts: Array = u.get("attachments", [])
	if not vets.is_empty() or not atts.is_empty() or m.depot(i) >= 0:
		_body.add_child(_rule())
		_body.add_child(_cap("COMPANY ROSTER & REFIT"))
		for v in vets.slice(0, 3):
			if v is Dictionary:
				var stars := "★".repeat(maxi(1, int(v.get("vet", 1))))
				_body.add_child(_t("%s %s · %d kills (%d battles)" % [stars, str(v.get("name", "Veteran")), int(v.get("kills", 0)), int(v.get("battles", 1))], 12, UiKit.C_TEXT))
		if not atts.is_empty():
			_body.add_child(_t("Attached: " + ", ".join(atts.map(func(a): return str(a).to_upper())), 12, UiKit.C_GOOD, true))
		var at_depot: bool = m.depot(i) >= 0 and not m.engaged(i)
		_body.add_child(_row([
			_btn("repair_co", "Refit & Repair", false, at_depot, 11),
			_btn("promote_co", "Promote Veterans", false, not m.engaged(i), 11),
		]))
		if atts.size() < 3:
			var opts: Array = m.support_for(u.team)
			if opts.size() >= 4:
				_body.add_child(_row([_btn("attach_co:0", str(opts[0]["label"]), false, at_depot, 11), _btn("attach_co:1", str(opts[1]["label"]), false, at_depot, 11)]))
				_body.add_child(_row([_btn("attach_co:2", str(opts[2]["label"]), false, at_depot, 11), _btn("attach_co:3", str(opts[3]["label"]), false, at_depot, 11)]))
	_body.add_child(_row([_btn("split", "Detach half", false, not m.engaged(i) and u.men >= 600 and u.rank < 3, 13), _btn("merge", "Combine", mode == "merge", not m.engaged(i), 13)]))
	_body.add_child(_row([_btn("halt", "H  Halt", false, true, 13), _btn("next", "Next idle", false, not idle_units().is_empty(), 13)]))


func _state(i: int) -> String:
	var u = m.units[i]
	if m.engaged(i):
		return "In battle " + m.where(u.p) + "."
	if not u.route.is_empty():
		var how: Dictionary = m.means(i, u.route)
		var by: Array = [["by rail", how.rail], ["by road", how.road], ["on tracks and across country", how.land]].filter(func(e): return e[1] > 5.0).map(func(e): return "%d km %s" % [roundi(e[1]), e[0]])
		var now := "" if u.get("train", 0) == 0 else (" Loading onto the trains." if u.train <= m.BOARDING else " On the train.")
		return "%s %s. Arrives in about %s: %s.%s" % ["Marches against" if u.aim >= 0 else "On the march to", m.title(u.aim) if u.aim >= 0 else m.place(u.route[-1]), _span(m.eta(i, u.route)), ", ".join(by), now]
	if u.wait > m.hour:
		return "Regrouping after the attack: %d hours." % (u.wait - m.hour)
	return "Standing " + m.where(u.p) + ". " + m.lie(u.p) + "."


func _supply(u) -> String:
	if not m.supplied(u, m.network(m.side)):
		return "CUT OFF: no road home, supplies are running out."
	var from: Array = m.depot_of(u)
	if from.is_empty():
		return "No depot within reach: only what the carts can find. Build one nearer to it."
	return "Fed from %s, %d km away%s." % [m.NAMES[from[0]], roundi(from[1] * m.KM), "" if m.base(from[0], m.side) else " (%d%% full)" % roundi(m.store[from[0]] / m.FULL * 100.0)]


func _group_sheet() -> void:
	_body.add_child(_head("%d formations" % chosen.size(), 25))
	_body.add_child(_lv(func():
		var men := 0
		var tanks := 0
		for i in chosen:
			men += m.units[i].men
			tanks += m.units[i].tanks
		return "%d men, %d tanks" % [men, tanks], 18))
	for i in chosen.slice(0, 9):
		_body.add_child(_lv(func():
			var u = m.units[i]
			return "%s  %s" % [m.title(i), "in battle" if m.engaged(i) else ("falling back" if u.rout > m.hour else ("marching, " + _span(m.eta(i, u.route)) if not u.route.is_empty() else "ready"))], 14))
	if chosen.size() > 9:
		_body.add_child(_t("and %d more" % (chosen.size() - 9), 14, UiKit.C_DIM))
	_body.add_child(_rule())
	if chosen.any(func(i): return m.units[i].hand):
		_body.add_child(_btn("rejoin", "Back to the army's plan", true, true, 14))
	_poses()
	_body.add_child(_t("They keep their places in the group on the march. Sent against one enemy, they all attack him: from two sides is best.", 14, UiKit.C_DIM, true))
	_body.add_child(_fill())
	_body.add_child(_btn("halt", "H  Halt", false, true, 14))


func _city_sheet() -> void:
	_body.add_child(_head(m.NAMES[focus_city], 24))
	_body.add_child(_row([_btn("tab:0", "Build", tab == 0, true, 14), _btn("tab:1", "Raise a division", tab == 1, true, 14)]))
	if tab == 0:
		for j in 9:
			if j in m.sites[focus_city]:
				_body.add_child(_t("%s, built" % m.PROJECTS[j], 14, UiKit.C_GOOD))
				continue
			_offer("build:%d" % j, m.PROJECTS[j], WHAT_FOR[j], m.COST[j], true)
	else:
		_body.add_child(_t("Rifle divisions need a recruitment office here, armoured ones a factory, and the city a road home.", 13, UiKit.C_DIM, true))
		for j in m.NEW.size():
			var d = m.NEW[j]
			var what := "%d men, %d days." % [d.men, d.days]
			if d.has("park"):
				var park: Dictionary = d.park[m.scenario][m.side]
				what += " " + ", ".join(park.keys().map(func(k): return "%d %s" % [park[k], m.TANK_NAME[k]]))
			elif d.gear != "rifle":
				what += " " + {"guns": "Twice the machine guns, and mortars", "atr": "Anti-tank rifles in every company"}[d.gear]
			_offer("raise:%d" % j, d.name, what, d.cost, m.can_raise(focus_city, j))
		for f in m.forming:
			if f.team == m.side:
				_body.add_child(_lv(func(): return "%s in %s: %s" % [m.NEW[f.kind].name, m.NAMES[f.city], _span(f.due - m.hour)], 13, UiKit.C_GOOD, true))
	_body.add_child(_fill())
	_body.add_child(_btn("back", "Back to the front", true))


func _offer(id: String, what: String, why: String, cost: Array, may: bool) -> void:
	var price: Array = []
	var enough := true
	for k in 5:
		if cost[k] > 0:
			price.append("%d %s" % [cost[k], STORES[k].to_lower()])
		enough = enough and m.stock[m.side][k] >= cost[k]
	var v := UiKit.vbox(0)
	v.add_child(_btn(id, what, false, enough and may, 13))
	v.add_child(_t(why, 12, UiKit.C_TEXT, true))
	v.add_child(_t(", ".join(price), 11, UiKit.C_DIM if enough else UiKit.C_BAD, true))
	_body.add_child(v)


func _battle_sheet() -> void:
	var f = fight
	var we: bool = m.units[f.a[0]].team == m.side
	var spot: String = m.place(m.units[f.d].p)
	_body.add_child(_cap("WE ATTACK" if we else "WE ARE ATTACKED"))
	_body.add_child(_head(spot.left(1).to_upper() + spot.substr(1), 27))
	_body.add_child(_t(m.lie(m.units[f.d].p) + ". The battle is fought in country like that.", 14, UiKit.C_DIM, true))
	var lean := func():
		var x: float = f.tilt if we else -f.tilt
		return 50.0 + clampf(x, -100.0, 100.0) * 0.5
	_body.add_child(_dial("Our favour", lean))
	_body.add_child(_lv(func(): return "Fighting for %d hours. We have lost %d men, the enemy %d." % [m.hour - f.since, f.dead[m.side], f.dead[1 - m.side]], 14, UiKit.C_TEXT, true))
	_body.add_child(_rule())
	var sums: Array = []
	for j in 2:
		var who: Array = f.a if j == 0 else [f.d]
		var against: Array = [f.d] if j == 0 else f.a
		var ours: bool = (j == 0) == we
		_body.add_child(_cap("OUR SIDE" if ours else "THE ENEMY"))
		for k in who:
			_body.add_child(_t("%s, %s" % [m.title(k), m.grade(k).to_lower()], 16, UiKit.C_BLUE if m.units[k].team == 0 else UiKit.C_RED))
		var list: Array = m.factors(who, against, j == 1)
		for e in list:
			if absf(e[1]) >= 0.5:
				_body.add_child(_pair(e[0], "%+d" % roundi(e[1]) if e[0] != "Men and tanks" else str(roundi(e[1])), UiKit.C_BAD if e[1] < 0.0 else UiKit.C_TEXT, 13))
		sums.append(roundi(m.total(list)))
		_body.add_child(_pair("Strength", str(sums[-1]), UiKit.C_TEXT, 17))
		_body.add_child(_gap(3))
	_body.add_child(_fill())
	var ready: bool = m.can_lead(f)
	_body.add_child(_btn("lead", "Lead the battle", true, ready, 20))
	_body.add_child(_btn("watch", "Watch the battle", false, ready, 15))
	_body.add_child(_t("You fight with what this formation really has. A battle won there swings this fight hard; the dead and the wrecks count." if ready else "The next battle can be led in %d hours." % (6 - (m.hour - f.led)), 13, UiKit.C_DIM, true))
	_body.add_child(_row([_btn("breakoff", "Break off", false, true, 14), _btn("back", "Let it go on", false, true, 14)]))
