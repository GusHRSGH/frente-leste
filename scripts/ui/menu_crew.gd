class_name MenuCrew
extends Node3D
## The men of the command post behind the main menu: the soldiers of the battle, full size, living
## through captured movements (soldier_acts.gd). The officer leans on the table and follows the front
## with his finger, the others look where he points; one man digs, one watches through his
## binoculars, one smokes, one walks his round.

const SoldierModel := preload("res://scripts/units/soldier_model.gd")
const WALK := 1.15  # m/s
const STROKE := 2.4  # seconds for one spadeful

## Who, where (x, z), which way he looks (degrees, 0 = away from the camera), what he does in turn:
## [act, seconds] with 0 = once through the captured movement, "" = just standing.
## The men at the table have "desk" instead, one beat after the other:
## secs, bend (how far he leans over), l and r (where that hand lies on the table: x right, y towards
## the camera; left out = the arm is free), say (a hand that talks, over that place), trace (points the right finger moves along), act,
## eyes ("map", "finger", "officer", "nco", "tanker", "out").
const MEN := [
	{"role": "officer", "rank": "officer", "gun": "none", "at": Vector2(-0.02, -0.20), "yaw": 182.0, "seed": 4, "name": "officer",
		"desk": [
			{"secs": 5.0, "bend": 0.72, "l": Vector2(-0.20, -0.49), "r": Vector2(-0.63, -0.50), "eyes": "map"},
			{"secs": 7.5, "bend": 0.80, "l": Vector2(-0.20, -0.49), "trace": [Vector2(-0.52, -0.36), Vector2(-0.44, -0.24), Vector2(-0.30, -0.27), Vector2(-0.26, -0.20), Vector2(-0.26, -0.20)], "eyes": "finger"},
			{"secs": 3.6, "bend": 0.62, "l": Vector2(-0.20, -0.49), "r": Vector2(-0.60, -0.48), "eyes": "nco"},
			{"secs": 5.6, "bend": 0.34, "l": Vector2(-0.20, -0.52), "say": Vector2(-0.46, -0.44), "eyes": "nco"},
			{"secs": 4.0, "bend": 0.70, "l": Vector2(-0.20, -0.49), "r": Vector2(-0.63, -0.50), "eyes": "map"},
			{"secs": 5.0, "bend": 0.80, "l": Vector2(-0.20, -0.49), "trace": [Vector2(-0.30, -0.30), Vector2(-0.34, -0.20), Vector2(-0.34, -0.20)], "eyes": "finger"},
			{"secs": 3.0, "bend": 0.60, "l": Vector2(-0.20, -0.49), "r": Vector2(-0.63, -0.50), "eyes": "tanker"},
		]},
	{"role": "rifleman", "rank": "nco", "gun": "none", "at": Vector2(1.16, -0.24), "yaw": 168.0, "seed": 12, "name": "nco",
		"desk": [
			{"secs": 8.0, "bend": 0.58, "r": Vector2(0.52, -0.52), "l": Vector2(0.94, -0.53), "eyes": "finger"},
			{"secs": 6.0, "bend": 0.50, "r": Vector2(0.52, -0.52), "eyes": "officer"},
			{"secs": 4.2, "bend": 0.30, "l": Vector2(0.94, -0.53), "say": Vector2(0.60, -0.46), "eyes": "officer"},
			{"secs": 9.0, "bend": 0.60, "r": Vector2(0.52, -0.52), "l": Vector2(0.94, -0.53), "eyes": "finger"},
			{"secs": 5.0, "bend": 0.10, "eyes": "out"},
		]},
	{"role": "rifleman", "rank": "private", "gun": "rifle", "at": Vector2(2.25, -0.72), "yaw": -62.0, "seed": 21,
		"do": [["binoculars", 14.0], ["", 3.0], ["drink", 0.0], ["", 2.0]]},
	{"role": "medic", "rank": "private", "gun": "none", "at": Vector2(-0.98, -1.02), "yaw": 205.0, "seed": 33,
		"do": [["smoke_sit", 60.0]]},
	{"role": "rifleman", "rank": "private", "gun": "rifle", "at": Vector2(4.75, 0.60), "yaw": 118.0, "seed": 45,
		"do": [["dig", 26.0], ["exhausted", 0.0], ["drink", 0.0]]},
	{"role": "rifleman", "rank": "private", "gun": "rifle", "at": Vector2(3.0, -4.1), "yaw": 0.0, "seed": 52,
		"walk": [Vector2(3.0, -4.1), Vector2(7.2, -2.7)]},
	{"role": "crew", "rank": "nco", "gun": "none", "at": Vector2(-0.92, 0.34), "yaw": 258.0, "seed": 61, "name": "tanker",
		"desk": [
			{"secs": 9.0, "bend": 0.55, "l": Vector2(-0.93, -0.36), "eyes": "finger"},
			{"secs": 5.6, "bend": 0.10, "eyes": "officer"},
			{"secs": 8.0, "bend": 0.60, "l": Vector2(-0.93, -0.36), "r": Vector2(-0.95, 0.04), "eyes": "map"},
			{"secs": 4.0, "bend": 0.15, "eyes": "officer"},
		]},
]
const PIT_AT := Vector2(4.42, 0.77)  # what the digging man digs

var height_fn: Callable
var _men: Array = []
var _soil: CPUParticles3D
var _by_name := {}
var table_free := false  # the campaign map lies there: hands off
var _finger := Vector3.ZERO  # where the officer points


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
		var e := {"m": m, "d": d, "at": d["at"], "yaw": deg_to_rad(d["yaw"]), "i": 0, "t": randf() * 2.0, "phase": 0.0, "leg": 1, "u": 0.0,
			"bend": 0.0, "eyes": Vector3.ZERO, "rest": [_hand(), _hand()]}
		if d.has("name"):
			_by_name[d["name"]] = m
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
	elif d.has("desk"):
		_desk(e, delta, p)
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


func _hand() -> Dictionary:
	return {"w": 0.0, "at": Vector3.ZERO, "dir": Vector3.BACK, "curl": Vector2(0.32, 0.38), "point": false}


static func on_table(q: Vector2, up := 0.006) -> Vector3:
	return MenuTable.AT + Vector3(q.x, MenuTable.TOP + up, q.y)


## At the table: hands glide from one place to the next, the back bends and straightens slowly.
func _desk(e: Dictionary, delta: float, p: Dictionary) -> void:
	var beats: Array = e["d"]["desk"]
	if e["t"] >= float(beats[e["i"]]["secs"]):
		e["t"] = 0.0
		e["i"] = (int(e["i"]) + 1) % beats.size()
	var free_eyes := "officer" if (int(Time.get_ticks_msec() / 5500) + int(e["d"]["seed"])) % 3 == 0 and e["d"].get("name", "") != "officer" else "map"
	var b: Dictionary = beats[e["i"]] if not table_free else {"secs": 9.0, "bend": 0.24, "eyes": free_eyes}
	var u: float = e["t"] / float(b["secs"])
	e["bend"] = lerpf(e["bend"], float(b["bend"]) + sin(Time.get_ticks_msec() * 0.0011 + float(e["yaw"])) * 0.012, 1.0 - exp(-delta * 2.6))
	p["bend"] = e["bend"]
	p["gun"] = "none" if e["d"]["gun"] == "none" else "slung"
	if b.has("act"):
		p["act"] = b["act"]
		p["act_t"] = -1.0
	var ahead := Vector3(-sin(e["yaw"]), 0.0, -cos(e["yaw"]))
	var side_way := ahead.cross(Vector3.UP)  # to his right
	for side in range(2):
		var h: Dictionary = e["rest"][side]
		var key := "l" if side == 0 else "r"
		var to := Vector3.ZERO
		var on := false
		var pointing := false
		var open := false
		if side == 1 and b.has("trace"):
			var path: Array = b["trace"]
			var f := smoothstep(0.12, 0.92, u) * (path.size() - 1)
			var k := mini(int(f), path.size() - 2)
			to = on_table((path[k] as Vector2).lerp(path[k + 1], smoothstep(0.0, 1.0, f - k)), 0.055)
			on = true
			pointing = true
		elif b.has("say") and not b.has(key):
			var v: float = e["t"]
			to = on_table((b["say"] as Vector2) + Vector2(sin(v * 1.7) * 0.05, sin(v * 2.3 + 0.6) * 0.03), 0.24 + 0.05 * sin(v * 3.1) + 0.03 * sin(v * 5.3))
			on = true
			open = true
		elif b.has(key):
			to = on_table(b[key])
			on = true
		var want := 1.0 if on and e["bend"] > float(b["bend"]) * 0.55 else 0.0
		if want > 0.0:
			if h["w"] < 0.05:
				h["at"] = to + Vector3(0.0, 0.10, 0.0)
			var from: Vector3 = h["at"]
			var far := Vector2(to.x - from.x, to.z - from.z).length()
			h["at"] = from.lerp(to + Vector3(0.0, minf(far * 0.45, 0.07), 0.0), 1.0 - exp(-delta * 5.0))  # lifted while it moves
			var dir := (ahead * 0.86 + side_way * (0.34 if side == 0 else -0.34)).normalized()
			if pointing:
				dir = (ahead * 0.75 + Vector3(0.0, -0.42, 0.0) - side_way * 0.25).normalized()
			h["dir"] = (h["dir"] as Vector3).lerp(dir, 1.0 - exp(-delta * 5.0)).normalized()
			if open:  # thumb up, fingers half closed
				dir = (ahead + Vector3(0.0, 0.25 + 0.2 * sin(e["t"] * 3.1), 0.0)).normalized()
				h["dir"] = (h["dir"] as Vector3).lerp(dir, 1.0 - exp(-delta * 5.0)).normalized()
			h["turn"] = lerpf(h.get("turn", 0.0), 1.15 if open else 0.0, 1.0 - exp(-delta * 4.0))
			h["curl"] = Vector2(0.48, 0.54) if open else Vector2(0.24, 0.28) + Vector2.ONE * 0.04 * sin(e["t"] * 1.3 + side)
			h["point"] = pointing
		else:
			# Relaxed natural finger curl when hands are off the map table (never stiff flat open palms)
			h["curl"] = (h["curl"] as Vector2).lerp(Vector2(0.46, 0.52), 1.0 - exp(-delta * 4.0))
		h["w"] = move_toward(h["w"], want, delta * 1.9)
		var w: float = h["w"]
		var out := h.duplicate()
		out["w"] = w * w * (3.0 - 2.0 * w)
		if side == 0:
			p["lay"] = [out, out]
		else:
			p["lay"][1] = out
	if e["d"].get("name", "") == "officer":
		var r: Dictionary = e["rest"][1]
		_finger = (r["at"] as Vector3) + (r["dir"] as Vector3) * 0.10 if r["point"] else on_table(Vector2(-0.25, -0.15))
	if b.has("act"):
		if p["lay"][0]["w"] < 0.02 and p["lay"][1]["w"] < 0.02:
			p.erase("lay")
		else:
			p.erase("act")  # first the hands leave the table
	var see := on_table(Vector2(-0.10, -0.10))
	match String(b["eyes"]):
		"finger":
			see = _finger
		"out":
			see = Vector3(6.0, 1.4, 9.0)
		"map":
			pass
		_:
			if _by_name.has(b["eyes"]):
				see = (_by_name[b["eyes"]] as SoldierModel).head_world() + Vector3(0.0, 0.05, 0.0)
	if e["eyes"] == Vector3.ZERO:
		e["eyes"] = see
	e["eyes"] = (e["eyes"] as Vector3).lerp(see, 1.0 - exp(-delta * 4.0))
	p["eyes"] = e["eyes"]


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
