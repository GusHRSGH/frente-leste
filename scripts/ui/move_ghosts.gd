class_name MoveGhosts
extends Node3D
## See-through men that show how an order will end: before the click where each of the selected would
## stand, crouch or lie, facing which way; after it, the same until he gets there.
## The places come from battle.plan_move(), which the order itself uses, so the ghost keeps its word.

const MOVE := Color(1.0, 0.66, 0.24)
const COVER := Color(0.3, 0.92, 0.48)
const MOST := 24  # ghosts at once; more men than that only get their rings
const GLASS := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_always, cull_back, shadows_disabled;
instance uniform vec4 ghost = vec4(1.0, 0.7, 0.35, 0.5);
void fragment() {
	float rim = 1.0 - abs(dot(normalize(NORMAL), VIEW));
	ALBEDO = ghost.rgb * (0.5 + 0.7 * rim * rim);
	ALPHA = ghost.a * (0.72 + 0.28 * rim);
}
"""
## The part hidden by wheat or a low wall just in front of him.
const BEHIND := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_back, shadows_disabled;
instance uniform vec4 ghost = vec4(1.0, 0.7, 0.35, 0.5);
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
void fragment() {
	vec4 p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	float gap = -VERTEX.z + p.z / p.w;
	float rim = 1.0 - abs(dot(normalize(NORMAL), VIEW));
	ALBEDO = ghost.rgb;
	ALPHA = ghost.a * smoothstep(0.03, 0.12, gap) * (1.0 - step(4.0, gap)) * (0.1 + 0.6 * rim * rim);
}
"""

var battle
var _free := {}  # kind of man -> ghosts not in use
var _used := {}  # man -> ghost {holder, model, key, pose, parts}
var _plan := {}  # man -> {pos, face, pose, cover}: under the mouse
var _asked: Array = []  # what _plan answers
var _still := 0.0
var _mouse := Vector2.INF
static var _glass: ShaderMaterial


func _init(b) -> void:
	battle = b
	name = "MoveGhosts"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	if battle == null or not battle.ready_done:
		return
	var real := delta / maxf(Engine.time_scale, 0.01)
	var want := {}
	var direct: bool = (battle.driver != null and battle.driver.active()) or (battle.soldier_driver != null and battle.soldier_driver.active())
	if Settings.game.get("move_ghosts", true) and not direct and not battle.selected.is_empty() and not battle.game_over:
		_look_ahead(real)
		for u in battle.selected:
			if want.size() >= MOST or not is_instance_valid(u) or not u.is_active() or u.has_method("is_tank") or u.has_method("is_field_gun"):
				continue
			var going = battle.order_plan.get(u)
			if going != null and _there(u, going):
				battle.order_plan.erase(u)
				going = null
			if _plan.has(u):
				want[u] = [_plan[u], 0.8]
			elif going != null:
				want[u] = [going, 0.55]
	else:
		_plan = {}
	for u in _used.keys():
		if not want.has(u):
			_give_back(u)
	var built := 0
	for u in want.keys():
		if not _used.has(u):
			if built >= 2 and _free.get(_kind_of(u), []).is_empty():
				continue  # the first time they are made, two a frame
			built += 1
			_take(u)
		_place(_used[u], want[u][0], want[u][1], real)


## He has arrived, or thinks of something else by now.
func _there(u, plan: Dictionary) -> bool:
	var d := Vector2(u.global_position.x - plan["pos"].x, u.global_position.z - plan["pos"].z).length()
	if d < 0.7:
		return true
	if not u.is_moving() and battle.sim_time > plan["at"] + 2.5:
		return true
	if u.is_moving() and u.waypoints.is_empty() and battle.sim_time > plan["at"] + 1.5:
		var end: Vector3 = u.path[u.path.size() - 1]
		return Vector2(end.x - plan["pos"].x, end.z - plan["pos"].z).length() > 2.0
	return false


## What a click here would do, asked again only when the mouse has moved over the ground.
func _look_ahead(real: float) -> void:
	var cur = battle.order_cursor
	var line: Array = battle.rdrag_line
	if cur == null or (line.is_empty() and not (cur.now_kind() in ["move", "cover", "auto_cover", "attack", "sprint", "tactical", "defend", "retreat", "occupy", "dig"])):
		_plan = {}
		_asked = []
		return
	var m := get_viewport().get_mouse_position()
	_still = _still + real if m.distance_to(_mouse) < 1.5 else 0.0
	_mouse = m
	var g = (line[0] + line[1]) * 0.5 if line.size() == 2 else battle.mouse_ground(m)
	if g == null:
		_plan = {}
		return
	g = battle.clamp_to_map(g)
	var ask := [g.snapped(Vector3.ONE * 0.25), line.duplicate(), battle.selected.duplicate(), cur.now_kind()]
	if ask == _asked:
		return
	# While the mouse runs only the last picture stays; it is worked out when the hand slows down.
	if _still < 0.07 and line.is_empty():
		if not _asked.is_empty() and (_asked[0] as Vector3).distance_to(g) > 3.0:
			_plan = {}
			_asked = []
		return
	_asked = ask
	var a = line[0] if line.size() == 2 else null
	var b = line[1] if line.size() == 2 else null
	_plan = battle.plan_move(g, battle.armed_order, Input.is_key_pressed(KEY_SHIFT), a, b)


func _kind_of(u) -> String:
	return "%s|%s|%s|%s" % [u.team, u.role, u.weapon.get("name", ""), u.look_rank()]


func _take(u) -> void:
	var key := _kind_of(u)
	var pool: Array = _free.get(key, [])
	var g: Dictionary
	if pool.is_empty():
		var holder := Node3D.new()
		add_child(holder)
		var model = u.SoldierModel.new()
		holder.add_child(model)
		model.build(u.faction, String(u.weapon.get("type", "rifle")), u.role, {"weapon_name": String(u.weapon.get("name", "")), "rank": u.look_rank(), "seed": 11 + u.role.length()})
		# Tactical cover shield badge floating above ghost when taking cover
		var shield := Label3D.new()
		shield.font = UiKit.mono()
		shield.font_size = 24
		shield.outline_size = 7
		shield.outline_modulate = Color(0.03, 0.035, 0.04, 0.92)
		shield.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		shield.no_depth_test = true
		shield.fixed_size = true
		shield.pixel_size = 0.00038
		shield.position = Vector3(0.0, 2.05, 0.0)
		shield.visible = false
		holder.add_child(shield)
		# Crisp ground foot ring under each ghost for instant formation spacing readability
		var ring := MeshInstance3D.new()
		var rm := TorusMesh.new()
		rm.inner_radius = 0.34
		rm.outer_radius = 0.44
		rm.rings = 16
		rm.ring_segments = 6
		ring.mesh = rm
		ring.position = Vector3(0.0, 0.06, 0.0)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var rmat := StandardMaterial3D.new()
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.no_depth_test = true
		rmat.albedo_color = Color(1.0, 0.66, 0.24, 0.72)
		ring.material_override = rmat
		holder.add_child(ring)
		g = {"holder": holder, "model": model, "key": key, "pose": {}, "parts": [], "settle": 0, "shield": shield, "ring_mat": rmat}
		_coat(model, g["parts"])
	else:
		g = pool.pop_back()
	g["holder"].visible = true
	g["pose"] = {}
	_used[u] = g


func _give_back(u) -> void:
	var g: Dictionary = _used[u]
	g["holder"].visible = false
	_used.erase(u)
	if not _free.has(g["key"]):
		_free[g["key"]] = []
	_free[g["key"]].append(g)


## All of him, weapon included, in the same glass.
func _coat(n: Node, parts: Array) -> void:
	if _glass == null:
		_glass = ShaderMaterial.new()
		_glass.shader = Shader.new()
		_glass.shader.code = GLASS
		var b := ShaderMaterial.new()
		b.shader = Shader.new()
		b.shader.code = BEHIND
		_glass.next_pass = b
	if n is GeometryInstance3D:
		n.material_override = _glass
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parts.append(n)
	for c in n.get_children():
		_coat(c, parts)


func _place(g: Dictionary, plan: Dictionary, strength: float, _real: float) -> void:
	var h: Node3D = g["holder"]
	h.global_position = plan["pos"]
	var f: Vector3 = plan["face"]
	h.rotation = Vector3(0.0, atan2(-f.x, -f.z), 0.0)
	if g["pose"] != plan["pose"]:
		g["pose"] = plan["pose"]
		g["settle"] = 14
	if g["settle"] > 0 or Engine.get_process_frames() % 40 == 0:
		g["settle"] -= 1
		g["model"].animate(0.09, plan["pose"].duplicate())
	var has_cov := bool(plan.get("cover", false))
	var high_cov := false
	if has_cov and battle != null and battle.cover != null:
		var cp = plan.get("point")
		if cp == null and battle.grid != null:
			var cell: Vector2i = battle.grid.world_to_cell(plan["pos"])
			if battle.cover.by_cell.has(cell):
				cp = battle.cover.by_cell[cell]
		if cp != null:
			var threats: Array = battle.threat_positions(battle.player_team)
			var ref_t: Vector3 = plan["pos"] + f * 30.0
			if not threats.is_empty():
				var near_t: Vector3 = threats[0]
				for t in threats:
					if (t as Vector3).distance_to(plan["pos"]) < near_t.distance_to(plan["pos"]):
						near_t = t
				if near_t.distance_to(plan["pos"]) < 150.0:
					ref_t = near_t
			high_cov = battle.cover.is_high_against(cp, ref_t)
	var col: Color = (COVER if high_cov else Color(0.95, 0.80, 0.24)) if has_cov else MOVE
	var v := Vector4(col.r, col.g, col.b, strength)
	if g.get("tint") != v:
		g["tint"] = v
		for p in g["parts"]:
			if is_instance_valid(p):
				p.set_instance_shader_parameter("ghost", v)
	var rmat: StandardMaterial3D = g.get("ring_mat")
	if rmat != null:
		rmat.albedo_color = Color(col.r, col.g, col.b, strength * 0.85)
	var shield: Label3D = g.get("shield")
	if shield != null:
		shield.visible = has_cov
		if has_cov:
			shield.text = "FULL COVER" if high_cov else "HALF COVER"
			shield.modulate = Color(col.r, col.g, col.b, clampf(strength + 0.15, 0.0, 1.0))
