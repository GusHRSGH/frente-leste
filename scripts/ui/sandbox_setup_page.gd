class_name SandboxSetupPage
extends VBoxContainer
## The step of SetupPage where the two armies of a sandbox battle are laid out, from everything in
## factions.json, vehicles.json and field_guns.json. Left the player's, right the enemy's, each with four
## tabs. Click +1 (Shift +5), right-click -1 (Shift -5). form["blue"] and form["red"] keep the counts.

signal changed

# Legacy static aliases preserved for Dev Mode backward compatibility
const INFANTRY_CARDS := [
	{"id": "rifle", "label": "RIFLE SQUAD", "men": 10, "thumb": "res://assets/ui/unit_portraits/de_rifle.png"},
	{"id": "assault", "label": "ASSAULT SQUAD", "men": 6, "thumb": "res://assets/ui/unit_portraits/de_assault.png"},
	{"id": "mg", "label": "MG TEAM", "men": 3, "thumb": "res://assets/ui/unit_portraits/de_mg.png"},
	{"id": "sniper", "label": "SNIPER TEAM", "men": 2, "thumb": "res://assets/ui/unit_portraits/de_sniper.png"},
	{"id": "mortar", "label": "MORTAR TEAM", "men": 3, "thumb": "res://assets/ui/unit_portraits/de_mortar.png"},
]

const VEHICLE_CARDS := [
	{"id": "pz38t", "label": "PZ 38(T)", "thumb": "res://assets/ui/unit_portraits/pz38t.png"},
	{"id": "pz4", "label": "PANZER IV", "thumb": "res://assets/ui/unit_portraits/pz4.png"},
	{"id": "t26", "label": "T-26", "thumb": "res://assets/ui/unit_portraits/t26.png"},
	{"id": "t34", "label": "T-34/76", "thumb": "res://assets/ui/unit_portraits/t34.png"},
]

const CAT_TABS := [
	["infantry", "INFANTRY"],
	["vehicles", "VEHICLES"],
	["armor", "ARMOR"],
	["guns", "GUNS"],
]

static var _catalog_cache: Dictionary = {}

var form: Dictionary
var _blue_faction := 0  # 0=Wehrmacht, 1=Red Army
var _red_faction := 1
var _blue_cat := "infantry"
var _red_cat := "infantry"
var _blue_counts: Dictionary
var _red_counts: Dictionary

var _blue_grid: GridContainer
var _red_grid: GridContainer
var _blue_badges: Dictionary = {}
var _red_badges: Dictionary = {}
var _blue_summary: Label
var _red_summary: Label
var _blue_fac_btns: Array = []
var _red_fac_btns: Array = []
var _blue_cat_btns: Dictionary = {}
var _red_cat_btns: Dictionary = {}


static func _load_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var txt := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(txt)
	return parsed if parsed is Dictionary else {}


static func resolve_portrait(faction_idx: int, item_id: String, veh_key := "", fg_key := "", veh_model := "") -> String:
	var side := "de_" if faction_idx == 0 else "su_"
	var keys: Array[String] = []
	for base_k in [veh_key, veh_model, fg_key, item_id]:
		var bk := str(base_k)
		if bk == "":
			continue
		keys.append(side + bk)
		keys.append(bk)
		# Strip variant suffixes (_f, _c, _40, _33, _35, e) so pz3_f -> pz3, kv1e -> kv1, etc.
		var stripped := bk.get_slice("_", 0)
		if stripped != bk and stripped != "":
			keys.append(side + stripped)
			keys.append(stripped)
		if bk.ends_with("e") and bk.length() >= 4:
			var se := bk.substr(0, bk.length() - 1)
			keys.append(side + se)
			keys.append(se)
	for k in keys:
		for ext in [".jpg", ".png"]:
			var p: String = "res://assets/ui/unit_portraits/%s%s" % [k, ext]
			if ResourceLoader.exists(p):
				return p
	return "res://assets/ui/unit_portraits/%srifle.png" % side


## Builds and caches the complete Wave 1-4 categorized Sandbox catalog for Germany (0) or USSR (1).
static func catalog_for_faction(faction_idx: int) -> Dictionary:
	if _catalog_cache.has(faction_idx):
		return _catalog_cache[faction_idx]
	var factions := _load_json_dict("res://data/factions.json")
	var vehs := _load_json_dict("res://data/vehicles.json")
	var fid := "germany" if faction_idx == 0 else "soviet"
	var fdict: Dictionary = factions.get(fid, {})
	var base_sq_len: int = (fdict.get("squad", []) as Array).size()
	var out := {"infantry": [], "vehicles": [], "armor": [], "guns": [], "by_id": {}}

	for item in fdict.get("reinforcements", []):
		var iid: String = str(item.get("id", ""))
		if iid == "":
			continue
		var entry := {
			"id": iid,
			"label": str(item.get("name", iid)).to_upper(),
			"kind": "squad",
			"men": 0,
			"veh": 0,
			"gun": 0,
			"thumb": "",
		}
		if item.has("transport"):
			var tk := str(item["transport"])
			var sl = item.get("slots", [])
			entry["kind"] = "mounted"
			entry["men"] = base_sq_len if sl is String else (sl as Array).size()
			entry["veh"] = 1
			entry["thumb"] = resolve_portrait(faction_idx, iid, tk, "")
			out["infantry"].append(entry)
		elif item.has("field_gun"):
			var fk := str(item["field_gun"])
			entry["kind"] = "field_gun"
			entry["gun"] = 1
			entry["men"] = 3
			entry["thumb"] = resolve_portrait(faction_idx, iid, "", fk)
			out["guns"].append(entry)
		elif item.has("tank"):
			var tk2 := str(item["tank"])
			var td: Dictionary = vehs.get(tk2, {})
			var vmdl := str(td.get("model", tk2))
			entry["kind"] = "tank"
			entry["veh"] = 1
			entry["thumb"] = resolve_portrait(faction_idx, iid, tk2, "", vmdl)
			# VEHICLES = wheeled, halftracks, trucks, SPAA, rocket launchers, SP mortar & halftrack flamers;
			# ARMOR = all full-tracked tanks, tank destroyers & assault guns (even those with tank-desant seats!)
			var is_light_or_support_veh: bool = bool(td.get("unarmed", false)) \
				or bool(td.get("spaa", false)) \
				or td.has("rocket_artillery") \
				or td.has("indirect_mortar") \
				or float(td.get("supply_radius", 0.0)) > 0.0 \
				or bool(td.get("gear", {}).get("wheeled", false)) \
				or bool(td.get("gear", {}).get("halftrack", false))
			if is_light_or_support_veh:
				out["vehicles"].append(entry)
			else:
				out["armor"].append(entry)
		else:
			var sl2 = item.get("slots", [])
			entry["kind"] = "squad"
			entry["men"] = base_sq_len if sl2 is String else (sl2 as Array).size()
			entry["thumb"] = resolve_portrait(faction_idx, iid, "", "")
			out["infantry"].append(entry)
		out["by_id"][iid] = entry

	_catalog_cache[faction_idx] = out
	return out


## Fills in what a sandbox battle has at first.
static func ready_form(f: Dictionary) -> void:
	f.merge({"blue_faction": 0, "red_faction": 1,
		"blue": {"rifle": 1, "mech_pzgren": 1, "pz4_h": 1, "wirbelwind": 1, "pak40": 1},
		"red": {"rifle": 1, "mech_guards": 1, "t34_85": 1, "bm13_katyusha": 1, "zis3": 1}})


static func _sum(f: Dictionary, which: String) -> Array:
	var by_id: Dictionary = catalog_for_faction(int(f[which + "_faction"]))["by_id"]
	var n := [0, 0, 0]
	for id in f[which]:
		var c: Dictionary = by_id.get(id, {})
		for k in 3:
			n[k] += int(f[which][id]) * int(c.get(["men", "veh", "gun"][k], 0))
	return n


static func _count(n: Array) -> String:
	return "%d men   ·   %d %s   ·   %d %s" % [n[0], n[1], "vehicle" if n[1] == 1 else "vehicles", n[2], "gun" if n[2] == 1 else "guns"]


## Two lines for the plate that says what has been chosen.
static func totals(f: Dictionary) -> Array:
	ready_form(f)
	return [["Yours", _count(_sum(f, "blue"))], ["Enemy", _count(_sum(f, "red"))]]


func _ready() -> void:
	ready_form(form)
	_blue_faction = int(form["blue_faction"])
	_red_faction = int(form["red_faction"])
	_blue_counts = form["blue"]
	_red_counts = form["red"]
	add_theme_constant_override("separation", 12)
	var panels_h := HBoxContainer.new()
	panels_h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panels_h.add_theme_constant_override("separation", 16)
	add_child(panels_h)
	panels_h.add_child(_build_army_panel(true))
	panels_h.add_child(_build_army_panel(false))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	row.add_child(UiKit.label("Ready-made", 17, CampaignKit.DIM))
	for pspec in [["COMBINED ARMS", "combined"], ["TANK CLASH", "armor"], ["ROCKETS AND FLAME", "special"]]:
		var pb := UiKit.button(pspec[0], 14, 0.0)
		pb.pressed.connect(func(): _apply_preset(pspec[1]))
		row.add_child(pb)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	row.add_child(UiKit.label("Click +1   ·   right-click -1   ·   SHIFT 5 at a time", 16, CampaignKit.DIM))
	_rebuild_grids()
	_refresh_all()


func _apply_preset(kind: String) -> void:
	_blue_counts.clear()
	_red_counts.clear()
	var b_de := (_blue_faction == 0)
	var r_de := (_red_faction == 0)
	if kind == "combined":
		_blue_counts.merge({"rifle": 1, "mech_pzgren": 1, "pz4_h": 1, "stug3": 1, "pak40": 1} if b_de else {"rifle": 1, "mech_guards": 1, "t34_85": 1, "su85": 1, "zis3": 1})
		_red_counts.merge({"rifle": 1, "mech_pzgren": 1, "pz4_h": 1, "stug3": 1, "pak40": 1} if r_de else {"rifle": 1, "mech_guards": 1, "t34_85": 1, "su85": 1, "zis3": 1})
	elif kind == "armor":
		_blue_counts.merge({"tiger1": 1, "panther": 2, "pz4_h": 2, "brummbar": 1} if b_de else {"is2": 1, "t34_85": 2, "isu152": 1, "kv2": 1})
		_red_counts.merge({"tiger1": 1, "panther": 2, "pz4_h": 2, "brummbar": 1} if r_de else {"is2": 1, "t34_85": 2, "isu152": 1, "kv2": 1})
	else:
		_blue_counts.merge({"panzerwerfer": 1, "sdkfz251_16": 1, "wirbelwind": 1, "sdkfz251_2": 1, "mot_pioniere": 1} if b_de else {"bm13_katyusha": 1, "ot34": 1, "zsu37": 1, "m3_halftrack": 1, "mot_assault": 1})
		_red_counts.merge({"panzerwerfer": 1, "sdkfz251_16": 1, "wirbelwind": 1, "sdkfz251_2": 1, "mot_pioniere": 1} if r_de else {"bm13_katyusha": 1, "ot34": 1, "zsu37": 1, "m3_halftrack": 1, "mot_assault": 1})
	_refresh_all()


func _build_army_panel(is_blue: bool) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", CampaignKit.plate("well", 14.0, 7.0))
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	pc.add_child(vb)

	var top_bar := HBoxContainer.new()
	vb.add_child(top_bar)
	var title_l := UiKit.label("YOURS" if is_blue else "ENEMY", 22, UiKit.C_BLUE if is_blue else UiKit.C_RED, true)
	title_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(title_l)

	# Faction selector buttons
	var btn_list := _blue_fac_btns if is_blue else _red_fac_btns
	btn_list.clear()
	for fi in range(2):
		var fname := "WEHRMACHT" if fi == 0 else "RED ARMY"
		var tb := Button.new()
		tb.text = fname
		tb.flat = true
		tb.focus_mode = Control.FOCUS_NONE
		tb.add_theme_font_override("font", UiKit.sans())
		tb.add_theme_font_size_override("font_size", 17)
		var f_idx := fi
		tb.pressed.connect(func():
			if is_blue:
				if _blue_faction != f_idx:
					_blue_faction = f_idx
					form["blue_faction"] = f_idx
					_blue_counts.clear()
					_rebuild_grid(true)
			else:
				if _red_faction != f_idx:
					_red_faction = f_idx
					form["red_faction"] = f_idx
					_red_counts.clear()
					_rebuild_grid(false)
			_refresh_all())
		top_bar.add_child(tb)
		btn_list.append(tb)

	# 4-Category tabs: INFANTRY | VEHICLES | ARMOR | GUNS
	var ctabs := HBoxContainer.new()
	ctabs.add_theme_constant_override("separation", 6)
	vb.add_child(ctabs)
	var cdict := _blue_cat_btns if is_blue else _red_cat_btns
	cdict.clear()
	for cs in CAT_TABS:
		var ck: String = cs[0]
		var cb := UiKit.button(cs[1], 14, 72.0)
		cb.focus_mode = Control.FOCUS_NONE
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.pressed.connect(func():
			if is_blue: _blue_cat = ck
			else: _red_cat = ck
			_rebuild_grid(is_blue)
			_refresh_all())
		ctabs.add_child(cb)
		cdict[ck] = cb

	var sep := ColorRect.new()
	sep.color = UiKit.C_BORDER
	sep.custom_minimum_size = Vector2(0, 1)
	vb.add_child(sep)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 7)
	grid.add_theme_constant_override("v_separation", 7)
	scroll.add_child(grid)
	if is_blue:
		_blue_grid = grid
	else:
		_red_grid = grid

	var sum_row := HBoxContainer.new()
	vb.add_child(sum_row)
	var sl := UiKit.label("", 17, UiKit.C_TEXT, true)
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sum_row.add_child(sl)
	if is_blue:
		_blue_summary = sl
	else:
		_red_summary = sl

	var clr := UiKit.button("CLEAR", 13, 0.0)
	clr.focus_mode = Control.FOCUS_NONE
	clr.pressed.connect(func():
		if is_blue: _blue_counts.clear()
		else: _red_counts.clear()
		_refresh_all())
	sum_row.add_child(clr)

	return pc


func _rebuild_grids() -> void:
	_rebuild_grid(true)
	_rebuild_grid(false)


func _rebuild_grid(is_blue: bool) -> void:
	var grid := _blue_grid if is_blue else _red_grid
	if grid == null:
		return
	for ch in grid.get_children():
		ch.queue_free()
	var badges := _blue_badges if is_blue else _red_badges
	badges.clear()
	var fac := _blue_faction if is_blue else _red_faction
	var cat_key := _blue_cat if is_blue else _red_cat
	var cat := catalog_for_faction(fac)
	var list: Array = cat.get(cat_key, [])
	for cdef in list:
		grid.add_child(_make_unit_card(cdef, is_blue))


func _make_unit_card(cdef: Dictionary, is_blue: bool) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 112)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.button_mask = MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT

	var st_n := StyleBoxFlat.new()
	st_n.bg_color = UiKit.C_CARD
	st_n.border_color = UiKit.C_BORDER
	st_n.set_border_width_all(1)
	var st_h := st_n.duplicate() as StyleBoxFlat
	st_h.bg_color = UiKit.C_CARD_HI
	st_h.border_color = UiKit.C_ACCENT
	b.add_theme_stylebox_override("normal", st_n)
	b.add_theme_stylebox_override("hover", st_h)
	b.add_theme_stylebox_override("pressed", st_h)

	var thumb_path: String = str(cdef.get("thumb", ""))
	if thumb_path != "" and ResourceLoader.exists(thumb_path):
		var tr := TextureRect.new()
		tr.texture = load(thumb_path)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.offset_left = 3; tr.offset_right = -3; tr.offset_top = 3; tr.offset_bottom = -25
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(tr)

	var lbl := UiKit.label(str(cdef["label"]), 13, UiKit.C_TEXT, true)
	lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	lbl.offset_top = -23; lbl.offset_bottom = -3; lbl.offset_left = 3; lbl.offset_right = -3
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.clip_text = true
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(lbl)

	var badge := UiKit.label("", 28, CampaignKit.AMBER, true)
	badge.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	badge.add_theme_constant_override("outline_size", 8)
	badge.set_anchors_preset(Control.PRESET_TOP_LEFT)
	badge.offset_left = 6; badge.offset_top = 3
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(badge)

	var cid: String = str(cdef["id"])
	if is_blue:
		_blue_badges[cid] = badge
	else:
		_red_badges[cid] = badge

	b.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed:
			var mb := ev as InputEventMouseButton
			var step := 5 if Input.is_key_pressed(KEY_SHIFT) else 1
			var counts := _blue_counts if is_blue else _red_counts
			var cur := int(counts.get(cid, 0))
			if mb.button_index == MOUSE_BUTTON_LEFT:
				counts[cid] = mini(25, cur + step)
				_refresh_all()
				b.accept_event()
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				counts[cid] = maxi(0, cur - step)
				if int(counts[cid]) <= 0:
					counts.erase(cid)
				_refresh_all()
				b.accept_event())
	return b


func _refresh_all() -> void:
	for is_blue in [true, false]:
		var counts := _blue_counts if is_blue else _red_counts
		var badges := _blue_badges if is_blue else _red_badges
		var fac := _blue_faction if is_blue else _red_faction
		var cat_key := _blue_cat if is_blue else _red_cat
		var btns := _blue_fac_btns if is_blue else _red_fac_btns
		var cdict := _blue_cat_btns if is_blue else _red_cat_btns
		var accent := UiKit.C_BLUE if is_blue else UiKit.C_RED
		for i in range(btns.size()):
			(btns[i] as Button).add_theme_color_override("font_color", accent if i == fac else UiKit.C_DIM)
		for ck in cdict.keys():
			var cb: Button = cdict[ck]
			cb.add_theme_color_override("font_color", UiKit.C_ACCENT if ck == cat_key else UiKit.C_DIM)

		for cid in badges.keys():
			var n2 := int(counts.get(cid, 0))
			(badges[cid] as Label).text = str(n2) if n2 > 0 else ""

		var sum_lbl := _blue_summary if is_blue else _red_summary
		if sum_lbl != null:
			sum_lbl.text = _count(_sum(form, "blue" if is_blue else "red"))
	changed.emit()


## What the battle needs to know.
func battle(spectate: bool) -> Dictionary:
	return {
		"sandbox": true,
		"spectator": spectate,
		"sandbox_ai_vs_ai": spectate,
		"side": _blue_faction,
		"blue_faction": _blue_faction,
		"red_faction": _red_faction,
		"blue_roster": _blue_counts.duplicate(true),
		"red_roster": _red_counts.duplicate(true),
		"map": str(form["map"]),
		"blueprint_code": str(form.get("blueprint_code", "")),
		"weather": int(form["weather"]),
		"mode": "sandbox",
		"tanks": true,
		"squads": 1,
	}
