class_name DevBuild
extends Node3D
## Dev Mode scene editor. The scene is a list of items (props, squads, tanks); everything on the
## field is made from that list, so undo, duplicate and RESET only swap or replay the list.
## - ghost under the mouse in real size (green fits, red does not), turning 3D view in the panel
## - squads: ghost of the formation, data card, view and fire range on the ground
## - click a placed thing to move, turn, duplicate or delete it

const SoldierModel := preload("res://scripts/units/soldier_model.gd")
const TankModel := preload("res://scripts/vehicles/tank_model.gd")

const TURN := PI / 12.0
const AIM_DRAG_M := 1.2  # press and drag this far to point a new thing somewhere
const SNAP_M := 4.0
const OVERLAP_M := 0.3
const UNDO_MAX := 100
const C_OK := Color(0.30, 1.0, 0.42)
const C_BAD := Color(1.0, 0.22, 0.16)
const C_SEL := Color(1.0, 0.78, 0.25)
const C_VIEW := Color(0.40, 0.80, 1.0)
const C_FIRE := Color(1.0, 0.50, 0.25)

## "plan" is what the material will do once bullets go through things; today everything stops them.
const PROP_INFO := {
	"sandbags": {"mat": "Sand", "plan": "stops rifle and MG"},
	"crates": {"mat": "Wood planks", "plan": "rifle and MG go through"},
	"wall": {"mat": "Brick", "plan": "stops rifle and MG"},
	"high_wall": {"mat": "Brick", "plan": "stops rifle and MG"},
	"window_wall": {"mat": "Brick, open window", "plan": "stops rifle and MG, not through the window"},
}


## Stands in for a soldier when only his place in the formation matters.
class Dummy extends RefCounted:
	var role := ""


var battle
var items: Array = []      # {uid, kind: prop|squad|tank, what, team, pos, yaw, seed, hold, lead}
var selection: Array = []  # uids
var editing := true        # mouse edits the scene; otherwise it gives orders as in a normal battle
var live := false          # the battle has run since the scene was laid out

var _nodes := {}           # uid -> {"prop": node} | {"men": [soldiers], "sq": n} | {"tank": node}
var _own_cells := {}
var _undo: Array = []
var _redo: Array = []
var _next_uid := 1
var _dirty := false        # the field shows something else (a scenario): the list must be laid out again
var _busy := false

var _tab := "props"
var _what := {"blue": "rifle_sq", "red": "rifle_sq", "props": "sandbags"}
var _yaw := {"blue": -PI * 0.5, "red": PI * 0.5, "props": PI * 0.5}
var _brush: Array = []     # items relative to the mouse: "pos" is the offset, "yaw" the turn
var _brush_yaw := 0.0
var _brush_mode := ""      # "new" (from the cards), "copy", "move"
var _ghosts: Array = []    # one node per brush item
var _placed: Array = []    # brush as it would land now: [{item, ok}]
var _dummies: Array = []

var _anchor := Vector3.ZERO
var _over_ground := false
var _pressing := false
var _press_at := Vector3.ZERO
var _press_px := Vector2.ZERO
var _press_item := false
var _boxing := false
var _snapped := false

var _lines := ImmediateMesh.new()
var _mat_ok: StandardMaterial3D
var _mat_bad: StandardMaterial3D

var _cards: GridContainer
var _tab_btns := {}
var _mode_btns := {}
var _info: Label
var _view: SubViewportContainer
var _view_pivot: Node3D
var _view_cam: Camera3D
var _view_size := 3.0
var _view_zoom := 1.0
var _view_key := ""
var _view_turning := false
var _box_rect: ReferenceRect


func setup(b) -> void:
	battle = b
	process_mode = Node.PROCESS_MODE_ALWAYS
	_mat_ok = _ghost_mat(C_OK)
	_mat_bad = _ghost_mat(C_BAD)
	var mi := MeshInstance3D.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = true
	mi.mesh = _lines
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-2000, -200, -2000), Vector3(4000, 400, 4000))
	add_child(mi)


func _ghost_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(c, 0.5)
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 0.35
	return m


# ---------------------------------------------------------------- the list

func _item(kind: String, what: String, team: int, pos: Vector3, yaw: float) -> Dictionary:
	_next_uid += 1
	return {"uid": _next_uid, "kind": kind, "what": what, "team": team, "pos": pos, "yaw": wrapf(yaw, -PI, PI),
		"seed": randi() % 100000, "hold": false, "lead": team != battle.player_team}


func find_item(uid: int) -> Dictionary:
	for it in items:
		if it["uid"] == uid:
			return it
	return {}


## Every change to the scene goes through here.
func commit(next: Array) -> void:
	if _busy or battle.dev.scenarios.running:
		return
	_undo.append(items)
	if _undo.size() > UNDO_MAX:
		_undo.pop_front()
	_redo.clear()
	await _apply(next)


func undo() -> void:
	if not _busy and not _undo.is_empty() and not battle.dev.scenarios.running:
		_redo.append(items)
		await _apply(_undo.pop_back())


func redo() -> void:
	if not _busy and not _redo.is_empty() and not battle.dev.scenarios.running:
		_undo.append(items)
		await _apply(_redo.pop_back())


## Puts the scene back as it was built, paused, whatever the battle did to it.
func reset() -> void:
	if _busy or battle.dev.scenarios.running:
		return
	_dirty = true
	await _apply(items)
	set_editing(true)


## Shows a scenario and takes it over as the scene, so RESET and the editor work on it.
func watch(id: String) -> void:
	if _busy or battle.dev.scenarios.running:
		return
	_undo.append(items)
	_redo.clear()
	_drop_brush()
	selection.clear()
	_busy = true
	await battle.dev.scenarios.place(id)
	_busy = false
	var d := DevScenarios.find(id)
	items = []
	for p in d["props"]:
		items.append(_item("prop", p[0], 0, Vector3(p[1], 0.0, p[2]), deg_to_rad(p[3])))
	for team in range(2):
		for u in d["blue" if team == 0 else "red"]:
			var it := _item("squad", u[0], team, Vector3(u[1], 0.0, u[2]), -PI * 0.5 if team == 0 else PI * 0.5)
			it["hold"] = team == 1
			it["lead"] = team == 0 and d.get("advance", false)
			items.append(it)
	_dirty = true
	set_editing(false)


## Somebody else emptied the field (a scenario is taking it).
func on_field_cleared() -> void:
	_nodes.clear()
	_own_cells.clear()
	_dirty = true


func _apply(next: Array) -> void:
	_busy = true
	if _dirty:
		get_tree().paused = true
		await battle.dev.scenarios.clear_field()
		items = []
		live = false
	var had := {}
	for it in items:
		had[it["uid"]] = it
	var fresh: Array = []
	for it in next:
		if had.get(it["uid"]) != it:
			fresh.append(it)
		else:
			had.erase(it["uid"])
	await _remove(had.keys())
	for it in fresh:
		if it["kind"] == "prop":
			_nodes[it["uid"]] = {"prop": battle.sandbox_ctrl.spawn_prop(it["what"], it["pos"], it["yaw"])}
	for it in fresh:
		if it["kind"] == "squad":
			_spawn_squad(it)
		elif it["kind"] == "tank":
			_spawn_tank(it)
	items = next
	_dirty = false
	_own_cells.clear()
	for it in items:
		if it["kind"] == "prop":
			for c in _nodes[it["uid"]]["prop"].get_meta("cells"):
				for cell in battle.grid.box_cells(c[0], c[1]):
					_own_cells[cell] = true
	selection = selection.filter(func(u): return not find_item(u).is_empty())
	_busy = false
	refresh_info()


static func dir_of(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func _spawn_squad(it: Dictionary) -> void:
	seed(it["seed"])  # the same men come back after RESET and undo
	battle._used_names = [{}, {}]
	var sq: int = battle.spawn_sandbox_squad(it["team"], it["what"], it["pos"], dir_of(it["yaw"]), it["seed"])
	randomize()
	var men: Array = battle.soldiers.filter(func(s): return s.team == it["team"] and s.squad_id == sq)
	for s in men:
		s.hold_position = it["hold"]
	battle.commanders = battle.commanders.filter(func(c): return c.team != it["team"] or c.squad != sq)
	if it["lead"]:
		battle.commanders.append(battle.Commander.new(battle, it["team"], sq))
	_nodes[it["uid"]] = {"men": men, "sq": sq}


func _spawn_tank(it: Dictionary) -> void:
	seed(it["seed"])
	var t = battle.spawn_sandbox_tank(it["team"], it["what"], it["pos"], it["yaw"])
	randomize()
	t.heading = it["yaw"]
	t._align(1.0)
	_nodes[it["uid"]] = {"tank": t}


func _remove(uids: Array) -> void:
	var props: Array = []
	var units: Array = []
	for u in uids:
		var n: Dictionary = _nodes.get(u, {})
		_nodes.erase(u)
		if n.has("prop"):
			props.append(n["prop"])
		units.append_array(n.get("men", []))
		if n.has("tank"):
			units.append(n["tank"])
		if n.has("sq"):
			var team: int = find_item(u)["team"]
			battle.commanders = battle.commanders.filter(func(c): return c.team != team or c.squad != n["sq"])
	units = units.filter(func(x): return is_instance_valid(x))
	var wrecks: Array = battle.open_wreck_ground(units.filter(func(x): return x.has_meta("wreck")))
	if not units.is_empty():
		battle._select(battle.selected.filter(func(x): return not units.has(x)), false)
		for x in units:
			battle.soldiers.erase(x)
			battle.tanks.erase(x)
			for t in range(2):
				for d in [battle.visible_to[t], battle.visible_tanks[t], battle.last_known[t], battle.tank_spotted[t]]:
					d.erase(x)
		for o in battle.soldiers + battle.tanks + battle.commanders:
			_forget(o, units)
		for x in units:
			x.queue_free()
	if not props.is_empty() or not wrecks.is_empty():
		await battle.sandbox_ctrl.remove_props(props, wrecks)


## Clears what `o` remembers about units that are about to disappear.
func _forget(o: Object, gone: Array) -> void:
	for p in o.get_property_list():
		if not (p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var v = o.get(p["name"])
		if v is Object:
			if gone.has(v):
				o.set(p["name"], null)
		elif v is Dictionary:
			for g in gone:
				v.erase(g)
		elif v is Array and not v.is_typed():
			for g in gone:
				v.erase(g)


# ---------------------------------------------------------------- what fits where

## Footprint on the ground: centre, half sizes and turn.
func _foot(it: Dictionary) -> Dictionary:
	var a := Vector2.ZERO
	var b := Vector2.ZERO
	var h := 2.4
	if it["kind"] == "tank":
		var d: Dictionary = battle.vehicle_defs[it["what"]]
		b = Vector2(d["width"], d["length"]) * 0.5 * WorldMetrics.VEHICLE_SCALE
		a = -b
	else:
		a = Vector2(INF, INF)
		b = -a
		h = 0.0
		for box in SandboxController.prop_shape(it["what"])["boxes"]:
			var c: Vector3 = box[0]
			var s: Vector3 = box[1] * 0.5
			a = a.min(Vector2(c.x - s.x, c.z - s.z))
			b = b.max(Vector2(c.x + s.x, c.z + s.z))
			h = maxf(h, c.y + s.y)
	var mid := (a + b) * 0.5
	var yaw: float = it["yaw"]
	var ux := Vector2(cos(yaw), -sin(yaw))
	var uz := Vector2(sin(yaw), cos(yaw))
	return {"c": Vector2(it["pos"].x, it["pos"].z) + ux * mid.x + uz * mid.y, "hx": (b.x - a.x) * 0.5, "hz": (b.y - a.y) * 0.5, "ux": ux, "uz": uz, "h": h}


## How deep two footprints are inside each other, in metres (0 = apart).
static func overlap(p: Dictionary, q: Dictionary) -> float:
	var best := INF
	var d: Vector2 = q["c"] - p["c"]
	for ax in [p["ux"], p["uz"], q["ux"], q["uz"]]:
		var r := 0.0
		for f in [p, q]:
			r += absf(ax.dot(f["ux"])) * f["hx"] + absf(ax.dot(f["uz"])) * f["hz"]
		best = minf(best, r - absf(d.dot(ax)))
	return maxf(best, 0.0)


static func inside(f: Dictionary, p: Vector3, grow: float) -> bool:
	var d := Vector2(p.x, p.z) - (f["c"] as Vector2)
	return absf(d.dot(f["ux"])) < f["hx"] + grow and absf(d.dot(f["uz"])) < f["hz"] + grow


func _in_map(p: Vector3) -> bool:
	var lim: float = battle.terrain.HALF - 3.0
	return absf(p.x) < lim and absf(p.z) < lim


func _taken(cell: Vector2i) -> bool:
	if _own_cells.has(cell):
		return false
	return not battle.grid.in_bounds(cell) or battle.grid.astar.is_point_solid(cell) or battle.grid.is_vault(cell)


## skip: uids that are being moved and so are not in the way.
func fits(it: Dictionary, skip: Array = []) -> bool:
	if not _in_map(it["pos"]):
		return false
	if it["kind"] == "squad":
		if not battle.grid.is_walkable_world(it["pos"]) and not _own_cells.has(battle.grid.world_to_cell(it["pos"])):
			return false
		for o in items:
			if o["kind"] != "squad" and not skip.has(o["uid"]) and inside(_foot(o), it["pos"], 0.0):
				return false
		return true
	var f := _foot(it)
	for x in range(ceili(f["hx"] * 2.0) + 1):
		for z in range(ceili(f["hz"] * 2.0) + 1):
			var p: Vector2 = f["c"] + f["ux"] * lerpf(-f["hx"], f["hx"], float(x) / ceili(f["hx"] * 2.0)) + f["uz"] * lerpf(-f["hz"], f["hz"], float(z) / ceili(f["hz"] * 2.0))
			if _taken(battle.grid.world_to_cell(Vector3(p.x, 0.0, p.y))):
				return false
	for o in items:
		if o["uid"] != it["uid"] and not skip.has(o["uid"]) and o["kind"] != "squad" and overlap(f, _foot(o)) > OVERLAP_M:
			return false
	for u in _nodes:
		if skip.has(u) or u == it["uid"]:
			continue
		for s in _nodes[u].get("men", []):
			if is_instance_valid(s) and s.is_alive() and inside(f, s.global_position, 0.2):
				return false
	return true


## Magnet: puts the end of a prop against the nearest end of another one, straight or at a right angle.
func snap(it: Dictionary) -> Dictionary:
	var best := SNAP_M
	var out := it
	_snapped = false
	var mouse := Vector2(it["pos"].x, it["pos"].z)
	var me := _foot(it)
	for o in items:
		if o["kind"] != "prop":
			continue
		var f := _foot(o)
		for side in [-1.0, 1.0]:
			var dir: Vector2 = f["ux"] * side
			var tip: Vector2 = f["c"] + dir * f["hx"]
			var reach := mouse.distance_to(tip) - minf(me["hx"], SNAP_M)
			if reach > best:
				continue
			best = reach
			var quarter := int(roundf((it["yaw"] - o["yaw"]) / (PI * 0.5)))
			var c: Vector2 = tip + dir * me["hx"]
			if quarter % 2 != 0:
				var across: Vector2 = f["uz"] * (1.0 if (mouse - tip).dot(f["uz"]) >= 0.0 else -1.0)
				c = tip - dir * me["hz"] + across * (me["hx"] + f["hz"])
			out = it.duplicate()
			out["yaw"] = wrapf(o["yaw"] + quarter * PI * 0.5, -PI, PI)
			# From the middle of the footprint back to the prop's own origin.
			out["pos"] = Vector3(0, 0, 0)
			var off: Vector2 = _foot(out)["c"]
			out["pos"] = Vector3(c.x - off.x, 0.0, c.y - off.y)
			_snapped = true
	return out


# ---------------------------------------------------------------- brush and ghost

func set_tab(tab: String) -> void:
	_tab = tab
	_fill_cards()
	pick(_what[tab])


## Takes a card in hand.
func pick(what: String) -> void:
	_what[_tab] = what
	selection.clear()
	var team: int = 0
	if _tab != "props":
		team = battle.player_team if _tab == "blue" else 1 - battle.player_team
	var kind := "prop" if _tab == "props" else ("tank" if battle.vehicle_defs.has(what) else "squad")
	_brush_yaw = _yaw[_tab]
	_take([_item(kind, what, team, Vector3.ZERO, 0.0)], "new")
	_mark_cards()
	refresh_info()


func _take(list: Array, mode: String) -> void:
	_drop_brush()
	_brush = list
	_brush_mode = mode
	for it in list:
		var g := _model_of(it, self)
		_paint(g, _mat_ok)
		g.visible = false
		_ghosts.append(g)


func _drop_brush() -> void:
	for g in _ghosts:
		g.queue_free()
	_ghosts.clear()
	_brush = []
	_brush_mode = ""
	_placed = []
	_pressing = false


## The model of an item under `parent`, standing at its own origin; squads have one child per man.
func _model_of(it: Dictionary, parent: Node) -> Node3D:
	if it["kind"] == "prop":
		var prop := SandboxController.prop_model(it["what"])
		parent.add_child(prop)
		return prop
	var f: Dictionary = battle.factions[battle.FACTION_IDS[it["team"]]]
	if it["kind"] == "tank":
		var holder := Node3D.new()
		parent.add_child(holder)
		var tm = TankModel.new()
		tm.height_fn = func(p: Vector3) -> float: return battle.terrain.h(p)
		tm.scale = Vector3.ONE * 0.78
		holder.add_child(tm)
		tm.build(battle.vehicle_defs[it["what"]], f, 100)
		return holder
	var sq := Node3D.new()
	parent.add_child(sq)
	var i := 0
	for slot in battle.sandbox_squad(it["team"], it["what"])["slots"]:
		var w: Dictionary = battle.weapons[slot["weapon"]]
		var man = SoldierModel.new()
		man.height_fn = func(_x: float, _z: float) -> float: return 0.0
		sq.add_child(man)
		man.build(f, String(w["type"]), slot["role"], {"weapon_name": String(w["name"]), "rank": "private", "seed": it["seed"] + i})
		i += 1
	return sq


## Gives soldiers their standing pose; they need to be in the tree and near a camera for it.
func _pose(g: Node3D, gun := "carry") -> void:
	SoldierModel._cam_frame = -1
	for man in g.get_children():
		if man is SoldierModel:
			for k in range(12):
				man.animate(1.0 / 30.0, {"pose": "stand", "gun": gun})
	SoldierModel._cam_frame = -1


func _paint(n: Node, m: Material) -> void:
	if n is GeometryInstance3D:
		n.material_override = m
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_paint(c, m)


## Men's places for a squad item.
func spots_of(it: Dictionary) -> Array:
	var n: int = battle.sandbox_squad(it["team"], it["what"])["slots"].size()
	while _dummies.size() < n:
		_dummies.append(Dummy.new())
	var men := _dummies.slice(0, n)
	var form: int = it["seed"]
	var spots: Dictionary = battle.squad_spots(men, it["pos"], dir_of(it["yaw"]), FormationManager.choose_contextual("", false, false, form), form * 997 + it["team"] * 31 + 1941)
	return men.map(func(m): return spots[m])


func _update_brush() -> void:
	_placed = []
	_snapped = false
	var show: bool = editing and _over_ground and not _busy
	var at := _press_at if _pressing and _brush_mode == "new" else _anchor
	for i in range(_brush.size()):
		var it: Dictionary = _brush[i].duplicate()
		it["pos"] = at + (it["pos"] as Vector3).rotated(Vector3.UP, _brush_yaw)
		it["pos"].y = 0.0
		it["yaw"] = wrapf(it["yaw"] + _brush_yaw, -PI, PI)
		if _brush.size() == 1 and it["kind"] == "prop" and Input.is_key_pressed(KEY_CTRL):
			it = snap(it)
		var ok := fits(it, _brush.map(func(b): return b["uid"]) if _brush_mode == "move" else [])
		_placed.append({"item": it, "ok": ok})
		var g: Node3D = _ghosts[i]
		if g.visible != show:
			g.visible = show
		if not show:
			continue
		if g.get_meta("ok", true) != ok:
			g.set_meta("ok", ok)
			_paint(g, _mat_ok if ok else _mat_bad)
		if it["kind"] == "squad":
			var spots := spots_of(it)
			for k in range(spots.size()):
				var man: Node3D = g.get_child(k)
				man.global_position = spots[k]["pos"]
				var w: Vector3 = spots[k]["watch"]
				man.rotation.y = atan2(-w.x, -w.z)
			if not g.has_meta("posed"):
				g.set_meta("posed", true)
				_pose(g)
				_paint(g, _mat_ok if ok else _mat_bad)
		else:
			g.global_position = Vector3(it["pos"].x, battle.terrain.h(it["pos"]), it["pos"].z)
			g.rotation.y = it["yaw"]


## Puts down what is in hand. Returns false when something does not fit.
func drop() -> bool:
	if _placed.is_empty() or not _placed.all(func(p): return p["ok"]):
		battle.hud.flash("Does not fit here")
		return false
	var next := items.duplicate()
	var landed: Array = []
	for p in _placed:
		var it: Dictionary = p["item"].duplicate()
		if _brush_mode == "move":
			for i in range(next.size()):
				if next[i]["uid"] == it["uid"]:
					next[i] = it
		else:
			_next_uid += 1
			it["uid"] = _next_uid
			next.append(it)
		landed.append(it["uid"])
	if _brush_mode == "new":
		_brush[0]["seed"] = randi() % 100000  # the next squad is made of other men
	else:
		_drop_brush()
		selection = landed
	_pressing = false
	await commit(next)
	return true


func duplicate_selection() -> void:
	if selection.is_empty():
		return
	var list: Array = _relative(selection)
	for it in list:
		it["seed"] = randi() % 100000
	_brush_yaw = 0.0
	_take(list, "copy")


func delete_selection() -> void:
	if selection.is_empty():
		return
	var gone := selection.duplicate()
	selection.clear()
	await commit(items.filter(func(it): return not gone.has(it["uid"])))


func turn(angle: float) -> void:
	if not _brush.is_empty():
		_brush_yaw = wrapf(_brush_yaw + angle, -PI, PI)
		if _brush_mode == "new":
			_yaw[_tab] = _brush_yaw
		return
	if selection.is_empty():
		return
	var c := _middle(selection)
	var next: Array = []
	for it in items:
		if selection.has(it["uid"]):
			it = it.duplicate()
			it["pos"] = c + (it["pos"] - c).rotated(Vector3.UP, angle)
			it["yaw"] = wrapf(it["yaw"] + angle, -PI, PI)
			if not fits(it, selection):
				battle.hud.flash("Does not fit turned that way")
				return
		next.append(it)
	await commit(next)


func _middle(uids: Array) -> Vector3:
	var c := Vector3.ZERO
	for u in uids:
		c += find_item(u)["pos"]
	return Vector3(c.x, 0.0, c.z) / maxf(1.0, uids.size())


func _relative(uids: Array, from = null) -> Array:
	var c: Vector3 = _middle(uids) if from == null else from
	return uids.map(func(u):
		var it: Dictionary = find_item(u).duplicate()
		it["pos"] = Vector3(it["pos"].x - c.x, 0.0, it["pos"].z - c.z)
		return it)


func set_editing(on: bool) -> void:
	if on and _dirty and not _busy and not items.is_empty():
		reset()  # the field shows a running scenario: lay it out again first
		return
	editing = on
	_boxing = false
	if on:
		battle._select([], false)
	else:
		_drop_brush()
		selection.clear()
	_mark_cards()
	refresh_info()


# ---------------------------------------------------------------- mouse and keys

func _free_to_edit() -> bool:
	return editing and not _busy and battle.dev.visible and not battle.dev.scenarios.running


func _ground(px: Vector2) -> Variant:
	return battle.sandbox_ctrl._raycast_ground(px)


## The item under the mouse, 0 when there is none.
func item_at(px: Vector2) -> int:
	var cam: Camera3D = battle.get_viewport().get_camera_3d()
	var from := cam.project_ray_origin(px)
	var dir := cam.project_ray_normal(px)
	var best := 0
	var best_d := INF
	for it in items:
		var n: Dictionary = _nodes.get(it["uid"], {})
		if it["kind"] == "squad":
			for s in n.get("men", []):
				if not is_instance_valid(s) or not s.visible:
					continue
				var p: Vector3 = s.global_position
				if cam.is_position_behind(p):
					continue
				# Anywhere on the man, from his boots to his helmet.
				var feet := cam.unproject_position(p)
				var head := cam.unproject_position(p + Vector3.UP)
				if Geometry2D.get_closest_point_to_segment(px, feet, head).distance_to(px) > maxf(9.0, feet.distance_to(head) * 0.3):
					continue
				if from.distance_to(p) < best_d:
					best_d = from.distance_to(p)
					best = it["uid"]
			continue
		var node: Node3D = n.get("tank", n.get("prop"))
		if node == null or not is_instance_valid(node):
			continue
		var f := _foot(it)
		var c: Vector2 = f["c"]
		var tf := Transform3D(Basis(Vector3.UP, node.global_rotation.y), node.global_position if it["kind"] == "tank" else Vector3(c.x, node.global_position.y, c.y)).affine_inverse()
		var box := AABB(Vector3(-f["hx"], 0.0, -f["hz"]), Vector3(f["hx"] * 2.0, f["h"], f["hz"] * 2.0)).grow(0.1)
		var hit = box.intersects_ray(tf * from, tf.basis * dir)
		if hit != null and (tf * from).distance_to(hit) < best_d:
			best_d = (tf * from).distance_to(hit)
			best = it["uid"]
	return best


func _unhandled_input(event: InputEvent) -> void:
	if battle == null or not _free_to_edit():
		return
	if event is InputEventMouseMotion:
		_hover(event.position)
		if not _pressing:
			return
		if _brush_mode == "new":
			var d := _anchor - _press_at
			d.y = 0.0
			if d.length() > AIM_DRAG_M and not Input.is_key_pressed(KEY_CTRL):
				_brush_yaw = atan2(-d.x, -d.z)
				_yaw[_tab] = _brush_yaw
		elif _press_item and _brush.is_empty() and event.position.distance_to(_press_px) > 6.0:
			_brush_yaw = 0.0
			_take(_relative(selection, _press_at), "move")
			_pressing = true
		elif not _press_item and _brush.is_empty():
			_boxing = event.position.distance_to(_press_px) > 6.0
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventMouseButton) or not (event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]):
		return
	get_viewport().set_input_as_handled()
	_hover(event.position)
	if event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed:
			if not _brush.is_empty():
				_drop_brush()
				_mark_cards()
			else:
				selection.clear()
			_boxing = false
			_pressing = false
			refresh_info()
		return
	if event.pressed:
		_press(event.position, event.shift_pressed)
	elif _pressing:
		_release(event.position, event.shift_pressed)


func _hover(px: Vector2) -> void:
	var g = _ground(px)
	_over_ground = g is Vector3
	if _over_ground:
		_anchor = Vector3(g.x, 0.0, g.z)


func _press(px: Vector2, more: bool) -> void:
	if not _over_ground:
		return
	_pressing = true
	_press_at = _anchor
	_press_px = px
	if not _brush.is_empty():
		return
	var u := item_at(px)
	_press_item = u != 0
	if u == 0:
		if not more:
			selection.clear()
	elif more:
		if selection.has(u):
			selection.erase(u)
			_press_item = false
		else:
			selection.append(u)
	elif not selection.has(u):
		selection = [u]
	refresh_info()


func _release(px: Vector2, more: bool) -> void:
	_pressing = _brush_mode == "new"
	if not _brush.is_empty():
		_update_brush()
		var moving := _brush_mode == "move"
		_pressing = false
		if not await drop() and moving:
			_drop_brush()  # it stays where it was
		return
	if _boxing:
		_boxing = false
		if not more:
			selection.clear()
		var cam: Camera3D = battle.get_viewport().get_camera_3d()
		var r := Rect2(_press_px, px - _press_px).abs()
		for it in items:
			var p := Vector3(it["pos"].x, battle.terrain.h(it["pos"]) + 0.4, it["pos"].z)
			if not cam.is_position_behind(p) and r.has_point(cam.unproject_position(p)) and not selection.has(it["uid"]):
				selection.append(it["uid"])
		refresh_info()


## Shortcuts; returns true when the key was used.
func key(e: InputEventKey) -> bool:
	if e.ctrl_pressed:
		match e.keycode:
			KEY_Z:
				if e.shift_pressed: redo()
				else: undo()
			KEY_Y: redo()
			KEY_D: duplicate_selection()
			_: return false
		return true
	if e.keycode == KEY_R:  # also keeps the normal "restart the battle" key from throwing the scene away
		if _free_to_edit():
			turn(-TURN if e.shift_pressed else TURN)
		return true
	if not _free_to_edit():
		return false
	match e.keycode:
		KEY_DELETE, KEY_BACKSPACE: delete_selection()
		KEY_ESCAPE:
			if _brush.is_empty() and selection.is_empty():
				return false
			_drop_brush()
			selection.clear()
			_mark_cards()
			refresh_info()
		_: return false
	return true


# ---------------------------------------------------------------- drawing

func _process(delta: float) -> void:
	if battle == null or not battle.ready_done:
		return
	if not get_tree().paused and not _busy and not live:
		live = true
		if not battle.dev.scenarios.running and editing:
			set_editing(false)  # PLAY: the mouse goes back to giving orders
	var on := _free_to_edit()
	if on and battle.get_viewport().gui_get_hovered_control() != null and not _pressing:
		_over_ground = false
	if not _brush.is_empty():
		_update_brush()
	_draw_marks(on)
	_box_rect.visible = on and _boxing
	if _box_rect.visible:
		var r := Rect2(_press_px, battle.get_viewport().get_mouse_position() - _press_px).abs()
		_box_rect.position = r.position
		_box_rect.size = r.size
	if _view.is_visible_in_tree():
		if not _view_turning:
			_view_pivot.rotation.y += delta / maxf(Engine.time_scale, 0.01) * 0.6
		_view_cam.position = Vector3(0.0, 0.62, 1.0).normalized() * _view_size * 1.75 * _view_zoom + Vector3.UP * _view_size * 0.18
		_view_cam.look_at(Vector3.UP * _view_size * 0.18)


func _draw_marks(on: bool) -> void:
	_lines.clear_surfaces()
	if not on:
		return
	var tris: Array = []
	var w := clampf(battle.camera_rig.distance * 0.004, 0.03, 0.5)
	for u in selection:
		if _brush_mode == "move":
			break
		var it := find_item(u)
		if it.is_empty():
			continue
		_mark_item(tris, it, C_SEL, w)
		_ranges(tris, it, w)
	if _over_ground:
		for p in _placed:
			_mark_item(tris, p["item"], C_OK if p["ok"] else C_BAD, w)
			_ranges(tris, p["item"], w)
	if tris.is_empty():
		return
	_lines.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for t in tris:
		_lines.surface_set_color(t[1])
		_lines.surface_add_vertex(t[0])
	_lines.surface_end()


func _strip(out: Array, a: Vector2, b: Vector2, w: float, c: Color) -> void:
	var s := (b - a).normalized().orthogonal() * w
	var v: Array = []
	for p in [a - s, a + s, b + s, b - s]:
		v.append(Vector3(p.x, battle.terrain.height_at(p.x, p.y) + 0.06, p.y))
	for i in [0, 1, 2, 0, 2, 3]:
		out.append([v[i], c])


func _ring(out: Array, c: Vector2, r: float, w: float, col: Color, n: int) -> void:
	var a := c + Vector2(r, 0.0)
	for i in range(1, n + 1):
		var b := c + Vector2(r, 0.0).rotated(TAU * i / n)
		_strip(out, a, b, w, col)
		a = b


func _mark_item(out: Array, it: Dictionary, c: Color, w: float) -> void:
	var fwd := dir_of(it["yaw"])
	var f2 := Vector2(fwd.x, fwd.z)
	var mid := Vector2(it["pos"].x, it["pos"].z)
	var tip := 3.0
	if it["kind"] == "squad":
		var men: Array = _nodes.get(it["uid"], {}).get("men", [])
		if men.is_empty() or not _brush.is_empty():
			for s in spots_of(it):
				_ring(out, Vector2(s["pos"].x, s["pos"].z), 0.32, w * 0.6, c, 14)
		else:
			for s in men:
				if is_instance_valid(s) and s.visible:
					_ring(out, Vector2(s.global_position.x, s.global_position.z), 0.32, w * 0.6, c, 14)
	else:
		var f := _foot(it)
		var x: Vector2 = f["ux"] * (f["hx"] + 0.12)
		var z: Vector2 = f["uz"] * (f["hz"] + 0.12)
		mid = f["c"]
		var q := [mid - x - z, mid + x - z, mid + x + z, mid - x + z]
		for i in range(4):
			_strip(out, q[i], q[(i + 1) % 4], w, c)
		if it["kind"] == "prop":
			return
		tip = f["hz"] + 2.0
	# Arrow: where it looks.
	var e := mid + f2 * tip
	_strip(out, mid + f2 * (tip - 1.6), e, w, c)
	for s in [-1.0, 1.0]:
		_strip(out, e, e - f2.rotated(0.6 * s) * 0.7, w, c)


## How far it sees (blue) and shoots (orange).
func ranges_of(it: Dictionary) -> Vector2:
	var vis: float = battle.weather.visibility
	if it["kind"] == "tank":
		return Vector2(140.0 * vis, 0.0)
	var view := 0.0
	var fire := 0.0
	for s in battle.sandbox_squad(it["team"], it["what"])["slots"]:
		view = maxf(view, battle.VIEW_RANGE * vis * (1.5 if s["role"] == "sniper" else 1.0))
		fire = maxf(fire, float(battle.weapons[s["weapon"]]["range"]))
	return Vector2(view, fire)


func _ranges(out: Array, it: Dictionary, w: float) -> void:
	if it["kind"] == "prop":
		return
	var r := ranges_of(it)
	var c := Vector2(it["pos"].x, it["pos"].z)
	_ring(out, c, r.x, w, Color(C_VIEW, 0.8), 96)
	if r.y > 0.0:
		_ring(out, c, r.y, w * 1.6, Color(C_FIRE, 0.8), 128)


# ---------------------------------------------------------------- panel

func build_panel(v: VBoxContainer) -> void:
	var head := HBoxContainer.new()
	v.add_child(head)
	for m in [["build", "BUILD"], ["order", "GIVE ORDERS"]]:
		var b: Button = battle.dev._small(m[1], func(): set_editing(m[0] == "build"), 90)
		head.add_child(b)
		_mode_btns[m[0]] = b
	var tabs := HBoxContainer.new()
	v.add_child(tabs)
	for t in [["blue", "BLUE"], ["red", "RED"], ["props", "PROPS"]]:
		var b: Button = battle.dev._small(t[1], func():
			set_editing(true)
			set_tab(t[0]), 60)
		tabs.add_child(b)
		_tab_btns[t[0]] = b
	_cards = GridContainer.new()
	_cards.columns = 5
	v.add_child(_cards)
	_view = SubViewportContainer.new()
	_view.stretch = true
	_view.custom_minimum_size = Vector2(0, 170)
	_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_view.tooltip_text = "Drag to turn, wheel to zoom"
	_view.gui_input.connect(_on_view_input)
	v.add_child(_view)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	_view.add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.20, 0.22, 0.24)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 1.6
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 35, 0)
	sun.light_energy = 2.0
	vp.add_child(sun)
	_view_pivot = Node3D.new()
	vp.add_child(_view_pivot)
	_view_cam = Camera3D.new()
	_view_cam.fov = 32.0
	vp.add_child(_view_cam)
	_view_cam.position = Vector3(0, 2, 5)
	_info = UiKit.label("", 11, UiKit.C_TEXT, true)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size = Vector2(0, 104)
	v.add_child(_info)
	var row := HBoxContainer.new()
	v.add_child(row)
	row.add_child(battle.dev._small("UNDO", undo, 50))
	row.add_child(battle.dev._small("REDO", redo, 50))
	row.add_child(battle.dev._small("COPY", duplicate_selection, 50))
	row.add_child(battle.dev._small("DELETE", delete_selection, 56))
	row.add_child(battle.dev._small("CLEAR ALL", func():
		_drop_brush()
		commit([]), 72))
	v.add_child(UiKit.label("Click: place / pick. Drag: aim / move. R: turn.\nCtrl: magnet. Shift: pick more. Right click: let go.\nCtrl+Z undo, Ctrl+Y redo, Ctrl+D copy, Del delete", 10, UiKit.C_DIM, true))
	_box_rect = ReferenceRect.new()
	_box_rect.editor_only = false
	_box_rect.border_color = C_SEL
	_box_rect.border_width = 1.5
	_box_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box_rect.visible = false
	battle.dev.add_child(_box_rect)
	set_tab("props")


func _on_view_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT:
			_view_turning = e.pressed
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP:
			_view_zoom = maxf(0.35, _view_zoom * 0.88)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_view_zoom = minf(2.0, _view_zoom * 1.13)
		_view.accept_event()
	elif e is InputEventMouseMotion and _view_turning:
		_view_pivot.rotation.y += e.relative.x * 0.012


func _fill_cards() -> void:
	for c in _cards.get_children():
		c.queue_free()
	var defs: Array = SandboxController.PROP_CARDS if _tab == "props" else SandboxSetupPage.INFANTRY_CARDS + SandboxSetupPage.VEHICLE_CARDS
	for d in defs:
		var b := Button.new()
		b.custom_minimum_size = Vector2(68, 54 if _tab != "props" else 34)
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("id", d["id"])
		if d.has("thumb") and ResourceLoader.exists(d["thumb"]):
			var tr := TextureRect.new()
			tr.texture = load(d["thumb"])
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.set_anchors_preset(Control.PRESET_FULL_RECT)
			tr.offset_bottom = -14
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(tr)
		var l := UiKit.label(d["label"], 8, UiKit.C_TEXT, true)
		l.set_anchors_preset(Control.PRESET_BOTTOM_WIDE if _tab != "props" else Control.PRESET_FULL_RECT)
		if _tab != "props":
			l.offset_top = -14
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(l)
		b.pressed.connect(func():
			set_editing(true)
			pick(d["id"]))
		_cards.add_child(b)


func _mark_cards() -> void:
	var in_hand: String = _what[_tab] if _brush_mode == "new" else ""
	for b in _cards.get_children():
		_frame(b, b.get_meta("id") == in_hand)
	for t in _tab_btns:
		_frame(_tab_btns[t], t == _tab)
	for m in _mode_btns:
		_frame(_mode_btns[m], (m == "build") == editing)


func _frame(b: Button, on: bool) -> void:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.18, 0.21, 0.26, 0.95) if on else Color(0.08, 0.09, 0.11, 0.86)
	st.border_color = UiKit.C_ACCENT if on else Color(1, 1, 1, 0.14)
	st.set_border_width_all(2 if on else 1)
	for s in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(s, st)


## Card and 3D view follow what is in hand, or what is selected.
func refresh_info() -> void:
	if _info == null:
		return
	var it: Dictionary = {}
	if not _brush.is_empty():
		it = _brush[0]
	elif selection.size() == 1:
		it = find_item(selection[0])
	if it.is_empty():
		_info.text = ("%d things selected." % selection.size()) if selection.size() > 1 else ("Pick a card, or click something on the field." if editing else "PLAY is on: the mouse gives orders.\nRESET puts the scene back as you built it.")
		_view_key = ""
		for c in _view_pivot.get_children():
			c.queue_free()
		return
	_info.text = describe(it)
	var k := "%s/%s/%d" % [it["kind"], it["what"], it["team"]]
	if k == _view_key:
		return
	_view_key = k
	for c in _view_pivot.get_children():
		c.queue_free()
	var g := _model_of(it, _view_pivot)
	if it["kind"] == "squad":
		var n := g.get_child_count()
		var rows := 2 if n > 3 else 1
		for i in range(n):  # two staggered rows, so everybody is seen from any side
			var col := ceili(n / float(rows))
			g.get_child(i).position = Vector3((i % col - (col - 1) * 0.5) * 0.62 + (0.3 if i >= col else 0.0), 0.0, (0.35 if i >= col else -0.35) if rows > 1 else 0.0)
		_pose(g)
		_view_pivot.rotation.y = PI - 0.4
		_view_size = 1.9
	elif it["kind"] == "tank":
		_view_size = 5.0
	else:
		_view_size = maxf(1.8, _foot(it)["hx"] * 1.15)
	_view_zoom = 1.0


func describe(it: Dictionary) -> String:
	if it["kind"] == "prop":
		var f := _foot(it)
		var p: Dictionary = PROP_INFO[it["what"]]
		var low: bool = SandboxController.prop_shape(it["what"])["low"]
		return "%s\n%.1f m long, %.1f m deep, %.1f m tall\nMaterial: %s\nCover: %s\nBullets today: it stops all of them\nPlanned: %s" % [
			String(it["what"]).to_upper().replace("_", " "), f["hx"] * 2.0, f["hz"] * 2.0, f["h"], p["mat"],
			"kneeling, men can climb over" if low else "standing, blocks the way", p["plan"]]
	var side: String = battle.team_name(it["team"])
	if it["kind"] == "tank":
		var d: Dictionary = battle.vehicle_defs[it["what"]]
		var g: Dictionary = d["gun"]
		var ap: Dictionary = g["ammo"].get("AP", g["ammo"].values()[0])
		var ar: Dictionary = d["armor"]["hull"]
		return "%s (%s)\n%s, reload %.1f s\nGoes through %d mm at 100 m\nHull armour: front %d, side %d, rear %d mm\nCrew %d   Speed %d km/h\nSees %d m (blue)" % [
			d["name"], side, g["name"], g["reload"], ap["pen100"], ar["front"][0], ar["side"][0], ar["rear"][0],
			d["crew"].size(), int(float(d["speed_road"]) * 3.6), int(ranges_of(it).x)]
	var sq: Dictionary = battle.sandbox_squad(it["team"], it["what"])
	var guns := {}
	for s in sq["slots"]:
		guns[s["weapon"]] = int(guns.get(s["weapon"], 0)) + 1
	var t := "%s (%s), %d men\n" % [String(sq["label"]).to_upper(), side, sq["slots"].size()]
	for g in guns:
		var w: Dictionary = battle.weapons[g]
		t += "%dx %s: %d m, %d+%d rounds, +-%.1f m at 100 m\n" % [guns[g], w["name"], int(w["range"]), int(w["mag"]), int(w["reserve"]), 100.0 * tan(deg_to_rad(float(w["spread"])))]
	var men: Array = _nodes.get(it["uid"], {}).get("men", []).filter(func(s): return is_instance_valid(s) and s.is_alive())
	if men.is_empty():
		t += "Morale 66-83, experience 20-80%\n"
	else:
		var m := 0.0
		var x := 0.0
		for s in men:
			m += s.morale / men.size()
			x += s.experience / men.size()
		t += "%d alive, morale %d, experience %d%%\n" % [men.size(), int(m), int(x * 100.0)]
	var r := ranges_of(it)
	return t + "Sees %d m (blue), shoots %d m (orange)" % [int(r.x), int(r.y)]
