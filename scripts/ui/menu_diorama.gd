class_name MenuDiorama
extends Node3D
## The picture behind the main menu: a road along a crest, the company marching over it against the
## sky (MenuColumn), and beside the road a halt where the orders are given: MenuCrew are the men there,
## MenuTable the map table. The camera begins low in the grass and rises until the whole halt is seen
## (descend): what stands there is the menu (MenuSpots). An option under the mouse is lit and its men look
## up (notice); taken, it answers (answer) and the camera goes to it (go_to). Every start is drawn anew (_draw_opening): the hour and the weather,
## what is on the road (MenuTraffic) and where the camera stands; nothing of the last start comes twice running.
## No trench, no ring of sandbags, no mast: that picture belongs to another game.

const BodyMesh := preload("res://scripts/units/body_mesh.gd")
enum {EVENING, NIGHT, DAWN, RAIN, FIRES}
## Sky (top, horizon, glow round the sun, cloud), how much cloud, stars; sun colour, energy and height;
## ambient colour and energy; fog colour, start and end; lantern, lamp over the table, fill in the
## shadows, exposure, haze in the air (what makes the beams).
const HOURS := [
	{"top": Color(0.13, 0.19, 0.30), "hor": Color(0.58, 0.42, 0.32), "glow": Color(1.0, 0.60, 0.32), "cloud": Color(0.16, 0.14, 0.17), "cover": 0.54, "stars": 0.0,
		"sun": Color(1.0, 0.70, 0.44), "sun_e": 2.4, "sun_h": -11.0, "amb": Color(0.40, 0.46, 0.60), "amb_e": 0.85,
		"fog": Color(0.42, 0.33, 0.27), "fog0": 16.0, "fog1": 80.0, "lantern": 1.2, "lamp": 0.75, "fill": 0.70, "exp": 1.06, "haze": 0.016},
	{"top": Color(0.012, 0.018, 0.040), "hor": Color(0.045, 0.060, 0.105), "glow": Color(0.30, 0.38, 0.55), "cloud": Color(0.018, 0.022, 0.036), "cover": 0.46, "stars": 1.0,
		"sun": Color(0.46, 0.60, 1.0), "sun_e": 1.7, "sun_h": -34.0, "amb": Color(0.24, 0.31, 0.48), "amb_e": 2.6,
		"fog": Color(0.030, 0.042, 0.075), "fog0": 16.0, "fog1": 70.0, "lantern": 1.9, "lamp": 1.05, "fill": 0.55, "exp": 1.12, "haze": 0.020},
	{"top": Color(0.30, 0.38, 0.48), "hor": Color(0.66, 0.58, 0.52), "glow": Color(0.95, 0.68, 0.48), "cloud": Color(0.34, 0.36, 0.41), "cover": 0.60, "stars": 0.0,
		"sun": Color(1.0, 0.80, 0.62), "sun_e": 1.5, "sun_h": -9.0, "amb": Color(0.52, 0.60, 0.70), "amb_e": 0.80,
		"fog": Color(0.50, 0.52, 0.55), "fog0": 9.0, "fog1": 48.0, "lantern": 1.05, "lamp": 0.65, "fill": 0.55, "exp": 1.02, "haze": 0.030},
	{"top": Color(0.15, 0.17, 0.20), "hor": Color(0.34, 0.36, 0.38), "glow": Color(0.44, 0.45, 0.46), "cloud": Color(0.11, 0.12, 0.14), "cover": 0.86, "stars": 0.0,
		"sun": Color(0.74, 0.80, 0.90), "sun_e": 1.1, "sun_h": -30.0, "amb": Color(0.46, 0.51, 0.58), "amb_e": 1.6,
		"fog": Color(0.27, 0.29, 0.31), "fog0": 8.0, "fog1": 52.0, "lantern": 1.5, "lamp": 0.85, "fill": 0.80, "exp": 1.12, "haze": 0.026},
	{"top": Color(0.020, 0.018, 0.028), "hor": Color(0.30, 0.125, 0.055), "glow": Color(0.74, 0.32, 0.12), "cloud": Color(0.030, 0.022, 0.026), "cover": 0.60, "stars": 0.25,
		"sun": Color(1.0, 0.42, 0.16), "sun_e": 1.25, "sun_h": -8.0, "amb": Color(0.42, 0.35, 0.40), "amb_e": 1.7,
		"fog": Color(0.15, 0.060, 0.030), "fog0": 14.0, "fog1": 70.0, "lantern": 1.8, "lamp": 1.0, "fill": 0.55, "exp": 1.10, "haze": 0.022},
]


## --- ONDE TROCAR A VEGETAÇÃO POR ASSET EXTERNO (.glb OU .png) ---
## 1) Se você colocar um modelo 3D de capim seco aqui, ele será instanciado automaticamente:
@export_file("*.glb", "*.gltf") var external_grass_glb := "res://assets/models/foliage/grass_dry.glb"
## 2) Ou, se preferir apenas trocar a textura alpha-cutout dos grass cards, cole o PNG aqui:
@export_file("*.png", "*.webp") var external_grass_texture := "res://assets/textures/grass_dry_cards.png"
## ----------------------------------------------------------------

const POST_AT := Vector2(0.6, 0.2)  # the trodden yard of the halt
const POST_R := 3.0
const POST_Y := -0.76  # the men and the table are built for this floor
const ROAD_HALF := 2.5  # half the road's width
const SHELTER_AT := Vector2(3.15, -1.75)  # canvas between two poles and the cart

## The camera: low beside the road, and at the table.
## Where a start may begin: eye, look, angle of view, how far the eye travels meanwhile, how high it
## rises on the way to the view of the whole halt.
const HALT := Vector3(-7.2, -2.6, -2.1)  # the tank at rest: x, z, heading
const SHOTS := [
	[Vector3(-4.3, 0.12, 7.3), Vector3(-1.15, 1.42, -1.0), 36.0, Vector3(0.5, 0.05, -0.3), 0.35],  # low in the grass
	[Vector3(-12.9, 0.62, -5.4), Vector3(-2.0, 1.15, -7.4), 40.0, Vector3(0.9, 0.0, 0.0), 1.3],  # beside the road
	[Vector3(-1.7, 0.42, 2.5), Vector3(0.45, 0.62, -1.6), 40.0, Vector3(0.5, 0.0, 0.1), 0.15],  # among the men at the table
	[Vector3(-11.6, 0.30, 5.4), Vector3(-5.0, 1.35, -3.0), 42.0, Vector3(0.7, 0.12, 0.2), 0.9],  # before the halted tank
	[Vector3(-2.2, 4.3, 9.6), Vector3(0.0, 0.6, -4.2), 38.0, Vector3(0.0, -0.7, -0.6), 0.0],  # from above
	[Vector3(9.4, 0.35, 5.0), Vector3(1.2, 1.35, -3.0), 38.0, Vector3(-0.8, 0.0, 0.0), 0.6],  # from the other end
	[Vector3(2.75, 0.42, 1.75), Vector3(3.10, 0.80, -1.1), 42.0, Vector3(0.22, 0.05, 0.0), 0.35],  # the two with one cigarette
	[Vector3(-7.9, 0.75, 2.7), Vector3(-7.45, 1.40, -1.6), 44.0, Vector3(0.4, 0.08, 0.0), 0.7],  # the crew on their tank
	[Vector3(-0.9, 0.55, -2.6), Vector3(0.55, 1.05, -6.6), 42.0, Vector3(0.35, 0.05, 0.0), 0.5],  # the one who fell out of the march
]
const TRAFFIC := ["", "tanks", "light", "lorries", "scouts"]
const MEMORY := "user://menu_opening.cfg"
const DESCENT := 2.9  # seconds
const TRIP := 1.55  # seconds from one place to the next
## The whole halt, from a little hill: eye, look, angle of view.
const OVER := [Vector3(-1.1, 1.75, 10.1), Vector3(-1.45, 0.80, -3.2), 44.0]
## Every page of the menu is a place: where the eye is, what it looks at, angle of view, how far to the
## left of the picture that stands (0 the middle, 1 the edge: the plates take the right side), metres in focus behind it.
const PLACES := {
	"campaign": [Vector3(0.36, 1.25, 1.15), Vector3(0.34, 0.0, 0.52), 40.0, 0.0, 1.0],
	"skirmish": [Vector3(-3.5, 1.15, 4.6), Vector3(-6.5, 1.15, -2.2), 44.0, 0.70, 7.0],
	"new": [Vector3(-0.75, 0.80, -1.75), Vector3(-2.75, 0.95, -4.7), 46.0, 0.66, 5.0],
	"watch": [Vector3(8.9, 0.80, -2.9), Vector3(6.3, 0.85, -3.6), 44.0, 0.70, 6.0],
	"sandbox": [Vector3(3.2, 0.35, 2.2), Vector3(3.55, 0.25, -1.1), 46.0, 0.66, 3.0],
	"options": [Vector3(-1.05, 0.15, 3.7), Vector3(-2.3, -0.06, 1.62), 44.0, 0.52, 4.0],
	"wiki": [Vector3(-1.4, 0.55, 2.7), Vector3(0.3, 0.55, -0.1), 46.0, 0.50, 3.0],
	"dev": [Vector3(2.4, 0.75, 2.9), Vector3(1.0, 0.45, 0.0), 46.0, 0.50, 3.0],
	"credits": [Vector3(-0.9, 0.65, -2.3), Vector3(0.9, 0.85, -5.7), 44.0, 0.50, 6.0],
	"patch_notes": [Vector3(-3.6, 0.95, -0.4), Vector3(-3.2, 1.05, -5.2), 44.0, 0.50, 7.0],
}
const LANTERN_AT := Vector3(-0.045, 0.0, -0.47)  # from the table's middle

var hour := EVENING
var shot := 0
var road := ""  # what drives by
var traffic: MenuTraffic
var table: MenuTable
var crew: MenuCrew
var column: MenuColumn
var _cam: Camera3D
var _attr: CameraAttributesPractical
var _lantern: OmniLight3D
var _lantern_b: OmniLight3D
var _lamp: SpotLight3D
var _horizon_flash: OmniLight3D
var _flag_rig: FlagPoleRig
var _t := 0.0
var _down := 0.0  # 0 low beside the road, 1 at the table
var _down_to := 0.0
var _parallax := Vector2.ZERO
var _flash_life := 0.0
var _place := ""  # the page the camera is at
var _from: Array = []  # where the trip began: eye, look, fov
var _trip := 1.0
var _now: Array = []
var _flame: MeshInstance3D

signal arrived  # the whole halt is in the picture

var _lantern_prop: Node3D
var _noticed := ""
var _glow := {}  # how much each option is lit
var _spot_light: SpotLight3D
var _lean := Vector3.ZERO  # the eye goes a little towards what the mouse is on
var _set_dial: OmniLight3D  # of the signaller's set


## The grand campaign has a world of its own: while it is open nothing of this one is drawn or moves.
func rest(on: bool) -> void:
	visible = not on
	process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	get_viewport().disable_3d = on


## The camera goes to the place that belongs to this page ("home" = the whole table).
func go_to(page: String, at_once := false) -> void:
	if page == _place or (not PLACES.has(page) and not PLACES.has(_place)):
		return
	_place = page
	_from = _now.duplicate() if not _now.is_empty() else _goal()
	_trip = 1.0 if at_once else 0.0


func _goal() -> Array:
	if not PLACES.has(_place):
		return [OVER[0] + _lean * 0.55, OVER[1] + _lean, OVER[2] - 2.0 * minf(_lean.length(), 1.0), 0.0, 30.0]
	return PLACES[_place]


## Where each option stands: the points its tag hangs on and that belong to it ([0] carries the tag).
func spot(id: String) -> Array:
	match id:
		"campaign":
			return [crew.head("officer"), crew.head("nco"), crew.head("tanker"), MenuTable.AT + Vector3(-0.9, -0.5, 0.6), MenuTable.AT + Vector3(0.9, -0.5, 0.6)]
		"skirmish":
			var t := Vector3(HALT.x, _ground_height(HALT.x, HALT.y), HALT.y)
			return [t + Vector3(0.3, 2.5, 0.0), t + Vector3(-2.7, 0.2, 0.9), t + Vector3(2.5, 0.2, 0.9), t + Vector3(0.0, 2.2, 0.0)]
		"new":
			var post := Vector3(-3.3, 0.0, _road_z(-3.3) + ROAD_HALF + 0.75)
			post.y = _ground_height(post.x, post.z)
			return [post + Vector3(0.0, 2.3, 0.0), crew.head("guide"), crew.head("guide") - Vector3(0.0, 1.6, 0.0), post + Vector3(-1.0, 1.5, 0.0), post + Vector3(1.0, 1.9, 0.0)]
		"watch":
			return [crew.head("lookout"), crew.head("lookout") + Vector3(-0.35, -1.6, 0.0), crew.head("lookout") + Vector3(0.35, 0.1, 0.0)]
		"sandbox":
			var y := POST_Y
			return [Vector3(3.3, y + 1.85, -0.75), Vector3(1.9, y + 0.1, -0.9), Vector3(4.9, y + 1.85, -0.8)]
		"options":
			return [crew.head("signaller"), crew.head("signaller") + Vector3(-0.35, -1.0, 0.0), crew.head("signaller") + Vector3(0.95, -0.9, 0.2)]
	return []


## The mouse is on this option ("" = on none).
func notice(id: String) -> void:
	_noticed = id
	crew.heed = id
	traffic.heed = id == "skirmish"


## It was taken ("" = back at the whole halt).
func answer(id: String) -> void:
	crew.answer(id)
	traffic.wake(id == "skirmish")


func travelling() -> bool:
	return _trip < 1.0


## From the grass to the whole halt, or back. at_once: without the way there.
func descend(to_table: bool, at_once := false) -> void:
	_down_to = 1.0 if to_table else 0.0
	if at_once:
		_down = _down_to


func at_table() -> bool:
	return _down >= 1.0


## A gun far away: its flash over the horizon (MenuSound lets the thunder follow).
func flash() -> void:
	_flash_life = 0.3


func _ready() -> void:
	_draw_opening()
	_setup_env_and_lights()
	_build_ground()
	_build_roadside()
	_build_shelter()
	_build_command_post_interior()
	crew = MenuCrew.new()
	add_child(crew)
	crew.setup(_is_german_side(), _ground_height)
	column = MenuColumn.new()
	add_child(column)
	column.verges = road != ""
	column.setup(_is_german_side(), _ground_height, _road_z)
	traffic = MenuTraffic.new()
	add_child(traffic)
	var h: Dictionary = HOURS[hour]
	var tone := (h["hor"] as Color).lerp(h["glow"], 0.25)
	tone.a = 0.0 if hour == RAIN else 1.0
	traffic.setup(_is_german_side(), _ground_height, _road_z, road, HALT, tone)
	var seat: Array = traffic.seat(OVER[0])
	if not seat.is_empty():
		crew.man_tank(seat[0], seat[1])
	if hour == RAIN:
		_build_rain()
	_build_grass_and_trees()
	_build_living_atmosphere()
	_setup_camera()


## The next start: any but the last hour, the last road and the last place of the camera.
func _draw_opening() -> void:
	var cfg := ConfigFile.new()
	cfg.load(MEMORY)
	hour = _other(HOURS.size(), int(cfg.get_value("last", "hour", -1)))
	shot = _other(SHOTS.size(), int(cfg.get_value("last", "shot", -1)))
	var r := _other(TRAFFIC.size(), int(cfg.get_value("last", "road", -1)))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--menu-hour="):
			hour = clampi(int(a.get_slice("=", 1)), 0, HOURS.size() - 1)
		elif a.begins_with("--menu-place="):
			shot = clampi(int(a.get_slice("=", 1)), 0, SHOTS.size() - 1)
		elif a.begins_with("--menu-road="):
			r = clampi(int(a.get_slice("=", 1)), 0, TRAFFIC.size() - 1)
	road = TRAFFIC[r]
	cfg.set_value("last", "hour", hour)
	cfg.set_value("last", "shot", shot)
	cfg.set_value("last", "road", r)
	cfg.save(MEMORY)


static func _other(n: int, last: int) -> int:
	var i := randi() % n
	return i if i != last else (i + 1 + randi() % (n - 1)) % n


## A steady rain over the halt; the canvas keeps it off the crates.
func _build_rain() -> void:
	var p := CPUParticles3D.new()
	p.position = Vector3(0.0, 6.5, 0.0)
	p.amount = 1800 if int(Settings.video.get("quality", 1)) > 0 else 700
	p.lifetime = 0.85
	p.preprocess = 1.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(13.0, 0.6, 11.0)
	p.direction = Vector3(0.12, -1.0, 0.03)
	p.spread = 1.5
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 9.5
	p.initial_velocity_max = 11.5
	p.particle_flag_align_y = true
	var q := QuadMesh.new()
	q.size = Vector2(0.006, 0.34)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	mat.albedo_color = Color(0.72, 0.78, 0.86, 0.26)
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 0.6
	mat.distance_fade_max_distance = 2.2
	q.material = mat
	p.mesh = q
	add_child(p)
	for m in crew.find_children("*", "", true, false) + column.find_children("*", "", true, false):
		if m.has_method("set_env"):
			m.set_env(0.45, 0.9, 0.0)


func _setup_env_and_lights() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	var h: Dictionary = HOURS[hour]
	var own := ShaderMaterial.new()
	own.shader = load("res://assets/shaders/menu_sky.gdshader")
	for k in [["top", "top"], ["horizon", "hor"], ["glow", "glow"], ["cloud_dark", "cloud"], ["cover", "cover"], ["stars", "stars"]]:
		own.set_shader_parameter(k[0], h[k[1]])
	sky.sky_material = own
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.sky = sky

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	# Low grazing golden-hour sun casting long cool shadows (centralized via EnvironmentController)
	var sun := DirectionalLight3D.new()
	add_child(sun)
	EnvironmentController.apply_menu(env, sm, sun)
	sun.light_color = h["sun"]
	sun.light_energy = h["sun_e"]
	sun.rotation_degrees = Vector3(h["sun_h"], 154.0, 0.0)  # behind the men, so that their edges catch it
	sun.directional_shadow_max_distance = 32.0
	sun.light_angular_distance = 0.6
	sun.light_specular = 0.12
	sun.light_volumetric_fog_energy = 1.3
	env.ambient_light_color = h["amb"]
	env.ambient_light_energy = h["amb_e"]
	env.ambient_light_sky_contribution = 0.3
	BodyMesh.set_fill_light((h["amb"] as Color).lerp((h["top"] as Color).lerp(h["hor"], 0.4), 0.3), h["amb_e"])
	env.fog_light_color = h["fog"]
	env.fog_depth_begin = h["fog0"]
	env.fog_depth_end = h["fog1"]
	env.fog_sky_affect = 0.0
	env.tonemap_exposure = h["exp"]
	env.volumetric_fog_enabled = int(Settings.video.get("quality", 1)) > 0
	env.volumetric_fog_density = h["haze"]
	env.volumetric_fog_albedo = Color(0.86, 0.80, 0.72)
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_length = 26.0
	env.volumetric_fog_ambient_inject = 0.05
	env.volumetric_fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_hdr_threshold = 1.05
	env.glow_intensity = 0.55
	env.glow_hdr_luminance_cap = 3.0  # wet steel against the sun must not turn into a second sun
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.ssil_enabled = int(Settings.video.get("quality", 1)) > 0
	env.ssil_intensity = 0.8
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 0.90

	# The lantern on the table
	_lantern = OmniLight3D.new()
	_lantern.light_color = Color(1.0, 0.58, 0.22)
	_lantern.light_energy = h["lantern"]
	_lantern.omni_range = 5.0
	_lantern.omni_attenuation = 1.35
	_lantern.shadow_enabled = true
	_lantern.shadow_bias = 0.02
	_lantern.light_size = 0.02
	_lantern.light_volumetric_fog_energy = 0.7
	_lantern.position = MenuTable.AT + LANTERN_AT + Vector3(0.0, 0.135, 0.0)
	add_child(_lantern)

	# A lamp on the post beside the table, so that the papers can be read at any hour.
	_lamp = SpotLight3D.new()
	_lamp.light_color = Color(1.0, 0.80, 0.56)
	_lamp.light_energy = h["lamp"]
	_lamp.spot_range = 4.5
	_lamp.spot_angle = 52.0
	_lamp.spot_angle_attenuation = 0.6
	_lamp.spot_attenuation = 0.8
	_lamp.shadow_enabled = true
	_lamp.position = MenuTable.AT + Vector3(-0.75, 1.75, -0.55)
	add_child(_lamp)
	_lamp.look_at_from_position(_lamp.position, MenuTable.AT + Vector3(0.12, 0.0, 0.08), Vector3.UP)

	# Over the campaign map: a hooded lamp, so that every block can be read at any hour.

	# The light of the sky from the side of the viewer, so that faces do not go black
	var cool_fill := OmniLight3D.new()
	cool_fill.light_color = Color(0.46, 0.60, 0.84)
	cool_fill.light_energy = h["fill"]
	cool_fill.omni_range = 6.5  # not as far as the column: that stays black against the sky
	cool_fill.omni_attenuation = 1.25
	cool_fill.shadow_enabled = false
	cool_fill.position = Vector3(POST_AT.x - 1.8, 2.4, POST_AT.y + 0.8)
	add_child(cool_fill)

	# What the mouse is on comes out of the dusk a little.
	_spot_light = SpotLight3D.new()
	_spot_light.light_color = Color(1.0, 0.86, 0.68)
	_spot_light.light_energy = 0.0
	_spot_light.spot_range = 13.0
	_spot_light.spot_angle = 24.0
	_spot_light.spot_angle_attenuation = 0.7
	_spot_light.spot_attenuation = 0.6
	_spot_light.light_volumetric_fog_energy = 0.0
	_spot_light.light_specular = 0.25
	add_child(_spot_light)

	# Distant subtle horizon artillery flash glow (pulses softly far away in bokeh background)
	_horizon_flash = OmniLight3D.new()
	_horizon_flash.light_color = Color(1.0, 0.56, 0.24)
	_horizon_flash.light_energy = 0.0
	_horizon_flash.omni_range = 28.0
	_horizon_flash.shadow_enabled = false
	_horizon_flash.position = Vector3(7.0, 5.5, -17.0)
	add_child(_horizon_flash)


## 0 where nothing grows (yard, road), 1 in the open meadow.
func _vegetation_mask(x: float, z: float) -> float:
	var yard := smoothstep(POST_R - 0.5, POST_R + 1.3, Vector2(x, z).distance_to(POST_AT))
	var under := smoothstep(1.3, 2.3, Vector2(x, z).distance_to(SHELTER_AT))
	var road := smoothstep(ROAD_HALF - 0.1, ROAD_HALF + 1.1, absf(z - _road_z(x)))
	var path := smoothstep(0.35, 0.95, absf(x - _path_x(z))) if z < POST_AT.y and z > _road_z(x) else 1.0
	return minf(minf(yard, under), minf(road, path))


## The middle of the road at x.
func _road_z(x: float) -> float:
	return -8.6 + sin(x * 0.11 + 0.6) * 0.9


## The way trodden from the road down to the halt, at depth z.
func _path_x(z: float) -> float:
	return lerpf(-1.5, -4.6, clampf(z / -7.0, 0.0, 1.0)) + sin(z * 0.9) * 0.25


func _ground_height(x: float, z: float) -> float:
	var rz := _road_z(x)
	var y := POST_Y + sin(x * 0.16 + z * 0.07) * 0.16 + cos(z * 0.21 - x * 0.05) * 0.10
	y = lerpf(POST_Y + 0.68 + sin(x * 0.13) * 0.10, y, smoothstep(rz + ROAD_HALF, rz + ROAD_HALF + 3.4, z))  # up to the crest
	if z < rz - ROAD_HALF:  # and down behind it: past the road there is only sky
		y -= pow(rz - ROAD_HALF - z, 1.25) * 0.16
	var d := absf(z - rz)
	y -= 0.05 * (1.0 - smoothstep(0.16, 0.34, absf(d - 0.72)))  # ruts
	y -= 0.10 * exp(-pow((d - ROAD_HALF - 0.35) / 0.32, 2.0))  # a shallow ditch
	return lerpf(POST_Y, y, smoothstep(POST_R - 0.5, POST_R + 1.6, Vector2(x, z).distance_to(POST_AT)))


const GROUND := """
shader_type spatial;
uniform sampler2D meadow : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D earth : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying float bare;
void vertex() { bare = COLOR.r; }
void fragment() {
	vec3 a = texture(meadow, UV * 0.22).rgb * vec3(0.52, 0.50, 0.34);
	vec3 b = mix(texture(earth, UV * 0.31).rgb, texture(earth, UV.yx * 0.83 + 0.37).rgb, 0.4) * vec3(0.62, 0.54, 0.44);
	float torn = dot(texture(earth, UV * 1.3).rgb, vec3(0.33)) - 0.4;
	float k = smoothstep(0.35, 0.65, bare + torn * 0.5);
	ALBEDO = mix(a, b, k);
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
}
"""


func _build_ground() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 260
	var nz := 220
	for iz in range(nz + 1):
		# Close rows where the eye is, wide ones far out.
		var wz := lerpf(-26.0, 14.0, float(iz) / nz)
		for ix in range(nx + 1):
			var wt := lerpf(-1.0, 1.0, float(ix) / nx)
			var wx := wt * 32.0 + pow(wt, 7.0) * 34.0
			st.set_color(Color(1.0 - _vegetation_mask(wx, wz), 0.0, 0.0))
			st.set_uv(Vector2(wx, wz))
			st.add_vertex(Vector3(wx, _ground_height(wx, wz), wz))
	for iz in range(nz):
		for ix in range(nx):
			var i := iz * (nx + 1) + ix
			for k in [i, i + 1, i + nx + 2, i, i + nx + 2, i + nx + 1]:
				st.add_index(k)
	st.generate_normals()
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = GROUND
	mat.set_shader_parameter("meadow", load("res://assets/textures/world/steppe_meadow_01.jpg"))
	mat.set_shader_parameter("earth", load("res://assets/textures/world/dirt_road_01.jpg"))
	var gmi := MeshInstance3D.new()
	gmi.mesh = st.commit()
	gmi.material_override = mat
	add_child(gmi)


func _prop(file: String, x: float, z: float, turn: float, size := 1.0, sink := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = PropLib.mesh_from("res://assets/models/props/%s.glb" % file)
	mi.position = Vector3(x, _ground_height(x, z) - sink, z)
	mi.rotation.y = turn
	mi.scale = Vector3.ONE * size
	add_child(mi)
	return mi


## A thin round thing from a to b: wire, rope, pole.
func _rod(a: Vector3, b: Vector3, r: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = a.distance_to(b)
	cm.radial_segments = 6
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.transform = Transform3D(Basis(Quaternion(Vector3.UP, (b - a).normalized())), (a + b) * 0.5)
	add_child(mi)


## Along the road: the telegraph line, a signpost, what is left of a village.
func _build_roadside() -> void:
	var wire := StandardMaterial3D.new()
	wire.albedo_color = Color(0.10, 0.10, 0.10)
	wire.roughness = 0.7
	var tops: Array = []
	for x in [-27.0, -17.5, -8.2, 1.6, 11.0, 20.5, 29.0]:
		var z: float = _road_z(x) - ROAD_HALF - 0.9
		var p := _prop("ww2/telegraph_pole", x, z, 0.0, 1.0, 0.1)
		p.rotation.z = sin(x * 3.7) * 0.05
		var h: float = p.mesh.get_aabb().end.y
		tops.append(p.transform * Vector3(0.0, h - 0.28, 0.0))
	for i in range(tops.size() - 1):
		for side in [-0.38, 0.38]:
			var a: Vector3 = tops[i] + Vector3(0.0, 0.0, side)
			var b: Vector3 = tops[i + 1] + Vector3(0.0, 0.0, side)
			var last := a
			for k in range(1, 9):
				var u := k / 8.0
				var q := a.lerp(b, u) - Vector3(0.0, 4.0 * u * (1.0 - u) * 0.55, 0.0)
				_rod(last, q, 0.009, wire)
				last = q
	# The stoves and chimneys are what does not burn.
	_prop("ww2/burnt_house", -15.0, -15.5, 0.5, 1.0)
	_prop("ww2/burnt_house", 12.5, -16.0, -0.4, 1.0)
	# The signpost at the turning, in the letters of the country.
	var wood := MaterialLibrary.get_triplanar_material("wood", Color(0.50, 0.43, 0.34), 0.9)
	var at := Vector3(-3.3, 0.0, _road_z(-3.3) + ROAD_HALF + 0.75)
	at.y = _ground_height(at.x, at.z)
	_rod(at - Vector3(0.0, 0.3, 0.0), at + Vector3(0.03, 2.25, 0.0), 0.05, wood)
	for s in [["smolensk", 1.98, 1.0], ["minsk", 1.66, -1.0]]:
		var mi := MeshInstance3D.new()
		mi.mesh = _arrow(s[2])
		mi.position = at + Vector3(0.0, s[1], 0.055)
		mi.rotation = Vector3(0.0, 0.10 * s[2], 0.035 * s[2])
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = load("res://assets/textures/signs/%s_col.png" % s[0])
		mat.normal_enabled = true
		mat.normal_texture = load("res://assets/textures/signs/%s_nrm.png" % s[0])
		mat.roughness = 0.94
		mat.metallic_specular = 0.2
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		mi.material_override = mat
		add_child(mi)


## One board sawn to a point, its blunt end nailed to the post. The painting (tools/sign_paint.py)
## covers it from end to end; the sides take the colour of the edge.
func _arrow(way: float) -> ArrayMesh:
	const LONG := 1.25
	const HIGH := 0.26
	const POINT := 0.155
	var rim := [Vector2(-0.09, 0.5), Vector2(LONG - 0.09 - POINT, 0.5), Vector2(LONG - 0.09, 0.0), Vector2(LONG - 0.09 - POINT, -0.5), Vector2(-0.09, -0.5)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var put := func(q: Vector2, z: float, n: Vector3) -> void:
		var u := (q.x + 0.09) / LONG
		st.set_normal(n)
		st.set_tangent(Plane(1.0, 0.0, 0.0, 1.0))
		st.set_uv(Vector2(u if way > 0.0 else 1.0 - u, 0.5 - q.y).clamp(Vector2.ONE * 0.008, Vector2.ONE * 0.992))
		st.add_vertex(Vector3(q.x * way, q.y * HIGH, z))
	for side in [1.0, -1.0]:
		for t in [[0, 1, 4], [1, 3, 4], [1, 2, 3]]:
			var order: Array = t if side * way > 0.0 else [t[0], t[2], t[1]]
			for k in order:
				put.call(rim[k], 0.017 * side, Vector3(0.0, 0.0, side))
	for i in range(5):
		var a: Vector2 = rim[i]
		var b: Vector2 = rim[(i + 1) % 5]
		var d := Vector2((b.x - a.x) * way, (b.y - a.y) * HIGH)
		var n := Vector3(-d.y, d.x, 0.0).normalized() * way
		var quad := [[a, 0.017], [a, -0.017], [b, -0.017], [a, 0.017], [b, -0.017], [b, 0.017]]
		if way < 0.0:
			quad.reverse()
		for v in quad:
			put.call(v[0], v[1], n)
	return st.commit()


## The halt: a cart drawn off the road, canvas stretched from it to two poles.
func _build_shelter() -> void:
	var wood := MaterialLibrary.get_triplanar_material("wood", Color(0.46, 0.38, 0.29), 0.9)
	var rope := StandardMaterial3D.new()
	rope.albedo_color = Color(0.40, 0.35, 0.26)
	_prop("world/cart_a", 3.9, -2.95, 0.12)
	var y := POST_Y
	# Corners: front left, front right, back left, back right (the back is tied to the cart).
	var c := [Vector3(1.75, y + 1.92, -0.85), Vector3(4.75, y + 1.80, -0.70), Vector3(1.95, y + 1.18, -2.95), Vector3(4.85, y + 1.12, -2.90)]
	for i in range(2):
		_rod(Vector3(c[i].x, y - 0.2, c[i].z), c[i] + Vector3(0.0, 0.10, 0.0), 0.032, wood)
		var peg: Vector3 = c[i] + Vector3(-1.0 if i == 0 else 1.0, 0.0, 0.75)
		peg.y = _ground_height(peg.x, peg.z)
		_rod(c[i], peg, 0.006, rope)
	var peg_l := Vector3(1.2, 0.0, -3.7)
	peg_l.y = _ground_height(peg_l.x, peg_l.z)
	_rod(c[2], peg_l, 0.006, rope)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 28
	for iy in range(n + 1):
		for ix in range(n + 1):
			var u := float(ix) / n
			var v := float(iy) / n
			var p: Vector3 = (c[0] as Vector3).lerp(c[1], u).lerp((c[2] as Vector3).lerp(c[3], u), v)
			var hang := 4.0 * u * (1.0 - u)
			p.y -= hang * (0.13 + 0.10 * v) + 4.0 * v * (1.0 - v) * 0.10
			p.y += sin(u * 21.0 + v * 4.0) * 0.012 * hang + sin(v * 13.0 - u * 7.0) * 0.010
			p.z -= 0.14 * hang * (1.0 - v) - 0.10 * hang * v  # the edges draw in between the ties
			st.set_uv(Vector2(u, v))
			st.add_vertex(p)
	for iy in range(n):
		for ix in range(n):
			var i := iy * (n + 1) + ix
			for k in [i, i + n + 2, i + 1, i, i + n + 1, i + n + 2]:
				st.add_index(k)
	st.generate_normals()
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D dirt : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color;
void fragment() {
	vec2 q = UV * vec2(3.0, 2.0);
	float seam = smoothstep(0.012, 0.004, min(abs(fract(q.x + 0.5) - 0.5), abs(fract(q.y + 0.5) - 0.5)));
	float weave = sin(UV.x * 1500.0) * sin(UV.y * 1100.0) * 0.03;
	float stain = dot(texture(dirt, UV * 1.1).rgb, vec3(0.33));
	ALBEDO = tint * (0.70 + stain * 0.65 + weave) * (1.0 - seam * 0.35);
	ROUGHNESS = 0.92;
	SPECULAR = 0.15;
	BACKLIGHT = tint * 0.55;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("dirt", load("res://assets/textures/world/dirt_road_01.jpg"))
	mat.set_shader_parameter("tint", Color(0.40, 0.40, 0.32) if _is_german_side() else Color(0.43, 0.40, 0.27))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	add_child(mi)

	# The colours, on a lance tied to the cart.
	var fcfg := FlagConfig.default_config()
	fcfg.pole_height = 3.5
	fcfg.hoist_max_y = 3.32
	fcfg.hoist_min_y = 1.6
	fcfg.flag_height = 0.72
	fcfg.pole_radius = 0.03
	fcfg.wind_base_dir = Vector3(0.98, 0.10, 0.12)
	fcfg.wind_strength = 15.0
	fcfg.gust_strength = 6.0
	fcfg.gravity = -6.5
	var menu_fac := "GERMAN" if _is_german_side() else "SOVIET"
	if fcfg.menu_faction != "LAST_PLAYED" and fcfg.menu_faction != "":
		menu_fac = fcfg.menu_faction
	_flag_rig = FlagPoleRig.new()
	_flag_rig.position = Vector3(5.3, _ground_height(5.3, -2.6), -2.6)
	_flag_rig.rotation.z = -0.05
	add_child(_flag_rig)
	_flag_rig.setup(fcfg, menu_fac, 1.0, false, true)
	_rod(_flag_rig.position - Vector3(0.0, 0.1, 0.0), _flag_rig.transform * Vector3(0.0, 3.5, 0.0), 0.024, wood)
	_build_lantern_prop(MenuTable.AT + LANTERN_AT)
	var at_table := _lantern_prop
	var burning := _flame
	# A second one hangs from the canvas, over the two on the crates.
	var hook := Vector3(3.73, y + 1.74, -0.74)
	_build_lantern_prop(hook - Vector3(0.0, 0.42, 0.0))
	_rod(hook - Vector3(0.0, 0.17, 0.0), hook + Vector3(0.0, 0.12, -0.12), 0.004, rope)
	_lantern_b = OmniLight3D.new()
	_lantern_b.light_color = Color(1.0, 0.62, 0.28)
	_lantern_b.omni_range = 3.6
	_lantern_b.omni_attenuation = 1.3
	_lantern_b.position = hook - Vector3(0.0, 0.30, -0.10)
	add_child(_lantern_b)
	_lantern_prop = at_table
	_flame = burning


## The map table and what stands about at a halt.
func _build_command_post_interior() -> void:
	var crate_mat := MaterialLibrary.get_triplanar_material("wood", Color(0.58, 0.48, 0.34), 0.95)
	var olive_mat := StandardMaterial3D.new()
	olive_mat.albedo_color = Color(0.24, 0.27, 0.19)
	olive_mat.roughness = 0.78
	var gunmetal := StandardMaterial3D.new()
	gunmetal.albedo_color = Color(0.16, 0.17, 0.18)
	gunmetal.metallic = 0.65
	gunmetal.roughness = 0.48

	# 1. The map table
	table = MenuTable.new()
	table.floor_y = POST_Y
	table.wood = crate_mat
	table.metal = gunmetal
	table.olive = olive_mat
	add_child(table)

	for it in [
		["crate_single", 2.25, -1.15, 1.25, 0.62], ["ammo_crates_de" if _is_german_side() else "ammo_crates_su", 3.05, -2.05, -0.2, 0.72],
		["crate_single", 3.40, -1.16, 0.05, 0.62], ["crate_single", 4.06, -1.16, -0.08, 0.62],
		["crate_single", 1.55, -5.79, 0.28, 0.58], ["crate_single", -1.02, -1.22, 0.35, 0.60], ["jerrycans", 4.55, -1.75, 1.9, 0.9], ["crate_stack", 2.45, -2.35, 0.3, 0.62],
	]:
		_prop("ww2/%s" % it[0], it[1], it[2], it[3], it[4])

	# 2. The signaller's place: a crate to sit on, his set on another
	var man := MenuCrew.RADIO_MAN
	var at_set := MenuCrew.RADIO_SET
	_prop("ww2/crate_single", man.x, man.y, 0.25, 0.62)
	_prop("ww2/crate_single", at_set.x, at_set.z, 0.35, 0.70)
	var set_ := Node3D.new()
	set_.position = Vector3(at_set.x, _ground_height(at_set.x, at_set.z) + at_set.y, at_set.z)
	set_.rotation.y = -PI * 0.5 - 0.25
	add_child(set_)
	var box := MeshInstance3D.new()
	box.mesh = MenuTable.post("field_radio")
	set_.add_child(box)
	_set_dial = MenuTable.light_radio(set_, gunmetal)
	_set_dial.omni_range = 1.5


## A storm lantern: the tin and wire come from the prop, the glass and the flame are made here.
func _build_lantern_prop(pos: Vector3) -> void:
	_lantern_prop = Node3D.new()
	_lantern_prop.position = pos
	_lantern_prop.rotation.y = 0.5
	add_child(_lantern_prop)
	var tin := MeshInstance3D.new()
	tin.mesh = MenuTable.post("lantern")
	tin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # the light stands inside it
	_lantern_prop.add_child(tin)
	var glass := MeshInstance3D.new()
	var gm := SphereMesh.new()
	gm.radius = 0.043
	gm.height = 0.128
	glass.mesh = gm
	var gmat := StandardMaterial3D.new()
	gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gmat.albedo_color = Color(1.0, 0.72, 0.42, 0.10)
	gmat.roughness = 0.06
	gmat.metallic_specular = 0.7
	gmat.rim_enabled = true
	gmat.rim = 0.6
	glass.material_override = gmat
	glass.position.y = 0.136
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lantern_prop.add_child(glass)
	_flame = MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.0095
	fm.height = 0.046
	_flame.mesh = fm
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.albedo_color = Color(5.5, 2.7, 0.85)
	_flame.material_override = fmat
	_flame.position.y = 0.116
	_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lantern_prop.add_child(_flame)


func _is_german_side() -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--menu-side="):
			return a.get_slice("=", 1) == "0"
	return int(Settings.battle.get("side", 0)) == 0


## Subtle social interaction: when one soldier shifts posture or checks gear, nearby comrades
## occasionally glance toward him after a natural 0.5s..1.2s delay.
func _build_grass_cards_texture() -> ImageTexture:
	if external_grass_texture != "" and ResourceLoader.exists(external_grass_texture):
		var ext := load(external_grass_texture)
		if ext is Texture2D:
			return ext
	var w := 256
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 194107

	var c_root := Color(0.16, 0.14, 0.08, 1.0)
	var c_mid := Color(0.46, 0.42, 0.21, 1.0)
	var c_tip := Color(0.76, 0.64, 0.30, 1.0)

	# 20 slender curved grass blades of varying heights & leans
	for _b in range(20):
		var x0 := rng.randf_range(16.0, float(w - 16))
		var blade_h := rng.randf_range(140.0, 242.0)
		var base_half_w := rng.randf_range(2.2, 4.4)
		var bend := rng.randf_range(-46.0, 46.0)
		var tint := rng.randf_range(0.84, 1.14)
		var dry_mix := rng.randf_range(0.0, 0.45)
		for iy in range(int(blade_h)):
			var t := float(iy) / blade_h  # 0 at root (bottom), 1 at tip (top)
			var py := h - 1 - iy
			var cx := x0 + bend * t * t
			var hw := maxf(0.65, base_half_w * (1.0 - pow(t, 1.25)))
			var col := c_root.lerp(c_mid, clampf(t * 1.5, 0.0, 1.0))
			if t > 0.45:
				col = col.lerp(c_tip, (t - 0.45) / 0.55)
			col = col.lerp(Color(0.64, 0.50, 0.22, 1.0), dry_mix * t)
			col.r = clampf(col.r * tint, 0.0, 1.0)
			col.g = clampf(col.g * tint, 0.0, 1.0)
			col.b = clampf(col.b * tint, 0.0, 1.0)
			var x_min := maxi(0, int(floor(cx - hw)))
			var x_max := mini(w - 1, int(ceil(cx + hw)))
			for px in range(x_min, x_max + 1):
				var edge := 1.0 - clampf((absf(float(px) - cx) - (hw - 0.8)) / 1.1, 0.0, 1.0)
				if edge > 0.05:
					var old := img.get_pixel(px, py)
					if edge >= old.a:
						img.set_pixel(px, py, Color(col.r, col.g, col.b, edge))

	return ImageTexture.create_from_image(img)


## Builds a 4-card crossed & gently curved quad cluster with upward-facing normals for soft golden-hour shading.
func _build_grass_card_cluster_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var up_n := Vector3(0.0, 1.0, 0.0)
	var card_angles := [0.0, 0.78, 1.57, 2.36]
	var card_offsets := [
		Vector2(0.0, 0.0),
		Vector2(0.07, -0.05),
		Vector2(-0.06, 0.06),
		Vector2(0.05, 0.07),
	]
	var segs_y := 3
	var w_half := 0.34
	var h_total := 0.68

	for c_idx in range(card_angles.size()):
		var ang: float = card_angles[c_idx]
		var off: Vector2 = card_offsets[c_idx]
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var perp := Vector3(-sin(ang), 0.0, cos(ang))
		var curve := 0.14 if (c_idx % 2 == 0) else -0.12
		for sy in range(segs_y):
			var t0 := float(sy) / float(segs_y)
			var t1 := float(sy + 1) / float(segs_y)
			var y0 := t0 * h_total
			var y1 := t1 * h_total
			var bend0 := perp * (curve * t0 * t0)
			var bend1 := perp * (curve * t1 * t1)
			var base_p := Vector3(off.x, 0.0, off.y)
			var p00 := base_p - dir * w_half + Vector3(0, y0, 0) + bend0
			var p10 := base_p + dir * w_half + Vector3(0, y0, 0) + bend0
			var p01 := base_p - dir * w_half + Vector3(0, y1, 0) + bend1
			var p11 := base_p + dir * w_half + Vector3(0, y1, 0) + bend1
			var uv00 := Vector2(0.0, 1.0 - t0)
			var uv10 := Vector2(1.0, 1.0 - t0)
			var uv01 := Vector2(0.0, 1.0 - t1)
			var uv11 := Vector2(1.0, 1.0 - t1)
			for tri in [
				[p00, uv00, p10, uv10, p11, uv11],
				[p00, uv00, p11, uv11, p01, uv01],
			]:
				st.set_normal(up_n)
				st.set_uv(tri[1])
				st.add_vertex(tri[0])
				st.set_normal(up_n)
				st.set_uv(tri[3])
				st.add_vertex(tri[2])
				st.set_normal(up_n)
				st.set_uv(tri[5])
				st.add_vertex(tri[4])
	return st.commit()


func _build_grass_shader_material(tex: Texture2D) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D grass_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float alpha_scissor : hint_range(0.1, 0.9) = 0.45;
uniform float wind_strength = 0.16;
uniform float wind_speed = 1.15;

varying vec3 v_inst_col;

void vertex() {
	v_inst_col = COLOR.rgb;
	// Root anchored at UV.y == 1.0; only upper blades bend in slow diagonal wind waves
	float h = clamp(1.0 - UV.y, 0.0, 1.0);
	float bend_k = h * h;
	vec3 world_pos = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float wave = sin(TIME * wind_speed + world_pos.x * 0.28 + world_pos.z * 0.22);
	float gust = cos(TIME * (wind_speed * 0.63) + world_pos.x * 0.14 - world_pos.z * 0.19) * 0.45;
	float disp = (wave + gust) * wind_strength * bend_k;
	VERTEX.x += disp;
	VERTEX.z += disp * 0.65;
	// Soft upward-biased normal so crossed cards blend seamlessly in golden hour light
	NORMAL = normalize(vec3(0.0, 1.0, 0.0));
}

void fragment() {
	vec4 t = texture(grass_tex, UV);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	// Darken roots slightly for grounded ambient occlusion
	float root_ao = mix(0.62, 1.12, clamp(1.0 - UV.y, 0.0, 1.0));
	ALBEDO = t.rgb * v_inst_col * root_ao;
	ROUGHNESS = 0.88;
	SPECULAR = 0.12;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("grass_tex", tex)
	return mat


func _try_load_external_grass_mesh() -> Mesh:
	if external_grass_glb == "" or not ResourceLoader.exists(external_grass_glb):
		return null
	var ps := load(external_grass_glb)
	if ps is PackedScene:
		var inst := (ps as PackedScene).instantiate()
		var mesh := _find_first_mesh(inst)
		inst.queue_free()
		return mesh
	return null


func _find_first_mesh(n: Node) -> Mesh:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		return (n as MeshInstance3D).mesh
	for c in n.get_children():
		var m := _find_first_mesh(c)
		if m != null:
			return m
	return null


func _build_grass_and_trees() -> void:
	# Simplex noise for natural organic clumping instead of uniform scattering
	var noise := FastNoiseLite.new()
	noise.seed = 1941
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = 0.14

	var rng := RandomNumberGenerator.new()
	rng.seed = 4141
	var xforms: Array = []
	var colors: Array = []

	# A meadow in June, dusty beside the road
	var pal := [
		Color(0.60, 0.62, 0.38),
		Color(0.50, 0.58, 0.34),
		Color(0.72, 0.66, 0.42),
		Color(0.56, 0.56, 0.40),
	]

	var lens := Vector2(SHOTS[shot][0].x, SHOTS[shot][0].z)
	var halt := Vector2(HALT.x, HALT.y)
	var eyes: Array = PLACES.values().map(func(v): return Vector2(v[0].x, v[0].z))
	for _i in range(30000):
		var x := rng.randf_range(-24.0, 24.0)
		var z := rng.randf_range(-15.0, 10.5)
		if Vector2(x, z).distance_to(lens) < 1.3 or eyes.any(func(q): return q.distance_to(Vector2(x, z)) < 0.9) or Vector2(x, z).distance_to(MenuCrew.RADIO_MAN + Vector2(0.3, 0.1)) < 1.0 or (halt - Vector2(x, z)).length() < 1.9:
			continue  # not in the lens
		var mask := _vegetation_mask(x, z)
		if mask <= 0.001:
			continue
		if mask < 1.0 and rng.randf() > mask * 0.90:
			continue
		# Continuous golden sea of tall steppe grass (zero bald patches!)
		var clump := (noise.get_noise_2d(x, z) + 1.0) * 0.5
		if rng.randf() > lerpf(0.66, 1.0, clump):
			continue
		var y := _ground_height(x, z)
		var s := rng.randf_range(0.42, 0.82) * lerpf(0.45, 1.0, mask) * lerpf(0.62, 1.0, smoothstep(1.5, 6.0, Vector2(x, z).distance_to(lens)))
		var h_s := s * rng.randf_range(0.90, 1.48) * lerpf(0.80, 1.22, clump)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, h_s, s))
		xforms.append(Transform3D(b, Vector3(x, y - 0.03, z)))
		var c0: Color = pal[rng.randi() % pal.size()]
		var c1: Color = pal[rng.randi() % pal.size()]
		colors.append(c0.lerp(c1, rng.randf()))

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var ext_mesh := _try_load_external_grass_mesh()
	var mi := MultiMeshInstance3D.new()
	if ext_mesh != null:
		mm.mesh = ext_mesh
	else:
		mm.mesh = _build_grass_card_cluster_mesh()
		var tex := _build_grass_cards_texture()
		mi.material_override = _build_grass_shader_material(tex)

	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, colors[i])
	mi.multimesh = mm
	# Disable shadow casting on thin grass blades to avoid harsh dark ground noise
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

	# Birches and a few firs on the crest, black against the sky
	var tree_pls: Array = []
	for spec in [
		[-12.6, -13.6, 0.80, "broadleaf_slim", Color(0.22, 0.27, 0.14)],
		[-19.5, -12.8, 0.95, "broadleaf_slim", Color(0.20, 0.25, 0.13)],
		[8.6, -13.2, 0.85, "broadleaf_slim", Color(0.22, 0.27, 0.14)],
		[10.4, -14.4, 1.0, "broadleaf_slim", Color(0.21, 0.26, 0.13)],
		[15.5, -11.9, 0.9, "conifer", Color(0.14, 0.20, 0.12)],
		[-23.0, -14.5, 1.05, "conifer", Color(0.14, 0.20, 0.12)],
	]:
		var sc_t: float = spec[2]
		var xf_t := Transform3D(Basis(Vector3.UP, spec[0]).scaled(Vector3.ONE * sc_t), Vector3(spec[0], _ground_height(spec[0], spec[1]) - 0.1, spec[1]))
		tree_pls.append({"xf": xf_t, "species": spec[3], "color": spec[4]})
	OrganicTrees.populate(self, tree_pls, "summer")


func _build_living_atmosphere() -> void:
	# Soft radial circular glow texture so dust motes / embers are smooth orbs (NEVER hard squares!)
	var orb_tex := GradientTexture2D.new()
	orb_tex.width = 32
	orb_tex.height = 32
	orb_tex.fill = GradientTexture2D.FILL_RADIAL
	orb_tex.fill_from = Vector2(0.5, 0.5)
	orb_tex.fill_to = Vector2(0.5, 0.0)
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(1.0, 0.90, 0.64, 0.95), Color(1.0, 0.66, 0.26, 0.38), Color(1.0, 0.50, 0.12, 0.0)])
	grad.offsets = PackedFloat32Array([0.0, 0.42, 1.0])
	orb_tex.gradient = grad

	# 1. Golden sunbeam dust motes & warm embers drifting slowly over the halt
	var dust := CPUParticles3D.new()
	dust.position = Vector3(POST_AT.x, 1.8, POST_AT.y)
	dust.amount = 42
	dust.lifetime = 8.5
	dust.preprocess = 5.0
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(9.5, 2.5, 7.5)
	dust.direction = Vector3(0.85, 0.22, 0.25).normalized()
	dust.spread = 28.0
	dust.gravity = Vector3(0.08, 0.04, 0.02)
	dust.initial_velocity_min = 0.22
	dust.initial_velocity_max = 0.58
	dust.scale_amount_min = 0.65
	dust.scale_amount_max = 1.45
	var dqm := QuadMesh.new()
	dqm.size = Vector2(0.075, 0.075)
	var dmat := StandardMaterial3D.new()
	dmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	dmat.albedo_texture = orb_tex
	dmat.albedo_color = Color(1.0, 0.80, 0.44, 0.62)
	dmat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA  # not in front of the lens
	dmat.distance_fade_min_distance = 1.5
	dmat.distance_fade_max_distance = 4.0
	dqm.material = dmat
	dust.mesh = dqm
	add_child(dust)

	# 2. The dust of the march, hanging over the road
	var march := CPUParticles3D.new()
	march.position = Vector3(0.0, POST_Y + 0.95, -8.6)
	march.amount = 64
	march.lifetime = 9.0
	march.preprocess = 9.0
	march.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	march.emission_box_extents = Vector3(20.0, 0.05, 1.8)
	march.direction = Vector3(0.3, 1.0, 0.0)
	march.spread = 40.0
	march.gravity = Vector3(0.03, 0.0, 0.0)
	march.initial_velocity_min = 0.03
	march.initial_velocity_max = 0.14
	march.angle_max = 360.0
	march.angular_velocity_min = -6.0
	march.angular_velocity_max = 6.0
	march.scale_amount_min = 1.2
	march.scale_amount_max = 2.6
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.15), Color(1, 1, 1, 0.0)])
	march.color_ramp = fade
	var mqm := QuadMesh.new()
	mqm.size = Vector2.ONE
	var mamat := StandardMaterial3D.new()
	mamat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mamat.billboard_keep_scale = true
	mamat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mamat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mamat.vertex_color_use_as_albedo = true
	mamat.disable_fog = true
	mamat.albedo_texture = load("res://assets/textures/vfx/vfx_smoke.png")
	mamat.albedo_color = (HOURS[hour]["hor"] as Color).lerp(HOURS[hour]["glow"], 0.35)
	mamat.proximity_fade_enabled = true
	mamat.proximity_fade_distance = 0.8
	mqm.material = mamat
	march.mesh = mqm
	add_child(march)

	# Subtle lantern-lit dust motes strictly inside the table focal plane (no near-DOF glare!)
	var motes := CPUParticles3D.new()
	motes.amount = 22
	motes.lifetime = 6.5
	motes.preprocess = 3.0
	motes.position = MenuTable.AT + Vector3(-0.12, MenuTable.TOP + 0.22, -0.24)
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(0.42, 0.18, 0.22)
	motes.direction = Vector3(0.25, 0.7, 0.05)
	motes.spread = 45.0
	motes.gravity = Vector3(0.0, 0.005, 0.0)
	motes.initial_velocity_min = 0.012
	motes.initial_velocity_max = 0.04
	motes.scale_amount_min = 0.5
	motes.scale_amount_max = 1.0
	var mm := QuadMesh.new()
	mm.size = Vector2(0.009, 0.009)
	var mmat := StandardMaterial3D.new()
	mmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mmat.albedo_texture = orb_tex
	mmat.albedo_color = Color(0.95, 0.76, 0.44, 0.30)
	mm.material = mmat
	motes.mesh = mm
	add_child(motes)


func _setup_camera() -> void:
	_cam = Camera3D.new()
	_cam.near = 0.05
	_cam.far = 160.0
	_attr = CameraAttributesPractical.new()
	_attr.dof_blur_far_enabled = true
	_attr.dof_blur_near_enabled = true
	_cam.attributes = _attr
	add_child(_cam)
	_place_camera()
	_cam.current = true


func _place_camera() -> void:
	# Where the eye is: at rest, or on its way from one place to the next.
	var goal := _goal()
	if _trip < 1.0 and not _from.is_empty():
		var k := _trip * _trip * _trip * (_trip * (_trip * 6.0 - 15.0) + 10.0)
		var hop := sin(k * PI) * 0.07 * (_from[0] as Vector3).distance_to(goal[0])
		_now = [(_from[0] as Vector3).lerp(goal[0], k) + Vector3(0.0, hop, 0.0), (_from[1] as Vector3).lerp(goal[1], k), lerpf(_from[2], goal[2], k), lerpf(_from[3], goal[3], k), lerpf(_from[4], goal[4], k)]
	else:
		_now = goal
	var eye: Vector3 = _now[0]
	var look: Vector3 = _now[1]
	var u := _down * _down * _down * (_down * (_down * 6.0 - 15.0) + 10.0)  # slow out, slow in
	# A hand-held breath, and a lean with the mouse.
	var sway := Vector3(sin(_t * 0.28) * 0.10 + sin(_t * 0.71) * 0.03, sin(_t * 0.41) * 0.05, cos(_t * 0.23) * 0.06) * lerpf(1.0, 0.30, u)
	var par := Vector3(_parallax.x * 0.30, -_parallax.y * 0.12, 0.0) * lerpf(1.0, 0.45, u)
	var s: Array = SHOTS[shot]
	var pos := ((s[0] as Vector3) + (s[3] as Vector3) * (1.0 - exp(-_t / 14.0))).lerp(eye, u)
	pos.y += sin(u * PI) * float(s[4])  # up out of the grass, over what stands between
	var at := (s[1] as Vector3).lerp(look, u)
	_cam.fov = lerpf(s[2], _now[2], u)
	_cam.look_at_from_position(pos + sway + par, at + par * 0.35, Vector3.UP)
	if u > 0.0 and _now[3] > 0.0:  # the subject to the left, the plates to the right
		var vs := get_viewport().get_visible_rect().size
		_cam.rotate_object_local(Vector3.UP, -atan(tan(deg_to_rad(_cam.fov) * 0.5) * vs.x / maxf(vs.y, 1.0) * float(_now[3])) * u)
	crew.watcher = _cam.global_position
	var focus := pos.distance_to(at)
	_attr.dof_blur_far_distance = focus + lerpf(9.0, float(_now[4]) * 0.5, u)
	_attr.dof_blur_far_transition = lerpf(9.0, float(_now[4]) * 1.5, u)
	_attr.dof_blur_near_distance = maxf(0.12, focus - lerpf(3.2, maxf(1.0, focus * 0.55), u))
	_attr.dof_blur_near_transition = lerpf(2.5, 0.8, u)
	_attr.dof_blur_amount = lerpf(0.09, 0.05, u)


func _process(delta: float) -> void:
	_t += delta
	var vs := get_viewport().get_visible_rect().size
	var mp := get_viewport().get_mouse_position()
	if vs.x > 1.0 and vs.y > 1.0:
		var to := Vector2((mp.x / vs.x - 0.5) * 2.0, (mp.y / vs.y - 0.5) * 2.0).clamp(-Vector2.ONE, Vector2.ONE)
		_parallax = _parallax.lerp(to, clampf(delta * 2.6, 0.0, 1.0))
	if _down != _down_to:
		_down = move_toward(_down, _down_to, delta / DESCENT)
		if _down == 1.0:
			arrived.emit()
	_trip = minf(1.0, _trip + delta / TRIP)
	_attend(delta)
	_place_camera()
	var flick := 1.0 + sin(_t * 7.3) * 0.04 + sin(_t * 13.1 + 1.0) * 0.025 + sin(_t * 2.1) * 0.03
	var wick := float(HOURS[hour]["lantern"]) * flick
	_lantern.light_energy = wick * (1.0 + 0.9 * float(_glow.get("campaign", 0.0)))
	_lantern_b.light_energy = wick * (0.75 + 1.1 * float(_glow.get("sandbox", 0.0)))
	_set_dial.light_energy = 0.35 + 0.8 * float(_glow.get("options", 0.0))
	_flame.scale = Vector3(1.0, lerpf(0.9, 1.15, clampf(flick - 0.5, 0.0, 1.0)) * flick, 1.0)
	_flash_life = maxf(0.0, _flash_life - delta)
	_horizon_flash.light_energy = _flash_life / 0.3 * (9.0 if hour in [NIGHT, FIRES] else 4.0)


## Light and eye follow the option the mouse is on.
func _attend(delta: float) -> void:
	var to := Vector3.ZERO
	for id in MenuSpots.ORDER:
		_glow[id] = move_toward(float(_glow.get(id, 0.0)), 1.0 if id in [_noticed, _place] else 0.0, delta * 2.6)
	var id := _noticed if _noticed != "" else _place
	var lit := 0.0
	if id in MenuSpots.ORDER:
		var at: Vector3 = spot(id)[0] - Vector3(0.0, 0.5, 0.0)
		if _noticed != "" and _place in ["", "home"]:
			to = (at - (OVER[1] as Vector3)) * Vector3(0.10, 0.05, 0.10)
		lit = float(_glow[id])
		var from := at + (Vector3(OVER[0].x, at.y, OVER[0].z) - at).normalized() * 4.5 + Vector3(-1.6, 2.2, 0.0)
		_spot_light.look_at_from_position(from, at, Vector3.UP)
	_spot_light.light_energy = lerpf(_spot_light.light_energy, lit * (0.9 if hour == NIGHT else 1.7), 1.0 - exp(-delta * 8.0))
	_lean = _lean.lerp(to, 1.0 - exp(-delta * 3.0))
