extends Node3D
## Low-poly soldier built from boxes, with procedural animation.
## Joint hierarchy: root -> hips -> torso (head, arms, weapon) / legs.
## The model faces -Z. Positive X rotation swings a hanging limb forward.

const THIGH := 0.42
const SHIN := 0.42
const BOOT_H := 0.1
const STAND_HIP := THIGH + SHIN + BOOT_H
const UPPER_ARM := 0.29
const FOREARM := 0.27

var root: Node3D
var hips: Node3D
var torso: Node3D
var head: Node3D
var sh_l: Node3D
var sh_r: Node3D
var el_l: Node3D
var el_r: Node3D
var hip_l: Node3D
var hip_r: Node3D
var knee_l: Node3D
var knee_r: Node3D
var gun: Node3D
var hands_up_gun_hidden := false
var tunic_mat: StandardMaterial3D
var mats: Array[StandardMaterial3D] = []

var _phase := 0.0
var _cur := {}
var _tgt := {}
var _gun_cur := Transform3D()
var _t := 0.0


func build(faction: Dictionary, weapon_type: String, role: String) -> void:
	var c: Array = faction["color"]
	var hc: Array = faction["helmet"]
	var soviet := String(faction.get("grenade", "")) == "rgd33"
	if role == "crew":
		c = faction.get("crew_color", c)
	tunic_mat = _mat(Color(c[0], c[1], c[2]))
	var trouser_mat := _mat(Color(c[0], c[1], c[2]).darkened(0.18))
	var helmet_mat := _mat(Color(hc[0], hc[1], hc[2]))
	var skin_mat := _mat(Color(0.62, 0.47, 0.38))
	var boot_mat := _mat(Color(0.09, 0.08, 0.07))
	var leather_mat := _mat(Color(0.2, 0.15, 0.1))
	var metal_mat := _mat(Color(0.13, 0.13, 0.13))
	var wood_mat := _mat(Color(0.32, 0.2, 0.11))

	root = _node(self, Vector3.ZERO)
	hips = _node(root, Vector3(0.0, STAND_HIP, 0.0))
	_box(hips, Vector3(0.34, 0.18, 0.22), Vector3(0.0, 0.02, 0.0), trouser_mat)
	# Legs
	hip_l = _node(hips, Vector3(-0.1, -0.04, 0.0))
	hip_r = _node(hips, Vector3(0.1, -0.04, 0.0))
	for h in [hip_l, hip_r]:
		_box(h, Vector3(0.14, THIGH, 0.16), Vector3(0.0, -THIGH * 0.5, 0.0), trouser_mat)
		var k := _node(h, Vector3(0.0, -THIGH, 0.0))
		_box(k, Vector3(0.12, SHIN, 0.14), Vector3(0.0, -SHIN * 0.5, 0.0), boot_mat if not soviet else trouser_mat)
		_box(k, Vector3(0.13, BOOT_H, 0.26), Vector3(0.0, -SHIN - BOOT_H * 0.5, -0.05), boot_mat)
		if h == hip_l:
			knee_l = k
		else:
			knee_r = k
	# Torso
	torso = _node(hips, Vector3(0.0, 0.08, 0.0))
	_box(torso, Vector3(0.38, 0.52, 0.23), Vector3(0.0, 0.27, 0.0), tunic_mat)
	_box(torso, Vector3(0.4, 0.06, 0.25), Vector3(0.0, 0.03, 0.0), leather_mat)  # belt
	if soviet:
		# The rolled greatcoat over the shoulder (the Soviet "skatka").
		var roll := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.17
		tm.outer_radius = 0.25
		roll.mesh = tm
		roll.material_override = trouser_mat
		roll.position = Vector3(0.0, 0.3, 0.0)
		roll.rotation = Vector3(0.0, 0.0, 0.75)
		roll.scale = Vector3(1.0, 1.0, 0.75)
		torso.add_child(roll)
	else:
		_box(torso, Vector3(0.12, 0.16, 0.08), Vector3(-0.14, 0.06, 0.14), leather_mat)  # bread bag
		_box(torso, Vector3(0.08, 0.26, 0.08), Vector3(0.12, 0.1, 0.15), metal_mat)  # gas mask can
	if role == "medic":
		var band := _mat(Color(0.9, 0.9, 0.88))
		_box(torso, Vector3(0.2, 0.2, 0.02), Vector3(0.0, 0.32, 0.125), band)
		_box(torso, Vector3(0.12, 0.04, 0.025), Vector3(0.0, 0.32, 0.13), _mat(Color(0.7, 0.05, 0.05)))
		_box(torso, Vector3(0.04, 0.12, 0.025), Vector3(0.0, 0.32, 0.13), _mat(Color(0.7, 0.05, 0.05)))
	# Head and helmet
	head = _node(torso, Vector3(0.0, 0.6, 0.0))
	_box(head, Vector3(0.1, 0.08, 0.1), Vector3(0.0, -0.04, 0.0), skin_mat)
	var hm := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.11
	sm.height = 0.24
	sm.radial_segments = 8
	sm.rings = 4
	hm.mesh = sm
	hm.material_override = skin_mat
	hm.position = Vector3(0.0, 0.08, 0.0)
	head.add_child(hm)
	var helmet := MeshInstance3D.new()
	if role == "crew":
		# Tank crews: the padded Soviet tanker's helmet, or the German side cap.
		if soviet:
			var pad := SphereMesh.new()
			pad.radius = 0.14
			pad.height = 0.28
			pad.radial_segments = 8
			pad.rings = 4
			helmet.mesh = pad
			helmet.position = Vector3(0.0, 0.1, 0.0)
			helmet.scale = Vector3(1.0, 0.85, 1.05)
			helmet_mat = _mat(Color(0.14, 0.12, 0.1))
		else:
			var sc := BoxMesh.new()
			sc.size = Vector3(0.12, 0.08, 0.24)
			helmet.mesh = sc
			helmet.position = Vector3(0.0, 0.2, 0.0)
			helmet_mat = _mat(Color(0.06, 0.06, 0.06))
	elif soviet:
		var cap := SphereMesh.new()
		cap.radius = 0.15
		cap.height = 0.3
		cap.is_hemisphere = true
		cap.radial_segments = 10
		cap.rings = 4
		helmet.mesh = cap
		helmet.position = Vector3(0.0, 0.1, 0.0)
		helmet.scale = Vector3(1.0, 0.72, 1.05)
	else:
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.11
		cyl.bottom_radius = 0.17
		cyl.height = 0.13
		cyl.radial_segments = 10
		helmet.mesh = cyl
		helmet.position = Vector3(0.0, 0.16, 0.01)
	helmet.material_override = helmet_mat
	head.add_child(helmet)
	# Arms
	sh_l = _node(torso, Vector3(-0.24, 0.5, 0.0))
	sh_r = _node(torso, Vector3(0.24, 0.5, 0.0))
	for s in [sh_l, sh_r]:
		_box(s, Vector3(0.1, UPPER_ARM, 0.11), Vector3(0.0, -UPPER_ARM * 0.5, 0.0), tunic_mat)
		var e := _node(s, Vector3(0.0, -UPPER_ARM, 0.0))
		_box(e, Vector3(0.09, FOREARM, 0.1), Vector3(0.0, -FOREARM * 0.5, 0.0), tunic_mat)
		_box(e, Vector3(0.08, 0.08, 0.08), Vector3(0.0, -FOREARM - 0.04, 0.0), skin_mat)
		if s == sh_l:
			el_l = e
		else:
			el_r = e
	# Weapon (built along -Z, origin at the grip)
	gun = _node(torso, Vector3.ZERO)
	match weapon_type:
		"mg":
			_box(gun, Vector3(0.07, 0.1, 0.5), Vector3(0.0, 0.0, -0.05), metal_mat)
			_box(gun, Vector3(0.025, 0.025, 0.55), Vector3(0.0, 0.02, -0.55), metal_mat)
			_box(gun, Vector3(0.06, 0.1, 0.25), Vector3(0.0, -0.02, 0.3), wood_mat if not soviet else metal_mat)
			if soviet:
				var pan := MeshInstance3D.new()
				var pm := CylinderMesh.new()
				pm.top_radius = 0.13
				pm.bottom_radius = 0.13
				pm.height = 0.04
				pan.mesh = pm
				pan.material_override = metal_mat
				pan.position = Vector3(0.0, 0.08, -0.05)
				gun.add_child(pan)
		"smg":
			_box(gun, Vector3(0.06, 0.08, 0.45), Vector3(0.0, 0.0, -0.12), metal_mat)
			_box(gun, Vector3(0.04, 0.2, 0.04), Vector3(0.0, -0.12, -0.12), metal_mat)  # magazine
			_box(gun, Vector3(0.05, 0.08, 0.2), Vector3(0.0, -0.02, 0.18), metal_mat if not soviet else wood_mat)
		"pistol":
			_box(gun, Vector3(0.04, 0.1, 0.17), Vector3(0.0, 0.0, -0.06), metal_mat)
		_:
			_box(gun, Vector3(0.06, 0.08, 0.78), Vector3(0.0, -0.01, -0.12), wood_mat)
			_box(gun, Vector3(0.025, 0.025, 0.4), Vector3(0.0, 0.03, -0.62), metal_mat)
			if role == "sniper":
				_box(gun, Vector3(0.045, 0.045, 0.26), Vector3(0.0, 0.09, -0.08), metal_mat)
	_cur = _pose_for({"pose": "stand", "gun": "carry", "moving": false})
	_tgt = _cur.duplicate()
	_apply(_cur)


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.92
	mats.append(m)
	return m


func darken(amount: float) -> void:
	for m in mats:
		m.albedo_color = m.albedo_color.darkened(amount)


func _node(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.material_override = mat
	m.position = pos
	parent.add_child(m)
	return m


# ---------------------------------------------------------------- posing

## p: pose (stand/crouch/prone/kneel/down/surrender/drag/throw/crawl), gun (aim/carry/none),
## moving (bool), throw_t (0..1 wind-up progress)
func _pose_for(p: Dictionary) -> Dictionary:
	var pose: String = p.get("pose", "stand")
	var g: String = p.get("gun", "carry")
	var d := {
		"hip_h": STAND_HIP, "torso": 0.0, "head": 0.0,
		"hl": 0.0, "kl": 0.0, "hr": 0.0, "kr": 0.0, "hl_z": 0.06, "hr_z": -0.06,
		"sl": 0.25, "sl_z": 0.1, "el": 0.3, "sr": 0.2, "sr_z": -0.1, "er": 0.3,
		"root_x": 0.0, "root_y": 0.0, "root_z": 0.0, "gun": g,
	}
	match pose:
		"crouch":
			d["hip_h"] = 0.66
			d["torso"] = -0.45
			d["head"] = 0.35
			d["hl"] = 1.15
			d["kl"] = -1.75
			d["hr"] = 0.85
			d["kr"] = -1.65
		"kneel":
			d["hip_h"] = 0.56
			d["torso"] = -0.15
			d["hl"] = 1.45
			d["kl"] = -1.45
			d["hr"] = -0.2
			d["kr"] = -1.35
		"prone", "crawl":
			d["root_x"] = -PI / 2.0
			d["root_y"] = 0.14
			d["root_z"] = 0.95
			d["hip_h"] = STAND_HIP
			d["head"] = -0.9
			d["hl_z"] = 0.18
			d["hr_z"] = -0.18
		"down":
			d["root_x"] = PI / 2.0
			d["root_y"] = 0.12
			d["root_z"] = -0.95
			d["head"] = 0.4
			d["hl"] = 0.3
			d["kl"] = -0.6
			d["sl"] = 0.2
			d["sl_z"] = 0.5
			d["el"] = 0.2
			d["sr"] = 1.3
			d["sr_z"] = -0.2
			d["er"] = 1.2
			d["gun"] = "none"
		"surrender":
			d["sl"] = PI - 0.15
			d["sl_z"] = -0.25
			d["el"] = 0.35
			d["sr"] = PI - 0.15
			d["sr_z"] = 0.25
			d["er"] = 0.35
			d["gun"] = "none"
		"drag":
			d["hip_h"] = 0.7
			d["torso"] = -0.7
			d["head"] = 0.5
			d["hl"] = 1.0
			d["kl"] = -1.5
			d["hr"] = 0.7
			d["kr"] = -1.3
			d["sl"] = 1.2
			d["el"] = 0.2
			d["sr"] = 1.2
			d["er"] = 0.2
			d["gun"] = "slung"
	if pose == "prone" or pose == "crawl":
		# Arms reach forward along the ground.
		d["sl"] = 2.7
		d["sl_z"] = -0.25
		d["el"] = -0.6
		d["sr"] = 2.6
		d["sr_z"] = 0.2
		d["er"] = -0.9
		if g == "carry":
			d["gun"] = "prone"
		elif g == "aim":
			d["gun"] = "prone_aim"
	elif d["gun"] == "aim":
		d["sr"] = 1.25
		d["sr_z"] = -0.15
		d["er"] = 0.75
		d["sl"] = 1.45
		d["sl_z"] = 0.45
		d["el"] = 0.15
		d["torso"] = float(d["torso"]) * 0.6
		d["head"] = -float(d["torso"])
	elif d["gun"] == "carry":
		d["sr"] = 0.55
		d["sr_z"] = -0.1
		d["er"] = 1.05
		d["sl"] = 0.85
		d["sl_z"] = 0.35
		d["el"] = 0.85
	if pose == "throw":
		var t: float = p.get("throw_t", 0.0)
		d["gun"] = "slung"
		d["torso"] = 0.25 - 0.6 * t
		d["sr"] = lerpf(-0.9, 2.9, t * t)
		d["er"] = lerpf(1.4, 0.2, t)
		d["sl"] = 1.2
		d["sl_z"] = 0.2
		d["hl"] = 0.35
		d["hr"] = -0.25
	return d


func animate(delta: float, p: Dictionary) -> void:
	_t += delta
	_tgt = _pose_for(p)
	var moving: bool = p.get("moving", false)
	var speed: float = p.get("speed", 0.0)
	var pose: String = p.get("pose", "stand")
	if moving:
		_phase += delta * clampf(speed, 0.4, 5.0) * 3.2
		var s := sin(_phase)
		var s2 := sin(_phase + PI)
		match pose:
			"stand", "throw":
				var amp := clampf(speed / 3.6, 0.35, 1.0)
				_tgt["hl"] = s * 0.55 * amp
				_tgt["hr"] = s2 * 0.55 * amp
				_tgt["kl"] = -maxf(0.0, -cos(_phase)) * 0.9 * amp - 0.05
				_tgt["kr"] = -maxf(0.0, cos(_phase)) * 0.9 * amp - 0.05
				_tgt["torso"] = -0.12 * amp
				_tgt["hip_h"] = STAND_HIP - 0.03 + absf(cos(_phase)) * 0.03
				if _tgt["gun"] == "none":
					_tgt["sl"] = s2 * 0.4
					_tgt["sr"] = s * 0.4
			"crouch", "drag":
				var back := -1.0 if pose == "drag" else 1.0
				_tgt["hl"] = float(_tgt["hl"]) + s * 0.35 * back
				_tgt["hr"] = float(_tgt["hr"]) + s2 * 0.35 * back
				_tgt["kl"] = float(_tgt["kl"]) + maxf(0.0, s) * 0.3
				_tgt["kr"] = float(_tgt["kr"]) + maxf(0.0, s2) * 0.3
			"prone", "crawl", "down":
				_tgt["hl"] = s * 0.25
				_tgt["hr"] = s2 * 0.25
				_tgt["kl"] = -maxf(0.0, s) * 0.8
				_tgt["kr"] = -maxf(0.0, s2) * 0.8
				_tgt["sl"] = float(_tgt["sl"]) + s2 * 0.3
				_tgt["sr"] = float(_tgt["sr"]) + s * 0.3
	elif pose == "down":
		# A wounded man is never quite still.
		_tgt["sr"] = float(_tgt["sr"]) + sin(_t * 1.7) * 0.25
		_tgt["hl"] = float(_tgt["hl"]) + sin(_t * 0.9) * 0.15
	else:
		_tgt["torso"] = float(_tgt["torso"]) + sin(_t * 1.3) * 0.015  # breathing
	var k := 1.0 - exp(-delta * 14.0)
	for key in _tgt:
		if key == "gun":
			_cur[key] = _tgt[key]
		else:
			_cur[key] = lerpf(float(_cur.get(key, 0.0)), float(_tgt[key]), k)
	_apply(_cur)
	_gun_cur = _gun_cur.interpolate_with(_gun_transform(_cur["gun"]), k)
	gun.transform = _gun_cur
	gun.visible = _cur["gun"] != "none"


func _apply(d: Dictionary) -> void:
	root.rotation.x = d["root_x"]
	root.position = Vector3(0.0, d["root_y"], d["root_z"])
	hips.position.y = d["hip_h"]
	torso.rotation.x = d["torso"]
	head.rotation.x = d["head"]
	hip_l.rotation = Vector3(d["hl"], 0.0, d["hl_z"])
	hip_r.rotation = Vector3(d["hr"], 0.0, d["hr_z"])
	knee_l.rotation.x = d["kl"]
	knee_r.rotation.x = d["kr"]
	sh_l.rotation = Vector3(d["sl"], 0.0, d["sl_z"])
	sh_r.rotation = Vector3(d["sr"], 0.0, d["sr_z"])
	el_l.rotation.x = d["el"]
	el_r.rotation.x = d["er"]


func _gun_transform(mode: String) -> Transform3D:
	match mode:
		"aim":
			return Transform3D(Basis(), Vector3(0.13, 0.47, -0.42))
		"prone", "prone_aim":
			# In the prone frame the torso's +Y points forward along the ground.
			return Transform3D(Basis.from_euler(Vector3(PI / 2.0 + 0.05, 0.0, 0.0)), Vector3(0.1, 0.75, -0.15))
		"slung":
			return Transform3D(Basis.from_euler(Vector3(1.35, 0.0, 0.45)), Vector3(0.0, -0.2, 0.17))
		"none":
			return Transform3D(Basis(), Vector3(0.0, 0.3, 0.0))
	return Transform3D(Basis.from_euler(Vector3(0.6, 0.35, 0.3)), Vector3(0.05, 0.18, -0.3))
