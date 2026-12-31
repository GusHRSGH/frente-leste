class_name UnitHistory
extends PanelContainer
## The file on a card: what those men really wore in 1941 and in which document that stands. It lies on
## the table beside the cards. Texts and sources are data/history.json; nothing goes in without a source.

const PICTURES := "res://assets/history/%s.jpg"
const WAIT := 0.18  # the pointer may cross other cards on its way to the sheet

static var _data := {}

var _body: VBoxContainer
var _next := {}
var _wait := -1.0


static func _all() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/history.json"))
	return _data


## The file for a card, or {} when nothing is known about it yet.
static func of(team: int, id: String) -> Dictionary:
	var d := _all()
	var key := str(d["cards"][["germany", "soviet"][team]].get(id, ""))
	return {} if key == "" else (d["files"][key] as Dictionary).merged({"key": key})


## The same in short, for the tooltip of a card in battle.
static func brief(team: int, id: String) -> String:
	var f := of(team, id)
	if f.is_empty():
		return ""
	var out := L.t("WORN IN 1941")
	for s in f["wore"]:
		out += "\n" + _fold(L.t(s), 62)
	return out + "\n" + _fold(L.tf("Source: %s", [L.t(_all()["sources"][f["sources"][0]]["name"])]), 62)


static func _fold(text: String, width: int) -> String:
	var out := ""
	var line := ""
	for w in text.split(" "):
		if line != "" and line.length() + w.length() + 1 > width:
			out += line + "\n"
			line = w
		else:
			line = w if line == "" else line + " " + w
	return out + line


func _ready() -> void:
	add_theme_stylebox_override("panel", UiKit.sheet_style("sheet", 30))
	custom_minimum_size = Vector2(500, 0)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 10)
	add_child(_body)
	minimum_size_changed.connect(reset_size, CONNECT_DEFERRED)  # wrapped lines find their height late


func _process(delta: float) -> void:
	if _wait > 0.0:
		_wait -= delta
		if _wait <= 0.0:
			_write(_next["team"], _next["item"])


func show_card(team: int, item: Dictionary, now := false) -> void:
	if item.is_empty():
		_wait = -1.0
		return
	_next = {"team": team, "item": item}
	if now:
		_write(team, item)
	else:
		_wait = WAIT


func _line(text: String, size: int, color: Color) -> Label:
	var l := UiKit.label(text, size, color, true)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 100
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _write(team: int, item: Dictionary) -> void:
	_wait = -1.0
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	var f := of(team, item["id"])
	_body.add_child(_line(L.w(str(item["name"])).to_upper(), 12, UiKit.C_ACCENT))
	if f.is_empty():
		var year := int(float(item.get("era", 1941)))
		_body.add_child(_line(L.tf("Reached the front in %d", [year]) if year > 1941 else L.t("File still open"), 20, UiKit.C_TEXT))
		_body.add_child(_line(L.t("What these men wore has not been checked against a document yet."), 13, UiKit.C_DIM))
		return
	_body.add_child(_line(L.t(f["title"]), 24, UiKit.C_TEXT))
	if f["colour"] != null:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var patch := Panel.new()
		var st := StyleBoxFlat.new()
		st.bg_color = Color8(int(f["colour"][0]), int(f["colour"][1]), int(f["colour"][2]))
		st.border_color = UiKit.C_BORDER_HI
		st.set_border_width_all(1)
		patch.add_theme_stylebox_override("panel", st)
		patch.custom_minimum_size = Vector2(44, 20)
		patch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(patch)
		row.add_child(_line("%s  ·  %s" % [f["arm"], L.t(f["colour_name"])], 13, UiKit.C_DIM))
		_body.add_child(row)
	var pic: String = PICTURES % f.get("picture", f["key"])
	if ResourceLoader.exists(pic):
		var tr := TextureRect.new()
		tr.texture = load(pic)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(0, 280)
		_body.add_child(tr)
		if f.has("caption"):
			var under := _line(L.t(f["caption"]), 11, UiKit.C_DIM)
			under.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_body.add_child(under)
	_body.add_child(_line(L.t("WORN IN 1941"), 12, UiKit.C_ACCENT))
	for s in f["wore"]:
		_body.add_child(_line(L.t(s), 14, UiKit.C_TEXT))
	_body.add_child(_line(L.t("SOURCES"), 12, UiKit.C_ACCENT))
	for k in f["sources"]:
		var src: Dictionary = _all()["sources"][k]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row.add_child(_line("%s\n%s" % [L.t(src["name"]), L.t(src["kind"])], 12, UiKit.C_DIM))
		var open := UiKit.button("OPEN", 11, 64.0)
		open.alignment = HORIZONTAL_ALIGNMENT_CENTER
		open.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		open.tooltip_text = L.t("Shows the document in your browser")
		open.pressed.connect(func(): OS.shell_open(src["url"]))
		row.add_child(open)
		_body.add_child(row)
