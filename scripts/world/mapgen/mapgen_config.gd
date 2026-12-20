class_name MapGenConfig
extends RefCounted
## Centralized balancing & palette configuration for the deterministic Map Generator.

const SIZES := ["SMALL", "MEDIUM", "LARGE"]
const SIZE_KM := {"SMALL": 1.0, "MEDIUM": 1.5, "LARGE": 2.2}
# Playable world size in Godot meters (scaled cleanly for our RTS engine + diorama board)
const SIZE_METERS := {"SMALL": 380.0, "MEDIUM": 540.0, "LARGE": 760.0}

const BIOMES := ["WINTER", "AUTUMN", "SUMMER", "DESERT"]
const GROUNDS := ["REALISTIC", "BALANCED", "FLAT", "ROUGH"]
const TIMES := ["DAY", "DUSK", "DAWN", "NIGHT"]
const RIVERS := ["NONE", "ONE", "TWO", "FORK"]
const HILLS := ["NONE", "SOME", "MANY", "MOUNTAINS"]
const WOODS := ["NONE", "SOME", "DENSE"]
const STARTS := ["FACING", "DIAGONAL", "RANDOM"]

const CITIES_MAX := 2
const INDUSTRY_MAX := 2
const TOWNS_MAX := 6

# Generation balancing
const GRID_RES := 96
const MAX_VALIDATION_ATTEMPTS := 12
const SETTLEMENT_BORDER_MARGIN := 0.14
const MIN_CITY_DIST_NORM := 0.28
const MIN_TOWN_DIST_NORM := 0.17
const RIVER_HALF_WIDTH_CELLS := 2.4
const ROAD_SLOPE_COST := 26.0
const ROAD_WATER_COST := 42.0
const ROAD_EXISTING_DISCOUNT := 0.28

# Topographic 2D preview palettes per biome (clean military map aesthetic)
const BIOME_PALETTE := {
	"WINTER": {
		"land_low": Color(0.84, 0.86, 0.88),
		"land_high": Color(0.95, 0.96, 0.98),
		"contour": Color(0.56, 0.60, 0.66, 0.42),
		"water": Color(0.45, 0.57, 0.68),
		"water_bank": Color(0.32, 0.40, 0.48),
		"woods": Color(0.36, 0.43, 0.39, 0.65),
		"road_main": Color(0.56, 0.54, 0.50),
		"road_sec": Color(0.68, 0.66, 0.62),
		"field_line": Color(0.62, 0.65, 0.68, 0.48),
		"building": Color(0.16, 0.17, 0.19),
		"industry": Color(0.24, 0.22, 0.21),
		"weather_id": 2,
	},
	"AUTUMN": {
		"land_low": Color(0.76, 0.72, 0.62),
		"land_high": Color(0.87, 0.82, 0.71),
		"contour": Color(0.48, 0.42, 0.34, 0.40),
		"water": Color(0.36, 0.50, 0.58),
		"water_bank": Color(0.28, 0.34, 0.35),
		"woods": Color(0.42, 0.36, 0.22, 0.68),
		"road_main": Color(0.48, 0.42, 0.34),
		"road_sec": Color(0.62, 0.56, 0.46),
		"field_line": Color(0.52, 0.46, 0.34, 0.50),
		"building": Color(0.18, 0.16, 0.15),
		"industry": Color(0.26, 0.21, 0.18),
		"weather_id": 0,
	},
	"SUMMER": {
		"land_low": Color(0.75, 0.78, 0.67),
		"land_high": Color(0.87, 0.88, 0.78),
		"contour": Color(0.44, 0.48, 0.38, 0.38),
		"water": Color(0.34, 0.53, 0.64),
		"water_bank": Color(0.27, 0.38, 0.42),
		"woods": Color(0.27, 0.40, 0.25, 0.68),
		"road_main": Color(0.54, 0.48, 0.38),
		"road_sec": Color(0.66, 0.61, 0.50),
		"field_line": Color(0.44, 0.50, 0.36, 0.50),
		"building": Color(0.17, 0.17, 0.16),
		"industry": Color(0.25, 0.22, 0.20),
		"weather_id": 0,
	},
	"DESERT": {
		"land_low": Color(0.84, 0.77, 0.63),
		"land_high": Color(0.93, 0.87, 0.74),
		"contour": Color(0.60, 0.50, 0.36, 0.42),
		"water": Color(0.40, 0.56, 0.58),
		"water_bank": Color(0.50, 0.46, 0.36),
		"woods": Color(0.48, 0.48, 0.30, 0.58),
		"road_main": Color(0.60, 0.50, 0.38),
		"road_sec": Color(0.72, 0.63, 0.50),
		"field_line": Color(0.64, 0.54, 0.40, 0.45),
		"building": Color(0.24, 0.20, 0.16),
		"industry": Color(0.30, 0.24, 0.19),
		"weather_id": 1,
	},
}

const NAME_PREFIXES := [
	"KORO", "VOLK", "SMOL", "VELI", "ZHYT", "BRYA", "KALA", "NOVO",
	"STAR", "BERE", "ORSH", "VYAZ", "MOZH", "PROK", "KURS", "BELG",
	"CHERN", "POLT", "ROST", "YELN", "TORO", "RZEW", "LUGA", "DEMY",
]
const NAME_SUFFIXES := [
	"STEN", "HOV", "ENSK", "GRAD", "MYR", "ANSK", "CHEV", "VKA",
	"INO", "OVO", "ETSK", "YAR", "POL", "GOR", "SKOY", "TSK",
]


static func default_params() -> Dictionary:
	return {
		"size": "MEDIUM",
		"biome": "AUTUMN",
		"ground": "REALISTIC",
		"time": "DAY",
		"cities": 1,
		"industry": 1,
		"towns": 4,
		"rivers": "ONE",
		"hills": "SOME",
		"woods": "SOME",
		"starts": "FACING",
		"seed_suffix": "7L8W",
	}
