class_name SkirmishPage
extends VBoxContainer
## The page where a skirmish is set up: who sits in which place, how good he is, and what is fought for.
## form["versus"] keeps it all: {"seats": [[{"level", "style"}...], [...]], "cp", "income", "vp"}.
## The first place of the player's side is his own.

signal start(battle: Dictionary)
signal change_map
signal back

const CP := [150, 300, 600, 1000]
const INCOME := [0.6, 1.0, 1.6, 2.5]
const VP := [250, 500, 1000]

var form: Dictionary
var _set: Dictionary
var _lists := [null, null]
var _heads := [null, null]
var _sizes: Control
var _levels: Control


static func open(f: Dictionary) -> SkirmishPage:
	var p := SkirmishPage.new()
	p.form = f
	if not f.has("versus"):
		f["versus"] = {}
	p._set = f["versus"]
	if not p._set.has("seats"):
		p._set["seats"] = [[_ai()], [_ai()]]
	return p


static func _ai(level := 1, style := 0) -> Dictionary:
	return {"level": level, "style": style}


func _ready() -> void:
	add_theme_constant_override("separation", 8)
	add_child(UiKit.label("SKIRMISH", 18, UiKit.C_TEXT, false))
	var map_row := HBoxContainer.new()
	map_row.add_theme_constant_override("separation", 12)
	var map: Dictionary = MapCatalog.get_summary(str(form.get("map", "eastern_sector_1941")), form)
	var map_name := UiKit.label("%s  ·  %s" % [str(map["display_name"]), str(map["size_label"])], 15, UiKit.C_TEXT, false)
	map_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_row.add_child(map_name)
	var change := UiKit.button("CHANGE MAP", 12, 128.0)
	change.alignment = HORIZONTAL_ALIGNMENT_CENTER
	change.pressed.connect(func(): change_map.emit())
	map_row.add_child(change)
	add_child(map_row)

	_sizes = UiKit.choice_row(["1 v 1", "2 v 2", "3 v 3"], _even(), func(i): _fill(i + 1), 96.0)
	add_child(UiKit.field("Players", _sizes))
	_levels = UiKit.choice_row(Skirmish.LEVELS, _same_level(), func(i): _all_levels(i), 96.0)
	add_child(UiKit.field("All computers", _levels))
	add_child(UiKit.field("Side", UiKit.choice_row(["Wehrmacht", "Red Army"], _side(), func(i):
		form["side"] = i
		_draw_seats(), 140.0)))

	var both := HBoxContainer.new()
	both.add_theme_constant_override("separation", 14)
	add_child(both)
	for team in 2:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.custom_minimum_size = Vector2(310, 176)
		col.add_theme_constant_override("separation", 5)
		both.add_child(col)
		_heads[team] = UiKit.label("", 12, UiKit.C_ACCENT, true)
		col.add_child(_heads[team])
		_lists[team] = VBoxContainer.new()
		_lists[team].add_theme_constant_override("separation", 5)
		col.add_child(_lists[team])
	_draw_seats()

	add_child(UiKit.field("Starting points", _pick("cp", CP, ["150", "300", "600", "1000"], 1)))
	add_child(UiKit.field("Income", _pick("income", INCOME, ["Low", "Normal", "High", "Very high"], 1)))
	add_child(UiKit.field("Victory points", _pick("vp", VP, ["Short", "Normal", "Long"], 1)))
	add_child(UiKit.field("Weather", UiKit.choice_row(["Random", "Golden Hour", "Misty", "Rain", "Night"], int(form.get("weather", 1)),
		func(i): form["weather"] = i)))
	add_child(UiKit.field("Year", UiKit.choice_row(Era.NAMES, Era.index(float(form.get("year", Era.YEARS[0]))), func(i): form["year"] = Era.YEARS[i])))
	add_child(UiKit.field("Tanks", UiKit.choice_row(["Yes", "No"], 0 if bool(form.get("tanks", true)) else 1, func(i): form["tanks"] = i == 0, 96.0)))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	add_child(row)
	var go := UiKit.accent_button("START", 16, 220.0)
	go.pressed.connect(func(): _start(false))
	row.add_child(go)
	var watch := UiKit.button("WATCH THE COMPUTERS", 13, 220.0)
	watch.alignment = HORIZONTAL_ALIGNMENT_CENTER
	watch.pressed.connect(func(): _start(true))
	row.add_child(watch)
	var home := UiKit.button("BACK", 14, 120.0)
	home.alignment = HORIZONTAL_ALIGNMENT_CENTER
	home.pressed.connect(func(): back.emit())
	row.add_child(home)
	go.grab_focus()


func _start(watching: bool) -> void:
	form["mode"] = "versus"
	form["spectator"] = watching
	start.emit(form)


func _side() -> int:
	return int(form.get("side", 0))


func _pick(key: String, values: Array, names: Array, usual: int) -> Control:
	var at := values.find(_set.get(key, values[usual]))
	if at < 0:
		at = usual
	_set[key] = values[at]
	return UiKit.choice_row(names, at, func(i): _set[key] = values[i], 96.0)


## How many a side when both have the same, else -1.
func _even() -> int:
	return _set["seats"][0].size() - 1 if _set["seats"][0].size() == _set["seats"][1].size() else -1


func _computers() -> Array:
	var out: Array = []
	for team in 2:
		out += (_set["seats"][team] as Array).slice(1 if team == _side() else 0)
	return out


func _same_level() -> int:
	var all := _computers().map(func(d): return int(d["level"]))
	return all[0] if not all.is_empty() and all.count(all[0]) == all.size() else -1


func _fill(n: int) -> void:
	for team in 2:
		var list: Array = _set["seats"][team]
		while list.size() > n:
			list.pop_back()
		while list.size() < n:
			list.append(_ai(_same_level() if _same_level() >= 0 else 1, list.size()))
	_draw_seats()


func _all_levels(level: int) -> void:
	for team in 2:
		for d in _set["seats"][team]:
			d["level"] = level
	_draw_seats()


func _small(text: String, width: float, what: Callable) -> Button:
	var b := UiKit.button(text, 12, width)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.pressed.connect(what)
	return b


## The rows above tell what holds for all of them, or nothing.
func _show(row: Control, at: int) -> void:
	for i in row.get_child_count():
		(row.get_child(i) as Button).set_pressed_no_signal(i == at)


func _draw_seats() -> void:
	_show(_sizes, _even())
	_show(_levels, _same_level())
	for team in 2:
		_heads[team].text = L.t("WEHRMACHT" if team == 0 else "RED ARMY") + ("  ·  " + L.t("YOUR SIDE") if team == _side() else "")
		for c in _lists[team].get_children():
			c.queue_free()
		var list: Array = _set["seats"][team]
		for c in list.size():
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 5)
			row.custom_minimum_size.y = 32
			_lists[team].add_child(row)
			var you: bool = team == _side() and c == 0
			var who := UiKit.label("YOU" if you else Skirmish.NAMES[team][c], 13, UiKit.C_TEXT, false)
			who.custom_minimum_size.x = 104
			who.clip_text = true
			who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(who)
			if you:
				continue
			var d: Dictionary = list[c]
			# A click goes on to the next one.
			var level := _small(Skirmish.LEVELS[int(d["level"])], 74, func():
				d["level"] = (int(d["level"]) + 1) % Skirmish.LEVELS.size()
				_draw_seats())
			level.tooltip_text = L.t(Skirmish.LEVEL_SAYS[int(d["level"])])
			row.add_child(level)
			row.add_child(_small(Skirmish.STYLES[int(d["style"])], 78, func():
				d["style"] = (int(d["style"]) + 1) % Skirmish.STYLES.size()
				_draw_seats()))
			var x := _small("X", 28, func():
				list.remove_at(c)
				_draw_seats())
			x.disabled = list.size() < 2
			row.add_child(x)
		if list.size() < 3:
			_lists[team].add_child(_small("+ ADD COMPUTER", 160, func():
				list.append(_ai(1, list.size()))
				_draw_seats()))
