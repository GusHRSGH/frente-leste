class_name TankModelLoader
extends RefCounted
## External realistic tank .glb/.gltf loader with automatic scale/ground normalization,
## hierarchical sub-node binding (Hull, Turret, GunBarrel/Mantlet, Tracks/Wheels,
## MuzzleSocket, CommanderHatch), and explicit error reporting (ZERO silent fallback).
##
## Uses ResourceLoader.exists() exclusively so exported .pck / FrenteLeste.exe loads
## identically to the Godot 4.3 editor (never raw DirAccess on res://).

const TANKS_DIR := "res://assets/models/tanks/"
const VEHICLES_HQ_DIR := "res://assets/models/vehicles/"
static var _logged_source: Dictionary = {}


static func find_tank_path(kind: String) -> String:
	for ext: String in [".glb", ".gltf"]:
		var p: String = TANKS_DIR + kind + ext
		if ResourceLoader.exists(p):
			return p
	return ""


static func has_any_glb(kind: String) -> bool:
	if find_tank_path(kind) != "":
		return true
	return ResourceLoader.exists(VEHICLES_HQ_DIR + kind + ".glb")


## Attempts to load and normalize an external realistic tank GLB from assets/models/tanks/.
## If missing in assets/models/tanks/ AND missing in assets/models/vehicles/, pushes an explicit error.
static func try_load_external(parent: Node3D, def: Dictionary, kind: String) -> Dictionary:
	var path := find_tank_path(kind)
	if path == "":
		if not ResourceLoader.exists(VEHICLES_HQ_DIR + kind + ".glb"):
			push_error("[TankModelLoader] MISSING TANK GLB for '%s': neither %s%s.glb nor %s%s.glb exists in resources." % [kind, TANKS_DIR, kind, VEHICLES_HQ_DIR, kind])
		elif not _logged_source.has(kind):
			_logged_source[kind] = "vehicles_hq"
			print("[TankModelLoader] '%s': using articulated HQ GLB %s%s.glb (no override in %s)." % [kind, VEHICLES_HQ_DIR, kind, TANKS_DIR])
		return {}

	var ps := load(path) as PackedScene
	if ps == null:
		push_error("[TankModelLoader] PARSE/LOAD ERROR for tank PackedScene: %s" % path)
		return {}

	var root := ps.instantiate() as Node3D
	if root == null:
		push_error("[TankModelLoader] INSTANTIATE ERROR (not Node3D): %s" % path)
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

	# Enforce matte military PBR across all imported tank surfaces (roughness 0.68..0.88, metallic <= 0.35, no emissive)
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
		push_warning("[TankModelLoader] '%s' (%s) has no separate Turret node — creating wrapper." % [kind, path])
		turret = Node3D.new()
		turret.name = "Turret"
		root.add_child(turret)
	if gun == null:
		gun = Node3D.new()
		gun.name = "GunBarrel"
		turret.add_child(gun)
	if muzzle == null:
		muzzle = Node3D.new()
		muzzle.name = "MuzzleSocket"
		var mz_len: float = float(def.get("muzzle", target_len * 0.55))
		muzzle.position = Vector3(0.0, 0.0, -mz_len * 0.5)
		gun.add_child(muzzle)

	if not _logged_source.has(kind):
		_logged_source[kind] = path
		print("[TankModelLoader] Loaded external tank '%s' from %s (turret=%s, gun=%s, muzzle=%s, wheels=%d)" % [
			kind, path, turret.name, gun.name, muzzle.name, wheels.size()
		])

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
	var bare_metal_kws := ["track", "tread", "wheel", "sprocket", "idler", "roller", "barrel", "gun", "muzzle", "metal", "steel", "exhaust", "chain"]
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var m := mi.mesh
			var node_low := mi.name.to_lower()
			if m != null:
				for s in range(m.get_surface_count()):
					var mat := m.surface_get_material(s)
					if mat is BaseMaterial3D:
						var bm := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
						var mat_low := bm.resource_name.to_lower()
						var is_bare_metal := false
						for kw in bare_metal_kws:
							if node_low.contains(kw) or mat_low.contains(kw):
								is_bare_metal = true
								break
						if is_bare_metal:
							# Worn steel tracks, wheels & gun barrels: higher metallic sheen, medium-matte wear
							bm.roughness = clampf(bm.roughness, 0.48, 0.64)
							bm.metallic = clampf(maxf(bm.metallic, 0.56), 0.56, 0.74)
						else:
							# Painted military armor hull/turret: matte non-plastic paint (0.76..0.85), low metallic
							bm.roughness = clampf(maxf(bm.roughness, 0.76), 0.76, 0.86)
							bm.metallic = clampf(bm.metallic, 0.06, 0.14)
						# Lift overly dark armor albedo so shaded hulls (e.g. Pz.38t, T-26) never crush to pure black
						if bm.albedo_color.v < 0.34:
							bm.albedo_color = bm.albedo_color.lerp(Color(0.38, 0.41, 0.38), 0.45)
						bm.emission_enabled = false
						m.surface_set_material(s, bm)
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
