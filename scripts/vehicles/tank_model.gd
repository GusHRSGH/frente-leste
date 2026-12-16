extends Node3D
## Low-poly tank built from boxes and cylinders in code (no asset files).
## The tank faces -Z. `turret` yaws, `gun` pitches; `hatch` opens when the
## commander rides head-out. Three silhouettes: Pz 38(t), T-26 and BT-7.

var turret: Node3D
var gun: Node3D
var hatch: Node3D
var commander_fig: Node3D
var turret_parts: Array = []  # meshes that fly off with the turret when the ammo goes up
var wheels: Array = []
var track_nodes := [null, null]  # left, right
var mats: Array = []
var number_labels: Array = []

var _c: Color
var _dark: StandardMaterial3D
var _base: StandardMaterial3D
var _lower: StandardMaterial3D
var _track: StandardMaterial3D
var _rubber: StandardMaterial3D
var _black: StandardMaterial3D
var _metal: StandardMaterial3D
var _wheel_r := 0.35


func build(def: Dictionary, faction: Dictionary, number: int) -> void:
	var c: Array = def["color"]
	_c = Color(c[0], c[1], c[2])
	_base = _mat(_c)
	_lower = _mat(_c.darkened(0.12))
	_dark = _mat(_c.darkened(0.35))
	_track = _mat(Color(0.12, 0.11, 0.1))
	_rubber = _mat(Color(0.16, 0.16, 0.15))
	_black = _mat(Color(0.03, 0.03, 0.03))
	_metal = _mat(_c.darkened(0.05))
	var kind: String = def.get("model", "pz38t")
	var L: float = def["length"]
	var W: float = def["width"]
	var td: Dictionary = def["turret"]
	var tp: Array = td["pos"]
	turret = Node3D.new()
	turret.position = Vector3(tp[0], tp[1], tp[2])
	add_child(turret)
	match kind:
		"t26":
			_tracks(def, 8, 0.19, true)
			_hull_t26(def)
			_turret_conical(def, 0.66, 0.8, 0.62, 0.55)
		"bt7":
			_tracks(def, 4, 0.41, false)
			_hull_bt7(def)
			_turret_conical(def, 0.64, 0.76, 0.6, 0.5)
		_:
			_tracks(def, 4, 0.39, true)
			_hull_pz38t(def)
			_turret_pz38t(def)
	_markings(def, faction, number, kind)
	_commander(faction, def)
	set_hatch_open(false)


# ---------------------------------------------------------------- parts

func _tracks(def: Dictionary, n: int, r: float, return_rollers: bool) -> void:
	var L: float = def["length"]
	var W: float = def["width"]
	var top: float = def["track_top"]
	var tw := 0.3
	_wheel_r = r
	for side in [-1.0, 1.0]:
		var x: float = side * (W * 0.5 - tw * 0.5)
		var tn := Node3D.new()
		tn.position = Vector3(x, 0.0, 0.0)
		add_child(tn)
		track_nodes[0 if side < 0.0 else 1] = tn
		var run := L * 0.80
		# Ground run, top run, and the sloped ends around sprocket and idler.
		_box(tn, Vector3(tw, 0.07, run), Vector3(0.0, 0.035, 0.0), _track)
		_box(tn, Vector3(tw, 0.07, run * 1.04), Vector3(0.0, top - 0.04, 0.0), _track)
		var end_h := top - 0.07
		for e in [-1.0, 1.0]:
			var ez: float = e * (run * 0.5 + end_h * 0.28)
			_box(tn, Vector3(tw, 0.07, end_h * 0.78), Vector3(0.0, top * 0.48, ez), _track, Vector3(e * 0.95, 0.0, 0.0))
			# drive sprocket (front) / idler (rear)
			_cyl(tn, 0.2, 0.2, tw + 0.04, Vector3(side * 0.02, top * 0.55, e * (run * 0.5 + 0.05)), _dark, Vector3(0, 0, PI / 2))
		# Road wheels.
		var span := run * 0.86
		for i in range(n):
			var z := -span * 0.5 + span * (i + 0.5) / n
			var w := _cyl(tn, r, r, tw + 0.06, Vector3(side * 0.03, r + 0.04, z), _rubber, Vector3(0, 0, PI / 2))
			wheels.append(w)
			_cyl(tn, r * 0.45, r * 0.45, tw + 0.1, Vector3(side * 0.05, r + 0.04, z), _dark, Vector3(0, 0, PI / 2))
		if n >= 8:
			# T-26 leaf-spring bogies, one per pair of wheels.
			for b in range(n / 2):
				var bz := -span * 0.5 + span * (b * 2 + 1.0) / n
				_box(tn, Vector3(0.12, 0.14, span / n * 1.6), Vector3(side * 0.12, r * 2.0 + 0.1, bz), _dark)
		if return_rollers:
			for i in range(3):
				var rz := -run * 0.3 + run * 0.3 * i
				_cyl(tn, 0.07, 0.07, tw * 0.6, Vector3(0.0, top - 0.13, rz), _rubber, Vector3(0, 0, PI / 2))
		# Fender.
		_box(tn, Vector3(tw + 0.06, 0.03, L * 0.96), Vector3(0.0, top + 0.02, 0.0), _lower)


func _hull_pz38t(def: Dictionary) -> void:
	var L: float = def["length"]
	var W: float = def["width"]
	var hb: float = def["hull_bottom"]
	var hh: float = def["hull_height"]
	var top: float = def["track_top"]
	var inner := W - 0.62
	_box(self, Vector3(inner, top - hb + 0.1, L * 0.9), Vector3(0.0, (hb + top) * 0.5, 0.05), _lower)
	# Riveted superstructure overhanging the fenders, vertical front plate.
	_box(self, Vector3(W - 0.12, hh - top, L * 0.78), Vector3(0.0, (top + hh) * 0.5, 0.22), _base)
	# Nose plate below the superstructure.
	_box(self, Vector3(inner, 0.62, 0.62), Vector3(0.0, top - 0.06, -L * 0.42), _lower, Vector3(-0.5, 0.0, 0.0))
	# Driver's visor (right) and hull MG ball mount (left).
	_box(self, Vector3(0.36, 0.1, 0.05), Vector3(0.48, hh - 0.2, -L * 0.17 - 0.0), _black)
	_box(self, Vector3(0.42, 0.22, 0.06), Vector3(0.48, hh - 0.2, -L * 0.165), _dark)
	_sphere(self, 0.13, Vector3(-0.48, hh - 0.28, -L * 0.17), _dark)
	_cyl(self, 0.025, 0.025, 0.55, Vector3(-0.48, hh - 0.28, -L * 0.17 - 0.32), _black, Vector3(PI / 2, 0, 0))
	# Engine deck grilles, muffler, tools, antenna.
	_box(self, Vector3(W * 0.6, 0.04, 0.7), Vector3(0.0, hh + 0.01, L * 0.33), _dark)
	_box(self, Vector3(W * 0.5, 0.04, 0.3), Vector3(0.0, hh + 0.01, L * 0.12), _dark)
	_cyl(self, 0.12, 0.12, W * 0.55, Vector3(0.0, top + 0.05, L * 0.5 + 0.06), _dark, Vector3(0, 0, PI / 2))
	_box(self, Vector3(0.12, 0.08, 1.1), Vector3(-W * 0.5 + 0.08, top + 0.08, 0.6), _metal)
	_cyl(self, 0.012, 0.012, 1.9, Vector3(W * 0.5 - 0.12, hh + 0.95, L * 0.28), _black)
	# Headlight.
	_cyl(self, 0.08, 0.08, 0.12, Vector3(-0.75, top + 0.12, -L * 0.42), _dark, Vector3(PI / 2, 0, 0))


func _turret_pz38t(def: Dictionary) -> void:
	var td: Dictionary = def["turret"]
	var s: Array = td["size"]
	var tw: float = s[0]
	var th: float = s[1]
	var tl: float = s[2]
	_tbox(Vector3(tw, th * 0.88, tl * 0.8), Vector3(0.0, th * 0.44, 0.05), _base)
	_tbox(Vector3(tw * 0.9, th * 0.75, 0.3), Vector3(0.0, th * 0.4, tl * 0.5 - 0.05), _base)  # rear
	_tbox(Vector3(tw * 0.92, th * 0.8, 0.12), Vector3(0.0, th * 0.42, -tl * 0.4), _lower)  # front plate
	# Commander's cupola with its hatch and vision blocks.
	var cx := -0.32
	var cz := 0.25
	_tcyl(0.27, 0.29, 0.24, Vector3(cx, th * 0.88 + 0.12, cz), _base)
	for k in range(5):
		var a := k * TAU / 5.0
		_tbox(Vector3(0.08, 0.05, 0.03), Vector3(cx + sin(a) * 0.28, th * 0.88 + 0.15, cz + cos(a) * 0.28), _black, Vector3(0, a, 0))
	hatch = Node3D.new()
	hatch.position = Vector3(cx - 0.27, th * 0.88 + 0.245, cz)
	turret.add_child(hatch)
	var lid := _cyl(hatch, 0.26, 0.26, 0.04, Vector3(0.27, 0.0, 0.0), _base)
	turret_parts.append(lid)
	_gun(def, Vector3(0.0, th * 0.42, -tl * 0.46), 0.045, 1.75, Vector3(0.42, 0.36, 0.26))


func _hull_t26(def: Dictionary) -> void:
	var L: float = def["length"]
	var W: float = def["width"]
	var hb: float = def["hull_bottom"]
	var hh: float = def["hull_height"]
	var top: float = def["track_top"]
	var inner := W - 0.62
	_box(self, Vector3(inner, top - hb + 0.1, L * 0.88), Vector3(0.0, (hb + top) * 0.5, 0.05), _lower)
	_box(self, Vector3(W - 0.2, hh - top, L * 0.62), Vector3(0.0, (top + hh) * 0.5, 0.18), _base)
	# Sloped glacis and nose.
	_box(self, Vector3(W - 0.2, 0.06, 0.95), Vector3(0.0, top + 0.2, -L * 0.36), _base, Vector3(0.48, 0.0, 0.0))
	_box(self, Vector3(inner, 0.5, 0.06), Vector3(0.0, top - 0.12, -L * 0.45), _lower, Vector3(-0.25, 0.0, 0.0))
	_box(self, Vector3(0.38, 0.08, 0.05), Vector3(0.55, top + 0.43, -L * 0.42), _black, Vector3(0.48, 0, 0))
	# Engine deck louvres, rear muffler.
	_box(self, Vector3(W * 0.55, 0.05, 0.9), Vector3(0.0, hh + 0.02, L * 0.3), _dark)
	_cyl(self, 0.13, 0.13, W * 0.5, Vector3(0.0, hh - 0.1, L * 0.5), _dark, Vector3(0, 0, PI / 2))
	_box(self, Vector3(0.25, 0.2, 0.6), Vector3(W * 0.5 - 0.15, top + 0.12, -0.6), _metal)


func _hull_bt7(def: Dictionary) -> void:
	var L: float = def["length"]
	var W: float = def["width"]
	var hb: float = def["hull_bottom"]
	var hh: float = def["hull_height"]
	var top: float = def["track_top"]
	var inner := W - 0.66
	_box(self, Vector3(inner, hh - hb, L * 0.72), Vector3(0.0, (hb + hh) * 0.5, 0.25), _base)
	# Narrow pointed nose between the tracks.
	_box(self, Vector3(inner, 0.5, 1.2), Vector3(0.0, top - 0.02, -L * 0.36), _lower, Vector3(-0.32, 0.0, 0.0))
	_box(self, Vector3(inner * 0.8, 0.06, 0.7), Vector3(0.0, hh - 0.18, -L * 0.25), _base, Vector3(0.3, 0.0, 0.0))
	_box(self, Vector3(0.32, 0.08, 0.05), Vector3(0.0, hh - 0.12, -L * 0.3), _black)
	# Wide upper hull over the tracks.
	for side in [-1.0, 1.0]:
		_box(self, Vector3(0.36, hh - top, L * 0.6), Vector3(side * (W * 0.5 - 0.2), (top + hh) * 0.5, 0.3), _base)
	_box(self, Vector3(W * 0.6, 0.05, 1.5), Vector3(0.0, hh + 0.02, L * 0.3), _dark)
	for side in [-1.0, 1.0]:
		_cyl(self, 0.1, 0.1, 0.5, Vector3(side * 0.35, hh - 0.2, L * 0.5 + 0.15), _dark, Vector3(PI / 2, 0, 0))


## Conical Soviet turret (T-26 obr. 1939 / BT-7 obr. 1937) with its rear bustle.
func _turret_conical(def: Dictionary, r_top: float, r_bot: float, h: float, bustle: float) -> void:
	var cone := _tcyl(r_top, r_bot, h, Vector3(0.0, h * 0.5, 0.0), _base)
	cone.scale = Vector3(1.0, 1.0, 1.12)
	_tbox(Vector3(r_bot * 1.1, h * 0.6, bustle), Vector3(0.0, h * 0.42, r_bot * 1.05), _base)
	hatch = Node3D.new()
	hatch.position = Vector3(0.35 - 0.2, h + 0.02, 0.0)
	turret.add_child(hatch)
	var lid := _box(hatch, Vector3(0.4, 0.04, 0.55), Vector3(0.2, 0.0, 0.0), _base)
	turret_parts.append(lid)
	# Periscope.
	_tbox(Vector3(0.08, 0.16, 0.1), Vector3(-0.3, h + 0.06, -0.25), _black)
	_gun(def, Vector3(0.0, h * 0.45, -r_bot * 1.05), 0.05, 2.05, Vector3(0.5, 0.38, 0.22))


func _gun(def: Dictionary, at: Vector3, r: float, length: float, mantlet: Vector3) -> void:
	gun = Node3D.new()
	gun.position = at
	turret.add_child(gun)
	var m := _box(gun, mantlet, Vector3(0.0, 0.0, -mantlet.z * 0.5), _lower)
	turret_parts.append(m)
	var b := _cyl(gun, r, r * 1.15, length, Vector3(0.0, 0.0, -length * 0.5 - mantlet.z), _metal, Vector3(PI / 2, 0, 0))
	turret_parts.append(b)
	var coax := _cyl(gun, 0.02, 0.02, 0.4, Vector3(0.17, 0.02, -mantlet.z - 0.2), _black, Vector3(PI / 2, 0, 0))
	turret_parts.append(coax)


func _markings(def: Dictionary, faction: Dictionary, number: int, kind: String) -> void:
	var td: Dictionary = def["turret"]
	var s: Array = td["size"]
	var white := _mat(Color(0.85, 0.85, 0.82))
	var black := _mat(Color(0.05, 0.05, 0.05))
	var W: float = def["width"]
	var hh: float = def["hull_height"]
	var top: float = def["track_top"]
	if kind == "pz38t":
		# Balkenkreuz on the hull sides: a white outline with a black cross inside.
		for side in [-1.0, 1.0]:
			var x: float = side * (W * 0.5 - 0.05)
			var p := Vector3(x, (top + hh) * 0.5, 0.75)
			_box(self, Vector3(0.02, 0.36, 0.1), p, white)
			_box(self, Vector3(0.02, 0.1, 0.36), p, white)
			_box(self, Vector3(0.03, 0.3, 0.05), p, black)
			_box(self, Vector3(0.03, 0.05, 0.3), p, black)
	# Turret number (white numerals were common on both sides in 1941).
	for side in [-1.0, 1.0]:
		var l := Label3D.new()
		l.text = str(number)
		l.font_size = 64
		l.pixel_size = 0.0045
		l.modulate = Color(0.9, 0.9, 0.85)
		l.outline_size = 0
		l.double_sided = false
		var half: float = s[0] * 0.5 + 0.02 if kind == "pz38t" else 0.75
		l.position = Vector3(side * half, 0.36, 0.1)
		l.rotation = Vector3(0.0, side * PI / 2, 0.0)
		turret.add_child(l)
		number_labels.append(l)


## The commander's head and shoulders, shown when he rides with the hatch open.
func _commander(faction: Dictionary, def: Dictionary) -> void:
	commander_fig = Node3D.new()
	var soviet := String(faction.get("grenade", "")) == "rgd33"
	var cc: Array = faction.get("crew_color", [0.1, 0.1, 0.1])
	var uni := _mat(Color(cc[0], cc[1], cc[2]))
	var skin := _mat(Color(0.62, 0.47, 0.38))
	var cap := _mat(Color(0.08, 0.08, 0.08) if not soviet else Color(0.12, 0.11, 0.1))
	_box(commander_fig, Vector3(0.38, 0.4, 0.26), Vector3(0.0, 0.0, 0.0), uni)
	_sphere(commander_fig, 0.11, Vector3(0.0, 0.32, 0.0), skin)
	if soviet:
		var h := _sphere(commander_fig, 0.135, Vector3(0.0, 0.36, 0.0), cap)
		h.scale = Vector3(1.0, 0.8, 1.05)
	else:
		_box(commander_fig, Vector3(0.12, 0.08, 0.26), Vector3(0.0, 0.43, 0.0), cap)
		_box(commander_fig, Vector3(0.1, 0.03, 0.08), Vector3(0.0, 0.57, -0.02), _mat(Color(0.03, 0.03, 0.03)))
	turret.add_child(commander_fig)
	var p: Vector3 = hatch.position
	commander_fig.position = Vector3(p.x + 0.27 if def.get("model", "") == "pz38t" else 0.35, p.y + 0.12, 0.25 if def.get("model", "") == "pz38t" else 0.0)


# ---------------------------------------------------------------- runtime

func set_hatch_open(open: bool, commander_alive := true) -> void:
	if hatch != null:
		hatch.rotation = Vector3(0.0, 0.0, 1.9 if open else 0.0)
	if commander_fig != null:
		commander_fig.visible = open and commander_alive


func set_aim(yaw: float, pitch: float) -> void:
	turret.rotation = Vector3(0.0, yaw, 0.0)
	if gun != null:
		gun.rotation = Vector3(pitch, 0.0, 0.0)


func roll_wheels(dist: float) -> void:
	for w in wheels:
		w.rotate_object_local(Vector3.UP, dist / _wheel_r)


func break_track(side: int) -> void:
	var tn: Node3D = track_nodes[side]
	if tn == null:
		return
	for ch in tn.get_children():
		if ch is MeshInstance3D and ch.material_override == _track:
			ch.visible = false


func repair_track(side: int) -> void:
	var tn: Node3D = track_nodes[side]
	if tn == null:
		return
	for ch in tn.get_children():
		ch.visible = true


## Burnt-out or knocked-out look.
func scorch(amount: float) -> void:
	for m in mats:
		var base: Color = m.get_meta("base")
		m.albedo_color = base.lerp(Color(0.13, 0.1, 0.08), amount)
	for l in number_labels:
		l.modulate = Color(0.9, 0.9, 0.85).lerp(Color(0.2, 0.2, 0.2), amount)


# ---------------------------------------------------------------- helpers

func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.85
	m.set_meta("base", c)
	mats.append(m)
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _cyl(parent: Node3D, r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = 12
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _sphere(parent: Node3D, r: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 10
	sm.rings = 5
	mi.mesh = sm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _tbox(size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var m := _box(turret, size, pos, mat, rot)
	turret_parts.append(m)
	return m


func _tcyl(r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m := _cyl(turret, r_top, r_bot, h, pos, mat)
	turret_parts.append(m)
	return m
