class_name TankTraits
extends RefCounted
## What sets one vehicle apart from the next beyond armour and gun: how heavy it is and what drives it, how it
## stands on soft ground, the plates hung on its sides, the marks its hits leave, and the work it was built for.

## Combat weight in tonnes, engine in hp, ground pressure in kg/cm2.
const REAL := {
	"pz38t": [9.8, 125, 0.57], "t26": [10.3, 95, 0.62], "bt7": [13.9, 450, 0.86], "t34": [28.5, 500, 0.72], "pz3": [21.8, 300, 0.93],
	"pz4": [22.0, 300, 0.83], "pz4_h": [25.0, 300, 0.89], "pz2": [8.9, 140, 0.66], "kv1": [47.0, 600, 0.77], "kv2": [52.0, 600, 0.85],
	"t40": [5.5, 85, 0.46], "t60": [5.8, 70, 0.53], "stug3": [23.9, 300, 0.93], "marder2": [10.8, 140, 0.76], "panther": [44.8, 700, 0.87],
	"tiger1": [57.0, 700, 1.05], "su76": [10.5, 170, 0.55], "su85": [29.6, 500, 0.70], "t34_85": [32.0, 500, 0.83], "is2": [46.0, 520, 0.81],
	"isu152": [46.0, 520, 0.82], "ot34": [28.5, 500, 0.72], "wirbelwind": [22.0, 300, 0.80], "brummbar": [28.2, 300, 0.95],
	"zsu37": [12.2, 170, 0.62], "sdkfz251": [7.8, 100, 0.80], "sdkfz250": [5.8, 100, 0.75], "sdkfz222": [4.8, 90, 1.6], "puma": [11.7, 220, 1.4],
	"ba10": [5.1, 50, 1.9], "ba64": [2.4, 54, 1.5], "opel_blitz": [5.8, 68, 2.4], "zis5": [6.1, 73, 2.5], "studebaker": [7.5, 87, 1.8],
	"gaz_aaa_4m": [4.5, 50, 2.1], "bm13_katyusha": [7.2, 87, 1.8], "bm13_zis6": [6.4, 73, 1.8], "kubelwagen": [1.1, 24, 1.3], "horch70": [3.6, 82, 1.7], "gaz67": [1.7, 54, 1.4],
	"m3_scout": [5.6, 110, 1.7], "m3_halftrack": [9.1, 147, 0.85], "sdkfz7_1": [11.5, 140, 0.90], "panzerwerfer": [7.1, 68, 0.85],
}
## No roof over the crew: a burst beside it, or over it, reaches them.
const OPEN := ["marder2", "su76", "wirbelwind", "zsu37", "sdkfz251", "sdkfz251_2", "sdkfz251_9", "sdkfz251_16", "sdkfz250", "sdkfz7_1",
	"m3_scout", "m3_halftrack", "gaz_aaa_4m", "sdkfz222"]
const SCOUTS := ["sdkfz222", "puma", "ba10", "ba64", "m3_scout", "sdkfz250", "kubelwagen", "gaz67", "horch70", "t40", "t60", "pz2"]
const AMBUSH_AFTER := 8.0  # seconds still before a turretless gun counts as lying in wait
const HAVEN := 95.0  # rocket racks are filled this far from the nearest known enemy

var tank
var model := ""
var mass := 20.0
var power := 15.0  # hp per tonne
var pressure := 0.8
var still := 0.0  # seconds without moving
var bogged := 0.0  # seconds until she works herself free
var plates_lost := 0
var _yaw_rate := 0.0
var _slew := 0.0  # a track just went: the hull swings round it
var _tick := 0.0
var _smoke := 0.0
var _soft := false


func _init(t) -> void:
	tank = t
	model = str(t.def.get("model", ""))
	var r: Array = REAL.get(model, REAL.get(model.get_slice("_", 0), [clampf(float(t.def.get("length", 5.0)) * 4.0, 3.0, 40.0), 250, 0.9]))
	mass = r[0]
	power = float(r[1]) / mass
	pressure = r[2]


func is_open() -> bool:
	return model in OPEN


func is_scout() -> bool:
	return model in SCOUTS


func in_wait() -> bool:
	return tank.is_casemate() and still > AMBUSH_AFTER and not tank.is_rocket_artillery() and not tank.is_indirect_mortar()


# ---------------------------------------------------------------- weight

## How quickly she gathers way and how quickly she stops, against a middling tank.
func pull() -> float:
	return clampf(0.35 + power * 0.047, 0.55, 1.7)


func brake() -> float:
	return clampf(1.25 - mass * 0.0085, 0.72, 1.25)


## The hull does not start or stop turning at once: the heavier, the later.
func turn_rate(full: float, turning: bool, delta: float) -> float:
	_yaw_rate = move_toward(_yaw_rate, full if turning else 0.0, full * delta * clampf(4.2 - mass * 0.045, 1.6, 4.2))
	return _yaw_rate


## What soft ground leaves of the speed. Wide tracks float where narrow ones sink.
func ground_speed(mud: bool, snow: bool) -> float:
	_soft = mud or snow
	if not _soft:
		return 1.0
	var sink := clampf((pressure - 0.5) / 0.6, 0.0, 1.0)
	return lerpf(0.97, 0.72, sink) if mud else lerpf(0.99, 0.80, sink)


func update(delta: float) -> void:
	still = still + delta if absf(tank.speed) < 0.25 else 0.0
	if _slew != 0.0:
		var s := _slew * minf(1.0, delta * 3.5)
		tank.heading = wrapf(tank.heading + s, -PI, PI)
		_slew = 0.0 if absf(_slew) < 0.01 else _slew - s
	if bogged > 0.0:
		_churn(delta)
	if tank.gun_state >= 2 and not tank.is_rocket_artillery():
		tank.gun_pitch = move_toward(tank.gun_pitch, -0.10, delta * 0.12)  # nothing holds the breech down any more
	_tick -= delta
	if _tick <= 0.0:
		_tick = 1.0
		_second()
	_smoke -= delta
	if _smoke <= 0.0:
		_smoke = randf_range(0.35, 0.6)
		_leak()


func _second() -> void:
	if _soft and bogged <= 0.0 and absf(tank.speed) > 0.8 and pressure > 0.7 and not tank._on_road():
		var deep: bool = tank.battle.terrain.zone_at(tank.global_position.x, tank.global_position.z) == "swamp"
		if randf() < (pressure - 0.7) * (0.022 if deep else 0.0045):
			bogged = randf_range(6.0, 13.0)
			tank.battle.log_event("%s: bogged down" % tank.display_name)
			tank._callout(tank.global_position + Vector3(0, 0.8, 0), "BOGGED DOWN", Color(0.80, 0.70, 0.50), 0.95)
	if is_scout() and tank.manned("commander"):
		for e in tank.battle.visible_enemies(tank.team):
			if is_instance_valid(e) and e.global_position.distance_to(tank.global_position) < tank.view_range():
				e.set_meta("marked", tank.battle.sim_time + 4.0)


## The tracks turn, the mud flies and she rocks to and fro until they bite.
func _churn(delta: float) -> void:
	bogged -= delta
	tank.speed = 0.0
	if tank.model == null or tank.path_index >= tank.path.size() and absf(tank.drive_throttle) < 0.1:
		bogged = 0.0 if tank.path_index >= tank.path.size() else bogged
		return
	tank.model.spin_tracks(delta * 3.2 * signf(sin(bogged * 1.7)))
	tank.model.rock(Vector3(0, 0, signf(sin(bogged * 3.4))), delta * 0.10)
	if randf() < delta * 5.0:
		var back: Vector3 = tank.global_transform.basis.z
		tank.battle.vfx.emit_track_dust(tank.global_position, -back, float(tank.def.get("width", 2.5)) * 0.44, 2.2)
	if bogged <= 0.0:
		tank._callout(tank.global_position + Vector3(0, 0.8, 0), "FREE AGAIN", Color(0.62, 0.84, 0.58), 0.9)


## The shot shoves her back: a light hull with a long gun jumps, a heavy one nods.
func recoil() -> void:
	var cal := float(tank.def.get("gun", {}).get("caliber", 20.0))
	var k := clampf(cal * cal / mass * 0.00022, 0.001, 0.055)
	var out := Vector3(-sin(tank.turret_yaw), 0.0, -cos(tank.turret_yaw))
	tank.model.rock(out, k)


func track_broken(side: int) -> void:
	if absf(tank.speed) > 1.0:
		_slew = (1.0 if side == 0 else -1.0) * signf(tank.speed) * randf_range(0.18, 0.5)


# ---------------------------------------------------------------- being hit

## Side plates are thin, but they tumble a rifle bullet and set a shell off early. Returns what is left of the punch.
func plates(info: Dictionary, pen: float, cal: float, round_kind: String) -> float:
	if info["part"] != "hull" or info["facet"] != "side" or tank.model == null:
		return pen
	var i: int = tank.model.skirt_at(info["side"], float((info["local"] as Vector3).z), float((info["local"] as Vector3).y))
	if i < 0:
		return pen
	if cal >= 30.0 or randf() < 0.3:
		tank.model.drop_skirt(info["side"], i, info["dir"])
		plates_lost += 1
	if cal < 21.0:
		return pen * 0.62
	return pen * (0.70 if round_kind == "HE" else 0.96)


func mark(point: Vector3, normal: Vector3, dir: Vector3, cal: float, result: String) -> void:
	if tank.model != null and DisplayServer.get_name() != "headless":
		tank.model.hit_mark(point, normal, dir, cal, result, point.y > tank.global_position.y + float(tank.def["hull_height"]) * WorldMetrics.VEHICLE_SCALE)


## Splinters over an open top.
func splinters(gap: float, high: bool, by) -> void:
	if not is_open() or gap > 3.2:
		return
	var p := (0.5 if high else 0.22) * (1.0 - gap / 3.4)
	for c in tank.crew:
		if c["alive"] and not c["out"] and randf() < p:
			tank._wound(c, randf_range(25.0, 85.0), "splinters", by)


## A holed engine smokes black, a holed tank drips fire.
func _leak() -> void:
	var st: int = tank.module_state("engine")
	if st == 0 or tank.on_fire or tank.battle.vfx == null or DisplayServer.get_name() == "headless":
		return
	var at: Vector3 = tank.global_transform * (Vector3(randf_range(-0.4, 0.4), float(tank.def["hull_height"]) * 0.95, float(tank.def["length"]) * 0.3) * WorldMetrics.VEHICLE_SCALE)
	if tank.battle.vfx._far(at) > 160.0:
		return
	tank.battle.vfx.trails.feed("engine", at, {"reach": 3.0, "gap": 0.25, "life": 3.2, "size": 0.26 if st == 1 else 0.42, "grow": 3.4, "col": Color(0.10, 0.095, 0.09),
		"dense": 1.8 if st == 1 else 3.2, "vel": Vector3(0.0, 1.5, 0.0), "wind": 0.35, "grain": 0.6, "boil": 1.0, "drag": 0.8})


# ---------------------------------------------------------------- the work she was built for

## How easily she is made out: a low assault gun lying in wait is seen late.
func profile() -> float:
	var h := float(tank.def.get("hull_height", 1.6)) + (0.0 if tank.is_casemate() else 0.7)
	return clampf(h / 2.3, 0.78, 1.18) * (0.62 if in_wait() else 1.0)


func sigma(target) -> float:
	return (0.72 if in_wait() else 1.0) * (0.8 if target != null and is_instance_valid(target) and float(target.get_meta("marked", -1.0)) > tank.battle.sim_time else 1.0)


## Rocket racks are filled by hand and in the open: not while the enemy is near or she is on the move.
func may_reload_rack() -> bool:
	return absf(tank.speed) < 0.3 and threat_distance() > HAVEN


func threat_distance() -> float:
	var best := INF
	for e in tank.battle.visible_enemies(tank.team):
		if is_instance_valid(e) and e.is_active():
			best = minf(best, e.global_position.distance_to(tank.global_position))
	return best


## After the salvo the smoke shows everyone where the launcher stood. She does not stay to see who comes.
func after_salvo() -> void:
	for e in tank.battle.active_soldiers(1 - tank.team):
		tank.battle.report_heard(1 - tank.team, tank)
		break
	if tank.manual or tank.hold_position or not tank.can_move() or tank.battle.is_sandbox:
		return
	var home := signf(tank.home_x) if absf(tank.home_x) > 1.0 else (-1.0 if tank.team == 0 else 1.0)
	var to: Vector3 = tank.global_position + Vector3(home * randf_range(28.0, 44.0), 0.0, randf_range(-22.0, 22.0))
	tank.order_move(tank.battle.clamp_to_map(to), false, false)


func words() -> String:
	if bogged > 0.0:
		return "BOGGED DOWN"
	if in_wait():
		return "lying in wait"
	return ""
