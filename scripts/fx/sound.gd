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
const SETS := {"Kar98k": "kar98k", "Kar98k ZF39": "kar98k", "Gewehr 43": "svt40", "Mosin-Nagant 91/30": "mosin", "Mosin 91/30 PU": "mosin", "Mosin 91/30 PE": "mosin", "SVT-40": "svt40",
	"MG 34": "mg34", "MG 42": "mg34", "MG 37(t)": "mg34", "DP-28": "dp28", "DT": "dp28", "MP 40": "mp40", "StG 44": "mp40", "PPSh-41": "ppsh41", "PPD-40": "ppsh41", "PPS-43": "ppsh41",
	"PTRS-41": "atr", "Panzerfaust 30": "mortar", "8 cm GrW 34": "mortar", "82-PM-37": "mortar"}
const TYPES := {"rifle": "kar98k", "mg": "mg34", "smg": "mp40", "pistol": "pistol", "atr": "atr", "mortar": "mortar"}
const AUTO := ["mg34", "dp28", "mp40", "ppsh41"]
const ARMS_DB := 7.0  # over the rest of the battle; the takes are made by tools/audio/dress_guns.py
const ROLL_DB := -13.0
const FOLEY_REACH := 48.0  # from the middle of the view
const FOLEY_CAM := 170.0  # higher than this nobody's boots are heard
## Least time between two sounds of one kind, so a platoon marching is a texture, not a hundred voices.
const GAP := {"step": 0.065, "cloth": 0.12, "kit": 0.15, "strap": 0.18, "crawl": 0.18, "pain": 0.45, "effort": 0.6, "breath": 0.5,
	"scream": 1.0, "moan": 2.4, "warcry": 5.0}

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
var _bursts := {}  # gun and place -> [seconds since its last round, place, db, distance, rounds]
var _foley: Array = []
var _treads: Array = []
var _cries: Array = []
var _deaf := 0.0  # a shell just burst beside the view: the ears close, then open again
var _ears: AudioEffectLowPassFilter
var _turn := {}
var _late: Array = []  # [seconds left, player pool, stream, place, db, pitch, distance, bus, cap]
var _rng := RandomNumberGenerator.new()
var _gaps := {}
var _crack_cooldown := 0.0
var _afar := 12.0  # seconds until men are heard shouting somewhere off in the fight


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
	_rumble = _pool(16, 55.0, 900.0, 9000.0)
	_far = _pool(18, 55.0, 1500.0, 3200.0)
	_echo = _pool(10, 40.0, 700.0, 3400.0)
	_foley = _pool(26, 10.0, 260.0, 8000.0)
	_treads = _pool(10, 38.0, 210.0, 6200.0)
	_cries = _pool(4, 40.0, 420.0, 9000.0)
	var sfx := AudioServer.get_bus_index("SFX")
	for i in AudioServer.get_bus_effect_count(sfx):
		if AudioServer.get_bus_effect(sfx, i) is AudioEffectLowPassFilter:
			_ears = AudioServer.get_bus_effect(sfx, i)
	if _ears == null and sfx >= 0:
		_ears = AudioEffectLowPassFilter.new()
		_ears.resonance = 0.35
		AudioServer.add_bus_effect(sfx, _ears, 0)
	_hear(0.0)


func _exit_tree() -> void:
	_hear(0.0)


## 0 = normal hearing, 1 = everything dull and far away.
func _hear(dull: float) -> void:
	_deaf = dull
	var sfx := AudioServer.get_bus_index("SFX")
	if _ears == null or sfx < 0:
		return
	for i in AudioServer.get_bus_effect_count(sfx):
		if AudioServer.get_bus_effect(sfx, i) == _ears and AudioServer.is_bus_effect_enabled(sfx, i) != (dull > 0.0):
			AudioServer.set_bus_effect_enabled(sfx, i, dull > 0.0)
	_ears.cutoff_hz = 19000.0 * pow(0.06, clampf(dull, 0.0, 1.0))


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
	bank.load_all(["voices/", "foley/", "field/", "guns/", "ui/"])  # no hitch at the first shot or click
	ambience.start(b, focus_node, hour, raining)


func _process(delta: float) -> void:
	_crack_cooldown -= delta
	combat = maxf(0.0, combat - delta * (0.06 + combat * 0.02))
	if _deaf > 0.0:
		_hear(maxf(0.0, _deaf - delta * 0.55))
	_feet *= exp(-delta / 1.2)
	for k in _bursts.keys():
		var u: Array = _bursts[k]
		u[0] += delta
		if u[0] > 0.2:  # that was the last round of the burst
			_bursts.erase(k)
			_roll(u[1], u[2], u[3])
	_run_crowd(delta)
	for k in _gaps:
		_gaps[k] -= delta
	for i in range(_late.size() - 1, -1, -1):
		_late[i][0] -= delta
		if _late[i][0] <= 0.0:
			var l: Array = _late[i]
			_late.remove_at(i)
			_start(l[1], l[2], l[3], l[4], l[5], l[6], l[7], l[8])
	_afar -= delta
	if _afar <= 0.0:
		_afar = _rng.randf_range(9.0, 24.0)
		_shouts_afar()


## Too far to make out a word: men of a fight beyond the view.
func _shouts_afar() -> void:
	if battle == null or battle.background or focus == null or combat < 0.5:
		return
	var there: Array = battle.soldiers.filter(func(s): return is_instance_valid(s) and s.is_active() and s.suppression > 10.0 \
		and _dist(s.global_position) > 65.0 and _dist(s.global_position) < 240.0)
	var st := bank.pick_stream("ambience/far_shouts")
	if st != null and not there.is_empty():
		var at: Vector3 = there[_rng.randi() % there.size()].global_position
		_start(_far, st, at, -4.0, _rng.randf_range(0.94, 1.05), _dist(at))


## How far off a sound is to the ear: across the ground, and higher up everything is further.
func _dist(pos: Vector3) -> float:
	if focus == null:
		return 0.0
	return Vector2(pos.x - focus.global_position.x, pos.z - focus.global_position.z).length() + maxf(0.0, focus.distance - 90.0) * 0.5


## `cap`: how loud it may be at the very ear. Near the camera every player reaches its cap, so sounds that share one
## (0) come out equally loud there, an echo as loud as its shot. Small arms give each layer its own.
func _start(pool: Array, st: AudioStream, pos: Vector3, db: float, pitch: float, distance := -1.0, bus := "SFX", cap := 0.0) -> void:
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
	p.bus = bus
	p.global_position = pos
	p.volume_db = db
	p.max_db = clampf(cap, -24.0, 6.0)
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


func _propagate(pool: Array, st: AudioStream, pos: Vector3, db: float, pitch: float, d: float, extra := 0.0, bus := "SFX", cap := 0.0) -> void:
	var delay := (minf(1.3, d / 343.0) if d > 130.0 else 0.0) + extra
	if delay <= 0.0:
		_start(pool, st, pos, db, pitch, d, bus, cap)
	elif _late.size() < 96 or pool == _wrecks:
		_late.append([delay, pool, st, pos, db, pitch, d, bus, cap])


func _bang(key: String, pos: Vector3, db: float, d: float, spread := 0.05, bus := "SFX", cap := 0.0) -> void:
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
	var eff_bus := bus
	if d >= MID and AudioServer.get_bus_index("FarField") >= 0:
		eff_bus = "FarField"
	_propagate(pool, st, pos, db, pitch, d, 0.0, eff_bus, cap)


# A distant recording under the direct report gives large weapons a low, rolling tail.
func _tail(key: String, pos: Vector3, d: float) -> void:
	if d >= MID or _gaps.get(key, 0.0) > 0.0:
		return
	var st := bank.pick_stream("field/" + key)
	if st != null:
		_gaps[key] = 0.32
		var ff_bus := "FarField" if AudioServer.get_bus_index("FarField") >= 0 else "SFX"
		_propagate(_rumble, st, pos, -7.5 - d * 0.025, randf_range(0.91, 0.99), d, 0.105, ff_bus)


## Authentic Ju-87 Stuka Jericho-Trompete dive siren + prop roar!
func stuka_dive(pos: Vector3) -> void:
	var st := bank.pick_stream("field/stuka_siren")
	if st == null:
		st = bank.pick_stream("field/whistle")
	if st != null:
		_start(_heavy, st, pos, 2.0, randf_range(0.97, 1.03), _dist(pos), "SFX")


## Authentic BM-13N Katyusha / Nebelwerfer screaming rail-rocket salvo!
func katyusha_salvo(pos: Vector3) -> void:
	var st := bank.pick_stream("field/katyusha_launch")
	if st == null:
		st = bank.pick_stream("field/whistle")
	if st != null:
		_start(_heavy, st, pos, 1.2, randf_range(0.94, 1.08), _dist(pos), "SFX")


func _answer(pos: Vector3, d: float, db: float, where := "") -> void:
	if d > MID or ambience.battle == null:
		return
	if where.is_empty():
		where = _surroundings(pos)
	var key := "echo_" + where
	if _gaps.get(key, 0.0) > 0.0:
		return
	_gaps[key] = 0.38 if where == "open" else 0.23
	var st := bank.pick_stream("guns/echo_" + where)
	if st != null:
		heard["echo_" + where] = int(heard.get("echo_" + where, 0)) + 1
		var delay := _rng.randf_range(0.16, 0.24) if where == "open" else 0.065
		_propagate(_echo, st, pos, db - 3.5, _rng.randf_range(0.97, 1.03), d, delay)


func _room_at(pos: Vector3) -> Building:
	if battle == null:
		return null
	# Structures includes the procedural barns as well as the walkable village houses.
	if battle.structures != null:
		return battle.structures.building_at(pos)
	return battle.grid.room_at(pos) if battle.grid != null else null


func _surroundings(pos: Vector3) -> String:
	return {"tree": "wood", "town": "town"}.get(ambience.place_at(pos.x, pos.z), "open")


func _stir(d: float, how_much: float) -> void:
	combat += how_much * clampf(1.4 - d / 300.0, 0.2, 1.0)
	ambience.on_gunfire(d)


## A small arm fired. `w` is its entry in weapons.json.
func shot(w: Dictionary, pos: Vector3, db := 0.0, shooter_at := Vector3.INF) -> void:
	var g: String = SETS.get(str(w.get("name", "")), TYPES.get(str(w.get("type", "rifle")), "kar98k"))
	var d := _dist(pos)
	var loud := db + (ARMS_DB if not g in ["atr", "mortar"] else 0.0) - (2.0 if g in AUTO else 0.0)
	var bus := "SFX"
	if g != "mortar" and d < MID:
		# The muzzle can be outside the window while the shooter is indoors.
		var at := pos if shooter_at == Vector3.INF else shooter_at
		var room := _room_at(at)
		if room != null and not room.roof_gone and not room.burnt:
			bus = "Interior"
			loud -= 1.5
		else:
			var where := "town" if room != null else _surroundings(at)
			if where == "open":
				bus = "OpenField"
			if where == "open":
				_after(g, pos, loud, d)
			else:
				_answer(pos, d, loud - 12.0, where)
	_bang("%s_%s" % [g, "near" if d < NEAR else ("mid" if d < MID else "far")], pos, loud - (0.0 if d < NEAR else 1.8), d, 0.020, bus, 0.0 if g in ["atr", "mortar"] else loud)
	_stir(d, 0.12)


## Over open ground a shot rolls away for two seconds: one roll for a rifle, one for a whole burst.
func _after(g: String, pos: Vector3, db: float, d: float) -> void:
	if not g in AUTO:
		_roll(pos, db, d)
		return
	var k := "%s %d %d" % [g, roundi(pos.x / 3.0), roundi(pos.z / 3.0)]
	var n: int = _bursts[k][4] + 1 if _bursts.has(k) else 1
	_bursts[k] = [0.0, pos, db, d, n]
	if n % 6 == 0:
		_roll(pos, db - 4.0, d)


func _roll(pos: Vector3, db: float, d: float) -> void:
	if _gaps.get("roll", 0.0) > 0.0:
		return
	var st := bank.pick_stream("field/roll")
	if st != null:
		_gaps["roll"] = 0.09
		heard["roll"] = int(heard.get("roll", 0)) + 1
		_propagate(_echo, st, pos, db + ROLL_DB, _rng.randf_range(0.96, 1.04), d, 0.05, "SFX", db + ROLL_DB)


## A tank gun, by calibre in millimetres.
func cannon(caliber: float, pos: Vector3) -> void:
	var d := _dist(pos)
	var g := "auto" if caliber <= 20.0 else ("mid" if caliber < 60.0 else "big")
	_bang("tank_%s_%s" % [g, "near" if d < MID else "far"], pos, -1.5 if g == "auto" else 2.5, d, 0.022)
	if g == "big":
		_tail("tank_far", pos, d)
	_answer(pos, d, -5.5)
	_stir(d, 1.2)


func explosion(pos: Vector3, big: bool, db := 6.0) -> void:
	var d := _dist(pos)
	_bang("burst_%s_%s" % ["big" if big else "small", "near" if d < MID else "far"], pos, db - (4.5 if big else 7.5), d, 0.07)
	# What makes a shell frightening near by: the snap of the air, the blow in the chest, then the earth coming down.
	if d < MID:
		_layer("blast_crack", pos, (1.0 if big else -3.5) - d * 0.045, d, 0.0, 0.08)
		_layer("blast_low", pos, (2.5 if big else -4.0) - d * 0.02, d, 0.015, 0.12)
	if d < 120.0 and _falls_on_earth(pos):
		_layer("debris", pos, (0.0 if big else -5.0) - d * 0.05, d, 0.75 if big else 0.4, 0.16)
	if big and d < 26.0 and focus != null and focus.distance < 70.0:
		_hear(clampf(1.15 - d / 40.0 - focus.distance / 140.0, 0.0, 1.0))
	if big:
		_tail("burst_far", pos, d)
	_answer(pos, d, -6.5)
	_stir(d, 1.2)


## One more voice of the same event, `after` seconds behind the first.
func _layer(key: String, pos: Vector3, db: float, d: float, after: float, spread: float) -> void:
	var st := bank.pick_stream("field/" + key)
	if st != null:
		heard[key] = int(heard.get(key, 0)) + 1
		_propagate(_rumble, st, pos, db + _rng.randf_range(-1.5, 1.0), _rng.randf_range(1.0 - spread, 1.0 + spread), d, after)


func _falls_on_earth(pos: Vector3) -> bool:
	if battle == null or battle.terrain == null or pos.y - battle.terrain.height_at(pos.x, pos.z) > 3.0:
		return false
	return battle.river == null or not battle.river.water_state_at(pos.x, pos.z) in ["deep", "ford"]


func armor_hit(pos: Vector3, result: String, caliber: float) -> void:
	var key: String = {"pen": "armor_pierce", "ricochet": "armor_skip"}.get(result, "armor_stop")
	var d := _dist(pos)
	_bang(key, pos, clampf((caliber - 60.0) / 15.0, -2.5, 2.5), d, 0.025)
	# Layered acoustic signature: high-velocity whine on ricochet vs heavy metallic thud on penetration
	if result == "ricochet":
		_bang("ricochet", pos, -2.5, d * 0.5, 0.045)
	elif result == "pen":
		_bang("impact_hard", pos, clampf((caliber - 50.0) / 18.0, -3.0, 1.5), d * 0.5, 0.03)
	_stir(d, 0.45 if result == "pen" else 0.30)


func tank_destroyed(pos: Vector3, ammunition: bool) -> void:
	var d := _dist(pos)
	_bang("cookoff" if ammunition else "wreck", pos, 2.5 if ammunition else 0.0, d, 0.03)
	if ammunition and d < MID:
		_layer("blast_crack", pos, 1.5 - d * 0.045, d, 0.0, 0.08)
		_layer("blast_low", pos, 4.0 - d * 0.02, d, 0.015, 0.12)
		_layer("debris", pos, -d * 0.05, d, 1.1, 0.16)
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


## Single sounds with no far voice: "whistle", "ricochet", "clang" (heavy turret crash), or a door kicked in.
func play(kind: String, pos: Vector3, volume_db := 0.0) -> void:
	if kind == "door":
		foley("bodyfall", pos, volume_db)
		_bang("impact_wood", pos, volume_db, 0.0, 0.03)
	elif kind == "clang":
		# Heavy multi-ton steel turret hitting earth: layered real steel crash + muffled ground thud.
		var d := _dist(pos)
		if d < MID * 1.5:
			_bang("clang", pos, volume_db + 1.0, d, 0.03)
			var thud := bank.pick_stream("field/burst_small")
			if thud != null:
				_propagate(_heavy, thud, pos, volume_db - 10.5, _rng.randf_range(0.74, 0.84), d, 0.025)
	elif _dist(pos) < MID * 1.5:
		_bang(kind, pos, volume_db, 0.0, 0.035)


## A man on the field shouts, if he can get a word in (VoiceCalloutSystem).
func shout(ev: String, who) -> void:
	if manager != null:
		manager.voices.man(ev, who)
		if manager.voices.battle != null and manager.voices.battle.soldier_chat != null:
			manager.voices.battle.soldier_chat.cry(ev, who)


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
	_crack_cooldown = 0.055
	_bang("crack", pos, -4.5, 0.0, 0.04)


# ---------------------------------------------------------------- the soldier

## Is a man there close enough to be heard moving?
func near_ear(pos: Vector3) -> bool:
	return focus != null and focus.distance < FOLEY_CAM and Vector2(pos.x - focus.global_position.x, pos.z - focus.global_position.z).length() < FOLEY_REACH


## Cloth, kit, boots, bolts, reloads, falls: a pool of its own, so it never takes a voice from the guns.
func foley(kind: String, pos: Vector3, volume_db := 0.0, pitch := 1.0) -> void:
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
	_start(_foley, st, pos, volume_db + 3.0 - maxf(0.0, focus.distance - 30.0) * 0.06 - minf(6.0, combat * 1.5), _rng.randf_range(0.93, 1.07) * pitch)


## A man cries out without words: "scream" (hit, burning), "moan" (lying wounded), "warcry" (going in).
## Not one of the shouted lines, so it does not wait for the floor; but only one man screams at a time.
func cry(kind: String, who, volume_db := 0.0) -> void:
	if focus == null or battle == null or battle.background or not is_instance_valid(who) or focus.distance > FOLEY_CAM or _gaps.get(kind, 0.0) > 0.0:
		return
	var pos: Vector3 = who.global_position + Vector3(0.0, 1.0, 0.0)
	var d := Vector2(pos.x - focus.global_position.x, pos.z - focus.global_position.z).length()
	if d > (75.0 if kind != "moan" else 32.0):
		return
	var st := bank.pick_stream("foley/" + kind)
	if st == null:
		return
	_gaps[kind] = GAP[kind] + st.get_length() * 0.6
	heard[kind] = int(heard.get(kind, 0)) + 1
	for p in _cries:
		p.unit_size = clampf(focus.distance * 0.8, 12.0, 120.0)
	var pitch: float = 0.92 + float(who.get_instance_id() / 11 % 13) * 0.011
	_start(_cries, st, pos, volume_db + 2.0 - maxf(0.0, focus.distance - 40.0) * 0.06 - d * 0.06, pitch)
	if who.get("model") != null and who.model.has_method("shout"):
		who.model.shout(st.get_length() / pitch * 0.9)


## One boot: the ground, the wool, and what hangs on the belt.
## Boots. A squad on the run is a soft, uneven patter: the more feet, the smaller the share of them that is heard
## and the softer each. The user could not stand the old way, every boot and a clink of metal with it.
const FEET := 5.5  # footfalls a second that are heard at most, however many men
var _feet := 0.0  # footfalls a second there are now, near the view


func footstep(pos: Vector3, speed: float, german: bool, muddy: bool, crouched := false, man := 0) -> void:
	if not near_ear(pos):
		return
	if speed > 1.5:
		_boots(pos, speed, ground_at(pos, muddy), crouched, man)
		return
	_feet += 1.0 / 1.2  # dies away over 1.2 s, see _process
	var crowd := maxf(1.0, _feet / FEET)
	if _gaps.get("step", 0.0) > 0.0 or _rng.randf() > 1.0 / crowd:
		return
	var surface := ground_at(pos, muddy)
	var db := -6.0 + clampf(speed, 0.5, 5.0) * 0.9 + _rng.randf_range(-5.0, 0.0) - minf(4.0, 6.0 * log(crowd) / log(10.0))
	if crouched:
		db -= 5.0
	var kind := "step_" + surface
	if surface == "grass":
		db -= 4.0  # cut louder than the others
	# His weight and his boots are his own, and the two feet are not alike.
	foley(kind, pos, db, 0.90 + float(posmod(man, 11)) * 0.018 + (0.012 if posmod(man, 2) == 0 else -0.012) * _rng.randf())
	_gaps["step"] = _rng.randf_range(0.07, 0.15)
	var body := pos + Vector3(0.0, 0.9, 0.0)
	# What he carries is heard now and then, never in time with his steps.
	if _gaps.get("worn", 0.0) > 0.0:
		return
	var what := _rng.randf()
	if what < 0.62:
		foley("cloth", body, db - 9.0)
	elif what < 0.76:
		foley("strap", body, db - 11.0)
	elif what < 0.88:
		foley("kit_de" if german else "kit_su", body, db - 13.0)
	_gaps["worn"] = _rng.randf_range(0.7, 2.4)


## Men on the run, as he chose it by ear (sample A, 31/12/2026): every step of the nearest few is heard whole, at
## the moment the boot lands; what they carry swings with it, low; all the others are one crowd (_run_crowd).
const NEAREST := [0.0, -3.0, -9.0, -12.0]
const BOOT_DB := 5.0
const GEAR_DB := -3.0
const CROWD_DB := -11.0
var _runners := {}  # man -> [how far from the camera, seconds since he last put a foot down]
var _crowd: AudioStreamPlayer
var _crowd_now := 0.0


func _boots(pos: Vector3, speed: float, surface: String, crouched: bool, man: int) -> void:
	var cam := get_viewport().get_camera_3d()
	var from := cam.global_position if cam != null else focus.global_position
	var d := from.distance_to(pos)
	_runners[man] = [d, 0.0]
	var rank := 0
	for m in _runners:
		if m != man and float(_runners[m][0]) < d and float(_runners[m][1]) < 0.7:
			rank += 1
	if rank >= NEAREST.size():
		return
	var st := bank.pick_stream("foley/run_boot")
	if st == null:
		return
	heard["boot"] = int(heard.get("boot", 0)) + 1
	var db: float = BOOT_DB + NEAREST[rank] + _rng.randf_range(-1.8, 1.2) + clampf(speed - 3.0, -1.5, 1.0) - (4.0 if crouched else 0.0) + _afoot_db()
	var pitch := 0.94 + 0.03 * float(posmod(man, 4)) + _rng.randf_range(-0.02, 0.02)
	var unit := clampf(focus.distance * 0.42, 8.0, 60.0)
	for p in _foley:
		p.unit_size = unit
	_start(_foley, st, pos, db, pitch)
	if surface not in ["dirt", "grass"]:  # mud, stone, boards, water and snow under the same boot
		var on := bank.pick_stream("foley/step_" + surface)
		if on != null:
			_start(_foley, on, pos, db - 7.0, pitch)
	if rank < 2:
		var gear := bank.pick_stream("foley/run_gear")
		if gear != null:
			_late.append([0.06, _foley, gear, pos + Vector3(0.0, 0.5, 0.0), db + GEAR_DB - BOOT_DB + _rng.randf_range(-3.0, 2.0), _rng.randf_range(0.92, 1.05), -1.0, "SFX", 0.0])


## Softer from higher up, and under fire.
func _afoot_db() -> float:
	return -maxf(0.0, focus.distance - 30.0) * 0.06 - minf(6.0, combat * 1.5)


## The tramp of everybody who is running near the view: one recording of a group, louder the more they are.
func _run_crowd(delta: float) -> void:
	var many := 0.0
	for m in _runners.keys():
		_runners[m][1] += delta
		if float(_runners[m][1]) > 1.0:
			_runners.erase(m)
		else:
			many += 1.0
	var want := clampf((many - 2.0) / 6.0, 0.0, 1.6) if focus != null and not get_tree().paused else 0.0
	_crowd_now = move_toward(_crowd_now, want, delta * (1.1 if want > _crowd_now else 0.8))
	if _crowd_now < 0.01:
		if _crowd != null and _crowd.playing:
			_crowd.stop()
		return
	if _crowd == null:
		var st := bank.pick_stream("foley/run_crowd")
		if st == null:
			return
		st = st.duplicate()
		if st is AudioStreamOggVorbis:
			(st as AudioStreamOggVorbis).loop = true
		_crowd = AudioStreamPlayer.new()
		_crowd.bus = "SFX"
		_crowd.stream = st
		add_child(_crowd)
	_crowd.volume_db = CROWD_DB + linear_to_db(_crowd_now) + _afoot_db() - maxf(0.0, focus.distance - 30.0) * 0.05
	if not _crowd.playing:
		_crowd.play(_rng.randf_range(0.0, 15.0))


func ground_at(pos: Vector3, muddy := false) -> String:
	if battle == null or battle.terrain == null:
		return "dirt"
	var t = battle.terrain
	if t.on_deck(pos.x, pos.z):
		return "wood"
	if battle.river != null and battle.river.water_over(t, pos.x, pos.z) > 0.0:
		return "water"
	var room := _room_at(pos)
	if room != null:
		return "stone" if room.roof_gone or room.burnt else "wood"
	var zone: int = t.zone_map.zone_at(pos.x, pos.z) if t.zone_map != null else ZoneMap.Zone.OPEN
	var road: int = t.road_net.contact_level(Vector2(pos.x, pos.z)) if t.road_net != null else 0
	# Village streets and rubble use the hard sole. Rural highways are packed earth.
	if road == RoadNetwork.Level.STREET or zone == ZoneMap.Zone.MILITARY:
		return "stone"
	if t.road_net == null and t.road_coverage(pos.x, pos.z) > 0.55:
		return "stone"
	if t.blueprint != null and str(t.blueprint.params.get("biome", "")).to_upper() == "WINTER" and road == 0:
		return "snow"
	if muddy or zone == ZoneMap.Zone.SWAMP or t.zone_at(pos.x, pos.z) == "swamp":
		return "mud"
	if road != 0 or zone in [ZoneMap.Zone.TRENCH, ZoneMap.Zone.FARMSTEAD, ZoneMap.Zone.VILLAGE_CORE]:
		return "dirt"
	if t.plan_map != null and t.plan_map.worn_at(pos.x, pos.z) > 0.55:
		return "dirt"
	return "grass"


# ---------------------------------------------------------------- tanks

## Several links landing together. Share a short budget across nearby vehicles.
func tread(pos: Vector3, speed: float, turning: float) -> void:
	if _dist(pos) > 110.0 or _gaps.get("tread", 0.0) > 0.0:
		return
	_gaps["tread"] = 0.085
	var surface := ground_at(pos)
	var hard := surface in ["stone", "wood"]
	var db := -13.5 + minf(3.5, speed * 0.5) + turning * 2.0
	var chain := bank.pick_stream("foley/tread")
	if chain != null:
		var pitch := _rng.randf_range(0.88, 1.06) + turning * 0.17
		_start(_treads, chain, pos, db + (2.0 if hard else -4.0), pitch)
	var contact := bank.pick_stream("foley/step_" + surface)
	if contact != null:
		_start(_treads, contact, pos, db - 4.0, _rng.randf_range(0.53, 0.68))

## Endless sounds of a tank: "diesel", "petrol", "light" or "tracks".
func engine_stream(kind: String) -> AudioStream:
	var st := bank.pick_stream("field/" + kind)
	if st != null:
		st.loop = true
	return st
