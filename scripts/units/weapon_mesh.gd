extends RefCounted
## Recognisable small arms built in code. Each weapon lies along -Z with the right hand's
## grip at the origin and the top facing +Y. Besides the mesh it says where the left hand
## holds it, where the bolt and magazine are, and how long it is.

const BodyMesh = preload("res://scripts/units/body_mesh.gd")

static var _cache := {}

const WOOD := Color(0.36, 0.22, 0.11)
const WOOD_DARK := Color(0.27, 0.16, 0.08)
const STEEL := Color(0.11, 0.11, 0.12)
const STEEL_WORN := Color(0.2, 0.2, 0.21)
const SLING := Color(0.18, 0.13, 0.08)


## Models made by our Blender scripts (tools/blender/), used at "High" soldier detail.
const HQ_DIR := "res://assets/models/weapons/"


## Soldier detail from the options: 0 low, 1 medium, 2 high. Read without depending on
## the autoload, so the gallery tools (which run without it) still work.
static func detail() -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--detail="):
			return int(a.get_slice("=", 1))  # tests and the galleries
	var ml = Engine.get_main_loop()
	if ml is SceneTree:
		var s = ml.root.get_node_or_null("Settings")
		if s != null:
			return int(s.video.get("soldier_detail", 2))
	return 1


## The file name of the Blender model for a weapon, or "" when there is none (yet).
static func hq_id(name: String, type: String) -> String:
	var n := name.to_lower()
	if n.begins_with("kar98") or (type == "rifle" and n == ""):
		return "kar98k_zf" if n.contains("zf") else "kar98k"
	return ""


## All the surfaces of an imported model, merged into one mesh (in the model's frame).
static func _load_hq(id: String) -> Mesh:
	var path := HQ_DIR + id + ".glb"
	if not ResourceLoader.exists(path):
		return null
	var ps: PackedScene = load(path)
	if ps == null:
		return null
	var root := ps.instantiate()
	var out := ArrayMesh.new()
	var stack: Array = [[root, Transform3D()]]
	while not stack.is_empty():
		var e: Array = stack.pop_back()
		var node: Node = e[0]
		var xf: Transform3D = e[1]
		if node is Node3D:
			xf = xf * (node as Node3D).transform
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			var m: Mesh = (node as MeshInstance3D).mesh
			for s in range(m.get_surface_count()):
				var arr := m.surface_get_arrays(s)
				var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
				for i in range(vs.size()):
					vs[i] = xf * vs[i]
				for i in range(ns.size()):
					ns[i] = (xf.basis * ns[i]).normalized()
				arr[Mesh.ARRAY_VERTEX] = vs
				arr[Mesh.ARRAY_NORMAL] = ns
				if arr[Mesh.ARRAY_TANGENT] != null:
					arr[Mesh.ARRAY_TANGENT] = null
				out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
				out.surface_set_material(out.get_surface_count() - 1, m.surface_get_material(s))
		for c in node.get_children():
			stack.append([c, xf])
	root.free()
	return out if out.get_surface_count() > 0 else null


static func get_weapon(name: String, type: String) -> Dictionary:
	var hq := detail() >= 2
	var key := name + "|" + type + ("|hq" if hq else "")
	if _cache.has(key):
		return _cache[key]
	if hq:
		var id := hq_id(name, type)
		var m: Mesh = _load_hq(id) if id != "" else null
		var base: Dictionary = get_weapon_code(name, type)
		if m == null:
			_cache[key] = base
			return base
		var d2 := base.duplicate()
		d2["mesh"] = m
		d2["hq"] = true
		_cache[key] = d2
		return d2
	return get_weapon_code(name, type)


## The weapon built in code (always available; the reserve for medium and low detail).
static func get_weapon_code(name: String, type: String) -> Dictionary:
	var key := name + "|" + type
	if _cache.has(key):
		return _cache[key]
	var mb := BodyMesh.MB.new()
	mb.skinned = false
	var d := {"type": type, "lh": Vector3(0.0, -0.02, -0.32), "bolt": Vector3(0.035, 0.03, -0.02),
		"mag": Vector3(0.0, -0.08, -0.15), "muzzle": 0.75, "butt": 0.35, "bolt_action": false, "bipod": false,
		"sight_h": 0.055}
	var n := name.to_lower()
	if n.begins_with("kar98"):
		_kar98(mb, n.contains("zf"))
		d["bolt_action"] = true
		d["muzzle"] = 0.74
	elif n.begins_with("mosin"):
		_mosin(mb, n.contains("pu"))
		d["bolt_action"] = true
		d["muzzle"] = 0.85
		d["lh"] = Vector3(0.0, -0.02, -0.36)
	elif n.begins_with("svt"):
		_svt(mb)
		d["muzzle"] = 0.78
		d["mag"] = Vector3(0.0, -0.07, -0.1)
	elif n.begins_with("mp 40") or n.begins_with("mp40"):
		_mp40(mb)
		d["lh"] = Vector3(0.0, -0.1, -0.17)  # the left hand on the magazine housing
		d["muzzle"] = 0.45
		d["butt"] = 0.3
		d["mag"] = Vector3(0.0, -0.13, -0.17)
	elif n.begins_with("ppsh"):
		_ppsh(mb)
		d["lh"] = Vector3(0.0, -0.08, -0.26)
		d["muzzle"] = 0.5
		d["mag"] = Vector3(0.0, -0.1, -0.12)
	elif n.begins_with("mg 34") or n.begins_with("mg34") or n.begins_with("mg 37"):
		_mg34(mb)
		d["lh"] = Vector3(0.0, 0.0, 0.22)  # left hand over the stock when prone
		d["muzzle"] = 0.85
		d["bipod"] = true
		d["mag"] = Vector3(-0.08, -0.02, -0.08)
	elif n.begins_with("dp") or n == "dt":
		_dp28(mb)
		d["lh"] = Vector3(0.0, -0.03, 0.12)
		d["muzzle"] = 0.85
		d["bipod"] = true
		d["mag"] = Vector3(0.0, 0.1, -0.1)
	elif n.begins_with("pzb"):
		_pzb39(mb)
		d["lh"] = Vector3(0.0, 0.02, 0.3)  # left hand over the folded stock, prone
		d["muzzle"] = 1.25
		d["butt"] = 0.42
		d["bipod"] = true
		d["mag"] = Vector3(0.0, 0.02, -0.08)
	elif n.begins_with("ptrd"):
		_ptrd(mb)
		d["lh"] = Vector3(0.0, 0.0, 0.36)
		d["muzzle"] = 1.55
		d["butt"] = 0.5
		d["bipod"] = true
		d["mag"] = Vector3(0.04, 0.03, -0.06)
	elif type == "mortar":
		_mortar(mb, n.begins_with("50"))
		d["muzzle"] = 0.5
		d["lh"] = Vector3(0.0, 0.0, -0.3)
	elif type == "pistol":
		if n.begins_with("tt"):
			_tt(mb)
		else:
			_luger(mb)
		d["lh"] = Vector3(-0.02, -0.04, 0.02)
		d["muzzle"] = 0.14
		d["butt"] = 0.02
		d["mag"] = Vector3(0.0, -0.08, 0.02)
	elif type == "mg":
		_mg34(mb)
		d["bipod"] = true
	elif type == "smg":
		_mp40(mb)
	else:
		_kar98(mb, false)
		d["bolt_action"] = true
	d["mesh"] = mb.commit()
	_cache[key] = d
	return d


static func _b(mb, pos: Vector3, size: Vector3, c: Color, rot := Basis()) -> void:
	mb.box(Transform3D(rot, pos), size, c, BodyMesh.METAL if c.r < 0.25 and c.g < 0.25 else BodyMesh.LEATHER, 0)


static func _tube(mb, z0: float, z1: float, r: float, y: float, c: Color, x := 0.0, seg := 6) -> void:
	var h := absf(z1 - z0)
	mb.cyl(Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(x, y, (z0 + z1) * 0.5)), r, r, h, seg, c, BodyMesh.METAL, 0)


static func _kar98(mb, scope: bool) -> void:
	# Stock: butt, wrist, the turned-down bolt, the forend with its band and the barrel.
	_b(mb, Vector3(0.0, -0.03, 0.26), Vector3(0.045, 0.12, 0.22), WOOD)
	_b(mb, Vector3(0.0, -0.075, 0.33), Vector3(0.042, 0.04, 0.09), WOOD_DARK)
	_b(mb, Vector3(0.0, -0.01, 0.1), Vector3(0.04, 0.05, 0.14), WOOD)
	_b(mb, Vector3(0.0, -0.06, 0.03), Vector3(0.03, 0.08, 0.04), WOOD, Basis(Vector3.RIGHT, -0.4))
	_b(mb, Vector3(0.0, 0.015, -0.08), Vector3(0.036, 0.045, 0.2), STEEL)
	_b(mb, Vector3(0.0, -0.01, -0.38), Vector3(0.042, 0.045, 0.48), WOOD)
	_b(mb, Vector3(0.0, -0.035, -0.045), Vector3(0.02, 0.025, 0.06), STEEL)  # magazine floorplate
	_b(mb, Vector3(0.0, -0.025, -0.48), Vector3(0.046, 0.05, 0.02), STEEL)
	_tube(mb, -0.6, -0.74, 0.009, 0.02, STEEL)
	_b(mb, Vector3(0.0, 0.035, -0.71), Vector3(0.01, 0.018, 0.012), STEEL)  # front sight
	_b(mb, Vector3(0.042, 0.005, -0.02), Vector3(0.05, 0.01, 0.01), STEEL, Basis(Vector3.BACK, -0.6))  # bolt handle
	mb.cyl(Transform3D(Basis(), Vector3(0.066, -0.012, -0.02)), 0.009, 0.009, 0.014, 5, STEEL, BodyMesh.METAL, 0)  # bolt knob
	_b(mb, Vector3(-0.024, -0.03, -0.1), Vector3(0.004, 0.012, 0.55), SLING)
	if scope:
		_tube(mb, 0.06, -0.2, 0.016, 0.075, STEEL, 0.0, 7)
		_tube(mb, -0.2, -0.24, 0.022, 0.075, STEEL, 0.0, 7)
		_b(mb, Vector3(0.0, 0.05, -0.08), Vector3(0.02, 0.03, 0.08), STEEL)


static func _mosin(mb, scope: bool) -> void:
	_b(mb, Vector3(0.0, -0.035, 0.26), Vector3(0.045, 0.115, 0.22), WOOD.lightened(0.05))
	_b(mb, Vector3(0.0, -0.005, 0.1), Vector3(0.04, 0.05, 0.14), WOOD.lightened(0.05))
	_b(mb, Vector3(0.0, 0.015, -0.08), Vector3(0.036, 0.048, 0.2), STEEL)
	_b(mb, Vector3(0.0, -0.045, -0.06), Vector3(0.03, 0.05, 0.07), STEEL)  # the box magazine
	_b(mb, Vector3(0.0, -0.01, -0.42), Vector3(0.042, 0.045, 0.56), WOOD.lightened(0.05))
	_b(mb, Vector3(0.0, -0.02, -0.3), Vector3(0.046, 0.05, 0.015), STEEL)
	_b(mb, Vector3(0.0, -0.02, -0.6), Vector3(0.046, 0.05, 0.015), STEEL)
	_tube(mb, -0.7, -0.85, 0.009, 0.02, STEEL)
	_b(mb, Vector3(0.0, 0.037, -0.82), Vector3(0.012, 0.022, 0.014), STEEL)  # hooded front sight
	_b(mb, Vector3(0.048, 0.02, -0.0), Vector3(0.06, 0.009, 0.009), STEEL)  # straight bolt handle
	mb.cyl(Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3(0.08, 0.02, 0.0)), 0.011, 0.011, 0.016, 5, STEEL, BodyMesh.METAL, 0)
	_b(mb, Vector3(-0.024, -0.03, -0.12), Vector3(0.004, 0.012, 0.6), SLING)
	if scope:
		# PU scope offset to the left of the receiver
		_tube(mb, 0.04, -0.16, 0.014, 0.07, STEEL, -0.02, 7)
		_b(mb, Vector3(-0.015, 0.045, -0.07), Vector3(0.025, 0.03, 0.06), STEEL)


static func _svt(mb) -> void:
	_b(mb, Vector3(0.0, -0.03, 0.24), Vector3(0.045, 0.115, 0.22), WOOD)
	_b(mb, Vector3(0.0, -0.005, 0.08), Vector3(0.04, 0.05, 0.12), WOOD)
	_b(mb, Vector3(0.0, 0.015, -0.1), Vector3(0.038, 0.05, 0.24), STEEL)
	_b(mb, Vector3(0.0, -0.06, -0.1), Vector3(0.03, 0.09, 0.07), STEEL)  # 10-round magazine
	_b(mb, Vector3(0.0, -0.005, -0.34), Vector3(0.042, 0.045, 0.24), WOOD)
	_b(mb, Vector3(0.0, 0.02, -0.42), Vector3(0.03, 0.03, 0.16), STEEL)  # ventilated metal handguard
	_tube(mb, -0.5, -0.74, 0.01, 0.015, STEEL)
	_tube(mb, -0.72, -0.78, 0.017, 0.015, STEEL)  # muzzle brake


static func _mp40(mb) -> void:
	_b(mb, Vector3(0.0, 0.0, -0.12), Vector3(0.042, 0.05, 0.28), STEEL)
	_b(mb, Vector3(0.0, -0.045, -0.02), Vector3(0.035, 0.06, 0.1), Color(0.16, 0.1, 0.07))  # bakelite grip frame
	_b(mb, Vector3(0.0, -0.06, 0.0), Vector3(0.03, 0.09, 0.03), Color(0.16, 0.1, 0.07), Basis(Vector3.RIGHT, -0.25))
	_b(mb, Vector3(0.0, -0.11, -0.17), Vector3(0.02, 0.19, 0.035), STEEL)  # 32-round magazine
	_b(mb, Vector3(0.0, -0.03, -0.17), Vector3(0.028, 0.05, 0.05), STEEL)
	_tube(mb, -0.26, -0.45, 0.011, 0.005, STEEL)
	_b(mb, Vector3(0.0, -0.015, -0.4), Vector3(0.02, 0.025, 0.03), STEEL)  # resting bar
	# Folding stock, extended: two struts and a butt plate
	for sx: float in [-1.0, 1.0]:
		_b(mb, Vector3(sx * 0.014, -0.02, 0.17), Vector3(0.006, 0.012, 0.25), STEEL)
	_b(mb, Vector3(0.0, -0.035, 0.3), Vector3(0.04, 0.08, 0.012), STEEL)
	_b(mb, Vector3(0.03, 0.02, -0.1), Vector3(0.02, 0.008, 0.008), STEEL)  # cocking handle


static func _ppsh(mb) -> void:
	_b(mb, Vector3(0.0, -0.035, 0.22), Vector3(0.045, 0.1, 0.25), WOOD)
	_b(mb, Vector3(0.0, -0.01, 0.0), Vector3(0.04, 0.06, 0.2), WOOD)
	_b(mb, Vector3(0.0, 0.02, -0.12), Vector3(0.04, 0.05, 0.2), STEEL)
	# Perforated barrel shroud with the slanted muzzle brake
	_tube(mb, -0.2, -0.47, 0.02, 0.02, STEEL_WORN, 0.0, 7)
	_b(mb, Vector3(0.0, 0.028, -0.48), Vector3(0.04, 0.03, 0.03), STEEL, Basis(Vector3.RIGHT, 0.5))
	# 71-round drum: a disc standing under the receiver, axis along the gun
	mb.cyl(Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0.0, -0.08, -0.12)), 0.072, 0.072, 0.06, 10, STEEL, BodyMesh.METAL, 0)
	mb.cyl(Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0.0, -0.08, -0.15)), 0.02, 0.02, 0.012, 6, STEEL_WORN, BodyMesh.METAL, 0)


static func _mg34(mb) -> void:
	_b(mb, Vector3(0.0, -0.035, 0.24), Vector3(0.045, 0.1, 0.2), Color(0.12, 0.09, 0.07))  # bakelite butt
	_b(mb, Vector3(0.0, -0.05, 0.05), Vector3(0.03, 0.09, 0.04), Color(0.12, 0.09, 0.07), Basis(Vector3.RIGHT, -0.3))
	_b(mb, Vector3(0.0, 0.01, -0.06), Vector3(0.05, 0.07, 0.32), STEEL)
	_b(mb, Vector3(0.0, 0.05, -0.08), Vector3(0.055, 0.02, 0.18), STEEL)  # feed cover
	_tube(mb, -0.22, -0.72, 0.024, 0.015, STEEL_WORN, 0.0, 8)  # perforated jacket
	_tube(mb, -0.72, -0.85, 0.014, 0.015, STEEL)
	_b(mb, Vector3(0.0, 0.05, -0.62), Vector3(0.012, 0.03, 0.01), STEEL)
	# Bipod at the muzzle end
	for sx: float in [-1.0, 1.0]:
		_b(mb, Vector3(sx * 0.05, -0.12, -0.64), Vector3(0.012, 0.25, 0.012), STEEL, Basis(Vector3.BACK, sx * 0.3))
	# 50-round belt drum on the left
	mb.cyl(Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3(-0.07, -0.01, -0.08)), 0.055, 0.055, 0.06, 9, STEEL, BodyMesh.METAL, 0)


static func _dp28(mb) -> void:
	_b(mb, Vector3(0.0, -0.035, 0.24), Vector3(0.045, 0.11, 0.22), WOOD)
	_b(mb, Vector3(0.0, -0.01, 0.06), Vector3(0.04, 0.06, 0.12), WOOD)
	_b(mb, Vector3(0.0, 0.01, -0.12), Vector3(0.05, 0.06, 0.26), STEEL)
	_tube(mb, -0.25, -0.7, 0.03, 0.015, STEEL_WORN, 0.0, 8)  # cooling shroud
	_tube(mb, -0.7, -0.86, 0.013, 0.015, STEEL)
	# The flat pan magazine on top
	mb.cyl(Transform3D(Basis(), Vector3(0.0, 0.075, -0.1)), 0.13, 0.13, 0.035, 14, STEEL, BodyMesh.METAL, 0)
	mb.cyl(Transform3D(Basis(), Vector3(0.0, 0.095, -0.1)), 0.035, 0.035, 0.012, 6, STEEL_WORN, BodyMesh.METAL, 0)
	for sx: float in [-1.0, 1.0]:
		_b(mb, Vector3(sx * 0.06, -0.13, -0.6), Vector3(0.012, 0.26, 0.012), STEEL, Basis(Vector3.BACK, sx * 0.3))


## Panzerbüchse 39: a long thin barrel with a muzzle cone, the falling-block breech with its
## two side cartridge boxes, a pistol grip, the folding stock with its pad, bipod at the front.
static func _pzb39(mb) -> void:
	_b(mb, Vector3(0.0, -0.05, 0.02), Vector3(0.03, 0.1, 0.035), Color(0.14, 0.1, 0.08), Basis(Vector3.RIGHT, -0.25))  # grip
	_b(mb, Vector3(0.0, 0.01, -0.06), Vector3(0.055, 0.075, 0.26), STEEL)  # receiver with the breech block
	_b(mb, Vector3(0.0, -0.03, 0.02), Vector3(0.012, 0.03, 0.06), STEEL)  # trigger guard
	for sx: float in [-1.0, 1.0]:
		_b(mb, Vector3(sx * 0.05, 0.0, -0.06), Vector3(0.04, 0.07, 0.1), STEEL_WORN)  # ready boxes, 10 rounds each
	# The stock unfolded: a tube to a padded butt
	_tube(mb, 0.08, 0.36, 0.014, 0.015, STEEL)
	_b(mb, Vector3(0.0, 0.0, 0.4), Vector3(0.05, 0.13, 0.05), Color(0.16, 0.12, 0.08))
	_tube(mb, -0.19, -1.18, 0.013, 0.025, STEEL, 0.0, 7)  # barrel
	_tube(mb, -1.16, -1.25, 0.021, 0.025, STEEL, 0.0, 7)  # muzzle cone
	_b(mb, Vector3(0.0, 0.06, -0.08), Vector3(0.012, 0.025, 0.04), STEEL)  # rear sight
	_b(mb, Vector3(0.0, 0.05, -1.1), Vector3(0.008, 0.02, 0.01), STEEL)  # front sight
	_b(mb, Vector3(-0.03, 0.03, -0.24), Vector3(0.012, 0.012, 0.12), STEEL)  # carrying handle
	for sx: float in [-1.0, 1.0]:
		_b(mb, Vector3(sx * 0.07, -0.13, -0.3), Vector3(0.014, 0.28, 0.014), STEEL, Basis(Vector3.BACK, sx * 0.35))


## PTRD-41: two metres of gun. A big box muzzle brake, the barrel with its bipod clamp half
## way, the round receiver, a wooden grip block and the padded tubular stock.
static func _ptrd(mb) -> void:
	_b(mb, Vector3(0.0, -0.05, 0.03), Vector3(0.035, 0.1, 0.05), WOOD, Basis(Vector3.RIGHT, -0.2))  # grip block
	_tube(mb, 0.05, -0.2, 0.03, 0.015, STEEL, 0.0, 8)  # receiver
	_b(mb, Vector3(0.06, 0.02, -0.04), Vector3(0.06, 0.014, 0.014), STEEL)  # bolt handle
	_tube(mb, 0.05, 0.42, 0.022, 0.0, STEEL_WORN, 0.0, 7)  # stock tube with the recoil spring
	_b(mb, Vector3(0.0, -0.02, 0.46), Vector3(0.06, 0.15, 0.06), Color(0.2, 0.16, 0.1))  # leather pad
	_b(mb, Vector3(0.0, -0.06, 0.3), Vector3(0.04, 0.04, 0.12), WOOD)  # cheek/grip piece under the stock
	_tube(mb, -0.2, -1.42, 0.017, 0.015, STEEL, 0.0, 7)  # barrel
	_b(mb, Vector3(0.0, 0.015, -1.5), Vector3(0.07, 0.05, 0.13), STEEL)  # muzzle brake
	_b(mb, Vector3(0.0, 0.0, -0.62), Vector3(0.05, 0.05, 0.05), STEEL)  # bipod clamp
	_b(mb, Vector3(0.0, 0.04, -0.5), Vector3(0.03, 0.03, 0.12), STEEL)  # carrying handle
	_b(mb, Vector3(-0.035, 0.05, -0.12), Vector3(0.01, 0.04, 0.03), STEEL)  # sight, offset left
	for sx: float in [-1.0, 1.0]:
		_b(mb, Vector3(sx * 0.08, -0.15, -0.62), Vector3(0.015, 0.32, 0.015), STEEL, Basis(Vector3.BACK, sx * 0.35))


## A light mortar standing on its baseplate (tube up the -Z axis of the "weapon" frame).
static func _mortar(mb, soviet: bool) -> void:
	var tube_c := Color(0.2, 0.22, 0.16) if not soviet else Color(0.17, 0.2, 0.13)
	_tube(mb, 0.0, -0.46, 0.03, 0.0, tube_c, 0.0, 9)
	_tube(mb, -0.44, -0.5, 0.036, 0.0, STEEL, 0.0, 9)
	_b(mb, Vector3(0.0, 0.0, 0.03), Vector3(0.3 if soviet else 0.34, 0.03, 0.22), tube_c.darkened(0.2))  # baseplate
	_b(mb, Vector3(0.0, -0.11, -0.2), Vector3(0.04, 0.22, 0.03), STEEL, Basis(Vector3.RIGHT, 0.5))  # elevating leg
	_b(mb, Vector3(0.04, 0.03, -0.12), Vector3(0.03, 0.04, 0.05), STEEL)  # sight


static func _luger(mb) -> void:
	_b(mb, Vector3(0.0, 0.02, -0.07), Vector3(0.026, 0.035, 0.15), STEEL)
	_tube(mb, -0.12, -0.18, 0.007, 0.03, STEEL)
	_b(mb, Vector3(0.0, 0.045, -0.0), Vector3(0.022, 0.018, 0.05), STEEL)  # toggle
	_b(mb, Vector3(0.0, -0.035, 0.005), Vector3(0.024, 0.08, 0.035), Color(0.25, 0.15, 0.08), Basis(Vector3.RIGHT, -0.35))


static func _tt(mb) -> void:
	_b(mb, Vector3(0.0, 0.025, -0.07), Vector3(0.026, 0.035, 0.17), STEEL)
	_b(mb, Vector3(0.0, -0.04, 0.0), Vector3(0.026, 0.09, 0.035), Color(0.14, 0.1, 0.08), Basis(Vector3.RIGHT, -0.2))
