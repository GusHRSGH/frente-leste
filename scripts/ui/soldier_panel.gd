class_name SoldierPanel
extends Control
## Direct-control infantry HUD & authentic WWII Sniper Scope optics (ZF39 / PU 3.5x).
## Styled identically to TankPanel: frosted dark-glass bottom-left telemetry card + crisp dynamic reticle.

const C_BG := Color(0.055, 0.062, 0.072, 0.88)
const C_BORDER := Color(1.0, 1.0, 1.0, 0.16)
const C_AMBER := Color(0.878, 0.569, 0.220, 1.0)
const C_OK := Color(0.345, 0.757, 0.443, 1.0)
const C_BAD := Color(0.85, 0.24, 0.22, 1.0)
const C_TXT := Color(0.92, 0.91, 0.88, 1.0)
const C_DIM := Color(0.56, 0.58, 0.61, 1.0)
const C_GOLD := Color(0.96, 0.80, 0.30, 1.0)

var battle
var _mono: Font
var _sans: Font


func _init(b) -> void:
	battle = b


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mono = UiKit.mono()
	_sans = UiKit.sans()


func _process(_delta: float) -> void:
	if battle != null and battle.soldier_mode != null and (battle.soldier_mode.map_open or battle.soldier_mode.radial_open or battle.soldier_mode.binoc_open):
		visible = false
		return
	visible = battle != null and battle.soldier_driver != null and battle.soldier_driver.active()
	if visible:
		queue_redraw()


func _txt(p: Vector2, s: String, sz: int, col: Color, mono := true) -> void:
	var f := _mono if mono else _sans
	draw_string(f, p + Vector2(1, 1), s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color(0, 0, 0, 0.72))
	draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)


func _draw() -> void:
	if not visible:
		return
	var drv = battle.soldier_driver
	var s = drv.soldier
	if s == null or not is_instance_valid(s):
		return
	var vs := get_viewport_rect().size
	var sight: bool = battle.camera_rig.sight
	var scoped: bool = sight and drv.has_scope()

	# 1. Center Optics (WWII German ZF39 / Soviet PU 3.5x Sniper Scope) OR Dynamic Tactical Crosshair
	if s.is_active() and not s.is_mortar():
		_draw_reticle(drv, s, vs, sight, scoped)
	if battle.as_soldier:
		return  # SoldierHud tells him the rest

	# 2. Bottom-left Frosted Dark-Glass Soldier Telemetry Card (unified with TankPanel)
	var bw := 364.0
	var bh := 124.0
	var bx := 14.0
	var by := vs.y - bh - 14.0

	# Top keybind strip
	var tip := "WASD MOVE · SHIFT SPRINT · Z/X/C STANCE · LMB FIRE · RMB %s · R RELOAD · G GRENADE · TAB NEXT · T/ESC EXIT" % ("SCOPE" if drv.has_scope() else "AIM")
	var t_r := Rect2(bx, by - 22.0, minf(vs.x - 28.0, 560.0), 18.0)
	draw_rect(t_r, Color(0.04, 0.046, 0.056, 0.80))
	draw_rect(t_r, Color(1.0, 1.0, 1.0, 0.10), false, 1.0)
	_txt(t_r.position + Vector2(8.0, 12.5), tip, 9, C_DIM)

	var r := Rect2(bx, by, bw, bh)
	draw_rect(r, C_BG)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 2.0)), C_AMBER)
	draw_rect(r, C_BORDER, false, 1.0)

	# Header: soldier name + veterancy stars + role/stance badge
	var vet: int = s.vet_level() if s.has_method("vet_level") else 0
	var stars := "★".repeat(vet)
	var hdr := str(s.display_name).to_upper()
	_txt(r.position + Vector2(12.0, 20.0), hdr, 13, C_TXT, false)
	if vet > 0:
		var nw := _sans.get_string_size(hdr, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		_txt(r.position + Vector2(18.0 + nw, 20.0), stars, 12, C_GOLD)

	var p_idx: int = int(s.posture)
	var pst := "PRONE" if p_idx == 2 else ("CROUCH" if p_idx == 1 else "STANDING")
	var cov := s.current_cover() != null if s.has_method("current_cover") else false
	var st_lbl := ("COVER · " + pst) if cov else pst
	var st_col := C_OK if cov else C_AMBER
	var sw := _mono.get_string_size(st_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	_txt(Vector2(r.end.x - 12.0 - sw, r.position.y + 19.0), st_lbl, 10, st_col)

	draw_line(r.position + Vector2(10.0, 28.0), Vector2(r.end.x - 10.0, r.position.y + 28.0), Color(1.0, 1.0, 1.0, 0.10), 1.0)

	# Weapon & live ammo block
	var wname := str(s.weapon.get("name", "RIFLE")).to_upper()
	var mag_c: int = int(s.ammo_mag)
	var mag_max: int = int(s.weapon.get("mag", 5))
	var res_c: int = int(s.ammo_reserve)
	var reloading := float(s.reload_timer) > 0.0
	_txt(r.position + Vector2(12.0, 48.0), wname, 13, C_AMBER)
	var am_txt := "RELOADING..." if reloading else ("%d / %d   (%d RES)" % [mag_c, mag_max, res_c])
	var am_col := C_AMBER if reloading else (C_BAD if mag_c == 0 else C_TXT)
	var aw := _mono.get_string_size(am_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	_txt(Vector2(r.end.x - 12.0 - aw, r.position.y + 48.0), am_txt, 12, am_col)

	# Magazine bar / reload progress
	var mb := Rect2(r.position.x + 12.0, r.position.y + 56.0, bw - 24.0, 5.0)
	draw_rect(mb, Color(0.03, 0.035, 0.042, 0.95))
	var m_frac := clampf(float(mag_c) / float(maxi(1, mag_max)), 0.0, 1.0)
	if reloading:
		var rtot := maxf(float(s.weapon.get("reload", 2.5)), 0.2)
		m_frac = clampf(1.0 - float(s.reload_timer) / rtot, 0.0, 1.0)
	draw_rect(Rect2(mb.position, Vector2(mb.size.x * m_frac, 5.0)), C_AMBER if reloading else (C_OK if m_frac > 0.25 else C_BAD))

	# Grenades + Kills readout
	var gr_txt := "GRENADES [G]: %d" % int(s.grenades)
	_txt(r.position + Vector2(12.0, 78.0), gr_txt, 10, C_TXT if int(s.grenades) > 0 else C_DIM)
	var k_txt := "KILLS: %d" % int(s.kills)
	var kw := _mono.get_string_size(k_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	_txt(Vector2(r.end.x - 12.0 - kw, r.position.y + 78.0), k_txt, 10, C_GOLD if int(s.kills) > 0 else C_DIM)

	# Bottom 3 compact gauges: HEALTH, MORALE, SUPPRESSION
	var gy := r.position.y + 98.0
	var gw := (bw - 44.0) / 3.0
	var gauges := [
		["HEALTH", clampf(float(s.health) / maxf(float(s.max_health), 1.0), 0.0, 1.0), C_OK],
		["MORALE", clampf(float(s.morale) / 100.0, 0.0, 1.0), C_AMBER],
		["SUPP", clampf(float(s.suppression) / 100.0, 0.0, 1.0), C_BAD],
	]
	for gi: int in 3:
		var gx := r.position.x + 12.0 + float(gi) * (gw + 10.0)
		_txt(Vector2(gx, gy - 3.0), str(gauges[gi][0]), 9, C_DIM)
		draw_rect(Rect2(gx, gy + 2.0, gw, 5.0), Color(0.03, 0.035, 0.042, 0.95))
		draw_rect(Rect2(gx, gy + 2.0, gw * float(gauges[gi][1]), 5.0), gauges[gi][2])


func _draw_reticle(drv, s, vs: Vector2, sight: bool, scoped: bool) -> void:
	var c := vs * 0.5
	var eye_p: Vector3 = s.eye_position()
	var aim_p: Vector3 = drv.aim_point
	var dist: float = eye_p.distance_to(aim_p)

	if scoped:
		# Authentic WWII Sniper Scope: German Zielfernrohr 39 (pointed vertical post + horizontal bars)
		# or Soviet PU 3.5x (sharp central needle + flanking heavy posts)
		var rad := minf(vs.x, vs.y) * 0.44
		var band := maxf(vs.x, vs.y)
		var is_german: bool = int(s.team) == 0
		draw_circle(c, rad, Color(0.08, 0.10, 0.06, 0.06) if is_german else Color(0.06, 0.09, 0.09, 0.07))
		draw_arc(c, rad + band * 0.5, 0.0, TAU, 128, Color(0.008, 0.010, 0.012, 0.99), band)
		draw_arc(c, rad - 12.0, 0.0, TAU, 96, Color(0, 0, 0, 0.24), 22.0)
		draw_arc(c, rad - 1.5, 0.0, TAU, 96, Color(0.01, 0.01, 0.01, 0.90), 5.0)
		var ink := Color(0.03, 0.032, 0.028, 0.96)
		# Heavy left/right German/Soviet horizontal posts tapering toward center gap
		var gap := 16.0 if is_german else 14.0
		draw_line(c + Vector2(-rad * 0.96, 0.0), c + Vector2(-gap, 0.0), ink, 3.2)
		draw_line(c + Vector2(gap, 0.0), c + Vector2(rad * 0.96, 0.0), ink, 3.2)
		if is_german:
			# Fine hairline bridging across + classic German pointed vertical aiming picket
			draw_line(c + Vector2(-gap, 0.0), c + Vector2(gap, 0.0), Color(ink.r, ink.g, ink.b, 0.55), 1.0)
			draw_colored_polygon(PackedVector2Array([c, c + Vector2(-3.5, 16.0), c + Vector2(3.5, 16.0)]), ink)
			draw_line(c + Vector2(0.0, 16.0), c + Vector2(0.0, rad * 0.96), ink, 3.6)
		else:
			# Soviet PU 3.5x needle picket + subtle windage ticks
			draw_colored_polygon(PackedVector2Array([c, c + Vector2(-2.6, 18.0), c + Vector2(2.6, 18.0)]), ink)
			draw_line(c + Vector2(0.0, 18.0), c + Vector2(0.0, rad * 0.96), ink, 3.2)
			for tk: int in [1, 2, 3]:
				var dx := float(tk) * 26.0
				draw_line(c + Vector2(dx, -5.0), c + Vector2(dx, 5.0), ink, 1.4)
				draw_line(c + Vector2(-dx, -5.0), c + Vector2(-dx, 5.0), ink, 1.4)
		var sname := "ZF 39 · 4x" if is_german else "PU · 3.5x"
		var nsz := _mono.get_string_size(sname, HORIZONTAL_ALIGNMENT_CENTER, -1, 11)
		_txt(c + Vector2(-nsz.x * 0.5, rad * 0.80), "%s   ·   %d M" % [sname, int(dist)], 11, Color(0.88, 0.85, 0.74, 0.82))
	elif battle.as_soldier and sight and battle.camera_rig.first:
		return  # he has the sights of his weapon before his eye
	else:
		# Dynamic tactical spread crosshair (tightens on crouch/prone/ADS, expands on recoil/movement)
		var base_gap := 6.0 if sight else 11.0
		if int(s.posture) == 2:
			base_gap *= 0.65
		elif int(s.posture) == 1:
			base_gap *= 0.82
		var mv_dir: Vector3 = s.manual_move_dir
		var g: float = base_gap + float(drv.recoil) * 14.0 + (6.0 if mv_dir.length_squared() > 0.01 else 0.0)
		var ln := 7.5 if sight else 9.5
		var col := Color(0.95, 0.94, 0.90, 0.90)
		if drv.aim_hit != null and is_instance_valid(drv.aim_hit) and drv.aim_hit.team != s.team:
			col = C_BAD.lightened(0.18)
		for dir_v: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
			draw_line(c + dir_v * g, c + dir_v * (g + ln), Color(0, 0, 0, 0.65), 3.0)
			draw_line(c + dir_v * g, c + dir_v * (g + ln), col, 1.4)
		draw_circle(c, 1.6, col)
		if battle.as_soldier:
			return
		_txt(c + Vector2(g + ln + 6.0, 14.0), "%d M" % int(dist), 10, Color(col.r, col.g, col.b, 0.80))

	# Target callout above reticle when hovering enemy soldier/tank
	var ho = drv.aim_hit
	if ho != null and is_instance_valid(ho) and ho.team != s.team and not battle.as_soldier:
		var lbl := "%s · %d M" % [str(ho.display_name).to_upper(), int(dist)]
		var lsz := _mono.get_string_size(lbl, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
		var pr := Rect2(c + Vector2(-lsz.x * 0.5 - 7.0, -40.0), Vector2(lsz.x + 14.0, 18.0))
		draw_rect(pr, Color(0.04, 0.048, 0.056, 0.82))
		draw_rect(pr, Color(C_BAD.r, C_BAD.g, C_BAD.b, 0.72), false, 1.0)
		_txt(c + Vector2(-lsz.x * 0.5, -27.5), lbl, 10, C_BAD.lightened(0.22))
