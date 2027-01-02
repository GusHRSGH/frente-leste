extends Node3D
## A thrown hand grenade: flies on a real arc, bounces off walls, rolls to a
## stop and goes off when its fuse runs out. Soldiers nearby see it land and
## react (dive away, or rarely pick it up and throw it back).

const GRAVITY := 9.8
const RADIUS := 0.07

var battle
var def: Dictionary = {}
var thrower = null
var team := 0
var fuse := 4.0
var velocity := Vector3.ZERO
var resting := false
var landed := false
var thrown_back := false
var shouted := false
var kind := ""  # "" hand grenade, "bundle" (sticks to a tank deck), "molotov" (breaks on impact)
var stuck_to = null
var _stuck_local := Vector3.ZERO
var _mesh: MeshInstance3D


func setup(b, d: Dictionary, who, from: Vector3, vel: Vector3, fuse_left: float) -> void:
	battle = b
	def = d
	thrower = who
	team = who.team
	fuse = fuse_left
	velocity = vel
	kind = def.get("kind", "")
	_mesh = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.045
	cm.bottom_radius = 0.045
	cm.height = 0.36 if def.get("name", "").begins_with("M24") else 0.2
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.22, 0.24, 0.18)
	if kind == "bundle":
		cm.top_radius = 0.11
		cm.bottom_radius = 0.11
		cm.height = 0.22
	elif kind == "molotov":
		cm.top_radius = 0.04
		cm.bottom_radius = 0.06
		cm.height = 0.28
		mat.albedo_color = Color(0.25, 0.32, 0.2, 0.8)
	elif kind == "smoke":
		cm.top_radius = 0.055
		cm.bottom_radius = 0.055
		cm.height = 0.24
		mat.albedo_color = Color(0.68, 0.70, 0.66)
	_mesh.mesh = cm
	_mesh.material_override = mat
	add_child(_mesh)
	global_position = from


## Velocity that lands at `to` after `t` seconds of flight.
static func launch_velocity(from: Vector3, to: Vector3, t: float) -> Vector3:
	var v := (to - from) / t
	v.y += 0.5 * GRAVITY * t
	return v


## Is the arc from `from` to `to` (flight time t) free of walls for most of the way?
static func arc_clear(b, from: Vector3, to: Vector3, t: float) -> bool:
	var v := launch_velocity(from, to, t)
	var prev := from
	var steps := 10
	for i in range(1, steps + 1):
		var tt := t * float(i) / steps
		var p := from + v * tt + Vector3(0.0, -0.5 * GRAVITY * tt * tt, 0.0)
		if i == steps:
			p.y += 0.3
		if not b.has_los_solid(prev, p):
			return i >= steps - 1  # hitting the ground or a wall right at the end is fine
		prev = p
	return true


func is_live() -> bool:
	return fuse > 0.0


func _physics_process(delta: float) -> void:
	if battle == null or battle.get_tree().paused:
		return
	fuse -= delta
	if fuse <= 0.0:
		if kind == "smoke":
			battle.smoke_burst(self)
		else:
			battle.explode(self)
		queue_free()
		return
	if stuck_to != null:
		if is_instance_valid(stuck_to):
			global_position = stuck_to.global_transform * _stuck_local
		return
	if resting:
		return
	velocity.y -= GRAVITY * delta
	var from := global_position
	var to := from + velocity * delta
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 4 | 8)
	q.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if kind == "molotov" and (not hit.is_empty() or to.y < battle.terrain.h(to) + RADIUS):
		var hp: Vector3 = hit["position"] if not hit.is_empty() else to
		battle.molotov_burst(self, hit["collider"] if not hit.is_empty() else null, hp)
		queue_free()
		return
	if not hit.is_empty() and kind == "bundle" and hit["collider"] != null and hit["collider"].has_method("blast_hit") \
			and (hit["normal"].y > 0.5 or randf() < 0.3):
		# Lands on the engine deck (or wedges against the hull) and stays there.
		stuck_to = hit["collider"]
		global_position = hit["position"] + hit["normal"] * 0.08
		_stuck_local = stuck_to.global_transform.affine_inverse() * global_position
		velocity = Vector3.ZERO
		resting = true
		if not landed:
			landed = true
			battle.grenade_landed(self)
		return
	if not hit.is_empty():
		var n: Vector3 = hit["normal"]
		global_position = hit["position"] + n * RADIUS
		velocity = velocity.bounce(n) * 0.35
		if n.y > 0.7:
			velocity.y *= 0.4
			velocity.x *= 0.6
			velocity.z *= 0.6
			if not landed:
				landed = true
				battle.grenade_landed(self)
			if velocity.length() < 0.4:
				velocity = Vector3.ZERO
				resting = true
	else:
		global_position = to
	var ground: float = battle.terrain.h(global_position)
	if global_position.y < ground + RADIUS:
		global_position.y = ground + RADIUS
		velocity = Vector3.ZERO
		resting = true
		if not landed:
			landed = true
			battle.grenade_landed(self)
	_mesh.rotation += Vector3(7.0, 0.0, 3.0) * delta * minf(1.0, velocity.length())


## Picked up by `who` and thrown back toward `to`. The fuse keeps burning.
func rethrow(who, to: Vector3) -> void:
	thrower = who
	team = who.team
	thrown_back = true
	resting = false
	landed = false
	var from: Vector3 = who.global_position + Vector3(0.0, 1.6, 0.0)
	global_position = from
	var t := clampf(0.7 + from.distance_to(to) * 0.035, 0.8, 1.6)
	velocity = launch_velocity(from, to, t)
