class_name ArmyPicker
extends VBoxContainer
## The troops for a platoon battle, picked with points: click a card to add one, right-click to take
## one away. What is not spent goes into the battle as a reserve (see Platoon).

signal changed
signal looked_at(item: Dictionary)  # the pointer is on this card, {} = it has left

const COLS := 5  # at least
const CARD := Vector2(126, 136)
const ON_PHOTO := Color(0.918, 0.910, 0.886)

var team := 0
var roster := {}  # {item id: how many}, the caller's own dictionary
var tanks := true
var points := Platoon.BUDGET
var max_tanks := Capture.MAX_TANKS
var date := -1.0  # of the battle, set before setup; -1 = the one in the settings
var tanks_only := false  # set before setup: a battle without infantry
var _cat: Array = []
var _cards := {}
var _sum: Label
var _bar: ColorRect
var _note: Label


func setup(p_team: int, p_roster: Dictionary, with_tanks: bool) -> void:
	team = p_team
	roster = p_roster
	tanks = with_tanks
	var f: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/factions.json"))
	_cat = Era.only(f[["germany", "soviet"][team]]["reinforcements"], date)
	var there := _cat.map(func(e): return e["id"])
	for id in roster.keys():  # picked for another year
		if not id in there:
			var heir := Era.tank(id, date if date > 0.0 else Era.now())
			if heir in there:
				roster[heir] = int(roster.get(heir, 0)) + int(roster[id])
			roster.erase(id)
	add_theme_constant_override("separation", 6)
	var head := HBoxContainer.new()
	add_child(head)
	_sum = UiKit.label("", 19, UiKit.C_TEXT, true)
	_sum.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_sum)
	for b in [["AUTO", _auto], ["CLEAR", _clear]]:
		var btn := UiKit.button(b[0], 14, 90.0)
		btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.pressed.connect(b[1])
		head.add_child(btn)
	var rail := ColorRect.new()
	rail.color = Color(UiKit.C_DIM, 0.35)
	rail.custom_minimum_size = Vector2(0, 4)
	add_child(rail)
	_bar = ColorRect.new()
	_bar.color = UiKit.C_ACCENT
	_bar.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	rail.add_child(_bar)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	sc.custom_minimum_size = Vector2(CARD.x * COLS + 6.0 * (COLS - 1) + 14.0, 206)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(sc)
	var grid := HFlowContainer.new()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	sc.add_child(grid)
	for item in _cat:
		if (item.has("tank") and not tanks) or (tanks_only and not item.has("tank")):
			continue
		grid.add_child(_card(item))
	_note = UiKit.label("", 16, UiKit.C_DIM, true)
	add_child(_note)
	_refresh()


func _card(item: Dictionary) -> Button:
	var b := Button.new()
	b.custom_minimum_size = CARD
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var st := StyleBoxFlat.new()
	st.bg_color = UiKit.C_CARD
	st.border_color = UiKit.C_BORDER
	st.set_border_width_all(1)
	var hi := st.duplicate() as StyleBoxFlat
	hi.bg_color = UiKit.C_CARD_HI
	hi.border_color = UiKit.C_ACCENT
	for s in [["normal", st], ["hover", hi], ["pressed", hi]]:
		b.add_theme_stylebox_override(s[0], s[1])
	b.tooltip_text = describe(team, item, date)
	var pic := thumb(team, item["id"])
	if pic != null:
		var tr := TextureRect.new()
		tr.texture = pic
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.offset_left = 1; tr.offset_right = -1; tr.offset_top = 1; tr.offset_bottom = -1
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(tr)
		var bot_scrim := ColorRect.new()
		bot_scrim.color = Color(0.03, 0.035, 0.042, 0.80)
		bot_scrim.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		bot_scrim.offset_left = 1; bot_scrim.offset_right = -1; bot_scrim.offset_top = -44; bot_scrim.offset_bottom = -1
		bot_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(bot_scrim)
	elif item.has("tank"):
		var ic := TacticalCardIcon.new()
		ic.icon_id = "med_tank"
		ic.tint = UiKit.C_TEXT
		ic.accent = UiKit.C_ACCENT
		ic.set_anchors_preset(Control.PRESET_FULL_RECT)
		ic.offset_top = 14
		ic.offset_bottom = -44
		b.add_child(ic)
	var nm := UiKit.label(L.w(str(item["name"])).to_upper(), 14, ON_PHOTO, false)
	nm.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	nm.offset_left = 3
	nm.offset_right = -3
	nm.offset_top = -43
	nm.offset_bottom = -23
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.clip_text = true
	b.add_child(nm)
	var cost := UiKit.label("%d PTS" % int(item["cost"]), 14, Color(ON_PHOTO, 0.75), true)
	cost.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	cost.offset_top = -23
	cost.offset_bottom = -2
	cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_child(cost)
	var badge := UiKit.label("", 30, CampaignKit.AMBER, false)
	badge.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	badge.add_theme_constant_override("outline_size", 8)
	badge.position = Vector2(8, 0)
	b.add_child(badge)
	_cards[item["id"]] = {"badge": badge, "card": b, "item": item}
	b.mouse_entered.connect(func(): looked_at.emit(item))
	b.mouse_exited.connect(func(): looked_at.emit({}))
	b.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed:
			if ev.button_index == MOUSE_BUTTON_LEFT:
				_add(item)
			elif ev.button_index == MOUSE_BUTTON_RIGHT:
				_take(item)
			else:
				return
			b.accept_event())
	return b


static func thumb(for_team: int, id: String) -> Texture2D:
	var key := id
	if key == "pz3_f":
		key = "pz3"
	elif key == "mot_pioniere":
		key = "sdkfz250"
	elif key == "mech_pzgren":
		key = "sdkfz251"
	elif key == "mot_assault":
		key = "m3_scout"
	elif key == "mech_guards":
		key = "m3_halftrack"
	var side: String = ["de", "su"][for_team]
	# Prefer the dark 2D chiaroscuro unit portraits (both infantry & tanks)
	for p in [
		"res://assets/ui/unit_portraits/%s_%s.png" % [side, key],
		"res://assets/ui/unit_portraits/%s_%s.jpg" % [side, key],
		"res://assets/ui/unit_portraits/%s.png" % key,
		"res://assets/ui/unit_portraits/%s.jpg" % key,
	]:
		if ResourceLoader.exists(p):
			return load(p) as Texture2D
	var fb := "res://assets/ui/unit_thumbs/%s_%s.png" % [side, key]
	return load(fb) as Texture2D if ResourceLoader.exists(fb) else null


## What comes with a card, for its tooltip: "Assault squad: 6 men, 4x MP 40, 2x Kar98k".
static func describe(for_team: int, item: Dictionary, when := -1.0) -> String:
	if item.has("transport"):
		var slots_m: Array = item["slots"] if item["slots"] is Array else []
		return "%s: mounted squad (%d troops inside %s)" % [item["name"], slots_m.size(), str(item["transport"]).to_upper()]
	if item.has("tank"):
		return "%s: 1 vehicle" % item["name"]
	if item.has("field_gun"):
		return "%s: emplaced crewed field gun (towable)" % item["name"]
	var f: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/factions.json"))
	var w: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/weapons.json"))
	var slots: Array = f[["germany", "soviet"][for_team]]["squad"] if item["slots"] is String else item["slots"]
	var n := {}
	for s in slots:
		var nm := str(w[Era.gun(s["weapon"], when)]["name"])
		n[nm] = int(n.get(nm, 0)) + 1
	var parts: PackedStringArray = []
	for k in n:
		parts.append("%dx %s" % [n[k], k])
	return "%s: %d men, %s" % [item["name"], slots.size(), ", ".join(parts)]


## The card whose file is open at first: one already picked.
func first() -> Dictionary:
	for item in _cat:
		if roster.has(item["id"]):
			return item
	return _cat[0]


func men() -> int:
	var n := 0
	for item in _cat:
		n += Platoon.item_men(item) * int(roster.get(item["id"], 0))
	return n


func tank_count() -> int:
	var n := 0
	for item in _cat:
		if item.has("tank"):
			n += int(roster.get(item["id"], 0))
	return n


func _why_not(item: Dictionary) -> String:
	if Platoon.cost_of(_cat, roster) + int(item["cost"]) > points:
		return "Not enough points left"
	if item.has("tank") and tank_count() >= max_tanks:
		return "No more than %d tanks" % max_tanks
	if men() + Platoon.item_men(item) > Capture.MAX_MEN:
		return "No more than %d men" % Capture.MAX_MEN
	return ""


func _add(item: Dictionary) -> void:
	var why := _why_not(item)
	if why == "":
		roster[item["id"]] = int(roster.get(item["id"], 0)) + 1
	_refresh(why)


func _take(item: Dictionary) -> void:
	var n := int(roster.get(item["id"], 0)) - 1
	if n > 0:
		roster[item["id"]] = n
	else:
		roster.erase(item["id"])
	_refresh()


func _auto() -> void:
	roster.clear()
	roster.merge(Platoon.random_tanks(_cat, points - 200, max_tanks - 1) if tanks_only else Platoon.random_roster(_cat, points - 200, tanks))
	_refresh()


func _clear() -> void:
	roster.clear()
	_refresh()


## Can a battle start with this? Tanks alone cannot hold the ground.
func ready_to_fight() -> bool:
	return tank_count() > 0 if tanks_only else men() > 0


func _refresh(warn := "") -> void:
	if not tanks:
		for item in _cat:
			if item.has("tank"):
				roster.erase(item["id"])
	var spent := Platoon.cost_of(_cat, roster)
	_sum.text = "%d / %d POINTS     %d MEN     %d TANKS" % [spent, points, men(), tank_count()]
	_bar.anchor_right = clampf(float(spent) / points, 0.0, 1.0)
	for id in _cards:
		var n := int(roster.get(id, 0))
		(_cards[id]["badge"] as Label).text = str(n) if n > 0 else ""
		(_cards[id]["card"] as Button).modulate.a = 1.0 if n > 0 or _why_not(_cards[id]["item"]) == "" else 0.45
	if warn != "":
		_note.text = warn
	elif not ready_to_fight():
		_note.text = "Pick at least one tank" if tanks_only else "Pick at least one infantry unit"
	else:
		_note.text = "Click adds one, right-click takes one away. %d points stay in reserve for the battle." % (points - spent)
	_note.add_theme_color_override("font_color", UiKit.C_BAD if warn != "" or not ready_to_fight() else UiKit.C_DIM)
	changed.emit()
