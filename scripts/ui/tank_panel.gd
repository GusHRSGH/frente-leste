class_name TankPanel
extends Control
## The panel of the tank the player drives: the damage silhouette, the crew at their stations,
## rounds and loading, speed and a compass for hull and turret. Also draws the crosshair
## (behind the tank) or the gunner's sight reticle, with a ring where the gun really points.

const W := 470.0
const H := 236.0
const C_BG := Color(0.05, 0.05, 0.045, 0.82)
const C_OK := Color(0.62, 0.68, 0.58)
const C_HIT := Color(0.95, 0.65, 0.2)
const C_DEAD := Color(0.9, 0.2, 0.15)
const C_TXT := Color(0.92, 0.9, 0.84)
const C_DIM := Color(0.6, 0.6, 0.56)

var battle
var _font: Font


func _init(b) -> void:
	battle = b


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = UiKit.mono()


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
	var o := Vector2(14.0, vs.y - H - 14.0)
	draw_rect(Rect2(o, Vector2(W, H)), C_BG)
	draw_rect(Rect2(o, Vector2(W, H)), Color(0.45, 0.42, 0.32, 0.8), false, 1.0)
	_text(o + Vector2(10, 20), "%s  -  %s" % [t.display_name, t.def["name"]], 15, Color(0.78, 0.7, 0.48))
	_silhouette(t, Rect2(o + Vector2(10, 40), Vector2(110, 188)))
	_crew(t, o + Vector2(132, 46))
	_ammo(t, o + Vector2(132, 150))
	_compass(t, o + Vector2(W - 58, 80), 42.0)
	_speed(t, o + Vector2(W - 110, 150))
	# Controls, small, above the panel.
	var keys := L.tf("WASD drive  mouse aim  LMB fire  RMB sight  wheel zoom  1-%d round  %s/ESC leave", [
		battle.driver.rounds().size(), Settings.key_name("drive_tank")])
	_text(o + Vector2(0, -8), keys, 12, C_DIM)


func _text(p: Vector2, s: String, size: int, c: Color) -> void:
	draw_string(_font, p + Vector2(1, 1), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, 0.8))
	draw_string(_font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, c)


func _state_color(st: int) -> Color:
	return C_OK if st <= 0 else (C_HIT if st == 1 else C_DEAD)


## Top view: hull, tracks, the modules where they sit, the turret turned as it is.
func _silhouette(t, r: Rect2) -> void:
	var L_: float = t.def["length"]
	var W_: float = t.def["width"]
	var k: float = minf(r.size.y / (L_ + 0.4), r.size.x / (W_ + 0.4))
	var c := r.get_center()
	var to_px := func(x: float, z: float) -> Vector2: return c + Vector2(x, z) * k
	var hull := Rect2(to_px.call(-W_ * 0.5, -L_ * 0.5), Vector2(W_, L_) * k)
	var tw := 0.34 * k
	var hullc := Color(0.3, 0.32, 0.28) if not t.on_fire else Color(0.55, 0.25, 0.1)
	draw_rect(hull, hullc)
	for side in [0, 1]:
		var x0: float = hull.position.x if side == 0 else hull.end.x - tw
		var col := C_DEAD if t.track_broken[side] else Color(0.18, 0.18, 0.16)
		draw_rect(Rect2(Vector2(x0, hull.position.y), Vector2(tw, hull.size.y)), col)
	for m in t.modules:
		if m["id"] == "gun":
			continue
		var p: Vector3 = m["pos"]
		var s: Vector3 = m["size"]
		var mr := Rect2(to_px.call(p.x - s.x * 0.5, p.z - s.z * 0.5), Vector2(s.x, s.z) * k)
		draw_rect(mr, _state_color(m["state"]).darkened(0.25))
		draw_rect(mr, Color(0, 0, 0, 0.6), false, 1.0)
	# Turret and gun.
	var tp: Array = t.def["turret"]["pos"]
	var ring: float = float(t.def["turret"].get("ring", 1.4))
	var tc: Vector2 = to_px.call(float(tp[0]), float(tp[2]))
	var gcol := _state_color(t.gun_state)
	if t.turret_jammed:
		gcol = C_HIT
	draw_circle(tc, ring * 0.5 * k, Color(0.36, 0.38, 0.33))
	draw_arc(tc, ring * 0.5 * k, 0.0, TAU, 24, Color(0, 0, 0, 0.6), 1.0)
	var gdir := Vector2(-sin(t.turret_yaw), -cos(t.turret_yaw))
	var gl := minf(float(t.def["muzzle"]) * k, tc.y - r.position.y + 6.0) if gdir.y < 0.0 else float(t.def["muzzle"]) * k
	draw_line(tc, tc + gdir * gl, gcol, 3.0)
	if t.on_fire:
		_text(Vector2(hull.position.x - 2, hull.end.y + 2), L.t("FIRE"), 12, C_DEAD)


func _crew(t, p: Vector2) -> void:
	var y := 0.0
	for c in t.crew:
		var st := ""
		var col := C_TXT
		if not c["alive"]:
			st = L.t("KIA")
			col = C_DEAD
		elif c["out"]:
			st = L.t("bailed out")
			col = C_DIM
		elif c["moving"] > 0.0:
			st = L.t("changing seats")
			col = C_HIT
		elif c["health"] < 100.0:
			st = "%d%%" % int(c["health"])
			col = C_HIT if c["health"] >= 50.0 else C_DEAD
		else:
			st = L.t("ok")
		var station: String = L.w(t._station_word(c["seat"]))
		var nm: String = str(c["name"])
		if nm.length() > 18:
			nm = nm.left(17) + "."
		_text(p + Vector2(0, y), "%-11s %-18s" % [station.left(11), nm], 12, C_DIM)
		_text(p + Vector2(222, y), st, 12, col)
		y += 16.0


func _ammo(t, p: Vector2) -> void:
	var r: Array = battle.driver.rounds()
	var x := 0.0
	for i in range(r.size()):
		var k: String = r[i]
		var n: int = int(t.ammo.get(k, 0))
		var hot: bool = t.want_round == k
		var txt := "%d %s %d" % [i + 1, L.w(k), n]
		if t.loaded == k:
			txt += " *"
		_text(p + Vector2(x, 0), txt, 14, Color(0.95, 0.85, 0.45) if hot else C_TXT)
		x += 92.0
	# Loading bar.
	var full: float = float(t.def["gun"]["reload"])
	if t.def["gun"].has("clip") and t.clip_left == int(t.def["gun"]["clip"]) and t.reload_left > full:
		full = float(t.def["gun"]["clip_reload"])
	var frac := 1.0 if t.loaded != "" else clampf(1.0 - t.reload_left / maxf(full, 0.01), 0.0, 1.0)
	var bar := Rect2(p + Vector2(0, 10), Vector2(200, 9))
	draw_rect(bar, Color(0.15, 0.15, 0.13))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * frac, bar.size.y)), C_OK if t.loaded != "" else C_HIT)
	var why: String = t.fire_block()
	var line := L.t("READY") if why == "" else L.t(why).to_upper()
	if t.def["gun"].has("clip"):
		line += "   " + L.tf("magazine %d", [t.clip_left])
	_text(p + Vector2(0, 38), line, 13, C_OK if why == "" else C_HIT)
	_text(p + Vector2(0, 58), L.tf("%s  coax %d", [t.def["gun"]["name"], t.coax_ammo]), 12, C_DIM)


func _speed(t, p: Vector2) -> void:
	var kmh := absf(t.speed) * 3.6
	_text(p, "%2d km/h" % int(round(kmh)), 18, C_TXT)
	var gear := L.t("reverse") if t.speed < -0.3 else (L.t("stopped") if absf(t.speed) < 0.3 else L.t("ahead"))
	if not t.can_move():
		gear = L.t("immobilised")
	_text(p + Vector2(0, 20), gear, 12, C_DEAD if not t.can_move() else C_DIM)


## Compass: north up; the hull (long bar), the turret (gun line) and where the view looks.
func _compass(t, c: Vector2, r: float) -> void:
	draw_circle(c, r, Color(0.1, 0.1, 0.09, 0.9))
	draw_arc(c, r, 0.0, TAU, 32, Color(0.5, 0.48, 0.4), 1.0)
	_text(c + Vector2(-4, -r + 12), "N", 11, C_DIM)
	var hf: Vector3 = t.hull_forward()
	var hd := Vector2(hf.x, hf.z).normalized()
	draw_line(c - hd * r * 0.55, c + hd * r * 0.55, Color(0.45, 0.47, 0.4), 9.0)
	var tf: Vector3 = t.turret_forward()
	var td := Vector2(tf.x, tf.z).normalized()
	draw_line(c, c + td * r * 0.9, Color(0.9, 0.85, 0.6), 2.5)
	var y := deg_to_rad(battle.camera_rig.drive_yaw)
	var vd := Vector2(-sin(y), -cos(y))
	draw_line(c + vd * r * 0.7, c + vd * r, Color(1, 1, 1, 0.8), 2.0)


func _reticle(t, vs: Vector2, sight: bool) -> void:
	var c := vs * 0.5
	var cam: Camera3D = battle.camera_rig.cam
	var aim: Vector3 = battle.driver.aim_point
	var dist: float = t.muzzle_position().distance_to(aim)
	if sight:
		# The round field of the sight; outside it, the dark inside of the turret.
		var rad := minf(vs.x, vs.y) * 0.46
		var band := maxf(vs.x, vs.y)
		draw_arc(c, rad + band * 0.5, 0.0, TAU, 96, Color(0.02, 0.02, 0.02), band)
		draw_arc(c, rad, 0.0, TAU, 96, Color(0, 0, 0, 0.9), 3.0)
		var ink := Color(0.05, 0.05, 0.05, 0.95)
		if t.team == 0:
			# German pattern: a tall centre post with two smaller ones each side.
			_post(c, 26.0, 18.0, ink)
			for i in [-2, -1, 1, 2]:
				_post(c + Vector2(i * rad * 0.16, 0), 13.0, 9.0, ink)
			draw_line(c + Vector2(-rad, 0), c + Vector2(-rad * 0.36, 0), ink, 1.5)
			draw_line(c + Vector2(rad * 0.36, 0), c + Vector2(rad, 0), ink, 1.5)
		else:
			# Soviet pattern: the chevron with a horizontal line and range ticks.
			draw_line(c, c + Vector2(-14, 20), ink, 2.0)
			draw_line(c, c + Vector2(14, 20), ink, 2.0)
			draw_line(c + Vector2(-rad, 0), c + Vector2(-26, 0), ink, 1.5)
			draw_line(c + Vector2(26, 0), c + Vector2(rad, 0), ink, 1.5)
			for i in range(1, 6):
				var x := i * rad * 0.15
				draw_line(c + Vector2(x, -5), c + Vector2(x, 5), ink, 1.2)
				draw_line(c + Vector2(-x, -5), c + Vector2(-x, 5), ink, 1.2)
		_text(c + Vector2(-rad * 0.7, rad * 0.75), "%d m" % (int(dist) if dist < 100.0 else int(round(dist / 50.0) * 50.0)), 14, Color(0.95, 0.9, 0.7))
	else:
		var col := Color(1, 1, 1, 0.85)
		draw_line(c + Vector2(-10, 0), c + Vector2(-3, 0), col, 1.5)
		draw_line(c + Vector2(3, 0), c + Vector2(10, 0), col, 1.5)
		draw_line(c + Vector2(0, -10), c + Vector2(0, -3), col, 1.5)
		draw_line(c + Vector2(0, 3), c + Vector2(0, 10), col, 1.5)
		_text(c + Vector2(14, 18), "%d m" % int(dist), 12, Color(1, 1, 1, 0.8))
	# Where the gun really points: a ring that slides onto the crosshair as the turret comes round.
	var gp: Vector3 = t.muzzle_position() + t.gun_direction() * maxf(dist, 20.0)
	if not cam.is_position_behind(gp):
		var sp := cam.unproject_position(gp)
		var on: bool = sp.distance_to(c) < 6.0
		var why: String = t.fire_block()
		var rc := Color(0.4, 1.0, 0.4, 0.9) if why == "" and on else (Color(1.0, 0.8, 0.3, 0.9) if why == "" else Color(1.0, 0.35, 0.3, 0.9))
		draw_arc(sp, 16.0, 0.0, TAU, 28, rc, 2.0)
		if why == "" and t.loaded != "":
			pass
		elif t.reload_left > 0.0:
			var full: float = float(t.def["gun"]["reload"])
			draw_arc(sp, 20.0, -PI / 2, -PI / 2 + TAU * clampf(1.0 - t.reload_left / maxf(full, 0.01), 0.0, 1.0), 28, Color(1, 1, 1, 0.6), 2.0)


func _post(base: Vector2, h: float, w: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([base, base + Vector2(-w * 0.5, h), base + Vector2(w * 0.5, h)]), col)
	draw_line(base + Vector2(0, h), base + Vector2(0, h + 60.0), col, 2.0)
