extends RefCounted
## Height-mapped ground for the 300 x 300 m battlefield.
## Heights are sampled every metre; gameplay (soldier feet, cover, grenades) and the
## collision shape both use the same samples, so what you see is what blocks bullets.
## Rolling ground, a low ridge in front of each start line, a ravine running across
## the map, shell craters, wheat fields and woods.

const HALF := 150.0
const N := 301  # samples per side (1 m spacing)
const MASK_WORLD := 1

const C_GRASS := Color(0.15, 0.19, 0.09)
const C_GRASS2 := Color(0.20, 0.22, 0.11)
const C_MUD := Color(0.20, 0.17, 0.12)
const C_ROAD := Color(0.29, 0.25, 0.18)
const C_FIELD := Color(0.43, 0.37, 0.17)
const C_WOOD := Color(0.15, 0.15, 0.09)
const C_RAVINE := Color(0.19, 0.17, 0.12)

## The ravine follows this line (west to east, south of the village).
## The whole map is mirrored across x = 0 so neither side gets better ground.
const RAVINE := [Vector2(-150, -70), Vector2(-105, -78), Vector2(-55, -62), Vector2(0, -74), Vector2(55, -62), Vector2(105, -78), Vector2(150, -70)]
const RAVINE_HALF_W := 10.0
const RAVINE_DEPTH := 4.5

## Areas: wheat fields and woods (x0, z0, x1, z1).
const FIELDS := [Rect2(-125, 25, 70, 70), Rect2(55, 25, 70, 70), Rect2(-120, -130, 55, 45), Rect2(65, -130, 55, 45)]
const WOODS := [Rect2(-60, 60, 50, 80), Rect2(10, 60, 50, 80), Rect2(-147, -22, 24, 44), Rect2(123, -22, 24, 44)]

## Flat ground for buildings: centre and radius.
const FLATS := [[Vector2(0, 0), 46.0], [Vector2(-92, 58), 13.0], [Vector2(92, 58), 13.0]]

var heights := PackedFloat32Array()
var craters: Array = []
var _noise := FastNoiseLite.new()
var _noise2 := FastNoiseLite.new()


var material: StandardMaterial3D


func generate(rng_seed: int) -> void:
	_noise.seed = rng_seed
	_noise.frequency = 0.012
	_noise2.seed = rng_seed + 7
	_noise2.frequency = 0.004
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	craters.clear()
	while craters.size() < 26:
		var c := Vector2(rng.randf_range(10, 120), rng.randf_range(-130, 130))
		if c.length() < 52.0 or _ravine_dist(c.x, c.y) < 14.0:
			continue
		var r := rng.randf_range(1.8, 3.2)
		var d := rng.randf_range(0.6, 1.1)
		craters.append([c, r, d])
		craters.append([Vector2(-c.x, c.y), r, d])
	heights.resize(N * N)
	for iz in range(N):
		for ix in range(N):
			heights[iz * N + ix] = _raw(ix - HALF, iz - HALF)


func _raw(x: float, z: float) -> float:
	var h := _noise_base(x, z) - 3.2 * exp(-pow((absf(x) - 95.0) / 16.0, 2.0))
	# A low ridge in front of each start line: overwatch, and no seeing each other at the start.
	h += 3.2 * exp(-pow((absf(x) - 95.0) / 16.0, 2.0))
	var flat_w := 0.0
	var flat_h := 0.0
	for f in FLATS:
		var d: float = Vector2(x, z).distance_to(f[0])
		var r: float = f[1]
		var w := 1.0 - smoothstep(r, r + 14.0, d)
		if w > flat_w:
			flat_w = w
			var cx: Vector2 = f[0]
			flat_h = 0.0 if r > 40.0 else _noise_base(cx.x, cx.y)
	h = lerpf(h, flat_h, flat_w)
	var rd := _ravine_dist(x, z)
	if rd < RAVINE_HALF_W:
		h -= RAVINE_DEPTH * (1.0 - smoothstep(3.0, RAVINE_HALF_W, rd))
	for c in craters:
		var d2: float = Vector2(x, z).distance_to(c[0])
		var r2: float = c[1]
		if d2 < r2:
			h -= float(c[2]) * (1.0 - (d2 / r2) * (d2 / r2))
		elif d2 < r2 + 1.2:
			h += 0.3 * (1.0 - (d2 - r2) / 1.2)  # thrown-up rim
	return h


func _noise_base(x: float, z: float) -> float:
	x = absf(x)  # mirror
	return _noise.get_noise_2d(x, z) * 1.6 + _noise2.get_noise_2d(x, z) * 2.5 + 3.2 * exp(-pow((absf(x) - 95.0) / 16.0, 2.0))


func _ravine_dist(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var best := INF
	for i in range(RAVINE.size() - 1):
		var a: Vector2 = RAVINE[i]
		var b: Vector2 = RAVINE[i + 1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


func in_ravine(p: Vector3) -> bool:
	return _ravine_dist(p.x, p.z) < 5.0


## Ground height at any point (bilinear between the 1 m samples).
func height_at(x: float, z: float) -> float:
	var fx := clampf(x + HALF, 0.0, N - 1.001)
	var fz := clampf(z + HALF, 0.0, N - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var h00 := heights[iz * N + ix]
	var h10 := heights[iz * N + ix + 1]
	var h01 := heights[(iz + 1) * N + ix]
	var h11 := heights[(iz + 1) * N + ix + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func h(p: Vector3) -> float:
	return height_at(p.x, p.z)


func on_ground(p: Vector3) -> Vector3:
	return Vector3(p.x, height_at(p.x, p.z), p.z)


func zone_at(x: float, z: float) -> String:
	for i in range(1, FLATS.size()):
		if Vector2(x, z).distance_to(FLATS[i][0]) < 15.0:
			return ""  # farmyard
	for r in FIELDS:
		if r.has_point(Vector2(x, z)) and _ravine_dist(x, z) > 7.0 and absf(z) > 3.0:
			return "field"
	for r in WOODS:
		if r.has_point(Vector2(x, z)):
			return "wood"
	return ""


## Steepest rise to a neighbouring sample: used to block cliffs and slow climbs.
func slope_at(x: float, z: float) -> float:
	var c := height_at(x, z)
	var s := 0.0
	for o in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		s = maxf(s, absf(height_at(x + o.x, z + o.y) - c))
	return s


func build(parent: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in range(N):
		for ix in range(N):
			var x := ix - HALF
			var z := iz - HALF
			st.set_color(_color(x, z))
			st.set_uv(Vector2(x, z) * 0.1)
			st.add_vertex(Vector3(x, heights[iz * N + ix], z))
	for iz in range(N - 1):
		for ix in range(N - 1):
			var a := iz * N + ix
			st.add_index(a)
			st.add_index(a + 1)
			st.add_index(a + N)
			st.add_index(a + 1)
			st.add_index(a + N + 1)
			st.add_index(a + N)
	st.generate_normals()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mi.material_override = mat
	material = mat
	mi.name = "Terrain"
	var body := StaticBody3D.new()
	body.collision_layer = MASK_WORLD
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var hm := HeightMapShape3D.new()
	hm.map_width = N
	hm.map_depth = N
	hm.map_data = heights
	shape.shape = hm
	body.add_child(shape)
	body.add_child(mi)
	parent.add_child(body)


func _color(x: float, z: float) -> Color:
	var n := _noise.get_noise_2d(absf(x) * 3.0, z * 3.0)
	var c := C_GRASS.lerp(C_GRASS2, 0.5 + n * 0.5)
	var zone := zone_at(x, z)
	if zone == "field":
		c = C_FIELD.lerp(C_FIELD.darkened(0.15), 0.5 + n * 0.5)
	elif zone == "wood":
		c = C_WOOD
	var flat_d := Vector2(x, z).length()
	if flat_d < 40.0:
		c = c.lerp(C_MUD, clampf((40.0 - flat_d) / 8.0, 0.0, 1.0))
	if absf(z) < 2.2:
		c = C_ROAD
	var rd := _ravine_dist(x, z)
	if rd < RAVINE_HALF_W - 2.0:
		c = c.lerp(C_RAVINE, 0.7)
	for cr in craters:
		var d: float = Vector2(x, z).distance_to(cr[0])
		if d < float(cr[1]) + 0.8:
			c = c.lerp(Color(0.11, 0.09, 0.07), 0.75)
	return c
