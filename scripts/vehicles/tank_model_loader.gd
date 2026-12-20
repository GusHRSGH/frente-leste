class_name TankModelLoader
extends RefCounted
## External realistic tank .glb/.gltf loader with automatic scale/ground normalization
## and hierarchical sub-node binding (Hull, Turret, GunBarrel/Mantlet, Tracks/Wheels,
## MuzzleSocket, CommanderHatch).
##
## Drop realistic armored vehicle GLBs into:
##   res://assets/models/tanks/pz38t.glb
##   res://assets/models/tanks/pz4.glb
##   res://assets/models/tanks/t26.glb
##   res://assets/models/tanks/bt7.glb
##   res://assets/models/tanks/t34.glb
##   res://assets/models/tanks/sherman.glb

const TANKS_DIR := "res://assets/models/tanks/"
static var _warned_missing: Dictionary = {}


static func find_tank_path(kind: String) -> String:
	for ext: String in [".glb", ".gltf"]:
		var p: String = TANKS_DIR + kind + ext
		if ResourceLoader.exists(p):
			return p
	return ""


## Attempts to load and normalize an external realistic tank GLB from assets/models/tanks/.
## Returns empty Dictionary when not found (logging a clear path hint once per tank type).
static func try_load_external(parent: Node3D, def: Dictionary, kind: String) -> Dictionary:
	var path := find_tank_path(kind)
	if path == "":
		if not _warned_missing.has(kind):
			_warned_missing[kind] = true
			print("[TankModelLoader] External tank GLB not found at %s%s.glb — using built-in vehicle model." % [TANKS_DIR, kind])
		return {}

	var ps := load(path) as PackedScene
	if ps == null:
		push_error("[TankModelLoader] Failed to load tank PackedScene: %s" % path)
		return {}

	var root := ps.instantiate() as Node3D
	if root == null:
		return {}
	parent.add_child(root)

	# Compute combined mesh bounds to normalize length & ground contact (y = 0)
	var aabb := _combined_aabb(root)
	var target_len: float = float(def.get("length", 4.6))
	var cur_len := maxf(aabb.size.z, aabb.size.x)
	if cur_len > 0.05:
		var sc := target_len / cur_len
		root.scale = Vector3.ONE * sc
		# If tank was authored along +X instead of -Z, rotate 90° around Y
		if aabb.size.x > aabb.size.z * 1.15:
			root.rotation.y = PI * 0.5
		root.position.y = -aabb.position.y * sc

	# Enforce matte military PBR across all imported tank surfaces
	_apply_matte_tank_materials(root)

	# Discover hierarchical sub-nodes by common naming conventions
	var hull := _find_by_keywords(root, ["hull", "chassis", "body"])
	var turret := _find_by_keywords(root, ["turret", "tower"])
	var gun := _find_by_keywords(root, ["gunbarrel", "barrel", "mantlet", "cannon", "gun"])
	var hatch := _find_by_keywords(root, ["commanderhatch", "hatch", "cupola"])
	var muzzle := _find_by_keywords(root, ["muzzlesocket", "muzzle", "firepoint"])
	var wheels := _find_all_by_keywords(root, ["wheel", "sprocket", "idler", "roller"])
	var tracks := _find_all_by_keywords(root, ["track", "tread"])

	if turret == null:
		turret = Node3D.new()
		turret.name = "Turret"
		root.add_child(turret)
	if gun == null:
		gun = Node3D.new()
		gun.name = "GunBarrel"
		turret.add_child(gun)

	return {
		"root": root,
		"hull": hull if hull != null else root,
		"turret": turret,
		"gun": gun,
		"hatch": hatch,
		"muzzle": muzzle,
		"wheels": wheels,
		"tracks": tracks,
		"path": path,
	}


static func _combined_aabb(root: Node3D) -> AABB:
	var has_box := false
	var box := AABB()
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var mi := n as MeshInstance3D
			var b := mi.get_aabb()
			if not has_box:
				box = b
				has_box = true
			else:
				box = box.merge(b)
		for c in n.get_children():
			stack.append(c)
	return box


static func _apply_matte_tank_materials(root: Node3D) -> void:
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var m := mi.mesh
			if m != null:
				for s in range(m.get_surface_count()):
					var mat := m.surface_get_material(s)
					if mat is BaseMaterial3D:
						var bm := mat as BaseMaterial3D
						bm.roughness = clampf(maxf(bm.roughness, 0.58), 0.58, 0.94)
						bm.metallic = minf(bm.metallic, 0.35)
						bm.emission_enabled = false
		for c in n.get_children():
			stack.append(c)


static func _find_by_keywords(root: Node, kws: Array) -> Node3D:
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Node3D and n != root:
			var low := n.name.to_lower()
			for kw in kws:
				if low.contains(str(kw)):
					return n as Node3D
		for c in n.get_children():
			stack.append(c)
	return null


static func _find_all_by_keywords(root: Node, kws: Array) -> Array:
	var out: Array = []
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Node3D and n != root:
			var low := n.name.to_lower()
			for kw in kws:
				if low.contains(str(kw)):
					out.append(n)
					break
		for c in n.get_children():
			stack.append(c)
	return out
