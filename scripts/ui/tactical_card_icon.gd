class_name TacticalCardIcon
extends Control
## Crisp procedural military stencil/silhouette icons for the Diorama HUD build cards
## (STRUCT, INFANTRY, ARMOR, SUPPORT). Zero empty dark boxes, razor-sharp at any DPI.

var icon_id: String = "hq"
var tint: Color = Color(0.86, 0.85, 0.80, 0.92)
var accent: Color = Color(0.88, 0.57, 0.22, 0.95)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _draw() -> void:
	var c := size * 0.5
	var s := minf(size.x, size.y) * 0.42
	if s < 4.0:
		return
	var bg_dim := Color(tint.r, tint.g, tint.b, 0.16)
	var line := tint
	var w := 1.8

	match icon_id:
		"hq":
			# Command bunker + radio mast + flag pennant
			draw_rect(Rect2(c.x - s * 0.85, c.y - s * 0.15, s * 1.7, s * 0.85), bg_dim, true)
			draw_rect(Rect2(c.x - s * 0.85, c.y - s * 0.15, s * 1.7, s * 0.85), line, false, w)
			draw_line(Vector2(c.x, c.y - s * 0.15), Vector2(c.x, c.y - s * 1.05), line, w)
			draw_colored_polygon(PackedVector2Array([
				Vector2(c.x, c.y - s * 1.05),
				Vector2(c.x + s * 0.65, c.y - s * 0.82),
				Vector2(c.x, c.y - s * 0.58),
			]), accent)
		"outpost":
			# Watchtower / observation pillbox
			draw_colored_polygon(PackedVector2Array([
				Vector2(c.x - s * 0.75, c.y + s * 0.65),
				Vector2(c.x - s * 0.52, c.y - s * 0.35),
				Vector2(c.x + s * 0.52, c.y - s * 0.35),
				Vector2(c.x + s * 0.75, c.y + s * 0.65),
			]), bg_dim)
			draw_polyline(PackedVector2Array([
				Vector2(c.x - s * 0.75, c.y + s * 0.65),
				Vector2(c.x - s * 0.52, c.y - s * 0.35),
				Vector2(c.x + s * 0.52, c.y - s * 0.35),
				Vector2(c.x + s * 0.75, c.y + s * 0.65),
				Vector2(c.x - s * 0.75, c.y + s * 0.65),
			]), line, w)
			draw_line(Vector2(c.x - s * 0.32, c.y - s * 0.05), Vector2(c.x + s * 0.32, c.y - s * 0.05), accent, 2.2)
		"barracks":
			# Pitched barracks roof + doorway
			var roof := PackedVector2Array([
				Vector2(c.x - s * 0.95, c.y - s * 0.10),
				Vector2(c.x, c.y - s * 0.85),
				Vector2(c.x + s * 0.95, c.y - s * 0.10),
			])
			draw_colored_polygon(roof, bg_dim)
			draw_polyline(roof, line, w)
			draw_rect(Rect2(c.x - s * 0.75, c.y - s * 0.10, s * 1.5, s * 0.80), line, false, w)
			draw_rect(Rect2(c.x - s * 0.18, c.y + s * 0.22, s * 0.36, s * 0.48), accent, true)
		"factory":
			# Sawtooth industrial roof + smokestack
			var poly := PackedVector2Array([
				Vector2(c.x - s * 0.90, c.y + s * 0.68),
				Vector2(c.x - s * 0.90, c.y - s * 0.20),
				Vector2(c.x - s * 0.30, c.y - s * 0.55),
				Vector2(c.x - s * 0.30, c.y - s * 0.20),
				Vector2(c.x + s * 0.35, c.y - s * 0.55),
				Vector2(c.x + s * 0.35, c.y + s * 0.68),
			])
			draw_colored_polygon(poly, bg_dim)
			draw_polyline(poly, line, w)
			draw_rect(Rect2(c.x + s * 0.48, c.y - s * 0.92, s * 0.28, s * 1.60), line, false, w)
		"research":
			# Tactical gear / engineering compass
			draw_arc(c, s * 0.58, 0.0, TAU, 24, line, w)
			draw_circle(c, s * 0.22, accent)
			for k in range(8):
				var a := float(k) * TAU / 8.0
				draw_line(c + Vector2(cos(a), sin(a)) * (s * 0.58), c + Vector2(cos(a), sin(a)) * (s * 0.86), line, 2.0)
		"medic", "medic_unit":
			# Field medic cross
			var cw := s * 0.34
			var cl := s * 0.82
			draw_rect(Rect2(c.x - cw * 0.5, c.y - cl, cw, cl * 2.0), Color(0.84, 0.32, 0.28, 0.92), true)
			draw_rect(Rect2(c.x - cl, c.y - cw * 0.5, cl * 2.0, cw), Color(0.84, 0.32, 0.28, 0.92), true)
		"nest":
			# Sandbag arc + MG barrel
			draw_arc(c + Vector2(0, s * 0.25), s * 0.72, PI * 1.12, PI * 1.88, 16, line, 2.4)
			draw_line(c + Vector2(0, s * 0.15), c + Vector2(0, -s * 0.85), accent, 2.4)
			draw_line(c + Vector2(-s * 0.25, s * 0.45), c + Vector2(0, -s * 0.10), line, 1.6)
			draw_line(c + Vector2(s * 0.25, s * 0.45), c + Vector2(0, -s * 0.10), line, 1.6)
		"rifle":
			# NATO Infantry box with crossed rifles X
			var r := Rect2(c.x - s * 0.88, c.y - s * 0.56, s * 1.76, s * 1.12)
			draw_rect(r, bg_dim, true)
			draw_rect(r, line, false, w)
			draw_line(r.position, r.end, line, w)
			draw_line(Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), line, w)
		"smg":
			# Assault chevron + SMG silhouette
			var r := Rect2(c.x - s * 0.88, c.y - s * 0.56, s * 1.76, s * 1.12)
			draw_rect(r, bg_dim, true)
			draw_rect(r, line, false, w)
			draw_polyline(PackedVector2Array([
				Vector2(c.x - s * 0.48, c.y + s * 0.22),
				Vector2(c.x, c.y - s * 0.32),
				Vector2(c.x + s * 0.48, c.y + s * 0.22),
			]), accent, 2.4)
		"at":
			# Anti-tank triangle piercing arrow
			var r := Rect2(c.x - s * 0.88, c.y - s * 0.56, s * 1.76, s * 1.12)
			draw_rect(r, bg_dim, true)
			draw_rect(r, line, false, w)
			draw_polyline(PackedVector2Array([
				Vector2(r.position.x, r.end.y),
				Vector2(c.x, r.position.y),
				r.end,
			]), accent, 2.2)
		"mortar", "mortar_barrage":
			# Mortar arc + shell
			draw_arc(c + Vector2(0, s * 0.45), s * 0.72, PI * 1.15, PI * 1.85, 16, accent, 2.0)
			draw_line(c + Vector2(-s * 0.35, s * 0.55), c + Vector2(s * 0.45, -s * 0.55), line, 2.6)
			draw_circle(c + Vector2(s * 0.45, -s * 0.55), 2.8, accent)
		"sniper":
			# Crosshair reticle
			draw_arc(c, s * 0.65, 0.0, TAU, 24, line, w)
			draw_line(Vector2(c.x - s * 0.92, c.y), Vector2(c.x + s * 0.92, c.y), line, 1.4)
			draw_line(Vector2(c.x, c.y - s * 0.92), Vector2(c.x, c.y + s * 0.92), line, 1.4)
			draw_circle(c, 2.6, accent)
		"light_tank", "med_tank", "heavy_tank":
			# NATO Armor oval + cannon barrel (heavier hull for heavy_tank)
			var hh := s * (0.48 if icon_id == "light_tank" else (0.56 if icon_id == "med_tank" else 0.64))
			var hw := s * 0.88
			var r := Rect2(c.x - hw, c.y - hh * 0.65, hw * 2.0, hh * 1.3)
			draw_rect(r, bg_dim, true)
			draw_rect(r, line, false, w)
			draw_circle(c + Vector2(-s * 0.12, 0.0), hh * 0.46, accent if icon_id == "heavy_tank" else line)
			draw_line(c + Vector2(-s * 0.12, 0.0), c + Vector2(s * 0.95, 0.0), accent, 2.6 if icon_id == "heavy_tank" else 2.0)
		"smoke":
			# Billowing smoke puffs
			draw_circle(c + Vector2(-s * 0.35, s * 0.15), s * 0.38, bg_dim)
			draw_circle(c + Vector2(s * 0.25, s * 0.10), s * 0.42, bg_dim)
			draw_circle(c + Vector2(-s * 0.05, -s * 0.22), s * 0.44, bg_dim)
			draw_arc(c + Vector2(-s * 0.35, s * 0.15), s * 0.38, 0.0, TAU, 16, line, 1.5)
			draw_arc(c + Vector2(s * 0.25, s * 0.10), s * 0.42, 0.0, TAU, 16, line, 1.5)
			draw_arc(c + Vector2(-s * 0.05, -s * 0.22), s * 0.44, 0.0, TAU, 16, line, 1.5)
		"artillery":
			# Artillery burst star
			for k in range(8):
				var a := float(k) * TAU / 8.0
				var rad := s * (0.85 if k % 2 == 0 else 0.42)
				draw_line(c, c + Vector2(cos(a), sin(a)) * rad, accent if k % 2 == 0 else line, 2.0)
			draw_circle(c, s * 0.22, accent)
		_:
			draw_rect(Rect2(c.x - s * 0.5, c.y - s * 0.5, s, s), line, false, w)
