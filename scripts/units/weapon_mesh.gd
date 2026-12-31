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


## The file name of the Blender model for a weapon, or "" when there is none.
static func hq_id(name: String, type: String) -> String:
	var n := name.to_lower()
	if n.begins_with("kar98"):
		return "kar98k_zf" if n.contains("zf") else "kar98k"
	if n.begins_with("mosin"):
		return "mosin_pu" if n.contains("pu") else ("mosin_pe" if n.contains("pe") else "mosin")
	for e in [["svt", "svt40"], ["gewehr", "g43"], ["g43", "g43"], ["mp 40", "mp40"], ["mp40", "mp40"], ["stg", "stg44"],
			["ppsh", "ppsh41"], ["ppd", "ppd40"], ["pps-43", "pps43"], ["pps43", "pps43"], ["mg 34", "mg34"], ["mg34", "mg34"], ["mg 42", "mg42"], ["mg42", "mg42"],
			["mg 37", "mg34"], ["dp", "dp28"], ["pzb", "pzb39"], ["ptrd", "ptrd41"], ["ptrs", "ptrs41"], ["panzerfaust", "panzerfaust"]]:
		if n.begins_with(e[0]):
			return e[1]
	if n == "dt":
		return "dp28"
	match type:
		"pistol":
			return "tt33" if n.begins_with("tt") else "p08"
		"mortar":
			if n.begins_with("8"):
				return "pm37" if n.contains("pm") else "grw34"
			return "legrw36" if n.begins_with("5 ") or n.contains("legrw") or n.contains("gr") else "rm40"
		"mg":
			return "mg34"
		"smg":
			return "mp40"
		"atr":
			return "pzb39"
	return "kar98k"


## Where hands, cheek and shoulder meet each weapon, in its own frame (grip at the origin, muzzle
## at -Z, top +Y). Kept in step with tools/blender/small_arms.py and kar98k.py.
##   grip    middle of the right fist, and `rake`: how far the fist leans back from upright
##           (a rifle's wrist lies almost flat, a pistol grip stands)
##   hold    how the left hand takes it: "under" (open palm beneath the fore-end),
##           "post" (fist round something upright: magazine housing, drum), "butt" (over the stock)
##   lh      middle of the left palm
##   eye     where the eye goes when he aims: on the sight line, behind the rear sight
##   butt_y  height of the middle of the butt plate
##   thick   how thick the fore-end is, for the fingers
const HOLD := {
	"kar98k": {"grip": Vector3(0.0, -0.028, 0.052), "rake": 1.05, "hold": "under", "lh": Vector3(0.0, -0.036, -0.30), "eye": Vector3(0.0, 0.052, 0.135), "butt_y": -0.05, "bolt": Vector3(0.050, -0.010, 0.019), "mag": Vector3(0.0, 0.045, -0.06), "muzzle": 0.76, "butt": 0.352, "pull": 0.095},
	"kar98k_zf": {"grip": Vector3(0.0, -0.028, 0.052), "rake": 1.05, "hold": "under", "lh": Vector3(0.0, -0.036, -0.30), "eye": Vector3(0.0, 0.075, 0.165), "butt_y": -0.05, "bolt": Vector3(0.050, -0.010, 0.019), "mag": Vector3(0.0, 0.045, -0.06), "muzzle": 0.76, "butt": 0.352, "pull": 0.095},
	"mosin": {"grip": Vector3(0.0, -0.022, 0.066), "rake": 1.2, "hold": "under", "lh": Vector3(0.0, -0.033, -0.34), "eye": Vector3(0.0, 0.053, 0.135), "butt_y": -0.05, "bolt": Vector3(0.066, 0.023, -0.004), "mag": Vector3(0.0, 0.045, -0.06), "muzzle": 0.88, "butt": 0.352, "pull": 0.095},
	"mosin_pu": {"grip": Vector3(0.0, -0.022, 0.066), "rake": 1.2, "hold": "under", "lh": Vector3(0.0, -0.033, -0.34), "eye": Vector3(-0.012, 0.072, 0.145), "butt_y": -0.05, "bolt": Vector3(0.052, -0.030, 0.008), "mag": Vector3(0.0, 0.045, -0.06), "muzzle": 0.88, "butt": 0.352, "pull": 0.095},
	"svt40": {"grip": Vector3(0.0, -0.028, 0.052), "rake": 1.0, "hold": "under", "lh": Vector3(0.0, -0.038, -0.31), "eye": Vector3(0.0, 0.058, 0.140), "butt_y": -0.055, "bolt": Vector3(0.042, 0.034, -0.055), "mag": Vector3(0.0, -0.100, -0.10), "muzzle": 0.866, "butt": 0.362, "pull": 0.080},
	"mp40": {"grip": Vector3(0.0, -0.066, 0.036), "rake": 0.28, "hold": "post", "lh": Vector3(0.0, -0.068, -0.200), "eye": Vector3(0.0, 0.052, 0.150), "butt_y": -0.035, "bolt": Vector3(-0.050, 0.024, -0.150), "mag": Vector3(0.0, -0.160, -0.200), "muzzle": 0.50, "butt": 0.326, "pull": 0.090},
	"ppsh41": {"grip": Vector3(0.0, -0.030, 0.050), "rake": 1.0, "hold": "post", "lh": Vector3(0.0, -0.110, -0.110), "eye": Vector3(0.0, 0.054, 0.150), "butt_y": -0.055, "bolt": Vector3(0.046, 0.027, -0.105), "mag": Vector3(0.0, -0.110, -0.132), "muzzle": 0.473, "butt": 0.369, "pull": 0.085},
	"ppd40": {"grip": Vector3(0.0, -0.030, 0.050), "rake": 1.0, "hold": "post", "lh": Vector3(0.0, -0.110, -0.110), "eye": Vector3(0.0, 0.054, 0.140), "butt_y": -0.058, "bolt": Vector3(0.045, 0.026, -0.088), "mag": Vector3(0.0, -0.110, -0.132), "muzzle": 0.453, "butt": 0.331, "pull": 0.080},
	"mosin_pe": {"grip": Vector3(0.0, -0.022, 0.066), "rake": 1.2, "hold": "under", "lh": Vector3(0.0, -0.033, -0.34), "eye": Vector3(0.0, 0.078, 0.185), "butt_y": -0.05, "bolt": Vector3(0.052, -0.030, 0.008), "mag": Vector3(0.0, 0.045, -0.06), "muzzle": 0.88, "butt": 0.352, "pull": 0.095},
	"mg34": {"grip": Vector3(0.0, -0.062, 0.038), "rake": 0.30, "hold": "butt", "lh": Vector3(0.0, -0.035, 0.225), "eye": Vector3(0.0, 0.066, 0.165), "butt_y": -0.035, "bolt": Vector3(0.050, 0.010, -0.120), "mag": Vector3(-0.110, 0.0, -0.105), "muzzle": 0.889, "butt": 0.330, "pull": 0.110},
	"dp28": {"grip": Vector3(0.0, -0.030, 0.052), "rake": 1.0, "hold": "butt", "lh": Vector3(0.0, -0.040, 0.215), "eye": Vector3(0.0, 0.066, 0.165), "butt_y": -0.055, "bolt": Vector3(0.048, -0.006, -0.100), "mag": Vector3(-0.115, 0.060, -0.125), "muzzle": 0.91, "butt": 0.356, "pull": 0.090},
	"pzb39": {"grip": Vector3(0.0, -0.064, 0.030), "rake": 0.30, "hold": "butt", "lh": Vector3(0.0, -0.040, 0.270), "eye": Vector3(0.0, 0.064, 0.215), "butt_y": -0.035, "bolt": Vector3(0.040, 0.030, -0.070), "mag": Vector3(0.0, 0.050, -0.040), "muzzle": 1.20, "butt": 0.420, "pull": 0.0},
	"ptrd41": {"grip": Vector3(0.0, -0.060, 0.042), "rake": 0.18, "hold": "butt", "lh": Vector3(0.0, -0.052, 0.280), "eye": Vector3(-0.030, 0.085, 0.230), "butt_y": -0.020, "bolt": Vector3(0.070, -0.008, 0.035), "mag": Vector3(0.020, 0.045, -0.090), "muzzle": 1.52, "butt": 0.500, "pull": 0.130},
	"p08": {"grip": Vector3(0.0, -0.042, 0.026), "rake": 0.44, "hold": "post", "lh": Vector3(-0.030, -0.055, 0.020), "eye": Vector3(0.0, 0.046, 0.450), "butt_y": 0.0, "bolt": Vector3(0.0, 0.040, 0.022), "mag": Vector3(0.0, -0.095, 0.046), "muzzle": 0.146, "butt": 0.040, "pull": 0.0},
	"tt33": {"grip": Vector3(0.0, -0.042, 0.020), "rake": 0.18, "hold": "post", "lh": Vector3(-0.030, -0.055, 0.015), "eye": Vector3(0.0, 0.048, 0.450), "butt_y": 0.0, "bolt": Vector3(0.0, 0.036, 0.025), "mag": Vector3(0.0, -0.095, 0.025), "muzzle": 0.137, "butt": 0.050, "pull": 0.045},
	"legrw36": {"muzzle": 0.477, "lh": Vector3(0.0, 0.035, -0.30)},
	"rm40": {"muzzle": 0.612, "lh": Vector3(0.0, 0.035, -0.30)},
	"grw34": {"muzzle": 1.142, "lh": Vector3(0.0, 0.050, -0.45)},
	"pm37": {"muzzle": 1.222, "lh": Vector3(0.0, 0.050, -0.45)},
	"g43": {"grip": Vector3(0.0, -0.028, 0.052), "rake": 1.0, "hold": "under", "lh": Vector3(0.0, -0.036, -0.30), "eye": Vector3(0.0, 0.054, 0.140), "butt_y": -0.055, "bolt": Vector3(-0.040, 0.040, -0.045), "mag": Vector3(0.0, -0.100, -0.10), "muzzle": 0.756, "butt": 0.360, "pull": 0.080},
	"mg42": {"grip": Vector3(0.0, -0.062, 0.038), "rake": 0.30, "hold": "butt", "lh": Vector3(0.0, -0.035, 0.225), "eye": Vector3(0.0, 0.066, 0.165), "butt_y": -0.035, "bolt": Vector3(0.050, 0.010, -0.120), "mag": Vector3(-0.110, 0.0, -0.105), "muzzle": 0.90, "butt": 0.330, "pull": 0.110},
	"stg44": {"grip": Vector3(0.0, -0.066, 0.036), "rake": 0.28, "hold": "post", "lh": Vector3(0.0, -0.055, -0.220), "eye": Vector3(0.0, 0.062, 0.145), "butt_y": -0.040, "bolt": Vector3(-0.045, 0.025, -0.160), "mag": Vector3(0.0, -0.155, -0.150), "muzzle": 0.603, "butt": 0.340, "pull": 0.085},
	"pps43": {"grip": Vector3(0.0, -0.064, 0.036), "rake": 0.28, "hold": "post", "lh": Vector3(0.0, -0.068, -0.195), "eye": Vector3(0.0, 0.052, 0.145), "butt_y": -0.035, "bolt": Vector3(0.045, 0.024, -0.140), "mag": Vector3(0.0, -0.150, -0.185), "muzzle": 0.48, "butt": 0.300, "pull": 0.085},
	"ptrs41": {"grip": Vector3(0.0, -0.060, 0.042), "rake": 0.18, "hold": "butt", "lh": Vector3(0.0, -0.052, 0.280), "eye": Vector3(-0.030, 0.085, 0.230), "butt_y": -0.020, "bolt": Vector3(0.070, -0.008, 0.035), "mag": Vector3(0.0, -0.080, -0.100), "muzzle": 1.56, "butt": 0.500, "pull": 0.130},
	"panzerfaust": {"grip": Vector3(0.0, -0.020, 0.030), "rake": 0.55, "hold": "under", "lh": Vector3(0.0, -0.025, -0.260), "eye": Vector3(0.0, 0.095, 0.100), "butt_y": -0.020, "bolt": Vector3(0.0, 0.04, 0.0), "mag": Vector3(0.0, 0.0, -0.55), "muzzle": 0.64, "butt": 0.400, "pull": 0.0},
}


## An imported model: {"all": whole weapon, "Body": .., "Bolt": .., "Mag": .., "Bipod": ..}, each
## moving part [mesh about its own origin, that origin]. Plain materials are poured together and
## keep their colours per vertex, so that a weapon costs two or three draws instead of nine.
static func _load_hq(id: String) -> Dictionary:
	var path := HQ_DIR + id + ".glb"
	if not ResourceLoader.exists(path):
		return {}
	var ps: PackedScene = load(path)
	if ps == null:
		return {}
	var root := ps.instantiate()
	var bins := {"all": {}, "Body": {}}
	var at := {}
	var skin := _photo(id, root)
	var stack: Array = [[root, Transform3D()]]
	while not stack.is_empty():
		var e: Array = stack.pop_back()
		var node: Node = e[0]
		var xf: Transform3D = e[1]
		if node is Node3D:
			xf = xf * (node as Node3D).transform
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			var part := "Body"
			for k in ["Bolt", "Mag", "Bipod", "sling", "Rest"]:
				if String(node.name).begins_with(k):
					part = k
			if part != "Body":
				bins[part] = {}
				at[part] = xf.origin
			var m: Mesh = (node as MeshInstance3D).mesh
			for s in range(m.get_surface_count()):
				_pour(bins["all"], m, s, xf, xf, skin)
				_pour(bins[part], m, s, xf if part == "Body" else Transform3D(xf.basis, Vector3.ZERO), xf, skin)
		for c in node.get_children():
			stack.append([c, xf])
	root.free()
	var out := {}
	for k in bins:
		var am := ArrayMesh.new()
		for g in bins[k]:
			var b: Dictionary = bins[k][g]
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = b["v"]
			arr[Mesh.ARRAY_NORMAL] = b["n"]
			arr[Mesh.ARRAY_COLOR] = b["c"]
			arr[Mesh.ARRAY_TEX_UV] = b["uv"]
			arr[Mesh.ARRAY_INDEX] = b["ix"]
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			am.surface_set_material(am.get_surface_count() - 1, b["mat"])
		if am.get_surface_count() > 0:
			out[k] = am if not at.has(k) else [am, at[k]]
	return out if out.has("all") else {}


## The photograph laid over the weapon from both sides (tools/gun_skins.py): [material, middle, height of the
## picture in metres], empty when there is none. The picture was taken as tools/gun_icons.gd stands its camera.
static func _photo(id: String, root: Node) -> Array:
	if id == "mosin_pe":  # the same rifle under another scope, on the same outline
		id = "mosin_pu"
	var path := "res://assets/textures/weapons/%s.webp" % id
	if not ResourceLoader.exists(path):
		return []
	var box := AABB()
	var stack: Array = [[root, Transform3D()]]
	while not stack.is_empty():
		var e: Array = stack.pop_back()
		var xf: Transform3D = e[1]
		if e[0] is Node3D:
			xf = xf * (e[0] as Node3D).transform
		if e[0] is MeshInstance3D and (e[0] as MeshInstance3D).mesh != null:
			for v: Vector3 in (e[0] as MeshInstance3D).mesh.get_faces():
				box = AABB(xf * v, Vector3.ZERO) if box == AABB() else box.expand(xf * v)
		for c in e[0].get_children():
			stack.append([c, xf])
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(path)
	m.vertex_color_use_as_albedo = true
	var aux: Texture2D = load("res://assets/textures/weapons/%s_aux.webp" % id)
	m.roughness_texture = aux
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.metallic = 1.0
	m.metallic_texture = aux
	m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return [m, box.get_center(), maxf(box.size.y * 1.2, box.size.z / 2.4 * 1.08)]


static var _plain_mats := {}


static func _pour(bin: Dictionary, m: Mesh, s: int, xf: Transform3D, whole := Transform3D(), skin := []) -> void:
	var mat := m.surface_get_material(s) as BaseMaterial3D
	var key := "plain"
	var tint := Color.WHITE
	if mat != null and mat.albedo_texture != null:
		key = "tex"
	elif mat != null:
		key = "metal" if mat.metallic > 0.5 else "plain"
		tint = mat.albedo_color
	var photo: bool = not skin.is_empty() and (mat == null or not mat.resource_name.begins_with("Leather"))
	if photo:
		key = "photo"
	if not bin.has(key):
		var use: Material = mat
		if photo:
			use = skin[0]
		elif key != "tex":
			if not _plain_mats.has(key):
				var pm := StandardMaterial3D.new()
				pm.vertex_color_use_as_albedo = true
				pm.vertex_color_is_srgb = true
				pm.metallic = 0.7 if key == "metal" else 0.0
				pm.roughness = 0.42 if key == "metal" else 0.65
				pm.cull_mode = BaseMaterial3D.CULL_DISABLED
				_plain_mats[key] = pm
			use = _plain_mats[key]
		bin[key] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "uv": PackedVector2Array(), "ix": PackedInt32Array(), "mat": use}
	var b: Dictionary = bin[key]
	var arr := m.surface_get_arrays(s)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uv = arr[Mesh.ARRAY_TEX_UV]
	var from: int = (b["v"] as PackedVector3Array).size()
	for i in range(vs.size()):
		vs[i] = xf * vs[i]
		ns[i] = (xf.basis * ns[i]).normalized()
	var cs := PackedColorArray()
	cs.resize(vs.size())
	cs.fill(tint)
	if uv == null or (uv as PackedVector2Array).size() != vs.size():
		uv = PackedVector2Array()
		uv.resize(vs.size())
	if photo:
		var src: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var mid: Vector3 = skin[1]
		for i in range(src.size()):
			var q := whole * src[i]
			uv[i] = Vector2(0.5 + (mid.z - q.z) / (skin[2] * 2.4), 0.5 - (q.y - mid.y) / skin[2])
			# What faces along the barrel shows only a streak of the picture: muzzles and butt plates go dark.
			var k := 1.0 - 0.88 * smoothstep(0.6, 0.9, absf(ns[i].z))
			cs[i] = Color(k, k, k)
	var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for i in range(ix.size()):
		ix[i] += from
	# Packed arrays inside a Dictionary are copies until written back.
	b["v"] = (b["v"] as PackedVector3Array) + vs
	b["n"] = (b["n"] as PackedVector3Array) + ns
	b["c"] = (b["c"] as PackedColorArray) + cs
	b["uv"] = (b["uv"] as PackedVector2Array) + (uv as PackedVector2Array)
	b["ix"] = (b["ix"] as PackedInt32Array) + ix


static func get_weapon(name: String, type: String) -> Dictionary:
	var hq := detail() >= 2
	var key := name + "|" + type + ("|hq" if hq else "|code")
	if _cache.has(key):
		return _cache[key]
	var d := get_weapon_code(name, type).duplicate()
	var id := hq_id(name, type)
	d["id"] = id
	d.merge(HOLD.get(id, {}), true)
	if hq:
		var parts := _load_hq(id)
		if not parts.is_empty():
			d["mesh"] = parts["all"]
			d["parts"] = parts
			d["hq"] = true
	_cache[key] = d
	return d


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
	elif n.begins_with("svt") or n.begins_with("gewehr") or n.begins_with("g43"):
		_svt(mb)
		d["muzzle"] = 0.78
		d["mag"] = Vector3(0.0, -0.07, -0.1)
	elif n.begins_with("stg"):
		_stg44(mb)
		d["lh"] = Vector3(0.0, -0.05, -0.22)
		d["muzzle"] = 0.58
		d["butt"] = 0.33
		d["mag"] = Vector3(0.0, -0.15, -0.15)
	elif n.begins_with("pps-43") or n.begins_with("pps43"):
		_pps43(mb)
		d["lh"] = Vector3(0.0, -0.09, -0.18)
		d["muzzle"] = 0.48
		d["butt"] = 0.30
		d["mag"] = Vector3(0.0, -0.14, -0.18)
	elif n.begins_with("mp 40") or n.begins_with("mp40"):
		_mp40(mb)
		d["lh"] = Vector3(0.0, -0.1, -0.17)  # the left hand on the magazine housing
		d["muzzle"] = 0.45
		d["butt"] = 0.3
		d["mag"] = Vector3(0.0, -0.13, -0.17)
	elif n.begins_with("ppsh") or n.begins_with("ppd"):
		_ppsh(mb)
		d["lh"] = Vector3(0.0, -0.08, -0.26)
		d["muzzle"] = 0.5
		d["mag"] = Vector3(0.0, -0.1, -0.12)
	elif n.begins_with("mg 42") or n.begins_with("mg42"):
		_mg42(mb)
		d["lh"] = Vector3(0.0, 0.0, 0.22)
		d["muzzle"] = 0.90
		d["bipod"] = true
		d["mag"] = Vector3(-0.08, -0.02, -0.08)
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
	elif n.begins_with("panzerfaust"):
		_panzerfaust(mb)
		d["lh"] = Vector3(0.0, -0.02, -0.26)
		d["muzzle"] = 0.68
		d["butt"] = 0.45
		d["bipod"] = false
	elif n.begins_with("pzb"):
		_pzb39(mb)
		d["lh"] = Vector3(0.0, 0.02, 0.3)  # left hand over the folded stock, prone
		d["muzzle"] = 1.25
		d["butt"] = 0.42
		d["bipod"] = true
		d["mag"] = Vector3(0.0, 0.02, -0.08)
	elif n.begins_with("ptrd") or n.begins_with("ptrs"):
		_ptrd(mb)
		if n.begins_with("ptrs"):
			_b(mb, Vector3(0.0, -0.05, -0.10), Vector3(0.045, 0.09, 0.14), STEEL)  # 5-rd fixed box magazine
		d["lh"] = Vector3(0.0, 0.0, 0.36)
		d["muzzle"] = 1.55
		d["butt"] = 0.5
		d["bipod"] = true
		d["mag"] = Vector3(0.04, 0.03, -0.06)
	elif type == "mortar":
		var heavy_m := n.begins_with("8 ") or n.begins_with("82")
		_mortar(mb, n.begins_with("50") or n.begins_with("82"), heavy_m)
		d["muzzle"] = 0.72 if heavy_m else 0.5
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


## A light or medium mortar standing on its baseplate (tube up the -Z axis of the "weapon" frame).
static func _mortar(mb, soviet: bool, heavy := false) -> void:
	var tube_c := Color(0.2, 0.22, 0.16) if not soviet else Color(0.17, 0.2, 0.13)
	var sc := 1.45 if heavy else 1.0
	_tube(mb, 0.0, -0.46 * sc, 0.03 * sc, 0.0, tube_c, 0.0, 9)
	_tube(mb, -0.44 * sc, -0.5 * sc, 0.036 * sc, 0.0, STEEL, 0.0, 9)
	_b(mb, Vector3(0.0, 0.0, 0.03), Vector3((0.3 if soviet else 0.34) * sc, 0.035 * sc, 0.22 * sc), tube_c.darkened(0.2))  # baseplate
	_b(mb, Vector3(0.0, -0.11 * sc, -0.2 * sc), Vector3(0.04 * sc, 0.22 * sc, 0.03 * sc), STEEL, Basis(Vector3.RIGHT, 0.5))  # elevating leg
	_b(mb, Vector3(0.04 * sc, 0.03 * sc, -0.12 * sc), Vector3(0.03 * sc, 0.04 * sc, 0.05 * sc), STEEL)  # sight


## StG 44: stamped receiver, angled wooden butt, iconic curved 30-round banana magazine & high front sight.
static func _stg44(mb) -> void:
	_b(mb, Vector3(0.0, -0.025, 0.22), Vector3(0.04, 0.11, 0.22), WOOD)  # wooden stock
	_b(mb, Vector3(0.0, -0.055, 0.02), Vector3(0.032, 0.10, 0.038), WOOD_DARK, Basis(Vector3.RIGHT, -0.28))  # pistol grip
	_b(mb, Vector3(0.0, 0.015, -0.12), Vector3(0.042, 0.068, 0.34), STEEL)  # stamped steel receiver
	_b(mb, Vector3(0.0, 0.012, -0.35), Vector3(0.038, 0.055, 0.18), STEEL_WORN)  # handguard
	_tube(mb, -0.40, -0.58, 0.011, 0.015, STEEL)  # barrel
	_tube(mb, -0.24, -0.46, 0.009, 0.042, STEEL)  # upper gas tube
	_b(mb, Vector3(0.0, -0.11, -0.16), Vector3(0.026, 0.17, 0.055), STEEL_WORN, Basis(Vector3.RIGHT, 0.22))  # curved 30rd mag
	_b(mb, Vector3(0.0, 0.058, -0.52), Vector3(0.014, 0.045, 0.025), STEEL)  # front sight tower


## PPS-43: stamped steel receiver, perforated barrel shroud, curved forward magazine, folding wire stock.
static func _pps43(mb) -> void:
	_b(mb, Vector3(0.0, -0.05, 0.02), Vector3(0.03, 0.095, 0.035), WOOD_DARK, Basis(Vector3.RIGHT, -0.25))  # grip
	_b(mb, Vector3(0.0, 0.01, -0.10), Vector3(0.04, 0.055, 0.28), STEEL)  # stamped body
	_b(mb, Vector3(0.0, 0.015, -0.34), Vector3(0.034, 0.042, 0.24), STEEL_WORN)  # vented shroud + compensator
	_b(mb, Vector3(0.0, -0.11, -0.18), Vector3(0.024, 0.17, 0.042), STEEL, Basis(Vector3.RIGHT, 0.20))  # 35rd curved mag
	_tube(mb, 0.04, 0.26, 0.007, 0.035, STEEL_WORN)  # folded stock strut


## MG 42: boxy stamped perforated barrel jacket, square muzzle booster, spade buttstock & bipod.
static func _mg42(mb) -> void:
	_b(mb, Vector3(0.0, -0.025, 0.23), Vector3(0.048, 0.11, 0.22), WOOD_DARK)
	_b(mb, Vector3(0.0, -0.055, 0.02), Vector3(0.034, 0.09, 0.04), STEEL, Basis(Vector3.RIGHT, -0.25))
	_b(mb, Vector3(0.0, 0.015, -0.14), Vector3(0.068, 0.078, 0.34), STEEL)  # wide receiver
	_b(mb, Vector3(0.0, 0.018, -0.54), Vector3(0.054, 0.062, 0.50), STEEL_WORN)  # boxy stamped barrel jacket
	_tube(mb, -0.78, -0.90, 0.018, 0.018, STEEL)  # conical booster
	_b(mb, Vector3(-0.085, -0.01, -0.10), Vector3(0.075, 0.09, 0.12), Color(0.22, 0.24, 0.20))  # 50rd Gurttrommel drum
	for sx: float in [-1.0, 1.0]:
		_b(mb, Vector3(sx * 0.06, -0.14, -0.72), Vector3(0.013, 0.28, 0.013), STEEL, Basis(Vector3.BACK, sx * 0.3))


## Panzerfaust 60: long olive-grey steel launch tube + bulbous conical 149mm HEAT warhead at the muzzle!
static func _panzerfaust(mb) -> void:
	var pf_olive := Color(0.46, 0.44, 0.33)  # classic Dunkelgelb / field-grey warhead
	_tube(mb, 0.44, -0.44, 0.025, 0.01, pf_olive.darkened(0.15), 0.0, 10)  # 88cm launch tube
	_b(mb, Vector3(0.0, 0.055, -0.32), Vector3(0.012, 0.075, 0.022), STEEL)  # flip-up range sight
	# Bulbous conical HEAT warhead (front -Z)
	mb.cyl(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.01, -0.52)), 0.032, 0.074, 0.12, 12, pf_olive, BodyMesh.METAL, 0)
	mb.cyl(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.01, -0.63)), 0.074, 0.018, 0.11, 12, pf_olive.darkened(0.08), BodyMesh.METAL, 0)


static func _luger(mb) -> void:
	_b(mb, Vector3(0.0, 0.02, -0.07), Vector3(0.026, 0.035, 0.15), STEEL)
	_tube(mb, -0.12, -0.18, 0.007, 0.03, STEEL)
	_b(mb, Vector3(0.0, 0.045, -0.0), Vector3(0.022, 0.018, 0.05), STEEL)  # toggle
	_b(mb, Vector3(0.0, -0.035, 0.005), Vector3(0.024, 0.08, 0.035), Color(0.25, 0.15, 0.08), Basis(Vector3.RIGHT, -0.35))


static func _tt(mb) -> void:
	_b(mb, Vector3(0.0, 0.025, -0.07), Vector3(0.026, 0.035, 0.17), STEEL)
	_b(mb, Vector3(0.0, -0.04, 0.0), Vector3(0.026, 0.09, 0.035), Color(0.14, 0.1, 0.08), Basis(Vector3.RIGHT, -0.2))
