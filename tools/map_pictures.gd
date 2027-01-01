extends SceneTree
## The pictures of the battlefields for the menu (assets/ui/maps): taken on the ground itself, men and vehicles away.
##   godot --path . --resolution 1600x900 --fixed-fps 30 -s tools/map_pictures.gd -- --map=winter_steppe --map-seed=1941
##     --weather=2 --spectator --out=FOLDER [--views=x,z,heading,distance,height;...]
## Writes ID_view0.png, ID_view1.png...  tools/map_pictures.py makes the files of the game from them.
## What is worth seeing on each: a village, a river, a ruin. No sky, the game never shows it either.
const VIEWS := {
	"eastern_sector_1941": "-105,-22,60,70,27;0,45,0,62,25;-60,-20,20,60,26;0,-20,40,70,30",
	"winter_steppe": "-210,-75,60,80,30;-180,-60,110,70,26;-120,-100,20,80,30;-240,-90,-40,70,28",
	"summer_forest": "-50,22,60,55,24;20,-90,170,60,26;40,-110,120,60,26;-90,10,20,60,26",
	"rasputitsa_1941": "105,20,-50,70,27;120,10,20,60,26;0,-90,170,70,28;90,0,-110,60,26",
	"sandbox_flat": "95,10,-50,80,32;60,40,-90,80,30",
}


func _init(): go()
func arg(k: String, d := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + k + "="):
			return a.get_slice("=", 1)
	return d
func shot(path: String) -> void:
	for i in 14:
		await process_frame
	root.get_texture().get_image().save_png(path)
func go():
	await process_frame
	change_scene_to_file("res://scenes/main.tscn")
	for i in 60:
		await process_frame
	var b = current_scene
	while not b.ready_done:
		await process_frame
	for i in 40:
		await process_frame
	for n in root.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	for n in b.find_children("*", "", true, false):  # nobody has come yet, and nothing is hidden
		if n.get_script() != null and "fow" in str(n.get_script().resource_path).to_lower() and "visible" in n:
			n.visible = false
	for s in b.soldiers + b.tanks:
		s.visible = false
	b.process_mode = Node.PROCESS_MODE_DISABLED
	var id := arg("map")
	var out := arg("out")
	DirAccess.make_dir_recursive_absolute(out)
	var ground := func(x: float, z: float) -> float: return b.terrain.height_at(x, z)
	var cam := Camera3D.new()
	cam.far = 3000.0
	root.add_child(cam)
	cam.current = true
	var views := arg("views", VIEWS.get(id, "0,0,0,70,28"))
	var n := 0
	for v in views.split(";"):
		var p := v.split_floats(",")
		var at := Vector3(p[0], ground.call(p[0], p[1]) + 2.0, p[1])
		var yaw := deg_to_rad(p[2])
		cam.fov = 38.0
		cam.look_at_from_position(at + Vector3(sin(yaw) * p[3], p[4], cos(yaw) * p[3]), at, Vector3.UP)
		await shot("%s/%s_view%d.png" % [out, id, n])
		n += 1
	print("SAVED ", id)
	quit()
