class_name Fallen
extends Node3D
## What the fighting before this battle left lying about: the dead of both sides where they were hit,
## a helmet or a rifle beside them, and the tanks that burnt out. War_traces.gd says where and why.
## The dead are ordinary soldier models dropped by the ordinary fall, then frozen for good.

const Ragdoll = preload("res://scripts/units/ragdoll.gd")
const TankModel = preload("res://scripts/vehicles/tank_model.gd")
const SoldierModel = preload("res://scripts/units/soldier_model.gd")
const SETTLE := 110  # steps of 1/30 s until a body lies still

var battle
var dead: Array = []
var wrecks: Array = []


## The burnt tanks: before the navigation grids and the cover map are made, which they take part in.
func put_wrecks(list: Array) -> void:
	var late: bool = int(get_tree().get_meta("front_battle", {}).get("year", 1941)) >= 1944
	for w in list:
		var side: String = w[0]
		var kind: String = w[1]
		if late:
			kind = "pz4_f" if side == "germany" else "t34"
		if not battle.vehicle_defs.has(kind):
			continue
		var def: Dictionary = battle.vehicle_defs[kind]
		var p: Vector2 = w[2]
		var dir: Vector2 = w[3]
		var holder := Node3D.new()
		add_child(holder)
		var at: Vector3 = battle.terrain.on_ground(Vector3(p.x, 0.0, p.y))
		var up: Vector3 = battle.terrain.normal_at(p.x, p.y)
		var back := Vector3(-dir.x, 0.0, -dir.y)
		back = (back - up * back.dot(up)).normalized()
		holder.global_transform = Transform3D(Basis(up.cross(back), up, back), at - up * 0.04)
		var m := TankModel.new()
		m.height_fn = func(q: Vector3) -> float: return battle.terrain.h(q)
		holder.add_child(m)
		m.build(def, battle.factions[side], 100 + int(absf(p.x)) % 800)
		m.set_hatch_open(true, false)
		m.scorch(float(w[4]))
		var k := WorldMetrics.VEHICLE_SCALE
		var size := Vector3(float(def["width"]) * 0.92, float(def["hull_height"]) * 1.2, float(def["length"]) * 0.94) * k
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		cs.shape = box
		cs.position.y = size.y * 0.5
		body.add_child(cs)
		holder.add_child(body)
		var f3 := Vector3(dir.x, 0.0, dir.y)
		for i in range(-1, 2):
			battle.grid.block_box(at + f3 * size.z * 0.33 * i + Vector3(0.0, 0.5, 0.0), Vector3(size.x * 0.8, 1.0, size.x * 0.8))
		battle.battle_scars.burn_ground(at, 2.2)
		wrecks.append(holder)
		if float(w[4]) > 0.5 and wrecks.size() == 1:  # one of them still smoulders
			battle.vfx.carry(holder, Vector2(2.4, 9.0), Color(0.15, 0.145, 0.14), 1.3, 0.0, true)


## The dead. list: [side, place, which way he faced, how: "shell", "shot" or "road"]
func lay(list: Array, seed_v: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v ^ 0xDEAD
	for b in list:
		var p: Vector2 = b[1]
		if battle.terrain.slope_at(p.x, p.y) > 0.6:
			continue
		_man(String(b[0]), p, float(b[2]), String(b[3]), r)


func _man(side: String, p: Vector2, ang: float, how: String, r: RandomNumberGenerator) -> void:
	var f: Dictionary = battle.factions[side]
	var gun: String = "kar98k" if side == "germany" else "mosin"
	if r.randf() < 0.15:
		gun = Era.gun("mp40" if side == "germany" else "ppsh41")
	if not battle.weapons.has(gun):
		gun = "kar98k" if side == "germany" else "mosin"
	var w: Dictionary = battle.weapons[gun]
	var inv := Inventory.new()
	inv.issue("de" if side == "germany" else "su", "rifleman", "private", gun, 30, 0, String(f.get("grenade", "m24")), [], r, Wardrobe.dress("de" if side == "germany" else "su", "rifleman", "private", "line", r.randi()))
	var pieces: PackedStringArray = inv.pieces()
	var head: String = inv.worn["head"].id
	var off := r.randf() < 0.55  # his helmet rolled away
	if off:
		for s in (ItemDb.T[head] as Dictionary).get("show", []):
			var i := pieces.find(s)
			if i >= 0:
				pieces.remove_at(i)
	var at: Vector3 = battle.terrain.on_ground(Vector3(p.x, 0.0, p.y))
	var holder := Node3D.new()
	add_child(holder)
	holder.global_position = at
	holder.rotation.y = ang
	var m := SoldierModel.new()
	holder.add_child(m)
	m.height_fn = Callable(battle.terrain, "height_at")
	m.build(f, String(w.get("type", "rifle")), "rifleman",
		{"weapon_name": String(w.get("name", "")), "rank": "private", "seed": r.randi(), "head": head, "suit": inv.worn["uniform"].id, "pieces": pieces})
	var away := Vector3(r.randf_range(-1.0, 1.0), 0.0, r.randf_range(-1.0, 1.0)).normalized()
	m.fall(["torso", "head", "torso", "leg_l"][r.randi() % 4], away, r.randf_range(0.35, 0.6) if how == "shell" else 0.0, true)
	for i in range(SETTLE):
		if m.rd == null or m.rd.frozen:
			break
		m._physics_process(1.0 / 30.0)
		if i % 18 == 17 and m.rd != null and m.rd.p[Ragdoll.CHEST].y - at.y > 0.2:
			m.rd.impulse(Ragdoll.CHEST, away * 1.6)  # nobody dies sitting up
			m.rd.impulse(Ragdoll.HEAD, away * 1.6)
			m.rd.min_time = maxf(m.rd.min_time, i / 30.0 + 1.4)
	m.set_env(r.randf_range(0.55, 0.85), 0.1, 0.3)
	m.darken(r.randf_range(0.18, 0.34))
	m.spatter(0.0, r.randf_range(0.35, 0.6) if how == "shell" else 0.1)
	m.add_gore(r.randf_range(0.5, 1.0))
	battle.battle_scars.stamp_blood(at, r.randf_range(0.6, 1.0))
	dead.append(m)
	if off:
		loose(head, p + Vector2.from_angle(r.randf() * TAU) * r.randf_range(0.7, 1.5), r)


## One thing on the ground.
func loose(item: String, p: Vector2, r: RandomNumberGenerator) -> void:
	var g := Gear.loose(item)
	if g.is_empty():
		return
	var mi := MeshInstance3D.new()
	mi.mesh = g[0]
	mi.material_override = g[1]
	mi.visibility_range_end = 90.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var box: AABB = g[0].get_aabb()
	var k := WorldMetrics.SOLDIER_SCALE
	# A rifle on its side; a helmet the right way up, on its rim, or upside down like a bowl.
	var over: float = [0.0, 0.35, PI * 0.93][r.randi() % 3]
	var lie := Basis(Vector3.UP, r.randf() * TAU) * (Basis(Vector3.BACK, PI * 0.5) if g[2] else Basis(Vector3.RIGHT, over))
	var low := INF
	for i in range(8):
		low = minf(low, (lie * box.get_endpoint(i)).y)
	add_child(mi)
	var c := box.get_center()
	var flat := lie * c
	mi.global_transform = Transform3D(lie.scaled(Vector3.ONE * k), battle.terrain.on_ground(Vector3(p.x, 0.0, p.y)) + Vector3(-flat.x, -low - (0.0 if g[2] else 0.03), -flat.z) * k)
	if not g[2]:
		mi.set_instance_shader_parameter("weather", Vector4(0.5, 0.0, 0.5, 0.0))
		mi.set_instance_shader_parameter("smear", 0.8)
