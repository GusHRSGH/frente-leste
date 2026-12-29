class_name StringsEN
extends RefCounted
## Single centralized military-English string registry for Frente Leste 1941.
## All user-facing HUD tags, radial orders, banners, menus and combat alerts route here.

# --- Soldier Overhead Action Tags ("NAME · ACTION") ---
const TAG_READY := "READY"
const TAG_ADVANCING := "ADVANCING"
const TAG_MOVING_FAST := "MOVING FAST"
const TAG_MOVING_SLOW := "MOVING SLOW"
const TAG_IN_COVER := "IN COVER"
const TAG_AIMING := "AIMING"
const TAG_FIRING := "FIRING"
const TAG_RELOADING := "RELOADING"
const TAG_SUPPRESSED := "SUPPRESSED"
const TAG_PINNED := "PINNED"
const TAG_DEFENDING := "DEFENDING"
const TAG_DIGGING := "DIGGING IN"
const TAG_RETREATING := "RETREATING"
const TAG_OCCUPYING := "OCCUPYING"
const TAG_WOUNDED := "WOUNDED"
const TAG_PANIC := "PANIC"
const TAG_DEAD := "DEAD"
const TAG_SOLDIER_FALLBACK := "SOLDIER"

# --- RMB Radial Order Wheel ---
const RADIAL_ORDERS: Array[Dictionary] = [
	{"id": "auto_cover", "label": "MOVE", "sub": "TAKE COVER", "accent": Color(0.35, 0.76, 0.44)},
	{"id": "attack",     "label": "ASSAULT",    "sub": "FIRE + MOVE",     "accent": Color(0.88, 0.34, 0.28)},
	{"id": "sprint",     "label": "RUN",  "sub": "NO STOPPING",     "accent": Color(0.92, 0.62, 0.24)},
	{"id": "tactical",   "label": "SNEAK",  "sub": "CROUCHED",   "accent": Color(0.78, 0.82, 0.88)},
	{"id": "defend",     "label": "DEFEND",     "sub": "HOLD LINE",  "accent": Color(0.34, 0.66, 0.96)},
	{"id": "ambush",     "label": "AMBUSH",     "sub": "FIRE SECTOR", "accent": Color(0.96, 0.72, 0.22)},
	{"id": "dig",        "label": "DIG IN",     "sub": "FOXHOLE",    "accent": Color(0.80, 0.62, 0.40)},
	{"id": "retreat",    "label": "FALL BACK",    "sub": "RUN BACK",  "accent": Color(0.75, 0.56, 0.88)},
]
const RADIAL_OCCUPY_LABEL := "OCCUPY"
const RADIAL_OCCUPY_SUB := "GARRISON"
const RADIAL_CANCEL := "CANCEL"

# --- Top HUD & Pause Banner ---
const PAUSE_TITLE := "PAUSED"
const PAUSE_SUB := "SPACE to continue"
const BTN_MENU := "MENU"
const BTN_TIPS := "TIPS"
const BTN_PING := "PING"
const BTN_PAUSE := "PAUSE"
const BTN_RESUME := "RESUME"
const BTN_CREATE_SQUAD := "+ CREATE SQUAD"
const LABEL_DIRECT_CONTROL := "DIRECT CONTROL"
const LABEL_SUPPLY := "SUPPLY"
const LABEL_MEN := "MEN"
const LABEL_ARMY := "ARMY"
const LABEL_TICKETS := "TICKETS"
const LABEL_ENEMY := "ENEMY"
const LABEL_SELECTED_BATTLEFIELD := "SELECTED BATTLEFIELD"
const BTN_CHANGE_MAP := "CHANGE MAP"
const BTN_DEPLOY := "DEPLOY"
const BTN_BACK := "BACK"
const BADGE_COMING_SOON := "COMING SOON"
