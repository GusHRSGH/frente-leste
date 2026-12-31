extends SceneTree
## The hands drawn by tools/blender/hand_model.py as one skinned mesh for every body.
## G --headless --path . -s tools/hand_mesh.gd -- FOLDER   (the folder with hand.json)
const BodyMesh = preload("res://scripts/units/body_mesh.gd")


func _init() -> void:
	var dir := OS.get_cmdline_user_args()[0]
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/hand.json"))
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uv := PackedVector2Array()
	var bones := PackedInt32Array()
	var w := PackedFloat32Array()
	var tri := PackedInt32Array()
	for side in range(2):
		var inn := 1.0 if side == 0 else -1.0  # the palm looks at the thigh
		var ha: int = BodyMesh.HA_L if side == 0 else BodyMesh.HA_R
		var at: Vector3 = BodyMesh.rest_globals()[ha]
		var ours := [ha - 1, ha]
		for f in range(5):
			ours.append(BodyMesh.FINGER_BASE[side] + f * 2)
			ours.append(BodyMesh.FINGER_BASE[side] + f * 2 + 1)
			ours.append(BodyMesh.FINGER_BASE[side] + 1 if f == 0 else BodyMesh.TIP_BASE + side * 4 + f - 1)
		var from := pos.size()
		for i in range(d["pos"].size()):
			var p: Array = d["pos"][i]
			var n: Array = d["nrm"][i]
			pos.append(at + Vector3(p[0] * inn, p[1], p[2]))
			nrm.append(Vector3(n[0] * inn, n[1], n[2]))
			uv.append(Vector2(d["uv"][i][0], d["uv"][i][1]))
			for k in range(4):
				bones.append(ours[int(d["bones"][i][k])])
				w.append(d["weights"][i][k])
		for t: Array in d["tri"]:  # Godot's front faces run clockwise; the left hand is a mirror image
			tri.append_array([from + int(t[0]), from + int(t[1 if side == 0 else 2]), from + int(t[2 if side == 0 else 1])] if inn < 0.0 else [from + int(t[0]), from + int(t[1]), from + int(t[2])])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = w
	arr[Mesh.ARRAY_INDEX] = tri
	# Whatever way they came: the first triangle that disagrees with its normals turns them all.
	for side in range(2):
		var half := tri.size() / 2
		var votes := 0
		for i in range(side * half, (side + 1) * half, 3):
			var c := (pos[tri[i + 1]] - pos[tri[i]]).cross(pos[tri[i + 2]] - pos[tri[i]])
			votes += 1 if c.dot(nrm[tri[i]]) > 0.0 else -1
		if votes > 0:
			for i in range(side * half, (side + 1) * half, 3):
				var x := tri[i + 1]
				tri[i + 1] = tri[i + 2]
				tri[i + 2] = x
	arr[Mesh.ARRAY_INDEX] = tri
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	print("hands.res ", ResourceSaver.save(m, "res://assets/models/soldiers/hands.res", ResourceSaver.FLAG_COMPRESS), " ", pos.size(), " verts ", tri.size() / 3, " tris")
	quit()
