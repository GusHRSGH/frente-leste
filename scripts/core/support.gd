class_name Support
extends Node
## Off-map fire support: mortar and howitzer barrages and smoke, bought with command points.
##
## An officer has to see the target: he calls it in over the radio, the battery fires one
## ranging round, the officer corrects, and then the salvo comes down spread over the area.
## Every round whistles in a second and a half before it lands. Smoke clouds block sight
## (battle.smokes, read by has_los) but not bullets or blast.
##
## Outside the capture mode there are no command points, so the support has its own
## small budget that fills up slowly.

const OBSERVE_RANGE := 700.0
const TankModel = preload("res://scripts/vehicles/tank_model.gd")
const BodyMesh = preload("res://scripts/units/body_mesh.gd")
const START_POINTS := 120.0
const INCOME := 0.5  # points a second, when there is no capture mode

var battle
var pts := [START_POINTS, START_POINTS]
## Fire missions under way: {team, item, point, phase, t, left, observer, name}
var missions: Array = []
## Rounds in the air: {t, pos, item, team, whistled}
var _incoming: Array = []
## Live 3D rocket projectiles streaking down from the horizon (Katyusha / Nebelwerfer / IL-2 RS-82)
var _rockets: Array = []
## Live 3D WWII aircraft passes (Ju-87 Stuka dive bomber / IL-2 Sturmovik CAS)
var _aircraft: Array = []
static var _air_shader: Shader
## The item the player picked in the panel, waiting for a click on the map.
var pending = null
var _ai_timer := [20.0, 20.0]
var last_airstrike_time := [-999.0, -999.0]


func has_recent_airstrike(team: int) -> bool:
	if battle == null:
		return false
	return (battle.sim_time - float(last_airstrike_time[team])) < 200.0 or _aircraft.any(func(a): return int(a.get("team", -1)) == team)


func setup(b) -> void:
	battle = b


func catalog(team: int) -> Array:
	var raw: Array = battle.factions[battle.FACTION_IDS[team]].get("support", [])
	var fb: Dictionary = battle.get_tree().get_meta("front_battle", {})
	var campaign_year: int = int(fb.get("year", 1944))
	var base: Array = []
	for it in raw:
		if int(it.get("era", 1941)) > campaign_year:
			continue
		base.append(it)
	# Always offer Parachute Illumination Flares (especially vital for DUSK/NIGHT combat)
	var has_flare := false
	for it in base:
		if it.has("flare"):
			has_flare = true
			break
	if not has_flare:
		base.append({
			"name": "Illum. Flare",
			"cost": 35,
			"rounds": 2,
			"delay": 6.0,
			"spread": 26.0,
			"interval": 1.4,
			"flare": {"life": 36.0, "r": 75.0},
		})
	return base


func points(team: int) -> float:
	if battle.capture != null:
		return float(battle.capture.cp[team])
	return float(pts[team])


func _spend(team: int, cost: float) -> void:
	if battle.capture != null:
		battle.capture.cp[team] -= cost
	else:
		pts[team] -= cost


func busy(team: int) -> bool:
	for m in missions:
		if m["team"] == team:
			return true
	return false


## Can he see that spot? A tank standing on it is what he sees, not what hides it.
func _sees(s, point: Vector3) -> bool:
	var on_it: Array = battle.tanks.filter(func(t): return is_instance_valid(t) and t.global_position.distance_to(point) < 7.0).map(func(t): return t.get_rid())
	return battle.has_los(s.observer_eye(), point + Vector3(0.0, 1.0, 0.0), on_it)


## The dedicated Artillery Observer (or officer) who can see the spot best, or null.
func observer_for(team: int, point: Vector3):
	var best = null
	var best_score := OBSERVE_RANGE
	for s in battle.active_soldiers(team):
		if s.role != "officer" and s.role != "observer":
			continue
		var d: float = s.global_position.distance_to(point)
		var sc := d - (220.0 if s.role == "observer" else 0.0)
		if d < OBSERVE_RANGE and sc < best_score and _sees(s, point):
			best = s
			best_score = sc
	return best


func has_officer(team: int) -> bool:
	for s in battle.active_soldiers(team):
		if s.role == "officer" or s.role == "observer":
			return true
	return false


## "" when the team can call this item now (on `point`, when given), else why not.
func cannot_call(team: int, item: Dictionary, point = null) -> String:
	if points(team) < float(item["cost"]):
		return "not enough command points"
	if busy(team):
		return "a fire mission is already under way"
	if not has_officer(team):
		return "no officer left to call it in"
	if point != null and observer_for(team, point) == null:
		return "no officer can see that spot"
	return ""


func call_fire(team: int, item: Dictionary, point: Vector3) -> String:
	var why := cannot_call(team, item, point)
	if why != "":
		return why
	var obs = observer_for(team, point)
	_spend(team, float(item["cost"]))
	var is_arty_obs: bool = obs != null and obs.role == "observer"
	var delay_mult := 0.65 if is_arty_obs else 1.0
	missions.append({"team": team, "item": item, "point": point, "phase": "radio",
		"t": float(item.get("delay", 25.0)) * delay_mult * randf_range(0.85, 1.15), "left": int(item.get("rounds", 8)),
		"observer": obs, "obs_bonus": is_arty_obs})
	battle.log_event("%s calls in %s%s" % [obs.display_name, item["name"], " (OBSERVER BONUS)" if is_arty_obs else ""])
	obs.speech_timer = 2.5  # on the radio
	return ""


## The player clicked on the map with an item picked: call it there.
func player_click(point: Vector3) -> void:
	var item: Dictionary = pending
	pending = null
	var why := call_fire(battle.player_team, item, point)
	if why != "":
		if battle.sound != null:
			battle.sound.play_ui("click", -8.0)
		battle.hud.flash(L.t(why))
	else:
		if battle.sound != null:
			battle.sound.play_ui("radio", -4.5)
		battle.hud.flash(L.tf("%s on the way", [L.w(str(item["name"]))]))


func _physics_process(delta: float) -> void:
	if battle == null or not battle.ready_done or battle.game_over:
		return
	if battle.capture == null:
		for team in [0, 1]:
			pts[team] = minf(pts[team] + INCOME * delta, 600.0)
	_run_missions(delta)
	_run_incoming(delta)
	_run_rockets(delta)
	_run_aircraft(delta)
	if not battle.smokes.is_empty():
		var keep: Array = []
		for sm in battle.smokes:
			if float(sm["until"]) > battle.sim_time:
				keep.append(sm)
		battle.smokes = keep
	if not battle.active_flares.is_empty():
		var keep_f: Array = []
		for fl in battle.active_flares:
			if float(fl["until"]) > battle.sim_time:
				keep_f.append(fl)
		battle.active_flares = keep_f
	for team in [0, 1]:
		if team != battle.player_team or battle.autobattle:
			_ai_timer[team] -= delta
			if _ai_timer[team] <= 0.0:
				_ai_timer[team] = randf_range(8.0, 14.0)
				_ai_think(team)


func _run_missions(delta: float) -> void:
	var keep: Array = []
	for m in missions:
		m["t"] -= delta
		var item: Dictionary = m["item"]
		var p: Vector3 = m["point"]
		if m["t"] > 0.0:
			keep.append(m)
			continue
		match m["phase"]:
			"radio":
				if item.has("airstrike"):
					launch_airstrike(m["team"], item, p)
					m["phase"] = "salvo"
					m["left"] = 0
					if m["team"] == battle.player_team:
						battle.hud.flash(L.tf("%s INBOUND ON TARGET!", [str(item["name"]).to_upper()]))
				elif item.has("smoke") or item.has("flare") or item.has("rocket"):
					m["phase"] = "salvo"
					m["t"] = 0.0
					if m["team"] == battle.player_team:
						battle.hud.flash(L.tf("%s: SALVO AWAY!", [str(item["name"]).to_upper()]))
				else:
					# One round to range in on: it lands off the mark.
					var err := float(item.get("error", 40.0)) * randf_range(0.6, 1.0)
					var off := Vector3(err, 0.0, 0.0).rotated(Vector3.UP, randf() * TAU)
					_shoot(m, p + off)
					m["phase"] = "adjust"
					m["t"] = 7.0
					if m["team"] == battle.player_team:
						battle.hud.flash(L.tf("%s: shot, over", [L.w(str(item["name"]))]))
			"adjust":
				# The officer still sees the spot: a good correction; if not, a rough one.
				var obs = m["observer"]
				var good: bool = obs != null and is_instance_valid(obs) and obs.is_active() and _sees(obs, p)
				var bonus_m := 0.60 if bool(m.get("obs_bonus", false)) else 1.0
				var err2 := float(item.get("error", 40.0)) * (0.15 if good else 0.6) * bonus_m
				m["point"] = p + Vector3(randfn(0.0, err2), 0.0, randfn(0.0, err2))
				m["phase"] = "salvo"
				m["t"] = 0.0
			"salvo":
				var spread := float(item.get("spread", 30.0))
				var r := spread * sqrt(randf())
				_shoot(m, p + Vector3(r, 0.0, 0.0).rotated(Vector3.UP, randf() * TAU))
				m["left"] -= 1
				m["t"] = float(item.get("interval", 1.2)) * randf_range(0.5, 1.5)
		if m["phase"] == "salvo" and m["left"] <= 0:
			continue
		keep.append(m)
	missions = keep


func _shoot(m: Dictionary, p: Vector3) -> void:
	p = battle.terrain.on_ground(battle.clamp_to_map(p))
	var item: Dictionary = m["item"]
	if item.has("rocket"):
		var from_side := -1.0 if int(m["team"]) == 0 else 1.0
		var start_p := p + Vector3(from_side * 165.0 + randf_range(-16.0, 16.0), 115.0 + randf_range(-10.0, 10.0), randf_range(-24.0, 24.0))
		spawn_rocket(start_p, p, item, int(m["team"]), 118.0)
		return
	var flight := randf_range(1.8, 2.6)
	_incoming.append({"t": flight, "pos": p, "item": item, "team": m["team"], "whistled": false})


## Launches a visible screaming 3D rocket (or aerial bomb) projectile with fiery exhaust streak & billowing smoke trail.
func spawn_rocket(start_p: Vector3, target_p: Vector3, item: Dictionary, team: int, speed := 115.0, is_bomb := false) -> void:
	var root := Node3D.new()
	battle.add_child(root)
	root.global_position = start_p
	var body := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.14 if is_bomb else 0.048
	cyl.bottom_radius = 0.10 if is_bomb else 0.056
	cyl.height = 1.35 if is_bomb else 0.96
	cyl.radial_segments = 10
	body.mesh = cyl
	body.rotation.x = -PI * 0.5
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.18, 0.20, 0.17)
	bmat.roughness = 0.65
	body.material_override = bmat
	root.add_child(body)
	var rdef: Dictionary = item.get("rocket", {})
	var fl_arr: Array = rdef.get("flame", [1.0, 0.48, 0.10])
	var fcol := Color(float(fl_arr[0]), float(fl_arr[1]), float(fl_arr[2]))
	var tc_arr: Array = rdef.get("trail_col", [0.88, 0.86, 0.82])
	var trail_col := Color(float(tc_arr[0]), float(tc_arr[1]), float(tc_arr[2]))
	if not is_bomb:
		# Sleek tapered fiery rocket exhaust streak + continuous wispy translucent curved ribbon (ZERO flat solid cone!)
		var flame := MeshInstance3D.new()
		var fc := CylinderMesh.new()
		fc.top_radius = 0.085
		fc.bottom_radius = 0.014
		fc.height = 1.9
		flame.mesh = fc
		flame.rotation.x = -PI * 0.5
		flame.position = Vector3(0.0, 0.0, 1.35)
		var fmat := StandardMaterial3D.new()
		fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fmat.albedo_color = Color(fcol.r * 2.8, fcol.g * 2.1, fcol.b * 1.3, 0.96)
		fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		flame.material_override = fmat
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(flame)
	var trail_im: ImmediateMesh = null
	var trail_mi: MeshInstance3D = null
	if not is_bomb:
		trail_im = ImmediateMesh.new()
		trail_mi = MeshInstance3D.new()
		trail_mi.mesh = trail_im
		trail_mi.material_override = _get_trail_mat()
		trail_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		battle.add_child(trail_mi)
	var dir := (target_p - start_p).normalized()
	root.look_at(target_p, Vector3.UP)
	if battle.sound != null:
		battle.sound.play("whistle", target_p + Vector3(0.0, 14.0, 0.0), -3.0)
	_rockets.append({
		"node": root, "pos": start_p, "target": target_p, "vel": dir * speed, "is_bomb": is_bomb,
		"item": item, "team": team, "trail_col": trail_col, "flame_col": fcol, "smoke_t": 0.0,
		"trail_mi": trail_mi, "trail_im": trail_im, "pts": PackedVector3Array([start_p]),
	})


const ROCKET_TRAIL_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
varying vec4 v_col;
varying vec2 v_uv;
void vertex() {
	v_col = COLOR;
	v_uv = UV;
}
void fragment() {
	float edge = pow(max(sin(clamp(v_uv.x, 0.0, 1.0) * 3.14159265), 0.0), 1.9);
	float w1 = sin(v_uv.y * 26.0 + v_uv.x * 5.2) * 0.5 + 0.5;
	float w2 = sin(v_uv.y * 59.0 - v_uv.x * 8.7) * 0.5 + 0.5;
	float billow = mix(0.58, 1.18, w1 * 0.65 + w2 * 0.35);
	float tail = smoothstep(0.0, 0.58, v_uv.y);
	float glow = smoothstep(0.86, 1.0, v_uv.y);
	ALBEDO = mix(v_col.rgb * (0.86 + 0.22 * w1), v_col.rgb * 1.75, glow);
	ALPHA = clamp(v_col.a * edge * tail * billow, 0.0, 0.24);
}
"""
static var _trail_mat: ShaderMaterial


func _get_trail_mat() -> ShaderMaterial:
	if _trail_mat == null:
		var sh := Shader.new()
		sh.code = ROCKET_TRAIL_SHADER
		_trail_mat = ShaderMaterial.new()
		_trail_mat.shader = sh
	return _trail_mat


## Wave 4: Launches a parabolic 3D rocket physically from a field vehicle launcher (BM-13N Katyusha / Panzerwerfer 42)
## along a smooth cubic Bézier tangent-matched to the physical rail/tube elevation angle!
func spawn_ballistic_rocket(start_p: Vector3, target_p: Vector3, item: Dictionary, team: int, speed := 86.0, arc_h := 34.0, launch_dir := Vector3.ZERO) -> void:
	var root := Node3D.new()
	battle.add_child(root)
	root.global_position = start_p
	var body := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.052
	cyl.bottom_radius = 0.060
	cyl.height = 1.05
	cyl.radial_segments = 10
	body.mesh = cyl
	body.rotation.x = -PI * 0.5
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.18, 0.20, 0.17)
	bmat.roughness = 0.65
	body.material_override = bmat
	root.add_child(body)
	var rdef: Dictionary = item.get("rocket", {})
	var fl_arr: Array = rdef.get("flame", [1.0, 0.48, 0.10])
	var fcol := Color(float(fl_arr[0]), float(fl_arr[1]), float(fl_arr[2]))
	var tc_arr: Array = rdef.get("trail_col", [0.90, 0.88, 0.84])
	var trail_col := Color(float(tc_arr[0]), float(tc_arr[1]), float(tc_arr[2]))
	var flame := MeshInstance3D.new()
	var fc := CylinderMesh.new()
	fc.top_radius = 0.095
	fc.bottom_radius = 0.018
	fc.height = 2.1
	flame.mesh = fc
	flame.rotation.x = -PI * 0.5
	flame.position = Vector3(0.0, 0.0, 1.45)
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.albedo_color = Color(fcol.r * 3.0, fcol.g * 2.2, fcol.b * 1.2, 0.98)
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flame.material_override = fmat
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(flame)
	# Real continuous soft wispy curved 3D smoke ribbon mesh following the full parabolic flight path!
	var trail_im := ImmediateMesh.new()
	var trail_mi := MeshInstance3D.new()
	trail_mi.mesh = trail_im
	trail_mi.material_override = _get_trail_mat()
	trail_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	battle.add_child(trail_mi)
	var flat_v := Vector3(target_p.x - start_p.x, 0.0, target_p.z - start_p.z)
	var dist := maxf(20.0, flat_v.length())
	var horiz_dir := flat_v / dist
	var dur := clampf(dist / maxf(speed, 40.0), 0.90, 4.8)
	# Match initial Bézier tangent to the physical rail direction (authentic ~28-35° climb instead of vertical 65° jump!)
	var dir0: Vector3
	if launch_dir.length_squared() > 0.1:
		var elev_y := clampf(launch_dir.normalized().y, 0.36, 0.62)
		dir0 = (horiz_dir * sqrt(maxf(0.05, 1.0 - elev_y * elev_y)) + Vector3(0.0, elev_y, 0.0)).normalized()
	else:
		dir0 = (horiz_dir * 0.82 + Vector3(0.0, 0.57, 0.0)).normalized()
	var p1: Vector3 = start_p + dir0 * clampf(dist * 0.38, 14.0, 68.0)
	var apex_y := maxf(p1.y, maxf(start_p.y, target_p.y) + clampf(arc_h * (dist / 150.0), 16.0, 52.0))
	var p2: Vector3 = target_p - horiz_dir * clampf(dist * 0.24, 10.0, 48.0) + Vector3(0.0, apex_y - target_p.y, 0.0)
	root.look_at(start_p + dir0 * 8.0, Vector3.UP)
	if battle.sound != null:
		if battle.sound.has_method("katyusha_salvo"):
			battle.sound.katyusha_salvo(start_p)
		else:
			battle.sound.cannon(150.0, start_p)
		battle.sound.play("whistle", target_p + Vector3(0.0, 14.0, 0.0), -4.0)
	_rockets.append({
		"node": root, "flame": flame, "pos": start_p, "start": start_p, "p1": p1, "p2": p2, "target": target_p, "vel": dir0 * speed,
		"ballistic": true, "t": 0.0, "dur": dur, "arc_h": arc_h, "is_bomb": false,
		"item": item, "team": team, "trail_col": trail_col, "flame_col": fcol, "smoke_t": 0.0,
		"trail_mi": trail_mi, "trail_im": trail_im, "pts": PackedVector3Array([start_p]),
	})


func _rebuild_curved_trail(im: ImmediateMesh, pts: PackedVector3Array, fcol: Color, tcol: Color, half_w := 0.28) -> void:
	im.clear_surfaces()
	var n := pts.size()
	if n < 2:
		return
	var cam: Camera3D = battle.get_viewport().get_camera_3d()
	var cam_pos: Vector3 = cam.global_position if cam != null else (pts[n - 1] + Vector3(0.0, 35.0, 35.0))
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in range(n):
		var u := float(i) / float(n - 1)  # 0 = oldest fading tail, 1 = rocket nozzle
		var p := pts[i]
		var tang := (pts[mini(n - 1, i + 1)] - pts[maxi(0, i - 1)]).normalized()
		if tang.length_squared() < 0.001:
			tang = Vector3.UP
		var view_d: Vector3 = (cam_pos - p).normalized()
		var side := tang.cross(view_d).normalized()
		if side.length_squared() < 0.001:
			side = Vector3.RIGHT
		var w := lerpf(half_w * 2.1, half_w * 0.42, pow(u, 1.15)) * (0.86 + 0.24 * sin(float(i) * 1.35))
		var drift := side * sin(float(i) * 0.85) * (1.0 - u) * 0.14
		var col := tcol.lerp(fcol * 1.4, smoothstep(0.84, 1.0, u))
		col.a = clampf(lerpf(0.10, 0.56, u), 0.0, 0.56)
		im.surface_set_color(col)
		im.surface_set_uv(Vector2(0.0, u))
		im.surface_add_vertex(p + drift - side * w)
		im.surface_set_color(col)
		im.surface_set_uv(Vector2(1.0, u))
		im.surface_add_vertex(p + drift + side * w)
	im.surface_end()


## Wave 4: Launches a high-arc indirect mortar bomb physically from an SP mortar halftrack (Sd.Kfz. 251/2)!
func spawn_ballistic_mortar(start_p: Vector3, target_p: Vector3, item: Dictionary, team: int, speed := 58.0, arc_h := 46.0) -> void:
	var root := Node3D.new()
	battle.add_child(root)
	root.global_position = start_p
	var body := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.042
	cyl.bottom_radius = 0.055
	cyl.height = 0.52
	cyl.radial_segments = 8
	body.mesh = cyl
	body.rotation.x = -PI * 0.5
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.22, 0.23, 0.21)
	bmat.roughness = 0.55
	body.material_override = bmat
	root.add_child(body)
	var dist := maxf(18.0, start_p.distance_to(target_p))
	var dur := clampf(dist / maxf(speed, 35.0), 1.15, 5.2)
	var eff_arc := clampf(arc_h * clampf(dist / 120.0, 0.55, 1.45), 24.0, 74.0)
	if battle.vfx != null:
		battle.vfx.cloud(VfxManager.PUFF, start_p, Vector3.ONE * 0.95, {"col": Color(0.88, 0.87, 0.84), "life": 1.25, "vel": Vector3(0.0, 2.8, 0.0), "dense": 2.8, "fire": 0.45, "grow": 1.75, "instant": true})
		battle.vfx.flash(start_p, Color(1.0, 0.80, 0.38), 3.0, 10.0, 0.11)
	if battle.sound != null:
		battle.sound.cannon(50.0, start_p)
		battle.sound.play("whistle", target_p + Vector3(0.0, 18.0, 0.0), -5.0)
	var trail_im := ImmediateMesh.new()
	var trail_mi := MeshInstance3D.new()
	trail_mi.mesh = trail_im
	trail_mi.material_override = _get_trail_mat()
	trail_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	battle.add_child(trail_mi)
	_rockets.append({
		"node": root, "pos": start_p, "start": start_p, "target": target_p, "vel": Vector3.UP,
		"ballistic": true, "t": 0.0, "dur": dur, "arc_h": eff_arc, "is_bomb": true,
		"item": item, "team": team, "trail_col": Color(0.86, 0.85, 0.82), "flame_col": Color(0.92, 0.84, 0.62), "smoke_t": 0.0,
		"trail_mi": trail_mi, "trail_im": trail_im, "pts": PackedVector3Array([start_p]),
	})


func _run_rockets(delta: float) -> void:
	if _rockets.is_empty():
		return
	var keep: Array = []
	for rk in _rockets:
		var node: Node3D = rk["node"]
		if not is_instance_valid(node):
			continue
		var tgt: Vector3 = rk["target"]
		if bool(rk.get("ballistic", false)):
			var nt: float = float(rk["t"]) + delta
			var dur: float = maxf(0.1, float(rk["dur"]))
			var u := clampf(nt / dur, 0.0, 1.0)
			var st: Vector3 = rk["start"]
			var prev_p: Vector3 = rk["pos"]
			var pos: Vector3
			if rk.has("p1") and rk.has("p2"):
				var om := 1.0 - u
				pos = st * (om * om * om) + (rk["p1"] as Vector3) * (3.0 * om * om * u) + (rk["p2"] as Vector3) * (3.0 * om * u * u) + tgt * (u * u * u)
			else:
				pos = st.lerp(tgt, u)
				pos.y += sin(u * PI) * float(rk["arc_h"])
			rk["t"] = nt
			rk["pos"] = pos
			node.global_position = pos
			var mv := pos - prev_p
			if mv.length_squared() > 0.0004:
				rk["vel"] = mv / maxf(delta, 0.001)
				node.look_at(pos + mv.normalized() * 6.0, Vector3.UP)
			# Solid-fuel rocket motor burns out mid-flight so terminal descent shows realistic smoke coasting
			if rk.has("flame") and is_instance_valid(rk["flame"]):
				(rk["flame"] as Node3D).visible = u < 0.62
			if u >= 1.0 or (u > 0.25 and pos.y <= battle.terrain.h(pos) + 0.25):
				node.queue_free()
				if rk.has("trail_mi") and is_instance_valid(rk["trail_mi"]):
					(rk["trail_mi"] as Node).queue_free()
				_land(tgt, rk["item"], int(rk["team"]))
				continue
			if rk.has("trail_im") and is_instance_valid(rk.get("trail_mi")):
				var pts: PackedVector3Array = rk["pts"]
				if pts.is_empty() or pts[pts.size() - 1].distance_to(pos) > 0.85:
					pts.append(pos)
					if pts.size() > 72:
						pts = pts.slice(pts.size() - 72)
					rk["pts"] = pts
				var fc_live: Color = rk["flame_col"] if u < 0.62 else rk["trail_col"]
				_rebuild_curved_trail(rk["trail_im"], pts, fc_live, rk["trail_col"], 0.09 if bool(rk.get("is_bomb", false)) else 0.16)
			keep.append(rk)
			continue
		var pos: Vector3 = rk["pos"]
		var vel: Vector3 = rk["vel"]
		var step := vel * delta
		var rem := pos.distance_to(tgt)
		if step.length() >= rem or pos.y <= battle.terrain.h(pos) + 0.25:
			node.queue_free()
			if rk.has("trail_mi") and is_instance_valid(rk["trail_mi"]):
				(rk["trail_mi"] as Node).queue_free()
			_land(tgt, rk["item"], int(rk["team"]))
			continue
		pos += step
		rk["pos"] = pos
		node.global_position = pos
		if not bool(rk.get("is_bomb", false)):
			if rk.has("trail_im") and rk["trail_im"] != null and is_instance_valid(rk.get("trail_mi")):
				var pts_s: PackedVector3Array = rk["pts"]
				if pts_s.is_empty() or pts_s[pts_s.size() - 1].distance_to(pos) > 0.75:
					pts_s.append(pos)
					if pts_s.size() > 28:
						pts_s = pts_s.slice(pts_s.size() - 28)
					rk["pts"] = pts_s
				_rebuild_curved_trail(rk["trail_im"], pts_s, rk["flame_col"], rk["trail_col"], 0.14)
			rk["smoke_t"] = float(rk["smoke_t"]) - delta
			if float(rk["smoke_t"]) <= 0.0:
				rk["smoke_t"] = 0.065
				var back_dir := -vel.normalized()
				if battle.vfx != null:
					battle.vfx.spark(pos + back_dir * 0.9, 0.09, 0.22, back_dir * 14.0 + Vector3(randf_range(-2.2, 2.2), randf_range(-2.2, 2.2), randf_range(-2.2, 2.2)), rk["flame_col"], 2.0)
		keep.append(rk)
	_rockets = keep


## Spawns a real articulated 3D WWII aircraft (Ju-87 Stuka or IL-2 Sturmovik) flying across the battlefield!
func launch_airstrike(team: int, item: Dictionary, target_p: Vector3) -> Node3D:
	var adef: Dictionary = item.get("airstrike", {})
	last_airstrike_time[team] = battle.sim_time
	var kind := str(adef.get("kind", "stuka"))
	var mdl := str(adef.get("model", "ju87_stuka"))
	var glb_path := "res://assets/models/vehicles/%s.glb" % mdl
	var plane := Node3D.new()
	plane.name = "Airstrike_" + kind
	battle.add_child(plane)
	var prop: Node3D = null
	if ResourceLoader.exists(glb_path):
		var sc: PackedScene = load(glb_path)
		if sc != null:
			var inst := sc.instantiate()
			var pmat := _make_aircraft_material(mdl)
			for mi in inst.find_children("*", "MeshInstance3D", true, false):
				var m3 := mi as MeshInstance3D
				if pmat != null:
					m3.material_override = pmat
				m3.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				if m3.name == "Prop":
					prop = m3
			plane.add_child(inst)
			inst.scale = Vector3.ONE * 0.88
	else:
		push_error("[Support] Missing 3D aircraft GLB: " + glb_path)

	var from_x := -1.0 if team == 0 else 1.0
	var dir_x := -from_x
	var tgt_g: Vector3 = battle.terrain.on_ground(battle.clamp_to_map(target_p))
	# Prevent mid-air collisions when multiple aircraft operate simultaneously by offsetting lane & altitude
	var slot_idx := _aircraft.size()
	var lane_z := (float(slot_idx % 2) * 2.0 - 1.0) * 18.0 * float((slot_idx + 1) / 2) if slot_idx > 0 else 0.0
	var alt_bonus := float(slot_idx) * 7.5
	var start_alt := (66.0 if kind == "stuka" else 26.0) + alt_bonus
	var start_pos := tgt_g + Vector3(from_x * 190.0, start_alt, lane_z)
	plane.global_position = start_pos
	if battle.sound != null:
		if kind == "stuka" and battle.sound.has_method("stuka_dive"):
			battle.sound.stuka_dive(tgt_g + Vector3(0.0, 32.0, 0.0))
		else:
			battle.sound.play("whistle", tgt_g + Vector3(0.0, 32.0, 0.0), 1.5)
	if battle.hud != null and battle.hud.has_method("push_alert") and team == battle.player_team:
		var title := "JU-87 STUKA DIVING!" if kind == "stuka" else "IL-2 STURMOVIK STRAFE!"
		battle.hud.push_alert(title, "CLOSE AIR SUPPORT ON TARGET", tgt_g, UiKit.C_ACCENT, 5.5)

	_aircraft.append({
		"node": plane, "prop": prop, "kind": kind, "team": team, "item": item, "adef": adef,
		"pos": start_pos, "target": tgt_g, "dir_x": dir_x, "lane_z": lane_z, "alt_bonus": alt_bonus,
		"t": 0.0, "dur": 7.6, "dropped": false, "rockets_fired": 0, "cannon_t": 0.0, "aa_t": 0.08, "bomb": null,
		"hp": 460.0 if kind == "il2" else 360.0, "shot_down": false, "crash_vel": Vector3.ZERO, "smoke_t": 0.0,
	})
	return plane


## Purges all active aircraft, rockets, smoke ribbons and queued incoming shells (used by Sandbox CLEAR).
func clear_all() -> void:
	for ac in _aircraft:
		if is_instance_valid(ac.get("node")):
			(ac["node"] as Node).queue_free()
	_aircraft.clear()
	for rk in _rockets:
		if is_instance_valid(rk.get("node")):
			(rk["node"] as Node).queue_free()
		if is_instance_valid(rk.get("trail_mi")):
			(rk["trail_mi"] as Node).queue_free()
	_rockets.clear()
	_incoming.clear()
	missions.clear()


func _make_aircraft_material(mdl: String) -> ShaderMaterial:
	if _air_shader == null:
		_air_shader = Shader.new()
		_air_shader.code = TankModel.PAINT_SHADER
	var stem := "res://assets/models/vehicles/" + mdl
	var sm := ShaderMaterial.new()
	sm.shader = _air_shader
	for p: String in ["col", "nrm", "orm"]:
		var fpath: String = "%s_%s.webp" % [stem, p]
		if ResourceLoader.exists(fpath):
			sm.set_shader_parameter(p, load(fpath))
	sm.set_shader_parameter("dust", 0.05)
	sm.set_shader_parameter("fill", BodyMesh.shadow_fill() * 0.8)
	sm.set_shader_parameter("tint", Vector3(1.0, 1.0, 1.0))
	return sm


func _run_aircraft(delta: float) -> void:
	if _aircraft.is_empty():
		return
	var keep: Array = []
	for ac in _aircraft:
		var node: Node3D = ac["node"]
		if not is_instance_valid(node):
			continue
		ac["t"] = float(ac["t"]) + delta
		var t: float = float(ac["t"])
		var dur: float = float(ac["dur"])
		var u := clampf(t / dur, 0.0, 1.0)
		var tgt: Vector3 = ac["target"]
		var dir_x: float = float(ac["dir_x"])
		var kind: String = str(ac["kind"])
		var prev_pos: Vector3 = ac["pos"]
		var pos := prev_pos

		if bool(ac.get("shot_down", false)):
			var cv: Vector3 = ac["crash_vel"]
			cv.y -= 18.0 * delta
			ac["crash_vel"] = cv
			pos = prev_pos + cv * delta
			ac["pos"] = pos
			node.global_position = pos
			if cv.length_squared() > 0.1:
				node.look_at(pos + cv.normalized() * 10.0, Vector3.UP)
				node.rotate_object_local(Vector3.FORWARD, t * 4.5)
			ac["smoke_t"] = float(ac.get("smoke_t", 0.0)) - delta
			if float(ac["smoke_t"]) <= 0.0 and battle.vfx != null:
				ac["smoke_t"] = 0.065
				battle.vfx.cloud(VfxManager.PUFF, pos, Vector3.ONE * 2.4, {"col": Color(0.24, 0.22, 0.20), "life": 1.9, "vel": Vector3(0.0, 2.0, 0.0), "dense": 2.4, "fire": 0.18, "grow": 2.2})
				battle.vfx.cloud(VfxManager.PUFF, pos, Vector3.ONE * 1.5, {"col": Color(1.0, 0.48, 0.10), "life": 0.36, "vel": Vector3.ZERO, "dense": 4.2, "fire": 0.96, "grow": 1.4})
			var gy: float = battle.terrain.h(pos)
			if pos.y <= gy + 0.8 or t >= dur + 3.5:
				var crash_p := Vector3(pos.x, gy, pos.z)
				if battle.vfx != null and battle.vfx.has_method("contextual_explosion"):
					battle.vfx.contextual_explosion(crash_p, "heavy", 1.55)
				if battle.sound != null:
					battle.sound.explosion(crash_p, 180.0)
				battle.blast(crash_p, {"damage": 240.0, "radius": 11.0, "suppress_radius": 26.0, "struct_power": 520.0, "own_audio": true}, 1 - int(ac["team"]), null)
				node.queue_free()
				continue
			keep.append(ac)
			continue

		var lane_z: float = float(ac.get("lane_z", 0.0))
		var alt_b: float = float(ac.get("alt_bonus", 0.0))
		if kind == "stuka":
			# Dramatic Ju-87 Stuka dive down to ~18m pull-out altitude, SC 250 bomb dropped cleanly from belly!
			var x_off := lerpf(-190.0, 210.0, u) * dir_x
			var alt := 66.0 + alt_b
			if u < 0.48:
				alt = lerpf(66.0 + alt_b, 17.5 + alt_b * 0.4, pow(u / 0.48, 1.35))
			else:
				var pu := (u - 0.48) / 0.52
				alt = 17.5 + alt_b * 0.4 + 78.0 * pow(pu, 1.55)
			var z_bank := lane_z + sin(u * PI) * 5.0 * (1.0 if dir_x > 0.0 else -1.0)
			pos = Vector3(tgt.x + x_off, tgt.y + alt, tgt.z + z_bank)
		else:
			# Low fast treetop IL-2 Sturmovik ground-attack corridor pass (23mm wing cannons + 4x RS-82 underwing rockets)!
			var x_off := lerpf(-200.0, 220.0, u) * dir_x
			var alt := 26.0 + alt_b - sin(clampf(u * 1.4, 0.0, 1.0) * PI) * 11.5 + maxf(0.0, u - 0.62) * 85.0
			pos = Vector3(tgt.x + x_off, tgt.y + alt, tgt.z + lane_z)

		var move_v := pos - prev_pos
		ac["pos"] = pos
		node.global_position = pos
		if move_v.length_squared() > 0.01:
			node.look_at(pos + move_v.normalized() * 10.0, Vector3.UP)
			if kind == "stuka" and u > 0.55:
				node.rotate_object_local(Vector3.FORWARD, sin((u - 0.55) * PI) * 0.45)

		# Fire aircraft weapons AFTER node transform is oriented so wing guns, rockets & belly bombs align 1:1 with the 3D airframe!
		if kind == "stuka":
			if not bool(ac["dropped"]) and u >= 0.41:
				ac["dropped"] = true
				var belly: Vector3 = node.to_global(Vector3(0.0, -0.95, -0.15))
				_spawn_stuka_bomb(belly, tgt, ac["item"], int(ac["team"]))
		else:
			if u >= 0.24 and u <= 0.52:
				ac["cannon_t"] = float(ac["cannon_t"]) - delta
				if float(ac["cannon_t"]) <= 0.0:
					ac["cannon_t"] = 0.085
					var ahead_x := lerpf(-24.0, 22.0, (u - 0.24) / 0.28) * dir_x
					var aim_pt: Vector3 = battle.terrain.on_ground(Vector3(tgt.x + ahead_x, tgt.y, tgt.z + lane_z + randf_range(-2.6, 2.6)))
					for wing_s: float in [-1.0, 1.0]:
						var w_orig: Vector3 = node.to_global(Vector3(wing_s * 2.35, -0.22, -1.45))
						var w_dir := (aim_pt - w_orig).normalized()
						if battle.fx != null:
							battle.fx.aa_tracer(w_orig, aim_pt, 23.0, 0.0)
							battle.fx.impact(aim_pt, Vector3.UP, "earth")
						if battle.vfx != null:
							battle.vfx.flash(w_orig, Color(1.0, 0.82, 0.42), 2.4, 7.0, 0.06)
							battle.vfx.spark(w_orig, 0.07, 0.09, w_dir * 24.0, Color(1.0, 0.90, 0.50), 0.0)
					if battle.sound != null:
						battle.sound.cannon(20.0, pos)
					battle.blast(aim_pt, {"damage": 95.0, "radius": 4.2, "suppress_radius": 14.0, "struct_power": 110.0, "own_audio": true}, int(ac["team"]), null)
			var want_rk := clampi(int((u - 0.26) / 0.045), 0, int(ac["adef"].get("rockets", 4)))
			while int(ac["rockets_fired"]) < want_rk:
				var idx := int(ac["rockets_fired"])
				ac["rockets_fired"] = idx + 1
				var wing_s := -1.0 if idx % 2 == 0 else 1.0
				var rk_start: Vector3 = node.to_global(Vector3(wing_s * (2.8 + float(idx / 2) * 0.65), -0.35, -0.8))
				var rk_tgt: Vector3 = battle.terrain.on_ground(Vector3(tgt.x + lerpf(-12.0, 14.0, float(idx) / 3.0) * dir_x, tgt.y, tgt.z + lane_z + randf_range(-3.5, 3.5)))
				var rk_item := {
					"caliber": 82, "struct": 680,
					"rocket": {"trail_col": [0.88, 0.87, 0.84], "flame": [1.0, 0.55, 0.12]},
					"he": {"damage": float(ac["adef"].get("rocket_dmg", 340.0)), "radius": float(ac["adef"].get("rocket_radius", 12.0)), "suppress_radius": float(ac["adef"].get("suppress_radius", 44.0))},
				}
				spawn_rocket(rk_start, rk_tgt, rk_item, int(ac["team"]), 145.0)

		var prop: Node3D = ac["prop"]
		if prop != null and is_instance_valid(prop):
			prop.rotate_z(delta * 48.0)

		# Continuous 30Hz AA tracking so SPAA & FlaK mounts smoothly lead fast low-flying passes without missing firing ticks!
		var plane_vel: Vector3 = move_v / maxf(delta, 0.001)
		if battle.get("field_guns") != null:
			for fg_t in battle.field_guns:
				if is_instance_valid(fg_t) and fg_t.is_active() and fg_t.team != int(ac["team"]) and fg_t.kind in ["flak38", "aa37"]:
					var d_fgt: float = fg_t.global_position.distance_to(pos)
					if d_fgt < 360.0 and fg_t.has_method("aim_at_air_target"):
						fg_t.aim_at_air_target(pos + plane_vel * clampf(d_fgt / 140.0, 0.04, 0.70))
		for tk_t in battle.active_tanks(1 - int(ac["team"])):
			if is_instance_valid(tk_t) and tk_t.has_method("is_spaa") and tk_t.is_spaa() and tk_t.gun_manned() and tk_t.gun_state < 2 and tk_t.roe != 2:
				var d_tkt: float = tk_t.global_position.distance_to(pos)
				if d_tkt <= float(tk_t.def.get("aa_range", 380.0)):
					tk_t.aim_at_air_target(pos + plane_vel * clampf(d_tkt / 140.0, 0.04, 0.70))

		ac["aa_t"] = float(ac["aa_t"]) - delta
		if float(ac["aa_t"]) <= 0.0:
			ac["aa_t"] = 0.040
			var aa_hit_dmg := 0.0
			var killer_name := ""
			var has_he_flak := false
			var flak_aim := pos
			if battle.get("field_guns") != null:
				for fg in battle.field_guns:
					if is_instance_valid(fg) and fg.is_active() and fg.team != int(ac["team"]) and fg.kind in ["flak38", "aa37"]:
						var d_fg: float = fg.global_position.distance_to(pos)
						if d_fg < 360.0:
							var lead_fg: Vector3 = pos + plane_vel * clampf(d_fg / 140.0, 0.04, 0.70)
							if fg.has_method("aim_at_air_target"):
								fg.aim_at_air_target(lead_fg)
							if fg.has_method("is_aimed_at_air") and not fg.is_aimed_at_air(lead_fg):
								continue
							var mz_fg: Vector3 = fg.muzzle_world_position()
							var cal_fg := float(fg.def.get("gun", {}).get("caliber", 20.0))
							var aim_fg := lead_fg + Vector3(randf_range(-2.6, 2.6), randf_range(-1.8, 1.8), randf_range(-2.6, 2.6))
							var fdir_fg := (aim_fg - mz_fg).normalized()
							if battle.fx != null:
								battle.fx.aa_tracer(mz_fg, aim_fg, cal_fg, 0.0)
								battle.fx.muzzle_flash(mz_fg, fdir_fg, fg.muzzle_socket)
							if battle.vfx != null:
								battle.vfx.cloud(VfxManager.JET, mz_fg, Vector3(0.38, 1.75, 0.38), {
									"col": Color(1.0, 0.88, 0.46), "life": 0.11, "dir": fdir_fg,
									"dense": 4.4, "fire": 1.95, "grow": 1.12, "instant": true,
								})
							if battle.sound != null and randf() < 0.38:
								battle.sound.cannon(cal_fg, mz_fg)
							aa_hit_dmg += 1.2
							killer_name = fg.short_name
							has_he_flak = true
							flak_aim = lead_fg
			for tk in battle.active_tanks(1 - int(ac["team"])):
				if not is_instance_valid(tk) or not tk.has_method("is_spaa") or not tk.is_spaa():
					continue
				if not tk.gun_manned() or tk.gun_state >= 2 or tk.ammo_total() <= 0 or tk.roe == 2:
					continue
				var aa_rng: float = float(tk.def.get("aa_range", 380.0))
				var d_tk: float = tk.global_position.distance_to(pos)
				if d_tk <= aa_rng:
					var lead_tk: Vector3 = pos + plane_vel * clampf(d_tk / 140.0, 0.04, 0.70)
					tk.aim_at_air_target(lead_tk)
					if not tk.is_aimed_at_air(lead_tk):
						continue
					var cal_tk := float(tk.def.get("gun", {}).get("caliber", 20.0))
					var bpos: Array[Vector3] = tk.model.muzzle_world_positions() if (tk.model != null and tk.model.has_method("muzzle_world_positions")) else [tk.muzzle_position()]
					var n_b := maxi(1, bpos.size())
					var fire_n := mini(2, n_b)
					var spread := 2.6 if cal_tk >= 30.0 else 3.4
					for k in range(fire_n):
						var bi := posmod(int(tk._aa_barrel_idx) + k, n_b)
						var tip_b: Vector3 = bpos[bi]
						var sock_b: Node3D = tk.model.muzzle_socket_at(bi) if (tk.model != null and tk.model.has_method("muzzle_socket_at")) else null
						var aim_p := lead_tk + Vector3(randf_range(-spread, spread), randf_range(-spread * 0.65, spread * 0.65), randf_range(-spread, spread))
						var fdir := (aim_p - tip_b).normalized()
						if battle.fx != null:
							# Fire right from the barrel mouth (0.0m) + second mid-stream bolt so tracers visibly connect right out of the barrel!
							battle.fx.aa_tracer(tip_b, aim_p, cal_tk, 0.0)
							battle.fx.muzzle_flash(tip_b, fdir, sock_b)
						if battle.vfx != null:
							var fl_w := 0.22 if cal_tk < 12.0 else (0.32 if cal_tk < 30.0 else 0.46)
							var fl_l := 1.05 if cal_tk < 12.0 else (1.35 if cal_tk < 30.0 else 1.85)
							battle.vfx.cloud(VfxManager.JET, tip_b, Vector3(fl_w, fl_l, fl_w), {
								"col": Color(1.0, 0.88, 0.46), "life": 0.11, "dir": fdir,
								"dense": 4.4, "fire": 1.95, "grow": 1.12, "instant": true,
							})
					tk._aa_barrel_idx = posmod(int(tk._aa_barrel_idx) + fire_n, n_b)
					if battle.sound != null and randf() < 0.35:
						if cal_tk < 12.0:
							battle.sound.shot({"name": "Maxim", "type": "mg"}, bpos[0])
						else:
							battle.sound.cannon(cal_tk, bpos[0])
					aa_hit_dmg += float(tk.def.get("aa_dps", 30.0)) * 0.055
					killer_name = tk.short_name
					if cal_tk >= 20.0:
						has_he_flak = true
						flak_aim = lead_tk
			if aa_hit_dmg > 0.0:
				ac["hp"] = float(ac.get("hp", 100.0)) - aa_hit_dmg
				# Crisp dark charcoal-slate WWII 20mm/37mm HE flak bursts around the sky corridor (fire=0.0 -> ZERO dark-red orbs glued onto aircraft!)
				if has_he_flak and battle.vfx != null and randf() < 0.42:
					var flak_dir := Vector3(randf_range(-1.0, 1.0), randf_range(-0.30, 0.55), randf_range(-1.0, 1.0)).normalized()
					var fp := pos + flak_dir * randf_range(6.5, 13.0)
					battle.vfx.cloud(VfxManager.PUFF, fp, Vector3.ONE * 1.45, {"col": Color(0.22, 0.22, 0.24), "life": 0.72, "vel": Vector3.ZERO, "dense": 1.65, "fire": 0.0, "grow": 1.55, "instant": true})
					battle.vfx.flash(fp, Color(1.0, 0.84, 0.46), 2.5, 8.0, 0.05)
				if float(ac["hp"]) <= 0.0 and not bool(ac.get("shot_down", false)):
					ac["shot_down"] = true
					ac["crash_vel"] = plane_vel * 0.72 + Vector3(0.0, -8.0, 0.0)
					if battle.vfx != null:
						battle.vfx.flash(pos, Color(1.0, 0.55, 0.12), 8.0, 32.0, 0.26)
						battle.vfx.cloud(VfxManager.PUFF, pos, Vector3.ONE * 4.2, {"col": Color(0.26, 0.22, 0.18), "life": 2.4, "vel": Vector3(0.0, 2.0, 0.0), "dense": 2.8, "fire": 0.88, "grow": 2.2, "instant": true})
					if battle.sound != null:
						battle.sound.explosion(pos, 140.0)
					var aname := "JU-87 STUKA" if kind == "stuka" else "IL-2 STURMOVIK"
					battle.log_event("%s shot down by %s!" % [aname, killer_name])
					if battle.hud != null and battle.hud.has_method("push_alert"):
						battle.hud.push_alert("%s SHOT DOWN!" % aname, "DESTROYED BY %s AA FIRE" % killer_name.to_upper(), pos, UiKit.C_GOOD if int(ac["team"]) != battle.player_team else UiKit.C_BAD, 5.0)

		if t >= dur:
			node.queue_free()
			continue
		keep.append(ac)
	_aircraft = keep


func _spawn_stuka_bomb(start_p: Vector3, target_p: Vector3, item: Dictionary, team: int) -> void:
	var adef: Dictionary = item.get("airstrike", {})
	var bomb_item := {
		"caliber": 250, "struct": float(item.get("struct", 2000.0)),
		"rocket": {"trail_col": [0.35, 0.34, 0.32], "flame": [0.95, 0.65, 0.25]},
		"he": {
			"damage": float(adef.get("bomb_dmg", 650.0)),
			"radius": float(adef.get("bomb_radius", 20.0)),
			"suppress_radius": float(adef.get("suppress_radius", 52.0)),
		},
	}
	spawn_rocket(start_p, target_p, bomb_item, team, 76.0, true)


func _run_incoming(delta: float) -> void:
	if _incoming.is_empty():
		return
	var keep: Array = []
	for r in _incoming:
		r["t"] -= delta
		var item: Dictionary = r["item"]
		if not r["whistled"] and r["t"] < 1.6:
			r["whistled"] = true
			battle.sound.play("whistle", r["pos"] + Vector3(0.0, 8.0, 0.0), -2.0 if not item.has("smoke") else -6.0)
		if r["t"] > 0.0:
			keep.append(r)
			continue
		_land(r["pos"], item, int(r["team"]))
	_incoming = keep


func _land(p: Vector3, item: Dictionary, team: int) -> void:
	if item.has("flare"):
		var fl: Dictionary = item["flare"]
		var life := float(fl.get("life", 36.0))
		var rad := float(fl.get("r", 75.0))
		if battle.vfx != null and battle.vfx.has_method("spawn_flare"):
			battle.vfx.spawn_flare(p, life, rad)
		battle.sound.play("whistle", p + Vector3(0.0, 22.0, 0.0), -5.0)
		battle.active_flares.append({"pos": p, "r": rad, "until": battle.sim_time + life})
		if battle.hud != null and battle.hud.has_method("push_alert") and team == battle.player_team:
			battle.hud.push_alert("ILLUMINATION FLARE BURNING", "SECTOR LIT FOR %dS · CLICK TO JUMP" % int(life), p, UiKit.C_ACCENT, 6.0)
		return
	if item.has("smoke"):
		var sm: Dictionary = item["smoke"]
		var life := float(sm.get("life", 60.0))
		var rad := float(sm.get("r", 9.0))
		battle.fx.smoke_screen(p, life, rad)
		battle.fx.dust_puff(p, 1.5)
		battle.sound.impact("dirt", p, 2.0)
		battle.smokes.append({"pos": p + Vector3(0.0, 2.0, 0.0), "r": rad, "until": battle.sim_time + life})
		return
	var he: Dictionary = (item["he"] as Dictionary).duplicate()
	he["struct_power"] = float(item.get("struct", 300.0))
	he["struct_radius"] = 2.5 + float(item.get("caliber", 80.0)) / 40.0
	he["fire"] = 0.25
	battle.blast(p + Vector3(0.0, 0.1, 0.0), he, team, null)
	if float(item.get("caliber", 80.0)) >= 100.0:
		battle.sound.explosion(p, true, 8.0)


# ---------------------------------------------------------------- AI

## Combined-Arms Off-Map Support AI:
## Calls Stuka/IL-2 airstrikes on enemy armor/clusters, rocket & howitzer barrages on dense infantry,
## tactical smoke screens to cover pinned assaults, and night illumination flares!
func _ai_think(team: int) -> void:
	if busy(team):
		return
	var cat := catalog(team)
	if cat.is_empty():
		return
	var reserve := 150.0 if battle.capture != null else 0.0
	var foes: Array = battle.visible_enemies(team)
	var foe_tanks: Array = battle.visible_enemy_tanks(team)

	# 1. Night battle: drop illumination flare over enemy contact if dark
	if battle.weather != null and str(battle.weather.time_key) == "NIGHT" and not foes.is_empty():
		var flare_item = null
		for it in cat:
			if it.has("flare"):
				flare_item = it; break
		if flare_item != null and points(team) - float(flare_item["cost"]) >= reserve * 0.5:
			var fp: Vector3 = foes[0].global_position
			var already_lit := false
			for fl in battle.active_flares:
				if (fl["pos"] as Vector3).distance_to(fp) < 60.0:
					already_lit = true; break
			if not already_lit and call_fire(team, flare_item, fp) == "":
				_ai_timer[team] = randf_range(35.0, 55.0)
				return

	# 2. Heavy enemy armor spotted -> call Ju-87 Stuka / IL-2 Sturmovik airstrike!
	if not foe_tanks.is_empty():
		var air_item = null
		for it in cat:
			if it.has("airstrike"):
				air_item = it; break
		if air_item != null and points(team) - float(air_item["cost"]) >= reserve:
			for tk in foe_tanks:
				if not is_instance_valid(tk) or not tk.is_active():
					continue
				var tp: Vector3 = tk.global_position
				var own_close := false
				for f in battle.active_soldiers(team):
					if f.global_position.distance_to(tp) < 34.0:
						own_close = true; break
				if not own_close and randf() < 0.65 and call_fire(team, air_item, tp) == "":
					_ai_timer[team] = randf_range(75.0, 115.0)
					return

	# 3. Friendly assault pinned -> pop tactical smoke screen in front of enemy fire!
	var pinned_n := 0
	var pinned_c := Vector3.ZERO
	for s in battle.active_soldiers(team):
		if s.suppression > 58.0:
			pinned_n += 1
			pinned_c += s.global_position
	if pinned_n >= 4 and not foes.is_empty():
		pinned_c /= float(pinned_n)
		var smoke_item = null
		for it in cat:
			if it.has("smoke"):
				smoke_item = it; break
		if smoke_item != null and points(team) - float(smoke_item["cost"]) >= reserve * 0.7:
			var near_f: Vector3 = foes[0].global_position
			var best_fd := INF
			for e in foes:
				var dd: float = e.global_position.distance_to(pinned_c)
				if dd < best_fd:
					best_fd = dd; near_f = e.global_position
			var sm_pos := pinned_c.lerp(near_f, 0.55)
			if randf() < 0.45 and call_fire(team, smoke_item, sm_pos) == "":
				_ai_timer[team] = randf_range(50.0, 75.0)
				return

	# 4. Enemy infantry / gun clusters -> call rocket salvos, heavy artillery or mortars!
	var best_p = null
	var best_score := 0.0
	for e in foes:
		if e.has_method("is_tank"):
			continue
		var n := 0
		var c: Vector3 = Vector3.ZERO
		for o in foes:
			if not o.has_method("is_tank") and o.global_position.distance_to(e.global_position) < 18.0:
				n += 1
				c += o.global_position
		c /= float(maxi(n, 1))
		var score := float(n) + (1.5 if e.role in ["mg", "mortar", "crew"] else 0.0)
		if score > best_score:
			var own_near := false
			for f in battle.active_soldiers(team):
				if f.global_position.distance_to(c) < 44.0:
					own_near = true; break
			if not own_near:
				best_score = score
				best_p = c
	if best_p == null or best_score < 2.5:
		return
	var pick = null
	for item in cat:
		if item.has("smoke") or item.has("flare"):
			continue
		var big: bool = float(item.get("caliber", 80.0)) >= 100.0 or item.has("rocket") or item.has("airstrike")
		if big and best_score < 3.8:
			continue
		if points(team) - float(item["cost"]) < reserve:
			continue
		if pick == null or float(item["cost"]) > float(pick["cost"]):
			pick = item
	if pick != null and randf() < 0.65:
		if call_fire(team, pick, best_p) == "":
			_ai_timer[team] = randf_range(65.0, 100.0)
