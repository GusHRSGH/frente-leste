class_name VfxManager
extends Node3D
## Everything in the battle that smokes, burns, bursts or flies off.
## - Clouds are real volumes (assets/shaders/volume_fx.gdshader): boxes the view ray is walked through,
##   lit by the battle's own sun. Two pools: small ones with few steps, big ones with many.
## - Sparks and flashes are glowing cards; clods, splinters and tank parts are solid pieces that fall.
## - carry() hangs a lasting column of fire or smoke on a node: free the node to put it out.
## Stands still while the battle is paused.

const PUFF := 0.0
const BURST := 1.0
const COLUMN := 2.0
const SCREEN := 3.0
const JET := 4.0
const SHOCKWAVE := 5.0
const ERUPT := 6.0
const FLAME := 7.0
const TEX_SPARK := "res://assets/textures/vfx/vfx_spark.png"
const TEX_SCORCH := "res://assets/textures/vfx/vfx_scorch_oil.png"
const TEX_NOISE := "res://assets/textures/vfx/volume_noise.png"
const TEX_BLOOD := "res://assets/textures/fx/blood_pool.png"
const SHADER := preload("res://assets/shaders/volume_fx.gdshader")
const STEPS := [[8, 18], [14, 34], [18, 44]]  # small and big volumetric clouds, by quality
const TAPS := [[1, 1], [1, 2], [2, 2]]
const FALL := 9.8

static var _noise: ImageTexture3D
static var _rocks: Array = []

var battle = null
var _mats: Array = []  # small, big
var _small: Array = []
var _big: Array = []
var _cursor := [0, 0]
var _sparks: Array = []
var _spark_cursor := 0
var _lights: Array = []
var _flicker := FastNoiseLite.new()  # how fires burn: about one gust a second at 1.0
var _light_cursor := 0
var _flares: Array = []  # active parachute illumination flares descending across the battlefield
var _smoke_pots: Array = []  # flying & burning tactical smoke canisters (Nebelkerzen / hand smoke)
var _decals: Array = []
var _spots: Array = []
var _carried: Array = []  # [{holder, mi, light, size, fire, seed}]
var _bits: Array = []  # clods and splinters
var _bit_cursor := 0
var trails  # dust and smoke along a path, each one body (smoke_trails.gd)
var blasts  # the dust explosions leave (blast_dust.gd)
var bank  # smoke pots, grenades and shells (smoke_bank.gd)
var waves  # the surface of the river (water_waves.gd)
var _thrown: Array = []  # tank parts in the air
var _clock := 0.0
var _light_check := 0.0
var _tex_scorch: Texture2D
var _spot_mat: StandardMaterial3D
var _earth: StandardMaterial3D
var _wood: StandardMaterial3D
var _brick: StandardMaterial3D
var _steel: StandardMaterial3D
var _wet: StandardMaterial3D


func _ready() -> void:
	name = "VfxManager"
	process_mode = Node.PROCESS_MODE_PAUSABLE
	process_priority = 50  # ALWAYS run after TankModel/SoldierModel render interpolation for 0.000m anchor sync!
	_tex_scorch = load(TEX_SCORCH)
	if _noise == null:
		_noise = _cube()
	var q := clampi(int(Settings.video.get("quality", 1)), 0, 2)
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	for k in 2:
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.render_priority = 2  # after the fog of war, which paints by what stands behind the smoke
		m.set_shader_parameter("noise", _noise)
		m.set_shader_parameter("steps", STEPS[q][k])
		m.set_shader_parameter("taps", TAPS[q][k])
		_mats.append(m)
		for _i in [VfxConfig.POOL_SMALL, VfxConfig.POOL_BIG][k]:
			(_small if k == 0 else _big).append({"mi": _box(box, m), "on": false})
	trails = preload("res://scripts/fx/smoke_trails.gd").new()
	add_child(trails)
	trails.setup(_noise, q)
	_mats.append_array(trails.mats)
	bank = preload("res://scripts/fx/smoke_bank.gd").new()
	add_child(bank)
	bank.setup(_noise, q)
	_mats.append_array(bank.mats)
	blasts = preload("res://scripts/fx/blast_dust.gd").new()
	add_child(blasts)
	blasts.setup(_noise, q)
	_mats.append_array(blasts.mats)
	waves = preload("res://scripts/fx/water_waves.gd").new()
	waves.battle = battle
	add_child(waves)
	var streak_mesh := BoxMesh.new()
	streak_mesh.size = Vector3(0.45, 0.45, 1.0)
	for _i in VfxConfig.POOL_SPARKS:
		var mi := MeshInstance3D.new()
		mi.mesh = streak_mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.render_priority = 3
		mi.material_override = mat
		add_child(mi)
		_sparks.append({"mi": mi, "mat": mat, "on": false})
	_flicker.frequency = 0.35
	for _i in VfxConfig.POOL_LIGHTS:
		var l := OmniLight3D.new()
		l.shadow_enabled = false
		l.visible = false
		add_child(l)
		_lights.append({"light": l, "on": false})
	_earth = _solid(Color(0.13, 0.095, 0.062), 1.0)
	_wood = _solid(Color(0.36, 0.26, 0.15), 0.92)
	_brick = _solid(Color(0.46, 0.21, 0.15), 0.94)
	_steel = _solid(Color(0.10, 0.10, 0.10), 0.6)
	_wet = _solid(Color(0.20, 0.012, 0.010), 0.25)
	if _rocks.is_empty():
		for k in 4:
			_rocks.append(_clod(k))
	for _i in VfxConfig.POOL_BITS:
		var mi := MeshInstance3D.new()
		mi.visible = false
		add_child(mi)
		_bits.append({"mi": mi, "on": false})
	_spot_mat = StandardMaterial3D.new()
	_spot_mat.albedo_texture = load(TEX_BLOOD)
	_spot_mat.albedo_color = Color(0.75, 0.66, 0.66, 0.9)
	_spot_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_spot_mat.roughness = 0.5


static func _solid(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


static func _cube() -> ImageTexture3D:
	var sheet: Image = (load(TEX_NOISE) as Texture2D).get_image()
	if sheet.is_compressed():
		sheet.decompress()
	sheet.convert(Image.FORMAT_RG8)
	var slices: Array[Image] = []
	for z in 64:
		slices.append(sheet.get_region(Rect2i(z % 8 * 64, z / 8 * 64, 64, 64)))
	var t := ImageTexture3D.new()
	t.create(Image.FORMAT_RG8, 64, 64, 64, false, slices)
	return t


## A lump of earth: a ball knocked out of shape.
static func _clod(k: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77 + k
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 7
	ball.rings = 4
	var arr := ball.get_mesh_arrays()
	var pts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var dent := {}
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in idx:
		var key := pts[i].snapped(Vector3.ONE * 0.02)
		if not dent.has(key):
			dent[key] = rng.randf_range(0.6, 1.15)
		st.add_vertex(pts[i] * dent[key] * Vector3(1.0, 0.75, 1.1))
	st.generate_normals()
	return st.commit()


func _box(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	return mi


func get_wind_vector() -> Vector3:
	var w := VfxConfig.DEFAULT_WIND_DIR.normalized() * VfxConfig.DEFAULT_WIND_STRENGTH
	if battle != null and battle.weather != null:
		if battle.weather.raining:
			w *= 1.45
		elif battle.weather.env_ctrl != null and battle.weather.env_ctrl.current_biome == "WINTER":
			w = Vector3(0.84, 0.0, 0.36).normalized() * (VfxConfig.DEFAULT_WIND_STRENGTH * 2.1)
	return w


func _far(p: Vector3) -> float:
	var cam := get_viewport().get_camera_3d()
	return cam.global_position.distance_to(p) if cam != null else 0.0


func _ground(p: Vector3) -> float:
	return battle.terrain.height_at(p.x, p.z) if battle != null and battle.terrain != null else 0.0


# ---------------------------------------------------------------- the building blocks

## A cloud. at: its middle, or its foot for everything but a puff. size: in metres.
## more: come (seconds until it is all there), life, col, dense, grain (noise per metre), fire, boil, vel, drag, wind, grow (final size), lean, dir (of a jet).
func cloud(kind: float, at: Vector3, size: Vector3, more := {}) -> Dictionary:
	var k := 1 if (kind == SHOCKWAVE or size.y > (2.4 if kind == PUFF else 1.0)) else 0
	var pool: Array = _small if k == 0 else _big
	var slot: Dictionary = pool[_cursor[k]]
	for _i in 12:  # one that is free, or else the oldest
		if not slot["on"]:
			break
		_cursor[k] = (_cursor[k] + 1) % pool.size()
		slot = pool[_cursor[k]]
	_cursor[k] = (_cursor[k] + 1) % pool.size()
	var col: Color = more.get("col", Color(0.3, 0.28, 0.25))
	slot.merge({"on": true, "kind": kind, "at": at, "size": size, "age": 0.0, "life": more.get("life", 1.0), "dense": more.get("dense", 4.0),
		"vel": more.get("vel", Vector3.ZERO), "drag": more.get("drag", 1.6), "wind": more.get("wind", 0.0), "grow": more.get("grow", 1.0), "seed": randf() * 10.0,
		"instant": bool(more.get("instant", false)), "come": more.get("come", 0.025),
		"anchor": more.get("anchor", null), "anchor_off": more.get("anchor_off", Vector3.ZERO), "anchor_dir": bool(more.get("anchor_dir", false)),
		"turn": Basis(Quaternion(Vector3.UP, (more["dir"] as Vector3).normalized())) if more.has("dir") else Basis()}, true)
	var mi: MeshInstance3D = slot["mi"]
	var c := col.srgb_to_linear()
	mi.set_instance_shader_parameter("tint", Vector4(c.r, c.g, c.b, more.get("grain", 0.55 / maxf(0.3, size.x))))
	var lean: Vector2 = more.get("lean", Vector2.ZERO)
	mi.set_instance_shader_parameter("b", Vector4(lean.x, lean.y, more.get("fire", 0.0), more.get("boil", 0.6)))
	_place(slot)
	mi.visible = true
	return slot


func _place(slot: Dictionary) -> void:
	var u: float = slot["age"] / slot["life"]
	var size: Vector3 = slot["size"] * lerpf(1.0, slot["grow"], 1.0 - (1.0 - u) * (1.0 - u))
	var foot: Vector3 = Vector3.ZERO if slot["kind"] == PUFF else slot["turn"] * Vector3(0.0, size.y * 0.5, 0.0)
	var mi: MeshInstance3D = slot["mi"]
	mi.global_transform = Transform3D((slot["turn"] as Basis) * Basis.from_scale(size), slot["at"] + foot)
	var fade := (1.0 if bool(slot.get("instant", false)) else smoothstep(0.0, 1.0, slot["age"] / float(slot.get("come", 0.025)))) * (1.0 - smoothstep(0.45, 1.0, u))
	mi.set_instance_shader_parameter("a", Vector4(slot["kind"], u, slot["seed"], slot["dense"] * fade))


func spark(at: Vector3, size: float, life: float, vel: Vector3, col := Color(1.0, 0.80, 0.38), fall := FALL) -> void:
	var s: Dictionary = _sparks[_spark_cursor]
	_spark_cursor = (_spark_cursor + 1) % _sparks.size()
	s.merge({"on": true, "life": life, "life0": life, "vel": vel, "col": col, "fall": fall, "size": size}, true)
	var mi: MeshInstance3D = s["mi"]
	mi.global_position = at
	var vlen := vel.length()
	if vlen > 0.2:
		var up_v := Vector3.UP if absf(vel.y / vlen) < 0.95 else Vector3.RIGHT
		mi.look_at(at + vel, up_v)
	mi.scale = Vector3(size, size, clampf(vlen * 0.055, size * 1.8, 1.35))
	s["mat"].albedo_color = col
	mi.visible = true


func flash(at: Vector3, col: Color, energy: float, reach: float, life: float, anchor: Node3D = null, anchor_off := Vector3.ZERO) -> void:
	var s: Dictionary = _lights[_light_cursor]
	_light_cursor = (_light_cursor + 1) % _lights.size()
	var l: OmniLight3D = s["light"]
	l.global_position = anchor.global_transform * anchor_off if (anchor != null and is_instance_valid(anchor)) else at
	l.light_color = col
	l.light_energy = energy
	l.omni_range = reach
	l.visible = true
	# A big burst throws the shadows of men and trees outward; one at a time, and only close to the camera.
	l.shadow_enabled = energy * reach > 150.0 and int(Settings.video.get("shadows", 2)) > 0 and _far(at) < 110.0 \
			and not _lights.any(func(o): return o["on"] and o["light"] != l and o["light"].shadow_enabled)
	if energy * reach > 150.0 and battle != null and battle.weather != null and battle.weather.living != null:
		battle.weather.living.startle(at)
	s.merge({"on": true, "life": life, "life0": life, "energy": energy, "anchor": anchor, "anchor_off": anchor_off}, true)


## Something solid thrown up: it falls, lies there for a while and is gone.
## what: "earth", "steel" or "blood" (which leaves a spot).
func bit(at: Vector3, size: float, vel: Vector3, what := "earth", stay := 6.0) -> void:
	var s: Dictionary = _bits[_bit_cursor]
	_bit_cursor = (_bit_cursor + 1) % _bits.size()
	var mi: MeshInstance3D = s["mi"]
	mi.mesh = _rocks[randi() % _rocks.size()]
	mi.material_override = {"earth": _earth, "wood": _wood, "brick": _brick, "steel": _steel, "blood": _wet}.get(what, _earth)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if size > 0.1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.global_position = at
	mi.rotation = Vector3(randf(), randf(), randf()) * TAU
	mi.scale = Vector3.ONE * size
	mi.visible = true
	s.merge({"on": true, "vel": vel, "spin": Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9)), "what": what, "stay": stay, "down": false, "bounces": 0, "size": size}, true)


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
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var n := normal.normalized() if normal.length_squared() > 0.01 else Vector3.UP
	mi.global_position = pos + n * 0.025
	mi.basis = Basis(Quaternion(Vector3.UP, n)) * Basis(Vector3.UP, randf() * TAU)
	_decals.append(mi)
	if _decals.size() > VfxConfig.POOL_DECALS:
		_decals.pop_front().queue_free()


func _spot(p: Vector3, size: float) -> void:
	if battle.river != null and battle.river.water_state_at(p.x, p.z) in ["deep", "ford"]:
		return
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size * randf_range(0.6, 1.0))
	qm.orientation = PlaneMesh.FACE_Y
	mi.mesh = qm
	mi.material_override = _spot_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var n: Vector3 = battle.terrain.normal_at(p.x, p.z)
	mi.global_position = Vector3(p.x, _ground(p), p.z) + n * 0.012
	mi.basis = Basis(Quaternion(Vector3.UP, n)) * Basis(Vector3.UP, randf() * TAU)
	_spots.append(mi)
	if _spots.size() > VfxConfig.POOL_SPOTS:
		_spots.pop_front().queue_free()


# ---------------------------------------------------------------- lasting fire and smoke

## Hangs a column on holder. size: width and height in metres. fire: 0 only smoke, 1 a blaze.
## Every light that burns for a while: fires and flares (LivingLight says which of them cast shadows).
func glowing() -> Array:
	var out := []
	for e in _carried:
		if e["light"] != null and not e["horizon"]:
			out.append(e["light"])
	for fl in _flares:
		if is_instance_valid(fl["light"]):
			out.append(fl["light"])
	return out


## Is there something burning this close?
func fire_near(p: Vector3, reach: float) -> bool:
	for e in _carried:
		if float(e["fire"]) > 0.0 and (e["at"] as Vector3).distance_squared_to(p) < reach * reach:
			return true
	return false


func carry(holder: Node3D, size: Vector2, col: Color, dense: float, fire: float, horizon := false) -> void:
	var mi := _box(_big[0]["mi"].mesh, _mats[1])
	var c := col.srgb_to_linear()
	mi.set_instance_shader_parameter("tint", Vector4(c.r, c.g, c.b, 0.62 / size.x))
	var light: OmniLight3D = null
	if fire > 0.0:
		light = OmniLight3D.new()
		light.light_color = Color(1.0, 0.68, 0.40)
		light.omni_range = size.x * 3.4
		light.omni_attenuation = 1.5
		add_child(light)
	_carried.append({"holder": holder, "mi": mi, "light": light, "size": size, "fire": fire, "dense": dense, "seed": randf() * 10.0, "age": 60.0 if horizon else 0.0, "horizon": horizon, "ember": 0.0, "out": 0.0, "at": holder.global_position})
	if _carried.size() > VfxConfig.MAX_SMOKE_COLUMNS:
		for i in _carried.size():
			if not _carried[i]["horizon"]:
				_drop(_carried[i])
				_carried.remove_at(i)
				break


## Fire that streams back from a burning aircraft. Whoever asks for it moves it with set_stream() and frees it.
func stream() -> MeshInstance3D:
	var mi := _box(_big[0]["mi"].mesh, _mats[1])
	mi.set_instance_shader_parameter("tint", Vector4(0.012, 0.011, 0.011, 0.42))
	mi.set_meta("seed", randf() * 10.0)
	return mi


## root: where it burns; back: the way the air tears it; size: width and length; heat: 0..1.2
func set_stream(mi: MeshInstance3D, root: Vector3, back: Vector3, size: Vector2, heat: float) -> void:
	mi.visible = heat > 0.02
	var b := Basis(Quaternion(Vector3.UP, back)) if back.y > -0.999 else Basis(Vector3.RIGHT, PI)
	mi.global_transform = Transform3D(b * Basis.from_scale(Vector3(size.x, size.y, size.x)), root + back * size.y * 0.47)
	mi.set_instance_shader_parameter("a", Vector4(8.0, 0.0, mi.get_meta("seed"), 3.4 * minf(1.0, heat * 1.5)))
	mi.set_instance_shader_parameter("b", Vector4(0.0, 0.0, heat, 26.0))


func _drop(e: Dictionary) -> void:
	e["mi"].queue_free()
	if e["light"] != null:
		e["light"].queue_free()


func _update_flares(dt: float, wind: Vector3) -> void:
	if _flares.is_empty():
		return
	var kept: Array = []
	for fl in _flares:
		var root: Node3D = fl["root"]
		if not is_instance_valid(root):
			continue
		fl["age"] = float(fl["age"]) + dt
		var age: float = float(fl["age"])
		var life: float = float(fl["life"])
		if age >= life:
			root.queue_free()
			continue
		var p: Vector3 = root.global_position
		var g_y := _ground(p) + 1.2
		if p.y > g_y:
			p.y = maxf(g_y, p.y - 0.78 * dt)
			p.x += wind.x * 0.25 * dt
			p.z += wind.z * 0.25 * dt
			root.global_position = p
		root.rotation.z = sin(age * 1.9 + float(fl["seed"])) * 0.12
		root.rotation.x = cos(age * 1.5 + float(fl["seed"])) * 0.09
		var fade := clampf(age / 0.5, 0.0, 1.0) * clampf((life - age) / 3.5, 0.0, 1.0)
		var sputter := 0.90 + 0.10 * sin(age * 21.0) + 0.06 * sin(age * 37.0 + 1.4)
		var lgt: OmniLight3D = fl["light"]
		lgt.light_energy = float(fl["energy"]) * fade * sputter
		var halo: MeshInstance3D = fl.get("halo")
		if halo != null and is_instance_valid(halo):
			var hs := (1.7 + 0.35 * sputter) * maxf(0.1, fade)
			halo.scale = Vector3.ONE * hs
		fl["smoke_t"] = float(fl["smoke_t"]) - dt
		if float(fl["smoke_t"]) <= 0.0 and p.y > g_y + 2.0:
			fl["smoke_t"] = 0.30
			cloud(PUFF, p + Vector3(0, 1.05, 0), Vector3(0.75, 0.75, 0.75), {
				"life": 3.8, "col": Color(0.86, 0.83, 0.76), "dense": 0.62, "grow": 2.3,
				"vel": Vector3(0.0, 0.55, 0.0), "wind": 0.45, "boil": 0.4, "grain": 0.5,
			})
			spark(p, randf_range(0.04, 0.07), randf_range(0.45, 0.9),
				Vector3(randf_range(-0.8, 0.8), randf_range(-1.6, -0.3), randf_range(-0.8, 0.8)),
				Color(1.0, 0.94, 0.72), 2.5)
		kept.append(fl)
	_flares = kept


## Spawns a physical WWII parachute magnesium illumination flare ~10.0m above target pos (visible in tactical camera).
func spawn_flare(pos: Vector3, life := 36.0, radius := 75.0) -> void:
	var root := Node3D.new()
	var gy := _ground(pos)
	root.position = Vector3(pos.x, gy + 10.0, pos.z)
	add_child(root)

	# White-hot burning magnesium core
	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.19
	sm.height = 0.38
	core.mesh = sm
	var cmat := StandardMaterial3D.new()
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmat.albedo_color = Color(6.5, 5.8, 4.0, 1.0)
	core.material_override = cmat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core)

	# 100% circular analytical GLSL radial glow halo (eliminates any square/blocky quad border at night!)
	var halo := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1.0, 1.0)
	halo.mesh = qm
	var hsh := Shader.new()
	hsh.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}
void fragment() {
	vec2 uv = (UV - vec2(0.5)) * 2.0;
	float r = length(uv);
	float edge = 1.0 - smoothstep(0.62, 0.98, r);
	float inner = exp(-r * r * 8.5);
	float outer = pow(clamp(1.0 - r, 0.0, 1.0), 3.6) * 0.48;
	float a = clamp((inner + outer) * edge, 0.0, 1.0);
	ALBEDO = mix(vec3(1.0, 0.84, 0.48), vec3(1.0, 0.98, 0.88), inner) * a;
	ALPHA = a * 0.82;
}
"""
	var hmat := ShaderMaterial.new()
	hmat.shader = hsh
	halo.material_override = hmat
	halo.scale = Vector3.ONE * 2.2
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(halo)

	# Historically proportioned white silk parachute canopy (~1.1m diameter) warmly underlit
	var chute := MeshInstance3D.new()
	var cm := SphereMesh.new()
	cm.radius = 0.56
	cm.height = 0.42
	cm.is_hemisphere = true
	chute.mesh = cm
	chute.position = Vector3(0.0, 1.55, 0.0)
	var chmat := StandardMaterial3D.new()
	chmat.albedo_color = Color(0.96, 0.94, 0.86)
	chmat.emission_enabled = true
	chmat.emission = Color(1.0, 0.88, 0.62)
	chmat.emission_energy_multiplier = 0.45
	chmat.roughness = 0.9
	chmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	chute.material_override = chmat
	chute.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(chute)

	# Thin suspension shroud connecting canister to canopy
	var cord := MeshInstance3D.new()
	var cord_m := CylinderMesh.new()
	cord_m.top_radius = 0.015
	cord_m.bottom_radius = 0.010
	cord_m.height = 1.55
	cord.mesh = cord_m
	cord.position = Vector3(0.0, 0.78, 0.0)
	var cord_mat := StandardMaterial3D.new()
	cord_mat.albedo_color = Color(0.75, 0.72, 0.65)
	cord.material_override = cord_mat
	cord.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(cord)

	# Warm magnesium OmniLight3D with focused contrast pool against dark moonlit night
	var lgt := OmniLight3D.new()
	lgt.light_color = Color(1.0, 0.90, 0.68)
	lgt.light_energy = 24.0
	lgt.omni_range = radius * 0.88
	lgt.omni_attenuation = 1.55
	lgt.shadow_enabled = false
	root.add_child(lgt)

	_flares.append({
		"root": root, "light": lgt, "halo": halo, "age": 0.0, "life": life,
		"energy": 24.0, "smoke_t": 0.05, "seed": randf() * TAU,
	})


## Launches a physical smoking canister (tank Nebelkerzen/TDA) along an arc with a crisp white flight trail;
## when it lands, it pops into a compact tactical smoke screen (~8-12m) without covering the whole viewport.
func launch_smoke_canister(from: Vector3, to: Vector3, radius := 5.4, duration := 20.0, team := 0, callout_txt := "") -> void:
	var pot := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.06
	cm.bottom_radius = 0.06
	cm.height = 0.22
	pot.mesh = cm
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.55, 0.58, 0.54)
	pmat.roughness = 0.72
	pot.material_override = pmat
	pot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pot)
	pot.global_position = from
	var flight_t := clampf(0.45 + from.distance_to(to) * 0.025, 0.45, 0.85)
	var vel := (to - from) / flight_t
	vel.y += 0.5 * FALL * flight_t
	# Crisp muzzle pop spark at the discharger tube
	spark(from, 0.09, 0.24, vel.normalized() * 7.5 + Vector3(0.0, 2.0, 0.0), Color(1.0, 0.92, 0.72))
	_smoke_pots.append({
		"node": pot, "pos": from, "vel": vel, "landed": false, "bounces": 0,
		"radius": radius, "duration": duration, "team": team, "callout": callout_txt,
		"trail_t": 0.04, "burn_left": 0.0, "puff_t": 0.0,
	})


## A smoke pot starts to burn (smoke_bank.gd): the same record that blocks sight in main.gd.
func burn_smoke(sm: Dictionary) -> void:
	bank.add(sm)
	flash(sm["at"] + Vector3(0.0, 0.25, 0.0), Color(0.96, 0.94, 0.86), 1.2, 3.0, 0.09)


func _update_smoke_pots(dt: float, wind: Vector3) -> void:
	if _smoke_pots.is_empty():
		return
	var kept: Array = []
	for sp in _smoke_pots:
		var node: MeshInstance3D = sp["node"]
		if not is_instance_valid(node):
			continue
		if not bool(sp["landed"]):
			var vel: Vector3 = sp["vel"]
			vel.y -= FALL * dt
			var p: Vector3 = (sp["pos"] as Vector3) + vel * dt
			var gy := _ground(p) + 0.06
			sp["trail_t"] = float(sp["trail_t"]) - dt
			if float(sp["trail_t"]) <= 0.0:
				sp["trail_t"] = 0.024
				trails.feed("canister", p, {"reach": 2.2, "gap": 0.35, "life": 2.0, "size": 0.20, "grow": 3.2, "col": Color(0.62, 0.63, 0.62),
					"dense": 2.2, "vel": Vector3(0.0, 0.15, 0.0), "wind": 0.10, "grain": 0.75, "boil": 0.5, "come": 0.08})
			if p.y <= gy:
				p.y = gy
				var b_cnt: int = int(sp["bounces"])
				if b_cnt < 1 and absf(vel.y) > 2.2:
					vel = Vector3(vel.x * 0.35, -vel.y * 0.28, vel.z * 0.35)
					sp["bounces"] = b_cnt + 1
				else:
					sp["landed"] = true
					sp["burn_left"] = float(sp["duration"])
					sp["puff_t"] = 0.2
					vel = Vector3.ZERO
					if battle != null:
						battle.deploy_smoke_screen(p, float(sp["radius"]), float(sp["duration"]), int(sp["team"]), String(sp["callout"]))
			sp["pos"] = p
			sp["vel"] = vel
			node.global_position = p
			node.rotation += Vector3(9.0, 4.0, 6.0) * dt
			kept.append(sp)
		else:
			sp["burn_left"] = float(sp["burn_left"]) - dt
			if float(sp["burn_left"]) <= 0.0:
				node.queue_free()
				continue
			kept.append(sp)
	_smoke_pots = kept


func _burn(dt: float) -> void:
	var wind := get_wind_vector()
	var blow := wind.normalized() * minf(0.84, wind.length() * 0.48)
	var keep: Array = []
	for e in _carried:
		e["age"] += dt
		if is_instance_valid(e["holder"]):
			e["at"] = e["holder"].global_position
		else:
			e["out"] += dt / 3.0  # put out: the rest of the smoke drifts off
			if e["out"] >= 1.0:
				_drop(e)
				continue
		var k: float = e["holder"].scale.x if is_instance_valid(e["holder"]) else e.get("k", 1.0)
		e["k"] = k
		var up := minf(1.0, 0.35 + e["age"] / 5.0)  # it has to rise first
		var size := Vector3(e["size"].x, e["size"].y * up, e["size"].x) * k
		var mi: MeshInstance3D = e["mi"]
		mi.visible = true
		mi.global_transform = Transform3D(Basis.from_scale(size), e["at"] + Vector3(0.0, size.y * 0.5 - 0.15, 0.0))
		var alive: float = 1.0 - e["out"]
		var fire: float = e["fire"] * alive * alive * minf(1.0, 0.3 + e["age"] * 0.6)
		mi.set_instance_shader_parameter("a", Vector4(COLUMN, 0.0, e["seed"], e["dense"] * alive))
		mi.set_instance_shader_parameter("b", Vector4(blow.x, blow.z, fire, size.y * 0.16))
		if e["light"] != null:
			var l: OmniLight3D = e["light"]
			# Flames lick and duck without a beat, and the shadows sway with them.
			var beat := _clock * 5.2 + float(e["seed"]) * 57.0
			var lick := Vector3(_flicker.get_noise_1d(beat), _flicker.get_noise_1d(beat + 300.0), _flicker.get_noise_1d(beat + 600.0))
			l.global_position = e["at"] + Vector3(blow.x * 0.3, 0.32, blow.z * 0.3) * size.x + lick * Vector3(0.16, 0.10, 0.16) * size.x
			l.light_energy = fire * 4.2 * (1.0 + 0.55 * _flicker.get_noise_1d(beat * 1.7 + 900.0) + 0.25 * _flicker.get_noise_1d(beat * 4.1))
		e["ember"] -= dt
		if fire > 0.4 and e["ember"] <= 0.0:
			e["ember"] = randf_range(0.11, 0.38)
			var far_b := _far(e["at"])
			if far_b < VfxConfig.LOD_DIST_MEDIUM:
				var w := size.x * 0.11
				spark(e["at"] + Vector3(randf_range(-w, w), 0.35, randf_range(-w, w)), randf_range(0.05, 0.10), randf_range(1.0, 2.4),
					Vector3(randf_range(-0.55, 0.55), randf_range(1.8, 3.8), randf_range(-0.55, 0.55)) + wind * 0.38, Color(1.0, 0.58, 0.18), -0.35)
		keep.append(e)
	_carried = keep


# ---------------------------------------------------------------- shells, mortars and grenades

## Realistic, dirty Gates-of-Hell / Fury ground & structure explosions with RTX 4050 distance LOD:
## - White-hot flash, over in a tenth of a second (no cartoon fireball)
## - Earth thrown up in ragged jets out of one hole (ERUPT), raining back
## - The dust it drives out, standing round the crater as one body for some seconds (blast_dust.gd)
## - Physical bouncing clods, brick shards, wood splinters & sharp hot shrapnel sparks
func contextual_explosion(pos: Vector3, caliber: String = "artillery", k := -1.0) -> void:
	if battle.river != null and battle.river.water_state_at(pos.x, pos.z) in ["deep", "ford"]:
		water_splash(pos, caliber)
		return
	if k < 0.0:
		k = VfxConfig.BURST_SIZE.get(caliber, 0.8)
	var far := _far(pos)
	var lod_near := far < 85.0
	var lod_mid := far < 175.0
	var ground := _ground(pos)
	var wind := get_wind_vector()
	var surf := _classify_surface(pos)
	var dirt := Color(0.44, 0.36, 0.27)
	var dust := Color(0.58, 0.51, 0.41)
	var smoke_top := Color(0.68, 0.64, 0.58)
	if surf == "urban":
		dirt = Color(0.48, 0.44, 0.39)
		dust = Color(0.64, 0.60, 0.54)
		smoke_top = Color(0.70, 0.67, 0.62)
	elif surf == "asphalt":
		dirt = Color(0.36, 0.36, 0.35)
		dust = Color(0.52, 0.51, 0.49)
		smoke_top = Color(0.62, 0.61, 0.60)
	elif surf == "winter":
		dirt = Color(0.48, 0.48, 0.50)
		dust = Color(0.82, 0.84, 0.88)
		smoke_top = Color(0.78, 0.80, 0.84)
	# The light comes first: white-hot and gone in a tenth of a second.
	flash(pos + Vector3(0.0, 0.9 * k, 0.0), Color(1.0, 0.80, 0.52), 26.0 * k, 30.0 * k, 0.10)
	flash(pos + Vector3(0.0, 0.5 * k, 0.0), Color(1.0, 0.50, 0.18), 7.0 * k, 13.0 * k, 0.34)
	var lean := Vector2(wind.x, wind.z) * 0.12
	if pos.y - ground < 1.0:
		var foot := Vector3(pos.x, ground - 0.10, pos.z)
		var soil := dirt.lerp(Color(0.13, 0.105, 0.08), 0.48) if surf != "urban" else dirt.lerp(Color(0.16, 0.14, 0.13), 0.35)
		var spent := Color(0.36, 0.335, 0.305)  # burnt filling and fine soil together
		cloud(PUFF, foot + Vector3(0.0, 0.8 * k, 0.0), Vector3(5.0, 3.6, 5.0) * k, {
			"life": 0.30, "col": Color(0.70, 0.42, 0.16), "dense": 6.0, "fire": 2.2, "instant": true, "grow": 1.55, "vel": Vector3(0.0, 2.0, 0.0), "boil": 9.0})
		# The earth goes up in ragged jets and rains back.
		cloud(ERUPT, foot, Vector3(14.0, 10.5, 14.0) * k, {
			"life": 2.1 + 0.7 * k, "col": soil, "dense": 7.5, "fire": 1.3, "instant": true, "boil": 0.5, "grain": 0.30 / maxf(0.45, k)})
		# What stays: one bank of dust round the hole and over it.
		blasts.burst(foot, k, soil.lerp(spent, 0.35), dust.lerp(spent, 0.45), far)
		# 6. Physical bouncing clods / bricks / wood splinters (LOD-scaled for steady 60+ FPS on RTX 4050)
		var bit_count := (int(38 * k) + 6) if lod_near else ((int(16 * k) + 3) if lod_mid else 4)
		for _i in bit_count:
			var a := randf() * TAU
			var out := randf_range(0.8, 4.8) * k
			var mat_kind := "earth"
			if surf == "urban":
				var rr := randf()
				mat_kind = "brick" if rr < 0.48 else ("wood" if rr < 0.78 else "earth")
			bit(foot + Vector3(randf_range(-0.4, 0.4), 0.28, randf_range(-0.4, 0.4)),
				randf_range(0.05, 0.13) * (2.0 if randf() < 0.18 else 1.0) * minf(1.05, k + 0.28),
				Vector3(cos(a) * out * 1.25, randf_range(4.8, 13.8) * sqrt(k), sin(a) * out * 1.25),
				mat_kind, randf_range(5.5, 13.0))
	else:
		# Structural / armor airburst hit
		var spent_wall := dirt.lerp(Color(0.15, 0.14, 0.13), 0.45)
		cloud(PUFF, pos, Vector3.ONE * 1.9 * k, {"life": 0.18, "col": Color(0.42, 0.26, 0.12), "dense": 4.2, "fire": 1.9, "grow": 1.6, "boil": 7.5})
		blasts.burst(pos - Vector3(0.0, 0.6 * k, 0.0), k * 0.72, spent_wall, dust.lerp(spent_wall, 0.45), far, {"tall": 0.55, "wide": 0.75})
		var s_bits := int(14 * k) if lod_near else int(7 * k)
		for _i in s_bits:
			var mk := "brick" if (surf == "urban" and randf() < 0.55) else "steel"
			bit(pos, randf_range(0.04, 0.13), Vector3(randf_range(-5.5, 5.5), randf_range(1.2, 6.8), randf_range(-5.5, 5.5)) * k, mk, randf_range(4.5, 9.5))
	# 7. Crisp incandescent shrapnel sparks in an upward cone
	var sp_count := (int(14 * k) + 3) if lod_near else (int(7 * k) if lod_mid else 2)
	for _i in sp_count:
		var scol := Color(1.0, 0.86, 0.46) if randf() < 0.35 else Color(1.0, 0.54, 0.18)
		spark(pos + Vector3(0.0, 0.2, 0.0), randf_range(0.055, 0.12), randf_range(0.22, 0.62),
			Vector3(randf_range(-8.0, 8.0), randf_range(3.5, 12.5), randf_range(-8.0, 8.0)) * k, scol)
	_trigger_shake(pos, clampf(0.95 * k, 0.24, 1.0))


func water_splash(pos: Vector3, caliber: String = "artillery") -> void:
	var k: float = VfxConfig.BURST_SIZE.get(caliber, 0.8)
	var at := Vector3(pos.x, battle.river.water_y, pos.z)
	cloud(BURST, at, Vector3(6.0, 9.5, 6.0) * k, {"life": 2.4, "col": Color(0.80, 0.84, 0.86), "dense": 6.0, "boil": -2.0, "grain": 0.16 / k})
	blasts.burst(at, k * 0.8, Color(0.60, 0.63, 0.63), Color(0.54, 0.57, 0.57), _far(pos), {"life": 3.2 + k, "tall": 0.4, "dense": 0.30})
	_trigger_shake(pos, float(VfxConfig.CALIBER_TRAUMA.get(caliber, 0.35)) * 0.7)


## One step of a man in the river: rings, a few drops, spray when he runs.
func wade(at: Vector3, speed: float, way: Vector3) -> void:
	if _far(at) > 90.0:
		return
	var k := clampf(speed / 2.4, 0.3, 1.2)
	waves.push(at + way * 0.10, 0.17, 0.016 + 0.030 * k, 0.02 + 0.07 * k, 0.05, 0.09)
	waves.push(at - way * 0.20, 0.24, -0.008 * k, 0.04 * k, 0.05, 0.14)


## Tracks or wheels in the ford: a bow wave to both sides and a churned wake.
func plough(pos: Vector3, fwd: Vector3, half_w: float, speed: float) -> void:
	if _far(pos) > 175.0:
		return
	var up := Vector3(pos.x, battle.river.water_y, pos.z)
	var k := clampf(absf(speed) / 3.0, 0.3, 1.2)
	var right := Vector3(-fwd.z, 0.0, fwd.x).normalized()
	var ahead := fwd.normalized() * signf(speed)
	for side: float in [-1.0, 1.0]:
		waves.push(up + right * side * half_w + ahead * 1.3, 0.34, 0.040 * k, 0.12 * k, 0.09, 0.12)
		waves.push(up + right * side * half_w - ahead * 1.5, 0.42, -0.018 * k, 0.14 * k, 0.10, 0.16)
	trails.feed("spray", up + ahead * 1.0 + Vector3(0.0, 0.05, 0.0), {"reach": 3.0, "gap": 0.35, "life": 0.9, "size": 0.42 + 0.2 * k, "grow": 1.7, "tracks": half_w,
		"col": Color(0.40, 0.42, 0.40), "dense": 1.5 * k, "flat": 0.62, "vel": Vector3(0.0, 0.35 * k, 0.0), "wind": 0.05, "grain": 1.1, "boil": -0.6, "come": 0.1})


## Solid shot that goes into the ground.
func dirt_burst(p: Vector3) -> void:
	cloud(BURST, p - Vector3(0.0, 0.1, 0.0), Vector3(2.2, 2.7, 2.2), {"life": 1.8, "col": Color(0.27, 0.21, 0.15), "dense": 7.0, "boil": 0.8, "grain": 0.42})
	for _i in 7:
		bit(p, randf_range(0.04, 0.11), Vector3(randf_range(-1.8, 1.8), randf_range(2.0, 5.5), randf_range(-1.8, 1.8)))


## Material-aware bullet impact (earth/mud spurt, wood splinters, masonry plaster/brick dust, or armor metal sparks).
func bullet_impact(p: Vector3, normal := Vector3.UP, mat_kind := "earth") -> void:
	var far := _far(p)
	if far > 115.0:
		return
	var n := normal.normalized() if normal.length_squared() > 0.01 else Vector3.UP
	match mat_kind:
		"metal":
			flash(p + n * 0.08, Color(1.0, 0.84, 0.42), 2.2, 3.2, 0.06)
			var sn := 9 if far < 65.0 else 4
			for _i in sn:
				var sd := (n + Vector3(randf_range(-0.55, 0.55), randf_range(-0.18, 0.55), randf_range(-0.55, 0.55))).normalized()
				var sc := Color(1.0, 0.88, 0.44) if randf() < 0.45 else Color(1.0, 0.58, 0.18)
				spark(p + n * 0.05, randf_range(0.022, 0.044), randf_range(0.14, 0.32), sd * randf_range(5.5, 13.0), sc)
			cloud(PUFF, p + n * 0.05, Vector3(0.14, 0.14, 0.14), {
				"life": 0.6, "col": Color(0.68, 0.69, 0.70), "dense": 1.75, "grow": 2.4,
				"vel": n * 0.8 + Vector3(0.0, 0.35, 0.0), "wind": 0.22, "boil": 0.7,
			})
		"masonry":
			cloud(PUFF, p + n * 0.08, Vector3(0.20, 0.20, 0.20), {
				"life": randf_range(0.5, 0.85), "col": Color(0.70, 0.67, 0.62), "dense": 3.0, "grow": 2.3,
				"vel": n * 1.15 + Vector3(0.0, 0.45, 0.0), "wind": 0.22, "boil": 0.75,
			})
			if far < 65.0:
				for _i in 4:
					bit(p + n * 0.06, randf_range(0.022, 0.052), n * randf_range(1.2, 3.2) + Vector3(randf_range(-1.1, 1.1), randf_range(0.4, 2.2), randf_range(-1.1, 1.1)), "brick", 3.5)
		"wood":
			cloud(PUFF, p + n * 0.06, Vector3(0.15, 0.15, 0.15), {
				"life": randf_range(0.55, 0.95), "col": Color(0.54, 0.44, 0.31), "dense": 3.2, "grow": 2.1,
				"vel": n * 0.95 + Vector3(0.0, 0.35, 0.0), "wind": 0.18, "boil": 0.65,
			})
			if far < 65.0:
				for _i in 4:
					bit(p + n * 0.06, randf_range(0.024, 0.058), n * randf_range(1.4, 3.8) + Vector3(randf_range(-1.2, 1.2), randf_range(0.6, 2.5), randf_range(-1.2, 1.2)), "wood", 3.5)
		_:
			# A rifle bullet is no shell: a thin pencil of dry dust as high as a man's shin, gone within half a second,
			# and a few crumbs. Nothing dark, nothing left hanging over the ground. No two alike.
			var k := randf_range(0.7, 1.15)
			var tilt := (Vector3.UP + Vector3(randf_range(-0.4, 0.4), 0.0, randf_range(-0.4, 0.4))).normalized()
			cloud(ERUPT, p - Vector3(0.0, 0.02, 0.0), Vector3(0.40, 0.52, 0.40) * k, {
				"life": randf_range(0.30, 0.45), "col": Color(0.40, 0.37, 0.305), "dense": 5.0, "instant": true, "boil": 0.4, "grain": 1.5, "dir": tilt,
			})
			if far < 45.0:
				for _i in 3:
					bit(p + Vector3(0.0, 0.02, 0.0), randf_range(0.006, 0.013), tilt * randf_range(1.2, 2.6) + Vector3(randf_range(-0.6, 0.6), 0.0, randf_range(-0.6, 0.6)), "earth", 1.2)


## A bullet in the ground: delegates to earth bullet impact.
func bullet_dirt(p: Vector3) -> void:
	bullet_impact(p, Vector3.UP, "earth")


func dust(p: Vector3, size: float, life := 1.1, vel := Vector3(0.0, 0.3, 0.0)) -> void:
	if _far(p) > 150.0:
		return
	cloud(PUFF, p + Vector3(0.0, size * 0.25, 0.0), Vector3(size, size * 0.45, size) * 0.75, {"life": life * 0.75, "col": Color(0.44, 0.37, 0.28), "dense": 1.3, "grow": 1.9, "vel": vel, "wind": 0.15})


## Physical destruction & tank-crush debris burst:
## - Wood/fences/sheds/straw: wood splinters + straw/dust cloud kicked up under tank tracks or blasts
## - Brick/clay/stone walls: dense volumetric plaster/masonry dust plume + rubble chunks + dark scorch
func structure_debris(pos: Vector3, box_sz: Vector3, kind: String, from: Vector3, crushed := false) -> void:
	if _far(pos) > 200.0:
		return
	var k := clampf(maxf(box_sz.x, maxf(box_sz.y, box_sz.z)) * 0.55, 0.6, 2.2)
	var away := Vector3(pos.x - from.x, 0.0, pos.z - from.z)
	away = away.normalized() if away.length_squared() > 0.01 else Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized()
	var is_wood := kind in ["wood", "plank", "log", "fence", "wattle", "straw", "crate", "shed"]
	var is_masonry := kind in ["brick", "clay", "stone", "stove", "concrete", "rubble"]
	var cloud_col := Color(0.44, 0.37, 0.26) if is_wood else (Color(0.56, 0.52, 0.46) if is_masonry else Color(0.40, 0.34, 0.25))
	var foot := Vector3(pos.x, _ground(pos) + 0.15, pos.z)
	# Volumetric plaster / splinter dust cloud
	cloud(PUFF, foot + Vector3(0.0, 0.5 * k, 0.0), Vector3(2.8, 2.0, 2.8) * k, {
		"life": 3.4 + 1.4 * k if not crushed else 2.2 + 0.8 * k,
		"col": cloud_col,
		"dense": 3.6 if is_masonry else 2.4,
		"grow": 1.85,
		"vel": away * (1.2 if crushed else 2.0) + Vector3(0.0, 1.3 if is_masonry else 0.75, 0.0),
		"wind": 0.35,
		"boil": 0.9,
		"grain": 0.32,
	})
	if is_masonry and not crushed:
		# Second higher plaster billow on masonry wall breach
		cloud(PUFF, pos + Vector3(0.0, 0.4 * k, 0.0), Vector3(2.2, 2.6, 2.2) * k, {
			"life": 4.8 + 1.5 * k, "col": cloud_col.lightened(0.08), "dense": 2.8, "grow": 2.1,
			"vel": Vector3(0.0, 1.7, 0.0), "wind": 0.45, "boil": 0.75, "grain": 0.28,
		})
	# Physical flying wood splinters or masonry/brick chunks
	var n_bits := clampi(int(9 * k) if not crushed else int(7 * k), 5, 16)
	var mat_k := "wood" if is_wood else "earth"
	for _i in n_bits:
		var spread := Vector3(randf_range(-2.6, 2.6), randf_range(1.6, 5.4 if not crushed else 3.4), randf_range(-2.6, 2.6))
		var vel := away * randf_range(1.5, 4.8) + spread
		var b_sz := randf_range(0.05, 0.16) * minf(1.3, k)
		bit(pos + Vector3(randf_range(-0.35, 0.35), randf_range(-0.1, 0.4), randf_range(-0.35, 0.35)), b_sz, vel, mat_k, randf_range(5.0, 12.0))


func roof_collapse_burst(pos: Vector3, footprint: Rect2) -> void:
	if _far(pos) > 240.0:
		return
	var span := clampf(maxf(footprint.size.x, footprint.size.y) * 0.45, 2.2, 5.5)
	blasts.burst(Vector3(pos.x, _ground(pos), pos.z), span * 0.27, Color(0.50, 0.45, 0.38), Color(0.56, 0.51, 0.44), _far(pos), {"life": 13.0, "tall": 1.1})
	for _i in 16:
		var a := randf() * TAU
		var r := randf_range(0.4, span * 0.6)
		bit(pos + Vector3(cos(a) * r, 1.0, sin(a) * r), randf_range(0.08, 0.22), Vector3(cos(a) * 2.8, randf_range(2.0, 6.2), sin(a) * 2.8), "wood", randf_range(6.0, 14.0))
	_trigger_shake(pos, 0.42)


# ---------------------------------------------------------------- a man is hit

## A dark mist out of his back, the dust beaten out of his coat, and a few drops that mark the ground.
func flesh_hit(p: Vector3, dir: Vector3, heavy := false) -> void:
	var far := _far(p)
	if far > 130.0:
		return
	var k := 1.5 if heavy else 1.0
	cloud(PUFF, p - dir * 0.06, Vector3.ONE * 0.16 * k, {"life": randf_range(0.4, 0.6), "col": Color(0.47, 0.42, 0.34), "dense": 2.0, "grow": 2.0, "vel": -dir * 0.7 + Vector3(0.0, 0.25, 0.0), "wind": 0.12, "boil": 0.5})
	cloud(PUFF, p + dir * 0.08, Vector3(0.10, 0.22, 0.10) * k, {"life": randf_range(0.18, 0.26), "col": Color(0.40, 0.035, 0.03), "dense": 4.0, "grow": 2.0, "dir": dir, "grain": 7.0, "vel": dir * randf_range(2.0, 3.0), "drag": 5.0})
	cloud(PUFF, p + dir * 0.12, Vector3(0.16, 0.30, 0.16) * k, {"life": randf_range(0.6, 0.85), "col": Color(0.30, 0.045, 0.04), "dense": 1.1, "grow": 2.4, "dir": dir, "grain": 4.5, "vel": dir * randf_range(1.0, 1.6) + Vector3(0.0, 0.15, 0.0), "drag": 3.5, "wind": 0.1})
	if far < 70.0:
		for _i in randi_range(4, 6) + (4 if heavy else 0):
			bit(p + dir * 0.08, randf_range(0.012, 0.028), dir * randf_range(0.6, 2.4) + Vector3(randf_range(-0.5, 0.5), randf_range(0.2, 1.3), randf_range(-0.5, 0.5)), "blood", 0.0)


## A man who came out of a burning tank or caught flamethrower spray: bright clothing flames + light haze (never a black oil pillar!).
func man_alight(man: Node3D, secs: float) -> void:
	var root := Node3D.new()
	man.add_child(root)
	root.position = Vector3(0.0, 0.35, 0.0)
	carry(root, Vector2(0.68, 1.25), Color(0.38, 0.35, 0.31), 1.20, 0.92)
	var tw := root.create_tween()
	tw.tween_interval(secs)
	tw.tween_callback(root.queue_free)


## Cleanly resets all transient clouds, sparks, lights, debris, flares, smoke canisters and carried fires (used by Sandbox CLEAR).
func clear_all() -> void:
	for pool in [_small, _big]:
		for s in pool:
			s["on"] = false
			if is_instance_valid(s["mi"]):
				(s["mi"] as Node3D).visible = false
	for sp in _sparks:
		sp["on"] = false
		if is_instance_valid(sp["mi"]):
			(sp["mi"] as Node3D).visible = false
	for l in _lights:
		l["on"] = false
		if is_instance_valid(l["light"]):
			(l["light"] as Light3D).visible = false
	for b in _bits:
		b["on"] = false
		if is_instance_valid(b["mi"]):
			(b["mi"] as Node3D).visible = false
	for e in _carried:
		if not bool(e.get("horizon", false)):
			_drop(e)
	_carried = _carried.filter(func(e): return bool(e.get("horizon", false)))
	for fl in _flares:
		if is_instance_valid(fl.get("root")):
			(fl["root"] as Node).queue_free()
	_flares.clear()
	for sp in _smoke_pots:
		if is_instance_valid(sp.get("node")):
			(sp["node"] as Node).queue_free()
	_smoke_pots.clear()
	trails.clear_all()
	bank.clear_all()
	blasts.clear_all()


# ---------------------------------------------------------------- guns and armour

## Tank and anti-tank guns: pressurised flame tongue (anchored to muzzle_socket so moving tanks never
## leave muzzle flash floating behind!), rolling propellant smoke, ground dust veil & hot powder sparks.
func gun_blast(p: Vector3, dir: Vector3, k := 1.0, anchor: Node3D = null) -> void:
	var f := dir.normalized()
	var valid_anc: Node3D = anchor if (anchor != null and is_instance_valid(anchor)) else null
	var anc_off: Vector3 = valid_anc.global_transform.affine_inverse() * p if valid_anc != null else Vector3.ZERO
	var flash_off: Vector3 = valid_anc.global_transform.affine_inverse() * (p + f * (0.35 * k)) if valid_anc != null else Vector3.ZERO
	flash(p + f * (0.35 * k), Color(1.0, 0.76, 0.38), 6.5 * k, 11.5 * k, 0.10, valid_anc, flash_off)
	# 1. Pressurised white-amber muzzle flame core strictly locked to the exact barrel tip `p`
	cloud(JET, p, Vector3(0.92, 2.4, 0.92) * k, {
		"life": 0.12, "col": Color(0.55, 0.42, 0.28), "dense": 4.2, "fire": 2.1, "dir": f, "boil": 10.0, "instant": true,
		"anchor": valid_anc, "anchor_off": anc_off, "anchor_dir": valid_anc != null,
	})
	# 2. Gritty dark-edged turbulent cordite propellant smoke (ZERO opaque white cotton-ball pillow!)
	cloud(JET, p + f * 0.10, Vector3(1.85, 3.6, 1.85) * k, {"life": 2.6, "col": Color(0.34, 0.33, 0.31), "dense": 1.42, "grow": 1.85, "dir": f, "vel": f * 1.5 + Vector3(0.0, 0.34, 0.0), "wind": 0.32, "boil": 1.65, "grain": 0.85})
	# 3. Delicate lingering dark cordite haze rising gently from the exact barrel tip
	cloud(PUFF, p + f * 0.06, Vector3(0.40, 0.40, 0.40) * k, {
		"life": 2.6, "col": Color(0.38, 0.37, 0.35), "dense": 0.48, "grow": 2.8,
		"vel": f * 0.25 + Vector3(0.0, 0.45, 0.0), "wind": 0.34, "boil": 1.05, "grain": 1.10
	})
	# 4. Hot unburnt propellant embers blown out of the barrel
	for _i in 10:
		spark(p + f * 0.14, randf_range(0.04, 0.08), randf_range(0.14, 0.32),
			(f + Vector3(randf_range(-0.24, 0.24), randf_range(-0.14, 0.18), randf_range(-0.24, 0.24))).normalized() * randf_range(8.0, 17.0),
			Color(1.0, 0.88, 0.48))
	# 5. Soft translucent sunlit ground dust veil beneath horizontal/low-angle cannon barrels (skip skyward AA!)
	var under := p + f * (0.55 * k)
	var g := _ground(under)
	if f.y < 0.32 and p.y - g < 3.2:
		var surf := _classify_surface(under)
		var dcol := Color(0.86, 0.88, 0.91) if surf == "winter" else Color(0.64, 0.58, 0.48)
		cloud(SHOCKWAVE, Vector3(under.x, g - 0.06, under.z), Vector3(6.4, 1.45, 6.4) * maxf(0.70, k), {
			"life": 2.8, "col": dcol, "dense": 1.30 * maxf(0.70, k), "grow": 1.36,
			"vel": f * (0.30 * k) + Vector3(0.0, 0.08, 0.0), "wind": 0.18, "boil": 1.15, "grain": 0.48
		})


## Subtle translucent engine exhaust haze trailing from the rear exhaust pipes (never obscures the hull).
func emit_exhaust(pos: Vector3, back_dir: Vector3, engine_kind: String, throttle_load: float) -> void:
	if _far(pos) > 125.0:
		return
	var diesel := engine_kind == "diesel"
	var load_k := clampf(throttle_load, 0.15, 1.0)
	trails.feed("diesel" if diesel else "petrol", pos, {"reach": 2.8, "way": back_dir.normalized(), "gap": 0.12, "life": 1.9, "size": 0.13 + 0.05 * load_k, "grow": 3.6,
		"col": Color(0.36, 0.38, 0.41) if diesel else Color(0.44, 0.45, 0.47), "dense": 3.6 if diesel else 2.4, "much": 0.35 + 0.65 * load_k,
		"vel": back_dir * (0.7 + 0.8 * load_k) + Vector3(0.0, 0.40 + 0.30 * load_k, 0.0), "wind": 0.28, "grain": 1.1, "boil": 0.9, "come": 0.06})


func armor_ricochet(pos: Vector3, normal: Vector3, bounce_dir: Vector3) -> void:
	var out := bounce_dir.normalized() if bounce_dir.length_squared() > 0.01 else normal.normalized()
	flash(pos + normal * 0.25, Color(1.0, 0.90, 0.52), 5.0, 7.5, 0.11)
	for _i in 24:
		var spread := Vector3(randf_range(-0.34, 0.34), randf_range(-0.12, 0.48), randf_range(-0.34, 0.34))
		var col := Color(1.0, 0.96, 0.72) if randf() < 0.5 else Color(1.0, 0.64, 0.20)
		spark(pos + normal * 0.08, randf_range(0.07, 0.14), randf_range(0.24, 0.58), (out + spread).normalized() * randf_range(7.0, 18.0), col)
	cloud(PUFF, pos + normal * 0.12, Vector3.ONE * 0.50, {"life": 1.1, "col": Color(0.70, 0.68, 0.64), "dense": 1.05, "grow": 2.6, "vel": out * 1.8 + normal * 0.6, "wind": 0.26, "boil": 1.2})
	_trigger_shake(pos, 0.18)


func armor_penetration(pos: Vector3, normal: Vector3, in_dir: Vector3) -> void:
	var out := normal.normalized() if normal.length_squared() > 0.01 else -in_dir.normalized()
	flash(pos + out * 0.22, Color(1.0, 0.62, 0.22), 6.0, 8.5, 0.15)
	# Smoke and paint dust out of the hole, no flame: a tongue of fire here came loose from the tank and sailed off on the wind.
	cloud(PUFF, pos + out * 0.2, Vector3.ONE * 0.62, {"life": 1.5, "col": Color(0.17, 0.16, 0.15), "dense": 3.2, "grow": 2.3, "vel": out * 1.4 + Vector3(0.0, 0.5, 0.0), "wind": 0.3, "boil": 1.6})
	for _i in 18:
		spark(pos + out * 0.1, randf_range(0.08, 0.15), randf_range(0.28, 0.65), (out + Vector3(randf_range(-0.55, 0.55), randf_range(0.15, 0.85), randf_range(-0.55, 0.55))).normalized() * randf_range(4.5, 12.0), Color(1.0, 0.72, 0.26))
	for _i in 6:
		bit(pos + out * 0.1, randf_range(0.035, 0.085), (out + Vector3(randf_range(-0.5, 0.5), randf_range(0.15, 0.85), randf_range(-0.5, 0.5))) * randf_range(2.2, 5.8), "steel")
	_trigger_shake(pos, 0.30)


func cordite_puff(at: Vector3, dir: Vector3) -> void:
	# A thin grey breath drawn out along the barrel; smokeless powder leaves next to nothing.
	if _far(at) > 60.0:
		return
	cloud(PUFF, at + dir * 0.16, Vector3(0.07, 0.26, 0.07), {
		"life": randf_range(0.30, 0.50), "col": Color(0.46, 0.45, 0.43), "dense": 0.8, "grow": 2.0, "dir": dir,
		"vel": dir * randf_range(0.7, 1.2) + Vector3(0.0, 0.08, 0.0), "drag": 4.0, "wind": 0.3, "boil": 0.4, "grain": 4.0,
	})


func emit_track_dust(pos: Vector3, fwd: Vector3, half_w: float, speed: float) -> void:
	if battle.river != null and battle.river.water_over(battle.terrain, pos.x, pos.z) > 0.0:
		plough(pos, fwd, half_w, speed)
		return
	if absf(speed) < VfxConfig.TRACK_DUST_MIN_SPEED or _far(pos) > 175.0 or battle.weather.raining:
		return
	var surf := _classify_surface(pos)
	var back := -fwd.normalized() * signf(speed)
	var k := clampf(absf(speed) / 5.5, 0.35, 1.0)
	trails.feed("dust", pos + back * 1.5 + Vector3(0.0, 0.16, 0.0), {"reach": 3.5, "gap": 0.7, "life": 3.8, "size": 0.80 + 0.35 * k, "grow": 2.3, "tracks": half_w,
		"col": Color(0.84, 0.86, 0.9) if surf == "winter" else Color(0.47, 0.42, 0.345), "dense": 5.0, "much": (0.35 if surf == "asphalt" else 1.0) * (0.35 + 0.65 * k),
		"flat": 0.80, "vel": back * 0.35 + Vector3(0.0, 0.34 * k, 0.0), "wind": 0.16, "grain": 0.42, "boil": 0.45, "come": 0.12, "stay": 0.15})


# ---------------------------------------------------------------- the end of a tank

## Knocked out: the wreck is cover from now on. What burns is up to the tank itself.
func on_tank_destroyed(tank) -> void:
	if tank == null or not is_instance_valid(tank):
		return
	var pos: Vector3 = tank.global_position
	var ground_y := _ground(pos)
	var lw := float(tank.def.get("width", 2.4)) * WorldMetrics.VEHICLE_SCALE
	var ll := float(tank.def.get("length", 5.0)) * WorldMetrics.VEHICLE_SCALE
	if battle.grid != null:
		battle.grid.block_box(Vector3(pos.x, ground_y + 1.0, pos.z), Vector3(lw, 2.0, ll))
		tank.set_meta("wreck_fx", [Vector3(pos.x, ground_y + 1.0, pos.z), Vector3(lw, 2.0, ll)])
	if battle.cover != null and battle.cover.has_method("rebuild_around"):
		battle.cover.rebuild_around(pos, 6.0)


## The charges catch: pressurised incandescent flame jet & ember shower LOCKED directly to the turret hatch!
func hatch_jets(tank, secs: float) -> void:
	var anchor: Node3D = tank
	var a_off := Vector3(0.0, (float(tank.def["hull_height"]) + 0.42) * WorldMetrics.VEHICLE_SCALE, 0.0)
	if tank.model != null and tank.model.turret != null:
		anchor = tank.model.turret
		a_off = Vector3(0.0, 0.34, 0.0)
	var hole: Vector3 = anchor.global_transform * a_off
	var up := (Vector3.UP + Vector3(randf_range(-0.06, 0.06), 0.0, randf_range(-0.06, 0.06))).normalized()
	# Physically anchored directly inside the open cupola so it NEVER floats detached even if the tank is rolling!
	var wind := get_wind_vector()
	cloud(FLAME, hole - Vector3(0.0, 0.10, 0.0), Vector3(2.3, 4.0, 2.3), {
		"life": secs * 1.05, "col": Color(0.30, 0.20, 0.12), "dense": 2.0, "fire": 1.7, "lean": Vector2(wind.x, wind.z) * 0.12,
		"dir": up, "boil": 6.5, "grow": 1.1, "grain": 0.34, "anchor": anchor, "anchor_off": a_off,
	})
	cloud(COLUMN, hole + Vector3(0.0, 0.9, 0.0), Vector3(3.4, 6.5, 3.4), {
		"life": secs * 1.35, "col": Color(0.13, 0.115, 0.10), "dense": 4.2, "come": 0.5, "lean": Vector2(wind.x, wind.z) * 0.22,
		"dir": up, "boil": 3.2, "grow": 1.3, "anchor": anchor, "anchor_off": a_off + Vector3(0.0, 0.55, 0.0),
	})
	flash(hole + Vector3(0.0, 0.9, 0.0), Color(1.0, 0.58, 0.18), 8.0, 13.5, secs * 1.35, anchor, a_off + Vector3(0.0, 0.9, 0.0))
	for _i in 22:
		var ecol := Color(1.0, 0.86, 0.45) if randf() < 0.4 else Color(1.0, 0.52, 0.16)
		spark(hole, randf_range(0.04, 0.085), randf_range(0.65, 1.45), Vector3(randf_range(-1.4, 1.4), randf_range(5.0, 11.5), randf_range(-1.4, 1.4)), ecol)
	_trigger_shake(hole, 0.18)


## What burned on the turret does not fly away with it: the flame goes out, the smoke is left to the wind.
func _let_go(node: Node3D) -> void:
	if node == null:
		return
	for s in _small + _big:
		if s["on"] and s.get("anchor", null) == node:
			s["anchor"] = null
			s["vel"] = Vector3(0.0, 0.6, 0.0)
			s["wind"] = 0.3
			if s["kind"] != COLUMN:
				s["on"] = false
				s["mi"].visible = false
	for s in _lights:
		if s["on"] and s.get("anchor", null) == node:
			s["life"] = minf(s["life"], 0.05)
			s["anchor"] = null


## The shells go up all at once: hatch and tools fly, sometimes the turret.
## fate: "thrown", "askew" or "stays".
func detonate_tank(tank, fate: String) -> void:
	var at: Vector3 = tank.global_transform * Vector3(0.0, float(tank.def["hull_height"]) * 0.8 * WorldMetrics.VEHICLE_SCALE, 0.0)
	var ground := Vector3(at.x, _ground(at), at.z)
	var wind := get_wind_vector()
	flash(at + Vector3(0.0, 1.2, 0.0), Color(1.0, 0.80, 0.52), 30.0, 38.0, 0.11)
	flash(at + Vector3(0.0, 1.0, 0.0), Color(1.0, 0.56, 0.22), 11.0, 18.0, 0.5)
	cloud(PUFF, at + Vector3(0.0, 0.5, 0.0), Vector3(3.2, 3.0, 3.2), {"life": 0.55, "col": Color(0.28, 0.2, 0.13), "dense": 5.0, "fire": 1.6, "grow": 1.7, "vel": Vector3(0.0, 3.0, 0.0), "boil": 5.0})
	cloud(ERUPT, ground, Vector3(13.0, 11.5, 13.0), {"life": 2.6, "col": Color(0.17, 0.14, 0.12), "dense": 6.0, "fire": 1.5, "instant": true, "boil": 0.6, "grain": 0.28})
	cloud(BURST, ground, Vector3(9.5, 8.5, 9.5), {"come": 0.5, "life": 6.0, "col": Color(0.31, 0.27, 0.23), "dense": 8.0, "lean": Vector2(wind.x, wind.z) * 0.1, "boil": 1.4, "grain": 0.10})
	blasts.burst(ground, 1.15, Color(0.20, 0.17, 0.15), Color(0.37, 0.34, 0.30), _far(at), {"life": 14.0, "tall": 1.35, "dense": 1.25})
	for _i in 22:
		spark(at, randf_range(0.07, 0.17), randf_range(0.5, 1.5), Vector3(randf_range(-6, 6), randf_range(3.0, 13.0), randf_range(-6, 6)), Color(1.0, 0.58, 0.2))
	for _i in 16:
		bit(at, randf_range(0.04, 0.16), Vector3(randf_range(-5, 5), randf_range(3.0, 9.0), randf_range(-5, 5)), "steel", randf_range(20.0, 60.0))
	var n: Vector3 = battle.terrain.normal_at(at.x, at.z)
	_spawn_ground_decal(ground, n, float(tank.def.get("length", 5.0)) * 1.25, _tex_scorch, Color(0.95, 0.95, 0.95, 0.9))
	_trigger_shake(at, float(VfxConfig.CALIBER_TRAUMA["cookoff"]))
	# The hatch always goes. The turret flies now and then; more often it is knocked askew, or just burns out where it is.
	var m = tank.model
	_let_go(m.turret)
	if m.turret != null and not m.turret_off:
		if m.hatch != null:
			m._hatch_rest = m.hatch.position
			throw(m.hatch, Vector3(randf_range(-3, 3), randf_range(8.0, 11.0), randf_range(-3, 3)), 9.0)
		if fate == "thrown":
			m.open_well()
			m.turret_off = true
			var a := randf() * TAU
			var far := float(tank.def.get("length", 5.0)) * randf_range(0.55, 1.0)
			var up := randf_range(7.0, 9.5)
			throw(m.turret, Vector3(cos(a), 0.0, sin(a)) * far / (2.0 * up / FALL) + Vector3(0.0, up, 0.0), randf_range(1.5, 2.6))
		else:
			m.wreck_turret(fate == "askew")
	for piece in m.loose:
		if is_instance_valid(piece) and piece.visible and randf() < 0.75:
			throw(piece, (piece.global_position - at).normalized() * randf_range(1.5, 4.0) + Vector3(0.0, randf_range(3.0, 7.0), 0.0), 8.0)
	m.loose = []


## Tears a part off its tank and lets it fly. It lands with its weight and stays where it lies.
func throw(part: Node3D, vel: Vector3, spin: float) -> void:
	var hull := AABB()
	var first := true
	var inv := part.global_transform.affine_inverse()
	for mi in part.find_children("*", "MeshInstance3D", true, false) + ([part] if part is MeshInstance3D else []):
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var box: AABB = (inv * mi.global_transform) * mi.get_aabb()
		hull = box if first else hull.merge(box)
		first = false
	part.reparent(self, true)
	var axis := Vector3(randf_range(-1, 1), randf_range(-0.35, 0.35), randf_range(-1, 1)).normalized()
	_thrown.append({"node": part, "box": hull, "at": part.global_transform * hull.get_center(), "turn": part.global_basis.orthonormalized(), "scale": part.global_basis.get_scale(),
		"vel": vel, "axis": axis, "spin": spin, "hits": 0, "trail": 0.0, "big": hull.size.length() * part.global_basis.get_scale().x > 1.6})


func _low(e: Dictionary) -> float:
	var lowest := INF
	var b: AABB = e["box"]
	for k in 8:
		lowest = minf(lowest, ((e["turn"] as Basis) * ((b.get_endpoint(k) - b.get_center()) * e["scale"])).y)
	return lowest


func _fly(dt: float) -> void:
	var keep: Array = []
	for e in _thrown:
		var node: Node3D = e["node"]
		if not is_instance_valid(node):
			continue
		e["vel"].y -= FALL * dt
		e["at"] += e["vel"] * dt
		var ground := _ground(e["at"])
		if e["hits"] == 0:
			e["turn"] = Basis(e["axis"], e["spin"] * dt) * (e["turn"] as Basis)
			e["trail"] -= dt
			if e["big"] and e["trail"] <= 0.0:
				e["trail"] = 0.035  # close together, or the trail turns into a string of balls
				trails.feed("thrown", e["at"], {"reach": 3.0, "gap": 0.5, "life": 1.8, "size": 0.45, "grow": 2.2, "col": Color(0.24, 0.23, 0.22), "dense": 1.8,
					"vel": Vector3(0.0, 0.2, 0.0), "wind": 0.15, "grain": 0.5, "come": 0.06})
		else:  # it rolls over onto the nearest side that will hold it
			var up: Vector3 = (e["turn"] as Basis).inverse() * Vector3.UP
			var side := Vector3.ZERO
			var flat: Vector3 = (e["box"] as AABB).size
			for k in 3:
				var w := absf(up[k]) / maxf(0.15, flat[k] / flat[flat.max_axis_index()])
				if k == 1 and e["big"] and flat.y < 0.5 * flat[flat.max_axis_index()]:
					w *= 3.0  # a gun ring or a plate does not stay on its edge
				elif k == 1 and up.y > 0.0 and e["big"]:
					w *= 0.45  # a turret seldom comes down on its ring
				if w > absf(side[side.abs().max_axis_index()]):
					side = Vector3.ZERO
					side[k] = signf(up[k]) * w
			var want: Vector3 = battle.terrain.normal_at(e["at"].x, e["at"].z)
			var have: Vector3 = ((e["turn"] as Basis) * side.normalized()).normalized()
			if have.dot(want) < 0.9999:
				var fix := Quaternion(have, want)
				e["turn"] = Basis(Quaternion.IDENTITY.slerp(fix, minf(1.0, dt * 7.0))) * (e["turn"] as Basis)
		var low := _low(e)
		var sunk := 0.06 if e["big"] else 0.01
		if e["at"].y + low < ground - sunk:
			e["at"].y = ground - sunk - low
			if e["vel"].y < -1.5:
				e["hits"] += 1
				var weight := 1.0 if e["big"] else 0.3
				if e["hits"] == 1:
					dust(Vector3(e["at"].x, ground, e["at"].z), 3.4 * weight, 2.4)
					for _i in int(8 * weight):
						bit(Vector3(e["at"].x, ground + 0.1, e["at"].z), randf_range(0.04, 0.12), Vector3(randf_range(-2.5, 2.5), randf_range(1.5, 4.0), randf_range(-2.5, 2.5)))
					if e["big"]:
						battle.sound.impact("hard", e["at"], 6.0)
						_trigger_shake(e["at"], 0.35)
				e["vel"] = Vector3(e["vel"].x * 0.35, -e["vel"].y * (0.16 if e["big"] else 0.3), e["vel"].z * 0.35)
			else:
				e["vel"] = Vector3(e["vel"].x, 0.0, e["vel"].z) * exp(-dt * 6.0)
				e["rest"] = e.get("rest", 0.0) + dt
		var b := (e["turn"] as Basis) * Basis.from_scale(e["scale"])
		node.global_transform = Transform3D(b, e["at"] - b * (e["box"] as AABB).get_center())
		if e.get("rest", 0.0) < 1.6:
			keep.append(e)
	_thrown = keep


# ---------------------------------------------------------------- helpers and the clock

func _classify_surface(pos: Vector3) -> String:
	if battle == null or battle.terrain == null:
		return "field"
	var terr = battle.terrain
	if terr.blueprint != null and str(terr.blueprint.params.get("biome", "")).to_upper() == "WINTER":
		return "winter"
	if battle.battle_scars != null and float(battle.battle_scars._compute_urban_rubble_weight(pos, 2.2)) > 0.22:
		return "urban"
	if terr.road_net != null and terr.road_net.road_weight(pos.x, pos.z) > 0.35:
		return "asphalt"
	return "field"


func _trigger_shake(world_pos: Vector3, base_trauma: float) -> void:
	if VfxConfig.shake_enabled and battle != null and battle.camera_rig != null:
		battle.camera_rig.add_trauma(base_trauma * VfxConfig.shake_intensity, world_pos)


## The clouds take the light of the hour and the weather.
func _see_light() -> void:
	if battle == null or battle.weather == null or battle.weather.sun == null:
		return
	var sun: DirectionalLight3D = battle.weather.sun
	var env: Environment = battle.weather.env
	var s := sun.light_color.srgb_to_linear() * sun.light_energy
	var amb := env.ambient_light_color.srgb_to_linear() * env.ambient_light_energy
	for m in _mats:
		m.set_shader_parameter("sun_dir", sun.global_basis.z.normalized())
		m.set_shader_parameter("sun_col", Vector3(s.r, s.g, s.b) * 0.85)
		m.set_shader_parameter("sky_col", Vector3(amb.r, amb.g, amb.b) * 0.9 + Vector3.ONE * 0.05)


func _process(delta: float) -> void:
	# Scale dt cap with Engine.time_scale so 2x/4x battle speed stays 1:1 synchronized with simulation!
	var dt := minf(delta, 0.06 * maxf(1.0, Engine.time_scale))
	_clock += dt
	for m in _mats:
		m.set_shader_parameter("clock", _clock)
	_light_check -= delta
	if _light_check <= 0.0:
		_light_check = 1.0
		_see_light()
	var wind := get_wind_vector()
	for pool in [_small, _big]:
		for s in pool:
			if not s["on"]:
				continue
			s["age"] += dt
			if s["age"] >= s["life"]:
				s["on"] = false
				s["mi"].visible = false
				s["anchor"] = null
				continue
			var anc = s.get("anchor", null)
			if anc != null and is_instance_valid(anc):
				var anc3 := anc as Node3D
				s["at"] = anc3.global_transform * (s["anchor_off"] as Vector3)
				if bool(s.get("anchor_dir", false)):
					var adir := (-anc3.global_transform.basis.z).normalized()
					if adir.length_squared() > 0.01:
						s["turn"] = Basis(Quaternion(Vector3.UP, adir))
			else:
				s["vel"] = (s["vel"] as Vector3).lerp(wind * s["wind"] + Vector3(0.0, s["vel"].y * 0.6, 0.0), minf(1.0, dt * s["drag"]))
				s["at"] += s["vel"] * dt
			_place(s)
	for s in _sparks:
		if not s["on"]:
			continue
		s["life"] -= dt
		if s["life"] <= 0.0:
			s["on"] = false
			s["mi"].visible = false
			continue
		var vel: Vector3 = s["vel"]
		vel.y -= s["fall"] * dt
		s["vel"] = vel
		var mi: MeshInstance3D = s["mi"]
		var next_p := mi.global_position + vel * dt
		var vlen := vel.length()
		if vlen > 0.2:
			var up_v := Vector3.UP if absf(vel.y / vlen) < 0.95 else Vector3.RIGHT
			mi.look_at(next_p + vel, up_v)
		mi.global_position = next_p
		var k: float = s["life"] / s["life0"]
		var sz: float = float(s.get("size", 0.08))
		mi.scale = Vector3(sz * (0.45 + 0.55 * k), sz * (0.45 + 0.55 * k), clampf(vlen * 0.055 * (0.5 + 0.5 * k), sz * 1.4, 1.35))
		s["mat"].albedo_color = Color(s["col"].r * 2.4, s["col"].g * (0.45 + 1.65 * k), s["col"].b * 2.2 * k * k, minf(1.0, k * 2.2))
	for s in _lights:
		if not s["on"]:
			continue
		s["life"] -= dt
		var k: float = maxf(0.0, s["life"] / s["life0"])
		var lgt: OmniLight3D = s["light"]
		var lanc = s.get("anchor", null)
		if lanc != null and is_instance_valid(lanc):
			lgt.global_position = (lanc as Node3D).global_transform * (s["anchor_off"] as Vector3)
		lgt.light_energy = s["energy"] * k * k
		if k <= 0.0:
			s["on"] = false
			s["anchor"] = null
			lgt.visible = false
	for s in _bits:
		if not s["on"]:
			continue
		var mi: MeshInstance3D = s["mi"]
		if s["down"]:
			s["stay"] -= dt
			if s["stay"] < 0.0:
				s["on"] = false
				mi.visible = false
			elif s["stay"] < 1.0:
				mi.scale = Vector3.ONE * s["size"] * maxf(0.02, s["stay"])
			continue
		s["vel"].y -= FALL * dt
		var p: Vector3 = mi.global_position + s["vel"] * dt
		mi.rotation += s["spin"] * dt
		var ground := _ground(p)
		if p.y < ground:
			p.y = ground
			var b_n: int = int(s.get("bounces", 0))
			if s["what"] != "blood" and b_n < 2 and absf((s["vel"] as Vector3).y) > 1.8:
				var bv: Vector3 = s["vel"]
				s["vel"] = Vector3(bv.x * 0.52, -bv.y * randf_range(0.26, 0.42), bv.z * 0.52)
				s["spin"] = (s["spin"] as Vector3) * 0.68
				s["bounces"] = b_n + 1
				if b_n == 0 and float(s["size"]) > 0.11 and _far(p) < 75.0:
					cloud(PUFF, p + Vector3(0.0, 0.08, 0.0), Vector3(0.24, 0.20, 0.24), {
						"life": 0.5, "col": Color(0.42, 0.36, 0.28), "dense": 1.6, "grow": 2.0,
						"vel": Vector3(0.0, 0.4, 0.0), "wind": 0.15,
					})
			else:
				s["down"] = true
				if s["what"] == "blood":
					_spot(p, randf_range(0.05, 0.14))
					s["stay"] = 0.0
		mi.global_position = p
	trails.tick(dt, wind)
	blasts.tick(dt, wind)
	if battle != null:
		bank.tick(dt, wind, battle.sim_time)
	waves.battle = battle
	waves.tick(dt)
	_burn(dt)
	_fly(dt)
	_update_flares(dt, wind)
	_update_smoke_pots(dt, wind)
