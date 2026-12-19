class_name SmallTownGen
extends RefCounted
## 600x600m map: compact city 400x400m in center with surrounding farmland.
## Grid street layout, residential/commercial zones, industrial sector, railway.
## Symmetric west-east split for fair gameplay.

const MAP_HALF := 300.0
const TOWN_HALF := 200.0

var rng := RandomNumberGenerator.new()
var grid_spacing := 40.0

static func make(seed_v: int) -> Dictionary:
    var g := SmallTownGen.new()
    return g._make(seed_v)

func _make(seed_v: int) -> Dictionary:
    rng.seed = seed_v
    grid_spacing = 35.0 + rng.randf_range(0.0, 10.0)  # Variable street width

    var streets := _generate_street_grid()
    var blocks := _generate_blocks()
    var landmarks := _generate_landmarks()
    var industrial := _generate_industrial_zone()
    var railway := _generate_railway()
    var outskirts := _generate_outskirts()
    var defences := _generate_defences()

    # Mirror the west side
    var all_streets := _mirror_all(streets)
    var all_blocks := _mirror_all(blocks)

    var flags_west := [
        ["A", Vector2(-100.0, -80.0)],   # Church
        ["B", Vector2(-50.0, 0.0)],      # Town hall
    ]
    var flags_east := [
        ["C", Vector2(0.0, 0.0)],        # Central square (neutral)
        ["D", Vector2(50.0, 0.0)],       # Railway station
        ["E", Vector2(100.0, 80.0)]      # Factory
    ]

    return {
        "id": "small_town",
        "kind": "generated",
        "seed": seed_v,
        "name": "Small Town (600x600m)",
        "half": MAP_HALF,
        "town_half": TOWN_HALF,
        "streets": all_streets,
        "blocks": all_blocks,
        "landmarks": landmarks,
        "industrial": industrial,
        "railway": railway,
        "outskirts": outskirts,
        "defences": defences,
        "spawn_north": Vector2(0.0, -280.0),
        "spawn_south": Vector2(0.0, 280.0),
        "flags": flags_west + flags_east,
        "ridge_x_west": 140.0,
        "ridge_x_east": -140.0,
    }

func _generate_street_grid() -> Array:
    var streets: Array = []
    var grid_x := 0

    # Main north-south streets
    for offset in [-2.0, 0.0, 2.0]:
        streets.append({
            "start": Vector2(offset * grid_spacing, -MAP_HALF),
            "end": Vector2(offset * grid_spacing, MAP_HALF),
            "width": grid_spacing
        })

    # Main east-west streets (town center)
    for offset in [-1.0, 0.0, 1.0]:
        streets.append({
            "start": Vector2(-MAP_HALF, offset * grid_spacing),
            "end": Vector2(MAP_HALF, offset * grid_spacing),
            "width": grid_spacing * 0.75
        })

    return streets

func _generate_blocks() -> Array:
    var blocks: Array = []

    # Generate building blocks in grid
    var x_coords := [-140.0, -80.0, -20.0, 20.0, 80.0, 140.0]
    var z_coords := [-140.0, -80.0, -20.0, 20.0, 80.0, 140.0]

    for i in range(x_coords.size() - 1):
        for j in range(z_coords.size() - 1):
            var center_x: float = (float(x_coords[i]) + float(x_coords[i + 1])) * 0.5
            var center_z: float = (float(z_coords[j]) + float(z_coords[j + 1])) * 0.5

            var building_type := _get_building_type(center_x, center_z)

            blocks.append({
                "type": building_type,
                "center": Vector2(center_x, center_z),
                "size": grid_spacing * 0.85,
                "height": rng.randf_range(3.0, 12.0),
                "roof": ["gable", "hipped", "mansard", "flat"][rng.randi_range(0, 3)]
            })

    return blocks

func _get_building_type(x: float, z: float) -> String:
    # Determine building type based on position
    if abs(x) < 40.0 and abs(z) < 40.0:
        return "church"  # Central square
    elif abs(z) < 20.0:
        return "commercial"  # Main street
    elif x > 0:
        return "industrial"  # East side
    else:
        return "residential"  # West side (more residential)

func _generate_landmarks() -> Array:
    var landmarks: Array = []

    # Church in center (west-east symmetric)
    landmarks.append({
        "type": "church",
        "position": Vector2(0.0, 5.0),
        "height": 25.0,
        "tower": true
    })

    # Town hall
    landmarks.append({
        "type": "town_hall",
        "position": Vector2(-50.0, 0.0),
        "height": 15.0
    })

    # School
    landmarks.append({
        "type": "school",
        "position": Vector2(80.0, 60.0),
        "height": 12.0
    })

    # Park/Plaza
    landmarks.append({
        "type": "plaza",
        "position": Vector2(0.0, -20.0),
        "radius": 15.0
    })

    return landmarks

func _generate_industrial_zone() -> Array:
    # Eastern industrial zone
    var industrial: Array = []

    industrial.append({
        "type": "factory",
        "position": Vector2(150.0, 80.0),
        "size": 40.0,
        "height": 25.0
    })

    industrial.append({
        "type": "warehouse",
        "position": Vector2(180.0, 0.0),
        "size": 30.0,
        "height": 18.0
    })

    industrial.append({
        "type": "chimney",
        "position": Vector2(120.0, -60.0),
        "height": 40.0,
        "smoke": true
    })

    return industrial

func _generate_railway() -> Array:
    # Railway tracks from north to south through center
    return [{
        "type": "railway",
        "track_start": Vector2(0.0, -MAP_HALF),
        "track_end": Vector2(0.0, MAP_HALF),
        "station": Vector2(0.0, 0.0),
        "platforms": [
            {"side": "west", "start_z": -20.0, "end_z": 20.0},
            {"side": "east", "start_z": -20.0, "end_z": 20.0}
        ]
    }]

func _generate_outskirts() -> Array:
    var outskirts: Array = []

    # Fields around the town
    outskirts.append({"type": "field", "rect": Rect2(-400.0, -50.0, 150.0, 40.0)})
    outskirts.append({"type": "field", "rect": Rect2(-150.0, -180.0, 100.0, 40.0)})
    outskirts.append({"type": "field", "rect": Rect2(150.0, -50.0, 150.0, 40.0)})
    outskirts.append({"type": "field", "rect": Rect2(-50.0, 180.0, 100.0, 40.0)})

    # Orchards
    outskirts.append({"type": "orchard", "center": Vector2(-100.0, -160.0), "radius": 30.0})
    outskirts.append({"type": "orchard", "center": Vector2(100.0, -160.0), "radius": 30.0})

    # Woods on eastern edge
    outskirts.append({"type": "woods", "rect": Rect2(250.0, -100.0, 50.0, 200.0)})

    return outskirts

func _generate_defences() -> Array:
    var defences: Array = []

    # Trenches on western ridge
    var ridge_west := 140.0
    var y := -MAP_HALF
    while y < MAP_HALF:
        defences.append({
            "type": "trench",
            "start": Vector2(ridge_west, y),
            "end": Vector2(ridge_west, y + rng.randf_range(20.0, 50.0)),
            "sandbags": true
        })
        y += rng.randf_range(40.0, 80.0)

    # Trenches on eastern ridge (mirror)
    var ridge_east := -140.0
    y = -MAP_HALF
    while y < MAP_HALF:
        defences.append({
            "type": "trench",
            "start": Vector2(ridge_east, y),
            "end": Vector2(ridge_east, y + rng.randf_range(20.0, 50.0)),
            "sandbags": true
        })
        y += rng.randf_range(40.0, 80.0)

    return defences

func _mirror_all(array: Array) -> Array:
    var mirrored := []
    for item in array:
        if typeof(item) == TYPE_DICTIONARY:
            mirrored.append(_mirror_dict(item))
        else:
            mirrored.append(item)
    return mirrored + mirrored

func _mirror_dict(item: Dictionary) -> Dictionary:
    var m := item.duplicate(true)
    if m.has("center"):
        m["center"] = Vector2(-m["center"].x, m["center"].y)
    if m.has("position"):
        m["position"] = Vector2(-m["position"].x, m["position"].y)
    if m.has("start"):
        m["start"] = Vector2(-m["start"].x, m["start"].y)
    if m.has("end"):
        m["end"] = Vector2(-m["end"].x, m["end"].y)
    return m