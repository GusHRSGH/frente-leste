class_name CampaignBoard
extends Node3D
## The grand campaign as it lies on the command post's table: the printed staff map
## (tools/campaign_map.py), the staff's crayon on it (Ink) and one painted wooden block for every
## formation. Operation owns the rules and the paperwork; this only shows them and says which city
## the mouse is over.

const SPAN := 1.18  # metres of table the square sheet takes
const UNITS := 1210.0  # the same in the campaign's coordinates (-20 to 1190)
const S := SPAN / UNITS
const MID := Vector2(585.0, 585.0)
const AT := Vector3(0.10, 0.0, 0.0)  # its middle on the table
const PITCH := 1.03  # how steeply the camera looks down
const FOV := 34.0
const NEAR := 0.62
const FAR := 2.05
const MARCH := 0.55  # seconds from one city to the next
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
var marching := false
var _vp: SubViewport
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
	_vp = SubViewport.new()
	_vp.size = Vector2i(2420, 2420)
	_vp.transparent_bg = true
	_vp.disable_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_vp)
	ink = Ink.new()
	ink.board = self
	ink.size = _vp.size
	_vp.add_child(ink)
	var drawn := MeshInstance3D.new()
	drawn.mesh = table._paper_mesh(Vector2(SPAN, SPAN), 0.0015)
	var sh := Shader.new()
	sh.code = CRAYON
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("ink", _vp.get_texture())
	drawn.material_override = sm
	drawn.position.y = 0.0045
	drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(drawn)


## A place of the campaign, on the table.
func spot(p: Vector2, y := 0.0045) -> Vector3:
	return Vector3((p.x - MID.x) * S, y, (p.y - MID.y) * S)


func redraw() -> void:
	ink.queue_redraw()
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


## The road from a to b, in that direction.
func road(a: int, b: int) -> PackedVector2Array:
	var line: PackedVector2Array = roads.get(mini(a, b) * 64 + maxi(a, b), PackedVector2Array([m.points[mini(a, b)], m.points[maxi(a, b)]]))
	if a > b:
		line = line.duplicate()
		line.reverse()
	return line


static func along(line: PackedVector2Array, t: float) -> Vector2:
	var k := clampf(t, 0.0, 1.0) * (line.size() - 1)
	var i := mini(int(k), line.size() - 2)
	return line[i].lerp(line[i + 1], k - i)


# ---------------------------------------------------------------- the camera

func _process(delta: float) -> void:
	_look = _look.lerp(centre, 1.0 - exp(-delta * 9.0))
	_dist = lerpf(_dist, dist, 1.0 - exp(-delta * 9.0))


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


func city_at(screen: Vector2) -> int:
	var p := under(screen)
	var best := -1
	var near := 44.0
	for n in m.points.size():
		var d := minf(m.points[n].distance_to(p), (m.points[n] + Vector2(0.0, -18.0)).distance_to(p))
		if d < near:
			near = d
			best = n
	return best


func on_screen(n: int) -> Vector2:
	return get_viewport().get_camera_3d().unproject_position(global_transform * spot(m.points[n], 0.01))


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


func go_to(n: int, close := false) -> void:
	centre = m.points[n]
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
	var studs: Array = []
	var brass := _mat(Color(0.95, 0.70, 0.22), 0.3)
	brass.metallic = 0.6
	brass.emission_enabled = true
	brass.emission = Color(0.9, 0.55, 0.12)
	brass.emission_energy_multiplier = 0.35
	for k in 2:
		var c := CylinderMesh.new()
		c.top_radius = 0.0026
		c.bottom_radius = 0.0032
		c.height = 0.0022
		studs.append(_part(node, c, Vector3(0.0150 + k * 0.0085, 0.0145, 0.0105), brass))
	# The flag on its pin
	var pin := CylinderMesh.new()
	pin.top_radius = 0.0007
	pin.bottom_radius = 0.0007
	pin.height = 0.044
	_part(node, pin, Vector3(-0.034 * way, 0.030, -0.0185), _mat(Color(0.62, 0.62, 0.60), 0.3))
	var cloth: Array = [Color(0.08, 0.08, 0.08), Color(0.90, 0.87, 0.78), Color(0.62, 0.10, 0.08)] if u.team == 0 else [Color(0.55, 0.05, 0.04)]
	for k in cloth.size():
		var tall := 0.0165 / cloth.size()
		_part(node, _box(Vector3(0.026, tall, 0.0007)), Vector3((-0.034 + 0.0135) * way, 0.0515 - tall * (k + 0.5), -0.0185), _mat(cloth[k], 0.9))
	return {"node": node, "arm": u.arm, "card": card, "number": number, "men": men, "alarm": alarm, "studs": studs, "n": u.n, "up": 0.0}


## Where a block stands: just above its city, so that the printed name stays free.
func _seat(p: Vector2) -> Vector3:
	return spot(p + Vector2(0.0, -11.0))


## Brings every block up to date. chosen is lifted off the map. hops: [[unit, from, to], ...] walk there first.
func refresh(chosen: int, net: Array, hops: Array = []) -> void:
	for i in m.units.size():
		var u = m.units[i]
		if pieces.has(i) and pieces[i]["arm"] != u.arm:
			pieces[i]["node"].queue_free()
			pieces.erase(i)
		if not pieces.has(i):
			pieces[i] = _make(i)
		var pc: Dictionary = pieces[i]
		var mine: bool = u.team == m.side
		var ready: bool = mine and u.ap > 0 and m.result == ""
		pc["number"].text = "%02d" % u.id
		pc["men"].text = str(u.men)
		pc["card"].albedo_color = CREAM if ready or not mine else CREAM.darkened(0.30)
		pc["alarm"].visible = mine and not ready and (u.n not in net or mini(mini(u.fuel, u.ammo), u.food) < 30)
		if ready and (u.n not in net or mini(mini(u.fuel, u.ammo), u.food) < 30):
			pc["men"].modulate = Color(0.78, 0.08, 0.05)
		else:
			pc["men"].modulate = Color(0.12, 0.09, 0.07)
		for k in 2:
			pc["studs"][k].visible = ready and k < u.ap
	var walks := {}
	for h in hops:
		if not walks.has(h[0]):
			walks[h[0]] = []
		walks[h[0]].append(h)
	for i in pieces:
		var u = m.units[i]
		var node: Node3D = pieces[i]["node"]
		var seen: bool = u.men > 0 and shown(i)
		var end := _seat(m.points[u.n]) + Vector3(0.0, 0.016 if i == chosen else 0.0, 0.0)
		if walks.has(i) and (seen or node.visible):
			node.visible = true
			_walk(node, walks[i], end, seen)
		elif not seen and node.visible and u.men <= 0 and pieces[i]["n"] >= 0:
			pieces[i]["n"] = -1  # wiped out: the block is knocked over and taken off the map
			var tw := create_tween()
			tw.tween_property(node, "rotation:z", 1.5, 0.25).set_ease(Tween.EASE_IN)
			tw.tween_interval(0.35)
			tw.tween_callback(func(): node.visible = false)
		elif pieces[i]["n"] >= 0:
			node.visible = seen
			if node.position.distance_to(end) > 0.0005:
				if node.position == Vector3.ZERO:
					node.position = end
				else:
					create_tween().tween_property(node, "position", end, 0.12)
		if pieces[i]["n"] >= 0:
			pieces[i]["n"] = u.n
	redraw()


func _walk(node: Node3D, hops: Array, end: Vector3, seen: bool) -> void:
	marching = true
	var tw := create_tween()
	for h in hops:
		var line := road(h[1], h[2])
		tw.tween_method(func(t: float):
			var s := smoothstep(0.0, 1.0, t)
			node.position = _seat(along(line, s)) + Vector3.UP * 0.020 * sin(PI * t), 0.0, 1.0, MARCH)
	tw.tween_callback(func():
		node.position = end
		node.visible = seen
		marching = false)


func shown(i: int) -> bool:
	return m.units[i].team == m.side or m.known(m.units[i].n, m.side)


func clear() -> void:
	for i in pieces:
		pieces[i]["node"].queue_free()
	pieces.clear()


# ---------------------------------------------------------------- the crayon

## Everything the staff has drawn on the map: whose land it is, the front, the objectives, the orders.
class Ink extends Control:
	var board
	var chosen := -1
	var hover := -1
	var focus := -1
	var mode := ""
	var k := 2.0  # pixels for one unit of the campaign

	func at(p: Vector2) -> Vector2:
		return (p + Vector2(20.0, 20.0)) * k

	func _line(points: PackedVector2Array, col: Color, w: float) -> void:
		var q := PackedVector2Array()
		for p in points:
			q.append(at(p))
		draw_polyline(q, col, w * k, true)

	func front() -> PackedVector2Array:
		var m = board.m
		var out := PackedVector2Array()
		for row in 8:
			var col := 0
			for x in 8:
				if m.owner[row * 8 + x] == 0:
					col = x + 1
			var q: Vector2 = m.points[row * 8 + maxi(0, col - 1)].lerp(m.points[row * 8 + mini(7, col)], 0.5)
			if col == 0:
				q.x = -12.0
			if col == 8:
				q.x = 1182.0
			if row == 0:
				out.append(q + Vector2(-26.0, -110.0))
			var a := out[-1]
			for j in 10:
				var t := (j + 1) / 10.0
				out.append(a.lerp(q, smoothstep(0.0, 1.0, t) * 0.5 + t * 0.5) + Vector2(sin(t * PI) * 13.0 * cos(row * 7 + j * 1.55), 0.0))
		out.append(Vector2(out[-1].x + 8.0, 1200.0))
		return out

	## Slanted strokes beside the front, on one side of it.
	func _hatch(line: PackedVector2Array, way: float, col: Color) -> void:
		var total := 0.0
		for i in range(1, line.size()):
			var a := line[i - 1]
			var b := line[i]
			var d := a.distance_to(b)
			while total < d:
				var p := a.lerp(b, total / d)
				var r := 34.0 + 16.0 * sin(p.y * 0.13) + 9.0 * sin(p.y * 0.41)
				_line(PackedVector2Array([p + Vector2(way * 7.0, 3.0), p + Vector2(way * r, 3.0 + r * 0.45)]), col, 1.9)
				total += 7.0
			total -= d

	func _arrow(a: int, b: int, col: Color, w: float) -> void:
		var line: PackedVector2Array = board.road(a, b)
		var q := PackedVector2Array()
		for i in 15:
			q.append(CampaignBoard.along(line, lerpf(0.27, 0.70, i / 14.0)))
		_line(q, col, w)
		var tip := q[-1]
		var d := (tip - q[-3]).normalized()
		for s in [2.55, -2.55]:
			_line(PackedVector2Array([tip + d * w * 0.4, tip + d.rotated(s) * (13.0 + w)]), col, w)

	## A ring drawn twice round, never quite closed.
	func _ring(p: Vector2, r: float, col: Color, w: float) -> void:
		var q := PackedVector2Array()
		for i in 60:
			var t := i / 59.0 * TAU * 1.75 - 0.6
			q.append(p + Vector2(cos(t) * (r + 2.6 * sin(t * 0.57 + p.x)), sin(t) * (r * 0.86 + 2.2 * cos(t * 0.63 + p.y))))
		_line(q, col, w)

	func _draw() -> void:
		var m = board.m
		if m == null or m.owner.is_empty():
			return
		var line := front()
		for team in 2:
			var land := PackedVector2Array()
			for p in line:
				land.append(at(p))
			var x := -40.0 if team == 0 else 1230.0
			land.append(at(Vector2(x, 1220.0)))
			land.append(at(Vector2(x, -140.0)))
			var wash: Color = CampaignBoard.PENCIL_BLUE if team == 0 else CampaignBoard.PENCIL_RED
			draw_colored_polygon(land, Color(wash, 0.15))
		_hatch(line, -1.0, Color(CampaignBoard.PENCIL_BLUE, 0.72))
		_hatch(line, 1.0, Color(CampaignBoard.PENCIL_RED, 0.72))
		var left := PackedVector2Array()
		var right := PackedVector2Array()
		for p in line:
			left.append(p + Vector2(-3.4, 0.0))
			right.append(p + Vector2(3.4, 0.0))
		_line(left, Color(CampaignBoard.PENCIL_BLUE, 0.95), 5.0)
		_line(right, Color(CampaignBoard.PENCIL_RED, 0.95), 5.0)
		for n in 64:
			if 1 in m.sites[n]:  # sleepers across the rails that serve it
				for t in m.adj[n]:
					var r: PackedVector2Array = board.road(n, t)
					for j in range(2, 9):
						var p := CampaignBoard.along(r, j / 16.0)
						var d := (CampaignBoard.along(r, j / 16.0 + 0.02) - p).orthogonal().normalized() * 3.2
						_line(PackedVector2Array([p - d, p + d]), Color(0.20, 0.13, 0.09, 0.75), 1.1)
		for n in m.objectives:
			_ring(m.points[n], 47.0, Color(0.70, 0.07, 0.05, 0.95) if m.owner[n] != m.side else Color(0.08, 0.35, 0.14, 0.95), 3.6)
		if focus >= 0 and chosen < 0:
			_ring(m.points[focus], 34.0, Color(0.08, 0.07, 0.06, 0.9), 2.4)
		if chosen >= 0 and chosen < m.units.size() and m.units[chosen].men > 0:
			var u = m.units[chosen]
			for n in m.adj[u.n]:
				var ours: bool = m.at(n) >= 0 and m.units[m.at(n)].team == m.side
				var good: bool = m.can(chosen, n)
				if mode == "split":
					good = m.owner[n] == m.side and m.at(n) < 0 and u.ap > 0
				elif mode == "merge":
					good = ours and u.ap > 0
				if not good:
					continue
				var foe: bool = m.at(n) >= 0 and not ours
				_arrow(u.n, n, Color(0.80, 0.05, 0.03, 1.0) if foe else Color(0.05, 0.05, 0.06, 1.0), (7.5 if n == hover else 4.6))
				_ring(m.points[n] + Vector2(0.0, -6.0), 44.0 if foe else 24.0, Color(0.80, 0.05, 0.03, 0.95) if foe else Color(0.05, 0.05, 0.06, 0.95), 4.2 if n == hover else 2.4)
