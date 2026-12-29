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


## The dedicated Artillery Observer (or officer) who can see the spot best, or null.
func observer_for(team: int, point: Vector3):
	var best = null
	var best_score := OBSERVE_RANGE
	for s in battle.active_soldiers(team):
		if s.role != "officer" and s.role != "observer":
			continue
		var d: float = s.global_position.distance_to(point)
		var sc := d - (220.0 if s.role == "observer" else 0.0)
		if d < OBSERVE_RANGE and sc < best_score and battle.has_los(s.observer_eye(), point + Vector3(0.0, 1.0, 0.0)):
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
				var good: bool = obs != null and is_instance_valid(obs) and obs.is_active() \
					and battle.has_los(obs.observer_eye(), p + Vector3(0.0, 1.0, 0.0))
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
		# Sleek tapered fiery rocket exhaust streak + continuous 16m billowing smoke ribbon (zero pool exhaustion!)
		var flame := MeshInstance3D.new()
		var fc := CylinderMesh.new()
		fc.top_radius = 0.095
		fc.bottom_radius = 0.014
		fc.height = 3.8
		flame.mesh = fc
		flame.rotation.x = -PI * 0.5
		flame.position = Vector3(0.0, 0.0, 2.3)
		var fmat := StandardMaterial3D.new()
		fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fmat.albedo_color = Color(fcol.r * 2.8, fcol.g * 2.1, fcol.b * 1.3, 0.96)
		fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		flame.material_override = fmat
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(flame)

		var ribbon := MeshInstance3D.new()
		var rc := CylinderMesh.new()
		rc.top_radius = 0.11
		rc.bottom_radius = 0.62
		rc.height = 17.5
		rc.radial_segments = 10
		ribbon.mesh = rc
		ribbon.rotation.x = -PI * 0.5
		ribbon.position = Vector3(0.0, 0.0, 11.4)
		var rmat := StandardMaterial3D.new()
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.albedo_color = Color(trail_col.r, trail_col.g, trail_col.b, 0.44)
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		ribbon.material_override = rmat
		ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(ribbon)
	var dir := (target_p - start_p).normalized()
	root.look_at(target_p, Vector3.UP)
	if battle.sound != null:
		battle.sound.play("whistle", target_p + Vector3(0.0, 14.0, 0.0), -3.0)
	_rockets.append({
		"node": root, "pos": start_p, "target": target_p, "vel": dir * speed, "is_bomb": is_bomb,
		"item": item, "team": team, "trail_col": trail_col, "flame_col": fcol, "smoke_t": 0.0,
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
	ALBEDO = mix(v_col.rgb * (0.84 + 0.24 * w1), v_col.rgb * 1.9, glow);
	ALPHA = clamp(v_col.a * edge * tail * billow, 0.0, 0.54);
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


## Wave 4: Launches a parabolic 3D rocket physically from a field vehicle launcher (BM-13N Katyusha / Panzerwerfer 42)!
func spawn_ballistic_rocket(start_p: Vector3, target_p: Vector3, item: Dictionary, team: int, speed := 86.0, arc_h := 34.0) -> void:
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
	fc.top_radius = 0.11
	fc.bottom_radius = 0.02
	fc.height = 2.4
	flame.mesh = fc
	flame.rotation.x = -PI * 0.5
	flame.position = Vector3(0.0, 0.0, 1.55)
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.albedo_color = Color(fcol.r * 3.0, fcol.g * 2.2, fcol.b * 1.2, 0.98)
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flame.material_override = fmat
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(flame)
	# Real continuous soft wispy curved 3D smoke ribbon mesh following the parabolic flight path!
	var trail_im := ImmediateMesh.new()
	var trail_mi := MeshInstance3D.new()
	trail_mi.mesh = trail_im
	trail_mi.material_override = _get_trail_mat()
	trail_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	battle.add_child(trail_mi)
	var dist := maxf(20.0, start_p.distance_to(target_p))
	var dur := clampf(dist / maxf(speed, 40.0), 0.75, 4.8)
	var eff_arc := clampf(arc_h * (dist / 140.0), 14.0, 58.0)
	if battle.vfx != null:
		battle.vfx.cloud(VfxManager.PUFF, start_p, Vector3.ONE * 1.8, {"col": Color(0.84, 0.80, 0.74), "life": 1.3, "vel": Vector3(0.0, 1.5, 0.0), "dense": 3.0, "fire": 0.45, "grow": 1.7})
		battle.vfx.flash(start_p, fcol, 3.5, 14.0, 0.14)
	if battle.sound != null:
		battle.sound.cannon(150.0, start_p)
		battle.sound.play("whistle", target_p + Vector3(0.0, 14.0, 0.0), -4.0)
	_rockets.append({
		"node": root, "pos": start_p, "start": start_p, "target": target_p, "vel": Vector3.UP,
		"ballistic": true, "t": 0.0, "dur": dur, "arc_h": eff_arc, "is_bomb": false,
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
		col.a = clampf(lerpf(0.18, 0.72, u), 0.0, 0.72)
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
		battle.vfx.cloud(VfxManager.PUFF, start_p, Vector3.ONE * 1.2, {"col": Color(0.86, 0.86, 0.84), "life": 1.1, "vel": Vector3(0.0, 2.8, 0.0), "dense": 3.0, "grow": 1.6})
		battle.vfx.flash(start_p, Color(1.0, 0.78, 0.36), 2.4, 10.0, 0.10)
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
			var pos := st.lerp(tgt, u)
			pos.y += sin(u * PI) * float(rk["arc_h"])
			rk["t"] = nt
			rk["pos"] = pos
			node.global_position = pos
			var mv := pos - prev_p
			if mv.length_squared() > 0.0004:
				rk["vel"] = mv / maxf(delta, 0.001)
				node.look_at(pos + mv.normalized() * 6.0, Vector3.UP)
			if u >= 1.0 or (u > 0.25 and pos.y <= battle.terrain.h(pos) + 0.25):
				node.queue_free()
				if rk.has("trail_mi") and is_instance_valid(rk["trail_mi"]):
					(rk["trail_mi"] as Node).queue_free()
				_land(tgt, rk["item"], int(rk["team"]))
				continue
			if rk.has("trail_im") and is_instance_valid(rk.get("trail_mi")):
				var pts: PackedVector3Array = rk["pts"]
				if pts.is_empty() or pts[pts.size() - 1].distance_to(pos) > 0.75:
					pts.append(pos)
					if pts.size() > 24:
						pts = pts.slice(pts.size() - 24)
					rk["pts"] = pts
				_rebuild_curved_trail(rk["trail_im"], pts, rk["flame_col"], rk["trail_col"], 0.11 if bool(rk.get("is_bomb", false)) else 0.28)
			keep.append(rk)
			continue
		var pos: Vector3 = rk["pos"]
		var vel: Vector3 = rk["vel"]
		var step := vel * delta
		var rem := pos.distance_to(tgt)
		if step.length() >= rem or pos.y <= battle.terrain.h(pos) + 0.25:
			node.queue_free()
			_land(tgt, rk["item"], int(rk["team"]))
			continue
		pos += step
		rk["pos"] = pos
		node.global_position = pos
		if not bool(rk.get("is_bomb", false)):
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
	var start_alt := 68.0 if kind == "stuka" else 24.0
	var start_pos := tgt_g + Vector3(from_x * 190.0, start_alt, randf_range(-10.0, 10.0))
	plane.global_position = start_pos
	if battle.sound != null:
		battle.sound.play("whistle", tgt_g + Vector3(0.0, 32.0, 0.0), 1.5)
	if battle.hud != null and battle.hud.has_method("push_alert") and team == battle.player_team:
		var title := "JU-87 STUKA DIVING!" if kind == "stuka" else "IL-2 STURMOVIK STRAFE!"
		battle.hud.push_alert(title, "CLOSE AIR SUPPORT ON TARGET", tgt_g, UiKit.C_ACCENT, 5.5)

	_aircraft.append({
		"node": plane, "prop": prop, "kind": kind, "team": team, "item": item, "adef": adef,
		"pos": start_pos, "target": tgt_g, "dir_x": dir_x, "t": 0.0, "dur": 7.6,
		"dropped": false, "rockets_fired": 0, "cannon_t": 0.0, "aa_t": 0.16, "bomb": null,
		"hp": 100.0, "shot_down": false, "crash_vel": Vector3.ZERO, "smoke_t": 0.0,
	})
	return plane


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

		if kind == "stuka":
			# Dramatic Ju-87 Stuka dive down to 16m treetop pull-out altitude (clearly visible in RTS camera!), SC 250 bomb drop!
			var x_off := lerpf(-190.0, 210.0, u) * dir_x
			var alt := 68.0
			if u < 0.48:
				alt = lerpf(68.0, 16.5, pow(u / 0.48, 1.35))
			else:
				var pu := (u - 0.48) / 0.52
				alt = 16.5 + 78.0 * pow(pu, 1.55)
			var z_bank := sin(u * PI) * 6.0 * (1.0 if dir_x > 0.0 else -1.0)
			pos = Vector3(tgt.x + x_off, tgt.y + alt, tgt.z + z_bank)
			if not bool(ac["dropped"]) and u >= 0.41:
				ac["dropped"] = true
				_spawn_stuka_bomb(pos + Vector3(0.0, -1.2, 0.0), tgt, ac["item"], int(ac["team"]))
		else:
			# Low fast treetop IL-2 Sturmovik ground-attack corridor pass (13.5m pass, 23mm cannons + 4x RS-82 rockets)!
			var x_off := lerpf(-200.0, 220.0, u) * dir_x
			var alt := 26.0 - sin(clampf(u * 1.4, 0.0, 1.0) * PI) * 12.5 + maxf(0.0, u - 0.62) * 85.0
			pos = Vector3(tgt.x + x_off, tgt.y + alt, tgt.z)
			# 23mm VYa-23 wing cannon strafing corridor during approach (u = 0.24..0.52)
			if u >= 0.22 and u <= 0.54:
				ac["cannon_t"] = float(ac["cannon_t"]) - delta
				if float(ac["cannon_t"]) <= 0.0:
					ac["cannon_t"] = 0.075
					var aim_pt: Vector3 = battle.terrain.on_ground(tgt + Vector3(lerpf(-28.0, 24.0, (u - 0.22) / 0.32) * dir_x, 0.0, randf_range(-5.5, 5.5)))
					for wing_s in [-1.0, 1.0]:
						var w_orig := pos + Vector3(0.0, -0.3, wing_s * 2.8)
						if battle.fx != null:
							battle.fx.tracer(w_orig, aim_pt)
							battle.fx.impact(aim_pt, Vector3.UP, "earth")
					if battle.sound != null:
						battle.sound.cannon(20.0, pos)
					battle.blast(aim_pt, {"damage": 95.0, "radius": 4.2, "suppress_radius": 14.0, "struct_power": 110.0, "own_audio": true}, int(ac["team"]), null)
			# Ripple-fire 4 glowing underwing RS-82 rockets during dive approach (u = 0.28..0.44)!
			var want_rk := clampi(int((u - 0.26) / 0.045), 0, int(ac["adef"].get("rockets", 4)))
			while int(ac["rockets_fired"]) < want_rk:
				var idx := int(ac["rockets_fired"])
				ac["rockets_fired"] = idx + 1
				var wing_s := -1.0 if idx % 2 == 0 else 1.0
				var rk_start := pos + Vector3(0.0, -0.4, wing_s * (3.2 + float(idx / 2) * 0.8))
				var rk_tgt: Vector3 = battle.terrain.on_ground(tgt + Vector3(lerpf(-14.0, 16.0, float(idx) / 3.0) * dir_x, 0.0, randf_range(-6.0, 6.0)))
				var rk_item := {
					"caliber": 82, "struct": 680,
					"rocket": {"trail_col": [0.96, 0.72, 0.36], "flame": [1.0, 0.55, 0.12]},
					"he": {"damage": float(ac["adef"].get("rocket_dmg", 340.0)), "radius": float(ac["adef"].get("rocket_radius", 12.0)), "suppress_radius": float(ac["adef"].get("suppress_radius", 44.0))},
				}
				spawn_rocket(rk_start, rk_tgt, rk_item, int(ac["team"]), 145.0)

		var move_v := pos - prev_pos
		ac["pos"] = pos
		node.global_position = pos
		if move_v.length_squared() > 0.01:
			node.look_at(pos + move_v.normalized() * 10.0, Vector3.UP)
			if kind == "stuka" and u > 0.55:
				node.rotate_object_local(Vector3.FORWARD, sin((u - 0.55) * PI) * 0.45)
		var prop: Node3D = ac["prop"]
		if prop != null and is_instance_valid(prop):
			prop.rotate_z(delta * 48.0)

		# Enemy AA Field Guns (FlaK 38 / 37mm 61-K) & Wave 4 SPAA Vehicles (Wirbelwind / SdKfz 7/1 / GAZ-AAA 4M / ZSU-37)!
		ac["aa_t"] = float(ac["aa_t"]) - delta
		if float(ac["aa_t"]) <= 0.0:
			ac["aa_t"] = 0.08
			var aa_hit_dmg := 0.0
			var killer_name := ""
			if battle.get("field_guns") != null:
				for fg in battle.field_guns:
					if is_instance_valid(fg) and fg.is_active() and fg.team != int(ac["team"]) and fg.kind in ["flak38", "aa37"]:
						if fg.global_position.distance_to(pos) < 360.0 and battle.fx != null:
							battle.fx.tracer(fg.muzzle_world_position(), pos + Vector3(randf_range(-6, 6), randf_range(-4, 4), randf_range(-6, 6)))
							if battle.sound != null and randf() < 0.5:
								battle.sound.cannon(float(fg.def.get("gun", {}).get("caliber", 20.0)), fg.global_position)
							aa_hit_dmg += 1.6
							killer_name = fg.short_name
			for tk in battle.active_tanks(1 - int(ac["team"])):
				if not is_instance_valid(tk) or not tk.has_method("is_spaa") or not tk.is_spaa():
					continue
				if not tk.gun_manned() or tk.gun_state >= 2 or tk.ammo_total() <= 0 or tk.roe == 2:
					continue
				var aa_rng: float = float(tk.def.get("aa_range", 380.0))
				if tk.global_position.distance_to(pos) <= aa_rng:
					tk.aim_at_air_target(pos)
					var barrels: int = maxi(1, int(tk.def.get("multi_barrel", 1)))
					var mz: Vector3 = tk.muzzle_position()
					var spread := 4.2 if barrels > 1 else 3.2
					for _bi in range(mini(barrels, 4)):
						var off := Vector3(randf_range(-0.35, 0.35), randf_range(-0.22, 0.22), 0.0)
						var aim_p := pos + Vector3(randf_range(-spread, spread), randf_range(-spread * 0.7, spread * 0.7), randf_range(-spread, spread))
						if battle.fx != null:
							if battle.fx.has_method("aa_tracer"):
								battle.fx.aa_tracer(mz + off, aim_p, barrels == 1)
							else:
								battle.fx.tracer(mz + off, aim_p)
					if battle.vfx != null:
						battle.vfx.flash(mz, Color(1.0, 0.78, 0.32), 3.4, 12.0, 0.09)
						battle.vfx.cloud(VfxManager.PUFF, mz, Vector3.ONE * 1.15, {"col": Color(1.0, 0.76, 0.28), "life": 0.14, "vel": Vector3(0.0, 1.5, 0.0), "dense": 4.2, "fire": 0.95, "grow": 1.25})
					if battle.sound != null and randf() < 0.45:
						battle.sound.cannon(float(tk.def.get("gun", {}).get("caliber", 20.0)), tk.global_position)
					aa_hit_dmg += float(tk.def.get("aa_dps", 30.0)) * 0.08
					killer_name = tk.short_name
			if aa_hit_dmg > 0.0:
				ac["hp"] = float(ac.get("hp", 100.0)) - aa_hit_dmg
				if battle.vfx != null and randf() < 0.55:
					battle.vfx.cloud(VfxManager.PUFF, pos + Vector3(randf_range(-2.5, 2.5), randf_range(-1.5, 1.5), randf_range(-2.5, 2.5)), Vector3.ONE * 1.9, {"col": Color(0.28, 0.26, 0.24), "life": 0.65, "vel": Vector3.ZERO, "dense": 2.2, "fire": 0.32, "grow": 1.7})
				if float(ac["hp"]) <= 0.0 and not bool(ac.get("shot_down", false)):
					ac["shot_down"] = true
					ac["crash_vel"] = (move_v / maxf(delta, 0.001)) * 0.72 + Vector3(0.0, -8.0, 0.0)
					if battle.vfx != null:
						battle.vfx.flash(pos, Color(1.0, 0.55, 0.12), 8.0, 32.0, 0.26)
						battle.vfx.cloud(VfxManager.PUFF, pos, Vector3.ONE * 4.2, {"col": Color(0.26, 0.22, 0.18), "life": 2.4, "vel": Vector3(0.0, 2.0, 0.0), "dense": 2.8, "fire": 0.88, "grow": 2.2})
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

## The AI calls fire on bunched enemy infantry or a machine gun its officers can see,
## never close to its own men, and keeps some points for reinforcements.
func _ai_think(team: int) -> void:
	if busy(team):
		return
	var cat := catalog(team)
	if cat.is_empty():
		return
	var foes: Array = battle.visible_enemies(team)
	var best_p = null
	var best_score := 0.0
	for e in foes:
		if e.has_method("is_tank"):
			continue
		var n := 0
		var c: Vector3 = Vector3.ZERO
		for o in foes:
			if not o.has_method("is_tank") and o.global_position.distance_to(e.global_position) < 15.0:
				n += 1
				c += o.global_position
		c /= float(maxi(n, 1))
		var score := float(n) + (1.5 if e.role == "mg" else 0.0)
		if score > best_score:
			var own_near := false
			for f in battle.active_soldiers(team):
				if f.global_position.distance_to(c) < 45.0:
					own_near = true
					break
			if not own_near:
				best_score = score
				best_p = c
	if best_p == null or best_score < 2.5:
		return
	# Big guns for a big target; the mortars otherwise.
	var pick = null
	for item in cat:
		if item.has("smoke") or item.has("flare"):
			continue
		var big := float(item.get("caliber", 80.0)) >= 100.0
		if big and best_score < 4.0:
			continue
		# In the capture mode the points also buy the reinforcements: keep enough for a squad.
		var reserve := 170.0 if battle.capture != null else 0.0
		if points(team) - float(item["cost"]) < reserve:
			continue
		if pick == null or float(item["cost"]) > float(pick["cost"]):
			pick = item
	if pick != null and randf() < 0.6:
		if call_fire(team, pick, best_p) == "":
			_ai_timer[team] = randf_range(80.0, 120.0)
