extends SceneTree
## Pack the original frontal portrait references for close-range facial detail.
func _initialize() -> void:
	var out := "res://assets/textures/soldiers/faces"
	DirAccess.make_dir_recursive_absolute(out)
	for file in DirAccess.get_files_at("res://assets/refs/faces"):
		if file.ends_with("_front.png"):
			var img := Image.load_from_file("res://assets/refs/faces/" + file)
			if img == null or img.save_webp(out + "/" + file.trim_suffix("_front.png") + ".webp", true, 0.94) != OK:
				push_error(file)
				quit(1)
				return
	quit()
