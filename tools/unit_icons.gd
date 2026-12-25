extends SceneTree
## Side views of the tanks and weapons the game really fields, for the small icons of the battle screen.
## Step 1 of 2, step 2 is tools/unit_icons.py (cuts, thickens and shrinks them):
##   G --path . -s tools/unit_icons.gd -- FOLDER --detail=2
##   python tools/unit_icons.py FOLDER      then --import

const Tank3D = preload("res://scripts/vehicles/tank_model.gd")
const SIZE := Vector2i(1024, 512)
const GUNS := ["kar98k", "mosin", "kar98k_zf", "mosin_pu", "mp40", "ppsh41", "mg34", "dp28", "pzb39", "ptrd41", "legrw36", "rm40"]
## Red: how much the surface faces up. Green: how far away it is, to draw the edges between parts. Blue: covered.
const LOOK := """
shader_type spatial;
render_mode unshaded, cull_disabled;
varying vec3 at;
varying vec3 n;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz); }
void fragment() {
	vec3 c = vec3(n.y * 0.5 + 0.5, clamp(at.x / 3.0 + 0.5, 0.0, 1.0), 1.0);
	ALBEDO = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}
"""


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var out := OS.get_cmdline_user_args()[0]
	var factions: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/factions.json"))
	var weapons: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/weapons.json"))
	var vehicles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/vehicles.json"))
	var vp := SubViewport.new()
	vp.size = SIZE
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color.BLACK
	vp.add_child(env)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	vp.add_child(cam)
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = LOOK
	for id in GUNS + vehicles.keys():
		if id is String and id.begins_with("_"):
			continue
		var stage := Node3D.new()
		vp.add_child(stage)
		var mid := Vector3(0, 1.2, 0)
		if weapons.has(id):
			var w: Dictionary = weapons[id]
			var parts: Dictionary = load("res://scripts/units/weapon_mesh.gd").get_weapon(str(w["name"]), str(w["type"]))
			var mi := MeshInstance3D.new()
			mi.mesh = parts["mesh"] if parts.has("mesh") else parts["all"]
			stage.add_child(mi)
			var box := mi.get_aabb()
			mid = box.get_center()
			cam.size = maxf(box.size.z, box.size.y * 2.0) * 1.08
		else:
			var tank = Tank3D.new()
			tank.height_fn = func(_p: Vector3) -> float: return 0.0
			stage.add_child(tank)
			tank.build(vehicles[id], factions["germany" if str(id).begins_with("pz") else "soviet"], 0)
			cam.size = float(vehicles[id]["length"]) * 1.5
			for k in range(6):
				tank.tick(0.05, 0.0)
				await process_frame
			if tank.commander_fig != null:
				tank.commander_fig.visible = false
			if tank.commander != null:
				tank.commander.visible = false
		for n in stage.find_children("*", "", true, false):
			if n is Label3D or n is Decal or n is Sprite3D or str(n.name).contains("Opt_"):
				n.visible = false
			elif n is GeometryInstance3D:
				n.material_override = mat
		cam.look_at_from_position(mid + Vector3(8, 0, 0), mid)
		await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png("%s/%s.png" % [out, id])
		stage.queue_free()
		await process_frame
	print("done")
	quit()
