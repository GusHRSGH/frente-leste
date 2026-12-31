class_name BattleScars
extends Node
## Persistent battlefield scars manager:
## - 512x512 RGBA8 splatmap directly sampled by TERRAIN_SHADER (zero floating decals, zero extra draw calls):
##     R = churned earth / crater walls & irregular radial dirt splash
##     G = scorched dark crater core & shrapnel gashes
##     B = parallel vehicle wheel/track ruts (interrupted automatically when new craters hit!)
##     A = organic blood pools (dark burgundy)
## - Secondary 512x512 R8 wetness map for fresh->dried blood specular transition
## - Real-time heightmap excavation + local normal/chunk/collision rebuild on Terrain
## - Ring buffers for craters & blood pools to keep frame time flat during heavy bombardments

var terrain = null
var _half := 150.0
var _res := BattleScarsConfig.SPLAT_RES
var _splat_img: Image
var _splat_tex: ImageTexture
var _wet_img: Image
var _wet_tex: ImageTexture
var _dirty := false
var _wet_dirty := false
var _noise := FastNoiseLite.new()

# Ring buffers
var _crater_log: Array = []
var _blood_pools: Array = []  # Array of {x, z, r, age, dried}
var _blood_ring_idx := 0
var _dry_acc := 0.0
var _since := 0.0


func setup(terr) -> void:
	terrain = terr
	_half = float(terr.HALF)
	if _half > 300.0:
		_res = BattleScarsConfig.SPLAT_RES * 4  # crisp ~0.37m/px twin separated tank tracks on 760m+ maps!
	elif _half > 220.0:
		_res = BattleScarsConfig.SPLAT_RES * 4
	else:
		_res = BattleScarsConfig.SPLAT_RES * 2
	_noise.seed = 194177
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_noise.frequency = 0.22

	_splat_img = Image.create(_res, _res, false, Image.FORMAT_RGBA8)
	_splat_img.fill(Color(0.0, 0.0, 0.0, 0.0))
	_splat_tex = ImageTexture.create_from_image(_splat_img)

	_wet_img = Image.create(_res, _res, false, Image.FORMAT_R8)
	_wet_img.fill(Color(0.0, 0.0, 0.0, 1.0))
	_wet_tex = ImageTexture.create_from_image(_wet_img)

	# Bind persistent textures directly to terrain shader AND winter 3D snowbanks
	if terrain.material is ShaderMaterial:
		var sm: ShaderMaterial = terrain.material
		sm.set_shader_parameter("tex_scars", _splat_tex)
		sm.set_shader_parameter("tex_blood_wet", _wet_tex)
		sm.set_shader_parameter("map_half", _half)
	if "snowbank_mat" in terrain and terrain.snowbank_mat != null:
		terrain.snowbank_mat.set_shader_parameter("tex_scars", _splat_tex)
		terrain.snowbank_mat.set_shader_parameter("has_scars", true)
		terrain.snowbank_mat.set_shader_parameter("map_half", _half)

	# Paint pre-generated terrain craters into the context-aware splatmap (pure rural earth in open fields)
	if "craters" in terrain:
		for cr in terrain.craters:
			var cp: Vector2 = cr[0]
			var cr_r: float = float(cr[1])
			_paint_crater_splat(Vector3(cp.x, 0.0, cp.y), cr_r, 0.0, 0.0, 3)

	_splat_tex.update(_splat_img)
	_dirty = false


func _process(delta: float) -> void:
	# Gradually dry fresh blood pools (reduces wet gloss & darkens tone)
	if not _blood_pools.is_empty():
		_dry_acc += delta
		if _dry_acc >= 0.6:
			var step_dt := _dry_acc
			_dry_acc = 0.0
			for bp in _blood_pools:
				if not bool(bp["dried"]):
					bp["age"] = float(bp["age"]) + step_dt
					var wet := clampf(1.0 - float(bp["age"]) / BattleScarsConfig.BLOOD_DRY_TIME_S, 0.0, 1.0)
					_paint_blood_wetness(float(bp["x"]), float(bp["z"]), float(bp["r"]), wet)
					if wet <= 0.01:
						bp["dried"] = true

	_since += delta
	if _dirty and _since > 0.12:  # the whole picture goes to the card: not with every link a track lays
		_since = 0.0
		_splat_tex.update(_splat_img)
		_dirty = false
	if _wet_dirty:
		_wet_tex.update(_wet_img)
		_wet_dirty = false


## Excavates real heightmap crater + raised irregular rim + radial dirt splash + shrapnel gashes,
## recalculating local terrain normals and interrupting any existing vehicle tracks underneath.
func stamp_crater(world_pos: Vector3, caliber: String = "artillery", custom_radius := -1.0) -> void:
	if terrain == null:
		return
	_empty_pools(world_pos, custom_radius if custom_radius > 0.0 else 2.0)
	var spec: Dictionary = BattleScarsConfig.CALIBERS.get(caliber, BattleScarsConfig.CALIBERS["mortar"])
	var rad: float = custom_radius if custom_radius > 0.0 else float(spec["radius"])
	var depth: float = float(spec["depth"]) * (rad / maxf(0.5, float(spec["radius"])))
	var rim: float = float(spec["rim"])
	var n_shrapnel: int = int(spec["shrapnel"])

	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(world_pos.x * 73.1 + world_pos.z * 139.7) * 100.0) + _crater_log.size() * 31
	var phase := rng.randf_range(0.0, TAU)

	# 1. Real 3D Heightmap excavation + irregular raised rim + local chunk/normal/collision update
	terrain.deform_crater(world_pos.x, world_pos.z, rad, depth, rim, phase)

	# 2. Compute contextual urban rubble proximity (0.0 in open field, >0 ONLY near buildings/walls!)
	var urban_w := _compute_urban_rubble_weight(world_pos, rad)
	_paint_crater_splat(world_pos, rad, phase, urban_w, n_shrapnel)

	# 3. Immediately clear any wheat/grass/sunflower instances inside the crater & rim (+0.85m)
	_clear_vegetation_in_radius(world_pos, rad + 0.85)

	_crater_log.append(Vector3(world_pos.x, world_pos.z, rad))
	if _crater_log.size() > BattleScarsConfig.MAX_CRATERS:
		_crater_log.pop_front()
	if _splat_tex != null:
		_splat_tex.update(_splat_img)
		_dirty = false
	else:
		_dirty = true


## Rain and ground water standing in the older holes, as a small map of its own that the ground's shader
## reads (1 px = about half a metre). A new shell in the same place empties the hole.
var _pools: Array = []  # [place, radius]
var _pool_img: Image
var _pool_tex: ImageTexture


func add_pool(p: Vector3, rad: float) -> void:
	_pools.append([p, rad * 0.62])


func finish_pools() -> void:
	if _pools.is_empty() or not terrain.material is ShaderMaterial:
		return
	_pool_img = Image.create(2048, 2048, false, Image.FORMAT_R8)
	for w in _pools:
		_wet(w[0], w[1], false)
	_pool_tex = ImageTexture.create_from_image(_pool_img)
	(terrain.material as ShaderMaterial).set_shader_parameter("tex_pools", _pool_tex)


func _wet(p: Vector3, rad: float, dry: bool) -> void:
	var k := 2048.0 / (_half * 2.0)
	var c := Vector2(p.x + _half, p.z + _half) * k
	var reach := (rad + 1.2) * k
	for y in range(maxi(0, int(c.y - reach)), mini(2047, int(c.y + reach) + 1) + 1):
		for x in range(maxi(0, int(c.x - reach)), mini(2047, int(c.x + reach) + 1) + 1):
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c) / k
			var v := clampf(0.5 + (rad - d) / 2.4, 0.0, 1.0)
			_pool_img.set_pixel(x, y, Color(0.0 if dry else maxf(v, _pool_img.get_pixel(x, y).r), 0.0, 0.0))


func _empty_pools(p: Vector3, rad: float) -> void:
	if _pool_tex == null:
		return
	for i in range(_pools.size() - 1, -1, -1):
		var w: Array = _pools[i]
		if Vector2(p.x - w[0].x, p.z - w[0].z).length() < rad + w[1] * 0.8:
			_wet(w[0], w[1], true)
			_pools.remove_at(i)
			_pool_tex.update(_pool_img)


## Only the burnt, broken earth of a burst: the hole itself is dug by Structures.crater().
func burn_ground(p: Vector3, rad: float) -> void:
	_empty_pools(p, rad)
	_paint_crater_splat(p, rad, randf() * TAU, _compute_urban_rubble_weight(p, rad), 4)
	_clear_vegetation_in_radius(p, rad * 0.9)
	_dirty = true


func _compute_urban_rubble_weight(world_pos: Vector3, rad: float) -> float:
	var par := get_parent()
	if par == null:
		return 0.0
	var pt := Vector2(world_pos.x, world_pos.z)
	var best_w := 0.0
	var check_r := rad + 3.2
	# Check Structures buildings & wall pieces
	if "structures" in par and par.structures != null and "buildings" in par.structures:
		for b in par.structures.buildings:
			if b.footprint.size != Vector2.ZERO:
				var expanded: Rect2 = b.footprint.grow(check_r)
				if expanded.has_point(pt):
					var d := _dist_point_rect(pt, b.footprint)
					var w := clampf(1.0 - d / maxf(0.5, check_r), 0.0, 1.0)
					best_w = maxf(best_w, w)
			for pc in b.pieces:
				var pk: String = str(pc.get("kind", ""))
				if pk in ["clay", "log", "brick", "stone", "stove", "rubble", "roof"]:
					var c: Vector3 = pc["c"]
					var d2 := pt.distance_to(Vector2(c.x, c.z))
					if d2 < check_r:
						best_w = maxf(best_w, clampf(1.0 - d2 / check_r, 0.0, 1.0))
	# Also check static village buildings (StaticBody3D walls/houses under Village node)
	var vil := par.get_node_or_null("Village")
	if vil != null:
		for ch in vil.get_children():
			if ch is StaticBody3D:
				var sb := ch as StaticBody3D
				var d3 := pt.distance_to(Vector2(sb.global_position.x, sb.global_position.z))
				if d3 < check_r + 1.5:
					best_w = maxf(best_w, clampf(1.0 - maxf(0.0, d3 - 1.5) / check_r, 0.0, 1.0))
	return clampf(best_w, 0.0, 0.95)


func _dist_point_rect(p: Vector2, r: Rect2) -> float:
	var dx := maxf(r.position.x - p.x, maxf(0.0, p.x - r.end.x))
	var dy := maxf(r.position.y - p.y, maxf(0.0, p.y - r.end.y))
	return sqrt(dx * dx + dy * dy)


func _paint_crater_splat(world_pos: Vector3, rad: float, phase: float, urban_w: float, n_shrapnel: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(world_pos.x * 73.1 + world_pos.z * 139.7) * 100.0) + _crater_log.size() * 31
	var splash_r := rad * maxf(2.05, BattleScarsConfig.CRATER_SPLASH_MULT)
	var px_per_m := float(_res) / (_half * 2.0)
	var cx := int(round((world_pos.x + _half) * px_per_m))
	var cz := int(round((world_pos.z + _half) * px_per_m))
	var pr := int(ceil(splash_r * px_per_m)) + 2

	for pz in range(maxi(0, cz - pr), mini(_res - 1, cz + pr) + 1):
		var wz := (float(pz) / float(_res - 1)) * (_half * 2.0) - _half
		var dz := wz - world_pos.z
		for px in range(maxi(0, cx - pr), mini(_res - 1, cx + pr) + 1):
			var wx := (float(px) / float(_res - 1)) * (_half * 2.0) - _half
			var dx := wx - world_pos.x
			var dist := sqrt(dx * dx + dz * dz)
			if dist > splash_r:
				continue
			var ang := atan2(dz, dx)
			var jag := sin(ang * 5.0 + phase) * 0.14 + cos(ang * 9.0 - phase * 1.3) * 0.11 + _noise.get_noise_2d(wx * 1.4, wz * 1.4) * BattleScarsConfig.CRATER_NOISE_AMOUNT
			var eff_d := dist / maxf(0.25, rad * (1.0 + jag))
			if eff_d > 2.05:
				continue
			var cur := _splat_img.get_pixel(px, pz)
			var dirt := pow(clampf(1.0 - smoothstep(0.42, 2.02, eff_d), 0.0, 1.0), 1.35)
			var scorch := clampf(1.0 - smoothstep(0.14, 0.90, eff_d), 0.0, 1.0)
			var track_keep := cur.b * smoothstep(0.55, 1.15, eff_d)
			# Channel A stores contextual urban rubble weight (0.0 in open field!)
			var rub_a := maxf(cur.a, urban_w * dirt)
			_splat_img.set_pixel(px, pz, Color(maxf(cur.r, dirt), maxf(cur.g, scorch), track_keep, rub_a))

	# Keep shrapnel streaks tight around the crater's own dirt apron (0.85..1.28x rad -> NEVER giant detached dark fingers slicing across nearby roads!)
	for _s in range(mini(n_shrapnel, 5)):
		var a := rng.randf_range(0.0, TAU)
		var d := rng.randf_range(rad * 0.85, rad * 1.28)
		_paint_shrapnel_gash(world_pos.x + cos(a) * d, world_pos.z + sin(a) * d, a, rng.randf_range(0.25, 0.65), rng.randf_range(0.12, 0.22))


## Ground trodden or dug bare: earth, no soot.
func bare_ground(p: Vector3, rad: float) -> void:
	var px_per_m := float(_res) / (_half * 2.0)
	var c := Vector2(p.x + _half, p.z + _half) * px_per_m
	var reach := rad * px_per_m + 2.0
	for z in range(maxi(0, int(c.y - reach)), mini(_res - 1, int(c.y + reach)) + 1):
		for x in range(maxi(0, int(c.x - reach)), mini(_res - 1, int(c.x + reach)) + 1):
			var d := Vector2(x, z).distance_to(c) / px_per_m
			var on := 0.62 * (1.0 - smoothstep(rad * 0.45, rad + 0.9, d + _noise.get_noise_2d(x * 3.0, z * 3.0) * 0.4))
			var cur := _splat_img.get_pixel(x, z)
			_splat_img.set_pixel(x, z, Color(maxf(cur.r, on), cur.g, cur.b, cur.a))
	_dirty = true


func clear_plants(p: Vector3, radius: float) -> void:
	_clear_vegetation_in_radius(p, radius)


## Removes grass, wheat, sunflower & bush MultiMesh instances inside a newly blown crater (+ rim margin).
func _clear_vegetation_in_radius(world_pos: Vector3, radius: float) -> void:
	var par := get_parent()
	if par == null:
		return
	var r2 := radius * radius
	for folder_name: String in ["Scenery", "Village"]:
		var folder := par.get_node_or_null(folder_name)
		if folder == null:
			continue
		var stack: Array = [folder]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is MultiMeshInstance3D:
				var mmi := n as MultiMeshInstance3D
				var mm := mmi.multimesh
				if mm != null and mm.transform_format == MultiMesh.TRANSFORM_3D and _reaches(mmi, world_pos, radius):
					for i in range(mm.instance_count):
						var xf := mm.get_instance_transform(i)
						var dx := xf.origin.x - world_pos.x
						var dz := xf.origin.z - world_pos.z
						if dx * dx + dz * dz <= r2:
							# Stays in its place on the map, so that the box round its patch does not grow.
							mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), xf.origin))
			for c in n.get_children():
				stack.append(c)


var _patch := {}  # the box round each patch of plants, measured once


## Whether this patch of plants comes near the spot: on a big map nearly all do not.
func _reaches(mmi: MultiMeshInstance3D, p: Vector3, r: float) -> bool:
	if not _patch.has(mmi):
		_patch[mmi] = mmi.get_aabb()
	var b: AABB = _patch[mmi]
	return b.size == Vector3.ZERO or (p.x > b.position.x - r and p.x < b.end.x + r and p.z > b.position.z - r and p.z < b.end.z + r)


func _paint_shrapnel_gash(wx: float, wz: float, ang: float, length: float, width: float) -> void:
	var px_per_m := float(_res) / (_half * 2.0)
	var steps := maxi(3, int(ceil(length * px_per_m * 1.5)))
	var dir := Vector2(cos(ang), sin(ang))
	var pr := maxi(1, int(ceil(width * px_per_m)))
	for i in range(steps):
		var t := float(i) / float(maxi(1, steps - 1)) - 0.5
		var p := Vector2(wx, wz) + dir * (t * length)
		var cx := int(round((p.x + _half) * px_per_m))
		var cz := int(round((p.y + _half) * px_per_m))
		for oz in range(-pr, pr + 1):
			for ox in range(-pr, pr + 1):
				var px := cx + ox; var pz := cz + oz
				if px < 0 or px >= _res or pz < 0 or pz >= _res:
					continue
				var fall := clampf(1.0 - Vector2(float(ox), float(oz)).length() / maxf(1.0, float(pr) + 0.5), 0.0, 1.0)
				if fall > 0.05:
					var cur := _splat_img.get_pixel(px, pz)
					_splat_img.set_pixel(px, pz, Color(maxf(cur.r, fall * 0.44), maxf(cur.g, fall * 0.34), cur.b, cur.a))


## Two ruts side by side at one place, for tracks that were there before the battle.
func stamp_track(world_pos: Vector3, forward_dir: Vector3, half_track_width: float = 1.05, intensity := BattleScarsConfig.TRACK_INTENSITY) -> void:
	var f := Vector2(forward_dir.x, forward_dir.z)
	if f.length_squared() < 0.001:
		return
	f = f.normalized() * 0.5
	var c := Vector2(world_pos.x, world_pos.z)
	var right := f.normalized().orthogonal() * half_track_width
	for side in [-1.0, 1.0]:
		lay_rut(c + right * side - f, c + right * side + f, half_track_width, intensity)


## One track's rut from where it was to where it is now: a stretch, not a dot, so that they join into a line.
func lay_rut(a: Vector2, b: Vector2, half_track_width: float, intensity := BattleScarsConfig.TRACK_INTENSITY) -> void:
	if terrain == null:
		return
	var k := float(_res) / (_half * 2.0)
	var r := clampf(clampf(half_track_width * 0.28, 0.25, 0.37) * k, 0.95, 2.6) + 0.35
	var p := (a + Vector2(_half, _half)) * k
	var q := (b + Vector2(_half, _half)) * k
	var d := q - p
	var l2 := maxf(d.length_squared(), 0.0001)
	for pz in range(maxi(0, int(minf(p.y, q.y) - r)), mini(_res - 1, int(maxf(p.y, q.y) + r) + 1) + 1):
		for px in range(maxi(0, int(minf(p.x, q.x) - r)), mini(_res - 1, int(maxf(p.x, q.x) + r) + 1) + 1):
			var c := Vector2(px + 0.5, pz + 0.5)
			var off := c.distance_to(p + d * clampf((c - p).dot(d) / l2, 0.0, 1.0))
			var fall := smoothstep(0.0, 1.0, clampf((1.0 - off / r) * 1.35, 0.0, 1.0)) * intensity
			var cur := _splat_img.get_pixel(px, pz)
			if fall > cur.b + 0.02:
				_splat_img.set_pixel(px, pz, Color(cur.r, cur.g, fall, cur.a))
	_dirty = true


## Stamps an organic multi-lobe dark burgundy blood pool directly onto the terrain splatmap
## (never floats, conforms to crater slopes, starts slightly glossy and dries over time).
func stamp_blood(world_pos: Vector3, radius := BattleScarsConfig.BLOOD_BASE_RADIUS) -> void:
	if terrain == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(world_pos.x * 191.0 + world_pos.z * 97.0) * 100.0) + _blood_ring_idx * 17
	var px_per_m := float(_res) / (_half * 2.0)

	# 3-4 overlapping organic lobes for realistic blood pool silhouette
	var lobes := []
	lobes.append([world_pos.x, world_pos.z, radius])
	for _i in range(3):
		var a := rng.randf_range(0.0, TAU)
		var d := rng.randf_range(radius * 0.25, radius * 0.65)
		lobes.append([world_pos.x + cos(a) * d, world_pos.z + sin(a) * d, radius * rng.randf_range(0.45, 0.78)])

	for lb in lobes:
		var lx: float = lb[0]; var lz: float = lb[1]; var lr: float = lb[2]
		var cx := int(round((lx + _half) * px_per_m))
		var cz := int(round((lz + _half) * px_per_m))
		var pr := maxi(1, int(ceil(lr * px_per_m)))
		for oz in range(-pr, pr + 1):
			for ox in range(-pr, pr + 1):
				var px := cx + ox; var pz := cz + oz
				if px < 0 or px >= _res or pz < 0 or pz >= _res:
					continue
				var f := clampf(1.0 - Vector2(float(ox), float(oz)).length() / (float(pr) + 0.45), 0.0, 1.0)
				if f > 0.15:
					var cur := _splat_img.get_pixel(px, pz)
					var a_val := maxf(cur.a, smoothstep(0.15, 0.85, f) * BattleScarsConfig.BLOOD_OPACITY)
					_splat_img.set_pixel(px, pz, Color(cur.r, cur.g, cur.b, a_val))
					_wet_img.set_pixel(px, pz, Color(1.0, 0.0, 0.0, 1.0))

	# Ring buffer tracking for gradual drying
	var entry := {"x": world_pos.x, "z": world_pos.z, "r": radius * 1.4, "age": 0.0, "dried": false}
	if _blood_pools.size() < BattleScarsConfig.MAX_BLOOD_POOLS:
		_blood_pools.append(entry)
	else:
		_blood_pools[_blood_ring_idx % BattleScarsConfig.MAX_BLOOD_POOLS] = entry
	_blood_ring_idx += 1
	_dirty = true
	_wet_dirty = true


func _paint_blood_wetness(wx: float, wz: float, rad: float, wet: float) -> void:
	var px_per_m := float(_res) / (_half * 2.0)
	var cx := int(round((wx + _half) * px_per_m))
	var cz := int(round((wz + _half) * px_per_m))
	var pr := maxi(1, int(ceil(rad * px_per_m)))
	for oz in range(-pr, pr + 1):
		for ox in range(-pr, pr + 1):
			var px := cx + ox; var pz := cz + oz
			if px < 0 or px >= _res or pz < 0 or pz >= _res:
				continue
			_wet_img.set_pixel(px, pz, Color(wet, 0.0, 0.0, 1.0))
	_wet_dirty = true
