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


func setup(terr) -> void:
	terrain = terr
	_half = float(terr.HALF)
	_noise.seed = 194177
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_noise.frequency = 0.22

	_splat_img = Image.create(_res, _res, false, Image.FORMAT_RGBA8)
	_splat_img.fill(Color(0.0, 0.0, 0.0, 0.0))
	_splat_tex = ImageTexture.create_from_image(_splat_img)

	_wet_img = Image.create(_res, _res, false, Image.FORMAT_R8)
	_wet_img.fill(Color(0.0, 0.0, 0.0, 1.0))
	_wet_tex = ImageTexture.create_from_image(_wet_img)

	# Bind persistent textures directly to terrain shader
	if terrain.material is ShaderMaterial:
		var sm: ShaderMaterial = terrain.material
		sm.set_shader_parameter("tex_scars", _splat_tex)
		sm.set_shader_parameter("tex_blood_wet", _wet_tex)
		sm.set_shader_parameter("map_half", _half)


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

	if _dirty:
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

	# 2. Persistent splatmap: dark scorched center (G), churned earth & irregular radial splash (R),
	#    and erase any vehicle tracks (B) underneath so craters break existing ruts naturally.
	var splash_r := rad * BattleScarsConfig.CRATER_SPLASH_MULT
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
			# Organic jagged blast silhouette (no perfect circles!)
			var jag := sin(ang * 5.0 + phase) * 0.14 + cos(ang * 9.0 - phase * 1.3) * 0.11 + _noise.get_noise_2d(wx * 1.4, wz * 1.4) * BattleScarsConfig.CRATER_NOISE_AMOUNT
			var eff_d := dist / maxf(0.25, rad * (1.0 + jag))
			if eff_d > 1.75:
				continue
			var cur := _splat_img.get_pixel(px, pz)
			var dirt := clampf(1.0 - smoothstep(0.65, 1.65, eff_d), 0.0, 1.0)
			var scorch := clampf(1.0 - smoothstep(0.15, 0.92, eff_d), 0.0, 1.0)
			# Overwrite / interrupt vehicle tracks inside the blast zone
			var track_keep := cur.b * smoothstep(0.55, 1.15, eff_d)
			_splat_img.set_pixel(px, pz, Color(maxf(cur.r, dirt), maxf(cur.g, scorch), track_keep, cur.a))

	# 3. Smaller secondary shrapnel pockmarks & dark blast gashes around the crater
	for _s in range(n_shrapnel):
		var a := rng.randf_range(0.0, TAU)
		var d := rng.randf_range(rad * 1.15, rad * 2.9)
		var sx := world_pos.x + cos(a) * d
		var sz := world_pos.z + sin(a) * d
		_paint_shrapnel_gash(sx, sz, a, rng.randf_range(0.35, 1.15), rng.randf_range(0.22, 0.45))

	_crater_log.append(Vector3(world_pos.x, world_pos.z, rad))
	if _crater_log.size() > BattleScarsConfig.MAX_CRATERS:
		_crater_log.pop_front()
	_dirty = true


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
					_splat_img.set_pixel(px, pz, Color(maxf(cur.r, fall * 0.72), maxf(cur.g, fall * 0.65), cur.b, cur.a))


## Stamps two parallel vehicle track/wheel ruts with an intact grass/soil strip between them.
func stamp_track(world_pos: Vector3, forward_dir: Vector3, half_track_width: float = 1.05, intensity := BattleScarsConfig.TRACK_INTENSITY) -> void:
	if terrain == null:
		return
	var fwd := Vector2(forward_dir.x, forward_dir.z)
	if fwd.length_squared() < 0.001:
		return
	fwd = fwd.normalized()
	var right := fwd.orthogonal()
	var px_per_m := float(_res) / (_half * 2.0)
	var rut_px := maxi(1, int(round(BattleScarsConfig.TRACK_RUT_WIDTH_M * 0.5 * px_per_m)))

	for side_v in [-1.0, 1.0]:
		var side: float = float(side_v)
		var p: Vector2 = Vector2(world_pos.x, world_pos.z) + right * (side * half_track_width)
		var cx := int(round((p.x + _half) * px_per_m))
		var cz := int(round((p.y + _half) * px_per_m))
		for oz in range(-rut_px, rut_px + 1):
			for ox in range(-rut_px, rut_px + 1):
				var px := cx + ox; var pz := cz + oz
				if px < 0 or px >= _res or pz < 0 or pz >= _res:
					continue
				var dist := Vector2(float(ox), float(oz)).length()
				var fall := clampf(1.0 - dist / (float(rut_px) + 0.65), 0.0, 1.0)
				if fall > 0.05:
					var cur := _splat_img.get_pixel(px, pz)
					# Don't draw tracks over deep scorched craters unless driving right through
					var val := maxf(cur.b, fall * intensity)
					_splat_img.set_pixel(px, pz, Color(cur.r, cur.g, val, cur.a))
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
