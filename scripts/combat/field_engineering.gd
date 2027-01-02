class_name FieldEngineering
extends Node3D
## Tactical Field Engineering & Equipment Controller for Ostfront:
##   1. Anti-Tank (Tellermine 35 / TM-35) & Anti-Personnel (S-Mine / POMZ-2) Mines
##      - Planted by Engineers (Pioneers / Sappers), hidden from enemy until spotted by enemy engineers (<18m)
##      - Enemy tanks hitting AT mines suffer guaranteed track blow + hull blast + crater
##      - Enemy infantry stepping on AP mines trigger fragmentation blast + suppression
##      - Allied engineers automatically defuse detected enemy mines when moving close (<2.6m)
##   2. Deployable Sandbag Barricades (real StaticBody3D cover + CoverMap rebuild)
##   3. Deployable Field Supply Crates (auto-refill ammo, grenades, smoke & bandages in 12m radius)
##   4. Heavy 3kg Satchel Demolition Charges (3.2s timed fuse, struct_power=1500 breaching walls/houses)
##   5. Field Tank Repair (engineers kneel beside damaged allied tanks and restore tracks/engine/gun/turret)

var battle
var mines: Array = []          # {team, kind("at"|"ap"), pos, node, badge, detected_by: [bool, bool], armed_at}
var crates: Array = []         # {team, pos, uses, max_uses, node, label}
var satchels: Array = []       # {team, pos, fuse, node, spark_t, thrower}
var sandbags: Array = []       # {pos, node}
var _repair_badges: Dictionary = {}  # engineer instance_id -> Label3D
var _tick := 0.0
var _crate_tick := 0.0


func setup(b) -> void:
	battle = b
	name = "FieldEngineering"


func _physics_process(delta: float) -> void:
	if battle == null or not battle.ready_done or battle.game_over:
		return
	_update_satchels(delta)
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.16
		_update_mines()
	_crate_tick -= delta
	if _crate_tick <= 0.0:
		_crate_tick = 2.4
		_update_crates()


# =========================================================================
# 1. MINES (ANTI-TANK & ANTI-PERSONNEL)
# =========================================================================

func plant_mine(engineer, kind: String, pos: Vector3) -> bool:
	if engineer == null or not is_instance_valid(engineer) or not engineer.is_active():
		return false
	var de: bool = engineer.team == 0
	var item_id: String = ("mine_at_de" if de else "mine_at_su") if kind == "at" else ("mine_ap_de" if de else "mine_ap_su")
	if engineer.inv.count(item_id) <= 0:
		return false
	engineer.inv.take(item_id)
	var p: Vector3 = battle.terrain.on_ground(battle.clamp_to_map(pos))
	var root := Node3D.new()
	root.position = p
	add_child(root)

	# Crisp 3D mine mesh (Tellermine disc for AT, bounding cylinder/stake for AP)
	var mi := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.78
	mat.metallic = 0.35
	if kind == "at":
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.22
		cyl.bottom_radius = 0.24
		cyl.height = 0.08
		cyl.radial_segments = 14
		mi.mesh = cyl
		mi.position = Vector3(0.0, 0.04, 0.0)
		mat.albedo_color = Color(0.24, 0.27, 0.25) if de else Color(0.26, 0.31, 0.19)
	else:
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.075
		cyl.bottom_radius = 0.08
		cyl.height = 0.16
		cyl.radial_segments = 10
		mi.mesh = cyl
		mi.position = Vector3(0.0, 0.08, 0.0)
		mat.albedo_color = Color(0.28, 0.26, 0.22)
	mi.material_override = mat
	root.add_child(mi)

	# Discreet tactical mine badge visible to owner team (and to enemy once spotted by engineer)
	var badge := Label3D.new()
	badge.text = "AT MINE" if kind == "at" else "AP MINE"
	badge.font = UiKit.mono()
	badge.font_size = 22
	badge.outline_size = 10
	badge.outline_modulate = Color(0.02, 0.025, 0.03, 0.96)
	badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	badge.no_depth_test = true
	badge.render_priority = 22
	badge.outline_render_priority = 21
	badge.fixed_size = true
	badge.pixel_size = 0.00034
	badge.position = Vector3(0.0, 0.92, 0.0)
	badge.modulate = Color(0.98, 0.74, 0.24, 0.96) if engineer.team == battle.player_team else Color(0.98, 0.30, 0.24, 0.96)
	root.add_child(badge)

	var det := [engineer.team == 0, engineer.team == 1]
	root.visible = det[battle.player_team] or battle.spectator
	mines.append({
		"team": engineer.team,
		"kind": kind,
		"pos": p,
		"node": root,
		"badge": badge,
		"detected_by": det,
		"armed_at": battle.sim_time + 1.5,
	})
	battle.sound.foley("dig", p, -4.0)
	battle.log_event("%s planted an %s mine" % [engineer.display_name, "anti-tank" if kind == "at" else "anti-personnel"])
	if engineer.team == battle.player_team and battle.hud != null:
		battle.hud.flash("%s MINE ARMED" % ("ANTI-TANK" if kind == "at" else "ANTI-PERSONNEL"))
	return true


## Sandbox direct placement of a real armed AT or AP mine (no engineer inventory required).
func place_sandbox_mine(team: int, kind: String, pos: Vector3) -> void:
	var de := (team == 0)
	var p: Vector3 = battle.terrain.on_ground(battle.clamp_to_map(pos))
	var root := Node3D.new()
	root.position = p
	add_child(root)
	var mi := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.78
	mat.metallic = 0.35
	var cyl := CylinderMesh.new()
	if kind == "at":
		cyl.top_radius = 0.22; cyl.bottom_radius = 0.24; cyl.height = 0.08; cyl.radial_segments = 14
		mi.position = Vector3(0.0, 0.04, 0.0)
		mat.albedo_color = Color(0.24, 0.27, 0.25) if de else Color(0.26, 0.31, 0.19)
	else:
		cyl.top_radius = 0.075; cyl.bottom_radius = 0.08; cyl.height = 0.16; cyl.radial_segments = 10
		mi.position = Vector3(0.0, 0.08, 0.0)
		mat.albedo_color = Color(0.28, 0.26, 0.22)
	mi.mesh = cyl
	mi.material_override = mat
	root.add_child(mi)
	var badge := Label3D.new()
	badge.text = "AT MINE" if kind == "at" else "AP MINE"
	badge.font = UiKit.mono()
	badge.font_size = 22
	badge.outline_size = 10
	badge.outline_modulate = Color(0.02, 0.025, 0.03, 0.96)
	badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	badge.no_depth_test = true
	badge.fixed_size = true
	badge.pixel_size = 0.00034
	badge.position = Vector3(0.0, 0.92, 0.0)
	badge.modulate = Color(0.98, 0.74, 0.24, 0.96) if team == battle.player_team else Color(0.98, 0.30, 0.24, 0.96)
	root.add_child(badge)
	var det := [team == 0, team == 1]
	root.visible = true
	mines.append({"team": team, "kind": kind, "pos": p, "node": root, "badge": badge, "detected_by": det, "armed_at": battle.sim_time + 0.5})
	battle.sound.foley("dig", p, -4.0)


## Sandbox direct placement of a real functional field ammo supply crate (12 uses, 12m radius).
func place_sandbox_crate(team: int, pos: Vector3) -> void:
	var p: Vector3 = battle.terrain.on_ground(battle.clamp_to_map(pos))
	var root := Node3D.new()
	root.position = p
	add_child(root)
	var crate_path := "res://assets/models/props/ww2/ammo_crates_de.glb" if team == 0 else "res://assets/models/props/ww2/ammo_crates_su.glb"
	var loaded_crate := false
	if ResourceLoader.exists(crate_path):
		var cps := load(crate_path) as PackedScene
		if cps != null:
			var cinst := cps.instantiate() as Node3D
			if cinst != null:
				cinst.scale = Vector3.ONE * 1.15
				root.add_child(cinst)
				loaded_crate = true
	if not loaded_crate:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.85, 0.45, 0.52)
		mi.mesh = bm
		mi.position = Vector3(0.0, 0.225, 0.0)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.28, 0.30, 0.22) if team == 0 else Color(0.27, 0.33, 0.19)
		mat.roughness = 0.84
		mi.material_override = mat
		root.add_child(mi)
	var cbody := StaticBody3D.new()
	cbody.collision_layer = 1
	cbody.collision_mask = 0
	var ccs := CollisionShape3D.new()
	var cbox := BoxShape3D.new()
	cbox.size = Vector3(0.95, 0.52, 0.62)
	ccs.shape = cbox
	ccs.position = Vector3(0.0, 0.26, 0.0)
	cbody.add_child(ccs)
	root.add_child(cbody)
	var lbl := Label3D.new()
	lbl.text = "AMMO CRATE (12)"
	lbl.font = UiKit.mono()
	lbl.font_size = 20
	lbl.outline_size = 6
	lbl.outline_modulate = Color(0.03, 0.03, 0.04, 0.92)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.fixed_size = true
	lbl.pixel_size = 0.00032
	lbl.position = Vector3(0.0, 0.85, 0.0)
	lbl.modulate = Color(0.94, 0.72, 0.28, 0.92)
	root.add_child(lbl)
	crates.append({"team": team, "pos": p, "uses": 12, "max_uses": 12, "node": root, "label": lbl})
	battle.sound.foley("gunfall", p, -3.0)


func clear_all() -> void:
	for m in mines:
		if is_instance_valid(m["node"]): m["node"].queue_free()
	mines.clear()
	for c in crates:
		if is_instance_valid(c["node"]): c["node"].queue_free()
	crates.clear()
	var rebuild_pts: Array = []
	for sb in sandbags:
		var sp: Vector3 = sb["pos"]
		var ss: Vector3 = sb.get("size", Vector3(3.30, 0.86, 0.88))
		var sy: float = float(sb.get("yaw", 0.0))
		if battle != null and battle.grid != null:
			battle.grid.unvault_box(sp, ss, sy)
			battle.grid.soft_box(sp, ss, -1, sy)
		if battle != null and battle.has_method("refresh_vehicle_grid"):
			battle.refresh_vehicle_grid(sp, 4.5)
		rebuild_pts.append(sp)
		if is_instance_valid(sb["node"]): sb["node"].queue_free()
	sandbags.clear()
	for sp in rebuild_pts:
		_rebuild_cover_deferred.call_deferred(sp, 4.5)
	for sc in satchels:
		if is_instance_valid(sc["node"]): sc["node"].queue_free()
	satchels.clear()


func _update_mines() -> void:
	if mines.is_empty():
		return
	var keep: Array = []
	for m in mines:
		var pos: Vector3 = m["pos"]
		var owner_team: int = int(m["team"])
		var enemy_team: int = 1 - owner_team
		var det: Array = m["detected_by"]

		# Engineer mine detection (<18m) & automatic defusal (<2.6m)
		var defused := false
		for s in battle.active_soldiers(enemy_team):
			if s.role != "engineer":
				continue
			var ds: float = s.global_position.distance_to(pos)
			if ds < 18.0 and not bool(det[enemy_team]):
				det[enemy_team] = true
				if enemy_team == battle.player_team and battle.hud != null:
					battle.hud.push_alert("ENEMY MINE DETECTED", "%s SPOTTED · CLICK TO VIEW" % ("AT MINE" if m["kind"] == "at" else "AP MINE"), pos, Color(0.95, 0.30, 0.24), 7.0)
			if ds < 2.6 and s.suppression < 45.0:
				defused = true
				battle.sound.foley("bolt", pos, -3.0)
				battle.log_event("%s defused an enemy %s mine" % [s.display_name, m["kind"].to_upper()])
				if enemy_team == battle.player_team and battle.hud != null:
					battle.hud.flash("ENEMY MINE DEFUSED!")
				break
		if defused:
			if is_instance_valid(m["node"]):
				m["node"].queue_free()
			continue

		if is_instance_valid(m["node"]):
			m["node"].visible = bool(det[battle.player_team]) or battle.spectator

		if battle.sim_time < float(m["armed_at"]):
			keep.append(m)
			continue

		var triggered := false
		if m["kind"] == "at":
			for t in battle.active_tanks(enemy_team):
				if Vector2(t.global_position.x - pos.x, t.global_position.z - pos.z).length() < 2.1:
					triggered = true
					_detonate_at_mine(m, t)
					break
		else:
			for s in battle.active_soldiers(enemy_team):
				if Vector2(s.global_position.x - pos.x, s.global_position.z - pos.z).length() < 1.35:
					triggered = true
					_detonate_ap_mine(m)
					break
		if triggered:
			if is_instance_valid(m["node"]):
				m["node"].queue_free()
		else:
			keep.append(m)
	mines = keep


func _detonate_at_mine(m: Dictionary, tank) -> void:
	var p: Vector3 = m["pos"]
	var team: int = int(m["team"])
	# Guaranteed track break + heavy underside hull blast!
	if tank != null and is_instance_valid(tank) and tank.has_method("_break_track"):
		var side := randi() % 2
		if not tank.track_broken[side]:
			tank._break_track(side)
		elif not tank.track_broken[1 - side]:
			tank._break_track(1 - side)
		if tank.has_method("_callout"):
			tank._callout(p + Vector3(0.0, 1.5, 0.0), "AT MINE · TRACK BLOWN!", Color(1.0, 0.36, 0.16), 1.35)
	battle.blast(p + Vector3(0.0, 0.15, 0.0), {
		"damage": 340.0,
		"radius": 6.0,
		"suppress_radius": 20.0,
		"struct_power": 520.0,
		"struct_radius": 4.0,
		"contact_pen": 38.0,
		"own_audio": true,
	}, team, null)
	if battle.sound != null:
		battle.sound.explosion(p, true, 7.0)
	battle.log_event("%s hit an anti-tank mine!" % tank.display_name)


func _detonate_ap_mine(m: Dictionary) -> void:
	var p: Vector3 = m["pos"]
	var team: int = int(m["team"])
	battle.blast(p + Vector3(0.0, 0.25, 0.0), {
		"damage": 210.0,
		"radius": 6.5,
		"suppress_radius": 18.0,
		"struct_power": 120.0,
		"struct_radius": 2.0,
		"own_audio": true,
	}, team, null)
	if battle.sound != null:
		battle.sound.explosion(p, false, 4.0)


# =========================================================================
# 2. DEPLOYABLE SANDBAG BARRICADES (REAL COVER IN COVERMAP)
# =========================================================================

func build_sandbags(engineer, pos: Vector3, face_dir: Vector3) -> bool:
	if engineer == null or not is_instance_valid(engineer) or not engineer.is_active():
		return false
	var p: Vector3 = battle.terrain.on_ground(battle.clamp_to_map(pos))
	var f := Vector3(face_dir.x, 0.0, face_dir.z)
	if f.length_squared() < 0.01:
		f = engineer.facing
		f.y = 0.0
	f = f.normalized() if f.length_squared() > 0.01 else Vector3.RIGHT

	var sb_size := Vector3(2.55, 0.78, 0.68)
	var sb_yaw := atan2(-f.x, -f.z)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = p
	body.rotation.y = sb_yaw
	add_child(body)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = sb_size
	col.shape = box
	col.position = Vector3(0.0, sb_size.y * 0.5, 0.0)
	body.add_child(col)

	# Use the real textured burlap sandbag wall GLB asset (falls back to rounded pillows only if absent)
	var sb_path := "res://assets/models/props/world/sandbags_a.glb" if (sandbags.size() % 2 == 0) else "res://assets/models/props/world/sandbags_b.glb"
	if ResourceLoader.exists(sb_path):
		var ps := load(sb_path) as PackedScene
		if ps != null:
			var inst := ps.instantiate() as Node3D
			if inst != null:
				inst.scale = Vector3.ONE * 0.76
				body.add_child(inst)
	else:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.48, 0.43, 0.33)
		mat.roughness = 0.94
		for row in range(3):
			var count := 4 if row % 2 == 0 else 3
			for i in range(count):
				var mi := MeshInstance3D.new()
				var cm := CapsuleMesh.new()
				cm.radius = 0.14
				cm.height = 0.64
				mi.mesh = cm
				mi.material_override = mat
				mi.rotation.z = PI * 0.5
				mi.position = Vector3((float(i) - float(count - 1) * 0.5) * 0.64, 0.14 + float(row) * 0.24, randf_range(-0.03, 0.03))
				body.add_child(mi)

	sandbags.append({"pos": p, "size": sb_size, "yaw": sb_yaw, "node": body})
	if battle.grid != null:
		battle.grid.vault_box(p + Vector3(0.0, sb_size.y * 0.5, 0.0), sb_size, sb_yaw)
		battle.grid.soft_box(p + Vector3(0.0, sb_size.y * 0.5, 0.0), sb_size, 1, sb_yaw)
	if battle.has_method("refresh_vehicle_grid"):
		battle.refresh_vehicle_grid(p, 4.5)
	if battle.cover != null and battle._space != null:
		# Defer cover rebuild 1 physics frame so the new StaticBody3D enters physics space cleanly
		_rebuild_cover_deferred.call_deferred(p, 4.5)
	battle.sound.foley("dig", p, -2.0)
	battle.log_event("%s built sandbag cover" % engineer.display_name)
	if engineer.team == battle.player_team and battle.hud != null:
		battle.hud.flash("SANDBAG COVER BUILT")
	return true


func _rebuild_cover_deferred(p: Vector3, r: float) -> void:
	await get_tree().physics_frame
	if battle != null and battle.cover != null and battle._space != null:
		battle.cover.rebuild_area(battle._space, battle.grid, battle.terrain, p, r)


# =========================================================================
# 3. DEPLOYABLE FIELD SUPPLY CRATES
# =========================================================================

func drop_supply_crate(engineer, pos: Vector3) -> bool:
	if engineer == null or not is_instance_valid(engineer) or not engineer.is_active():
		return false
	if engineer.inv.count("supply_crate") <= 0:
		return false
	engineer.inv.take("supply_crate")
	var p: Vector3 = battle.terrain.on_ground(battle.clamp_to_map(pos))

	var root := Node3D.new()
	root.position = p
	add_child(root)

	var crate_path := "res://assets/models/props/ww2/ammo_crates_de.glb" if engineer.team == 0 else "res://assets/models/props/ww2/ammo_crates_su.glb"
	var loaded_crate := false
	if ResourceLoader.exists(crate_path):
		var cps := load(crate_path) as PackedScene
		if cps != null:
			var cinst := cps.instantiate() as Node3D
			if cinst != null:
				cinst.scale = Vector3.ONE * 1.15
				root.add_child(cinst)
				loaded_crate = true
	if not loaded_crate:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.85, 0.45, 0.52)
		mi.mesh = bm
		mi.position = Vector3(0.0, 0.225, 0.0)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.28, 0.30, 0.22) if engineer.team == 0 else Color(0.27, 0.33, 0.19)
		mat.roughness = 0.84
		mi.material_override = mat
		root.add_child(mi)

	var cbody := StaticBody3D.new()
	cbody.collision_layer = 1
	cbody.collision_mask = 0
	var ccs := CollisionShape3D.new()
	var cbox := BoxShape3D.new()
	cbox.size = Vector3(0.95, 0.52, 0.62)
	ccs.shape = cbox
	ccs.position = Vector3(0.0, 0.26, 0.0)
	cbody.add_child(ccs)
	root.add_child(cbody)
	var lbl := Label3D.new()
	lbl.text = "AMMO CRATE (12)"
	lbl.font = UiKit.mono()
	lbl.font_size = 20
	lbl.outline_size = 6
	lbl.outline_modulate = Color(0.03, 0.03, 0.04, 0.92)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.fixed_size = true
	lbl.pixel_size = 0.00032
	lbl.position = Vector3(0.0, 0.85, 0.0)
	lbl.modulate = Color(0.94, 0.72, 0.28, 0.92)
	root.add_child(lbl)

	crates.append({"team": engineer.team, "pos": p, "uses": 12, "max_uses": 12, "node": root, "label": lbl})
	battle.sound.foley("gunfall", p, -3.0)
	battle.log_event("%s deployed a field ammo supply crate" % engineer.display_name)
	if engineer.team == battle.player_team and battle.hud != null:
		battle.hud.flash("AMMO SUPPLY CRATE DEPLOYED (12M RADIUS)")
	return true


func _update_crates() -> void:
	if crates.is_empty():
		return
	var keep: Array = []
	for c in crates:
		var uses: int = int(c["uses"])
		var p: Vector3 = c["pos"]
		var team: int = int(c["team"])
		for s in battle.active_soldiers(team):
			if uses <= 0:
				break
			if s.global_position.distance_to(p) > 12.0:
				continue
			var refilled := false
			var max_res: int = int(s.weapon.get("reserve", 60))
			if s.ammo_reserve < max_res and s._feed != "":
				var need := mini(max_res - s.ammo_reserve, maxi(int(s.weapon.get("mag", 5)) * 2, 10))
				s.inv.add(s._feed, need)
				refilled = true
			if s.grenades < 2:
				s.inv.add(s.grenade_kind(), 1)
				refilled = true
			if s.smoke_grenades < 1:
				s.smoke_grenades = 1
				refilled = true
			if s.inv.count("bandage") < 2:
				s.inv.add("bandage", 1)
				refilled = true
			if refilled:
				uses -= 1
				battle.sound.foley("mag", s.global_position, -6.0)
		c["uses"] = uses
		if uses <= 0:
			if is_instance_valid(c["node"]):
				c["node"].queue_free()
		else:
			if is_instance_valid(c["label"]):
				(c["label"] as Label3D).text = "AMMO CRATE (%d)" % uses
			keep.append(c)
	crates = keep


# =========================================================================
# 4. HEAVY 3KG SATCHEL DEMOLITION CHARGE
# =========================================================================

func place_satchel(engineer, pos: Vector3) -> bool:
	if engineer == null or not is_instance_valid(engineer) or not engineer.is_active():
		return false
	var id := "satchel_de" if engineer.team == 0 else "satchel_su"
	if engineer.inv.count(id) <= 0:
		return false
	engineer.inv.take(id)
	var p: Vector3 = battle.terrain.on_ground(battle.clamp_to_map(pos))

	var root := Node3D.new()
	root.position = p
	add_child(root)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.32, 0.16, 0.26)
	mi.mesh = bm
	mi.position = Vector3(0.0, 0.08, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.36, 0.30, 0.20)
	mat.roughness = 0.88
	mi.material_override = mat
	root.add_child(mi)

	var lbl := Label3D.new()
	lbl.text = "SATCHEL 3.2s"
	lbl.font = UiKit.mono()
	lbl.font_size = 22
	lbl.outline_size = 6
	lbl.outline_modulate = Color(0.04, 0.02, 0.02, 0.95)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.fixed_size = true
	lbl.pixel_size = 0.00036
	lbl.position = Vector3(0.0, 0.65, 0.0)
	lbl.modulate = Color(1.0, 0.32, 0.18, 0.96)
	root.add_child(lbl)

	satchels.append({"team": engineer.team, "pos": p, "fuse": 3.2, "node": root, "label": lbl, "spark_t": 0.0, "thrower": engineer})
	battle.sound.shout("at_throw", engineer)
	battle.log_event("%s planted a 3 kg satchel demolition charge!" % engineer.display_name)
	if engineer.team == battle.player_team and battle.hud != null:
		battle.hud.flash("SATCHEL CHARGE LIT — CLEAR AREA!")
	return true


func _update_satchels(delta: float) -> void:
	if satchels.is_empty():
		return
	var keep: Array = []
	for sc in satchels:
		sc["fuse"] = float(sc["fuse"]) - delta
		sc["spark_t"] = float(sc["spark_t"]) - delta
		if is_instance_valid(sc["label"]):
			(sc["label"] as Label3D).text = "SATCHEL %.1fs" % maxf(0.0, float(sc["fuse"]))
		if float(sc["spark_t"]) <= 0.0:
			sc["spark_t"] = 0.22
			if battle.fx != null:
				battle.fx.dust_puff(sc["pos"] + Vector3(0.0, 0.18, 0.0), 0.35)
		if float(sc["fuse"]) <= 0.0:
			var p: Vector3 = sc["pos"]
			battle.blast(p + Vector3(0.0, 0.2, 0.0), {
				"damage": 380.0,
				"radius": 10.5,
				"suppress_radius": 28.0,
				"struct_power": 1500.0,
				"struct_radius": 6.5,
				"fire": 0.35,
				"own_audio": true,
			}, int(sc["team"]), sc["thrower"])
			if battle.sound != null:
				battle.sound.explosion(p, true, 8.0)
			if is_instance_valid(sc["node"]):
				sc["node"].queue_free()
		else:
			keep.append(sc)
	satchels = keep


# =========================================================================
# 5. FIELD TANK REPAIR (ENGINEER REPAIRS ALLIED TANK MODULES & TRACKS)
# =========================================================================

static func tank_needs_repair(t) -> bool:
	if t == null or not is_instance_valid(t) or not t.is_active():
		return false
	if t.track_broken[0] or t.track_broken[1] or t.gun_state > 0 or t.turret_jammed:
		return true
	if t.module_state("engine") > 0 or t.module_state("transmission") > 0:
		return true
	return false


func update_repair_badge(engineer, tank, progress_01: float) -> void:
	if engineer == null or not is_instance_valid(engineer) or tank == null or not is_instance_valid(tank):
		return
	var id: int = engineer.get_instance_id()
	var lbl: Label3D = _repair_badges.get(id)
	if lbl == null or not is_instance_valid(lbl):
		lbl = Label3D.new()
		lbl.font = UiKit.mono()
		lbl.font_size = 24
		lbl.outline_size = 10
		lbl.outline_modulate = Color(0.02, 0.025, 0.03, 0.96)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.render_priority = 24
		lbl.outline_render_priority = 23
		lbl.fixed_size = true
		lbl.pixel_size = 0.00036
		lbl.modulate = Color(0.98, 0.78, 0.26, 0.98)
		add_child(lbl)
		_repair_badges[id] = lbl
	var pct := clampi(int(round(progress_01 * 100.0)), 0, 100)
	lbl.text = "REPAIRING · %d%%" % pct
	lbl.position = tank.global_position + Vector3(0.0, 2.55, 0.0)


func clear_repair_badge(engineer) -> void:
	if engineer == null:
		return
	var id: int = engineer.get_instance_id()
	if _repair_badges.has(id):
		var lbl = _repair_badges[id]
		if lbl != null and is_instance_valid(lbl):
			lbl.queue_free()
		_repair_badges.erase(id)


func complete_tank_repair(engineer, tank) -> void:
	clear_repair_badge(engineer)
	if tank == null or not is_instance_valid(tank) or not tank.is_active():
		return
	var had_l: bool = tank.track_broken[0]
	var had_r: bool = tank.track_broken[1]
	tank.track_broken = [false, false]
	tank.track_repair = 0.0
	if tank.gun_state == 1:
		tank.gun_state = 0
	tank.turret_jammed = false
	for m in tank.modules:
		if m["id"] in ["engine", "transmission", "radio_set"] and int(m["state"]) > 0:
			m["state"] = 0
	tank.vision_damage.clear()
	if tank.model != null and tank.model.has_method("repair_track"):
		if had_l:
			tank.model.repair_track(0)
		if had_r:
			tank.model.repair_track(1)
	if tank.has_method("_callout"):
		tank._callout(tank.global_position + Vector3(0.0, 1.8, 0.0), "FIELD REPAIRED!", Color(0.38, 0.90, 0.52), 1.25)
	battle.sound.foley("bolt", tank.global_position, 0.0)
	battle.log_event("%s completed field repairs on %s" % [engineer.display_name, tank.display_name])
	if engineer.team == battle.player_team and battle.hud != null:
		battle.hud.flash("%s REPAIRED IN THE FIELD!" % tank.display_name)
