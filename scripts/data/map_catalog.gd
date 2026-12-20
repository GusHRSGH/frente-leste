class_name MapCatalog
extends RefCounted
## Single source of truth for all playable and upcoming maps in Frente Leste 1941.
## Used by CHOOSE A MAP, MATCH RULES & DEPLOYMENT, MapGeneratorModal and battle setup.
## Eliminates all duplicated hardcoded map lists and language mismatches across menus.

const STATUS_AVAILABLE := "AVAILABLE"
const STATUS_COMING_SOON := "COMING_SOON"

const ENTRIES: Array[Dictionary] = [
	{
		"id": "eastern_sector_1941",
		"display_name": "EASTERN SECTOR 1941",
		"subtitle": "Flagship 1.2 km Eastern Front battlefield: river watershed, TRELLIS 2 villages, continuous fields & autumn hedgerows.",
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
		"id": "map_gen",
		"display_name": "MAP GENERATOR",
		"subtitle": "A map made for this match. Its size, season, towns, rivers and hills are yours.",
		"size_m": 0,
		"biome": "CUSTOM",
		"default_weather": 1,
		"preset_config": {"mode": "capture"},
		"status": STATUS_COMING_SOON,
		"show_in_choose_map": true,
		"column": 0,
		"is_generator": true,
	},
	{
		"id": "ukr_village",
		"display_name": "EASTERN FRONT VILLAGE",
		"subtitle": "Ukrainian collective farm, dirt roads, orchard hedgerows and thatched khatas.",
		"size_m": 600,
		"biome": "AUTUMN RURAL",
		"default_weather": 1,
		"preset_config": {"mode": "capture"},
		"status": STATUS_COMING_SOON,
		"show_in_choose_map": true,
		"column": 0,
		"is_generator": false,
	},
	{
		"id": "river_crossing",
		"display_name": "RIVER CROSSING",
		"subtitle": "Wide eastern river, contested timber bridge and entrenched opposite banks.",
		"size_m": 640,
		"biome": "RIVER BASIN",
		"default_weather": 1,
		"preset_config": {"mode": "capture"},
		"status": STATUS_COMING_SOON,
		"show_in_choose_map": true,
		"column": 0,
		"is_generator": false,
	},
	{
		"id": "small_town",
		"display_name": "SMALL TOWN",
		"subtitle": "Crossroads market square, brick buildings and dense urban street fighting.",
		"size_m": 600,
		"biome": "URBAN CROSSROADS",
		"default_weather": 1,
		"preset_config": {"mode": "capture"},
		"status": STATUS_COMING_SOON,
		"show_in_choose_map": true,
		"column": 0,
		"is_generator": false,
	},
	{
		"id": "village300",
		"display_name": "HILL VILLAGE 300M",
		"subtitle": "Compact frontline hamlet with rapid platoon clashes across open ridges.",
		"size_m": 300,
		"biome": "AUTUMN HILLS",
		"default_weather": 1,
		"preset_config": {"mode": "platoon"},
		"status": STATUS_COMING_SOON,
		"show_in_choose_map": true,
		"column": 0,
		"is_generator": false,
	},
	{
		"id": "by_forest",
		"display_name": "BELARUSIAN FOREST",
		"subtitle": "Dense pine and birch groves, ambush clearings and muddy forest tracks.",
		"size_m": 520,
		"biome": "PINE FOREST",
		"default_weather": 2,
		"preset_config": {"mode": "capture"},
		"status": STATUS_COMING_SOON,
		"show_in_choose_map": true,
		"column": 1,
		"is_generator": false,
	},
	{
		"id": "eastern_region",
		"display_name": "OPERATIONAL REGION 1600M",
		"subtitle": "Giant multi-district city and surrounding rural farmland on an operational scale.",
		"size_m": 1600,
		"biome": "OPERATIONAL REGION",
		"default_weather": 1,
		"preset_config": {"mode": "capture"},
		"status": STATUS_COMING_SOON,
		"show_in_choose_map": true,
		"column": 1,
		"is_generator": false,
	},
	{
		"id": "valley500",
		"display_name": "RIVER VALLEY 500M",
		"subtitle": "Symmetrical five-flag valley with central village, northern hamlets and ravine.",
		"size_m": 500,
		"biome": "VALLEY",
		"default_weather": 1,
		"preset_config": {"mode": "capture"},
		"status": STATUS_COMING_SOON,
		"show_in_choose_map": true,
		"column": 1,
		"is_generator": false,
	},
	{
		"id": "soviet_city",
		"display_name": "SOVIET CITY",
		"subtitle": "Industrial district, rail yard and multi-storey apartment blocks.",
		"size_m": 800,
		"biome": "INDUSTRIAL URBAN",
		"default_weather": 2,
		"preset_config": {"mode": "capture"},
		"status": STATUS_COMING_SOON,
		"show_in_choose_map": true,
		"column": 1,
		"is_generator": false,
	},
	{
		"id": "winter_steppe",
		"display_name": "WINTER STEPPE",
		"subtitle": "Snow-covered expanse, frozen creeks and wind-swept ridges.",
		"size_m": 800,
		"biome": "WINTER",
		"default_weather": 2,
		"preset_config": {"mode": "capture"},
		"status": STATUS_COMING_SOON,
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
			sz_m = int(roundf(float(bp.half) * 2.0))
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
