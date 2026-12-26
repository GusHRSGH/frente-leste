extends SceneTree
## Measures every animation instead of looking at it: hands off the weapon, the weapon through the head,
## feet in the ground or in the air, joints bent the wrong way, sudden jumps.
## Everything one by one:   godot --headless --path . -s tools/anim_check.gd -- lab [acts|moves|falls] [germany|soviet]
## The men of a real battle: godot --headless --fixed-fps 30 --path . -s tools/anim_check.gd -- battle --autobattle --seconds=240 --seed=3 [--close]
const Model = preload("res://scripts/units/soldier_model.gd")
const DT := 1.0 / 30.0
# What counts as wrong. Lengths in metres of a full-size man, turns in radians in one step of 1/30 s.
const LIMIT := {"nan": 0.0, "hand off gun": 0.05, "gun in head": 0.0, "foot in ground": 0.0, "in the air": 0.40,
	"knee backwards": 0.0, "elbow backwards": 0.0, "head turned round": 1.45, "limb jumps": 1.0, "hand jumps": 0.30, "gun jumps": 1.0, "muzzle in ground": 0.0}
var _bad := {}     # "what | where" -> [times, worst, when]
var _seen := {}    # where -> steps
var _before := {}  # model -> the step before
var _slide := {}   # gait -> [sum, steps]


func _initialize() -> void:
	_run()


func _note(what: String, over: float, where: String, when: String) -> void:
	var k := "%-18s %s" % [what, where]
	var e: Array = _bad.get(k, [0, 0.0, ""])
	e[0] += 1
	if over > e[1]:
		e[1] = over
		e[2] = when
	_bad[k] = e


func _report(title: String) -> void:
	print("=== %s: %d kinds, %d steps" % [title, _seen.size(), _seen.values().reduce(func(a, b): return a + b, 0)])
	var keys := _bad.keys()
	keys.sort_custom(func(a, b): return a.left(18) < b.left(18) if a.left(18) != b.left(18) else _bad[a][0] > _bad[b][0])
	for k: String in keys:
		print("BAD %-74s x%-5d worst %.2f  %s" % [k, _bad[k][0], _bad[k][1], _bad[k][2]])
	for k in _slide:
		print("SLIDE %-20s %.3f m/s over %d steps" % [k, _slide[k][0] / _slide[k][1], _slide[k][1]])
	print("KINDS ", _seen)


func _look(m, where: String, when: String, moved := false) -> void:
	_seen[where] = int(_seen.get(where, 0)) + 1
	var g: Array = m._glob
	var up: Transform3D = m.skel.global_transform
	var k: float = up.basis.get_scale().y
	for i in range(1, 19):
		if not (g[i] as Transform3D).origin.is_finite():
			_note("nan", 1.0, where, when)
			return
	var h = m.hold
	var gun: Transform3D = m._gun_xf
	var shown: bool = m.gun_mi != null and m.gun_mi.visible
	if shown:
		for s in range(2):
			if h.using[s] and m._ik_arms[s] and float(m._ik_w[s]) > 0.98 and h._arm_t[s] >= 1.0:
				var off: float = (g[[m.HA_L, m.HA_R][s]] as Transform3D).origin.distance_to((h.hands[s] as Transform3D).origin)
				if off > LIMIT["hand off gun"]:
					_note("hand off gun", off, where + [" left", " right"][s], when)
		var head: Vector3 = (g[m.HEAD] as Transform3D) * Vector3(0, 0.10, -0.01)
		var a := gun * Vector3(0, 0, float(m.gun_def.get("butt", 0.35)))
		var b := gun * Vector3(0, 0, -float(m.gun_def.get("muzzle", 0.75)))
		var near := head.distance_to(Geometry3D.get_closest_point_to_segment(head, a, b))
		var least := 0.085 if h.mode in ["aim", "rest_aim", "prone_aim", "assault"] else 0.115
		if near < least:
			_note("gun in head", least - near, where + " " + h.mode, when)
		var mz := up * b
		var low: float = (mz.y - float(m.height_fn.call(mz.x, mz.z))) / k
		if low < -0.02:
			_note("muzzle in ground", -low, where + " " + h.mode, when)
	var lowest := 9.0
	for i in [m.HEAD, m.CHEST, m.PELVIS, m.HA_L, m.HA_R, m.SH_L, m.SH_R, m.FT_L, m.FT_R]:
		var w: Vector3 = up * (g[i] as Transform3D).origin
		var y: float = (w.y - float(m.height_fn.call(w.x, w.z))) / k
		lowest = minf(lowest, y)
		if i in [m.FT_L, m.FT_R] and y < -0.02:
			_note("foot in ground", -y, where, "%s root %.2f over ground" % [when, (up.origin.y - float(m.height_fn.call(up.origin.x, up.origin.z))) / k])
	if lowest > LIMIT["in the air"]:
		_note("in the air", lowest, where, when)
	for s in range(2):
		var th: Transform3D = g[[m.TH_L, m.TH_R][s]]
		var sh: Transform3D = g[[m.SH_L, m.SH_R][s]]
		var ft: Transform3D = g[[m.FT_L, m.FT_R][s]]
		var d := (th.basis.transposed() * (ft.origin - sh.origin)).normalized()
		if d.z < -0.2:
			_note("knee backwards", -d.z, where, when)
		var ua: Transform3D = g[[m.UA_L, m.UA_R][s]]
		var fa: Transform3D = g[[m.FA_L, m.FA_R][s]]
		var ha: Transform3D = g[[m.HA_L, m.HA_R][s]]
		var e := (ua.basis.transposed() * (ha.origin - fa.origin)).normalized()
		if e.z > 0.35:
			_note("elbow backwards", e.z, where, when)
	var turn := ((g[m.CHEST] as Transform3D).basis.transposed() * (g[m.HEAD] as Transform3D).basis).orthonormalized()
	var yaw := absf(atan2(turn.z.x, turn.z.z))
	if yaw > LIMIT["head turned round"] and turn.z.length() > 0.5 and absf(turn.z.y) < 0.7:
		_note("head turned round", yaw, where, when)
	# --- against the step before
	var now := {"q": m._q.slice(0, 19), "h": [(g[m.HA_L] as Transform3D).origin, (g[m.HA_R] as Transform3D).origin], "gun": gun, "shown": shown, "at": _n,
		"f": [up * (g[m.FT_L] as Transform3D).origin, up * (g[m.FT_R] as Transform3D).origin], "mode": h.mode, "t": h._arm_step, "st": m._foot_state.duplicate()}
	var was: Dictionary = _before.get(m, {})
	_before[m] = now
	if was.is_empty() or was["at"] != _n - 1:
		return
	if absf(h._arm_step - float(was["t"]) - DT) > 0.005:
		return  # drawn less often a moment ago (at the edge of the picture): not one step
	for i in range(1, 19):
		if i == m.JAW:
			continue
		var j: float = (was["q"][i] as Quaternion).normalized().angle_to((now["q"][i] as Quaternion).normalized())
		if j > LIMIT["limb jumps"]:
			_note("limb jumps", j, where, "%s bone %d" % [when, i])
			if OS.has_environment("ANIM_TRACE") and i > 12:
				print("TRACE %s %s bone %d %.2f clip=%s fade=%.2f shot=%s feet=%s>%s ik=%.2f" % [where, when, i, j, m._clip_src, m._clip_fade, m._clip_shot, was["st"], now["st"], (up.origin.y - float(m.height_fn.call(up.origin.x, up.origin.z))) / k])
	for s in range(2):
		var j2: float = (was["h"][s] as Vector3).distance_to(now["h"][s])
		if j2 > LIMIT["hand jumps"]:
			_note("hand jumps", j2, where + [" left", " right"][s], when)
	if shown and was["shown"]:
		var j3: float = (was["gun"] as Transform3D).basis.get_rotation_quaternion().angle_to(gun.basis.get_rotation_quaternion())
		if j3 > LIMIT["gun jumps"]:
			_note("gun jumps", j3, where, "%s %s>%s" % [when, was["mode"], h.mode])
	if moved:  # a foot that stands must not move
		for s in range(2):
			if int(was["st"][s]) == 1 and int(now["st"][s]) == 1:
				var df: Vector3 = (now["f"][s] - was["f"][s]) / k
				var e2: Array = _slide.get(where.get_slice(" ", 0), [0.0, 0])
				e2[0] += Vector2(df.x, df.z).length() / DT
				e2[1] += 1
				_slide[where.get_slice(" ", 0)] = e2


var _n := 0


func _run() -> void:
	await process_frame
	var a := OS.get_cmdline_user_args()
	if a[0] == "battle":
		await _battle()
	else:
		await _lab(a[1] if a.size() > 1 else "", a[2] if a.size() > 2 else "")
	quit()


# ---------------------------------------------------------------- one by one

const GUNS := [["germany", "Kar98k", "rifle", "rifleman"], ["germany", "MP 40", "smg", "nco"], ["germany", "MG 34", "mg", "mg"], ["germany", "Luger P08", "pistol", "officer"],
	["soviet", "Mosin-Nagant 91/30", "rifle", "rifleman"], ["soviet", "PPSh-41", "smg", "nco"], ["soviet", "DP-28", "mg", "mg"], ["soviet", "TT-33", "pistol", "officer"]]
const PRONE := ["reload_prone", "feed_belt", "throw_prone"]
const LOW := ["peek_over", "peek_quick", "hunker", "blind_over", "blind_side", "slide_cover", "dive_cover", "throw_cover", "reload_bolt", "helmet_bait", "sit_cover", "tube_load", "place_charge"]
const ENDLESS := ["sit_cover", "smoke_sit", "clean_rifle", "cold_hands", "cold_shiver", "talk_a", "talk_b", "binoculars", "blind_over", "blind_side", "lie_hurt", "crawl_hurt", "bandage", "drag_backward", "carry_sack", "hunker", "wall_hug", "feed_belt"]


func _lab(only: String, army: String) -> void:
	var world := Node3D.new()
	root.add_child(world)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.5, 4), Vector3(0, 0.5, 0))
	cam.current = true
	await physics_frame
	var fac: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/factions.json"))
	if only in ["", "falls"]:
		await _falls(world, fac)
	for w: Array in GUNS:
		if army != "" and w[0] != army:
			continue
		var m = Model.new()
		m.height_fn = func(_x, _z): return 0.0
		world.add_child(m)
		m.build(fac[w[0]], w[2], w[3], {"weapon_name": w[1], "rank": "nco" if w[2] == "smg" else "private", "seed": 21})
		m._home = m.transform
		if only in ["", "acts"]:
			for act: String in SoldierActs.T:
				var pose := "prone" if act in PRONE else ("crouch" if act in LOW else "stand")
				var base := {"pose": pose, "gun": "carry"}
				if act in ["lie_hurt", "crawl_hurt"]:
					base = {"pose": "down", "gun": "carry", "act": "lie_hurt"}
				_play(m, base, base, 14, "", "")
				var secs := clampf(ClipLibrary.secs(act), 1.0, 5.0) if not act.begins_with("tie_") and act != "haul" else 4.0
				var on := base.duplicate()
				on["act"] = act
				on["edge"] = 0.55
				if act == "blind_side":
					on["side"] = 1.0
					on["edge"] = 0.40
				_play(m, on, base, int(secs / DT), act, w[2])
		if only in ["", "moves"]:
			var st := _states(w[2])
			for a: String in st:
				for b: String in st:
					_play(m, st[a], st[a], 12 if a != b else 30, "", "")
					_play(m, st[b], st[b], 36, "%s>%s" % [a, b] if a != b else a, w[2])
		m.queue_free()
		_before.clear()
		await process_frame
	_report("lab " + only)


## Plays it step by step and measures; the last half second is the way out of it.
func _play(m, p: Dictionary, after: Dictionary, steps: int, what: String, gun: String) -> void:
	for i in range(steps + (15 if what != "" and p != after else 0)):
		var q: Dictionary = (p if i < steps else after).duplicate()
		var u := i / float(maxi(1, steps - 1))
		if q.has("act"):
			var act: String = q["act"]
			q["act_t"] = -1.0 if act in ENDLESS else minf(u, 1.0)
			if act.begins_with("reload"):
				q["reload_t"] = q["act_t"]
			if act == "dig":
				q["dig_u"] = fposmod(i * DT / 1.6, 1.0)
			if act == "haul":
				q["haul_u"] = fposmod(i * DT / 1.8, 1.0)
		if q.get("reloading", false):
			q["reload_t"] = minf(u, 1.0)
		_n += 1
		m.animate(DT, q)
		if what != "":
			_look(m, what + " " + gun, "t=%.2f%s" % [i * DT, "" if i < steps else " (leaving)"])


func _states(gun: String) -> Dictionary:
	var out := {"stand": {"pose": "stand", "gun": "carry"}, "walk": {"pose": "stand", "gun": "carry", "moving": true, "speed": 1.4},
		"trot": {"pose": "stand", "gun": "carry", "moving": true, "speed": 2.5}, "run": {"pose": "stand", "gun": "carry", "moving": true, "speed": 3.6},
		"crouch": {"pose": "crouch", "gun": "carry"}, "sneak": {"pose": "crouch", "gun": "carry", "moving": true, "speed": 1.3},
		"prone": {"pose": "prone", "gun": "carry"}, "crawl": {"pose": "crawl", "gun": "carry", "moving": true, "speed": 0.5},
		"prone_aim": {"pose": "prone", "gun": "aim"}, "limp": {"pose": "stand", "gun": "carry", "moving": true, "speed": 1.0, "wound": "leg_l"},
		"panic": {"pose": "stand", "gun": "carry", "moving": true, "speed": 3.4, "panic": true, "suppression": 90.0, "morale": 10.0},
		"alert": {"pose": "stand", "gun": "carry", "alert": 1.0}, "slung": {"pose": "stand", "gun": "slung"}, "vault": {"pose": "stand", "gun": "carry", "moving": true, "speed": 2.0, "vault": true}}
	if gun != "mg":
		out["aim"] = {"pose": "stand", "gun": "aim"}
		out["kneel_aim"] = {"pose": "crouch", "gun": "aim"}
		out["reload"] = {"pose": "crouch", "gun": "carry", "reloading": true, "act": "reload_mag"}
	else:
		out["rest_aim"] = {"pose": "crouch", "gun": "aim", "rest": 0.5}
	return out


func _falls(world: Node3D, fac: Dictionary) -> void:
	var men := []
	for region in ["head", "torso", "arm_l", "arm_r", "leg_l", "leg_r"]:
		for d in range(4):
			for how in range(3):  # shot standing, shot running, blown up
				var m = Model.new()
				m.height_fn = func(_x, _z): return 0.0
				world.add_child(m)
				m.position = Vector3(randf_range(-6, 6), 0, randf_range(-6, 2))
				m.build(fac["germany" if d % 2 == 0 else "soviet"], "rifle", "rifleman", {"weapon_name": "Kar98k" if d % 2 == 0 else "Mosin-Nagant 91/30", "seed": men.size()})
				m._home = m.transform
				for i in range(12):
					m.animate(DT, {"pose": "stand", "gun": "carry", "moving": how == 1, "speed": 3.4 if how == 1 else 0.0})
				m.fall(region, Vector3(0, 0, -1).rotated(Vector3.UP, d * PI * 0.5), 1.0 if how == 2 else 0.0, true, Vector3(0, 0, -3) if how == 1 else Vector3.ZERO)
				men.append([m, "fall %s %s" % [region, ["standing", "running", "blast"][how]]])
	for i in range(300):
		await physics_frame
		for e in men:
			var pts: PackedVector3Array = e[0].rd.p if "p" in e[0].rd else PackedVector3Array()
			for v in pts:
				if not v.is_finite():
					_note("nan", 1.0, e[1], "step %d" % i)
	for e in men:
		var m = e[0]
		_seen[e[1]] = int(_seen.get(e[1], 0)) + 300
		if not m.rd.frozen:
			_note("never lies still", 1.0, e[1], "after 10 s")
		var low := 9.0
		var high := -9.0
		for b in range(1, 19):
			var y: float = (m.skel.global_transform * m.skel.get_bone_global_pose(b)).origin.y / m.skel.global_transform.basis.get_scale().y
			low = minf(low, y)
			high = maxf(high, y)
		if low < -0.08:
			_note("body in ground", -low, e[1], "")
		if low > 0.2:
			_note("in the air", low, e[1], "")
		if high > 0.9:
			_note("dead but upright", high, e[1], "")
		m.queue_free()


# ---------------------------------------------------------------- in a battle

## The soviets are put 45 m in front of the germans, so that the fight starts at once.
func _face_off(b) -> void:
	var mid := [Vector3.ZERO, Vector3.ZERO]
	var n := [0, 0]
	for s in b.soldiers:
		mid[s.team] += s.global_position
		n[s.team] += 1
	for i in range(2):
		mid[i] /= maxf(1.0, n[i])
	var way: Vector3 = (mid[1] - mid[0]).normalized()
	for s in b.soldiers:
		var to: Vector3 = b.clamp_to_map(s.global_position - mid[s.team] + (mid[0] + mid[1]) * 0.5 + way * (22.0 if s.team == 1 else -22.0))
		to.y = b.terrain.height_at(to.x, to.z)
		s.global_position = to


func _battle() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	while current_scene == null or not ("ready_done" in current_scene) or not current_scene.ready_done:
		await process_frame
	var b = current_scene
	var cam := Camera3D.new()
	b.add_child(cam)
	cam.fov = 60
	var secs := 240.0
	for s in OS.get_cmdline_user_args():
		if s.begins_with("--seconds="):
			secs = float(s.get_slice("=", 1)) - 2.0
	if "--close" in OS.get_cmdline_user_args():
		_face_off(b)
	var t0: float = b.sim_time
	var on := 0
	while b.sim_time - t0 < secs - 1.0:
		await physics_frame
		_n += 1
		var men: Array = b.soldiers.filter(func(s): return is_instance_valid(s) and s.model != null and s.is_active())
		if men.is_empty():
			break
		if _n % 180 == 1:  # to another man every six seconds, those in a fight first
			var busy := men.filter(func(s): return s.target != null or s.act != "" or s.suppression > 5.0)
			var pick: Array = busy if not busy.is_empty() and on % 4 != 0 else men
			on += 1
			var at: Vector3 = pick[(on * 7) % pick.size()].global_position
			cam.look_at_from_position(at + Vector3(0, 9, 9), at)
		cam.current = true
		for s in b.soldiers:
			if not is_instance_valid(s) or s.model == null:
				continue
			var m = s.model
			if m.is_ragdoll() or m._rd_dead or m._rd_w > 0.0 or m.lod != 0 or not cam.is_position_in_frustum(s.global_position) or cam.global_position.distance_to(s.global_position) > 28.0:
				continue
			if not (s.seen or s.team == b.player_team):
				continue
			var p: Dictionary = s._model_pose()
			var act: String = p.get("act", "")
			var going: bool = p.get("moving", false)
			var where := act if act != "" else String(p["pose"]) + ("_go" if going else "") + ("_aim" if p["gun"] == "aim" else "")
			_look(m, where + " " + String(s.weapon.get("type", "")), "%s t=%.1f pose=%s gun=%s v=%.1f" % [s.display_name, b.sim_time, p["pose"], p["gun"], s._move_speed], going and act == "")
	_report("battle")
