class_name GrassField
extends MultiMeshInstance3D
## Meadow grass over the whole map at a fixed cost: one square of tufts that follows what the
## camera looks at (and a second one of ripe wheat). The vertex shader wraps every tuft round the square, puts it on the ground
## and leaves out roads, water, crops, yards and shell holes, read from small map textures.

const SIZE := 136.0
const FAR := 105.0  # camera height above which it is not worth drawing

const CODE := """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
uniform sampler2D card : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D heights : filter_linear, repeat_disable;
uniform sampler2D ground : filter_linear, repeat_disable;  // rgb colour of the ground, a how much grass
uniform sampler2D scars : filter_linear, repeat_disable;
uniform float half_map;
uniform float cells;
uniform float square;
uniform vec2 centre;
uniform sampler2D plan_map : filter_linear, repeat_disable;  // see GroundPlan
uniform bool has_plan = false;
uniform float fade = 1.0;
uniform float wind = 0.05;
uniform float wet_puddle = 0.0;
uniform bool wheat = false;
uniform sampler2D card2 : source_color, filter_linear_mipmap, repeat_disable;  // the other kind: hay with seed heads
varying vec3 tint;
varying float up;
varying float kind;

float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm3(vec2 p) { return 0.52 * vnoise(p) + 0.31 * vnoise(p * 2.07 + vec2(13.4, 7.1)) + 0.17 * vnoise(p * 4.19 + vec2(27.8, 19.3)); }
//CROPS//
void vertex() {
	vec2 home = MODEL_MATRIX[3].xz;
	vec2 at = home + round((centre - home) / square) * square;
	vec4 crop = wheat ? crop_at(at) : vec4(0.0);
	float row_a = crop.g * 3.14159265;
	if (wheat) {  // sown in rows half a metre apart
		vec2 side = vec2(-sin(row_a), cos(row_a));
		float d = dot(at, side);
		at += side * (round(d * 2.0) * 0.5 - d + (h21(at) - 0.5) * 0.14);
	}
	vec2 uv = ((at + half_map) / (half_map * 2.0) * (cells - 1.0) + 0.5) / cells;
	vec4 g = texture(ground, uv);
	vec4 sc = texture(scars, (at + half_map) / (half_map * 2.0));
	float rnd = h21(at * 0.731);
	float patch_n = fbm3(at * 0.055);
	float stand = wheat ? crop_edge(at, crop.r) * step(0.02, crop.r) : smoothstep(0.16, 0.72, g.a + (fbm3(at * 0.24) - 0.5) * 0.58) * (0.6 + patch_n * 0.8);
	if (has_plan && !wheat) {
		vec4 lay = texture(plan_map, (at + half_map) / (half_map * 2.0));
		stand *= (1.0 - smoothstep(0.3, 0.5, lay.r)) * (1.0 - smoothstep(0.1, 0.5, lay.g)) * (1.0 - smoothstep(0.1, 0.4, lay.b));
	}
	float keep = step(rnd * 0.92 + 0.04, stand) * step(max(max(sc.r, sc.g), sc.b), 0.14);
	// On Rasputitsa rain maps, smoothly clear grass tufts from rotated curved puddles & glistening wet-mud rims!
	if (wet_puddle > 0.5 && !wheat) {
		mat2 rot37 = mat2(vec2(0.7986, -0.6018), vec2(0.6018, 0.7986));
		mat2 rot53 = mat2(vec2(0.6018, -0.7986), vec2(0.7986, 0.6018));
		vec2 q1 = rot37 * at;
		vec2 q2 = rot53 * at;
		vec2 pw = vec2(
			sin(q1.x * 0.23 + cos(q2.y * 0.19)) * 0.5 + fbm3(q1 * 0.09 + vec2(1.7, 5.3)),
			cos(q2.x * 0.21 - sin(q1.y * 0.24)) * 0.5 + fbm3(q2 * 0.09 + vec2(8.2, 2.9))
		) - 0.5;
		float o1 = vnoise(q1 * 0.14 + pw * 1.35);
		float o2 = vnoise(q2 * 0.27 - pw * 0.95 + vec2(11.3, 4.7));
		float o3 = vnoise((rot37 * q2) * 0.54 + pw * 0.55 + vec2(23.1, 17.4));
		float p_n = o1 * 0.50 + o2 * 0.33 + o3 * 0.17;
		keep *= step(p_n, 0.44);
	}
	vec2 e = abs(at - centre) / (square * 0.5);
	float edge = (1.0 - smoothstep(0.72, 1.0, max(e.x, e.y))) * step(max(abs(at.x), abs(at.y)), half_map - 1.0);
	// Same slow drift from lush to dry as the ground shader.
	vec2 mp = at * 0.011;
	vec2 warp = vec2(fbm3(mp + vec2(4.1, 2.3)), fbm3(mp + vec2(9.7, 6.2))) - 0.5;
	float y = texture(heights, uv).r;
	float dry = smoothstep(0.28, 0.78, fbm3(mp + warp * 1.85) + clamp(y * 0.038, -0.18, 0.24));
	float tall = (wheat ? mix(0.86, 1.08, patch_n) * (0.9 + 0.2 * h21(at * 1.37)) : mix(0.45, 1.5, smoothstep(0.32, 0.7, patch_n)) * (0.7 + 0.6 * h21(at * 1.37))) * keep * edge * fade;
	up = 1.0 - UV.y;
	float flat_k = trod(at);
	float laid = wheat ? crop_lodged(at, crop.b) : 0.0;
	kind = wheat ? 0.0 : step(0.62, fbm3(at * 0.09 + 17.0) + (rnd - 0.5) * 0.22);
	vec3 v = VERTEX;
	v.y *= tall;
	v.xz *= mix(0.7, 1.0, clamp(tall, 0.0, 1.0)) * step(0.02, tall);
	float a = wheat ? row_a + (h21(at * 2.11) - 0.5) * 0.5 : h21(at * 2.11) * 6.2832;
	v.xz = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * v.xz;
	float w = (sin(TIME * 1.3 + at.x * 0.24 + at.y * 0.19) + 0.5 * cos(TIME * 2.1 + at.x * 0.5)) * wind * up * up;
	// Laid down by the wind all one way; trodden down any way, but never quite gone.
	float drop = max(laid * 0.62, flat_k * (wheat ? 0.86 : 0.6));
	float lie = mix(fbm3(at * 0.02) * 12.0, h21(at * 3.7) * 6.2832, step(laid * 0.62, flat_k));
	v.xz += vec2(cos(lie), sin(lie)) * v.y * drop * 0.9;
	v.y *= 1.0 - drop;
	w *= 1.0 - drop;
	VERTEX = v + vec3(at.x - home.x + w, y - MODEL_MATRIX[3].y - 0.03, at.y - home.y + w * 0.6);
	NORMAL = vec3(0.0, 1.0, 0.0);
	vec3 lush = vec3(0.27, 0.325, 0.135);
	vec3 straw = vec3(0.47, 0.43, 0.235);
	tint = mix(mix(lush, straw, clamp(dry * 0.8 + (rnd - 0.5) * 0.3, 0.0, 1.0)), g.rgb * 1.3, 0.5);
	if (wheat) {
		tint = crop_tint(at, crop.b) * 1.22 * (0.9 + 0.2 * rnd) * mix(1.0, 0.86, flat_k);
	} else {
		tint = mix(tint, vec3(0.5, 0.45, 0.27) * (0.85 + rnd * 0.3), kind * 0.7);
	}
}
void fragment() {
	vec4 t = kind > 0.5 ? texture(card2, UV, -1.2) : texture(card, UV, -1.2);
	ALPHA = t.a;
	ALPHA *= smoothstep(0.25, 0.7, length(VERTEX));  // no leaf on the lens
	ALPHA_SCISSOR_THRESHOLD = 0.35;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	ALBEDO = t.rgb * tint * mix(wheat ? 0.4 : 0.8, 1.2, up);
	ROUGHNESS = 0.95;
	SPECULAR = 0.05;
	BACKLIGHT = tint * 0.25;
}
"""

var _mat: ShaderMaterial


func build(terrain, quality: int, windy: bool, wheat := false) -> void:
	name = "Wheat" if wheat else "Grass"
	_wheat = wheat
	_fields = terrain.FIELDS
	process_mode = Node.PROCESS_MODE_ALWAYS
	var n: int = terrain.N
	var gd := PackedByteArray()
	gd.resize(n * n * 4)
	var cols: PackedColorArray = terrain.colors
	var uvs: PackedVector2Array = terrain._blend_uv
	for i in range(n * n):
		var c: Color = cols[i]
		var uv: Vector2 = uvs[i]
		gd[i * 4] = int(clampf(c.r, 0.0, 1.0) * 255.0)
		gd[i * 4 + 1] = int(clampf(c.g, 0.0, 1.0) * 255.0)
		gd[i * 4 + 2] = int(clampf(c.b, 0.0, 1.0) * 255.0)
		gd[i * 4 + 3] = 255 if wheat else int(clampf(1.0 - uv.x * 2.6 - uv.y * 0.9, 0.0, 1.0) * 255.0)
	_n = n
	_step = terrain.STEP
	_half = terrain.HALF
	if not wheat:
		if terrain.crops != null and terrain.crops.has_fields:
			var fm: PackedByteArray = terrain.crops.field_tex.get_image().get_data()
			for i in range(n * n):
				gd[i * 4 + 3] = mini(gd[i * 4 + 3], 255 - fm[i * 4])
		for r in terrain.TALL:
			_stamp_rect(gd, r)
		if terrain.FOREST:  # under the trees only needles and moss
			for i in range(n * n):
				if terrain.zone_at((i % n) * _step - _half, floorf(float(i) / n) * _step - _half) in ["wood", "thicket", "swamp"]:
					gd[i * 4 + 3] = 0
	for pc in terrain.layout.get("parcels", []):
		if str(pc["kind"]) in ["fallow_mud"]:
			var poly: PackedVector2Array = pc["poly"]
			_stamp(gd, pc["rect"], func(p): return 0.1 if Geometry2D.is_point_in_polygon(p, poly) else 1.0)
	for e in terrain.layout.get("plan", []):
		if not e.has("c"):
			continue
		var c: Vector2 = e["c"]
		var hs: Vector2 = e.get("half", Vector2(4, 4))
		var th: float = e.get("th", 0.0)
		# The map is read softly between its cells, so a whole one beyond the walls has to be empty
		# or grass comes up through the floor.
		hs += Vector2.ONE * (_step * 0.9)
		_stamp(gd, Rect2(c, Vector2.ZERO).grow(hs.length() + 1.0), func(p):
			var q: Vector2 = (p - c).rotated(-th).abs()
			return 0.0 if q.x < hs.x and q.y < hs.y else 1.0)
	for t in terrain.layout.get("trenches", []):
		var a: Vector2 = t[0]
		var b: Vector2 = t[1]
		_stamp(gd, Rect2(a, Vector2.ZERO).expand(b).grow(5.0), func(p): return clampf(p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) - 2.6, 0.0, 1.0))
	for dk in terrain.decks:
		_stamp(gd, dk["box"], func(p): return 0.0 if terrain.on_deck(p.x, p.y) else 1.0)
	var hyd = terrain.layout.get("hydrology", null)
	if hyd != null:
		var w: float = hyd.river_half_width
		for i in range(hyd.river_spline.size() - 1):
			var a: Vector2 = hyd.river_spline[i]
			var b: Vector2 = hyd.river_spline[i + 1]
			_stamp(gd, Rect2(a, Vector2.ZERO).expand(b).grow(w + 3.0), func(p): return clampf((p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) - w) * 0.6, 0.0, 1.0))
		for pond in hyd.ponds:
			var pr: float = pond["radius"]
			var pp: Vector2 = pond["pos"]
			_stamp(gd, Rect2(pp, Vector2.ZERO).grow(pr + 3.0), func(p): return clampf(p.distance_to(pp) - pr, 0.0, 1.0))
	if wheat:  # no crop in the water, on bridges, in trenches or inside houses, near or far
		terrain.crops.keep_out(gd)
	_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = CODE.replace("//CROPS//", CropMap.GLSL)
	_mat.shader = sh
	_mat.set_shader_parameter("card", load("res://assets/textures/foliage/%s.png" % ("card_wheat" if wheat else "card_grass")))
	_mat.set_shader_parameter("card2", load("res://assets/textures/foliage/card_hay.png"))
	if terrain.crops != null:
		terrain.crops.give(_mat)
	_mat.set_shader_parameter("ground", ImageTexture.create_from_image(Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, gd)))
	_mat.set_shader_parameter("heights", ImageTexture.create_from_image(Image.create_from_data(n, n, false, Image.FORMAT_RF, terrain.heights.to_byte_array())))
	_mat.set_shader_parameter("scars", terrain.material.get_shader_parameter("tex_scars"))
	_mat.set_shader_parameter("wheat", wheat)
	if terrain.plan_map != null:
		_mat.set_shader_parameter("plan_map", terrain.plan_map.tex)
		_mat.set_shader_parameter("has_plan", true)
	_mat.set_shader_parameter("half_map", _half)
	_mat.set_shader_parameter("cells", float(n))
	_mat.set_shader_parameter("square", SIZE)
	_mat.set_shader_parameter("wind", 0.1 if windy else 0.05)
	var is_wet_map := windy or str(terrain.layout.get("id", "")) == "rasputitsa_1941"
	_mat.set_shader_parameter("wet_puddle", 1.0 if is_wet_map else 0.0)
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-_half, -60, -_half), Vector3(_half * 2.0, 160, _half * 2.0))
	var gap: float = ([0.72, 0.6, 0.52] if wheat else [0.8, 0.58, 0.48])[quality]
	var k := int(SIZE / gap)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1941
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _stalks() if wheat else _tuft(0.34, 0.72)
	mm.instance_count = k * k
	for i in range(k * k):
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3((i % k + rng.randf()) * gap, 0.0, (floorf(float(i) / k) + rng.randf()) * gap)))
	multimesh = mm


var _wheat := false
var _fields: Array = []
var _n := 0
var _step := 2.0
var _half := 0.0


func _stamp_rect(gd: PackedByteArray, r: Rect2) -> void:
	_stamp(gd, r, func(_p): return 0.0)


## Multiplies the grass by fn(point) over a rectangle of the map.
func _stamp(gd: PackedByteArray, r: Rect2, fn: Callable, put := false) -> void:
	for iz in range(maxi(0, ceili((r.position.y + _half) / _step)), mini(_n - 1, floori((r.end.y + _half) / _step)) + 1):
		for ix in range(maxi(0, ceili((r.position.x + _half) / _step)), mini(_n - 1, floori((r.end.x + _half) / _step)) + 1):
			var i := (iz * _n + ix) * 4 + 3
			gd[i] = int((255 if put else gd[i]) * float(fn.call(Vector2(ix * _step - _half, iz * _step - _half))))


## Four cards leaning outwards, so a tuft fills in from above as well as from the side.
func _tuft(h: float, lean: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(4):
		var a := k * PI * 0.5 + 0.3
		var d := Vector3(cos(a), 0, sin(a)) * 0.36
		var out := Vector3(-sin(a), 0, cos(a))
		for v in [[-1, 0], [1, 0], [1, 1], [-1, 0], [1, 1], [-1, 1]]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(v[0] * 0.5 + 0.5, 1.0 - v[1]))
			st.add_vertex(d * v[0] + out * (0.03 + v[1] * h * lean * 1.2) + Vector3(0, h * v[1], 0))
	st.index()
	return st.commit()


## Sheaves for half a metre of the row, every one turned, leaning and as tall as it likes. Narrow, so
## that no straight sheet shows from any side.
func _stalks() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for c in range(8):
		var a := rng.randf_range(-0.9, 0.9) + (PI * 0.5 if c % 4 == 3 else 0.0)
		var hw := rng.randf_range(0.13, 0.19)
		var d := Vector3(cos(a), 0, sin(a)) * hw
		var lean := Vector3(rng.randf_range(-0.16, 0.16), 0, rng.randf_range(-0.16, 0.16))
		var foot := Vector3((c - 3.5) * 0.085 + rng.randf_range(-0.05, 0.05), 0, rng.randf_range(-0.21, 0.21))
		var h := rng.randf_range(0.62, 0.82)
		var u := rng.randf_range(0.0, 1.0 - hw * 2.0)
		for v in [[-1, 0], [1, 0], [1, 1], [-1, 0], [1, 1], [-1, 1]]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(u + (v[0] * 0.5 + 0.5) * hw * 2.0, 1.0 - v[1]))
			st.add_vertex(foot + d * v[0] * (1.0 + 0.25 * v[1]) + lean * v[1] + Vector3(0, h * v[1], 0))
	st.index()
	return st.commit()


func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or _mat == null:
		return
	var p := cam.global_position
	var fwd := -cam.global_basis.z
	var h := maxf(p.y - 4.0, 2.0)
	var reach := minf(h / maxf(-fwd.y, 0.25), 75.0)
	var c := p + fwd * reach
	visible = h < FAR
	if _wheat and visible:
		var sq := Rect2(c.x - SIZE * 0.5, c.z - SIZE * 0.5, SIZE, SIZE)
		visible = _fields.any(func(r): return sq.intersects(r))
	_mat.set_shader_parameter("centre", Vector2(c.x, c.z))
	_mat.set_shader_parameter("fade", clampf((FAR - h) / 30.0, 0.0, 1.0))
