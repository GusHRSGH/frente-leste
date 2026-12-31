class_name VehicleCrew
extends RefCounted
## The men one can see at their posts in an open vehicle: the driver with both hands on the wheel,
## the gunner behind his weapon. Each is a SoldierModel, like the commander in a turret.
## Data: "men" in vehicles.json (from tools/blender/real_vehicles/measures.json). In model metres, -Z forward:
##   post    station of the tank's crew that this man is
##   at      [x, floor, z] under his hips
##   hip     height of the seat, or of his hips when he stands bent (no "sits")
##   on      "hull" or "turret": what he turns with (at is then measured from the turret's pivot)
##   wheel   [x, y, z, tilt, radius] of the steering wheel
##   grips   [[x, y, z, axis x, y, z, thickness], ...] left and right hand, from the pivot of the gun ("on_turret": of the turret)

const SoldierModel = preload("res://scripts/units/soldier_model.gd")
const HIP_UP := 0.075  # hips above the seat he sits on (his own metres)
const TURN := 1.15     # a gunner goes round his weapon this far; then he lets go

var men: Array = []
var _tm: Node3D
var _t := 0.0


func _init(tm: Node3D, body: Node3D, faction: Dictionary, def: Dictionary, seed_n: int) -> void:
	_tm = tm
	for d: Dictionary in def["men"]:
		var stand := Node3D.new()
		stand.scale = Vector3.ONE / WorldMetrics.VEHICLE_SCALE
		body.add_child(stand)
		var fig := SoldierModel.new()
		stand.add_child(fig)
		fig.build(faction, "pistol", "rifleman" if Wardrobe.vehicle(def)[0] == "tunic" else "crew", {"rank": "private", "arm": Wardrobe.vehicle(def)[1], "seed": seed_n * 7 + men.size() * 31 + 5})
		men.append({"d": d, "stand": stand, "fig": fig, "gone": false, "dead": 0.0, "grip": 0.0})


## crew: the tank's own list; without one (galleries) everybody is at his post.
func tick(delta: float, crew: Array, active: bool, steer: float) -> void:
	_t += delta
	var seen: bool = _tm.is_visible_in_tree()
	for m: Dictionary in men:
		var d: Dictionary = m["d"]
		var alive := true
		var here := true
		if not crew.is_empty():
			here = false
			alive = false
			for c: Dictionary in crew:
				if c["seat"] == d["post"] and not c["out"] and c["moving"] <= 0.0:
					here = true
					alive = alive or bool(c["alive"])
			if not active and alive:
				here = false  # he bailed out
		var stand: Node3D = m["stand"]
		stand.visible = here
		if not here or not seen:
			continue
		_pose(m, d, delta, alive, steer)


func _pose(m: Dictionary, d: Dictionary, delta: float, alive: bool, steer: float) -> void:
	var stand: Node3D = m["stand"]
	var fig: SoldierModel = m["fig"]
	var at := Vector3(d["at"][0], d["at"][1], d["at"][2])
	var yaw := deg_to_rad(float(d.get("yaw", 0.0)))
	var reach := true
	var tur: Node3D = _tm.turret
	if String(d.get("on", "hull")) == "turret" and tur != null:
		var a: float = wrapf(tur.rotation.y, -PI, PI)
		var most: float = PI if bool(d.get("round", false)) else TURN
		reach = absf(a) < most + 0.25
		a = clampf(a, -most, most)
		at = tur.position + Basis(Vector3.UP, a) * at
		yaw += a
	stand.position = at
	stand.rotation.y = yaw
	var size: float = fig.scale.y / WorldMetrics.VEHICLE_SCALE
	var sits: bool = d.get("sits", true)
	m["dead"] = move_toward(m["dead"], 0.0 if alive else 1.0, delta * 2.2)
	var dead: float = smoothstep(0.0, 1.0, m["dead"])
	var hip: float = (float(d["hip"]) - float(d["at"][1])) / size + (HIP_UP if sits else 0.0)
	if not sits:
		hip = lerpf(hip, 0.42, dead)
	var p := {"pose": "stand", "gun": "slung", "moving": false, "morale": 80.0, "afloat": true,
		"sit": {"hip": hip, "feet": float(d.get("feet", 0.40 if sits else 0.05)), "wide": float(d.get("wide", 0.12)),
			"lean": lerpf(float(d.get("lean", 0.05)), 0.95, dead), "w": 1.0}}
	if alive and reach:
		var on: Array = []
		if d.has("wheel"):
			on = _at_wheel(d["wheel"], steer)
		elif d.has("grips"):
			on = _at_gun(d)
		if not on.is_empty():
			p["grips"] = on
	fig.animate(delta, p)


## Ten to two on the rim; in a turn both hands go round with it, and it is never quite still.
func _at_wheel(w: Array, steer: float) -> Array:
	var c := Vector3(w[0], w[1], w[2])
	var tilt: float = w[3]
	var r: float = w[4]
	var up := Vector3(0.0, sin(tilt), -cos(tilt))   # along the rim's plane, away from him
	var out := Vector3(0.0, cos(tilt), sin(tilt))   # towards him
	var turn := clampf(steer * 2.0, -0.85, 0.85) + 0.05 * sin(_t * 1.7) + 0.03 * sin(_t * 4.1)
	var res: Array = []
	var xf: Transform3D = (_tm.body as Node3D).global_transform
	for side in 2:
		var a := (PI - 0.45 if side == 0 else 0.45) + turn
		var rim := Vector3.RIGHT * cos(a) + up * sin(a)
		var along := (Vector3.RIGHT * -sin(a) + up * cos(a)) * (1.0 if side == 0 else -1.0)
		res.append({"at": xf * (c + rim * r), "axis": xf.basis * along, "to": xf.basis * (-out + up * 0.35 - rim * 0.3), "r": 0.013})
	return res


func _at_gun(d: Dictionary) -> Array:
	var n: Node3D = _tm.turret if bool(d.get("on_turret", false)) else _tm.gun
	if n == null:
		return []
	var xf := n.global_transform
	var res: Array = []
	for g: Array in d["grips"]:
		res.append({"at": xf * Vector3(g[0], g[1], g[2]), "axis": xf.basis * Vector3(g[3], g[4], g[5]),
			"to": xf.basis * (Vector3(g[7], g[8], g[9]) if g.size() > 7 else Vector3(0.0, 0.0, -1.0)), "r": float(g[6])})
	return res


## Where a man of this post gets out of the vehicle (world), if he can be seen in it.
func place_of(station: String) -> Variant:
	for m: Dictionary in men:
		if m["d"]["post"] == station:
			return (m["stand"] as Node3D).global_position
	return null
