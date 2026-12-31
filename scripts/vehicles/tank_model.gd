extends Node3D
## Low-poly tank built from boxes and cylinders in code (no asset files).
## The tank faces -Z. `turret` yaws, `gun` pitches; `hatch` opens when the
## commander rides head-out. Three silhouettes: Pz 38(t), T-26 and BT-7.

var turret: Node3D
var gun: Node3D
var hatch: Node3D
var muzzle_socket: Node3D
var muzzle_sockets: Array[Node3D] = []      # canonical per-barrel / per-rail muzzle tips
var backblast_sockets: Array[Node3D] = []   # rear exhaust sockets for rocket launchers (Katyusha / Panzerwerfer)
var side_guns: Array[Node3D] = []           # flame projectors on the body sides of the 251/16, left then right
var flame_sockets: Array[Node3D] = []       # dedicated flamethrower nozzle tips (251/16 twin & OT-34 hull ATO-41)
var coax_socket: Node3D
var sight_socket: Node3D
var hull_mg_socket: Node3D
const SoldierModel = preload("res://scripts/units/soldier_model.gd")
var commander_fig: Node3D
var commander: SoldierModel
var _cmd_stand: Node3D
var number_seed := 0
var _cmd_belt := 0.9
var _cmd_up := 0.0
var _cmd_wanted := false
var posts: VehicleCrew     # driver and gunner of an open vehicle
var crew_now: Array = []    # the tank's own list of men, set by it
var crew_active := true
var _cmd_time := 0.0
var _recoil_offset := 0.0
var _gun_rest_z := 0.0
var turret_parts: Array = []  # meshes that fly off with the turret when the ammo goes up
var wheels: Array = []
var loose: Array = []  # stowage that flies off when the tank blows up
var turret_off := false  # torn off or wrecked: it is no longer aimed
var _well: Node3D
var _well_at: Array = []
var _hatch_rest := Vector3(0.0, 0.8, 0.0)
var _shed := [false, false]  # tracks lying on the ground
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

const BodyMesh = preload("res://scripts/units/body_mesh.gd")
const WeaponMesh = preload("res://scripts/units/weapon_mesh.gd")
const HQ_DIR := "res://assets/models/vehicles/"

## Detailed models (Blender .glb, "Soldier detail: Detailed"): the hull pitches on its
## suspension, every road wheel follows the ground and the tracks are real links.
var hq := false
var height_fn: Callable  # world point -> ground height, set by the tank before build()
var body: Node3D  # hull, turret and stowage: pitches when braking and accelerating
var _gear: Dictionary = {}
var _wheels_hq := [[], []]  # per side: [{"mi", "z", "dy", "steer"}]
var _front_wheels_hq: Array = []  # halftrack steerable front wheels: [{"mi", "side", "x", "y", "z", "r"}]
var _ends_hq := [[], []]  # per side: [sprocket mi, idler mi]
var _rollers_hq := [[], []]  # per side: [mi, z, y, r] return rollers
var _links := [[null, null], [null, null]]  # per side: [LinkA, LinkB] MultiMeshInstance3D
var _wheeled := false
var _halftrack := false
var _steer_angle := 0.0
var _track_s := [0.0, 0.0]  # how far each track has run
var _wheel_a := [0.0, 0.0]
var _last_speed := 0.0
var _last_yaw := INF
var _pitch := 0.0
var _pitch_v := 0.0
var _paint_mats: Array = []
var _frame := 0
var _kind := ""
static var _paint_shader: Shader
static var _winter_whitewash := 0.0
static var _live_paint_mats: Array = []


static func set_winter_whitewash(amount: float) -> void:
	_winter_whitewash = clampf(amount, 0.0, 1.0)
	_live_paint_mats = _live_paint_mats.filter(func(w): return w.get_ref() != null)
	for w in _live_paint_mats:
		var sm: ShaderMaterial = w.get_ref()
		if sm != null:
			sm.set_shader_parameter("whitewash", _winter_whitewash)


func build(def: Dictionary, faction: Dictionary, number: int) -> void:
	scale = Vector3.ONE * WorldMetrics.VEHICLE_SCALE
	number_seed = number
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
	var ext := TankModelLoader.try_load_external(self, def, kind)
	if not ext.is_empty():
		body = ext["hull"]
		turret = ext["turret"]
		gun = ext["gun"]
		hatch = ext["hatch"]
		muzzle_socket = ext["muzzle"]
		wheels = ext["wheels"]
		if gun != null:
			_gun_rest_z = gun.position.z
			_attach_gun_sockets(def)
		return
	if def.has("gear") and ResourceLoader.exists(HQ_DIR + kind + ".glb"):
		_build_hq(def, faction, number, kind)
		if gun != null:
			_gun_rest_z = gun.position.z
			_attach_gun_sockets(def)
		return
	push_error("[TankModel] FALLBACK PROCEDURAL ACIONADO para '%s': nenhum .glb encontrado em res://assets/models/tanks/%s.glb nem res://assets/models/vehicles/%s.glb!" % [kind, kind, kind])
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
		"t34":
			_tracks(def, 5, 0.415, false)
			_hull_t34(def)
			_turret_t34(def)
		"pz3", "pz4", "kv1", "pz2", "t40", "t60":
			var g: Dictionary = def.get("gear", {})
			_tracks(def, g.get("wheels_z", [0, 0, 0, 0]).size(), float(g.get("wheel_r", 0.3)), not g.get("rollers", []).is_empty())
			_generic(def)
		_:
			_tracks(def, 4, 0.39, true)
			_hull_pz38t(def)
			_turret_pz38t(def)
	_markings(def, faction, number, kind)
	_commander(faction, def)
	set_hatch_open(false)
	if gun != null:
		_gun_rest_z = gun.position.z
		_attach_gun_sockets(def)


## Computes the exact 3D muzzle tip from the actual gun mesh vertices (frontmost -Z ring)
## so main gun shells, muzzle blasts, coaxial MG and gunner sight align to the millimetre
## across every tank variant, turret yaw, gun pitch, suspension pitch and VEHICLE_SCALE.
func _attach_gun_sockets(def: Dictionary) -> void:
	if gun == null:
		return
	var tip := Vector3(0.0, 0.0, -maxf(0.8, float(def.get("muzzle", 2.2)) * 0.65))
	var found := false
	var min_z := INF
	var tip_pts: Array[Vector3] = []
	var stack: Array = [gun]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var mi := n as MeshInstance3D
			var rel_xf := Transform3D.IDENTITY
			var cur: Node = mi
			while cur != null and cur != gun:
				if cur is Node3D:
					rel_xf = (cur as Node3D).transform * rel_xf
				cur = cur.get_parent()
			var faces := mi.mesh.get_faces()
			for v in faces:
				var p: Vector3 = rel_xf * v
				if p.z < min_z:
					min_z = p.z
					found = true
			for v in faces:
				var p: Vector3 = rel_xf * v
				if p.z <= min_z + 0.06:
					tip_pts.append(p)
		for ch in n.get_children():
			stack.append(ch)
	if found:
		var sx := 0.0
		var sy := 0.0
		var cnt := 0
		for p in tip_pts:
			if p.z <= min_z + 0.06:
				sx += p.x
				sy += p.y
				cnt += 1
		if cnt > 0:
			tip = Vector3(sx / float(cnt), sy / float(cnt), min_z)
		else:
			tip = Vector3(0.0, 0.0, min_z)
	# Measure mantlet front face (wider geometry than the barrel tube) so coax MG sits cleanly outside it
	var mantlet_z := -0.30
	if found:
		var m_front := INF
		var mstack: Array = [gun]
		while not mstack.is_empty():
			var mn: Node = mstack.pop_back()
			if mn is MeshInstance3D and (mn as MeshInstance3D).mesh != null:
				var mmi := mn as MeshInstance3D
				var mxf := Transform3D.IDENTITY
				var mcur: Node = mmi
				while mcur != null and mcur != gun:
					if mcur is Node3D:
						mxf = (mcur as Node3D).transform * mxf
					mcur = mcur.get_parent()
				for v in mmi.mesh.get_faces():
					var p: Vector3 = mxf * v
					if Vector2(p.x - tip.x, p.y - tip.y).length() > 0.12 and p.z < m_front:
						m_front = p.z
			for ch in mn.get_children():
				mstack.append(ch)
		if m_front < INF:
			mantlet_z = m_front
	if muzzle_socket == null or not is_instance_valid(muzzle_socket):
		muzzle_socket = Node3D.new()
		muzzle_socket.name = "MuzzleSocket"
		gun.add_child(muzzle_socket)
	muzzle_socket.position = tip

	# Canonical specialized sockets for multi-barrel SPAA, rocket rails, SP mortar & flamethrowers
	muzzle_sockets.clear()
	backblast_sockets.clear()
	flame_sockets.clear()
	var mdl_k := str(def.get("model", _kind))
	match mdl_k:
		"wirbelwind":
			for sy: float in [-0.14, 0.14]:
				for sx: float in [-0.23, 0.23]:
					muzzle_sockets.append(_add_socket(gun, "Muzzle_%d" % muzzle_sockets.size(), Vector3(sx, sy, -2.14)))
		"sdkfz7_1":
			for sy: float in [-0.14, 0.14]:
				for sx: float in [-0.24, 0.24]:
					muzzle_sockets.append(_add_socket(gun, "Muzzle_%d" % muzzle_sockets.size(), Vector3(sx, sy, -2.08)))
		"gaz_aaa_4m":
			for sx: float in [-0.33, -0.11, 0.11, 0.33]:
				muzzle_sockets.append(_add_socket(gun, "Muzzle_%d" % muzzle_sockets.size(), Vector3(sx, 0.02, -1.09)))
		"sdkfz251_16":
			for sg: Node3D in side_guns:
				var fs := _add_socket(sg, "FlameNozzle_%d" % flame_sockets.size(), Vector3(0.0, 0.0, -1.10))
				flame_sockets.append(fs)
				muzzle_sockets.append(fs)
		"sdkfz251_2":
			muzzle_socket.position = Vector3(0.0, 0.90, -0.68)
			muzzle_sockets.append(muzzle_socket)
		"bm13_katyusha", "bm13_zis6":
			# 8 rails, a rocket above and below each, modelled at 0.36 rad of elevation (light_su.py)
			var cp := cos(0.36)
			var sp := sin(0.36)
			for row_y: float in [1.10, 0.755]:
				for idx in range(8):
					var rx := -0.873 + float(idx) * 0.2495
					var fp := Vector3(rx, row_y * cp - (-3.54) * sp, row_y * sp + (-3.54) * cp)
					var bp := Vector3(rx, row_y * cp - 1.74 * sp, row_y * sp + 1.74 * cp)
					muzzle_sockets.append(_add_socket(gun, "RailFront_%d" % muzzle_sockets.size(), fp))
					backblast_sockets.append(_add_socket(gun, "RailRear_%d" % backblast_sockets.size(), bp))
		"panzerwerfer":
			# 2 rows × 5 tubes (10 × 15cm Nebelwerfer 42), as in light_de.py
			for row_y: float in [0.14, -0.14]:
				for col_i in range(-2, 3):
					var ox := float(col_i) * 0.215
					muzzle_sockets.append(_add_socket(gun, "TubeFront_%d" % muzzle_sockets.size(), Vector3(ox, row_y, -0.84)))
					backblast_sockets.append(_add_socket(gun, "TubeRear_%d" % backblast_sockets.size(), Vector3(ox, row_y, 0.74)))
		_:
			muzzle_sockets.append(muzzle_socket)
	if mdl_k == "ot34":
		var host_f: Node3D = body if body != null else self
		flame_sockets.append(_add_socket(host_f, "ATO41FlameNozzle", Vector3(0.52, 1.26, -2.98)))

	if str(def.get("coax", "")) != "":
		if coax_socket == null or not is_instance_valid(coax_socket):
			coax_socket = Node3D.new()
			coax_socket.name = "CoaxSocket"
			gun.add_child(coax_socket)
		var coax_z := clampf(mantlet_z - 0.14, minf(tip.z * 0.78, -0.42), -0.38)
		coax_socket.position = Vector3(tip.x + 0.18, tip.y, coax_z)
	if sight_socket == null or not is_instance_valid(sight_socket):
		sight_socket = Node3D.new()
		sight_socket.name = "SightSocket"
		gun.add_child(sight_socket)
	sight_socket.position = Vector3(tip.x - 0.28, tip.y + 0.06, clampf(mantlet_z - 0.04, -0.55, -0.20))
	_attach_hull_mg_socket(def)


func _add_socket(parent: Node3D, sname: String, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = sname
	n.position = pos
	parent.add_child(n)
	return n


## Attaches the hull MG ball-mount socket on the exact front glacis plate at the radio
## operator's side (left -X on Pz 38(t), right +X on T-34 / Pz III / Pz IV / KV-1).
## Parented to `body` so it follows VEHICLE_SCALE and hull suspension pitch automatically.
func _attach_hull_mg_socket(def: Dictionary) -> void:
	if str(def.get("hull_mg", "")) == "":
		return
	var host: Node3D = body if body != null else self
	var hh: float = float(def.get("hull_height", 1.5))
	var L: float = float(def.get("length", 4.6))
	var radio_x := -0.48
	for c in def.get("crew", []):
		if str(c.get("station", "")) == "radio":
			var p: Array = c["pos"]
			radio_x = float(p[0])
			break
	# Scan upper front hull / superstructure plate near x = radio_x (skipping turret, tracks, wheels and lower nose lip)
	var y_lo := hh * 0.78
	var y_hi := hh * 0.94
	var best_z := INF
	var best_y := hh - 0.24
	var stack: Array = [host]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n == turret:
			continue
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var mi := n as MeshInstance3D
			var low := mi.name.to_lower()
			if low.contains("track") or low.contains("wheel") or low.contains("link") or low.contains("sprocket") or low.contains("idler") or low.contains("roller"):
				continue
			var rel_xf := Transform3D.IDENTITY
			var cur: Node = mi
			while cur != null and cur != host:
				if cur is Node3D:
					rel_xf = (cur as Node3D).transform * rel_xf
				cur = cur.get_parent()
			for v in mi.mesh.get_faces():
				var p: Vector3 = rel_xf * v
				if absf(p.x - radio_x) <= 0.22 and p.y >= y_lo and p.y <= y_hi:
					if p.z < best_z:
						best_z = p.z
						best_y = p.y
		for ch in n.get_children():
			stack.append(ch)
	var mount_pos := Vector3(radio_x, hh - 0.28, -L * 0.42)
	if best_z < INF:
		mount_pos = Vector3(radio_x, clampf(best_y, y_lo, hh - 0.12), best_z - 0.08)
	if hull_mg_socket == null or not is_instance_valid(hull_mg_socket):
		hull_mg_socket = Node3D.new()
		hull_mg_socket.name = "HullMGSocket"
		host.add_child(hull_mg_socket)
	hull_mg_socket.position = mount_pos


## Exact world position of the 3D barrel muzzle opening (follows scale, hull pitch, turret yaw & gun pitch).
func muzzle_world_position() -> Vector3:
	if muzzle_socket != null and muzzle_socket.is_inside_tree():
		return muzzle_socket.global_position
	if gun != null and gun.is_inside_tree():
		return gun.to_global(Vector3(0.0, 0.0, -1.5))
	return global_position + Vector3(0.0, 1.2, 0.0)


## Exact world forward direction of the 3D gun barrel (-Z of gun node; accounts for baked Katyusha rail pitch).
func muzzle_world_direction() -> Vector3:
	if gun != null and gun.is_inside_tree():
		if _kind in ["bm13_katyusha", "bm13_zis6"]:
			return (gun.global_transform.basis * Vector3(0.0, sin(0.36), -cos(0.36))).normalized()
		if _kind == "sdkfz251_2":
			return (gun.global_transform.basis * Vector3(0.0, 0.78, -0.62)).normalized()
		return (-gun.global_transform.basis.z).normalized()
	if turret != null and turret.is_inside_tree():
		return (-turret.global_transform.basis.z).normalized()
	return (-global_transform.basis.z).normalized()


## All canonical barrel/rail world positions (1 for single guns, 4 for quad SPAA, 10/16 for rocket racks).
func muzzle_world_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for s in muzzle_sockets:
		if is_instance_valid(s) and s.is_inside_tree():
			out.append(s.global_position)
	if out.is_empty():
		out.append(muzzle_world_position())
	return out


func muzzle_socket_at(idx: int) -> Node3D:
	if not muzzle_sockets.is_empty():
		var s := muzzle_sockets[posmod(idx, muzzle_sockets.size())]
		if is_instance_valid(s):
			return s
	return muzzle_socket


func backblast_world_position(idx: int) -> Vector3:
	if not backblast_sockets.is_empty():
		var s := backblast_sockets[posmod(idx, backblast_sockets.size())]
		if is_instance_valid(s) and s.is_inside_tree():
			return s.global_position
	return muzzle_world_position() - muzzle_world_direction() * 1.4


func flame_world_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for s in flame_sockets:
		if is_instance_valid(s) and s.is_inside_tree() and _bears(s.get_parent() as Node3D):
			out.append(s.global_position)
	if out.is_empty():
		out.append(muzzle_world_position())
	return out


## A side projector only fires where its mount lets it point.
func _bears(n: Node3D) -> bool:
	if n == null or gun == null or not side_guns.has(n):
		return true
	return n.global_transform.basis.z.normalized().dot(gun.global_transform.basis.z.normalized()) > 0.95


## Each projector swings from a little across the bows to nearly astern on its own side.
func _aim_side_guns(yaw: float, pitch: float) -> void:
	var y := wrapf(yaw, -PI, PI)
	for i in side_guns.size():
		if is_instance_valid(side_guns[i]):
			side_guns[i].rotation = Vector3(pitch, clampf(y, -0.17, 2.9) if i == 0 else clampf(y, -2.9, 0.17), 0.0)


func flame_world_direction() -> Vector3:
	if _kind == "ot34":
		return hull_mg_world_direction()
	return muzzle_world_direction()


## Exact world position of the coaxial MG mount beside the mantlet.
func coax_world_position() -> Vector3:
	if coax_socket != null and coax_socket.is_inside_tree():
		return coax_socket.global_position
	return muzzle_world_position()


## Exact world forward direction of the coaxial MG (parallel to the main gun barrel).
func coax_world_direction() -> Vector3:
	return muzzle_world_direction()


## Exact world position of the bow/hull MG ball-mount on the front glacis plate.
func hull_mg_world_position() -> Vector3:
	if hull_mg_socket != null and hull_mg_socket.is_inside_tree():
		return hull_mg_socket.global_position
	return global_position + (-global_transform.basis.z).normalized() * 1.6 + Vector3(0.0, 1.0, 0.0)


## Exact world forward direction of the bow/hull MG (follows hull yaw & suspension pitch).
func hull_mg_world_direction() -> Vector3:
	if body != null and body.is_inside_tree():
		return (-body.global_transform.basis.z).normalized()
	return (-global_transform.basis.z).normalized()


## Exact world position of the gunner's sight on the turret face.
func sight_world_position() -> Vector3:
	if sight_socket != null and sight_socket.is_inside_tree():
		return sight_socket.global_position
	return muzzle_world_position()


## Scaled turret-ring gun height pivot in the parent Tank node's local space (stable yaw/pitch aim center).
func gun_pivot_local_in_tank() -> Vector3:
	if gun != null and turret != null:
		var p_model: Vector3 = turret.position + Vector3(0.0, gun.position.y, 0.0)
		if body != null:
			p_model = body.transform * p_model
		return p_model * scale
	return Vector3(0.0, 1.2, 0.0)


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


## T-34 (code fallback for Normal/Basic detail): sloped glacis and sponsons, welded turret.
func _hull_t34(def: Dictionary) -> void:
	var L: float = def["length"]
	var W: float = def["width"]
	var hb: float = def["hull_bottom"]
	var hh: float = def["hull_height"]
	_box(self, Vector3(1.86, 0.6, L * 0.9), Vector3(0.0, hb + 0.3, 0.1), _lower)
	_box(self, Vector3(2.2, hh - 0.98, 4.0), Vector3(0.0, (0.98 + hh) * 0.5, 0.3), _base)
	for side in [-1.0, 1.0]:
		_box(self, Vector3(0.06, 0.66, 4.9), Vector3(side * 1.28, 1.24, 0.1), _base, Vector3(0.0, 0.0, side * 0.7))
	_box(self, Vector3(2.4, 0.06, 1.45), Vector3(0.0, 1.14, -2.33), _base, Vector3(-1.05, 0.0, 0.0))
	_box(self, Vector3(1.86, 0.06, 0.62), Vector3(0.0, 0.6, -2.71), _lower, Vector3(0.92, 0.0, 0.0))
	_box(self, Vector3(2.2, 0.06, 0.76), Vector3(0.0, 1.24, 2.58), _base, Vector3(0.82, 0.0, 0.0))
	_box(self, Vector3(0.6, 0.06, 0.5), Vector3(-0.42, 1.2, -2.25), _dark, Vector3(-1.05, 0.0, 0.0))
	_sphere(self, 0.13, Vector3(0.46, 1.12, -2.38), _dark)
	_box(self, Vector3(1.2, 0.04, 1.2), Vector3(0.0, hh + 0.01, 1.42), _dark)


func _turret_t34(def: Dictionary) -> void:
	_tbox(Vector3(1.5, 0.8, 1.45), Vector3(0.0, 0.4, -0.08), _base)
	_tbox(Vector3(1.15, 0.6, 0.6), Vector3(0.0, 0.48, 0.8), _base)
	hatch = Node3D.new()
	hatch.position = Vector3(-0.48, 0.82, 0.2)
	turret.add_child(hatch)
	var lid := _box(hatch, Vector3(0.96, 0.05, 0.82), Vector3(0.48, 0.0, 0.0), _base)
	turret_parts.append(lid)
	var l11: bool = def.get("gun_model", "") == "l11"
	_gun(def, Vector3(0.0, 0.36, -0.62), 0.058, 2.2 if l11 else 3.05, Vector3(0.7, 0.5, 0.26))
	if l11:
		var buf := _cyl(gun, 0.1, 0.1, 0.6, Vector3(0.0, 0.15, -0.55), _base, Vector3(PI / 2, 0, 0))
		turret_parts.append(buf)


## Any other tank at Normal/Basic detail: boxes sized from its data.
func _generic(def: Dictionary) -> void:
	var L: float = def["length"]
	var W: float = def["width"]
	var hb: float = def["hull_bottom"]
	var hh: float = def["hull_height"]
	var top: float = def["track_top"]
	_box(self, Vector3(W - 0.66, top - hb + 0.1, L * 0.9), Vector3(0.0, (hb + top) * 0.5, 0.0), _lower)
	_box(self, Vector3(W - 0.1, hh - top, L * 0.78), Vector3(0.0, (top + hh) * 0.5, 0.15), _base)
	_box(self, Vector3(W - 0.66, 0.06, 0.8), Vector3(0.0, top + 0.05, -L * 0.42), _lower, Vector3(-0.9, 0.0, 0.0))
	var s: Array = def["turret"]["size"]
	_tbox(Vector3(s[0] * 0.9, s[1], s[2] * 0.75), Vector3(0.0, s[1] * 0.5, 0.05), _base)
	var cal: float = float(def["gun"]["caliber"])
	var tp: Array = def["turret"]["pos"]
	_gun(def, Vector3(0.0, s[1] * 0.45, -s[2] * 0.36), clampf(cal / 1000.0 * 0.75, 0.02, 0.07),
		maxf(0.8, float(def["muzzle"]) - s[2] * 0.36 - 0.2), Vector3(0.5, 0.36, 0.2))
	hatch = Node3D.new()
	hatch.position = Vector3(-0.3, s[1] + 0.02, 0.2)
	turret.add_child(hatch)
	turret_parts.append(_box(hatch, Vector3(0.5, 0.04, 0.5), Vector3(0.25, 0.0, 0.0), _base))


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
	if kind == "pz38t" and not hq:
		# Balkenkreuz on the hull sides: a white outline with a black cross inside.
		for side in [-1.0, 1.0]:
			var x: float = side * (W * 0.5 - 0.05)
			var p := Vector3(x, (top + hh) * 0.5, 0.75)
			_box(self, Vector3(0.02, 0.36, 0.1), p, white)
			_box(self, Vector3(0.02, 0.1, 0.36), p, white)
			_box(self, Vector3(0.03, 0.3, 0.05), p, black)
			_box(self, Vector3(0.03, 0.05, 0.3), p, black)
	# Turret number (white numerals were common on both sides in 1941; skip on unarmed/open-top vehicles without turret side plates).
	if bool(def.get("unarmed", false)) or turret == null or (hq and not _gear.has("num")):
		return
	if hq:
		var on: Dictionary = _marks_of(kind).get("num", {})
		var pick := "Turret"
		for t in on:
			if t == String(def.get("turret_model", "Turret")) or on.size() == 1:
				pick = t
		var german := String(faction.get("id", "")).begins_with("ger")
		var done := 0
		for grid in on.get(pick, []):
			if grid != null:
				done += 1
				_painted(turret, grid, str(number), Color(0.36, 0.045, 0.030) if german else Color(0.74, 0.72, 0.64), Color(0.70, 0.67, 0.58) if german else Color(0, 0, 0, 0))
		if done > 0:
			return
	for side in [-1.0, 1.0]:
		var l := Label3D.new()
		l.text = str(number)
		l.font_size = 64
		l.pixel_size = 0.0045
		l.modulate = Color(0.92, 0.86, 0.66)  # warm, because the shaded side only gets blue sky light
		l.shaded = true
		l.outline_size = 0
		l.double_sided = false
		var half: float = s[0] * 0.5 + 0.02 if kind == "pz38t" else 0.75
		l.position = Vector3(side * half, 0.36, 0.1)
		l.rotation = Vector3(0.0, side * PI / 2, 0.0)
		if hq:
			# Painted on the sloped (30 degree) turret side.
			var np: Array = _gear.get("num", [0.8, 0.34, 0.1, 0.52])
			l.position = Vector3(side * float(np[0]), float(np[1]), float(np[2]))
			l.basis = Basis(Vector3.BACK, side * float(np[3])) * Basis(Vector3.UP, side * PI / 2)
			l.pixel_size = float(np[4]) if np.size() > 4 else 0.0045
			l.position += l.basis.z * 0.02  # clear of the plate, so the far digits do not sink into it
		turret.add_child(l)
		number_labels.append(l)


## The commander is a man of his own, not part of the tank: the same body and captured movements as
## the infantry, standing in the turret. He climbs up when the hatch opens and drops down when it shuts.
func _commander(faction: Dictionary, def: Dictionary) -> void:
	commander_fig = Node3D.new()
	hatch.get_parent().add_child(commander_fig)
	var p: Vector3 = hatch.position
	commander_fig.position = Vector3(p.x + 0.27 if def.get("model", "") == "pz38t" else 0.35, p.y + 0.12, 0.25 if def.get("model", "") == "pz38t" else 0.0)
	# The model puts itself back at its own place every frame, so it is this stand that goes up and down.
	_cmd_stand = Node3D.new()
	_cmd_stand.scale = Vector3.ONE / WorldMetrics.VEHICLE_SCALE
	commander_fig.add_child(_cmd_stand)
	commander = SoldierModel.new()
	_cmd_stand.add_child(commander)
	commander.build(faction, "pistol", "crew", {"rank": "nco", "seed": number_seed})
	_cmd_belt = 1.12 * commander.scale.y / WorldMetrics.VEHICLE_SCALE  # just over his belt, from his boots
	commander_fig.visible = false


## Raises him to the belt out of the hatch or takes him down inside, and moves him.
func _tick_commander(delta: float) -> void:
	if commander == null:
		return
	_cmd_up = move_toward(_cmd_up, 1.0 if _cmd_wanted else 0.0, delta * (1.1 if _cmd_wanted else 2.4))
	commander_fig.visible = _cmd_up > 0.02
	if _cmd_up <= 0.02 or not is_visible_in_tree():
		return
	var e := _cmd_up * _cmd_up * (3.0 - 2.0 * _cmd_up)
	_cmd_stand.position.y = -_cmd_belt - 0.1 - (1.0 - e) * 0.85
	_cmd_time += delta
	# Glasses up for a while, then a look round with his own eyes.
	var scan := fposmod(_cmd_time + number_seed % 17, 17.0)
	_cmd_stand.rotation.y = sin(_cmd_time * 0.23 + number_seed) * 0.7 * e
	var p := {"pose": "stand", "gun": "slung", "moving": false, "morale": 80.0}
	if scan < 10.0 and _cmd_up > 0.9:
		p["act"] = "binoculars"
		p["act_t"] = -1.0
	commander.animate(delta, p)


# ---------------------------------------------------------------- detailed model

## The finish is baked per tank (tools/blender/tank_finish.py): colour, normals and shade/roughness/metal.
## Here only what changes in play: dust and mud, burnt paint, light bounced into the shaded side.
const PAINT_SHADER := """
shader_type spatial;
uniform sampler2D col : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D nrm : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D orm : hint_default_white, filter_linear_mipmap_anisotropic;
uniform vec3 tint = vec3(1.0);
uniform float dust = 0.3;
uniform float whitewash = 0.0;
uniform float scorch = 0.0;
uniform float heat = 0.0;  // embers glowing in the seams
uniform vec3 fill = vec3(0.0);  // light bounced into the shaded side, as on the soldiers
uniform float gain = 1.0;
instance uniform float base_y = 0.0;
instance uniform float gear = 0.0;  // 1 wheel, 2 track shoe: these turn, so "low" means nothing on them
varying float vy;
varying float up;
varying vec3 lp;
float h31(vec3 p) { p = fract(p * vec3(0.1031, 0.1130, 0.1377)); p += dot(p, p.yzx + 33.33); return fract((p.x + p.y) * p.z); }
float n3(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h31(i), h31(i + vec3(1,0,0)), f.x), mix(h31(i + vec3(0,1,0)), h31(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(h31(i + vec3(0,0,1)), h31(i + vec3(1,0,1)), f.x), mix(h31(i + vec3(0,1,1)), h31(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void vertex() {
	lp = VERTEX;
	vy = VERTEX.y + base_y;
	up = (MODEL_MATRIX * vec4(NORMAL, 0.0)).y;
}
void fragment() {
	vec3 o = texture(orm, UV).rgb;
	vec3 c = texture(col, UV).rgb * tint * gain;
	float big = n3(lp * 4.5 + 7.0);
	float grit = n3(lp * 38.0);
	float micro = n3(lp * 92.0);
	// Authentic war-torn 1941-42 Eastern Front field whitewash: crisp fractal hand-brushed/chipped paint flakes (ZERO blurry blocky texel squares up close!)
	float ww_k = 0.0;
	if (whitewash > 0.01) {
		vec3 wp_warp = lp + vec3(big - 0.5, grit - 0.5, big - 0.5) * 0.14;
		float brush_h = n3(vec3(wp_warp.x * 16.0, wp_warp.y * 54.0, wp_warp.z * 16.0));
		float chip_f = n3(wp_warp * 15.0) * 0.46 + grit * 0.34 + micro * 0.20;
		float ww_field = big * 0.30 + brush_h * 0.34 + chip_f * 0.36 + smoothstep(0.25, 0.90, up) * 0.18;
		float ww_patch = smoothstep(0.42, 0.62, ww_field);
		ww_k = clamp(whitewash * (1.0 - scorch * 0.92) * ww_patch * smoothstep(0.18, 0.72, o.r) * (1.0 - o.b * 0.65) * smoothstep(0.36, 0.90, vy), 0.0, 0.72);
		vec3 lime = vec3(0.57, 0.60, 0.63) * (0.84 + 0.14 * brush_h + 0.14 * micro);
		c = mix(c, lime, ww_k);
		// Subtle caked packed-snow & frozen-mud dusting on upper edges of roadwheels/tracks/fenders (vy < 0.75) so running gear reads with crisp winter texture!
		float wheel_frost = smoothstep(0.78, 0.12, vy) * smoothstep(0.36, 0.78, grit * 0.55 + micro * 0.45) * smoothstep(0.18, 0.72, o.r) * (1.0 - scorch * 0.90);
		c = mix(c, vec3(0.36, 0.39, 0.43), wheel_frost * whitewash * 0.38);
	}
	// Dust settles on flat tops and in corners; in winter it is gritty frozen slush rather than bright white chalk!
	float d = dust * (0.08 + 0.5 * smoothstep(0.55, 0.98, up) * (0.35 + 0.65 * grit) + 0.35 * (1.0 - o.r)) * (0.45 + big);
	vec3 dust_col = mix(vec3(0.27, 0.225, 0.155), vec3(0.24, 0.25, 0.27), whitewash);
	c = mix(c, dust_col, clamp(d, 0.0, 0.54));
	// Earth thrown up by the running gear: a dry film low down, lumps with an edge of their own, and
	// flecks flying higher. It is darkest where it is thick, and still damp.
	float wet = clamp(dust * 0.9 + whitewash * 0.3, 0.0, 1.0);
	float low = smoothstep(1.35, 0.30, vy + (big - 0.5) * 0.55);
	float hollow = 1.0 - smoothstep(0.30, 0.85, o.r);
	float thrown = gear > 1.5 ? 0.10 + hollow * 0.55 : (gear > 0.5 ? 0.20 + hollow * 0.45 : low * 0.72 + hollow * low * 0.35);
	float clod = thrown + (big - 0.5) * 0.42 + (n3(lp * 17.0 + 11.0) - 0.5) * 0.26 + (grit - 0.5) * 0.22 + (micro - 0.5) * 0.24;
	float edge_at = 0.74 - wet * 0.34;
	float crust = smoothstep(edge_at, edge_at + 0.16, clod);
	float fleck = gear > 0.5 ? 0.0 : smoothstep(0.74, 0.80, n3(lp * 26.0 + 3.0)) * smoothstep(1.75, 0.55, vy) * (0.35 + wet);
	float film = thrown * (0.15 + wet * 0.34);
	float mud = clamp(max(film, max(crust * 0.96, fleck * 0.8)), 0.0, 0.96) * step(0.001, dust) * (1.0 - o.b * (gear > 1.5 ? 0.85 : 0.3));
	float damp = crust * smoothstep(edge_at + 0.08, edge_at + 0.34, clod);
	vec3 mud_c = mix(vec3(0.155, 0.118, 0.076), vec3(0.082, 0.066, 0.052), whitewash) * (0.72 + 0.5 * micro);
	mud_c = mix(mud_c, mud_c * 0.42, damp * 0.85);
	c = mix(c, mud_c, mud);
	float lum = dot(c, vec3(0.33));
	vec3 burnt = mix(vec3(0.030, 0.029, 0.030), vec3(0.088, 0.054, 0.038), clamp(lum * 1.35 * smoothstep(0.38, 0.72, big * 0.6 + grit * 0.4), 0.0, 1.0));
	// The burn spreads in patches, first where the flames lick up, and blisters the paint at its edge.
	float char_ = smoothstep(0.0, 0.30, scorch * 1.45 - (1.0 - (big * 0.6 + grit * 0.4)) * 0.85 - (0.5 - 0.5 * up) * 0.2);
	c = mix(c, c * vec3(0.55, 0.42, 0.34), smoothstep(0.0, 0.25, char_) * (1.0 - char_));
	c = mix(c, burnt, char_);
	ALBEDO = max(c * mix(mix(0.72, 0.64, whitewash), 1.0, o.r), vec3(0.024, 0.026, 0.029));
	vec3 eff_fill = fill * mix(1.0, 0.34, whitewash);
	EMISSION = c * eff_fill * (1.0 - scorch * 0.7) * mix(0.25, 1.0, o.r) + vec3(1.0, 0.24, 0.04) * heat * char_ * smoothstep(0.45, 0.9, 1.0 - o.r) * grit * 0.35;
	NORMAL_MAP = texture(nrm, UV).rgb;
	NORMAL_MAP_DEPTH = 1.0;
	// The lumps stand proud of the plate: the normal leans with their height, close to only.
	float near = smoothstep(26.0, 7.0, length(VERTEX));
	// No branch round this: a derivative taken inside one is garbage along its border and draws dashed contour lines.
	float hgt = mud * crust * (0.35 + 0.35 * grit + 0.30 * micro) * 0.006;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	vec3 g = sign(det) * (dFdx(hgt) * r1 + dFdy(hgt) * r2);
	vec3 leaned = abs(det) * NORMAL - g;
	NORMAL = normalize(mix(NORMAL, leaned / max(length(leaned), 1e-12), near * 0.6 * smoothstep(0.02, 0.12, mud)));
	METALLIC = o.b * (1.0 - scorch) * (1.0 - clamp(d + mud, 0.0, 1.0));
	ROUGHNESS = clamp(mix(o.g + d * 0.25, mix(0.97, 0.42, damp), mud) + (micro - 0.5) * 0.10 + scorch * 0.15, 0.05, 1.0);
	SPECULAR = 0.45;
	AO = o.r;
	AO_LIGHT_AFFECT = 0.25;
}
"""


func _build_hq(def: Dictionary, faction: Dictionary, number: int, kind: String) -> void:
	hq = true
	_kind = kind
	_gear = def["gear"]
	_wheeled = bool(_gear.get("wheeled", false))
	_halftrack = bool(_gear.get("halftrack", false))
	var rng := RandomNumberGenerator.new()
	rng.seed = number * 7919 + kind.hash()
	var scn: Node = (load(HQ_DIR + kind + ".glb") as PackedScene).instantiate()
	var parts := {}
	_collect(scn, parts)
	var cache := {}
	var dust := rng.randf_range(0.26, 0.66)
	var tint := Color(1.0, 1.0, 1.0).lerp(Color(1.05, 1.02, 0.9), rng.randf())
	body = Node3D.new()
	add_child(body)
	var hname: String = def.get("hull_model", "Hull")
	var tname: String = def.get("turret_model", "Turret")
	var htname: String = def.get("hatch_model", "Hatch")
	var hull := _part(body, parts, hname, Vector3.ZERO, cache, dust, tint)
	turret = Node3D.new()
	if parts.has(tname):
		turret.position = parts[tname].position
		body.add_child(turret)
		turret_parts.append(_part(turret, parts, tname, Vector3.ZERO, cache, dust, tint, turret.position.y))
		if not _wheeled and not bool(def.get("casemate", false)):
			_measure_ring(hull, turret_parts[-1], kind + tname)
	else:
		var tp_arr: Array = def.get("turret", {}).get("pos", [0.0, float(def.get("hull_height", 1.5)), 0.0])
		turret.position = Vector3(float(tp_arr[0]), float(tp_arr[1]), float(tp_arr[2]))
		body.add_child(turret)
	var gname := "Gun_" + String(def.get("gun_model", "f34"))
	if not parts.has(gname):
		for k in parts.keys():
			if String(k).begins_with("Gun_"):
				gname = k
				break
	if parts.has(gname):
		gun = Node3D.new()
		gun.position = parts[gname].position - turret.position
		turret.add_child(gun)
		turret_parts.append(_part(gun, parts, gname, Vector3.ZERO, cache, dust, tint, parts[gname].position.y))
	else:
		gun = null
	side_guns.clear()
	if parts.has("FlameGun"):
		for sx: float in [-0.77, 0.77]:
			var sg := Node3D.new()
			sg.position = Vector3(sx, 1.93, 0.62)
			body.add_child(sg)
			_part(sg, parts, "FlameGun", Vector3.ZERO, cache, dust, tint, 1.93)
			side_guns.append(sg)
	if parts.has(htname):
		hatch = Node3D.new()
		# On a casemate the hatch is in the fixed roof, not on the gun that swings under it.
		var roof: Node3D = body if bool(def.get("casemate", false)) else turret
		hatch.position = parts[htname].position - (turret.position if roof == turret else Vector3.ZERO)
		roof.add_child(hatch)
		turret_parts.append(_part(hatch, parts, htname, Vector3.ZERO, cache, dust, tint, parts[htname].position.y))
	else:
		hatch = null
	leaves.clear()
	for lf in def.get("leaves", []):
		if not parts.has(String(lf[0])):
			continue
		var hinge := Node3D.new()
		hinge.position = parts[lf[0]].position
		body.add_child(hinge)
		var plate := _part(hinge, parts, lf[0], Vector3.ZERO, cache, dust, tint, hinge.position.y)
		plate.position = Vector3.ZERO
		leaves.append([hinge, Vector3.UP if String(lf[1]) == "y" else Vector3.RIGHT])
	# Stowage: each tank carries its own mix.
	for k in parts.keys():
		if String(k).begins_with("Opt_") and rng.randf() < 0.5:
			loose.append(_part(body, parts, k, Vector3.ZERO, cache, dust, tint))
		elif String(k).begins_with("TOpt_") and rng.randf() < 0.5 or String(k).begins_with("TVar_") and String(k).substr(5) in def.get("show", []):
			var tmi := _part(turret, parts, k, Vector3.ZERO, cache, dust, tint, turret.position.y)
			tmi.position = parts[k].position - turret.position
			turret_parts.append(tmi)
		elif String(k).begins_with("Skirt_"):
			var sk := _part(body, parts, k, parts[k].position, cache, dust, tint)
			var bx := sk.get_aabb()
			skirts[0 if String(k)[6] == "L" else 1].append({"mi": sk, "z0": sk.position.z + bx.position.z, "z1": sk.position.z + bx.end.z,
				"y0": sk.position.y + bx.position.y, "y1": sk.position.y + bx.end.y})
		elif String(k).begins_with("Var_") and String(k).substr(4) in def.get("show", []):
			_part(body, parts, k, Vector3.ZERO, cache, dust, tint)
	_stow(kind, faction, rng, cache, dust)
	for row: Array in skirts:  # where two plates overlap, each answers for its own half
		row.sort_custom(func(p, q): return p["z0"] + p["z1"] < q["z0"] + q["z1"])
		for i in range(1, row.size()):
			if float(row[i]["z0"]) < float(row[i - 1]["z1"]):
				var m := (float(row[i]["z0"]) + float(row[i - 1]["z1"])) * 0.5
				row[i]["z0"] = m
				row[i - 1]["z1"] = m
	# Running gear (wheeled, halftrack, or full tracked).
	var tx: float = _gear["track_x"]
	var wy: float = _gear["wheel_y"]
	for si in 2:
		var side := -1.0 if si == 0 else 1.0
		var tn := Node3D.new()
		add_child(tn)
		track_nodes[si] = tn
		var wzs: Array = _gear["wheels_z"]
		for wi in range(wzs.size()):
			var z: float = float(wzs[wi])
			var wpart := "FrontWheel" if (_wheeled and wi == 0 and parts.has("FrontWheel")) else "Wheel"
			if wi % 2 == 1 and parts.has("WheelB"):
				wpart = "WheelB"  # interleaved wheels: every other one sits further out
			var mi := _part(tn, parts, wpart, Vector3(side * tx, wy, z), cache, dust, tint, wy)
			_wheels_hq[si].append({"mi": mi, "z": z, "dy": 0.0, "steer": _wheeled and wi == 0})
		if not _wheeled:
			var spd: Array = _gear["sprocket"]
			var idl: Array = _gear["idler"]
			if parts.has("Roller"):
				for rd in _gear.get("rollers", []):
					var rmi := _part(tn, parts, "Roller", Vector3(side * tx, rd[1], rd[0]), cache, dust, tint, rd[1])
					_rollers_hq[si].append([rmi, float(rd[0]), float(rd[1]), float(rd[2])])
			_ends_hq[si] = [_part(tn, parts, "Sprocket", Vector3(side * tx, spd[1], spd[0]), cache, dust, tint, spd[1]),
				_part(tn, parts, "Idler", Vector3(side * tx, idl[1], idl[0]), cache, dust, tint, idl[1])]
			var n: int = int(_gear.get("links", 72))
			for li in 2:
				var src: MeshInstance3D = parts["LinkA" if li == 0 else "LinkB"]
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = src.mesh
				mm.instance_count = n / 2
				var mmi := MultiMeshInstance3D.new()
				mmi.multimesh = mm
				mmi.material_override = _hq_mat(kind, cache, dust, tint)
				mmi.position = Vector3(side * tx, 0.0, 0.0)
				mmi.set_instance_shader_parameter("gear", 2.0)
				tn.add_child(mmi)
				_links[si][li] = mmi
			if _halftrack and parts.has("FrontWheel"):
				var fx_v: float = float(_gear.get("front_x", tx))
				var fy_v: float = float(_gear.get("front_y", 0.42))
				var fz_v: float = float(_gear.get("front_z", -1.95))
				var fr_v: float = float(_gear.get("front_r", 0.42))
				var fmi := _part(tn, parts, "FrontWheel", Vector3(side * fx_v, fy_v, fz_v), cache, dust, tint, fy_v)
				_front_wheels_hq.append({"mi": fmi, "side": side, "si": si, "x": fx_v, "y": fy_v, "z": fz_v, "r": fr_v})
	scn.free()
	_update_gear(0.0, true)
	_markings(def, faction, number, kind)
	if hatch != null and not bool(def.get("unarmed", false)):
		_commander(faction, def)
		var cp: Array = _gear.get("cmd", [-0.22, 0.95, 0.25])
		commander_fig.position = Vector3(cp[0], cp[1], cp[2])
		if hatch.get_parent() == body:
			commander_fig.position += turret.position
	if def.has("men"):
		posts = VehicleCrew.new(self, body, faction, def, number_seed)
	_crosses(faction)
	set_hatch_open(false)


static var _kits := {}  # army -> {piece: Mesh}
static var _layouts := {}  # vehicle -> layouts, from data/stowage.json (tools/blender/stowage_fit.py)


## The crew's belongings: one of the layouts worked out for this vehicle, with a piece missing here and there.
func _stow(kind: String, faction: Dictionary, rng: RandomNumberGenerator, cache: Dictionary, dust: float) -> void:
	if _layouts.is_empty():
		var js = JSON.parse_string(FileAccess.get_file_as_string("res://data/stowage.json"))
		_layouts = js if js is Dictionary else {"": []}
	var plans: Array = _layouts.get(kind, [])
	if plans.is_empty():
		return
	var kit := "kit_de" if String(faction.get("id", "")).begins_with("de") or String(faction.get("id", "")).begins_with("ger") else "kit_su"
	if not _kits.has(kit):
		var scn: Node = (load(HQ_DIR + kit + ".glb") as PackedScene).instantiate()
		var got := {}
		_collect(scn, got)
		for k in got:
			got[k] = got[k].mesh
		_kits[kit] = got
		scn.free()
	var mat := _hq_mat(kit, cache, dust * 0.8, Color.WHITE)
	for e: Array in plans[rng.randi() % plans.size()]:
		if not _kits[kit].has(e[0]) or rng.randf() < 0.12 and not String(e[0]).begins_with("X_"):
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = _kits[kit][e[0]]
		mi.material_override = mat
		mi.position = Vector3(e[2], e[3], e[4])
		mi.quaternion = Quaternion(e[5], e[6], e[7], e[8]).normalized()
		mi.visibility_range_end = 120.0
		mi.visibility_range_end_margin = 10.0
		var on_turret: bool = int(e[1]) == 1
		(turret if on_turret else body).add_child(mi)
		mi.set_instance_shader_parameter("base_y", float(e[3]) + (turret.position.y if on_turret else 0.0))
		if on_turret:
			turret_parts.append(mi)
		else:
			loose.append(mi)


var _cross_nodes: Array = []


## Balkenkreuz on both hull sides (1941: white outline round a black cross), where the
## vehicle's gear data puts it.
func _crosses(_faction: Dictionary) -> void:
	if not _gear.has("cross"):
		return
	var painted: Array = _marks_of(_kind).get("cross", [])
	for grid in painted:
		if grid != null:
			_cross_nodes.append(_painted(body, grid, "+", Color(0.030, 0.030, 0.032), Color(0.66, 0.65, 0.60)))
	if not painted.is_empty():
		return
	var cp: Array = _gear["cross"]
	var white := _mat(Color(0.72, 0.71, 0.66))
	var black := _mat(Color(0.04, 0.04, 0.04))
	var s: float = float(cp[3]) if cp.size() > 3 else 0.34
	for side in [-1.0, 1.0]:
		var p := Vector3(side * float(cp[0]), float(cp[1]), float(cp[2]))
		var lean := Vector3(0.0, 0.0, side * float(_gear.get("cross_lean", 0.0)))  # painted flat on a sloped plate
		_cross_nodes.append(_box(body, Vector3(0.012, s, s * 0.28), p, white, lean))
		_cross_nodes.append(_box(body, Vector3(0.012, s * 0.28, s), p, white, lean))
		_cross_nodes.append(_box(body, Vector3(0.02, s * 0.84, s * 0.14), p, black, lean))
		_cross_nodes.append(_box(body, Vector3(0.02, s * 0.14, s * 0.84), p, black, lean))


static var _sites := {}  # vehicle -> clear pieces of plate, data/vehicle_marks.json (tools/blender/stowage_fit.py)
static var _mark_shader: Shader


func _marks_of(kind: String) -> Dictionary:
	if _sites.is_empty():
		var js = JSON.parse_string(FileAccess.get_file_as_string("res://data/vehicle_marks.json"))
		_sites = js if js is Dictionary else {"": {}}
	return _sites.get(kind, {})


## Number or cross as paint on the plate: a sheet that follows its curve, worn, dusty and burning like the rest.
## `grid` is 10 x 5 points, top left to bottom right.
func _painted(parent: Node3D, grid: Array, text: String, fill: Color, edge: Color) -> MeshInstance3D:
	var pts := PackedVector3Array()
	var mid := Vector3.ZERO
	for i in 50:
		pts.append(Vector3(grid[i * 3], grid[i * 3 + 1], grid[i * 3 + 2]))
		mid += pts[i] / 50.0
	var at := func(u: float, v: float) -> Vector3:
		var x := clampf(u, 0.0, 1.0) * 9.0
		var y := clampf(v, 0.0, 1.0) * 4.0
		var i := mini(int(x), 8)
		var j := mini(int(y), 3)
		return pts[j * 10 + i].lerp(pts[j * 10 + i + 1], x - i).lerp(pts[j * 10 + i + 10].lerp(pts[j * 10 + i + 11], x - i), y - j) - mid
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := text.length()
	var cell := (pts[9] - pts[0]).length()
	var high := (pts[40] - pts[0]).length()
	var wide := high * 0.571 / maxf(cell, 0.01)  # a digit's cell, as a share of the sheet
	if text != "+":
		wide = minf(wide, 1.0 / n)
	for k in n:
		var u0 := 0.0 if text == "+" else 0.5 + (k - n * 0.5) * wide
		var u1 := 1.0 if text == "+" else u0 + wide
		var a0 := 10.0 / 12.0 if text == "+" else float(int(text[k])) / 12.0
		var a1 := 1.0 if text == "+" else a0 + 1.0 / 12.0
		var va := 0.0625 if text == "+" else 0.0  # the cross's cell is wider than high
		for i in 4:
			for j in 4:
				var q := []
				for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
					var f := Vector2((i + c.x) / 4.0, (j + c.y) / 4.0)
					q.append([at.call(lerpf(u0, u1, f.x), f.y), Vector2(lerpf(a0, a1, f.x), lerpf(-va, 1.0 + va, f.y))])
				for c: int in [0, 1, 2, 0, 2, 3]:
					st.set_uv(q[c][1])
					st.add_vertex(q[c][0])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.position = mid
	if _mark_shader == null:
		_mark_shader = Shader.new()
		_mark_shader.code = MARK_SHADER
	var sm := ShaderMaterial.new()
	sm.shader = _mark_shader
	sm.set_shader_parameter("atlas", load("res://assets/textures/vehicle_marks.png"))
	sm.set_shader_parameter("inner", fill)
	sm.set_shader_parameter("edge", edge)
	sm.set_shader_parameter("seed", Vector3(number_seed % 13, number_seed % 7, number_seed % 5))
	BodyMesh.add_filled(sm)
	_paint_mats.append(sm)
	mi.material_override = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 140.0
	parent.add_child(mi)
	return mi


## Brushed on by hand: thin where the brush ran dry, chipped at the edges, dulled by dust.
const MARK_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform;
uniform sampler2D atlas : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 inner : source_color;
uniform vec4 edge : source_color;
uniform vec3 seed;
uniform float scorch = 0.0;
uniform float heat = 0.0;
uniform vec3 fill = vec3(0.0);
varying vec3 lp;
float h31(vec3 p) { p = fract(p * vec3(0.1031, 0.1130, 0.1377)); p += dot(p, p.yzx + 33.33); return fract((p.x + p.y) * p.z); }
float n3(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h31(i), h31(i + vec3(1,0,0)), f.x), mix(h31(i + vec3(0,1,0)), h31(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(h31(i + vec3(0,0,1)), h31(i + vec3(1,0,1)), f.x), mix(h31(i + vec3(0,1,1)), h31(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void vertex() {
	lp = VERTEX + seed;
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 0.9988;  // a hair nearer than the plate it is painted on
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec2 m = texture(atlas, UV).rg;
	float big = n3(lp * 9.0);
	float grain = n3(lp * vec3(70.0, 22.0, 70.0));
	float chip = n3(lp * 46.0) * 0.55 + n3(lp * 105.0) * 0.45;
	float body = smoothstep(0.38, 0.62, m.g + (chip - 0.5) * 0.25);
	float rim = smoothstep(0.38, 0.62, m.r + (chip - 0.5) * 0.25) * edge.a;
	vec3 c = mix(edge.rgb, inner.rgb, body);
	float a = max(body, rim);
	a *= 0.96 - 0.22 * smoothstep(0.55, 0.85, grain) - 0.90 * smoothstep(0.66, 0.76, chip * 0.7 + big * 0.3);
	c *= 0.82 + 0.26 * big;
	c = mix(c, vec3(0.20, 0.17, 0.12), 0.08 + 0.16 * big);
	c = mix(c, vec3(0.03), scorch);
	ALBEDO = c;
	ALPHA = clamp(a, 0.0, 1.0) * (1.0 - scorch * 0.85);
	EMISSION = c * fill;
	ROUGHNESS = 0.86;
	SPECULAR = 0.35;
	if (!FRONT_FACING) { discard; }
}
"""


func _collect(n: Node, out: Dictionary) -> void:
	if n is MeshInstance3D:
		out[String(n.name)] = n
	for ch in n.get_children():
		_collect(ch, out)


## A copy of one part of the glb, with this tank's own materials.
func _part(parent: Node3D, parts: Dictionary, pname: String, at: Vector3, cache: Dictionary, dust: float,
		tint: Color, base_y := 0.0) -> MeshInstance3D:
	var src: MeshInstance3D = parts[pname]
	var mi := MeshInstance3D.new()
	mi.mesh = src.mesh
	mi.position = at if at != Vector3.ZERO or pname.begins_with("Turret") or pname.begins_with("Gun_") or pname.begins_with("Hatch") else src.position
	for i in src.mesh.get_surface_count():
		mi.set_surface_override_material(i, _hq_mat(_kind, cache, dust, tint))
	parent.add_child(mi)
	if pname.begins_with("Hull"):
		mi.name = pname  # MenuTraffic.seat looks for it
	if base_y != 0.0 or pname.begins_with("Hull"):
		mi.set_instance_shader_parameter("base_y", base_y)
	if pname.contains("Wheel") or pname in ["Sprocket", "Idler", "Roller"]:
		mi.set_instance_shader_parameter("gear", 1.0)
	return mi


func _hq_mat(kind: String, cache: Dictionary, dust: float, tint: Color) -> Material:
	if cache.has(kind):
		return cache[kind]
	if _paint_shader == null:
		_paint_shader = Shader.new()
		_paint_shader.code = PAINT_SHADER
	var sm := ShaderMaterial.new()
	sm.shader = _paint_shader
	for p: String in ["col", "nrm", "orm"]:
		sm.set_shader_parameter(p, load("%s%s_%s.webp" % [HQ_DIR, kind, p]))
	sm.set_shader_parameter("dust", dust)
	sm.set_shader_parameter("whitewash", _winter_whitewash)
	BodyMesh.add_filled(sm)
	sm.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	_paint_mats.append(sm)
	_live_paint_mats.append(weakref(sm))
	cache[kind] = sm
	return sm


var skirts := [[], []]  # per side: {mi, z0, z1, y0, y1}
var _roll := 0.0
var _roll_v := 0.0
var _marks: Array = []
static var _mark_tex := {}


## A shove along `dir` (hull frame): the springs take it up and give it back.
func rock(dir: Vector3, amount: float) -> void:
	_pitch_v -= dir.z * amount * 12.0
	_roll_v += dir.x * amount * 12.0


func spin_tracks(d: float) -> void:
	for si in 2:
		if not _shed[si]:
			_track_s[si] += d
			_wheel_a[si] += d


## Which side plate covers this point of the hull, or -1.
func skirt_at(side: int, z: float, y: float) -> int:
	for i in skirts[side].size():
		var p: Dictionary = skirts[side][i]
		if p["mi"] != null and z > float(p["z0"]) and z < float(p["z1"]) and y > float(p["y0"]) - 0.05 and y < float(p["y1"]) + 0.05:
			return i
	return -1


## Knocked off its rail, the plate drops beside the tank and stays there.
func drop_skirt(side: int, i: int, blow: Vector3) -> void:
	var p: Dictionary = skirts[side][i]
	var mi: MeshInstance3D = p["mi"]
	p["mi"] = null
	for c in _cross_nodes:
		if is_instance_valid(c) and (c.position.x < 0.0) == (side == 0) and c.position.z > float(p["z0"]) - 0.1 and c.position.z < float(p["z1"]) + 0.1:
			c.visible = false
	if not is_inside_tree() or not is_visible_in_tree():
		mi.visible = false
		return
	var from := mi.global_transform
	mi.top_level = true
	mi.global_transform = from
	var s := -1.0 if side == 0 else 1.0
	var out := global_transform.basis.x.normalized() * s
	var to := from.origin + out * randf_range(0.7, 1.3) + global_transform.basis.z.normalized() * randf_range(-0.4, 0.4)
	to.y = (height_fn.call(to) if height_fn.is_valid() else global_position.y) + 0.05
	var flat := Basis(global_transform.basis.z.normalized(), s * (PI * 0.5 + randf_range(-0.08, 0.08))) * from.basis
	flat = Basis(Vector3.UP, randf_range(-0.35, 0.35)) * flat
	var tw := create_tween()
	tw.tween_property(mi, "global_position", to + Vector3(0, 0.02, 0), 0.55).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(mi, "global_basis", flat, 0.55).set_ease(Tween.EASE_IN)
	tw.tween_property(mi, "global_position", to, 0.08)


## The scar a hit leaves on the plate: a hole with a bright rim, a gouge, a dent or a black star.
func hit_mark(at: Vector3, normal: Vector3, dir: Vector3, cal: float, what: String, high: bool) -> void:
	if normal.length_squared() < 0.5:
		return
	if _marks.size() >= 14:
		var old: Decal = _marks.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	var d := Decal.new()
	d.texture_albedo = _mark_texture(what)
	var w: float = {"pen": 3.6, "ricochet": 3.4, "dent": 3.0, "burst": 9.0}.get(what, 3.0) * maxf(cal, 14.0) * 0.001
	d.size = Vector3(w, 0.35, w * (2.8 if what == "ricochet" else 1.0))
	d.distance_fade_enabled = true
	d.distance_fade_begin = 70.0
	d.distance_fade_length = 20.0
	d.upper_fade = 0.02
	d.lower_fade = 0.02
	(turret if high and turret != null and not turret_off else body).add_child(d)
	var up := normal.normalized()
	var along := dir - up * dir.dot(up)
	if along.length_squared() < 0.01:
		along = up.cross(Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT)
	along = along.normalized()
	d.global_transform = Transform3D(Basis(up.cross(along), up, along).orthonormalized(), at)
	if what != "ricochet":
		d.rotate_object_local(Vector3.UP, randf() * TAU)
	_marks.append(d)


static func _mark_texture(what: String) -> Texture2D:
	if _mark_tex.has(what):
		return _mark_tex[what]
	var n := FastNoiseLite.new()
	n.seed = what.hash()
	n.frequency = 0.11
	var img := Image.create(64, 64, true, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var p := Vector2(x - 31.5, y - 31.5) / 32.0
			var r := p.length() + n.get_noise_2d(x * 1.5, y * 1.5) * 0.16
			var c := Color(0, 0, 0, 0)
			match what:
				"pen":
					if r < 0.34:
						c = Color(0.008, 0.008, 0.008, 1.0)
					elif r < 0.50:
						c = Color(0.42, 0.40, 0.37, 1.0)
					else:
						c = Color(0.10, 0.075, 0.055, clampf(1.6 - r * 1.8, 0.0, 0.85))
				"dent":
					c = Color(0.30, 0.285, 0.26, clampf(2.4 - r * 4.0, 0.0, 1.0)) if r < 0.6 else Color(0.09, 0.07, 0.055, clampf(1.9 - r * 2.2, 0.0, 0.6))
				"ricochet":
					var q := absf(p.x) * 2.2 + maxf(0.0, absf(p.y) - 0.55) * 2.0 + n.get_noise_2d(x * 3.0, y * 0.6) * 0.35
					c = Color(0.46, 0.44, 0.41, clampf(1.6 - q * 2.2, 0.0, 1.0))
				_:
					c = Color(0.02, 0.018, 0.016, clampf(1.05 - r * 1.15, 0.0, 0.8))
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	_mark_tex[what] = ImageTexture.create_from_image(img)
	return _mark_tex[what]


## Called every frame by the tank: track travel, wheel spin, suspension, hull pitch, gun recoil decay.
func tick(delta: float, speed: float) -> void:
	_tick_commander(delta)
	if _recoil_offset > 0.0005 and delta > 0.0:
		_recoil_offset = move_toward(_recoil_offset, 0.0, delta * 0.95)
		if gun != null:
			gun.position.z = _gun_rest_z + _recoil_offset
	if not hq or delta <= 0.0:
		return
	var yaw := global_transform.basis.get_euler().y
	var w := 0.0
	if _last_yaw != INF:
		w = wrapf(yaw - _last_yaw, -PI, PI) / delta
	_last_yaw = yaw
	var tx: float = _gear["track_x"]
	_steer_angle = lerpf(_steer_angle, clampf(w * 0.42, -0.45, 0.45), minf(1.0, delta * 9.0))
	# Left turn (w > 0): the left track slows, the right one speeds up.
	var v := [speed - w * tx, speed + w * tx]
	for si in 2:
		if not track_broken_hq(si):
			_track_s[si] += v[si] * delta
			_wheel_a[si] += v[si] * delta
	var acc := (speed - _last_speed) / delta
	_last_speed = speed
	var want := clampf(acc * 0.012, -0.045, 0.035)
	_pitch_v += ((want - _pitch) * 45.0 - _pitch_v * 8.0) * delta
	_pitch += _pitch_v * delta
	# In a turn she leans outward on her springs.
	_roll_v += ((clampf(-w * speed * 0.014, -0.05, 0.05) - _roll) * 45.0 - _roll_v * 7.0) * delta
	_roll = clampf(_roll + _roll_v * delta, -0.09, 0.09)
	_pitch = clampf(_pitch, -0.10, 0.10)
	body.transform = Transform3D(Basis(), Vector3(0.0, 0.9, 0.0)) * Transform3D(Basis(Vector3.RIGHT, _pitch) * Basis(Vector3.BACK, _roll), Vector3.ZERO) \
		* Transform3D(Basis(), Vector3(0.0, -0.9, 0.0))
	if posts != null:
		posts.tick(delta, crew_now, crew_active and not turret_off, _steer_angle)
	if not is_visible_in_tree():
		return
	# Far away nobody sees the links: update less often, and not at all past 140 m.
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var d := 0.0 if cam == null else cam.global_position.distance_to(global_position)
	_frame += 1
	if d > 140.0 or (d > 60.0 and _frame % 3 != 0):
		return
	_update_gear(delta * (1.0 if d <= 60.0 else 3.0), false)


func track_broken_hq(si: int) -> bool:
	return _shed[si]


func _update_gear(delta: float, first: bool) -> void:
	var r: float = _gear["wheel_r"]
	var wy: float = _gear["wheel_y"]
	var lt: float = float(_gear.get("link_t", 0.0))
	var tx: float = _gear["track_x"]
	var inv := global_transform.affine_inverse() if is_inside_tree() else Transform3D()
	var k := 1.0 if first else clampf(delta * 14.0, 0.0, 1.0)
	if _wheeled:
		for si in 2:
			var side := -1.0 if si == 0 else 1.0
			var base := Basis(Vector3.UP, PI) if si == 0 else Basis()
			var spin: float = _wheel_a[si] / maxf(r, 0.1)
			for wd in _wheels_hq[si]:
				if is_inside_tree() and height_fn.is_valid():
					var gp: Vector3 = global_transform * Vector3(side * tx, 0.0, wd["z"])
					var g: float = height_fn.call(gp)
					var ly: float = (inv * Vector3(gp.x, g, gp.z)).y
					wd["dy"] = lerpf(wd["dy"], clampf(ly + r - wy, -0.1, 0.16), k)
				var steer_b := Basis(Vector3.UP, _steer_angle) if bool(wd.get("steer", false)) else Basis()
				var mi: MeshInstance3D = wd["mi"]
				mi.transform = Transform3D(steer_b * base * Basis(Vector3.RIGHT, spin if si == 0 else -spin), Vector3(side * tx, wy + wd["dy"], wd["z"]))
		return
	var spd: Array = _gear["sprocket"]
	var idl: Array = _gear["idler"]
	for si in 2:
		var side := -1.0 if si == 0 else 1.0
		var base := Basis(Vector3.UP, PI) if si == 0 else Basis()
		var spin: float = _wheel_a[si] / r
		var circles: Array = []  # [z, y, radius of the track's centre line]
		circles.append([float(idl[0]), float(idl[1]), float(idl[2]) + lt * 0.5])
		for wd in _wheels_hq[si]:
			if is_inside_tree() and height_fn.is_valid():
				var gp: Vector3 = global_transform * Vector3(side * tx, 0.0, wd["z"])
				var g: float = height_fn.call(gp)
				var ly: float = (inv * Vector3(gp.x, g, gp.z)).y
				var want: float = clampf(ly + lt + r - wy, -0.1, 0.16)
				wd["dy"] = lerpf(wd["dy"], want, k)
			var mi: MeshInstance3D = wd["mi"]
			mi.transform = Transform3D(base * Basis(Vector3.RIGHT, spin if si == 0 else -spin), Vector3(side * tx, wy + wd["dy"], wd["z"]))
			circles.append([wd["z"], wy + wd["dy"], r + lt * 0.5])
		for rd in _rollers_hq[si]:
			var rmi: MeshInstance3D = rd[0]
			rmi.transform = Transform3D(base * Basis(Vector3.RIGHT, (_wheel_a[si] / float(rd[3])) * (1.0 if si == 0 else -1.0)),
				Vector3(side * tx, rd[2], rd[1]))
			circles.append([rd[1], rd[2], float(rd[3]) + lt * 0.5])
		circles.append([float(spd[0]), float(spd[1]), float(spd[2]) - 0.02 + lt * 0.5])
		var ends: Array = _ends_hq[si]
		ends[0].transform = Transform3D(base * Basis(Vector3.RIGHT, (_wheel_a[si] / float(spd[2])) * (1.0 if si == 0 else -1.0)),
			Vector3(side * tx, spd[1], spd[0]))
		ends[1].transform = Transform3D(base * Basis(Vector3.RIGHT, (_wheel_a[si] / float(idl[2])) * (1.0 if si == 0 else -1.0)),
			Vector3(side * tx, idl[1], idl[0]))
		if not _shed[si]:
			_lay_links(si, circles)
	for fw in _front_wheels_hq:
		var fsi: int = int(fw["si"])
		var fside: float = float(fw["side"])
		var fbase := Basis(Vector3.UP, PI) if fsi == 0 else Basis()
		var fspin: float = _wheel_a[fsi] / maxf(float(fw["r"]), 0.1)
		(fw["mi"] as MeshInstance3D).transform = Transform3D(
			Basis(Vector3.UP, _steer_angle) * fbase * Basis(Vector3.RIGHT, fspin if fsi == 0 else -fspin),
			Vector3(fside * float(fw["x"]), float(fw["y"]), float(fw["z"]))
		)


## Lay the links around the convex outline of the wheels (the track is under tension).
func _lay_links(si: int, circles: Array) -> void:
	var pts: Array = []
	for c in circles:
		for a in 20:
			var ang := TAU * a / 20.0
			pts.append(Vector2(c[0] + cos(ang) * c[2], c[1] + sin(ang) * c[2]))
	var poly := Geometry2D.convex_hull(PackedVector2Array(pts))  # closed: last == first
	var nseg := poly.size() - 1
	if nseg < 3:
		return
	# Run the loop so that its bottom moves backwards (+Z) as the tank drives forward.
	var lowest := 0
	for i in nseg:
		if poly[i].y < poly[lowest].y:
			lowest = i
	if (poly[lowest + 1] - poly[lowest]).x < 0.0:
		poly.reverse()
	var lens := PackedFloat32Array()
	var total := 0.0
	for i in nseg:
		var l := poly[i].distance_to(poly[i + 1])
		lens.append(l)
		total += l
	var centre := Vector2.ZERO
	for i in nseg:
		centre += poly[i]
	centre /= nseg
	var n: int = int(_gear.get("links", 72))
	var pitch := total / n
	var off := fposmod(_track_s[si], pitch * 2.0)
	var mma: MultiMesh = _links[si][0].multimesh
	var mmb: MultiMesh = _links[si][1].multimesh
	var seg := 0
	var seg_start := 0.0
	for j in n:
		var s := fposmod(j * pitch + off, total)
		if s < seg_start:
			seg = 0
			seg_start = 0.0
		while seg < nseg - 1 and s > seg_start + lens[seg]:
			seg_start += lens[seg]
			seg += 1
		var a: Vector2 = poly[seg]
		var b: Vector2 = poly[seg + 1]
		var t := clampf((s - seg_start) / maxf(lens[seg], 1e-5), 0.0, 1.0)
		var p := a.lerp(b, t)
		var tan2 := (b - a).normalized()
		if p.y > centre.y and lens[seg] > 0.35:
			# The upper run hangs a little between its supports.
			var sag := minf(0.045 * lens[seg] * lens[seg], 0.055)
			p.y -= sag * 4.0 * t * (1.0 - t)
			tan2 = (b - a - Vector2(0.0, sag * 4.0 * (1.0 - 2.0 * t))).normalized()
		var nrm := Vector2(-tan2.y, tan2.x)
		if nrm.dot(centre - p) < 0.0:
			nrm = -nrm
		var zax := Vector3(0.0, tan2.y, tan2.x)
		var yax := Vector3(0.0, nrm.y, nrm.x)
		var xf := Transform3D(Basis(yax.cross(zax), yax, zax), Vector3(0.0, p.y, p.x))
		if j % 2 == 0:
			mma.set_instance_transform(j / 2, xf)
		else:
			mmb.set_instance_transform(j / 2, xf)


# ---------------------------------------------------------------- runtime

## Doors and tailboards that open (VehicleRide): [hinge, axis].
var leaves: Array = []

func set_leaf(i: int, degrees: float) -> void:
	if i < leaves.size():
		(leaves[i][0] as Node3D).basis = Basis(leaves[i][1], deg_to_rad(degrees))


func set_hatch_open(open: bool, commander_alive := true) -> void:
	if hatch != null:
		if hq:
			hatch.rotation = Vector3(float(_gear.get("hatch_open", -1.95)) if open else 0.0, 0.0, 0.0)
		else:
			hatch.rotation = Vector3(0.0, 0.0, 1.9 if open else 0.0)
	if commander_fig != null:
		_cmd_wanted = open and commander_alive


# Smooth 30 Hz physics -> 60/144 Hz render interpolation (hull + turret + gun)
var _interp_on := false
var _home_xf := Transform3D.IDENTITY
var _prev_xf := Transform3D.IDENTITY
var _cur_xf := Transform3D.IDENTITY
var _prev_yaw := 0.0
var _cur_yaw := 0.0
var _prev_pitch := 0.0
var _cur_pitch := 0.0


## Restores the exact physics transform BEFORE physics/aim/socket sampling so muzzle/coax/hull MG
## sockets NEVER read a 1-frame-lagged interpolated matrix!
func snap_sync() -> void:
	if _interp_on:
		transform = _home_xf
		if not turret_off and turret != null:
			turret.rotation = Vector3(0.0, _cur_yaw, 0.0)
			if gun != null:
				gun.rotation = Vector3(_cur_pitch, 0.0, 0.0)
			_aim_side_guns(_cur_yaw, _cur_pitch)


## Captures the end-of-physics-tick pose for smooth render-rate interpolation in _process().
func capture_sync(yaw: float, pitch: float) -> void:
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		_interp_on = false
		return
	var xf := global_transform
	if not _interp_on or xf.origin.distance_to(_cur_xf.origin) > 3.0:
		_home_xf = transform
		_prev_xf = xf
		_cur_xf = xf
		_prev_yaw = yaw
		_cur_yaw = yaw
		_prev_pitch = pitch
		_cur_pitch = pitch
		_interp_on = true
		return
	_prev_xf = _cur_xf
	_cur_xf = xf
	_prev_yaw = _cur_yaw
	_cur_yaw = yaw
	_prev_pitch = _cur_pitch
	_cur_pitch = pitch


func _process(_delta: float) -> void:
	if not _interp_on or not is_inside_tree():
		return
	var f := Engine.get_physics_interpolation_fraction()
	global_transform = _prev_xf.interpolate_with(_cur_xf, f)
	if not turret_off and turret != null:
		turret.rotation = Vector3(0.0, lerp_angle(_prev_yaw, _cur_yaw, f), 0.0)
		if gun != null:
			gun.rotation = Vector3(lerpf(_prev_pitch, _cur_pitch, f), 0.0, 0.0)
		_aim_side_guns(lerp_angle(_prev_yaw, _cur_yaw, f), lerpf(_prev_pitch, _cur_pitch, f))


func kick_recoil(amount: float = 0.24) -> void:
	_recoil_offset = maxf(_recoil_offset, amount)


func set_aim(yaw: float, pitch: float) -> void:
	if turret_off or turret == null:
		return
	turret.rotation = Vector3(0.0, yaw, 0.0)
	if gun != null:
		gun.rotation = Vector3(pitch, 0.0, 0.0)
		gun.position.z = _gun_rest_z + _recoil_offset
	_aim_side_guns(yaw, pitch)


## Where the hatch is, or was.
func hatch_place() -> Vector3:
	return turret.global_transform * _hatch_rest if turret != null else global_position + Vector3.UP * 1.4


## The explosion lifts the turret off its ring and drops it back crooked, or leaves it with the gun hanging.
func wreck_turret(askew: bool) -> void:
	turret_off = true
	var tw := create_tween()
	if askew:
		open_well()
		var side := Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)).normalized()
		var rest := turret.position + side * randf_range(0.22, 0.4) + Vector3(0.0, 0.10, 0.0)
		var tilt := Basis(side.cross(Vector3.UP).normalized(), -randf_range(0.12, 0.22)) * Basis(Vector3.UP, randf_range(-0.7, 0.7)) * turret.basis
		tw.tween_property(turret, "position", rest + Vector3(0.0, 0.55, 0.0), 0.20).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.parallel().tween_property(turret, "basis", tilt, 0.40)
		tw.tween_property(turret, "position", rest, 0.24).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	if gun != null:
		tw.parallel().tween_property(gun, "rotation:x", -0.13, 0.5)


## Height of the deck around the turret ring, or of the turret's underside: the outermost surface that a ring of
## points of radius r meets. Going through every triangle takes a while, so it is done once per model.
static func _face_height(mesh: Mesh, r: float, centre: Vector2, down: bool) -> float:
	var at: Array[Vector2] = []
	for k in 6:
		at.append(centre + Vector2.from_angle(k * TAU / 6.0 + 0.2) * r * 0.8)
	var lo := centre - Vector2(r, r)
	var hi := centre + Vector2(r, r)
	var f := mesh.get_faces()
	var got: Array[float] = []
	for k in 6:
		got.append(INF if down else -INF)
	for i in range(0, f.size() - 2, 3):
		var a := f[i]
		if a.x < lo.x - 2.0 or a.x > hi.x + 2.0:
			continue
		var b := f[i + 1]
		var c := f[i + 2]
		if maxf(a.x, maxf(b.x, c.x)) < lo.x or minf(a.x, minf(b.x, c.x)) > hi.x or maxf(a.z, maxf(b.z, c.z)) < lo.y or minf(a.z, minf(b.z, c.z)) > hi.y:
			continue
		var d := (b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)
		if absf(d) < 1e-7:
			continue
		for k in 6:
			var p := at[k]
			var u := ((p.x - a.x) * (c.z - a.z) - (c.x - a.x) * (p.y - a.z)) / d
			var v := ((b.x - a.x) * (p.y - a.z) - (p.x - a.x) * (b.z - a.z)) / d
			if u < 0.0 or v < 0.0 or u + v > 1.0:
				continue
			var y := a.y + u * (b.y - a.y) + v * (c.y - a.y)
			got[k] = minf(got[k], y) if down else maxf(got[k], y)
	got.sort()
	return got[3]


static var _ring_cache := {}  # model -> [deck height, underside, radius]


func _measure_ring(hull: MeshInstance3D, shell: MeshInstance3D, key: String) -> void:
	if not _ring_cache.has(key) and DisplayServer.get_name() != "headless":
		var box := shell.get_aabb()
		var r := clampf(minf(box.size.x, box.size.z) * 0.40, 0.45, 1.0)
		var o := turret.position - hull.position
		var deck := _face_height(hull.mesh, r, Vector2(o.x, o.z), false) + hull.position.y
		var under := _face_height(shell.mesh, r, Vector2(-shell.position.x, -shell.position.z), true) + shell.position.y
		_ring_cache[key] = [deck if is_finite(deck) else turret.position.y, under if is_finite(under) else 0.0, r]
	_well_at = _ring_cache.get(key, [turret.position.y, 0.0, 0.7])


## Under the turret there is no smooth deck but a hole with its ball race, and the turret is open below.
func open_well() -> void:
	if _well != null or turret == null or _well_at.is_empty():
		return
	_well = _ring(body, Vector3(turret.position.x, _well_at[0], turret.position.z), _well_at[2], false)
	_ring(turret, Vector3(0.0, _well_at[1], 0.0), _well_at[2] * 0.97, true)


func _ring(parent: Node3D, at: Vector3, r: float, below: bool) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	root.position = at
	if below:
		root.rotation.x = PI
	var disc := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.0, 2.0)
	disc.mesh = pm
	disc.scale = Vector3(r * 0.93, r * 0.93, r * 0.93)
	disc.position.y = 0.012
	var m := ShaderMaterial.new()
	m.shader = preload("res://assets/shaders/turret_well.gdshader")
	m.set_shader_parameter("depth", 0.55 if below else 1.1)
	m.set_shader_parameter("glow", 0.0 if below else 1.0)
	disc.material_override = m
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(disc)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.135, 0.10, 0.08)
	steel.metallic = 0.5
	steel.roughness = 0.62
	var race := MeshInstance3D.new()  # the race the turret turned on
	var tor := TorusMesh.new()
	tor.inner_radius = r * 0.90
	tor.outer_radius = r * 1.03
	tor.rings = 40
	tor.ring_segments = 8
	race.mesh = tor
	race.scale.y = 0.9
	race.material_override = steel
	root.add_child(race)
	var teeth := MultiMesh.new()
	teeth.transform_format = MultiMesh.TRANSFORM_3D
	var tooth := BoxMesh.new()
	tooth.size = Vector3(0.045, 0.035, 0.035)
	teeth.mesh = tooth
	teeth.instance_count = 56
	for k in 56:
		var a := k * TAU / 56.0
		teeth.set_instance_transform(k, Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a), 0.0, sin(a)) * r * 0.90 + Vector3(0.0, 0.02, 0.0)))
	var tm := MultiMeshInstance3D.new()
	tm.multimesh = teeth
	tm.material_override = steel
	root.add_child(tm)
	return root


func roll_wheels(dist: float) -> void:
	for w in wheels:
		w.rotate_object_local(Vector3.UP, dist / _wheel_r)


func break_track(side: int) -> void:
	if _wheeled:
		return
	var tn: Node3D = track_nodes[side]
	if tn == null:
		return
	if hq:
		_shed[side] = true
		_lay_down(side)
		return
	for ch in tn.get_children():
		if ch is MeshInstance3D and ch.material_override == _track:
			ch.visible = false


## The broken track runs off its wheels and lies flat behind them, a little askew.
func _lay_down(si: int) -> void:
	if _wheeled or not _gear.has("sprocket") or not _gear.has("idler") or _links[si][0] == null:
		return
	var n: int = int(_gear.get("links", 72))
	var r: float = _gear["wheel_r"]
	var front := 0.0
	var back := 0.0
	for wd in _wheels_hq[si]:
		front = minf(front, wd["z"])
		back = maxf(back, wd["z"])
	var spd: Array = _gear["sprocket"]
	var idl: Array = _gear["idler"]
	var pitch: float = (2.0 * absf(float(spd[0]) - float(idl[0])) + PI * (float(spd[2]) + float(idl[2]))) / n
	var out := (-1.0 if si == 0 else 1.0) * randf_range(0.25, 0.6)
	var node: Node3D = _links[si][0].get_parent()
	var frame := node.global_transform
	var inv := frame.affine_inverse()
	var z := front - r * 0.4
	var x := 0.0
	for j in n:
		var past := maxf(0.0, z - back)
		var slope := out * smoothstep(0.0, 2.2, past) * 0.55 + sin(past * 2.1) * 0.10 * minf(1.0, past)
		var dir := Vector3(slope, 0.0, 1.0).normalized()
		z += dir.z * pitch
		x += dir.x * pitch
		var g := frame * Vector3(x, 0.0, z)
		if height_fn.is_valid():
			g.y = height_fn.call(g)
		var p := inv * g + Vector3(0.0, float(_gear["link_t"]) * 0.6, 0.0)
		var mm: MultiMesh = _links[si][j % 2].multimesh
		if j / 2 < mm.instance_count:
			mm.set_instance_transform(j / 2, Transform3D(Basis(Vector3.UP.cross(dir), Vector3.UP, dir), p))
	for mmi in _links[si]:  # it stays there, even if the tank is still turning
		mmi.top_level = true
		mmi.global_transform = frame
		mmi.visible = true


func repair_track(side: int) -> void:
	var tn: Node3D = track_nodes[side]
	if tn == null:
		return
	_shed[side] = false
	for ch in tn.get_children():
		ch.visible = true
		if ch is MultiMeshInstance3D and ch.top_level:
			ch.top_level = false
			ch.transform = Transform3D()


## Burnt-out or knocked-out look.
func scorch(amount: float, heat := 0.0) -> void:
	for l in number_labels:  # the paint of the number burns too
		l.modulate = Color(0.92, 0.86, 0.66).lerp(Color(0.1, 0.085, 0.07), amount)
	for sm in _paint_mats:
		sm.set_shader_parameter("scorch", amount)
		sm.set_shader_parameter("heat", heat)
	for m in mats:
		var base: Color = m.get_meta("base")
		m.albedo_color = base.lerp(Color(0.13, 0.1, 0.08), amount)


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
