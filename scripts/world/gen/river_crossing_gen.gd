class_name RiverCrossingGen
extends RefCounted
## 800x600m map: wide river (80-120m) crossing east-west with 3 strategic bridges.
## Western bank has village ruins, eastern bank has forest and trenches.
## Both sides have defensive positions on their ridges.

const MAP_HALF := 400.0
const RIVER_MIN_X := -350.0
const RIVER_MAX_X := 350.0
const RIVER_WIDTH_MIN := 80.0
const RIVER_WIDTH_MAX := 120.0

var rng := RandomNumberGenerator.new()
var river_center := 0.0
var river_width := 100.0

static func make(seed_v: int) -> Dictionary:
    var g := RiverCrossingGen.new()
    return g._make(seed_v)

func _make(seed_v: int) -> Dictionary:
    rng.seed = seed_v
    river_center = rng.randf_range(-30.0, 30.0)
    river_width = rng.randf_range(RIVER_WIDTH_MIN, RIVER_WIDTH_MAX)

    var river_polygon := _generate_river()
    var bridges := _generate_bridges()
    var trenches_west := _generate_trenches(-1, river_max_y(river_center))
    var trenches_east := _generate_trenches(1, -river_min_y(river_center))
    var village := _generate_village(-river_center - 80.0)
    var woods := _generate_woods()
    var fields := _generate_fields()
    var crater_zones := _generate_crater_zones()

    return {
        "id": "river_crossing",
        "kind": "generated",
        "seed": seed_v,
        "name": "River Crossing (800x600m)",
        "half": MAP_HALF,
        "river_center": river_center,
        "river_width": river_width,
        "river": river_polygon,
        "bridges": bridges,
        "trenches": trenches_west + trenches_east,
        "village": village,
        "woods": woods,
        "fields": fields,
        "craters": crater_zones,
        "spawn_west": Vector2(-350.0, 0.0),
        "spawn_east": Vector2(350.0, 0.0),
        "flags": [
            ["A", Vector2(-200.0, -150.0)],
            ["B", Vector2(-50.0, 0.0)],       # Bridge central
            ["C", Vector2(200.0, 150.0)],
            ["D", Vector2(-300.0, 200.0)],
            ["E", Vector2(300.0, -200.0)]
        ],
        "ridge_x_west": 180.0,
        "ridge_x_east": -180.0,
    }

func _generate_river() -> Array:
    var river: Array = []
    var points: Array = []

    # Generate serpentine river path
    var y := -MAP_HALF
    var width := river_width

    while y < MAP_HALF:
        # River meanders slightly
        var x_offset := river_center + rng.randf_range(-width * 0.5, width * 0.5)
        var curve := rng.randf_range(-1.0, 1.0) * 0.02
        points.append(Vector2(x_offset, y))
        y += rng.randf_range(40.0, 80.0)

    # Create polygon (top and bottom of river)
    for p in points:
        river.append(p + Vector2(-river_width * 0.5, 0))
    points.reverse()
    for p in points:
        river.append(p + Vector2(river_width * 0.5, 0))

    return river

func _generate_bridges() -> Array:
    var bridges: Array = []
    var bridge_positions := [-250.0, 0.0, 250.0]  # North, Central, South

    for i in range(3):
        var x_pos: float = river_center + float(bridge_positions[i])
        var bridge_type: String = ["intact", "damaged", "destroyed"][i]  # Round robin
        var bridge_y := rng.randf_range(-100.0, 100.0)

        bridges.append({
            "position": Vector2(x_pos, bridge_y),
            "type": bridge_type,
            "span": 12.0,  # Width of bridge deck
            "length": 60.0  # Length along river
        })

    return bridges

func _generate_trenches(side: int, start_y: float) -> Array:
    var trenches: Array = []
    var ridge_x := side * 180.0
    var y := start_y

    while (side > 0 and y < MAP_HALF - 50) or (side < 0 and y > -MAP_HALF + 50):
        trenches.append({
            "start": Vector2(ridge_x - 10.0, y),
            "end": Vector2(ridge_x + 10.0, y + rng.randf_range(30.0, 60.0)),
            "type": "sandbags"
        })
        y += rng.randf_range(50.0, 100.0)

    return trenches

func _generate_village(offset_x: float) -> Array:
    var village: Array = []

    # Small ruined village with 8-12 buildings
    for i in range(rng.randi_range(8, 12)):
        var x := offset_x + rng.randf_range(-20.0, 20.0)
        var z := rng.randf_range(-80.0, 80.0)
        var building_type: String = ["ruins", "home", "barn", "shelter"][rng.randi_range(0, 3)]

        village.append({
            "type": building_type,
            "position": Vector2(x, z),
            "radius": rng.randf_range(8.0, 15.0),
            "destroyed": rng.randf() < 0.4
        })

    return village

func _generate_woods() -> Array:
    var woods: Array = []

    # Forest patches on eastern side
    for i in range(3):
        var x := rng.randf_range(250.0, 380.0)
        var z := (i - 1) * 100.0 + rng.randf_range(-30.0, 30.0)
        woods.append({
            "position": Vector2(x, z),
            "radius": rng.randf_range(30.0, 60.0),
            "density": rng.randf_range(0.6, 1.0)
        })

    return woods

func _generate_fields() -> Array:
    return [
        {"type": "field", "rect": Rect2(-400.0, -80.0, 150.0, 40.0)},
        {"type": "field", "rect": Rect2(250.0, -60.0, 150.0, 40.0)},
        {"type": "field", "rect": Rect2(-100.0, 140.0, 200.0, 50.0)},
    ]

func _generate_crater_zones() -> Array:
    # Artillery crater zones
    var craters: Array = []
    for i in range(5):
        var x := rng.randf_range(-300.0, 300.0)
        var z := rng.randf_range(-200.0, 200.0)
        craters.append({
            "center": Vector2(x, z),
            "radius": rng.randf_range(8.0, 15.0),
            "depth": rng.randf_range(1.0, 2.5)
        })
    return craters

func river_max_y(center: float) -> float:
    return MAP_HALF + river_width * 0.5

func river_min_y(center: float) -> float:
    return -MAP_HALF - river_width * 0.5