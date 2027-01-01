extends SceneTree
## Takes the pictures of the loading screen out of the opening: the column on the road, without flag, tank or lettering.
## The flag stays out because the player may change it in the options, and a picture would not follow.
##   godot --path . --resolution 1920x1080 --fixed-fps 30 -s tools/loading_shots.gd -- --menu --menu-hour=0 --menu-side=0
##     --menu-place=1 --menu-road=0 --eye=-13,0.35,-2.2 --at=-6.5,1.45,-7.4 --fov=38 --wait=20 --out=FOLDER/de_1.png
## --wide=3840 for the art of .github/ (tools/promo_art.py).
## Then  python tools/loading_grade.py FOLDER
## de_1: hour 0. de_2: hour 2, eye -14,0.4,-1.5 at -7,1.3,-7.3 fov 34. de_3: hour 3, eye -12,0.3,-2.6 at -6,1.55,-7.4 fov 40 wait 60.
## su_1: hour 4, as de_1. su_2: hour 3, as de_3, wait 20. su_3: hour 2, as de_2, wait 50. All su_ with --menu-side=1.
func _init(): go()
func arg(k, d := ""):
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + k + "="): return a.get_slice("=", 1)
	return d
func v(s) -> Vector3:
	var p: PackedStringArray = s.split(","); return Vector3(float(p[0]), float(p[1]), float(p[2]))
func hide_flags(n):
	if n is MeshInstance3D and ("flag" in n.name.to_lower() or "banner" in n.name.to_lower()): n.visible = false
	for c in n.get_children(): hide_flags(c)
func go():
	await process_frame
	change_scene_to_file("res://scenes/menu.tscn")
	for i in 130: await process_frame
	var d = current_scene._diorama
	current_scene._ui.visible = false
	hide_flags(d)
	for k in ["_flag_rig", "traffic"]:
		if k in d and d.get(k) is Node3D: d.get(k).visible = false
	d.set_process(false)
	var cam: Camera3D = root.get_camera_3d()
	cam.global_position = d.global_transform * v(arg("eye")); cam.look_at(d.global_transform * v(arg("at"))); cam.fov = float(arg("fov", "36"))
	# the picture has its own size, whatever the window got from Windows
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_size = Vector2i(int(arg("wide", "1920")), int(arg("wide", "1920")) * 9 / 16)
	for i in int(arg("wait", "20")): await process_frame
	root.get_texture().get_image().save_png(arg("out")); print("SAVED"); quit()
