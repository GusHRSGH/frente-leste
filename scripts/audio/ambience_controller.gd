class_name AmbienceController
extends Node3D
## What the country sounds like where the camera looks. Beds (wind, grass, leaves, river, rain, the
## far front) are mixed by the ground in view, the zoom and gusts that come and go. Over them, single
## sounds are drawn from LIFE: each has its own place, hours, weather and rest, so a skylark hangs
## over a field by day, an owl waits for the dark, and nothing sings where men are shooting.
## Files: tools/audio/field_cuts.py, winter_ambience.py.

const BEDS := {"wind": "bed_wind", "high": "bed_wind_high", "grass": "bed_grass", "leaves": "bed_leaves",
	"river": "bed_river", "rain": "bed_rain", "rain_hard": "bed_rain_hard", "front": "bed_front", "blizzard": "bed_blizzard"}

## place: field, tree, town, water or any. hours: DAWN DAY DUSK NIGHT. calm: seconds without a shot
## nearby before it is heard. rest: seconds before the same kind comes again. up: height above ground.
const LIFE := {
	"bird_skylark": {"place": "field", "hours": ["DAWN", "DAY"], "calm": 14.0, "rest": [18.0, 45.0], "db": -9.0, "up": 35.0},
	"bird_finch": {"place": "tree", "hours": ["DAWN", "DAY"], "calm": 16.0, "rest": [9.0, 26.0], "db": -8.0, "up": 7.0},
	"bird_tit": {"place": "tree", "hours": ["DAWN", "DAY"], "calm": 16.0, "rest": [14.0, 34.0], "db": -10.0, "up": 6.0},
	"bird_cuckoo": {"place": "tree", "hours": ["DAWN", "DAY"], "calm": 25.0, "rest": [55.0, 140.0], "db": -9.0, "up": 9.0, "far": true},
	"bird_woodpecker": {"place": "tree", "hours": ["DAWN", "DAY"], "calm": 20.0, "rest": [30.0, 80.0], "db": -5.0, "up": 8.0},
	"bird_nightingale": {"place": "tree", "hours": ["DAWN", "DUSK", "NIGHT"], "calm": 20.0, "rest": [14.0, 34.0], "db": -8.0, "up": 4.0},
	"bird_owl": {"place": "tree", "hours": ["NIGHT"], "calm": 20.0, "rest": [35.0, 90.0], "db": -8.0, "up": 9.0, "far": true},
	"bird_sparrow": {"place": "town", "hours": ["DAWN", "DAY"], "calm": 10.0, "rest": [7.0, 20.0], "db": -9.0, "up": 4.0},
	"bird_swallow": {"place": "town", "hours": ["DAWN", "DAY", "DUSK"], "calm": 12.0, "rest": [12.0, 32.0], "db": -10.0, "up": 14.0},
	"crow": {"place": "any", "hours": ["DAWN", "DAY", "DUSK"], "calm": 6.0, "rest": [28.0, 80.0], "db": -8.0, "up": 16.0, "wet": true, "far": true},
	"rooster": {"place": "town", "hours": ["DAWN", "DAY"], "calm": 12.0, "rest": [70.0, 190.0], "db": -7.0, "up": 1.0, "far": true},
	"hen": {"place": "town", "hours": ["DAWN", "DAY"], "calm": 8.0, "rest": [16.0, 42.0], "db": -13.0, "up": 0.5},
	"dog": {"place": "town", "hours": ["DAWN", "DAY", "DUSK", "NIGHT"], "calm": 0.0, "rest": [28.0, 85.0], "db": -8.0, "up": 0.6, "wet": true, "far": true},
	"cow": {"place": "town", "hours": ["DAWN", "DAY", "DUSK"], "calm": 6.0, "rest": [50.0, 130.0], "db": -9.0, "up": 1.2, "wet": true, "far": true},
	"fly": {"place": "field", "hours": ["DAY"], "calm": 5.0, "rest": [35.0, 95.0], "db": -17.0, "up": 1.5, "near": true},
	"creak": {"place": "tree", "hours": [], "calm": 0.0, "rest": [22.0, 60.0], "db": -11.0, "up": 4.0, "wet": true, "wind": 0.45},
	"shutter": {"place": "town", "hours": [], "calm": 0.0, "rest": [30.0, 80.0], "db": -9.0, "up": 1.5, "wet": true, "wind": 0.5},
	"drip": {"place": "town", "hours": [], "calm": 0.0, "rest": [2.0, 7.0], "db": -12.0, "up": 1.0, "wet": true, "rain": true},
	"gust": {"place": "any", "hours": [], "calm": 0.0, "rest": [14.0, 40.0], "db": -9.0, "up": 6.0, "wet": true, "wind": 0.55},
	"thunder": {"place": "any", "hours": [], "calm": 0.0, "rest": [35.0, 100.0], "db": -3.0, "up": 60.0, "wet": true, "rain": true, "far": true, "storm": true},
	"plane": {"place": "any", "hours": ["DAWN", "DAY", "DUSK"], "calm": 0.0, "rest": [170.0, 380.0], "db": -8.0, "up": 80.0},
	"far_gun": {"place": "any", "hours": [], "calm": 0.0, "rest": [12.0, 48.0], "db": -17.0, "up": 5.0, "wet": true, "flat": true},
	"far_blast": {"place": "any", "hours": [], "calm": 0.0, "rest": [25.0, 80.0], "db": -18.0, "up": 5.0, "wet": true, "flat": true},
	"far_burst": {"place": "any", "hours": [], "calm": 0.0, "rest": [20.0, 70.0], "db": -23.0, "up": 5.0, "wet": true, "flat": true},
}

## On the snow the larks, cuckoos, swallows and flies are gone. These are what is left, and these come with it.
const WINTER_KEEPS := ["bird_owl", "crow", "dog", "creak", "shutter", "gust", "plane", "far_gun", "far_blast", "far_burst"]
const WINTER_LIFE := {
	"winter_crows": {"place": "any", "hours": ["DAWN", "DAY", "DUSK"], "calm": 8.0, "rest": [40.0, 110.0], "db": -9.0, "up": 14.0, "wet": true, "far": true},
	"winter_dogs": {"place": "any", "hours": ["DAWN", "DAY", "DUSK", "NIGHT"], "calm": 5.0, "rest": [60.0, 150.0], "db": -13.0, "up": 1.0, "wet": true, "far": true},
	"winter_pine": {"place": "tree", "hours": [], "calm": 0.0, "rest": [12.0, 34.0], "db": -9.0, "up": 5.0, "wet": true},
}

# Leave space for short transients without changing the player's ambience slider.
const DUCK_DB := 6.0
var _duck_db := 0.0

var bank: SoundBank
var battle
var focus: Node3D
var hour := "DAY"
var raining := false
var winter := false
var life: Dictionary = LIFE
## Share of the view that is open ground, trees, houses and water, 0..1.
var place := {"field": 1.0, "tree": 0.0, "town": 0.0, "water": 0.0}
var gust := 0.4
var quiet := 30.0  # seconds since the last shot near the view
var battle_heat := 0.0  # 0..1 intensity of nearby fighting driving distant front rumble
var heard := {}  # how many times each sound was played, for the tests

var _beds := {}
var _weather_db := {}
var _spots: Array = []
var _flat: Array = []
var _spots_of := {"field": [], "tree": [], "town": [], "water": []}  # points of each kind in view
var _rest := {}
var _next := 1.5
var _look := 0.0
var _clock := 0.0
var _noise := FastNoiseLite.new()
var _fire: AudioStreamPlayer3D


func setup(sound_bank: SoundBank) -> void:
	bank = sound_bank


func start(battle_node, focus_node: Node3D, hour_key: String, rain: bool) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # the battle opens paused, for deployment: the country does not hold its breath
	battle = battle_node
	focus = focus_node
	hour = hour_key if hour_key in ["DAWN", "DAY", "DUSK", "NIGHT"] else "DAY"
	raining = rain
	winter = battle != null and battle.terrain != null and battle.terrain.blueprint != null and str(battle.terrain.blueprint.params.get("biome", "")) == "WINTER"
	if winter:
		life = {}
		for k in WINTER_KEEPS:
			life[k] = LIFE[k]
		life.merge(WINTER_LIFE)
	_noise.seed = randi()
	_noise.frequency = 1.0
	_clock = randf() * 1000.0
	for k in BEDS:
		if (k == "rain" or k == "rain_hard") and not rain:
			continue
		if (k == "blizzard") != winter and k in ["blizzard", "grass", "leaves"]:
			continue
		var st := bank.pick_stream("ambience/" + BEDS[k])
		if st == null:
			continue
		st.loop = true
		var p := AudioStreamPlayer.new()
		p.stream = st
		p.bus = "Ambient"
		p.volume_db = -60.0
		add_child(p)
		p.play(randf() * st.get_length())  # no two battles begin on the same breath
		_beds[k] = p
	for i in range(7):
		var s := AudioStreamPlayer3D.new()
		s.bus = "Ambient"
		s.max_distance = 1500.0
		s.attenuation_filter_cutoff_hz = 7000.0
		add_child(s)
		_spots.append(s)
	for i in range(2):
		var f := AudioStreamPlayer.new()
		f.bus = "Ambient"
		add_child(f)
		_flat.append(f)
	_fire = AudioStreamPlayer3D.new()
	_fire.bus = "Ambient"
	_fire.max_distance = 700.0
	_fire.stream = bank.pick_stream("ambience/bed_fire")
	if _fire.stream != null:
		_fire.stream.loop = true
	add_child(_fire)
	for k in life:
		_rest[k] = randf_range(0.0, float(life[k]["rest"][0]) * 0.7)


## A shot or a blast went off `d` metres from the middle of the view.
func on_gunfire(d: float) -> void:
	if focus == null or d > 260.0:
		return
	battle_heat = clampf(battle_heat + clampf(1.0 - d / 260.0, 0.08, 0.35), 0.0, 1.0)
	if quiet > 25.0 and not raining and (place["tree"] > 0.15 or place["field"] > 0.4) and hour != "NIGHT":
		_sing("wings", {"place": "tree" if not _spots_of["tree"].is_empty() else "field", "db": -7.0, "up": 6.0})
	if quiet > 8.0 and place["town"] > 0.1 and _rest.has("dog"):
		_rest["dog"] = minf(_rest["dog"], randf_range(0.8, 3.0))  # the village dogs answer
	# Keep distant Eastern Front artillery & MG fire responsive when the sector heats up
	if battle_heat > 0.45:
		_rest["far_blast"] = minf(float(_rest.get("far_blast", 20.0)), randf_range(6.0, 18.0))
		_rest["far_burst"] = minf(float(_rest.get("far_burst", 20.0)), randf_range(5.0, 16.0))
	quiet = 0.0


## Which kind of ground this is, for the ambience and for the echo of a shot.
func place_at(x: float, z: float) -> String:
	if battle == null or battle.terrain == null:
		return "field"
	var t = battle.terrain
	if battle.river != null and battle.river.water_state_at(x, z) in ["ford", "deep"]:
		return "water"
	if t.zone_map != null:
		match t.zone_map.zone_at(x, z):
			ZoneMap.Zone.GROVE, ZoneMap.Zone.FOREST: return "tree"
			ZoneMap.Zone.VILLAGE_CORE, ZoneMap.Zone.PERIPHERY, ZoneMap.Zone.FARMSTEAD: return "town"
			ZoneMap.Zone.SWAMP: return "water"
		return "field"
	if t.zone_at(x, z) in ["wood", "thicket", "orchard"]:
		return "tree"
	if battle.structures != null and battle.structures.building_at(Vector3(x, 0.0, z)) != null:
		return "town"
	return "field"


func _look_round() -> void:
	var r: float = clampf(focus.distance * 0.55, 30.0, 170.0)
	var n := {"field": 0.0, "tree": 0.0, "town": 0.0, "water": 0.0}
	for k in _spots_of:
		_spots_of[k].clear()
	var turn := randf() * TAU
	var half: float = battle.terrain.HALF - 4.0
	for i in range(24):
		var d := r * sqrt((i + 0.5) / 24.0)
		var a := turn + i * 2.399963
		var p := Vector3(clampf(focus.global_position.x + cos(a) * d, -half, half), 0.0, clampf(focus.global_position.z + sin(a) * d, -half, half))
		var k := place_at(p.x, p.z)
		n[k] += 1.0 / 24.0
		_spots_of[k].append(p)
	for k in place:
		place[k] = lerpf(place[k], n[k], 0.45)


func _process(delta: float) -> void:
	if focus == null:
		return
	_clock += delta
	quiet += delta
	battle_heat = move_toward(battle_heat, 0.0, delta * 0.025)
	var firing := quiet < 0.65
	_duck_db = lerpf(_duck_db, DUCK_DB if firing else 0.0, 1.0 - exp(-delta * (18.0 if firing else 1.5)))
	_look -= delta
	if _look <= 0.0:
		_look = 0.6
		_look_round()
		_tend_fire()
	var zoom := clampf((focus.distance - 30.0) / 420.0, 0.0, 1.0)
	# Two slow winds over each other: lulls, long breaths and now and then a hard gust.
	var g := 0.45 + 0.55 * _noise.get_noise_1d(_clock * 0.045) + 0.35 * _noise.get_noise_1d(_clock * 0.17 + 400.0)
	gust = clampf(g + (0.22 if raining else (-0.18 if hour in ["DAWN", "NIGHT"] else 0.0)), 0.03, 1.0)
	var low := 1.0 - 0.85 * sqrt(zoom)
	_mix("wind", -21.0, 0.25 + 0.75 * gust, delta)
	_mix("high", -20.0, zoom * (0.4 + 0.6 * gust) + 0.12 * gust, delta)
	_mix("grass", -23.0, clampf(place["field"] * 1.2, 0.0, 1.0) * low * (0.10 + 0.90 * gust * gust), delta)
	_mix("leaves", -20.0, clampf(place["tree"] * 1.8, 0.0, 1.0) * low * (0.15 + 0.85 * gust), delta)
	_mix("river", -20.0, clampf(place["water"] * 5.0, 0.0, 1.0) * low, delta)
	_mix("blizzard", -19.0, 0.25 + 0.75 * gust, delta)
	_mix("front", -25.0, 0.6 + 0.4 * _noise.get_noise_1d(_clock * 0.03 + 900.0), delta)
	if raining:
		var hard := clampf(0.5 + 1.1 * _noise.get_noise_1d(_clock * 0.02 + 70.0), 0.0, 1.0)
		_mix("rain", -17.0, 1.0 - hard * 0.6, delta)
		_mix("rain_hard", -17.0, hard, delta)
	for k in _rest:
		_rest[k] -= delta
	_next -= delta
	if _next <= 0.0 and quiet > 1.2:
		# Dawn is crowded, midday drowsy, night nearly empty.
		_next = randf_range(0.7, 2.6) * {"DAWN": 0.7, "DAY": 1.0, "DUSK": 1.3, "NIGHT": 2.2}[hour]
		var kinds := fitting()
		if not kinds.is_empty():
			var k: String = kinds.pick_random()
			_sing(k, life[k])


## The sounds that make sense here and now.
func fitting() -> Array:
	var out := []
	for k in life:
		var e: Dictionary = life[k]
		if _rest[k] > 0.0 or quiet < float(e["calm"]) or gust < float(e.get("wind", 0.0)):
			continue
		if not e["hours"].is_empty() and not hour in e["hours"]:
			continue
		if raining and not e.get("wet", false) or not raining and e.get("rain", false):
			continue
		if e.get("storm", false):
			continue  # it follows the lightning
		if e.get("near", false) and focus.distance > 90.0:
			continue
		if e["place"] != "any" and _spots_of[e["place"]].is_empty():
			continue
		out.append(k)
	return out


## Lightning was seen: the thunder follows once the sound has come the way.
func storm(after: float) -> void:
	await get_tree().create_timer(after, false).timeout
	if is_inside_tree() and focus != null and is_instance_valid(focus):
		_sing("thunder", life["thunder"])


func _sing(kind: String, e: Dictionary) -> void:
	var st := bank.pick_stream("ambience/" + kind)
	if st == null:
		return
	if e.has("rest"):
		_rest[kind] = randf_range(e["rest"][0], e["rest"][1]) + st.get_length()
	var db: float = float(e["db"]) + randf_range(-4.0, 2.0) - _duck_db
	if e.get("flat", false):
		for p in _flat:
			if not p.playing:
				p.stream = st
				p.volume_db = db
				p.pitch_scale = randf_range(0.8, 1.12)
				p.play()
				heard[kind] = int(heard.get(kind, 0)) + 1
				return
		return
	for p in _spots:
		if p.playing:
			continue
		var at := focus.global_position
		if e["place"] == "any":
			var a := randf() * TAU
			at += Vector3(cos(a), 0.0, sin(a)) * randf_range(40.0, 160.0)
		else:
			at = _spots_of[e["place"]].pick_random()
		if e.get("far", false) and randf() < 0.7:
			at += (at - focus.global_position).normalized() * randf_range(60.0, 220.0)
		p.global_position = Vector3(at.x, focus.global_position.y + float(e["up"]), at.z)
		# From higher up they are smaller, but the country never goes dead.
		p.unit_size = clampf(focus.distance * 0.75, 22.0, 260.0)
		p.stream = st
		p.volume_db = db - 9.0 * sqrt(clampf((focus.distance - 30.0) / 600.0, 0.0, 1.0))
		p.pitch_scale = randf_range(0.93, 1.07)
		p.play()
		heard[kind] = int(heard.get(kind, 0)) + 1
		return


## The nearest burning house crackles.
func _tend_fire() -> void:
	var best := 220.0
	var at := Vector3.INF
	if battle.structures != null:
		for b in battle.structures._burning:
			var c: Vector3 = b.centre()
			var d: float = c.distance_to(focus.global_position)
			if d < best:
				best = d
				at = c
	if at == Vector3.INF:
		_fire.stop()
		return
	_fire.global_position = at
	_fire.volume_db = -6.0 - _duck_db
	_fire.unit_size = clampf(focus.distance * 0.5, 14.0, 120.0)
	if _fire.stream != null and not _fire.playing:
		_fire.play(randf() * _fire.stream.get_length())


func _mix(bed: String, db: float, share: float, delta: float) -> void:
	var p: AudioStreamPlayer = _beds.get(bed)
	if p != null:
		# Smooth weather independently so the combat envelope takes effect immediately.
		var target := db + linear_to_db(clampf(share, 0.002, 1.0))
		_weather_db[bed] = lerpf(_weather_db.get(bed, -60.0), target, 1.0 - exp(-delta * 1.6))
		p.volume_db = _weather_db[bed] - _duck_db


func level(bed: String) -> float:
	return _beds[bed].volume_db if _beds.has(bed) else -80.0
