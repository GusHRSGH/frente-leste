extends SceneTree
## A row of props in daylight, for judging a model. G --path . -s tools/prop_gallery.gd -- OUT.png file.glb [file.glb ...]
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	DisplayServer.window_set_size(Vector2i(1800, 1100))
	var w := Node3D.new()
	root.add_child(w)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.6, 0.66)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.82, 0.95)
	env.environment.ambient_light_energy = 0.55
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment.ssao_enabled = true
	w.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 35, 0)
	sun.light_energy = 1.5
	sun.light_color = Color(1.0, 0.93, 0.82)
	sun.shadow_enabled = true
	w.add_child(sun)
	var g := MeshInstance3D.new()
	g.mesh = PlaneMesh.new()
	g.mesh.size = Vector2(300, 300)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.22, 0.24, 0.13)
	g.material_override = gm
	w.add_child(g)
	var files := a.slice(1)
	var cols := ceili(sqrt(files.size() * 1.5))
	var cell := 0.0
	var nodes: Array = []
	for f in files:
		var m: Mesh = PropLib.mesh_from(f)
		if m == null:
			print("MISSING ", f)
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = m
		nodes.append(mi)
		w.add_child(mi)
		cell = maxf(cell, maxf(m.get_aabb().size.x, m.get_aabb().size.z) * 1.12)
	for i in range(nodes.size()):
		nodes[i].position = Vector3((i % cols - (cols - 1) * 0.5) * cell, 0, (i / cols) * cell)
		nodes[i].rotation.y = 0.5
	var rows := ceili(float(nodes.size()) / cols)
	var cam := Camera3D.new()
	cam.fov = 24
	w.add_child(cam)
	var mid := Vector3(0, 0.3, (rows - 1) * 0.5 * cell)
	var d := maxf(cols * cell * 1.55, rows * cell * 1.9) + cell
	cam.look_at_from_position(mid + Vector3(0, sin(0.62), cos(0.62)) * d, mid)
	cam.make_current()
	await create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(a[0])
	quit()
