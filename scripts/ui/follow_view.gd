class_name FollowView
extends Control
## Follow mode (F): the camera goes down behind a man, a squad or a tank and stays with him while orders
## work as always. The wheel comes closer, the middle button looks round, Tab goes on to the next one,
## moving the camera, F or Esc gives the old view back. When the man falls it stays with him for a
## moment and then goes on to the nearest of his comrades.

const W := 430.0
const H := 46.0
const MOURN := 3.0  # seconds with a man who has fallen

var battle
var _kind := ""  # man, squad, tank
var _hits: Array = []
var _lost := 0.0


func _init(b) -> void:
	battle = b


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func on() -> bool:
	return _kind != "" and is_instance_valid(battle.camera_rig.follow)


## Whoever is selected, else the one of ours nearest to the middle of the view.
func toggle() -> void:
	if on():
		stop()
		return
	var sel: Array = battle.selected.filter(func(u): return is_instance_valid(u) and u.is_active())
	var men: Array = sel.filter(func(u): return not u.has_method("is_tank"))
	if men.size() == 1 or (men.is_empty() and not sel.is_empty()):
		start([sel[0]])
	elif men.size() > 1:
		start(men)
	else:
		var near = _nearest(battle.camera_rig.global_position, func(u): return u.team == battle.player_team or u.seen)
		if near != null:
			start([near])


func start(units: Array) -> void:
	var u = units[0]
	_kind = "tank" if u.has_method("is_tank") else ("man" if units.size() == 1 else "squad")
	_lost = 0.0
	battle.camera_rig.start_follow(units, _kind)
	battle.log_event("Camera follows %s" % (battle.squad_name(u.team, u.squad_id) if _kind == "squad" else u.display_name))
	queue_redraw()


func stop() -> void:
	_kind = ""
	battle.camera_rig.follow = null
	queue_redraw()


func follows(units: Array) -> bool:
	return on() and units.has(battle.camera_rig.follow)


## The next man of the squad, the next squad or the next tank. What was selected goes along, so that orders
## still reach whoever is being watched.
func step(dir: int) -> void:
	if not on():
		return
	var rig = battle.camera_rig
	var now = rig.follow
	var sel: Array = battle.selected.filter(func(u): return is_instance_valid(u) and u.is_active())
	var had: bool = not sel.is_empty() and sel.all(func(u): return rig.follow_men.has(u))
	var units := []
	match _kind:
		"squad":
			var n: int = battle.team_squads[now.team]
			for k in range(1, n + 1):
				var sq := posmod(now.squad_id + dir * k, n)
				units = battle.active_soldiers(now.team).filter(func(s): return s.squad_id == sq and s.role != "crew")
				if not units.is_empty():
					break
		_:
			var all: Array = battle.active_tanks(now.team) if _kind == "tank" else battle.soldiers.filter(func(s):
				return s.team == now.team and s.squad_id == now.squad_id and s.role != "crew" and (s.is_active() or s == now))
			if now.team != battle.player_team:
				all = all.filter(func(u): return u.seen)
			if all.size() > 1:
				units = [all[posmod(all.find(now) + dir, all.size())]]
	if units.is_empty() or units.has(now):
		return
	start(units)
	if had:
		battle._select(units, false)


func _nearest(p: Vector3, ok: Callable) -> Variant:
	var pick = null
	var best := INF
	for u in battle.soldiers + battle.tanks:
		if not is_instance_valid(u) or not u.is_active() or not ok.call(u):
			continue
		var d: float = Vector2(u.global_position.x - p.x, u.global_position.z - p.z).length()
		if d < best:
			best = d
			pick = u
	return pick


func _process(delta: float) -> void:
	if battle.camera_rig.follow == null:
		_kind = ""  # the player has moved the camera
	visible = on() and not (battle.driver != null and battle.driver.active()) and not battle.background
	if not visible:
		return
	queue_redraw()
	var rig = battle.camera_rig
	if _kind == "squad":
		rig.follow_men = rig.follow_men.filter(func(u): return is_instance_valid(u) and u.is_active())
		if not rig.follow_men.is_empty():
			if not rig.follow_men.has(rig.follow):
				rig.follow = rig.follow_men[0]
			_lost = 0.0
			return
	elif rig.follow.is_active() or (_kind == "man" and rig.follow.is_down()):
		_lost = 0.0
		return
	if get_tree().paused:
		return
	_lost += delta / maxf(Engine.time_scale, 0.01)
	if _lost > MOURN:
		var old = rig.follow
		var tank := _kind == "tank"
		var next = _nearest(old.global_position, func(u): return u.team == old.team and u.has_method("is_tank") == tank and (tank or u.squad_id == old.squad_id))
		if next == null:
			next = _nearest(old.global_position, func(u): return u.team == old.team and (u.team == battle.player_team or u.seen))
		if next == null:
			stop()
		else:
			start([next])


# ---------------------------------------------------------------- the strip that says who it is

func _hit(p: Vector2) -> Variant:
	for h in _hits:
		if (h[0] as Rect2).has_point(p):
			return h
	return null


func _has_point(p: Vector2) -> bool:
	return visible and _hit(p) != null


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var h = _hit(event.position)
		if h != null:
			(h[1] as Callable).call()
		accept_event()


func _draw() -> void:
	_hits.clear()
	if not on():
		return
	var u = battle.camera_rig.follow
	if not is_instance_valid(u):
		return
	var sans := UiKit.sans()
	var mono := UiKit.mono()
	var r := Rect2((get_viewport_rect().size.x - W) * 0.5, 84.0, W, H)
	# Frosted dark-glass Follow Camera card with crisp amber tactical header accent
	draw_rect(Rect2(r.position + Vector2(0, 2), r.size), Color(0.0, 0.0, 0.0, 0.38))
	draw_rect(r, Color(0.064, 0.072, 0.084, 0.88))
	draw_rect(Rect2(r.position, Vector2(r.size.x, 2.0)), Color(0.878, 0.569, 0.220, 1.0))
	draw_rect(r, Color(1.0, 1.0, 1.0, 0.16), false, 1.0)
	_button(Rect2(r.position + Vector2(6, 9), Vector2(26, 30)), "prev", func():
		if battle.sound != null:
			battle.sound.play_ui("click", -9.0)
		step(-1))
	_button(Rect2(r.position + Vector2(W - 64, 9), Vector2(26, 30)), "next", func():
		if battle.sound != null:
			battle.sound.play_ui("click", -9.0)
		step(1))
	_button(Rect2(r.position + Vector2(W - 33, 9), Vector2(26, 30)), "close", func():
		if battle.sound != null:
			battle.sound.play_ui("click", -9.0)
		stop())
	var men: Array = battle.camera_rig.follow_men
	var title: String = str(u.display_name).to_upper()
	var line := ""
	var id := ""
	match _kind:
		"tank":
			id = UnitIcon.for_tank(u)
			line = L.parts(u.status_text(), ", ").to_upper()
		"squad":
			title = (L.w(battle.squad_name(u.team, u.squad_id)) if men.all(func(m): return m.squad_id == u.squad_id) else L.t("SEVERAL UNITS")).to_upper()
			id = UnitIcon.for_men(men if not men.is_empty() else [u], u.team)
			line = "%d MEN" % men.size()
		_:
			id = UnitIcon.for_men([u], u.team)
			line = ("%s · %s" % [str(u.weapon.get("name", "")), L.sentence(u.status_text())]).to_upper()
	UnitIcon.draw(self, id, r.position + Vector2(40, 14), 20.0, CommandBar.C_INK)
	var tw := W - 102.0 - 66.0
	draw_string(sans, r.position + Vector2(102, 20), title, HORIZONTAL_ALIGNMENT_LEFT, tw, 13, Color(0.92, 0.91, 0.89))
	draw_string(mono, r.position + Vector2(102, 37), line, HORIZONTAL_ALIGNMENT_LEFT, tw, 10, Color(0.878, 0.569, 0.220) if _lost == 0.0 else CommandBar.C_BAD)
	var help := "%s EXIT · %s NEXT · WHEEL ZOOM · MMB ORBIT" % [Settings.key_name("follow").to_upper(), Settings.key_name("follow_next").to_upper()]
	var hw := mono.get_string_size(help, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	var pill := Rect2(r.get_center().x - hw * 0.5 - 10.0, r.end.y + 4.0, hw + 20.0, 17.0)
	draw_rect(pill, Color(0.045, 0.052, 0.062, 0.82))
	draw_rect(pill, Color(1.0, 1.0, 1.0, 0.12), false, 1.0)
	draw_string(mono, pill.position + Vector2(10.0, 12.0), help, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.70, 0.72, 0.75))


func _button(b: Rect2, what: String, act: Callable) -> void:
	var over := b.has_point(get_local_mouse_position())
	draw_rect(b, Color(1, 1, 1, 0.16 if over else 0.06))
	var c := b.get_center()
	var ink := CommandBar.C_SEL if over else CommandBar.C_INK
	match what:
		"close":
			draw_line(c - Vector2(5, 5), c + Vector2(5, 5), ink, 2.0, true)
			draw_line(c + Vector2(-5, 5), c + Vector2(5, -5), ink, 2.0, true)
		_:
			var s := 1.0 if what == "next" else -1.0
			draw_polyline(PackedVector2Array([c + Vector2(-3 * s, -6), c + Vector2(3 * s, 0), c + Vector2(-3 * s, 6)]), ink, 2.0, true)
	_hits.append([b, act])
