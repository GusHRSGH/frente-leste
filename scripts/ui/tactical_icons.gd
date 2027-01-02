class_name TacticalIcons
extends RefCounted
## Clean military-tactical SVG icon library for Ostfront HUD, Command Bar, Status Tags,
## Radial Order Wheel and Tactical Cursors.
## Rendered natively via Godot 4.3's ThorVG SVG rasterizer at crisp 64x64 and cached in memory.
## All icons are authored in white (#FFFFFF) on a 48x48 viewBox so any tint & soft drop shadow
## can be applied at draw time without extra texture variants.

const RENDER_SIZE := 128
const CURSOR_SIZE := 40

## Category accent colours used for subtle hover/active feedback and status alerts.
const ACCENT := {
	"attack": Color(0.92, 0.36, 0.30),
	"fight": Color(0.92, 0.36, 0.30),
	"aim": Color(0.94, 0.34, 0.28),
	"grenade": Color(0.92, 0.38, 0.28),
	"smoke": Color(0.80, 0.84, 0.88),
	"smoke_pop": Color(0.80, 0.84, 0.88),
	"roe": Color(0.93, 0.65, 0.26),
	"roe_free": Color(0.93, 0.65, 0.26),
	"roe_return": Color(0.46, 0.74, 0.96),
	"roe_hold": Color(0.92, 0.34, 0.28),
	"rejoin": Color(0.46, 0.82, 0.56),
	"rescue": Color(0.44, 0.84, 0.54),
	"resupply": Color(0.94, 0.68, 0.28),
	"mine_at": Color(0.94, 0.56, 0.22),
	"mine_ap": Color(0.92, 0.42, 0.26),
	"sandbags": Color(0.84, 0.72, 0.46),
	"supply": Color(0.52, 0.82, 0.52),
	"satchel": Color(0.95, 0.34, 0.24),
	"repair": Color(0.42, 0.84, 0.56),
	"flare": Color(0.98, 0.88, 0.46),
	"board": Color(0.46, 0.82, 0.58),
	"unload": Color(0.94, 0.66, 0.28),
	"tow": Color(0.56, 0.78, 0.96),
	"unhook": Color(0.94, 0.66, 0.28),
	"crew_gun": Color(0.46, 0.82, 0.58),
	"sprint": Color(0.93, 0.65, 0.26),
	"move": Color(0.93, 0.65, 0.26),
	"tactical": Color(0.76, 0.80, 0.78),
	"defend": Color(0.46, 0.74, 0.96),
	"ambush": Color(0.96, 0.72, 0.22),
	"cover": Color(0.44, 0.80, 0.54),
	"auto_cover": Color(0.44, 0.80, 0.54),
	"occupy": Color(0.44, 0.80, 0.54),
	"flag_up": Color(0.48, 0.82, 0.56),
	"flag": Color(0.48, 0.82, 0.56),
	"retreat": Color(0.78, 0.64, 0.92),
	"hold": Color(0.88, 0.66, 0.32),
	"dig_now": Color(0.84, 0.68, 0.44),
	"dig": Color(0.84, 0.68, 0.44),
	"stand": Color(0.90, 0.64, 0.28),
	"crouch": Color(0.90, 0.64, 0.28),
	"prone": Color(0.90, 0.64, 0.28),
	"auto_posture": Color(0.90, 0.64, 0.28),
	"follow": Color(0.64, 0.82, 0.94),
	"kit": Color(0.88, 0.72, 0.44),
	"drive": Color(0.92, 0.66, 0.28),
	"wounded": Color(0.94, 0.34, 0.28),
	"panic": Color(0.95, 0.32, 0.26),
	"ammo": Color(0.94, 0.34, 0.28),
	"reload": Color(0.95, 0.72, 0.30),
	"pinned": Color(0.95, 0.68, 0.26),
	"no": Color(0.70, 0.72, 0.74),
	"role_leader": Color(0.95, 0.72, 0.30),
	"role_mg": Color(0.90, 0.76, 0.42),
	"role_medic": Color(0.92, 0.36, 0.30),
	"role_sniper": Color(0.62, 0.84, 0.94),
	"role_engineer": Color(0.88, 0.68, 0.38),
	"role_at": Color(0.94, 0.56, 0.28),
	"role_mortar": Color(0.86, 0.74, 0.50),
	"role_rifle": Color(0.66, 0.84, 0.66),
	"bandage": Color(0.92, 0.88, 0.80),
	"cover_full": Color(0.46, 0.82, 0.56),
	"cover_half": Color(0.94, 0.70, 0.28),
	"cover_open": Color(0.62, 0.64, 0.66),
	"ping_tank": Color(0.96, 0.40, 0.26),
	"ping_inf": Color(0.94, 0.34, 0.28),
	"ping_gun": Color(0.96, 0.54, 0.24),
	"zoom_eye": Color(0.94, 0.72, 0.34),
	"radial_spot": Color(0.96, 0.42, 0.28),
	"radial_medic": Color(0.92, 0.36, 0.30),
	"radial_cover": Color(0.94, 0.70, 0.28),
	"radial_ammo": Color(0.86, 0.74, 0.44),
	"radial_smoke": Color(0.76, 0.82, 0.88),
	"radial_affirm": Color(0.46, 0.82, 0.56),
	"mission_star": Color(0.96, 0.74, 0.28),
	"merit_medal": Color(0.95, 0.78, 0.36),
	"braced": Color(0.46, 0.82, 0.56),
	"binoc": Color(0.94, 0.72, 0.34),
	"bayonet": Color(0.94, 0.42, 0.30),
	"stamina": Color(0.56, 0.82, 0.94),
	"build_mode": Color(0.88, 0.74, 0.44),
}

## Optional non-square viewBox sizes for wide horizontal silhouettes (default 48x48).
const VIEWBOX := {
	"stand": Vector2i(54, 48),
	"crouch": Vector2i(58, 48),
	"prone": Vector2i(78, 40),
}

## Vector shapes on a 48x48 viewBox (or VIEWBOX[id]) — white fill/stroke so draw_texture_rect modulates cleanly.
const GLYPHS := {
	# --- COMBAT & MOVEMENT ORDERS ---
	"attack": "<path fill='#fff' d='M9 39L26 22l-3.8-3.8L39 9l-9.2 16.8L26 22 9 39z'/><path fill='#fff' d='M9 36.2L24.5 20.7l2.8 2.8L11.8 39H9v-2.8z'/><path fill='#fff' opacity='0.88' d='M9 9h4.6l11 11-3.6 3.6L9 11.6V9zm30 30h-5.6l-10-10 3.6-3.6L39 37.4V39z'/>",
	"fight": "<path fill='#fff' d='M9 39L26 22l-3.8-3.8L39 9l-9.2 16.8L26 22 9 39z'/><path fill='#fff' d='M9 36.2L24.5 20.7l2.8 2.8L11.8 39H9v-2.8z'/><path fill='#fff' opacity='0.88' d='M9 9h4.6l11 11-3.6 3.6L9 11.6V9zm30 30h-5.6l-10-10 3.6-3.6L39 37.4V39z'/>",
	"aim": "<circle cx='24' cy='24' r='12.5' fill='none' stroke='#fff' stroke-width='3.2'/><circle cx='24' cy='24' r='2.6' fill='#fff'/><path stroke='#fff' stroke-width='3.2' stroke-linecap='round' d='M24 5v8M24 35v8M5 24h8M35 24h8'/>",
	"sprint": "<path fill='#fff' d='M10 12h6.5l11 12-11 12H10l10.5-12L10 12zm14.5 0H31l11 12-11 12h-6.5L35 24 24.5 12z'/>",
	"move": "<path fill='#fff' d='M15 11h7.5L35 24 22.5 37H15l12-13-12-13z'/>",
	"tactical": "<path fill='#fff' d='M16 11h6.5L33 22 22.5 33H16l10-11-10-11z'/><rect x='11' y='37' width='6' height='3.2' rx='1.4' fill='#fff' opacity='0.8'/><rect x='21' y='37' width='6' height='3.2' rx='1.4' fill='#fff' opacity='0.8'/><rect x='31' y='37' width='6' height='3.2' rx='1.4' fill='#fff' opacity='0.8'/>",
	"defend": "<path fill='#fff' d='M24 6l15 5.2v11.3c0 9.6-6.2 15.8-15 19.5-8.8-3.7-15-9.9-15-19.5V11.2L24 6zm0 4.6l-10.5 3.6v8.3c0 7 4.4 11.7 10.5 14.6 6.1-2.9 10.5-7.6 10.5-14.6v-8.3L24 10.6z'/><path fill='#fff' opacity='0.45' d='M24 12.6v22c4.9-2.5 8.2-6.3 8.2-12v-6.8L24 12.6z'/>",
	"ambush": "<path fill='#fff' opacity='0.34' d='M24 38L8 12a24 24 0 0 1 32 0L24 38z'/><path fill='none' stroke='#fff' stroke-width='3.2' stroke-linecap='round' stroke-linejoin='round' d='M24 38L8 12a24 24 0 0 1 32 0L24 38z'/><circle cx='24' cy='38' r='3.5' fill='#fff'/>",
	"cover": "<path fill='#fff' d='M24 6l15 5.2v11.3c0 9.6-6.2 15.8-15 19.5-8.8-3.7-15-9.9-15-19.5V11.2L24 6zm0 4.6l-10.5 3.6v8.3c0 7 4.4 11.7 10.5 14.6 6.1-2.9 10.5-7.6 10.5-14.6v-8.3L24 10.6z'/><path fill='none' stroke='#fff' stroke-width='3.4' stroke-linecap='round' stroke-linejoin='round' d='M17.5 24l4.5 4.5 8.8-9.5'/>",
	"auto_cover": "<path fill='#fff' d='M24 6l15 5.2v11.3c0 9.6-6.2 15.8-15 19.5-8.8-3.7-15-9.9-15-19.5V11.2L24 6zm0 4.6l-10.5 3.6v8.3c0 7 4.4 11.7 10.5 14.6 6.1-2.9 10.5-7.6 10.5-14.6v-8.3L24 10.6z'/><path fill='none' stroke='#fff' stroke-width='3.4' stroke-linecap='round' stroke-linejoin='round' d='M17.5 24l4.5 4.5 8.8-9.5'/>",
	"retreat": "<path fill='none' stroke='#fff' stroke-width='4.2' stroke-linecap='round' stroke-linejoin='round' d='M35 37V24c0-5.2-4-9-9.5-9H13'/><path fill='#fff' d='M19 7.5L8.5 15 19 22.5z'/>",
	# Authentic WWII Stielhandgranate (stick grenade) silhouette
	"grenade": "<path fill='#fff' d='M29.5 7.5l11 11c1 1 1 2.6 0 3.6l-6.8 6.8c-1 1-2.6 1-3.6 0l-11-11c-1-1-1-2.6 0-3.6l6.8-6.8c1-1 2.6-1 3.6 0z'/><path fill='#fff' d='M21.8 23.2l3 3-13.2 13.8c-1.1 1.1-2.8 1.1-3.8 0-.9-1-.9-2.7.2-3.8l13.8-13z'/><circle cx='35.5' cy='12.5' r='1.7' fill='#111' opacity='0.45'/>",
	"smoke": "<path fill='#fff' opacity='0.92' d='M13 33a7 7 0 0 1 1-13.9A9 9 0 0 1 31.5 17a7.5 7.5 0 0 1 3.5 14.2V33H13z'/><circle cx='16' cy='38' r='2.5' fill='#fff' opacity='0.65'/><circle cx='24' cy='39' r='2' fill='#fff' opacity='0.5'/>",
	"smoke_pop": "<path fill='#fff' opacity='0.92' d='M13 33a7 7 0 0 1 1-13.9A9 9 0 0 1 31.5 17a7.5 7.5 0 0 1 3.5 14.2V33H13z'/><circle cx='16' cy='38' r='2.5' fill='#fff' opacity='0.65'/><circle cx='24' cy='39' r='2' fill='#fff' opacity='0.5'/>",
	# Rules of Engagement (ROE): Free (open crosshair), Return (shield+crosshair), Hold (crossed-out bullet/muzzle)
	"roe": "<circle cx='24' cy='24' r='13' fill='none' stroke='#fff' stroke-width='3.2'/><circle cx='24' cy='24' r='3' fill='#fff'/><path stroke='#fff' stroke-width='3' stroke-linecap='round' d='M24 6v7M24 35v7M6 24h7M35 24h7'/>",
	"roe_free": "<circle cx='24' cy='24' r='13' fill='none' stroke='#fff' stroke-width='3.2'/><circle cx='24' cy='24' r='3' fill='#fff'/><path stroke='#fff' stroke-width='3' stroke-linecap='round' d='M24 6v7M24 35v7M6 24h7M35 24h7'/>",
	"roe_return": "<path fill='none' stroke='#fff' stroke-width='3.2' d='M24 7l14 4.8v10.2c0 8.5-5.6 14.2-14 17.5-8.4-3.3-14-9-14-17.5V11.8L24 7z'/><path fill='#fff' d='M22 15h4v11h-4zm0 13.5h4v4h-4z'/>",
	"roe_hold": "<circle cx='24' cy='24' r='13.5' fill='none' stroke='#fff' stroke-width='3.4'/><path stroke='#fff' stroke-width='3.8' stroke-linecap='round' d='M14 34L34 14'/>",
	# Rejoin squad: soldier arrow merging back into squad formation
	"rejoin": "<circle cx='14' cy='15' r='4.2' fill='#fff'/><path fill='#fff' d='M8 31c0-4 2.8-6.5 6-6.5s6 2.5 6 6.5v4H8v-4z'/><circle cx='34' cy='15' r='4.2' fill='#fff' opacity='0.78'/><path fill='#fff' opacity='0.78' d='M28 31c0-4 2.8-6.5 6-6.5s6 2.5 6 6.5v4H28v-4z'/><path fill='none' stroke='#fff' stroke-width='3.4' stroke-linecap='round' stroke-linejoin='round' d='M18 39h13m-5-5l5 5-5 5'/>",
	"rescue": "<rect x='19.5' y='7.5' width='9' height='33' rx='2.4' fill='#fff'/><rect x='7.5' y='19.5' width='33' height='9' rx='2.4' fill='#fff'/>",
	"resupply": "<rect x='10' y='14' width='28' height='22' rx='2.5' fill='none' stroke='#fff' stroke-width='3.4'/><path stroke='#fff' stroke-width='3.2' d='M10 21h28M18 14v-3.5h12V14M20 28h8'/>",
	"mine_at": "<ellipse cx='24' cy='28' rx='15' ry='8' fill='#fff'/><rect x='19' y='16' width='10' height='6' rx='1.5' fill='#fff'/><path stroke='#111' stroke-width='2.2' d='M14 28h20'/>",
	"mine_ap": "<circle cx='24' cy='26' r='10' fill='#fff'/><path stroke='#fff' stroke-width='3' stroke-linecap='round' d='M24 10v6M16 13l3 4M32 13l-3 4M24 36v6'/>",
	"sandbags": "<rect x='7' y='28' width='15' height='8' rx='4' fill='#fff'/><rect x='26' y='28' width='15' height='8' rx='4' fill='#fff'/><rect x='14' y='19' width='20' height='8' rx='4' fill='#fff' opacity='0.88'/><rect x='19' y='11' width='10' height='7' rx='3.5' fill='#fff' opacity='0.75'/>",
	"supply": "<rect x='9' y='15' width='30' height='22' rx='2.5' fill='none' stroke='#fff' stroke-width='3.4'/><path stroke='#fff' stroke-width='3' d='M9 22h30M18 15v-4h12v4'/><path stroke='#fff' stroke-width='3' stroke-linecap='round' d='M24 25.5v7M20.5 29h7'/>",
	"satchel": "<rect x='11' y='16' width='26' height='22' rx='3' fill='#fff'/><path fill='none' stroke='#fff' stroke-width='3' stroke-linecap='round' d='M24 16c0-5 5-7 9-5'/><circle cx='35' cy='11' r='3' fill='#fff'/>",
	"repair": "<path fill='#fff' d='M33 10a8 8 0 0 0-9.6 9.8L11 32.2a3.2 3.2 0 1 0 4.5 4.5l12.4-12.4A8 8 0 0 0 38 15l-4.5 4.5-4.5-4.5L33 10z'/>",
	"flare": "<circle cx='24' cy='16' r='6.5' fill='#fff'/><path stroke='#fff' stroke-width='3' stroke-linecap='round' d='M24 5v3M12 16h3M33 16h3M15.5 7.5l2 2M32.5 7.5l-2 2M24 23v16'/>",
	"board": "<rect x='17' y='10' width='22' height='28' rx='3' fill='none' stroke='#fff' stroke-width='3.2'/><path fill='#fff' d='M7 22h14v-5l8 7-8 7v-5H7z'/>",
	"unload": "<rect x='9' y='10' width='20' height='28' rx='3' fill='none' stroke='#fff' stroke-width='3.2'/><path fill='#fff' d='M22 22h12v-5l8 7-8 7v-5H22z'/>",
	"tow": "<circle cx='14' cy='24' r='7.5' fill='none' stroke='#fff' stroke-width='3.4'/><circle cx='34' cy='24' r='7.5' fill='none' stroke='#fff' stroke-width='3.4'/><path stroke='#fff' stroke-width='3.6' stroke-linecap='round' d='M19 24h10'/>",
	"unhook": "<circle cx='13' cy='24' r='7' fill='none' stroke='#fff' stroke-width='3.2'/><circle cx='35' cy='24' r='7' fill='none' stroke='#fff' stroke-width='3.2'/><path stroke='#fff' stroke-width='3.2' stroke-linecap='round' d='M24 14v20'/>",
	"crew_gun": "<circle cx='18' cy='29' r='7.5' fill='none' stroke='#fff' stroke-width='3.4'/><path stroke='#fff' stroke-width='4' stroke-linecap='round' d='M16 25L39 14'/><path stroke='#fff' stroke-width='3.4' stroke-linecap='round' d='M10 34l-4 4'/>",
	# Anchor / hold-position octagon with crisp bar (replaces plain square)
	"hold": "<path fill='#fff' d='M17 8h14l9 9v14l-9 9H17l-9-9V17l9-9zm1.8 4.2L12.2 18.8v10.4l6.6 6.6h10.4l6.6-6.6V18.8l-6.6-6.6H18.8z'/><rect x='18.5' y='18.5' width='11' height='11' rx='1.5' fill='#fff'/>",
	# Entrenching spade (Klappspaten)
	"dig_now": "<path fill='none' stroke='#fff' stroke-width='3.8' stroke-linecap='round' d='M37 11L21 27'/><path fill='none' stroke='#fff' stroke-width='3.6' stroke-linecap='round' d='M33 7l8 8'/><path fill='#fff' d='M19 21l8 8-8.5 9.5c-2.6 2.6-7.6 1.8-9.2-0.1-1.7-1.9-2.4-6.8 0.2-9.4L19 21z'/>",
	"dig": "<path fill='none' stroke='#fff' stroke-width='3.8' stroke-linecap='round' d='M37 11L21 27'/><path fill='none' stroke='#fff' stroke-width='3.6' stroke-linecap='round' d='M33 7l8 8'/><path fill='#fff' d='M19 21l8 8-8.5 9.5c-2.6 2.6-7.6 1.8-9.2-0.1-1.7-1.9-2.4-6.8 0.2-9.4L19 21z'/>",
	# Dynamic WWII waving battle guidon/pennant with shadowed fold & ground mound
	"flag_up": "<path fill='none' stroke='#fff' stroke-width='3.2' stroke-linecap='round' d='M12 41V8.5'/><circle cx='12' cy='7' r='2.1' fill='#fff'/><path fill='#fff' opacity='0.58' d='M30.5 11.8c3.6 1.2 6.8.6 10-.9v13.8c-3.4 1.6-6.8 2.1-10 .8V11.8z'/><path fill='#fff' d='M14 9.5c5.8-2.6 10.6 1.8 18 0v14.8c-7.4 1.8-12.2-2.6-18 0V9.5z'/><path fill='#fff' opacity='0.82' d='M7 41.5c1.5-2.6 3.2-3.6 5-3.6s3.5 1 5 3.6H7z'/>",
	"flag": "<path fill='none' stroke='#fff' stroke-width='3.2' stroke-linecap='round' d='M12 41V8.5'/><circle cx='12' cy='7' r='2.1' fill='#fff'/><path fill='#fff' opacity='0.58' d='M30.5 11.8c3.6 1.2 6.8.6 10-.9v13.8c-3.4 1.6-6.8 2.1-10 .8V11.8z'/><path fill='#fff' d='M14 9.5c5.8-2.6 10.6 1.8 18 0v14.8c-7.4 1.8-12.2-2.6-18 0V9.5z'/><path fill='#fff' opacity='0.82' d='M7 41.5c1.5-2.6 3.2-3.6 5-3.6s3.5 1 5 3.6H7z'/>",
	# House silhouette for occupy
	"occupy": "<path fill='#fff' d='M24 7L6 22h5v17h9.5V28h7v11H37V22h5L24 7z'/>",
	# WWII Infantry Field Rucksack (Tornister) with top bedroll, storm flap, buckle straps & side canteen
	"kit": "<rect x='11' y='7.5' width='26' height='6.8' rx='3.4' fill='#fff'/><rect x='15.8' y='7.2' width='2.6' height='7.4' fill='#111' opacity='0.55'/><rect x='29.6' y='7.2' width='2.6' height='7.4' fill='#111' opacity='0.55'/><path fill='#fff' d='M11.5 16h25c1.2 0 2.2 1 2.2 2.2v6.2L24 27.8 9.3 24.4v-6.2c0-1.2 1-2.2 2.2-2.2z'/><path fill='#fff' opacity='0.78' d='M10.5 26.8L24 30l13.5-3.2V37c0 2.2-1.8 4-4 4h-19c-2.2 0-4-1.8-4-4V26.8z'/><rect x='15.5' y='21.5' width='3.2' height='10.2' rx='1' fill='#111' opacity='0.52'/><rect x='29.3' y='21.5' width='3.2' height='10.2' rx='1' fill='#111' opacity='0.52'/><rect x='16.1' y='25.2' width='2' height='2.2' fill='#fff'/><rect x='29.9' y='25.2' width='2' height='2.2' fill='#fff'/><path fill='#fff' opacity='0.72' d='M39.5 24.5h2c1.4 0 2.5 1.1 2.5 2.5v7.5c0 1.4-1.1 2.5-2.5 2.5h-2V24.5z'/>",
	# Tactical Camera Viewfinder / Lock-on Tracker (replaces generic eye)
	"follow": "<path fill='none' stroke='#fff' stroke-width='3.2' stroke-linecap='round' stroke-linejoin='round' d='M7.5 16V9.5c0-1.1.9-2 2-2H16M32 7.5h6.5c1.1 0 2 .9 2 2V16M40.5 32v6.5c0 1.1-.9 2-2 2H32M16 40.5H9.5c-1.1 0-2-.9-2-2V32'/><circle cx='24' cy='24' r='8.4' fill='none' stroke='#fff' stroke-width='3.0'/><circle cx='24' cy='24' r='3.1' fill='#fff'/><path stroke='#fff' stroke-width='2.4' stroke-linecap='round' d='M24 12.2v3.2M24 32.6v3.2M12.2 24h3.2M32.6 24h3.2'/>",
	# Steering wheel for tank direct drive
	"drive": "<circle cx='24' cy='24' r='15.5' fill='none' stroke='#fff' stroke-width='4'/><circle cx='24' cy='24' r='4.2' fill='#fff'/><path stroke='#fff' stroke-width='3.6' stroke-linecap='round' d='M10 22h28M24 24v15'/>",

	# --- POSTURES (crisp military stencil silhouettes matching user reference: sleek helmet brow cut, webbing detail & detailed rifle) ---
	"stand": "<path fill='#fff' d='M16.2 10.6c0-4.2 3.2-6.4 6.8-5.8 2.4.4 4.0 2.0 4.2 4.2l-10.6 2.6c-.3-.3-.4-.6-.4-1.0z'/><circle cx='22.2' cy='11.8' r='3.0' fill='#fff'/><path fill='none' stroke='#111' stroke-width='1.5' d='M16.4 11.4 L27.6 8.8'/><path fill='#fff' d='M16.2 15.6c1.0-1.0 2.4-1.4 4.8-1.4 2.4 0 4.0.8 4.8 2.4l.8 2.6-1.2 8.2 4.8 14.0h2.2c.8 0 1.4.6 1.4 1.4s-.6 1.4-1.4 1.4h-4.8c-.9 0-1.6-.5-1.9-1.4l-3.8-11.2-3.4 11.2c-.3.9-1.0 1.4-1.9 1.4h-4.4c-.8 0-1.4-.6-1.4-1.4s.6-1.4 1.4-1.4h2.0l3.2-13.8-.6-9.2c0-1.0.2-1.8.8-2.4z'/><rect x='17.0' y='24.0' width='8.2' height='2.2' rx='0.6' fill='#111' opacity='0.55'/><path fill='#fff' d='M21.0 21.8 L34.8 17.4 L35.4 18.8 L51.4 13.6 L52.0 15.4 L36.0 20.8 L36.4 24.4 L32.8 25.4 L31.8 22.0 L22.0 25.0 Z'/><path fill='none' stroke='#111' stroke-width='4.2' stroke-linecap='round' stroke-linejoin='round' d='M18.6 18.2 L21.8 24.8 L30.2 21.8'/><path fill='none' stroke='#fff' stroke-width='2.6' stroke-linecap='round' stroke-linejoin='round' d='M18.6 18.2 L21.8 24.8 L30.2 21.8'/>",
	"crouch": "<path fill='#fff' d='M15.8 14.4c0-4.2 3.2-6.4 6.8-5.8 2.4.4 4.0 2.0 4.2 4.2l-10.6 2.6c-.3-.3-.4-.6-.4-1.0z'/><circle cx='21.8' cy='15.6' r='3.0' fill='#fff'/><path fill='none' stroke='#111' stroke-width='1.5' d='M16.0 15.2 L27.2 12.6'/><path fill='#fff' d='M15.4 19.6c1.0-1.1 2.5-1.5 5.0-1.3 2.2.2 3.6 1.0 4.2 2.4l.4 2.4-1.6 6.2 7.0 1.2c1.6.3 2.6 1.4 2.6 3.0v8.6h2.2c.8 0 1.4.6 1.4 1.4s-.6 1.4-1.4 1.4h-4.8c-1.0 0-1.8-.7-1.8-1.8v-8.2l-6.8-1.1-2.8 8.2c-.4 1.2-1.2 1.9-2.5 1.9H7.6c-.9 0-1.5-.6-1.5-1.5s.6-1.5 1.5-1.5h5.4l2.4-8.0-1.5-8.6c-.2-1.1.1-2.0.9-2.7z'/><rect x='15.8' y='26.8' width='8.0' height='2.2' rx='0.6' fill='#111' opacity='0.55'/><path fill='#fff' d='M22.2 20.6 L38.6 20.4 L38.8 21.4 L55.4 21.2 L55.4 23.0 L38.8 23.2 L38.0 27.6 L34.2 27.6 L34.6 23.6 L22.2 24.0 Z'/><path fill='none' stroke='#111' stroke-width='4.2' stroke-linecap='round' stroke-linejoin='round' d='M18.6 21.6 L24.6 28.0 L32.2 22.8'/><path fill='none' stroke='#fff' stroke-width='2.6' stroke-linecap='round' stroke-linejoin='round' d='M18.6 21.6 L24.6 28.0 L32.2 22.8'/>",
	"prone": "<path fill='#fff' d='M3.2 22.2c0-2.0 1.2-3.4 3.2-3.2l11.0 0.6c2.2 0 4.0-2.2 6.8-2.4l9.6-0.2c2.8 0 4.6 1.8 4.8 4.6l0.2 3.0c0 2.6-2.0 4.4-4.8 4.2l-10.2-0.8c-2.6-0.2-5.2 0.8-8.0 0.8l-9.6-0.6c-1.8-0.2-3.0-1.6-3.0-3.4v-2.6z'/><rect x='20.8' y='16.8' width='8.4' height='12.4' rx='1.2' fill='#111' opacity='0.48'/><rect x='21.8' y='17.6' width='2.8' height='5.0' rx='0.6' fill='#fff'/><rect x='25.4' y='17.6' width='2.8' height='5.0' rx='0.6' fill='#fff'/><rect x='21.8' y='23.4' width='2.8' height='5.0' rx='0.6' fill='#fff'/><rect x='25.4' y='23.4' width='2.8' height='5.0' rx='0.6' fill='#fff'/><path fill='#fff' d='M35.6 16.0c-0.2-5.0 3.6-8.4 8.0-7.6 3.0 0.6 4.8 2.8 4.8 5.6l-12.4 3.4c-0.3-0.4-0.4-0.9-0.4-1.4z'/><circle cx='43.0' cy='17.6' r='3.6' fill='#fff'/><path fill='none' stroke='#111' stroke-width='1.8' d='M35.6 17.2 L49.0 13.6'/><path fill='#fff' d='M45.0 16.2 L59.4 16.0 L60.2 14.8 L63.0 14.8 L63.0 18.8 L60.2 18.8 L59.4 17.8 L45.0 17.8 Z'/><path fill='#fff' d='M43.2 21.6 L48.8 19.6 L61.6 19.6 L62.0 20.6 L75.2 20.4 L75.2 22.4 L62.0 22.6 L60.2 25.4 L54.6 25.4 L54.6 23.4 L58.8 23.4 L59.6 22.4 L53.4 22.4 L52.6 29.4 L47.6 29.4 L47.8 23.6 L43.2 24.0 Z'/><path fill='none' stroke='#fff' stroke-width='2.1' stroke-linecap='round' d='M65.8 22.4 L63.4 33.8 M67.2 22.4 L69.8 34.0'/><path fill='none' stroke='#111' stroke-width='5.2' stroke-linecap='round' stroke-linejoin='round' d='M33.6 22.4 L39.6 28.4 L47.8 26.8'/><path fill='none' stroke='#fff' stroke-width='3.2' stroke-linecap='round' stroke-linejoin='round' d='M33.6 22.4 L39.6 28.4 L47.8 26.8'/>",
	"auto_posture": "<path fill='none' stroke='#fff' stroke-width='3.2' stroke-linecap='round' d='M10.4 18.8A14.6 14.6 0 0 1 35.6 14.4'/><path fill='#fff' d='M37.2 8.4l1.6 8.8-8.6-2.0z'/><path fill='none' stroke='#fff' stroke-width='3.2' stroke-linecap='round' d='M37.6 29.2A14.6 14.6 0 0 1 12.4 33.6'/><path fill='#fff' d='M10.8 39.6L9.2 30.8l8.6 2.0z'/><circle cx='24.0' cy='24.0' r='4.2' fill='#fff'/>",

	# --- UNIT CARD SOLDIER & TANK CREW PIPS ---
	"man_pip": "<path fill='#fff' d='M13.2 15.8c0-7.6 4.4-11.4 10.8-11.4s10.8 3.8 10.8 11.4l2.2 1.8c.4.8-.3 1.7-1.3 1.7H12.3c-1.0 0-1.7-.9-1.3-1.7l2.2-1.8z'/><path fill='#fff' opacity='0.76' d='M17.2 20.4h13.6l-1.3 3.4c-1.2 1.4-3.2 2.0-5.5 2.0s-4.3-.6-5.5-2.0l-1.3-3.4z'/><path fill='#fff' d='M10.0 44.0v-8.8c0-5.0 3.8-8.2 9.4-8.4l4.6 3.6 4.6-3.6c5.6.2 9.4 3.4 9.4 8.4v8.8H10.0z'/>",
	"crew_pip": "<path fill='#fff' d='M13.6 17.0c0-8.0 4.2-12.4 10.4-12.4s10.4 4.4 10.4 12.4l1.1 4.8c0 1.0-1.0 1.6-2.0 1.4l-2.1-.6v-3.8H16.6v3.8l-2.1.6c-1.0.2-2.0-.4-2.0-1.4l1.1-4.8z'/><rect x='15.6' y='10.8' width='7.2' height='4.6' rx='1.8' fill='#111' opacity='0.60'/><rect x='25.2' y='10.8' width='7.2' height='4.6' rx='1.8' fill='#111' opacity='0.60'/><path fill='#fff' opacity='0.80' d='M17.8 20.2h12.4l-1.2 3.6c-1.1 1.3-2.9 1.9-5.0 1.9s-3.9-.6-5.0-1.9l-1.2-3.6z'/><path fill='#fff' d='M10.0 44.0v-8.8c0-5.0 3.8-8.2 9.4-8.4l4.6 3.8 4.6-3.8c5.6.2 9.4 3.4 9.4 8.4v8.8H10.0z'/>",

	# --- STATUS & HEAD-TAG ALERTS ---
	"wounded": "<rect x='19.5' y='7.5' width='9' height='33' rx='2.4' fill='#fff'/><rect x='7.5' y='19.5' width='33' height='9' rx='2.4' fill='#fff'/>",
	"panic": "<rect x='21' y='7' width='6' height='21.5' rx='3' fill='#fff'/><circle cx='24' cy='36.5' r='3.8' fill='#fff'/>",
	"ammo": "<path fill='#fff' d='M24 7c2.4 3.4 4.2 7.5 4.2 11.2V37c0 1.4-1.1 2.5-2.5 2.5h-3.4c-1.4 0-2.5-1.1-2.5-2.5V18.2C19.8 14.5 21.6 10.4 24 7z'/><path stroke='#111' stroke-width='5.2' stroke-linecap='round' d='M10 38L38 10'/><path stroke='#fff' stroke-width='3.2' stroke-linecap='round' d='M10 38L38 10'/>",
	"reload": "<path fill='none' stroke='#fff' stroke-width='3.8' stroke-linecap='round' d='M35 16A13 13 0 0 0 12.2 19M13 32a13 13 0 0 0 22.8-3'/><path fill='#fff' d='M37.5 9.5l1 9.5-9.2-1.8zM10.5 38.5l-1-9.5 9.2 1.8z'/>",
	"pinned": "<path fill='none' stroke='#fff' stroke-width='3.8' stroke-linecap='round' stroke-linejoin='round' d='M11 11l13 10.5L37 11M11 22.5L24 33l13-10.5'/><rect x='10' y='37' width='28' height='3.6' rx='1.6' fill='#fff'/>",
	"no": "<circle cx='24' cy='24' r='14' fill='none' stroke='#fff' stroke-width='3.8'/><path stroke='#fff' stroke-width='3.8' stroke-linecap='round' d='M14 14l20 20'/>",

	# --- SQUAD ROLE BADGES (Soldier Mode 3D world icons & squad panel) ---
	"role_leader": "<path fill='#fff' d='M24 6l4.6 9.8 10.8 1.4-7.9 7.5 2 10.7L24 30.2l-9.5 5.2 2-10.7-7.9-7.5 10.8-1.4L24 6z'/><path fill='none' stroke='#fff' stroke-width='3.2' stroke-linecap='round' stroke-linejoin='round' d='M11 39l13-5.5L37 39'/>",
	"role_mg": "<rect x='6' y='20' width='28' height='5.6' rx='1.6' fill='#fff'/><rect x='33' y='21.5' width='10' height='2.6' rx='1' fill='#fff'/><rect x='13' y='25.2' width='5.2' height='9.2' rx='1' fill='#fff' opacity='0.88'/><path fill='none' stroke='#fff' stroke-width='3.0' stroke-linecap='round' d='M26 25.5L20 39M26 25.5L33 39M18 39h17'/><path fill='#fff' d='M7 16h12v4H7z' opacity='0.78'/>",
	"role_medic": "<path fill='none' stroke='#fff' stroke-width='3.4' d='M24 6l15 5.2v11.3c0 9.6-6.2 15.8-15 19.5-8.8-3.7-15-9.9-15-19.5V11.2L24 6z'/><rect x='20.5' y='14' width='7' height='20' rx='1.5' fill='#fff'/><rect x='14' y='20.5' width='20' height='7' rx='1.5' fill='#fff'/>",
	"role_sniper": "<circle cx='24' cy='24' r='13' fill='none' stroke='#fff' stroke-width='3.0'/><circle cx='24' cy='24' r='5' fill='none' stroke='#fff' stroke-width='2.0' opacity='0.85'/><circle cx='24' cy='24' r='1.8' fill='#fff'/><path stroke='#fff' stroke-width='3.0' stroke-linecap='round' d='M24 4v9M24 35v9M4 24h9M35 24h9'/>",
	"role_engineer": "<path fill='none' stroke='#fff' stroke-width='3.6' stroke-linecap='round' d='M36 12L17 31'/><path fill='#fff' d='M16.5 24.5l7 7-7.8 8.8c-2.4 2.4-6.8 1.6-8.4-.2-1.5-1.8-2.2-6.2.2-8.6l9-7z'/><path fill='#fff' d='M33 8a7 7 0 0 0-8.2 8.8l3.5-3.5 4.4 4.4-3.5 3.5A7 7 0 0 0 38 13l-3.6 3.6-2.2-2.2L35.8 10.8 33 8z'/>",
	"role_at": "<path fill='none' stroke='#fff' stroke-width='3.8' stroke-linecap='round' stroke-linejoin='round' d='M10 38L34 14'/><path fill='#fff' d='M39 9l-14 3.6 10.4 10.4L39 9z'/><path fill='none' stroke='#fff' stroke-width='3.2' stroke-linecap='round' d='M10 26l12 12' opacity='0.8'/>",
	"role_mortar": "<rect x='9' y='35' width='18' height='5.5' rx='1.5' fill='#fff'/><path fill='none' stroke='#fff' stroke-width='6.5' stroke-linecap='round' d='M16 34L34 12'/><path fill='none' stroke='#fff' stroke-width='3.0' stroke-linecap='round' d='M26 22l12 14'/><circle cx='39' cy='8' r='2.6' fill='#fff' opacity='0.85'/>",
	"role_rifle": "<path fill='none' stroke='#fff' stroke-width='4.2' stroke-linecap='round' stroke-linejoin='round' d='M11 30l13-13 13 13'/><path fill='none' stroke='#fff' stroke-width='3.2' stroke-linecap='round' stroke-linejoin='round' d='M14 38l10-10 10 10' opacity='0.78'/>",

	# --- SOLDIER HUD: BANDAGE, COVER SHIELDS, CONTACT PINGS, OPTIC ---
	"bandage": "<rect x='8' y='13' width='32' height='22' rx='4' fill='none' stroke='#fff' stroke-width='3.4'/><path fill='#fff' d='M10 15h9v18h-9z' opacity='0.28'/><path fill='#fff' d='M29 15h9v18h-9z' opacity='0.28'/><rect x='21.5' y='17.5' width='5' height='13' rx='1' fill='#fff'/><rect x='17.5' y='21.5' width='13' height='5' rx='1' fill='#fff'/>",
	"cover_full": "<path fill='#fff' d='M24 6l15 5.2v11.3c0 9.6-6.2 15.8-15 19.5-8.8-3.7-15-9.9-15-19.5V11.2L24 6z'/>",
	"cover_half": "<path fill='none' stroke='#fff' stroke-width='3.4' d='M24 6l15 5.2v11.3c0 9.6-6.2 15.8-15 19.5-8.8-3.7-15-9.9-15-19.5V11.2L24 6z'/><path fill='#fff' d='M10.5 24h27c-.5 7.4-5.5 13-13.5 16.5C16 37 11 31.4 10.5 24z'/>",
	"cover_open": "<path fill='none' stroke='#fff' stroke-width='3.0' stroke-dasharray='5 4' d='M24 6l15 5.2v11.3c0 9.6-6.2 15.8-15 19.5-8.8-3.7-15-9.9-15-19.5V11.2L24 6z'/>",
	"ping_tank": "<rect x='7' y='24' width='34' height='9' rx='4.2' fill='#fff'/><path fill='#fff' d='M13 24l3.5-8h13l3.5 8H13z'/><rect x='29' y='17.5' width='15' height='3.4' rx='1.2' fill='#fff'/><circle cx='13' cy='28.5' r='1.8' fill='#111' opacity='0.5'/><circle cx='20' cy='28.5' r='1.8' fill='#111' opacity='0.5'/><circle cx='27' cy='28.5' r='1.8' fill='#111' opacity='0.5'/><circle cx='34' cy='28.5' r='1.8' fill='#111' opacity='0.5'/>",
	"ping_inf": "<path fill='#fff' d='M24 7L8 37h32L24 7z' opacity='0.26'/><path fill='none' stroke='#fff' stroke-width='3.4' stroke-linejoin='round' d='M24 8L8.5 37h31L24 8z'/><rect x='21.8' y='17' width='4.4' height='11' rx='1.5' fill='#fff'/><circle cx='24' cy='32.5' r='2.4' fill='#fff'/>",
	"ping_gun": "<circle cx='16' cy='29' r='7.5' fill='none' stroke='#fff' stroke-width='3.4'/><circle cx='16' cy='29' r='2.2' fill='#fff'/><path fill='#fff' d='M14 23l25-11 1.6 3.6-25 11L14 23z'/><path fill='none' stroke='#fff' stroke-width='3.4' stroke-linecap='round' d='M9 35l-4 4'/><path fill='none' stroke='#fff' stroke-width='2.6' stroke-linecap='round' d='M23 22l4 13'/>",
	"zoom_eye": "<circle cx='21' cy='21' r='11' fill='none' stroke='#fff' stroke-width='3.4'/><circle cx='21' cy='21' r='2.4' fill='#fff'/><path fill='none' stroke='#fff' stroke-width='2.4' stroke-linecap='round' d='M21 12.5v3.2M21 26.3v3.2M12.5 21h3.2M26.3 21h3.2'/><path fill='none' stroke='#fff' stroke-width='4.2' stroke-linecap='round' d='M29.5 29.5L40 40'/>",

	# --- STAGE 2: RADIAL WHEEL, MICRO-MISSIONS & MERIT ---
	"radial_spot": "<circle cx='14' cy='26' r='8' fill='none' stroke='#fff' stroke-width='3.2'/><circle cx='34' cy='26' r='8' fill='none' stroke='#fff' stroke-width='3.2'/><path fill='#fff' d='M18 16h12v4H18zM10 18l5-6h6l-1 6H10zm28 0l-5-6h-6l1 6h10z'/><circle cx='14' cy='26' r='2.2' fill='#fff'/><circle cx='34' cy='26' r='2.2' fill='#fff'/><path fill='none' stroke='#fff' stroke-width='2.6' stroke-linecap='round' d='M24 7v5M17 9l2.5 3.5M31 9l-2.5 3.5'/>",
	"radial_medic": "<rect x='20' y='12' width='8' height='24' rx='2' fill='#fff'/><rect x='12' y='20' width='24' height='8' rx='2' fill='#fff'/><path fill='none' stroke='#fff' stroke-width='2.6' stroke-linecap='round' d='M9 13A19 19 0 0 1 17 7M39 13A19 19 0 0 0 31 7M9 35a19 19 0 0 0 8 6M39 35a19 19 0 0 1-8 6'/>",
	"radial_cover": "<path fill='none' stroke='#fff' stroke-width='3.6' stroke-linecap='round' stroke-linejoin='round' d='M8 22l9-9 9 9M8 33l9-9 9 9'/><path fill='#fff' d='M28 24l13-6-3.5 6 3.5 6-13-6z'/><circle cx='28' cy='24' r='2.2' fill='#fff'/>",
	"radial_ammo": "<rect x='8' y='16' width='32' height='22' rx='2.5' fill='none' stroke='#fff' stroke-width='3.2'/><path stroke='#fff' stroke-width='2.8' d='M8 23h32M17 16v-4h14v4'/><rect x='15' y='27' width='4' height='8' rx='1' fill='#fff'/><rect x='22' y='27' width='4' height='8' rx='1' fill='#fff'/><rect x='29' y='27' width='4' height='8' rx='1' fill='#fff'/>",
	"radial_smoke": "<rect x='18' y='22' width='12' height='19' rx='2.5' fill='#fff'/><rect x='20.5' y='17' width='7' height='5' rx='1' fill='#fff'/><path fill='#fff' opacity='0.88' d='M13 15a5 5 0 0 1 1.5-9.8A7 7 0 0 1 28 7.5 4.8 4.8 0 0 1 32 15H13z'/>",
	"radial_affirm": "<path fill='none' stroke='#fff' stroke-width='4.2' stroke-linecap='round' stroke-linejoin='round' d='M11 26l9 9 18-20'/><path fill='none' stroke='#fff' stroke-width='2.8' stroke-linecap='round' stroke-linejoin='round' d='M12 13l12-6 12 6' opacity='0.78'/>",
	"mission_star": "<path fill='none' stroke='#fff' stroke-width='2.8' d='M24 5l19 19-19 19L5 24 24 5z' opacity='0.88'/><path fill='#fff' d='M24 12l3.4 7.4 8.1 1-5.9 5.6 1.5 8L24 30l-7.1 4 1.5-8-5.9-5.6 8.1-1L24 12z'/>",
	"merit_medal": "<path fill='#fff' opacity='0.82' d='M15 6h7l2 10h-6L15 6zm18 0h-7l-2 10h6l3-10z'/><circle cx='24' cy='29' r='11.5' fill='none' stroke='#fff' stroke-width='3.2'/><path fill='#fff' d='M24 20.5l2.4 5.2 5.7.7-4.2 3.9 1.1 5.7-5-2.8-5 2.8 1.1-5.7-4.2-3.9 5.7-.7L24 20.5z'/>",

	# --- STAGE 3: BRACED, BINOCULARS, BAYONET, STAMINA, FIELD BUILD ---
	"braced": "<rect x='6' y='16' width='28' height='5' rx='1.5' fill='#fff'/><rect x='33' y='17.5' width='10' height='2.2' rx='1' fill='#fff'/><path fill='none' stroke='#fff' stroke-width='3.0' stroke-linecap='round' d='M20 21l-5 11M26 21l5 11'/><rect x='8' y='32' width='32' height='7' rx='3.2' fill='#fff' opacity='0.78'/>",
	"binoc": "<circle cx='14' cy='27' r='8.5' fill='none' stroke='#fff' stroke-width='3.4'/><circle cx='34' cy='27' r='8.5' fill='none' stroke='#fff' stroke-width='3.4'/><path fill='#fff' d='M19 19h10v5H19zM9 20l4-8h6l-1 8H9zm30 0l-4-8h-6l1 8h9z'/>",
	"bayonet": "<path fill='#fff' d='M39 8L19 28l-4-4L35 8h4z'/><path fill='none' stroke='#fff' stroke-width='3.6' stroke-linecap='round' d='M17 26l-9 9M14 21l13 13'/>",
	"stamina": "<path fill='#fff' d='M27 6L12 26h11l-3 16 16-21H25l2-15z'/>",
	"build_mode": "<rect x='7' y='30' width='16' height='8' rx='3.5' fill='#fff'/><rect x='25' y='30' width='16' height='8' rx='3.5' fill='#fff'/><rect x='14' y='21' width='20' height='8' rx='3.5' fill='#fff' opacity='0.88'/><path fill='none' stroke='#fff' stroke-width='3.2' stroke-linecap='round' d='M24 7v10M19 12h10'/>",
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
	var vb: Vector2i = VIEWBOX.get(id, Vector2i(48, 48))
	var rw: int = int(round(float(RENDER_SIZE) * float(vb.x) / float(vb.y)))
	var svg := "<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d' viewBox='0 0 %d %d'>%s</svg>" % [rw, RENDER_SIZE, vb.x, vb.y, body]
	var img := Image.new()
	if img.load_svg_from_string(svg) != OK:
		return null
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_tex_cache[id] = t
	return t


## Draws a crisp pixel-snapped SVG icon centered at `center` with radius `r` and soft drop shadow.
static func draw(on: CanvasItem, id: String, center: Vector2, r: float, col: Color, shadow := true) -> bool:
	var t := tex(id)
	if t == null:
		return false
	var h := roundf(r * 2.15)
	var w := roundf(h * float(t.get_width()) / maxf(1.0, float(t.get_height())))
	var pos := (center - Vector2(w, h) * 0.5).round()
	var rect := Rect2(pos, Vector2(w, h))
	if shadow and col.a > 0.08:
		var sh_rect := Rect2(rect.position + Vector2(0.0, roundf(maxf(1.0, r * 0.12))), rect.size)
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
		"rescue": "<path d='M24 9v30M9 24h30'/>",
		"resupply": "<rect x='10' y='14' width='28' height='22' rx='2'/><path d='M10 22h28M18 14v-4h12v4'/>",
		"mine_at": "<ellipse cx='24' cy='28' rx='14' ry='7'/><path d='M20 17h8v5h-8z'/>",
		"mine_ap": "<circle cx='24' cy='26' r='9'/><path d='M24 10v6M16 14l3 3M32 14l-3 3'/>",
		"sandbags": "<rect x='8' y='28' width='14' height='7' rx='3'/><rect x='26' y='28' width='14' height='7' rx='3'/><rect x='15' y='19' width='18' height='7' rx='3'/>",
		"supply": "<rect x='10' y='15' width='28' height='21' rx='2'/><path d='M10 22h28M24 26v6M21 29h6'/>",
		"satchel": "<rect x='12' y='17' width='24' height='20' rx='2'/><path d='M24 17c0-5 5-7 9-5'/>",
		"repair": "<path d='M33 10a7.5 7.5 0 0 0-9 9L12 31a3 3 0 1 0 4 4l12-12a7.5 7.5 0 0 0 9-9l-4 4-4-4z'/>",
		"flare": "<circle cx='24' cy='16' r='6'/><path d='M24 6v3M13 16h3M32 16h3M24 23v16'/>",
		"board": "<rect x='18' y='11' width='20' height='26' rx='2'/><path d='M7 24h18M19 18l7 6-7 6'/>",
		"unload": "<rect x='10' y='11' width='18' height='26' rx='2'/><path d='M22 24h18M34 18l7 6-7 6'/>",
		"tow": "<circle cx='14' cy='24' r='7'/><circle cx='34' cy='24' r='7'/><path d='M20 24h8'/>",
		"unhook": "<circle cx='13' cy='24' r='6.5'/><circle cx='35' cy='24' r='6.5'/><path d='M24 14v20'/>",
		"crew_gun": "<circle cx='18' cy='29' r='7'/><path d='M16 25L39 14M10 34l-4 4'/>",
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
