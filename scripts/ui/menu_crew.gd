class_name MenuCrew
extends Node3D
## The men of the halt behind the main menu: the soldiers of the battle, full size, living through
## captured movements (soldier_acts.gd). The officer leans on the table and follows the front with
## his finger, the others look where he points; a runner brings word from the road, one man keeps
## watch, the others rest while the company marches by (MenuColumn).

const SoldierModel := preload("res://scripts/units/soldier_model.gd")
const WALK := 1.15  # m/s
const RADIO_MAN := Vector2(-2.55, 1.55)  # on a crate, his set on another before him
const RADIO_SET := Vector3(-1.93, 0.42, 1.74)  # height over the ground

## Who, where (x, z), which way he looks (degrees, 0 = away from the camera), what he does in turn:
## [act, seconds] with 0 = once through the captured movement, "" = just standing. The men at the
## table follow TALK, the two on the crate share a cigarette (_smoke), one man has fallen out of the
## march and his sergeant stands by him (_verge); the signaller works his set (_signal); the crew of the halted tank comes with man_tank().
const MEN := [
	{"role": "officer", "rank": "officer", "gun": "none", "at": Vector2(-0.02, -0.20), "yaw": 182.0, "seed": 4, "name": "officer", "spot": "campaign", "lag": 0.0},
	{"role": "rifleman", "rank": "nco", "gun": "none", "at": Vector2(1.16, -0.24), "yaw": 168.0, "seed": 12, "name": "nco", "spot": "campaign", "lag": 0.28},
	{"role": "crew", "rank": "nco", "gun": "none", "at": Vector2(-0.92, 0.34), "yaw": 258.0, "seed": 61, "name": "tanker", "spot": "campaign", "lag": 0.55},
	{"role": "rifleman", "rank": "private", "gun": "rifle", "at": Vector2(6.3, -3.6), "yaw": -70.0, "seed": 21, "front": true, "name": "lookout",
		"spot": "watch", "answer": "signal_point",
		"do": [["binoculars", 14.0], ["", 3.0], ["drink", 0.0], ["", 2.0]]},
	{"role": "medic", "rank": "private", "gun": "none", "at": Vector2(-0.98, -1.02), "yaw": 205.0, "seed": 33,
		"do": [["sit_cover", 60.0]]},
	{"role": "rifleman", "rank": "private", "gun": "rifle", "at": Vector2(2.42, -1.30), "yaw": 160.0, "seed": 45, "spot": "sandbox", "keeps": true,
		"do": [["clean_rifle", 40.0], ["sit_cover", 12.0]]},
	{"role": "rifleman", "rank": "private", "gun": "none", "at": Vector2(3.40, -1.12), "yaw": 176.0, "seed": 57, "name": "smoker_a", "spot": "sandbox", "smoke": 0},
	{"role": "rifleman", "rank": "corporal", "gun": "none", "at": Vector2(4.06, -1.12), "yaw": 187.0, "seed": 73, "name": "smoker_b", "spot": "sandbox", "smoke": 1},
	{"role": "rifleman", "rank": "corporal", "gun": "rifle", "at": Vector2(-4.6, -6.0), "yaw": 180.0, "seed": 52,
		"walk": [Vector2(-4.6, -6.0), Vector2(-1.75, -0.55)], "gait": "run", "speed": 2.7, "halt": 9.0},
	{"role": "rifleman", "rank": "private", "gun": "none", "at": Vector2(1.55, -5.75), "yaw": 196.0, "seed": 89, "name": "worn_out", "verge": "sits"},
	{"role": "rifleman", "rank": "nco", "gun": "none", "at": Vector2(0.86, -5.72), "yaw": 262.0, "seed": 97, "name": "sergeant", "verge": "stands"},
	{"role": "rifleman", "rank": "corporal", "gun": "rifle", "carry": "slung", "at": Vector2(-2.45, -4.45), "yaw": 140.0, "seed": 118, "name": "guide", "spot": "new", "answer": "signal_point",
		"do": [["talk_b", 9.0], ["", 4.0], ["signal_point", 0.0], ["", 6.0]]},
	{"role": "rifleman", "rank": "corporal", "gun": "none", "at": RADIO_MAN, "yaw": -112.0, "seed": 131, "name": "signaller", "spot": "options", "radio": true},
]
## They argue over the map: one clock for all three, and everyone turns to whoever has the word, each
## after his own moment ("lag" in MEN). secs, then for each man:
## bend (how far he leans over), l and r (where that hand lies on the table: x right, y towards the
## camera; left out = the arm is free), say (a hand that talks, over that place), trace (points the
## right finger moves along), nod (seconds into the beat), eyes ("map", "finger", "out" or a man).
const TALK := [
	{"secs": 7.0,
		"officer": {"bend": 0.80, "l": Vector2(-0.20, -0.49), "trace": [Vector2(-0.52, -0.36), Vector2(-0.44, -0.24), Vector2(-0.30, -0.27), Vector2(-0.26, -0.20), Vector2(-0.26, -0.20)], "eyes": "finger"},
		"nco": {"bend": 0.58, "r": Vector2(0.52, -0.52), "l": Vector2(0.94, -0.53), "eyes": "finger"},
		"tanker": {"bend": 0.55, "l": Vector2(-0.93, -0.36), "eyes": "finger"}},
	{"secs": 4.4,  # the sergeant does not like it
		"officer": {"bend": 0.62, "l": Vector2(-0.20, -0.49), "r": Vector2(-0.60, -0.48), "eyes": "nco"},
		"nco": {"bend": 0.32, "l": Vector2(0.94, -0.53), "say": Vector2(0.60, -0.46), "eyes": "officer"},
		"tanker": {"bend": 0.30, "l": Vector2(-0.93, -0.36), "eyes": "nco"}},
	{"secs": 5.6,  # he shows another way
		"officer": {"bend": 0.70, "l": Vector2(-0.20, -0.49), "r": Vector2(-0.60, -0.48), "eyes": "finger"},
		"nco": {"bend": 0.72, "l": Vector2(0.94, -0.53), "trace": [Vector2(0.56, -0.46), Vector2(0.46, -0.34), Vector2(0.34, -0.36), Vector2(0.34, -0.36)], "eyes": "finger"},
		"tanker": {"bend": 0.60, "l": Vector2(-0.93, -0.36), "r": Vector2(-0.95, 0.04), "eyes": "finger"}},
	{"secs": 4.6,
		"officer": {"bend": 0.34, "l": Vector2(-0.20, -0.52), "say": Vector2(-0.46, -0.44), "eyes": "nco"},
		"nco": {"bend": 0.46, "r": Vector2(0.52, -0.52), "l": Vector2(0.94, -0.53), "eyes": "officer"},
		"tanker": {"bend": 0.10, "eyes": "officer"}},
	{"secs": 4.2,  # what the tanks can do
		"officer": {"bend": 0.40, "l": Vector2(-0.20, -0.49), "eyes": "tanker"},
		"nco": {"bend": 0.42, "r": Vector2(0.52, -0.52), "eyes": "tanker"},
		"tanker": {"bend": 0.26, "l": Vector2(-0.93, -0.36), "say": Vector2(-0.80, -0.08), "eyes": "officer"}},
	{"secs": 5.4,  # settled
		"officer": {"bend": 0.80, "l": Vector2(-0.20, -0.49), "trace": [Vector2(-0.30, -0.30), Vector2(-0.34, -0.20), Vector2(-0.34, -0.20)], "eyes": "finger"},
		"nco": {"bend": 0.58, "r": Vector2(0.52, -0.52), "l": Vector2(0.94, -0.53), "eyes": "finger"},
		"tanker": {"bend": 0.55, "l": Vector2(-0.93, -0.36), "eyes": "finger"}},
	{"secs": 3.4,
		"officer": {"bend": 0.60, "l": Vector2(-0.20, -0.49), "r": Vector2(-0.63, -0.50), "eyes": "nco"},
		"nco": {"bend": 0.40, "l": Vector2(0.94, -0.53), "eyes": "officer", "nod": 0.9},
		"tanker": {"bend": 0.15, "eyes": "officer", "nod": 1.5}},
	{"secs": 6.0,
		"officer": {"bend": 0.72, "l": Vector2(-0.20, -0.49), "r": Vector2(-0.63, -0.50), "eyes": "map"},
		"nco": {"bend": 0.12, "eyes": "out"},
		"tanker": {"bend": 0.55, "l": Vector2(-0.93, -0.36), "r": Vector2(-0.95, 0.04), "eyes": "map"}},
]
const SMOKE_HALF := 11.0  # seconds one man keeps the cigarette
const SEAT := 0.37  # the crate two men sit on

## Men with a "spot" belong to an option of the menu (MenuSpots). While the mouse is on it they look up,
## each after his own moment, at whoever is watching; when it is taken they answer with "answer".
var heed := ""
var watcher := Vector3(0.0, 1.0, 9.0)  # where the camera is
var _taken := ""
var _taken_t := 0.0

var height_fn: Callable
var _men: Array = []
var _by_name := {}
var _finger := Vector3.ZERO  # where the man with the word points
var _clock := 0.0
var _german := true
var _fac := {}
var _wisp: CPUParticles3D
var _breath: CPUParticles3D
var _stub := Vector3.ZERO  # where the cigarette was when he let go of it


func setup(german: bool, heights: Callable) -> void:
	height_fn = heights
	# The battle draws its men smaller than life; here everything has its real size.
	scale = Vector3.ONE / WorldMetrics.SOLDIER_SCALE
	_german = german
	_fac = JSON.parse_string(FileAccess.get_file_as_string("res://data/factions.json"))["germany" if german else "soviet"]
	_wisp = _smoke_puffs(16, 2.6, 0.020)
	_breath = _smoke_puffs(22, 1.7, 0.050)
	_breath.emitting = false
	for d in MEN:
		_enlist(d)
	_clock = randf() * 60.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--menu-clock="):  # the same moment every time, for pictures
			_clock = float(a.get_slice("=", 1))
	for k in range(30):  # settled into their poses before the first picture
		_all(0.1)


func _enlist(d: Dictionary) -> Dictionary:
	var m := SoldierModel.new()
	m.height_fn = _ground
	add_child(m)
	var guns := {"rifle": "Kar98k" if _german else "Mosin-Nagant 91/30", "none": ""}
	var extra := {"rank": d["rank"], "seed": d["seed"], "weapon_name": guns[d["gun"]]}
	if d["role"] == "crew":
		extra["suit"] = "de_panzer" if _german else "su_overall_blue"
	m.build(_fac, "rifle", d["role"], extra)
	m.go_on_stage()
	var e := {"m": m, "d": d, "at": d["at"], "yaw": deg_to_rad(d["yaw"]) * (-1.0 if d.has("front") and not _german else 1.0), "i": 0, "t": randf() * 2.0, "phase": 0.0, "leg": 1,
		"bend": 0.0, "eyes": Vector3.ZERO, "heed": 0.0, "slow": 0.12 + 0.07 * (_men.size() % 5), "rest": [_hand(), _hand()]}
	if d.has("name"):
		_by_name[d["name"]] = m
	_men.append(e)
	_place(e)
	return e


func _ground(x: float, z: float) -> float:
	return height_fn.call(x, z)


func _place(e: Dictionary) -> void:
	var a: Vector2 = e["at"]
	var y: float = e["d"].get("y", _ground(a.x, a.y))
	e["m"].transform = Transform3D(Basis(Vector3.UP, e["yaw"]).scaled(e["m"].scale), Vector3(a.x, y, a.y) / scale.x)
	e["m"]._home = e["m"].transform


func _physics_process(delta: float) -> void:
	_all(delta)


func _all(delta: float) -> void:
	_clock += delta
	_taken_t += delta
	for e in _men:
		_step(e, delta)


func head(who: String) -> Vector3:
	return (_by_name[who] as SoldierModel).head_world()


## The option was taken ("" = back to what they were doing).
func answer(id: String) -> void:
	_taken = id
	_taken_t = 0.0


func _step(e: Dictionary, delta: float) -> void:
	var d: Dictionary = e["d"]
	var called: bool = d.has("spot") and (d["spot"] == heed or d["spot"] == _taken)
	e["called"] = float(e.get("called", 0.0)) + delta if called else 0.0
	e["heed"] = move_toward(e["heed"], 1.0 if called and e["called"] > e["slow"] else 0.0, delta * (2.8 if called else 1.1))
	var p := {"pose": "stand", "gun": "none" if d["gun"] == "none" else str(d.get("carry", "low")), "moving": false, "speed": 0.0, "reload_t": -1.0, "edge": 0.5}
	e["t"] += delta
	if d.has("walk"):
		_walk(e, delta, p)
	elif d.has("lag"):
		_desk(e, delta, p)
	elif d.has("smoke"):
		_smoke(e, delta, p)
	elif d.has("verge"):
		_verge(e, delta, p)
	elif d.has("tank"):
		_crewman(e, delta, p)
	elif d.has("radio"):
		_signal(e, delta, p)
	elif d.has("spot") and _taken == d["spot"] and d.has("answer") and _taken_t < ClipLibrary.secs(d["answer"]):
		p["act"] = d["answer"]
		p["act_t"] = _taken_t / ClipLibrary.secs(d["answer"])
	elif d.has("spot") and e["heed"] > 0.0 and not d.has("keeps"):  # he lets it be and looks round
		_look(e, delta, p, watcher, 5.0)
		e["t"] = 0.0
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
	if d.has("keeps") and e["heed"] > 0.0:
		_look(e, delta, p, watcher, 5.0)
	elif not p.has("eyes"):
		e["eyes"] = Vector3.ZERO
	e["m"].animate(delta, p)
	if d.has("smoke") and p.has("hold") and p["hold"].size() == 2 and e["m"]._prop != null:
		_stub = e["m"]._prop.global_position


func _hand() -> Dictionary:
	return {"w": 0.0, "at": Vector3.ZERO, "dir": Vector3.BACK, "curl": Vector2(0.32, 0.38), "point": false}


static func on_table(q: Vector2, up := 0.006) -> Vector3:
	return MenuTable.AT + Vector3(q.x, MenuTable.TOP + up, q.y)


## At the table: hands glide from one place to the next, the back bends and straightens slowly.
func _desk(e: Dictionary, delta: float, p: Dictionary) -> void:
	var who: String = e["d"]["name"]
	var all := 0.0
	for k in TALK:
		all += float(k["secs"])
	var at := fposmod(_clock - float(e["d"]["lag"]), all)
	var i := 0
	while at >= float(TALK[i]["secs"]):
		at -= float(TALK[i]["secs"])
		i += 1
	e["t"] = at
	var b: Dictionary = TALK[i][who]
	var u: float = at / float(TALK[i]["secs"])
	e["bend"] = lerpf(e["bend"], float(b["bend"]) * (1.0 - 0.72 * float(e["heed"])) + sin(Time.get_ticks_msec() * 0.0011 + float(e["yaw"])) * 0.012, 1.0 - exp(-delta * 2.6))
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
		var want := 1.0 if on and e["heed"] < 0.35 and e["bend"] > float(b["bend"]) * 0.55 else 0.0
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
	if b.has("trace"):
		var r: Dictionary = e["rest"][1]
		_finger = (r["at"] as Vector3) + (r["dir"] as Vector3) * 0.10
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
	if b.has("nod"):
		see.y -= _nod(at - float(b["nod"])) * 0.45
	_look(e, delta, p, see)


## Twice down and up, short.
static func _nod(t: float) -> float:
	return sin(t * 7.5) * sin(t * 7.5) if t > 0.0 and t < 0.84 else 0.0


func _look(e: Dictionary, delta: float, p: Dictionary, see: Vector3, quick := 4.0) -> void:
	see = see.lerp(watcher, smoothstep(0.0, 1.0, float(e["heed"])))
	if e["eyes"] == Vector3.ZERO:
		e["eyes"] = see
	e["eyes"] = (e["eyes"] as Vector3).lerp(see, 1.0 - exp(-delta * quick))
	p["eyes"] = e["eyes"]


## A place in front of him: x to his right, y over the ground he stands on, z ahead.
func _by(e: Dictionary, q: Vector3) -> Vector3:
	var a: Vector2 = e["at"]
	var y: float = e["d"].get("y", _ground(a.x, a.y))
	return Vector3(a.x, y, a.y) + Basis(Vector3.UP, e["yaw"]) * Vector3(q.x, q.y, -q.z)


## The hand on its way to a place: no jumps, whatever the scene asks for.
func _guide(e: Dictionary, side: int, to: Vector3, dir: Vector3, curl: float, delta: float, turn := 0.0, quick := 7.0) -> void:
	var h: Dictionary = e["rest"][side]
	var k := 1.0 - exp(-delta * quick) if h["w"] > 0.0 else 1.0
	h["w"] = 1.0
	h["at"] = (h["at"] as Vector3).lerp(to, k)
	h["dir"] = (h["dir"] as Vector3).lerp(dir.normalized(), k).normalized()
	h["curl"] = (h["curl"] as Vector2).lerp(Vector2(curl, curl * 1.12), k)
	h["turn"] = lerpf(h.get("turn", 0.0), turn, k)


## Hands of a sitting man that have nothing to do: closed, on the thighs just before the knee.
func _on_knee(e: Dictionary, side: int, seat: float, ahead: float, delta: float) -> void:
	var sx := -1.0 if side == 0 else 1.0
	var f := Basis(Vector3.UP, e["yaw"])
	_guide(e, side, _by(e, Vector3(sx * 0.14, seat + 0.115, ahead)), f * Vector3(-sx * 0.45, -0.25, -1.0), 0.75, delta)


## One cigarette for two: a draw, a word, and it is handed on.
func _smoke(e: Dictionary, delta: float, p: Dictionary) -> void:
	var me: int = e["d"]["smoke"]
	var lap := int(floor(_clock / SMOKE_HALF))
	var t := fposmod(_clock, SMOKE_HALF)
	var mine := posmod(lap, 2) == me
	var near := 0 if me == 0 else 1  # the hand on the other man's side
	var mate: SoldierModel = _by_name.get("smoker_b" if me == 0 else "smoker_a")
	p["afloat"] = true
	p["sit"] = {"hip": SEAT + 0.08, "feet": 0.36 if me == 0 else 0.42, "wide": 0.15, "lean": 0.46 + 0.02 * sin(_clock * 0.7 + me), "w": 1.0}
	_on_knee(e, 1 - near, SEAT, 0.33, delta)
	var hand := smoothstep(SMOKE_HALF - (1.7 if mine else 1.2), SMOKE_HALF - 0.3, t) + (1.0 - smoothstep(0.25, 1.1, t))
	var draw := smoothstep(2.7, 3.4, t) * (1.0 - smoothstep(4.7, 5.4, t)) if mine else 0.0
	var head: Vector3 = e["m"].head_world()
	var f := Basis(Vector3.UP, e["yaw"])
	var sx := -1.0 if near == 0 else 1.0
	if hand > 0.02:
		# He reaches over to the other, who takes it with his palm half turned up.
		var y := _ground(3.8, -0.7) + 0.74
		if me == 0:
			_guide(e, near, Vector3(3.76, y, -0.70), Vector3(0.85, 0.12, 0.45), 0.72, delta, 0.8, 6.0)
		else:
			_guide(e, near, Vector3(3.90, y - 0.03, -0.70), Vector3(-0.15, 0.30, 0.90), 1.0, delta, 1.9, 6.0)
	elif draw > 0.02:
		_guide(e, near, head + f * Vector3(sx * 0.055, -0.075, -0.150), f * Vector3(-sx * 0.55, 0.80, 0.10), 0.62, delta, 0.5, 6.0)
	else:
		_on_knee(e, near, SEAT, 0.33, delta)
	p["lay"] = e["rest"]
	if mine:
		p["hold"] = ["cigarette", near]
		if t < 0.5 and mate != null and mate._prop != null and _stub != Vector3.ZERO:
			p["hold"].append_array([_stub, 1.0 - smoothstep(0.0, 0.45, t)])  # from his fingers into these
		var h: Dictionary = e["rest"][near]
		var tip: Vector3 = (h["at"] as Vector3) + (h["dir"] as Vector3) * 0.06 + Vector3(0.0, 0.03, 0.0)
		_wisp.position = tip / scale.x
		_breath.emitting = t > 5.5 and t < 6.7
		_breath.position = (head + f * Vector3(0.0, -0.05, -0.15)) / scale.x
		_breath.direction = f * Vector3(0.0, -0.05, -1.0)
	var see := Vector3(2.4 + 1.2 * me, 0.3, 5.0)  # nothing in particular
	if mate != null and (t > SMOKE_HALF - 2.2 or t < 0.9 or (t > 6.6 and t < 8.4)):
		see = mate.head_world()
	elif not mine and t > 2.0 and t < 4.6:
		see = Vector3(-6.0, 1.6, 6.0)
	if not mine:
		see.y -= _nod(t - 7.4) * 0.5
	_look(e, delta, p, see, 3.2)


## At the set: one hand turns the dial, the other lies on his knee; now and then he looks up the road.
func _signal(e: Dictionary, delta: float, p: Dictionary) -> void:
	var t := fposmod(_clock + 5.0, 16.0)
	var busy := t < 11.0 and float(e["heed"]) < 0.4
	p["afloat"] = true
	p["sit"] = {"hip": SEAT + 0.08, "feet": 0.36, "wide": 0.16, "lean": 0.50 if busy else 0.34, "w": 1.0}
	_on_knee(e, 0, SEAT, 0.33, delta)
	var knob := Vector3(RADIO_SET.x, _ground(RADIO_SET.x, RADIO_SET.z) + RADIO_SET.y + 0.13, RADIO_SET.z)
	var from: Vector3 = _by(e, Vector3(0.12, 0.0, 0.0))
	var way := Vector3(knob.x - from.x, 0.0, knob.z - from.z).normalized()
	if busy:
		_guide(e, 1, knob - way * 0.20 + Vector3(0.0, 0.012 * sin(_clock * 1.9), 0.0), way, 0.62, delta, 0.3 * sin(_clock * 1.3), 5.0)
	else:
		_on_knee(e, 1, SEAT, 0.33, delta)
	p["lay"] = e["rest"]
	_look(e, delta, p, knob + Vector3(0.0, 0.05, 0.0) if t < 11.0 else Vector3(-6.0, 1.2, -6.0), 3.0)


## One man could go no further. The sergeant has a hand on his shoulder and lets him drink.
func _verge(e: Dictionary, delta: float, p: Dictionary) -> void:
	var t := fposmod(_clock, 19.0)
	if e["d"]["verge"] == "sits":
		var drink := smoothstep(4.0, 4.9, t) * (1.0 - smoothstep(8.2, 9.0, t))
		p["afloat"] = true
		p["sit"] = {"hip": 0.34, "feet": 0.50, "wide": 0.17, "lean": lerpf(0.72, 0.30, drink) + 0.03 * sin(_clock * 2.4), "w": 1.0}
		_on_knee(e, 0, 0.42, 0.36, delta)
		if drink > 0.02:
			var f := Basis(Vector3.UP, e["yaw"])
			_guide(e, 1, e["m"].head_world() + f * Vector3(0.075, -0.09, -0.17), f * Vector3(-0.75, 0.45, 0.0), 0.95, delta, 0.4, 5.0)
		else:
			_on_knee(e, 1, 0.42, 0.36, delta)
		p["lay"] = e["rest"]
		p["hold"] = ["canteen", 1]
		var up: bool = t > 10.5 and t < 13.5 and _by_name.has("sergeant")
		_look(e, delta, p, _by_name["sergeant"].head_world() if up else _by(e, Vector3(0.0, 0.5 if drink > 0.3 else 0.0, 1.2)), 2.6)
		return
	var mate: SoldierModel = _by_name["worn_out"]
	var h: Dictionary = e["rest"][1]
	var on := t > 1.0 and t < 14.5
	h["w"] = move_toward(h["w"], 1.0 if on else 0.0, delta * 1.3)
	h["at"] = mate.head_world() + Vector3(-0.16, -0.19, 0.0)
	h["dir"] = Vector3(0.85, -0.35, 0.1).normalized()
	h["curl"] = Vector2(0.35, 0.40)
	var w: float = h["w"]
	var out := h.duplicate()
	out["w"] = w * w * (3.0 - 2.0 * w)
	p["lay"] = [e["rest"][0], out]
	e["bend"] = lerpf(e["bend"], 0.42 if on else 0.05, 1.0 - exp(-delta * 1.8))
	p["bend"] = e["bend"]
	p["gun"] = "none"
	_look(e, delta, p, mate.head_world() if t < 11.0 else Vector3(9.0, 1.3, -8.6), 2.6)


## Two men of the halted tank: one sits on the track guard with his legs over the side, the other
## stands below, a hand on the steel. seat: where he sits, out: away from the tank (world).
func man_tank(seat: Vector3, out: Vector3) -> void:
	var yaw := rad_to_deg(atan2(-out.x, -out.z))
	var side := out.cross(Vector3.UP)
	var foot := seat + out * 0.62 + side * 0.80
	_enlist({"role": "crew", "rank": "private", "gun": "none", "at": Vector2(seat.x, seat.z), "yaw": yaw, "seed": 9, "name": "on_deck", "spot": "skirmish", "tank": "deck", "y": seat.y - 0.42})
	_enlist({"role": "crew", "rank": "corporal", "gun": "none", "at": Vector2(foot.x, foot.z), "yaw": yaw + 128.0, "seed": 26, "name": "below", "spot": "skirmish", "tank": "below",
		"rail": seat + out * 0.02 + side * 0.60})


func _crewman(e: Dictionary, delta: float, p: Dictionary) -> void:
	var t := fposmod(_clock + 3.0, 23.0)
	var deck: bool = e["d"]["tank"] == "deck"
	var mate: Vector3 = _by_name["below" if deck else "on_deck"].head_world()
	var away := _by(e, Vector3(-2.0 if deck else 3.0, 1.2, 9.0))
	if deck:
		var drink := smoothstep(12.0, 12.9, t) * (1.0 - smoothstep(15.6, 16.4, t))
		p["afloat"] = true
		p["sit"] = {"hip": 0.44 + 0.08, "feet": 0.27 + 0.02 * sin(_clock * 0.9), "wide": 0.14, "lean": lerpf(0.40, 0.12, drink), "w": 1.0}
		_on_knee(e, 0, 0.46, 0.33, delta)
		if drink > 0.02:
			var f := Basis(Vector3.UP, e["yaw"])
			_guide(e, 1, e["m"].head_world() + f * Vector3(0.075, -0.09, -0.17), f * Vector3(-0.75, 0.45, 0.0), 0.95, delta, 0.4, 5.0)
		else:
			_on_knee(e, 1, 0.46, 0.33, delta)
		p["lay"] = e["rest"]
		p["hold"] = ["canteen", 1]
		var see := mate if t < 9.5 or t > 18.5 else away
		see.y -= _nod(t - 5.0) * 0.5
		_look(e, delta, p, see, 3.0)
		return
	var h: Dictionary = e["rest"][0]
	h["w"] = move_toward(h["w"], 1.0, delta)
	h["at"] = e["d"]["rail"]
	h["dir"] = (Basis(Vector3.UP, e["yaw"]) * Vector3(0.25, -0.05, -1.0)).normalized()
	h["curl"] = Vector2(0.30, 0.34)
	p["lay"] = [h, e["rest"][1]]
	p["bend"] = 0.10
	var look := mate if t < 11.0 or t > 17.5 else away
	look.y -= _nod(t - 8.0) * 0.5
	_look(e, delta, p, look, 3.0)


func _smoke_puffs(count: int, life: float, size: float) -> CPUParticles3D:
	var d := CPUParticles3D.new()
	d.amount = count
	d.lifetime = life
	d.direction = Vector3.UP
	d.spread = 9.0
	d.gravity = Vector3(0.04, 0.05, 0.0) / scale.x
	d.initial_velocity_min = 0.08 / scale.x
	d.initial_velocity_max = 0.16 / scale.x
	d.angle_max = 360.0
	d.scale_amount_min = size
	d.scale_amount_max = size * 1.6
	var grow := Curve.new()
	grow.max_value = 5.0
	grow.add_point(Vector2(0.0, 0.8))
	grow.add_point(Vector2(1.0, 5.0))
	d.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.12, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.26), Color(1, 1, 1, 0.0)])
	d.color_ramp = fade
	var q := QuadMesh.new()
	var mat := StandardMaterial3D.new()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.72, 0.74, 0.78)
	mat.albedo_texture = load("res://assets/textures/vfx/vfx_smoke.png")
	q.material = mat
	d.mesh = q
	add_child(d)
	return d


## His round: to the end, a halt, about turn, back.
func _walk(e: Dictionary, delta: float, p: Dictionary) -> void:
	var d: Dictionary = e["d"]
	var path: Array = d["walk"]
	var gait: String = d.get("gait", "walk")
	var to: Vector2 = path[e["leg"]]
	var at: Vector2 = e["at"]
	var left := at.distance_to(to)
	if left < 0.05:
		if e["t"] > float(d.get("halt", 4.0)):
			e["leg"] = 1 - int(e["leg"])
			e["t"] = 0.0
		p["gun"] = "slung"
		if e["leg"] == 1 and d.has("halt") and e["t"] > 0.6:  # he reports
			p["act"] = "talk_a"
			p["act_t"] = -1.0
		_place(e)
		return
	var dir := (to - at) / left
	var want := atan2(-dir.x, -dir.y)
	var off := wrapf(want - float(e["yaw"]), -PI, PI)
	e["yaw"] = float(e["yaw"]) + clampf(off, -2.4 * delta, 2.4 * delta)
	p["gun"] = "carry"
	if absf(off) < 0.5:
		var v := minf(d.get("speed", WALK), left * 1.6 + 0.35)
		e["at"] = at.move_toward(to, v * delta)
		e["phase"] = fposmod(float(e["phase"]) + v * delta / float(ClipLibrary.move(gait)["stride"]), 1.0)
		p["moving"] = true
		p["speed"] = v
		p["gait"] = [gait, gait, 0.0, e["phase"], 1.0]
	e["t"] = 0.0
	_place(e)
