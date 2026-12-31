class_name MoveGhosts
extends Node3D
## See-through men, tanks and guns that show how an order will end: before the click where each of the selected would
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
	float rim = 1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);  // never normalize(): not a number on thin tubes, and they vanish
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
	float rim = 1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);  // never normalize(): not a number on thin tubes, and they vanish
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
static var _plate: Shader  # GLASS with a plain uniform: vehicles have more parts than there is room for per-instance values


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
		var who: Array = battle.selected.duplicate()
		for u in _plan.keys():
			if not who.has(u):
				who.append(u)  # the gun of a crew that is selected
		for u in battle.selected:
			if is_instance_valid(u) and not _rides(u) and u.manned_gun != null and is_instance_valid(u.manned_gun) and not who.has(u.manned_gun):
				who.append(u.manned_gun)
		for u in who:
			if want.size() >= MOST or not is_instance_valid(u) or not u.is_active():
				continue
			var going = battle.order_plan.get(u)
			if going != null and _there(u, going):
				battle.order_plan.erase(u)
				going = null
			if _plan.has(u):
				want[u] = [_plan[u], 0.8]
			elif going != null and not (not _rides(u) and u.manned_gun != null):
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


static func _rides(u) -> bool:
	return u.has_method("is_tank") or u.has_method("is_field_gun")


## He has arrived, or thinks of something else by now.
func _there(u, plan: Dictionary) -> bool:
	var d := Vector2(u.global_position.x - plan["pos"].x, u.global_position.z - plan["pos"].z).length()
	if d < 0.7:
		return true
	if u.has_method("is_field_gun"):
		return u.push_goal == null and battle.sim_time > plan["at"] + 2.5
	if not u.is_moving() and battle.sim_time > plan["at"] + 2.5:
		return true
	if u.is_moving() and u.waypoints.is_empty() and not u.path.is_empty() and battle.sim_time > plan["at"] + 1.5:
		var end: Vector3 = u.path[u.path.size() - 1]
		return Vector2(end.x - plan["pos"].x, end.z - plan["pos"].z).length() > 2.0
	return false


## What a click here would do, asked again only when the mouse has moved over the ground.
func _look_ahead(real: float) -> void:
	var cur = battle.order_cursor
	var line: Array = battle.rdrag_line
	var wheel = battle.radial_menu
	if wheel != null and wheel.is_open:
		# The hand is on the wheel, the order goes to where it was opened.
		var at: Vector3 = battle.clamp_to_map(wheel.target_world)
		var slot: String = wheel.ghost_order()
		var now := [at, slot, battle.selected.duplicate()]
		if now != _asked:
			_asked = now
			_plan = battle.plan_move(at, slot, Input.is_key_pressed(KEY_SHIFT), null, null)
		return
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
	if u.has_method("is_tank"):
		return "T|%s|%d" % [u.def.get("id", u.def.get("name", "")), u.team]
	if u.has_method("is_field_gun"):
		return "G|" + u.kind
	return "%s|%s|%s|%s" % [u.team, u.role, u.weapon.get("name", ""), u.look_rank()]


## A small shield over the man: filled for full cover, the lower half for half cover. No words, they ran into each other.
static var _badges := {}


static func _badge(full: bool) -> Texture2D:
	if not _badges.has(full):
		var n := 40
		var img := Image.create(n, n, true, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var u := (x + 0.5) / n * 2.0 - 1.0
				var v := (y + 0.5) / n
				var half := 0.72 if v < 0.45 else 0.72 * sqrt(maxf(0.0, 1.0 - pow((v - 0.45) / 0.5, 2.0)))
				var d := minf(half - absf(u), (v - 0.06) * 2.0)  # how far inside the edge
				var c := Color(0.03, 0.035, 0.04, 0.0)
				if d > 0.0:
					var ink := d > 0.14 and (d < 0.30 or full or v > 0.48)
					c = Color(1, 1, 1, 1) if ink else Color(0.03, 0.035, 0.04, 0.85 if d <= 0.14 else 0.55)
				img.set_pixel(x, y, c)
		img.generate_mipmaps()
		_badges[full] = ImageTexture.create_from_image(img)
	return _badges[full]


func _take(u) -> void:
	var key := _kind_of(u)
	var pool: Array = _free.get(key, [])
	var g: Dictionary
	if pool.is_empty() and _rides(u):
		g = _make_machine(u, key)
	elif pool.is_empty():
		var holder := Node3D.new()
		add_child(holder)
		var model = u.SoldierModel.new()
		holder.add_child(model)
		model.build(u.faction, String(u.weapon.get("type", "rifle")), u.look_role(), {"weapon_name": String(u.weapon.get("name", "")), "rank": u.look_rank(), "seed": 11 + u.role.length()})
		# Tactical cover shield badge floating above ghost when taking cover
		var shield := Sprite3D.new()
		shield.texture = _badge(false)
		shield.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		shield.no_depth_test = true
		shield.fixed_size = true
		shield.pixel_size = 0.00031
		shield.position = Vector3(0.0, 1.42, 0.0)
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


## The vehicle itself in glass, and on the ground its outline with a point at the bow.
func _make_machine(u, key: String) -> Dictionary:
	var holder := Node3D.new()
	add_child(holder)
	var g := {"holder": holder, "model": null, "key": key, "pose": {}, "parts": [], "settle": 0, "machine": true}
	var half := Vector2(0.9, 1.7)
	if u.has_method("is_tank"):
		var m = u.TankModel.new()
		m.height_fn = func(p: Vector3) -> float: return holder.global_position.y if not is_inside_tree() else battle.terrain.h(p)
		holder.add_child(m)
		m.scale = u.model.scale
		m.build(u.def, u.faction, u.number)
		m.set_process(false)
		m.set_physics_process(false)
		g["model"] = m
		half = Vector2(float(u.def.get("width", 2.9)), float(u.def.get("length", 5.8))) * 0.5 * WorldMetrics.VEHICLE_SCALE
	else:
		var m: Node3D = u.root_node.duplicate(0)
		m.visible = true
		for n in m.find_children("*", "MeshInstance3D", true, false):
			(n as Node3D).visible = true
		holder.add_child(m)
		g["model"] = m
		half = Vector2(0.5, 0.75) if u.is_mg() else Vector2(0.9, 1.3)
		if u.is_mg():
			# The gun alone is all thin tubes: its two men make it readable.
			g["men"] = []
			for i in mini(2, u.crew.size()):
				var s = u.crew[i]
				var man = s.SoldierModel.new()
				holder.add_child(man)
				man.build(s.faction, String(s.weapon.get("type", "rifle")), s.look_role(), {"weapon_name": String(s.weapon.get("name", "")), "rank": s.look_rank(), "seed": 11 + i})
				man.position = u._spots()[i] * u.size
				man.rotation.y = -0.75 if i == 1 else 0.0
				g["men"].append(man)
	if _plate == null:
		_plate = Shader.new()
		_plate.code = GLASS.replace("instance uniform", "uniform").replace("(0.5 + 0.7 * rim * rim)", "(0.16 + 0.62 * pow(max(dot(NORMAL, normalize((VIEW_MATRIX * vec4(0.35, 0.85, 0.4, 0.0)).xyz)), 0.0), 1.5) + 0.8 * rim * rim)")
	var coat := ShaderMaterial.new()
	coat.shader = _plate
	g["coat"] = coat
	_coat(g["model"], g["parts"], coat)
	for man in g.get("men", []):
		_coat(man, g["parts"], coat)
	var mark := MeshInstance3D.new()
	mark.mesh = _outline(half + Vector2(0.12, 0.12))
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = true
	mark.material_override = mat
	mark.position.y = 0.07
	holder.add_child(mark)
	g["ring_mat"] = mat
	return g


## A thin frame as big as the vehicle and an arrowhead before it: where it stands and which way it looks.
static func _outline(half: Vector2) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bar := func(a: Vector2, b: Vector2, w: float) -> void:
		var side := (b - a).normalized().orthogonal() * w * 0.5
		var q := [a - side, b - side, b + side, a + side]
		for i in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(Vector3(q[i].x, 0.0, q[i].y))
	var c := minf(half.x * 0.7, 0.7)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var k := Vector2(half.x * sx, half.y * sz)
			bar.call(k, k - Vector2(c * sx, 0.0), 0.07)
			bar.call(k, k - Vector2(0.0, c * sz), 0.07)
	var tip := Vector2(0.0, -half.y - 0.75)
	bar.call(tip, tip + Vector2(-0.45, 0.42), 0.10)
	bar.call(tip, tip + Vector2(0.45, 0.42), 0.10)
	return st.commit()


func _place_machine(g: Dictionary, plan: Dictionary, strength: float) -> void:
	var h: Node3D = g["holder"]
	var at: Vector3 = battle.terrain.on_ground(plan["pos"])
	var up: Vector3 = battle.terrain.normal_at(at.x, at.z)
	var f: Vector3 = plan["face"]
	var fwd := (f - up * f.dot(up)).normalized()
	h.global_transform = Transform3D(Basis(fwd.cross(up).normalized(), up, -fwd), at)
	if g["pose"] != {"at": at, "f": f}:
		g["pose"] = {"at": at, "f": f}
		g["settle"] = 14 if g.has("men") else 4
	if g["settle"] > 0:
		g["settle"] -= 1
		if g["model"].has_method("tick"):
			g["model"].tick(0.1, 0.0)
		for man in g.get("men", []):
			man.animate(0.09, {"pose": "kneel", "gun": "slung", "moving": false, "speed": 0.0, "reload_t": -1.0})
	g["coat"].set_shader_parameter("ghost", Vector4(0.80, 0.40, 0.10, strength * 0.85))  # so much of one colour has to be deeper
	g["ring_mat"].albedo_color = Color(MOVE.r, MOVE.g, MOVE.b, strength)


func _give_back(u) -> void:
	var g: Dictionary = _used[u]
	g["holder"].visible = false
	_used.erase(u)
	if not _free.has(g["key"]):
		_free[g["key"]] = []
	_free[g["key"]].append(g)


## All of him, weapon included, in the same glass.
func _coat(n: Node, parts: Array, own: ShaderMaterial = null) -> void:
	if _glass == null:
		_glass = ShaderMaterial.new()
		_glass.shader = Shader.new()
		_glass.shader.code = GLASS
		var b := ShaderMaterial.new()
		b.shader = Shader.new()
		b.shader.code = BEHIND
		_glass.next_pass = b
	if n is GeometryInstance3D:
		n.material_override = own if own != null else _glass
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parts.append(n)
	for c in n.get_children():
		_coat(c, parts, own)


func _place(g: Dictionary, plan: Dictionary, strength: float, _real: float) -> void:
	if g.has("machine"):
		_place_machine(g, plan, strength)
		return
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
	var shield: Sprite3D = g.get("shield")
	if shield != null:
		shield.visible = has_cov
		if has_cov:
			shield.texture = _badge(high_cov)
			shield.modulate = Color(col.r, col.g, col.b, clampf(strength + 0.15, 0.0, 1.0))
