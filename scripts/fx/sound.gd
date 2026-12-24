extends Node3D
## The sound of the battle, in space. Field recordings and fallback effects come through SoundBank,
## several of each, never the same one twice running.
##
## A gun has three voices: near, at mid range and far off; what lies around it (fields, trees, houses)
## answers with its own echo, and beyond 130 m the bang comes after the flash.
## Soldiers rustle: cloth, straps, kit and boots on whatever they walk on, near the middle of the view.
## Birds, wind, rain and farm animals are AmbienceController's.

const NEAR := 95.0
const MID := 270.0
## Which set of recordings a weapon uses, by its name in weapons.json.
const SETS := {"Kar98k": "kar98k", "Kar98k ZF39": "kar98k", "Mosin-Nagant 91/30": "mosin", "Mosin 91/30 PU": "mosin", "SVT-40": "svt40",
	"MG 34": "mg34", "MG 37(t)": "mg34", "DP-28": "dp28", "DT": "dp28", "MP 40": "mp40", "PPSh-41": "ppsh41"}
const TYPES := {"rifle": "kar98k", "mg": "mg34", "smg": "mp40", "pistol": "pistol", "atr": "atr", "mortar": "mortar"}
const FOLEY_REACH := 48.0  # from the middle of the view
const FOLEY_CAM := 170.0  # higher than this nobody's boots are heard
## Least time between two sounds of one kind, so a platoon marching is a texture, not a hundred voices.
const GAP := {"step": 0.045, "cloth": 0.07, "kit": 0.09, "strap": 0.12, "crawl": 0.10}

var focus: Node3D
var manager: AudioManager
var ambience: AmbienceController
var bank: SoundBank
var battle
## Rises with nearby shooting, falls slowly in quiet.
var combat := 0.0
var heard := {}  # how many of each kind were played, for the tests

var _near: Array = []
var _far: Array = []
var _heavy: Array = []
var _wrecks: Array = []
var _rumble: Array = []
var _echo: Array = []
var _foley: Array = []
var _turn := {}
var _late: Array = []  # [seconds left, player pool, stream, place, db, pitch, distance]: sound on its way
var _gaps := {}
var _crack_cooldown := 0.0


func _ready() -> void:
	manager = AudioManager.new()
	add_child(manager)
	bank = manager.bank
	ambience = manager.ambience
	# The overhead camera sits 78 m from the centre even at normal zoom.
	_near = _pool(28, 49.0, 550.0, 9000.0)
	# Rifle volleys must not steal the attack or decay of an artillery hit.
	_heavy = _pool(12, 56.0, 1550.0, 9000.0)
	_wrecks = _pool(6, 68.0, 1700.0, 9500.0)
	_rumble = _pool(5, 55.0, 720.0, 3200.0)
	_far = _pool(18, 55.0, 1500.0, 4500.0)
	_echo = _pool(6, 40.0, 700.0, 4000.0)
	_foley = _pool(26, 10.0, 260.0, 8000.0)


func _pool(n: int, unit: float, reach: float, cutoff: float) -> Array:
	var out := []
	for i in range(n):
		var p := AudioStreamPlayer3D.new()
		p.unit_size = unit
		p.max_db = 0.0
		p.max_distance = reach
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.attenuation_filter_cutoff_hz = cutoff
		p.bus = "SFX"
		add_child(p)
		out.append(p)
	return out


## Called by the battle once the weather is known.
func setup(b, focus_node: Node3D, hour: String, raining: bool) -> void:
	battle = b
	focus = focus_node
	manager.voices.battle = b
	manager.voices.focus = focus_node
	bank.load_all(["voices/", "foley/", "field/", "guns/", "engine/"])  # no hitch at the first shot
	ambience.start(b, focus_node, hour, raining)


func _process(delta: float) -> void:
	_crack_cooldown -= delta
	combat = maxf(0.0, combat - delta * (0.06 + combat * 0.02))
	for k in _gaps:
		_gaps[k] -= delta
	for i in range(_late.size() - 1, -1, -1):
		_late[i][0] -= delta
		if _late[i][0] <= 0.0:
			var l: Array = _late[i]
			_late.remove_at(i)
			_start(l[1], l[2], l[3], l[4], l[5], l[6])


## How far off a sound is to the ear: across the ground, and higher up everything is further.
func _dist(pos: Vector3) -> float:
	if focus == null:
		return 0.0
	return Vector2(pos.x - focus.global_position.x, pos.z - focus.global_position.z).length() + maxf(0.0, focus.distance - 90.0) * 0.5


func _start(pool: Array, st: AudioStream, pos: Vector3, db: float, pitch: float, distance := -1.0) -> void:
	var id: int = pool[0].get_instance_id()
	var i: int = _turn.get(id, 0)
	# Take a silent player if there is one; otherwise the oldest gives way.
	for k in range(pool.size()):
		if not pool[(i + k) % pool.size()].playing:
			i = (i + k) % pool.size()
			break
	_turn[id] = (i + 1) % pool.size()
	var p: AudioStreamPlayer3D = pool[i]
	p.stream = st
	p.global_position = pos
	p.volume_db = db
	p.pitch_scale = pitch
	if distance >= 0.0:
		var t := clampf(distance / 510.0, 0.0, 1.0)
		p.attenuation_filter_cutoff_hz = 14500.0 * pow(0.12, t)
		p.attenuation_filter_db = lerpf(-5.0, -24.0, t)
	p.play()


func _field_key(key: String) -> String:
	if key.ends_with("_far"):
		if key.begins_with("tank_"):
			return "tank_far"
		if key.begins_with("burst_"):
			return "burst_far"
	for suffix in ["_near", "_mid", "_far"]:
		if key.ends_with(suffix):
			return key.trim_suffix(suffix)
	return key


func _propagate(pool: Array, st: AudioStream, pos: Vector3, db: float, pitch: float, d: float, extra := 0.0) -> void:
	var delay := (minf(1.3, d / 343.0) if d > 130.0 else 0.0) + extra
	if delay <= 0.0:
		_start(pool, st, pos, db, pitch, d)
	elif _late.size() < 96 or pool == _wrecks:
		_late.append([delay, pool, st, pos, db, pitch, d])


func _bang(key: String, pos: Vector3, db: float, d: float, spread := 0.05) -> void:
	var st := bank.pick_stream("field/" + _field_key(key))
	if st == null:
		st = bank.pick_stream("guns/" + key)
	if st == null:
		return
	heard[key] = int(heard.get(key, 0)) + 1
	var pool := _near if d < NEAR else _far
	if key in ["wreck", "cookoff"]:
		pool = _wrecks
	elif key.begins_with("tank_") or key.begins_with("burst_") or key.begins_with("armor_"):
		pool = _heavy
	var pitch := randf_range(1.0 - spread, 1.0 + spread)
	db += randf_range(-1.3, 0.5)
	_propagate(pool, st, pos, db, pitch, d)


# A distant recording under the direct report gives large weapons a low, rolling tail.
func _tail(key: String, pos: Vector3, d: float) -> void:
	if d >= MID or _gaps.get(key, 0.0) > 0.0:
		return
	var st := bank.pick_stream("field/" + key)
	if st != null:
		_gaps[key] = 0.32
		_propagate(_rumble, st, pos, -8.0 - d * 0.025, randf_range(0.91, 0.99), d, 0.105)


func _answer(pos: Vector3, d: float, db: float) -> void:
	if d > MID or _gaps.get("echo", 0.0) > 0.0 or ambience.battle == null:
		return
	_gaps["echo"] = 0.16
	var where: String = {"tree": "wood", "town": "town"}.get(ambience.place_at(pos.x, pos.z), "open")
	var st := bank.pick_stream("guns/echo_" + where)
	if st != null:
		heard["echo_" + where] = int(heard.get("echo_" + where, 0)) + 1
		_propagate(_echo, st, pos, db - 3.0, randf_range(0.94, 1.06), d, 0.085)


func _stir(d: float, how_much: float) -> void:
	combat += how_much * clampf(1.4 - d / 300.0, 0.2, 1.0)
	ambience.on_gunfire(d)


## A small arm fired. `w` is its entry in weapons.json.
func shot(w: Dictionary, pos: Vector3, db := 0.0) -> void:
	var g: String = SETS.get(str(w.get("name", "")), TYPES.get(str(w.get("type", "rifle")), "kar98k"))
	var d := _dist(pos)
	var loud := db - (3.5 if g in ["mg34", "dp28", "mp40", "ppsh41"] else 0.0)
	_bang("%s_%s" % [g, "near" if d < NEAR else ("mid" if d < MID else "far")], pos, loud - (0.0 if d < NEAR else 1.8), d, 0.028)
	if g != "mortar":
		_answer(pos, d, loud - 11.0)
	_stir(d, 0.12)


## A tank gun, by calibre in millimetres.
func cannon(caliber: float, pos: Vector3) -> void:
	var d := _dist(pos)
	var g := "auto" if caliber <= 20.0 else ("mid" if caliber < 60.0 else "big")
	_bang("tank_%s_%s" % [g, "near" if d < MID else "far"], pos, -2.0 if g == "auto" else 2.0, d, 0.035)
	if g == "big":
		_tail("tank_far", pos, d)
	_answer(pos, d, -6.0)
	_stir(d, 1.2)


func explosion(pos: Vector3, big: bool, db := 6.0) -> void:
	var d := _dist(pos)
	_bang("burst_%s_%s" % ["big" if big else "small", "near" if d < MID else "far"], pos, db - (5.0 if big else 8.0), d, 0.045)
	if big:
		_tail("burst_far", pos, d)
	_answer(pos, d, -7.0)
	_stir(d, 1.2)


func armor_hit(pos: Vector3, result: String, caliber: float) -> void:
	var key: String = {"pen": "armor_pierce", "ricochet": "armor_skip"}.get(result, "armor_stop")
	var d := _dist(pos)
	_bang(key, pos, clampf((caliber - 60.0) / 15.0, -4.0, 1.0), d, 0.04)
	_stir(d, 0.35)


func tank_destroyed(pos: Vector3, ammunition: bool) -> void:
	var d := _dist(pos)
	_bang("cookoff" if ammunition else "wreck", pos, 2.5 if ammunition else 0.0, d, 0.03)
	_answer(pos, d, -8.0)
	_stir(d, 1.6)


## A bullet or a stone strikes: "dirt", "wood" or "hard".
func impact(on: String, pos: Vector3, db := -8.0) -> void:
	var d := _dist(pos)
	if d > MID:
		return
	_bang("impact_" + on, pos, db, 0.0, 0.12)
	if randf() < (0.22 if on == "hard" else 0.05) and _gaps.get("ricochet", 0.0) <= 0.0:
		_gaps["ricochet"] = 0.7
		_bang("ricochet", pos, db - 3.0, 0.0, 0.15)


## Single sounds with no far voice: "whistle", "ricochet", or a door kicked in.
func play(kind: String, pos: Vector3, volume_db := 0.0) -> void:
	if kind == "door":
		foley("bodyfall", pos, volume_db)
		_bang("impact_wood", pos, volume_db, 0.0)
	elif _dist(pos) < MID * 1.5:
		_bang(kind, pos, volume_db, 0.0, 0.08)


## A man on the field shouts, if he can get a word in (VoiceCalloutSystem).
func shout(ev: String, who) -> void:
	if manager != null:
		manager.voices.man(ev, who)


## One of these units answers the player.
func answer(ev: String, units: Array) -> void:
	if manager != null:
		manager.voices.answer(ev, units)


func play_ui(event_name: String, db := -6.0) -> void:
	if manager != null:
		manager.play_ui(event_name, db)


## Supersonic snap of a bullet passing close to one of the player's men.
func near_miss(pos: Vector3) -> void:
	if _crack_cooldown > 0.0:
		return
	_crack_cooldown = 0.05
	_bang("crack", pos, -7.0, 0.0, 0.12)


# ---------------------------------------------------------------- the soldier

## Is a man there close enough to be heard moving?
func near_ear(pos: Vector3) -> bool:
	return focus != null and focus.distance < FOLEY_CAM and Vector2(pos.x - focus.global_position.x, pos.z - focus.global_position.z).length() < FOLEY_REACH


## Cloth, kit, boots, bolts, reloads, falls: a pool of its own, so it never takes a voice from the guns.
func foley(kind: String, pos: Vector3, volume_db := 0.0) -> void:
	if not near_ear(pos):
		return
	var group := "step" if kind.begins_with("step_") else ("kit" if kind.begins_with("kit_") else kind)
	if GAP.has(group):
		if _gaps.get(group, 0.0) > 0.0:
			return
		_gaps[group] = GAP[group]
	var st: AudioStream
	if kind in ["bolt", "bolt_de"]:
		st = bank.pick_stream("field/" + kind)
		if st == null:
			st = bank.pick_stream("foley/bolt")
	else:
		st = bank.pick_stream("foley/" + kind)
	if st == null:
		return
	heard[group] = int(heard.get(group, 0)) + 1
	# The view is a man's-eye lens on a table seen from 30 to 170 m: hear what it shows, softer from higher.
	var unit := clampf(focus.distance * 0.42, 8.0, 60.0)
	for p in _foley:
		p.unit_size = unit
	_start(_foley, st, pos, volume_db + 3.0 - maxf(0.0, focus.distance - 30.0) * 0.06 - minf(6.0, combat * 1.5), randf_range(0.9, 1.1))


## One boot: the ground, the wool, and what hangs on the belt.
func footstep(pos: Vector3, speed: float, german: bool, muddy: bool) -> void:
	if not near_ear(pos):
		return
	var db := -13.0 + clampf(speed, 0.5, 5.0) * 1.6
	foley("step_" + ground_at(pos, muddy), pos, db)
	var body := pos + Vector3(0.0, 0.9, 0.0)
	if randf() < 0.45 + 0.12 * speed:
		foley("cloth", body, db)
	if randf() < 0.16 + 0.13 * speed:
		foley("kit_de" if german else "kit_su", body, db - 5.0)
	if randf() < 0.14:
		foley("strap", body, db - 6.0)


func ground_at(pos: Vector3, muddy := false) -> String:
	if battle == null or battle.terrain == null:
		return "dirt"
	var t = battle.terrain
	if t.on_deck(pos.x, pos.z):
		return "wood"
	if battle.river != null and battle.river.water_state_at(pos.x, pos.z) in ["ford", "deep"]:
		return "water"
	if battle.grid != null and battle.grid.room_at(pos) != null:
		return "wood"
	if muddy:
		return "mud"
	if t.zone_map != null:
		match t.zone_map.zone_at(pos.x, pos.z):
			ZoneMap.Zone.ROAD, ZoneMap.Zone.TRENCH, ZoneMap.Zone.MILITARY, ZoneMap.Zone.VILLAGE_CORE: return "dirt"
			ZoneMap.Zone.SWAMP: return "mud"
	elif t.zone_at(pos.x, pos.z) == "":
		return "dirt"
	return "grass"


# ---------------------------------------------------------------- tanks

## Endless sounds of a tank: "diesel", "petrol", "light" or "tracks".
func engine_stream(kind: String) -> AudioStream:
	var st := bank.pick_stream("field/" + kind)
	if st == null:
		st = bank.pick_stream("engine/" + kind)
	if st != null:
		st.loop = true
	return st
