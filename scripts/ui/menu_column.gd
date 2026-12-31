class_name MenuColumn
extends Node3D
## The company on the march behind the command post: two files, one on each side of the road, without
## end. The Germans march east (to the right, as on every map of the game), the Soviets west. Every
## man has his own step, his own load and his own way of carrying it; all cover the same ground.

const SoldierModel := preload("res://scripts/units/soldier_model.gd")
const PACE := 1.12  # m/s, the whole company
const HALF := 21.0  # metres either way from the middle of the picture; there a man begins again
const GAP := 2.7  # between one man and the next
const FILES := [-1.25, 1.25]  # the two files, from the middle of the road
const VERGES := 2.45  # when vehicles have the road
const STEPS := ["walk", "walk:b", "walk:c", "walk:d"]

var height_fn: Callable
var road_fn: Callable  # z of the middle of the road at x
var verges := false  # set before setup: the files keep to the edges of the road
var _men: Array = []
var _way := 1.0  # +1 to the right


func setup(german: bool, heights: Callable, road: Callable) -> void:
	height_fn = heights
	road_fn = road
	_way = 1.0 if german else -1.0
	scale = Vector3.ONE / WorldMetrics.SOLDIER_SCALE  # full size, like the men at the table
	var fac: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/factions.json"))["germany" if german else "soviet"]
	var rifle := "Kar98k" if german else "Mosin-Nagant 91/30"
	var rng := RandomNumberGenerator.new()
	rng.seed = 2206
	var depot := Wardrobe.company("de" if german else "su", randi() % 1000)  # another company every time
	var each := roundi(HALF * 2.0 / GAP)
	if int(Settings.video.get("quality", 1)) == 0:
		each = roundi(each * 0.6)
	for f in range(FILES.size()):
		for i in range(each):
			var role := "rifleman"
			var kind := "rifle"
			var gun := rifle
			var rank := "private"
			match (i + f * 5) % 11:
				2:
					role = "mg"
					kind = "mg"
					gun = "MG 34" if german else "DP-28"
				5:
					rank = "nco"
					kind = "smg"
					gun = "MP 40" if german else "PPSh-41"
				8:
					role = "medic" if f == 0 else "rifleman"
			var m := SoldierModel.new()
			m.height_fn = _ground
			add_child(m)
			m.build(fac, kind, role, {"rank": rank, "seed": 300 + f * 100 + i * 7, "weapon_name": gun, "depot": depot})
			m.go_on_stage()
			var e := {"m": m, "file": signf(FILES[f]) * (VERGES + rng.randf() * 0.3) if verges else FILES[f] + rng.randf_range(-0.22, 0.22), "x": -HALF + (i + 0.5 * f) * HALF * 2.0 / each + rng.randf_range(-0.55, 0.55),
				"step": STEPS[rng.randi() % STEPS.size()] if kind != "mg" else "walk_heavy", "phase": rng.randf(), "gun": "slung" if kind == "rifle" and rng.randf() < 0.88 else "carry", "t": rng.randf() * 9.0, "worn": rng.randf(), "eyes": Vector3.ZERO}
			_men.append(e)
			for k in range(12):
				_step(e, 0.1)


func _ground(x: float, z: float) -> float:
	return height_fn.call(x, z)


func _physics_process(delta: float) -> void:
	for e in _men:
		_step(e, delta)


func _step(e: Dictionary, delta: float) -> void:
	e["t"] += delta
	e["x"] = wrapf(float(e["x"]) + PACE * _way * delta, -HALF, HALF)
	var x: float = e["x"]
	var z: float = float(road_fn.call(x)) + float(e["file"]) + sin(float(e["t"]) * 0.31) * 0.10
	var ahead := Vector2(_way, (float(road_fn.call(x + _way * 0.5)) - float(road_fn.call(x))) * 2.0)
	var m: SoldierModel = e["m"]
	m.transform = Transform3D(Basis(Vector3.UP, atan2(-ahead.x, -ahead.y)).scaled(m.scale), Vector3(x, _ground(x, z), z) / scale.x)
	m._home = m.transform
	e["phase"] = fposmod(float(e["phase"]) + PACE * delta / float(ClipLibrary.move(e["step"])["stride"]), 1.0)
	m.animate(delta, {"pose": "stand", "gun": e["gun"], "moving": true, "speed": PACE, "reload_t": -1.0, "edge": 0.5,
		"gait": [e["step"], e["step"], 0.0, e["phase"], 1.0], "bend": 0.06 + 0.26 * float(e["worn"]), "eyes": _tired_eyes(e, Vector3(x, _ground(x, z), z), ahead, delta)})


## Many hours on the road: most look at the heels of the man in front; now and then a head comes up,
## to the men at the halt or to the one marching beside.
func _tired_eyes(e: Dictionary, at: Vector3, ahead: Vector2, delta: float) -> Vector3:
	var on := Vector3(ahead.x, 0.0, ahead.y).normalized()
	var beat := fposmod(float(e["t"]) + float(e["worn"]) * 17.0, 17.0)
	var see := on * 3.2 + Vector3(0.0, lerpf(1.35, 0.55, float(e["worn"])), 0.0)
	if beat < 2.6:
		see = on * 4.0 + Vector3(0.0, 1.4, 5.0 if float(e["file"]) < 0.0 or absf(at.x) < 6.0 else -3.0)
	elif beat > 9.0 and beat < 10.6:
		see = on * 8.0 + Vector3(0.0, 1.7, 0.0)
	if e["eyes"] == Vector3.ZERO:
		e["eyes"] = see
	e["eyes"] = (e["eyes"] as Vector3).lerp(see, 1.0 - exp(-delta * 2.2))
	return at + (e["eyes"] as Vector3)
