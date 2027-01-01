class_name SetupPage
extends Control
## A battle is set up one step at a time on a steel panel: the ground, the rules, the men. What is chosen
## so far stands on a plate of its own under the men who were clicked, and the last step starts the battle.
## kind: "new" the player's own battle, "skirmish" commanders a side, "watch" the computer on both
## sides, "sandbox" two armies laid out by hand. form is what the battle reads (Settings.battle).

signal deploy(battle: Dictionary)
signal leave
signal generator

const TITLES := {"new": "CUSTOM BATTLE", "skirmish": "SKIRMISH", "watch": "WATCH A BATTLE", "sandbox": "SANDBOX"}
const STEPS := {
	"new": ["BATTLEFIELD", "RULES", "FORCES"],
	"skirmish": ["BATTLEFIELD", "COMMANDERS", "STAKES"],
	"watch": ["BATTLEFIELD", "RULES"],
	"sandbox": ["BATTLEFIELD", "ARMIES"],
}
const SKIES := ["Random", "Golden hour", "Misty", "Rain", "Night"]
const SIDES := ["Wehrmacht", "Red Army"]
const PICTURE := "res://assets/ui/maps/%s_%d.jpg"
const DWELL := 6.0  # seconds a view of the field stays

var kind := "new"
var form: Dictionary
var step := 0

var _body: Control
var _tabs: HBoxContainer
var _foot: HBoxContainer
var _said: VBoxContainer
var _go: Button
var _views: Array = []  # the picture that stands and the one that comes
var _view := 0
var _seen := 0.0
var _generated: MapPreview2D
var _name: Label
var _about: Label
var _cards := {}
var _brief: Label
var _modes := {}
var _rules: VBoxContainer
var _armies: SandboxSetupPage
var _picker: ArmyPicker


static func open(what: String, f: Dictionary, at := 0) -> SetupPage:
	var p := SetupPage.new()
	p.kind = what
	p.form = f
	p.step = at
	if what != "skirmish" and f.get("mode") == "versus":
		f["mode"] = "capture"
	return p


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var plate := PanelContainer.new()
	plate.add_theme_stylebox_override("panel", CampaignKit.plate("panel", 26.0))
	plate.anchor_left = 0.272
	plate.anchor_right = 0.986
	plate.anchor_top = 0.026
	plate.anchor_bottom = 0.974
	add_child(plate)
	var v := UiKit.vbox(14)
	plate.add_child(v)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 8)
	v.add_child(_tabs)
	_body = Control.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.clip_contents = true
	v.add_child(_body)
	_foot = HBoxContainer.new()
	_foot.add_theme_constant_override("separation", 12)
	v.add_child(_foot)

	var side := PanelContainer.new()
	side.add_theme_stylebox_override("panel", CampaignKit.plate("panel", 20.0))
	side.anchor_left = 0.014
	side.anchor_right = 0.262
	side.anchor_top = 0.974
	side.anchor_bottom = 0.974
	side.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(side)
	_said = UiKit.vbox(7)
	side.add_child(_said)
	_show_step(0)


# ---------------------------------------------------------------- going from step to step

## One step back; false when there is none.
func back() -> bool:
	if step == 0:
		return false
	_to(step - 1)
	return true


func _to(n: int) -> void:
	var way := signi(n - step)
	step = n
	_show_step(way)


func _steps() -> Array:
	var s: Array = STEPS[kind]
	return s if kind != "new" or BattleModes.get_mode(str(form.get("mode", ""))).get("army", "") != "" else s.slice(0, 2)


func _show_step(way: int) -> void:
	var old := _body.get_child(0) as Control if _body.get_child_count() > 0 else null
	if old != null:
		if way == 0:
			_body.remove_child(old)
			old.queue_free()
		else:
			for c in old.find_children("*", "Control", true, false):
				(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
				(c as Control).focus_mode = Control.FOCUS_NONE
			var out := old.create_tween().set_parallel()
			out.tween_property(old, "modulate:a", 0.0, 0.16)
			out.tween_property(old, "position:x", -70.0 * way, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
			out.chain().tween_callback(old.queue_free)
	_views = []
	_picker = null
	_rules = null
	_armies = null
	var page := MarginContainer.new()
	_body.add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	match _steps()[step]:
		"BATTLEFIELD":
			_field(page)
		"RULES":
			_mode(page)
		"FORCES":
			_forces(page)
		"ARMIES":
			_armies = SandboxSetupPage.new()
			_armies.form = form
			_armies.changed.connect(_tell)
			page.add_child(_armies)
		_:
			var s := SkirmishPage.open(form, 0 if step == 1 else 1)
			s.changed.connect(_tell)
			page.add_child(s)
	if way != 0:
		page.modulate.a = 0.0
		page.position.x = 90.0 * way
		var into := page.create_tween().set_parallel()
		into.tween_property(page, "modulate:a", 1.0, 0.26).set_delay(0.08)
		into.tween_property(page, "position:x", 0.0, 0.42).set_delay(0.06).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	_write_tabs()
	_write_foot()
	_tell()


func _write_tabs() -> void:
	for c in _tabs.get_children():
		_tabs.remove_child(c)
		c.queue_free()
	var steps := _steps()
	for i in steps.size():
		var b := CampaignKit.button("%d   %s" % [i + 1, steps[i]], 19, "on" if i == step else "button")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 46
		if i > step:
			b.modulate = Color(0.72, 0.72, 0.72)
		b.pressed.connect(func(): if i != step: _to(i))
		_tabs.add_child(b)


func _write_foot() -> void:
	for c in _foot.get_children():
		_foot.remove_child(c)
		c.queue_free()
	var last: bool = step == _steps().size() - 1
	var b := UiKit.button("BACK", 18, 150.0)
	b.custom_minimum_size.y = 50
	b.pressed.connect(func(): if not back(): leave.emit())
	_foot.add_child(b)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_foot.add_child(gap)
	if last and kind in ["skirmish", "sandbox"]:
		var w := UiKit.button("WATCH THE COMPUTERS", 17, 260.0)
		w.custom_minimum_size.y = 50
		w.pressed.connect(func(): _deploy(true))
		_foot.add_child(w)
	_go = UiKit.accent_button("NEXT" if not last else ("WATCH" if kind == "watch" else "DEPLOY"), 21, 250.0)
	_go.custom_minimum_size.y = 50
	_go.pressed.connect(func():
		if last:
			_deploy(kind == "watch")
		else:
			_to(step + 1))
	_foot.add_child(_go)
	_go.grab_focus.call_deferred()
	if _picker != null:
		_go.disabled = not _picker.ready_to_fight()


func _deploy(watching: bool) -> void:
	match kind:
		"skirmish":
			form["mode"] = "versus"
			form["spectator"] = watching
			deploy.emit(form)
		"sandbox":
			deploy.emit(_armies.battle(watching))
		_:
			form["squads"] = 3
			form["spectator"] = watching
			deploy.emit(form)


## The plate on the left: everything chosen so far.
func _tell() -> void:
	for c in _said.get_children():
		_said.remove_child(c)
		c.queue_free()
	var head := UiKit.label(TITLES[kind], 26, CampaignKit.TEXT)
	_said.add_child(head)
	var line := ColorRect.new()
	line.color = Color(CampaignKit.AMBER, 0.7)
	line.custom_minimum_size = Vector2(0, 2)
	_said.add_child(line)
	var map := MapCatalog.get_summary(str(form.get("map", "eastern_sector_1941")), form)
	var rows: Array = [["Map", str(map["display_name"]).capitalize()], ["Size", map["size_label"].to_lower()], ["Sky", SKIES[int(form.get("weather", 1))]]]
	if kind != "sandbox":
		rows.append(["Year", Era.NAMES[Era.index(float(form.get("year", Era.YEARS[0])))]])
	match kind:
		"new", "watch":
			rows.append(["Battle", BattleModes.get_mode(str(form.get("mode", "capture")))["name"]])
			if kind == "new":
				rows.append(["Side", SIDES[int(form.get("side", 0))]])
				rows.append(["Enemy", ["Easy", "Normal", "Hard"][clampi(int(form.get("difficulty", 1)), 0, 2)]])
		"skirmish":
			var seats: Array = (form.get("versus", {}) as Dictionary).get("seats", [[0], [0]])
			rows.append(["Side", SIDES[int(form.get("side", 0))]])
			rows.append(["Players", "%d against %d" % [seats[int(form.get("side", 0))].size(), seats[1 - int(form.get("side", 0))].size()]])
		"sandbox":
			rows += SandboxSetupPage.totals(form)
	if kind != "sandbox":
		rows.append(["Tanks", "Yes" if bool(form.get("tanks", true)) or _tanks_only() else "No"])
	for r in rows:
		var h := HBoxContainer.new()
		var a := UiKit.label(r[0], 16, CampaignKit.DIM)
		a.custom_minimum_size.x = 84
		var b := UiKit.label(r[1], 18, CampaignKit.TEXT)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(a)
		h.add_child(b)
		_said.add_child(h)


func _tanks_only() -> bool:
	return kind == "new" and BattleModes.get_mode(str(form.get("mode", ""))).get("army", "") == "tanks"


# ---------------------------------------------------------------- 1. the ground

func _field(page: Control) -> void:
	var v := UiKit.vbox(12)
	page.add_child(v)
	var well := PanelContainer.new()
	well.add_theme_stylebox_override("panel", CampaignKit.plate("well", 5.0, 7.0))
	well.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(well)
	var frame := Control.new()
	frame.clip_contents = true
	well.add_child(frame)
	for i in 2:
		var t := TextureRect.new()
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		t.set_anchors_preset(Control.PRESET_FULL_RECT)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.modulate.a = 0.0
		frame.add_child(t)
		_views.append(t)
	_generated = MapPreview2D.new()
	_generated.visible = false
	_generated.anchor_left = 0.5
	_generated.anchor_right = 0.5
	_generated.anchor_bottom = 1.0
	_generated.offset_left = 20
	_generated.offset_top = 12
	_generated.offset_bottom = -12
	frame.add_child(_generated)
	_generated.resized.connect(func(): _generated.offset_right = 20.0 + _generated.size.y)
	var shade := TextureRect.new()
	var g := GradientTexture2D.new()
	g.gradient = Gradient.new()
	g.gradient.colors = PackedColorArray([Color(0.02, 0.02, 0.02, 0.0), Color(0.02, 0.02, 0.02, 0.86)])
	g.fill_from = Vector2(0, 0)
	g.fill_to = Vector2(0, 1)
	shade.texture = g
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.anchor_top = 0.55
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(shade)
	var words := UiKit.vbox(2)
	words.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	words.anchor_right = 0.72
	words.offset_left = 24
	words.offset_bottom = -16
	words.grow_vertical = Control.GROW_DIRECTION_BEGIN
	frame.add_child(words)
	_name = UiKit.label("", 42, Color(0.97, 0.95, 0.90))
	_about = UiKit.label("", 18, Color(0.88, 0.86, 0.80))
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(_name)
	words.add_child(_about)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	_cards = {}
	for made in [false, true]:  # the generator last
		for e in MapCatalog.ENTRIES:
			if bool(e["is_generator"]) == made and (bool(e["show_in_choose_map"]) or (kind == "sandbox" and e["id"] == "sandbox_flat")):
				row.add_child(_map_card(e))

	v.add_child(_field_row("Sky", UiKit.choice_row(SKIES.slice(1) if kind == "sandbox" else SKIES, int(form.get("weather", 1)) - (1 if kind == "sandbox" else 0), func(i):
		form["weather"] = i + (1 if kind == "sandbox" else 0)
		_tell(), 118.0)))
	if kind != "sandbox":
		v.add_child(_field_row("Year", UiKit.choice_row(Era.NAMES, Era.index(float(form.get("year", Era.YEARS[0]))), func(i):
			form["year"] = Era.YEARS[i]
			_tell(), 118.0), _more()))
	_show_field(true)


func _field_row(what: String, control: Control, last: Control = null) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	var l := UiKit.label(what, 18, CampaignKit.DIM)
	l.custom_minimum_size.x = 96
	h.add_child(l)
	h.add_child(control)
	if last != null:
		var gap := Control.new()
		gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(gap)
		h.add_child(last)
	return h


## The number a field grows from: for the few who want the same one again.
func _more() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var b := UiKit.button("MAP NUMBER", 14, 0.0)
	h.add_child(b)
	var edit := LineEdit.new()
	edit.custom_minimum_size = Vector2(190, 0)
	edit.add_theme_font_size_override("font_size", 16)
	edit.visible = false
	h.add_child(edit)
	if form.get("map") == "blueprint":
		edit.text = str(form.get("blueprint_code", ""))
		edit.editable = false
	else:
		edit.placeholder_text = "random"
		var n := int(form.get("seed", -1))
		edit.text = str(n) if n >= 0 else ""
		edit.visible = n >= 0
		edit.text_changed.connect(func(txt: String):
			var clean := txt.strip_edges()
			form["seed"] = int(clean) if clean.is_valid_int() else -1)
	b.pressed.connect(func():
		edit.visible = not edit.visible
		if edit.visible:
			edit.grab_focus())
	return h


func _map_card(e: Dictionary) -> Button:
	var b := Button.new()
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 128)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var pic := Control.new()
	pic.clip_contents = true
	pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	pic.offset_left = 5
	pic.offset_top = 5
	pic.offset_right = -5
	pic.offset_bottom = -32
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(pic)
	if bool(e["is_generator"]):
		var m := MapPreview2D.new()
		if MapBlueprint.active_blueprint != null:
			m.set_blueprint(MapBlueprint.active_blueprint)
			m.set_anchors_preset(Control.PRESET_FULL_RECT)
			m.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pic.add_child(m)
		else:
			m.queue_free()
			var plus := UiKit.label("+", 62, CampaignKit.AMBER)
			plus.set_anchors_preset(Control.PRESET_FULL_RECT)
			plus.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			plus.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			pic.add_child(plus)
	else:
		var t := TextureRect.new()
		t.texture = load(PICTURE % [e["id"], 0])
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		t.set_anchors_preset(Control.PRESET_FULL_RECT)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic.add_child(t)
	var l := UiKit.label("MAKE A MAP" if bool(e["is_generator"]) else str(e["display_name"]), 16, CampaignKit.TEXT)
	l.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	l.offset_top = -29
	l.offset_bottom = -5
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_child(l)
	_cards["blueprint" if bool(e["is_generator"]) else e["id"]] = [b, l, pic]
	b.pressed.connect(func():
		if bool(e["is_generator"]):
			generator.emit()
			return
		if str(form.get("map", "")) == e["id"]:
			return
		MapBlueprint.active_blueprint = null
		if form.get("map") == "blueprint":
			form["seed"] = -1
		form["map"] = e["id"]
		form["blueprint_code"] = ""
		form["weather"] = int(e["default_weather"])
		_show_step(0))
	return b


func _show_field(at_once := false) -> void:
	var id := str(form.get("map", "eastern_sector_1941"))
	var made := id == "blueprint"
	for k in _cards:
		var on: bool = k == id
		var b: Button = _cards[k][0]
		for st in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(st, CampaignKit.plate("strong" if on else ("button_hot" if st != "normal" else "button"), 5.0, 7.0))
		(_cards[k][2] as Control).modulate = Color.WHITE if on else Color(0.66, 0.66, 0.66)
	var sum := MapCatalog.get_summary(id, form)
	_generated.visible = made
	if made:
		_generated.set_blueprint(MapBlueprint.active_blueprint)
		_name.text = MapBlueprint.active_blueprint.map_name if MapBlueprint.active_blueprint != null else sum["display_name"]
		_about.text = MapBlueprint.active_blueprint.summary if MapBlueprint.active_blueprint != null else ""
		return
	_name.text = sum["display_name"]
	_about.text = "%s   ·   %s" % [str(sum["size_label"]).to_lower(), MapCatalog.get_by_id(id)["subtitle"]]
	_view = 0
	_look(id, 0.0 if at_once else 0.5)


## The next view of the field: it fades in over the last one and creeps closer.
func _look(id: String, secs: float) -> void:
	_seen = 0.0
	var old: TextureRect = _views[0]
	var now: TextureRect = _views[1]
	_views = [now, old]
	now.texture = load(PICTURE % [id, _view])
	now.get_parent().move_child(now, 1)
	now.scale = Vector2.ONE * 1.02
	var tw := now.create_tween().set_parallel()
	if secs <= 0.0:
		now.modulate.a = 1.0
	else:
		now.modulate.a = 0.0
		tw.tween_property(now, "modulate:a", 1.0, secs)
	tw.tween_method(func(z: float):
		now.pivot_offset = now.size * Vector2(0.5, 0.6)
		now.scale = Vector2.ONE * z, 1.02, 1.10, DWELL + 1.5)


func _process(delta: float) -> void:
	if _views.is_empty() or str(form.get("map", "")) == "blueprint":
		return
	_seen += delta
	if _seen > DWELL:
		_view = 1 - _view
		_look(str(form.get("map", "eastern_sector_1941")), 1.2)


# ---------------------------------------------------------------- 2. the rules

func _mode(page: Control) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 22)
	page.add_child(h)
	var list := UiKit.vbox(6)
	list.custom_minimum_size.x = 330
	h.add_child(list)
	_modes = {}
	for m in BattleModes.LIST:
		var b := Button.new()
		b.text = str(m["name"])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		b.add_theme_font_override("font", UiKit.sans())
		b.add_theme_font_size_override("font_size", 19)
		_modes[m["id"]] = b
		list.add_child(b)
		b.pressed.connect(func():
			form["mode"] = m["id"]
			_write_rules()
			_write_tabs()
			_write_foot()
			_tell())
	var well := PanelContainer.new()
	well.add_theme_stylebox_override("panel", CampaignKit.plate("well", 26.0, 7.0))
	well.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(well)
	_rules = UiKit.vbox(16)
	well.add_child(_rules)
	_write_rules()


func _write_rules() -> void:
	var mode := BattleModes.get_mode(str(form.get("mode", "capture")))
	for k in _modes:
		var on: bool = k == mode["id"]
		for st in ["normal", "hover", "pressed"]:
			(_modes[k] as Button).add_theme_stylebox_override(st, CampaignKit.plate("strong" if on else ("button_hot" if st == "hover" else "button"), 12.0, 7.0))
		(_modes[k] as Button).add_theme_color_override("font_color", Color(1.0, 0.95, 0.86) if on else CampaignKit.TEXT)
	for c in _rules.get_children():
		_rules.remove_child(c)
		c.queue_free()
	_rules.add_child(UiKit.label(str(mode["name"]).to_upper(), 38, CampaignKit.TEXT))
	var brief: String = mode["brief"]
	if mode["id"] == "last_stand" and int(Settings.records["last_stand"]) > 0:
		brief += " Your record: %d." % int(Settings.records["last_stand"])
	var l := UiKit.label(brief, 21, Color(0.86, 0.84, 0.78))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.y = 62
	_rules.add_child(l)
	if kind == "new":
		var both := HBoxContainer.new()
		both.add_theme_constant_override("separation", 14)
		both.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_rules.add_child(both)
		for s in 2:
			both.add_child(_side_card(s))
		_rules.add_child(_field_row("Enemy", UiKit.choice_row(["Easy", "Normal", "Hard"], int(form.get("difficulty", 1)), func(i):
			form["difficulty"] = i
			_tell(), 120.0)))
	else:
		var t := TextureRect.new()
		var id := str(form.get("map", ""))
		t.texture = load(PICTURE % [id, 1]) if id != "blueprint" else null
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		t.size_flags_vertical = Control.SIZE_EXPAND_FILL
		t.clip_contents = true
		_rules.add_child(t)
	if not _tanks_only():
		_rules.add_child(_field_row("Tanks", UiKit.choice_row(["Yes", "No"], 0 if bool(form.get("tanks", true)) else 1, func(i):
			form["tanks"] = i == 0
			_tell(), 120.0)))


func _side_card(s: int) -> Button:
	var on := int(form.get("side", 0)) == s
	var b := Button.new()
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, CampaignKit.plate("strong" if on else ("button_hot" if st == "hover" else "button"), 5.0, 7.0))
	var t := TextureRect.new()
	t.texture = load("res://assets/ui/unit_portraits/%s_rifle.png" % ["de", "su"][s])
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.set_anchors_preset(Control.PRESET_FULL_RECT)
	t.offset_left = 5
	t.offset_top = 5
	t.offset_right = -5
	t.offset_bottom = -40
	t.clip_contents = true
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.modulate = Color.WHITE if on else Color(0.55, 0.55, 0.55)
	b.add_child(t)
	var l := UiKit.label(SIDES[s].to_upper(), 21, CampaignKit.TEXT)
	l.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	l.offset_top = -37
	l.offset_bottom = -7
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_child(l)
	b.pressed.connect(func():
		form["side"] = s
		_write_rules.call_deferred()
		_tell())
	return b


# ---------------------------------------------------------------- 3. the men

func _forces(page: Control) -> void:
	var mode := BattleModes.get_mode(str(form["mode"]))
	var side := int(form.get("side", 0))
	var date := float(form.get("year", Era.YEARS[0]))
	var key := "tank_roster" if _tanks_only() else "roster"  # the tank battle keeps an army of its own
	if not form.has(key):
		form[key] = {}
	if (form[key] as Dictionary).get(side, {}).is_empty():
		form[key][side] = Platoon.default_roster(side, mode["id"], date)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	page.add_child(h)
	_picker = ArmyPicker.new()
	_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_picker.tanks_only = _tanks_only()
	_picker.date = date
	_picker.points = int(mode.get("points", Platoon.BUDGET))
	_picker.max_tanks = int(mode.get("tanks", Capture.MAX_TANKS))
	_picker.setup(side, form[key][side], _tanks_only() or bool(form.get("tanks", true)))
	h.add_child(_picker)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.x = 390
	h.add_child(scroll)
	var file := UnitHistory.new()
	file.custom_minimum_size.x = 376
	scroll.add_child(file)
	file.show_card(side, _picker.first(), true)
	_picker.looked_at.connect(func(item): file.show_card(side, item))
	var mine := _picker
	_picker.changed.connect(func(): if mine == _picker and is_instance_valid(_go): _go.disabled = not mine.ready_to_fight())
