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

	# --- POSTURES (authentic side-profile WWII soldier silhouettes with Stahlhelm & rifle) ---
	"stand": "<path fill='#fff' d='M15.2 9.4c.3-3.5 3.1-5.2 6.6-5.0 3.0.2 5.0 1.9 5.5 4.2l1.4.6-.2 1.2H14.2v-1z'/><path fill='#fff' opacity='0.86' d='M18.0 10.7h7.3l-.5 3.0c-.5 1.1-1.8 1.6-3.4 1.5l-2.8-.6-.6-3.9z'/><path fill='#fff' d='M15.6 16.0c1.0-.7 2.5-.9 4.5-.8l3.6.3c1.6.2 2.7 1.2 3.0 2.7l.6 4.0-1.6 1.6-.6 4.8 4.4 12.4h2.5c.8 0 1.3.6 1.3 1.4s-.5 1.4-1.3 1.4h-5.0c-.9 0-1.5-.5-1.8-1.4L21.5 31.2l-3.7 10.6c-.3.9-.9 1.4-1.8 1.4h-3.8c-.8 0-1.4-.6-1.4-1.4s.6-1.4 1.4-1.4h1.7l3.2-11.8-.9-3.6h-1.6c-.8 0-1.4-.7-1.3-1.6l.9-5.8c.2-.8.6-1.3 1.4-1.6z'/><path fill='#fff' d='M14.4 25.0l15.4-6.9 10.8-5.0c.7-.3 1.4 0 1.7.6.2.6 0 1.3-.7 1.6l-10.3 4.8-1.1 1.4-14.4 6.5c-.8.4-1.7 0-2-.8-.3-.8 0-1.8.6-2.2z'/><path stroke='#fff' stroke-width='1.8' stroke-linecap='round' opacity='0.34' d='M9 44.2h26'/>",
	"crouch": "<path fill='#fff' d='M14.4 14.8c.3-3.4 3.0-5.0 6.4-4.8 2.9.2 4.8 1.8 5.2 4.0l1.3.6-.2 1.2H13.4v-1z'/><path fill='#fff' opacity='0.86' d='M17.0 16.0h7.0l-.5 2.7c-.5 1.0-1.7 1.4-3.2 1.3l-2.6-.5-.7-3.5z'/><path fill='#fff' d='M13.8 20.4c1.2-.8 3.0-1.0 5.0-.8l3.8.5c1.5.2 2.6 1.2 2.8 2.6l.4 2.4 3.6 1.4c1.5.6 2.3 1.8 2.3 3.4v9.6h2.2c.8 0 1.3.6 1.3 1.4s-.5 1.4-1.3 1.4h-4.6c-1.0 0-1.7-.7-1.7-1.7v-8.8l-5.6-1.4-3.4 8.0c-.5 1.1-1.3 1.8-2.5 1.8H8.6c-.9 0-1.5-.6-1.5-1.5s.6-1.5 1.5-1.5h5.2l2.4-7.0-2.6-3.0-1.8.2c-.8 0-1.4-.7-1.3-1.6l1.0-4.4c.3-1.0 1.0-1.7 2.3-1.0z'/><path fill='#fff' d='M19.8 21.6l12.2-.5 11.4-.3c.8 0 1.3.5 1.3 1.2s-.5 1.2-1.3 1.2l-11.0.3-1.4 1.3-11.2.4c-1.0 0-1.7-.7-1.7-1.7 0-1.1.7-1.9 1.7-1.9z'/><path stroke='#fff' stroke-width='1.8' stroke-linecap='round' opacity='0.34' d='M6 43.2h30'/>",
	"prone": "<path fill='#fff' d='M21.4 24.4c.3-3.2 2.8-4.6 5.9-4.4 2.7.2 4.5 1.6 4.9 3.6l1.2.5-.2 1.1H20.6v-.8z'/><path fill='#fff' opacity='0.86' d='M23.8 25.5h6.5l-.5 2.4c-.5.9-1.6 1.2-2.9 1.1l-2.4-.4-.7-3.1z'/><path fill='#fff' d='M6.2 31.2c.9 0 1.6.7 1.6 1.6v2.0l11.2-2.2c1.8-.4 3.4-1.6 5.4-1.8l4.4-.2c1.8 0 3.2 1.0 3.8 2.6l1.3 3.2h2.2c.8 0 1.4.6 1.4 1.4s-.6 1.4-1.4 1.4H31.8c-1.0 0-1.7-.5-2.1-1.4l-.8-1.8-18.8 3.0c-.9.1-1.8-.1-2.5-.6l-1.9.1c-1.0 0-1.7-.7-1.7-1.7v-4.0c0-.9.7-1.6 1.6-1.6h.6z'/><path fill='#fff' d='M26.8 28.4l8.8-.6 9.0-.4c.8 0 1.3.5 1.3 1.1s-.5 1.1-1.3 1.1l-8.6.4-1.4 1.2-7.8.5c-.9.1-1.6-.6-1.6-1.5 0-1.0.7-1.7 1.6-1.8z'/><path stroke='#fff' stroke-width='1.8' stroke-linecap='round' opacity='0.38' d='M4 40.4h40'/>",
	"auto_posture": "<path fill='none' stroke='#fff' stroke-width='3.0' stroke-linecap='round' d='M10.4 18.6A14.8 14.8 0 0 1 35.8 14.4'/><path fill='#fff' d='M37.4 8.6l1.6 8.8-8.6-2.2z'/><path fill='none' stroke='#fff' stroke-width='3.0' stroke-linecap='round' d='M37.6 29.4A14.8 14.8 0 0 1 12.2 33.6'/><path fill='#fff' d='M10.6 39.4L9.0 30.6l8.6 2.2z'/><path fill='#fff' d='M16.2 25.8c.4-4.7 4.0-7.4 8.2-7.2 4.0.2 6.8 2.6 7.5 6.0l1.8.8-.2 1.8H14.8v-1.4h1.4z'/><path fill='#fff' opacity='0.65' d='M19.0 27.6h10.2l-.6 2.2c-1.0 1.0-2.6 1.5-4.5 1.5-1.9 0-3.5-.5-4.5-1.5l-.6-2.2z'/>",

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
