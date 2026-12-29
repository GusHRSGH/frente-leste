class_name FollowView
extends Control
## Follow mode (F): the camera goes down behind a man, a squad or a tank and stays with him while orders
## work as always. The wheel comes closer, the middle button looks round, Tab goes on to the next one,
## moving the camera, F or Esc gives the old view back. When the man falls it stays with him for a
## moment and then goes on to the nearest of his comrades.

const W := 490.0
const H := 78.0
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
	var men: Array = sel.filter(func(u): return not u.has_method("is_tank") and not u.has_method("is_field_gun"))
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
	_kind = "tank" if (u.has_method("is_tank") or u.has_method("is_field_gun")) else ("man" if units.size() == 1 else "squad")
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
	var direct: bool = (battle.driver != null and battle.driver.active()) or (battle.soldier_driver != null and battle.soldier_driver.active())
	visible = on() and not direct and not battle.background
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
	var r := Rect2((get_viewport_rect().size.x - W) * 0.5, 82.0, W, H)
	# Frosted dark-glass Follow Camera telemetry card matching the Tank HUD aesthetic
	draw_rect(Rect2(r.position + Vector2(0, 3), r.size), Color(0.0, 0.0, 0.0, 0.42))
	draw_rect(r, Color(0.058, 0.066, 0.078, 0.90))
	draw_rect(Rect2(r.position, Vector2(r.size.x, 2.0)), Color(0.878, 0.569, 0.220, 1.0))
	draw_rect(r, Color(1.0, 1.0, 1.0, 0.16), false, 1.0)

	# Left / right cycle buttons & exit button
	_button(Rect2(r.position + Vector2(6, 22), Vector2(24, 34)), "prev", func():
		if battle.sound != null:
			battle.sound.play_ui("click", -9.0)
		step(-1))
	_button(Rect2(r.position + Vector2(W - 60, 22), Vector2(24, 34)), "next", func():
		if battle.sound != null:
			battle.sound.play_ui("click", -9.0)
		step(1))
	_button(Rect2(r.position + Vector2(W - 31, 22), Vector2(24, 34)), "close", func():
		if battle.sound != null:
			battle.sound.play_ui("click", -9.0)
		stop())

	var men: Array = battle.camera_rig.follow_men
	var title: String = str(u.display_name).to_upper()
	var sub_line := ""
	var id := ""
	var morale_v := 1.0
	var sup_v := 0.0
	var ammo_txt := ""
	var stance_txt := ""
	var stance_col := Color(0.75, 0.78, 0.80)

	match _kind:
		"tank":
			id = UnitIcon.for_tank(u)
			sub_line = L.parts(u.status_text(), ", ").to_upper()
			morale_v = clampf(float(u.nerve) / 100.0, 0.0, 1.0)
			ammo_txt = "SHELLS %d" % int(u.ammo_total())
			stance_txt = "%d KM/H" % roundi(absf(float(u.kmh())))
			stance_col = Color(0.878, 0.569, 0.220)
		"squad":
			title = (L.w(battle.squad_name(u.team, u.squad_id)) if men.all(func(m): return m.squad_id == u.squad_id) else L.t("SEVERAL UNITS")).to_upper()
			id = UnitIcon.for_men(men if not men.is_empty() else [u], u.team)
			var m_sum := 0.0
			var s_sum := 0.0
			var cov_cnt := 0
			for m_u in men:
				m_sum += float(m_u.morale)
				s_sum += float(m_u.suppression)
				if m_u.current_cover() != null:
					cov_cnt += 1
			var n_m := maxi(1, men.size())
			morale_v = clampf((m_sum / float(n_m)) / 100.0, 0.0, 1.0)
			sup_v = clampf((s_sum / float(n_m)) / 100.0, 0.0, 1.0)
			sub_line = "%d ACTIVE MEN · %d IN COVER" % [men.size(), cov_cnt]
			stance_txt = "IN COVER" if cov_cnt > 0 else "OPEN GROUND"
			stance_col = Color(0.345, 0.757, 0.443) if cov_cnt > 0 else Color(0.878, 0.569, 0.220)
		_:
			id = UnitIcon.for_men([u], u.team)
			var wname := str(u.weapon.get("name", "RIFLE")).to_upper()
			sub_line = ("%s · %s" % [wname, L.sentence(u.status_text())]).to_upper()
			morale_v = clampf(float(u.morale) / 100.0, 0.0, 1.0)
			sup_v = clampf(float(u.suppression) / 100.0, 0.0, 1.0)
			var mag_c: int = int(u.ammo_mag) if "ammo_mag" in u else 0
			var mag_max: int = int(u.weapon.get("mag", 5))
			var tot_r: int = int(u.ammo_reserve) if "ammo_reserve" in u else (int(u.total_ammo()) if u.has_method("total_ammo") else 0)
			ammo_txt = "%d/%d  (%d RDS)" % [mag_c, mag_max, tot_r]
			var cov = u.current_cover() if u.has_method("current_cover") else null
			var p_idx: int = int(u.posture) if "posture" in u else 0
			var pst := "PRONE" if p_idx == 2 else ("CROUCH" if p_idx == 1 else "STANDING")
			stance_txt = ("COVER · " + pst) if cov != null else pst
			stance_col = Color(0.345, 0.757, 0.443) if cov != null else Color(0.878, 0.569, 0.220)

	# Portrait / tactical icon box
	var pbox := Rect2(r.position + Vector2(36, 12), Vector2(54, 54))
	draw_rect(pbox, Color(0.036, 0.042, 0.050, 0.95))
	draw_rect(pbox, Color(1.0, 1.0, 1.0, 0.14), false, 1.0)
	UnitIcon.draw(self, id, pbox.position + Vector2(4, 15), 22.0, CommandBar.C_INK)

	# Main telemetry column
	var tx := r.position.x + 100.0
	var tw := W - 168.0
	draw_string(sans, Vector2(tx, r.position.y + 21.0), title, HORIZONTAL_ALIGNMENT_LEFT, tw, 14, Color(0.93, 0.92, 0.89))
	if ammo_txt != "":
		var asz := mono.get_string_size(ammo_txt, HORIZONTAL_ALIGNMENT_RIGHT, -1, 10)
		draw_string(mono, Vector2(r.position.x + W - 68.0 - asz.x, r.position.y + 20.0), ammo_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.92, 0.86, 0.70))

	draw_string(mono, Vector2(tx, r.position.y + 37.0), sub_line, HORIZONTAL_ALIGNMENT_LEFT, tw, 10, Color(0.878, 0.569, 0.220) if _lost == 0.0 else CommandBar.C_BAD)

	# Live Morale & Suppression gauges + Cover/Stance pill
	var gy := r.position.y + 52.0
	var bw := 98.0
	draw_string(mono, Vector2(tx, gy + 1.0), "MORALE", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.56, 0.58, 0.61))
	var m_bg := Rect2(tx, gy + 5.0, bw, 5.0)
	draw_rect(m_bg, Color(0.03, 0.035, 0.04, 0.95))
	var m_col := Color(0.345, 0.757, 0.443) if morale_v > 0.55 else (Color(0.878, 0.569, 0.220) if morale_v > 0.30 else CommandBar.C_BAD)
	draw_rect(Rect2(m_bg.position, Vector2(bw * morale_v, 5.0)), m_col)

	var sx := tx + bw + 14.0
	draw_string(mono, Vector2(sx, gy + 1.0), "SUPPRESSION", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.56, 0.58, 0.61))
	var s_bg := Rect2(sx, gy + 5.0, bw, 5.0)
	draw_rect(s_bg, Color(0.03, 0.035, 0.04, 0.95))
	var s_col := CommandBar.C_BAD if sup_v > 0.60 else Color(0.92, 0.64, 0.24)
	draw_rect(Rect2(s_bg.position, Vector2(bw * sup_v, 5.0)), s_col)

	# Cover / Stance badge on the right side of the gauge row
	var st_sz := mono.get_string_size(stance_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9)
	var st_r := Rect2(r.position.x + W - 68.0 - st_sz.x - 12.0, gy - 5.0, st_sz.x + 12.0, 16.0)
	draw_rect(st_r, Color(0.035, 0.042, 0.052, 0.92))
	draw_rect(st_r, Color(stance_col.r, stance_col.g, stance_col.b, 0.65), false, 1.0)
	draw_string(mono, st_r.position + Vector2(6.0, 11.0), stance_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, stance_col)

	var help := "%s EXIT · %s NEXT · WHEEL ZOOM · MMB ORBIT" % [Settings.key_name("follow").to_upper(), Settings.key_name("follow_next").to_upper()]
	var hw := mono.get_string_size(help, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	var pill := Rect2(r.get_center().x - hw * 0.5 - 10.0, r.end.y + 4.0, hw + 20.0, 17.0)
	draw_rect(pill, Color(0.045, 0.052, 0.062, 0.84))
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
