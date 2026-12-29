class_name MapCatalog
extends RefCounted
## Single source of truth for all playable and upcoming maps in Under Orders: Ostfront.
## Used by CHOOSE A MAP, MATCH RULES & DEPLOYMENT, MapGeneratorModal and battle setup.
## Eliminates all duplicated hardcoded map lists and language mismatches across menus.

const STATUS_AVAILABLE := "AVAILABLE"
const STATUS_COMING_SOON := "COMING_SOON"

const ENTRIES: Array[Dictionary] = [
	{
		"id": "eastern_sector_1941",
		"display_name": "EASTERN SECTOR",
		"subtitle": "Seize the central bridge. Autumn fields conceal infantry along the roads.",
		"size_m": 1200,
		"biome": "COMBINED ARMS",
		"default_weather": 1,
		"preset_config": {"mode": "capture"},
		"status": STATUS_AVAILABLE,
		"show_in_choose_map": true,
		"column": 0,
		"is_generator": false,
	},
	{
		"id": "summer_forest",
		"display_name": "PINE RIDGE",
		"subtitle": "Summer woodland. Flank through the trees or risk the shorter road through the village.",
		"size_m": 540, "biome": "SUMMER", "default_weather": 1,
		"preset_config": {"mode": "capture"}, "status": STATUS_AVAILABLE,
		"show_in_choose_map": true, "column": 0, "is_generator": false,
	},
	{
		"id": "map_gen",
		"display_name": "MAP GENERATOR",
		"subtitle": "A map made for this match. Its size, season, towns, rivers and hills are yours.",
		"size_m": 0,
		"biome": "CUSTOM",
		"default_weather": 1,
		"preset_config": {"mode": "capture"},
		"status": STATUS_AVAILABLE,
		"show_in_choose_map": true,
		"column": 0,
		"is_generator": true,
	},
	{
		"id": "winter_steppe",
		"display_name": "WINTER STEPPE",
		"subtitle": "Moscow 1941 snowfields, whitewashed armor & winter coats. Use terrain folds for cover.",
		"size_m": 760,
		"biome": "WINTER",
		"default_weather": 2,
		"preset_config": {"mode": "capture"},
		"status": STATUS_AVAILABLE,
		"show_in_choose_map": true,
		"column": 1,
		"is_generator": false,
	},
	{
		"id": "rasputitsa_1941",
		"display_name": "RASPUTITSA MUD",
		"subtitle": "Autumn 1941 downpour. Reflective puddles & deep mud bog down wheeled trucks off-road.",
		"size_m": 680,
		"biome": "AUTUMN",
		"default_weather": 3,
		"preset_config": {"mode": "capture"},
		"status": STATUS_AVAILABLE,
		"show_in_choose_map": true,
		"column": 1,
		"is_generator": false,
	},
	{
		"id": "stalingrad_factory",
		"display_name": "STALINGRAD RUINS",
		"subtitle": "Dense industrial brick blocks, railway yards & close-quarters urban street combat.",
		"size_m": 620,
		"biome": "AUTUMN",
		"default_weather": 3,
		"preset_config": {"mode": "capture"},
		"status": STATUS_AVAILABLE,
		"show_in_choose_map": true,
		"column": 1,
		"is_generator": false,
	},
]


static func get_choose_map_entries(column_idx: int = -1) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in ENTRIES:
		if not bool(e.get("show_in_choose_map", true)):
			continue
		if column_idx >= 0 and int(e.get("column", 0)) != column_idx:
			continue
		out.append(e)
	return out


static func get_by_id(map_id: String) -> Dictionary:
	for e in ENTRIES:
		if str(e.get("id", "")) == map_id:
			return e
	return {
		"id": map_id,
		"display_name": map_id.to_upper().replace("_", " "),
		"subtitle": "Tactical Eastern Front battlefield.",
		"size_m": 600,
		"biome": "AUTUMN",
		"default_weather": 1,
		"preset_config": {},
		"status": STATUS_AVAILABLE,
		"show_in_choose_map": false,
		"column": 0,
		"is_generator": false,
	}


static func get_summary(map_id: String, form: Dictionary) -> Dictionary:
	if map_id == "blueprint":
		var bp := MapBlueprint.active_blueprint
		var code := str(form.get("blueprint_code", ""))
		var sz_m := 600
		var biome := "CUSTOM"
		if bp != null:
			if code == "":
				code = str(bp.code)
			sz_m = int(roundf(bp.size_m))
			biome = str(bp.params.get("biome", "AUTUMN")).to_upper()
		return {
			"display_name": "GENERATED MAP",
			"size_label": "%dM × %dM" % [sz_m, sz_m],
			"biome": biome,
			"code": code,
			"is_generated": true,
		}
	var e := get_by_id(map_id)
	var sz: int = int(e.get("size_m", 600))
	return {
		"display_name": str(e.get("display_name", map_id.to_upper())),
		"size_label": "%dM × %dM" % [sz, sz] if sz > 0 else "CUSTOM",
		"biome": str(e.get("biome", "AUTUMN")),
		"code": "",
		"is_generated": false,
	}
