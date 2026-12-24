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
var marching := false
var ghost: Node3D  # where the block would stand if the march is confirmed
var _ghost_of := -1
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


func redraw() -> void:
	ink.queue_redraw()
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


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


## The block under a point of the screen, or -1.
func unit_at(screen: Vector2) -> int:
	var p := under(screen)
	var best := -1
	var near := INF
	for i in m.units.size():
		if m.units[i].men <= 0 or not shown(i):
			continue
		var d: Vector2 = (p - m.units[i].p - Vector2(0.0, -9.0)).abs()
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
	var nation := "GERMAN" if u.team == 0 else "SOVIET"
	var quad := QuadMesh.new()
	quad.size = Vector2(0.024 * FlagTextureProvider.ratio(nation), 0.024)
	var bunting := _mat(Color(0.62, 0.46, 0.46), 0.95)  # the lamp is strong and warm
	bunting.albedo_texture = FlagTextureProvider.get_texture(nation, way < 0.0)
	bunting.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	bunting.cull_mode = BaseMaterial3D.CULL_DISABLED
	bunting.uv1_scale.x = way  # the hoist stays on the pin
	bunting.uv1_offset.x = 0.0 if way > 0.0 else 1.0
	var flag := _part(node, quad, Vector3((-0.034 + quad.size.x * 0.5) * way, 0.0440, -0.0255), bunting)
	flag.rotation.x = -0.75  # leaning back, to be read from above
	return {"node": node, "arm": u.arm, "card": card, "number": number, "men": men, "alarm": alarm, "studs": studs, "gone": false}


## Where a block stands: a little above its place, so that a city's printed name stays free.
func _seat(p: Vector2) -> Vector3:
	return spot(p + Vector2(0.0, -9.0))


## Brings every block up to date. chosen is lifted off the map. hops: [[unit, its way], ...] march there first.
func refresh(chosen: int, hops: Array = []) -> void:
	var net: PackedByteArray = m.network(m.side)
	for i in m.units.size():
		var u = m.units[i]
		if pieces.has(i) and pieces[i]["arm"] != u.arm:
			pieces[i]["node"].queue_free()
			pieces.erase(i)
		if not pieces.has(i):
			pieces[i] = _make(i)
		var pc: Dictionary = pieces[i]
		var mine: bool = u.team == m.side
		var ready: bool = mine and m.result == "" and m.idle(i)
		var bad: bool = mine and (mini(mini(u.fuel, u.ammo), u.food) < 30 or not m.supplied(u, net))
		pc["number"].text = "%02d" % u.id
		pc["men"].text = str(u.men)
		pc["card"].albedo_color = CREAM if ready or not mine else CREAM.darkened(0.30)
		pc["alarm"].visible = bad and not ready
		pc["men"].modulate = Color(0.78, 0.08, 0.05) if bad and ready else Color(0.12, 0.09, 0.07)
		for k in 2:
			pc["studs"][k].visible = ready and (k == 0 or u.mp > 0.6)
	var walks := {}
	for h in hops:
		if not walks.has(h[0]):
			walks[h[0]] = PackedVector2Array()
		walks[h[0]].append_array(h[1])
	for i in pieces:
		var u = m.units[i]
		var pc: Dictionary = pieces[i]
		var node: Node3D = pc["node"]
		var seen: bool = u.men > 0 and shown(i)
		var end := _seat(u.p) + Vector3(0.0, 0.014 if i == chosen else 0.0, 0.0)
		if walks.has(i) and (seen or node.visible):
			node.visible = true
			_walk(pc, walks[i], end, seen, u.men <= 0)
		elif u.men <= 0:
			if node.visible and not pc["gone"]:
				_topple(pc)
		else:
			node.visible = seen
			if node.position == Vector3.ZERO:
				node.position = end
			elif node.position.distance_to(end) > 0.0005 and not marching:
				create_tween().tween_property(node, "position", end, 0.12)
	redraw()


## Wiped out: the block is knocked over and taken off the map.
func _topple(pc: Dictionary) -> void:
	pc["gone"] = true
	var node: Node3D = pc["node"]
	var tw := create_tween()
	tw.tween_property(node, "rotation:z", 1.5, 0.25).set_ease(Tween.EASE_IN)
	tw.tween_interval(0.35)
	tw.tween_callback(func(): node.visible = false)


func _walk(pc: Dictionary, line: PackedVector2Array, end: Vector3, seen: bool, dead: bool) -> void:
	marching = true
	var node: Node3D = pc["node"]
	var far := 0.0
	for k in range(1, line.size()):
		far += line[k].distance_to(line[k - 1])
	var tw := create_tween()
	tw.tween_method(func(t: float):
		node.position = _seat(along(line, smoothstep(0.0, 1.0, t))) + Vector3.UP * 0.018 * sin(PI * t), 0.0, 1.0, clampf(far / 150.0, 0.3, 1.3))
	tw.tween_callback(func():
		node.position = end
		node.visible = seen or dead
		marching = false
		if dead:
			_topple(pc))


## Sets a pale copy of block i down at p: the march as it would end. i = -1 takes it away.
func show_ghost(i: int, p := Vector2.ZERO) -> void:
	if ghost != null and _ghost_of != i:
		ghost.queue_free()
		ghost = null
	_ghost_of = i
	if i < 0:
		return
	if ghost == null:
		ghost = Node3D.new()
		ghost.scale = Vector3.ONE * SCALE
		add_child(ghost)
		var glass := _mat((BLUE if m.units[i].team == 0 else RED).lightened(0.45))
		_part(ghost, _block(m.units[i].arm, 1.0 if m.units[i].team == 0 else -1.0), Vector3.ZERO, glass)
		var card := _mat(CREAM.darkened(0.12), 0.95)
		_part(ghost, _box(Vector3(0.066, 0.0008, 0.036)), Vector3(0.0, 0.0133, 0.0), card)
		_text(ghost, Vector3(0.0, 0.0142, 0.0), 0.024, Color(0.12, 0.09, 0.07), UiKit.stencil()).text = "%02d" % m.units[i].id
	ghost.position = _seat(p) + Vector3.UP * 0.003


func shown(i: int) -> bool:
	return m.known(i, m.side)


func clear() -> void:
	for i in pieces:
		pieces[i]["node"].queue_free()
	pieces.clear()


# ---------------------------------------------------------------- the crayon

## Everything the staff has drawn on the map: whose land it is, the front, the objectives, the
## marches. The land is a shader over the campaign's squares, the rest is drawn on top of it.
class Ink extends Control:
	const LAND := """
shader_type canvas_item;
uniform sampler2D land : filter_linear, repeat_disable;
uniform sampler2D next : filter_linear, repeat_disable;
uniform sampler2D reach : filter_linear, repeat_disable;
uniform sampler2D sea : filter_linear, repeat_disable;
uniform bool planned = false;
uniform bool showing = false;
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
	c = over(c, broad < 0.5 ? blue : red, stroke * step(abs(broad - 0.5), edge) * 0.62 * dry * (planned ? 0.55 : 1.0));
	float d = away(now);
	float faint = planned ? 0.5 : 0.96;
	c = over(c, blue, smoothstep(-12.5, -10.5, d) * smoothstep(-0.5, -2.5, d) * faint * dry);
	c = over(c, red, smoothstep(12.5, 10.5, d) * smoothstep(0.5, 2.5, d) * faint * dry);
	if (showing) {
		float r = soft(reach, uv, 2, 0.8, 0.9);
		c = over(c, vec3(0.20, 0.42, 0.14), smoothstep(0.4, 0.6, r) * 0.24 * dry);
		float e = abs(away(r));
		c = over(c, vec3(0.10, 0.27, 0.08), smoothstep(4.2, 2.6, e) * 0.9 * dry);
	}
	if (planned) {
		float then = soft(next, uv, 3, 0.75, 1.25);
		float won = smoothstep(0.25, 0.5, abs(then - now));
		vec3 col = then < now ? blue : red;
		c = over(c, col, won * 0.32 * dry);
		float cross_ = smoothstep(0.34, 0.2, abs(fract((at.y * 0.8 + at.x * 0.6) / 6.0) - 0.5));
		c = over(c, col, won * cross_ * 0.75 * dry);
		float k = abs(away(then));
		c = over(c, vec3(0.05, 0.05, 0.07), smoothstep(6.5, 4.5, k) * smoothstep(0.02, 0.06, abs(soft(next, uv, 4, 1.15, 2.9) - broad)) * dry);
	}
	COLOR = c;
}
"""
	var board
	var chosen := -1
	var focus := -1
	var mode := ""
	var way := {}  # the march being looked at
	var k := 2.0  # pixels for one unit of the campaign
	var _mat: ShaderMaterial

	func _ready() -> void:
		var under := ColorRect.new()
		under.size = size
		under.show_behind_parent = true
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
		add_child(under)

	static func _sheet(b: PackedByteArray) -> ImageTexture:
		return ImageTexture.create_from_image(Image.create_from_data(121, 121, false, Image.FORMAT_R8, b))

	static func _sides(grid: PackedByteArray) -> ImageTexture:
		var b := grid.duplicate()
		for i in b.size():
			b[i] = 255 if b[i] == 1 else 0
		return _sheet(b)

	## Colours the map again. reach: the squares the chosen formation can get to.
	func colour(reach: Dictionary) -> void:
		_mat.set_shader_parameter("land", _sides(board.m.land))
		_mat.set_shader_parameter("planned", not way.is_empty())
		if not way.is_empty():
			_mat.set_shader_parameter("next", _sides(way["land"]))
		_mat.set_shader_parameter("showing", not reach.is_empty())
		if not reach.is_empty():
			var b := PackedByteArray()
			b.resize(121 * 121)
			for c in reach["cost"]:
				b[c] = 255
			_mat.set_shader_parameter("reach", _sheet(b))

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
		for n in 64:
			if 1 in m.sites[n]:  # sleepers across the rails that serve it
				for r in board.rails(n):
					for j in range(2, 9):
						var p := CampaignBoard.along(r, j / 16.0)
						var d := (CampaignBoard.along(r, j / 16.0 + 0.02) - p).orthogonal().normalized() * 3.2
						_line(PackedVector2Array([p - d, p + d]), Color(0.20, 0.13, 0.09, 0.75), 1.1)
		for n in m.objectives:
			_ring(m.points[n], 47.0, Color(0.70, 0.07, 0.05, 0.95) if m.held(n) != m.side else Color(0.08, 0.35, 0.14, 0.95), 3.6)
		if focus >= 0 and chosen < 0:
			_ring(m.points[focus], 30.0, Color(0.08, 0.07, 0.06, 0.9), 2.4)
		var black := Color(0.05, 0.05, 0.06, 1.0)
		var fire := Color(0.80, 0.05, 0.03, 1.0)
		if mode == "merge" and chosen >= 0:
			for i in m.units.size():
				if m.can_merge(chosen, i):
					_ring(m.units[i].p + Vector2(0.0, -8.0), 38.0, black, 3.0)
		elif chosen >= 0 and way.is_empty():
			for j in m.foes(m.side):
				if m.can_attack(chosen, j):
					_ring(m.units[j].p + Vector2(0.0, -8.0), 40.0, fire, 3.6)
		if way.is_empty():
			return
		var path: PackedVector2Array = way["path"]
		var far := 0.0
		for i in range(1, path.size()):  # dashes along the way
			var d := path[i].distance_to(path[i - 1])
			if fmod(far, 17.0) < 11.0:
				_line(PackedVector2Array([path[i - 1], path[i]]), black, 4.2)
			far += d
		if path.size() > 2:
			_head(path[-1], (path[-1] - path[maxi(0, path.size() - 4)]).normalized(), black, 4.2)
		if way["contact"] >= 0:
			var foe: Vector2 = m.units[way["contact"]].p
			var d: Vector2 = (foe - path[-1]).normalized()
			_line(PackedVector2Array([path[-1] + d * 8.0, foe - d * 14.0]), fire, 7.0)
			_head(foe - d * 12.0, d, fire, 7.0)
			_ring(foe + Vector2(0.0, -8.0), 40.0, fire, 4.0)
		for j in way["cut"]:
			_ring(m.units[j].p + Vector2(0.0, -8.0), 46.0, Color(0.45, 0.10, 0.50, 1.0), 4.4)
