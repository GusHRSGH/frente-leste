class_name CampaignTheatre
extends SubViewportContainer
## The board of the grand campaign: the whole Eastern Front in relief, in a 3D world of its own that covers the
## menu. It shows what the rules (front_model.gd) say and knows where the mouse points; orders are given in
## scripts/ui/operation.gd. What stands and is written over the map is drawn by campaign_tokens.gd.

const Country := preload("res://scripts/campaign/campaign_country.gd")
const Command := preload("res://scripts/core/front_command.gd")
const NEAR := 46.0  # how close the camera comes, in metres of this world
const FAR := 1180.0
const FOV := 38.0
const MID := Vector2(585.0, 585.0)
const BLUE := Color(0.16, 0.27, 0.42)
const RED := Color(0.46, 0.060, 0.045)
const PATCH := 24.0  # the side of a piece of wood
const TEX := "res://assets/textures/pbr_cc0/"

var m  # the campaign (front_model.gd)
var ink := Ink.new()  # what the staff has in mind: who is chosen, what the next click means
var centre := Vector2(520.0, 560.0)
var dist := 700.0
var yaw := 0.0
var margin := 0.0  # how much of the right of the screen the papers cover, as a share of its width
var tokens: CampaignTokens
var tempo := 1.0  # hours of the campaign in a second: nights get shorter and paler as it grows
var day := 12.0  # the hour the light shows
var pointed := 0  # the province under the mouse
var world: Node3D
var cam: Camera3D

var _vp: SubViewport
var _sun: DirectionalLight3D
var _env: Environment
var _ground: ShaderMaterial
var _ribbons: Array[ShaderMaterial] = []
var _pieces: Array = []  # of the ground: [node, middle, level]
var _levels: Array = []
var _look := Vector2(520.0, 560.0)
var _dist := 900.0
var _turn := 0.0
var _holds: SubViewport
var _who: ImageTexture
var _owner := PackedByteArray()
var _woods: Image
var _patches := {}
var _tree_mat: ShaderMaterial
var _tree_quad: QuadMesh
var _towns: Node3D
var _clouds: MeshInstance3D
var _cloud_mat: ShaderMaterial
var _drift := Vector2.ZERO
var _cloudy := 0.3
var _mud := 0.0
var _arrows: MeshInstance3D
var _strikes: MeshInstance3D
var _plans: MeshInstance3D  # the lines the armies hold
var _dashes: MeshInstance3D  # lines to fall back to, rings round the cut off
var _reach: MeshInstance3D  # of the depots, the railways in use, the country under our aircraft
var _trains := {}  # its number: the engine
var _engine: ArrayMesh
var _rain: ColorRect
var _wet_bed: AudioStreamPlayer
var _stale := true
var _redraw := true
var _night := 0.0
var _big := 1.0  # how thick the arrows were drawn, for how far off the camera was
var _bed: AudioStreamPlayer
var _wind: AudioStreamPlayer
var _guns: Array = []
var _next_gun := 2.0


## What the staff has in mind; the same words operation.gd has always used.
class Ink:
	var chosen: Array = []
	var focus := -1
	var mode := ""
	var map_layer := "front"
	var turn_based := false
	var turn_step := 24
	var trail := PackedVector2Array()
	var army := -1  # whose sheet lies on the table
	var aimed := -1


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Country.load_all()
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.handle_input_locally = false
	_vp.positional_shadow_atlas_size = 0
	_vp.msaa_3d = get_tree().root.msaa_3d
	_vp.screen_space_aa = get_tree().root.screen_space_aa
	_vp.scaling_3d_mode = get_tree().root.scaling_3d_mode
	_vp.scaling_3d_scale = get_tree().root.scaling_3d_scale
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	world = Node3D.new()
	_vp.add_child(world)
	cam = Camera3D.new()
	cam.fov = FOV
	world.add_child(cam)
	cam.current = true
	_light()
	_lay_ground()
	_lay_ways()
	_build_towns()
	_plant()
	_sky()
	_plans = _strip_node(5)
	_dashes = _strip_node(6)
	_arrows = _strip_node(2)
	_strikes = _strip_node(3)
	_reach = _strip_node(4)
	_rain = ColorRect.new()
	_rain.material = _shader("campaign_rain")
	_rain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_rain)
	tokens = CampaignTokens.new()
	tokens.theatre = self
	add_child(tokens)
	_listen()
	_process(0.0)


# ---------------------------------------------------------------- light and sky

func _light() -> void:
	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = int(Settings.video.get("shadows", 2)) > 0
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_sun.shadow_blur = 1.3
	_sun.light_angular_distance = 0.6
	world.add_child(_sun)
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_white = 5.0
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_DEPTH
	_env.fog_sky_affect = 0.0
	_env.glow_enabled = true
	_env.glow_intensity = 0.55
	_env.glow_bloom = 0.02
	_env.glow_hdr_threshold = 1.1
	_env.adjustment_enabled = true
	_env.adjustment_contrast = 1.06
	_env.adjustment_saturation = 0.94
	var we := WorldEnvironment.new()
	we.environment = _env
	world.add_child(we)


## The light of an hour: [sun's height, its bearing, colour, strength, colour of the shade, its strength, haze].
func _shine(h: float) -> Array:
	var up := sin(clampf((h - 3.6) / 17.6, 0.0, 1.0) * PI)  # up from half past three to nine in the evening
	var low := 1.0 - smoothstep(0.0, 0.42, up)
	var dark := 1.0 - smoothstep(0.0, 0.16, up)
	_night = dark
	var pale := 1.0 - smoothstep(0.15, 0.65, _cloudy) * 0.45
	var bearing := lerpf(-118.0, 78.0, clampf((h - 3.6) / 17.6, 0.0, 1.0))
	var tall := lerpf(13.0, 47.0, up)
	var tint := Color(1.0, 0.945, 0.86).lerp(Color(1.0, 0.66, 0.40), low * 0.85)
	var haze := Color(0.115, 0.135, 0.155).lerp(Color(0.15, 0.115, 0.10), low * 0.8).lerp(Color(0.026, 0.034, 0.050), dark)
	return [lerpf(tall, 38.0, dark), lerpf(bearing, -40.0, dark), tint.lerp(Color(0.52, 0.64, 0.92), dark), lerpf(1.7 * pale * lerpf(1.0, 0.72, low), 0.95, dark),
		Color(0.56, 0.66, 0.82).lerp(Color(0.60, 0.56, 0.60), low).lerp(Color(0.34, 0.43, 0.62), dark), lerpf(0.78, 1.05, dark), haze]


func _sky() -> void:
	_cloud_mat = _shader("campaign_clouds")
	_cloud_mat.set_shader_parameter("noise", _noise())
	var pm := PlaneMesh.new()
	pm.size = Vector2(2600, 2600)
	_clouds = MeshInstance3D.new()
	_clouds.mesh = pm
	_clouds.material_override = _cloud_mat
	_clouds.position = Vector3(MID.x, 62.0, MID.y)
	_clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(_clouds)


static var _noise_image: Image
static func _noise() -> Texture2D:
	if _noise_image == null:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.seed = 1941
		n.frequency = 0.009
		n.fractal_octaves = 5
		n.fractal_gain = 0.55
		var im := n.get_seamless_image(512, 512)
		im.generate_mipmaps()
		_noise_image = im
	return _noise_texture()


static var _noise_it: ImageTexture
static func _noise_texture() -> ImageTexture:
	if _noise_it == null:
		_noise_it = ImageTexture.create_from_image(_noise_image)
	return _noise_it


static func _shader(name_: String) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/%s.gdshader" % name_)
	return mat


# ---------------------------------------------------------------- the ground

## A square of ground with n by n squares in it, and a hem that hangs down all round (red in the vertex colour).
static func _square(n: int, side: float) -> ArrayMesh:
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var f := PackedInt32Array()
	var w := n + 3
	for y in w:
		for x in w:
			var hem := x == 0 or y == 0 or x == w - 1 or y == w - 1
			v.append(Vector3(clampi(x - 1, 0, n) * side / n - side * 0.5, 0.0, clampi(y - 1, 0, n) * side / n - side * 0.5))
			c.append(Color(1.0 if hem else 0.0, 0.0, 0.0))
	for y in w - 1:
		for x in w - 1:
			var i := y * w + x
			f.append_array([i, i + 1, i + w, i + 1, i + w + 1, i + w])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_INDEX] = f
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	mesh.custom_aabb = AABB(Vector3(-side * 0.5, -8.0, -side * 0.5), Vector3(side, 46.0, side))
	return mesh


func _lay_ground() -> void:
	_ground = _shader("campaign_ground")
	_ground.set_shader_parameter("relief", Country.relief)
	for k in ["slopes", "cover"]:
		_ground.set_shader_parameter(k, load("res://assets/campaign/%s.webp" % k))
	_ground.set_shader_parameter("lines", load("res://assets/campaign/lines.png"))
	_ground.set_shader_parameter("ids", load("res://assets/campaign/provinces.png"))
	for e in [["grass", "grass_meadow"], ["dry", "grass_dry"], ["floor_", "forest_floor"], ["soil", "dirt_road"], ["snow_t", "snow_field_aerial"]]:
		_ground.set_shader_parameter(e[0], load(TEX + e[1] + "_albedo.jpg"))
	_ground.set_shader_parameter("rock", load("res://assets/textures/terrain/cliff_rock_albedo.png"))
	_ground.set_shader_parameter("noise", _noise())
	_ground.set_shader_parameter("paper", load("res://assets/ui/menu/map_campaign.jpg"))
	var rip := _noise_image.duplicate()
	rip.bump_map_to_normal_map(6.0)
	rip.generate_mipmaps()
	_ground.set_shader_parameter("ripples", ImageTexture.create_from_image(rip))
	_ground.set_shader_parameter("blue", Vector3(BLUE.r, BLUE.g, BLUE.b))
	_ground.set_shader_parameter("red", Vector3(RED.r, RED.g, RED.b))
	_holds = SubViewport.new()
	_holds.size = Vector2i(1536, 1536)
	_holds.disable_3d = true
	_holds.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var aside := Node.new()  # a viewport right under this container would be drawn over the board
	add_child(aside)
	aside.add_child(_holds)
	var sheet := ColorRect.new()
	sheet.size = _holds.size
	var hm := _shader("campaign_holds")
	hm.set_shader_parameter("ids", load("res://assets/campaign/provinces.png"))
	_who = ImageTexture.create_from_image(Image.create(Country.provinces.size() + 1, 1, false, Image.FORMAT_R8))
	hm.set_shader_parameter("who", _who)
	sheet.material = hm
	_holds.add_child(sheet)
	_ground.set_shader_parameter("holds", _holds.get_texture())
	var n := 24
	var side := Country.SPAN / n
	for k in [84, 42, 16, 7]:
		_levels.append(_square(k, side))
	for y in n:
		for x in n:
			var mi := MeshInstance3D.new()
			mi.mesh = _levels[3]
			mi.material_override = _ground
			var at := Vector2(x + 0.5, y + 0.5) * side + Vector2.ONE * Country.LO
			mi.position = Vector3(at.x, 0.0, at.y)
			world.add_child(mi)
			_pieces.append([mi, mi.position, 3])


func _detail() -> void:
	var eye := cam.position
	for p in _pieces:
		var d: float = eye.distance_to(p[1]) - 30.0
		var l := 0 if d < 95.0 else (1 if d < 260.0 else (2 if d < 800.0 else 3))
		if l != p[2]:
			p[2] = l
			p[0].mesh = _levels[l]


# ---------------------------------------------------------------- roads, railways, arrows

func _strip_node(kind: int) -> MeshInstance3D:
	var mat := _shader("campaign_ribbon")
	mat.set_shader_parameter("relief", Country.relief)
	mat.set_shader_parameter("kind", kind)
	mat.render_priority = kind
	_ribbons.append(mat)
	var mi := MeshInstance3D.new()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-40, -5, -40), Vector3(1300, 60, 1300))
	world.add_child(mi)
	return mi


## Lays one strip into the arrays: a line, half its width, its paint; with a head it ends in an arrow.
static func _strip(a: Dictionary, line: PackedVector2Array, half: float, col: Color, head := 0.0) -> void:
	if line.size() < 2:
		return
	var far := 0.0
	var total := 0.0
	for k in line.size() - 1:
		total += line[k].distance_to(line[k + 1])
	col = Color(col.srgb_to_linear(), col.a)
	if head > 0.0:  # a short way gets a small arrow
		half = minf(half, total * 0.05)
		head = minf(head, total * 0.38)
	var n: int = a.v.size()
	var put := func(p: Vector2, side: Vector2, along: float, w: float):
		for s in [-1.0, 1.0]:
			a.v.append(Vector3(p.x, 0.0, p.y))
			a.uv.append(Vector2(along, s))
			a.side.append(side * s * w)
			a.c.append(col)
	var point: Array = []
	for k in line.size():
		var d := (line[mini(k + 1, line.size() - 1)] - line[maxi(k - 1, 0)]).normalized()
		if k > 0:
			far += line[k].distance_to(line[k - 1])
		var w := half
		if head > 0.0:
			if far > total - head and k < line.size() - 1:
				continue
			w = half * lerpf(0.45, 1.0, clampf(far / maxf(total * 0.5, 0.01), 0.0, 1.0))
			if k == line.size() - 1:
				var neck := line[k] - d * head
				put.call(neck, d.orthogonal(), far - head, half)
				point = [neck, line[k], d.orthogonal() * half * 2.3]
				break
		put.call(line[k], d.orthogonal(), far, w)
	for k in (a.v.size() - n) / 2 - 1:
		var i: int = n + k * 2
		a.i.append_array([i, i + 1, i + 2, i + 1, i + 3, i + 2])
	if point.is_empty():
		return
	for s in [-1.0, 1.0]:  # the head: two halves that meet in the middle, each with its rim outside
		var i: int = a.v.size()
		for e in [[point[0], s, point[2] * s], [point[0], 0.0, Vector2.ZERO], [point[1], s, point[2] * s * 0.02], [point[1], 0.0, Vector2.ZERO]]:
			a.v.append(Vector3(e[0].x, 0.0, e[0].y))
			a.uv.append(Vector2(0.0, e[1]))
			a.side.append(e[2])
			a.c.append(col)
		a.i.append_array([i, i + 1, i + 2])


static func _arrays() -> Dictionary:
	return {"v": [], "uv": [], "side": [], "c": [], "i": []}


static func _mesh(a: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if a.v.is_empty():
		return mesh
	var r := []
	r.resize(Mesh.ARRAY_MAX)
	r[Mesh.ARRAY_VERTEX] = PackedVector3Array(a.v)
	r[Mesh.ARRAY_TEX_UV] = PackedVector2Array(a.uv)
	r[Mesh.ARRAY_TEX_UV2] = PackedVector2Array(a.side)
	r[Mesh.ARRAY_COLOR] = PackedColorArray(a.c)
	r[Mesh.ARRAY_INDEX] = PackedInt32Array(a.i)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, r)
	return mesh


## Corners rounded off, and never a stretch so long that it cuts through a hill.
static func smooth(line: PackedVector2Array, step := 4.0) -> PackedVector2Array:
	if line.size() < 2:
		return line
	var q := line
	for _n in 2:
		var r := PackedVector2Array([q[0]])
		for k in q.size() - 1:
			if q[k].distance_to(q[k + 1]) < 2.0:
				r.append((q[k] + q[k + 1]) * 0.5)
				continue
			r.append(q[k].lerp(q[k + 1], 0.25))
			r.append(q[k].lerp(q[k + 1], 0.75))
		r.append(q[-1])
		q = r
	var out := PackedVector2Array([q[0]])
	for k in range(1, q.size()):
		var d := out[-1].distance_to(q[k])
		if d < step * 0.5 and k < q.size() - 1:
			continue
		for j in range(1, ceili(d / step)):
			out.append(out[-1].move_toward(q[k], step))
		out.append(q[k])
	return out


func _lay_ways() -> void:
	var a := _arrays()
	for r in Country.roads:
		_strip(a, smooth(r.p, 3.0), 0.30 if r.main else 0.17, Color(0.34, 0.275, 0.195, 0.95 if r.main else 0.72))
	var node := _strip_node(0)
	node.mesh = _mesh(a)
	a = _arrays()
	for e in m.edges:
		_strip(a, smooth(e.line, 3.0), 0.36, Color(0.15, 0.13, 0.115, 1.0))
	node = _strip_node(1)
	node.mesh = _mesh(a)


## The marches and the attacks, drawn anew when an order is given or an hour has gone by.
func _ink_size() -> float:
	return clampf(_dist / 190.0, 0.7, 4.2)


func _draw_arrows() -> void:
	var march := _arrays()
	var strike := _arrays()
	_big = _ink_size()
	for i in m.units.size():
		var u = m.units[i]
		if u.team != m.side or u.men <= 0 or u.route.is_empty() or m.fight_of(i) != null:
			continue
		var on: bool = i in ink.chosen
		if not on and not (m.leads(i) and (u.hand or u.aim >= 0)):  # who only takes his place in the line draws no arrow
			continue
		var q := PackedVector2Array([u.p])
		q.append_array(u.route)
		if u.aim >= 0 and m.units[u.aim].men > 0:
			q[-1] = m.units[u.aim].p
		var col := Color(0.93, 0.62, 0.20, 0.98) if on else Color(Color(0.27, 0.44, 0.66) if m.side == 0 else Color(0.68, 0.14, 0.10), 0.62)
		_strip(strike if u.aim >= 0 else march, smooth(q), (1.3 if on else 0.9) * _big, col, (5.2 if on else 3.8) * _big)
	for f in m.fights:
		if not (shown(f.d) and f.a.any(func(i): return shown(i))):
			continue
		var foe: Vector2 = m.units[f.d].p
		for i in f.a:
			var p: Vector2 = m.units[i].p
			_strip(strike, smooth(PackedVector2Array([p, foe]), 3.0), 1.5 * _big, Color(Color(0.27, 0.44, 0.66) if m.units[i].team == 0 else Color(0.68, 0.14, 0.10), 0.96), 6.0 * _big)
	var lines := _arrays()
	var dashes := _arrays()
	_draw_plans(lines, dashes, march, strike)
	if ink.trail.size() > 1:
		if ink.mode == "line":
			_strip(lines, smooth(ink.trail), 2.0 * _big, Color(1.0, 0.78, 0.32, 1.0))
		elif ink.mode == "back":
			_strip(dashes, smooth(ink.trail), 1.6 * _big, Color(0.98, 0.90, 0.66, 1.0))
		else:
			_strip(march, smooth(ink.trail), (3.0 if ink.mode == "arrow" else 1.2) * _big, Color(0.95, 0.80, 0.45, 0.95), (11.0 if ink.mode == "arrow" else 5.0) * _big)
	_plans.mesh = _mesh(lines)
	_dashes.mesh = _mesh(dashes)
	var reach := _arrays()
	if ink.map_layer == "supply":
		var used := {}
		var net: Dictionary = m.rails(m.side)
		for n in net:
			var e: int = net[n][1]
			if e >= 0 and not used.has(e):
				used[e] = true
				_strip(reach, smooth(m.edges[e].line, 3.0), 0.55, Color(0.42, 0.78, 0.40, 0.9))
		var rings: Array = []  # as far as depot_of() in the rules lets the lorries go
		for n in m.points.size():
			if 0 in m.sites[n] and m.held(n) == m.side:
				rings.append([m.points[n], m.CARTS * (1.5 if 2 in m.sites[n] else 1.0) * lerpf(1.0, 0.65, clampf((m.wet - 35.0) / 50.0, 0.0, 1.0))])
		for e in rings:  # only the outline of them all
			var run := PackedVector2Array()
			for p in _ring(e[0], e[1], 240):
				if rings.any(func(o): return o != e and p.distance_to(o[0]) < o[1] - 0.5):
					_strip(reach, run, 0.7, Color(0.42, 0.78, 0.40, 0.8))
					run = PackedVector2Array()
				else:
					run.append(p)
			_strip(reach, run, 0.7, Color(0.42, 0.78, 0.40, 0.8))
	for s in m.scouts:
		if s.team == m.side:
			_strip(reach, _ring(s.p, 170.0), 0.5, Color(0.70, 0.84, 0.95, 0.75))
	_reach.mesh = _mesh(reach)
	_arrows.mesh = _mesh(march)
	_strikes.mesh = _mesh(strike)


## What our armies have been told: the stretch of front each holds, its arrows, the line behind it.
func _draw_plans(lines: Dictionary, dashes: Dictionary, march: Dictionary, strike: Dictionary) -> void:
	var ours := Color(0.27, 0.44, 0.66) if m.side == 0 else Color(0.68, 0.14, 0.10)
	for k in m.armies.size():
		var a: Dictionary = m.armies[k]
		if a.team != m.side or a.line.size() < 2 or ink.map_layer == "supply":
			continue
		var led: bool = a.led
		var on: bool = k == ink.army and led
		var col := Color(0.98, 0.68, 0.24, 0.98) if on else (Color(0.84, 0.62, 0.34, 0.75) if led else Color(0.72, 0.74, 0.74, 0.50))
		var line := PackedVector2Array()
		var n := maxi(2, int(Command.length(a.line) / 9.0))
		for j in n + 1:  # drawn a little behind the front itself
			var q := Command.along(a.line, Command.length(a.line) * (0.015 + 0.97 * j / n))
			var side_: Vector2 = q[1].orthogonal()
			if m.land[m.cell(q[0] + side_ * 24.0)] != m.side and m.land[m.cell(q[0] - side_ * 24.0)] == m.side or (m.land[m.cell(q[0] + side_ * 24.0)] == m.land[m.cell(q[0] - side_ * 24.0)] and side_.x * (1.0 if m.side == 0 else -1.0) > 0.0):
				side_ = -side_
			line.append(q[0] + (Vector2.ZERO if a.fixed else side_ * (3.0 + 1.25 * _big)))
		line = Command.tidy(line, 9.0)
		_strip(lines, smooth(line), (1.05 if on else 0.6) * _big, col)
		for e in [[line[0], line[0] - line[1]], [line[-1], line[-1] - line[-2]]]:  # where its stretch ends
			var d: Vector2 = e[1].orthogonal().normalized() * 7.0 * sqrt(_big)
			_strip(lines, PackedVector2Array([e[0] - d, e[0] + d]), 0.7 * _big, col)
		if a.back.size() > 1 and (led or a.plan == "back"):
			_strip(dashes, smooth(a.back), (1.3 if on else 0.9) * _big, Color(0.96, 0.88, 0.66, 0.95))
		for r in a.arrows:
			var way := smooth(r.line)
			var wide: float = (3.1 if on else (2.5 if led else 1.7)) * _big
			if a.plan == "attack":
				_strip(strike, way, wide, Color(Color(0.93, 0.56, 0.16) if led else ours, 0.95 if led else 0.72), wide * 3.6)
			else:
				_strip(march, way, wide, Color(0.60, 0.56, 0.46, 0.55) if led else Color(ours, 0.34), wide * 3.6)
				if led and a.prep > 8.0:  # it fills as the preparations go on
					_strip(lines, smooth(Command.part(r.line, 0.0, Command.length(r.line) * 0.86 * a.prep / 100.0)), wide * 0.42, Color(0.98, 0.66, 0.22, 0.9))
	for p in m.pockets:
		var there: Array = p.who.filter(func(i): return shown(i) and m.units[i].men > 0)
		if there.is_empty():
			continue
		var pts := PackedVector2Array()
		for i in there:
			pts.append_array(_ring(m.units[i].p, 40.0, 14))
		_strip(dashes, smooth(Geometry2D.convex_hull(pts)), 1.5 * _big, Color(0.95, 0.20, 0.12, 0.95) if p.team == m.side else Color(1.0, 0.80, 0.30, 0.95))


static func _ring(p: Vector2, r: float, n := 96) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in n + 1:
		out.append(p + Vector2.from_angle(TAU * k / n) * r)
	return out


## An engine and four wagons, steaming along between two hours.
func _run_trains(delta: float) -> void:
	if _engine == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_turned(st, Vector3(0, 0.24, 0), [[-0.16, 0.0], [-0.16, 0.13], [0.5, 0.13], [0.5, 0.0]], Color(0.05, 0.05, 0.055), 10)
		st.generate_normals()
		var boiler := st.commit()
		_engine = ArrayMesh.new()
		var b := SurfaceTool.new()
		b.begin(Mesh.PRIMITIVE_TRIANGLES)
		b.append_from(boiler, 0, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0.0, -0.1)))
		for e in [[0.30, 0.34, 0.30, 0.16, Color(0.05, 0.05, 0.055)], [0.27, 0.36, 0.20, 0.50, Color(0.07, 0.065, 0.06)], [0.28, 0.66, 0.30, 1.10, Color(0.17, 0.10, 0.07)], [0.28, 0.66, 0.30, 1.86, Color(0.14, 0.13, 0.09)], [0.28, 0.66, 0.30, 2.62, Color(0.17, 0.10, 0.07)]]:
			b.append_from(_house(e[1], e[0], e[2], 0.05, e[4], Color(0.09, 0.09, 0.09)), 0, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0.05, e[3])))
		b.append_from(_house(0.07, 0.07, 0.52, 0.0, Color(0.04, 0.04, 0.045), Color(0.04, 0.04, 0.045)), 0, Transform3D(Basis(), Vector3(0, 0, -0.5)))
		b.commit(_engine)
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.roughness = 0.8
		_engine.surface_set_material(0, mat)
	var live := {}
	var big := clampf(_dist / 70.0, 1.0, 5.5)
	for t in m.trains:
		if t.team != m.side:
			continue
		live[t.id] = true
		var now: Vector2 = m.train_at(t)
		if not _trains.has(t.id):
			var mi := MeshInstance3D.new()
			mi.mesh = _engine
			world.add_child(mi)
			_trains[t.id] = {"mi": mi, "p": now, "to": now, "yaw": 0.0}
		var e: Dictionary = _trains[t.id]
		var was: Vector2 = e.p
		e.p = (e.p as Vector2).lerp(now, 1.0 - exp(-delta * clampf(tempo, 0.8, 8.0) * 1.2))
		var go: Vector2 = now - was
		if go.length() > 0.05:
			e.yaw = lerp_angle(e.yaw, atan2(-go.x, -go.y), 1.0 - exp(-delta * 5.0))
		e.mi.visible = _dist < 620.0
		e.mi.transform = Transform3D(Basis(Vector3.UP, e.yaw).scaled(Vector3.ONE * big), Country.at(e.p, 0.1))
	for id in _trains.keys():
		if not live.has(id):
			_trains[id].mi.queue_free()
			_trains.erase(id)


# ---------------------------------------------------------------- towns

static func _house(w: float, d: float, h: float, roof: float, wall: Color, tiles: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad := func(a: Vector3, b: Vector3, c: Vector3, e: Vector3, col: Color):
		for q in [a, c, b, a, e, c]:
			st.set_color(col)
			st.add_vertex(q)
	var x := w * 0.5
	var z := d * 0.5
	var b := -0.4  # the foot goes into the ground: no hillside shows under a house
	quad.call(Vector3(-x, b, z), Vector3(-x, h, z), Vector3(x, h, z), Vector3(x, b, z), wall)
	quad.call(Vector3(x, b, -z), Vector3(x, h, -z), Vector3(-x, h, -z), Vector3(-x, b, -z), wall)
	quad.call(Vector3(x, b, z), Vector3(x, h, z), Vector3(x, h, -z), Vector3(x, b, -z), wall.darkened(0.12))
	quad.call(Vector3(-x, b, -z), Vector3(-x, h, -z), Vector3(-x, h, z), Vector3(-x, b, z), wall.darkened(0.12))
	for s in [-1.0, 1.0]:  # rows of windows
		for k in maxi(2, int(w / 0.16)):
			for f in maxi(1, int(h / 0.26)):
				var cx := lerpf(-x, x, (k + 0.5) / maxi(2, int(w / 0.16)))
				var y := 0.10 + f * 0.25
				var r := 0.030
				var zz: float = (z + 0.004) * s
				quad.call(Vector3(cx - r * s, y, zz), Vector3(cx - r * s, y + 0.10, zz), Vector3(cx + r * s, y + 0.10, zz), Vector3(cx + r * s, y, zz), Color(0.05, 0.05, 0.055))
	var o := 0.05
	var top := h + roof
	quad.call(Vector3(-x - o, h - 0.02, z + o), Vector3(-x - o, top, 0), Vector3(x + o, top, 0), Vector3(x + o, h - 0.02, z + o), tiles)
	quad.call(Vector3(x + o, h - 0.02, -z - o), Vector3(x + o, top, 0), Vector3(-x - o, top, 0), Vector3(-x - o, h - 0.02, -z - o), tiles.darkened(0.08))
	for s in [-1.0, 1.0]:
		var p := [Vector3(x * s, h, z * s), Vector3(x * s, top, 0), Vector3(x * s, h, -z * s)]
		for q in p:
			st.set_color(wall.darkened(0.05))
			st.add_vertex(q)
	quad.call(Vector3(x * 0.4, top - 0.06, 0.05), Vector3(x * 0.4, top + 0.10, 0.05), Vector3(x * 0.4 + 0.07, top + 0.10, 0.05), Vector3(x * 0.4 + 0.07, top - 0.06, 0.05), Color(0.20, 0.12, 0.09))
	st.generate_normals()
	return st.commit()


## Turned on a lathe: [height, radius] from the foot up.
static func _turned(st: SurfaceTool, at: Vector3, prof: Array, col: Color, sides := 10) -> void:
	for k in prof.size() - 1:
		for s in sides:
			var a0 := TAU * s / sides
			var a1 := TAU * (s + 1) / sides
			var q := [Vector3(cos(a0) * prof[k][1], prof[k][0], sin(a0) * prof[k][1]), Vector3(cos(a0) * prof[k + 1][1], prof[k + 1][0], sin(a0) * prof[k + 1][1]),
				Vector3(cos(a1) * prof[k + 1][1], prof[k + 1][0], sin(a1) * prof[k + 1][1]), Vector3(cos(a1) * prof[k][1], prof[k][0], sin(a1) * prof[k][1])]
			for j in [0, 2, 1, 0, 3, 2]:
				st.set_color(col)
				st.add_vertex(at + q[j])


static func _church() -> ArrayMesh:
	var mesh := _house(0.9, 0.62, 0.62, 0.22, Color(0.62, 0.60, 0.54), Color(0.16, 0.20, 0.18))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for e in [[Vector3(-0.62, 0, 0), 1.25, 0.17], [Vector3(0.12, 0.55, 0), 0.55, 0.16]]:
		var h: float = e[1]
		var r: float = e[2]
		_turned(st, e[0], [[-0.4, r], [h, r], [h, r * 0.8]], Color(0.66, 0.64, 0.58))
		_turned(st, e[0], [[h, r * 0.8], [h + r * 0.5, r * 1.25], [h + r * 1.1, r * 1.15], [h + r * 1.8, r * 0.42], [h + r * 2.9, 0.012], [h + r * 3.9, 0.008]], Color(0.13, 0.20, 0.17))
	st.generate_normals()
	return st.commit(mesh)


static func _works() -> ArrayMesh:
	var mesh := _house(1.5, 0.8, 0.55, 0.16, Color(0.30, 0.17, 0.125), Color(0.13, 0.125, 0.12))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 2:
		_turned(st, Vector3(-0.45 + k * 0.55, 0, -0.55), [[-0.4, 0.085], [1.9 - 0.35 * k, 0.055], [1.9 - 0.35 * k, 0.0]], Color(0.28, 0.15, 0.115), 9)
	st.generate_normals()
	return st.commit(mesh)


func _build_towns() -> void:
	_towns = Node3D.new()
	world.add_child(_towns)
	var kinds: Array = [
		_house(0.62, 0.40, 0.25, 0.24, Color(0.27, 0.21, 0.15), Color(0.255, 0.215, 0.14)),  # logs under thatch
		_house(0.66, 0.42, 0.27, 0.22, Color(0.56, 0.53, 0.46), Color(0.21, 0.175, 0.13)),  # whitewashed clay
		_house(0.95, 0.46, 0.60, 0.20, Color(0.47, 0.42, 0.33), Color(0.30, 0.135, 0.095)),  # plaster, two floors
		_house(1.35, 0.58, 1.00, 0.20, Color(0.41, 0.35, 0.27), Color(0.16, 0.155, 0.15)),  # blocks of flats
		_church(), _works()]
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var lots := {}
	var put := func(k: int, p: Vector2, turn: float, s: float):
		if Country.height(p) < 0.02:
			return
		var key := Vector3i(int(p.x / 110.0), int(p.y / 110.0), k)
		if not lots.has(key):
			lots[key] = []
		lots[key].append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3(s, s * rng.randf_range(0.88, 1.15), s)), Country.at(p)))
	for t in Country.towns:
		var size: int = t.size
		var turn := rng.randf() * PI
		var ax := Vector2.from_angle(turn)
		var r: float = [0.0, 2.4, 3.8, 6.4, 9.6][size]
		var lane := 1.15
		var g := ceili(r / lane)
		for y in range(-g, g + 1):
			for x in range(-g * 2, g * 2 + 1):
				var q := Vector2(x * 0.92, y * lane)
				var d := q.length() / r
				if d > 1.0 or rng.randf() < 0.16 + d * 0.55 or absf(q.x) < 0.34:  # one wide street across
					continue
				q += Vector2(rng.randf_range(-0.12, 0.12), rng.randf_range(-0.10, 0.10))
				var k := 0
				if size >= 3 and d < 0.52:
					k = 3 if rng.randf() < 0.62 else 2
				elif size >= 2 and d < 0.62:
					k = 2 if rng.randf() < 0.7 else 1
				else:
					k = 1 if t.p.y > 620.0 and rng.randf() < 0.75 or rng.randf() < 0.2 else 0
				put.call(k, t.p + ax * q.x + ax.orthogonal() * q.y, -turn + (PI if rng.randf() < 0.5 else 0.0), rng.randf_range(0.85, 1.12))
		for c in size:
			put.call(4, t.p + Vector2.from_angle(rng.randf() * TAU) * r * rng.randf_range(0.0, 0.45), -turn, 0.8 + 0.16 * size)
		for c in maxi(0, size - 2) * 2:
			put.call(5, t.p + Vector2.from_angle(rng.randf() * TAU) * r * rng.randf_range(0.75, 1.05), -turn, 1.0)
	for v in 1500:  # villages without a name, along the roads
		var road: Dictionary = Country.roads[rng.randi() % Country.roads.size()]
		var k := rng.randi_range(1, road.p.size() - 2) if road.p.size() > 3 else 1
		var a: Vector2 = road.p[k]
		var dir: Vector2 = (road.p[mini(k + 1, road.p.size() - 1)] - a).normalized()
		if _woods_at(a) > 0.45:
			continue
		for h in rng.randi_range(4, 11):
			var s := 1.0 if rng.randf() < 0.5 else -1.0
			put.call(1 if a.y > 620.0 else 0, a + dir * (h * 0.42) + dir.orthogonal() * s * rng.randf_range(0.62, 0.8), -dir.angle(), rng.randf_range(0.72, 0.92))
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.95
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for key in lots:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = kinds[key.z]
		mm.instance_count = lots[key].size()
		for i in lots[key].size():
			mm.set_instance_transform(i, lots[key][i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		mi.visibility_range_end = 560.0
		_towns.add_child(mi)


# ---------------------------------------------------------------- woods

func _woods_at(p: Vector2) -> float:
	if _woods == null:
		_woods = (load("res://assets/campaign/woods.png") as Texture2D).get_image()
		if _woods.is_compressed():
			_woods.decompress()
	var q := Vector2i((p - Vector2.ONE * Country.LO) / Country.SPAN * _woods.get_width()).clampi(0, _woods.get_width() - 1)
	return _woods.get_pixelv(q).r


func _plant() -> void:
	_tree_mat = _shader("campaign_trees")
	_tree_mat.set_shader_parameter("sheet", load("res://assets/campaign/trees.png"))
	_tree_quad = QuadMesh.new()


## Woods stand only round the camera: a few pieces are planted or cleared with each picture.
func _tend(budget: int) -> void:
	var on := _dist < 360.0
	_tree_mat.set_shader_parameter("grown", 1.0 - smoothstep(250.0, 355.0, _dist))
	var reach := minf(_dist * 1.25 + 50.0, 330.0)
	var mid := Vector2i((_look + Vector2(sin(_turn), -cos(_turn)) * _dist * 0.22) / PATCH)
	for key in _patches.keys():
		var far := Vector2(key - mid).length() * PATCH
		if not on or far > reach + PATCH * 2.5:
			if _patches[key] != null:
				_patches[key].queue_free()
			_patches.erase(key)
	if not on:
		return
	var r := ceili(reach / PATCH)
	for ring in r + 1:
		for y in range(-ring, ring + 1):
			for x in (range(-ring, ring + 1) if absi(y) == ring else [-ring, ring]):
				var key: Vector2i = mid + Vector2i(x, y)
				if _patches.has(key) or Vector2(x, y).length() * PATCH > reach:
					continue
				_patches[key] = _grow(key)
				if _patches[key] != null:
					budget -= 1
				if budget <= 0:
					return


func _grow(key: Vector2i) -> MultiMeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = key.x * 7919 + key.y * 104729
	var buf := PackedFloat32Array()
	var n := 0
	var gap := 1.02
	var base := Vector2(key) * PATCH
	var side := int(PATCH / gap)
	for y in side:
		for x in side:
			var p := base + Vector2(x + rng.randf(), y + rng.randf()) * gap
			var w := _woods_at(p)
			if w < 0.30 + rng.randf() * 0.34:
				if rng.randf() > 0.006:  # a tree by itself here and there
					continue
			var h := Country.height(p)
			if h < 0.03:
				continue
			var s := rng.randf_range(1.25, 2.0)
			var north := 1.0 - clampf((p.y - 250.0) / 620.0, 0.0, 1.0)
			var dark := rng.randf() < lerpf(0.22, 0.80, maxf(north, clampf(h / 9.0, 0.0, 1.0)))
			var kind := (0.0 if rng.randf() < 0.6 else 1.0) if dark else (2.0 if rng.randf() < 0.45 else 3.0)
			buf.append_array([s, 0.0, 0.0, p.x, 0.0, s, 0.0, h, 0.0, 0.0, s, p.y, kind, rng.randf_range(0.62, 1.0), 0.0, 0.0])
			n += 1
	if n == 0:
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _tree_quad
	mm.instance_count = n
	mm.buffer = buf
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _tree_mat
	mi.custom_aabb = AABB(Vector3(base.x - 2, -2, base.y - 2), Vector3(PATCH + 4, 45, PATCH + 4))
	world.add_child(mi)
	return mi


# ---------------------------------------------------------------- every picture

func _process(delta: float) -> void:
	if m == null or not is_visible_in_tree():
		return
	var ease_ := 1.0 - exp(-delta * 8.0) if delta > 0.0 else 1.0
	_look = _look.lerp(centre, ease_)
	_dist = lerpf(_dist, dist, ease_)
	_turn = lerp_angle(_turn, yaw, ease_)
	_aim()
	_detail()
	_tend(5 if delta > 0.0 else 400)
	# The hour. Run fast, the nights would flicker: the light then keeps to the day.
	var show := clampf(1.25 - tempo * 0.11, 0.0, 1.0)
	var h: float = m.stamp().hour + _part
	var want := lerpf(12.5, h, 1.0 if show > 0.8 else show * 0.5) if not (h > 21.0 or h < 4.0) or show > 0.8 else lerpf(19.0 if h > 12.0 else 5.5, h, 0.0)
	var gap := fposmod(want - day + 12.0, 24.0) - 12.0
	day = fposmod(day + gap * (1.0 - exp(-delta * 3.0) if delta > 0.0 else 1.0), 24.0)
	var s := _shine(day)
	_sun.rotation = Vector3(deg_to_rad(-s[0]), deg_to_rad(s[1]), 0.0)
	_sun.light_color = s[2]
	_sun.light_energy = s[3]
	_sun.directional_shadow_max_distance = _dist * 2.4 + 60.0
	_env.ambient_light_color = s[4]
	_env.ambient_light_energy = s[5]
	_env.background_color = s[6]
	_env.fog_light_color = s[6]
	_env.fog_light_energy = 1.0
	_env.fog_density = 1.0
	_env.fog_depth_begin = _dist * 1.25
	_env.fog_depth_end = _dist * 5.0 + 260.0
	_env.fog_depth_curve = 1.6
	# The weather
	var cloud: float = [0.16, 0.52, 0.86, 0.95][clampi(int(m.sky), 0, 3)]
	_cloudy = lerpf(_cloudy, cloud, 1.0 - exp(-delta * 0.9) if delta > 0.0 else 1.0)
	_mud = lerpf(_mud, clampf(m.wet / 100.0, 0.0, 1.0), 1.0 - exp(-delta) if delta > 0.0 else 1.0)
	_drift += Vector2(3.2, 1.1) * delta * (1.0 + minf(tempo, 4.0) * 0.5)
	for mat in [_ground, _cloud_mat]:
		mat.set_shader_parameter("drift", _drift)
		mat.set_shader_parameter("cloudy", _cloudy)
	var glow: float = lerpf(0.86, 0.10, _night)
	_cloud_mat.set_shader_parameter("lit", Vector3(s[2].r, s[2].g, s[2].b).lerp(Vector3(0.8, 0.85, 0.92), 0.55) * glow * lerpf(1.0, 0.72, _cloudy))
	_cloud_mat.set_shader_parameter("seen", smoothstep(190.0, 420.0, _dist) * lerpf(0.72, 0.40, smoothstep(420.0, 1100.0, _dist)))
	_ground.set_shader_parameter("far", _dist)
	_ground.set_shader_parameter("mud", _mud)
	_ground.set_shader_parameter("haze", Vector3(s[6].srgb_to_linear().r, s[6].srgb_to_linear().g, s[6].srgb_to_linear().b))
	_ground.set_shader_parameter("politics", lerpf(0.30, 1.0, smoothstep(160.0, 900.0, _dist)))
	_ground.set_shader_parameter("pointed", pointed)
	_ground.set_shader_parameter("picked", _picked())
	_ground.set_shader_parameter("layer", {"supply": 1, "weather": 2, "paper": 3}.get(ink.map_layer, 0))
	for mat in _ribbons:
		var kind: int = mat.get_shader_parameter("kind")
		mat.set_shader_parameter("wide", {0: clampf(_dist / 190.0, 1.0, 3.0), 1: maxf(1.0, _dist / 230.0), 4: maxf(1.0, _dist / 260.0)}.get(kind, 1.0))
		if kind == 0:
			mat.set_shader_parameter("fade", 1.0 - smoothstep(380.0, 760.0, _dist) * 0.85)
		if kind == 1:
			mat.set_shader_parameter("fade", lerpf(1.0, 0.62, smoothstep(350.0, 900.0, _dist)))
	if _stale:
		_stale = false
		_colour()
	if _redraw or absf(_ink_size() / _big - 1.0) > 0.12:
		_redraw = false
		_draw_arrows()
	_run_trains(delta)
	_rain.material.set_shader_parameter("hard", smoothstep(0.55, 0.95, _cloudy) if m.sky >= 2 else 0.0)
	_rain.material.set_shader_parameter("size", lerpf(0.8, 2.2, smoothstep(60.0, 900.0, _dist)))
	_rain.visible = m.sky >= 2
	_hear(delta)


var _part := 0.0  # of the hour that has gone by


func _picked() -> int:
	if ink.focus >= 0:
		return Country.province(m.points[ink.focus])
	return 0


func _aim() -> void:
	var t := clampf(inverse_lerp(log(NEAR), log(FAR), log(maxf(_dist, 1.0))), 0.0, 1.0)
	var pitch := deg_to_rad(lerpf(37.0, 78.0, pow(t, 0.72)))
	var back := Vector3(sin(_turn) * cos(pitch), sin(pitch), cos(_turn) * cos(pitch))
	var at := Country.at(_look.clamp(Vector2(-15, -15), Vector2(1185, 1185)))
	at.y *= 0.85
	cam.position = at + back * _dist
	cam.look_at(at)
	var wide := size.x / maxf(size.y, 1.0)
	cam.h_offset = margin * 0.5 * _dist * tan(deg_to_rad(FOV * 0.5)) * 2.0 * wide
	cam.near = maxf(0.5, _dist * 0.04)
	cam.far = _dist * 6.0 + 600.0


func _colour() -> void:
	_owner = Country.owners(m)
	var b := _owner.duplicate()
	for i in b.size():
		b[i] = 255 if b[i] == 1 else 0
	_who.update(Image.create_from_data(b.size(), 1, false, Image.FORMAT_R8, b))
	_holds.render_target_update_mode = SubViewport.UPDATE_ONCE


# ---------------------------------------------------------------- what the front sounds like

func _listen() -> void:
	_bed = _loop("bed_front_01")
	_wind = _loop("bed_wind_high_01")
	_wet_bed = _loop("bed_rain_01")
	for k in 3:
		var p := AudioStreamPlayer.new()
		p.bus = "Ambient"
		add_child(p)
		_guns.append(p)


func _loop(what: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = "Ambient"
	var st: AudioStreamOggVorbis = load("res://assets/audio/ambience/%s.ogg" % what)
	st.loop = true
	p.stream = st
	p.volume_db = -60.0
	add_child(p)
	p.play()
	return p


## The front is heard from where the camera is: the guns where they fight, the wind from high up.
func _hear(delta: float) -> void:
	var near := INF
	var loud: Vector2
	for f in m.fights:
		var d: float = m.units[f.d].p.distance_to(_look)
		if d < near:
			near = d
			loud = m.units[f.d].p
	var close := (1.0 - smoothstep(30.0, 320.0, near)) * (1.0 - smoothstep(200.0, 900.0, _dist)) if near < INF else 0.0
	var k := 1.0 - exp(-delta * 1.5)
	_bed.volume_db = lerpf(_bed.volume_db, linear_to_db(maxf(close * 0.55, 0.001)), k)
	_wind.volume_db = lerpf(_wind.volume_db, linear_to_db(0.05 + 0.16 * smoothstep(150.0, 1000.0, _dist)), k)
	_wet_bed.volume_db = lerpf(_wet_bed.volume_db, linear_to_db((0.28 if m.sky >= 2 else 0.0) * lerpf(1.0, 0.45, smoothstep(100.0, 900.0, _dist)) + 0.001), k)
	_next_gun -= delta
	if _next_gun <= 0.0 and close > 0.05:
		_next_gun = randf_range(0.8, 3.6) / (0.4 + close)
		tokens.flash(loud)
		for p in _guns:
			if not p.playing:
				p.stream = load("res://assets/audio/ambience/%s.ogg" % ["far_gun_01", "far_gun_02", "far_gun_03", "far_blast_01", "far_blast_02"].pick_random())
				p.pitch_scale = randf_range(0.86, 1.06)
				p.volume_db = linear_to_db(0.10 + 0.55 * close)
				p.play()
				break


# ---------------------------------------------------------------- what operation.gd asks of it

func refresh(chosen: Array) -> void:
	ink.chosen = chosen
	_redraw = true
	if tokens != null:
		tokens.refresh()


func redraw() -> void:
	_redraw = true


func recolour(_now := false) -> void:
	_stale = true


func place(t: float) -> void:
	_part = clampf(t, 0.0, 1.0) if tempo > 0.0 else 0.0
	if tokens != null:
		tokens.part = t


func clear() -> void:
	if tokens != null:
		tokens.clear()


func shown(i: int) -> bool:
	return m.known(i, m.side)


func show_ghosts(list: Array) -> void:
	tokens.ghosts = list


## The place on the map under a point of the screen, hills and all.
func under(screen: Vector2) -> Vector2:
	var from := cam.project_ray_origin(screen)
	var dir := cam.project_ray_normal(screen)
	if dir.y > -0.01:
		return Vector2(-9999.0, 0.0)
	var y := 0.0
	var p := Vector2.ZERO
	for _n in 6:
		var q := from + dir * ((y - from.y) / dir.y)
		p = Vector2(q.x, q.z)
		y = lerpf(y, Country.ground(p), 0.8)
	return p


func unit_at(screen: Vector2) -> int:
	return tokens.at(screen)


func city_at(screen: Vector2) -> int:
	var best := -1
	var near := 26.0 * size.y / 900.0
	for n in m.points.size():
		var d := on_screen(m.points[n]).distance_to(screen)
		if d < near:
			near = d
			best = n
	return best


func on_screen(p: Vector2) -> Vector2:
	var q := Country.at(p)
	return cam.unproject_position(q) if not cam.is_position_behind(q) else Vector2(-9999, -9999)


func drag(from: Vector2, to: Vector2) -> void:
	centre += (under(from) - under(to)).limit_length(_dist)
	_hold()
	_look = centre


func zoom_by(k: float, screen: Vector2) -> void:
	var p := under(screen)
	var before := dist
	dist = clampf(dist * k, NEAR, FAR)
	if p.x > -999.0:
		centre = p + (centre - p) * dist / before
	_hold()


func pan(go: Vector2) -> void:
	centre += go.rotated(yaw) * dist
	_hold()


func _hold() -> void:
	var slack := lerpf(590.0, 130.0, smoothstep(150.0, FAR, dist))
	centre = centre.clamp(MID - Vector2.ONE * slack, MID + Vector2.ONE * slack)


func show_all() -> void:
	centre = MID
	dist = FAR
	yaw = 0.0


func go_to(p: Vector2, close := false) -> void:
	centre = p
	if close:
		dist = minf(dist, 230.0)
	_hold()
