class_name InventoryScreen
extends Control
## What one man wears and carries, and what lies within his reach. Vicinity on the left, the man himself
## with his slots in the middle, the room in his bags on the right. Things are dragged from place to
## place; R turns one while it is held, Ctrl takes half a stack, a double click sends it across, the
## right button uses it. The battle waits while this is open.

const REACH := 3.0
const CELL := 36.0
const C_CELL := Color(0.032, 0.038, 0.046, 0.72)
const C_LINE := Color(1.0, 1.0, 1.0, 0.07)
const C_EDGE := Color(1.0, 1.0, 1.0, 0.18)
const C_ITEM := Color(0.115, 0.130, 0.148, 0.86)
const C_HOVER := Color(0.19, 0.175, 0.145, 0.94)
const C_YES := Color(0.35, 0.68, 0.38, 0.45)
const C_NO := Color(0.75, 0.25, 0.2, 0.45)
## Slots left and right of the man, from the top: [slot, wide, high] in half cells.
const LEFT := [["head", 2, 2], ["neck", 2, 1], ["uniform", 2, 2], ["belt", 2, 1], ["pouch", 2, 2], ["holster", 2, 1]]
const RIGHT := [["back", 2, 2], ["side", 2, 2], ["bottle", 2, 2], ["tool", 2, 2], ["blade", 2, 1], ["mask", 2, 1]]

signal closed

var battle
var man = null
var _men: Array = []
var _near: Array = []  # [{title, inv, who}]
var _spots: Array = []  # this frame: {r, inv, who, box, slot, cell}: where things can go
var _things: Array = []  # this frame: {r, it, inv, who}
var _buttons: Array = []  # [Rect2, Callable]
var _held: Inventory.Item = null
var _from := {}  # where the held thing came from
var _grab := Vector2.ZERO  # in cells, from its corner
var _press := Vector2.ZERO
var _pressed := {}
var _mouse := Vector2.ZERO
var _over := {}
var _scroll := [0.0, 0.0]
var _long := [0.0, 0.0]
var _note := ""
var _note_t := 0.0
var _view: SubViewport
var _cam: Camera3D
var _turn := 0.44
var _turning := false
var _model = null
var _floor_disc: MeshInstance3D = null
var _font: Font
var _mono: Font
var _t := 0.0


static func can_open(s) -> bool:
	return is_instance_valid(s) and not s.has_method("is_tank") and not s.has_method("is_field_gun") and s.is_active()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_font = UiKit.sans()
	_mono = UiKit.mono()
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.size = Vector2i(560, 900)
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	_cam = Camera3D.new()
	_cam.fov = 24.0
	_view.add_child(_cam)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.56, 0.62, 0.72)
	env.ambient_light_energy = 0.50
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_cam.environment = env
	# 3-point museum studio lighting (warm front-left key, cool fill, crisp rim backlight)
	for l in [
		[Vector3(-28, 32, 0), 1.45, Color(1.0, 0.94, 0.85), true],
		[Vector3(-12, -135, 0), 0.72, Color(0.68, 0.78, 0.98), false],
		[Vector3(-20, 165, 0), 0.85, Color(0.95, 0.86, 0.72), false],
	]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = Vector3(l[0].x, l[0].y + 180.0, 0.0)
		d.light_energy = l[1]
		d.light_color = l[2]
		d.shadow_enabled = l[3]
		_view.add_child(d)
	# Subtle grounded shadow disc beneath the soldier's boots
	_floor_disc = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.42
	cm.bottom_radius = 0.42
	cm.height = 0.008
	cm.radial_segments = 32
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.02, 0.025, 0.03, 0.55)
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmat.roughness = 0.95
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.material = fmat
	_floor_disc.mesh = cm
	_view.add_child(_floor_disc)


func open(s) -> void:
	if battle != null and battle.sound != null:
		battle.sound.play_ui("bag_open", -6.0)
	_men = battle.squad_members(s.team, s.squad_id).filter(func(u): return u.is_active()) if s.squad_id >= 0 else [s]
	if s not in _men:
		_men = [s]
	_show(s)


func _show(s) -> void:
	_drop_back()
	man = s
	_scroll = [0.0, 0.0]
	if _model != null:
		_model.queue_free()
	_model = s.SoldierModel.new()
	_view.add_child(_model)
	_model.near_always = true
	_model.build(s.faction, String(s.weapon.get("type", "rifle")), s.role, {"weapon_name": String(s.weapon.get("name", "")), "rank": s.look_rank(),
		"seed": s.model._seed, "head": s.inv.worn["head"].id if s.inv.worn.has("head") else "", "pieces": s.inv.pieces()})
	var k: float = _model.scale.y
	if _floor_disc != null:
		_floor_disc.scale = Vector3.ONE * k
		_floor_disc.position = Vector3(0.0, -0.004 * k, 0.0)
	_turn = 0.44
	_model.rotation.y = _turn
	_model._home = _model.transform
	_cam.position = Vector3(0.0, 0.94 * k, -4.45 * k)
	_cam.look_at(Vector3(0.0, 0.92 * k, 0.0))
	_redress()
	# Settle into natural standing mocap idle + two-hand weapon grip immediately before first draw
	var wp := _idle_pose()
	for _i in range(28):
		_model.animate(0.04, wp)
	_refine_inventory_stance()
	_look_round()


func _idle_pose() -> Dictionary:
	var has_gun: bool = man != null and man.inv.worn.has("primary")
	var k: float = _model.scale.y if _model != null else 1.0
	# Subtle organic glance in front of the soldier so he feels alive while inspecting kit
	var look_x := -0.25 + sin(_t * 0.42) * 0.48 + sin(_t * 0.17) * 0.20
	var look_y := 1.54 * k + sin(_t * 0.31) * 0.06 * k
	return {
		"pose": "stand",
		"gun": "low" if has_gun else "none",
		"moving": false,
		"speed": 0.0,
		"reload_t": 0.0,
		"edge": 0.5,
		"suppression": 0.0,
		"morale": float(man.morale) if man != null else 80.0,
		"eyes": Vector3(look_x, look_y, -3.5 * k),
	}


## Brings the combat-wide A-pose legs into a natural relaxed military stance while keeping
## live mocap breathing, subtle weight shift and full two-hand weapon IK intact.
func _refine_inventory_stance() -> void:
	if _model == null or _model.skel == null:
		return
	var sk: Skeleton3D = _model.skel
	var sway := sin(_t * 0.55) * 0.018
	var breath := sin(_t * 1.45) * 0.012
	# Narrow wide-splayed thighs into natural standing posture & subtle hip weight-shift
	var q_th_l := Quaternion.from_euler(Vector3(-0.04 + sway, -0.05, 0.14))
	var q_th_r := Quaternion.from_euler(Vector3(0.05 - sway, 0.06, -0.14))
	var q_sh_l := Quaternion.from_euler(Vector3(0.08, 0.0, -0.04))
	var q_sh_r := Quaternion.from_euler(Vector3(0.04, 0.0, 0.04))
	var q_ft_l := Quaternion.from_euler(Vector3(-0.04, 0.0, -0.10))
	var q_ft_r := Quaternion.from_euler(Vector3(-0.06, 0.0, 0.10))
	sk.set_bone_pose_rotation(_model.TH_L, (sk.get_bone_pose_rotation(_model.TH_L) * q_th_l).normalized())
	sk.set_bone_pose_rotation(_model.TH_R, (sk.get_bone_pose_rotation(_model.TH_R) * q_th_r).normalized())
	sk.set_bone_pose_rotation(_model.SH_L, (sk.get_bone_pose_rotation(_model.SH_L) * q_sh_l).normalized())
	sk.set_bone_pose_rotation(_model.SH_R, (sk.get_bone_pose_rotation(_model.SH_R) * q_sh_r).normalized())
	sk.set_bone_pose_rotation(_model.FT_L, (sk.get_bone_pose_rotation(_model.FT_L) * q_ft_l).normalized())
	sk.set_bone_pose_rotation(_model.FT_R, (sk.get_bone_pose_rotation(_model.FT_R) * q_ft_r).normalized())
	sk.set_bone_pose_rotation(_model.CHEST, (sk.get_bone_pose_rotation(_model.CHEST) * Quaternion.from_euler(Vector3(breath, 0.0, sway * 0.6))).normalized())


func _redress() -> void:
	_model.wear(man.inv.pieces())
	_model.sling(man.inv.worn["sling"].id if man.inv.worn.has("sling") else "")
	if _model.gun_def.get("type", "") != man.model.gun_def.get("type", "") or _model.gun_mi.mesh != man.model.gun_mi.mesh:
		_model.set_weapon(String(man.weapon.get("name", "")), String(man.weapon.get("type", "rifle")))


## What is within his reach: heaps, the fallen, and his comrades.
func _look_round() -> void:
	_near = []
	var at: Vector3 = man.global_position
	for h in battle.heaps:
		if h.where.distance_to(at) < REACH and not h.ground.items.is_empty():
			_near.append({"title": L.t("On the ground"), "inv": h, "who": null})
	var list := []
	for o in battle.soldiers:
		if o == man or not is_instance_valid(o) or o.global_position.distance_to(at) > REACH:
			continue
		if o.is_dead() or o.is_down() or o.state == o.State.SURRENDERED or (o.team == man.team and o.is_active()):
			list.append(o)
	list.sort_custom(func(a, b): return a.global_position.distance_squared_to(at) < b.global_position.distance_squared_to(at))
	for o in list.slice(0, 6):
		var how := L.t("fallen") if o.is_dead() else (L.t("wounded") if o.is_down() else (L.t("prisoner") if o.team != man.team else L.t("comrade")))
		_near.append({"title": "%s, %s" % [o.display_name, how], "inv": o.inv, "who": o})


# ---------------------------------------------------------------- moving things

func _say(text: String) -> void:
	_note = L.t(text)
	_note_t = 2.5


func _take_up(t: Dictionary, half: bool) -> void:
	var it: Inventory.Item = t["it"]
	var inv: Inventory = t["inv"]
	_from = {"inv": inv, "who": t["who"], "slot": inv.slot_of(it), "box": inv.holder_of(it), "at": it.at, "turned": it.turned}
	if half and it.n > 1:
		var part := Inventory.Item.new(it.id, it.n / 2)
		it.n -= part.n
		inv.touch()
		_from["rest"] = it
		_held = part
	else:
		inv.lift(it)
		_held = it


## Back where it was.
func _drop_back() -> void:
	if _held == null:
		return
	var inv: Inventory = _from["inv"]
	if _from.has("rest"):
		_from["rest"].n += _held.n
	elif _from["slot"] != "":
		inv.worn[_from["slot"]] = _held
	else:
		_held.at = _from["at"]
		_held.turned = _from["turned"]
		_from["box"].items.append(_held)
	inv.touch()
	_held = null


## The held thing goes to this place. False when it does not belong there.
func _place(spot: Dictionary, at: Vector2i) -> bool:
	var it := _held
	var inv: Inventory = spot["inv"]
	if spot.has("slot"):
		var slot: String = spot["slot"]
		if not Inventory.may_wear(it, slot):
			return false
		var old: Inventory.Item = inv.worn.get(slot)
		inv.worn[slot] = it
		inv.touch()
		if old != null and not _swap_back(old):
			battle.lay_down(old, man.global_position)
	else:
		if not inv.put(it, spot["box"], at, it.turned):
			return false
	_held = null
	return true


func _swap_back(old: Inventory.Item) -> bool:
	var inv: Inventory = _from["inv"]
	var slot: String = _from["slot"]
	if slot != "" and Inventory.may_wear(old, slot) and not inv.worn.has(slot):
		inv.worn[slot] = old
		inv.touch()
		return true
	return inv.stow(old)


func _settle() -> void:
	for who in [man, _from.get("who")]:
		if who == null or not is_instance_valid(who):
			continue
		if who.is_active():
			who.ensure_gun()
			if who.inv.worn.has("primary") and battle.weapons[ItemDb.T[who.inv.worn["primary"].id]["gun"]] != who.weapon:
				who.take_up_gun()
		elif not who.inv.worn.has("primary"):
			who.model.take_fallen_gun()
		who.scavenged = false
	if battle.sound != null:
		battle.sound.foley("kit_rattle", man.global_position, -4.0)
	for h in battle.heaps.duplicate():
		if h.ground.items.is_empty():
			battle.heaps.erase(h)
	_redress()
	_look_round()


## The last weapon stays: nobody in a battle stands there with empty hands.
func _last_gun(it: Inventory.Item, who) -> bool:
	if who == null or not who.is_active() or not ItemDb.T[it.id].has("gun"):
		return false
	return not who.inv.all_items().any(func(o): return ItemDb.T[o.id].has("gun"))


func _release() -> void:
	if _held == null:
		return
	var it := _held
	var spot := _spot_at(_mouse)
	var mine: bool = spot.get("inv") == _from["inv"]
	if not mine and _last_gun(it, _from["who"]) and not (spot.get("slot", "") == "primary" and spot["inv"].worn.has("primary")):
		_say("He keeps his last weapon")
		_drop_back()
		return
	var ok := false
	if spot.has("inv"):
		ok = _place(spot, _cell_of(spot))
		if not ok and not spot.has("slot"):
			_say("No room for it there" if Inventory.may_pack(it, spot["box"]) else "Empty it first")
		elif not ok:
			_say("That does not go there")
	elif _side_of(_mouse) == 0:
		battle.lay_down(it, man.global_position)
		_held = null
		ok = true
	elif _side_of(_mouse) == 1:
		ok = man.inv.stow(it)
		if ok:
			_held = null
		else:
			_say("No room for it")
	if not ok:
		_drop_back()
	else:
		_settle()


## Across: from him to the ground, from anywhere else to him.
func _send(t: Dictionary) -> void:
	_take_up(t, false)
	var it := _held
	if _from["who"] == man:
		if _last_gun(it, man):
			_say("He keeps his last weapon")
			_drop_back()
			return
		battle.lay_down(it, man.global_position)
		_held = null
	else:
		if _last_gun(it, _from["who"]):
			_say("He keeps his last weapon")
			_drop_back()
			return
		var before := it.n
		if not man.inv.stow(it):
			if it.n < before:  # some of them fitted
				_drop_back()
				_settle()
			else:
				_drop_back()
			_say("No room for it")
			return
		_held = null
	_settle()


func _use(t: Dictionary) -> void:
	if t["who"] != man:
		_send(t)
		return
	var it: Inventory.Item = t["it"]
	if ItemDb.T[it.id].has("gun"):
		if man.inv.slot_of(it) != "primary":
			var back: String = man.inv.slot_of(it)
			var old: Inventory.Item = man.inv.worn.get("primary")
			_take_up(t, false)
			man.inv.worn["primary"] = it
			_held = null
			if old != null:
				if back == "sling" or not man.inv.worn.has("sling"):
					man.inv.worn["sling"] = old
				elif not man.inv.stow(old):
					battle.lay_down(old, man.global_position)
			man.inv.touch()
			_settle()
		return
	var why: String = man.use_item(it)
	if why != "":
		_say(why)
	else:
		_settle()


# ---------------------------------------------------------------- mouse and keys

func _spot_at(p: Vector2) -> Dictionary:
	for s in _spots:
		if (s["r"] as Rect2).has_point(p):
			return s
	return {}


func _cell_of(spot: Dictionary) -> Vector2i:
	if spot.is_empty() or spot.has("slot"):
		return Vector2i.ZERO
	var c: float = spot["cell"]
	return Vector2i(((_mouse - spot["r"].position) / c - _grab + Vector2(0.5, 0.5)).floor())


func _thing_at(p: Vector2) -> Dictionary:
	for t in _things:
		if (t["r"] as Rect2).has_point(p):
			return t
	return {}


func _side_of(p: Vector2) -> int:
	return 0 if p.x < _col(1).position.x else (2 if p.x > _col(1).end.x else 1)


func _gui_input(e: InputEvent) -> void:
	accept_event()
	if e is InputEventMouseMotion:
		_mouse = e.position
		if _turning:
			_turn += e.relative.x * 0.011
		elif _held == null and not _pressed.is_empty() and _mouse.distance_to(_press) > 5.0:
			var t := _pressed
			_pressed = {}
			var s := ItemDb.size_of(t["it"].id, t["it"].turned)
			_grab = ((_press - t["r"].position) / t["r"].size * Vector2(s)).clamp(Vector2.ZERO, Vector2(s))
			_take_up(t, e.ctrl_pressed)
	elif e is InputEventMouseButton:
		_mouse = e.position
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and e.pressed:
			var k := 0 if _side_of(_mouse) == 0 else 1
			_scroll[k] = clampf(_scroll[k] + (60.0 if e.button_index == MOUSE_BUTTON_WHEEL_DOWN else -60.0), 0.0, maxf(0.0, _long[k] - _col(0).size.y + 60.0))
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if not e.pressed:
				_pressed = {}
				_turning = false
				_release()
				return
			for b in _buttons:
				if (b[0] as Rect2).has_point(_mouse):
					b[1].call()
					return
			var t := _thing_at(_mouse)
			if t.is_empty():
				_turning = _side_of(_mouse) == 1
			elif e.double_click:
				_send(t)
			else:
				_pressed = t
				_press = _mouse
		elif e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
			if _held != null:
				_drop_back()
				return
			var t := _thing_at(_mouse)
			if not t.is_empty():
				_use(t)


func _input(e: InputEvent) -> void:
	if not visible or not (e is InputEventKey) or not e.pressed or e.echo:
		return
	if e.keycode == KEY_R and _held != null:
		_held.turned = not _held.turned
		_grab = Vector2(_grab.y, _grab.x)
	elif e.keycode == KEY_ESCAPE or e.is_action_pressed("inventory"):
		_close()
	elif e.keycode == KEY_TAB:
		_step(-1 if e.shift_pressed else 1)
	else:
		return
	get_viewport().set_input_as_handled()


func _step(d: int) -> void:
	_show(_men[posmod(_men.find(man) + d, _men.size())])


func _close() -> void:
	_drop_back()
	closed.emit()


func _process(delta: float) -> void:
	if man == null or not is_instance_valid(man):
		return
	_t += delta
	_note_t -= delta
	if _model != null:
		_model.rotation.y = _turn
		_model._home = _model.transform
		_model.animate(delta, _idle_pose())
		_refine_inventory_stance()
	_over = _thing_at(_mouse) if _held == null else {}
	queue_redraw()


# ---------------------------------------------------------------- drawing

func _col(i: int) -> Rect2:
	var m := 26.0
	var top := 70.0
	var h := size.y - top - 62.0
	var side := clampf((size.x - 2.0 * m) * 0.31, 400.0, 560.0)
	if i == 0:
		return Rect2(m, top, side, h)
	if i == 2:
		return Rect2(size.x - m - side, top, side, h)
	return Rect2(m + side + 14.0, top, size.x - 2.0 * (m + side + 14.0), h)


func _text(p: Vector2, s: String, fs := 13, col := UiKit.C_TEXT, wide := -1.0, mono := false) -> void:
	draw_string(_mono if mono else _font, p, s, HORIZONTAL_ALIGNMENT_LEFT, wide, fs, col)


func _wide(s: String, fs: int) -> float:
	return _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


func _draw() -> void:
	_spots = []
	_things = []
	_buttons = []
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.034, 0.04, 0.86))
	if man == null or not is_instance_valid(man):
		return
	_draw_near(_col(0))
	_draw_bags(_col(2))
	# The headings go over what is scrolled up under them.
	for i in [0, 2]:
		var c := _col(i)
		draw_rect(Rect2(c.position.x - 4.0, 0.0, c.size.x + 8.0, c.position.y - 4.0), Color(0.035, 0.039, 0.045, 1.0))
		draw_rect(Rect2(c.position.x - 4.0, c.end.y, c.size.x + 8.0, size.y - c.end.y), Color(0.035, 0.039, 0.045, 1.0))
		draw_line(Vector2(c.position.x, c.position.y - 6.0), Vector2(c.end.x, c.position.y - 6.0), C_EDGE)
	_text(Vector2(_col(0).position.x, 52), L.t("VICINITY"), 19)
	_text(Vector2(_col(2).position.x, 52), L.t("CARRIED"), 19)
	_draw_weight(_col(2))
	_draw_man(_col(1))
	_draw_tabs()
	_draw_held()
	if not _over.is_empty():
		_draw_tip(_over)
	if _note_t > 0.0:
		var w := _wide(_note, 16)
		var r := Rect2(size.x * 0.5 - w * 0.5 - 14.0, size.y - 100.0, w + 28.0, 30.0)
		draw_rect(r, Color(0.05, 0.05, 0.05, 0.92))
		draw_rect(r, UiKit.C_ACCENT, false, 1.0)
		_text(r.position + Vector2(14, 20), _note, 16, UiKit.C_ACCENT)
	var keys := L.t("Drag to move   double click: send across   right click: use   R: turn   Ctrl + drag: half   Tab: next man   Esc: close")
	_text(Vector2(size.x * 0.5 - _wide(keys, 12) * 0.5, size.y - 18), keys, 12, UiKit.C_DIM)


func _draw_near(c: Rect2) -> void:
	var y: float = c.position.y - _scroll[0]
	var y0 := y
	if _near.is_empty():
		_text(Vector2(c.position.x, y + 22), L.t("Nothing within reach. Drop things here."), 13, UiKit.C_DIM)
	for n in _near:
		var inv: Inventory = n["inv"]
		draw_rect(Rect2(c.position.x, y, c.size.x, 24), Color(1, 1, 1, 0.06))
		_text(Vector2(c.position.x + 8, y + 17), n["title"], 13, UiKit.C_TEXT, c.size.x - 16)
		y += 30.0
		if inv.ground != null:
			y = _draw_box(inv, null, inv.ground, Vector2(c.position.x, y), mini(inv.ground.h, _used(inv.ground) + 2)) + 12.0
			continue
		# What he wears, in a row; then the room in each of it.
		var x := c.position.x
		for s: String in ItemDb.SLOTS:
			if s in ["uniform"] or not inv.worn.has(s):
				continue
			var w := 92.0 if s in ["primary", "sling"] else 46.0
			if x + w > c.end.x:
				x = c.position.x
				y += 50.0
			_draw_slot(inv, n["who"], s, Rect2(x, y, w, 46.0), false)
			x += w + 4.0
		y += 56.0
		y = _flow(inv, n["who"], c, y) + 10.0
	_long[0] = y - y0


func _used(b: Inventory.Box) -> int:
	var h := 2
	for i in b.items:
		h = maxi(h, i.cells().end.y)
	return h


func _draw_bags(c: Rect2) -> void:
	var y: float = c.position.y - _scroll[1]
	var y0 := y
	# In his hands and over his shoulder.
	var w := (c.size.x - 8.0) * 0.5
	_draw_slot(man.inv, man, "primary", Rect2(c.position.x, y, w, 84.0), true)
	_draw_slot(man.inv, man, "sling", Rect2(c.position.x + w + 8.0, y, w, 84.0), true)
	y += 96.0
	y = _flow(man.inv, man, c, y)
	_long[1] = y - y0


## The grids of everything that has room, side by side as they fit.
func _flow(inv: Inventory, who, c: Rect2, y: float) -> float:
	var x := c.position.x
	var low := y
	for b in inv.boxes():
		var box: Inventory.Box = b[0]
		var it: Inventory.Item = b[1]
		var name := L.t(ItemDb.T[it.id]["name"])
		var w := maxf(box.w * CELL, minf(_wide(name, 12) + 40.0, 230.0))
		if x + w > c.end.x + 1.0 and x > c.position.x:
			x = c.position.x
			y = low + 10.0
		var n := 0
		for i in box.items:
			var s := ItemDb.size_of(i.id)
			n += s.x * s.y
		_text(Vector2(x + 2, y + 13), name, 12, UiKit.C_DIM, w - 36.0)
		_text(Vector2(x + box.w * CELL - 34.0 if box.w > 3 else x + w - 34.0, y + 13), "%d/%d" % [n, box.w * box.h], 11, UiKit.C_DIM, 34.0, true)
		low = maxf(low, _draw_box(inv, who, box, Vector2(x, y + 19.0), box.h))
		x += w + 12.0
	return low + 10.0


func _seen(r: Rect2) -> bool:
	var c := _col(0)
	return r.end.y > c.position.y and r.position.y < c.end.y


func _draw_box(inv: Inventory, who, box: Inventory.Box, at: Vector2, rows: int) -> float:
	var r := Rect2(at, Vector2(box.w, rows) * CELL)
	if not _seen(r):
		return r.end.y
	draw_rect(r, C_CELL)
	for x in range(1, box.w):
		draw_line(at + Vector2(x * CELL, 0), at + Vector2(x * CELL, r.size.y), C_LINE)
	for y in range(1, rows):
		draw_line(at + Vector2(0, y * CELL), at + Vector2(r.size.x, y * CELL), C_LINE)
	draw_rect(r, C_EDGE, false, 1.0)
	var view := r.intersection(_col(0) if _side_of(at) == 0 else _col(2))
	var spot := {"r": r, "view": view, "inv": inv, "who": who, "box": box, "cell": CELL}
	_spots.append(spot)
	for i: Inventory.Item in box.items:
		var q := Rect2(at + Vector2(i.at) * CELL, Vector2(ItemDb.size_of(i.id, i.turned)) * CELL).grow(-1.0)
		_draw_item(i, q, i == _over.get("it"))
		_things.append({"r": q, "it": i, "inv": inv, "who": who})
	if _held != null and r.has_point(_mouse):
		var c := _cell_of(spot)
		var ok := box.fits(_held.id, c, _held.turned) and Inventory.may_pack(_held, box)
		var there := box.at_cell(c)
		if there != null and there.id == _held.id and there.n < ItemDb.stack_of(_held.id):
			ok = true
		var q := Rect2(at + Vector2(c) * CELL, Vector2(ItemDb.size_of(_held.id, _held.turned)) * CELL).intersection(r)
		draw_rect(q, C_YES if ok else C_NO)
	return r.end.y


func _draw_slot(inv: Inventory, who, slot: String, r: Rect2, named: bool) -> void:
	if not _seen(r):
		return
	draw_rect(r, C_CELL)
	var it: Inventory.Item = inv.worn.get(slot)
	if it != null:
		_draw_item(it, r.grow(-1.0), it == _over.get("it"))
		_things.append({"r": r, "it": it, "inv": inv, "who": who})
	if _held != null and Inventory.may_wear(_held, slot):
		draw_rect(r, Color(C_YES, 0.45 if r.has_point(_mouse) else 0.16))
	draw_rect(r, C_EDGE, false, 1.0)
	if named and (it == null or r.size.x > 150.0):
		_text(r.position + Vector2(6, 15), L.t(ItemDb.SLOT_NAMES[slot]), 11, UiKit.C_DIM, r.size.x - 10.0)
	if not (slot == "uniform"):
		_spots.append({"r": r, "inv": inv, "who": who, "slot": slot})


func _draw_item(it: Inventory.Item, r: Rect2, lit: bool) -> void:
	draw_rect(r, C_HOVER if lit else C_ITEM)
	draw_line(r.position + Vector2(1, 1), Vector2(r.end.x - 1, r.position.y + 1), Color(1.0, 1.0, 1.0, 0.10 if lit else 0.06), 1.0)
	draw_rect(r, UiKit.C_ACCENT if lit else Color(1, 1, 1, 0.15), false, 1.2 if lit else 1.0)
	_draw_icon(it, r)
	var d: Dictionary = ItemDb.T[it.id]
	if ItemDb.stack_of(it.id) > 1 or it.n > 1:
		_count(r, str(it.n))
	elif d.has("gun"):
		_count(r, "%d/%d" % [it.rounds, int(battle.weapons[d["gun"]]["mag"])])
	elif d.has("sips"):
		_count(r, str(it.rounds))


func _count(r: Rect2, s: String) -> void:
	var w := _mono.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	var p := Vector2(r.end.x - w - 4.0, r.end.y - 4.0)
	var pill := Rect2(p.x - 3.0, p.y - 11.5, w + 6.0, 14.5)
	draw_rect(pill, Color(0.03, 0.035, 0.042, 0.84))
	draw_rect(pill, Color(1.0, 1.0, 1.0, 0.14), false, 1.0)
	_text(p, s, 11, UiKit.C_TEXT, -1.0, true)


func _draw_icon(it: Inventory.Item, r: Rect2) -> void:
	var tex := ItemDb.icon(it.id)
	if tex == null:
		_text(r.position + Vector2(3, r.size.y * 0.5 + 4), L.t(ItemDb.T[it.id]["name"]), 10, UiKit.C_TEXT, r.size.x - 5.0)
		return
	var t := tex.get_size()
	var turned := it.turned
	var room := r.size - Vector2(7, 7)
	if turned:
		room = Vector2(room.y, room.x)
	var k := minf(room.x / t.x, room.y / t.y)
	var s := t * k
	# Soft drop shadow under equipment/weapon icon for crisp depth inside dark cells
	draw_set_transform(r.get_center() + Vector2(0.0, 2.0), PI * 0.5 if turned else 0.0)
	draw_texture_rect(tex, Rect2(-s * 0.5, s), false, Color(0.0, 0.0, 0.0, 0.52))
	draw_set_transform(r.get_center(), PI * 0.5 if turned else 0.0)
	draw_texture_rect(tex, Rect2(-s * 0.5, s), false)
	draw_set_transform(Vector2.ZERO)


func _draw_man(c: Rect2) -> void:
	var tex := _view.get_texture()
	var h := c.size.y - 30.0
	var w := h * 560.0 / 900.0
	var r := Rect2(c.get_center().x - w * 0.5, c.position.y, w, h)
	draw_texture_rect(tex, r, false)
	var cell := minf(72.0, (c.size.y - 40.0) / 7.4)
	for side in range(2):
		var y := c.position.y + 4.0
		for s in (LEFT if side == 0 else RIGHT):
			var q := Rect2(c.position.x if side == 0 else c.end.x - cell * 1.15, y, cell * 1.15, cell * (1.12 if s[2] == 2 else 0.78))
			_draw_slot(man.inv, man, s[0], q, true)
			y = q.end.y + 7.0
	# How he is, under his feet.
	var bars := [[L.t("Health"), man.health / 100.0, UiKit.C_BAD if man.health < 50.0 else UiKit.C_GOOD], [L.t("Morale"), man.morale / 100.0, UiKit.C_ACCENT], [L.t("Breath"), man.stamina, UiKit.C_BLUE]]
	var bw := (c.size.x - 24.0) / 3.0
	for i in range(3):
		var p := Vector2(c.position.x + i * (bw + 12.0), c.end.y - 14.0)
		_text(p + Vector2(0, -4), bars[i][0], 11, UiKit.C_DIM)
		draw_rect(Rect2(p, Vector2(bw, 5)), Color(1, 1, 1, 0.1))
		draw_rect(Rect2(p, Vector2(bw * clampf(bars[i][1], 0.0, 1.0), 5)), bars[i][2])


func _draw_weight(c: Rect2) -> void:
	var kg: float = man.inv.kg()
	var full: float = man.load_free + man.LOAD_MORE
	var over: bool = kg > man.load_free
	var s := L.tf("%.1f kg", [kg])
	var note := L.tf("%d%% slower", [int(round(man.burden() * 35.0))]) if over else ""
	_text(Vector2(c.end.x - _wide(s, 17), 40), s, 17, UiKit.C_BAD if over else UiKit.C_TEXT)
	if over:
		_text(Vector2(c.end.x - _wide(s, 17) - _wide(note, 12) - 12.0, 40), note, 12, UiKit.C_BAD)
	var r := Rect2(c.end.x - 190.0, 48, 190, 5)
	draw_rect(r, Color(1, 1, 1, 0.12))
	draw_rect(Rect2(r.position, Vector2(r.size.x * minf(kg / full, 1.0), 5)), UiKit.C_BAD if over else UiKit.C_ACCENT)
	var mark: float = r.position.x + r.size.x * man.load_free / full
	draw_line(Vector2(mark, 45), Vector2(mark, 56), UiKit.C_TEXT)


func _draw_tabs() -> void:
	var c := _col(1)
	var name: String = man.display_name
	var nw := _wide(name, 20)
	var pt := UnitIcon.face_for([man], man.team)
	var name_x := c.get_center().x - nw * 0.5
	if pt != null:
		var pr := Rect2(name_x - 34.0, 9.0, 26.0, 26.0)
		draw_rect(pr, Color(0.04, 0.045, 0.052, 1.0))
		draw_texture_rect(pt, pr, false)
		draw_rect(pr, UiKit.C_ACCENT, false, 1.0)
	_text(Vector2(name_x, 30), name, 20)
	var n := _men.size()
	var w := minf(28.0, c.size.x / maxf(n, 1.0))
	var x := c.get_center().x - w * n * 0.5
	for i in range(n):
		var r := Rect2(x + i * w, 40, w - 4.0, 19)
		var on: bool = _men[i] == man
		var hov := r.has_point(_mouse)
		draw_rect(r, UiKit.C_ACCENT if on else Color(0.12, 0.135, 0.155, 0.90 if hov else 0.70))
		draw_rect(r, UiKit.C_ACCENT if (on or hov) else Color(1, 1, 1, 0.14), false, 1.0)
		var s := str(i + 1)
		_text(Vector2(r.get_center().x - _wide(s, 12) * 0.5, 54), s, 12, Color(0.06, 0.06, 0.07) if on else UiKit.C_TEXT)
		var who = _men[i]
		_buttons.append([r, func(): _show(who)])


func _draw_held() -> void:
	if _held == null:
		return
	var s := Vector2(ItemDb.size_of(_held.id, _held.turned))
	var r := Rect2(_mouse - _grab * CELL, s * CELL)
	draw_rect(r, Color(C_ITEM, 0.55))
	_draw_icon(_held, r)


func _draw_tip(t: Dictionary) -> void:
	var it: Inventory.Item = t["it"]
	var d: Dictionary = ItemDb.T[it.id]
	var lines := [L.t(d["name"])]
	if d.has("info"):
		lines.append(L.t(d["info"]))
	if d.has("fits"):
		lines.append(L.tf("For the %s", [battle.weapons[d["fits"][0]]["name"]]))
	if d.has("gun"):
		var w: Dictionary = battle.weapons[d["gun"]]
		lines.append(L.tf("%s   %d rounds   range %d m", [w["ammo"], int(w["mag"]), int(w["range"])]))
	if d.has("grid"):
		lines.append(L.tf("Room for %d x %d", [int(d["grid"][0]), int(d["grid"][1])]))
	lines.append(L.tf("%.1f kg", [it.kg()]))
	var w := 0.0
	for i in range(lines.size()):
		w = maxf(w, _wide(lines[i], 15 if i == 0 else 12))
	var r := Rect2(_mouse + Vector2(18, 14), Vector2(w + 22.0, 14.0 + 18.0 * lines.size()))
	r.position.x = minf(r.position.x, size.x - r.size.x - 6.0)
	r.position.y = minf(r.position.y, size.y - r.size.y - 6.0)
	draw_rect(Rect2(r.position + Vector2(0, 2), r.size), Color(0.0, 0.0, 0.0, 0.45))
	draw_rect(r, Color(0.052, 0.060, 0.070, 0.97))
	draw_rect(Rect2(r.position, Vector2(r.size.x, 2.0)), UiKit.C_ACCENT)
	draw_rect(r, C_EDGE, false, 1.0)
	for i in range(lines.size()):
		_text(r.position + Vector2(11, 21 + 18 * i), lines[i], 15 if i == 0 else 12, UiKit.C_TEXT if i == 0 else UiKit.C_DIM)
