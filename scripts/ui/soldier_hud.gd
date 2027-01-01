class_name SoldierHud
extends Control
## What one man sees on the screen in soldier mode: a compass, the order he was given and where, his weapon and how he
## holds himself, his comrades, and what his hands could do here. No map and no lists (the user's choice: balanced).

const INK := Color(0.95, 0.93, 0.87)
const DIM := Color(0.76, 0.75, 0.70, 0.85)
const AMBER := Color(0.94, 0.68, 0.32)
const RED := Color(0.90, 0.34, 0.26)
const MATE := Color(0.72, 0.84, 0.62)
const SHADE := Color(0.0, 0.0, 0.0, 0.62)

var sb: SoldierBattle
var battle
var _sans: Font
var _vignette: ColorRect
var _hurt := 0.0
var _k := 1.0
var _order_t := 10.0
var _shown_order := ""


func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_sans = UiKit.sans()
	_vignette = ColorRect.new()
	_vignette.mouse_filter = MOUSE_FILTER_IGNORE
	_vignette.show_behind_parent = true
	var sh := Shader.new()
	sh.code = "shader_type canvas_item;\nuniform float hurt = 0.0;\nuniform float fear = 0.0;\nuniform float black = 0.0;\nvoid fragment() {\n	float d = length((UV - 0.5) * vec2(1.25, 1.05));\n	float e = smoothstep(0.34, 0.80, d);\n	float a = max(e * max(hurt * 0.85, fear * 0.8), black);\n	COLOR = vec4(vec3(0.15, 0.012, 0.008) * hurt * (1.0 - black), a);\n}\n"
	_vignette.material = ShaderMaterial.new()
	_vignette.material.shader = sh
	add_child(_vignette)


func _process(delta: float) -> void:
	size = get_viewport_rect().size
	_k = clampf(size.y / 900.0, 0.75, 2.5)
	var s = sb.man
	var fear := 0.0
	var black := 0.0
	var worst := 0.0
	if s != null and is_instance_valid(s) and sb.ride == null:
		if battle.sim_time - float(s.last_hit_time) < 0.3:
			_hurt = 1.0
		worst = clampf((55.0 - float(s.health)) / 55.0, 0.0, 1.0) * 0.45 if s.is_active() else 0.9
		fear = clampf((float(s.suppression) - 25.0) / 75.0, 0.0, 1.0)
	if sb._next != null:
		black = clampf(1.0 - sb._wait / 2.2, 0.0, 1.0)
	_hurt = maxf(worst, _hurt - delta * 1.4)
	_vignette.size = size
	_vignette.material.set_shader_parameter("hurt", _hurt)
	_vignette.material.set_shader_parameter("fear", fear)
	_vignette.material.set_shader_parameter("black", black)
	if sb.order_text() != _shown_order:
		_shown_order = sb.order_text()
		_order_t = 0.0
	_order_t += delta
	queue_redraw()


func _say(at: Vector2, text: String, sz: float, col: Color, side := 0) -> void:  # side: -1 ends there, 0 centred, 1 begins
	var z := roundi(sz * _k)
	var w := _sans.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, z).x
	var p := at - Vector2([w, w * 0.5, 0.0][side + 1], 0.0)
	draw_string_outline(_sans, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, z, roundi(4 * _k), Color(0, 0, 0, 0.55 * col.a))
	draw_string(_sans, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, z, col)


func _draw() -> void:
	if battle == null or battle.game_over or sb.pointer():
		return
	var mid := size.x * 0.5
	_compass(Vector2(mid, 26.0 * _k))
	_say(Vector2(24.0 * _k, 34.0 * _k), sb.phase(), 18, INK, 1)
	var left := sb.clock()
	if left > 0.0:
		_say(Vector2(24.0 * _k, 56.0 * _k), "%d:%02d left" % [int(left) / 60, int(left) % 60], 15, DIM, 1)
	if _shown_order != "" and sb.ended == "" and sb._next == null:
		_say(Vector2(mid, 78.0 * _k), _shown_order, 20 if _order_t < 5.0 else 17, AMBER if _order_t < 5.0 else DIM)
	if sb.notice_t > 0.0:
		var c := INK
		c.a = clampf(sb.notice_t, 0.0, 1.0)
		_say(Vector2(mid, size.y * 0.30), sb.notice, 24, c)
	if sb.ended != "" or sb._next != null:
		return
	_place()
	_comrades()
	_hands()
	_weapon()
	if sb.show_squad > 0.0:
		_list()
	if sb.leads():
		_say(Vector2(mid, size.y - 20.0 * _k), "Your squad:   1 follow   2 hold   3 attack there   4 on their own", 14, DIM)
	if sb.man != null and is_instance_valid(sb.man) and sb.ride == null and sb.man.is_mortar():
		_mortar()


func _compass(at: Vector2) -> void:
	var half := 190.0 * _k
	var yaw: float = -battle.camera_rig.drive_yaw  # north is -Z
	draw_rect(Rect2(at - Vector2(half, 14.0 * _k), Vector2(half * 2.0, 27.0 * _k)), Color(0, 0, 0, 0.28))
	for d in range(0, 360, 15):
		var off := wrapf(float(d) - yaw, -180.0, 180.0)
		if absf(off) > 60.0:
			continue
		var x := at.x + off / 60.0 * half
		var col := INK
		col.a = 1.0 - absf(off) / 66.0
		if d % 45 == 0:
			_say(Vector2(x, at.y + 6.0 * _k), ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][d / 45], 17 if d % 90 == 0 else 13, col)
		else:
			draw_line(Vector2(x, at.y - 4.0 * _k), Vector2(x, at.y + 4.0 * _k), col, maxf(1.0, _k))
	if sb.order["kind"] in ["move", "hold"]:
		var to: Vector3 = sb.order["pos"] - sb.here()
		var off := wrapf(rad_to_deg(atan2(to.x, -to.z)) - yaw, -180.0, 180.0)
		_diamond(Vector2(at.x + clampf(off / 60.0, -1.0, 1.0) * half, at.y + 16.0 * _k), 5.0 * _k, AMBER)
	draw_line(at + Vector2(0, -16.0 * _k), at + Vector2(0, -9.0 * _k), AMBER, 2.0 * _k)


func _diamond(at: Vector2, r: float, col: Color) -> void:
	for e in [[r + 2.0, SHADE], [r, col]]:
		draw_colored_polygon(PackedVector2Array([at + Vector2(0, -e[0]), at + Vector2(e[0], 0), at + Vector2(0, e[0]), at + Vector2(-e[0], 0)]), e[1])


func _on(p: Vector3):
	var cam: Camera3D = battle.camera_rig.cam
	return null if cam.is_position_behind(p) else cam.unproject_position(p)


func _place() -> void:
	if sb.order["kind"] not in ["move", "hold"]:
		return
	var p: Vector3 = battle.terrain.on_ground(sb.order["pos"]) + Vector3(0.0, 2.6, 0.0)
	var away: float = sb.here().distance_to(sb.order["pos"])
	if away < float(sb.order["r"]) * 0.7:
		return
	var at = _on(p)
	if at == null or not Rect2(Vector2.ZERO, size).grow(-30.0).has_point(at):
		return
	_diamond(at, 6.0 * _k, Color(AMBER, 0.85))
	_say(at - Vector2(0, 13.0 * _k), "%d m" % roundi(away / WorldMetrics.VEHICLE_SCALE), 14, Color(AMBER, 0.9))


func _comrades() -> void:
	for m in sb.mates:
		var s = m.get("s")
		if s == null or not is_instance_valid(s) or s.is_dead() or not s.visible or s == sb.man:
			continue
		var d: float = s.global_position.distance_to(sb.here())
		if d > 110.0:
			continue
		var at = _on(s.global_position + Vector3(0.0, 0.75 if s.is_down() else float(s.body_height()) + 0.28, 0.0))
		if at == null:
			continue
		if s.is_down():
			var blink := 0.65 + 0.35 * sin(battle.sim_time * 5.0)
			var r := 6.0 * _k
			draw_rect(Rect2(at - Vector2(r, r * 0.36), Vector2(r * 2.0, r * 0.72)), Color(RED, blink))
			draw_rect(Rect2(at - Vector2(r * 0.36, r), Vector2(r * 0.72, r * 2.0)), Color(RED, blink))
			_say(at + Vector2(0, -12.0 * _k), sb.surname(m["name"]), 14, Color(RED, 0.95))
			continue
		var fade := clampf(1.25 - d / 110.0, 0.25, 1.0)
		var w := 5.0 * _k
		draw_polyline(PackedVector2Array([at + Vector2(-w, -w * 0.6), at + Vector2(0, w * 0.5), at + Vector2(w, -w * 0.6)]), Color(0, 0, 0, 0.5 * fade), 4.0 * _k)
		draw_polyline(PackedVector2Array([at + Vector2(-w, -w * 0.6), at + Vector2(0, w * 0.5), at + Vector2(w, -w * 0.6)]), Color(MATE, fade), 2.0 * _k)
		var looked: bool = Vector2(at.x, at.y).distance_to(size * 0.5) < 130.0 * _k
		if d < 14.0 or looked and d < 60.0:
			_say(at + Vector2(0, -9.0 * _k), sb.surname(m["name"]), 13, Color(MATE, fade))


func _hands() -> void:
	var at := Vector2(size.x * 0.5, size.y * 0.70)
	var s = sb.man
	if sb.down and s != null:
		var held: bool = s.rescuer != null and is_instance_valid(s.rescuer)
		_say(at - Vector2(0, 34.0 * _k), ("%s is with you" if held and s.rescuer.rescue_phase == "treat" else ("%s is coming" if held else "You are bleeding")) % ([sb.surname(s.rescuer.display_name)] if held else []), 20, INK if held else RED)
		_bar(at - Vector2(0, 18.0 * _k), 220.0 * _k, clampf(float(s.bleed_left) / 80.0, 0.0, 1.0), RED)
	elif s != null and is_instance_valid(s) and sb.ride == null and s.rescuing != null and s.rescue_phase == "treat":
		_bar(at - Vector2(0, 18.0 * _k), 220.0 * _k, 1.0 - float(s.treat_left) / maxf(float(s._treat_len), 0.1), MATE)
	var x := at.x
	var parts: Array = sb.prompts.map(func(p): return "[%s] %s" % p)
	if not parts.is_empty():
		_say(Vector2(x, at.y + 10.0 * _k), "     ".join(parts), 17, INK)


func _bar(at: Vector2, w: float, v: float, col: Color) -> void:
	draw_rect(Rect2(at.x - w * 0.5 - 1.0, at.y - 1.0, w + 2.0, 6.0 * _k + 2.0), SHADE)
	draw_rect(Rect2(at.x - w * 0.5, at.y, w * v, 6.0 * _k), col)


func _weapon() -> void:
	var s = sb.man
	if sb.ride != null or s == null or not is_instance_valid(s) or not s.is_active():
		return
	var at := Vector2(size.x - 26.0 * _k, size.y - 30.0 * _k)
	var mag: int = s.ammo_mag
	var text := "reloading" if s.reload_timer > 0.0 else "%d / %d" % [mag, s.ammo_reserve]
	_say(at - Vector2(0, 24.0 * _k), text, 27, RED if mag == 0 and s.reload_timer <= 0.0 else INK, -1)
	_say(at - Vector2(0, 54.0 * _k), str(s.weapon.get("name", "")), 15, DIM, -1)
	var more: Array = []
	if s.grenades > 0:
		more.append("grenades %d" % s.grenades)
	if s.inv.count("bandage") > 0:
		more.append("bandages %d" % s.inv.count("bandage"))
	_say(at, "   ".join(more), 14, DIM, -1)
	_body(Vector2(size.x - 205.0 * _k, size.y - 44.0 * _k), int(s.posture), float(s.health))


## A little man who stands, kneels or lies as he does; he grows red with his wounds.
func _body(at: Vector2, how: int, health: float) -> void:
	var col := INK.lerp(RED, clampf((85.0 - health) / 70.0, 0.0, 1.0))
	var u := 7.0 * _k
	var lines: Array = [
		[[Vector2(0, -3.4), Vector2(0, -0.6)], [Vector2(0, -0.6), Vector2(-0.9, 2.4)], [Vector2(0, -0.6), Vector2(0.9, 2.4)], [Vector2(0, -3.0), Vector2(1.5, -1.9)]],
		[[Vector2(-0.3, -1.4), Vector2(-0.6, 1.0)], [Vector2(-0.6, 1.0), Vector2(1.0, 0.8)], [Vector2(1.0, 0.8), Vector2(1.0, 2.4)], [Vector2(-0.6, 1.0), Vector2(-1.0, 2.4)], [Vector2(-0.3, -1.0), Vector2(1.5, -0.6)]],
		[[Vector2(1.6, 1.6), Vector2(-3.4, 2.3)], [Vector2(1.4, 1.5), Vector2(3.0, 2.1)]],
	][how]
	var head: Vector2 = [Vector2(0, -4.3), Vector2(-0.1, -2.3), Vector2(2.2, 0.9)][how]
	for pass_ in [[u * 0.95, SHADE], [u * 0.55, col]]:
		for l in lines:
			draw_line(at + l[0] * u, at + l[1] * u, pass_[1], pass_[0], true)
		draw_circle(at + head * u, u * 0.78 + (pass_[0] - u * 0.55) * 0.5, pass_[1])


func _list() -> void:
	var at := Vector2(size.x - 26.0 * _k, 90.0 * _k)
	_say(at, sb.who, 17, INK, -1)
	for m in sb.mates:
		at.y += 21.0 * _k
		var ok := sb.mate_alive(m)
		_say(at, "%s%s" % [m["name"], "" if ok else ", dead"], 15, DIM if ok else RED, -1)


func _mortar() -> void:
	var s = sb.man
	var p: Vector3 = sb.mortar_point()
	var ring := PackedVector2Array()
	for k in 33:
		var at = _on(battle.terrain.on_ground(p + Vector3(cos(TAU * k / 32.0), 0.0, sin(TAU * k / 32.0)) * 7.0) + Vector3(0, 0.1, 0))
		if at == null:
			ring.clear()
			break
		ring.append(at)
	if ring.size() > 2:
		draw_polyline(ring, Color(AMBER, 0.8), 2.0 * _k, true)
	var ready: float = clampf(float(s.mortar_setup) / maxf(float(s.weapon.get("setup", 6.0)), 0.1), 0.0, 1.0)
	var c := Vector2(size.x * 0.5, size.y * 0.80)
	_say(c, "%d m   [wheel] range   [right button] observe" % roundi(sb.mortar_range / WorldMetrics.VEHICLE_SCALE), 15, INK)
	if ready < 1.0:
		_say(c + Vector2(0, 22.0 * _k), "setting up the tube", 14, DIM)
		_bar(c + Vector2(0, 30.0 * _k), 160.0 * _k, ready, AMBER)
