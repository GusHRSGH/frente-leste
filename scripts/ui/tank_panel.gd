class_name TankPanel
extends Control
## Direct-control armoured HUD & historical gunner optics (Defilade frosted dark-glass aesthetic):
##  - Bottom-left tactical card: bevelled top-down tank schematic (hull, tracks, live modules,
##    rotating turret & gun), WWII crew bust indicators, AP/HE/COAX/HULL MG rack with reload bar,
##    armour-angling compass and speedometer.
##  - Historical gunner sight (RMB): German TZF (triangles + mil scale + ballistic range drum) or
##    Soviet TMFD (chevron + deflection ticks + range scale), live convergence ring & target readout.

const TacticalIcons = preload("res://scripts/ui/tactical_icons.gd")

const W := 548.0
const H := 236.0
const C_BG := Color(0.066, 0.074, 0.086, 0.86)
const C_BG_SUB := Color(0.042, 0.048, 0.058, 0.90)
const C_BORDER := Color(1.0, 1.0, 1.0, 0.16)
const C_AMBER := Color(0.878, 0.569, 0.220, 1.0)
const C_OK := Color(0.345, 0.757, 0.443, 1.0)
const C_HIT := Color(0.92, 0.62, 0.20, 1.0)
const C_DEAD := Color(0.84, 0.24, 0.20, 1.0)
const C_TXT := Color(0.918, 0.910, 0.886, 1.0)
const C_DIM := Color(0.557, 0.573, 0.600, 1.0)

var battle
var _font_mono: Font
var _font_sans: Font


func _init(b) -> void:
	battle = b


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font_mono = UiKit.mono()
	_font_sans = UiKit.sans()


func _process(_delta: float) -> void:
	visible = battle.driver != null and battle.driver.active()
	if visible:
		queue_redraw()


func _draw() -> void:
	var t = battle.driver.tank
	if t == null or not is_instance_valid(t):
		return
	var vs := get_viewport_rect().size
	var sight: bool = battle.camera_rig.sight
	_reticle(t, vs, sight)

	var o := Vector2(16.0, vs.y - H - 16.0)
	# Outer subtle drop shadow + frosted dark-glass card
	draw_rect(Rect2(o + Vector2(0, 3), Vector2(W, H)), Color(0.0, 0.0, 0.0, 0.42))
	draw_rect(Rect2(o, Vector2(W, H)), C_BG)
	# Top warm-amber tactical accent bar + crisp 1px border
	draw_rect(Rect2(o, Vector2(W, 2.0)), C_AMBER)
	draw_rect(Rect2(o, Vector2(W, H)), C_BORDER, false, 1.0)

	# Header band
	draw_rect(Rect2(o + Vector2(1, 2), Vector2(W - 2, 26)), C_BG_SUB)
	draw_line(o + Vector2(1, 28), o + Vector2(W - 1, 28), Color(1.0, 1.0, 1.0, 0.10), 1.0)
	var title := "%s  //  %s" % [t.display_name.to_upper(), str(t.def["name"]).to_upper()]
	_text_sans(o + Vector2(12, 20), title, 13, C_TXT)
	var mode_tag := "GUNNER OPTICS  %s" % ("4.5x" if battle.camera_rig.sight_zoom > 0 else "2.5x") if sight else "COMMANDER VIEW"
	var msz := _font_mono.get_string_size(mode_tag, HORIZONTAL_ALIGNMENT_RIGHT, -1, 11)
	_text_mono(o + Vector2(W - msz.x - 12, 19), mode_tag, 11, C_AMBER if sight else C_DIM)

	# Left bay: live damage schematic
	var schem_box := Rect2(o + Vector2(10, 36), Vector2(122, 190))
	draw_rect(schem_box, C_BG_SUB)
	draw_rect(schem_box, Color(1.0, 1.0, 1.0, 0.09), false, 1.0)
	_schematic(t, schem_box.grow(-4.0))

	# Center bay: crew stations (top) + ammo & MG rack (bottom)
	var mid_x := o.x + 142.0
	_crew(t, Vector2(mid_x, o.y + 42.0))
	draw_line(Vector2(mid_x, o.y + 132.0), Vector2(o.x + W - 124.0, o.y + 132.0), Color(1.0, 1.0, 1.0, 0.09), 1.0)
	_ammo(t, Vector2(mid_x, o.y + 142.0))

	# Right bay: armour-angle compass + digital speed/gear readout
	draw_line(Vector2(o.x + W - 118.0, o.y + 36.0), Vector2(o.x + W - 118.0, o.y + H - 10.0), Color(1.0, 1.0, 1.0, 0.09), 1.0)
	_compass(t, Vector2(o.x + W - 59.0, o.y + 88.0), 42.0)
	_speed(t, Vector2(o.x + W - 110.0, o.y + 160.0), 102.0)

	# Compact control bar strip above card
	var keys := "WASD DRIVE · MOUSE AIM · LMB CANNON · SPACE COAX MG · RMB SIGHT · WHEEL ZOOM · 1-%d AMMO · %s/ESC EXIT" % [
		battle.driver.rounds().size(), Settings.key_name("drive_tank")]
	var ksz := _font_mono.get_string_size(keys, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
	var strip := Rect2(o + Vector2(0, -20), Vector2(maxf(W, ksz.x + 16.0), 17.0))
	draw_rect(strip, Color(0.04, 0.045, 0.055, 0.78))
	draw_rect(strip, Color(1.0, 1.0, 1.0, 0.10), false, 1.0)
	_text_mono(strip.position + Vector2(8, 12), keys, 10, C_DIM)


func _text_mono(p: Vector2, s: String, size: int, c: Color) -> void:
	draw_string(_font_mono, p + Vector2(1, 1), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, 0.75))
	draw_string(_font_mono, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, c)


func _text_sans(p: Vector2, s: String, size: int, c: Color) -> void:
	draw_string(_font_sans, p + Vector2(1, 1), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, 0.75))
	draw_string(_font_sans, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, c)


func _state_color(st: int) -> Color:
	return C_OK if st <= 0 else (C_HIT if st == 1 else C_DEAD)


## Detailed bevelled top-down tank schematic: tracks, bevelled hull, internal modules, turret & barrel.
func _schematic(t, r: Rect2) -> void:
	var L_: float = float(t.def["length"])
	var W_: float = float(t.def["width"])
	var k: float = minf((r.size.y - 26.0) / (L_ + 0.5), (r.size.x - 10.0) / (W_ + 0.4))
	var c := r.get_center() + Vector2(0.0, 6.0)
	var to_px := func(x: float, z: float) -> Vector2: return c + Vector2(x, z) * k
	var hw := W_ * 0.5
	var hl := L_ * 0.5
	var tw := 0.34

	# Tracks (segmented military treads, flashing red when broken)
	for side: int in [0, 1]:
		var sx0: float = -hw if side == 0 else hw - tw
		var tr := Rect2(to_px.call(sx0, -hl), Vector2(tw, L_) * k)
		var broken: bool = t.track_broken[side]
		var tcol := C_DEAD if broken else Color(0.14, 0.15, 0.16, 0.96)
		draw_rect(tr, tcol)
		draw_rect(tr, Color(1.0, 1.0, 1.0, 0.14), false, 1.0)
		var steps := maxi(6, int(tr.size.y / 8.0))
		for s in range(1, steps):
			var ly := tr.position.y + tr.size.y * (float(s) / float(steps))
			draw_line(Vector2(tr.position.x + 1, ly), Vector2(tr.end.x - 1, ly), Color(0.0, 0.0, 0.0, 0.55), 1.0)

	# Bevelled armoured hull polygon (tapered nose & rear engine deck)
	var iw := hw - tw * 0.72
	var hull_poly := PackedVector2Array([
		to_px.call(-iw * 0.78, -hl * 0.96),
		to_px.call( iw * 0.78, -hl * 0.96),
		to_px.call( iw,        -hl * 0.72),
		to_px.call( iw,         hl * 0.84),
		to_px.call( iw * 0.82,  hl * 0.96),
		to_px.call(-iw * 0.82,  hl * 0.96),
		to_px.call(-iw,         hl * 0.84),
		to_px.call(-iw,        -hl * 0.72),
	])
	var hullc := Color(0.20, 0.23, 0.21, 0.96) if not t.on_fire else Color(0.55, 0.20, 0.10, 0.96)
	draw_colored_polygon(hull_poly, hullc)
	var hull_closed := hull_poly.duplicate()
	hull_closed.append(hull_poly[0])
	draw_polyline(hull_closed, Color(0.75, 0.78, 0.74, 0.32), 1.2, true)
	# Subtle front glacis slope divider line
	draw_line(to_px.call(-iw * 0.88, -hl * 0.52), to_px.call(iw * 0.88, -hl * 0.52), Color(1.0, 1.0, 1.0, 0.12), 1.0)

	# Internal modules (engine, transmission, ammo, fuel) with crisp status fill
	for m in t.modules:
		if m["id"] == "gun":
			continue
		var p: Vector3 = m["pos"]
		var s: Vector3 = m["size"]
		var mr := Rect2(to_px.call(p.x - s.x * 0.5, p.z - s.z * 0.5), Vector2(s.x, s.z) * k)
		var st: int = int(m["state"])
		var mc := _state_color(st)
		mc.a = 0.26 if st == 0 else 0.78
		draw_rect(mr, mc)
		draw_rect(mr, _state_color(st) if st > 0 else Color(0.7, 0.8, 0.7, 0.28), false, 1.0)

	# Rotating turret ring, mantlet & barrel
	var tp: Array = t.def["turret"]["pos"]
	var ring: float = float(t.def["turret"].get("ring", 1.35))
	var tc: Vector2 = to_px.call(float(tp[0]), float(tp[2]))
	var rad := ring * 0.52 * k
	var gcol := _state_color(t.gun_state)
	if t.turret_jammed:
		gcol = C_HIT
	var gdir := Vector2(-sin(t.turret_yaw), -cos(t.turret_yaw))
	var gright := Vector2(-gdir.y, gdir.x)
	var gl := clampf(float(t.def["muzzle"]) * k, rad + 10.0, 56.0)
	# Barrel with dark outline + gun status core
	draw_line(tc + gdir * (rad * 0.65), tc + gdir * gl, Color(0.0, 0.0, 0.0, 0.85), 5.5)
	draw_line(tc + gdir * (rad * 0.65), tc + gdir * gl, gcol, 2.8)
	# Coaxial MG line indicator beside barrel when firing manually
	if not t.coax_def.is_empty():
		var coax_col := C_AMBER if t.manual_coax_fire else Color(0.65, 0.68, 0.65, 0.45)
		draw_line(tc + gdir * (rad * 0.55) + gright * 3.5, tc + gdir * (rad + 7.0) + gright * 3.5, coax_col, 1.6)
	# Turret body
	draw_circle(tc, rad, Color(0.26, 0.29, 0.27, 0.96))
	draw_arc(tc, rad, 0.0, TAU, 28, C_AMBER if t.turret_jammed else Color(0.86, 0.88, 0.84, 0.55), 1.4, true)
	draw_circle(tc - gdir * (rad * 0.22) - gright * (rad * 0.22), rad * 0.28, Color(0.14, 0.16, 0.15, 0.95))

	# Front direction chevron at top of schematic
	var top_c := Vector2(r.get_center().x, r.position.y + 6.0)
	draw_polyline(PackedVector2Array([top_c + Vector2(-5, 4), top_c, top_c + Vector2(5, 4)]), C_DIM, 1.2, true)
	if t.on_fire:
		_text_mono(Vector2(r.position.x + 4, r.end.y - 4), "FIRE!", 11, C_DEAD)
	elif t.turret_jammed:
		_text_mono(Vector2(r.position.x + 4, r.end.y - 4), "TURRET JAM", 10, C_HIT)


func _crew(t, p: Vector2) -> void:
	_text_mono(p + Vector2(0, 7), "CREW", 10, C_DIM)
	var y := 15.0
	for c in t.crew:
		var st := "OK"
		var col := C_OK
		if not c["alive"]:
			st = "KIA"
			col = C_DEAD
		elif c["out"]:
			st = "BAILED"
			col = C_DIM
		elif c["moving"] > 0.0:
			st = "SWAP"
			col = C_HIT
		elif c["health"] < 100.0:
			st = "%d%%" % int(c["health"])
			col = C_HIT if c["health"] >= 50.0 else C_DEAD
		# WWII tank crewman bust icon (helmet + goggles via TacticalIcons SVG)
		var tint := col if c["alive"] else Color(0.45, 0.22, 0.20, 0.65)
		TacticalIcons.draw(self, "crew_pip", p + Vector2(6.5, y + 3.5), 6.4, tint, true)
		var raw_st: String = L.w(t._station_word(c["seat"])).to_upper()
		var station := raw_st.replace("RADIO OPERATOR", "RADIO OP").replace("COMMANDER", "CMDR")
		var nm: String = str(c["name"])
		if nm.length() > 16:
			nm = nm.left(15) + "."
		_text_mono(p + Vector2(18, y + 8), "%-8s" % station.left(8), 11, C_TXT if c["alive"] else C_DIM)
		_text_mono(p + Vector2(86, y + 8), nm, 11, C_DIM)
		var ssz := _font_mono.get_string_size(st, HORIZONTAL_ALIGNMENT_RIGHT, -1, 11)
		_text_mono(p + Vector2(272 - ssz.x, y + 8), st, 11, col)
		y += 15.5


func _ammo(t, p: Vector2) -> void:
	var r: Array = battle.driver.rounds()
	var x := 0.0
	for i in range(r.size()):
		var k: String = r[i]
		var n: int = int(t.ammo.get(k, 0))
		var hot: bool = t.want_round == k
		var loaded_here: bool = t.loaded == k
		var badge := Rect2(p + Vector2(x, 0), Vector2(86, 22))
		draw_rect(badge, Color(0.18, 0.14, 0.07, 0.92) if hot else C_BG_SUB)
		draw_rect(badge, C_AMBER if hot else Color(1.0, 1.0, 1.0, 0.14), false, 1.4 if hot else 1.0)
		_text_mono(badge.position + Vector2(6, 15), "[%d] %s" % [i + 1, L.w(k).to_upper()], 11, C_AMBER if hot else C_TXT)
		var ntxt := "%d%s" % [n, "*" if loaded_here else ""]
		var nsz := _font_mono.get_string_size(ntxt, HORIZONTAL_ALIGNMENT_RIGHT, -1, 11)
		_text_mono(badge.position + Vector2(badge.size.x - nsz.x - 6, 15), ntxt, 11, C_OK if loaded_here else C_DIM)
		x += 92.0

	# Reload progress bar
	var full: float = float(t.def["gun"]["reload"])
	if t.def["gun"].has("clip") and t.clip_left == int(t.def["gun"]["clip"]) and t.reload_left > full:
		full = float(t.def["gun"]["clip_reload"])
	var frac := 1.0 if t.loaded != "" else clampf(1.0 - t.reload_left / maxf(full, 0.01), 0.0, 1.0)
	var bar := Rect2(p + Vector2(0, 29), Vector2(272, 8))
	draw_rect(bar, C_BG_SUB)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * frac, bar.size.y)), C_OK if t.loaded != "" else C_AMBER)
	draw_rect(bar, Color(1.0, 1.0, 1.0, 0.14), false, 1.0)

	var why: String = t.fire_block()
	var line := "CANNON READY" if why == "" else L.t(why).to_upper()
	if t.def["gun"].has("clip"):
		line += "  ·  CLIP %d" % t.clip_left
	elif why == "loading" and t.reload_left > 0.0:
		line += "  (%.1fs)" % t.reload_left
	_text_mono(p + Vector2(0, 52), line, 11, C_OK if why == "" else C_HIT)
	var mg_str := "COAX %d" % t.coax_ammo
	if not t.hull_def.is_empty():
		mg_str += "  ·  HULL MG %d" % t.hull_ammo
	var gname := str(t.def["gun"]["name"])
	_text_mono(p + Vector2(0, 68), "%s" % gname, 10, C_DIM)
	var mgsz := _font_mono.get_string_size(mg_str, HORIZONTAL_ALIGNMENT_RIGHT, -1, 10)
	_text_mono(p + Vector2(272 - mgsz.x, 68), mg_str, 10, C_AMBER if t.manual_coax_fire else C_TXT)


func _speed(t, p: Vector2, bw: float) -> void:
	var kmh: float = t.kmh()
	var sp_txt := "%2d" % int(round(kmh))
	_text_sans(p + Vector2(12, 22), sp_txt, 24, C_TXT)
	_text_mono(p + Vector2(54, 22), "KM/H", 10, C_DIM)
	var gear := "REVERSE" if t.speed < -0.3 else ("HALTED" if absf(t.speed) < 0.3 else "FORWARD")
	var gcol := C_DIM
	if not t.can_move():
		gear = "IMMOBILISED"
		gcol = C_DEAD
	elif absf(t.speed) >= 0.3:
		gcol = C_OK if t.speed > 0.0 else C_AMBER
	var gsz := _font_mono.get_string_size(gear, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
	_text_mono(p + Vector2((bw - gsz.x) * 0.5, 42), gear, 10, gcol)


## Tactical armour-angling compass: north up, hull bar, turret barrel line, view tick & hull-turret angle.
func _compass(t, c: Vector2, r: float) -> void:
	draw_circle(c, r, C_BG_SUB)
	draw_arc(c, r, 0.0, TAU, 36, Color(1.0, 1.0, 1.0, 0.18), 1.2, true)
	draw_arc(c, r * 0.65, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.06), 1.0, true)
	for k in 8:
		var a := k * PI * 0.25
		var p0 := c + Vector2(cos(a), sin(a)) * (r - 4.0)
		var p1 := c + Vector2(cos(a), sin(a)) * r
		draw_line(p0, p1, Color(1.0, 1.0, 1.0, 0.24), 1.0)
	_text_mono(c + Vector2(-4, -r + 12), "N", 10, C_AMBER)
	var hf: Vector3 = t.hull_forward()
	var hd := Vector2(hf.x, hf.z).normalized()
	var hperp := Vector2(-hd.y, hd.x)
	# Hull outline in compass
	var hp := PackedVector2Array([
		c + hd * (r * 0.52) - hperp * 6.5,
		c + hd * (r * 0.52) + hperp * 6.5,
		c - hd * (r * 0.52) + hperp * 6.5,
		c - hd * (r * 0.52) - hperp * 6.5,
	])
	draw_colored_polygon(hp, Color(0.36, 0.40, 0.35, 0.92))
	draw_line(c + hd * (r * 0.32), c + hd * (r * 0.56), C_TXT, 2.0)
	# Turret barrel pointer
	var tf: Vector3 = t.turret_forward()
	var td := Vector2(tf.x, tf.z).normalized()
	draw_line(c, c + td * (r * 0.88), C_AMBER, 2.4)
	draw_circle(c, 4.5, Color(0.22, 0.24, 0.22))
	# Camera look tick
	var y := deg_to_rad(battle.camera_rig.drive_yaw)
	var vd := Vector2(-sin(y), -cos(y))
	draw_line(c + vd * (r * 0.72), c + vd * r, Color(1.0, 1.0, 1.0, 0.9), 2.0)
	# Relative hull-to-turret angle readout (for armour diamond angling!)
	var rel_deg := int(round(absf(rad_to_deg(wrapf(t.turret_yaw, -PI, PI)))))
	var atxt := "%03d°" % rel_deg
	var asz := _font_mono.get_string_size(atxt, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
	_text_mono(c + Vector2(-asz.x * 0.5, r + 14), atxt, 10, C_DIM)


func _reticle(t, vs: Vector2, sight: bool) -> void:
	var c := vs * 0.5
	var cam: Camera3D = battle.camera_rig.cam
	var aim: Vector3 = battle.driver.aim_point
	var dist: float = t.muzzle_position().distance_to(aim)
	var zoom_x := "4.5x" if battle.camera_rig.sight_zoom > 0 else "2.5x"
	if sight:
		# Historical optical gunsight mask: crisp blackened aperture + metallic ocular bezel
		var rad := minf(vs.x, vs.y) * 0.46
		var band := maxf(vs.x, vs.y)
		draw_arc(c, rad + band * 0.5, 0.0, TAU, 112, Color(0.015, 0.017, 0.020, 0.98), band)
		# Subtle inner optical lens shading ring
		draw_arc(c, rad - 4.0, 0.0, TAU, 96, Color(0.0, 0.0, 0.0, 0.35), 10.0)
		draw_arc(c, rad, 0.0, TAU, 96, Color(0.08, 0.09, 0.10, 0.95), 4.0)
		draw_arc(c, rad + 2.0, 0.0, TAU, 96, Color(1.0, 1.0, 1.0, 0.08), 1.0)
		var ink := Color(0.04, 0.045, 0.04, 0.94)
		if t.team == 0:
			# German TZF 5 / TZF 9 pattern: central aiming post + flanking range triangles + mil ticks + drop ladder
			_post(c, 22.0, 15.0, ink, 72.0)
			for i: int in [-3, -2, -1, 1, 2, 3]:
				var px: float = c.x + float(i) * rad * 0.11
				if abs(i) <= 2:
					_post(Vector2(px, c.y), 11.0, 7.5, ink, 0.0)
				else:
					draw_line(Vector2(px, c.y - 6.0), Vector2(px, c.y + 6.0), ink, 1.3)
			draw_line(c + Vector2(-rad * 0.92, 0), c + Vector2(-rad * 0.38, 0), ink, 1.8)
			draw_line(c + Vector2(rad * 0.38, 0), c + Vector2(rad * 0.92, 0), ink, 1.8)
			# Ballistic range markers along lower stadia
			for ri in range(1, 5):
				var ry := c.y + 24.0 + float(ri) * rad * 0.105
				var tw := 12.0 if ri % 2 == 0 else 7.0
				draw_line(Vector2(c.x - tw, ry), Vector2(c.x + tw, ry), ink, 1.3)
				if ri % 2 == 0:
					draw_string(_font_mono, Vector2(c.x + tw + 6.0, ry + 4.0), "%d" % (ri * 2), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ink)
			# Top etched range drum arc (German TZF drum)
			draw_arc(c, rad * 0.84, -PI * 0.72, -PI * 0.28, 32, Color(0.08, 0.08, 0.07, 0.75), 1.5, true)
			_text_mono(c + Vector2(-42, -rad * 0.74), "TZF  %s" % zoom_x, 12, Color(0.95, 0.92, 0.84, 0.95))
		else:
			# Soviet TMFD-7 / TOD-6 pattern: sharp central chevron, horizontal lead scale & ballistic range ladder
			draw_line(c, c + Vector2(-13, 19), ink, 2.2)
			draw_line(c, c + Vector2(13, 19), ink, 2.2)
			draw_line(c + Vector2(-rad * 0.92, 0), c + Vector2(-22, 0), ink, 1.6)
			draw_line(c + Vector2(22, 0), c + Vector2(rad * 0.92, 0), ink, 1.6)
			for i in range(1, 7):
				var lx := float(i) * rad * 0.12
				var th := 8.0 if i % 2 == 0 else 4.5
				draw_line(c + Vector2(lx, -th), c + Vector2(lx, th), ink, 1.3)
				draw_line(c + Vector2(-lx, -th), c + Vector2(-lx, th), ink, 1.3)
			# Vertical ballistic ladder for AP / HE
			draw_line(c + Vector2(0, 26), c + Vector2(0, rad * 0.74), ink, 1.2)
			for ri in range(1, 6):
				var ry := c.y + 26.0 + float(ri) * rad * 0.092
				var tw := 11.0 if ri % 2 == 0 else 6.0
				draw_line(Vector2(c.x - tw, ry), Vector2(c.x + tw, ry), ink, 1.3)
				if ri % 2 == 0:
					draw_string(_font_mono, Vector2(c.x + tw + 6.0, ry + 4.0), "%d" % (ri * 2), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ink)
			_text_mono(c + Vector2(-46, -rad * 0.74), "TMFD  %s" % zoom_x, 12, Color(0.95, 0.92, 0.84, 0.95))

		# Clean ocular telemetry readout (bottom-left & bottom-right inside aperture)
		var rng_m := int(dist) if dist < 100.0 else int(round(dist / 25.0) * 25.0)
		var loaded_lbl: String = t.loaded if t.loaded != "" else (t.want_round + "...")
		_text_mono(c + Vector2(-rad * 0.62, rad * 0.74), "RNG  %d M" % rng_m, 13, Color(0.95, 0.88, 0.68, 0.92))
		_text_mono(c + Vector2(rad * 0.24, rad * 0.74), "%s  %s" % [loaded_lbl, "RDY" if t.fire_block() == "" else "LOAD"], 13, C_OK if t.fire_block() == "" else C_AMBER)
	else:
		# Crisp tactical third-person commander crosshair
		var col := Color(0.95, 0.94, 0.90, 0.88)
		draw_line(c + Vector2(-13, 0), c + Vector2(-4, 0), Color(0, 0, 0, 0.65), 3.0)
		draw_line(c + Vector2(4, 0), c + Vector2(13, 0), Color(0, 0, 0, 0.65), 3.0)
		draw_line(c + Vector2(0, -13), c + Vector2(0, -4), Color(0, 0, 0, 0.65), 3.0)
		draw_line(c + Vector2(0, 4), c + Vector2(0, 13), Color(0, 0, 0, 0.65), 3.0)
		draw_line(c + Vector2(-12, 0), c + Vector2(-4, 0), col, 1.4)
		draw_line(c + Vector2(4, 0), c + Vector2(12, 0), col, 1.4)
		draw_line(c + Vector2(0, -12), c + Vector2(0, -4), col, 1.4)
		draw_line(c + Vector2(0, 4), c + Vector2(0, 12), col, 1.4)
		_text_mono(c + Vector2(16, 18), "%d M" % int(dist), 11, col)

	# Enemy target telemetry under crosshair (name + AP penetration estimate!)
	var hit_obj = battle.driver.aim_hit
	if hit_obj != null and is_instance_valid(hit_obj) and hit_obj.has_method("is_tank") and hit_obj.team != t.team:
		var pen_ok: bool = t._can_penetrate(hit_obj, dist)
		var tag_txt := "%s · %s" % [hit_obj.display_name.to_upper(), "PEN LIKELY" if pen_ok else "ARMOUR THICK"]
		var tsz := _font_mono.get_string_size(tag_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 11)
		_text_mono(c + Vector2(-tsz.x * 0.5, -24.0), tag_txt, 11, C_OK if pen_ok else C_DEAD)

	# Real 3D barrel convergence ring (slides onto crosshair as turret traverses)
	var gp: Vector3 = t.muzzle_position() + t.gun_direction() * maxf(dist, 20.0)
	if not cam.is_position_behind(gp):
		var sp := cam.unproject_position(gp)
		var on: bool = sp.distance_to(c) < 7.0
		var why: String = t.fire_block()
		var rc := C_OK if (why == "" and on) else (C_AMBER if why == "" else C_DEAD)
		rc.a = 0.92
		draw_arc(sp, 15.0, 0.0, TAU, 32, Color(0, 0, 0, 0.55), 3.4, true)
		draw_arc(sp, 15.0, 0.0, TAU, 32, rc, 1.8, true)
		draw_circle(sp, 2.0, rc)
		if why != "" and t.reload_left > 0.0:
			var full: float = float(t.def["gun"]["reload"])
			var frac := clampf(1.0 - t.reload_left / maxf(full, 0.01), 0.0, 1.0)
			draw_arc(sp, 20.0, -PI * 0.5, -PI * 0.5 + TAU * frac, 32, Color(0.95, 0.93, 0.88, 0.85), 2.0, true)


func _post(base: Vector2, h: float, w: float, col: Color, stem: float) -> void:
	draw_colored_polygon(PackedVector2Array([base, base + Vector2(-w * 0.5, h), base + Vector2(w * 0.5, h)]), col)
	if stem > 0.0:
		draw_line(base + Vector2(0, h), base + Vector2(0, h + stem), col, 2.0)
