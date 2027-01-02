extends RefCounted
## How a man holds his weapon: where it is against his body, how each hand closes round it, how his
## eye gets behind the sight, and the parts that move (bolt, magazine, bipod, the round in his hand).
## Works on the pose of SoldierModel after the body has been posed and before the arms are solved.
## Points on each weapon: WeaponMesh.HOLD. Decisions and measurements: docs/sistemas/PEGADA_ARMAS.md.

const BodyMesh = preload("res://scripts/units/body_mesh.gd")
const WeaponMesh = preload("res://scripts/units/weapon_mesh.gd")

const HALF := 0.0165       # from the hand's bone line to the skin of the palm
const MID := -0.078        # how far down the hand the middle of the grasp is
const REACH := 0.527       # shoulder to wrist, arm nearly straight
const EYE := Vector3(0.031 * 0.95, 0.070 * 0.965, -0.088 * 0.94)  # the right eye, from the head bone
const TWO_HANDS := ["aim", "ready", "port", "lowready", "belly", "reload", "low", "prone_aim", "prone_carry", "blind", "rest_aim", "assault", "fight"]

var m  # the SoldierModel
var d: Dictionary
var type := "rifle"
var style := 0             # how this man stands about: 0 across the chest, 1 low, 2 slung
var mode := ""             # the hold being shown
var _was := ""
var _since := 9.0
var hands := [Transform3D(), Transform3D()]  # hand bones, model space
var using := [false, false]
var curl := [Vector2(0.25, 0.25), Vector2(0.25, 0.25)]  # first and second joint of the fingers
var thumb := [Vector3.ZERO, Vector3.ZERO]
var finger := 0.0          # the trigger finger: 0 along the guard, 1 on the trigger
var _cheek := 0.0          # 1 = eye behind the sight
var _shift := Vector3.ZERO
var _pull := 0.0           # drawn back from a wall or a friend
var _pace := 0
var _held := 0             # the pace his hold shows
var _trot := -1.0          # since when he trots
var shot := 9.0            # seconds since the last shot
var _bolt_open := 0.0
var _bolt_up := 0.0
var _bolt_hand := 0.0  # how far his hand is on the bolt handle
var _mis := {}
var _split := false
var _load: MeshInstance3D  # clip or round between his fingers
var _case: MeshInstance3D
var _case_v := Vector3.ZERO
var _case_t := 0.0
var _shots := 0
var _wrist := Vector3.ZERO  # where a weapon carried in one hand hangs from


func setup(model, def: Dictionary) -> void:
	m = model
	d = def
	type = String(d.get("type", "rifle"))
	style = int(m._seed) % 3
	for k in _mis:
		_mis[k].queue_free()
	_mis = {}
	var parts: Dictionary = d.get("parts", {})
	_strap = null
	for k in ["Bolt", "Mag", "Bipod", "sling"]:
		if parts.has(k):
			var mi := MeshInstance3D.new()
			mi.name = k
			mi.mesh = parts[k][0]
			mi.position = parts[k][1]
			mi.visible = false
			m.gun_mi.add_child(mi)
			_mis[k] = mi


# ---------------------------------------------------------------- grasps

## The hand closed round something: its axis points from the thumb's side to the little finger's.
func fist(side: int, centre: Vector3, axis: Vector3, fingers: Vector3, r: float) -> Transform3D:
	var z := axis.normalized()
	var y := -(fingers - z * fingers.dot(z)).normalized()
	var b := Basis(y.cross(z), y, z)
	var inn := 1.0 if side == 0 else -1.0
	return Transform3D(b, centre - b * Vector3(inn * (HALF + r), MID, 0.003))


## The open hand under or on something: the palm faces `normal` and touches `at`.
func cup(side: int, at: Vector3, normal: Vector3, fingers: Vector3) -> Transform3D:
	var inn := 1.0 if side == 0 else -1.0
	var x := normal.normalized() * inn
	var y := -(fingers - x * fingers.dot(x)).normalized()
	var b := Basis(x, y, x.cross(y))
	return Transform3D(b, at - b * Vector3(inn * HALF, MID + 0.012, 0.0))


## Finger bend that goes round a thing this thick.
func bend(r: float) -> Vector2:
	var second := 2.0 * atan(0.040 / (2.0 * (r + 0.009)))
	return Vector2(maxf(second - 0.22, 0.1), second)


## Turns a hand about `axis` through `centre` so that the wrist follows the forearm.
func _ease_wrist(side: int, h: Transform3D, centre: Vector3, axis: Vector3, most: float) -> Transform3D:
	if m.lod > 0 or _rough:
		return h  # not to be seen from there
	var ua: int = m.UA_L if side == 0 else m.UA_R
	var sh: Vector3 = (m._glob[ua] as Transform3D).origin
	var res: Array = m._two_bone(sh, h.origin, m.UPPER_ARM, m.FOREARM, pole(side), false)
	var along: Vector3 = (h.origin - (res[0] as Vector3)).normalized()
	var n := axis.normalized()
	var a := along - n * along.dot(n)
	var f := -h.basis.y
	f = f - n * f.dot(n)
	if a.length() < 0.15 or f.length() < 0.15:
		return h
	var ang := clampf(f.signed_angle_to(a, n) * 0.75, -most, most)
	var r := Basis(n, ang)
	return Transform3D(r * h.basis, centre + r * (h.origin - centre))


## Which way the elbow points.
func pole(side: int) -> Vector3:
	var sx := -1.0 if side == 0 else 1.0
	if mode in ["prone_aim", "prone_carry"] or (mode == "reload" and m._last_pose in ["prone", "crawl"]):
		return Vector3(sx * 0.75, -0.8, 0.25).normalized()
	var ch: Basis = (m._glob[m.CHEST] as Transform3D).basis
	if side == 1 and m._throw_t >= 0.25:
		return (ch * Vector3(1.0, -0.15, 0.25)).normalized()  # elbow out and up for the throw
	var out := 0.7
	if mode in ["aim", "rest_aim"]:
		# A recruit sticks his elbow out; an old hand keeps both under the weapon.
		out = lerpf(1.25, 0.55, _skill) if side == 1 else lerpf(0.5, 0.15, _skill)
	return (ch * Vector3(sx * out, -0.8, 0.35 if side == 1 else 0.05)).normalized()


# ---------------------------------------------------------------- which hold

var _skill := 0.5
var _rough := false  # only finding out how far the hands reach
var far := false     # too far away for the arms to be solved at all


## From what the soldier wants (aim, carry, low, ...) to the hold itself.
var _lag := Vector3.ZERO
var _swing := 0.0


func choose(want: String, p: Dictionary) -> String:
	var speed: float = m._speed_s
	var pose: String = p.get("pose", "stand")
	var heavy: bool = type in ["mg", "atr"]
	if p.has("fight"):
		return "fight"
	if want == "aim":
		if p.has("rest") and type != "pistol":
			return "rest_aim"
		if heavy and bool(p.get("manual", false)):
			return "assault"  # the player fires it from under the arm: the muzzle has to be on the mark
		if heavy:
			return "hip"  # never fired from the arms; he only carries it
		if bool(p.get("hip", false)) and type == "smg":
			return "assault"
		if not bool(p.get("cheek", true)) and type != "pistol":
			return "ready"
		return "aim"
	if want == "low" and heavy:
		return "hip"
	if want != "carry":
		return want
	if pose in ["prone", "crawl"]:
		return "prone_carry"
	if float(p.get("rout", 0.0)) > 0.0 and type != "pistol" and not heavy:
		return "trail"  # running for his life: it hangs from one hand, nobody carries it across his chest
	# pace, with a margin so that he does not change hands at every step
	# (SoldierMoveConfig: walk 0.82, trot 1.90, sprint 2.40)
	var up := [1.60, 2.50]
	if _pace < 2 and speed > float(up[1]) + 0.06:
		_pace = 2
	elif _pace == 2 and speed < float(up[1]) - 0.06:
		_pace = 1
	if _pace < 1 and speed > float(up[0]) + 0.12:
		_pace = 1
	elif _pace == 1 and speed < float(up[0]) - 0.12:
		_pace = 0
	var gait: Array = p.get("gait", [])
	if speed < 0.1 and (gait.is_empty() or not String(gait[0]).begins_with("turn")):
		_pace = 0
	# Speeding up or slowing down he only passes through a trot: no change of hold for that.
	if _pace != 1:
		_trot = -1.0
		_held = _pace
	elif _trot < 0.0:
		_trot = m._t
	elif m._t - _trot > 0.6 or m._t < _trot:
		_held = 1
	var alert: bool = p.get("alert", false)
	if type == "pistol":
		return "pistol_low" if alert else "holster"
	if heavy:
		return "hip" if alert or pose == "crouch" else "shoulder"
	if String(p.get("wound", "")) == "arm_l":
		return "trail"
	if _held == 2:
		return "trail"
	if _held == 1:
		return "port"
	if pose == "crouch" or pose == "kneel":
		return "low"
	if alert:
		return "ready"
	if speed > 0.1:
		return "belly" if type == "smg" else "lowready"
	if type == "smg":
		return "belly"
	return ["port", "lowready", "sling"][style]


## Model-space place of the weapon for a hold.
func target(p: Dictionary) -> Transform3D:
	var ch: Transform3D = m._glob[m.CHEST]
	var butt: float = d.get("butt", 0.35)
	var butt_y: float = d.get("butt_y", -0.05)
	var pitch: float = p.get("aim_pitch", 0.0)
	var level := Basis(Vector3.UP, float(p.get("twist", 0.0))) * Basis(Vector3.RIGHT, pitch)
	var sway: Vector2 = m._sway
	var wob := Basis.from_euler(Vector3(sway.y, sway.x, 0.0))
	var fear: float = clampf((float(p.get("suppression", 0.0)) - 25.0) / 60.0, 0.0, 1.0)
	var tired: float = p.get("tired", 0.0)
	match mode:
		"aim", "ready":
			if type == "pistol":
				var sh: Vector3 = (m._glob[m.UA_R] as Transform3D).origin
				return Transform3D(level * wob, sh + level * Vector3(-0.055, 0.075, -0.565))
			var b := level * wob
			if mode == "ready":
				# Butt in the shoulder, muzzle dropped, looking over it.
				b = Basis(Vector3.UP, float(p.get("twist", 0.0)) + 0.10) * Basis(Vector3.RIGHT, minf(pitch, 0.0) * 0.5 - 0.36 - 0.12 * tired) * wob
			var pocket := ch * Vector3(0.105, 0.185, -0.085)
			return Transform3D(b, pocket - b * Vector3(0.0, butt_y, butt))
		"rest_aim":
			var b2 := level * wob
			var pocket2 := ch * Vector3(0.105, 0.185, -0.085)
			var t2 := Transform3D(b2, pocket2 - b2 * Vector3(0.0, butt_y, butt))
			# The fore-end, or the folded bipod, lies on the edge if it is within his reach.
			var under := 0.052 if type in ["mg", "atr"] else 0.034
			t2.origin.y += clampf(float(p["rest"]) / m._height_scale + under - t2.origin.y, -0.12, 0.10)
			return t2
		"fight":
			return _fight(p["fight"], ch)
		"assault":
			# Surprised close by: stock clamped under the arm, muzzle on the man.
			return Transform3D(level * wob, ch * Vector3(0.175, -0.130, -0.160))
		"prone_aim":
			var by: float = {"mg34": 0.270, "dp28": 0.273, "pzb39": 0.266, "ptrd41": 0.292}.get(String(d.get("id", "")), 0.255)
			if type == "pistol":
				by = 0.27
			var sh2: Vector3 = (m._glob[m.UA_R] as Transform3D).origin
			var b3 := level * wob
			if type == "pistol":
				return Transform3D(b3, Vector3(sh2.x - 0.07, by, sh2.z - 0.52))
			return Transform3D(b3, Vector3(sh2.x - 0.085, by, sh2.z - 0.03) - level * Vector3(0.0, 0.0, butt))
		"prone_carry":
			var sh3: Vector3 = (m._glob[m.UA_R] as Transform3D).origin
			if type == "pistol":
				return Transform3D(Basis(Vector3.UP, 0.2), Vector3(0.16, 0.10, sh3.z - 0.36))
			# Laid across the crooks of the arms while he crawls
			var reach := cos(m._phase) * smoothstep(0.05, 0.25, m._speed_s)
			return Transform3D(Basis.looking_at(Vector3(-0.62 + 0.16 * reach, 0.10, -0.8).normalized(), Vector3(0.2, 1.0, 0.0)), Vector3(0.20, 0.13, sh3.z - 0.20 - 0.05 * reach))
		"port":
			var close := 0.03 * fear
			# Slantwise before the chest, but not everybody at the same slant
			var dir: Vector3 = [Vector3(-0.60, 0.70, -0.30), Vector3(-0.54, 0.75, -0.36), Vector3(-0.72, 0.54, -0.36)][(int(m._seed) >> 4) % 3].normalized()
			if type == "smg":
				dir = [Vector3(-0.62, 0.42, -0.62), Vector3(-0.52, 0.58, -0.62), Vector3(-0.72, 0.26, -0.62)][(int(m._seed) >> 4) % 3].normalized()
			return Transform3D(ch.basis * Basis.looking_at(dir, Vector3(0.45, 0.45, -0.75)), ch * Vector3(0.150, -0.095 + close, -0.185 + close))
		"lowready":
			var drop := 0.10 * tired
			var dir2 := Vector3(-0.52, -0.46 - drop, -0.72).normalized()
			return Transform3D(Basis.looking_at(ch.basis * dir2, Vector3(0.2, 1.0, -0.3)), ch * Vector3(0.185, -0.165 - drop * 0.4, -0.150))
		"belly":
			var dir3 := Vector3(-0.72, -0.30 - 0.15 * tired, -0.62).normalized()
			return Transform3D(Basis.looking_at(ch.basis * dir3, Vector3(0.1, 1.0, -0.2)), ch * Vector3(0.165, -0.115, -0.185))
		"low":
			var dir4 := Vector3(-0.30, -0.12, -1.0).normalized()
			if type == "pistol":
				return Transform3D(Basis.looking_at(Vector3(-0.1, -0.35, -1.0).normalized(), Vector3.UP), ch * Vector3(0.13, -0.06, -0.24))
			return Transform3D(Basis.looking_at(dir4, Vector3.UP), ch * Vector3(0.165, -0.115, -0.150))
		"reload":
			if m._last_pose in ["prone", "crawl"]:
				var sh4: Vector3 = (m._glob[m.UA_R] as Transform3D).origin
				var hgt: float = {"mg34": 0.270, "dp28": 0.273, "pzb39": 0.266, "ptrd41": 0.292}.get(String(d.get("id", "")), 0.17)
				if type in ["mg", "atr"]:
					return Transform3D(level, Vector3(sh4.x - 0.085, hgt, sh4.z - 0.03) - level * Vector3(0.0, 0.0, butt))
				return Transform3D(Basis.looking_at(Vector3(-0.30, 0.12, -1.0).normalized(), Vector3(-0.35, 1.0, 0.0)), Vector3(0.10, hgt, sh4.z - 0.30))
			if p.has("rest"):
				var b5 := level
				var t5 := Transform3D(b5, ch * Vector3(0.12, 0.17, -0.06) - b5 * Vector3(0.0, butt_y, butt))
				t5.origin.y += clampf(float(p["rest"]) / m._height_scale + 0.05 - t5.origin.y, -0.12, 0.10)
				return t5
			if type == "pistol":
				return Transform3D(Basis.looking_at(Vector3(-0.25, 0.45, -1.0).normalized(), Vector3(-0.3, 1.0, 0.0)), ch * Vector3(0.07, 0.02, -0.30))
			var dir6 := Vector3(-0.34, 0.34, -1.0).normalized()
			return Transform3D(Basis.looking_at(dir6, Vector3(-0.30, 1.0, 0.0)), ch * Vector3(0.125, -0.085, -0.205))
		"sit":
			var pel: Transform3D = m._glob[m.PELVIS]
			if type == "smg":
				# across his lap, muzzle to the left
				return Transform3D(Basis.looking_at(Vector3(-0.86, 0.16, -0.48).normalized(), Vector3(0.1, 1.0, 0.2)), pel.origin + Vector3(0.15, 0.17, -0.27))
			# butt on the floor between his boots, barrel upright before his shoulder
			var lean_r: float = [0.06, 0.10, 0.02][(int(m._seed) >> 3) % 3]
			var b8 := Basis.looking_at(Vector3(lean_r, 1.0, 0.09).normalized(), Vector3(0.0, 0.0, 1.0))
			return Transform3D(b8, Vector3(0.05, 0.05, -0.40) - b8 * Vector3(0.0, butt_y, butt))
		"slung", "sling":
			if type == "smg":
				# The magazine hangs down the coat. Follow the chest in both
				# rotation and translation so it clears the pockets when turning.
				return ch * _smg_hang()
			if type == "pistol":
				return Transform3D(Basis.looking_at(Vector3(0.7, -0.7, 0.0).normalized(), Vector3(0, 0, -1)), ch * Vector3(-0.08, 0.02, -0.15))
			# Muzzle up behind the right shoulder
			return Transform3D(ch.basis * Basis.looking_at(Vector3(0.12, 1.0, 0.10).normalized(), Vector3(0.35, 0.0, 1.0)), ch * Vector3(0.18, -0.045, 0.135))
		"shoulder":
			# Lying on the right shoulder, muzzle forward, a hand on the barrel in front
			var up := 0.0
			var dir7 := Vector3(0.02, -0.24, -1.0).normalized()
			# rolled outward and well out on the shoulder: drum and pan stay clear of his helmet
			var wide := {"mg34": 0.035, "dp28": 0.045}.get(String(d.get("id", "")), 0.01) as float
			var on := ch * Vector3(0.158 + wide, 0.225 + up, 0.0)
			var roll := {"mg34": -0.5, "dp28": 1.15}.get(String(d.get("id", "")), 0.25) as float
			# Eleven kilos: it keeps its line while his chest turns under it at every step.
			var steady := Basis(Quaternion.IDENTITY.slerp(ch.basis.get_rotation_quaternion(), lerpf(0.6, 0.18, smoothstep(0.6, 1.8, m._speed_s))))
			var b7 := steady * Basis.looking_at(dir7, Vector3(sin(roll), cos(roll), 0.0))
			return Transform3D(b7, on - b7 * Vector3(0.0, -0.030, -0.13 if type == "mg" else -0.30))
	return Transform3D()


## Hand to hand: where the weapon is in a blow (Melee.pose). Each is a few places the weapon passes
## through: [part of the blow, muzzle direction, up, grip from the chest].
const BLOWS := {
	"guard": [[0.0, Vector3(-0.16, 0.20, -1.0), Vector3(-0.2, 1.0, 0.0), Vector3(0.150, -0.180, -0.170)]],
	"thrust": [
		[0.00, Vector3(-0.16, 0.20, -1.0), Vector3(-0.2, 1.0, 0.0), Vector3(0.150, -0.180, -0.170)],
		[0.26, Vector3(-0.12, 0.06, -1.0), Vector3(-0.3, 1.0, 0.0), Vector3(0.185, -0.200, 0.010)],
		[0.46, Vector3(-0.17, 0.10, -1.0), Vector3(-0.5, 1.0, 0.0), Vector3(0.055, -0.060, -0.430)],
		[0.60, Vector3(-0.17, 0.10, -1.0), Vector3(-0.5, 1.0, 0.0), Vector3(0.060, -0.070, -0.420)],
		[1.00, Vector3(-0.16, 0.20, -1.0), Vector3(-0.2, 1.0, 0.0), Vector3(0.150, -0.180, -0.170)]],
	"butt": [
		[0.00, Vector3(-0.16, 0.20, -1.0), Vector3(-0.2, 1.0, 0.0), Vector3(0.150, -0.180, -0.170)],
		[0.26, Vector3(-0.35, 0.95, -0.25), Vector3(0.2, 0.3, 1.0), Vector3(0.200, -0.170, -0.120)],
		[0.46, Vector3(-0.45, 0.45, 0.75), Vector3(0.1, 0.85, -0.5), Vector3(0.010, 0.060, -0.340)],
		[0.60, Vector3(-0.60, 0.35, 0.70), Vector3(0.1, 0.85, -0.5), Vector3(-0.030, 0.060, -0.340)],
		[1.00, Vector3(-0.16, 0.20, -1.0), Vector3(-0.2, 1.0, 0.0), Vector3(0.150, -0.180, -0.170)]],
	"ward": [
		[0.00, Vector3(-0.16, 0.20, -1.0), Vector3(-0.2, 1.0, 0.0), Vector3(0.150, -0.180, -0.170)],
		[0.34, Vector3(-0.90, 0.42, -0.30), Vector3(0.1, 0.4, -1.0), Vector3(0.170, 0.000, -0.300)],
		[0.50, Vector3(-0.95, 0.60, -0.20), Vector3(0.1, 0.4, -1.0), Vector3(0.150, 0.060, -0.330)],
		[1.00, Vector3(-0.16, 0.20, -1.0), Vector3(-0.2, 1.0, 0.0), Vector3(0.150, -0.180, -0.170)]],
}


func _fight(f: Dictionary, ch: Transform3D) -> Transform3D:
	var keys: Array = BLOWS[f["k"]]
	var u: float = f["u"]
	var i := 0
	while i < keys.size() - 1 and u > float(keys[i + 1][0]):
		i += 1
	var a := _blow_key(keys[i], ch)
	if i == keys.size() - 1:
		return a
	var k := clampf((u - float(keys[i][0])) / (float(keys[i + 1][0]) - float(keys[i][0])), 0.0, 1.0)
	return a.interpolate_with(_blow_key(keys[i + 1], ch), k * k if float(keys[i + 1][0]) == 0.46 else smoothstep(0.0, 1.0, k))


func _blow_key(key: Array, ch: Transform3D) -> Transform3D:
	var at: Vector3 = key[3]
	if type == "pistol":
		at += Vector3(0.05, 0.10, -0.12)
	# the chest leads, but the weapon stays level when he leans into it
	return Transform3D(Basis.looking_at((key[1] as Vector3).normalized(), key[2]), ch.origin + Basis(Vector3.UP, ch.basis.get_euler().y) * (at + Vector3(0.0, 0.0, 0.0)))


## Where the right hand takes the weapon when it hangs from it, and what it closes round.
func _carry_point() -> Array:
	match String(d.get("id", "")):
		"mg34":
			return [Vector3(0.020, 0.082, -0.345), 0.007]
		"dp28":
			return [Vector3(0.0, 0.016, -0.330), 0.027]
		"pzb39":
			return [Vector3(0.0, 0.076, -0.390), 0.007]
		"ptrd41":
			return [Vector3(0.0, 0.082, -0.580), 0.008]
		"mp40":
			return [Vector3(0.0, 0.0, -0.090), 0.022]
		"ppsh41", "ppd40":
			return [Vector3(0.0, -0.006, -0.045), 0.022]
		"svt40":
			return [Vector3(0.0, -0.012, -0.200), 0.022]
	return [Vector3(0.0, -0.008, -0.155), 0.021]


# ---------------------------------------------------------------- per frame

func place(dt: float, p: Dictionary, first: bool) -> void:
	_skill = p.get("skill", 0.5)
	shot += dt
	var want: String = m._gun_mode
	if want == "slung" and type == "pistol":
		want = "holster"
	mode = choose(want, p)
	var act_hands: bool = want in ["hands", "trail", "blind", "port", "bait"]
	if want == "port":
		mode = "act_port"
	elif want == "trail":
		mode = "trail"
	if type == "pistol" and mode in ["act_port", "bait", "hands", "trail"]:
		mode = "pistol_low"
	var vis: bool = mode not in ["none", "holster"] and m._gun_vis
	if mode != _was:
		_was = mode
		_since = 0.0
	_since += dt
	_kick_body(dt)
	_wall(dt, p)
	using = [false, false]
	finger = 0.0
	var tgt := Transform3D()
	var follow := 1.0 - exp(-dt * lerpf(7.0, 24.0, smoothstep(0.05, 0.5, _since)))
	var glued := false
	if mode in ["trail", "hip", "pistol_low"]:
		tgt = _from_hand()
		glued = true
	elif act_hands and mode != "trail":
		tgt = _from_act(want, p)
		glued = true
	elif vis:
		tgt = _heavy_hands(target(p), dt, first)
		if mode in ["aim", "ready", "rest_aim", "prone_aim", "assault"]:
			tgt = _shot_kick(tgt)
	if glued and _since > 0.45:
		follow = 1.0
	# The head goes to the sight, and the weapon comes a little to the head.
	var looking: bool = mode in ["aim", "rest_aim", "prone_aim"] and type != "pistol" and d.has("eye")
	var press := 1.0 if looking and m.view_look == Vector3.INF else 0.0
	if looking and m._bolt > -0.1 and bool(d.get("bolt_action", false)):
		press = 0.0  # he lifts his head off the stock to work the bolt
	if looking and p.has("cheek") and not bool(p["cheek"]):
		press = 0.0
	_cheek = move_toward(_cheek, press, dt * 3.6) if not first else press
	if looking and vis and m.view_look == Vector3.INF:
		var miss := _sight(tgt, 1.0, false)
		var rest: bool = mode != "aim"
		var give := miss.limit_length(0.09)
		if rest:
			give.y = 0.0  # it stands on its bipod or on the wall
		_shift = _shift.lerp(give, 1.0 if first else 1.0 - exp(-dt * 12.0))
	else:
		_shift = _shift.lerp(Vector3.ZERO, 1.0 - exp(-dt * 10.0))
	tgt.origin += _shift
	if _pull > 0.01 and vis and mode in ["aim", "ready", "low", "lowready", "port", "belly", "assault", "reload"]:
		# Something in front of the muzzle: he draws the weapon in and tips it up.
		tgt.basis = tgt.basis * Basis(Vector3.RIGHT, 0.95 * _pull)
		tgt.origin += Vector3(0.03, -0.10, 0.10) * _pull
	if vis and not far and (TWO_HANDS.has(mode) or mode in ["hands", "act_port"]):
		_rough = true
		tgt.origin += _reach(tgt, p)
		_rough = false
	if vis and m.gun_mi.visible and not first:
		m._gun_xf = (m._gun_xf as Transform3D).interpolate_with(tgt, follow)
	else:
		m._gun_xf = tgt
	var through: bool = vis and m.view_look != Vector3.INF and m.is_inside_tree() and mode in ["aim", "ready", "rest_aim", "prone_aim", "assault", "belly", "low", "lowready", "port", "trail", "reload"]
	_view = move_toward(_view, 1.0 if through else 0.0, dt * 4.0)
	if not through:
		_view_eye = Vector3.INF
	if _view > 0.0 and vis and m.view_look != Vector3.INF:
		m._gun_xf = (m._gun_xf as Transform3D).interpolate_with(_before_his_eyes(dt), smoothstep(0.0, 1.0, _view))
	elif vis and not looking and not far:
		_keep_clear()
	if looking and vis and _cheek > 0.01:
		_sight(m._gun_xf, _cheek, true)
	if vis and m._lying_gun != null:
		if is_instance_valid(m._lying_gun):
			m._lying_gun.queue_free()
		m._lying_gun = null
	m.gun_mi.visible = vis
	m.gun_mi.transform = m._gun_xf
	if vis and far:
		pass
	elif vis:
		_hands_on(dt, p)
	else:
		m._ik_arms = [m._ik_arms[0] and want in ["slung"], m._ik_arms[1] and want in ["slung"]]
		if not far:
			_work_hands(p)  # a holstered pistol does not keep him from hauling, digging or tying
	_parts(dt, p, vis)


static var _slings := {}
var _strap: MeshInstance3D
var _strap_z := 0.0


func _smg_hang() -> Transform3D:
	var across := Basis.looking_at(Vector3(0.78, -0.62, 0.0).normalized(), Vector3.UP)
	var reach := 0.256 if "de_binoc" in m.pieces or "su_binoc" in m.pieces else 0.206
	return Transform3D(across, Vector3(-0.08, -0.015, -reach))


func _smg_sling(hang: Transform3D) -> Mesh:
	var key := "smg/%s/%s" % [d.get("id", ""), hang.origin.z]
	if not _slings.has(key):
		var fore := Vector3(0,0,-0.65*float(d.get("muzzle",0.45)))
		var rear := Vector3(0,0,0.52*float(d.get("butt",0.30)))
		_sew_sling(key, hang, [hang*fore, Vector3(0.136,0.072,-0.162),
			Vector3(0.120,0.195,-0.090), Vector3(0.115,0.225,-0.018),
			Vector3(0.089,0.211,0.075), Vector3(0,0.213,0.089),
			Vector3(-0.097,0.211,0.070), Vector3(-0.125,0.224,-0.016),
			Vector3(-0.130,0.191,-0.101), hang*rear])
	return _slings[key]


## The sling as it lies when the rifle hangs from it: from the band over the shoulder, down before
## it and back under the arm to the butt. In the weapon's own space; it hangs still on his chest.
func _worn_sling(part: Array) -> Mesh:
	var id := String(d.get("id", ""))
	if _slings.has(id):
		return _slings[id]
	var loose: Mesh = part[0]
	var fore := Vector3(0, 0, 9)
	var rear := Vector3(0, 0, -9)
	for v: Vector3 in loose.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		fore = v if v.z < fore.z else fore
		rear = v if v.z > rear.z else rear
	var hang := Transform3D(Basis.looking_at(Vector3(0.12, 1.0, 0.10).normalized(), Vector3(0.35, 0.0, 1.0)), Vector3(0.18, -0.045, 0.135))
	var pts: Array = [hang * (fore + (part[1] as Vector3)), Vector3(0.140, 0.228, 0.050), Vector3(0.136, 0.232, -0.010), Vector3(0.136, 0.190, -0.085),
		Vector3(0.136, 0.120, -0.128), Vector3(0.136, 0.050, -0.142), Vector3(0.146, -0.025, -0.130), Vector3(0.176, -0.085, -0.060), Vector3(0.196, -0.110, 0.030), hang * (rear + (part[1] as Vector3))]
	_sew_sling(id, hang, pts)
	return _slings[id]


func _sew_sling(id: String, hang: Transform3D, pts: Array) -> void:
	var c := Curve3D.new()
	c.bake_interval = 0.02
	for i in range(pts.size()):
		var t: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)) / 6.0
		c.add_point(pts[i], -t, t)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var back := hang.affine_inverse()
	var line := c.get_baked_points()
	for i in range(line.size()):
		var way := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
		var out := (line[i] - Vector3(0.07, 0.06, 0.0)).normalized()
		var wide := way.cross(out).normalized() * 0.013
		out = wide.cross(way).normalized()
		for s in [-1.0, 1.0]:
			st.set_normal((back.basis * out).normalized())
			# the worn belt leather of the kit's picture (STRIP_Y in tools/kit_table.py), there and back every half metre
			st.set_uv(Vector2(pingpong(i * 0.02, 0.5) * 0.5, lerpf(1724.0, 1776.0, 0.5 + 0.5 * s) / 2048.0))
			st.add_vertex(back * (line[i] + wide * s))
		if i > 0:
			for k in [-2, -1, 0, 0, -1, 1]:
				st.add_index(i * 2 + k)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/textures/gear/gear_col.webp")
	mat.albedo_color = Color(1.25, 1.2, 1.15)
	mat.roughness = 0.62
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	_slings[id] = st.commit()


## On the march the weapon has a weight of its own: it comes a moment after the body at every step,
## and dips and rolls a little with it.
func _heavy_hands(tgt: Transform3D, dt: float, first: bool) -> Transform3D:
	var at: Vector3 = (m._glob[m.CHEST] as Transform3D).origin
	_lag = at if first or _lag.distance_to(at) > 0.4 else _lag.lerp(at, 1.0 - exp(-dt * 11.0))
	var go: float = smoothstep(0.2, 1.2, m._speed_s)
	_swing = move_toward(_swing, go if mode in ["port", "lowready", "belly", "low"] else 0.0, dt * 3.0)
	if _swing < 0.01 or far:
		return tgt
	var off := (_lag - at).limit_length(0.035) * 0.7 * _swing
	var u: float = m._phase
	var run: float = smoothstep(1.2, 1.9, m._speed_s)
	var by := Vector3(sin(u * 2.0 - 0.6) * lerpf(0.022, 0.045, run), sin(u - 0.4) * lerpf(0.030, 0.060, run), sin(u - 0.9) * lerpf(0.030, 0.055, run)) * _swing
	tgt.basis = Basis.from_euler(by) * tgt.basis
	tgt.origin += off + Vector3(sin(u) * lerpf(0.004, 0.010, run) * _swing, 0.0, 0.0)
	return tgt


## On its way from one place to another the weapon goes round his head, not through it, and an end
## of it never dips into the ground under him.
func _keep_clear() -> void:
	var gun: Transform3D = m._gun_xf
	var a := gun * Vector3(0.0, 0.0, float(d.get("butt", 0.35)))
	var b := gun * Vector3(0.0, 0.0, -float(m.gun_def.get("muzzle", 0.75)))
	var head: Vector3 = (m._glob[m.HEAD] as Transform3D) * Vector3(0.0, 0.096, -0.01)
	var off := Geometry3D.get_closest_point_to_segment(head, a, b) - head
	if off.length() < 0.129:
		m._gun_xf.origin += (off.normalized() if off.length() > 0.01 else Vector3.RIGHT) * (0.129 - off.length())
	var low := minf(a.y, b.y)
	if low < 0.35 and not m.height_fn.is_null() and m.is_inside_tree():
		# near the ground, which may slope or be the side of a hole
		var xf: Transform3D = m.global_transform
		var size: float = xf.basis.get_scale().y
		for e: Vector3 in [a, b]:
			var w := xf * e
			low = minf(low, (w.y - float(m.height_fn.call(w.x, w.z))) / size)
	if low < 0.0:
		m._gun_xf.origin.y += minf(-low, 0.35)


var _view := 0.0  # how far the weapon is where he sees it himself


var _view_eye := Vector3.INF
var _last_view_eye := Vector3.INF
var _fp_prev_look := Vector3.INF
var _fp_sway := Vector2.ZERO
var _fp_sprint := 0.0
var _fp_reload := 0.0
var _fp_dip := 0.0
var _fp_last_pose := "stand"


func drawn_eye() -> Vector3:
	if _view_eye == Vector3.INF or _last_view_eye == Vector3.INF:
		return Vector3.INF
	return _last_view_eye.lerp(_view_eye, Engine.get_physics_interpolation_fraction())


## Seen through his own eyes: dynamic rifle & arms moving together as one weighted physical assembly
## (figure-8 walk bob, cross-chest tactical sprint, mouse-look inertia lag, strafe/lean bank,
## stance spring dip, reload cant, bayonet thrust, and recoil/bolt kick).
func _before_his_eyes(dt: float) -> Transform3D:
	var own: Transform3D = m.global_transform
	var look: Basis = own.basis.orthonormalized().transposed() * Basis.looking_at(m.view_look, Vector3.UP)
	var eye: Vector3 = (m._glob[m.HEAD] as Transform3D) * EYE
	# Match the camera's head sway before solving the arms. Keep recoil and mouse aim direct.
	_last_view_eye = _view_eye
	if _view_eye == Vector3.INF or _view_eye.distance_to(eye) > 0.25:
		_view_eye = eye
		_last_view_eye = eye
	else:
		_view_eye = _view_eye.lerp(eye, 1.0 - exp(-16.0 * dt))
	eye = _view_eye.lerp(eye, m.view_ads)

	var ads_k: float = smoothstep(0.0, 1.0, m.view_ads)
	var hip_k: float = 1.0 - ads_k
	var spd: float = float(m._speed_s)
	var move_k: float = clampf(spd / 1.45, 0.0, 1.0)
	var is_sprint: bool = (spd > 2.05 or mode == "trail") and ads_k < 0.2
	_fp_sprint = lerpf(_fp_sprint, 1.0 if is_sprint else 0.0, 1.0 - exp(-8.5 * dt))
	_fp_reload = lerpf(_fp_reload, 1.0 if mode == "reload" else 0.0, 1.0 - exp(-9.0 * dt))

	# Stance transition dip (crouch / prone / vault landing)
	var cur_pose: String = str(m._last_pose)
	if cur_pose != _fp_last_pose:
		_fp_dip = -0.055 if cur_pose in ["crouch", "prone"] else 0.032
		_fp_last_pose = cur_pose
	_fp_dip = lerpf(_fp_dip, 0.0, 1.0 - exp(-7.5 * dt))

	# Mouse-look inertia lag (weapon trails behind rapid turns with spring recovery)
	if _fp_prev_look != Vector3.INF and dt > 0.0001:
		var delta_v: Vector3 = m.view_look - _fp_prev_look
		var right_w: Vector3 = Vector3.UP.cross(m.view_look).normalized()
		var yaw_vel: float = clampf(delta_v.dot(right_w) / dt, -6.0, 6.0)
		var pitch_vel: float = clampf(delta_v.y / dt, -6.0, 6.0)
		_fp_sway = _fp_sway.lerp(Vector2(yaw_vel * 0.014, pitch_vel * 0.012), 1.0 - exp(-10.0 * dt))
	else:
		_fp_sway = Vector2.ZERO
	_fp_prev_look = m.view_look

	# Organic breathing + synchronized figure-8 stride bob (moves rifle AND both IK arms together!)
	var t_now: float = float(m._t)
	var ph: float = float(m._phase)
	var breath_scale: float = (0.22 if m.view_breath else 1.0) * (0.45 if m.view_braced else 1.0) * (1.55 if m.view_wounded else 1.0)
	var b_freq: float = 2.35 if m.view_wounded else 1.55
	var breath_x: float = sin(t_now * b_freq) * 0.0038 * breath_scale * (0.35 + 0.65 * hip_k)
	var breath_y: float = cos(t_now * (b_freq * 0.58)) * 0.0046 * breath_scale * (0.35 + 0.65 * hip_k)
	var bob_amp: float = move_k * (0.14 + 0.86 * hip_k) * (1.0 + 0.65 * _fp_sprint)
	var bob_x: float = cos(ph) * 0.022 * bob_amp
	var bob_y: float = -absf(sin(ph)) * 0.024 * bob_amp + sin(ph * 2.0) * 0.006 * bob_amp
	var bob_roll: float = cos(ph) * 0.055 * bob_amp
	var bob_pitch: float = sin(ph * 2.0) * 0.026 * bob_amp

	# Base carry offset (keep rifle & both hands cleanly framed in 1P during walk, sprint, reload & bayonet!)
	var heavy: bool = mode in ["assault", "belly", "low", "lowready", "port", "trail"]
	var aside := Vector3(0.082, -0.072, -0.038) if heavy else Vector3(0.065, -0.062, -0.030)
	aside *= 1.0 - ads_k * (0.0 if mode == "assault" else 1.0)
	aside += Vector3(breath_x + bob_x - _fp_sway.x * 0.55 * hip_k, breath_y + bob_y + _fp_dip - _fp_sway.y * 0.45 * hip_k, 0.0)
	# Weapon Inspect [I], Grenade pin-pull, Bandage wrap & Bayonet lunge
	var insp_u: float = clampf(1.0 - float(m.view_inspect) / 2.8, 0.0, 1.0) if float(m.view_inspect) > 0.0 else 0.0
	var insp_k: float = sin(insp_u * PI) if float(m.view_inspect) > 0.0 else 0.0
	var insp_flip: float = sin(clampf((insp_u - 0.25) / 0.5, 0.0, 1.0) * PI) if float(m.view_inspect) > 0.0 else 0.0
	var gren_k: float = clampf(float(m.view_grenade), 0.0, 1.0)
	var band_k: float = clampf(float(m.view_bandage), 0.0, 1.0)
	var melee_k: float = sin(clampf(float(m.view_melee) / 0.42, 0.0, 1.0) * PI)
	var sp_eff: float = _fp_sprint * (1.0 - maxf(melee_k, maxf(insp_k, maxf(gren_k, band_k))))
	# Tactical sprint holds weapon diagonally across lower-center viewport with energetic pump
	aside += Vector3(-0.042, 0.018, -0.032) * sp_eff
	# Reload dips slightly & cants left so bolt/magazine action is clearly visible
	aside += Vector3(-0.028, -0.018, 0.012) * _fp_reload
	# Inspect lifts rifle cleanly across center chest so player inspects wood stock, receiver & bolt
	aside += Vector3(-0.055, 0.028, -0.055) * insp_k
	# Grenade & Bandage tuck rifle down-left while utility action plays
	aside += Vector3(-0.09, -0.14, 0.04) * gren_k
	aside += Vector3(-0.06, -0.12 + sin(t_now * 6.5) * 0.018, 0.03) * band_k
	aside += Vector3(-0.025, 0.055, -0.26) * melee_k

	# Combined angular dynamics: recoil kick + bolt twist + walk roll + sprint + reload + inspect + lean + bayonet
	var kick := exp(-shot * 11.0) * (1.0 if shot < 1.0 else 0.0)
	var bolt_roll: float = sin(clampf(_bolt_hand, 0.0, 1.0) * PI) * 0.16
	var rot_pitch: float = 0.052 * kick + bob_pitch - 0.07 * sp_eff + 0.08 * _fp_reload + 0.14 * insp_k - 0.25 * gren_k - 0.20 * band_k - _fp_sway.y * (0.55 + 0.45 * hip_k) + 0.10 * melee_k
	var rot_yaw: float = 0.46 * sp_eff + 0.22 * _fp_reload + 0.72 * insp_k + 0.35 * band_k - _fp_sway.x * (0.65 + 0.35 * hip_k) - 0.08 * melee_k
	var rot_roll: float = bob_roll - 0.18 * sp_eff + 0.34 * _fp_reload + (0.28 + 0.55 * insp_flip) * insp_k + sin(t_now * 6.5) * 0.12 * band_k - float(m.view_lean) * 0.14 - float(m._bank_lean) * 0.22 + bolt_roll - 0.24 * melee_k
	var dyn := Basis(Vector3.UP, rot_yaw) * Basis(Vector3.RIGHT, rot_pitch) * Basis(Vector3.FORWARD, rot_roll)
	var b := look * dyn
	return Transform3D(b, eye + look * (aside + Vector3(0.0, 0.0, 0.042 * kick)) - b * m.view_point())


## Brings the right eye to the sight line by bending neck and head. Returns how far it stays off.
func _sight(gun: Transform3D, w: float, write: bool) -> Vector3:
	var eye: Vector3 = gun * (d["eye"] as Vector3)
	var par: Transform3D = m._glob[m.CHEST]
	var neck_o: Vector3 = par * (m._rest[m.NECK] as Vector3)
	var hl: Vector3 = m._rest[m.HEAD]
	# Face along the barrel, leaning over the stock.
	var face := gun.basis.orthonormalized() * Basis.from_euler(Vector3(-0.06, 0.05, -0.30))
	var need := eye - face * EYE
	var dir := (need - neck_o).normalized()
	var up := par.basis.orthonormalized().y
	var off := up.angle_to(dir)
	var most := 0.95
	if off > most:
		dir = up.slerp(dir, most / off)
	var x := (face.x - dir * face.x.dot(dir)).normalized()
	var neck := Basis(x, dir, x.cross(dir))
	var head_o := neck_o + neck * hl
	var miss := need - head_o
	if write:
		var pb := par.basis.orthonormalized()
		var qn := Quaternion((pb.transposed() * neck).orthonormalized())
		m._q[m.NECK] = (m._q[m.NECK] as Quaternion).slerp(qn, w)
		m._fk(m.NECK, m.NECK + 1)
		var nb := (m._glob[m.NECK] as Transform3D).basis.orthonormalized()
		var qh := Quaternion((nb.transposed() * face).orthonormalized())
		m._q[m.HEAD] = (m._q[m.HEAD] as Quaternion).slerp(qh, w)
		m._fk(m.HEAD, m.HEAD + 2)
	# The weapon has to move the other way for the eye to meet it.
	return -miss


## How far the weapon must come closer for the hands to get to it.
func _reach(tgt: Transform3D, _p: Dictionary) -> Vector3:
	var move := Vector3.ZERO
	for k in range(2 if m.lod == 0 else 1):
		for side in [1, 0]:
			if side == 0 and (type == "pistol" or (mode == "reload")):
				continue
			var t := tgt
			t.origin += move
			var h := _grasp(side, t)
			var sh: Vector3 = (m._glob[m.UA_L if side == 0 else m.UA_R] as Transform3D).origin
			var v := h.origin - sh
			if v.length_squared() > REACH * REACH:
				var back := -v.normalized() * (v.length() - REACH)
				if mode in ["prone_aim", "rest_aim"]:
					back.y = 0.0
				move += back * (1.0 if side == 1 else 0.6)
	return move.limit_length(0.30 if mode == "blind" else 0.16)


## Each hand where it belongs on the weapon (weapon placed at t).
func _grasp(side: int, t: Transform3D) -> Transform3D:
	var b := t.basis
	if side == 1:
		var c: Vector3 = t * (d.get("grip", Vector3(0.0, -0.035, 0.03)) as Vector3)
		var rake: float = d.get("rake", 0.3)
		var axis := b * Vector3(0.0, -cos(rake), sin(rake))
		var h := fist(1, c, axis, b * Vector3(-0.30, 0.0, -1.0), 0.0165)
		return _ease_wrist(1, h, c, axis, 0.55)
	var lh: Vector3 = d.get("lh", Vector3(0.0, -0.02, -0.32))
	var how: String = d.get("hold", "under")
	if type == "pistol":
		var cp: Vector3 = t * lh
		return cup(0, cp, b * Vector3(1.0, 0.15, 0.0), b * Vector3(0.1, -0.25, -1.0))
	if String(d.get("id", "")) in ["ppsh41", "ppd40"]:
		# the drum lies in the palm
		var at0: Vector3 = t * Vector3(-0.010, -0.168, -0.132)
		return _ease_wrist(0, cup(0, at0, b * Vector3(0.18, 1.0, 0.0), b * Vector3(1.0, 0.0, -0.4)), at0, b * Vector3.UP, 0.9)
	if how == "post":
		var cq: Vector3 = t * lh
		var h1 := fist(0, cq, b * Vector3.DOWN, b * Vector3(0.35, 0.0, -1.0), 0.017)
		return _ease_wrist(0, h1, cq, b * Vector3.DOWN, 0.6)
	var slide := 0.0
	if how == "under":
		# The hand comes back along the fore-end when the arm is too short for it.
		var sh: Vector3 = (m._glob[m.UA_L] as Transform3D).origin
		var far := sh.distance_to(t * lh)
		slide = clampf(far - 0.50, 0.0, 0.14) + clampf((0.34 - far) * 1.2, 0.0, 0.13)
	var at: Vector3 = t * (lh + Vector3(0.0, 0.0, slide))
	var n := b * Vector3(0.22, 1.0, 0.0)
	return _ease_wrist(0, cup(0, at, n, b * Vector3(1.0, 0.0, -0.75)), at, n, 0.95)


## The weapon hangs from the right hand, which goes on moving with the arm.
func _from_hand() -> Transform3D:
	var hand: Transform3D = m._glob[m.HA_R]
	var cp := _carry_point()
	var at: Vector3 = cp[0]
	var r: float = cp[1]
	if type == "pistol":
		at = d["grip"]
	var body: Basis = (m._glob[m.PELVIS] as Transform3D).basis.orthonormalized()
	var pel: Transform3D = m._glob[m.PELVIS]
	var lying := 1.0 - smoothstep(0.25, 0.85, body.y.y)  # going down on his belly, or getting up from it
	# Clear of the thigh; a heavy one hangs steady beside the hip.
	var w := pel.affine_inverse() * hand.origin
	if type in ["mg", "atr"]:
		var kneel: bool = m._last_pose in ["kneel", "crouch"]
		w = Vector3(0.315 + (0.055 if m.pieces.has("de_ammobox") else 0.0) + (0.03 if kneel else 0.0), -0.045 + 0.24 * lying, -0.06 + clampf(w.z, -0.12, 0.12) * 0.4 + 0.10 * lying)
	else:
		w.x = maxf(w.x, 0.285)
		w.z = clampf(w.z, -0.30, 0.16)
	_wrist = _within(1, Transform3D(Basis(), pel * w)).origin
	# Ahead over the ground, however far he bends: the muzzle never dips with his hips.
	var fwd: Vector3 = -(body.z)
	fwd = Vector3(fwd.x, 0.0, fwd.z) + Vector3(body.y.x, 0.0, body.y.z) * lying
	fwd = fwd.normalized() if fwd.length() > 0.2 else Vector3.FORWARD
	var arm: Vector3 = (_wrist - (m._glob[m.FA_R] as Transform3D).origin).normalized()
	# The muzzle keeps ahead, nodding with the swing of the arm.
	var nod := clampf(-arm.dot(fwd) * 0.35, -0.3, 0.25)
	var dir := (fwd + Vector3.UP * (nod - 0.10)).normalized()
	if type == "pistol":
		dir = (fwd - Vector3.UP * 0.9).normalized()
	elif type in ["mg", "atr"]:
		dir = (fwd + Vector3.UP * (nod * 0.4 - 0.04)).normalized()
		if m._last_pose in ["kneel", "crouch"]:
			dir = Basis(Vector3.UP, -0.22) * dir  # past the knee, not through it
	var b := Basis.looking_at(dir, Vector3.UP)
	if type == "pistol":
		var tp := Transform3D(b, Vector3.ZERO)
		return Transform3D(b, _wrist - _grasp_plain(tp).origin)
	var hf := fist(1, Vector3.ZERO, b.z, Vector3.DOWN, r)
	return Transform3D(b, _wrist - hf.origin - b * at)


## The right hand on the pistol grip, without giving way to the forearm.
func _grasp_plain(t: Transform3D) -> Transform3D:
	var rake: float = d.get("rake", 0.3)
	return fist(1, t * (d["grip"] as Vector3), t.basis * Vector3(0.0, -cos(rake), sin(rake)), t.basis * Vector3(-0.30, 0.0, -1.0), 0.0165)


## Acts whose captured hands say where the weapon is.
func _from_act(want: String, p: Dictionary) -> Transform3D:
	var rp: Vector3 = (m._glob[m.HA_R] as Transform3D) * Vector3(0.0, MID, 0.0)
	var lp: Vector3 = (m._glob[m.HA_L] as Transform3D) * Vector3(0.0, MID, 0.0)
	if want == "hands" and type in ["mg", "atr"]:  # a heavy one rests on his lap
		rp.y -= 0.17
		lp.y -= 0.17
	var along := Vector3(-0.12, -0.12, -1.0)
	if want == "hands" and rp.distance_to(lp) > 0.12:
		along = lp - rp
	elif want == "port":
		along = Vector3(-0.35, 1.0, -0.12)  # upright against his chest
	elif want == "bait":
		along = Vector3(-0.1, 1.0, -0.45)
		rp = rp.lerp(lp, 0.3)
	along = along.normalized()
	var grip: Vector3 = d.get("grip", Vector3(0.0, -0.035, 0.03))
	if want in ["blind"]:
		# Laid over the edge without looking.
		var level := Basis(Vector3.RIGHT, float(p.get("aim_pitch", 0.0)))
		var mid := (rp + lp) * 0.5
		var t := Transform3D(level * Basis(Vector3.UP, sin(m._t * 5.0) * 0.05), Vector3(mid.x + 0.48 * float(p.get("side", 0.0)), float(p.get("edge", mid.y)) / m._height_scale + 0.09, minf(mid.z, -0.25)))
		return _shot_kick(t)
	if want == "bait":
		grip = Vector3(0.0, -0.01, -0.16)
	var b := Basis.looking_at(along, Vector3.UP if absf(along.y) < 0.95 else Vector3.BACK)
	return Transform3D(b, rp - b * grip)


# ---------------------------------------------------------------- hands

func _hands_on(dt: float, p: Dictionary) -> void:
	var gun: Transform3D = m._gun_xf
	var wound: String = p.get("wound", "")
	var free: Array = [not m._ik_arms[0], not m._ik_arms[1]]
	if TWO_HANDS.has(mode):
		using[1] = true
		using[0] = type != "pistol" or mode in ["reload", "prone_aim", "prone_carry"]
		if wound == "arm_l" and mode not in ["aim", "rest_aim", "prone_aim", "reload"]:
			using[0] = false
		hands[1] = _grasp(1, gun)
		hands[0] = _grasp(0, gun)
		curl[1] = bend(0.0165)
		var thick := 0.026
		if String(d.get("id", "")) in ["ppsh41", "ppd40"]:
			thick = 0.074
		elif String(d.get("hold", "")) == "post":
			thick = 0.018
		curl[0] = bend(thick)
		thumb[1] = Vector3(0.45, 0.0, 1.05)
		thumb[0] = Vector3(0.55, 0.0, 0.5 if thick > 0.02 else 1.0)
		finger = 1.0 if mode in ["aim", "rest_aim", "prone_aim", "blind", "assault"] and (shot < 0.25 or _cheek > 0.8 or mode == "assault") else 0.0
		if type == "pistol" and mode == "aim":
			finger = 1.0
		_work_bolt(gun)
		if mode == "reload":
			_reload(clampf(float(p.get("reload_t", 0.0)), 0.0, 1.0), gun)
		# Hands an act wants for something else stay free.
		if m._act_w > 0.0 or not (m._act_whole as Dictionary).is_empty():
			for side in range(2):
				if free[side]:
					using[side] = false
	elif mode == "sit":
		if type == "smg":
			hands[1] = _grasp(1, gun)
			hands[0] = _grasp(0, gun)
			curl = [bend(0.024), bend(0.0165)]
			thumb = [Vector3(0.5, 0.0, 0.6), Vector3(0.45, 0.0, 1.0)]
		else:
			# one fist over the other round the fore-end
			var thick_s := 0.030 if type == "mg" else 0.022
			for side in range(2):
				var up_s := 0.74 if side == 1 else 0.60
				var cs: Vector3 = gun * Vector3(0.0, -0.006, float(d.get("butt", 0.35)) - up_s)
				var in_s := 1.0 if side == 0 else -1.0
				hands[side] = _ease_wrist(side, fist(side, cs, gun.basis.z, Vector3(in_s * 0.55, 0.0, -0.85), thick_s), cs, gun.basis.z, 0.9)
				curl[side] = bend(thick_s)
				thumb[side] = Vector3(0.5, 0.0, 0.9)
		using = [true, true]
	elif mode in ["trail", "hip", "pistol_low"]:
		# The hand carries; it only turns to lie along what it holds.
		var cp := _carry_point()
		var c: Vector3 = gun * (cp[0] as Vector3)
		var h: Transform3D
		if type == "pistol":
			h = _grasp_plain(gun)
			curl[1] = bend(0.0165)
		else:
			h = fist(1, c, gun.basis.z, Vector3.DOWN, cp[1])
			curl[1] = bend(cp[1])
		hands[1] = h
		using[1] = true
		thumb[1] = Vector3(0.4, 0.0, 1.0)
	elif mode == "sling" and m._act_w < 0.05:
		# Thumb hooked in the sling before the shoulder
		var ch: Transform3D = m._glob[m.CHEST]
		hands[1] = fist(1, ch * Vector3(0.137, 0.045, -0.150), ch.basis * Vector3(0.1, -1.0, 0.1), ch.basis * Vector3(-0.8, 0.0, 0.6), 0.006)
		curl[1] = bend(0.008)
		thumb[1] = Vector3(0.5, 0.0, 0.9)
		using[1] = true
	elif mode == "shoulder":
		var z := -0.42 if type == "mg" else -0.62
		var c2: Vector3 = gun * Vector3(0.0, 0.018, z)
		hands[1] = fist(1, c2, gun.basis.z, gun.basis * Vector3(-0.6, 0.8, 0.0), 0.024 if type == "mg" else 0.014)
		hands[1] = _ease_wrist(1, hands[1], c2, gun.basis.z, 1.0)
		curl[1] = bend(0.022)
		thumb[1] = Vector3(0.4, 0.0, 0.9)
		using[1] = true
	elif String(m._gun_mode) in ["hands", "port", "bait"]:
		hands[1] = _grasp(1, gun)
		hands[0] = _grasp(0, gun)
		using = [mode != "bait", mode != "bait"]
		if String(m._gun_mode) == "bait":
			using = [false, false]
		curl = [bend(0.026), bend(0.0165)]
		thumb = [Vector3(0.5, 0.0, 0.6), Vector3(0.45, 0.0, 1.0)]
	point = [false, false]
	if _work_hands(p):
		return
	if p.get("officer", false) and m._signal_t >= 0.0:
		using[0] = false
	if mode in ["trail", "hip", "sling", "shoulder", "pistol_low"]:
		m._ik_arms = [false, using[1]]
	else:
		m._ik_arms = [using[0], using[1]]
	# Physical left hand-plant IK onto the exact top rail of the fence, wall or sandbag during vault!
	_vault_hand_on = false
	if p.has("vault_data"):
		var vd: Dictionary = p["vault_data"]
		if str(vd.get("kind", "vault")) != "step":
			var vt := clampf(float(vd.get("t", 0.0)), 0.0, 1.0)
			var w_plant := smoothstep(0.04, 0.14, vt) * (1.0 - smoothstep(0.58, 0.76, vt))
			if w_plant > 0.05 and m.skel != null and m.skel.is_inside_tree():
				var inv: Transform3D = m.skel.global_transform.affine_inverse()
				var up := (inv.basis * Vector3.UP).normalized()
				var vdir_w: Vector3 = (vd.get("dir", Vector3.FORWARD) as Vector3)
				var left_rail_w: Vector3 = Vector3.UP.cross(vdir_w).normalized()
				# Plant cupped left palm squarely onto the woven top rail directly beneath the cantilevered left shoulder!
				var edge_w: Vector3 = (vd.get("edge", m.global_position) as Vector3) + left_rail_w * 0.08 - Vector3(0.0, 0.18, 0.0)
				var fwd := (inv.basis * vdir_w).normalized()
				if fwd.length_squared() < 0.01:
					fwd = Vector3.FORWARD
				var target_l: Vector3 = inv * edge_w
				# Clamp smoothly inside left arm reach from left shoulder so IK extends straight and weight-bearing!
				var sh_l: Vector3 = (m._glob[m.UA_L] as Transform3D).origin
				var v_l := target_l - sh_l
				if v_l.length() > REACH * 1.05:
					target_l = sh_l + v_l.normalized() * (REACH * 1.05)
				var y := -fwd
				var x := (-up - y * (-up).dot(y)).normalized()
				var b := Basis(x, y, x.cross(y))
				hands[0] = Transform3D(b, target_l - b * Vector3(0.0, MID, 0.0))
				curl[0] = Vector2(0.42, 0.52)
				thumb[0] = Vector3(0.38, 0.0, 0.52)
				using[0] = true
				m._ik_arms = [true, using[1]]
				_vault_hand_on = true
				return
	_left_hand(dt, p, wound)
	if m.fresh:
		_gesture(dt, p, wound)


# Where a waiting man keeps his hands (men built with "fresh"). He takes a place, stays there for a good while and
# lets go again: closed fist round the sling, or the arm just hangs. The left always hangs: a hand
# at the hip, the chest or the face looked affected on him.
var _post := ["", ""]
var _post_w := [0.0, 0.0]
var _post_left := [0.0, 0.0]
var _ges_on := [0.0, 0.0]
var _hitch := -1.0       # the strap has crept off the shoulder: one short pull
var _hitch_wait := 9.0


func _gesture(dt: float, p: Dictionary, wound: String) -> void:
	_ges_on = [0.0, 0.0]
	var may: bool = String(p.get("pose", "stand")) == "stand" and mode in ["sling", "shoulder", "slung", "none", ""] and float(m._speed_s) < 0.3 and m.lod < 2 \
		and (m._act_whole as Dictionary).is_empty() and m._act_w <= 0.0 and m._signal_t < 0.0 and float(p.get("suppression", 0.0)) < 0.2
	_hitch_wait -= dt
	if _hitch >= 0.0:
		_hitch += dt / 0.9
		if _hitch >= 1.0:
			_hitch = -1.0
			_hitch_wait = m._rng.randf_range(12.0, 28.0)
	elif _hitch_wait <= 0.0 and float(_post_w[1]) >= 1.0 and _post[1] == "strap":
		_hitch = 0.0
	for side in range(2):
		if using[side]:
			_post_w[side] = 0.0
			continue
		_post_left[side] -= dt
		var stay: bool = may and float(_post_left[side]) > 0.0 and not wound.begins_with("arm")
		if float(_post_w[side]) <= 0.0 and float(_post_left[side]) <= 0.0 and may:
			var u: float = m._rng.randf()
			_post[side] = ("strap" if u < 0.8 and mode == "slung" else "") if side == 1 else ""
			if p.has("posts"):
				_post[side] = p["posts"][side]
			_post_left[side] = m._rng.randf_range(11.0, 24.0) if _post[side] != "" else m._rng.randf_range(5.0, 12.0)
			stay = true
		_post_w[side] = move_toward(_post_w[side], 1.0 if stay and _post[side] != "" else 0.0, dt / 0.95)
		var x: float = _post_w[side]
		if x > 0.0 and _post[side] != "":
			_take_post(side, x * x * x * (x * (x * 6.0 - 15.0) + 10.0))


func _take_post(side: int, w: float) -> void:
	var ch: Transform3D = m._glob[m.CHEST]
	var pull := sin(clampf(_hitch, 0.0, 1.0) * PI) if _hitch >= 0.0 else 0.0
	hands[side] = fist(1, ch * Vector3(0.128, 0.030 + 0.030 * pull, -0.150 - 0.010 * pull), ch.basis * Vector3(0.12, -1.0, 0.10), ch.basis * Vector3(-0.85, 0.0, 0.52), 0.008)
	curl[side] = Vector2(1.15, 1.45)
	thumb[side] = Vector3(0.55, 0.0, 0.95)
	using[side] = true
	m._ik_arms[side] = true
	m._ik_w[side] = w
	_ges_on[side] = w


## Running with the weapon in one hand the other has nothing to do: it swings, or holds the helmet
## on his head, or keeps the bread bag from knocking against him. (0 swings, 1 head, 2 bag)
var _brace := 0
var _brace_w := 0.0
var _brace_wait := 0.0


func _left_hand(dt: float, p: Dictionary, wound: String) -> void:
	var idle: bool = mode in ["none", "slung", "sling", "holster"]  # a medic, a man with his rifle on his back
	var may: bool = (idle or mode == "trail" and type != "pistol") and float(m._speed_s) > 1.75 and p.has("gait") and not wound.begins_with("arm") \
		and (m._act_whole as Dictionary).is_empty() and m._act_w <= 0.0 and m._signal_t < 0.0 and m.lod < 2 and not p.get("panic", false)
	_brace_wait -= dt
	if may and _brace_wait <= 0.0:
		var u: float = m._rng.randf()
		_brace = 0 if u < 0.5 else (1 if u < 0.76 else 2)
		_brace_wait = m._rng.randf_range(2.5, 6.0)
	elif not may:
		_brace_wait = minf(_brace_wait, 0.25)
	_brace_w = move_toward(_brace_w, 1.0 if may and _brace > 0 and _brace_wait > 0.4 else 0.0, dt * 3.2)
	if _brace_w <= 0.01 or not (idle or mode == "trail"):
		return
	if _brace == 1:
		var hd: Transform3D = m._glob[m.HEAD]
		hands[0] = cup(0, hd * Vector3(-0.090, 0.188, -0.042), hd.basis * Vector3(0.80, -0.60, 0.0), hd.basis * Vector3(0.55, 0.70, -0.45))
		curl[0] = Vector2(0.30, 0.35)
	else:
		var hip: Transform3D = m._glob[m.PELVIS]
		hands[0] = cup(0, hip * Vector3(-0.185, 0.03, 0.02), hip.basis * Vector3(1.0, 0.0, -0.1), hip.basis * Vector3(0.15, -0.75, -0.65))
		curl[0] = Vector2(0.35, 0.40)
	thumb[0] = Vector3(0.25, 0.0, 0.4)
	using[0] = true
	m._ik_arms[0] = true
	m._ik_w[0] = smoothstep(0.0, 1.0, _brace_w)


## Hands that have other work than the weapon: lying on a table, at the rope, on a wound, at the spade.
func _work_hands(p: Dictionary) -> bool:
	if p.has("lay"):
		_rest_hands(p["lay"])
		return true
	if p.has("grips"):
		# A steering wheel, the grips of a machine gun, a handwheel: rods in the world to close his fists round.
		var inv: Transform3D = m.skel.global_transform.affine_inverse()
		var size: float = inv.basis.get_scale().x
		for side in range(2):
			var g: Dictionary = p["grips"][side]
			var gc: Vector3 = inv * (g["at"] as Vector3)
			var gr: float = float(g["r"]) * WorldMetrics.VEHICLE_SCALE * size
			var ga: Vector3 = inv.basis * (g["axis"] as Vector3)
			hands[side] = _ease_wrist(side, fist(side, gc, ga, inv.basis * (g["to"] as Vector3), gr), gc, ga, 1.2)
			curl[side] = bend(gr)
			thumb[side] = Vector3(0.5, 0.0, 0.9)
		using = [true, true]
		m._ik_arms = [true, true]
		return true
	if p.has("sit") and mode in ["slung", "sling", "holster", "none"] and float(p["sit"].get("w", 1.0)) > 0.6 and float(p["sit"]["lean"]) < 0.7:
		# Nothing to hold: his hands lie on his knees.
		for side in range(2):
			var knee: Vector3 = (m._glob[m.SH_L if side == 0 else m.SH_R] as Transform3D).origin
			hands[side] = cup(side, knee + Vector3(0.0, 0.075, 0.07), Vector3(0.0, -1.0, -0.12), Vector3(0.25 if side == 0 else -0.25, -0.15, -1.0))
			curl[side] = Vector2(0.35, 0.35)
			thumb[side] = Vector3(0.3, 0.0, 0.4)
		using = [true, true]
		m._ik_arms = [true, true]
		return true
	if m._haul_u >= 0.0 and String(p.get("act", "")) == "haul":
		for side in range(2):
			var on: Array = m.haul_hand(side)
			var inward := 1.0 if side == 0 else -1.0
			var c: Vector3 = on[0]
			hands[side] = _ease_wrist(side, fist(side, c, Vector3.UP, Vector3(inward * 0.5, 0.0, -0.85), 0.012), c, Vector3.UP, 0.8)
			curl[side] = bend(0.012).lerp(Vector2(0.8, 0.95), 1.0 - float(on[1]))
			thumb[side] = Vector3(0.5, 0.0, 0.9)
		using = [true, true]
		m._ik_arms = [true, true]
		return true
	var doing := String(p.get("act", ""))
	if m._tie_u >= 0.0 and doing.begins_with("tie_"):
		using = [doing != "tie_arm_l", doing != "tie_arm_r"]  # he cannot use the arm he is tying
		for side in range(2):
			var on: Array = m.tie_hand(side, doing)
			hands[side] = _ease_wrist(side, fist(side, on[0], on[2], on[3], 0.010), on[0], on[2], 0.9)
			curl[side] = bend(0.010)
			thumb[side] = Vector3(0.5, 0.0, 1.0)
		m._ik_arms = using.duplicate()
		return true
	if m._spade_u >= 0.0 and String(p.get("act", "")) == "dig":
		# Left hand low on the shaft, right hand on the grip at its end.
		m._spade_off = Vector3.ZERO
		for k in range(4):
			var sp: Transform3D = m.spade_xf()
			hands[0] = fist(0, sp * Vector3(0.0, 0.33, 0.0), sp.basis.y, sp.basis * Vector3(0.7, 0.0, -0.7), 0.015)
			hands[1] = fist(1, sp * Vector3(0.0, 0.60, 0.0), sp.basis.y, sp.basis * Vector3(-0.7, 0.0, -0.7), 0.016)
			# The spade goes no further than his arms.
			var v: Vector3 = hands[k % 2].origin - (m._glob[m.UA_L if k % 2 == 0 else m.UA_R] as Transform3D).origin
			if k < 3 and v.length() > REACH:
				m._spade_off -= v.normalized() * (v.length() - REACH)
		curl = [bend(0.016), bend(0.016)]
		thumb = [Vector3(0.5, 0.0, 0.9), Vector3(0.45, 0.0, 1.0)]
		using = [true, true]
		m._ik_arms = [true, true]
		return true
	return false


## Hands lying on something, or a finger on a map. For each side: how much of the arm obeys (w),
## where the palm lies and where the fingers point (world), how closed it is, pointing or not.
var point := [false, false]


func _rest_hands(rest: Array) -> void:
	var to: Transform3D = m.skel.global_transform.affine_inverse()
	var up := (to.basis * Vector3.UP).normalized()
	using = [false, false]
	m._ik_arms = [false, false]
	for side in range(2):
		var r: Dictionary = rest[side]
		var w: float = r["w"]
		if w < 0.02:
			continue
		var y := -(to.basis * (r["dir"] as Vector3)).normalized()
		var x := (-up if side == 0 else up)
		x = (x - y * x.dot(y)).normalized()
		x = x.rotated(y, float(r.get("turn", 0.0)) * (1.0 if side == 0 else -1.0))
		var b := Basis(x, y, x.cross(y))
		hands[side] = Transform3D(b, to * (r["at"] as Vector3) + up * HALF - b * Vector3(0.0, MID, 0.0))
		curl[side] = r.get("curl", Vector2(0.10, 0.12))
		thumb[side] = Vector3(0.12, 0.0, 0.28)
		point[side] = r.get("point", false)
		using[side] = true
		m._ik_arms[side] = true
		m._ik_w[side] = w


## Bolt-action: lift, back, forward, down. Moves the bolt itself and the hand on it.
func _work_bolt(gun: Transform3D) -> void:
	_bolt_up = 0.0
	_bolt_open = 0.0
	_bolt_hand = 0.0
	if not bool(d.get("bolt_action", false)):
		_bolt_open = clampf(1.0 - shot / 0.09, 0.0, 1.0) if type != "pistol" else clampf(1.0 - shot / 0.13, 0.0, 1.0)
		return
	var b: float = m._bolt
	if b < 0.0 or mode == "reload":
		return
	_bolt_up = smoothstep(0.20, 0.32, b) * (1.0 - smoothstep(0.70, 0.80, b))
	_bolt_open = smoothstep(0.32, 0.48, b) * (1.0 - smoothstep(0.52, 0.70, b))
	var on := smoothstep(0.02, 0.20, b) * (1.0 - smoothstep(0.80, 0.98, b))
	hands[1] = (hands[1] as Transform3D).interpolate_with(_on_bolt(gun), on)
	curl[1] = (curl[1] as Vector2).lerp(Vector2(1.15, 1.35), on)
	_bolt_hand = on
	if b > 0.46 and b < 0.60 and _case_t <= 0.0 and shot < 1.6:
		_eject(gun, 1.0)


func _handle() -> Vector3:
	var h: Vector3 = d.get("bolt", Vector3(0.05, 0.0, 0.0))
	var c := Vector3(0.0, 0.023, h.z)
	return c + Basis(Vector3.BACK, 1.15 * _bolt_up) * (h - c) + Vector3(0.0, 0.0, float(d.get("pull", 0.09)) * _bolt_open)


## The right hand on the bolt handle: it lies between thumb and curled fingers.
func _on_bolt(gun: Transform3D) -> Transform3D:
	var at := gun * _handle()
	var b := gun.basis
	# It comes from below and from the side, wrist low, so that it stays clear of his face.
	var y := -(b * Vector3(-0.55, 0.45 + 0.35 * _bolt_up, -0.60 + 0.15 * _bolt_open)).normalized()
	var x := (b * Vector3(0.80, 0.35, -0.30)).normalized()
	x = (x - y * x.dot(y)).normalized()
	var hb := Basis(x, y, x.cross(y))
	return Transform3D(hb, at - hb * Vector3(-0.030, -0.112, -0.012))


# ---------------------------------------------------------------- reloading

## A hand cannot go farther than its arm is long.
func _within(side: int, h: Transform3D) -> Transform3D:
	var sh: Vector3 = (m._glob[m.UA_L if side == 0 else m.UA_R] as Transform3D).origin
	h.origin = sh + (h.origin - sh).limit_length(REACH)
	return h


func _seg(t: float, a: float, b: float) -> float:
	return smoothstep(a, b, t)


func _pouch(side: int) -> Transform3D:
	var pel: Transform3D = m._glob[m.PELVIS]
	var sx := -1.0 if side == 0 else 1.0
	if m._last_pose in ["prone", "crawl"]:
		# lying down he keeps the ammunition beside him
		var sh: Vector3 = (m._glob[m.UA_L if side == 0 else m.UA_R] as Transform3D).origin
		return cup(side, Vector3(sh.x + sx * 0.10, 0.05, sh.z - 0.16), Vector3.DOWN, Vector3(0.0, 0.0, -1.0))
	var at := pel * Vector3(sx * 0.105, 0.135, -0.165)
	return cup(side, at, pel.basis * Vector3(0.0, 0.15, 1.0), pel.basis * Vector3(-sx * 0.55, -0.8, 0.0))


## The left hand on the magazine in the weapon, as it takes it out.
func _on_mag(gun: Transform3D) -> Transform3D:
	var b := gun.basis
	var at: Vector3 = gun * (d.get("mag", Vector3(0.0, -0.1, -0.1)) as Vector3)
	match String(d.get("id", "")):
		"ppsh41", "ppd40":
			return cup(0, gun * Vector3(-0.010, -0.168, -0.132), b * Vector3(0.18, 1.0, 0.0), b * Vector3(1.0, 0.0, -0.4))
		"dp28":
			return cup(0, gun * Vector3(-0.095, 0.082, -0.125), b * Vector3(0.35, -1.0, 0.0), b * Vector3(1.0, 0.25, -0.2))
		"mg34":
			return cup(0, gun * Vector3(-0.138, 0.0, -0.105), b * Vector3(1.0, 0.2, 0.0), b * Vector3(0.0, 0.3, -1.0))
		"p08", "tt33":
			return cup(0, gun * Vector3(0.0, -0.100, 0.035), b * Vector3(0.0, 1.0, 0.0), b * Vector3(1.0, 0.0, -0.5))
	return fist(0, at, b * Vector3.DOWN, b * Vector3(0.35, 0.0, -1.0), 0.015)


func _reload(t: float, gun: Transform3D) -> void:
	var b := gun.basis
	if type == "rifle" and String(d.get("id", "")) != "svt40" or type == "atr":
		# Bolt open, a clip from the pouch, pressed down with the thumb, bolt home.
		var single: bool = type == "atr"
		_bolt_up = _seg(t, 0.06, 0.10) * (1.0 - _seg(t, 0.86, 0.90))
		_bolt_open = _seg(t, 0.10, 0.16) * (1.0 - _seg(t, 0.78, 0.86))
		var grip: Transform3D = hands[1]
		var bolt := _on_bolt(gun)
		var pouch := _pouch(1)
		var over: Vector3 = d.get("mag", Vector3(0.0, 0.045, -0.06))
		var press := _seg(t, 0.58, 0.72)
		var clip_at := gun * (over + Vector3(0.0, 0.030 * (1.0 - press) + 0.10 * (1.0 - _seg(t, 0.44, 0.55)), 0.0))
		var top_b := Basis(b * Vector3(1.0, 0.0, 0.0), b * Vector3(0.0, 0.75, 0.66), b * Vector3(0.0, -0.66, 0.75)).orthonormalized()
		var top := Transform3D(top_b, clip_at - top_b * Vector3(-0.030, -0.115, -0.022))
		var h := grip
		h = h.interpolate_with(bolt, _seg(t, 0.0, 0.06))
		h = h.interpolate_with(pouch, _seg(t, 0.17, 0.28))
		h = h.interpolate_with(top, _seg(t, 0.34, 0.48))
		h = h.interpolate_with(bolt, _seg(t, 0.73, 0.79))
		h = h.interpolate_with(grip, _seg(t, 0.91, 1.0))
		hands[1] = h
		var closed := _seg(t, 0.28, 0.33) * (1.0 - _seg(t, 0.72, 0.76))
		curl[1] = Vector2(0.85, 0.95)
		_show_load("round" if single else "clip", t > 0.29 and t < 0.74, h * Transform3D(Basis(), Vector3(-0.030, -0.115, -0.022)).origin, b, press, closed)
		if t < 0.18:
			_bolt_case(gun, t)
		_foley(t, 0.40, "clip")
		return
	# A box, drum, pan or belt: the left hand takes the empty one out and brings a full one.
	var mg: bool = type == "mg"
	var a0 := 0.05
	var seat := _on_mag(gun)
	var out_way := b * (Vector3(-0.14, 0.10, 0.0) if mg else Vector3(-0.03, -0.17, 0.03))
	if String(d.get("id", "")) == "dp28":
		out_way = b * Vector3(-0.10, 0.12, 0.05)
	var outm := Transform3D(seat.basis, seat.origin + out_way)
	var pouch_l := _pouch(0)
	var left: Transform3D = hands[0]
	var hl := left
	hl = hl.interpolate_with(seat, _seg(t, 0.0, 0.10))
	hl = hl.interpolate_with(outm, _seg(t, 0.13, 0.22))
	hl = hl.interpolate_with(pouch_l, _seg(t, 0.24, 0.40))
	hl = hl.interpolate_with(outm, _seg(t, 0.46, 0.60))
	hl = hl.interpolate_with(seat, _seg(t, 0.61, 0.70))
	hl = hl.interpolate_with(left, _seg(t, 0.74, 0.84))
	hl = _within(0, hl)
	hands[0] = hl
	curl[0] = bend(0.016) if type != "mg" and String(d.get("id", "")) not in ["ppsh41", "ppd40"] else bend(0.06)
	var held: bool = t > 0.12 and t < 0.71
	if _mis.has("Mag"):
		var mi: MeshInstance3D = _mis["Mag"]
		var home := Transform3D(Basis(), d["parts"]["Mag"][1])
		if held:
			var rel := seat.affine_inverse() * (gun * home)
			mi.transform = gun.affine_inverse() * (hl * rel)
			mi.visible = t < 0.34 or t > 0.42  # away in the pouch, then the new one
		else:
			mi.transform = home
			mi.visible = true
	_foley(t, 0.55, "belt" if str(m.gun_def.get("type", "")) == "mg" and m._german else "mag")
	# and the right hand cocks it
	var cock := _seg(t, 0.82, 0.87) * (1.0 - _seg(t, 0.95, 1.0))
	if type != "pistol":
		_bolt_open = _seg(t, 0.87, 0.90) * (1.0 - _seg(t, 0.92, 0.95))
		if String(d.get("id", "")) != "mp40":
			hands[1] = (hands[1] as Transform3D).interpolate_with(_on_bolt(gun), cock)
		else:
			# its handle is on the left, for the left hand
			var at := gun * (_handle() + Vector3(-0.004, 0.0, 0.0))
			var hold := fist(0, at, b * Vector3(-0.2, -1.0, 0.0), b * Vector3(0.5, 0.0, -0.9), 0.006)
			hands[0] = (hands[0] as Transform3D).interpolate_with(hold, cock)
	else:
		_bolt_open = 1.0 - _seg(t, 0.84, 0.88)


func _bolt_case(gun: Transform3D, t: float) -> void:
	if t > 0.14 and _case_t <= 0.0:
		_eject(gun, 1.0)


var _foley_done := -1.0
func _foley(t: float, at: float, kind: String) -> void:
	if t < 0.1:
		_foley_done = -1.0
	if t >= at and _foley_done < 0.0:
		_foley_done = 1.0
		if m.sound != null and m.lod < 2:
			m.sound.foley(kind, m.global_position + Vector3(0, 1.2 * m._height_scale, 0), -9.0)


static var _clip_mesh: ArrayMesh
static var _round_mesh: ArrayMesh
static var _case_mesh: ArrayMesh


static func _ammo() -> void:
	if _clip_mesh != null:
		return
	var brass := Color(0.72, 0.53, 0.22)
	var lead := Color(0.55, 0.36, 0.24)
	for kind in range(3):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var n: int = [5, 1, 1][kind]
		var k: float = [1.0, 1.7, 1.0][kind]
		for i in range(n):
			var y := -0.011 * i * k
			_rod(st, Vector3(0.0, y, 0.026 * k), Vector3(0.0, y, -0.026 * k), 0.0056 * k, 0.0050 * k, brass)
			if kind < 2:
				_rod(st, Vector3(0.0, y, -0.026 * k), Vector3(0.0, y, -0.052 * k), 0.0040 * k, 0.0010, lead)
		if kind == 0:
			_rod(st, Vector3(0.0, 0.007, 0.028), Vector3(0.0, -0.051, 0.028), 0.0065, 0.0065, Color(0.3, 0.3, 0.31))
		var mt := StandardMaterial3D.new()
		mt.vertex_color_use_as_albedo = true
		mt.vertex_color_is_srgb = true
		mt.metallic = 0.6
		mt.roughness = 0.35
		mt.cull_mode = BaseMaterial3D.CULL_DISABLED
		st.set_material(mt)
		var out := st.commit()
		if kind == 0:
			_clip_mesh = out
		elif kind == 1:
			_round_mesh = out
		else:
			_case_mesh = out


static func _rod(st: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float, c: Color) -> void:
	var ax := (b - a).normalized()
	var u := ax.cross(Vector3.RIGHT if absf(ax.x) < 0.9 else Vector3.UP).normalized()
	var w := ax.cross(u)
	for i in range(6):
		var a0 := TAU * i / 6.0
		var a1 := TAU * (i + 1) / 6.0
		var d0 := u * cos(a0) + w * sin(a0)
		var d1 := u * cos(a1) + w * sin(a1)
		for v in [[a + d0 * r0, d0], [b + d0 * r1, d0], [b + d1 * r1, d1], [a + d0 * r0, d0], [b + d1 * r1, d1], [a + d1 * r0, d1]]:
			st.set_color(c)
			st.set_normal(v[1])
			st.add_vertex(v[0])


func _show_load(kind: String, on: bool, at: Vector3, b: Basis, press: float, _closed: float) -> void:
	if m._headless or m.lod > 0:
		on = false
	if _load == null:
		if not on:
			return
		_ammo()
		_load = MeshInstance3D.new()
		_load.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.add_child(_load)
	_load.visible = on
	if on:
		_load.mesh = _clip_mesh if kind == "clip" else _round_mesh
		_load.transform = Transform3D(b, at - b * Vector3(0.0, 0.045 * press, 0.0))


## A spent case jumps out to the right and falls.
func _eject(gun: Transform3D, k: float) -> void:
	_case_t = 0.9
	if m._headless or m.lod > 0 or not m.is_inside_tree():
		return
	_ammo()
	if _case == null:
		_case = MeshInstance3D.new()
		_case.mesh = _case_mesh
		_case.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_case.top_level = true
		m.add_child(_case)
	_case.visible = true
	var w: Transform3D = m.global_transform * gun
	_case.global_transform = Transform3D(w.basis, w * Vector3(0.020, 0.035, -0.05))
	var bw := w.basis.orthonormalized()
	_case_v = (bw * Vector3(1.5, 1.6, 0.35)) * k * m._height_scale


# ---------------------------------------------------------------- the shot

func on_fire() -> void:
	shot = 0.0
	_shots += 1
	if type in ["smg", "mg", "pistol"] or String(d.get("id", "")) == "svt40":
		if _case_t <= 0.45:
			_eject(m._gun_xf, 1.2)


## 0..1..0 over a shot: a hard start, then giving way.
func _blow() -> float:
	if shot > 0.75:
		return 0.0
	return smoothstep(0.0, 0.035, shot) * exp(-maxf(0.0, shot - 0.035) * 7.5)


func _shot_kick(t: Transform3D) -> Transform3D:
	var k := _blow()
	if k <= 0.004 and shot > 1.0:
		return t
	var back := 0.050
	var rise := 0.115
	match type:
		"atr":
			back = 0.085
			rise = 0.075
		"mg":
			back = 0.016
			rise = 0.012
		"smg":
			back = 0.018
			rise = 0.028
		"pistol":
			back = 0.040
			rise = 0.30
	rise *= lerpf(1.35, 0.85, _skill)
	if mode in ["prone_aim", "rest_aim"]:
		rise *= 0.5
	if type in ["rifle"]:
		# After the blow the muzzle sinks a little below the target before he takes aim again.
		rise = rise * k - 0.030 * smoothstep(0.18, 0.40, shot) * (1.0 - smoothstep(0.55, 0.95, shot))
	else:
		rise *= k
	t.origin += t.basis * Vector3(0.0, 0.006 * k, back * k)
	t.basis = t.basis * Basis.from_euler(Vector3(rise, -0.012 * k * sin(_shots * 2.1), 0.02 * k))
	if m._bolt > 0.0 and bool(d.get("bolt_action", false)):
		var w := smoothstep(0.0, 0.2, m._bolt) * (1.0 - smoothstep(0.8, 1.0, m._bolt))
		if mode == "aim":
			# The rifle sinks from the cheek and tips over to the right, towards the hand.
			t.basis = t.basis * Basis.from_euler(Vector3(0.03 * w, 0.03 * w, -0.30 * w))
			t.origin += Vector3(0.015, -0.085, -0.02) * w
		elif mode in ["rest_aim", "prone_aim"]:
			t.basis = t.basis * Basis(Vector3.BACK, -0.22 * w)
	return t


## The shoulder takes the blow and the trunk gives with it.
func _kick_body(_dt: float) -> void:
	var k := _blow()
	if k < 0.01 or not String(m._gun_mode) in ["aim", "prone_aim"]:
		return
	var much: float = {"rifle": 1.0, "atr": 1.7, "smg": 0.30, "mg": 0.25, "pistol": 0.35}.get(type, 0.5)
	if m._gun_mode == "prone_aim":
		much *= 0.45
	m._q[m.CHEST] = (m._q[m.CHEST] as Quaternion) * Quaternion.from_euler(Vector3(0.050 * k * much, -0.075 * k * much, 0.0))
	m._q[m.SPINE] = (m._q[m.SPINE] as Quaternion) * Quaternion.from_euler(Vector3(0.035 * k * much, -0.030 * k * much, 0.0))
	m._fk(m.SPINE, m.NMAIN)


## Something close in front of the muzzle, told by the soldier: he draws the weapon in.
func _wall(dt: float, p: Dictionary) -> void:
	_pull = lerpf(_pull, float(p.get("wall", 0.0)), 1.0 - exp(-dt * 8.0))


# ---------------------------------------------------------------- moving parts

func _parts(dt: float, _p: Dictionary, vis: bool) -> void:
	if _case != null and _case.visible:
		_case_t -= dt
		_case_v.y -= 9.8 * m._height_scale * dt
		_case.global_position += _case_v * dt
		_case.rotate_object_local(Vector3.RIGHT, 14.0 * dt)
		if _case_t <= 0.0:
			_case.visible = false
	elif _case_t > 0.0:
		_case_t -= dt
	if mode != "reload" and _load != null:
		_load.visible = false
	var cast := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if m.lod == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if m.gun_mi.cast_shadow != cast:
		m.gun_mi.cast_shadow = cast
	var parts: Dictionary = d.get("parts", {})
	if type == "smg":
		var worn: bool = vis and m.lod == 0 and mode in ["sling","slung"] and _since > 0.25
		if worn and _strap == null:
			_strap = MeshInstance3D.new()
			m.gun_mi.add_child(_strap)
			_mis["worn"] = _strap
		if worn:
			var hang := _smg_hang()
			if _strap.mesh == null or _strap_z != hang.origin.z:
				_strap.mesh = _smg_sling(hang)
				_strap_z = hang.origin.z
		if _strap != null:
			_strap.visible = worn
	if parts.is_empty():
		return
	# Close up the parts are separate; from afar the weapon is one mesh.
	var split: bool = vis and (m.lod == 0 or _mis.has("Bipod") or parts.has("Rest"))
	if split != _split:
		_split = split
		m.gun_mi.mesh = parts["Body"] if split else parts["all"]
	for k in _mis:
		if not split:
			_mis[k].visible = false
	if not split:
		return
	if _mis.has("sling") and type == "smg":
		_mis["sling"].visible = not (mode in ["sling","slung"])
	elif _mis.has("sling"):
		var on_him: bool = mode in ["sling", "slung"] and type == "rifle"
		if on_him and _strap == null:
			_strap = MeshInstance3D.new()
			_strap.mesh = _worn_sling(parts["sling"])
			m.gun_mi.add_child(_strap)
			_mis["worn"] = _strap
		_mis["sling"].visible = not on_him
		if _strap != null:
			_strap.visible = on_him and _since > 0.25
	if _mis.has("Bolt"):
		var o: Vector3 = parts["Bolt"][1]
		var up := 1.15 * _bolt_up
		var piv := Vector3(0.0, 0.023, 0.0)
		var r := Basis(Vector3.BACK, up)
		_mis["Bolt"].transform = Transform3D(r, piv - r * piv + r * o + Vector3(0.0, 0.0, float(d.get("pull", 0.09)) * _bolt_open))
		_mis["Bolt"].visible = true
	if _mis.has("Mag") and mode != "reload":
		_mis["Mag"].transform = Transform3D(Basis(), parts["Mag"][1])
		_mis["Mag"].visible = true
	if _mis.has("Bipod"):
		var down: bool = mode == "prone_aim" or (mode == "reload" and m._last_pose == "prone")
		_mis["Bipod"].transform = Transform3D(Basis(Vector3.RIGHT, 0.0 if down else -1.50), parts["Bipod"][1])
		_mis["Bipod"].visible = true


# ---------------------------------------------------------------- arms and fingers

## Solves the arms onto the hands. w: how much of it, per side (an act may keep part of its own).
func arms(w: Array, dt: float) -> void:
	for side in range(2):
		if not m._ik_arms[side] or float(w[side]) < 0.02:
			continue
		var ua: int = m.UA_L if side == 0 else m.UA_R
		var free := [m._q[ua], m._q[ua + 1], m._q[ua + 2]]
		var own: bool = using[side]
		var end: Vector3 = (hands[side] as Transform3D).origin if own else m._hand_tgt[side]
		var sh: Vector3 = (m._glob[ua] as Transform3D).origin
		var res: Array = m._two_bone(sh, end, m.UPPER_ARM, m.FOREARM, pole(side), false)
		m._set_ik(ua, ua + 1, ua + 2, res[0], res[1], false)
		if own:
			var fb := (m._glob[ua + 1] as Transform3D).basis.orthonormalized()
			m._q[ua + 2] = Quaternion((fb.transposed() * (hands[side] as Transform3D).basis).orthonormalized())
			m._glob[ua + 2] = Transform3D((hands[side] as Transform3D).basis, res[1])
			if _ges_on[side] > 0.0:
				_easy_wrist(ua)
		if float(w[side]) < 0.98:
			for i in range(3):
				m._q[ua + i] = (free[i] as Quaternion).slerp(m._q[ua + i], w[side])
			m._fk(ua, ua + 3)
	_ease_arms(dt)


## Bends a gesture's wrist no farther than a wrist goes; the forearm rolls for the rest.
func _easy_wrist(ua: int) -> void:
	var q: Quaternion = m._q[ua + 2]
	if q.w < 0.0:
		q = -q
	var twist := Quaternion(0.0, q.y, 0.0, q.w).normalized()
	var swing := q * twist.inverse()
	var roll := clampf(2.0 * atan2(twist.y, twist.w), -1.9, 1.9)
	m._q[ua + 1] = (m._q[ua + 1] as Quaternion) * Quaternion(Vector3.UP, roll * 0.55)
	swing = Quaternion(Vector3.UP, roll * 0.55).inverse() * swing * Quaternion(Vector3.UP, roll * 0.55)
	var by := swing.get_angle()
	if by > 0.95:
		swing = Quaternion.IDENTITY.slerp(swing, 0.95 / by)
	m._q[ua + 2] = swing * Quaternion(Vector3.UP, roll * 0.45)
	m._fk(ua, ua + 3)


# A hand that lets go of one thing and takes another needs a moment to get there.
const ARM_SECS := 0.28
var _arm_q := [[], []]        # the arms as they were drawn last
var _arm_t := [1.0, 1.0]
var _arm_step := -1.0
var _vault_hand_on := false


func _ease_arms(dt: float) -> void:
	var fresh: bool = _arm_step < 0.0 or m._t < _arm_step or m._t - _arm_step > dt * 1.5 + 0.01
	_arm_step = m._t
	for side in range(2):
		var ua: int = m.UA_L if side == 0 else m.UA_R
		var snap_vault := side == 0 and _vault_hand_on
		if not fresh and _arm_t[side] >= 1.0 and not snap_vault:
			var far_off := 0.0
			for i in range(3):
				far_off = maxf(far_off, (_arm_q[side][i] as Quaternion).angle_to((m._q[ua + i] as Quaternion).normalized()))
			if far_off > 0.55 * maxf(1.0, dt * 30.0):
				_arm_t[side] = 0.0
		if fresh or snap_vault:
			_arm_t[side] = 1.0
		if _arm_t[side] < 1.0:
			# Each step goes a part of the way that is left, so a goal that moves is never overrun.
			var done := smoothstep(0.0, 1.0, _arm_t[side])
			_arm_t[side] = minf(1.0, _arm_t[side] + dt / ARM_SECS)
			var e := (smoothstep(0.0, 1.0, _arm_t[side]) - done) / maxf(1.0 - done, 0.0001)
			for i in range(3):
				m._q[ua + i] = (_arm_q[side][i] as Quaternion).slerp((m._q[ua + i] as Quaternion).normalized(), e)
			m._fk(ua, ua + 3)
		if not fresh and not snap_vault:
			# However the goal moved, an arm has only so much speed in it.
			var held := false
			for i in range(3):
				var was: Quaternion = _arm_q[side][i]
				var now := (m._q[ua + i] as Quaternion).normalized()
				var by := was.angle_to(now)
				var most := (0.42 if i < 2 else 0.60) * maxf(1.0, dt * 30.0)
				if by > most:
					m._q[ua + i] = was.slerp(now, most / by)
					held = true
			if held:
				_arm_t[side] = minf(_arm_t[side], 0.5)
				m._fk(ua, ua + 3)
		_arm_q[side] = [(m._q[ua] as Quaternion).normalized(), (m._q[ua + 1] as Quaternion).normalized(), (m._q[ua + 2] as Quaternion).normalized()]


# An idle hand is a loose fist, the thumb over the fingers; they move together, not one by one. For index to little finger
# the bend of the first and the second joint, then the thumb (forward, across).
const LOOSE := [1.30, 1.65, 1.36, 1.68, 1.40, 1.70, 1.42, 1.70, 0.10, 0.30]
const SHUT := [1.42, 1.74, 1.46, 1.76, 1.50, 1.78, 1.52, 1.78, 0.10, 0.36]
var _clench := [-1.0, -1.0]
var _clench_wait := [5.0, 9.0]


## Hands of a waiting man (built with "fresh"): the wrist stays in line with the arm; now and then he makes a fist.
func _hand_life(dt: float) -> void:
	var calm: bool = mode not in ["aim", "rest_aim", "prone_aim", "blind", "assault", "reload"] and float(m._speed_s) < 0.4
	for side in range(2):
		var sx := -1.0 if side == 0 else 1.0
		_clench_wait[side] -= dt
		if _clench[side] >= 0.0:
			_clench[side] += dt / 2.2
			if _clench[side] >= 1.0:
				_clench[side] = -1.0
				_clench_wait[side] = m._rng.randf_range(8.0, 20.0)
		elif _clench_wait[side] <= 0.0 and calm:
			_clench[side] = 0.0
		var on := 0.0
		if _clench[side] >= 0.0:
			on = smoothstep(0.0, 0.30, _clench[side]) * (1.0 - smoothstep(0.55, 1.0, _clench[side]))
		var base: int = BodyMesh.FINGER_BASE[side]
		if using[side]:
			for k in range(10):
				_free_q[side][k] = m._q[base + k]
		else:
			var ease := 1.0 - exp(-dt * 7.0)
			for f in range(5):
				var j := 8 if f == 0 else (f - 1) * 2
				var x := lerpf(LOOSE[j], SHUT[j], on * 0.8) + 0.02 * sin(m._t * 0.5 + side)
				var y := lerpf(LOOSE[j + 1], SHUT[j + 1], on * 0.8)
				var a := Vector3(x, 0.0, -sx * y) if f == 0 else Vector3((f - 2.5) * -0.03, 0.0, -sx * x)
				var b := Vector3(0.0, 0.0, -sx * y * (0.6 if f == 0 else 1.0))
				_free_q[side][f * 2] = (_free_q[side][f * 2] as Quaternion).slerp(Quaternion.from_euler(a), ease)
				_free_q[side][f * 2 + 1] = (_free_q[side][f * 2 + 1] as Quaternion).slerp(Quaternion.from_euler(b), ease)
				m._q[base + f * 2] = _free_q[side][f * 2]
				m._q[base + f * 2 + 1] = _free_q[side][f * 2 + 1]


var _free_q := [[], []]


func fingers(dt: float) -> void:
	if m.fresh:
		if (_free_q[0] as Array).is_empty():
			for side in range(2):
				_free_q[side].resize(10)
				_free_q[side].fill(Quaternion.IDENTITY)
				for i in range(10):
					_free_q[side][i] = (m._q[BodyMesh.FINGER_BASE[side] + i] as Quaternion).normalized()
			_held_q = [_free_q[0].duplicate(), _free_q[1].duplicate()]
		for side in range(2):  # the grip eases from where the grip was, not from what play made of it
			for i in range(10):
				m._q[BodyMesh.FINGER_BASE[side] + i] = _held_q[side][i]
	_grip_fingers(dt)
	if m.fresh:
		for side in range(2):
			for i in range(10):
				_held_q[side][i] = m._q[BodyMesh.FINGER_BASE[side] + i]
		if dt < 0.5:
			_hand_life(dt)
		for side in range(2):  # the last joint goes with the one before it
			for f in range(1, 5):
				var q: Quaternion = m._q[BodyMesh.FINGER_BASE[side] + f * 2 + 1]
				var bent := absf(2.0 * atan2(q.z, q.w))
				m._q[BodyMesh.TIP_BASE + side * 4 + f - 1] = Quaternion(Vector3.BACK, (1.0 if side == 0 else -1.0) * (0.08 + 0.55 * minf(bent, 1.5)))


var _held_q := [[], []]


func _grip_fingers(dt: float) -> void:
	var k := 1.0 - exp(-dt * 16.0)
	for side in range(2):
		var sx := -1.0 if side == 0 else 1.0
		var base: int = BodyMesh.FINGER_BASE[side]
		var own: bool = using[side]
		var g: float = m._grip[side]
		for f in range(5):
			var a := Vector3.ZERO
			var b := Vector3.ZERO
			if f == 0:
				var t: Vector3 = thumb[side] if own else Vector3(0.15, 0.0, 0.45 * g)
				a = Vector3(t.x, 0.0, -sx * t.z)
				b = Vector3(0.0, 0.0, -sx * t.z * 0.6)
			else:
				var c: Vector2 = curl[side] if own else Vector2(0.75 * g, 0.85 * g) * (0.85 + 0.08 * f)
				if own and f == 1 and side == 1 and _ges_on[1] <= 0.0 and mode not in ["trail", "hip", "sling", "shoulder"] and m._tie_u < 0.0:
					c = Vector2(0.35, 0.30).lerp(Vector2(0.62, 1.05), finger).lerp(c, _bolt_hand)
				if own and point[side]:
					c = Vector2(0.10, 0.08) if f == 1 else Vector2(1.05, 1.30)
				a = Vector3((f - 2.5) * -0.03, 0.0, -sx * c.x)
				b = Vector3(0.0, 0.0, -sx * c.y)
			var i := base + f * 2
			m._q[i] = (m._q[i] as Quaternion).slerp(Quaternion.from_euler(a), k)
			m._q[i + 1] = (m._q[i + 1] as Quaternion).slerp(Quaternion.from_euler(b), k)
