class_name Foxholes
extends Node3D
## The holes the soldiers dig for themselves. The ground grid (1 to 3 m) is far too coarse for a
## hole one man wide, so each is a small mesh of its own: a pit, with the earth thrown up round it,
## highest towards the enemy. The ground shader leaves the pit open, terrain.height_at() knows its
## shape (feet, bodies) and the bank of earth is solid (bullets, sight, cover map).

const SECS := 45.0        # one man, from grass to finished
const FLOOR_R := 0.36     # metres from the middle: flat floor, foot of the bank, crest, end of it
const RIM_R := 0.56
const CREST_R := 0.70
const TOE_R := 1.04       # beyond it only scattered crumbs
const OUT_R := 1.16
const DEPTH := 0.30       # shallow enough that a crouching man still sees over the ground
const FRONT := 0.44       # height of the bank towards the enemy, at the sides and behind
const SIDE := 0.35
const BACK := 0.12
const APART := 1.9        # between the middles of two holes
const SPOKES := 36


class Hole:
	var pos := Vector3.ZERO    # middle, at the height of the untouched ground
	var face := Vector3.RIGHT  # towards the enemy
	var done := 0.0            # 0..1
	var by = null              # who is digging it
	var drawn := -1.0
	var solid := -1.0
	var mi: MeshInstance3D = null
	var body: StaticBody3D = null
	var wobble := 0.0


var battle
var holes: Array = []
var _dirty := false  # the ground has to open or close somewhere
var _todo: Array = []  # to be drawn, one a frame
static var _mat: ShaderMaterial = null


func setup(b) -> void:
	battle = b
	name = "Foxholes"


## The hole this point lies in, or null.
func at(p: Vector3, r := RIM_R):
	for h in battle.terrain.dug.get(_key(p.x, p.z), []):
		if Vector2(h.pos.x - p.x, h.pos.z - p.z).length() < r:
			return h
	return null


static func _key(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x * 0.5), floori(z * 0.5))


## A spot for a hole near p: the middle of a free cell of open ground. INF when there is none.
func spot_near(p: Vector3, who) -> Vector3:
	var g = battle.grid
	var c: Vector2i = g.world_to_cell(p)
	var best := Vector3.INF
	var best_d := INF
	var r := 4
	for dx in range(-r, r + 1):
		for dy in range(-r, r + 1):
			var q := c + Vector2i(dx, dy)
			if not g.in_bounds(q):
				continue
			var w: Vector3 = g.cell_to_world(q)
			var d := Vector2(w.x - p.x, w.z - p.z).length()
			if d < best_d and d < 5.5 and _free(q, w, who):
				best_d = d
				best = w
	return best


func _free(q: Vector2i, w: Vector3, who) -> bool:
	var g = battle.grid
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			var n := q + Vector2i(dx, dy)
			if not g.in_bounds(n) or not g.is_walkable(n) or g.is_vault(n):
				return false
	for h in holes:
		if Vector2(h.pos.x - w.x, h.pos.z - w.z).length() < APART:
			# Somebody's unfinished work may be taken over.
			return h.pos.distance_to(Vector3(w.x, h.pos.y, w.z)) < 0.1 and h.done < 1.0 and (h.by == who or not _works(h))
	if battle.terrain.zone_at(w.x, w.z) == "swamp" or battle.terrain.slope_at(w.x, w.z) > 0.6:
		return false
	if "river" in battle and battle.river != null and String(battle.river.water_state_at(w.x, w.z)) not in ["", "none", "dry"]:
		return false
	if battle.structures != null and battle.structures.building_at(w) != null:
		return false
	return true


func _works(h: Hole) -> bool:
	return h.by != null and is_instance_valid(h.by) and h.by.is_active() and h.by.hole == h


## Marks the spot; nothing to see yet.
func begin(w: Vector3, face: Vector3, who) -> Hole:
	for h in holes:
		if Vector2(h.pos.x - w.x, h.pos.z - w.z).length() < 0.1:
			h.by = who
			return h
	var h := Hole.new()
	h.pos = Vector3(w.x, battle.terrain.base_at(w.x, w.z), w.z)
	h.face = Vector3(face.x, 0.0, face.z).normalized()
	h.by = who
	h.wobble = fposmod(w.x * 3.7 + w.z * 5.3, TAU)
	holes.append(h)
	for x in [-1.0, 0.0, 1.0]:
		for z in [-1.0, 0.0, 1.0]:
			var k := _key(w.x + x * OUT_R, w.z + z * OUT_R)
			if not battle.terrain.dug.has(k):
				battle.terrain.dug[k] = []
			if not battle.terrain.dug[k].has(h):
				battle.terrain.dug[k].append(h)
	return h


## Spadework: share of the whole job.
func dig(h: Hole, share: float) -> void:
	if h.done <= 0.0 and battle.battle_scars != null:
		battle.battle_scars.clear_plants(h.pos, OUT_R)
	h.done = minf(1.0, h.done + share)
	if (h.done - h.drawn >= 0.05 or (h.done >= 1.0 and h.drawn < 1.0)) and not _todo.has(h):
		_todo.append(h)
	if h.done - h.solid >= 0.25 or (h.done >= 1.0 and h.solid < 1.0):
		_harden(h)


## Holes that were here before the battle: drawn at once, the queue stands still until it starts.
func finish_all() -> void:
	while not _todo.is_empty():
		_draw(_todo.pop_front())
	if battle.terrain.material != null:
		_dirty = false
		_open_ground()


func leave(h: Hole) -> void:
	h.by = null
	if h.done < 0.05:
		_remove(h)


## How far the ground is below (-) or above (+) its old height, d metres from the middle.
static func shape(h: Hole, x: float, z: float) -> float:
	var v := Vector2(x - h.pos.x, z - h.pos.z)
	var d := v.length()
	if d >= OUT_R:
		return 0.0
	var ahead := 0.0
	if d > 0.01:
		ahead = v.dot(Vector2(h.face.x, h.face.z)) / d
	var bank := lerpf(SIDE, FRONT, smoothstep(0.1, 0.8, ahead)) if ahead > 0.0 else lerpf(SIDE, BACK, smoothstep(0.15, 0.85, -ahead))
	var ang := atan2(v.y, v.x)
	bank *= (1.0 + 0.05 * sin(ang * 5.0 + h.wobble) + 0.03 * sin(ang * 9.0 - h.wobble)) * (1.0 - pow(1.0 - h.done, 2.4))
	var down := -DEPTH * h.done
	if d < FLOOR_R:
		return down
	if d < RIM_R:
		return lerpf(down, bank * 0.72, smoothstep(0.0, 1.0, (d - FLOOR_R) / (RIM_R - FLOOR_R)))
	if d < CREST_R:
		return lerpf(bank * 0.72, bank, sin((d - RIM_R) / (CREST_R - RIM_R) * PI * 0.5))
	return bank * (1.0 - smoothstep(0.0, 1.0, minf(1.0, (d - CREST_R) / (TOE_R - CREST_R))))


var _index := PackedInt32Array()


## One ring of points round the hole, from its middle.
func _ring(h: Hole, r: float, lumpy: bool) -> PackedVector3Array:
	var row := PackedVector3Array()
	row.resize(SPOKES)
	for i in range(SPOKES):
		var a := i * TAU / SPOKES
		var x: float = h.pos.x + cos(a) * r
		var z: float = h.pos.z + sin(a) * r
		var y: float = battle.terrain.base_at(x, z) + shape(h, x, z) - h.pos.y
		if r >= TOE_R:
			y += 0.015 if r < OUT_R else 0.005
		elif r > 0.1 and lumpy:
			y += (fposmod(sin(x * 127.1 + z * 311.7) * 43758.5, 1.0) - 0.5) * (0.10 if r > FLOOR_R else 0.03) * minf(1.0, h.done * 3.0) + 0.015  # clods
		row[i] = Vector3(x - h.pos.x, y, z - h.pos.z)
	return row


## Damp earth below, dry on the bank.
static func _shade(r: float, h: Hole) -> Color:
	if r <= FLOOR_R:
		return Color(0.62, 0.58, 0.54).lerp(Color(0.9, 0.87, 0.82), 1.0 - h.done)
	if r < CREST_R:
		return Color(0.8, 0.77, 0.72)
	return Color(1.0, 0.97, 0.92, 1.0 - smoothstep(TOE_R - 0.08, OUT_R, r))


const RINGS := [0.001, 0.2, FLOOR_R, 0.42, 0.49, RIM_R, 0.63, CREST_R, 0.76, 0.83, 0.92, TOE_R, OUT_R]


func _draw(h: Hole) -> void:
	h.drawn = h.done
	if h.mi == null:
		h.mi = MeshInstance3D.new()
		h.mi.material_override = _earth()
		h.mi.visibility_range_end = 260.0
		h.mi.mesh = ArrayMesh.new()
		add_child(h.mi)
		h.mi.global_position = h.pos
		_dirty = true
	var nr := RINGS.size()
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var nm := PackedVector3Array()
	v.resize(nr * SPOKES)
	c.resize(nr * SPOKES)
	nm.resize(nr * SPOKES)
	for k in range(nr):
		var row := _ring(h, RINGS[k], true)
		var col := _shade(RINGS[k], h)
		for i in range(SPOKES):
			v[k * SPOKES + i] = row[i]
			c[k * SPOKES + i] = col
	for k in range(nr):
		var up := maxi(k - 1, 0) * SPOKES
		var dn := mini(k + 1, nr - 1) * SPOKES
		for i in range(SPOKES):
			var out := v[dn + i] - v[up + i]
			var side := v[k * SPOKES + (i + 1) % SPOKES] - v[k * SPOKES + (i + SPOKES - 1) % SPOKES]
			nm[k * SPOKES + i] = side.cross(out).normalized() if k > 0 else Vector3.UP
	if _index.is_empty():
		for k in range(nr - 1):
			for i in range(SPOKES):
				var a := k * SPOKES + i
				var b := k * SPOKES + (i + 1) % SPOKES
				_index.append_array([a, a + SPOKES, b + SPOKES, a, b + SPOKES, b])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nm
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = _index
	(h.mi.mesh as ArrayMesh).clear_surfaces()
	(h.mi.mesh as ArrayMesh).add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)


## The bank as something bullets stop in, and the cover it gives.
func _harden(h: Hole) -> void:
	h.solid = h.done
	if h.body == null:
		h.body = StaticBody3D.new()
		h.body.collision_layer = 1
		h.body.collision_mask = 0
		h.body.add_child(CollisionShape3D.new())
		add_child(h.body)
		h.body.global_position = h.pos
	var f := PackedVector3Array()
	var was := PackedVector3Array()
	for r in [0.46, RIM_R, CREST_R, 0.86, TOE_R]:
		var row := _ring(h, r, false)
		for i in range(0, SPOKES if not was.is_empty() else 0, 2):
			var j := (i + 2) % SPOKES
			f.append_array([was[i], row[i], row[j], was[i], row[j], was[j]])
		was = row
	var shape3 := ConcavePolygonShape3D.new()
	shape3.backface_collision = true
	shape3.set_faces(f)
	(h.body.get_child(0) as CollisionShape3D).shape = shape3
	battle.structures.queue_cover(h.pos, 2.0)


func _remove(h: Hole) -> void:
	holes.erase(h)
	_todo.erase(h)
	for k in battle.terrain.dug.keys():
		battle.terrain.dug[k].erase(h)
		if battle.terrain.dug[k].is_empty():
			battle.terrain.dug.erase(k)
	if h.mi != null:
		h.mi.queue_free()
	if h.body != null:
		h.body.queue_free()
		battle.structures.queue_cover(h.pos, 2.0)
	if h.by != null and is_instance_valid(h.by) and h.by.hole == h:
		h.by.stop_digging()
	_dirty = true


func clear() -> void:
	for h in holes.duplicate():
		_remove(h)


## A shell on top of it fills it in; one close by only shifts the ground under it.
func blast(p: Vector3, power: float, crater_r: float) -> void:
	for h in holes.duplicate():
		var d := Vector2(h.pos.x - p.x, h.pos.z - p.z).length()
		if power >= 150.0 and d < maxf(1.0, crater_r):
			_remove(h)
		elif d < crater_r + OUT_R + 1.5 and crater_r > 0.0:
			h.pos.y = battle.terrain.base_at(h.pos.x, h.pos.z)
			if h.done <= 0.0:
				continue
			_draw(h)
			h.mi.global_position = h.pos
			if h.body != null:
				h.body.global_position = h.pos
				_harden(h)


## A tank drives over it: the bank is pressed back in.
func crush(xf: Transform3D, hl: float, hw: float) -> void:
	var inv := xf.affine_inverse()
	for h in holes.duplicate():
		if h.done <= 0.0:
			continue
		var lp: Vector3 = inv * h.pos
		if absf(lp.x) < hw + 0.3 and absf(lp.z) < hl:
			_remove(h)


func _process(_delta: float) -> void:
	if not _todo.is_empty():
		_draw(_todo.pop_front())
	if not _dirty or battle == null or battle.terrain.material == null:
		return
	_dirty = false
	_open_ground()


const PIT_R := 0.66


## Where the ground shader leaves the ground out. One look-up per pixel however many holes there
## are: half-metre squares, repeating every 128 m, each with the middle of the hole it touches.
func _open_ground() -> void:
	var img := Image.create(256, 256, false, Image.FORMAT_RGF)
	img.fill(Color(1e6, 1e6, 0.0))
	var any := false
	for h in holes:
		if h.drawn <= 0.0:
			continue
		any = true
		var c := Vector2i(floori(h.pos.x * 2.0), floori(h.pos.z * 2.0))
		for dx in range(-2, 3):
			for dz in range(-2, 3):
				var q := c + Vector2i(dx, dz)
				var near := Vector2(clampf(h.pos.x, q.x * 0.5, q.x * 0.5 + 0.5), clampf(h.pos.z, q.y * 0.5, q.y * 0.5 + 0.5))
				if near.distance_to(Vector2(h.pos.x, h.pos.z)) < PIT_R:
					img.set_pixel(posmod(q.x, 256), posmod(q.y, 256), Color(h.pos.x, h.pos.z, 0.0))
	battle.terrain.material.set_shader_parameter("pit_map", ImageTexture.create_from_image(img))
	battle.terrain.material.set_shader_parameter("has_pits", any)


static func _earth() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = EARTH
		_mat.shader = sh
		var tex := "res://assets/textures/namaqualand/sandy_gravel_02_albedo.jpg"
		if not ResourceLoader.exists(tex):
			tex = "res://assets/textures/terrain/crater_earth_albedo.png"
		_mat.set_shader_parameter("tex", load(tex))
	return _mat


## Turned earth, the same as in the craters. Its edge crumbles away over the grass.
const EARTH := """
shader_type spatial;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wpos;
varying vec3 wn;
float h21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
}
void fragment() {
	vec3 w = pow(abs(wn), vec3(3.0));
	w /= w.x + w.y + w.z;
	vec3 c = vec3(0.0);
	c += texture(tex, wpos.zy * 0.55).rgb * w.x;
	c += texture(tex, wpos.xz * 0.55).rgb * w.y;
	c += texture(tex, wpos.xy * 0.55).rgb * w.z;
	float clod = dot(texture(tex, wpos.xz * 1.9).rgb, vec3(0.33));
	float crumb = 0.6 * vnoise(wpos.xz * 9.0) + 0.4 * vnoise(wpos.xz * 31.0);
	if (COLOR.a < 0.98 && COLOR.a < 0.1 + crumb * 0.8) {
		discard;
	}
	float g = dot(c, vec3(0.33));
	c = mix(vec3(g), c, 0.5) * vec3(0.80, 0.74, 0.66) * (0.35 + 1.5 * clod);
	// Lumps, seen by the light on them.
	float e = 0.03;
	float cx = dot(texture(tex, (wpos.xz + vec2(e, 0.0)) * 1.9).rgb, vec3(0.33));
	float cz = dot(texture(tex, (wpos.xz + vec2(0.0, e)) * 1.9).rgb, vec3(0.33));
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(clod - cx, 0.0, clod - cz, 0.0)).xyz * 2.2);
	ALBEDO = c * COLOR.rgb;
	EMISSION = ALBEDO * 0.20;  // sky light that reaches the bottom
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
"""
