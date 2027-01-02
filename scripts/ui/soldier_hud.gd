class_name SoldierHud
extends Control
## Dark Minimalist Tactical HUD for Soldier Mode (Hell Let Loose / Red Orchestra inspired):
##  - Upgraded top compass with bearing readout, order icons, flags, wounded crosses, leader star & enemy pings
##  - Tactical order banner with order-specific SVG icon & distance
##  - Crisp 3D world medallions (squad role icons + bleed rings, flag progress rings, contact pings)
##  - Bottom-right combat cluster: vector posture silhouette (no stick figure), live cover shield badge,
##    weapon ammo/reload bar, and SVG item chips (grenades, smoke, bandages)
##  - Dynamic 3P reticle + 1P/3P ADS & Focus Zoom badge
##  - Upgraded Tab squad list + foldable 1941 paper tactical map (M)

const TacticalIcons = preload("res://scripts/ui/tactical_icons.gd")

const BG_PANEL := Color(0.055, 0.065, 0.075, 0.78)
const BG_SOFT := Color(0.045, 0.052, 0.060, 0.62)
const BORDER := Color(0.86, 0.82, 0.73, 0.22)
const BORDER_BRIGHT := Color(0.94, 0.68, 0.30, 0.62)
const INK := Color(0.95, 0.93, 0.87)
const DIM := Color(0.75, 0.74, 0.69, 0.86)
const AMBER := Color(0.94, 0.68, 0.30)
const ALLY := Color(0.54, 0.82, 0.58)
const ALLY_BLUE := Color(0.46, 0.74, 0.94)
const RED := Color(0.92, 0.34, 0.26)
const SHADE := Color(0.0, 0.0, 0.0, 0.58)

const ORDER_ICON := {
	"move": "move",
	"hold": "defend",
	"engage": "attack",
	"retreat": "retreat",
	"ambush": "ambush",
}

const ROLE_TAG := {
	"leader": "SL",
	"officer": "OFC",
	"mg": "MG",
	"assistant": "AMG",
	"medic": "MED",
	"sniper": "SNP",
	"engineer": "ENG",
	"at": "AT",
	"atr": "ATR",
	"mortar": "MRT",
	"observer": "OBS",
	"radio_op": "RDO",
	"rifle": "RFL",
	"rifleman": "RFL",
	"smg": "SMG",
}

var sb: SoldierBattle
var battle
var _sans: Font
var _mono: Font
var _vignette: ColorRect
var _binoc_mask: ColorRect
var _hurt := 0.0
var _k := 1.0
var _order_t := 10.0
var _shown_order := ""
var _pulse := 0.0
var _portrait_cache: Dictionary = {}


func _portrait(path: String) -> Texture2D:
	if path == "":
		return null
	if _portrait_cache.has(path):
		return _portrait_cache[path]
	var tex: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_portrait_cache[path] = tex
	return tex


func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_sans = UiKit.sans()
	_mono = UiKit.mono()
	_vignette = ColorRect.new()
	_vignette.mouse_filter = MOUSE_FILTER_IGNORE
	_vignette.show_behind_parent = true
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform float hurt = 0.0;
uniform float fear = 0.0;
uniform float black = 0.0;
uniform float focus = 0.0;
uniform float shock = 0.0;
uniform float t_sec = 0.0;
float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
void fragment() {
	vec2 q = (UV - 0.5) * vec2(1.22, 1.05);
	float d = length(q);
	float e = smoothstep(0.32, 0.80, d);
	float f_e = smoothstep(0.38, 0.82, d) * focus * 0.42;
	float pulse = 0.85 + 0.15 * sin(t_sec * 4.5);
	float speck = step(0.965, hash21(floor(UV * 120.0))) * e * max(hurt * 0.75, shock * 0.55);
	float a = max(max(e * max(hurt * 0.85 * pulse, max(fear * 0.76, shock * 0.62)), f_e), black);
	a = clamp(a + speck * 0.45, 0.0, 1.0);
	vec3 base_c = mix(vec3(0.06, 0.05, 0.035) * shock, vec3(0.18, 0.014, 0.010), clamp(hurt * 1.15, 0.0, 1.0));
	COLOR = vec4(base_c * (1.0 - black), a);
}
"""
	_vignette.material = ShaderMaterial.new()
	_vignette.material.shader = sh
	add_child(_vignette)
	_binoc_mask = ColorRect.new()
	_binoc_mask.mouse_filter = MOUSE_FILTER_IGNORE
	_binoc_mask.show_behind_parent = true
	_binoc_mask.visible = false
	var bsh := Shader.new()
	bsh.code = """
shader_type canvas_item;
uniform vec2 vp_size = vec2(1920.0, 1080.0);
void fragment() {
	vec2 p = (UV - 0.5) * vp_size;
	float r = min(vp_size.y * 0.42, vp_size.x * 0.27);
	float sep = r * 0.56;
	float d = min(length(p - vec2(-sep, 0.0)), length(p - vec2(sep, 0.0)));
	float housing = smoothstep(r - 6.0, r + 2.0, d);
	float optical_vig = smoothstep(r - 58.0, r - 4.0, d) * 0.36;
	float a = clamp(max(housing, optical_vig), 0.0, 1.0);
	vec3 col = mix(vec3(0.015, 0.022, 0.018), vec3(0.008, 0.010, 0.012), housing);
	COLOR = vec4(col, a);
}
"""
	_binoc_mask.material = ShaderMaterial.new()
	_binoc_mask.material.shader = bsh
	add_child(_binoc_mask)


func _process(delta: float) -> void:
	size = get_viewport_rect().size
	_k = clampf(size.y / 900.0, 0.75, 2.5)
	_pulse += delta
	var s = sb.man
	var fear := 0.0
	var black := 0.0
	var worst := 0.0
	var focus := 0.0
	if s != null and is_instance_valid(s) and sb.ride == null:
		if battle.sim_time - float(s.last_hit_time) < 0.3:
			_hurt = 1.0
		worst = clampf((55.0 - float(s.health)) / 55.0, 0.0, 1.0) * 0.45 if s.is_active() else 0.9
		fear = clampf((float(s.suppression) - 25.0) / 75.0, 0.0, 1.0)
	if battle != null and battle.camera_rig != null and battle.camera_rig.sight and sb.ride == null:
		focus = 1.0 if battle.camera_rig.focus_zoom else 0.42
	if sb._next != null:
		black = clampf(1.0 - sb._wait / 2.2, 0.0, 1.0)
	_hurt = maxf(worst, _hurt - delta * 1.4)
	_vignette.size = size
	_vignette.material.set_shader_parameter("hurt", _hurt)
	_vignette.material.set_shader_parameter("fear", fear)
	_vignette.material.set_shader_parameter("black", black)
	_vignette.material.set_shader_parameter("focus", focus)
	_vignette.material.set_shader_parameter("shock", clampf(sb.shell_shock + fear * 0.45, 0.0, 1.0))
	_vignette.material.set_shader_parameter("t_sec", _pulse)
	if _binoc_mask != null:
		var show_b: bool = sb != null and sb.binoc_open and not sb.map_open and sb.ended == "" and sb._next == null and not battle.game_over
		_binoc_mask.visible = show_b
		if show_b:
			_binoc_mask.size = size
			_binoc_mask.material.set_shader_parameter("vp_size", size)
	if sb.order_text() != _shown_order:
		_shown_order = sb.order_text()
		_order_t = 0.0
	_order_t += delta
	queue_redraw()


func _say(at: Vector2, text: String, sz: float, col: Color, side := 0, mono := false) -> void:
	var f: Font = _mono if mono else _sans
	var z := roundi(sz * _k)
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, z).x
	var p := at - Vector2([w, w * 0.5, 0.0][side + 1], 0.0)
	draw_string_outline(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, z, roundi(3.5 * _k), Color(0, 0, 0, 0.58 * col.a))
	draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, z, col)


func _panel(r: Rect2, bg := BG_PANEL, border := BORDER, left_accent := Color(0, 0, 0, 0)) -> void:
	draw_rect(Rect2(r.position + Vector2(0.0, 2.0 * _k), r.size), Color(0, 0, 0, 0.30 * bg.a))
	draw_rect(r, bg, true)
	draw_rect(r, border, false, maxf(1.0, _k))
	if left_accent.a > 0.02:
		draw_rect(Rect2(r.position, Vector2(3.0 * _k, r.size.y)), left_accent, true)


func _medallion(c: Vector2, r: float, ring_col: Color, alpha := 1.0, fill := Color(0.055, 0.065, 0.075, 0.84)) -> void:
	draw_circle(c + Vector2(0.0, 1.5 * _k), r + 1.0 * _k, Color(0, 0, 0, 0.42 * alpha))
	draw_circle(c, r, Color(fill.r, fill.g, fill.b, fill.a * alpha))
	draw_arc(c, r, 0.0, TAU, 24, Color(ring_col.r, ring_col.g, ring_col.b, ring_col.a * alpha), maxf(1.2, 1.4 * _k), true)


func _role_icon(s) -> String:
	if s == null or not is_instance_valid(s):
		return "role_rifle"
	if s == sb.leader():
		return "role_leader"
	var r := str(s.role)
	if r == "officer":
		return "role_leader"
	if r == "mg":
		return "role_mg"
	if r == "medic":
		return "role_medic"
	if r == "sniper":
		return "role_sniper"
	if r == "engineer":
		return "role_engineer"
	if r in ["at", "atr"] or (s.has_method("is_atr") and s.is_atr()):
		return "role_at"
	if r == "mortar" or (s.has_method("is_mortar") and s.is_mortar()):
		return "role_mortar"
	return "role_rifle"


func _role_short(s) -> String:
	if s == sb.leader():
		return "SL"
	var r := str(s.role)
	return str(ROLE_TAG.get(r, "RFL"))


func _role_color(icon_id: String) -> Color:
	return TacticalIcons.accent_for(icon_id, ALLY)


func _on(p: Vector3):
	var cam: Camera3D = battle.camera_rig.cam
	if cam == null or not cam.is_inside_tree():
		return null
	return null if cam.is_position_behind(p) else cam.unproject_position(p)


func _center_fade(screen_pt: Vector2, min_a := 0.22) -> float:
	var d := screen_pt.distance_to(size * 0.5)
	return lerpf(min_a, 1.0, smoothstep(32.0 * _k, 115.0 * _k, d))


func _bearing_deg() -> float:
	return fposmod(-float(battle.camera_rig.drive_yaw), 360.0)


func _cardinal(deg: float) -> String:
	var idx := int(roundf(deg / 45.0)) % 8
	return ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][idx]


func _draw() -> void:
	if battle == null or battle.game_over or sb.pointer() or size.x < 100.0 or size.y < 100.0:
		return
	var mid := size.x * 0.5
	if sb.binoc_open and not sb.map_open and sb.ended == "" and sb._next == null:
		_pings()
		_binoc_overlay()
		_compass(Vector2(mid, 28.0 * _k))
		return
	_compass(Vector2(mid, 28.0 * _k))
	_phase_chip(Vector2(20.0 * _k, 14.0 * _k))
	_merit_chip()
	if not sb.map_open and (not sb.mission.is_empty() or _shown_order != "") and sb.ended == "" and sb._next == null:
		_order_banner(Vector2(mid, 102.0 * _k))
	if not sb.map_open and sb.notice_t > 0.0:
		var c := INK
		c.a = clampf(sb.notice_t, 0.0, 1.0)
		_say(Vector2(mid, size.y * 0.28), sb.notice, 22, c)
	if sb.ended != "" or sb._next != null:
		return
	if not sb.map_open:
		_flags()
		_place()
		_pings()
		_comrades()
		if not sb.radial_open and not sb.binoc_open:
			_reticle_and_zoom()
		_threat_arcs()
	if battle.camera_rig != null and battle.camera_rig.free_look and not sb.map_open:
		var flr := Rect2(Vector2(mid - 58.0 * _k, size.y - 42.0 * _k), Vector2(116.0 * _k, 20.0 * _k))
		_panel(flr, BG_SOFT, BORDER_BRIGHT)
		_say(Vector2(mid, flr.end.y - 6.0 * _k), "FREE LOOK [ALT]", 9.6, AMBER, 0, true)
	if not sb.radial_open:
		_hands()
	_weapon()
	if not sb.map_open:
		_merit_toasts()
	if sb.show_squad > 0.0 and not sb.map_open:
		_list()
	if sb.leads() and not sb.map_open and not sb.radial_open:
		_say(Vector2(mid, size.y - 18.0 * _k), "SQUAD:   [1] FOLLOW   [2] HOLD   [3] ATTACK   [4] FREE", 13, DIM, 0, true)
	if sb.man != null and is_instance_valid(sb.man) and sb.ride == null and sb.man.is_mortar() and not sb.map_open:
		_mortar()
	if sb.radial_open and not sb.map_open:
		_radial_wheel()
	if sb.binoc_open and not sb.map_open:
		_binoc_overlay()
	if sb.build_mode != "" and not sb.map_open and not sb.radial_open:
		_build_banner()
	if sb.map_open:
		_paper_map()


# ---------------------------------------------------------------- top chrome

func _phase_chip(at: Vector2) -> void:
	var left := sb.clock()
	var w := 248.0 * _k
	var h := 58.0 * _k if left > 0.0 else 44.0 * _k
	_panel(Rect2(at, Vector2(w, h)), BG_PANEL, BORDER, AMBER)
	_say(at + Vector2(12.0 * _k, 19.0 * _k), sb.phase().to_upper(), 14, INK, 1, true)
	if left > 0.0:
		_say(at + Vector2(12.0 * _k, 36.0 * _k), "%02d:%02d REMAINING" % [int(left) / 60, int(left) % 60], 11.5, AMBER, 1, true)
		_say(at + Vector2(12.0 * _k, 51.0 * _k), "[M] MAP  [T] RADIO  [Y] BINOC  [J] BUILD", 8.8, DIM, 1, true)
	else:
		_say(at + Vector2(12.0 * _k, 35.0 * _k), "[M] MAP  [T] RADIO  [Y] BINOC  [J] BUILD", 8.8, DIM, 1, true)


func _merit_chip() -> void:
	var w := 196.0 * _k
	var h := 50.0 * _k
	var r := Rect2(Vector2(size.x - w - 20.0 * _k, 14.0 * _k), Vector2(w, h))
	var tval := clampf(sb.trust_live, 0.0, 100.0)
	var tcol := RED if tval < 30.0 else (ALLY if tval >= 70.0 else AMBER)
	_panel(r, BG_PANEL, BORDER, tcol)
	TacticalIcons.draw(self, "merit_medal", Vector2(r.position.x + 19.0 * _k, r.position.y + 16.0 * _k), 7.8 * _k, AMBER, true)
	_say(Vector2(r.position.x + 33.0 * _k, r.position.y + 20.5 * _k), "MERIT %d" % sb.merit, 12.5, INK, 1, true)
	_say(Vector2(r.end.x - 10.0 * _k, r.position.y + 20.5 * _k), "TRUST %d%%" % roundi(tval), 10.5, tcol, -1, true)
	var bx := r.position.x + 12.0 * _k
	var bw := w - 24.0 * _k
	draw_rect(Rect2(bx, r.end.y - 12.0 * _k, bw, 5.0 * _k), Color(0, 0, 0, 0.62))
	draw_rect(Rect2(bx, r.end.y - 12.0 * _k, bw * (tval / 100.0), 5.0 * _k), tcol)


func _merit_toasts() -> void:
	if sb.merit_feed.is_empty():
		return
	var tw := 236.0 * _k
	var th := 24.0 * _k
	var tx := size.x - tw - 20.0 * _k
	if sb.show_squad > 0.0:
		tx = size.x - 218.0 * _k - 20.0 * _k - 10.0 * _k - tw
	var y := 76.0 * _k
	for tf in sb.merit_feed:
		var life := clampf(float(tf["t"]) / 0.65, 0.0, 1.0)
		var col: Color = tf["col"]
		var r := Rect2(Vector2(tx, y), Vector2(tw, th))
		_panel(r, Color(BG_PANEL.r, BG_PANEL.g, BG_PANEL.b, 0.84 * life), Color(BORDER.r, BORDER.g, BORDER.b, BORDER.a * life), Color(col, life))
		_say(Vector2(r.position.x + 10.0 * _k, r.end.y - 7.5 * _k), str(tf["text"]), 10.0, Color(INK, life), 1, true)
		var dm := int(tf["delta_merit"])
		var dt := int(tf["delta_trust"])
		var parts: Array = []
		if dm > 0:
			parts.append("+%dM" % dm)
		if dt != 0:
			parts.append("%+dT" % dt)
		_say(Vector2(r.end.x - 8.0 * _k, r.end.y - 7.5 * _k), " ".join(parts), 10.0, Color(col, life), -1, true)
		y += th + 5.0 * _k


func _compass(at: Vector2) -> void:
	var half := 220.0 * _k
	var h := 32.0 * _k
	var bar_r := Rect2(at - Vector2(half, h * 0.5), Vector2(half * 2.0, h))
	_panel(bar_r, BG_PANEL, BORDER)
	_compass_taken.clear()
	var yaw := _bearing_deg()
	for d in range(0, 360, 15):
		var off := wrapf(float(d) - yaw, -180.0, 180.0)
		if absf(off) > 62.0:
			continue
		var x := at.x + off / 62.0 * (half - 10.0 * _k)
		var fade := clampf(1.0 - absf(off) / 64.0, 0.0, 1.0)
		var col := INK
		col.a = fade
		if d % 45 == 0:
			_say(Vector2(x, at.y + 5.0 * _k), ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][d / 45], 14 if d % 90 == 0 else 11, col, 0, true)
		else:
			draw_line(Vector2(x, at.y - 6.0 * _k), Vector2(x, at.y + 1.0 * _k), Color(col.r, col.g, col.b, fade * 0.55), maxf(1.0, _k))
	# Squad leader star on compass
	var ldr = sb.leader()
	if ldr != null and is_instance_valid(ldr) and ldr != sb.man:
		_compass_icon(at, half, yaw, ldr.global_position, "role_leader", Color(0.86, 0.80, 0.42), 6.2 * _k)
	# Capture flags on compass
	if battle.capture != null:
		for f in battle.capture.flags:
			if f.locked:
				continue
			var fc := ALLY_BLUE if f.owner == sb.team else (RED if f.owner >= 0 else INK)
			var cx := _compass_x(at.x, half, yaw, f.pos)
			draw_circle(Vector2(cx, bar_r.end.y - 3.5 * _k), 4.0 * _k, Color(fc, 0.9))
			_say(Vector2(cx, bar_r.end.y - 0.5 * _k), str(f.letter), 8.5, Color(0.04, 0.04, 0.05, 0.95), 0, true)
	# Wounded comrades on compass
	for m in sb.mates:
		var s = m.get("s")
		if s != null and is_instance_valid(s) and s.is_down() and s != sb.man:
			var bp := 0.65 + 0.35 * sin(_pulse * 6.0)
			_compass_icon(at, half, yaw, s.global_position, "wounded", Color(RED, bp), 6.5 * _k)
	# Enemy contact pings on compass
	for pg in sb.enemy_pings:
		var ratio := clampf(float(pg["ttl"]) / maxf(0.1, float(pg["max_ttl"])), 0.0, 1.0)
		var pa := clampf(ratio * 2.5, 0.25, 1.0)
		var p_icon := "ping_" + str(pg["kind"])
		_compass_icon(at, half, yaw, pg["pos"], p_icon, Color(TacticalIcons.accent_for(p_icon, RED), pa), 6.5 * _k)
	# Commander order icon on compass
	if sb.order["kind"] != "":
		var ok: String = str(sb.order["kind"])
		var oicon: String = str(ORDER_ICON.get(ok, "move"))
		_compass_icon(at, half, yaw, sb.order["pos"], oicon, AMBER, 7.2 * _k)
	# Center lubber tick & numeric bearing pill
	draw_line(Vector2(at.x, bar_r.position.y - 2.0 * _k), Vector2(at.x, bar_r.position.y + 7.0 * _k), AMBER, 2.2 * _k)
	var b_text := "%03d° %s" % [int(roundf(yaw)) % 360, _cardinal(yaw)]
	var br := Rect2(Vector2(at.x - 36.0 * _k, bar_r.end.y + 2.0 * _k), Vector2(72.0 * _k, 16.0 * _k))
	_panel(br, BG_SOFT, BORDER)
	_say(Vector2(at.x, br.end.y - 3.5 * _k), b_text, 10.5, AMBER, 0, true)


func _tag_pill(at: Vector2, text: String, sz: float, col: Color, alpha := 1.0) -> void:
	var z := roundi(sz * _k)
	var tw := _mono.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, z).x
	var pad_x := 4.5 * _k
	var h := (sz + 4.5) * _k
	var r := Rect2(Vector2(at.x - tw * 0.5 - pad_x, at.y - h + 2.5 * _k), Vector2(tw + pad_x * 2.0, h))
	draw_rect(r, Color(0.04, 0.048, 0.056, 0.74 * alpha), true)
	draw_string(_mono, Vector2(at.x - tw * 0.5, at.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, z, Color(col.r, col.g, col.b, alpha))


func _compass_x(mid_x: float, half: float, yaw: float, world_pos: Vector3) -> float:
	var to: Vector3 = world_pos - sb.here()
	var off := wrapf(rad_to_deg(atan2(to.x, -to.z)) - yaw, -180.0, 180.0)
	return mid_x + clampf(off / 62.0, -1.0, 1.0) * (half - 10.0 * _k)


var _compass_taken: Array[float] = []


func _compass_icon(at: Vector2, half: float, yaw: float, world_pos: Vector3, icon_id: String, col: Color, r: float) -> void:
	var cx := _compass_x(at.x, half, yaw, world_pos)
	var min_gap := 16.0 * _k
	var cy := at.y - 12.5 * _k
	for ox in _compass_taken:
		if absf(cx - ox) < min_gap:
			cy -= 12.5 * _k
			break
	_compass_taken.append(cx)
	TacticalIcons.draw(self, icon_id, Vector2(cx, cy), r, col, true)


func _order_banner(at: Vector2) -> void:
	var has_mission := not sb.mission.is_empty()
	var fresh := _order_t < 6.0 or (has_mission and str(sb.mission.get("state", "active")) != "active")
	var a := 1.0 if fresh else 0.88
	var cinfo := sb.commander_info()
	var accent := AMBER
	var title_txt := _shown_order.to_upper()
	var sub_txt := "KEEP FORMATION AND STAY IN COVER"
	var icon_id := str(ORDER_ICON.get(str(sb.order["kind"]), "move"))
	var meta := ""
	var prog := -1.0
	var header_kind := "ORDERS"
	if has_mission:
		var mst := str(sb.mission.get("state", "active"))
		title_txt = str(sb.mission["title"])
		sub_txt = str(sb.mission["sub"])
		icon_id = str(sb.mission["icon"])
		prog = clampf(float(sb.mission["progress"]), 0.0, 1.0)
		header_kind = "TASK"
		if mst == "done":
			accent = ALLY
			meta = "OK"
		elif mst == "failed":
			accent = RED
			meta = "FAILED"
		else:
			var mdist := roundi(sb.here().distance_to(sb.mission.get("pos", sb.here())) / WorldMetrics.VEHICLE_SCALE)
			meta = ("%d M" % mdist) if mdist > 10 else ("%d%%" % roundi(prog * 100.0))
	else:
		var ok: String = str(sb.order["kind"])
		var dist_m := roundi(sb.here().distance_to(sb.order["pos"]) / WorldMetrics.VEHICLE_SCALE)
		if ok in ["move", "hold"] and dist_m > 8:
			meta = "%d M" % dist_m

	var bw := 378.0 * _k
	var bh := 58.0 * _k
	var r := Rect2(at - Vector2(bw * 0.5, bh * 0.5), Vector2(bw, bh))
	_panel(r, Color(BG_PANEL.r, BG_PANEL.g, BG_PANEL.b, 0.84 * a), Color(accent if fresh else BORDER, a), Color(accent, a))

	# Commander 2D portrait inset
	var pr_box := Rect2(r.position + Vector2(8.0 * _k, 5.0 * _k), Vector2(42.0 * _k, 48.0 * _k))
	draw_rect(pr_box, Color(0.03, 0.035, 0.04, 0.92 * a), true)
	var ptex := _portrait(str(cinfo["portrait"]))
	if ptex != null:
		draw_texture_rect(ptex, pr_box, false, Color(1, 1, 1, a))
	draw_rect(pr_box, Color(accent.r, accent.g, accent.b, 0.65 * a), false, maxf(1.0, _k))

	var tx := pr_box.end.x + 11.0 * _k
	var rx := r.end.x - 10.0 * _k
	# Top row: commander name + timer/distance
	_say(Vector2(tx, r.position.y + 15.0 * _k), "%s · %s" % [str(cinfo["name"]), header_kind], 9.2, Color(accent, a), 1, true)
	if meta != "":
		_say(Vector2(rx, r.position.y + 15.0 * _k), meta, 10.0, Color(accent, a), -1, true)
	# Middle row: icon + title
	TacticalIcons.draw(self, icon_id, Vector2(tx + 7.5 * _k, r.position.y + 31.0 * _k), 7.0 * _k, Color(accent, a), true)
	_say(Vector2(tx + 20.0 * _k, r.position.y + 35.5 * _k), title_txt, 13.0, Color(INK, a), 1, true)
	# Bottom row: progress bar + subtitle
	var bar_w := rx - tx
	if prog >= 0.0:
		draw_rect(Rect2(tx, r.end.y - 17.5 * _k, bar_w, 3.5 * _k), Color(0, 0, 0, 0.62 * a))
		draw_rect(Rect2(tx, r.end.y - 17.5 * _k, bar_w * prog, 3.5 * _k), Color(accent, 0.94 * a))
	_say(Vector2(tx, r.end.y - 5.0 * _k), sub_txt, 9.2, Color(DIM, a), 1, true)


# ---------------------------------------------------------------- 3D world icons

func _flags() -> void:
	if battle.capture == null:
		return
	var my_pos := sb.here()
	for f in battle.capture.flags:
		if f.locked:
			continue
		var wp: Vector3 = battle.terrain.on_ground(f.pos) + Vector3(0.0, 4.4, 0.0)
		var at = _on(wp)
		if at == null or not Rect2(Vector2.ZERO, size).grow(-20.0).has_point(at):
			continue
		var d_m := roundi(my_pos.distance_to(f.pos) / WorldMetrics.VEHICLE_SCALE)
		var fade := _center_fade(at, 0.24) * clampf(1.2 - float(d_m) / 420.0, 0.35, 1.0)
		var col := ALLY_BLUE if f.owner == sb.team else (RED if f.owner >= 0 else INK)
		var rad := 12.5 * _k
		_medallion(at, rad, col, fade)
		# Capture progress arc when contested or shifting
		var prog := clampf(absf(float(f.progress)), 0.0, 1.0) if "progress" in f else 0.0
		if prog > 0.02 and prog < 0.99:
			var pcol := ALLY_BLUE if float(f.progress) > 0.0 and sb.team == 0 or float(f.progress) < 0.0 and sb.team == 1 else RED
			draw_arc(at, rad + 2.6 * _k, -PI * 0.5, -PI * 0.5 + TAU * prog, 24, Color(pcol, 0.95 * fade), 2.4 * _k, true)
		_say(at + Vector2(0.0, 4.5 * _k), str(f.letter), 12.5, Color(col, fade), 0, true)
		_tag_pill(at + Vector2(0.0, rad + 12.5 * _k), "%d m" % d_m, 9.5, INK, fade * 0.92)


func _place() -> void:
	if sb.order["kind"] not in ["move", "hold"]:
		return
	var away: float = sb.here().distance_to(sb.order["pos"])
	if away < float(sb.order["r"]) * 0.65:
		return
	var p: Vector3 = battle.terrain.on_ground(sb.order["pos"]) + Vector3(0.0, 2.9, 0.0)
	var at = _on(p)
	if at == null or not Rect2(Vector2.ZERO, size).grow(-30.0).has_point(at):
		return
	var fade := _center_fade(at, 0.30)
	var oicon: String = str(ORDER_ICON.get(str(sb.order["kind"]), "move"))
	var rad := 11.5 * _k
	_medallion(at, rad, AMBER, fade, Color(0.10, 0.08, 0.04, 0.80))
	TacticalIcons.draw(self, oicon, at, 6.8 * _k, Color(AMBER, fade), true)
	_tag_pill(at + Vector2(0.0, rad + 12.0 * _k), "%d m" % roundi(away / WorldMetrics.VEHICLE_SCALE), 10, AMBER, fade)


func _pings() -> void:
	var my_pos := sb.here()
	for pg in sb.enemy_pings:
		var wp: Vector3 = battle.terrain.on_ground(pg["pos"]) + Vector3(0.0, 2.1, 0.0)
		var at = _on(wp)
		if at == null or not Rect2(Vector2.ZERO, size).grow(-24.0).has_point(at):
			continue
		var ttl := float(pg["ttl"])
		var max_ttl := maxf(0.1, float(pg["max_ttl"]))
		var life_fade := clampf(ttl / 3.0, 0.0, 1.0)
		var fade := _center_fade(at, 0.30) * life_fade
		var p_icon := "ping_" + str(pg["kind"])
		var col := TacticalIcons.accent_for(p_icon, RED)
		var d_m := roundi(my_pos.distance_to(pg["pos"]) / WorldMetrics.VEHICLE_SCALE)
		var rad := 11.0 * _k
		_medallion(at, rad, col, fade, Color(0.16, 0.04, 0.03, 0.82))
		TacticalIcons.draw(self, p_icon, at, 6.6 * _k, Color(col, fade), true)
		_tag_pill(at + Vector2(0.0, rad + 11.5 * _k), "%d m" % d_m, 9.5, col, fade)
		# Thin TTL decay bar
		var bw := 24.0 * _k
		var ratio := clampf(ttl / max_ttl, 0.0, 1.0)
		draw_rect(Rect2(at.x - bw * 0.5, at.y + rad + 15.0 * _k, bw, 2.0 * _k), Color(0, 0, 0, 0.55 * fade))
		draw_rect(Rect2(at.x - bw * 0.5, at.y + rad + 15.0 * _k, bw * ratio, 2.0 * _k), Color(col, 0.92 * fade))


func _comrades() -> void:
	var my_pos := sb.here()
	for m in sb.mates:
		var s = m.get("s")
		if s == null or not is_instance_valid(s) or s.is_dead() or not s.visible or s == sb.man:
			continue
		var d: float = s.global_position.distance_to(my_pos)
		if d > 120.0:
			continue
		var at = _on(s.global_position + Vector3(0.0, 0.92 if s.is_down() else float(s.body_height()) + 0.36, 0.0))
		if at == null or not Rect2(Vector2.ZERO, size).grow(-16.0).has_point(at):
			continue
		if s.is_down():
			var blink := 0.72 + 0.28 * sin(_pulse * 6.0)
			var r := 11.5 * _k
			_medallion(at, r, RED, blink, Color(0.20, 0.03, 0.03, 0.88))
			var bleed := clampf(float(s.bleed_left) / 80.0, 0.0, 1.0) if "bleed_left" in s else 0.5
			draw_arc(at, r + 2.4 * _k, -PI * 0.5, -PI * 0.5 + TAU * bleed, 20, Color(RED, 0.95), 2.2 * _k, true)
			TacticalIcons.draw(self, "wounded", at, 6.2 * _k, Color(INK, blink), true)
			_tag_pill(at - Vector2(0, r + 6.5 * _k), "%s · %dm" % [sb.surname(m["name"]), roundi(d / WorldMetrics.VEHICLE_SCALE)], 10.0, RED, 0.96)
			continue
		var fade := clampf(1.22 - d / 120.0, 0.28, 1.0) * _center_fade(at, 0.35)
		var icon_id := _role_icon(s)
		var col := _role_color(icon_id)
		var rad := clampf(10.5 - d * 0.025, 7.5, 10.5) * _k
		_medallion(at, rad, col, fade)
		TacticalIcons.draw(self, icon_id, at, rad * 0.62, Color(col, fade), true)
		var looked: bool = Vector2(at.x, at.y).distance_to(size * 0.5) < 140.0 * _k
		if d < 18.0 or (looked and d < 65.0):
			_say(at - Vector2(0, rad + 5.0 * _k), sb.surname(m["name"]), 11, Color(INK, fade), 0, true)
			var hp := clampf(float(s.health) / 100.0, 0.0, 1.0)
			var bw := 28.0 * _k
			draw_rect(Rect2(at.x - bw * 0.5, at.y + rad + 2.5 * _k, bw, 2.5 * _k), Color(0, 0, 0, 0.65 * fade))
			draw_rect(Rect2(at.x - bw * 0.5, at.y + rad + 2.5 * _k, bw * hp, 2.5 * _k), Color(ALLY if hp > 0.45 else RED, 0.9 * fade))


# ---------------------------------------------------------------- directional hit & suppression arcs

func _threat_arcs() -> void:
	if sb.threat_arcs.is_empty():
		return
	var c := size * 0.5
	var rad := 124.0 * _k
	var my_pos := sb.here()
	var view_yaw := fposmod(-(float(battle.camera_rig.drive_yaw) + float(battle.camera_rig.free_look_yaw)), 360.0)
	for ta in sb.threat_arcs:
		var p: Vector3 = ta["pos"]
		var to: Vector3 = p - my_pos
		if to.length_squared() < 0.25:
			continue
		var rel_deg := wrapf(rad_to_deg(atan2(to.x, -to.z)) - view_yaw, -180.0, 180.0)
		var ang := deg_to_rad(rel_deg) - PI * 0.5
		var life := clampf(float(ta["t"]) / maxf(0.1, float(ta["max_t"])), 0.0, 1.0)
		var is_hit := str(ta["kind"]) == "hit"
		var col := Color(RED, 0.88 * life) if is_hit else Color(AMBER, 0.58 * life)
		var span := 0.26 if is_hit else 0.19
		var w := (5.5 if is_hit else 3.2) * _k
		draw_arc(c, rad, ang - span, ang + span, 14, col, w, true)


# ---------------------------------------------------------------- reticle & zoom

func _reticle_and_zoom() -> void:
	if battle.camera_rig == null or sb.ride != null:
		return
	var rig = battle.camera_rig
	var ads: bool = rig.sight
	var zf: float = rig.man_zoom_factor()
	# Clean dynamic 4-tick reticle in 3rd person (hidden in 1st person so real iron sights stay sharp!)
	if not rig.first:
		var c := size * 0.5
		var s = sb.man
		var mv := 0.0
		if s != null and is_instance_valid(s) and s.manual_move_dir.length_squared() > 0.01:
			mv = 5.0
		var rec := float(battle.soldier_driver.recoil) * 6.0 if battle.soldier_driver != null else 0.0
		var gap := (4.0 if ads else 8.0) + mv + rec
		var tick := 6.0 if ads else 7.5
		var on_enemy: bool = battle.soldier_driver != null and battle.soldier_driver.aim_hit != null
		var col := Color(AMBER, 0.95) if on_enemy else Color(INK, 0.85 if ads else 0.68)
		for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(c + dir * gap * _k, c + dir * (gap + tick) * _k, Color(0, 0, 0, 0.55 * col.a), 3.0 * _k)
			draw_line(c + dir * gap * _k, c + dir * (gap + tick) * _k, col, maxf(1.2, 1.4 * _k))
		if ads:
			draw_circle(c, 1.6 * _k, Color(col, 0.95))
	# Sleek minimal zoom pill whenever ADS is active (both 1P & 3P!)
	if ads and zf > 1.05:
		var hold_b: bool = rig.hold_breath
		var label := "HOLD BREATH %.1fx" % zf if hold_b else ("FOCUS %.1fx" % zf if rig.focus_zoom else "AIM %.1fx · [SHIFT] BREATH" % zf)
		var pw := _mono.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(11.0 * _k)).x + 36.0 * _k
		var pr := Rect2(Vector2(size.x * 0.5 - pw * 0.5, size.y - 68.0 * _k), Vector2(pw, 22.0 * _k))
		_panel(pr, BG_SOFT, BORDER_BRIGHT if rig.focus_zoom else BORDER)
		TacticalIcons.draw(self, "zoom_eye", Vector2(pr.position.x + 14.0 * _k, pr.get_center().y), 6.2 * _k, AMBER if rig.focus_zoom else INK, true)
		_say(Vector2(pr.position.x + 27.0 * _k, pr.end.y - 6.5 * _k), label, 10.5, AMBER if rig.focus_zoom else INK, 1, true)


# ---------------------------------------------------------------- hands & bottom-right cluster

func _hands() -> void:
	var at := Vector2(size.x * 0.5, size.y * 0.72)
	var s = sb.man
	if sb.down and s != null:
		var held: bool = s.rescuer != null and is_instance_valid(s.rescuer)
		var txt := ("%s is with you" if held and s.rescuer.rescue_phase == "treat" else ("%s is coming" if held else "Bleeding — wait for help")) % ([sb.surname(s.rescuer.display_name)] if held else [])
		_say(at - Vector2(0, 34.0 * _k), txt, 19, INK if held else RED)
		_bar(at - Vector2(0, 18.0 * _k), 220.0 * _k, clampf(float(s.bleed_left) / 80.0, 0.0, 1.0), RED)
	elif s != null and is_instance_valid(s) and sb.ride == null and s.rescuing != null and s.rescue_phase == "treat":
		_bar(at - Vector2(0, 18.0 * _k), 220.0 * _k, 1.0 - float(s.treat_left) / maxf(float(s._treat_len), 0.1), ALLY)
	if not sb.map_open and not sb.prompts.is_empty():
		var parts: Array = sb.prompts.map(func(p): return "[%s] %s" % [p[0], str(p[1]).to_upper()])
		var line := "     ".join(parts)
		var lw := _mono.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(12.5 * _k)).x + 28.0 * _k
		var pr := Rect2(Vector2(at.x - lw * 0.5, at.y - 6.0 * _k), Vector2(lw, 26.0 * _k))
		_panel(pr, BG_SOFT, BORDER)
		_say(Vector2(at.x, pr.end.y - 8.0 * _k), line, 12.5, INK, 0, true)


func _bar(at: Vector2, w: float, v: float, col: Color, h := 5.0) -> void:
	var hh := h * _k
	draw_rect(Rect2(at.x - w * 0.5, at.y, w, hh), Color(0, 0, 0, 0.62))
	draw_rect(Rect2(at.x - w * 0.5, at.y, w * clampf(v, 0.0, 1.0), hh), col)


func _weapon() -> void:
	var s = sb.man
	if sb.ride != null or s == null or not is_instance_valid(s) or not s.is_active():
		return
	var pw := 312.0 * _k
	var ph := 116.0 * _k
	var pr := Rect2(Vector2(size.x - pw - 20.0 * _k, size.y - ph - 20.0 * _k), Vector2(pw, ph))
	_panel(pr, BG_PANEL, BORDER)

	# Left section: Vector posture silhouette + live cover/braced/lean badges + HP/Supp/Stamina bars
	var hp := clampf(float(s.health) / 100.0, 0.0, 1.0)
	var supp := clampf(float(s.suppression) / 100.0, 0.0, 1.0)
	var stam := clampf(float(s.stamina), 0.0, 1.0)
	var pose_icon: String = ["stand", "crouch", "prone"][clampi(int(s.posture), 0, 2)]
	var pose_col := INK.lerp(RED, clampf((85.0 - float(s.health)) / 70.0, 0.0, 1.0))
	TacticalIcons.draw(self, pose_icon, Vector2(pr.position.x + 34.0 * _k, pr.position.y + 34.0 * _k), 16.5 * _k, pose_col, true)

	var cstate := sb.cover_state()
	var c_icon := "cover_open"
	var c_label := "EXPOSED"
	var c_col := TacticalIcons.accent_for("cover_open", DIM)
	if cstate == "full":
		c_icon = "cover_full"
		c_label = "IN COVER"
		c_col = TacticalIcons.accent_for("cover_full", ALLY)
	elif cstate == "half":
		c_icon = "cover_half"
		c_label = "LOW COVER"
		c_col = TacticalIcons.accent_for("cover_half", AMBER)
	var is_braced: bool = battle.camera_rig != null and battle.camera_rig.braced
	if is_braced:
		TacticalIcons.draw(self, "braced", Vector2(pr.position.x + 88.0 * _k, pr.position.y + 24.0 * _k), 9.0 * _k, ALLY, true)
		_say(Vector2(pr.position.x + 88.0 * _k, pr.position.y + 44.0 * _k), "BRACED", 8.8, ALLY, 0, true)
	else:
		TacticalIcons.draw(self, c_icon, Vector2(pr.position.x + 88.0 * _k, pr.position.y + 24.0 * _k), 8.8 * _k, c_col, true)
		_say(Vector2(pr.position.x + 88.0 * _k, pr.position.y + 44.0 * _k), c_label, 8.6, c_col, 0, true)

	var lean_v: float = battle.camera_rig.lean_val if battle.camera_rig != null else 0.0
	if absf(lean_v) > 0.18:
		var ltxt := "LEAN L" if lean_v < 0.0 else "LEAN R"
		var lr := Rect2(Vector2(pr.position.x, pr.position.y - 22.0 * _k), Vector2(68.0 * _k, 18.0 * _k))
		_panel(lr, BG_SOFT, BORDER_BRIGHT)
		_say(Vector2(lr.get_center().x, lr.end.y - 5.0 * _k), ltxt, 9.2, AMBER, 0, true)

	# Thin HP, Suppression & Stamina bars
	var bx := pr.position.x + 14.0 * _k
	var bw := 106.0 * _k
	_bar(Vector2(bx + bw * 0.5, pr.position.y + 66.0 * _k), bw, hp, ALLY if hp > 0.45 else RED, 4.2)
	_say(Vector2(bx, pr.position.y + 62.5 * _k), "HP %d" % roundi(float(s.health)), 9.0, DIM, 1, true)
	_bar(Vector2(bx + bw * 0.5, pr.position.y + 84.0 * _k), bw, supp, AMBER, 3.2)
	_say(Vector2(bx, pr.position.y + 81.0 * _k), "SUPP", 8.2, DIM, 1, true)
	var stam_col := Color(0.56, 0.82, 0.94) if stam > 0.25 else RED
	_bar(Vector2(bx + bw * 0.5, pr.position.y + 102.0 * _k), bw, stam, stam_col, 3.4)
	_say(Vector2(bx, pr.position.y + 99.0 * _k), "STAM", 8.2, stam_col if stam <= 0.25 else DIM, 1, true)

	# Hairline vertical divider
	var div_x := pr.position.x + 132.0 * _k
	draw_line(Vector2(div_x, pr.position.y + 10.0 * _k), Vector2(div_x, pr.end.y - 10.0 * _k), BORDER, maxf(1.0, _k))

	# Right section: Weapon name, ammo counter, reload bar, and SVG item chips
	var rx := pr.end.x - 14.0 * _k
	var wname := str(s.weapon.get("name", "")).to_upper()
	_say(Vector2(rx, pr.position.y + 22.0 * _k), wname, 11.5, DIM, -1, true)
	var mag: int = s.ammo_mag
	if s.reload_timer > 0.0:
		var rmax := maxf(0.1, float(s.weapon.get("reload", 2.0)))
		var rprog := clampf(1.0 - float(s.reload_timer) / rmax, 0.0, 1.0)
		_say(Vector2(rx, pr.position.y + 46.0 * _k), "RELOADING", 13.5, AMBER, -1, true)
		_bar(Vector2(rx - 72.0 * _k, pr.position.y + 52.0 * _k), 144.0 * _k, rprog, AMBER, 4.0)
	else:
		_say(Vector2(rx, pr.position.y + 52.0 * _k), "%d / %d" % [mag, s.ammo_reserve], 24, RED if mag == 0 else INK, -1, true)

	# SVG Item Chips (Grenade, Smoke, Bandage)
	var cx := pr.end.x - 14.0 * _k
	var cy := pr.end.y - 19.0 * _k
	var items: Array = []
	var bandages: int = s.inv.count("bandage")
	if bandages > 0:
		items.append(["bandage", bandages, TacticalIcons.accent_for("bandage", INK)])
	var smokes: int = maxi(int(s.smoke_grenades), s.inv.count("smoke")) if s.inv.has_method("count") else int(s.smoke_grenades)
	if smokes > 0:
		items.append(["smoke", smokes, TacticalIcons.accent_for("smoke", DIM)])
	if s.grenades > 0:
		items.append(["grenade", s.grenades, AMBER])
	for it in items:
		var chip_w := 44.0 * _k
		var cr := Rect2(Vector2(cx - chip_w, cy - 11.0 * _k), Vector2(chip_w, 22.0 * _k))
		_panel(cr, BG_SOFT, BORDER)
		TacticalIcons.draw(self, str(it[0]), Vector2(cr.position.x + 12.0 * _k, cr.get_center().y), 6.8 * _k, it[2], true)
		_say(Vector2(cr.end.x - 7.0 * _k, cr.end.y - 6.0 * _k), "%d" % int(it[1]), 11.5, INK, -1, true)
		cx -= chip_w + 6.0 * _k


# ---------------------------------------------------------------- squad list (TAB)

func _list() -> void:
	var row_h := 24.0 * _k
	var pw := 218.0 * _k
	var ph := 32.0 * _k + float(sb.mates.size() + 1) * row_h
	var pr := Rect2(Vector2(size.x - pw - 20.0 * _k, 80.0 * _k), Vector2(pw, ph))
	_panel(pr, BG_PANEL, BORDER, ALLY)
	_say(pr.position + Vector2(12.0 * _k, 19.0 * _k), "SQUAD", 12, AMBER, 1, true)
	var y := pr.position.y + 38.0 * _k
	# Player row
	var my_ic := _role_icon(sb.man)
	TacticalIcons.draw(self, my_ic, Vector2(pr.position.x + 18.0 * _k, y - 4.0 * _k), 6.6 * _k, AMBER, true)
	_say(Vector2(pr.position.x + 32.0 * _k, y), sb.surname(sb.who), 12, AMBER, 1, true)
	_say(Vector2(pr.end.x - 10.0 * _k, y), "YOU", 10, AMBER, -1, true)
	for m in sb.mates:
		y += row_h
		var s = m.get("s")
		var ok := sb.mate_alive(m)
		var ic := _role_icon(s) if ok else "wounded"
		var ic_col := _role_color(ic) if ok else RED
		TacticalIcons.draw(self, ic, Vector2(pr.position.x + 18.0 * _k, y - 4.0 * _k), 6.4 * _k, ic_col, true)
		_say(Vector2(pr.position.x + 32.0 * _k, y), sb.surname(str(m["name"])), 11.5, INK if ok else RED, 1, true)
		var status := "KIA"
		var scol := RED
		if ok and s != null and is_instance_valid(s):
			if s.is_down():
				status = "WOUNDED"
				scol = RED
			elif s.is_pinned():
				status = "PINNED"
				scol = AMBER
			else:
				status = _role_short(s)
				scol = DIM
		_say(Vector2(pr.end.x - 10.0 * _k, y), status, 9.5, scol, -1, true)


# ---------------------------------------------------------------- mortar ring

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
	_say(c, "%d m   [wheel] range   [right mouse] observe" % roundi(sb.mortar_range / WorldMetrics.VEHICLE_SCALE), 14, INK, 0, true)
	if ready < 1.0:
		_say(c + Vector2(0, 22.0 * _k), "setting up the mortar", 13, DIM, 0, true)
		_bar(c + Vector2(0, 30.0 * _k), 160.0 * _k, ready, AMBER)


# ---------------------------------------------------------------- tactical radial wheel (T)

func _radial_wheel() -> void:
	var c := size * 0.5
	var ease_k := 1.0 - pow(1.0 - clampf(sb.radial_anim, 0.0, 1.0), 3.0)
	var r_in := 48.0 * _k * ease_k
	var r_out := 148.0 * _k * ease_k
	var slices := sb.radial_slices()
	var n := slices.size()
	var step := TAU / float(n)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.025, 0.032, 0.36 * ease_k), true)
	for i in range(n):
		var a0 := -PI * 0.5 - step * 0.5 + float(i) * step
		var a1 := a0 + step
		var hov := (i == sb.radial_hover)
		var sl: Dictionary = slices[i]
		var accent: Color = sl["accent"]
		var bg := Color(0.055, 0.066, 0.078, 0.84)
		if hov:
			bg = Color(0.11, 0.13, 0.15, 0.96).lerp(accent, 0.24)
		var ro := r_out + (7.0 * _k if hov else 0.0)
		var pts := PackedVector2Array()
		var segs := 14
		for k in range(segs + 1):
			var ang := lerpf(a0 + 0.024, a1 - 0.024, float(k) / float(segs))
			pts.append(c + Vector2(cos(ang), sin(ang)) * ro)
		for k in range(segs, -1, -1):
			var ang := lerpf(a0 + 0.024, a1 - 0.024, float(k) / float(segs))
			pts.append(c + Vector2(cos(ang), sin(ang)) * (r_in + 3.0 * _k))
		draw_colored_polygon(pts, bg)
		draw_polyline(pts, accent if hov else Color(1.0, 1.0, 1.0, 0.18), (2.2 if hov else 1.1) * _k, true)
		var amid := (a0 + a1) * 0.5
		var p_mid := c + Vector2(cos(amid), sin(amid)) * ((r_in + ro) * 0.5)
		TacticalIcons.draw(self, str(sl["icon"]), p_mid + Vector2(0.0, -14.0 * _k), (11.5 if hov else 10.0) * _k, accent.lightened(0.18) if hov else INK, true)
		_say(p_mid + Vector2(0.0, 9.0 * _k), str(sl["label"]), 9.2, INK if hov else DIM, 0, true)
		_say(p_mid + Vector2(0.0, 21.0 * _k), str(sl["sub"]), 7.8, accent if hov else Color(0.60, 0.62, 0.66, 0.88), 0, true)
	var hub_col: Color = slices[sb.radial_hover]["accent"] if sb.radial_hover >= 0 else Color(1.0, 1.0, 1.0, 0.28)
	draw_circle(c, r_in, Color(0.04, 0.05, 0.06, 0.78 * ease_k))
	draw_arc(c, r_in, 0.0, TAU, 36, hub_col, 1.6 * _k, true)
	if sb.radial_hover >= 0:
		_say(c + Vector2(0.0, -2.0 * _k), str(slices[sb.radial_hover]["label"]), 9.0, hub_col.lightened(0.2), 0, true)
		_say(c + Vector2(0.0, 12.0 * _k), "RELEASE [T]", 8.0, DIM, 0, true)
	else:
		_say(c + Vector2(0.0, -2.0 * _k), "TACTICAL RADIO", 9.0, INK, 0, true)
		_say(c + Vector2(0.0, 12.0 * _k), "RELEASE · CANCEL", 7.4, DIM, 0, true)


# ---------------------------------------------------------------- WWII 6x30 binoculars overlay (Y) & 1P build bar (J)

func _binoc_overlay() -> void:
	var c := size * 0.5
	var r_lens := minf(size.y * 0.42, size.x * 0.27)
	# Crisp WWII mil-dot stadiametric crosshair (seamless dual-circle SDF housing is rendered by _binoc_mask)
	var ret_col := Color(0.06, 0.07, 0.06, 0.88)
	var ret_hi := Color(0.92, 0.86, 0.72, 0.76)
	var span := r_lens * 0.82
	draw_line(c - Vector2(span, 0.0), c + Vector2(span, 0.0), ret_col, 2.2 * _k)
	draw_line(c - Vector2(span, 0.0), c + Vector2(span, 0.0), ret_hi, 1.0 * _k)
	draw_line(c - Vector2(0.0, span * 0.65), c + Vector2(0.0, span * 0.65), ret_col, 2.2 * _k)
	draw_line(c - Vector2(0.0, span * 0.65), c + Vector2(0.0, span * 0.65), ret_hi, 1.0 * _k)
	for i in range(-5, 6):
		if i == 0:
			continue
		var tx := c.x + float(i) * (span / 6.0)
		var th := (11.0 if i % 2 == 0 else 6.0) * _k
		draw_line(Vector2(tx, c.y - th), Vector2(tx, c.y + th), ret_hi, 1.2 * _k)
	# Rangefinder & hint pill
	var rng_txt := "6x30 BINOCULARS  ·  RANGE %d M" % sb.binoc_range_m
	var rw := _mono.get_string_size(rng_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(11.5 * _k)).x + 36.0 * _k
	var rbox := Rect2(Vector2(c.x - rw * 0.5, c.y + r_lens - 46.0 * _k), Vector2(rw, 24.0 * _k))
	_panel(rbox, BG_PANEL, BORDER_BRIGHT)
	TacticalIcons.draw(self, "binoc", Vector2(rbox.position.x + 15.0 * _k, rbox.get_center().y), 6.5 * _k, AMBER, true)
	_say(Vector2(rbox.position.x + 28.0 * _k, rbox.end.y - 7.0 * _k), rng_txt, 11.0, AMBER, 1, true)
	_say(Vector2(c.x, size.y - 26.0 * _k), "[LMB] SPOT TARGET   ·   [SHIFT] HOLD BREATH   ·   [Y / RMB] LOWER", 11.0, INK, 0, true)


func _build_banner() -> void:
	var names := {"sandbags": "SANDBAG WALL", "mine_at": "ANTI-TANK MINE", "mine_ap": "ANTI-PERSONNEL MINE"}
	var label := "%s (%d LEFT)" % [str(names.get(sb.build_mode, sb.build_mode)).to_upper(), int(sb.build_charges.get(sb.build_mode, 0))]
	var sub := "[LMB] PLACE   ·   [J] CYCLE   ·   [RMB / ESC] CANCEL" if sb.build_valid else "BLOCKED — MOVE TO CLEAR GROUND"
	var bw := 320.0 * _k
	var bh := 44.0 * _k
	var r := Rect2(Vector2(size.x * 0.5 - bw * 0.5, size.y - 84.0 * _k), Vector2(bw, bh))
	var acc := ALLY if sb.build_valid else RED
	_panel(r, BG_PANEL, Color(acc, 0.72), acc)
	TacticalIcons.draw(self, sb.build_mode, Vector2(r.position.x + 22.0 * _k, r.get_center().y), 9.0 * _k, acc, true)
	_say(Vector2(r.position.x + 42.0 * _k, r.position.y + 19.0 * _k), label, 12.0, INK, 1, true)
	_say(Vector2(r.position.x + 42.0 * _k, r.end.y - 8.0 * _k), sub, 9.2, acc if not sb.build_valid else DIM, 1, true)


# ---------------------------------------------------------------- foldable 1941 paper tactical map (M)

func _world_to_paper(wp: Vector3, map_rect: Rect2) -> Vector2:
	var half := float(battle.MAP_HALF)
	var u := clampf((wp.x + half) / maxf(1.0, half * 2.0), 0.0, 1.0)
	var v := clampf((wp.z + half) / maxf(1.0, half * 2.0), 0.0, 1.0)
	return map_rect.position + Vector2(u * map_rect.size.x, v * map_rect.size.y)


func _paper_map() -> void:
	# Subtle dark desk backdrop behind unfolded paper map
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.022, 0.025, 0.62), true)
	var ms := roundf(minf(size.y * 0.72, size.x * 0.62))
	var pad := 26.0 * _k
	var header_h := 34.0 * _k
	var footer_h := 28.0 * _k
	var frame := Rect2(
		Vector2((size.x - (ms + pad * 2.0)) * 0.5, (size.y - (ms + header_h + footer_h + pad)) * 0.5),
		Vector2(ms + pad * 2.0, ms + header_h + footer_h + pad)
	)
	var map_rect := Rect2(frame.position + Vector2(pad, header_h + 4.0 * _k), Vector2(ms, ms))

	# Drop shadow & aged parchment border
	draw_rect(Rect2(frame.position + Vector2(6.0 * _k, 8.0 * _k), frame.size), Color(0, 0, 0, 0.55), true)
	draw_rect(frame, Color(0.84, 0.79, 0.67, 0.96), true)
	draw_rect(frame, Color(0.24, 0.19, 0.14, 0.88), false, 2.0 * _k)
	draw_rect(map_rect, Color(0.18, 0.16, 0.12, 0.95), true)

	# Header
	_say(Vector2(frame.position.x + pad, frame.position.y + 23.0 * _k), "SECTOR MAP · 1941 — %s" % sb.phase().to_upper(), 13, Color(0.16, 0.12, 0.08, 0.95), 1, true)
	_say(Vector2(frame.end.x - pad, frame.position.y + 23.0 * _k), "SCALE 1:5000", 10.5, Color(0.32, 0.25, 0.18, 0.92), -1, true)

	# Topographic map texture tinted like vintage printed field map
	var tex := sb.map_texture()
	if tex != null:
		draw_texture_rect(tex, map_rect, false, Color(0.95, 0.90, 0.78, 0.95))

	# 4x4 Military grid overlay + A-D / 1-4 labels
	var ink_grid := Color(0.16, 0.13, 0.09, 0.34)
	for i in range(5):
		var gx := map_rect.position.x + map_rect.size.x * float(i) / 4.0
		var gy := map_rect.position.y + map_rect.size.y * float(i) / 4.0
		draw_line(Vector2(gx, map_rect.position.y), Vector2(gx, map_rect.end.y), ink_grid, 1.0)
		draw_line(Vector2(map_rect.position.x, gy), Vector2(map_rect.end.x, gy), ink_grid, 1.0)
		if i < 4:
			var cx := map_rect.position.x + map_rect.size.x * (float(i) + 0.5) / 4.0
			var cy := map_rect.position.y + map_rect.size.y * (float(i) + 0.5) / 4.0
			draw_string(_mono, Vector2(cx - 4.0 * _k, map_rect.position.y - 5.0 * _k), ["A", "B", "C", "D"][i], HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(10.0 * _k), Color(0.22, 0.17, 0.12))
			draw_string(_mono, Vector2(map_rect.position.x - 13.0 * _k, cy + 4.0 * _k), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(10.0 * _k), Color(0.22, 0.17, 0.12))

	# Authentic paper fold creases (shadow + subtle highlight edge)
	var crease_x := map_rect.get_center().x
	var crease_y := map_rect.get_center().y
	draw_line(Vector2(crease_x, frame.position.y), Vector2(crease_x, frame.end.y), Color(0.26, 0.20, 0.13, 0.34), 2.2 * _k)
	draw_line(Vector2(crease_x + 2.0 * _k, frame.position.y), Vector2(crease_x + 2.0 * _k, frame.end.y), Color(0.96, 0.92, 0.84, 0.22), 1.2 * _k)
	draw_line(Vector2(frame.position.x, crease_y), Vector2(frame.end.x, crease_y), Color(0.26, 0.20, 0.13, 0.30), 2.0 * _k)
	draw_line(Vector2(frame.position.x, crease_y + 2.0 * _k), Vector2(frame.end.x, crease_y + 2.0 * _k), Color(0.96, 0.92, 0.84, 0.20), 1.2 * _k)
	draw_rect(map_rect, Color(0.18, 0.14, 0.10, 0.9), false, 1.6 * _k)

	# Commander Order dashed line + radius + icon
	var my_pt := _world_to_paper(sb.here(), map_rect)
	if sb.order["kind"] != "":
		var opt := _world_to_paper(sb.order["pos"], map_rect)
		var oicon: String = str(ORDER_ICON.get(str(sb.order["kind"]), "move"))
		draw_dashed_line(my_pt, opt, Color(0.76, 0.42, 0.08, 0.85), 2.0 * _k, 6.0 * _k)
		var orad := clampf(float(sb.order["r"]) / maxf(1.0, float(battle.MAP_HALF) * 2.0) * ms, 8.0 * _k, 38.0 * _k)
		draw_arc(opt, orad, 0.0, TAU, 28, Color(0.76, 0.42, 0.08, 0.72), 1.6 * _k, true)
		_medallion(opt, 9.0 * _k, AMBER, 0.96, Color(0.12, 0.08, 0.03, 0.88))
		TacticalIcons.draw(self, oicon, opt, 5.4 * _k, AMBER, false)

	# Capture Flags
	if battle.capture != null:
		for f in battle.capture.flags:
			if f.locked:
				continue
			var fp := _world_to_paper(f.pos, map_rect)
			var fcol := ALLY_BLUE if f.owner == sb.team else (RED if f.owner >= 0 else INK)
			_medallion(fp, 9.5 * _k, fcol, 0.95)
			_say(fp + Vector2(0.0, 3.8 * _k), str(f.letter), 10.5, fcol, 0, true)

	# Enemy Contact Pings
	for pg in sb.enemy_pings:
		var ep := _world_to_paper(pg["pos"], map_rect)
		var p_icon := "ping_" + str(pg["kind"])
		var pcol := TacticalIcons.accent_for(p_icon, RED)
		_medallion(ep, 8.5 * _k, pcol, 0.94, Color(0.18, 0.04, 0.03, 0.88))
		TacticalIcons.draw(self, p_icon, ep, 5.0 * _k, pcol, false)

	# Squadmates
	for m in sb.mates:
		var s = m.get("s")
		if s == null or not is_instance_valid(s) or s.is_dead() or s == sb.man:
			continue
		var mp := _world_to_paper(s.global_position, map_rect)
		if s.is_down():
			_medallion(mp, 7.2 * _k, RED, 0.95, Color(0.22, 0.03, 0.03, 0.92))
			TacticalIcons.draw(self, "wounded", mp, 4.2 * _k, INK, false)
		else:
			var ic := _role_icon(s)
			_medallion(mp, 6.8 * _k, _role_color(ic), 0.92)
			TacticalIcons.draw(self, ic, mp, 4.0 * _k, _role_color(ic), false)

	# Player position + directional FOV cone
	var yaw_rad := deg_to_rad(-float(battle.camera_rig.drive_yaw))
	var dir2 := Vector2(sin(yaw_rad), -cos(yaw_rad))
	var perp2 := Vector2(-dir2.y, dir2.x)
	var cone_l := 36.0 * _k
	var cone_w := 16.0 * _k
	draw_colored_polygon(PackedVector2Array([my_pt, my_pt + dir2 * cone_l + perp2 * cone_w, my_pt + dir2 * cone_l - perp2 * cone_w]), Color(AMBER.r, AMBER.g, AMBER.b, 0.24))
	draw_colored_polygon(PackedVector2Array([my_pt + dir2 * 8.0 * _k, my_pt - dir2 * 5.0 * _k + perp2 * 5.0 * _k, my_pt - dir2 * 5.0 * _k - perp2 * 5.0 * _k]), Color(0.05, 0.04, 0.03, 0.95))
	draw_colored_polygon(PackedVector2Array([my_pt + dir2 * 6.5 * _k, my_pt - dir2 * 3.8 * _k + perp2 * 3.8 * _k, my_pt - dir2 * 3.8 * _k - perp2 * 3.8 * _k]), AMBER)

	# Corner compass rose (top-right inside map, clear of top border)
	var rose := Vector2(map_rect.end.x - 24.0 * _k, map_rect.position.y + 32.0 * _k)
	draw_circle(rose, 14.0 * _k, Color(0.84, 0.79, 0.67, 0.78))
	draw_arc(rose, 14.0 * _k, 0.0, TAU, 20, Color(0.22, 0.17, 0.12, 0.85), 1.2 * _k, true)
	draw_line(rose + Vector2(0, 9.0 * _k), rose + Vector2(0, -10.0 * _k), Color(0.18, 0.12, 0.08), 1.8 * _k)
	draw_colored_polygon(PackedVector2Array([rose + Vector2(0, -11.0 * _k), rose + Vector2(-4.0 * _k, -3.0 * _k), rose + Vector2(4.0 * _k, -3.0 * _k)]), Color(0.68, 0.18, 0.12))
	draw_string(_mono, rose + Vector2(-3.5 * _k, -14.0 * _k), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(9.5 * _k), Color(0.18, 0.12, 0.08))

	# Footer legend
	_say(Vector2(frame.get_center().x, frame.end.y - 10.0 * _k), "YOU (AMBER)  ·  SQUAD (GREEN)  ·  ORDERS (DASHED)  ·  CONTACT (RED)  ·  [M / ESC] CLOSE", 10, Color(0.20, 0.15, 0.10, 0.94), 0, true)
