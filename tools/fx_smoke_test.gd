extends SceneTree
## Renders the smoke screen effect alone over a flat field, to check its look.
## G --path . -s tools/fx_smoke_test.gd -- out.png [seconds]

var _fx
var _t := 0.0
var _wait := 6.0
var _out := "smoke.png"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	if args.size() > 1:
		_wait = float(args[1])
	var root := Node3D.new()
	get_root().add_child(root)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.6, 0.7, 0.8)
	e.ambient_light_color = Color(0.7, 0.7, 0.7)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment = e
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.35, 0.4, 0.2)
	ground.material_override = gm
	root.add_child(ground)
	for i in range(4):
		var post := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.5, 1.8, 0.5)
		post.mesh = bm
		post.position = Vector3(-12 + i * 8, 0.9, 0)
		root.add_child(post)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 22, 45), Vector3(0, 2, 0))
	cam.fov = 40
	_fx = load("res://scripts/fx/fx.gd").new()
	root.add_child(_fx)



func _process(delta: float) -> bool:
	if _t == 0.0:
		for k in range(5):
			_fx.smoke_screen(Vector3(-14 + k * 7, 0, randf_range(-4, 4)), 60.0, 9.0)
	_t += delta
	if _t >= _wait:
		var img := get_root().get_texture().get_image()
		img.save_png(_out)
		print("saved ", _out)
		return true
	return false
