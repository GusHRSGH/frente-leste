class_name Gear
extends RefCounted
## The pieces a man wears over his uniform: helmets, belts, pouches, bags, grenades. Each is a model of
## its own (assets/models/gear/gear.glb, made by tools/kit_models.py) and has its place on every body
## (data/gear_fit.json, made by tools/gear_fit.py), so nothing of it bends with the cloth. All that one
## man carries goes into one mesh, shared by everybody with the same body and the same load.

const WeaponMesh = preload("res://scripts/units/weapon_mesh.gd")
const BodyMesh = preload("res://scripts/units/body_mesh.gd")
const LIB := "res://assets/models/gear/gear.glb"
const FIT := "res://data/gear_fit.json"
const SHADER := """
shader_type spatial;
render_mode cull_back, depth_draw_opaque;
uniform sampler2D col_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D nrm_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform vec3 fill = vec3(0.0);
instance uniform vec4 cloth_tint = vec4(1.0, 1.0, 1.0, 0.0);
instance uniform vec4 weather = vec4(0.0);
instance uniform float dark = 0.0;
instance uniform float smear = 0.0;  // mud rubbed on the helmet against the shine
varying float up;
varying vec3 at;
void vertex() {
	up = clamp(COLOR.r, 0.0, 1.0);
	at = vec3(COLOR.g, COLOR.r * 1.8, COLOR.b);
}
float h3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.11369, 0.13787));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}
float n3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
void fragment() {
	vec4 t = texture(col_tex, UV);
	// Alpha: how much it shines, from cloth to steel.
	float metal = t.a;
	vec3 c = t.rgb * mix(mix(vec3(1.0), cloth_tint.rgb, 0.45), vec3(1.0), smoothstep(0.3, 0.6, metal));
	float mud = 1.0 - smoothstep(weather.x * 0.62 - 0.12, weather.x * 0.62 + 0.12, up * 1.8);
	c = mix(c, vec3(0.105, 0.078, 0.05), mud * 0.7 * step(0.01, weather.x));
	float worn = 0.0;
	if (smear > 0.0 && up > 0.88 && metal > 0.37) {  // dried mud, thin where the sleeve wiped it, thick in the corner of the rim
		float rub = n3(at * 26.0) * 0.5 + n3(at * 70.0) * 0.3 + n3(at * 190.0) * 0.2;
		worn = smear * smoothstep(0.34, 0.72, rub + 0.25 * smoothstep(0.945, 0.91, up));
		c = mix(c, vec3(0.092, 0.073, 0.050) * (0.75 + 0.5 * n3(at * 240.0)), worn * 0.72);
	}
	metal *= 1.0 - worn * 0.8;
	c = mix(c, vec3(0.32, 0.27, 0.19), weather.z * 0.28);
	c *= mix(1.0, 0.62, weather.y);
	c = mix(c, vec3(0.018, 0.016, 0.014), max(weather.w * 0.8, dark * 0.5));
	ALBEDO = c;
	NORMAL_MAP = texture(nrm_tex, UV).rgb;
	ROUGHNESS = mix(mix(0.93, 0.5, metal), 0.4, weather.y * 0.8);
	SPECULAR = mix(0.2, 0.45, metal);
	EMISSION = c * fill * (1.0 - weather.w * 0.7);
}
"""

static var _lib := {}  # "piece" and "piece_far" -> surface arrays
static var _fit := {}
static var _placed := {}
static var _made := {}
static var _mat: ShaderMaterial
static var _guns := {}
static var _loaded := false


static func _load() -> void:
	_loaded = true
	if FileAccess.file_exists(FIT):
		_fit = JSON.parse_string(FileAccess.get_file_as_string(FIT))
	if not ResourceLoader.exists(LIB):
		return
	var root: Node = (load(LIB) as PackedScene).instantiate()
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var a: Array = n.mesh.surface_get_arrays(0)
		_lib[String(n.name)] = a
	root.free()


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = Shader.new()
		_mat.shader.code = SHADER
		_mat.set_shader_parameter("col_tex", load("res://assets/textures/gear/gear_col.webp"))
		_mat.set_shader_parameter("nrm_tex", load("res://assets/textures/gear/gear_nrm.webp"))
		BodyMesh.add_filled(_mat)
	return _mat


## Everything in `pieces` on this body, or null when there is nothing.
static func mesh(body: String, pieces: PackedStringArray, far: bool) -> ArrayMesh:
	if not _loaded:
		_load()
	if pieces.is_empty() or _lib.is_empty():
		return null
	var key := "%s|%s|%s" % [body, far, "|".join(pieces)]
	if _made.has(key):
		return _made[key]
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var tg := PackedFloat32Array()
	var uv := PackedVector2Array()
	var cl := PackedColorArray()
	var bo := PackedInt32Array()
	var we := PackedFloat32Array()
	var ix := PackedInt32Array()
	var all := Array(pieces)
	for p in pieces:  # a helmet has its chin strap
		all.append_array(_fit.get(body, {}).get(p, {}).get("also", []))
	for p: String in all:
		var a: Array = _place(body, p, far)
		if a.is_empty():
			continue
		var base := v.size()
		v.append_array(a[0])
		n.append_array(a[1])
		tg.append_array(a[2])
		uv.append_array(a[3])
		cl.append_array(a[4])
		bo.append_array(a[5])
		we.append_array(a[6])
		var from := ix.size()
		ix.append_array(a[7])
		if base > 0:
			for i in range(from, ix.size()):
				ix[i] += base
	var out: ArrayMesh = null
	if not v.is_empty():
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_TANGENT] = tg
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_COLOR] = cl
		arr[Mesh.ARRAY_BONES] = bo
		arr[Mesh.ARRAY_WEIGHTS] = we
		arr[Mesh.ARRAY_INDEX] = ix
		out = ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(0, material())
	_made[key] = out
	return out


## How low his hat comes (on the body at rest) at brow, temple, ear and nape, 0 = bareheaded.
## The last is negative under steel, which stands off from the head and throws more shade.
static func tuck(body: String, pieces: PackedStringArray) -> Vector4:
	if not _loaded:
		_load()
	for p in pieces:
		var f: Dictionary = _fit.get(body, {}).get(p, {})
		if f.has("cut"):
			var c: Array = f["cut"]
			return Vector4(c[0], c[1], c[2], -c[3] if f.has("steel") else c[3])
	return Vector4.ZERO


static func _floats(a: Array) -> Transform3D:
	return Transform3D(Basis(Vector3(a[0], a[1], a[2]), Vector3(a[3], a[4], a[5]), Vector3(a[6], a[7], a[8])), Vector3(a[9], a[10], a[11]))


## One piece where this body wears it: [vertices, normals, tangents, uv, colours, bones, weights, indices].
## The fit names the model ("m"), its place ("xf": three axes and the origin) and the bones that carry it
## ("b": [bone, share, ...]). Straps have no model of their own: "path" holds rows of
## [x, y, z, nx, ny, nz, bone, share, bone, share], `w` is their width, "uv" their strip of the picture.
static func _place(body: String, piece: String, far: bool) -> Array:
	var key := "%s|%s|%s" % [body, piece, far]
	if _placed.has(key):
		return _placed[key]
	var out := []
	var f: Dictionary = _fit.get(body, {}).get(piece, {})
	if f.has("path"):
		out = _strap(f, far)
	elif f.has("m"):
		var src: Array = _lib.get(f["m"] + ("_far" if far else ""), [])
		if not src.is_empty():
			var xf := _floats(f["xf"])
			var nb := xf.basis.inverse().transposed()
			var sv: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
			var sn: PackedVector3Array = src[Mesh.ARRAY_NORMAL]
			var st = src[Mesh.ARRAY_TANGENT]
			var tg := PackedFloat32Array()
			tg.resize(sv.size() * 4)
			var nn := PackedVector3Array()
			nn.resize(sv.size())
			var cl := PackedColorArray()
			cl.resize(sv.size())
			var bo := PackedInt32Array()
			var we := PackedFloat32Array()
			var b := [int(f["b"][0]), int(f["b"][2]) if f["b"].size() > 2 else 0, 0, 0]
			var w := [float(f["b"][1]), float(f["b"][3]) if f["b"].size() > 2 else 0.0, 0.0, 0.0]
			var vv: PackedVector3Array = xf * sv
			for i in range(sv.size()):
				nn[i] = (nb * sn[i]).normalized()
				var t := Vector3.RIGHT
				if st != null:
					t = (xf.basis * Vector3(st[i * 4], st[i * 4 + 1], st[i * 4 + 2])).normalized()
					tg[i * 4 + 3] = st[i * 4 + 3]
				tg[i * 4] = t.x
				tg[i * 4 + 1] = t.y
				tg[i * 4 + 2] = t.z
				cl[i] = Color(vv[i].y / 1.8, vv[i].x + 0.5, vv[i].z + 0.5)
				bo.append_array(b)
				we.append_array(w)
			out = [vv, nn, tg, src[Mesh.ARRAY_TEX_UV], cl, bo, we, src[Mesh.ARRAY_INDEX]]
	_placed[key] = out
	return out


static func _strap(f: Dictionary, far: bool) -> Array:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var tg := PackedFloat32Array()
	var uv := PackedVector2Array()
	var cl := PackedColorArray()
	var bo := PackedInt32Array()
	var we := PackedFloat32Array()
	var ix := PackedInt32Array()
	var strip: Array = f["uv"]  # u0, v0, u1, v1; it repeats every `rep` metres
	var rep := float(f.get("rep", 0.5))
	for path: Array in f["path"]:
		var closed: bool = f.get("closed", false)
		var rows := []
		var step := 2 if far and path.size() > 12 else 1
		for i in range(0, path.size(), step):
			rows.append(path[i])
		if not closed and rows[-1] != path[-1]:
			rows.append(path[-1])
		var cnt := rows.size()
		var run := 0.0
		var segs := cnt if closed else cnt - 1
		for i in range(segs):
			var a: Array = rows[i]
			var b: Array = rows[(i + 1) % cnt]
			var pa := Vector3(a[0], a[1], a[2])
			var pb := Vector3(b[0], b[1], b[2])
			var l := pa.distance_to(pb)
			var u0 := fposmod(run, rep) / rep
			var u1 := minf(u0 + l / rep, 1.0)
			run += l
			var base := v.size()
			for e in range(2):
				var q: Array = a if e == 0 else b
				var before: Array = rows[(i + e - 1 + cnt) % cnt] if closed else rows[maxi(i + e - 1, 0)]
				var after: Array = rows[(i + e + 1) % cnt] if closed else rows[mini(i + e + 1, cnt - 1)]
				var d := (Vector3(after[0], after[1], after[2]) - Vector3(before[0], before[1], before[2])).normalized()
				var out := Vector3(q[3], q[4], q[5])
				var side := d.cross(out).normalized() * float(f["w"]) * 0.5
				out = side.cross(d).normalized()
				var at := Vector3(q[0], q[1], q[2])
				var th := out * float(f.get("t", 0.003))
				# Four rows across: under the edge, edge, edge, under the edge.
				for k in range(4):
					var s := -1.0 if k < 2 else 1.0
					var low := k == 0 or k == 3
					v.append(at + side * s + (-th if low else th))
					n.append((out + side.normalized() * s * (1.2 if low else 0.25)).normalized())
					tg.append_array([d.x, d.y, d.z, 1.0])
					uv.append(Vector2(lerpf(strip[0], strip[2], u0 if e == 0 else u1), lerpf(strip[1], strip[3], [0.09, 0.13, 0.87, 0.91][k])))
					cl.append(Color(at.y / 1.8, at.x + 0.5, at.z + 0.5))
					bo.append_array([int(q[6]), int(q[8]), 0, 0])
					we.append_array([float(q[7]), float(q[9]), 0.0, 0.0])
			for k in range(3):
				ix.append_array([base + k, base + 4 + k, base + k + 1, base + k + 1, base + 4 + k, base + 5 + k])
	return [v, n, tg, uv, cl, bo, we, ix]


# ---------------------------------------------------------------- weapons that are not in his hands

static func gun_id(shown: String) -> String:
	for id: String in ItemDb.T:
		if ItemDb.T[id].has("gun") and String(_weapons().get(id, {}).get("name", "")) == shown:
			return id
	return "kar98k"


static func _weapons() -> Dictionary:
	if _guns.is_empty():
		_guns = JSON.parse_string(FileAccess.get_file_as_string("res://data/weapons.json"))
	return _guns


static func gun_def(item: String) -> Dictionary:
	var w: Dictionary = _weapons()[ItemDb.T[item]["gun"]]
	return WeaponMesh.get_weapon(String(w["name"]), String(w["type"]))


## Across the back, muzzle over the left shoulder; farther out when a pack is in the way.
static func sling_place(body: String, pieces: PackedStringArray, def: Dictionary) -> Transform3D:
	if not _loaded:
		_load()
	var f: Dictionary = _fit.get(body, {}).get("sling", {})
	var out := float(f.get("z", 0.17))
	for p in pieces:
		out = maxf(out, float(_fit.get(body, {}).get(p, {}).get("back", 0.0)))
	var b := Basis(Vector3.BACK, 0.42) * Basis(Vector3.RIGHT, PI * 0.5) * Basis(Vector3.BACK, PI * 0.5)
	var mid := 0.5 * (float(def.get("muzzle", 0.75)) - float(def.get("butt", 0.35)))
	var chest: Vector3 = BodyMesh.rest_globals()[BodyMesh.CHEST]
	return Transform3D(b, Vector3(0.0, 1.2, out + 0.03) - chest + b * Vector3(0.0, 0.0, mid))


## A thing by itself, for the ground: [mesh, material, half its height when it lies].
static func loose(item: String) -> Array:
	if not _loaded:
		_load()
	var d: Dictionary = ItemDb.T[item]
	if d.has("gun"):
		var def := gun_def(item)
		return [def["mesh"], null if def.get("hq", false) else BodyMesh.material(), true]
	for p: String in [String(d.get("hang", ""))] + (d.get("show", []) as Array):
		var m := p.trim_suffix("_l").trim_suffix("_r")
		if _lib.has(m):
			if not _made.has("loose|" + m):
				var am := ArrayMesh.new()
				am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _lib[m])
				am.surface_set_material(0, material())
				_made["loose|" + m] = am
			return [_made["loose|" + m], null, false]
	return []
