class_name Geo
extends RefCounted
## Builds meshes for the buildings straight into arrays (faster than SurfaceTool):
## flat-shaded boxes, prisms, cylinders and roofs, all coloured per vertex so one
## shared material draws every house.

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var cols := PackedColorArray()
## Subtracted from every vertex: meshes are built in world coordinates and stored
## relative to their node, so LOD distances are measured from the building.
var offset := Vector3.ZERO
## Multiplies every colour (soot on a burnt house).
var tint := Color(1, 1, 1)


func clear() -> void:
	verts.clear()
	norms.clear()
	cols.clear()


func is_empty() -> bool:
	return verts.is_empty()


func tri(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-12:
		return
	n = n.normalized()
	verts.append(a - offset)
	verts.append(b - offset)
	verts.append(c - offset)
	norms.append(n)
	norms.append(n)
	norms.append(n)
	cols.append(ca * tint)
	cols.append(cb * tint)
	cols.append(cc * tint)


## Triangle turned so its face points along `out` (no need to think about winding).
func tri_o(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, out: Vector3) -> void:
	if (c - a).cross(b - a).dot(out) < 0.0:
		tri(a, c, b, ca, cc, cb)
	else:
		tri(a, b, c, ca, cb, cc)


## Quad a-b-c-d (in order round its edge) facing along `out`.
func quad_o(a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, ca: Color, cb := Color(-1, 0, 0), cc := Color(-1, 0, 0), cd := Color(-1, 0, 0)) -> void:
	if cb.r < 0.0:
		cb = ca
		cc = ca
		cd = ca
	if (c - a).cross(b - a).dot(out) < 0.0:
		tri(a, d, c, ca, cd, cc)
		tri(a, c, b, ca, cc, cb)
	else:
		tri(a, b, c, ca, cb, cc)
		tri(a, c, d, ca, cc, cd)


## Quad a-b-c-d, wound so the normal points to the viewer when a,b,c,d run clockwise.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ca: Color, cb := Color(-1, 0, 0), cc := Color(-1, 0, 0), cd := Color(-1, 0, 0)) -> void:
	if cb.r < 0.0:
		cb = ca
		cc = ca
		cd = ca
	tri(a, b, c, ca, cb, cc)
	tri(a, c, d, ca, cc, cd)


## A box. grime darkens the lower part of the side faces (dirt splashed up a wall).
## top_col, if given, colours the top face.
func box(xf: Transform3D, size: Vector3, col: Color, grime := 0.0, top_col := Color(-1, 0, 0)) -> void:
	var h := size * 0.5
	var p := [
		xf * Vector3(-h.x, -h.y, -h.z), xf * Vector3(h.x, -h.y, -h.z),
		xf * Vector3(h.x, -h.y, h.z), xf * Vector3(-h.x, -h.y, h.z),
		xf * Vector3(-h.x, h.y, -h.z), xf * Vector3(h.x, h.y, -h.z),
		xf * Vector3(h.x, h.y, h.z), xf * Vector3(-h.x, h.y, h.z)]
	var low := col.darkened(grime) if grime > 0.0 else col
	var tc := top_col if top_col.r >= 0.0 else col.lightened(0.04)
	quad(p[4], p[5], p[6], p[7], tc)  # top
	quad(p[3], p[2], p[1], p[0], col.darkened(0.25))  # bottom
	quad(p[7], p[6], p[2], p[3], col, col, low, low)  # +z
	quad(p[5], p[4], p[0], p[1], col, col, low, low)  # -z
	quad(p[6], p[5], p[1], p[2], col, col, low, low)  # +x
	quad(p[4], p[7], p[3], p[0], col, col, low, low)  # -x


func box_at(center: Vector3, size: Vector3, col: Color, grime := 0.0) -> void:
	box(Transform3D(Basis(), center), size, col, grime)


## Upright cylinder (or cone when r_top differs) from base centre b.
func cyl(b: Vector3, r: float, h: float, col: Color, seg := 6, r_top := -1.0, basis := Basis()) -> void:
	if r_top < 0.0:
		r_top = r
	var top_c := col.lightened(0.05)
	for i in range(seg):
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var p0 := b + basis * (d0 * r)
		var p1 := b + basis * (d1 * r)
		var q0 := b + basis * (d0 * r_top + Vector3(0, h, 0))
		var q1 := b + basis * (d1 * r_top + Vector3(0, h, 0))
		quad_o(q0, q1, p1, p0, basis * (d0 + d1), col.lightened(0.03 * sin(a0 * 2.0)))
		if r_top > 0.001:
			tri_o(b + basis * Vector3(0, h, 0), q1, q0, top_c, top_c, top_c, basis * Vector3.UP)


## A log lying along `axis` (unit vector) from a, with radius r.
func log_between(a: Vector3, b: Vector3, r: float, col: Color, seg := 5) -> void:
	var axis := b - a
	var len := axis.length()
	if len < 0.01:
		return
	var y := axis / len
	var x := y.cross(Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	cyl(a, r, len, col, seg, -1.0, Basis(x, y, z))


## Hip roof over a w x d rectangle centred at c (base at c.y), ridge along the long side.
## Drawn with a thick eave edge so straw looks heavy. Two tones: weathered top, darker eave.
func hip_roof(c: Vector3, w: float, d: float, h: float, col: Color, edge: float) -> void:
	var long_x := w >= d
	var r := (absf(w - d)) * 0.5  # half ridge length
	var a := Vector3(c.x - w * 0.5, c.y, c.z - d * 0.5)
	var b := Vector3(c.x + w * 0.5, c.y, c.z - d * 0.5)
	var cc := Vector3(c.x + w * 0.5, c.y, c.z + d * 0.5)
	var dd := Vector3(c.x - w * 0.5, c.y, c.z + d * 0.5)
	var r0: Vector3
	var r1: Vector3
	if long_x:
		r0 = Vector3(c.x - r, c.y + h, c.z)
		r1 = Vector3(c.x + r, c.y + h, c.z)
	else:
		r0 = Vector3(c.x, c.y + h, c.z - r)
		r1 = Vector3(c.x, c.y + h, c.z + r)
	var top := col.lightened(0.06)
	var low := col.darkened(0.08)
	var up := Vector3.UP
	if long_x:
		quad_o(r0, r1, b, a, Vector3(0, 0.5, -1), top, top, low, low)  # -z slope
		quad_o(r1, r0, dd, cc, Vector3(0, 0.5, 1), top, top, low, low)  # +z slope
		tri_o(r0, a, dd, top, low, low, Vector3(-1, 0.5, 0))  # -x hip
		tri_o(r1, cc, b, top, low, low, Vector3(1, 0.5, 0))  # +x hip
	else:
		quad_o(r1, r0, a, dd, Vector3(-1, 0.5, 0), top, top, low, low)  # -x slope
		quad_o(r0, r1, cc, b, Vector3(1, 0.5, 0), top, top, low, low)  # +x slope
		tri_o(r0, b, a, top, low, low, Vector3(0, 0.5, -1))
		tri_o(r1, dd, cc, top, low, low, Vector3(0, 0.5, 1))
	# The thick cut edge of the thatch all round the eaves.
	var e := Vector3(0, -edge, 0)
	var ec := col.darkened(0.3)
	quad_o(a, b, b + e, a + e, Vector3(0, 0, -1), ec)
	quad_o(b, cc, cc + e, b + e, Vector3(1, 0, 0), ec)
	quad_o(cc, dd, dd + e, cc + e, Vector3(0, 0, 1), ec)
	quad_o(dd, a, a + e, dd + e, Vector3(-1, 0, 0), ec)
	quad_o(dd + e, cc + e, b + e, a + e, -up, ec.darkened(0.3))  # underside


## Gable roof: ridge along x (or z), two slopes and two triangular gable ends.
func gable_roof(c: Vector3, w: float, d: float, h: float, col: Color, gable_col: Color, along_x: bool, edge := 0.08) -> void:
	var top := col.lightened(0.05)
	var low := col.darkened(0.06)
	var e := Vector3(0, -edge, 0)
	if along_x:
		var r0 := Vector3(c.x - w * 0.5, c.y + h, c.z)
		var r1 := Vector3(c.x + w * 0.5, c.y + h, c.z)
		var a := Vector3(c.x - w * 0.5, c.y, c.z - d * 0.5)
		var b := Vector3(c.x + w * 0.5, c.y, c.z - d * 0.5)
		var cc := Vector3(c.x + w * 0.5, c.y, c.z + d * 0.5)
		var dd := Vector3(c.x - w * 0.5, c.y, c.z + d * 0.5)
		quad_o(r0, r1, b, a, Vector3(0, 0.5, -1), top, top, low, low)
		quad_o(r1, r0, dd, cc, Vector3(0, 0.5, 1), top, top, low, low)
		var gi := 0.3  # gable sits a little inside the overhang
		tri_o(Vector3(r0.x + gi, r0.y - 0.05, r0.z), Vector3(a.x + gi, a.y, a.z + 0.3), Vector3(dd.x + gi, dd.y, dd.z - 0.3), gable_col, gable_col, gable_col, Vector3(-1, 0, 0))
		tri_o(Vector3(r1.x - gi, r1.y - 0.05, r1.z), Vector3(cc.x - gi, cc.y, cc.z - 0.3), Vector3(b.x - gi, b.y, b.z + 0.3), gable_col, gable_col, gable_col, Vector3(1, 0, 0))
		quad_o(a + e, b + e, b, a, Vector3(0, 0, -1), col.darkened(0.3))
		quad_o(cc + e, dd + e, dd, cc, Vector3(0, 0, 1), col.darkened(0.3))
	else:
		var r0 := Vector3(c.x, c.y + h, c.z - d * 0.5)
		var r1 := Vector3(c.x, c.y + h, c.z + d * 0.5)
		var a := Vector3(c.x - w * 0.5, c.y, c.z - d * 0.5)
		var b := Vector3(c.x + w * 0.5, c.y, c.z - d * 0.5)
		var cc := Vector3(c.x + w * 0.5, c.y, c.z + d * 0.5)
		var dd := Vector3(c.x - w * 0.5, c.y, c.z + d * 0.5)
		quad_o(r1, r0, a, dd, Vector3(-1, 0.5, 0), top, top, low, low)
		quad_o(r0, r1, cc, b, Vector3(1, 0.5, 0), top, top, low, low)
		var gi := 0.3
		tri_o(Vector3(r0.x, r0.y - 0.05, r0.z + gi), Vector3(b.x - 0.3, b.y, b.z + gi), Vector3(a.x + 0.3, a.y, a.z + gi), gable_col, gable_col, gable_col, Vector3(0, 0, -1))
		tri_o(Vector3(r1.x, r1.y - 0.05, r1.z - gi), Vector3(dd.x + 0.3, dd.y, dd.z - gi), Vector3(cc.x - 0.3, cc.y, cc.z - gi), gable_col, gable_col, gable_col, Vector3(0, 0, 1))
		quad_o(dd + e, a + e, a, dd, Vector3(-1, 0, 0), col.darkened(0.3))
		quad_o(b + e, cc + e, cc, b, Vector3(1, 0, 0), col.darkened(0.3))


## Onion dome (lathe) on a short drum, with a cross on top. Base at b.
func onion(b: Vector3, r: float, col: Color, seg := 8) -> void:
	var prof := [[0.0, 0.55], [0.15, 0.85], [0.45, 1.0], [0.8, 0.8], [1.15, 0.38], [1.45, 0.12], [1.7, 0.02]]
	for k in range(prof.size() - 1):
		var y0: float = prof[k][0] * r
		var y1: float = prof[k + 1][0] * r
		var r0: float = prof[k][1] * r
		var r1: float = prof[k + 1][1] * r
		for i in range(seg):
			var a0 := TAU * i / seg
			var a1 := TAU * (i + 1) / seg
			var d0 := Vector3(cos(a0), 0, sin(a0))
			var d1 := Vector3(cos(a1), 0, sin(a1))
			var shade := col.lightened(0.08 * (1.0 - float(k) / prof.size()))
			var outv := (d0 + d1) + Vector3(0, (r0 - r1) / maxf(0.01, y1 - y0), 0)
			quad_o(b + d0 * r1 + Vector3(0, y1, 0), b + d1 * r1 + Vector3(0, y1, 0), b + d1 * r0 + Vector3(0, y0, 0), b + d0 * r0 + Vector3(0, y0, 0), outv, shade)
	var top := b + Vector3(0, 1.7 * r, 0)
	var gold := Color(0.75, 0.62, 0.3)
	box_at(top + Vector3(0, 0.45, 0), Vector3(0.06, 0.9, 0.06), gold)
	box_at(top + Vector3(0, 0.62, 0), Vector3(0.42, 0.06, 0.06), gold)
	box_at(top + Vector3(0, 0.42, 0), Vector3(0.3, 0.05, 0.05), gold)


## A lumpy low-poly ball (tree crown, haystack top). squash flattens it.
func blob(c: Vector3, r: float, col: Color, seed_v: int, squash := 1.0, rings := 4, seg := 7) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var pts: Array = []
	for i in range(rings + 1):
		var row: Array = []
		var th := PI * i / rings
		for j in range(seg):
			var ph := TAU * j / seg + (0.3 if i % 2 == 1 else 0.0)
			var k := rng.randf_range(0.85, 1.12) if i > 0 and i < rings else 1.0
			row.append(c + Vector3(sin(th) * cos(ph) * r * k, cos(th) * r * squash * k, sin(th) * sin(ph) * r * k))
		pts.append(row)
	for i in range(rings):
		for j in range(seg):
			var a: Vector3 = pts[i][j]
			var b: Vector3 = pts[i][(j + 1) % seg]
			var cc: Vector3 = pts[i + 1][(j + 1) % seg]
			var d: Vector3 = pts[i + 1][j]
			var mid := (a + b + cc + d) * 0.25
			var shade := col.lightened(0.1 * (1.0 - float(i) / rings)).darkened(rng.randf() * 0.08)
			quad_o(a, b, cc, d, mid - c, shade)


func to_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if verts.is_empty():
		return mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
