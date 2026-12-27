class_name CampaignBoard
extends Node3D
## The grand campaign as it lies on the command post's table: the printed staff map
## (tools/campaign_map.py), the staff's crayon on it (Ink) and one painted wooden block for every
## formation, moving as the clock runs, and the trains that feed them. Operation owns the rules and the
## paperwork; this only shows them and says what the mouse is over.

const SPAN := 1.18  # metres of table the square sheet takes
const UNITS := 1210.0  # the same in the campaign's coordinates (-20 to 1190)
const S := SPAN / UNITS
const MID := Vector2(585.0, 585.0)
const AT := Vector3(0.10, 0.0, 0.0)  # its middle on the table
const PITCH := 1.03  # how steeply the camera looks down
const FOV := 34.0
const NEAR := 0.62
const FAR := 2.05
const SCALE := 0.70  # of the blocks, so that they can stand side by side
const BLUE := Color(0.13, 0.25, 0.40)
const RED := Color(0.46, 0.055, 0.045)
const CREAM := Color(0.93, 0.87, 0.72)
const PENCIL_BLUE := Color(0.10, 0.22, 0.52)
const PENCIL_RED := Color(0.62, 0.045, 0.04)

const CRAYON := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled;
uniform sampler2D ink : source_color, filter_linear_mipmap_anisotropic;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	vec4 c = texture(ink, UV);
	float grain = n(UV * 1500.0) * 0.6 + n(UV * 640.0) * 0.4;  // wax catches on the paper's tooth
	ALBEDO = c.rgb / max(c.a, 0.002);
	ALPHA = c.a * smoothstep(0.10, 0.62, grain + c.a * 0.34);
	EMISSION = ALBEDO * 0.05;
	ROUGHNESS = 0.9;
}
"""

var m  # the campaign (front_model.gd)
var table: MenuTable
var ink: Ink
var centre := Vector2(520.0, 520.0)
var dist := 1.12
var roads := {}
var pieces := {}
var ghosts := {}  # where the blocks would stand if the order were given
var engines := {}  # the trains on the map
var _vp: SubViewport  # whose land it is
var _pens: SubViewport  # and what is drawn on top of it
var _inked := 0.0
var _stale := false
var _look := Vector2(520.0, 520.0)
var _dist := 1.5
static var _symbols := {}


func _ready() -> void:
	position = AT
	for r in JSON.parse_string(FileAccess.get_file_as_string("res://data/campaign_roads.json")):
		var line := PackedVector2Array()
		for p in r["p"]:
			line.append(Vector2(p[0], p[1]))
		roads[int(r["a"]) * 64 + int(r["b"])] = line
	var sheet := MeshInstance3D.new()
	sheet.mesh = table._paper_mesh(Vector2(SPAN, SPAN), 0.0015)
	sheet.material_override = table._paper_material(load("res://assets/ui/menu/map_campaign.jpg"))
	sheet.position.y = 0.0035
	add_child(sheet)
	_vp = _layer(0.0043, 2048)
	_pens = _layer(0.0047, 2420)
	ink = Ink.new()
	ink.board = self
	ink.size = _pens.size
	_pens.add_child(ink)
	_vp.add_child(ink.country(_vp.size))


## A clear sheet over the map that takes whatever is drawn in its viewport.
func _layer(y: float, px: int) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = Vector2i(px, px)
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	var drawn := MeshInstance3D.new()
	drawn.mesh = table._paper_mesh(Vector2(SPAN, SPAN), 0.0015)
	var sh := Shader.new()
	sh.code = CRAYON
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("ink", vp.get_texture())
	sm.render_priority = 1 if y > 0.0045 else 0
	drawn.material_override = sm
	drawn.position.y = y
	drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(drawn)
	return vp


## A place of the campaign, on the table.
func spot(p: Vector2, y := 0.0045) -> Vector3:
	return Vector3((p.x - MID.x) * S, y, (p.y - MID.y) * S)


## The roads that leave city n.
func rails(n: int) -> Array:
	var out: Array = []
	for key in roads:
		if key / 64 == n:
			out.append(roads[key])
		elif key % 64 == n:
			var line: PackedVector2Array = roads[key].duplicate()
			line.reverse()
			out.append(line)
	return out


## Draws the routes and signs again.
func redraw() -> void:
	ink.queue_redraw()
	_pens.render_target_update_mode = SubViewport.UPDATE_ONCE


## Colours the land again, a few times a second at most.
func recolour(now := false) -> void:
	_stale = true
	if now:
		_inked = 0.0


static func along(line: PackedVector2Array, t: float) -> Vector2:
	var k := clampf(t, 0.0, 1.0) * (line.size() - 1)
	var i := mini(int(k), line.size() - 2)
	return line[i].lerp(line[i + 1], k - i)


# ---------------------------------------------------------------- the camera

func _process(delta: float) -> void:
	_look = _look.lerp(centre, 1.0 - exp(-delta * 9.0))
	_dist = lerpf(_dist, dist, 1.0 - exp(-delta * 9.0))
	_inked -= delta
	if _stale and _inked <= 0.0:
		_stale = false
		_inked = 0.22
		ink.colour()
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


## Where the camera stands and what it looks at, in the menu's world. The paperwork covers the right
## of the screen, so the place looked at lies left of its middle.
func eye() -> Array:
	var at := global_transform * spot(_look, 0.0)
	at.x += _dist * 0.115
	return [at + Vector3(0.0, sin(PITCH), cos(PITCH)) * _dist, at]


## The place on the map under a point of the screen.
func under(screen: Vector2) -> Vector2:
	var cam := get_viewport().get_camera_3d()
	var hit = Plane(Vector3.UP, global_position.y + 0.008).intersects_ray(cam.project_ray_origin(screen), cam.project_ray_normal(screen))
	if hit == null:
		return Vector2(-9999.0, 0.0)
	var q: Vector3 = hit - global_position
	return Vector2(q.x, q.z) / S + MID


## The block under a point of the screen, or -1.
func unit_at(screen: Vector2) -> int:
	var p := under(screen)
	var best := -1
	var near := INF
	for i in m.units.size():
		if m.units[i].men <= 0 or not pieces.has(i) or not pieces[i]["node"].visible:
			continue
		var at: Vector2 = m.units[i].p if shown(i) else m.units[i].mem[0]
		var d: Vector2 = (p - at - pieces[i].get("aside", Vector2.ZERO) - Vector2(0.0, -9.0)).abs()
		if d.x < 30.0 and d.y < 20.0 and d.length() < near:
			near = d.length()
			best = i
	return best


func city_at(screen: Vector2) -> int:
	var p := under(screen)
	var best := -1
	var near := 26.0
	for n in m.points.size():
		var d := minf(m.points[n].distance_to(p), (m.points[n] + Vector2(0.0, -18.0)).distance_to(p))
		if d < near:
			near = d
			best = n
	return best


func on_screen(p: Vector2) -> Vector2:
	return get_viewport().get_camera_3d().unproject_position(global_transform * spot(p, 0.01))


func drag(from: Vector2, to: Vector2) -> void:
	centre += under(from) - under(to)
	_hold()
	_look = centre


func zoom_by(k: float, screen: Vector2) -> void:
	var p := under(screen)
	var before := dist
	dist = clampf(dist * k, NEAR, FAR)
	centre = p + (centre - p) * dist / before
	_hold()


func _hold() -> void:
	var slack := 200.0 + 230.0 * (1.0 - smoothstep(NEAR, 1.7, dist))
	centre = centre.clamp(MID - Vector2.ONE * slack, MID + Vector2.ONE * slack)


func show_all() -> void:
	centre = Vector2(585.0, 575.0)
	dist = FAR


func go_to(p: Vector2, close := false) -> void:
	centre = p
	if close:
		dist = minf(dist, 1.0)
	_hold()


# ---------------------------------------------------------------- the pieces

static func _mat(c: Color, rough := 0.55) -> StandardMaterial3D:
	var k := StandardMaterial3D.new()
	k.albedo_color = c
	k.roughness = rough
	return k


func _part(into: Node3D, mesh: Mesh, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.material_override = mat
	into.add_child(mi)
	return mi


static func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


## Infantry is a plain block, armour one with a point towards the enemy: the outline tells them apart.
static func _block(pointed: bool, way: float) -> ArrayMesh:
	var w := 0.0375
	var d := 0.0215
	var h := 0.013
	var out := PackedVector2Array([Vector2(-w, -d), Vector2(w, -d), Vector2(w, d), Vector2(-w, d)])
	if pointed:
		out = PackedVector2Array([Vector2(-w, -d), Vector2(w - 0.004, -d), Vector2(w + 0.013, 0.0), Vector2(w - 0.004, d), Vector2(-w, d)])
		if way < 0.0:
			for i in out.size():
				out[i].x = -out[i].x
			out.reverse()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := out.size()
	var top := PackedVector2Array()
	for p in out:  # a worn, bevelled edge
		top.append(p * Vector2(1.0 - 0.0016 / w, 1.0 - 0.0016 / d))
	var ring := [[out, 0.0], [out, h - 0.0016], [top, h]]
	for r in 2:
		for i in n:
			var j := (i + 1) % n
			var a: PackedVector2Array = ring[r][0]
			var b: PackedVector2Array = ring[r + 1][0]
			var q := [Vector3(a[i].x, ring[r][1], a[i].y), Vector3(a[j].x, ring[r][1], a[j].y), Vector3(b[j].x, ring[r + 1][1], b[j].y), Vector3(b[i].x, ring[r + 1][1], b[i].y)]
			for k in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(q[k])
	for i in range(1, n - 1):
		for k in [0, i, i + 1]:
			st.add_vertex(Vector3(top[k].x, h, top[k].y))
	st.generate_normals()
	return st.commit()


## The staff's sign for a formation: a crossed box for riflemen, the track's oval for armour.
static func symbol(arm: bool) -> ImageTexture:
	if not _symbols.has(arm):
		var im := Image.create(192, 128, false, Image.FORMAT_RGBA8)
		for y in 128:
			for x in 192:
				var p := Vector2(x - 95.5, y - 63.5)
				var box := maxf(absf(p.x) - 84.0, absf(p.y) - 54.0)
				var a := clampf(9.0 - absf(box), 0.0, 1.0)
				if arm:
					var q := Vector2(maxf(absf(p.x) - 28.0, 0.0), p.y)
					a = maxf(a, clampf(8.0 - absf(q.length() - 29.0), 0.0, 1.0))
				elif box < 0.0:
					a = maxf(a, clampf(8.0 - absf(absf(p.y) - absf(p.x) * 54.0 / 84.0) * 0.84, 0.0, 1.0))
				im.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
		im.generate_mipmaps()
		_symbols[arm] = ImageTexture.create_from_image(im)
	return _symbols[arm]


func _text(into: Node3D, at: Vector3, size: float, col: Color, font: Font) -> Label3D:
	var l := Label3D.new()
	l.font = font
	l.font_size = 96
	l.pixel_size = size / 96.0
	l.modulate = col
	l.outline_size = 0
	l.rotation.x = -PI * 0.5
	l.position = at
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	into.add_child(l)
	return l


func _make(i: int) -> Dictionary:
	var u = m.units[i]
	var col: Color = BLUE if u.team == 0 else RED
	var way := 1.0 if u.team == 0 else -1.0
	var node := Node3D.new()
	node.scale = Vector3.ONE * SCALE
	add_child(node)
	_part(node, _block(u.arm, way), Vector3.ZERO, _mat(col))
	var card := _mat(CREAM, 0.95)
	_part(node, _box(Vector3(0.066, 0.0008, 0.036)), Vector3(0.0, 0.0133, 0.0), card)
	var dark: Color = col.darkened(0.25)
	var sg := Sprite3D.new()
	sg.texture = symbol(u.arm)
	sg.modulate = dark
	sg.pixel_size = 0.0245 / 192.0
	sg.rotation.x = -PI * 0.5
	sg.position = Vector3(-0.0185, 0.0140, -0.0065)
	sg.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	node.add_child(sg)
	var number := _text(node, Vector3(0.0145, 0.0140, -0.0070), 0.0165, dark, UiKit.stencil())
	var men := _text(node, Vector3(-0.0095, 0.0140, 0.0105), 0.0125, Color(0.12, 0.09, 0.07), UiKit.typed())
	var alarm := _text(node, Vector3(0.0265, 0.0141, 0.0105), 0.0155, Color(0.78, 0.08, 0.05), UiKit.stencil())
	alarm.text = "!"
	var bars: Array = []  # morale and stores, along the lower edge of the card
	for k in 2:
		var bar := _part(node, _box(Vector3(1.0, 0.0006, 0.0016)), Vector3(0.0, 0.0138, 0.0150 + 0.0021 * k), _mat(Color(0.2, 0.35, 0.16) if k == 0 else Color(0.62, 0.42, 0.10), 0.9))
		bars.append(bar)
	var bank := Node3D.new()  # earth thrown up round a formation that has dug in
	node.add_child(bank)
	var soil := _mat(Color(0.30, 0.21, 0.13), 1.0)
	for e in [[Vector3(0.094, 0.005, 0.006), Vector3(0.0, 0.0025, 0.027)], [Vector3(0.094, 0.005, 0.006), Vector3(0.0, 0.0025, -0.027)],
			[Vector3(0.006, 0.005, 0.054), Vector3(0.047, 0.0025, 0.0)], [Vector3(0.006, 0.005, 0.054), Vector3(-0.047, 0.0025, 0.0)]]:
		_part(bank, _box(e[0]), e[1], soil)
	# The flag on its pin
	var pin := CylinderMesh.new()
	pin.top_radius = 0.0007
	pin.bottom_radius = 0.0007
	pin.height = 0.044
	_part(node, pin, Vector3(-0.034 * way, 0.030, -0.0185), _mat(Color(0.62, 0.62, 0.60), 0.3))
	var nation := "GERMAN" if u.team == 0 else "SOVIET"
	var quad := QuadMesh.new()
	quad.size = Vector2(0.024 * FlagTextureProvider.ratio(nation), 0.024)
	var bunting := _mat(Color(1.0, 0.70, 0.66), 0.95)  # the lamp is strong and warm
	bunting.albedo_texture = FlagTextureProvider.get_texture(nation, way < 0.0)
	bunting.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	bunting.cull_mode = BaseMaterial3D.CULL_DISABLED
	bunting.uv1_scale.x = way  # the hoist stays on the pin
	bunting.uv1_offset.x = 0.0 if way > 0.0 else 1.0
	var flag := _part(node, quad, Vector3((-0.034 + quad.size.x * 0.5) * way, 0.0440, -0.0255), bunting)
	flag.rotation.x = -0.75  # leaning back, to be read from above
	return {"node": node, "arm": u.arm, "card": card, "number": number, "men": men, "alarm": alarm, "bars": bars, "bank": bank, "gone": false, "at": Vector3.INF}


## Where a block stands: a little above its place, so that a city's printed name stays free.
func _seat(p: Vector2) -> Vector3:
	return spot(p + Vector2(0.0, -9.0))


## Brings every block up to date with the campaign. chosen: those lifted off the map.
func refresh(chosen: Array) -> void:
	var net: PackedByteArray = m.network(m.side)
	for i in m.units.size():
		var u = m.units[i]
		if pieces.has(i) and pieces[i]["arm"] != u.arm and u.men > 0:
			pieces[i]["node"].queue_free()
			pieces.erase(i)
		if not pieces.has(i):
			if u.men <= 0:
				continue
			pieces[i] = _make(i)
		var pc: Dictionary = pieces[i]
		var mine: bool = u.team == m.side
		var seen: bool = shown(i)
		var recalled: bool = not seen and u.has("mem") and m.hour - u.mem[1] < 72 and u.men > 0
		var bad: bool = mine and (minf(minf(u.fuel, u.ammo), u.food) < 25.0 or not m.supplied(u, net))
		pc["number"].text = "%02d" % u.id if seen else "?"
		pc["men"].text = str(u.men if seen else (u.mem[2] if recalled else 0))
		pc["card"].albedo_color = CREAM if seen else CREAM.darkened(0.45)
		pc["alarm"].visible = bad
		pc["bank"].visible = seen and u.dig > 45.0
		var full := [u.morale, minf(minf(u.fuel, u.ammo), u.food)]
		for k in 2:
			var w: float = 0.060 * clampf(full[k] / 100.0, 0.03, 1.0)
			pc["bars"][k].visible = seen and (mine or k == 0)
			pc["bars"][k].scale.x = w
			pc["bars"][k].position.x = -0.030 + w * 0.5
		pc["lift"] = 0.012 if i in chosen else 0.0
		pc["fights"] = m.engaged(i)
		pc["mem"] = recalled
		if u.men <= 0:
			if pc["node"].visible and not pc["gone"]:
				_topple(pc)
		else:
			pc["node"].visible = seen or recalled
	_spread()
	_trains()


## Formations that stand close together are laid side by side: every card can be read and clicked.
func _spread() -> void:
	var on: Array = pieces.keys().filter(func(i): return pieces[i].has("mem") and not pieces[i]["gone"] and pieces[i]["node"].visible)
	var where := {}
	for i in on:
		where[i] = m.units[i].mem[0] if pieces[i]["mem"] else m.units[i].p
	for _n in 10:
		for a in on.size():
			for c in range(a + 1, on.size()):
				var d: Vector2 = where[on[c]] - where[on[a]]
				var over := Vector2(56.0 - absf(d.x), 42.0 - absf(d.y))
				if over.x <= 0.0 or over.y <= 0.0:
					continue
				var push := Vector2(0.0, over.y * (0.26 if d.y >= 0.0 else -0.26)) if over.y < over.x else Vector2(over.x * (0.26 if d.x >= 0.0 else -0.26), 0.0)
				where[on[a]] -= push
				where[on[c]] += push
	for i in on:
		var home: Vector2 = m.units[i].mem[0] if pieces[i]["mem"] else m.units[i].p
		pieces[i]["aside"] = (where[i] - home).limit_length(46.0)


## Between two hours: t runs from 0 to 1. Blocks and trains are on their way.
func place(t: float) -> void:
	var shake := Time.get_ticks_msec() * 0.001
	for i in pieces:
		var pc: Dictionary = pieces[i]
		if pc["gone"] or not pc["node"].visible or not pc.has("mem"):
			continue
		var u = m.units[i]
		var p: Vector2 = u.mem[0] if pc["mem"] else (u.was as Vector2).lerp(u.p, t)
		var to := _seat(p + pc.get("aside", Vector2.ZERO)) + Vector3(0.0, pc["lift"], 0.0)
		if pc["fights"]:  # it works at the front, back and forth
			to += Vector3(sin(shake * 9.0 + i * 2.1), 0.0, cos(shake * 7.0 + i)) * 0.0007
		var node: Node3D = pc["node"]
		node.position = to if pc["at"] == Vector3.INF else node.position.lerp(to, 0.35)
		pc["at"] = to
	for id in engines:
		var e: Dictionary = engines[id]
		var p: Vector2 = (e["was"] as Vector2).lerp(e["now"], t)
		var d: Vector2 = e["now"] - e["was"]
		e["node"].position = spot(p, 0.004)
		if d.length() > 0.5:
			e["node"].rotation.y = lerp_angle(e["node"].rotation.y, -d.angle(), 0.2)


## Our supply trains: a small engine with two wagons each.
func _trains() -> void:
	var live := {}
	for t in m.trains:
		if t.team != m.side:
			continue
		live[t.id] = true
		var now: Vector2 = m.train_at(t)
		if not engines.has(t.id):
			var node := Node3D.new()
			add_child(node)
			var black := _mat(Color(0.05, 0.05, 0.055), 0.35)
			var paint := _mat((BLUE if t.team == 0 else RED).lightened(0.08), 0.6)
			var boiler := CylinderMesh.new()
			boiler.top_radius = 0.0034
			boiler.bottom_radius = 0.0034
			boiler.height = 0.014
			_part(node, boiler, Vector3(0.010, 0.0062, 0.0), black).rotation.z = PI * 0.5
			_part(node, _box(Vector3(0.019, 0.0026, 0.0068)), Vector3(0.008, 0.0024, 0.0), _mat(Color(0.35, 0.03, 0.02), 0.5))
			_part(node, _box(Vector3(0.006, 0.0085, 0.0078)), Vector3(0.0015, 0.0072, 0.0), black)
			var stack := CylinderMesh.new()
			stack.top_radius = 0.0015
			stack.bottom_radius = 0.0010
			stack.height = 0.005
			_part(node, stack, Vector3(0.0145, 0.0112, 0.0), black)
			for k in 2:
				_part(node, _box(Vector3(0.0125, 0.0062, 0.0074)), Vector3(-0.0105 - 0.0142 * k, 0.0052, 0.0), paint)
			engines[t.id] = {"node": node, "was": now, "now": now}
			node.position = spot(now, 0.004)
		engines[t.id]["was"] = engines[t.id]["now"]
		engines[t.id]["now"] = now
	for id in engines.keys():
		if not live.has(id):
			engines[id]["node"].queue_free()
			engines.erase(id)


## Wiped out: the block is knocked over and taken off the map.
func _topple(pc: Dictionary) -> void:
	pc["gone"] = true
	var node: Node3D = pc["node"]
	var tw := create_tween()
	tw.tween_property(node, "rotation:z", 1.5, 0.25).set_ease(Tween.EASE_IN)
	tw.tween_interval(0.35)
	tw.tween_callback(func(): node.visible = false)


## Sets pale copies of blocks down: [[formation, place], ...], the march as it would end.
func show_ghosts(list: Array) -> void:
	var keep := {}
	for e in list:
		var i: int = e[0]
		keep[i] = true
		if not ghosts.has(i):
			var ghost := Node3D.new()
			ghost.scale = Vector3.ONE * SCALE
			add_child(ghost)
			var glass := _mat((BLUE if m.units[i].team == 0 else RED).lightened(0.45))
			_part(ghost, _block(m.units[i].arm, 1.0 if m.units[i].team == 0 else -1.0), Vector3.ZERO, glass)
			var card := _mat(CREAM.darkened(0.12), 0.95)
			_part(ghost, _box(Vector3(0.066, 0.0008, 0.036)), Vector3(0.0, 0.0133, 0.0), card)
			_text(ghost, Vector3(0.0, 0.0142, 0.0), 0.024, Color(0.12, 0.09, 0.07), UiKit.stencil()).text = "%02d" % m.units[i].id
			ghosts[i] = ghost
		ghosts[i].position = _seat(e[1]) + Vector3.UP * 0.003
	for i in ghosts.keys():
		if not keep.has(i):
			ghosts[i].queue_free()
			ghosts.erase(i)


func shown(i: int) -> bool:
	return m.known(i, m.side)


func clear() -> void:
	for i in pieces:
		pieces[i]["node"].queue_free()
	pieces.clear()
	for id in engines:
		engines[id]["node"].queue_free()
	engines.clear()
	show_ghosts([])


# ---------------------------------------------------------------- the crayon

## Everything the staff has drawn on the map: whose land it is, the front, the objectives, the
## marches. The land is a shader over the campaign's squares, the rest is drawn on top of it.
class Ink extends Control:
	const LAND := """
shader_type canvas_item;
uniform sampler2D land : filter_linear, repeat_disable;
uniform sampler2D sea : filter_linear, repeat_disable;
uniform vec3 blue;
uniform vec3 red;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
float soft(sampler2D t, vec2 uv, int r, float apart, float wide) {
	float sum = 0.0, all = 0.0;
	for (int y = -r; y <= r; y++) for (int x = -r; x <= r; x++) {
		vec2 o = vec2(float(x), float(y)) * apart;
		float w = exp(-dot(o, o) / (2.0 * wide * wide));
		sum += texture(t, uv + o / 121.0).r * w;
		all += w;
	}
	return sum / all;
}
vec4 over(vec4 a, vec3 c, float k) { return vec4(mix(a.rgb * a.a, c, k) / max(k + a.a * (1.0 - k), 0.001), k + a.a * (1.0 - k)); }
float away(float f) { return (f - 0.5) / (length(vec2(dFdx(f), dFdy(f))) + 0.00002); }  // pixels from the line
void fragment() {
	vec2 at = UV * 1210.0;
	vec2 uv = UV + (vec2(n(at * 0.045), n(at * 0.045 + 40.0)) - 0.5) * 0.007;  // the hand shakes
	float dry = 1.0 - smoothstep(0.35, 0.65, texture(sea, UV).r);
	float now = soft(land, uv, 3, 0.75, 1.25);
	float broad = soft(land, uv, 4, 1.15, 2.9);
	vec4 c = vec4(0.0);
	c = over(c, now < 0.5 ? blue : red, 0.22 * dry);
	float stroke = smoothstep(0.30, 0.16, abs(fract((at.y * 0.92 - at.x * 0.42) / 7.0) - 0.5));
	float edge = 0.30 + 0.13 * n(vec2(at.y * 0.16, at.x * 0.10));
	c = over(c, broad < 0.5 ? blue : red, stroke * step(abs(broad - 0.5), edge) * 0.62 * dry);
	float d = away(now);
	float faint = 0.96;
	c = over(c, blue, smoothstep(-12.5, -10.5, d) * smoothstep(-0.5, -2.5, d) * faint * dry);
	c = over(c, red, smoothstep(12.5, 10.5, d) * smoothstep(0.5, 2.5, d) * faint * dry);
	COLOR = c;
}
"""
	var board
	var chosen: Array = []
	var focus := -1
	var mode := ""
	var map_layer := "front"  # "front", "supply", "weather"
	var turn_based := false
	var turn_step := 24
	var trail := PackedVector2Array()  # the way being drawn by hand
	var aimed := -1  # the enemy the mouse is on, with somebody chosen to attack him
	var k := 2.0  # pixels for one unit of the campaign
	var _mat: ShaderMaterial

	func country(px: Vector2i) -> ColorRect:
		var under := ColorRect.new()
		under.size = px
		var sh := Shader.new()
		sh.code = LAND
		_mat = ShaderMaterial.new()
		_mat.shader = sh
		_mat.set_shader_parameter("blue", Vector3(CampaignBoard.PENCIL_BLUE.r, CampaignBoard.PENCIL_BLUE.g, CampaignBoard.PENCIL_BLUE.b))
		_mat.set_shader_parameter("red", Vector3(CampaignBoard.PENCIL_RED.r, CampaignBoard.PENCIL_RED.g, CampaignBoard.PENCIL_RED.b))
		var wet := PackedByteArray()
		for c in board.m.ground:
			wet.append(255 if c == 115 else 0)
		_mat.set_shader_parameter("sea", _sheet(wet))
		under.material = _mat
		return under

	static func _sheet(b: PackedByteArray) -> ImageTexture:
		return ImageTexture.create_from_image(Image.create_from_data(121, 121, false, Image.FORMAT_R8, b))

	static func _sides(grid: PackedByteArray) -> ImageTexture:
		var b := grid.duplicate()
		for i in b.size():
			b[i] = 255 if b[i] == 1 else 0
		return _sheet(b)

	func colour() -> void:
		_mat.set_shader_parameter("land", _sides(board.m.land))

	func at(p: Vector2) -> Vector2:
		return (p + Vector2(20.0, 20.0)) * k

	func _line(points: PackedVector2Array, col: Color, w: float) -> void:
		var q := PackedVector2Array()
		for p in points:
			q.append(at(p))
		draw_polyline(q, col, w * k, true)

	func _head(tip: Vector2, d: Vector2, col: Color, w: float) -> void:
		for s in [2.55, -2.55]:
			_line(PackedVector2Array([tip + d * w * 0.4, tip + d.rotated(s) * (12.0 + w)]), col, w)

	## A ring drawn twice round, never quite closed.
	func _ring(p: Vector2, r: float, col: Color, w: float) -> void:
		var q := PackedVector2Array()
		for i in 60:
			var t := i / 59.0 * TAU * 1.75 - 0.6
			q.append(p + Vector2(cos(t) * (r + 2.6 * sin(t * 0.57 + p.x)), sin(t) * (r * 0.86 + 2.2 * cos(t * 0.63 + p.y))))
		_line(q, col, w)

	func _draw() -> void:
		var m = board.m
		if m == null or m.land.is_empty():
			return
		var black := Color(0.05, 0.05, 0.06, 1.0)
		var fire := Color(0.80, 0.05, 0.03, 1.0)
		var ours: Color = (CampaignBoard.PENCIL_BLUE if m.side == 0 else CampaignBoard.PENCIL_RED).darkened(0.35)
		var used := {}  # the railways that feed us
		var map: Dictionary = m.rails(m.side)
		for n in 64:
			if 0 in m.sites[n] and m.held(n) == m.side:
				var at_: int = n
				while map.has(at_) and map[at_][0] >= 0:
					used[map[at_][1]] = true
					at_ = map[at_][0]
		for e in used:
			var rail_col := Color(0.18, 0.56, 0.24, 0.92) if map_layer == "supply" else Color(0.12, 0.30, 0.13, 0.62)
			_line(m.edges[e].line, rail_col, 4.4 if map_layer == "supply" else 2.6)
		if map_layer == "supply":
			# Highlight depot lorry reach circles across our controlled territory
			for n in 64:
				if 0 in m.sites[n] and m.held(n) == m.side:
					var lorry_r := 180.0 if (2 in m.sites[n]) else 120.0
					var p_c := at(m.points[n])
					draw_circle(p_c, lorry_r * k, Color(0.16, 0.52, 0.24, 0.12))
					_ring(m.points[n], lorry_r, Color(0.16, 0.52, 0.24, 0.72), 2.2)
		elif map_layer == "weather":
			# Show rasputitsa mud intensity across the front
			var mud_alpha := clampf((float(m.wet) - 18.0) / 80.0, 0.14, 0.48)
			var mud_col := Color(0.36, 0.24, 0.12, mud_alpha)
			for n in 64:
				if n % 2 == 0:
					draw_circle(at(m.points[n]), 58.0 * k, mud_col)
					_ring(m.points[n], 58.0, Color(0.32, 0.20, 0.09, 0.42), 1.6)
		for n in 64:
			if 1 in m.sites[n]:  # sleepers across the rails that serve it
				for r in board.rails(n):
					for j in range(2, 9):
						var p := CampaignBoard.along(r, j / 16.0)
						var d := (CampaignBoard.along(r, j / 16.0 + 0.02) - p).orthogonal().normalized() * 3.2
						_line(PackedVector2Array([p - d, p + d]), Color(0.20, 0.13, 0.09, 0.75), 1.1)
			if 0 in m.sites[n] and m.held(n) == m.side:  # a depot, and how full it is
				_crate(m.points[n] + Vector2(24.0, 9.0), 1.0 if m.base(n, m.side) else m.store[n] / m.FULL, map.has(n))
		for n in m.objectives:
			_ring(m.points[n], 47.0, Color(0.70, 0.07, 0.05, 0.95) if m.held(n) != m.side else Color(0.08, 0.35, 0.14, 0.95), 3.6)
		if focus >= 0:
			_ring(m.points[focus], 30.0, Color(0.08, 0.07, 0.06, 0.9), 2.4)
		for s in m.scouts:
			if s.team == m.side:
				_ring(s.p, 165.0, Color(0.10, 0.28, 0.42, 0.55), 2.0)
		if mode == "merge" and chosen.size() == 1:
			for i in m.units.size():
				if m.can_merge(chosen[0], i):
					_ring(m.units[i].p + Vector2(0.0, -8.0), 38.0, black, 3.0)
		for i in m.units.size():
			var u = m.units[i]
			if u.team != m.side or u.men <= 0 or u.route.is_empty():
				continue
			var on: bool = i in chosen
			var rcol: Color = fire if u.aim >= 0 and on else (black if on else Color(ours, 0.88))
			var rw := 4.2 if on else 3.0
			if turn_based:
				_turn_way(m, i, u.p, u.route, rcol, rw, float(turn_step))
			else:
				_way(u.p, u.route, rcol, rw)
		if chosen.size() == 1:  # what feeds it
			var u = m.units[chosen[0]]
			if u.men > 0 and m.supplied(u, m.network(u.team)):
				var from: Array = m.depot_of(u)
				if not from.is_empty() and from[1] > 30.0:
					_way(m.points[from[0]], PackedVector2Array([u.p]), Color(0.12, 0.30, 0.13, 0.9), 2.2, 9.0, false)
		for f in m.fights:
			var foe: Vector2 = m.units[f.d].p
			if not (board.shown(f.d) and f.a.any(func(i): return board.shown(i))):
				continue
			for i in f.a:
				var p: Vector2 = m.units[i].p
				var d := (foe - p).normalized()
				_line(PackedVector2Array([p + d * 15.0, foe - d * 13.0]), fire, 6.0)
				_head(foe - d * 11.0, d, fire, 6.0)
			_tug(foe + Vector2(0.0, 23.0), f.tilt, m.units[f.a[0]].team)
		if aimed >= 0:
			_ring(m.units[aimed].p + Vector2(0.0, -8.0), 40.0, fire, 4.0)
		# Division operational status badges: CUT OFF (crimson), LOW FUEL/AMMO (amber), IDLE in turn mode (gold pip)
		var net: PackedByteArray = m.network(m.side)
		for i in m.units.size():
			var u = m.units[i]
			if int(u.team) != int(m.side) or int(u.men) <= 0:
				continue
			var up: Vector2 = u.p
			var cut_off: bool = not bool(m.supplied(u, net))
			var low_res: bool = float(u.fuel) < 25.0 or float(u.ammo) < 25.0
			var is_idle: bool = turn_based and u.route.is_empty() and not bool(m.engaged(i)) and int(u.rout) <= int(m.hour) and not bool(u.get("hold", false))
			if cut_off:
				_ring(up + Vector2(0.0, -6.0), 28.0, Color(0.86, 0.12, 0.10, 0.95), 3.4)
				_alert_pip(up + Vector2(16.0, -24.0), "!", Color(0.86, 0.14, 0.10, 0.98))
			elif low_res or map_layer == "supply":
				if low_res:
					_alert_pip(up + Vector2(16.0, -24.0), "F" if float(u.fuel) < 25.0 else "A", Color(0.88, 0.56, 0.14, 0.96))
			if is_idle and not cut_off:
				var gp := at(up + Vector2(-18.0, -22.0))
				draw_circle(gp, 5.2 * k, Color(0.06, 0.05, 0.04, 0.90))
				draw_circle(gp, 3.6 * k, Color(0.95, 0.76, 0.24, 0.95))
		if trail.size() > 1:
			_line(trail, black, 4.0)

	func _alert_pip(p: Vector2, glyph: String, col: Color) -> void:
		var c := at(p)
		var rad := 9.5 * k
		draw_circle(c, rad + 1.5, Color(0.05, 0.04, 0.03, 0.95))
		draw_circle(c, rad, col)
		var f := UiKit.mono()
		var sz := roundi(12.0 * k)
		var tw := f.get_string_size(glyph, HORIZONTAL_ALIGNMENT_CENTER, -1, sz).x
		draw_string(f, c + Vector2(-tw * 0.5, sz * 0.36), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color(0.98, 0.96, 0.92))

	## Turn-based route visualization: solid bold ink for the exact stretch reachable THIS turn
	## (with an end-of-turn stop diamond), and lighter dashed ink for subsequent turns.
	func _turn_way(m, idx: int, here: Vector2, route: PackedVector2Array, col: Color, w: float, budget_h: float) -> void:
		var u = m.units[idx]
		var pace_v: float = maxf(0.1, float(m.pace(idx)) * (0.93 if int(u.pose) != m.FORCED else 1.0))
		var now_pts := PackedVector2Array([here])
		var later_pts := PackedVector2Array()
		var used_h := 0.0
		var last := here
		var capped := false
		var stop_pt := here
		var stop_dir := Vector2.RIGHT
		for k in route.size():
			var wp: Vector2 = route[k]
			var seg_d := last.distance_to(wp)
			if seg_d < 0.01:
				continue
			var tough: float = float(m._toughness(u, m.cell(wp)))
			var seg_h := (seg_d * tough) / pace_v
			if not capped:
				if used_h + seg_h <= budget_h:
					now_pts.append(wp)
					used_h += seg_h
					stop_pt = wp
					stop_dir = (wp - last).normalized()
				else:
					var frac := clampf((budget_h - used_h) / maxf(seg_h, 0.001), 0.0, 1.0)
					stop_pt = last.lerp(wp, frac)
					stop_dir = (wp - last).normalized()
					now_pts.append(stop_pt)
					later_pts.append(wp)
					capped = true
			else:
				later_pts.append(wp)
			last = wp
		if now_pts.size() >= 2:
			_line(now_pts, col, w)
			if not capped:
				_head(stop_pt, stop_dir, col, w)
			else:
				# Crisp end-of-turn stop marker (bar + diamond) right at the turn boundary
				var perp := stop_dir.orthogonal() * (6.0 + w)
				_line(PackedVector2Array([stop_pt - perp, stop_pt + perp]), col, w * 0.95)
				var d_pts := PackedVector2Array([
					at(stop_pt + stop_dir * 5.5),
					at(stop_pt + stop_dir.orthogonal() * 4.5),
					at(stop_pt - stop_dir * 5.5),
					at(stop_pt - stop_dir.orthogonal() * 4.5),
				])
				draw_colored_polygon(d_pts, Color(0.95, 0.90, 0.76, 0.95))
				draw_polyline(PackedVector2Array([d_pts[0], d_pts[1], d_pts[2], d_pts[3], d_pts[0]]), col, w * k * 0.65, true)
		if capped and not later_pts.is_empty():
			_way(stop_pt, later_pts, Color(col.r, col.g, col.b, 0.48), w * 0.75, 10.0, true)

	## Dashes along a way, counted from its end so that they lie still while it is marched.
	func _way(here: Vector2, line: PackedVector2Array, col: Color, w: float, dash := 11.0, head := true) -> void:
		var q := PackedVector2Array([here])
		q.append_array(line)
		q.reverse()
		var gap := dash * 0.6
		var far := 0.0
		for i in range(1, q.size()):
			var a := q[i - 1]
			var d := a.distance_to(q[i])
			var s := 0.0
			while s < d - 0.01:
				var in_ := fmod(far + s, dash + gap)
				var step_ := minf(d - s, (dash - in_) if in_ < dash else (dash + gap - in_))
				if step_ < 0.01:
					step_ = 0.01
				if in_ < dash:
					_line(PackedVector2Array([a.move_toward(q[i], s), a.move_toward(q[i], s + step_)]), col, w)
				s += step_
			far += d
		if head and q.size() > 1:
			var back := q[mini(q.size() - 1, 2)]
			if back.distance_to(q[0]) > 1.0:
				_head(q[0], (q[0] - back).normalized(), col, w)

	## A small crate with as much in it as the depot holds.
	func _crate(p: Vector2, full: float, joined: bool) -> void:
		var r := Rect2(at(p - Vector2(7.0, 7.0)), Vector2(14.0, 14.0) * k)
		draw_rect(r, Color(0.93, 0.87, 0.72, 0.95))
		var h := r.size.y * clampf(full, 0.0, 1.0)
		draw_rect(Rect2(r.position + Vector2(0.0, r.size.y - h), Vector2(r.size.x, h)), Color(0.16, 0.36, 0.17, 0.95) if joined else Color(0.55, 0.30, 0.10, 0.95))
		draw_rect(r, Color(0.08, 0.06, 0.05, 1.0), false, 2.6 * k * 0.5)

	## How a fight stands: the mark moves towards the side that is losing.
	func _tug(p: Vector2, tilt: float, attacker: int) -> void:
		var w := 40.0
		var x := clampf(tilt / 100.0, -1.0, 1.0) * w * 0.5 * (1.0 if attacker == 0 else -1.0)
		var top := at(p - Vector2(w * 0.5, 3.4))
		draw_rect(Rect2(top, Vector2(w * 0.5 + x, 6.8) * k), CampaignBoard.PENCIL_BLUE)
		draw_rect(Rect2(top + Vector2(w * 0.5 + x, 0.0) * k, Vector2(w * 0.5 - x, 6.8) * k), CampaignBoard.PENCIL_RED)
		draw_rect(Rect2(top, Vector2(w, 6.8) * k), Color(0.05, 0.05, 0.06), false, 2.0)
		_line(PackedVector2Array([p + Vector2(x, -6.0), p + Vector2(x, 6.0)]), Color(0.98, 0.95, 0.85), 2.2)
