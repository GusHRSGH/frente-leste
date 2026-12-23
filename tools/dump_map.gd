extends SceneTree
## Writes the Eastern Sector of one seed as numbers, for tools/menu_paper.py to draw on paper.
## godot --headless --path . -s tools/dump_map.gd -- OUT.json --autobattle --map=eastern_sector_1941 --mode=capture --map-seed=1941 --seconds=400
const N := 300


func _plain(v):
	if v is Vector2:
		return [snappedf(v.x, 0.1), snappedf(v.y, 0.1)]
	if v is Vector3:
		return [snappedf(v.x, 0.1), snappedf(v.z, 0.1)]
	if v is Rect2:
		return [v.position.x, v.position.y, v.size.x, v.size.y]
	if v is Array or v is PackedVector2Array:
		var a := []
		for e in v:
			a.append(_plain(e))
		return a
	if v is Dictionary:
		var d := {}
		for k in v:
			d[str(k)] = _plain(v[k])
		return d
	return v if v is String or v is float or v is int or v is bool else str(v)


func _initialize() -> void:
	root.get_node("Settings").background = false
	change_scene_to_file("res://scenes/main.tscn")
	while current_scene == null or not current_scene.has_method("active_soldiers") or current_scene.active_soldiers(0).size() < 6:
		await physics_frame
	var b = current_scene
	var out := {"half": b.MAP_HALF, "n": N, "h": [], "road": []}
	for k in ["parcels", "settlements", "plan", "woods", "orchards", "trenches", "flags", "river_spline", "river_half_width", "river_crossings"]:
		out[k] = _plain(b.terrain.layout.get(k, []))
	for y in range(N):
		for x in range(N):
			var wx: float = -b.MAP_HALF + (x + 0.5) * 2.0 * b.MAP_HALF / N
			var wz: float = -b.MAP_HALF + (y + 0.5) * 2.0 * b.MAP_HALF / N
			out["h"].append(snappedf(b.terrain.height_at(wx, wz), 0.01))
	var net = b.terrain.road_net
	if net != null:
		for e in net.segments:
			out["road"].append([_plain(e["a"]), _plain(e["b"]), e["w"], e["level"]])
	var f := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	quit()
