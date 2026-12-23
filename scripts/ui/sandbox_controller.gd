class_name SandboxController
extends CanvasLayer
## In-Game Sandbox Placement Controller (Print 3 reference):
## - Left dark frosted-glass palette: BLUE (Your Army), RED (Enemy Army), PROPS (Sandbags, Ammo Crates)
## - Ground 3D placement ring following cursor on terrain (blue / red / amber)
## - LMB places selected squad, tank, or 3D prop; R rotates prop; RMB clears brush
## - Bottom translucent dock: BLUE | RED | PROPS | START > / PAUSE

## Only props verified working in-game (non-functional houses/trees/craters removed).
const PROP_CARDS := [
	{"id": "sandbags", "label": "SANDBAGS"},
	{"id": "crates", "label": "AMMO CRATES"},
	{"id": "wall", "label": "LOW WALL"},
	{"id": "high_wall", "label": "HIGH WALL"},
	{"id": "window_wall", "label": "WINDOW WALL"},
]

var battle = null
var _active_tab := "blue"  # "blue" | "red" | "props"
var _selected_id := "rifle_sq"
var _place_yaw := 0.0
var _blue_roster: Dictionary = {}
var _red_roster: Dictionary = {}
var _blue_placed := 0
var _red_placed := 0
var _props_root: Node3D = null

var _ring_mesh: MeshInstance3D = null
var _ring_mat: StandardMaterial3D = null
var _ring_pos := Vector3.ZERO
var _ring_valid := false

var _left_panel: PanelContainer
var _tab_title: Label
var _roster_grid: GridContainer
var _status_lbl: Label
var _start_btn: Button
var _dock_btns: Dictionary = {}
var _card_btns: Dictionary = {}
var _card_badges: Dictionary = {}
var _shot_dir := ""
var _shot_frames := 0


func setup(b) -> void:
	battle = b
	layer = 18
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot-dir="):
			_shot_dir = a.get_slice("=", 1)
	var sb: Dictionary = Settings.battle
	_blue_roster = (sb.get("blue_roster", {"rifle_sq": 2, "mg_team": 1, "pz4": 1}) as Dictionary).duplicate(true)
	_red_roster = (sb.get("red_roster", {"rifle_sq": 2, "smg_sq": 1, "t34": 1}) as Dictionary).duplicate(true)

	_props_root = Node3D.new()
	_props_root.name = "SandboxProps"
	battle.world_root.add_child(_props_root)

	_build_ground_ring()
	_build_ui()
	_switch_tab("blue")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sandbox-tab="):
			_switch_tab(a.get_slice("=", 1))
	# Start paused in deployment phase so the player can freely place armies & props first
	battle.get_tree().paused = true
	_refresh_start_btn()


func _build_ground_ring() -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = 4.6
	torus.outer_radius = 5.15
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
	_left_panel = UiKit.panel(0.80)
	_left_panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_left_panel.offset_left = 18
	_left_panel.offset_top = -310
	_left_panel.offset_right = 298
	_left_panel.offset_bottom = 310
	_left_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(_left_panel)

	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	_left_panel.add_child(lv)

	var top_r := HBoxContainer.new()
	lv.add_child(top_r)
	_tab_title = UiKit.label("BLUE · TO PLACE", 13, Color(0.36, 0.72, 1.0), true)
	_tab_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_r.add_child(_tab_title)
	top_r.add_child(UiKit.label("SANDBOX", 10, UiKit.C_DIM, true))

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

	var tip := UiKit.label("LMB: Place   ·   R: Rotate\nRMB: Clear brush   ·   SPACE: Pause", 10, UiKit.C_DIM, true)
	lv.add_child(tip)

	# --- BOTTOM TRANSLUCENT DOCK (BLUE | RED | PROPS | START >) ---
	var dock := UiKit.panel(0.82)
	dock.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	dock.offset_left = 340
	dock.offset_right = -340
	dock.offset_top = -84
	dock.offset_bottom = -16
	dock.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dock)

	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 4)
	dock.add_child(dv)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	dv.add_child(row)

	for tspec in [
		["blue", "BLUE ARMY", Color(0.36, 0.72, 1.0)],
		["red", "RED ARMY", Color(0.95, 0.36, 0.28)],
		["props", "PROPS / BUILD", UiKit.C_ACCENT],
	]:
		var tid: String = tspec[0]
		var tb := UiKit.button(tspec[1], 12, 118.0)
		tb.alignment = HORIZONTAL_ALIGNMENT_CENTER
		tb.custom_minimum_size = Vector2(118, 32)
		tb.pressed.connect(func(): _switch_tab(tid))
		row.add_child(tb)
		_dock_btns[tid] = tb

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)

	_start_btn = UiKit.accent_button("START  >", 14, 136.0)
	_start_btn.custom_minimum_size = Vector2(136, 34)
	_start_btn.pressed.connect(_toggle_battle_pause)
	row.add_child(_start_btn)

	_status_lbl = UiKit.label("Click the ground to place BLUE units", 11, UiKit.C_DIM, true)
	dv.add_child(_status_lbl)


func _switch_tab(tab_id: String) -> void:
	_active_tab = tab_id
	for c in _roster_grid.get_children():
		c.queue_free()
	_card_btns.clear()
	_card_badges.clear()

	if tab_id == "blue":
		_tab_title.text = "BLUE · YOUR ARMY"
		_tab_title.add_theme_color_override("font_color", Color(0.36, 0.72, 1.0))
		_ring_mat.albedo_color = Color(0.32, 0.72, 1.0, 0.80)
		_populate_unit_cards(_blue_roster)
	elif tab_id == "red":
		_tab_title.text = "RED · ENEMY ARMY"
		_tab_title.add_theme_color_override("font_color", Color(0.95, 0.36, 0.28))
		_ring_mat.albedo_color = Color(0.95, 0.34, 0.26, 0.80)
		_populate_unit_cards(_red_roster)
	else:
		_tab_title.text = "PROPS & FORTIFICATIONS"
		_tab_title.add_theme_color_override("font_color", UiKit.C_ACCENT)
		_ring_mat.albedo_color = Color(0.92, 0.68, 0.26, 0.82)
		_populate_prop_cards()

	_update_status()


func _populate_unit_cards(roster: Dictionary) -> void:
	var all_cards: Array = []
	for c in SandboxSetupPage.INFANTRY_CARDS:
		all_cards.append(c)
	for c in SandboxSetupPage.VEHICLE_CARDS:
		all_cards.append(c)
	var first_sel := ""
	for cdef in all_cards:
		var cid: String = str(cdef["id"])
		var cnt := int(roster.get(cid, 0))
		if first_sel == "" and cnt > 0:
			first_sel = cid
		var b := _make_palette_card(cid, str(cdef["label"]), str(cdef.get("thumb", "")), cnt)
		_roster_grid.add_child(b)
	_selected_id = first_sel if first_sel != "" else "rifle_sq"
	_highlight_selected()


func _populate_prop_cards() -> void:
	for pdef in PROP_CARDS:
		var pid: String = str(pdef["id"])
		var b := _make_palette_card(pid, str(pdef["label"]), "", -1)
		_roster_grid.add_child(b)
	_selected_id = "sandbags"
	_highlight_selected()


func _make_palette_card(cid: String, label_txt: String, thumb_path: String, count: int) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(82, 74)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	if thumb_path != "" and ResourceLoader.exists(thumb_path):
		var tr := TextureRect.new()
		tr.texture = load(thumb_path)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.offset_left = 4; tr.offset_right = -4; tr.offset_top = 4; tr.offset_bottom = -18
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(tr)

	var lbl := UiKit.label(label_txt, 8, UiKit.C_TEXT, true)
	lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	lbl.offset_top = -17; lbl.offset_bottom = -2
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(lbl)

	var badge := UiKit.label(str(count) if count > 0 else ("∞" if count < 0 else ""), 12, Color(1.0, 0.96, 0.85), true)
	badge.set_anchors_preset(Control.PRESET_TOP_LEFT)
	badge.offset_left = 5; badge.offset_top = 2
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(badge)

	b.pressed.connect(func():
		_selected_id = cid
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


func _update_status() -> void:
	if _status_lbl == null:
		return
	if _selected_id == "":
		_status_lbl.text = "Select a unit or prop on the left panel · BLUE placed: %d · RED placed: %d" % [_blue_placed, _red_placed]
	else:
		_status_lbl.text = "Click ground to place [%s] (%s) · R to rotate · BLUE: %d · RED: %d" % [
			_selected_id.to_upper(), _active_tab.to_upper(), _blue_placed, _red_placed
		]


func _toggle_battle_pause() -> void:
	battle.get_tree().paused = not battle.get_tree().paused
	_refresh_start_btn()


func _refresh_start_btn() -> void:
	if _start_btn == null or battle == null:
		return
	_start_btn.text = "START  >" if battle.get_tree().paused else "PAUSE  ||"


## Placing by hand on or off: palettes, ground ring and clicks (Dev Mode turns it off).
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
	if _selected_id == "":
		_ring_mesh.visible = false
		_ring_valid = false
		return
	var vp: Viewport = battle.get_viewport()
	if vp == null:
		return
	var mpos: Vector2 = vp.get_mouse_position()
	# Hide ring when hovering over left panel or bottom dock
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
	# Refine once against actual terrain height for steep hills
	var hy: float = battle.terrain.h(p)
	var t2 := (hy - ro.y) / rd.y
	if t2 > 0.0 and t2 < 2000.0:
		p = ro + rd * t2
	return p


func _unhandled_input(event: InputEvent) -> void:
	if battle == null:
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
		_spawn_prop(_selected_id, pos, _place_yaw)
		return
	var team: int = battle.player_team if _active_tab == "blue" else (1 - battle.player_team)
	var roster := _blue_roster if _active_tab == "blue" else _red_roster
	var is_veh := false
	for v in SandboxSetupPage.VEHICLE_CARDS:
		if str(v["id"]) == _selected_id:
			is_veh = true; break
	if is_veh:
		battle.spawn_sandbox_tank(team, _selected_id, pos, _place_yaw)
	else:
		battle.spawn_sandbox_squad(team, _selected_id, pos)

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


## Places a prop from code (Dev Mode scenarios).
func spawn_prop(prop_id: String, pos: Vector3, yaw: float) -> Node3D:
	return _spawn_prop(prop_id, pos, yaw)


## Makes a prop real: it stops bullets, blocks the way and gives cover.
## boxes: [centre, size] in the prop's own space. low: soldiers can climb over it.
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
		# The grid only knows axis-aligned boxes: use the extent of the turned one.
		var wc: Vector3 = holder.global_transform * c
		var cy := absf(cos(holder.rotation.y))
		var sy := absf(sin(holder.rotation.y))
		var ws := Vector3(size.x * cy + size.z * sy, size.y, size.x * sy + size.z * cy)
		if low:
			battle.grid.vault_box(wc, ws)
			battle.grid.soft_box(wc, ws, 1)
		else:
			battle.grid.block_box(wc, ws)
		cells.append([wc, ws])
	holder.set_meta("cells", cells)
	holder.set_meta("low", low)
	holder.set_meta("reach", reach)
	# Rays only see the new shapes after a physics step.
	await get_tree().physics_frame
	await get_tree().physics_frame
	if is_instance_valid(holder):
		battle.cover.rebuild_area(battle._space, battle.grid, battle.terrain, holder.global_position, reach + 2.0)


## Takes every placed prop away and gives the ground, paths and cover back.
func clear_props(areas: Array = []) -> void:
	await remove_props(_props_root.get_children(), areas)


## areas: more ground [centre, radius] whose cover changed along with these props.
func remove_props(holders: Array, areas: Array = []) -> void:
	for h in holders:
		if h.has_meta("cells"):
			for c in h.get_meta("cells"):
				if h.get_meta("low"):
					battle.grid.unvault_box(c[0], c[1])
					battle.grid.soft_box(c[0], c[1], -1)
				else:
					battle.grid.unblock_box(c[0], c[1])
			areas.append([h.global_position, float(h.get_meta("reach")) + 2.0])
		h.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame
	for a in areas:
		battle.cover.rebuild_area(battle._space, battle.grid, battle.terrain, a[0], a[1])


## Plain masonry pieces: [centre, size] boxes that are both what is seen and what is solid.
const WALLS := {
	"wall": {"low": true, "boxes": [[Vector3(0, 0.425, 0), Vector3(4.6, 0.85, 0.4)]]},
	"high_wall": {"low": false, "boxes": [[Vector3(0, 1.1, 0), Vector3(2.4, 2.2, 0.35)]]},
	"window_wall": {"low": false, "boxes": [[Vector3(-1.3, 1.1, 0), Vector3(1.4, 2.2, 0.35)], [Vector3(1.3, 1.1, 0), Vector3(1.4, 2.2, 0.35)],
		[Vector3(0, 0.35, 0), Vector3(1.2, 0.7, 0.35)], [Vector3(0, 1.8, 0), Vector3(1.2, 0.8, 0.35)]]},
}


## The solid part of a prop in its own space: {"low": can be climbed over, "boxes": [[centre, size]]}.
static func prop_shape(prop_id: String) -> Dictionary:
	if WALLS.has(prop_id):
		return WALLS[prop_id]
	if prop_id == "sandbags":
		var bags: Array = []
		for k in range(5):
			bags.append([Vector3((float(k) - 2.0) * 0.92 + 0.12, 0.36, 0.0), Vector3(1.0, 0.72, 0.5)])
		return {"low": true, "boxes": bags}
	if prop_id == "crates":
		return {"low": false, "boxes": [[Vector3(-0.6, 0.45, 0.0), Vector3(1.1, 0.85, 0.75)],
			[Vector3(0.6, 0.45, 0.2), Vector3(1.1, 0.85, 0.75)], [Vector3(0.0, 1.25, 0.1), Vector3(1.1, 0.85, 0.75)]]}
	return {}


## Only what is seen of a prop: for the battlefield, the ghost under the mouse and the preview.
static func prop_model(prop_id: String) -> Node3D:
	var holder := Node3D.new()
	if prop_id == "sandbags":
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
