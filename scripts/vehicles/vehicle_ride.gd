class_name VehicleRide
extends RefCounted
## Men getting into a vehicle, sitting in it and getting out again.
## The tank keeps the list of passengers; here is where each of them is and what he is doing:
##   in:   go (round the vehicle to a door) > queue > climb > enter > seated
##   out:  wait (his turn) > rise > over > down > off (a few steps to his place)
## The vehicle stands while somebody is on its side. Data in vehicles.json, model metres, -Z forward:
##   seats [x, floor, z, height of the seat, way he looks in degrees (0 forward, 90 left)]
##   doors [x, z, height of the edge he climbs over]

const WALK := 1.55
const RUN := 2.1
const TURN_RATE := 6.0
const EVERY := 0.55     # one man after the other over the same edge

var t                    # the tank
var men := {}            # soldier -> what he is doing
var _busy: Array = []    # per door: when the next man may use it
var _now := 0.0


func _init(tank) -> void:
	t = tank


# ---------------------------------------------------------------- places

func seat(i: int) -> Dictionary:
	var def: Dictionary = t.def
	if def.has("seats"):
		var s: Array = def["seats"][i % (def["seats"] as Array).size()]
		return {"at": Vector3(s[0], s[1], s[2]), "hip": float(s[3]), "yaw": deg_to_rad(float(s[4])), "deck": false}
	if not t.is_open_rider():
		# under the canvas nobody sees him: just behind the tailboard
		return {"at": Vector3(-0.35 if i % 2 == 0 else 0.35, 1.15, float(t.def.get("length", 5.0)) * 0.5 - 0.7), "hip": 1.55, "yaw": 0.0, "deck": false}
	var at: Vector3 = t.seat_deck(i)
	# on the deck of a tank he sits on the plate itself and looks outwards
	var out := 1.0 if at.x < 0.0 else -1.0
	return {"at": at, "hip": at.y, "yaw": out * (1.15 + 0.35 * sin(i * 2.4)), "deck": true}


func _doors() -> Array:
	var def: Dictionary = t.def
	if def.has("doors"):
		return def["doors"]
	var w: float = float(def.get("width", 2.4)) * 0.5
	var l: float = float(def.get("length", 5.0)) * 0.5
	if t.is_open_rider():
		var y: float = t.seat_deck(0).y
		return [[-w, 1.0, y], [w, 1.0, y]]
	return [[-0.35, l, 1.15], [0.35, l, 1.15]]  # over the tailboard, under the canvas


func _free_seat() -> int:
	var used := {}
	for s in men:
		if men[s]["seat"] >= 0 and men[s]["kind"] == "in":
			used[men[s]["seat"]] = true
	var i := 0
	while used.has(i):
		i += 1
	return i


func _body() -> Transform3D:
	return (t.model.body as Node3D).global_transform if t.model != null and t.model.body != null else t.global_transform.scaled_local(Vector3.ONE * WorldMetrics.VEHICLE_SCALE)


func _ground(l: Vector3) -> Vector3:
	return t.battle.terrain.on_ground(_body() * l)


## Round the hull, not through it: corners between a and b (model metres, flat).
func _round(a: Vector3, b: Vector3) -> Array:
	var w: float = float(t.def.get("width", 2.2)) * 0.5 + 0.35
	var l: float = float(t.def.get("length", 5.0)) * 0.5 + 0.35
	var box := Rect2(-w + 0.1, -l + 0.1, 2.0 * w - 0.2, 2.0 * l - 0.2)
	var clear := func(p: Vector3, q: Vector3) -> bool:
		for k in 13:
			var m := p.lerp(q, k / 12.0)
			if box.has_point(Vector2(m.x, m.z)):
				return false
		return true
	if clear.call(a, b):
		return [a, b]
	var c := [Vector3(-w, 0, -l), Vector3(w, 0, -l), Vector3(w, 0, l), Vector3(-w, 0, l)]
	var best: Array = []
	var cost := INF
	for i in 4:
		var one: float = a.distance_to(c[i]) + c[i].distance_to(b)
		if one < cost and clear.call(a, c[i]) and clear.call(c[i], b):
			cost = one
			best = [a, c[i], b]
		for j in [(i + 1) % 4, (i + 3) % 4]:
			var two: float = a.distance_to(c[i]) + c[i].distance_to(c[j]) + c[j].distance_to(b)
			if two < cost and clear.call(a, c[i]) and clear.call(c[j], b):
				cost = two
				best = [a, c[i], c[j], b]
	return best if not best.is_empty() else [a, b]


func _pick_door(from: Vector3) -> int:
	var d := _doors()
	if _busy.size() != d.size():
		_busy.resize(d.size())
		_busy.fill(0.0)
	var best := 0
	var cost := INF
	for i in d.size():
		var c: float = Vector2(from.x - float(d[i][0]), from.z - float(d[i][1])).length() + maxf(0.0, float(_busy[i]) - _now) * 0.8
		if c < cost:
			cost = c
			best = i
	return best


## Where he stands on the ground before he climbs, and the edge he climbs over.
func _edge(i: int) -> Array:
	var d: Array = _doors()[i]
	var rim := Vector3(float(d[0]), float(d[2]), float(d[1]))
	var l: float = float(t.def.get("length", 5.0)) * 0.5
	var foot := Vector3(rim.x, 0.0, rim.z)
	if absf(rim.z) > l - 0.45:
		foot.z = signf(rim.z) * (l + 0.40)
	else:
		foot.x = signf(rim.x) * (maxf(absf(rim.x), float(t.def.get("width", 2.2)) * 0.5) + 0.40)
	return [foot, rim]


# ---------------------------------------------------------------- in and out

func board(s, seated: bool) -> void:
	var m := {"kind": "in", "do": "seated", "seat": _free_seat(), "u": 0.0, "yaw": 0.0, "at": Vector3.ZERO}
	var sd := seat(m["seat"])
	m["at"] = sd["at"]
	m["yaw"] = sd["yaw"]
	var from: Vector3 = _body().affine_inverse() * s.global_position
	from.y = 0.0
	if not seated and s.global_position.distance_to(t.global_position) < 9.0:
		var i := _pick_door(from)
		var e := _edge(i)
		m["door"] = i
		m["do"] = "go"
		m["path"] = _round(from, e[0])
		m["leg"] = 0
		m["at"] = from
		m["yaw"] = wrapf(s._body_yaw - _yaw(), -PI, PI) if s._body_yaw != INF else 0.0
	men[s] = m


## He is no longer a passenger. True if he now climbs out by himself; the drop is where he ends up.
func leave(s, drop: Vector3, hurry: bool) -> bool:
	if not men.has(s):
		return false
	var m: Dictionary = men[s]
	if m["do"] in ["go", "queue"]:
		men.erase(s)  # he never got on board: he stays where he is
		_let_go(s)
		s.global_position = t.battle.terrain.on_ground(s.global_position)
		return true
	var inside: Vector3 = m["at"]
	var i := _pick_door(inside)
	m["kind"] = "out"
	m["door"] = i
	m["drop"] = drop
	m["fast"] = 1.7 if hurry else 1.0
	m["wait"] = maxf(float(_busy[i]) - _now, 0.0)
	if hurry:
		m["wait"] *= 0.6
	_busy[i] = maxf(float(_busy[i]), _now) + EVERY
	m["do"] = "wait" if m["do"] == "seated" else "over"
	m["u"] = 0.0
	m["from"] = inside
	s.leaving = t
	return true


func forget(s) -> void:
	men.erase(s)
	_let_go(s)


func _let_go(s) -> void:
	if is_instance_valid(s):
		s.leaving = null
		s.ride_p = {}
		s.ride_tilt = Basis.IDENTITY


## Somebody is on the side of the vehicle: it does not drive off.
func holds() -> bool:
	for s in men:
		if men[s]["do"] not in ["seated", "off"]:
			return true
	return false


func _yaw() -> float:
	var f := _body().basis
	return atan2(f.z.x, f.z.z)


## After the vehicle has moved: puts every man in his place and draws him.
func tick(delta: float) -> void:
	_now += delta
	if men.is_empty():
		return
	var body := _body()
	var yaw := _yaw()
	var tilt := (body.basis.orthonormalized() * Basis(Vector3.UP, yaw).inverse()).orthonormalized()
	for s in men.keys():
		if not is_instance_valid(s):
			men.erase(s)
			continue
		var m: Dictionary = men[s]
		if m["kind"] == "out" and not s.is_active():
			forget(s)
			if s.state != s.State.DOWN and s.state != s.State.DEAD:
				s.global_position = m["drop"]
			continue
		var on_ground := _step(s, m, delta, body, yaw)
		if not men.has(s):
			continue
		s.global_position = m["world"] if on_ground else body * (m["at"] as Vector3)
		s._body_yaw = wrapf(yaw + float(m["yaw"]), -PI, PI)
		s.facing = Vector3(-sin(s._body_yaw), 0.0, -cos(s._body_yaw))
		s.ride_tilt = Basis.IDENTITY if on_ground else tilt
		s.visible = t.is_open_rider() or m["do"] not in ["seated", "wait", "rise"] and not (m["do"] == "enter" and m["u"] > 0.4)
		s._update_visuals()


func _look(m: Dictionary, want: float, delta: float, fast := 1.0) -> void:
	m["yaw"] = rotate_toward(float(m["yaw"]), want, TURN_RATE * fast * delta)


func _walk(s, m: Dictionary, to: Vector3, speed: float, delta: float, yaw: float) -> bool:
	var here: Vector3 = m["world"] if m.has("world") else t.battle.terrain.on_ground(s.global_position)
	var way := to - here
	way.y = 0.0
	var step := speed * delta
	var there := way.length() <= step
	here = t.battle.terrain.on_ground(to if there else here + way.normalized() * step)
	m["world"] = here
	if way.length() > 0.02:
		_look(m, wrapf(atan2(-way.x, -way.z) - yaw, -PI, PI), delta, 1.5)
	s.ride_p = {"pose": "stand", "moving": true, "speed": speed, "gun": "carry"}
	return there


## One step of what he is doing. True while he is on the ground.
func _step(s, m: Dictionary, delta: float, body: Transform3D, yaw: float) -> bool:
	var fast: float = m.get("fast", 1.0)
	match m["do"]:
		"go":
			var path: Array = m["path"]
			var i: int = m["leg"]
			if i + 1 >= path.size():
				m["do"] = "queue"
				m["wait"] = 0.0
			elif _walk(s, m, _ground(path[i + 1]), WALK, delta, yaw):
				m["leg"] = i + 1
			return true
		"queue":
			var e := _edge(m["door"])
			m["world"] = _ground(e[0])
			_look(m, _towards(e[0], e[1], m["yaw"]), delta)
			s.ride_p = {"pose": "stand", "moving": false, "speed": 0.0, "gun": "carry"}
			if _now >= float(_busy[m["door"]]):
				_busy[m["door"]] = _now + EVERY
				m["do"] = "climb"
				m["u"] = 0.0
				m["from"] = body.affine_inverse() * (m["world"] as Vector3)
			return true
		"climb":
			var e2 := _edge(m["door"])
			var a: Vector3 = m["from"]
			var rim: Vector3 = e2[1]
			var high := (rim.y - a.y) * WorldMetrics.VEHICLE_SCALE
			m["u"] = minf(1.0, float(m["u"]) + delta / (1.15 if high > 0.5 else 0.6))
			var u: float = m["u"]
			var up := smoothstep(0.10, 0.80, u)
			var over := smoothstep(0.55, 1.0, u)
			m["at"] = Vector3(lerpf(a.x, rim.x, over), lerpf(a.y, rim.y, up), lerpf(a.z, rim.z, over))
			_look(m, _towards(a, rim, m["yaw"]), delta)
			if high > 0.5:
				s.ride_p = {"pose": "stand", "moving": false, "gun": "slung", "afloat": true, "act": "climb_high", "act_t": lerpf(0.12, 0.95, u)}
			else:
				s.ride_p = {"pose": "crouch", "moving": true, "speed": 0.7, "gun": "carry", "afloat": true}
			if u >= 1.0:
				m["do"] = "enter"
				m["u"] = 0.0
				m["from"] = m["at"]
			return false
		"enter":
			var sd := seat(m["seat"])
			m["u"] = minf(1.0, float(m["u"]) + delta / 1.15)
			var u2: float = m["u"]
			var to: Vector3 = sd["at"]
			var from: Vector3 = m["from"]
			var go := smoothstep(0.0, 0.6, u2)
			m["at"] = Vector3(lerpf(from.x, to.x, go), lerpf(from.y, to.y, smoothstep(0.15, 0.6, u2)), lerpf(from.z, to.z, go))
			_look(m, sd["yaw"], delta)
			_seated(s, m, sd, smoothstep(0.45, 1.0, u2))
			if u2 >= 1.0:
				m["do"] = "seated"
				if not t.is_open_rider():
					s.collision_layer = 0  # inside, nothing hits him but what hits the lorry
			return false
		"seated":
			var sd2 := seat(m["seat"])
			m["at"] = sd2["at"]
			_look(m, sd2["yaw"], delta)
			_seated(s, m, sd2, 1.0)
			return false
		"wait":
			m["wait"] = float(m["wait"]) - delta
			_seated(s, m, seat(m["seat"]), 1.0)
			if float(m["wait"]) <= 0.0:
				m["do"] = "rise"
				m["u"] = 0.0
			return false
		"rise":
			m["u"] = minf(1.0, float(m["u"]) + delta * fast / 0.5)
			var e3 := _edge(m["door"])
			_look(m, _towards(m["from"], e3[1], m["yaw"]), delta, fast)
			_seated(s, m, seat(m["seat"]), 1.0 - smoothstep(0.0, 1.0, m["u"]))
			if float(m["u"]) >= 1.0:
				m["do"] = "over"
				m["u"] = 0.0
			return false
		"over":
			m["u"] = minf(1.0, float(m["u"]) + delta * fast / 0.65)
			var rim2: Vector3 = _edge(m["door"])[1]
			var f: Vector3 = m["from"]
			var u3 := smoothstep(0.0, 1.0, m["u"])
			m["at"] = Vector3(lerpf(f.x, rim2.x, u3), lerpf(f.y, rim2.y, smoothstep(0.0, 0.7, m["u"])), lerpf(f.z, rim2.z, u3))
			_look(m, _towards(f, rim2, m["yaw"]), delta, fast)
			s.ride_p = {"pose": "crouch", "moving": true, "speed": 0.9, "gun": "low", "afloat": true}
			if float(m["u"]) >= 1.0:
				m["do"] = "down"
				m["u"] = 0.0
				m["land"] = _ground(_edge(m["door"])[0])
			return false
		"down":
			var rim3: Vector3 = _edge(m["door"])[1]
			var land: Vector3 = body.affine_inverse() * (m["land"] as Vector3)
			var h := maxf(0.05, (rim3.y - land.y) * WorldMetrics.VEHICLE_SCALE)
			var secs := maxf(0.34, sqrt(2.0 * h / 5.5))
			m["u"] = minf(1.0, float(m["u"]) + delta / secs)
			var u4: float = m["u"]
			m["at"] = Vector3(lerpf(rim3.x, land.x, u4), lerpf(rim3.y, land.y, u4 * u4) + 0.10 * sin(u4 * PI), lerpf(rim3.z, land.z, u4))
			s.ride_p = {"pose": "crouch" if u4 > 0.75 else "stand", "moving": false, "gun": "low", "afloat": true}
			if h > 0.45:
				s.ride_p.merge({"act": "drop_in", "act_t": lerpf(0.15, 0.55, u4)})
			if u4 >= 1.0:
				m["do"] = "off"
				m["world"] = m["land"]
				m["u"] = 0.0
				t.battle.sound.foley("bodyfall" if h > 0.6 else "cloth", m["land"], -12.0)
			return false
		"off":
			m["u"] = float(m["u"]) + delta
			if float(m["u"]) < 0.28:  # his knees take it
				s.ride_p = {"pose": "crouch", "moving": false, "gun": "low"}
				return true
			if _walk(s, m, m["drop"], RUN if fast > 1.0 else WALK, delta, yaw) or float(m["u"]) > 5.0:
				s.global_position = m["drop"]
				forget(s)
			return true
	return false


func _towards(a: Vector3, b: Vector3, else_yaw: float) -> float:
	var d := b - a
	return atan2(-d.x, -d.z) if Vector2(d.x, d.z).length() > 0.05 else else_yaw


## Sitting, w = how far down he already is.
func _seated(s, m: Dictionary, sd: Dictionary, w: float) -> void:
	var size: float = s.model.scale.y / WorldMetrics.VEHICLE_SCALE
	var at: Vector3 = sd["at"]
	var deck: bool = sd["deck"]
	var hip := (float(sd["hip"]) - at.y) / size + VehicleCrew.HIP_UP
	var fright: float = clampf(s.suppression / 70.0, 0.0, 1.0)
	var shake := 0.03 * sin(_now * 5.0 + float(m["seat"]) * 1.7) * clampf(absf(t.speed) / 3.0, 0.0, 1.0)
	var gun := "slung" if s.is_mortar() or String(s.weapon.get("type", "")) == "pistol" else "sit"
	s.ride_p = {"pose": "stand" if w > 0.5 else "crouch", "moving": false, "speed": 0.0, "gun": gun if w > 0.3 else "low", "afloat": true,
		"sit": {"hip": hip, "feet": 0.44 if deck else clampf(0.30 + hip * 0.2, 0.32, 0.42), "wide": 0.13, "lean": 0.08 + 0.40 * fright + shake, "w": w}}
