extends Node3D
## A tank gun round in flight: a real projectile with velocity and gravity,
## swept with a ray every physics step (750 m/s = 25 m per step at 30 Hz).
## AP rounds lose penetration with distance and can ricochet off armour and
## carry on; HE rounds burst on whatever they touch.

const GRAVITY := 9.8
const MASK := 1 | 2 | 4

var battle
var shooter = null
var team := 0
var round_kind := "AP"
var ammo_def: Dictionary = {}
var caliber := 37.0
var velocity := Vector3.ZERO
var origin := Vector3.ZERO
var travelled := 0.0
var pen_factor := 1.0
var life := 3.0
var _excl: Array[RID] = []
var _mesh: MeshInstance3D
var _prev_pos := Vector3.ZERO
var _last_tracer := Vector3.ZERO
var _suppressed := {}
## Armour test: told where the round ended up.
var on_result: Callable
var mask := MASK


func setup(b, who, from: Vector3, vel: Vector3, kind: String, am: Dictionary, cal: float) -> void:
	battle = b
	shooter = who
	team = who.team
	round_kind = kind
	ammo_def = am
	caliber = cal
	velocity = vel
	origin = from
	global_position = from
	_prev_pos = from
	_last_tracer = from
	_excl.append(who.get_rid())
	_mesh = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.09, 0.09, 2.2) if cal >= 20.0 else Vector3(0.035, 0.035, 1.4)
	_mesh.mesh = bm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.55, 0.2) if kind == "AP" else Color(1.0, 0.85, 0.5)
	_mesh.material_override = m
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
	_orient()


## A mortar bomb: no tracer, a long flight up and down, and a whistle on the way in.
var _mortar := false
var _rocket := false
var _rocket_smoke_t := 0.0
var _whistled := false


func make_mortar() -> void:
	_mortar = true
	life = 40.0
	var m: StandardMaterial3D = _mesh.material_override
	m.albedo_color = Color(0.16, 0.17, 0.14)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	(_mesh.mesh as BoxMesh).size = Vector3(0.06, 0.06, 0.25)


## Hollow-charge infantry rocket / Panzerfaust warhead (compact shaped-charge body + subtle smoke trail, never a 2m orange tracer plank).
func make_rocket() -> void:
	_rocket = true
	life = 6.0
	var m: StandardMaterial3D = _mesh.material_override
	m.albedo_color = Color(0.22, 0.23, 0.18)
	m.roughness = 0.72
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.068
	cyl.bottom_radius = 0.024
	cyl.height = 0.36
	cyl.radial_segments = 10
	_mesh.mesh = cyl
	_mesh.rotation.x = -PI * 0.5


func current_pen() -> float:
	return _base_pen() * pen_factor


func _base_pen() -> float:
	var p100 := float(ammo_def.get("pen100", 0.0))
	var p500 := float(ammo_def.get("pen500", p100))
	var per_m := (p100 - p500) / 400.0
	return maxf(p500 * 0.4, p100 - per_m * (travelled - 100.0))


func _orient() -> void:
	if velocity.length() > 1.0:
		var up := Vector3.UP if absf(velocity.normalized().y) < 0.98 else Vector3.RIGHT
		look_at(global_position + velocity, up)


func _process(_delta: float) -> void:
	if _mesh == null or not is_instance_valid(_mesh):
		return
	var f := Engine.get_physics_interpolation_fraction()
	_mesh.global_position = _prev_pos.lerp(global_position, f)


func _physics_process(delta: float) -> void:
	if battle == null or battle.get_tree().paused:
		return
	life -= delta
	var lim: float = maxf(400.0, float(battle.MAP_HALF) + 40.0) if ("MAP_HALF" in battle) else 650.0
	if life <= 0.0 or absf(global_position.x) > lim or absf(global_position.z) > lim:
		_finish("lost", null)
		return
	var from := global_position
	_prev_pos = from
	velocity.y -= GRAVITY * delta
	var to := from + velocity * delta
	var q := PhysicsRayQueryParameters3D.create(from, to, mask, _excl)
	q.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if _mortar and velocity.y < 0.0 and not _whistled:
		var ground: float = battle.terrain.height_at(to.x, to.z)
		if from.y - ground < absf(velocity.y) * 1.6:
			_whistled = true
			battle.sound.play("whistle", Vector3(to.x, ground + 6.0, to.z), -4.0)
	if hit.is_empty():
		travelled += from.distance_to(to)
		if _rocket:
			_rocket_smoke_t -= delta
			if _rocket_smoke_t <= 0.0:
				_rocket_smoke_t = 0.045
				if battle.fx != null:
					battle.fx.dust_puff(from, 0.24)
		if not _mortar or from.y - battle.terrain.height_at(from.x, from.z) < 6.0:
			_suppress_along(from, to)
		global_position = to
		_orient()
		return
	var p: Vector3 = hit["position"]
	travelled += from.distance_to(p)
	_suppress_along(from, p)
	var c = hit["collider"]
	var dir := velocity.normalized()
	if c != null and c.has_method("shell_hit"):
		var res: Dictionary = c.shell_hit(p, hit["normal"], dir, self)
		battle.on_shell_result(self, c, res, p)
		_report(res)
		if res["result"] == "ricochet":
			var n: Vector3 = hit["normal"]
			velocity = velocity.bounce(n) * 0.52
			# Keep ricochets visible arcing up & away rather than burying into the tank hull
			velocity = (velocity + Vector3(0.0, randf_range(12.0, 32.0), 0.0)).rotated(Vector3.UP, randf_range(-0.22, 0.22))
			pen_factor *= 0.35
			global_position = p + n * 0.18
			_excl.append(c.get_rid())
			# Turn the deflected round into a bright glowing incandescent ricochet streak!
			if _mesh != null and _mesh.mesh is BoxMesh:
				(_mesh.mesh as BoxMesh).size = Vector3(0.11, 0.11, 3.6)
				if _mesh.material_override is StandardMaterial3D:
					var rm := _mesh.material_override as StandardMaterial3D
					rm.albedo_color = Color(1.0, 0.92, 0.58)
			if "vfx" in battle and battle.vfx != null:
				battle.vfx.armor_ricochet(p, n, velocity)
			else:
				battle.fx.sparks(p, n)
			# Crisp short golden tracer arc out of the glancing point
			battle.fx.tracer(p + n * 0.15, p + velocity.normalized() * 24.0)
			battle.sound.armor_hit(p, res["result"], caliber)
			_orient()
			return
		if round_kind == "HE":
			_he_burst(p, c)
		elif res["result"] == "pen":
			if "vfx" in battle and battle.vfx != null:
				battle.vfx.armor_penetration(p, hit["normal"], dir)
			else:
				battle.fx.penetration(p, -dir)
			battle.sound.armor_hit(p, res["result"], caliber)
		else:
			battle.fx.sparks(p, hit["normal"])
			battle.sound.armor_hit(p, res["result"], caliber)
		queue_free()
		return
	if c != null and c.has_method("take_hit") and c.is_alive():
		if round_kind == "HE":
			_he_burst(p, null)
			queue_free()
			return
		c.take_hit(400.0, false, shooter)
		battle.fx.blood_spray(p, dir, true)
		_excl.append(c.get_rid())
		global_position = p + dir * 0.3
		velocity *= 0.9
		return
	# The ground or a building.
	if round_kind == "HE":
		_he_burst(p, null)
	else:
		battle.fx.shell_dirt(p)
		battle.sound.impact("dirt", p, 4.0)
		battle.shell_near_miss(p, team)
	_finish("ground", p)


func _he_burst(p: Vector3, skip) -> void:
	var he: Dictionary = ammo_def.get("he", {"damage": 120.0, "radius": 5.0, "suppress_radius": 12.0}).duplicate()
	# Against walls a shell does far more than a grenade: it is the gun's job.
	he["struct_power"] = caliber * 13.0
	he["struct_radius"] = 2.2 + caliber / 30.0
	he["fire"] = 0.3
	battle.blast(p + Vector3(0.0, 0.1, 0.0), he, team, shooter, skip)


func _finish(why: String, _p) -> void:
	_report({"result": why})
	queue_free()


func _report(res: Dictionary) -> void:
	if on_result.is_valid():
		on_result.call(res)
		on_result = Callable()


## A heavy round passing close overhead puts men's heads down.
func _suppress_along(a: Vector3, b: Vector3) -> void:
	for s in battle.soldiers:
		if s.team == team or not s.is_active() or _suppressed.has(s):
			continue
		var d: float = battle._dist_point_segment(s.aim_point(), a, b)
		if d < 4.0:
			_suppressed[s] = true
			s.add_suppression(30.0 * (1.0 - d / 4.0), a)
