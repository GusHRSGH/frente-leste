extends SceneTree
## The game's own trees, photographed from above for the woods of the campaign map:
##   G --path . --resolution 1024x512 -s res://tools/campaign_trees.gd     then --import
## Writes assets/campaign/trees.png: two spruces, a birch and an oak, side by side on clear ground.
const KINDS := [["conifer0", Color(0.27, 0.34, 0.20)], ["pine0", Color(0.30, 0.36, 0.20)], ["birch0", Color(0.40, 0.47, 0.22)], ["broadleaf_wide0", Color(0.33, 0.41, 0.19)]]


func _initialize() -> void:
	go()


func go() -> void:
	await process_frame
	var Trees = load("res://scripts/world/organic_trees.gd")
	var sheet := Image.create(2048, 512, false, Image.FORMAT_RGBA8)
	Trees._ensure_assets()
	print(Trees._cached_meshes.keys())
	for k in KINDS.size():
		var vp := SubViewport.new()
		vp.size = Vector2i(1024, 1024)
		vp.own_world_3d = true
		vp.transparent_bg = true
		vp.msaa_3d = Viewport.MSAA_4X
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.background_mode = Environment.BG_COLOR
		env.environment.background_color = Color(0, 0, 0, 0)
		env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.environment.ambient_light_color = Color(0.75, 0.82, 0.95)
		env.environment.ambient_light_energy = 0.75
		vp.add_child(env)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-62, -35, 0)
		sun.light_energy = 1.5
		sun.shadow_enabled = true
		vp.add_child(sun)
		var n: Node3D = Trees.single(KINDS[k][0], KINDS[k][1], 0)
		vp.add_child(n)
		var box := AABB()
		for c in n.get_children():
			if c is MeshInstance3D and c.mesh != null:
				box = c.get_aabb() if box.size == Vector3.ZERO else box.merge(c.get_aabb())
		var cam := Camera3D.new()
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = maxf(box.size.y * 1.02, maxf(box.size.x, box.size.z)) * 1.04
		vp.add_child(cam)
		var mid := box.get_center()
		cam.look_at_from_position(mid + Vector3(0.0, 0.62, 1.0).normalized() * 40.0, mid)
		for i in 12:
			await process_frame
		await RenderingServer.frame_post_draw
		var im := vp.get_texture().get_image()
		im.convert(Image.FORMAT_RGBA8)
		im.resize(512, 512, Image.INTERPOLATE_LANCZOS)
		var used := im.get_used_rect()
		sheet.blit_rect(im, Rect2i(0, 0, 512, 512), Vector2i(k * 512, 0))
		print(KINDS[k][0], " ", box.size, " ", used)
		vp.queue_free()
	sheet.resize(1024, 256, Image.INTERPOLATE_LANCZOS)
	sheet.fix_alpha_edges()
	sheet.save_png("res://assets/campaign/trees.png")
	quit()
