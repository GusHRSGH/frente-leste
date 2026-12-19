class_name ForestBuild
extends RefCounted
## The Belarusian forest: pines with their orange upper bark, dark spruces skirted to the
## ground, white birches, thickets of young firs, windfall, stumps, ferns, a bog with
## reeds and dead snags, and the brook in its hollow.
## Every big tree is a piece of the Structures manager: its trunk stops bullets and gives
## cover, a heavy shell brings it down, and the fallen log is cover in turn. Trees are
## grouped in 16 m squares, one Building each, so a felled tree only redraws its square.
## Crowns go in the canopy layer, which opens up round the camera.
## The western half is planted and mirrored, like the rest of the map.

const CHUNK := 16.0
const BARK_PINE := Color(0.36, 0.25, 0.18)
const BARK_PINE_UP := Color(0.52, 0.34, 0.22)
const BARK_SPRUCE := Color(0.27, 0.22, 0.18)
const BARK_BIRCH := Color(0.86, 0.85, 0.8)
const NEEDLE_PINE := Color(0.18, 0.27, 0.13)
const NEEDLE_SPRUCE := Color(0.1, 0.18, 0.1)
const LEAF_BIRCH := Color(0.3, 0.42, 0.17)
const DEAD := Color(0.4, 0.37, 0.33)

var mgr: Structures
var terrain
var grid
var rng := RandomNumberGenerator.new()
var trees_made := 0
var _chunks := {}
var _roads: Array = []


func build(structures: Structures, ground, nav, layout: Dictionary, seed_v: int) -> void:
	mgr = structures
	terrain = ground
	grid = nav
	rng = WorldSeed.new(seed_v).sub("vegetation")
	mgr.has_trees = true
	for r in terrain.ROADS:
		_roads.append(r.grow(3.5))
	var half: float = terrain.HALF
	var spacing := float(layout.get("tree_spacing", 4.5))
	# Organic density noise for natural clusters, glades and irregular forest borders.
	var clump := FastNoiseLite.new()
	clump.seed = WorldSeed.new(seed_v).sub_seed("forest_clump")
	clump.frequency = 0.028
	var edge_n := FastNoiseLite.new()
	edge_n.seed = WorldSeed.new(seed_v).sub_seed("forest_edge")
	edge_n.frequency = 0.055
	var x := -half + 2.0
	while x < -0.6:
		var z := -half + 2.0
		while z < half - 2.0:
			var tx := floorf(x + rng.randf_range(0.0, spacing * 0.85)) + 0.5
			var tz := floorf(z + rng.randf_range(0.0, spacing * 0.85)) + 0.5
			var density := 0.5 + 0.5 * clump.get_noise_2d(tx, tz)
			var keep_prob := clampf(0.45 + density * 0.65, 0.25, 0.96)
			if tx < -0.6 and rng.randf() < keep_prob and _free(tx, tz, 1.5) and _free(-tx, tz, 1.5):
				var zone: String = terrain.zone_at(tx, tz)
				var is_edge := edge_n.get_noise_2d(tx, tz) > 0.35
				var kind := _species(zone, is_edge)
				var s := rng.randi()
				var h := rng.randf_range(0.75, 1.25)
				_tree(tx, tz, kind, s, h)
				_tree(-tx, tz, kind, s ^ 0x5f37, clampf(h + rng.randf_range(-0.08, 0.08), 0.72, 1.28))
			z += spacing
		x += spacing
	# Young firs filling the thickets (visual: the thicket itself is what hides men).
	for t in terrain.THICKETS:
		var c: Vector2 = t[0]
		if c.x > 0.0:
			continue
		var r: float = t[1]
		for k in range(int(r * r * 0.35)):
			var a := rng.randf() * TAU
			var d := sqrt(rng.randf()) * r
			var p := c + Vector2(cos(a), sin(a)) * d
			if p.x < -0.6 and _ground_ok(p.x, p.y) and _ground_ok(-p.x, p.y):
				var hh := rng.randf_range(1.6, 3.6)
				var s2 := rng.randi()
				_sapling(p.x, p.y, hh, s2)
				_sapling(-p.x, p.y, hh, s2)
	_windfall(half)
	_undergrowth(half)
	_swamps()
	if layout.get("brook", false):
		_brook()
	for b in _chunks.values():
		b.rebuild()


func _species(zone: String, is_edge: bool = false) -> String:
	var r := rng.randf()
	if zone == "thicket":
		return "spruce" if r < 0.72 else "birch"
	if is_edge:
		return "birch" if r < 0.52 else ("pine" if r < 0.82 else "spruce")
	if r < 0.52:
		return "pine"
	return "spruce" if r < 0.78 else "birch"


func _ground_ok(x: float, z: float) -> bool:
	var half: float = terrain.HALF
	if absf(x) > half - 2.0 or absf(z) > half - 2.0:
		return false
	if terrain.zone_map != null and terrain.zone_map.is_protected_corridor(x, z):
		return false
	var zone: String = terrain.zone_at(x, z)
	if zone != "wood" and zone != "thicket":
		return false
	if terrain.slope_at(x, z) > 0.7 or terrain._in_trench(x, z):
		return false
	for r in _roads:
		if r.has_point(Vector2(x, z)):
			return false
	return true


## Is there room for a tree here (forest ground, nothing built within `room` metres)?
func _free(x: float, z: float, room: float) -> bool:
	if not _ground_ok(x, z):
		return false
	var c: Vector2i = grid.world_to_cell(Vector3(x, 0, z))
	if not grid.is_walkable(c) or grid.is_vault(c):
		return false
	return mgr.pieces_near(Vector3(x, terrain.height_at(x, z) + 1.0, z), room).is_empty()


func _chunk(x: float, z: float) -> Building:
	var k := Vector2i(floori(x / CHUNK), floori(z / CHUNK))
	if not _chunks.has(k):
		var cx := (k.x + 0.5) * CHUNK
		var cz := (k.y + 0.5) * CHUNK
		_chunks[k] = mgr.new_building("forest", Vector3(cx, terrain.height_at(cx, cz), cz))
	return _chunks[k]


# ---------------------------------------------------------------- trees

func _tree(x: float, z: float, kind: String, seed_v: int, scale: float) -> void:
	var b := _chunk(x, z)
	var gy: float = terrain.height_at(x, z)
	var p := Vector3(x, gy - 0.2, z)
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	var h := 0.0
	var rad := 0.0
	var bark := BARK_PINE
	var crown := NEEDLE_PINE
	match kind:
		"pine":
			h = r.randf_range(12.0, 17.0) * scale
			rad = r.randf_range(0.2, 0.28)
			crown = NEEDLE_PINE.lerp(Color(0.22, 0.29, 0.14), r.randf())
		"spruce":
			h = r.randf_range(10.0, 15.0) * scale
			rad = r.randf_range(0.18, 0.25)
			bark = BARK_SPRUCE
			crown = NEEDLE_SPRUCE.lerp(Color(0.13, 0.21, 0.12), r.randf())
		_:
			h = r.randf_range(9.0, 13.0) * scale
			rad = r.randf_range(0.13, 0.19)
			bark = BARK_BIRCH
			crown = LEAF_BIRCH.lerp(Color(0.36, 0.46, 0.2), r.randf())
	var i := b.add_piece(Vector3(x, gy + 1.3, z), Vector3(rad * 2.0 + 0.1, 2.6, rad * 2.0 + 0.1), kind, {"nav": "block", "col": bark})
	b.pieces[i]["tree"] = {"h": h, "r": rad, "bark": bark, "crown": crown}
	trees_made += 1
	var lean := Vector3(r.randf_range(-0.03, 0.03), 1.0, r.randf_range(-0.03, 0.03)).normalized()
	match kind:
		"pine":
			# Grey-brown below, the pine's orange bark up where the crown starts.
			b.add_op(func(g): g.cyl(p, rad, h * 0.45, bark, 5, rad * 0.8), i, 1)
			var up := p + lean * h * 0.45
			b.add_op(func(g): g.cyl(up, rad * 0.8, h * 0.45, BARK_PINE_UP, 5, rad * 0.35), i, 1)
			var cs := r.randi()
			b.add_op(_draw_pine_crown.bind(p + lean * h, h, crown, cs), i, 1, "canopy")
			b.add_op(_draw_stubs.bind(p, lean, h * 0.55, bark.darkened(0.2), cs), i, 0)
		"spruce":
			b.add_op(func(g): g.cyl(p, rad, h * 0.9, bark, 5, rad * 0.25), i, 1)
			b.add_op(_draw_spruce_crown.bind(p, h, crown), i, 1, "canopy")
		_:
			b.add_op(func(g): g.cyl(p, rad, h * 0.8, bark, 6, rad * 0.45), i, 1)
			var ms := r.randi()
			b.add_op(_draw_birch_marks.bind(p, rad, h * 0.6, ms), i, 0)
			var cs2 := r.randi()
			b.add_op(_draw_birch_crown.bind(p + lean * h * 0.75, h, crown, cs2), i, 1, "canopy")


static func _draw_pine_crown(g: Geo, top: Vector3, h: float, col: Color, seed_v: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	# A few flattened clumps high up: pines lose their lower branches in the forest.
	var n := 3 + r.randi() % 2
	for k in range(n):
		var y := -h * r.randf_range(0.05, 0.3)
		var o := Vector3(r.randf_range(-1.0, 1.0), y, r.randf_range(-1.0, 1.0))
		g.blob(top + o, r.randf_range(1.3, 2.1), col.lightened(r.randf_range(-0.05, 0.06)), r.randi(), 0.55, 3, 6)


static func _draw_spruce_crown(g: Geo, foot: Vector3, h: float, col: Color) -> void:
	# Tiers of cones, wide near the ground and coming to a point.
	var tiers := 5
	var y0 := h * 0.12
	for k in range(tiers):
		var f := float(k) / tiers
		var rr := lerpf(2.4, 0.7, f) * (h / 13.0)
		var b := foot + Vector3(0, y0 + (h - y0) * f * 0.92, 0)
		var th := (h - y0) / tiers * 1.7
		g.cyl(b, rr, th, col.lightened(0.03 * k), 7, 0.0)


static func _draw_birch_crown(g: Geo, top: Vector3, h: float, col: Color, seed_v: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	for k in range(2):
		var o := Vector3(r.randf_range(-0.7, 0.7), r.randf_range(-1.5, 0.8), r.randf_range(-0.7, 0.7))
		g.blob(top + o, r.randf_range(1.4, 2.0) * (h / 11.0), col.lightened(r.randf_range(-0.04, 0.08)), r.randi(), 1.1, 3, 6)


static func _draw_birch_marks(g: Geo, foot: Vector3, rad: float, h: float, seed_v: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	for k in range(7):
		var y := r.randf_range(0.3, h)
		var a := r.randf() * TAU
		var d := Vector3(cos(a), 0, sin(a))
		g.box(Transform3D(Basis(Vector3.UP, -a), foot + Vector3(0, y, 0) + d * rad * 0.92), Vector3(0.05, 0.07, rad * 1.1), Color(0.12, 0.11, 0.1))


static func _draw_stubs(g: Geo, foot: Vector3, up: Vector3, h: float, col: Color, seed_v: int) -> void:
	# Dead lower branches, snapped short.
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	for k in range(4):
		var y := r.randf_range(2.0, h)
		var a := r.randf() * TAU
		var s := foot + up * y
		g.log_between(s, s + Vector3(cos(a), r.randf_range(-0.1, 0.3), sin(a)) * r.randf_range(0.4, 0.9), 0.035, col, 4)


func _sapling(x: float, z: float, h: float, seed_v: int) -> void:
	var b := _chunk(x, z)
	var p := Vector3(x, terrain.height_at(x, z) - 0.1, z)
	var col := NEEDLE_SPRUCE.lerp(Color(0.16, 0.25, 0.12), float(seed_v % 100) / 100.0)
	b.add_op(func(g): g.cyl(p + Vector3(0, 0.25, 0), h * 0.32, h * 0.55, col, 6, 0.0); g.cyl(p + Vector3(0, h * 0.45, 0), h * 0.22, h * 0.55, col.lightened(0.04), 6, 0.0), -1, 1, "canopy")


# ---------------------------------------------------------------- floor

## Windfall: old trunks lying on the forest floor. Low cover, you climb over them.
func _windfall(half: float) -> void:
	var tries := int(half * half * 4.0 / 450.0)
	for k in range(tries):
		var x := rng.randf_range(-half + 4.0, -2.0)
		var z := rng.randf_range(-half + 4.0, half - 4.0)
		var ax := rng.randf() < 0.5
		var length := rng.randf_range(4.0, 7.0)
		var cx := floorf(x) + 0.5
		var cz := floorf(z) + 0.5
		var ok := true
		for t: float in [-0.5, 0.0, 0.5]:
			var px := cx + (t * length if ax else 0.0)
			var pz := cz + (0.0 if ax else t * length)
			if not _free(px, pz, 0.8) or not _free(-px, pz, 0.8):
				ok = false
				break
		if not ok:
			continue
		var rad := rng.randf_range(0.2, 0.32)
		var s := rng.randi()
		_log(cx, cz, ax, length, rad, s)
		_log(-cx, cz, ax, length, rad, s)


func _log(x: float, z: float, ax: bool, length: float, rad: float, seed_v: int) -> void:
	var b := _chunk(x, z)
	var gy: float = terrain.height_at(x, z)
	var c := Vector3(x, gy + rad, z)
	var size := Vector3(length if ax else rad * 2.2, rad * 2.0 + 0.15, rad * 2.2 if ax else length)
	var i := b.add_piece(c, size, "deadwood", {"nav": "vault", "soft": true, "rubble": "none", "col": DEAD})
	var dir := Vector3(1, 0, 0) if ax else Vector3(0, 0, 1)
	var a := c - dir * length * 0.5
	var e := c + dir * length * 0.5
	a.y = terrain.height_at(a.x, a.z) + rad
	e.y = terrain.height_at(e.x, e.z) + rad
	var mossy := DEAD.lerp(Color(0.25, 0.3, 0.15), float(seed_v % 100) / 160.0)
	b.add_op(func(g): g.log_between(a, e, rad, mossy, 6), i, 1)
	# The root plate, torn out of the ground and standing on edge.
	var rp := a - dir * 0.1 + Vector3(0, 0.35, 0)
	b.add_op(func(g): g.blob(rp, 0.95, Color(0.24, 0.19, 0.13), seed_v, 0.9, 3, 6), i, 0)


## Ferns, bushes, stumps and fallen branches. Only drawn up close; nothing to hide behind.
func _undergrowth(half: float) -> void:
	var g := Geo.new()
	for k: Vector2i in _chunks.keys():
		var b: Building = _chunks[k]
		if b.position.x > 0.0:
			continue
		var n := 14
		for j in range(n):
			var x := (k.x + rng.randf()) * CHUNK
			var z := (k.y + rng.randf()) * CHUNK
			if x > -0.6 or not _ground_ok(x, z):
				continue
			var what := rng.randf()
			var s := rng.randi()
			var sz := rng.randf_range(0.6, 1.2)
			for side: float in [1.0, -1.0]:
				var px := x * side
				var p := Vector3(px, terrain.height_at(px, z), z)
				var tb := _chunk(px, z)
				if what < 0.5:
					tb.add_op(_draw_fern.bind(p, sz, s), -1, 0)
				elif what < 0.75:
					tb.add_op(func(gg): gg.blob(p + Vector3(0, sz * 0.35, 0), sz * 0.7, Color(0.16, 0.23, 0.1), s, 0.65, 3, 5), -1, 0)
				elif what < 0.9:
					tb.add_op(func(gg): gg.cyl(p - Vector3(0, 0.05, 0), 0.25 * sz, 0.4, Color(0.4, 0.31, 0.22), 6, 0.22 * sz), -1, 0)
				else:
					var a := rng.randf() * TAU
					var e := p + Vector3(cos(a), 0.05, sin(a)) * 2.0 * sz
					tb.add_op(func(gg): gg.log_between(p + Vector3(0, 0.05, 0), e, 0.04, DEAD, 4), -1, 0)


static func _draw_fern(g: Geo, p: Vector3, sz: float, seed_v: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	var col := Color(0.2, 0.32, 0.12).lerp(Color(0.3, 0.36, 0.14), r.randf())
	for k in range(6):
		var a := TAU * k / 6.0 + r.randf_range(-0.3, 0.3)
		var d := Vector3(cos(a), 0, sin(a))
		var side := d.cross(Vector3.UP) * 0.12 * sz
		var tip := p + d * 0.75 * sz + Vector3(0, 0.25 * sz, 0)
		var mid := p + d * 0.4 * sz + Vector3(0, 0.4 * sz, 0)
		g.quad_o(p + Vector3(0, 0.05, 0), mid + side, tip, mid - side, Vector3.UP, col)


# ---------------------------------------------------------------- water

## The bog: dark pools, tussocks, reeds and the grey snags of drowned birches.
func _swamps() -> void:
	for si in range(terrain.SWAMPS.size()):
		var s: Array = terrain.SWAMPS[si]
		var c: Vector2 = s[0]
		var r: float = s[1]
		var b := mgr.new_building("swamp", Vector3(c.x, terrain.height_at(c.x, c.y), c.y))
		# Still black water at one level: the tussocks stand out of it.
		var level: float = terrain.swamp_level(si)
		var wg := Geo.new()
		var water := Color(0.17, 0.2, 0.16)
		var wr := r - 6.5
		var seg := 48
		var wc := Vector3(c.x, level, c.y)
		for k in range(seg):
			var a0 := TAU * k / seg
			var a1 := TAU * (k + 1) / seg
			wg.tri_o(wc, wc + Vector3(cos(a1), 0, sin(a1)) * wr, wc + Vector3(cos(a0), 0, sin(a0)) * wr, water, water, water, Vector3.UP)
		_water_mesh(wg, 0.06)
		# The corduroy track (gat'): logs laid side by side across the bog.
		for rr in terrain.ROADS:
			var rect: Rect2 = rr
			if rect.size.x > 5.0 or absf(rect.get_center().x - c.x) > r:
				continue
			var z0 := maxf(rect.position.y, c.y - r - 3.0)
			var z1 := minf(rect.end.y, c.y + r + 3.0)
			var zz := z0
			while zz < z1:
				var ly := maxf(terrain.height_at(rect.get_center().x, zz), level) + 0.12
				var la := Vector3(rect.position.x - 0.3, ly, zz)
				var lb := Vector3(rect.end.x + 0.3 + rng.randf_range(-0.2, 0.3), ly, zz + rng.randf_range(-0.05, 0.05))
				var lc := DEAD.lerp(Color(0.33, 0.27, 0.2), rng.randf())
				b.add_op(func(g): g.log_between(la, lb, 0.13, lc, 5), -1, 1)
				zz += 0.3
		for k in range(int(r * 3.0)):
			var a := rng.randf() * TAU
			var d := sqrt(rng.randf()) * r
			var p := c + Vector2(cos(a), sin(a)) * d
			var gp := Vector3(p.x, terrain.height_at(p.x, p.y), p.y)
			var s2 := rng.randi()
			if rng.randf() < 0.5:
				b.add_op(_draw_reeds.bind(gp, s2), -1, 0)
			else:
				b.add_op(func(g): g.blob(gp + Vector3(0, 0.1, 0), 0.45, Color(0.24, 0.26, 0.12), s2, 0.6, 3, 5), -1, 0)
		for k in range(int(r / 4.0)):
			var a := rng.randf() * TAU
			var d := sqrt(rng.randf()) * (r - 2.0)
			var p := c + Vector2(cos(a), sin(a)) * d
			var gp := Vector3(p.x, terrain.height_at(p.x, p.y) - 0.2, p.y)
			var hh := rng.randf_range(2.0, 5.5)
			var tilt := Basis(Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized(), rng.randf_range(0.0, 0.25))
			b.add_op(func(g): g.cyl(gp, 0.13, hh, DEAD.lerp(BARK_BIRCH, 0.3), 5, 0.05, tilt), -1, 1)


static func _draw_reeds(g: Geo, p: Vector3, seed_v: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	for k in range(7):
		var o := Vector3(r.randf_range(-0.4, 0.4), 0, r.randf_range(-0.4, 0.4))
		var h := r.randf_range(1.0, 1.8)
		var top := p + o + Vector3(r.randf_range(-0.15, 0.15), h, r.randf_range(-0.15, 0.15))
		g.log_between(p + o, top, 0.015, Color(0.38, 0.38, 0.2).lerp(Color(0.5, 0.45, 0.28), r.randf()), 3)
		if r.randf() < 0.4:
			g.box_at(top - Vector3(0, 0.12, 0), Vector3(0.05, 0.2, 0.05), Color(0.3, 0.2, 0.12))


## The brook: a ribbon of dark water along the bottom of its hollow.
func _brook() -> void:
	var pts: Array = terrain.RAVINE
	if pts.size() < 2:
		return
	var g := Geo.new()
	var water := Color(0.1, 0.14, 0.15)
	var prev_l := Vector3.ZERO
	var prev_r := Vector3.ZERO
	var first := true
	for i in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var bpt: Vector2 = pts[i + 1]
		var n := int(a.distance_to(bpt) / 2.0)
		for k in range(n + 1):
			var q := a.lerp(bpt, float(k) / n)
			var dir := (bpt - a).normalized()
			var side := Vector2(-dir.y, dir.x) * 1.8
			var y: float = terrain.height_at(q.x, q.y) + 0.12
			var l := Vector3(q.x + side.x, y, q.y + side.y)
			var r := Vector3(q.x - side.x, y, q.y - side.y)
			if not first:
				g.quad_o(prev_l, l, r, prev_r, Vector3.UP, water)
			prev_l = l
			prev_r = r
			first = false
	_water_mesh(g, 0.08)


func _water_mesh(g: Geo, rough: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = g.to_mesh()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = rough
	m.metallic = 0.3
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mgr.add_child(mi)
