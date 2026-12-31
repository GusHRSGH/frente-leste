class_name VehicleRide
extends RefCounted
## Men getting into a vehicle, sitting in it and getting out again.
## The tank keeps the list of passengers; here is where each of them is and what he is doing:
##   in:   go (round the vehicle to a door) > queue > climb > enter > seated
##   out:  wait (his turn) > rise > over > down > off (a few steps to his place)
##   a crew bailing out: inside (unseen, waits for the hatch) > emerge > over > down > off
## The vehicle stands while somebody is on its side. Data in vehicles.json, model metres, -Z forward:
##   seats [x, floor, z, height of the seat, way he looks in degrees (0 forward, 90 left)]
##   doors [x, z, height of the edge he climbs over]
##   leaves [part of the model, axis, degrees when open, which doors it serves]: they open before the first man
##          and shut behind the last
## In an emergency, or while the vehicle rolls, men do not queue at a door: they go over the side.
## A crew takes back a tank it left (kind "crew"): up the side, along the deck, down through the hatch.

const WALK := 1.75
const RUN := 2.6
const TURN_RATE := 6.0
const EVERY := 0.55     # one man after the other over the same edge
const JUMP_BELOW := 3.4  # m/s of the real vehicle: faster than that nobody jumps

var t                    # the tank
var men := {}            # soldier -> what he is doing
var _busy: Array = []    # per door: when the next man may use it
var _now := 0.0
var _leaf: Array = []    # how far each door or tailboard is open, 0..1
var _leaf_until: Array = []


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
	if i < 0:
		return _side_edge(i)
	var d: Array = _doors()[i]
	var rim := Vector3(float(d[0]), float(d[2]), float(d[1]))
	var l: float = float(t.def.get("length", 5.0)) * 0.5
	var foot := Vector3(rim.x, 0.0, rim.z)
	if absf(rim.z) > l - 0.45:
		foot.z = signf(rim.z) * (l + 0.40)
	else:
		foot.x = signf(rim.x) * (maxf(absf(rim.x), float(t.def.get("width", 2.2)) * 0.5) + 0.40)
	return [foot, rim]


## Over the side: -1 left, -2 right, at the height of the wall next to his seat (kept in the man's own record).
func _side_edge(i: int) -> Array:
	var sx := -1.0 if i == -1 else 1.0
	var w: float = float(t.def.get("width", 2.2)) * 0.5
	return [Vector3(sx * (w + 0.45), 0.0, _side_z), Vector3(sx * w * 0.86, _side_y if _side_y > 0.0 else float(t.def.get("side_h", t.def.get("hull_height", 1.5))), _side_z)]

var _called_out := false
var _side_z := 0.0
var _side_y := 0.0  # a cab door is lower than the side


## The edge this man uses.
func _his(m: Dictionary) -> Array:
	_side_z = float(m.get("z", 0.0))
	_side_y = float(m.get("sill", 0.0))
	return _edge(m["door"])


## Doors and tailboards move for whoever is about to use them.
func _tick_leaves(delta: float) -> void:
	var L: Array = t.def.get("leaves", [])
	if L.is_empty() or t.model == null or not t.model.has_method("set_leaf"):
		return
	if _leaf.size() != L.size():
		_leaf.resize(L.size())
		_leaf.fill(0.0)
		_leaf_until.resize(L.size())
		_leaf_until.fill(-1.0)
	for s in men:
		var m: Dictionary = men[s]
		if m.get("door", -1) < 0:
			continue
		if m["do"] in ["queue", "climb", "rise", "over", "down"] or (m["do"] == "wait" and float(m["wait"]) < 0.5) or (m["do"] == "enter" and float(m["u"]) < 0.5) \
				or (m["do"] == "go" and int(m["leg"]) >= (m["path"] as Array).size() - 2):
			for i in L.size():
				if (L[i][3] as Array).has(float(m["door"])) or (L[i][3] as Array).has(int(m["door"])):
					_leaf_until[i] = _now + 1.3
	for i in L.size():
		var want := 1.0 if _now < float(_leaf_until[i]) else 0.0
		if _leaf[i] == want:
			continue
		if _leaf[i] == 0.0 or _leaf[i] == 1.0:
			t.battle.sound.foley("cab_door" if _cab() else "hatch", t.global_position, -2.0 if want > 0.0 else 1.0)
		_leaf[i] = move_toward(float(_leaf[i]), want, delta / 0.55)
		t.model.set_leaf(i, float(L[i][2]) * smoothstep(0.0, 1.0, _leaf[i]))


func _door_open(door: int) -> bool:
	var L: Array = t.def.get("leaves", [])
	for i in L.size():
		if door >= 0 and i < _leaf.size() and ((L[i][3] as Array).has(float(door)) or (L[i][3] as Array).has(door)) and float(_leaf[i]) < 0.7:
			return false
	return true


# ---------------------------------------------------------------- in and out

## A man takes a place in the crew of a tank that was left standing.
func man_up(s) -> void:
	var from: Vector3 = _body().affine_inverse() * s.global_position
	from.y = 0.0
	var m := {"kind": "crew", "do": "go", "seat": -1, "u": 0.0, "at": from, "door": -1 if from.x < 0.0 else -2, "z": 0.25, "leg": 0,
		"yaw": wrapf(s._body_yaw - _yaw(), -PI, PI) if s._body_yaw != INF else 0.0}
	if _cab():
		m["z"] = -0.75
		m["sill"] = 1.05
	m["path"] = _round(from, _his(m)[0])
	men[s] = m


## One of the crew leaves for good: out of the hatch (or up from his seat, if one can see him in it), over the
## side and down. He is put into the vehicle here; every metre from there to the ground he covers himself.
func crew_out(s, post: String, side: float, wait: float) -> void:
	var body := _body()
	var place = t.model.posts.place_of(post) if t.model.posts != null else null
	var m := {"kind": "out", "do": "inside", "seat": -1, "u": 0.0, "wait": wait, "fast": 1.25, "hurry": true, "yaw": 0.0, "door": -1 if side < 0.0 else -2}
	if place != null:
		var at: Vector3 = body.affine_inverse() * (place as Vector3)
		m["at"] = at
		m["seated"] = true
		if absf(at.x) > 0.2:
			m["door"] = -1 if at.x < 0.0 else -2  # his own side
		if _cab() or t.def.has("doors") and absf(float(t.def["doors"][0][0])) > 0.5:
			m["sill"] = at.y + 0.1  # an open car or a cab: he steps out at the side
	elif _cab():
		var sx := -1.0 if men.values().filter(func(o): return o.has("sill")).size() % 2 == 0 else 1.0
		m["at"] = Vector3(sx * 0.42, 1.0, -0.75)
		m["door"] = -1 if sx < 0.0 else -2
		m["sill"] = 1.05
		m["seated"] = true
	else:
		m["at"] = _hatch_at(body) - Vector3(0.0, 1.6, 0.0)
	var most := float(t.def.get("length", 5.0)) * 0.32
	# Each man has a place of his own on the edge and on the ground: two never come down on one another.
	var mates := men.values().filter(func(o): return o["kind"] == "out" and o["door"] == m["door"] and o.has("drop"))
	var hatch: float = (m["at"] as Vector3).z
	m["z"] = clampf(hatch, -most, most)
	if not mates.is_empty() and not m.has("sill"):
		var best := -1.0
		for i in 9:
			var z := clampf(hatch + (i - 4) * 0.42, -most, most)
			var free := 9.0
			for o in mates:
				free = minf(free, absf(float(o["z"]) - z))
			var worth := minf(free, 1.0) - absf(z - hatch) * 0.12
			if worth > best:
				best = worth
				m["z"] = z
	var foot := _ground(_his(m)[0])
	var out: Vector3 = body.basis.x.normalized() * (-1.0 if m["door"] == -1 else 1.0)
	var along: Vector3 = body.basis.z.normalized()
	var wide := -1.0
	for i in 12:
		var p: Vector3 = t._drop_place(foot + out * randf_range(0.7, 2.0) + along * randf_range(-1.1, 1.1))
		var free := 9.0
		for o in men.values():
			if o.has("drop"):
				free = minf(free, p.distance_to(o["drop"]))
		if free > wide:
			wide = free
			m["drop"] = p
		if free > 1.0:
			break
	men[s] = m
	s.leaving = t
	s.collision_layer = 0
	s.global_position = body * (m["at"] as Vector3)
	s.visible = false


## A lorry: its crew sits in a cab.
func _cab() -> bool:
	return String(t.def.get("model", "")) in ["opel_blitz", "zis5", "studebaker", "bm13_katyusha", "bm13_zis6", "gaz_aaa_4m"]


func _hatch_at(body: Transform3D) -> Vector3:
	var h: Node3D = t.model.hatch if t.model != null else null
	if h == null or not is_instance_valid(h):
		return Vector3(0.0, float(t.def.get("hull_height", 1.5)) + 0.3, 0.3)
	return body.affine_inverse() * h.global_position + Vector3(0.22 if absf(h.position.x) > 0.3 else 0.0, 0.0, 0.0)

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
	# Rolling, or the thing is on fire: over the nearest side, all at once.
	var rolls: bool = absf(t.speed) / WorldMetrics.VEHICLE_SCALE > 0.8
	if t.is_open_rider() and t.def.has("seats") and (hurry or rolls):
		i = -1 if inside.x < 0.0 or (inside.x == 0.0 and randf() < 0.5) else -2
		m["z"] = inside.z
	m["jump"] = rolls
	if i < 0 and not rolls:
		var foot := _ground(_his({"door": i, "z": inside.z})[0])
		drop = t._drop_place(foot + _body().basis.x.normalized() * (-1.0 if i == -1 else 1.0) * randf_range(0.6, 1.3))
	if rolls:
		var f: Vector3 = t.hull_forward() * signf(t.speed)
		var side: Vector3 = _body().basis.x.normalized() * (-1.0 if inside.x < 0.0 else 1.0)
		drop = t._drop_place(s.global_position + side * 2.1 + f * randf_range(1.2, 2.4))
	m["kind"] = "out"
	m["door"] = i
	m["drop"] = drop
	m["fast"] = 1.7 if hurry else 1.0
	if i < 0:
		m["wait"] = randf_range(0.0, 0.45) + 0.28 * float(int(m["seat"]) / 2 % 3)
	else:
		m["wait"] = maxf(float(_busy[i]) - _now, 0.0) * (0.6 if hurry else 1.0)
		_busy[i] = maxf(float(_busy[i]), _now) + EVERY
	m["hurry"] = hurry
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
		if men[s]["do"] not in ["seated", "off"] and not men[s].get("jump", false):
			return true
	return false


func _yaw() -> float:
	var f := _body().basis
	return atan2(f.z.x, f.z.z)


## After the vehicle has moved: puts every man in his place and draws him.
func tick(delta: float) -> void:
	_now += delta
	_tick_leaves(delta)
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
		s.visible = m["do"] != "inside" and (m["kind"] == "crew" or m.get("seat", 0) < 0 or t.is_open_rider() or m["do"] not in ["seated", "wait", "rise"] and not (m["do"] == "enter" and m["u"] > 0.4))
		s._update_visuals()


func _look(m: Dictionary, want: float, delta: float, fast := 1.0) -> void:
	m["yaw"] = rotate_toward(float(m["yaw"]), want, TURN_RATE * fast * delta)


func _walk(s, m: Dictionary, to: Vector3, speed: float, delta: float, yaw: float) -> bool:
	var here: Vector3 = m["world"] if m.has("world") else t.battle.terrain.on_ground(s.global_position)
	var way := to - here
	way.y = 0.0
	s.posture = s.Posture.STAND
	var step: float = s._gait_step(speed, delta)  # his steps carry him, here as anywhere
	var there := way.length() <= step
	here = t.battle.terrain.on_ground(to if there else here + way.normalized() * step)
	m["world"] = here
	if way.length() > 0.02:
		_look(m, wrapf(atan2(-way.x, -way.z) - yaw, -PI, PI), delta, 1.5)
	s.ride_p = {"pose": "stand", "moving": true, "speed": speed, "gun": "carry", "gait": s._gait}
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
			var e := _his(m)
			m["world"] = _ground(e[0])
			_look(m, _towards(e[0], e[1], m["yaw"]), delta)
			s.ride_p = {"pose": "stand", "moving": false, "speed": 0.0, "gun": "carry"}
			var free: bool = _door_open(m["door"]) if m["door"] >= 0 else not men.values().any(func(o): return o["do"] in ["climb"] and o["door"] == m["door"])
			if free and (m["door"] < 0 or _now >= float(_busy[m["door"]])):
				if m["door"] >= 0:
					_busy[m["door"]] = _now + EVERY
				m["do"] = "climb"
				m["u"] = 0.0
				m["from"] = body.affine_inverse() * (m["world"] as Vector3)
			return true
		"climb":
			var e2 := _his(m)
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
				if m["kind"] == "crew" and _cab():  # in at the cab door
					t.battle.sound.foley("cab_door", s.global_position, -2.0)
					men.erase(s)
					_let_go(s)
					t.take_post(s)
					return false
				m["do"] = "cross" if m["kind"] == "crew" else "enter"
				m["u"] = 0.0
				m["from"] = m["at"]
			return false
		"cross":  # bent over, up on the turret, to the open hatch
			var h: Vector3 = _hatch_at(body)
			var f0: Vector3 = m["from"]
			m["u"] = minf(1.0, float(m["u"]) + delta / 1.35)
			var c: float = m["u"]
			var cu := smoothstep(0.0, 1.0, c)
			m["at"] = Vector3(lerpf(f0.x, h.x, cu), lerpf(f0.y, h.y, smoothstep(0.25, 0.7, c)), lerpf(f0.z, h.z, cu))
			_look(m, _towards(f0, h, m["yaw"]) if c < 0.8 else 0.0, delta)
			s.ride_p = {"pose": "crouch", "moving": c < 0.92, "speed": 0.8, "gun": "slung", "afloat": true}
			if c >= 1.0:
				m["do"] = "hatch"
				m["u"] = 0.0
			return false
		"hatch":  # feet first, hands on the rim
			var h2: Vector3 = _hatch_at(body)
			m["u"] = minf(1.0, float(m["u"]) + delta / 1.0)
			var cd: float = m["u"]
			m["at"] = h2 - Vector3(0.0, 1.75 * smoothstep(0.0, 1.0, cd), 0.0)
			_look(m, 0.0, delta)
			s.ride_p = {"pose": "stand", "moving": false, "gun": "slung", "afloat": true, "bend": 0.25 * sin(cd * PI)}
			if cd >= 1.0:
				men.erase(s)
				_let_go(s)
				t.take_post(s)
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
			if float(m["wait"]) <= 0.0 and _door_open(m["door"]):
				m["do"] = "rise"
				m["u"] = 0.0
			return false
		"inside":
			m["wait"] = float(m["wait"]) - delta
			if float(m["wait"]) <= 0.0:
				m["do"] = "over" if m.has("seated") else "emerge"
				m["u"] = 0.0
				m["from"] = m["at"]
				s.collision_layer = 2
				if not _called_out:
					_called_out = true  # one of them shouts it, not all
					s.say("bail", false)
				if not m.has("seated"):
					t.battle.sound.foley("hatch", s.global_position, -5.0)
			return false
		"emerge":  # arms first, then a knee on the rim
			var h3: Vector3 = _hatch_at(body)
			m["u"] = minf(1.0, float(m["u"]) + delta * fast / 1.0)
			var e: float = m["u"]
			m["at"] = h3 - Vector3(0.0, 1.6 * (1.0 - smoothstep(0.0, 0.9, e)), 0.0)
			_look(m, _towards(h3, _his(m)[1], m["yaw"]), delta, fast)
			s.ride_p = {"pose": "crouch" if e > 0.75 else "stand", "moving": false, "gun": "none", "afloat": true, "act": "climb_high", "act_t": lerpf(0.30, 0.95, e)}
			if e >= 1.0:
				m["do"] = "over"
				m["u"] = 0.0
				m["from"] = m["at"]
			return false
		"rise":
			m["u"] = minf(1.0, float(m["u"]) + delta * fast / 0.5)
			var e3 := _his(m)
			_look(m, _towards(m["from"], e3[1], m["yaw"]), delta, fast)
			_seated(s, m, seat(m["seat"]), 1.0 - smoothstep(0.0, 1.0, m["u"]))
			if float(m["u"]) >= 1.0:
				m["do"] = "over"
				m["u"] = 0.0
			return false
		"over":
			m["u"] = minf(1.0, float(m["u"]) + delta * fast / 0.65)
			var rim2: Vector3 = _his(m)[1]
			var f: Vector3 = m["from"]
			var u3 := smoothstep(0.0, 1.0, m["u"])
			m["at"] = Vector3(lerpf(f.x, rim2.x, u3), lerpf(f.y, rim2.y, smoothstep(0.0, 0.7, m["u"])), lerpf(f.z, rim2.z, u3))
			_look(m, _towards(f, rim2, m["yaw"]), delta, fast)
			s.ride_p = {"pose": "crouch", "moving": true, "speed": 0.9, "gun": "low", "afloat": true}
			if m["door"] < 0:  # low over the wall, a hand on it
				m["at"].y -= 0.4 * smoothstep(0.0, 0.6, m["u"])
				s.ride_p = {"pose": "crouch", "moving": false, "gun": "low", "afloat": true, "act": "drop_in", "act_t": lerpf(0.0, 0.15, m["u"])}
			if float(m["u"]) >= 1.0:
				m["do"] = "down"
				m["u"] = 0.0
				m["land"] = _ground(_his(m)[0])
				if m.get("jump", false):  # he keeps some of the way the vehicle has on
					m["land"] = t.battle.terrain.on_ground((m["land"] as Vector3) + t.hull_forward() * t.speed * 0.45)
			return false
		"down":
			var rim3: Vector3 = _his(m)[1]
			var land: Vector3 = body.affine_inverse() * (m["land"] as Vector3)
			var h := maxf(0.05, (rim3.y - land.y) * WorldMetrics.VEHICLE_SCALE)
			var secs := maxf(0.34, sqrt(2.0 * h / 5.5))
			m["u"] = minf(1.0, float(m["u"]) + delta / secs)
			var u4: float = m["u"]
			if m["door"] < 0:
				rim3.y -= 0.4
			m["at"] = Vector3(lerpf(rim3.x, land.x, u4), lerpf(rim3.y, land.y, u4 * u4) + 0.10 * sin(u4 * PI), lerpf(rim3.z, land.z, u4))
			s.ride_p = {"pose": "crouch" if u4 > 0.75 else "stand", "moving": false, "gun": "low", "afloat": true}
			if h > 0.45:
				s.ride_p.merge({"act": "drop_in", "act_t": lerpf(0.15, 0.55, u4)})
			if u4 >= 1.0:
				m["do"] = "off"
				m["world"] = m["land"]
				m["u"] = 0.0
				t.battle.sound.foley("land" if h > 0.6 else "cloth", m["land"], -7.0)
				if h > 0.8 and randf() < 0.4:
					t.battle.sound.foley("effort", m["land"], -5.0)
				if m.get("hurry", false) or (m.get("jump", false) and randf() < 0.4):
					_tumble(s, m)
			return false
		"off":
			m["u"] = float(m["u"]) + delta
			# His knees take it; after a bad landing he is down on one knee a moment, then up and away
			# on his own feet. He never lies down here and nothing pushes him along the ground.
			if float(m["u"]) < maxf(0.28, float(m.get("tumble", 0.0))):
				s.ride_p = {"pose": "kneel" if m.has("tumble") else "crouch", "moving": false, "gun": "low"}
				return true
			if _walk(s, m, m["drop"], RUN if fast > 1.0 else WALK, delta, yaw) or float(m["u"]) > 5.0:
				forget(s)  # where he stands: he is never put anywhere he has not walked to
				_get_clear(s)
			return true
	return false


## Nobody stands about next to a fire that may reach the ammunition.
func _get_clear(s) -> void:
	if not t.on_fire or not s.is_active():
		return
	var away: Vector3 = s.global_position - t.global_position
	away.y = 0.0
	away = away.normalized().rotated(Vector3.UP, randf_range(-0.5, 0.5)) if away.length() > 0.1 else Vector3.RIGHT
	s.order_move(t._drop_place(s.global_position + away * randf_range(8.0, 12.0)), true, false)


## He lands badly. Out of a burning vehicle some are scorched or alight.
func _tumble(s, m: Dictionary) -> void:
	if randf() < 0.65:
		m["tumble"] = randf_range(0.45, 0.8)
	if m.get("hurry", false) and t.on_fire:
		s.model.set_burning(randf_range(0.3, 0.7))
		if randf() < 0.3:
			t.battle.vfx.man_alight(s, randf_range(1.5, 3.5))
			t.battle.sound.cry("scream", s, 2.0)
			s.take_hit(randf_range(15.0, 45.0), false, null, "torso", Vector3.ZERO)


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
