class_name StrategicConfig
extends RefCounted
## Centralized configuration for organic rural BSP partitioning, domain-warped forests,
## dynamic Influence Map frontlines, and zoom-based strategic LOD.

# --- 1. Organic Rural BSP Fields ---
const BSP_MIN_LOT_FRAC := 0.085        # min lot side as fraction of map size
const BSP_MAX_LOT_FRAC := 0.28         # max lot side before forced split
const BSP_SPLIT_MIN := 0.28            # asymmetric splits -> long strips + wide fields
const BSP_SPLIT_MAX := 0.72
const HEDGE_GAP_CHANCE := 0.22         # random tactical gaps in hedgerows
const HEDGE_ROAD_CLEAR_M := 13.0       # mandatory opening where roads cross a hedge

# Crop / soil types per lot (cohesive rural Eastern Front / European bocage palette)
const CROP_TYPES := ["pasture", "wheat", "straw", "plowed", "fallow"]
const CROP_PALETTE := {
	"AUTUMN": {
		"pasture": Color(0.42, 0.47, 0.25),
		"wheat":   Color(0.62, 0.56, 0.27),
		"straw":   Color(0.56, 0.52, 0.34),
		"plowed":  Color(0.27, 0.21, 0.14),
		"fallow":  Color(0.46, 0.44, 0.35),
	},
	"SUMMER": {
		"pasture": Color(0.32, 0.44, 0.20),
		"wheat":   Color(0.66, 0.58, 0.24),
		"straw":   Color(0.55, 0.50, 0.30),
		"plowed":  Color(0.26, 0.20, 0.13),
		"fallow":  Color(0.40, 0.42, 0.28),
	},
	"WINTER": {
		"pasture": Color(0.74, 0.77, 0.79),
		"wheat":   Color(0.80, 0.79, 0.74),
		"straw":   Color(0.84, 0.85, 0.87),
		"plowed":  Color(0.42, 0.40, 0.38),
		"fallow":  Color(0.68, 0.71, 0.74),
	},
	"DESERT": {
		"pasture": Color(0.66, 0.58, 0.38),
		"wheat":   Color(0.76, 0.67, 0.46),
		"straw":   Color(0.80, 0.72, 0.52),
		"plowed":  Color(0.50, 0.40, 0.26),
		"fallow":  Color(0.70, 0.62, 0.45),
	},
}

# Seasonal forest canopy palettes (dark green, moss, ochre, rust-orange in Autumn)
const WOODS_PALETTE := {
	"AUTUMN": [Color(0.18, 0.27, 0.13), Color(0.32, 0.36, 0.16), Color(0.58, 0.42, 0.14), Color(0.64, 0.30, 0.12)],
	"SUMMER": [Color(0.14, 0.25, 0.11), Color(0.20, 0.32, 0.14), Color(0.26, 0.37, 0.16), Color(0.16, 0.22, 0.10)],
	"WINTER": [Color(0.13, 0.19, 0.15), Color(0.20, 0.25, 0.22), Color(0.68, 0.72, 0.75), Color(0.16, 0.21, 0.18)],
	"DESERT": [Color(0.32, 0.35, 0.18), Color(0.44, 0.42, 0.22), Color(0.38, 0.36, 0.20), Color(0.28, 0.30, 0.16)],
}

# --- 2. Dynamic Frontline (Influence Map + Shader) ---
const FRONTLINE_GRID_RES := 128
const FRONTLINE_UPDATE_HZ := 6.0       # smooth 6 Hz CPU update + GPU/temporal lerp
const FRONTLINE_LERP_SPEED := 3.2      # smooth territory expansion/retreat
const FRONTLINE_THRESHOLD := 0.24      # isoline threshold (no-man's land stays clean between -0.24..+0.24)
const FRONTLINE_BLUE_COLOR := Color(0.36, 0.62, 0.96)
const FRONTLINE_RED_COLOR := Color(0.92, 0.44, 0.26)
const FRONTLINE_TINT_ALPHA := 0.20     # 12%..22% translucent interior tint
const FRONTLINE_BORDER_PX := 2.2       # constant screen-space border thickness via fwidth()

# --- 3. Strategic Zoom-Out Camera & Visual LOD ---
const STRATEGIC_HUD_ZOOM_DIST := 340.0 # distance above which HUD transitions smoothly to Strategic mode
const MAX_STRATEGIC_ZOOM_DIST := 1150.0
const MICRO_DETAIL_FADE_NEAR := 160.0
const MICRO_DETAIL_FADE_FAR := 320.0
