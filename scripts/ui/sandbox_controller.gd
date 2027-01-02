class_name SandboxController
extends CanvasLayer
## In-Game Sandbox 2.0 Placement & Battle Studio:
## - Left dark frosted-glass palette: BLUE (Your Army), RED (Enemy Army), PROPS / FX
##   with 4 category filter tabs (INF | VEH | ARM | GUN) exposing ALL 47 vehicles, 8 field guns,
##   and all Wave 1-4 infantry & mounted mechanized squads with real chiaroscuro 2D portraits!
## - Functional fortifications & live strike triggers: Sandbags, Ammo Supply Crates, AT/AP Mines,
##   Foxholes, Masonry Walls, plus instant Stuka / IL-2 Airstrike & Rocket Barrage test drops!
## - Bottom translucent dock: BLUE | RED | PROPS | AI VS AI | WEATHER | CLEAR | START > / PAUSE ||

const PROP_CARDS := [
	{"id": "sandbags", "label": "SANDBAGS", "cat": "fort"},
	{"id": "crates", "label": "AMMO CRATE", "cat": "fort"},
	{"id": "mine_at", "label": "AT MINE", "cat": "fort"},
	{"id": "mine_ap", "label": "AP MINE", "cat": "fort"},
	{"id": "foxhole", "label": "FOXHOLE", "cat": "fort"},
	{"id": "wall", "label": "LOW WALL", "cat": "fort"},
	{"id": "high_wall", "label": "HIGH WALL", "cat": "fort"},
	{"id": "window_wall", "label": "WINDOW WALL", "cat": "fort"},
	{"id": "fx_stuka", "label": "STUKA STRIKE", "cat": "fx"},
	{"id": "fx_il2", "label": "IL-2 STRIKE", "cat": "fx"},
	{"id": "fx_dogfight", "label": "DOGFIGHT", "cat": "fx"},
	{"id": "fx_bombers", "label": "BOMBERS OVER", "cat": "fx"},
	{"id": "fx_rockets", "label": "ROCKET SALVO", "cat": "fx"},
]

const SUB_CATS := [
	["infantry", "INF"],
	["vehicles", "VEH"],
	["armor", "ARM"],
	["guns", "GUN"],
]

const LIVE_WEATHERS := [
	["DAY", "AUTUMN", false, "DAY"],
	["DAWN", "AUTUMN", false, "DAWN"],
	["DAY", "AUTUMN", true, "RAIN"],
	["NIGHT", "AUTUMN", false, "NIGHT"],
]

var battle = null
var _active_tab := "blue"    # "blue" | "red" | "props"
var _sub_cat := "infantry"   # "infantry" | "vehicles" | "armor" | "guns"
var _selected_id := "rifle"
var _selected_label := "RIFLE SQUAD"
var _place_yaw := 0.0
var _blue_faction := 0
var _red_faction := 1
var _blue_roster: Dictionary = {}
var _red_roster: Dictionary = {}
var _blue_placed := 0
var _red_placed := 0
var _weather_cycle := 0
var _props_root: Node3D = null

var _ring_mesh: MeshInstance3D = null
var _ring_mat: StandardMaterial3D = null
var _ring_pos := Vector3.ZERO
var _ring_valid := false
var _mouse_moved := false

var _left_panel: PanelContainer
var _tab_title: Label
var _sub_bar: HBoxContainer
var _sub_btns: Dictionary = {}
var _roster_grid: GridContainer
var _status_lbl: Label
var _start_btn: Button
var _ai_btn: Button
var _weather_btn: Button
var _dock_btns: Dictionary = {}
var _card_btns: Dictionary = {}
var _card_badges: Dictionary = {}
var _shot_dir := ""
var _shot_frames := 0


func setup(b) -> void:
	battle = b
	layer = 26  # Strictly above Hud (layer 20) so world-space tags never overlap Sandbox panels!
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot-dir="):
			_shot_dir = a.get_slice("=", 1)
	var sb: Dictionary = Settings.battle
	_blue_faction = int(sb.get("blue_faction", battle.player_team))
	_red_faction = int(sb.get("red_faction", 1 - battle.player_team))
	_blue_roster = (sb.get("blue_roster", {"rifle": 1, "mech_pzgren": 1, "pz4_h": 1}) as Dictionary).duplicate(true)
	_red_roster = (sb.get("red_roster", {"rifle": 1, "mech_guards": 1, "t34_85": 1}) as Dictionary).duplicate(true)
	if bool(sb.get("sandbox_ai_vs_ai", false)):
		battle.sandbox_ai_vs_ai = true

	_props_root = Node3D.new()
	_props_root.name = "SandboxProps"
	battle.world_root.add_child(_props_root)

	_build_ground_ring()
	_build_ui()
	_switch_tab("blue")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sandbox-tab="):
			_switch_tab(a.get_slice("=", 1))
	battle.get_tree().paused = true
	_refresh_start_btn()
	_refresh_ai_btn()


func _build_ground_ring() -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = 4.2
	torus.outer_radius = 4.75
	torus.rings = 32
	torus.ring_segments = 12
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.albedo_color = Color(0.32, 0.72, 1.0, 0.78)
	_ring_mesh = MeshInstance3D.new()
	_ring_mesh.mesh = torus
	_ring_mesh.material_override = _ring_mat
	_ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring_mesh.visible = false
	battle.world_root.add_child(_ring_mesh)


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- LEFT FROSTED-GLASS PALETTE ---
	_left_panel = UiKit.panel(0.84)
	_left_panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_left_panel.offset_left = 14
	_left_panel.offset_top = -315
	_left_panel.offset_right = 310
	_left_panel.offset_bottom = 295
	_left_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(_left_panel)

	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 6)
	_left_panel.add_child(lv)

	var top_r := HBoxContainer.new()
	lv.add_child(top_r)
	_tab_title = UiKit.label("BLUE · YOUR ARMY", 12, Color(0.36, 0.72, 1.0), true)
	_tab_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_r.add_child(_tab_title)
	top_r.add_child(UiKit.label("SANDBOX 2.0", 9, UiKit.C_DIM, true))

	# 4-Category filter pills (INF | VEH | ARM | GUN)
	_sub_bar = HBoxContainer.new()
	_sub_bar.add_theme_constant_override("separation", 4)
	lv.add_child(_sub_bar)
	for sc in SUB_CATS:
		var ck: String = sc[0]
		var sb := UiKit.button(sc[1], 10, 62.0)
		sb.alignment = HORIZONTAL_ALIGNMENT_CENTER
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.custom_minimum_size = Vector2(58, 24)
		sb.pressed.connect(func():
			_sub_cat = ck
			_populate_current())
		_sub_bar.add_child(sb)
		_sub_btns[ck] = sb

	var sep := ColorRect.new()
	sep.color = Color(1.0, 1.0, 1.0, 0.14)
	sep.custom_minimum_size = Vector2(0, 1)
	lv.add_child(sep)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lv.add_child(scroll)

	_roster_grid = GridContainer.new()
	_roster_grid.columns = 3
	_roster_grid.add_theme_constant_override("h_separation", 6)
	_roster_grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(_roster_grid)

	var tip := UiKit.label("LMB: Place   ·   R: Rotate 30°\nRMB: Clear brush   ·   SPACE: Pause", 9, UiKit.C_DIM, true)
	lv.add_child(tip)

	# --- BOTTOM TRANSLUCENT DOCK ---
	var dock := UiKit.panel(0.84)
	dock.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	dock.offset_left = 220
	dock.offset_right = -220
	dock.offset_top = -84
	dock.offset_bottom = -14
	dock.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dock)

	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 4)
	dock.add_child(dv)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	dv.add_child(row)

	for tspec in [
		["blue", "BLUE ARMY", Color(0.36, 0.72, 1.0)],
		["red", "RED ARMY", Color(0.95, 0.36, 0.28)],
		["props", "PROPS / FX", UiKit.C_ACCENT],
	]:
		var tid: String = tspec[0]
		var tb := UiKit.button(tspec[1], 11, 102.0)
		tb.alignment = HORIZONTAL_ALIGNMENT_CENTER
		tb.custom_minimum_size = Vector2(102, 32)
		tb.pressed.connect(func(): _switch_tab(tid))
		row.add_child(tb)
		_dock_btns[tid] = tb

	_ai_btn = UiKit.button("AI VS AI: OFF", 11, 114.0)
	_ai_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ai_btn.custom_minimum_size = Vector2(114, 32)
	_ai_btn.pressed.connect(func():
		if battle.has_method("set_sandbox_ai_vs_ai"):
			battle.set_sandbox_ai_vs_ai(not battle.sandbox_ai_vs_ai)
		else:
			battle.sandbox_ai_vs_ai = not battle.sandbox_ai_vs_ai
		_refresh_ai_btn())
	row.add_child(_ai_btn)

	_weather_btn = UiKit.button("SKY: DAY", 11, 92.0)
	_weather_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_weather_btn.custom_minimum_size = Vector2(92, 32)
	_weather_btn.pressed.connect(_cycle_weather)
	row.add_child(_weather_btn)

	var clr_btn := UiKit.button("CLEAR", 11, 70.0)
	clr_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	clr_btn.custom_minimum_size = Vector2(70, 32)
	clr_btn.pressed.connect(_clear_all_sandbox)
	row.add_child(clr_btn)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)

	_start_btn = UiKit.accent_button("START  >", 13, 126.0)
	_start_btn.custom_minimum_size = Vector2(126, 34)
	_start_btn.pressed.connect(_toggle_battle_pause)
	row.add_child(_start_btn)

	_status_lbl = UiKit.label("Click the ground to place BLUE units", 11, Color(0.90, 0.89, 0.85), true)
	dv.add_child(_status_lbl)


func _switch_tab(tab_id: String) -> void:
	_active_tab = tab_id
	_sub_bar.visible = (tab_id != "props")
	if tab_id == "blue":
		var fn := "WEHRMACHT" if _blue_faction == 0 else "RED ARMY"
		_tab_title.text = "BLUE · %s" % fn
		_tab_title.add_theme_color_override("font_color", Color(0.36, 0.72, 1.0))
		_ring_mat.albedo_color = Color(0.32, 0.72, 1.0, 0.82)
	elif tab_id == "red":
		var fn2 := "WEHRMACHT" if _red_faction == 0 else "RED ARMY"
		_tab_title.text = "RED · %s" % fn2
		_tab_title.add_theme_color_override("font_color", Color(0.95, 0.36, 0.28))
		_ring_mat.albedo_color = Color(0.95, 0.34, 0.26, 0.82)
	else:
		_tab_title.text = "PROPS · FORTIFICATIONS · STRIKES"
		_tab_title.add_theme_color_override("font_color", UiKit.C_ACCENT)
		_ring_mat.albedo_color = Color(0.92, 0.68, 0.26, 0.85)
	_populate_current()


func _populate_current() -> void:
	for c in _roster_grid.get_children():
		c.queue_free()
	_card_btns.clear()
	_card_badges.clear()
	for ck in _sub_btns.keys():
		(_sub_btns[ck] as Button).add_theme_color_override("font_color", UiKit.C_ACCENT if ck == _sub_cat else UiKit.C_DIM)

	if _active_tab == "props":
		for pdef in PROP_CARDS:
			var pid: String = str(pdef["id"])
			var b := _make_palette_card(pid, str(pdef["label"]), "", -1)
			_roster_grid.add_child(b)
		_selected_id = "sandbags"
		_selected_label = "SANDBAGS"
	else:
		var fac := _blue_faction if _active_tab == "blue" else _red_faction
		var roster := _blue_roster if _active_tab == "blue" else _red_roster
		var cat := SandboxSetupPage.catalog_for_faction(fac)
		var list: Array = cat.get(_sub_cat, [])
		var first_sel := ""
		var first_lbl := ""
		for cdef in list:
			var cid: String = str(cdef["id"])
			var lbl: String = str(cdef["label"])
			var cnt := int(roster.get(cid, 0))
			if first_sel == "" or (cnt > 0 and int(roster.get(first_sel, 0)) == 0):
				first_sel = cid
				first_lbl = lbl
			var b := _make_palette_card(cid, lbl, str(cdef.get("thumb", "")), cnt)
			_roster_grid.add_child(b)
		_selected_id = first_sel
		_selected_label = first_lbl
	_highlight_selected()
	_update_status()


func _make_palette_card(cid: String, label_txt: String, thumb_path: String, count: int) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(86, 76)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	if thumb_path != "" and ResourceLoader.exists(thumb_path):
		var tr := TextureRect.new()
		tr.texture = load(thumb_path)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.offset_left = 3; tr.offset_right = -3; tr.offset_top = 3; tr.offset_bottom = -18
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(tr)

	var lbl := UiKit.label(label_txt, 8, UiKit.C_TEXT, true)
	lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	lbl.offset_top = -17; lbl.offset_bottom = -2
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.clip_text = true
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(lbl)

	var badge := UiKit.label(str(count) if count > 0 else ("∞" if count < 0 else ""), 12, Color(1.0, 0.94, 0.65), true)
	badge.set_anchors_preset(Control.PRESET_TOP_LEFT)
	badge.offset_left = 5; badge.offset_top = 2
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(badge)

	b.pressed.connect(func():
		_selected_id = cid
		_selected_label = label_txt
		_highlight_selected()
		_update_status())
	_card_btns[cid] = b
	_card_badges[cid] = badge
	return b


func _highlight_selected() -> void:
	for cid in _card_btns.keys():
		var b: Button = _card_btns[cid]
		var st := StyleBoxFlat.new()
		var sel: bool = (cid == _selected_id)
		st.bg_color = Color(0.16, 0.19, 0.24, 0.94) if sel else Color(0.08, 0.09, 0.11, 0.86)
		st.border_color = UiKit.C_ACCENT if sel else Color(1.0, 1.0, 1.0, 0.14)
		st.set_border_width_all(2 if sel else 1)
		b.add_theme_stylebox_override("normal", st)
		b.add_theme_stylebox_override("hover", st)
		b.add_theme_stylebox_override("pressed", st)


func _live_team_units(team: int) -> int:
	if battle == null:
		return 0
	var sq_ids := {}
	for s in battle.active_soldiers(team):
		if s.role != "crew" and s.squad_id >= 0:
			sq_ids[s.squad_id] = true
	return sq_ids.size() + battle.active_tanks(team).size() + battle.active_field_guns(team).size()


func _update_status() -> void:
	if _status_lbl == null:
		return
	var b_n := maxi(_blue_placed, _live_team_units(battle.player_team))
	var r_n := maxi(_red_placed, _live_team_units(1 - battle.player_team))
	if _selected_id == "":
		_status_lbl.text = "Select any unit, vehicle, field gun or prop on the left · BLUE: %d · RED: %d" % [b_n, r_n]
	else:
		_status_lbl.text = "Click ground to place [%s] (%s) · R to rotate · BLUE: %d · RED: %d" % [
			_selected_label, _active_tab.to_upper(), b_n, r_n
		]


func _toggle_battle_pause() -> void:
	battle.get_tree().paused = not battle.get_tree().paused
	_refresh_start_btn()


func _refresh_start_btn() -> void:
	if _start_btn == null or battle == null:
		return
	_start_btn.text = "START  >" if battle.get_tree().paused else "PAUSE  ||"


func _refresh_ai_btn() -> void:
	if _ai_btn == null or battle == null:
		return
	_ai_btn.text = "AI VS AI: ON" if battle.sandbox_ai_vs_ai else "AI VS AI: OFF"
	_ai_btn.add_theme_color_override("font_color", UiKit.C_GOOD if battle.sandbox_ai_vs_ai else UiKit.C_TEXT)


func _cycle_weather() -> void:
	if battle == null or battle.weather == null:
		return
	_weather_cycle = (_weather_cycle + 1) % LIVE_WEATHERS.size()
	var w: Array = LIVE_WEATHERS[_weather_cycle]
	var biome_k := "WINTER" if (battle.terrain != null and battle.terrain.blueprint != null and str(battle.terrain.blueprint.params.get("biome", "")).to_upper() == "WINTER") else str(w[1])
	battle.weather.apply_preset(str(w[0]), biome_k, bool(w[2]))
	_weather_btn.text = "SKY: %s" % str(w[3])


func _clear_all_sandbox() -> void:
	if battle == null:
		return
	battle.clear_sandbox_units()
	clear_props()
	if battle.vfx != null and battle.vfx.has_method("clear_all"):
		battle.vfx.clear_all()
	if battle.support != null and battle.support.has_method("clear_all"):
		battle.support.clear_all()
	_blue_placed = 0
	_red_placed = 0
	_update_status()


func set_tools(on: bool) -> void:
	visible = on
	_ring_mesh.visible = false
	set_process(on)
	set_process_unhandled_input(on)


func _process(_delta: float) -> void:
	if battle == null or battle.camera_rig == null or _ring_mesh == null:
		return
	if _shot_dir != "" and battle.dev == null:
		_shot_frames += 1
		if _shot_frames == 14:
			DirAccess.make_dir_recursive_absolute(_shot_dir)
			battle.get_viewport().get_texture().get_image().save_png("%s/sandbox_ingame.png" % _shot_dir)
			battle.get_tree().quit()
			return
	_refresh_start_btn()
	_update_status()
	if _selected_id == "" or not _mouse_moved:
		_ring_mesh.visible = false
		_ring_valid = false
		return
	var vp: Viewport = battle.get_viewport()
	if vp == null:
		return
	var mpos: Vector2 = vp.get_mouse_position()
	if _left_panel.get_global_rect().has_point(mpos) or mpos.y > vp.get_visible_rect().size.y - 92.0:
		_ring_mesh.visible = false
		_ring_valid = false
		return
	var hit: Variant = _raycast_ground(mpos)
	if hit is Vector3:
		_ring_pos = hit
		_ring_pos.y = battle.terrain.h(_ring_pos) + 0.16
		_ring_mesh.position = _ring_pos
		_ring_mesh.rotation.y = _place_yaw
		_ring_mesh.visible = true
		_ring_valid = true
	else:
		_ring_mesh.visible = false
		_ring_valid = false


func _raycast_ground(mpos: Vector2) -> Variant:
	var cam: Camera3D = battle.get_viewport().get_camera_3d()
	if cam == null:
		return null
	var ro := cam.project_ray_origin(mpos)
	var rd := cam.project_ray_normal(mpos)
	if absf(rd.y) < 0.001:
		return null
	var t := -ro.y / rd.y
	if t <= 0.0 or t > 2000.0:
		return null
	var p := ro + rd * t
	var hy: float = battle.terrain.h(p)
	var t2 := (hy - ro.y) / rd.y
	if t2 > 0.0 and t2 < 2000.0:
		p = ro + rd * t2
	return p


func _unhandled_input(event: InputEvent) -> void:
	if battle == null:
		return
	if event is InputEventMouseMotion:
		_mouse_moved = true
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_R:
			_place_yaw += PI / 6.0
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and _selected_id != "":
			_selected_id = ""
			_highlight_selected()
			_update_status()
			get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT and _selected_id != "" and _ring_valid:
			_place_at(_ring_pos)
			get_viewport().set_input_as_handled()


func _place_at(pos: Vector3) -> void:
	if _active_tab == "props":
		_place_prop_or_fx(_selected_id, pos, _place_yaw)
		return
	var team: int = battle.player_team if _active_tab == "blue" else (1 - battle.player_team)
	var fac: int = _blue_faction if _active_tab == "blue" else _red_faction
	var roster := _blue_roster if _active_tab == "blue" else _red_roster
	var default_yaw := _place_yaw if absf(_place_yaw) > 0.01 else (-PI * 0.5 if team == 0 else PI * 0.5)
	battle.spawn_sandbox_unit(team, _selected_id, pos, default_yaw, fac)

	if _active_tab == "blue":
		_blue_placed += 1
	else:
		_red_placed += 1
	if roster.has(_selected_id) and int(roster[_selected_id]) > 0:
		roster[_selected_id] = int(roster[_selected_id]) - 1
		if _card_badges.has(_selected_id):
			var rem := int(roster[_selected_id])
			(_card_badges[_selected_id] as Label).text = str(rem) if rem > 0 else ""
	_update_status()


func _place_prop_or_fx(pid: String, pos: Vector3, yaw: float) -> void:
	if pid == "mine_at" or pid == "mine_ap":
		if battle.engineering != null and battle.engineering.has_method("place_sandbox_mine"):
			battle.engineering.place_sandbox_mine(battle.player_team, "at" if pid == "mine_at" else "ap", pos)
		return
	if pid == "crates":
		if battle.engineering != null and battle.engineering.has_method("place_sandbox_crate"):
			battle.engineering.place_sandbox_crate(battle.player_team, pos)
		return
	if pid == "foxhole":
		if battle.foxholes != null:
			var face := Vector3(-sin(yaw), 0.0, -cos(yaw))
			var h = battle.foxholes.begin(pos, face, null)
			battle.foxholes.dig(h, 1.0)
			battle.foxholes.finish_all()
		return
	if pid == "fx_stuka" or pid == "fx_il2":
		if battle.support != null:
			var is_stuka := (pid == "fx_stuka")
			var item := {
				"name": "Ju-87 Stuka" if is_stuka else "IL-2 Sturmovik",
				"struct": 2000.0 if is_stuka else 700.0,
				"airstrike": {
					"kind": "stuka" if is_stuka else "il2",
					"model": "ju87_stuka" if is_stuka else "il2_sturmovik",
					"bomb_dmg": 650.0, "bomb_radius": 20.0, "rockets": 4, "rocket_dmg": 340.0, "rocket_radius": 12.0,
				},
			}
			battle.support.launch_airstrike(0 if is_stuka else 1, item, pos)
			if battle.get_tree().paused:
				battle.get_tree().paused = false
				_refresh_start_btn()
		return
	if pid == "fx_dogfight" or pid == "fx_bombers":
		if battle.support != null:
			if pid == "fx_dogfight":
				battle.support.air.dogfight(pos, 2)
			else:
				battle.support.air.bombers()
			if battle.get_tree().paused:
				battle.get_tree().paused = false
				_refresh_start_btn()
		return
	if pid == "fx_rockets":
		if battle.support != null:
			var rk_item := {
				"name": "Rocket Salvo", "caliber": 132, "struct": 520.0,
				"rocket": {"trail_col": [0.92, 0.82, 0.68], "flame": [1.0, 0.46, 0.10]},
				"he": {"damage": 310.0, "radius": 13.5, "suppress_radius": 40.0},
			}
			for i in range(6):
				var off := Vector3(randf_range(-18.0, 18.0), 0.0, randf_range(-18.0, 18.0))
				var tp: Vector3 = battle.terrain.on_ground(battle.clamp_to_map(pos + off))
				var sp := tp + Vector3(-140.0, 95.0, randf_range(-18.0, 18.0))
				battle.support.spawn_rocket(sp, tp, rk_item, battle.player_team, 118.0)
			if battle.get_tree().paused:
				battle.get_tree().paused = false
				_refresh_start_btn()
		return
	_spawn_prop(pid, pos, yaw)


## Places a prop from code (Dev Mode scenarios).
func spawn_prop(prop_id: String, pos: Vector3, yaw: float) -> Node3D:
	return _spawn_prop(prop_id, pos, yaw)


func _make_solid(holder: Node3D, boxes: Array, low: bool) -> void:
	var cells: Array = []
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	holder.add_child(body)
	var reach := 0.0
	for b in boxes:
		var c: Vector3 = b[0]
		var size: Vector3 = b[1]
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		cs.position = c
		body.add_child(cs)
		reach = maxf(reach, Vector2(c.x, c.z).length() + maxf(size.x, size.z) * 0.5)
		var wc: Vector3 = holder.global_transform * c
		var yaw: float = holder.rotation.y
		if low:
			battle.grid.vault_box(wc, size, yaw)
			battle.grid.soft_box(wc, size, 1, yaw)
		else:
			battle.grid.block_box(wc, size, yaw)
		cells.append([wc, size, yaw])
	holder.set_meta("cells", cells)
	holder.set_meta("low", low)
	holder.set_meta("reach", reach)
	if battle.has_method("refresh_vehicle_grid"):
		battle.refresh_vehicle_grid(holder.global_position, reach + 2.5)
	await get_tree().physics_frame
	await get_tree().physics_frame
	if is_instance_valid(holder):
		battle.cover.rebuild_area(battle._space, battle.grid, battle.terrain, holder.global_position, reach + 2.0)


func clear_props(areas: Array = []) -> void:
	if _props_root == null:
		return
	await remove_props(_props_root.get_children(), areas)


func remove_props(holders: Array, areas: Array = []) -> void:
	for h in holders:
		if h.has_meta("cells"):
			for c in h.get_meta("cells"):
				var yaw: float = float(c[2]) if c.size() >= 3 else 0.0
				if h.get_meta("low"):
					battle.grid.unvault_box(c[0], c[1], yaw)
					battle.grid.soft_box(c[0], c[1], -1, yaw)
				else:
					battle.grid.unblock_box(c[0], c[1], yaw)
			var r_val := float(h.get_meta("reach")) + 2.0
			if battle.has_method("refresh_vehicle_grid"):
				battle.refresh_vehicle_grid(h.global_position, r_val + 0.5)
			areas.append([h.global_position, r_val])
		h.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame
	for a in areas:
		battle.cover.rebuild_area(battle._space, battle.grid, battle.terrain, a[0], a[1])


const WALLS := {
	"wall": {"low": true, "boxes": [[Vector3(0, 0.425, 0), Vector3(4.6, 0.85, 0.4)]]},
	"high_wall": {"low": false, "boxes": [[Vector3(0, 1.1, 0), Vector3(2.4, 2.2, 0.35)]]},
	"window_wall": {"low": false, "boxes": [[Vector3(-1.3, 1.1, 0), Vector3(1.4, 2.2, 0.35)], [Vector3(1.3, 1.1, 0), Vector3(1.4, 2.2, 0.35)],
		[Vector3(0, 0.35, 0), Vector3(1.2, 0.7, 0.35)], [Vector3(0, 1.8, 0), Vector3(1.2, 0.8, 0.35)]]},
}


static func prop_shape(prop_id: String) -> Dictionary:
	if WALLS.has(prop_id):
		return WALLS[prop_id]
	if prop_id == "sandbags":
		return {"low": true, "boxes": [[Vector3(0.0, 0.39, 0.0), Vector3(2.55, 0.78, 0.68)]]}
	if prop_id == "crates":
		return {"low": false, "boxes": [[Vector3(-0.6, 0.45, 0.0), Vector3(1.1, 0.85, 0.75)],
			[Vector3(0.6, 0.45, 0.2), Vector3(1.1, 0.85, 0.75)], [Vector3(0.0, 1.25, 0.1), Vector3(1.1, 0.85, 0.75)]]}
	return {}


static func prop_model(prop_id: String) -> Node3D:
	var holder := Node3D.new()
	if prop_id == "sandbags":
		var sb_path := "res://assets/models/props/world/sandbags_a.glb"
		if ResourceLoader.exists(sb_path):
			var ps := load(sb_path) as PackedScene
			if ps != null:
				var inst := ps.instantiate() as Node3D
				if inst != null:
					inst.scale = Vector3.ONE * 0.76
					holder.add_child(inst)
					return holder
		var sb_mat := MaterialLibrary.get_triplanar_material("sandbag", Color(0.76, 0.64, 0.44), 2.1)
		var cap := CapsuleMesh.new()
		cap.radius = 0.26; cap.height = 1.05
		for layer in range(2):
			for k in range(5):
				var mi := MeshInstance3D.new()
				mi.mesh = cap
				mi.material_override = sb_mat
				mi.position = Vector3((float(k) - 2.0) * 0.92 + float(layer) * 0.25, 0.18 + float(layer) * 0.28, 0.0)
				mi.rotation.z = PI * 0.5
				holder.add_child(mi)
		return holder
	var mat := MaterialLibrary.get_triplanar_material("wood", Color(0.62, 0.50, 0.36), 0.9) if prop_id == "crates" \
		else MaterialLibrary.get_triplanar_material("brick", Color(0.72, 0.62, 0.54), 0.6)
	for b in prop_shape(prop_id).get("boxes", []):
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = b[1]
		mi.mesh = bm
		mi.material_override = mat
		mi.position = b[0]
		holder.add_child(mi)
	return holder


func _spawn_prop(prop_id: String, pos: Vector3, yaw: float) -> Node3D:
	var shape := prop_shape(prop_id)
	if shape.is_empty():
		push_error("[Sandbox] Unknown prop id '%s'" % prop_id)
		return null
	var holder := prop_model(prop_id)
	holder.position = Vector3(pos.x, battle.terrain.h(pos), pos.z)
	holder.rotation.y = yaw
	_props_root.add_child(holder)
	_make_solid(holder, shape["boxes"], shape["low"])
	return holder
