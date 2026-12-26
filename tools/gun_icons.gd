extends SceneTree
## Side views of all weapons for the inventory: godot --path . -s tools/gun_icons.gd
## Writes assets/ui/items/<item>.webp. Run again when a weapon's model changes.
## With "-- shapes" it writes assets/refs/guns/<item>_shape.png instead, on grey, for tools/gun_pictures.py.
var todo := []
var vp: SubViewport
var mi: MeshInstance3D
var cam: Camera3D
var fr := 0
var gear
var shapes := false


func _initialize() -> void:
	vp = SubViewport.new()
	shapes = "shapes" in OS.get_cmdline_user_args()
	vp.size = Vector2i(1536, 640) if shapes else Vector2i(768, 256)
	vp.transparent_bg = not shapes
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_8X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = Color(0.62, 0.62, 0.62) if shapes else Color(0, 0, 0, 0)
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color(0.75, 0.8, 0.9)
	we.environment.ambient_light_energy = 0.7
	we.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	vp.add_child(we)
	for r: Vector3 in [Vector3(-50, 60, 0), Vector3(-10, 120, 0)]:
		var l := DirectionalLight3D.new()
		l.rotation_degrees = r
		l.light_energy = 1.3 if r.x < -20 else 0.5
		vp.add_child(l)
	mi = MeshInstance3D.new()
	vp.add_child(mi)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	cam.current = true
	process_frame.connect(_step)


func _step() -> void:
	fr += 1
	if fr == 2:
		gear = load("res://scripts/units/gear.gd")
		var db: Dictionary = load("res://scripts/data/item_db.gd").T
		todo = db.keys().filter(func(k): return db[k].has("gun"))
	if fr < 3:
		return
	var k := (fr - 3) % 6
	if k == 0:
		if todo.is_empty():
			quit()
			return
		var d: Dictionary = gear.gun_def(todo[0])
		mi.mesh = d["mesh"]
		mi.material_override = null if d.get("hq", false) else load("res://scripts/units/body_mesh.gd").material()
		var b: AABB = mi.mesh.get_aabb()
		var c := b.get_center()
		cam.size = maxf(b.size.y * 1.2, b.size.z / 2.4 * 1.08) if shapes else maxf(b.size.y, b.size.z / 3.0) * 1.04
		cam.position = c + Vector3(3, 0, 0)
		cam.look_at(c)
	elif k == 5:
		var im := vp.get_texture().get_image()
		if shapes:
			DirAccess.make_dir_recursive_absolute("res://assets/refs/guns")
			im.save_png("res://assets/refs/guns/%s_shape.png" % todo.pop_front())
			return
		im = im.get_region(im.get_used_rect())
		im.resize(384, maxi(1, int(384.0 * im.get_height() / im.get_width())), Image.INTERPOLATE_LANCZOS)
		im.save_webp("res://assets/ui/items/%s.webp" % todo[0], true, 0.9)
		todo.pop_front()
