class_name MapDefs
extends RefCounted
## Map layouts: the battlefield, the empty Sandbox field and the maps of the generator.
## Rect2 areas are (x0, z0, width, depth).

const IDS := ["eastern_sector_1941", "winter_steppe", "summer_forest", "rasputitsa_1941", "stalingrad_factory", "sandbox_flat", "blueprint"]
## Maps drawn anew from a seed every battle.
const GENERATED := ["eastern_sector_1941", "winter_steppe", "summer_forest", "rasputitsa_1941", "stalingrad_factory", "blueprint"]


static func get_map(id: String, seed_v := 1941) -> Dictionary:
	if id in ["winter_steppe", "summer_forest", "rasputitsa_1941", "stalingrad_factory"]:
		var winter := id == "winter_steppe"
		var rasp := id == "rasputitsa_1941"
		var stal := id == "stalingrad_factory"
		var cfg := MapGenConfig.default_params()
		if stal:
			cfg.merge({
				"size": "MEDIUM", "biome": "AUTUMN", "time": "DAY",
				"cities": 2, "industry": 3, "towns": 2,
				"rivers": "NONE", "hills": "FLAT", "woods": "NONE",
				"seed_suffix": MapCode.increment_suffix("STAL", absi(seed_v)),
			}, true)
		elif rasp:
			cfg.merge({
				"size": "MEDIUM", "biome": "AUTUMN", "time": "DUSK",
				"cities": 0, "industry": 1, "towns": 4,
				"rivers": "NONE", "hills": "SOME", "woods": "SOME",
				"seed_suffix": MapCode.increment_suffix("MUD4", absi(seed_v)),
			}, true)
		else:
			cfg.merge({
				"size": "LARGE" if winter else "MEDIUM", "biome": "WINTER" if winter else "SUMMER",
				"cities": 0, "industry": 0 if winter else 1, "towns": 3 if winter else 5,
				"rivers": "NONE", "hills": "SOME", "woods": "NONE" if winter else "DENSE",
				"seed_suffix": MapCode.increment_suffix("WEST" if winter else "PINE", absi(seed_v)),
			}, true)
		var bp := MapBlueprintGen.generate(cfg)
		if stal:
			bp.map_name = "STALINGRAD"
			var stal_names := ["STALINGRAD TRACTOR WORKS", "RED OCTOBER PLANT", "BARRIKADY WORKS", "MAMAJEV SECTOR", "VOLGA QUAY", "RAILWAY YARD"]
			for si in range(bp.settlements.size()):
				bp.settlements[si]["name"] = stal_names[si % stal_names.size()]
		elif rasp:
			bp.map_name = "RASPUTITSA 1941"
		elif winter:
			bp.map_name = "WINTER STEPPE"
		var layout := BlueprintAdapter.to_layout(bp)
		layout["id"] = id
		layout["name"] = MapCatalog.get_by_id(id)["display_name"]
		layout["seed"] = seed_v
		return layout
	if id == "blueprint":
		var bp := MapBlueprint.active_blueprint
		if bp == null:
			var p := MapGenConfig.default_params()
			p["seed_suffix"] = MapCode.increment_suffix("7L8W", absi(seed_v) % 50000)
			bp = MapBlueprintGen.generate(p, true)
			MapBlueprint.active_blueprint = bp
		return BlueprintAdapter.to_layout(bp)
	if id == "sandbox_flat":
		return _sandbox_flat()
	return WorldPipeline.make_showcase(seed_v, "ukraine_steppe")


## Clean open 600 x 600 m testing field for Sandbox mode (plenty of flat space for custom armies & props).
static func _sandbox_flat() -> Dictionary:
	return {
		"id": "sandbox_flat",
		"name": "Empty Open Field (600 m)",
		"half": 300.0,
		"ridge_x": 260.0,
		"spawn_x": 240.0,
		"lanes": [-80.0, 0.0, 80.0],
		"ravine": [],
		"fields": [Rect2(-240, -240, 480, 480)],
		"woods": [],
		"farms": [],
		"crater_x": Vector2(0, 0),
		"wrecks": [],
		"flags": [["A", Vector2(-120, 0)], ["B", Vector2(0, 0)], ["C", Vector2(120, 0)]],
		"flat_sandbox": true,
	}
