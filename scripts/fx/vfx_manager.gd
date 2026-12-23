class_name VfxManager
extends Node3D
## Centralized pooled combat VFX manager:
## - Pre-allocated object pools for billboard puffs/sparks/debris/rings & transient OmniLight3D
## - Ring buffer for charred oil/scorch & ricochet decals
## - Shared global wind vector synced with weather/flags/foliage
## - Camera-distance LOD for persistent smoke columns
## - Fully pauses when SceneTree is PAUSED (PROCESS_MODE_PAUSABLE)

const TEX_SMOKE := "res://assets/textures/vfx/vfx_smoke.png"
const TEX_SPARK := "res://assets/textures/vfx/vfx_spark.png"
const TEX_DEBRIS := "res://assets/textures/vfx/vfx_debris.png"
const TEX_RING := "res://assets/textures/vfx/vfx_dust_ring.png"
const TEX_SCORCH := "res://assets/textures/vfx/vfx_scorch_oil.png"

var battle = null
var _quad: QuadMesh
var _ring_quad: QuadMesh
var _tex_smoke: Texture2D
var _tex_spark: Texture2D
var _tex_debris: Texture2D
var _tex_ring: Texture2D
var _tex_scorch: Texture2D

# Pooled particles (ring buffer — zero runtime node allocation!)
var _puffs: Array = []   # Array of Dictionaries {mi, mat, active, life, life0, vel, drag, gravity, grow, rot_v, col0, col1, wind_k, flat}
var _puff_cursor := 0

# Pooled transient OmniLight3D
var _lights: Array = []  # Array of {light, active, life, life0, energy0}
var _light_cursor := 0

# Persistent ground decals ring buffer
var _decals: Array = []

# Persistent smoke & ember columns
var _columns: Array = []  # Array of {pos, age, intense_dur, emit_acc, ember_acc, active}


func _ready() -> void:
	name = "VfxManager"
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_load_textures()
	_quad = QuadMesh.new()
	_quad.size = Vector2(1.0, 1.0)
	_ring_quad = QuadMesh.new()
	_ring_quad.size = Vector2(1.0, 1.0)
	_ring_quad.orientation = PlaneMesh.FACE_Y
	_init_pools()


func _load_textures() -> void:
	_tex_smoke = load(TEX_SMOKE) if ResourceLoader.exists(TEX_SMOKE) else null
	_tex_spark = load(TEX_SPARK) if ResourceLoader.exists(TEX_SPARK) else null
	_tex_debris = load(TEX_DEBRIS) if ResourceLoader.exists(TEX_DEBRIS) else null
	_tex_ring = load(TEX_RING) if ResourceLoader.exists(TEX_RING) else null
	_tex_scorch = load(TEX_SCORCH) if ResourceLoader.exists(TEX_SCORCH) else null


func _init_pools() -> void:
	for _i in range(VfxConfig.POOL_PUFFS):
		var mi := MeshInstance3D.new()
		mi.mesh = _quad
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.roughness = 0.96
		mat.disable_receive_shadows = true
		mi.material_override = mat
		add_child(mi)
		_puffs.append({
			"mi": mi, "mat": mat, "active": false,
			"life": 0.0, "life0": 1.0, "vel": Vector3.ZERO,
			"drag": 1.0, "gravity": 0.0, "grow": 0.0, "rot_v": 0.0,
			"col0": Color.WHITE, "col1": Color.WHITE, "wind_k": 0.0, "flat": false,
		})
	for _j in range(VfxConfig.POOL_LIGHTS):
		var l := OmniLight3D.new()
		l.shadow_enabled = false
		l.visible = false
		add_child(l)
		_lights.append({"light": l, "active": false, "life": 0.0, "life0": 0.1, "energy0": 3.0})


func get_wind_vector() -> Vector3:
	if battle != null and "weather" in battle and battle.weather != null:
		var w := VfxConfig.DEFAULT_WIND_DIR.normalized() * VfxConfig.DEFAULT_WIND_STRENGTH
		if battle.weather.raining:
			w *= 1.45
		return w
	return VfxConfig.DEFAULT_WIND_DIR.normalized() * VfxConfig.DEFAULT_WIND_STRENGTH


func _cam_pos() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	return cam.global_position if cam != null else Vector3.ZERO


func _spawn_puff(pos: Vector3, tex: Texture2D, col0: Color, col1: Color, size0: float, grow: float,
		life: float, vel: Vector3, drag: float = 1.2, gravity: float = 0.0,
		wind_k: float = 0.0, glow: bool = false, flat: bool = false) -> void:
	if _puffs.is_empty():
		return
	var slot: Dictionary = _puffs[_puff_cursor]
	_puff_cursor = (_puff_cursor + 1) % _puffs.size()
	var mi: MeshInstance3D = slot["mi"]
	var mat: StandardMaterial3D = slot["mat"]
	mi.mesh = _ring_quad if flat else _quad
	mat.albedo_texture = tex
	mat.albedo_color = col0
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED if flat else BaseMaterial3D.BILLBOARD_PARTICLES
	if glow:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	else:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	mi.global_position = pos
	mi.scale = Vector3.ONE * size0
	mi.rotation = Vector3(0.0, randf() * TAU, 0.0) if flat else Vector3(0.0, 0.0, randf() * TAU)
	mi.visible = true
	slot["active"] = true
	slot["life"] = life
	slot["life0"] = maxf(0.01, life)
	slot["vel"] = vel
	slot["drag"] = drag
	slot["gravity"] = gravity
	slot["grow"] = grow
	slot["rot_v"] = randf_range(-0.65, 0.65)
	slot["col0"] = col0
	slot["col1"] = col1
	slot["wind_k"] = wind_k
	slot["flat"] = flat


func _spawn_light(pos: Vector3, col: Color, energy: float, rng_m: float, life: float) -> void:
	if _lights.is_empty():
		return
	var slot: Dictionary = _lights[_light_cursor]
	_light_cursor = (_light_cursor + 1) % _lights.size()
	var l: OmniLight3D = slot["light"]
	l.global_position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng_m
	l.visible = true
	slot["active"] = true
	slot["life"] = life
	slot["life0"] = maxf(0.01, life)
	slot["energy0"] = energy


func _spawn_ground_decal(pos: Vector3, normal: Vector3, sz: float, tex: Texture2D, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(sz, sz * randf_range(0.85, 1.15))
	qm.orientation = PlaneMesh.FACE_Y
	mi.mesh = qm
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = tex
	mat.albedo_color = col
	mat.roughness = 0.88
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var n := normal.normalized() if normal.length_squared() > 0.01 else Vector3.UP
	mi.global_position = pos + n * 0.025
	mi.basis = Basis(Quaternion(Vector3.UP, n)) * Basis(Vector3.UP, randf() * TAU)
	_decals.append(mi)
	if _decals.size() > VfxConfig.POOL_DECALS:
		var old: Node = _decals.pop_front()
		if is_instance_valid(old):
			old.queue_free()


# =========================================================================
# 2. PERSISTENT SMOKE COLUMNS & EMBERS (WIND-TILTED + DISTANCE LOD)
# =========================================================================

func spawn_smoke_column(pos: Vector3, intense_dur: float = -1.0) -> Dictionary:
	var dur := intense_dur if intense_dur > 0.0 else randf_range(VfxConfig.WRECK_INTENSE_BURN_MIN_S, VfxConfig.WRECK_INTENSE_BURN_MAX_S)
	var entry := {
		"pos": pos, "age": 0.0, "intense_dur": dur,
		"emit_acc": 0.0, "ember_acc": 0.0, "active": true,
	}
	_columns.append(entry)
	if _columns.size() > VfxConfig.MAX_SMOKE_COLUMNS:
		_columns.pop_front()
	# Pre-seed an immediate rising wind-tilted column so it reads instantly
	var wind := get_wind_vector()
	for k in range(7):
		var h := float(k) * 1.35 + 0.5
		var p := pos + Vector3(0.0, h, 0.0) + wind * (float(k) * 0.36)
		var dark := Color(0.09, 0.085, 0.08, 0.86).lerp(Color(0.28, 0.27, 0.25, 0.58), float(k) / 7.0)
		_spawn_puff(p, _tex_smoke, dark, Color(0.36, 0.35, 0.33, 0.0), 1.3 + float(k) * 0.45, 0.75,
			randf_range(4.2, 6.2), Vector3(0.0, 2.2, 0.0) + wind * 0.55, 0.25, 0.0, 0.85, false)
	return entry


# =========================================================================
# 3. TANK TRACK DUST (SPEED + SURFACE-AWARE)
# =========================================================================

func emit_track_dust(pos: Vector3, fwd: Vector3, half_w: float, speed: float) -> void:
	var spd := absf(speed)
	if spd < VfxConfig.TRACK_DUST_MIN_SPEED:
		return
	var surf := _classify_surface(pos)
	if surf == "asphalt" and randf() > 0.35:
		return
	var right := Vector3(-fwd.z, 0.0, fwd.x).normalized()
	var back := -fwd.normalized() * signf(speed) * 1.65
	var intensity := clampf(spd / 8.0, 0.25, 1.0)
	var col0: Color
	var col1: Color
	if surf == "winter":
		col0 = Color(0.84, 0.86, 0.90, 0.42 * intensity)
		col1 = Color(0.88, 0.90, 0.94, 0.0)
	elif surf == "asphalt":
		col0 = Color(0.55, 0.54, 0.52, 0.22 * intensity)
		col1 = Color(0.62, 0.61, 0.60, 0.0)
	else:
		# Dry field / dirt road: low ochre-brown dust plumes behind each track
		col0 = Color(0.54, 0.46, 0.33, 0.48 * intensity)
		col1 = Color(0.60, 0.53, 0.40, 0.0)
	for side_v in [-1.0, 1.0]:
		var side: float = float(side_v)
		var p: Vector3 = pos + right * (side * half_w) + back + Vector3(randf_range(-0.2, 0.2), 0.24, randf_range(-0.2, 0.2))
		var v := back * 0.45 + Vector3(randf_range(-0.3, 0.3), randf_range(0.45, 0.95) * intensity, randf_range(-0.3, 0.3))
		_spawn_puff(p, _tex_smoke, col0, col1, 0.65 * intensity + 0.35, 1.05, randf_range(0.85, 1.45), v, 1.4, 0.0, 0.35, false)


# =========================================================================
# 4. CONTEXTUAL MORTAR & ARTILLERY EXPLOSIONS
# =========================================================================

func contextual_explosion(pos: Vector3, caliber: String = "artillery") -> void:
	# Water impact: tall white water column & foam rings (NEVER dirt crater!)
	if battle != null and "river" in battle and battle.river != null:
		var ws: String = battle.river.water_state_at(pos.x, pos.z)
		if ws == "deep" or ws == "ford":
			water_splash(pos, caliber)
			return
	var surf := _classify_surface(pos)
	var scale_k := 1.25 if caliber == "artillery" or caliber == "cookoff" else (0.95 if caliber == "tank_he" else 0.78)

	# 1. Fast warm orange core flash + restrained pooled OmniLight3D (0.09..0.13s, no ACES blowout)
	_spawn_light(pos + Vector3(0.0, 0.9, 0.0), Color(1.0, 0.68, 0.32), 4.2 * scale_k, 11.0 * scale_k, randf_range(0.09, 0.13))
	for _f in range(3):
		var fp := pos + Vector3(randf_range(-0.4, 0.4), randf_range(0.35, 1.0), randf_range(-0.4, 0.4))
		_spawn_puff(fp, _tex_smoke, Color(1.0, 0.62, 0.18, 0.92), Color(0.85, 0.22, 0.05, 0.0),
			1.2 * scale_k, 6.0 * scale_k, randf_range(0.16, 0.26), Vector3(0.0, 2.8, 0.0), 2.5, 0.0, 0.1, true)

	# 2. Horizontal ground-skimming shockwave dust ring
	var ring_col := Color(0.82, 0.84, 0.88, 0.55) if surf == "winter" else (
		Color(0.76, 0.74, 0.70, 0.62) if surf == "urban" else Color(0.50, 0.42, 0.30, 0.62))
	_spawn_puff(pos + Vector3(0.0, 0.14, 0.0), _tex_ring, ring_col, Color(ring_col.r, ring_col.g, ring_col.b, 0.0),
		1.4 * scale_k, 7.8 * scale_k, 0.72, Vector3.ZERO, 0.5, 0.0, 0.0, false, true)

	# 3. Surface-contextual vertical debris cone & billowing smoke cloud
	var dirt_col := Color(0.20, 0.15, 0.10, 0.92)
	var cloud_col := Color(0.38, 0.32, 0.24, 0.78)
	if surf == "urban":
		dirt_col = Color(0.62, 0.54, 0.46, 0.92)   # plaster/brick/concrete dust
		cloud_col = Color(0.68, 0.65, 0.60, 0.76)
	elif surf == "asphalt":
		dirt_col = Color(0.24, 0.24, 0.25, 0.92)
		cloud_col = Color(0.34, 0.35, 0.37, 0.76)
	elif surf == "winter":
		dirt_col = Color(0.76, 0.78, 0.82, 0.90)
		cloud_col = Color(0.84, 0.86, 0.90, 0.72)

	# Vertical cone of dark soil clods / brick splinters / snow chunks
	for _c in range(10):
		var a := randf() * TAU
		var sp := randf_range(1.2, 3.8) * scale_k
		var vy := randf_range(5.5, 11.5) * scale_k
		_spawn_puff(pos + Vector3(0.0, 0.2, 0.0), _tex_debris, dirt_col, Color(dirt_col.r, dirt_col.g, dirt_col.b, 0.0),
			randf_range(0.28, 0.62) * scale_k, 0.15, randf_range(0.75, 1.35),
			Vector3(cos(a) * sp, vy, sin(a) * sp), 0.35, 12.5, 0.15, false)

	# Rising billowing dust/smoke plume carried by shared wind
	for _s in range(8):
		var v := Vector3(randf_range(-1.6, 1.6), randf_range(2.4, 5.8) * scale_k, randf_range(-1.6, 1.6))
		_spawn_puff(pos + Vector3(randf_range(-0.7, 0.7), 0.5, randf_range(-0.7, 0.7)), _tex_smoke,
			cloud_col, Color(cloud_col.r * 1.1, cloud_col.g * 1.1, cloud_col.b * 1.1, 0.0),
			randf_range(1.6, 2.8) * scale_k, 1.6 * scale_k, randf_range(2.6, 4.4), v, 0.8, 0.0, 0.65, false)

	# 4. Trigger subtle distance-attenuated trauma camera shake
	_trigger_shake(pos, float(VfxConfig.CALIBER_TRAUMA.get(caliber, 0.45)))


# =========================================================================
# 5. ARMOR RICOCHET vs. PENETRATION + INFANTRY CORDITE
# =========================================================================

func water_splash(pos: Vector3, caliber: String = "artillery") -> void:
	var scale_k := 1.25 if caliber == "artillery" else 0.90
	var wy := pos.y
	if battle != null and "river" in battle and battle.river != null:
		wy = battle.river.water_y
	var wp := Vector3(pos.x, wy + 0.1, pos.z)
	# Expanding white foam ring on the river surface
	_spawn_puff(wp, _tex_ring, Color(0.88, 0.94, 0.96, 0.80), Color(0.92, 0.96, 0.98, 0.0),
		1.2 * scale_k, 7.2 * scale_k, 1.05, Vector3.ZERO, 0.4, 0.0, 0.0, false, true)
	# Tall vertical water plume + spray droplets
	for _i in range(10):
		var a := randf() * TAU
		var sp := randf_range(0.5, 2.2) * scale_k
		var vy := randf_range(6.0, 12.5) * scale_k
		_spawn_puff(wp + Vector3(randf_range(-0.4, 0.4), 0.2, randf_range(-0.4, 0.4)), _tex_smoke,
			Color(0.84, 0.90, 0.94, 0.82), Color(0.92, 0.95, 0.98, 0.0),
			randf_range(0.8, 1.5) * scale_k, 1.4, randf_range(0.85, 1.45),
			Vector3(cos(a) * sp, vy, sin(a) * sp), 0.5, 13.5, 0.3, false)
	_trigger_shake(pos, float(VfxConfig.CALIBER_TRAUMA.get(caliber, 0.35)) * 0.7)


func armor_ricochet(pos: Vector3, normal: Vector3, bounce_dir: Vector3) -> void:
	var ref_dir := bounce_dir.normalized() if bounce_dir.length_squared() > 0.01 else normal.normalized()
	_spawn_light(pos + normal * 0.25, Color(1.0, 0.82, 0.42), 2.8, 4.5, 0.08)
	# Directional fan of incandescent sparks shooting along the reflection vector
	for _i in range(12):
		var spread := Vector3(randf_range(-0.45, 0.45), randf_range(-0.25, 0.55), randf_range(-0.45, 0.45))
		var v := (ref_dir + spread).normalized() * randf_range(5.5, 12.0)
		_spawn_puff(pos + normal * 0.08, _tex_spark, Color(1.0, 0.86, 0.42, 1.0), Color(1.0, 0.35, 0.08, 0.0),
			randf_range(0.18, 0.34), -0.15, randf_range(0.18, 0.42), v, 1.6, 9.8, 0.05, true)
	# Small dry metallic dust/smoke puff
	_spawn_puff(pos + normal * 0.12, _tex_smoke, Color(0.68, 0.66, 0.62, 0.52), Color(0.72, 0.72, 0.70, 0.0),
		0.45, 1.4, 0.75, normal * 1.4, 2.0, 0.0, 0.3, false)


func armor_penetration(pos: Vector3, normal: Vector3, in_dir: Vector3) -> void:
	var out_dir := normal.normalized() if normal.length_squared() > 0.01 else -in_dir.normalized()
	# Hot concentrated penetration flash + pooled light
	_spawn_light(pos + out_dir * 0.2, Color(1.0, 0.58, 0.22), 3.6, 6.0, 0.11)
	_spawn_puff(pos + out_dir * 0.08, _tex_smoke, Color(1.0, 0.68, 0.24, 0.95), Color(0.85, 0.20, 0.05, 0.0),
		0.65, 2.8, 0.16, out_dir * 0.8, 3.0, 0.0, 0.0, true)
	# Short dark oily smoke jet + hot ember sparks ejecting from hull/turret
	for _s in range(5):
		_spawn_puff(pos + out_dir * 0.12, _tex_smoke, Color(0.12, 0.11, 0.10, 0.82), Color(0.24, 0.22, 0.20, 0.0),
			0.52, 1.6, randf_range(1.1, 2.0), out_dir * randf_range(1.5, 3.2) + Vector3(0, 1.0, 0), 1.3, 0.0, 0.5, false)
	for _k in range(7):
		var v := (out_dir + Vector3(randf_range(-0.6, 0.6), randf_range(0.1, 0.8), randf_range(-0.6, 0.6))).normalized() * randf_range(3.0, 7.0)
		_spawn_puff(pos + out_dir * 0.1, _tex_spark, Color(1.0, 0.72, 0.28, 1.0), Color(0.9, 0.25, 0.05, 0.0),
			randf_range(0.14, 0.26), -0.1, randf_range(0.22, 0.45), v, 1.4, 9.8, 0.1, true)
	_trigger_shake(pos, 0.22)


func cordite_puff(pos: Vector3, dir: Vector3) -> void:
	# Subtle gunsmoke wisp lingering slightly longer than the selective muzzle flash
	_spawn_puff(pos + dir * 0.12, _tex_smoke, Color(0.76, 0.74, 0.70, 0.22), Color(0.80, 0.78, 0.75, 0.0),
		0.18, 0.55, randf_range(0.32, 0.52), dir * 0.9 + Vector3(0.0, 0.35, 0.0), 2.4, 0.0, 0.45, false)


# =========================================================================
# 6. DESTROYED BURNING WRECKS AS PERMANENT HEAVY COVER
# =========================================================================

func on_tank_destroyed(tank) -> void:
	if tank == null or not is_instance_valid(tank):
		return
	var pos: Vector3 = tank.global_position
	var ground_y := pos.y
	var ground_n := Vector3.UP
	if battle != null and "terrain" in battle and battle.terrain != null:
		ground_y = battle.terrain.height_at(pos.x, pos.z)
		ground_n = battle.terrain.normal_at(pos.x, pos.z)
	# 1. Charred steel & soot look + slight damaged suspension tilt + irregular turret angle
	if "model" in tank and tank.model != null:
		tank.model.scorch(0.92)
		tank.model.rotation.z = randf_range(-0.07, 0.07)
		tank.model.rotation.x = randf_range(-0.05, 0.05)
	# 2. Dark charred oil & soot ground decal under the wreck
	var w_len := float(tank.def.get("length", 5.0)) if "def" in tank else 5.0
	_spawn_ground_decal(Vector3(pos.x, ground_y, pos.z), ground_n, w_len * 1.15, _tex_scorch, Color(0.95, 0.95, 0.95, 0.88))
	# 3. Persistent intense fire + thick black smoke column transitioning after 25..60s to thin smoke/embers
	var h_top := float(tank.def.get("hull_height", 1.5)) * WorldMetrics.VEHICLE_SCALE if "def" in tank else 1.2
	spawn_smoke_column(Vector3(pos.x, ground_y + h_top, pos.z))
	# 4. Register wreck into NavGrid & CoverMap as permanent heavy infantry cover
	if battle != null and "grid" in battle and battle.grid != null and battle.grid.has_method("block_box"):
		var lw := float(tank.def.get("width", 2.4)) * WorldMetrics.VEHICLE_SCALE
		var ll := float(tank.def.get("length", 5.0)) * WorldMetrics.VEHICLE_SCALE
		battle.grid.block_box(Vector3(pos.x, ground_y + 1.0, pos.z), Vector3(lw, 2.0, ll))
		tank.set_meta("wreck_fx", [Vector3(pos.x, ground_y + 1.0, pos.z), Vector3(lw, 2.0, ll)])
	if battle != null and "cover" in battle and battle.cover != null and battle.cover.has_method("rebuild_around"):
		battle.cover.rebuild_around(pos, 6.0)
	_trigger_shake(pos, float(VfxConfig.CALIBER_TRAUMA["cookoff"]))


# =========================================================================
# HELPERS & MAIN POOL UPDATE LOOP
# =========================================================================

func _classify_surface(pos: Vector3) -> String:
	if battle == null or not ("terrain" in battle) or battle.terrain == null:
		return "field"
	var terr = battle.terrain
	if terr.blueprint != null and str(terr.blueprint.params.get("biome", "")).to_upper() == "WINTER":
		return "winter"
	if "battle_scars" in battle and battle.battle_scars != null and battle.battle_scars.has_method("_compute_urban_rubble_weight"):
		if float(battle.battle_scars._compute_urban_rubble_weight(pos, 2.2)) > 0.22:
			return "urban"
	if terr.road_net != null and terr.road_net.road_weight(pos.x, pos.z) > 0.35:
		return "asphalt"
	return "field"


func _trigger_shake(world_pos: Vector3, base_trauma: float) -> void:
	if not VfxConfig.shake_enabled or battle == null or not ("camera_rig" in battle) or battle.camera_rig == null:
		return
	if battle.camera_rig.has_method("add_trauma"):
		battle.camera_rig.add_trauma(base_trauma * VfxConfig.shake_intensity, world_pos)


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	var wind := get_wind_vector()
	var cam_p := _cam_pos()

	# 1. Update pooled particles
	for slot in _puffs:
		if not bool(slot["active"]):
			continue
		slot["life"] = float(slot["life"]) - dt
		var mi: MeshInstance3D = slot["mi"]
		if float(slot["life"]) <= 0.0:
			slot["active"] = false
			mi.visible = false
			continue
		var age := 1.0 - float(slot["life"]) / float(slot["life0"])
		var v: Vector3 = slot["vel"]
		v.y -= float(slot["gravity"]) * dt
		v = v.lerp(wind * float(slot["wind_k"]) + Vector3(0.0, v.y, 0.0), clampf(dt * float(slot["drag"]), 0.0, 1.0))
		slot["vel"] = v
		mi.global_position += v * dt
		var g := float(slot["grow"])
		if g != 0.0:
			var ns := maxf(0.05, mi.scale.x + g * dt)
			mi.scale = Vector3(ns, ns, ns)
		if not bool(slot["flat"]):
			mi.rotation.z += float(slot["rot_v"]) * dt
		var mat: StandardMaterial3D = slot["mat"]
		var c0: Color = slot["col0"]
		var c1: Color = slot["col1"]
		mat.albedo_color = c0.lerp(c1, age)

	# 2. Update pooled transient OmniLight3D
	for ls in _lights:
		if not bool(ls["active"]):
			continue
		ls["life"] = float(ls["life"]) - dt
		var l: OmniLight3D = ls["light"]
		if float(ls["life"]) <= 0.0:
			ls["active"] = false
			l.visible = false
			continue
		var k := float(ls["life"]) / float(ls["life0"])
		l.light_energy = float(ls["energy0"]) * k * k

	# 3. Update persistent smoke columns with camera-distance LOD & wind tilt
	for col in _columns:
		if not bool(col["active"]):
			continue
		col["age"] = float(col["age"]) + dt
		var cpos: Vector3 = col["pos"]
		var dist := cam_p.distance_to(cpos)
		var intense := float(col["age"]) < float(col["intense_dur"])
		var interval := VfxConfig.SMOKE_EMIT_INTERVAL_CLOSE
		var sz_mul := 1.0
		if dist > VfxConfig.LOD_DIST_FAR:
			interval = VfxConfig.SMOKE_EMIT_INTERVAL_FAR
			sz_mul = 1.65
		elif dist > VfxConfig.LOD_DIST_MEDIUM:
			interval = VfxConfig.SMOKE_EMIT_INTERVAL_MED
			sz_mul = 1.28
		if not intense:
			interval *= 1.85

		col["emit_acc"] = float(col["emit_acc"]) + dt
		if float(col["emit_acc"]) >= interval:
			col["emit_acc"] = 0.0
			# Dense dark base plume expanding, lightening & tilting with global wind
			var c_start := Color(0.08, 0.075, 0.07, 0.85) if intense else Color(0.24, 0.23, 0.22, 0.42)
			var c_end := Color(0.32, 0.31, 0.29, 0.0) if intense else Color(0.40, 0.39, 0.37, 0.0)
			var up_spd := randf_range(2.2, 3.4) if intense else randf_range(1.4, 2.2)
			_spawn_puff(cpos + Vector3(randf_range(-0.35, 0.35), 0.2, randf_range(-0.35, 0.35)), _tex_smoke,
				c_start, c_end, randf_range(1.0, 1.5) * sz_mul, 1.05 * sz_mul, randf_range(4.2, 6.2),
				Vector3(randf_range(-0.3, 0.3), up_spd, randf_range(-0.3, 0.3)) + wind * 0.45,
				0.45, 0.0, 0.92, false)
			# Bright orange inner flame core while intensely burning
			if intense and dist < VfxConfig.LOD_DIST_FAR:
				_spawn_puff(cpos + Vector3(randf_range(-0.25, 0.25), 0.15, randf_range(-0.25, 0.25)), _tex_smoke,
					Color(1.0, 0.56, 0.16, 0.85), Color(0.85, 0.18, 0.04, 0.0),
					0.85, 0.65, randf_range(0.35, 0.65), Vector3(0.0, 1.6, 0.0) + wind * 0.2, 0.6, 0.0, 0.3, true)

		# Occasional rising embers while burning (skipped at strategic far LOD)
		if intense and dist < VfxConfig.LOD_DIST_MEDIUM:
			col["ember_acc"] = float(col["ember_acc"]) + dt
			if float(col["ember_acc"]) >= 0.38:
				col["ember_acc"] = 0.0
				_spawn_puff(cpos + Vector3(randf_range(-0.5, 0.5), 0.3, randf_range(-0.5, 0.5)), _tex_spark,
					Color(1.0, 0.72, 0.25, 0.95), Color(0.95, 0.28, 0.05, 0.0),
					randf_range(0.10, 0.18), -0.02, randf_range(1.2, 2.2),
					Vector3(randf_range(-0.6, 0.6), randf_range(2.4, 4.2), randf_range(-0.6, 0.6)) + wind * 0.6,
					0.4, 0.0, 0.95, true)
