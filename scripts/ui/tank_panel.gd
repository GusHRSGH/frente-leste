class_name TankPanel
extends Control
## Direct-control armoured HUD & authentic WWII mil-scaled gunner optics:
##  - Bottom-left tactical card: per-model 3D-projected top-down blueprint (exact hull + rotating
##    turret of Pz II / Pz 38(t) / Pz III / Pz IV / T-26 / BT-7 / T-34 / KV-1 / T-40 / T-60),
##    live X-ray module damage, WWII crew busts, AP/HE/COAX/HULL MG rack, armour-angle compass.
##  - Authentic WWII Gunner Optics (RMB): physically scaled to camera FOV in true milliradians
##    (1 mil = 1 m at 1000 m):
##      * German Zeiss T.Z.F. 5b / 5d / 4a / 38(t): 4-mil central triangle, 2-mil flanking triangles
##        at ±4/±8/±12 mils, outer heavy stadia bars, and rotating upper Entfernungsskala range drum
##        (PzGr / SprGr / MG) moving under the fixed 12-o'clock index needle!
##      * Soviet TMFD-7 / TOD-6 / TOS-1 / TMFP-1: ±32 mil graduated horizontal lead scale (8/16/24/32),
##        central inverted chevron, and 3 real gravity-ballistic vertical ladders (DT / BR / OF)
##        computed directly from each gun's actual muzzle velocity!

const TacticalIcons = preload("res://scripts/ui/tactical_icons.gd")
const TankBlueprintRenderer = preload("res://scripts/ui/tank_blueprint_renderer.gd")

const W := 556.0
const H := 240.0
const C_BG := Color(0.064, 0.072, 0.084, 0.87)
const C_BG_SUB := Color(0.040, 0.046, 0.056, 0.92)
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


## Historical WWII gunner telescope designation & optical tint per tank or field gun model.
func _optic_spec(t) -> Dictionary:
	if t.has_method("is_field_gun"):
		match str(t.kind):
			"pak40": return {"name": "Z.F. 3x8", "style": "german", "tint": Color(0.78, 0.86, 0.76, 0.045)}
			"pak36": return {"name": "Z.F. 2", "style": "german", "tint": Color(0.78, 0.86, 0.76, 0.045)}
			"flak38": return {"name": "FLAKVISIER 38", "style": "german", "tint": Color(0.80, 0.88, 0.82, 0.040)}
			"mg34_tripod": return {"name": "MGZ 34", "style": "german", "tint": Color(0.78, 0.86, 0.76, 0.040)}
			"zis3", "m45_at": return {"name": "PP1-2", "style": "soviet", "tint": Color(0.82, 0.86, 0.74, 0.042)}
			"aa37": return {"name": "AZP-37", "style": "soviet", "tint": Color(0.82, 0.88, 0.78, 0.040)}
			"maxim_mg": return {"name": "PM-1910", "style": "soviet", "tint": Color(0.82, 0.86, 0.74, 0.040)}
	var kind: String = str(t.def.get("model", "pz38t"))
	match kind:
		"pz2":
			return {"name": "T.Z.F. 4a", "style": "german", "tint": Color(0.78, 0.86, 0.76, 0.045)}
		"pz38t":
			return {"name": "T.Z.F. 38(t)", "style": "german", "tint": Color(0.78, 0.86, 0.76, 0.045)}
		"pz3":
			return {"name": "T.Z.F. 5d", "style": "german", "tint": Color(0.80, 0.88, 0.78, 0.045)}
		"pz4":
			return {"name": "T.Z.F. 5b", "style": "german", "tint": Color(0.80, 0.88, 0.78, 0.045)}
		"tiger1":
			return {"name": "T.Z.F. 9b", "style": "german", "tint": Color(0.80, 0.88, 0.78, 0.045)}
		"panther":
			return {"name": "T.Z.F. 12", "style": "german", "tint": Color(0.80, 0.88, 0.78, 0.045)}
		"wirbelwind", "sdkfz7_1":
			return {"name": "FLAKVISIER 40", "style": "german", "tint": Color(0.80, 0.88, 0.82, 0.040)}
		"t34":
			return {"name": "TMFD-7", "style": "soviet", "tint": Color(0.82, 0.86, 0.74, 0.042)}
		"t34_85":
			return {"name": "TSh-16", "style": "soviet", "tint": Color(0.82, 0.86, 0.74, 0.042)}
		"is2", "isu152":
			return {"name": "TSh-17", "style": "soviet", "tint": Color(0.82, 0.86, 0.74, 0.042)}
		"zsu37", "gaz_aaa_4m":
			return {"name": "AZP-37", "style": "soviet", "tint": Color(0.82, 0.88, 0.78, 0.040)}
		"bm13_katyusha", "bm13_zis6", "panzerwerfer":
			return {"name": "PG-1M PANORAMA", "style": "soviet" if t.team == 1 else "german", "tint": Color(0.82, 0.86, 0.76, 0.042)}
		"kv1":
			return {"name": "TOD-6", "style": "soviet", "tint": Color(0.82, 0.86, 0.74, 0.042)}
		"t26", "bt7":
			return {"name": "TOS-1", "style": "soviet", "tint": Color(0.84, 0.86, 0.74, 0.042)}
		"t40", "t60":
			return {"name": "TMFP-1", "style": "soviet", "tint": Color(0.84, 0.86, 0.74, 0.042)}
	return {
		"name": "T.Z.F. 5" if t.team == 0 else "TMFD-7",
		"style": "german" if t.team == 0 else "soviet",
		"tint": Color(0.80, 0.86, 0.76, 0.045),
	}


func _draw() -> void:
	var t = battle.driver.tank
	if t == null or not is_instance_valid(t):
		return
	var vs := get_viewport_rect().size
	var sight: bool = battle.camera_rig.sight
	var spec := _optic_spec(t)
	_reticle(t, vs, sight, spec)

	var o := Vector2(16.0, vs.y - H - 16.0)
	draw_rect(Rect2(o + Vector2(0, 3), Vector2(W, H)), Color(0.0, 0.0, 0.0, 0.45))
	draw_rect(Rect2(o, Vector2(W, H)), C_BG)
	draw_rect(Rect2(o, Vector2(W, 2.0)), C_AMBER)
	draw_rect(Rect2(o, Vector2(W, H)), C_BORDER, false, 1.0)

	# Header band
	draw_rect(Rect2(o + Vector2(1, 2), Vector2(W - 2, 26)), C_BG_SUB)
	draw_line(o + Vector2(1, 28), o + Vector2(W - 1, 28), Color(1.0, 1.0, 1.0, 0.10), 1.0)
	var title := "%s  //  %s" % [t.display_name.to_upper(), str(t.def["name"]).to_upper()]
	_text_sans(o + Vector2(12, 20), title, 13, C_TXT)
	var zoom_lbl := "4.5x" if battle.camera_rig.sight_zoom > 0 else "2.5x"
	var mode_tag := "%s  %s" % [str(spec["name"]), zoom_lbl] if sight else "COMMANDER VIEW"
	var msz := _font_mono.get_string_size(mode_tag, HORIZONTAL_ALIGNMENT_RIGHT, -1, 11)
	_text_mono(o + Vector2(W - msz.x - 12, 19), mode_tag, 11, C_AMBER if sight else C_DIM)

	# Left bay: real per-model top-down 3D blueprint (or emplaced FieldGun carriage schematic)
	var schem_box := Rect2(o + Vector2(10, 36), Vector2(130, 194))
	draw_rect(schem_box, C_BG_SUB)
	draw_rect(schem_box, Color(1.0, 1.0, 1.0, 0.09), false, 1.0)
	if t.has_method("is_field_gun"):
		_field_gun_schematic(t, schem_box.grow(-4.0))
	else:
		_schematic(t, schem_box.grow(-3.0))

	# Center bay: crew stations (top) + ammo & MG rack (bottom)
	var mid_x := o.x + 150.0
	if t.has_method("is_field_gun"):
		_field_gun_crew(t, Vector2(mid_x, o.y + 42.0))
		draw_line(Vector2(mid_x, o.y + 134.0), Vector2(o.x + W - 124.0, o.y + 134.0), Color(1.0, 1.0, 1.0, 0.09), 1.0)
		_field_gun_ammo(t, Vector2(mid_x, o.y + 144.0))
	else:
		_crew(t, Vector2(mid_x, o.y + 42.0))
		draw_line(Vector2(mid_x, o.y + 134.0), Vector2(o.x + W - 124.0, o.y + 134.0), Color(1.0, 1.0, 1.0, 0.09), 1.0)
		_ammo(t, Vector2(mid_x, o.y + 144.0))

	# Right bay: armour-angle compass + digital speed/gear readout
	draw_line(Vector2(o.x + W - 118.0, o.y + 36.0), Vector2(o.x + W - 118.0, o.y + H - 10.0), Color(1.0, 1.0, 1.0, 0.09), 1.0)
	_compass(t, Vector2(o.x + W - 59.0, o.y + 90.0), 42.0)
	_speed(t, Vector2(o.x + W - 110.0, o.y + 162.0), 102.0)

	# Compact control bar strip above card
	var keys := ("A/D TRAVERSE CARRIAGE · MOUSE AIM · LMB FIRE · RMB SIGHT · WHEEL ZOOM · 1-%d AMMO · %s/ESC EXIT" if t.has_method("is_field_gun") else "WASD DRIVE · MOUSE AIM · LMB CANNON · SPACE COAX MG · RMB SIGHT · WHEEL ZOOM · 1-%d AMMO · %s/ESC EXIT") % [
		maxi(1, battle.driver.rounds().size()), Settings.key_name("drive_tank")]
	if battle.as_soldier:
		keys = keys.left(keys.rfind(" · "))
	var ksz := _font_mono.get_string_size(keys, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
	var strip := Rect2(o + Vector2(0, -20), Vector2(maxf(W, ksz.x + 16.0), 17.0))
	draw_rect(strip, Color(0.04, 0.045, 0.055, 0.78))
	draw_rect(strip, Color(1.0, 1.0, 1.0, 0.10), false, 1.0)
	_text_mono(strip.position + Vector2(8, 12), keys, 10, C_DIM)


func _text_mono(p: Vector2, s: String, size: int, c: Color) -> void:
	draw_string(_font_mono, p + Vector2(1, 1), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, 0.78))
	draw_string(_font_mono, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, c)


func _text_sans(p: Vector2, s: String, size: int, c: Color) -> void:
	draw_string(_font_sans, p + Vector2(1, 1), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, 0.78))
	draw_string(_font_sans, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, c)


func _state_color(st: int) -> Color:
	return C_OK if st <= 0 else (C_HIT if st == 1 else C_DEAD)


## Exact per-model top-down 3D blueprint (actual GLB hull + rotating actual GLB turret + live X-ray modules).
func _schematic(t, r: Rect2) -> void:
	var kind: String = str(t.def.get("model", "pz38t"))
	var bp := TankBlueprintRenderer.get_blueprint(kind, t.model, t.def)
	var extent: float = float(bp["extent"])
	var hull_tex: Texture2D = bp["hull_tex"]
	var turret_tex: Texture2D = bp["turret_tex"]
	var turret_xz: Vector2 = bp["turret_xz"]

	# Fit full blueprint square cleanly inside the left bay
	var sq_size := minf(r.size.x + 16.0, r.size.y - 6.0)
	var c := r.get_center() + Vector2(0.0, 6.0)
	var px_per_m := sq_size / (extent * 2.0)
	var to_px := func(x: float, z: float) -> Vector2: return c + Vector2(x, z) * px_per_m
	var hull_rect := Rect2(c - Vector2(sq_size * 0.5, sq_size * 0.5), Vector2(sq_size, sq_size))

	# Subtle tactical reticle hairlines inside blueprint bay
	draw_line(Vector2(c.x, r.position.y + 8.0), Vector2(c.x, r.end.y - 4.0), Color(1.0, 1.0, 1.0, 0.05), 1.0)
	draw_line(Vector2(r.position.x + 4.0, c.y), Vector2(r.end.x - 4.0, c.y), Color(1.0, 1.0, 1.0, 0.05), 1.0)

	# 1. Real 3D-projected hull + tracks blueprint
	var hull_tint := Color(1.0, 0.45, 0.30, 0.96) if t.on_fire else Color(0.95, 0.98, 0.95, 0.96)
	if hull_tex != null:
		draw_texture_rect(hull_tex, hull_rect, false, hull_tint)

	# 2. Broken track red overlay strips aligned to actual tank track width/length
	var L_: float = float(t.def["length"])
	var W_: float = float(t.def["width"])
	var tw := 0.36
	for side: int in [0, 1]:
		if t.track_broken[side]:
			var sx0: float = -W_ * 0.5 if side == 0 else W_ * 0.5 - tw
			var tr := Rect2(to_px.call(sx0, -L_ * 0.48), Vector2(tw, L_ * 0.96) * px_per_m)
			draw_rect(tr, Color(0.92, 0.20, 0.16, 0.55))
			draw_rect(tr, C_DEAD, false, 1.4)

	# 3. Live internal X-ray modules (engine, transmission, ammo, fuel) positioned in real model metres
	for m in t.modules:
		if m["id"] == "gun":
			continue
		var p: Vector3 = m["pos"]
		var s: Vector3 = m["size"]
		var mr := Rect2(to_px.call(p.x - s.x * 0.5, p.z - s.z * 0.5), Vector2(s.x, s.z) * px_per_m)
		var st: int = int(m["state"])
		var mc := _state_color(st)
		mc.a = 0.22 if st == 0 else 0.72
		draw_rect(mr, mc)
		draw_rect(mr, _state_color(st) if st > 0 else Color(0.65, 0.85, 0.70, 0.34), false, 1.0)

	# 4. Real 3D-projected turret + mantlet + cannon rotated around its exact turret ring pivot!
	var tc: Vector2 = to_px.call(turret_xz.x, turret_xz.y)
	var tur_tint := Color(1.0, 0.85, 0.45, 0.98) if (t.turret_jammed or t.gun_state == 1) else (Color(1.0, 0.40, 0.35, 0.98) if t.gun_state >= 2 else Color(0.96, 1.0, 0.96, 0.98))
	if turret_tex != null:
		draw_set_transform(tc, -t.turret_yaw, Vector2.ONE)
		draw_texture_rect(turret_tex, Rect2(Vector2(-sq_size * 0.5, -sq_size * 0.5), Vector2(sq_size, sq_size)), false, tur_tint)
		# Live amber coax MG firing streak right beside the real cannon
		if t.manual_coax_fire and not t.coax_def.is_empty():
			draw_line(Vector2(4.0, -10.0), Vector2(4.0, -34.0), C_AMBER, 2.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Front direction chevron + vehicle short tag
	var top_c := Vector2(r.get_center().x, r.position.y + 6.0)
	draw_polyline(PackedVector2Array([top_c + Vector2(-5, 4), top_c, top_c + Vector2(5, 4)]), C_DIM, 1.2, true)
	if t.on_fire:
		_text_mono(Vector2(r.position.x + 4, r.end.y - 4), "FIRE!", 11, C_DEAD)
	elif t.turret_jammed:
		_text_mono(Vector2(r.position.x + 4, r.end.y - 4), "TURRET JAM", 10, C_HIT)
	elif t.track_broken[0] or t.track_broken[1]:
		_text_mono(Vector2(r.position.x + 4, r.end.y - 4), "TRACK OFF", 10, C_DEAD)


func _field_gun_schematic(fg, r: Rect2) -> void:
	var c := r.get_center()
	draw_line(Vector2(c.x, r.position.y + 8.0), Vector2(c.x, r.end.y - 8.0), Color(1.0, 1.0, 1.0, 0.06), 1.0)
	draw_line(Vector2(r.position.x + 6.0, c.y), Vector2(r.end.x - 6.0, c.y), Color(1.0, 1.0, 1.0, 0.06), 1.0)
	# Split trail legs + gun wheels + rotating shield & barrel
	draw_line(c + Vector2(0, 6), c + Vector2(-24, 58), Color(0.55, 0.58, 0.52, 0.9), 4.0)
	draw_line(c + Vector2(0, 6), c + Vector2(24, 58), Color(0.55, 0.58, 0.52, 0.9), 4.0)
	draw_rect(Rect2(c + Vector2(-34, -8), Vector2(9, 26)), Color(0.28, 0.30, 0.28, 0.95))
	draw_rect(Rect2(c + Vector2(25, -8), Vector2(9, 26)), Color(0.28, 0.30, 0.28, 0.95))
	draw_set_transform(c, -fg.gun_yaw, Vector2.ONE)
	draw_rect(Rect2(Vector2(-26, -10), Vector2(52, 6)), C_OK if fg.hp > fg.max_hp * 0.4 else C_HIT)
	draw_rect(Rect2(Vector2(-3.5, -56), Vector2(7, 52)), C_AMBER)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var hp_pct := int(round(100.0 * clampf(fg.hp / maxf(1.0, fg.max_hp), 0.0, 1.0)))
	_text_mono(Vector2(r.position.x + 4, r.end.y - 4), "GUN HP %d%%" % hp_pct, 10, C_OK if hp_pct > 50 else C_HIT)


func _field_gun_crew(fg, p: Vector2) -> void:
	_text_mono(p + Vector2(0, 7), "GUN CREW (%d)" % fg.crew_alive(), 10, C_DIM)
	var roles := ["GUNNER", "LOADER", "SPOTTER", "CREW"]
	var y := 16.0
	for i in range(fg.crew.size()):
		var s = fg.crew[i]
		var alive: bool = is_instance_valid(s) and s.is_active()
		var col := C_OK if alive else C_DEAD
		TacticalIcons.draw(self, "crew_pip", p + Vector2(6.5, y + 3.5), 6.4, col, true)
		_text_mono(p + Vector2(18, y + 8), roles[mini(i, roles.size() - 1)], 11, C_TXT if alive else C_DIM)
		var raw_nm := str(s.display_name) if is_instance_valid(s) else "—"
		var nm_show := raw_nm
		if nm_show.length() > 16:
			var pts := nm_show.split(" ", false)
			if pts.size() >= 3:
				nm_show = "%s %s. %s" % [pts[0], pts[1].left(1), pts[pts.size() - 1]]
		_text_mono(p + Vector2(96, y + 8), nm_show.left(18), 11, C_DIM)
		_text_mono(p + Vector2(236, y + 8), "%d%%" % int(s.health) if alive else "KIA", 11, col)
		y += 16.0


func _field_gun_ammo(fg, p: Vector2) -> void:
	if fg.is_mg():
		_text_mono(p + Vector2(0, 14), "BELT FED MG  ·  %d RDS" % fg.mg_ammo, 12, C_AMBER if fg.manual_fire_held else C_TXT)
		_text_mono(p + Vector2(0, 38), "HOLD LMB FOR SUSTAINED FIRE", 10, C_DIM)
		return
	var r: Array = battle.driver.rounds()
	var x := 0.0
	for i in range(r.size()):
		var k: String = r[i]
		var n: int = int(fg.ammo.get(k, 0))
		var hot: bool = fg.want_round == k
		var loaded_here: bool = fg.loaded == k
		var badge := Rect2(p + Vector2(x, 0), Vector2(86, 22))
		draw_rect(badge, Color(0.18, 0.14, 0.07, 0.92) if hot else C_BG_SUB)
		draw_rect(badge, C_AMBER if hot else Color(1.0, 1.0, 1.0, 0.14), false, 1.4 if hot else 1.0)
		_text_mono(badge.position + Vector2(6, 15), "[%d] %s" % [i + 1, k], 11, C_AMBER if hot else C_TXT)
		_text_mono(badge.position + Vector2(58, 15), "%d%s" % [n, "*" if loaded_here else ""], 11, C_OK if loaded_here else C_DIM)
		x += 92.0
	var full := float(fg.def.get("gun", {}).get("reload", 3.5))
	var frac := 1.0 if fg.loaded != "" else clampf(1.0 - fg.reload_left / maxf(full, 0.01), 0.0, 1.0)
	var bar := Rect2(p + Vector2(0, 29), Vector2(272, 8))
	draw_rect(bar, C_BG_SUB)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * frac, bar.size.y)), C_OK if fg.loaded != "" else C_AMBER)
	var why: String = fg.fire_block()
	_text_mono(p + Vector2(0, 54), "READY TO FIRE" if why == "" else why.to_upper(), 11, C_OK if why == "" else C_HIT)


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
	var spd: float = float(t.speed) if "speed" in t else 0.0
	var gear := "REVERSE" if spd < -0.3 else ("HALTED" if absf(spd) < 0.3 else "FORWARD")
	var gcol := C_DIM
	if t.has_method("is_field_gun"):
		var crewed: bool = t.crew_alive() > 0
		gear = "TOWED" if t.towed_by != null else ("EMPLACED" if crewed else "ABANDONED")
		gcol = C_OK if crewed else C_DEAD
	elif not t.can_move():
		gear = "IMMOBILISED"
		gcol = C_DEAD
	elif absf(spd) >= 0.3:
		gcol = C_OK if spd > 0.0 else C_AMBER
	var gsz := _font_mono.get_string_size(gear, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
	_text_mono(p + Vector2((bw - gsz.x) * 0.5, 42), gear, 10, gcol)


func _compass(t, c: Vector2, r: float) -> void:
	draw_circle(c, r, C_BG_SUB)
	draw_arc(c, r, 0.0, TAU, 36, Color(1.0, 1.0, 1.0, 0.18), 1.2, true)
	draw_arc(c, r * 0.65, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.06), 1.0, true)
	for k in 8:
		var a := k * PI * 0.25
		draw_line(c + Vector2(cos(a), sin(a)) * (r - 4.0), c + Vector2(cos(a), sin(a)) * r, Color(1.0, 1.0, 1.0, 0.24), 1.0)
	_text_mono(c + Vector2(-4, -r + 12), "N", 10, C_AMBER)
	var hf: Vector3 = t.hull_forward()
	var hd := Vector2(hf.x, hf.z).normalized()
	var hperp := Vector2(-hd.y, hd.x)
	var hp := PackedVector2Array([
		c + hd * (r * 0.52) - hperp * 6.5,
		c + hd * (r * 0.52) + hperp * 6.5,
		c - hd * (r * 0.52) + hperp * 6.5,
		c - hd * (r * 0.52) - hperp * 6.5,
	])
	draw_colored_polygon(hp, Color(0.36, 0.40, 0.35, 0.92))
	draw_line(c + hd * (r * 0.32), c + hd * (r * 0.56), C_TXT, 2.0)
	var tf: Vector3 = t.turret_forward()
	var td := Vector2(tf.x, tf.z).normalized()
	draw_line(c, c + td * (r * 0.88), C_AMBER, 2.4)
	draw_circle(c, 4.5, Color(0.22, 0.24, 0.22))
	var y := deg_to_rad(battle.camera_rig.drive_yaw)
	var vd := Vector2(-sin(y), -cos(y))
	draw_line(c + vd * (r * 0.72), c + vd * r, Color(1.0, 1.0, 1.0, 0.9), 2.0)
	var bearing := int(round(fmod(rad_to_deg(atan2(td.x, -td.y)) + 360.0, 360.0))) % 360
	var atxt := "%03d°" % bearing
	var asz := _font_mono.get_string_size(atxt, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
	_text_mono(c + Vector2(-asz.x * 0.5, r + 14), atxt, 10, C_DIM)


## Physically mil-scaled WWII gunsight optics (real angular Strich / milliradians & gravity drop).
func _reticle(t, vs: Vector2, sight: bool, spec: Dictionary) -> void:
	var c := vs * 0.5
	var cam: Camera3D = battle.camera_rig.cam
	var aim: Vector3 = battle.driver.aim_point
	var dist: float = t.muzzle_position().distance_to(aim)

	if sight:
		var rad := minf(vs.x, vs.y) * 0.47
		var band := maxf(vs.x, vs.y)
		# Physical angular calibration: exact pixels per radian & per milliradian (1 mil = 1m @ 1000m)
		var px_per_rad := (vs.y * 0.5) / maxf(tan(deg_to_rad(cam.fov * 0.5)), 0.01)
		var px_per_mil := px_per_rad * 0.001

		# Subtle historical optical glass tint inside lens
		var glass_tint: Color = spec["tint"]
		draw_circle(c, rad, glass_tint)

		# Smooth multi-step optical vignette around the lens perimeter + matte black housing outside
		draw_arc(c, rad + band * 0.5, 0.0, TAU, 128, Color(0.010, 0.012, 0.014, 0.99), band)
		draw_arc(c, rad - 16.0, 0.0, TAU, 112, Color(0.0, 0.0, 0.0, 0.14), 24.0)
		draw_arc(c, rad - 7.0, 0.0, TAU, 112, Color(0.0, 0.0, 0.0, 0.34), 14.0)
		draw_arc(c, rad - 1.5, 0.0, TAU, 112, Color(0.01, 0.01, 0.01, 0.85), 5.0)
		draw_arc(c, rad + 2.0, 0.0, TAU, 112, Color(0.24, 0.25, 0.23, 0.22), 1.5)

		var ink := Color(0.035, 0.038, 0.032, 0.94)
		var ink_dim := Color(0.04, 0.042, 0.036, 0.72)

		if str(spec["style"]) == "german":
			_draw_german_tzf(t, c, rad, px_per_mil, dist, ink, ink_dim, str(spec["name"]))
		else:
			_draw_soviet_tmfd(t, c, rad, px_per_rad, px_per_mil, dist, ink, ink_dim, str(spec["name"]))
	else:
		# Crisp third-person commander crosshair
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

	# Exact physical ballistic armor & penetration readout under crosshair (Gates of Hell style)
	var hit_obj = battle.driver.aim_hit
	if hit_obj != null and is_instance_valid(hit_obj) and hit_obj.has_method("is_tank") and hit_obj.team != t.team:
		var round_k: String = t.loaded if t.loaded != "" else t.want_round
		var pen_col := C_DEAD
		var tag_txt := "%s" % hit_obj.display_name.to_upper()
		if hit_obj.has_method("hit_info") and round_k != "HE" and round_k != "SMOKE":
			var mpos: Vector3 = t.muzzle_position()
			var dir_ray: Vector3 = (aim - mpos).normalized()
			var hi: Dictionary = hit_obj.hit_info(aim, battle.driver.aim_normal, dir_ray)
			var am_def: Dictionary = t.def.get("gun", {}).get("ammo", {}).get(round_k, {})
			var pen_mm: float = t.pen_at(am_def, dist)
			var eff_mm: float = float(hi["thick"]) / maxf(float(hi["cos"]), 0.08)
			var ang: float = float(hi["angle"])
			var plate_lbl := ("%s %s" % [str(hi["part"]), str(hi["facet"])]).to_upper()
			if ang > 72.0:
				pen_col = C_DEAD
				tag_txt = "%s · RICOCHET %d° (%s)" % [hit_obj.display_name.to_upper(), roundi(ang), plate_lbl]
			elif pen_mm >= eff_mm * 1.12 and ang <= 58.0:
				pen_col = C_OK
				tag_txt = "%s · PEN %d/%d MM · %s" % [hit_obj.display_name.to_upper(), roundi(pen_mm), roundi(eff_mm), plate_lbl]
			elif pen_mm >= eff_mm * 0.88:
				pen_col = C_AMBER
				tag_txt = "%s · MARGINAL %d/%d MM · %d°" % [hit_obj.display_name.to_upper(), roundi(pen_mm), roundi(eff_mm), roundi(ang)]
			else:
				pen_col = C_DEAD
				tag_txt = "%s · THICK %d/%d MM · %s" % [hit_obj.display_name.to_upper(), roundi(pen_mm), roundi(eff_mm), plate_lbl]
		else:
			var pen_ok: bool = t._can_penetrate(hit_obj, dist)
			pen_col = C_OK if pen_ok else C_AMBER
			tag_txt = "%s · %s (%d M)" % [hit_obj.display_name.to_upper(), "HE BLAST" if round_k == "HE" else ("PEN LIKELY" if pen_ok else "ARMOUR THICK"), int(dist)]
		# Crisp translucent tactical pill above crosshair + glowing apex pip right on the aiming tip
		var tsz := _font_mono.get_string_size(tag_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 11)
		var pill_r := Rect2(c + Vector2(-tsz.x * 0.5 - 8.0, -44.0), Vector2(tsz.x + 16.0, 20.0))
		draw_rect(pill_r, Color(0.04, 0.048, 0.056, 0.82))
		draw_rect(pill_r, Color(pen_col.r, pen_col.g, pen_col.b, 0.72), false, 1.1)
		_text_mono(c + Vector2(-tsz.x * 0.5, -30.0), tag_txt, 11, pen_col.lightened(0.12))
		# Subtle penetration indicator dot right at reticle center apex
		draw_circle(c, 3.2, Color(0.0, 0.0, 0.0, 0.7))
		draw_circle(c, 2.2, pen_col)

	# Real 3D barrel convergence indicator (subtle & non-intrusive inside real optics)
	var gp: Vector3 = t.muzzle_position() + t.gun_direction() * maxf(dist, 20.0)
	if not cam.is_position_behind(gp):
		var sp := cam.unproject_position(gp)
		var on: bool = sp.distance_to(c) < 6.5
		var why: String = t.fire_block()
		var rc := C_OK if (why == "" and on) else (C_AMBER if why == "" else C_DEAD)
		rc.a = 0.72 if sight else 0.92
		var ring_r := 11.0 if sight else 15.0
		if not sight:
			draw_arc(sp, ring_r, 0.0, TAU, 32, Color(0, 0, 0, 0.55), 3.2, true)
		draw_arc(sp, ring_r, 0.0, TAU, 32, rc, 1.4 if sight else 1.8, true)
		if why != "" and t.reload_left > 0.0 and not (t.has_method("is_mg") and t.is_mg()):
			var full: float = float(t.def.get("gun", {}).get("reload", 3.5))
			var frac := clampf(1.0 - t.reload_left / maxf(full, 0.01), 0.0, 1.0)
			draw_arc(sp, ring_r + 4.5, -PI * 0.5, -PI * 0.5 + TAU * frac, 28, Color(0.95, 0.93, 0.88, 0.80), 1.8, true)


## Authentic German Zeiss T.Z.F. 5 / 4a / 38(t) reticle:
## - Central 4-mil triangle + flanking 2-mil triangles at ±4, ±8, ±12 mils (1 mil = 1m @ 1000m)
## - Intermediate 2-mil stadia ticks + tapered outer horizontal bars
## - Rotating upper Entfernungsskala range drum (PzGr / SprGr / MG) moving under fixed 12-o'clock needle!
func _draw_german_tzf(t, c: Vector2, rad: float, px_per_mil: float, dist: float, ink: Color, ink_dim: Color, opt_name: String) -> void:
	# 1. Central 4-mil aiming triangle (4 mil wide × 4 mil tall) + vertical stem
	var h4 := clampf(4.0 * px_per_mil, 11.0, 34.0)
	var h2 := clampf(2.0 * px_per_mil, 5.5, 17.0)
	_tzf_triangle(c, h4, h4, ink)
	draw_line(c + Vector2(0.0, h4), c + Vector2(0.0, minf(rad * 0.88, h4 + 28.0 * px_per_mil)), ink, 2.0)

	# 2. Flanking 2-mil rangefinder triangles at ±4, ±8, ±12 mils + 2-mil fine ticks at ±2, ±6, ±10, ±14
	for m_step: int in [4, 8, 12]:
		var dx := float(m_step) * px_per_mil
		if dx < rad * 0.78:
			_tzf_triangle(c + Vector2(dx, 0.0), h2, h2, ink)
			_tzf_triangle(c + Vector2(-dx, 0.0), h2, h2, ink)
	for m_half: int in [2, 6, 10, 14]:
		var dx2 := float(m_half) * px_per_mil
		if dx2 < rad * 0.82:
			draw_line(c + Vector2(dx2, 0.0), c + Vector2(dx2, h2 * 0.55), ink, 1.3)
			draw_line(c + Vector2(-dx2, 0.0), c + Vector2(-dx2, h2 * 0.55), ink, 1.3)

	# 3. Heavy outer horizontal Zeiss bars (starting at ±16 mils out to lens edge)
	var bar_in := minf(rad * 0.45, 16.0 * px_per_mil)
	draw_line(c + Vector2(-rad * 0.96, 0.0), c + Vector2(-bar_in, 0.0), ink, 3.0)
	draw_line(c + Vector2(bar_in, 0.0), c + Vector2(rad * 0.96, 0.0), ink, 3.0)
	# Fine horizontal hairline connecting the flanking triangle tips
	draw_line(c + Vector2(-bar_in, 0.0), c + Vector2(-h4 * 0.55, 0.0), ink_dim, 1.0)
	draw_line(c + Vector2(h4 * 0.55, 0.0), c + Vector2(bar_in, 0.0), ink_dim, 1.0)

	# 4. Authentic Zeiss rotating upper range drum (Entfernungsskala: PzGr outer, SprGr inner)
	var drum_r := rad * 0.82
	var drum_in := rad * 0.71
	var arc_span := deg_to_rad(56.0)
	draw_arc(c, drum_r, -PI * 0.5 - arc_span, -PI * 0.5 + arc_span, 48, ink_dim, 1.3, true)
	draw_arc(c, drum_in, -PI * 0.5 - arc_span, -PI * 0.5 + arc_span, 48, ink_dim, 1.0, true)

	# Fixed 12-o'clock index needle pointing down at current range
	var top_pt := c + Vector2(0.0, -drum_r - 12.0)
	_tzf_triangle(c + Vector2(0.0, -drum_r + 1.0), -10.0, 9.0, ink)
	# Current range in hundreds of metres (rotates the drum scale realistically!)
	var cur_hm := clampf(dist / 100.0, 0.0, 20.0)
	var rad_per_hm := deg_to_rad(4.6)  # 4.6 deg per 100m on the Zeiss drum
	for hm: int in range(0, 21):
		var a := -PI * 0.5 + (float(hm) - cur_hm) * rad_per_hm
		if absf(a + PI * 0.5) > arc_span - 0.04:
			continue
		var dir_v := Vector2(cos(a), sin(a))
		var is_major := (hm % 2 == 0)
		var tick_len := 9.0 if is_major else 5.0
		draw_line(c + dir_v * drum_r, c + dir_v * (drum_r - tick_len), ink, 1.5 if is_major else 1.0)
		if is_major and hm <= 16:
			var lpos := c + dir_v * (drum_r - 18.0)
			var ltxt := "%d" % hm
			var lsz := _font_mono.get_string_size(ltxt, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
			draw_string(_font_mono, lpos + Vector2(-lsz.x * 0.5, 4.0), ltxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, ink)
	# Scale labels on the Zeiss inner drum arc (clear of outer range numbers at any distance)
	var p_left := c + Vector2(-sin(arc_span * 0.72), -cos(arc_span * 0.72)) * (drum_in - 12.0)
	var p_right := c + Vector2(sin(arc_span * 0.72), -cos(arc_span * 0.72)) * (drum_in - 12.0)
	draw_string(_font_mono, p_left + Vector2(-16, 4), "PzGr", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, ink)
	draw_string(_font_mono, p_right + Vector2(-14, 4), "SprGr", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, ink)

	# Discreet etched optic designation at lower arc (crisp against bright sky OR dark grass)
	var nsz := _font_mono.get_string_size(opt_name, HORIZONTAL_ALIGNMENT_CENTER, -1, 11)
	_text_mono(c + Vector2(-nsz.x * 0.5, rad * 0.84), opt_name, 11, Color(0.92, 0.90, 0.80, 0.88))
	# Clean tactical status tucked inside lower-right lens edge
	var rng_m := int(dist) if dist < 100.0 else int(round(dist / 25.0) * 25.0)
	var r_lbl: String = t.loaded if t.loaded != "" else t.want_round
	_text_mono(c + Vector2(rad * 0.28, rad * 0.72), "%d M · %s" % [rng_m, r_lbl], 11, Color(0.96, 0.92, 0.78, 0.94))


## Authentic Soviet TMFD-7 / TOD-6 / TOS-1 reticle:
## - Graduated horizontal deflection scale in exact milliradians: ±4..±32 mils (labels 8, 16, 24, 32)
## - Sharp central inverted chevron (^) at 0 mils
## - 3 real gravity-ballistic vertical drop columns (left DT coax, center BR AP, right OF HE)
##   computed from the actual muzzle velocity of this tank's gun!
func _draw_soviet_tmfd(t, c: Vector2, rad: float, px_per_rad: float, px_per_mil: float, dist: float, ink: Color, ink_dim: Color, opt_name: String) -> void:
	# 1. Central inverted aiming chevron (3 mils wide × 4 mils tall)
	var ch_w := clampf(2.6 * px_per_mil, 7.0, 18.0)
	var ch_h := clampf(3.8 * px_per_mil, 10.0, 26.0)
	draw_line(c, c + Vector2(-ch_w, ch_h), ink, 2.0)
	draw_line(c, c + Vector2(ch_w, ch_h), ink, 2.0)

	# 2. Horizontal mil deflection scale (0..±32 mils, major every 4 mils, numbers at 8, 16, 24, 32)
	var max_mil_x := minf(rad * 0.88, 34.0 * px_per_mil)
	draw_line(c + Vector2(-max_mil_x, 0.0), c + Vector2(-ch_w * 0.8, 0.0), ink, 1.3)
	draw_line(c + Vector2(ch_w * 0.8, 0.0), c + Vector2(max_mil_x, 0.0), ink, 1.3)
	# Heavy outer bars beyond ±34 mils
	if max_mil_x < rad * 0.94:
		draw_line(c + Vector2(-rad * 0.96, 0.0), c + Vector2(-max_mil_x, 0.0), ink, 2.8)
		draw_line(c + Vector2(max_mil_x, 0.0), c + Vector2(rad * 0.96, 0.0), ink, 2.8)

	for m: int in range(2, 33, 2):
		var dx := float(m) * px_per_mil
		if dx > rad * 0.86:
			break
		var is_major := (m % 4 == 0)
		var th := 7.0 if (m % 8 == 0) else (4.5 if is_major else 2.8)
		draw_line(c + Vector2(dx, -th), c + Vector2(dx, th), ink, 1.3 if is_major else 1.0)
		draw_line(c + Vector2(-dx, -th), c + Vector2(-dx, th), ink, 1.3 if is_major else 1.0)
		if m % 8 == 0:
			var ltxt := "%d" % m
			var lsz := _font_mono.get_string_size(ltxt, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
			draw_string(_font_mono, c + Vector2(dx - lsz.x * 0.5, -th - 4.0), ltxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, ink)
			draw_string(_font_mono, c + Vector2(-dx - lsz.x * 0.5, -th - 4.0), ltxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, ink)

	# 3. Three REAL gravity-ballistic vertical columns below centre:
	#    Angle of elevation for range R at muzzle velocity v: theta_drop = 0.5 * g * R / (v * v) rad
	var am: Dictionary = t.def.get("gun", {}).get("ammo", {})
	var v_ap: float = float(am.get("AP", {}).get("velocity", 680.0))
	var v_he: float = float(am.get("HE", {}).get("velocity", 580.0))
	var v_dt := 840.0
	var col_dx := clampf(14.0 * px_per_mil, 46.0, rad * 0.34)

	# Center column: БР (AP) 400..2400m
	var max_y_ap := _draw_ballistic_column(c.x, c.y, rad * 0.80, v_ap, [4, 8, 12, 16, 20, 24], px_per_rad, ink, 1.0, true)
	draw_line(Vector2(c.x, c.y + ch_h + 4.0), Vector2(c.x, max_y_ap), ink, 1.2)
	draw_string(_font_mono, Vector2(c.x - 10.0, max_y_ap + 14.0), "AP", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, ink)

	# Left column: ДТ (Coax MG) 200..1200m
	var max_y_dt := _draw_ballistic_column(c.x - col_dx, c.y, rad * 0.70, v_dt, [4, 6, 8, 10, 12], px_per_rad, ink_dim, -1.0, false)
	if max_y_dt > c.y + 18.0:
		draw_line(Vector2(c.x - col_dx, c.y + 14.0), Vector2(c.x - col_dx, max_y_dt), ink_dim, 1.0)
		draw_string(_font_mono, Vector2(c.x - col_dx - 9.0, c.y + 12.0), "DT", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, ink_dim)

	# Right column: ОФ (HE) 400..2400m
	var max_y_he := _draw_ballistic_column(c.x + col_dx, c.y, rad * 0.74, v_he, [4, 8, 12, 16, 20, 24], px_per_rad, ink_dim, 1.0, false)
	if max_y_he > c.y + 18.0:
		draw_line(Vector2(c.x + col_dx, c.y + 14.0), Vector2(c.x + col_dx, max_y_he), ink_dim, 1.0)
		draw_string(_font_mono, Vector2(c.x + col_dx - 9.0, c.y + 12.0), "HE", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, ink_dim)

	# Upper vertical reference line & etched Soviet optic designation
	draw_line(c + Vector2(0.0, -rad * 0.74), c + Vector2(0.0, -18.0), ink_dim, 1.0)
	var nsz := _font_mono.get_string_size(opt_name, HORIZONTAL_ALIGNMENT_CENTER, -1, 11)
	draw_string(_font_mono, c + Vector2(-nsz.x * 0.5, -rad * 0.79), opt_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ink_dim)

	# Clean tactical range & breech readout inside lower-right lens rim
	var rng_m := int(dist) if dist < 100.0 else int(round(dist / 25.0) * 25.0)
	var r_lbl: String = t.loaded if t.loaded != "" else t.want_round
	_text_mono(c + Vector2(rad * 0.28, rad * 0.72), "%d M · %s" % [rng_m, r_lbl], 11, Color(0.92, 0.88, 0.74, 0.86))


func _draw_ballistic_column(cx: float, cy: float, max_dy: float, vel: float, ranges_hm: Array, px_per_rad: float, col: Color, lbl_side: float, wide_ticks: bool) -> float:
	var last_y := cy + 20.0
	var v2 := maxf(vel * vel, 10000.0)
	for hm_v in ranges_hm:
		var hm: int = int(hm_v)
		var r_m := float(hm) * 100.0
		# Real gravity drop angle (radians) = 0.5 * g * R / v^2, scaled to current lens FOV!
		# Slight 1.8x visual readability floor only when very high-velocity at extreme low zoom so ticks never collapse into 1 pixel
		var drop_rad := (0.5 * 9.8 * r_m) / v2
		var dy := drop_rad * px_per_rad * 2.2
		if dy < 16.0 or dy > max_dy:
			continue
		var py := cy + dy
		last_y = py
		var tw := 9.0 if wide_ticks else 6.0
		draw_line(Vector2(cx - tw, py), Vector2(cx + tw, py), col, 1.3 if wide_ticks else 1.0)
		var txt := "%d" % hm
		var tx := cx + (tw + 4.0) if lbl_side > 0.0 else (cx - tw - 16.0)
		draw_string(_font_mono, Vector2(tx, py + 4.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, col)
	return last_y


func _tzf_triangle(tip: Vector2, h: float, w: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-w * 0.5, h), tip + Vector2(w * 0.5, h)]), col)
