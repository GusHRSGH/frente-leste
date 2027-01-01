class_name SkirmishPage
extends VBoxContainer
## Two steps of SetupPage for a skirmish: 0 who sits in which place and how good he is, 1 what is fought for.
## form["versus"] keeps it all: {"seats": [[{"level", "style"}...], [...]], "cp", "income", "vp"}.
## The first place of the player's side is his own.

signal changed

const CP := [150, 300, 600, 1000]
const INCOME := [0.6, 1.0, 1.6, 2.5]
const VP := [250, 500, 1000]
const FACES := [
	["res://assets/ui/unit_portraits/de_observer.jpg", "res://assets/ui/unit_portraits/de_patrol.png", "res://assets/ui/unit_portraits/de_assault.png"],
	["res://assets/ui/unit_portraits/su_observer.jpg", "res://assets/ui/unit_portraits/su_patrol.png", "res://assets/ui/unit_portraits/su_assault.png"],
]

var form: Dictionary
var part := 0
var _set: Dictionary
var _lists := [null, null]
var _heads := [null, null]
var _sizes: Control
var _levels: Control


static func open(f: Dictionary, which: int) -> SkirmishPage:
	var p := SkirmishPage.new()
	p.part = which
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
	add_theme_constant_override("separation", 16)
	if part == 1:
		_stakes()
		return
	_sizes = UiKit.choice_row(["1 v 1", "2 v 2", "3 v 3"], _even(), func(i): _fill(i + 1), 130.0)
	add_child(UiKit.field("Players", _sizes))
	_levels = UiKit.choice_row(Skirmish.LEVELS, _same_level(), func(i): _all_levels(i), 130.0)
	add_child(UiKit.field("All computers", _levels))
	add_child(UiKit.field("Side", UiKit.choice_row(["Wehrmacht", "Red Army"], _side(), func(i):
		form["side"] = i
		_draw_seats(), 170.0)))

	var both := HBoxContainer.new()
	both.add_theme_constant_override("separation", 18)
	both.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(both)
	for team in 2:
		var well := PanelContainer.new()
		well.add_theme_stylebox_override("panel", CampaignKit.plate("well", 20.0, 7.0))
		well.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		both.add_child(well)
		var col := UiKit.vbox(12)
		well.add_child(col)
		_heads[team] = UiKit.label("", 22, CampaignKit.AMBER)
		col.add_child(_heads[team])
		_lists[team] = VBoxContainer.new()
		_lists[team].add_theme_constant_override("separation", 10)
		col.add_child(_lists[team])
	_draw_seats()


## What is fought for: each with a line that says what it does.
func _stakes() -> void:
	for it in [
		["Starting points", "What every commander may spend at once.", _pick("cp", CP, ["150", "300", "600", "1000"], 1)],
		["Income", "How fast new points come in from the flags.", _pick("income", INCOME, ["Low", "Normal", "High", "Very high"], 1)],
		["Victory points", "How long the battle lasts.", _pick("vp", VP, ["Short", "Normal", "Long"], 1)],
		["Tanks", "Without them it is a matter for infantry and guns.", UiKit.choice_row(["Yes", "No"], 0 if bool(form.get("tanks", true)) else 1, func(i):
			form["tanks"] = i == 0
			changed.emit(), 130.0)],
	]:
		var well := PanelContainer.new()
		well.add_theme_stylebox_override("panel", CampaignKit.plate("well", 20.0, 7.0))
		well.size_flags_vertical = Control.SIZE_EXPAND_FILL
		add_child(well)
		var h := HBoxContainer.new()
		well.add_child(h)
		var words := UiKit.vbox(2)
		words.alignment = BoxContainer.ALIGNMENT_CENTER
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.add_child(UiKit.label(it[0], 24, CampaignKit.TEXT))
		words.add_child(UiKit.label(it[1], 17, CampaignKit.DIM))
		h.add_child(words)
		it[2].size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(it[2])


func _side() -> int:
	return int(form.get("side", 0))


func _pick(key: String, values: Array, names: Array, usual: int) -> Control:
	var at := values.find(_set.get(key, values[usual]))
	if at < 0:
		at = usual
	_set[key] = values[at]
	return UiKit.choice_row(names, at, func(i): _set[key] = values[i], 130.0)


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
	var b := UiKit.button(text, 16, width)
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(what)
	return b


## The rows above tell what holds for all of them, or nothing.
func _show(row: Control, at: int) -> void:
	for i in row.get_child_count():
		(row.get_child(i) as Button).set_pressed_no_signal(i == at)


func _draw_seats() -> void:
	_show(_sizes, _even())
	_show(_levels, _same_level())
	changed.emit()
	for team in 2:
		_heads[team].text = L.t("WEHRMACHT" if team == 0 else "RED ARMY") + ("  ·  " + L.t("YOUR SIDE") if team == _side() else "")
		for c in _lists[team].get_children():
			c.queue_free()
		var list: Array = _set["seats"][team]
		for c in list.size():
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			row.custom_minimum_size.y = 92
			_lists[team].add_child(row)
			var face := TextureRect.new()
			face.texture = load(FACES[team][c])
			face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			face.custom_minimum_size = Vector2(92, 92)
			row.add_child(face)
			var you: bool = team == _side() and c == 0
			var who := UiKit.label("YOU" if you else Skirmish.NAMES[team][c], 20, UiKit.C_TEXT, false)
			who.custom_minimum_size.x = 120
			who.clip_text = true
			who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(who)
			if you:
				continue
			var d: Dictionary = list[c]
			# A click goes on to the next one.
			var level := _small(Skirmish.LEVELS[int(d["level"])], 104, func():
				d["level"] = (int(d["level"]) + 1) % Skirmish.LEVELS.size()
				_draw_seats())
			level.tooltip_text = L.t(Skirmish.LEVEL_SAYS[int(d["level"])])
			row.add_child(level)
			row.add_child(_small(Skirmish.STYLES[int(d["style"])], 112, func():
				d["style"] = (int(d["style"]) + 1) % Skirmish.STYLES.size()
				_draw_seats()))
			var x := _small("X", 40, func():
				list.remove_at(c)
				_draw_seats())
			x.disabled = list.size() < 2
			row.add_child(x)
		if list.size() < 3:
			_lists[team].add_child(_small("+ ADD COMPUTER", 220, func():
				list.append(_ai(1, list.size()))
				_draw_seats()))
