class_name MenuCrew
extends Node3D
## The men of the command post behind the main menu: the soldiers of the battle, full size, living
## through captured movements (soldier_acts.gd). The officer points at the map, one man digs, one
## watches through his binoculars, one smokes, one walks his round.

const SoldierModel := preload("res://scripts/units/soldier_model.gd")
const WALK := 1.15  # m/s
const STROKE := 2.4  # seconds for one spadeful

## Who, where (x, z), which way he looks (degrees, 0 = away from the camera), what he does in turn:
## [act, seconds] with 0 = once through the captured movement, "" = just standing.
const MEN := [
	{"role": "officer", "rank": "officer", "gun": "pistol", "at": Vector2(0.10, -0.60), "yaw": 180.0, "seed": 4,
		"do": [["talk_a", 5.6], ["signal_point", 0.0], ["", 1.6], ["talk_b", 6.0], ["signal_point", 0.0], ["", 2.4]]},
	{"role": "rifleman", "rank": "nco", "gun": "rifle", "at": Vector2(1.02, -0.72), "yaw": 150.0, "seed": 12,
		"do": [["", 5.0], ["talk_b", 6.0], ["", 4.0], ["cold_hands", 5.3], ["", 3.0], ["talk_a", 2.9]]},
	{"role": "rifleman", "rank": "private", "gun": "rifle", "at": Vector2(2.12, -0.02), "yaw": -78.0, "seed": 21,
		"do": [["binoculars", 14.0], ["", 3.0], ["drink", 0.0], ["", 2.0]]},
	{"role": "medic", "rank": "private", "gun": "none", "at": Vector2(-1.02, -0.62), "yaw": 215.0, "seed": 33,
		"do": [["smoke_sit", 60.0]]},
	{"role": "rifleman", "rank": "private", "gun": "rifle", "at": Vector2(4.75, 0.60), "yaw": 118.0, "seed": 45,
		"do": [["dig", 26.0], ["exhausted", 0.0], ["drink", 0.0]]},
	{"role": "rifleman", "rank": "private", "gun": "rifle", "at": Vector2(3.0, -4.1), "yaw": 0.0, "seed": 52,
		"walk": [Vector2(3.0, -4.1), Vector2(7.2, -2.7)]},
	{"role": "crew", "rank": "nco", "gun": "none", "at": Vector2(-1.42, -0.10), "yaw": 250.0, "seed": 61,
		"do": [["", 6.0], ["talk_a", 5.6], ["cold_hands", 5.3], ["", 3.0]]},
]
const PIT_AT := Vector2(4.42, 0.77)  # what the digging man digs

var height_fn: Callable
var _men: Array = []
var _soil: CPUParticles3D


func setup(german: bool, heights: Callable) -> void:
	height_fn = heights
	# The battle draws its men smaller than life; here everything has its real size.
	scale = Vector3.ONE / WorldMetrics.SOLDIER_SCALE
	var fac: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/factions.json"))["germany" if german else "soviet"]
	for d in MEN:
		var m := SoldierModel.new()
		m.height_fn = _ground
		add_child(m)
		var guns := {"rifle": "Kar98k" if german else "Mosin-Nagant 91/30", "pistol": "", "none": ""}
		m.build(fac, "pistol" if d["gun"] == "pistol" else "rifle", d["role"], {"rank": d["rank"], "seed": d["seed"], "weapon_name": guns[d["gun"]]})
		var e := {"m": m, "d": d, "at": d["at"], "yaw": deg_to_rad(d["yaw"]), "i": 0, "t": randf() * 2.0, "phase": 0.0, "leg": 1, "u": 0.0}
		_men.append(e)
		_place(e)
		for k in range(30):  # settled into his pose before the first picture
			_step(e, 0.1)
	_soil = CPUParticles3D.new()
	_soil.emitting = false
	_soil.one_shot = true
	_soil.explosiveness = 0.85
	_soil.amount = 14
	_soil.lifetime = 0.7
	_soil.local_coords = false
	_soil.spread = 22.0
	_soil.initial_velocity_min = 1.0
	_soil.initial_velocity_max = 2.4
	_soil.scale_amount_min = 0.5
	_soil.scale_amount_max = 1.5
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE * 0.035
	var mt := StandardMaterial3D.new()
	mt.albedo_color = Color(0.17, 0.12, 0.08)
	mt.roughness = 1.0
	bm.material = mt
	_soil.mesh = bm
	_soil.top_level = true
	add_child(_soil)


func _ground(x: float, z: float) -> float:
	return height_fn.call(x, z)


func _place(e: Dictionary) -> void:
	var a: Vector2 = e["at"]
	e["m"].transform = Transform3D(Basis(Vector3.UP, e["yaw"]).scaled(e["m"].scale), Vector3(a.x, _ground(a.x, a.y), a.y) / scale.x)
	e["m"]._home = e["m"].transform


func _physics_process(delta: float) -> void:
	for e in _men:
		_step(e, delta)


func _step(e: Dictionary, delta: float) -> void:
	var d: Dictionary = e["d"]
	var p := {"pose": "stand", "gun": "none" if d["gun"] == "none" else ("slung" if d["gun"] == "pistol" else "low"), "moving": false, "speed": 0.0, "reload_t": 0.0, "edge": 0.5}
	e["t"] += delta
	if d.has("walk"):
		_walk(e, delta, p)
	else:
		var todo: Array = d["do"][e["i"]]
		var act: String = todo[0]
		var once: bool = float(todo[1]) == 0.0
		var secs: float = ClipLibrary.secs(act) if once else float(todo[1])
		if e["t"] >= secs:
			e["t"] = 0.0
			e["i"] = (int(e["i"]) + 1) % (d["do"] as Array).size()
		elif act != "":
			p["act"] = act
			p["act_t"] = e["t"] / secs if once else -1.0
			if act == "dig":
				p["act_t"] = -1.0
				var u := fposmod(e["t"] / STROKE, 1.0)
				p["dig_u"] = u
				if u >= 0.70 and float(e["u"]) < 0.70 and _soil != null:
					var f := Vector3(-sin(e["yaw"]), 0.0, -cos(e["yaw"]))
					var a: Vector2 = e["at"]
					_soil.global_position = Vector3(a.x, _ground(a.x, a.y) + 0.45, a.y) + f * 0.75
					_soil.direction = f + Vector3(0.0, 0.5, 0.0)
					_soil.restart()
				e["u"] = u
	e["m"].animate(delta, p)


## His round: to the end, a halt, about turn, back.
func _walk(e: Dictionary, delta: float, p: Dictionary) -> void:
	var path: Array = e["d"]["walk"]
	var to: Vector2 = path[e["leg"]]
	var at: Vector2 = e["at"]
	var left := at.distance_to(to)
	if left < 0.05:
		if e["t"] > 4.0:
			e["leg"] = 1 - int(e["leg"])
			e["t"] = 0.0
		_place(e)
		return
	var dir := (to - at) / left
	var want := atan2(-dir.x, -dir.y)
	var off := wrapf(want - float(e["yaw"]), -PI, PI)
	e["yaw"] = float(e["yaw"]) + clampf(off, -2.4 * delta, 2.4 * delta)
	p["gun"] = "carry"
	if absf(off) < 0.5:
		var v := minf(WALK, left * 1.6 + 0.15)
		e["at"] = at.move_toward(to, v * delta)
		e["phase"] = fposmod(float(e["phase"]) + v * delta / float(ClipLibrary.move("walk")["stride"]), 1.0)
		p["moving"] = true
		p["speed"] = v
		p["gait"] = ["walk", "walk", 0.0, e["phase"], 1.0]
	e["t"] = 0.0
	_place(e)
