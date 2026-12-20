class_name MapDefs
extends RefCounted
## Map layouts. Every map is mirrored across x = 0, so neither side gets better ground:
## only the western half is listed for pairs, and mirror() adds the eastern twin.
## Rect2 areas are (x0, z0, width, depth).

const IDS := ["village300", "valley500", "ukr_village", "by_forest", "river_crossing", "small_town", "eastern_region", "eastern_sector_1941", "sandbox_flat", "blueprint"]
## Maps drawn anew from a seed every battle.
const GENERATED := ["ukr_village", "by_forest", "river_crossing", "small_town", "eastern_region", "eastern_sector_1941", "blueprint"]


static func get_map(id: String, seed_v := 1941) -> Dictionary:
	if id == "blueprint":
		var bp := MapBlueprint.active_blueprint
		if bp == null:
			var p := MapGenConfig.default_params()
			p["seed_suffix"] = MapCode.increment_suffix("7L8W", absi(seed_v) % 50000)
			bp = MapBlueprintGen.generate(p, true)
			MapBlueprint.active_blueprint = bp
		return BlueprintAdapter.to_layout(bp)
	if id == "valley500":
		return _valley()
	if id == "ukr_village":
		return UkrVillageGen.make(seed_v)
	if id == "by_forest":
		return ByForestGen.make(seed_v)
	if id == "river_crossing":
		return RiverCrossingGen.make(seed_v)
	if id == "small_town":
		return SmallTownGen.make(seed_v)
	if id == "eastern_region":
		return RegionGen.make(seed_v)
	if id == "eastern_sector_1941":
		return WorldPipeline.make_showcase(seed_v, "ukraine_steppe")
	if id == "sandbox_flat":
		return _sandbox_flat()
	return _village()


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


## "Hill village": the original 300 x 300 m map.
static func _village() -> Dictionary:
	return {
		"id": "village300",
		"name": "Hill village (300 m)",
		"half": 150.0,
		"ridge_x": 95.0,
		"spawn_x": 135.0,
		"lanes": [-45.0, 0.0, 45.0],
		"ravine": [Vector2(-150, -70), Vector2(-105, -78), Vector2(-55, -62), Vector2(0, -74), Vector2(55, -62), Vector2(105, -78), Vector2(150, -70)],
		"fields": [Rect2(-125, 25, 70, 70), Rect2(55, 25, 70, 70), Rect2(-120, -130, 55, 45), Rect2(65, -130, 55, 45)],
		"woods": [Rect2(-60, 60, 50, 80), Rect2(10, 60, 50, 80), Rect2(-147, -22, 24, 44), Rect2(123, -22, 24, 44)],
		"farms": [Vector2(-92, 58), Vector2(92, 58)],
		"crater_x": Vector2(10, 120),
		"wrecks": [Vector3(-62.0, 0.0, 4.0), Vector3(-118.0, 0.0, -4.5), Vector3(62.0, 0.0, 4.0), Vector3(118.0, 0.0, -4.5)],
		# Capture points: letter, position. A and B start German, D and E Soviet, C is open.
		"flags": [["A", Vector2(-80, -105)], ["B", Vector2(-92, 58)], ["C", Vector2(0, 0)], ["D", Vector2(92, 58)], ["E", Vector2(80, -105)]],
	}


## "River valley": 500 x 500 m, built for the long five-flag battle.
## The village holds the centre; two hamlets sit on the northern slopes and two farms
## lie beyond the ravine in the south. Each side starts behind its own ridge.
static func _valley() -> Dictionary:
	return {
		"id": "valley500",
		"name": "River valley (500 m)",
		"half": 250.0,
		"ridge_x": 185.0,
		"spawn_x": 232.0,
		"lanes": [-80.0, 0.0, 80.0],
		"ravine": [Vector2(-250, -52), Vector2(-195, -66), Vector2(-130, -55), Vector2(-65, -72), Vector2(0, -58),
			Vector2(65, -72), Vector2(130, -55), Vector2(195, -66), Vector2(250, -52)],
		"fields": mirror_rects([Rect2(-215, 25, 85, 75), Rect2(-110, -235, 70, 55), Rect2(-62, 55, 40, 45), Rect2(-200, -175, 45, 40)]),
		"woods": [Rect2(-40, 150, 80, 85)] + mirror_rects([Rect2(-246, -45, 28, 90), Rect2(-205, -240, 50, 45), Rect2(-165, 160, 50, 60), Rect2(-60, -150, 35, 45)]),
		"farms": mirror_points([Vector2(-140, -120), Vector2(-95, 125)]),
		"crater_x": Vector2(12, 205),
		"wrecks": mirror_v3([Vector3(-62.0, 0.0, 4.0), Vector3(-128.0, 0.0, -4.5), Vector3(-190.0, 0.0, 4.0)]),
		"flags": [["A", Vector2(-140, -120)], ["B", Vector2(-95, 125)], ["C", Vector2(0, 0)], ["D", Vector2(95, 125)], ["E", Vector2(140, -120)]],
	}


static func mirror_rects(list: Array) -> Array:
	var out: Array = []
	for r in list:
		out.append(r)
		out.append(Rect2(-r.position.x - r.size.x, r.position.y, r.size.x, r.size.y))
	return out


static func mirror_points(list: Array) -> Array:
	var out: Array = []
	for p in list:
		out.append(p)
		out.append(Vector2(-p.x, p.y))
	return out


static func mirror_v3(list: Array) -> Array:
	var out: Array = []
	for p in list:
		out.append(p)
		out.append(Vector3(-p.x, p.y, p.z))
	return out
