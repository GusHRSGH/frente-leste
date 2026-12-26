class_name TacticalIcons
extends RefCounted
## Clean military-tactical SVG icon library for Ostfront HUD, Command Bar, Status Tags,
## Radial Order Wheel and Tactical Cursors.
## Rendered natively via Godot 4.3's ThorVG SVG rasterizer at crisp 64x64 and cached in memory.
## All icons are authored in white (#FFFFFF) on a 48x48 viewBox so any tint & soft drop shadow
## can be applied at draw time without extra texture variants.

const RENDER_SIZE := 64
const CURSOR_SIZE := 40

## Category accent colours used for subtle hover/active feedback and status alerts.
const ACCENT := {
	"attack": Color(0.92, 0.36, 0.30),
	"fight": Color(0.92, 0.36, 0.30),
	"aim": Color(0.94, 0.34, 0.28),
	"grenade": Color(0.92, 0.38, 0.28),
	"sprint": Color(0.93, 0.65, 0.26),
	"move": Color(0.93, 0.65, 0.26),
	"tactical": Color(0.76, 0.80, 0.78),
	"defend": Color(0.46, 0.74, 0.96),
	"cover": Color(0.44, 0.80, 0.54),
	"auto_cover": Color(0.44, 0.80, 0.54),
	"occupy": Color(0.44, 0.80, 0.54),
	"flag_up": Color(0.48, 0.82, 0.56),
	"flag": Color(0.48, 0.82, 0.56),
	"retreat": Color(0.78, 0.64, 0.92),
	"hold": Color(0.88, 0.66, 0.32),
	"dig_now": Color(0.84, 0.68, 0.44),
	"dig": Color(0.84, 0.68, 0.44),
	"stand": Color(0.90, 0.88, 0.82),
	"crouch": Color(0.90, 0.88, 0.82),
	"prone": Color(0.90, 0.88, 0.82),
	"auto_posture": Color(0.74, 0.84, 0.92),
	"follow": Color(0.62, 0.82, 0.96),
	"kit": Color(0.88, 0.76, 0.54),
	"drive": Color(0.92, 0.66, 0.28),
	"wounded": Color(0.94, 0.34, 0.28),
	"panic": Color(0.95, 0.32, 0.26),
	"ammo": Color(0.94, 0.34, 0.28),
	"reload": Color(0.95, 0.72, 0.30),
	"pinned": Color(0.95, 0.68, 0.26),
	"no": Color(0.70, 0.72, 0.74),
}

## Vector shapes on a 48x48 viewBox (white fill/stroke so draw_texture_rect modulates cleanly).
const GLYPHS := {
	# --- COMBAT & MOVEMENT ORDERS ---
	"attack": "<path fill='#fff' d='M9 39L26 22l-3.8-3.8L39 9l-9.2 16.8L26 22 9 39z'/><path fill='#fff' d='M9 36.2L24.5 20.7l2.8 2.8L11.8 39H9v-2.8z'/><path fill='#fff' opacity='0.88' d='M9 9h4.6l11 11-3.6 3.6L9 11.6V9zm30 30h-5.6l-10-10 3.6-3.6L39 37.4V39z'/>",
	"fight": "<path fill='#fff' d='M9 39L26 22l-3.8-3.8L39 9l-9.2 16.8L26 22 9 39z'/><path fill='#fff' d='M9 36.2L24.5 20.7l2.8 2.8L11.8 39H9v-2.8z'/><path fill='#fff' opacity='0.88' d='M9 9h4.6l11 11-3.6 3.6L9 11.6V9zm30 30h-5.6l-10-10 3.6-3.6L39 37.4V39z'/>",
	"aim": "<circle cx='24' cy='24' r='12.5' fill='none' stroke='#fff' stroke-width='3.2'/><circle cx='24' cy='24' r='2.6' fill='#fff'/><path stroke='#fff' stroke-width='3.2' stroke-linecap='round' d='M24 5v8M24 35v8M5 24h8M35 24h8'/>",
	"sprint": "<path fill='#fff' d='M10 12h6.5l11 12-11 12H10l10.5-12L10 12zm14.5 0H31l11 12-11 12h-6.5L35 24 24.5 12z'/>",
	"move": "<path fill='#fff' d='M15 11h7.5L35 24 22.5 37H15l12-13-12-13z'/>",
	"tactical": "<path fill='#fff' d='M16 11h6.5L33 22 22.5 33H16l10-11-10-11z'/><rect x='11' y='37' width='6' height='3.2' rx='1.4' fill='#fff' opacity='0.8'/><rect x='21' y='37' width='6' height='3.2' rx='1.4' fill='#fff' opacity='0.8'/><rect x='31' y='37' width='6' height='3.2' rx='1.4' fill='#fff' opacity='0.8'/>",
	"defend": "<path fill='#fff' d='M24 6l15 5.2v11.3c0 9.6-6.2 15.8-15 19.5-8.8-3.7-15-9.9-15-19.5V11.2L24 6zm0 4.6l-10.5 3.6v8.3c0 7 4.4 11.7 10.5 14.6 6.1-2.9 10.5-7.6 10.5-14.6v-8.3L24 10.6z'/><path fill='#fff' opacity='0.45' d='M24 12.6v22c4.9-2.5 8.2-6.3 8.2-12v-6.8L24 12.6z'/>",
	"cover": "<path fill='#fff' d='M24 6l15 5.2v11.3c0 9.6-6.2 15.8-15 19.5-8.8-3.7-15-9.9-15-19.5V11.2L24 6zm0 4.6l-10.5 3.6v8.3c0 7 4.4 11.7 10.5 14.6 6.1-2.9 10.5-7.6 10.5-14.6v-8.3L24 10.6z'/><path fill='none' stroke='#fff' stroke-width='3.4' stroke-linecap='round' stroke-linejoin='round' d='M17.5 24l4.5 4.5 8.8-9.5'/>",
	"auto_cover": "<path fill='#fff' d='M24 6l15 5.2v11.3c0 9.6-6.2 15.8-15 19.5-8.8-3.7-15-9.9-15-19.5V11.2L24 6zm0 4.6l-10.5 3.6v8.3c0 7 4.4 11.7 10.5 14.6 6.1-2.9 10.5-7.6 10.5-14.6v-8.3L24 10.6z'/><path fill='none' stroke='#fff' stroke-width='3.4' stroke-linecap='round' stroke-linejoin='round' d='M17.5 24l4.5 4.5 8.8-9.5'/>",
	"retreat": "<path fill='none' stroke='#fff' stroke-width='4.2' stroke-linecap='round' stroke-linejoin='round' d='M35 37V24c0-5.2-4-9-9.5-9H13'/><path fill='#fff' d='M19 7.5L8.5 15 19 22.5z'/>",
	# Authentic WWII Stielhandgranate (stick grenade) silhouette
	"grenade": "<path fill='#fff' d='M29.5 7.5l11 11c1 1 1 2.6 0 3.6l-6.8 6.8c-1 1-2.6 1-3.6 0l-11-11c-1-1-1-2.6 0-3.6l6.8-6.8c1-1 2.6-1 3.6 0z'/><path fill='#fff' d='M21.8 23.2l3 3-13.2 13.8c-1.1 1.1-2.8 1.1-3.8 0-.9-1-.9-2.7.2-3.8l13.8-13z'/><circle cx='35.5' cy='12.5' r='1.7' fill='#111' opacity='0.45'/>",
	# Anchor / hold-position octagon with crisp bar (replaces plain square)
	"hold": "<path fill='#fff' d='M17 8h14l9 9v14l-9 9H17l-9-9V17l9-9zm1.8 4.2L12.2 18.8v10.4l6.6 6.6h10.4l6.6-6.6V18.8l-6.6-6.6H18.8z'/><rect x='18.5' y='18.5' width='11' height='11' rx='1.5' fill='#fff'/>",
	# Entrenching spade (Klappspaten)
	"dig_now": "<path fill='none' stroke='#fff' stroke-width='3.8' stroke-linecap='round' d='M37 11L21 27'/><path fill='none' stroke='#fff' stroke-width='3.6' stroke-linecap='round' d='M33 7l8 8'/><path fill='#fff' d='M19 21l8 8-8.5 9.5c-2.6 2.6-7.6 1.8-9.2-0.1-1.7-1.9-2.4-6.8 0.2-9.4L19 21z'/>",
	"dig": "<path fill='none' stroke='#fff' stroke-width='3.8' stroke-linecap='round' d='M37 11L21 27'/><path fill='none' stroke='#fff' stroke-width='3.6' stroke-linecap='round' d='M33 7l8 8'/><path fill='#fff' d='M19 21l8 8-8.5 9.5c-2.6 2.6-7.6 1.8-9.2-0.1-1.7-1.9-2.4-6.8 0.2-9.4L19 21z'/>",
	# Waving campaign flag on pole
	"flag_up": "<path fill='none' stroke='#fff' stroke-width='3.4' stroke-linecap='round' d='M13 41V8'/><path fill='#fff' d='M15 9.5c6-3 11 2.8 22-0.5v15.5c-11 3.3-16-2.5-22 0.5V9.5z'/><rect x='8.5' y='39' width='9' height='3' rx='1.2' fill='#fff'/>",
	"flag": "<path fill='none' stroke='#fff' stroke-width='3.4' stroke-linecap='round' d='M13 41V8'/><path fill='#fff' d='M15 9.5c6-3 11 2.8 22-0.5v15.5c-11 3.3-16-2.5-22 0.5V9.5z'/><rect x='8.5' y='39' width='9' height='3' rx='1.2' fill='#fff'/>",
	# House silhouette for occupy
	"occupy": "<path fill='#fff' d='M24 7L6 22h5v17h9.5V28h7v11H37V22h5L24 7z'/>",
	# Tactical field pack (Tornister) with flap & straps
	"kit": "<path fill='none' stroke='#fff' stroke-width='3.2' stroke-linecap='round' d='M18 12V9.5c0-1.6 1.3-2.5 3-2.5h6c1.7 0 3 .9 3 2.5V12'/><path fill='#fff' d='M12 13h24c2.2 0 4 1.8 4 4v5.5L24 27 8 22.5V17c0-2.2 1.8-4 4-4z'/><path fill='#fff' opacity='0.86' d='M9 25.2L24 29.5l15-4.3V36c0 2.5-2 4.5-4.5 4.5h-21C11 40.5 9 38.5 9 36V25.2z'/><rect x='15.5' y='24.5' width='3.2' height='7' rx='1' fill='#111' opacity='0.45'/><rect x='29.3' y='24.5' width='3.2' height='7' rx='1' fill='#111' opacity='0.45'/>",
	# Tactical camera / observation eye
	"follow": "<path fill='none' stroke='#fff' stroke-width='3.4' stroke-linejoin='round' d='M5 24c4.5-8.5 11.5-12.5 19-12.5S38.5 15.5 43 24c-4.5 8.5-11.5 12.5-19 12.5S9.5 32.5 5 24z'/><circle cx='24' cy='24' r='6.2' fill='#fff'/><circle cx='24' cy='24' r='2.4' fill='#111' opacity='0.5'/>",
	# Steering wheel for tank direct drive
	"drive": "<circle cx='24' cy='24' r='15.5' fill='none' stroke='#fff' stroke-width='4'/><circle cx='24' cy='24' r='4.2' fill='#fff'/><path stroke='#fff' stroke-width='3.6' stroke-linecap='round' d='M10 22h28M24 24v15'/>",

	# --- POSTURES (smooth anatomical silhouettes) ---
	"stand": "<circle cx='24' cy='9.2' r='4.3' fill='#fff'/><path fill='#fff' d='M17.5 15.5c0-1.4 1.2-2.3 2.8-2.3h7.4c1.6 0 2.8.9 2.8 2.3l1.2 10.2c.2 1.2-.6 2.1-1.8 2.1h-1.4l-.8 13.5c-.1 1.1-.9 1.7-2 1.7s-1.8-.6-1.9-1.7L24 31l-.8 10.3c-.1 1.1-.8 1.7-1.9 1.7s-1.9-.6-2-1.7l-.8-13.5h-1.4c-1.2 0-2-.9-1.8-2.1l1.2-10.2z'/>",
	"crouch": "<circle cx='23.5' cy='11.5' r='4.2' fill='#fff'/><path fill='#fff' d='M18 18c.5-1.5 2-2.2 3.8-2.2h4.2c1.8 0 3 .9 3.6 2.5l1.4 3.7 7.5-.4c1 0 1.7.7 1.7 1.6s-.7 1.6-1.7 1.6l-9.2.6-2.4-2.8-1 4.2 6.8 1.4c1.3.3 2.1 1.3 2.1 2.7v9.2c0 1.2-.9 2-2.1 2s-2.1-.8-2.1-2v-7.2l-6.4-1.2-3.4 8c-.5 1.1-1.5 1.7-2.6 1.5l-6.5-.9c-1.1-.2-1.8-1-1.7-2.1.1-1 .9-1.7 2-1.6l4.6.6 2.6-7.6-1.8-5.5c-.3-1.2-.2-2.4.4-3.3z'/>",
	"prone": "<circle cx='32' cy='21.5' r='4' fill='#fff'/><path fill='#fff' d='M28.5 26.8c2.2.2 4.3 1.4 5.5 3.2h6.8c1 0 1.7.7 1.7 1.5S41.8 33 40.8 33H29l-18.8.4c-1.4 0-2.5-1-2.5-2.3 0-1.1.8-2 1.9-2.2l14.6-2.2c1.4-.2 2.9-.1 4.3.1z'/><path stroke='#fff' stroke-width='2.4' stroke-linecap='round' d='M33 27.6l10.5-.8'/>",
	"auto_posture": "<path fill='none' stroke='#fff' stroke-width='3.6' stroke-linecap='round' d='M36 16.5A13.5 13.5 0 1 0 37.5 26'/><path fill='#fff' d='M38.5 9.5l1.5 10.5-10.2-2.2z'/>",

	# --- STATUS & HEAD-TAG ALERTS ---
	"wounded": "<rect x='19.5' y='7.5' width='9' height='33' rx='2.4' fill='#fff'/><rect x='7.5' y='19.5' width='33' height='9' rx='2.4' fill='#fff'/>",
	"panic": "<rect x='21' y='7' width='6' height='21.5' rx='3' fill='#fff'/><circle cx='24' cy='36.5' r='3.8' fill='#fff'/>",
	"ammo": "<path fill='#fff' d='M24 7c2.4 3.4 4.2 7.5 4.2 11.2V37c0 1.4-1.1 2.5-2.5 2.5h-3.4c-1.4 0-2.5-1.1-2.5-2.5V18.2C19.8 14.5 21.6 10.4 24 7z'/><path stroke='#111' stroke-width='5.2' stroke-linecap='round' d='M10 38L38 10'/><path stroke='#fff' stroke-width='3.2' stroke-linecap='round' d='M10 38L38 10'/>",
	"reload": "<path fill='none' stroke='#fff' stroke-width='3.8' stroke-linecap='round' d='M35 16A13 13 0 0 0 12.2 19M13 32a13 13 0 0 0 22.8-3'/><path fill='#fff' d='M37.5 9.5l1 9.5-9.2-1.8zM10.5 38.5l-1-9.5 9.2 1.8z'/>",
	"pinned": "<path fill='none' stroke='#fff' stroke-width='3.8' stroke-linecap='round' stroke-linejoin='round' d='M11 11l13 10.5L37 11M11 22.5L24 33l13-10.5'/><rect x='10' y='37' width='28' height='3.6' rx='1.6' fill='#fff'/>",
	"no": "<circle cx='24' cy='24' r='14' fill='none' stroke='#fff' stroke-width='3.8'/><path stroke='#fff' stroke-width='3.8' stroke-linecap='round' d='M14 14l20 20'/>",
}

static var _tex_cache: Dictionary = {}
static var _cursor_cache: Dictionary = {}


static func accent_for(id: String, fallback := Color(0.92, 0.90, 0.86)) -> Color:
	return ACCENT.get(id, fallback)


static func tex(id: String) -> ImageTexture:
	if _tex_cache.has(id):
		return _tex_cache[id]
	var body: String = GLYPHS.get(id, "")
	if body == "":
		return null
	var svg := "<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d' viewBox='0 0 48 48'>%s</svg>" % [RENDER_SIZE, RENDER_SIZE, body]
	var img := Image.new()
	if img.load_svg_from_string(svg) != OK:
		return null
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_tex_cache[id] = t
	return t


## Draws a crisp SVG icon centered at `center` with radius `r` (total box 2r x 2r) and soft drop shadow.
static func draw(on: CanvasItem, id: String, center: Vector2, r: float, col: Color, shadow := true) -> bool:
	var t := tex(id)
	if t == null:
		return false
	var side := r * 2.15
	var rect := Rect2(center - Vector2(side, side) * 0.5, Vector2(side, side))
	if shadow and col.a > 0.08:
		var sh_rect := Rect2(rect.position + Vector2(0.0, maxf(1.0, r * 0.12)), rect.size)
		on.draw_texture_rect(t, sh_rect, false, Color(0.02, 0.025, 0.03, 0.58 * col.a))
	on.draw_texture_rect(t, rect, false, col)
	return true


## Crisp 40x40 tactical mouse cursor rendered from the same clean SVG language.
static func pointer(kind: String, col: Color) -> ImageTexture:
	var key := "%s_%s" % [kind, col.to_html(false)]
	if _cursor_cache.has(key):
		return _cursor_cache[key]
	var shapes := {
		"move": "<path d='M24 6v24M14 21l10 11 10-11'/><path d='M14 39h20'/>",
		"cover": "<path d='M24 6l14 4.8v10.5c0 9-5.8 14.8-14 18.2-8.2-3.4-14-9.2-14-18.2V10.8z'/><path d='M17.5 23.5l4.8 4.8 8.7-9.3'/>",
		"aim": "<circle cx='24' cy='24' r='12'/><path d='M24 5v8M24 35v8M5 24h8M35 24h8'/>",
		"attack": "<path d='M10 38L33 15M37 11l-11 2.5 8.5 8.5zM37 37L26 26M11 11l11 11'/>",
		"sprint": "<path d='M10 12l12 12-12 12M24 12l12 12-12 12'/>",
		"tactical": "<path d='M16 11l13 12-13 12'/><path d='M11 40h5M21.5 40h5M32 40h5'/>",
		"defend": "<path d='M24 6l14 4.8v10.5c0 9-5.8 14.8-14 18.2-8.2-3.4-14-9.2-14-18.2V10.8z'/>",
		"retreat": "<path d='M36 37V23.5c0-5.2-4-9-9.5-9H12M19 8l-8 6.5L19 21'/>",
		"grenade": "<path d='M29 9l10 10-7 7-10-10zM23 23L11 35'/>",
		"dig": "<path d='M36 11L21 26M16 21l10 10-8.5 8.5c-4 1.5-8.5-2.5-7-6.8z'/>",
		"occupy": "<path d='M7 22L24 8l17 14M12 20v18h24V20M20 38v-10h8v10'/>",
		"flag": "<path d='M13 41V7M13 9c7-3.5 13 3.5 23 0v15c-10 3.5-16-3.5-23 0'/>",
		"no": "<circle cx='24' cy='24' r='13'/><path d='M15 15l18 18'/>",
	}
	var body: String = shapes.get(kind, shapes["move"])
	var svg := "<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d' viewBox='0 0 48 48' fill='none' stroke-linecap='round' stroke-linejoin='round'>" \
		+ "<g stroke='#090b0d' stroke-width='8.2' opacity='0.88'>%s</g><g stroke='#%s' stroke-width='3.6'>%s</g></svg>"
	svg = svg % [CURSOR_SIZE, CURSOR_SIZE, body, col.to_html(false), body]
	var img := Image.new()
	if img.load_svg_from_string(svg) != OK:
		return null
	var t := ImageTexture.create_from_image(img)
	_cursor_cache[key] = t
	return t
