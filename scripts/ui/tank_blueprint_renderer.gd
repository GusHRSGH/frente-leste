class_name TankBlueprintRenderer
extends RefCounted
## Generates crisp, cached top-down technical blueprint textures (hull + rotating turret separately)
## directly from each tank's actual 3D GLB mesh geometry so the HUD schematic matches every single
## WWII vehicle model (Pz II, Pz 38(t), Pz III, Pz IV, T-26, BT-7, T-34, KV-1, T-40, T-60).

const TEX_SIZE := 192
static var _cache: Dictionary = {}  # kind -> {hull_tex, turret_tex, extent, turret_local_xz}


static func get_blueprint(kind: String, model: Node3D, def: Dictionary) -> Dictionary:
	if _cache.has(kind):
		return _cache[kind]
	var data := _render_model(model, def)
	_cache[kind] = data
	return data


static func _render_model(model: Node3D, def: Dictionary) -> Dictionary:
	var L_: float = float(def.get("length", 5.0))
	var W_: float = float(def.get("width", 2.4))
	var muzzle_len: float = float(def.get("muzzle", 2.6))
	# Generous square half-extent in unscaled model metres so even long barrels fit cleanly
	var extent := maxf(maxf(L_, W_) * 0.62, muzzle_len + 0.95)
	var hull_tris: Array = []
	var turret_tris: Array = []
	var turret_node: Node3D = model.turret if (model != null and "turret" in model) else null
	var body_node: Node3D = model.body if (model != null and "body" in model and model.body != null) else model
	var cmd_fig: Node = model.commander_fig if (model != null and "commander_fig" in model) else null
	var tp_arr: Array = def.get("turret", {}).get("pos", [0.0, 1.5, 0.0])
	var turret_xz := Vector2(float(tp_arr[0]), float(tp_arr[2]))

	if model != null:
		# Temporarily read turret position in model-unscaled space
		if turret_node != null:
			var t_rel := _rel_transform(turret_node, model, false)
			turret_xz = Vector2(t_rel.origin.x, t_rel.origin.z)
		# Walk hull meshes (everything outside turret & commander)
		_collect_tris(model, model, turret_node, cmd_fig, Transform3D.IDENTITY, hull_tris, false)
		# Walk turret + gun meshes in turret-local neutral pose (yaw=0, pitch=0)
		if turret_node != null:
			_collect_turret_tris(turret_node, cmd_fig, Transform3D.IDENTITY, turret_tris)

	var hull_tex := _rasterize(hull_tris, extent, false)
	var turret_tex := _rasterize(turret_tris, extent, true)
	return {
		"hull_tex": hull_tex,
		"turret_tex": turret_tex,
		"extent": extent,
		"turret_xz": turret_xz,
	}


static func _rel_transform(node: Node3D, root: Node3D, ignore_rot_on_root := false) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != root:
		if cur is Node3D:
			var n3 := cur as Node3D
			xf = n3.transform * xf
		cur = cur.get_parent()
	if ignore_rot_on_root:
		xf.basis = Basis.IDENTITY
	return xf


static func _collect_tris(node: Node, root: Node, skip_branch: Node, skip_cmd: Node, parent_xf: Transform3D, out: Array, include_self: bool) -> void:
	if node == null or node == skip_branch or node == skip_cmd:
		return
	var cur_xf := parent_xf
	if include_self and node is Node3D:
		cur_xf = parent_xf * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).visible:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var faces := mi.mesh.get_faces()
			var i := 0
			while i + 2 < faces.size():
				out.append([cur_xf * faces[i], cur_xf * faces[i + 1], cur_xf * faces[i + 2]])
				i += 3
	for ch in node.get_children():
		_collect_tris(ch, root, skip_branch, skip_cmd, cur_xf, out, true)


static func _collect_turret_tris(node: Node, skip_cmd: Node, parent_xf: Transform3D, out: Array, is_root := true) -> void:
	if node == null or node == skip_cmd:
		return
	var cur_xf := parent_xf
	if not is_root and node is Node3D:
		var n3 := node as Node3D
		# Keep gun pitch neutral (0) when building the top-down blueprint so barrel length stays consistent
		var xf := n3.transform
		if n3.name.to_lower().contains("gun") or n3.name.to_lower().contains("barrel"):
			xf = Transform3D(Basis.IDENTITY.scaled(n3.scale), n3.position)
		cur_xf = parent_xf * xf
	if node is MeshInstance3D and (node as MeshInstance3D).visible:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var faces := mi.mesh.get_faces()
			var i := 0
			while i + 2 < faces.size():
				out.append([cur_xf * faces[i], cur_xf * faces[i + 1], cur_xf * faces[i + 2]])
				i += 3
	for ch in node.get_children():
		_collect_turret_tris(ch, skip_cmd, cur_xf, out, false)


static func _rasterize(tris: Array, extent: float, is_turret: bool) -> ImageTexture:
	var n := TEX_SIZE
	var zbuf := PackedFloat32Array()
	zbuf.resize(n * n)
	zbuf.fill(-1e9)
	var shade := PackedFloat32Array()
	shade.resize(n * n)
	shade.fill(0.0)

	var light_dir := Vector3(-0.38, 0.85, -0.36).normalized()
	var inv_2e := float(n - 1) / (extent * 2.0)

	for tri in tris:
		var v0: Vector3 = tri[0]
		var v1: Vector3 = tri[1]
		var v2: Vector3 = tri[2]
		var fn := (v1 - v0).cross(v2 - v0)
		var flen := fn.length()
		if flen < 1e-6:
			continue
		fn /= flen
		# Top-down orthographic projection: skip downward-facing undersides
		var ny := absf(fn.y)
		if fn.y < -0.22:
			continue
		var nl := clampf(absf(fn.dot(light_dir)) * 0.58 + ny * 0.42, 0.22, 1.0)

		var p0 := Vector2((v0.x + extent) * inv_2e, (v0.z + extent) * inv_2e)
		var p1 := Vector2((v1.x + extent) * inv_2e, (v1.z + extent) * inv_2e)
		var p2 := Vector2((v2.x + extent) * inv_2e, (v2.z + extent) * inv_2e)

		var minx := clampi(int(floor(minf(p0.x, minf(p1.x, p2.x)))), 0, n - 1)
		var maxx := clampi(int(ceil(maxf(p0.x, maxf(p1.x, p2.x)))), 0, n - 1)
		var miny := clampi(int(floor(minf(p0.y, minf(p1.y, p2.y)))), 0, n - 1)
		var maxy := clampi(int(ceil(maxf(p0.y, maxf(p1.y, p2.y)))), 0, n - 1)

		var area := (p1.x - p0.x) * (p2.y - p0.y) - (p2.x - p0.x) * (p1.y - p0.y)
		if absf(area) < 1e-4:
			continue
		var inv_area := 1.0 / area

		for py in range(miny, maxy + 1):
			var fy := float(py) + 0.5
			var row := py * n
			for px in range(minx, maxx + 1):
				var fx := float(px) + 0.5
				var w0 := ((p1.x - fx) * (p2.y - fy) - (p2.x - fx) * (p1.y - fy)) * inv_area
				var w1 := ((p2.x - fx) * (p0.y - fy) - (p0.x - fx) * (p2.y - fy)) * inv_area
				var w2 := 1.0 - w0 - w1
				if w0 < -0.002 or w1 < -0.002 or w2 < -0.002:
					continue
				var y_h := w0 * v0.y + w1 * v1.y + w2 * v2.y
				var idx := row + px
				if y_h > zbuf[idx]:
					zbuf[idx] = y_h
					shade[idx] = nl

	# Convert depth & normal shading into a crisp tactical blueprint texture with silhouette & crease lines
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var base_lo := Color(0.14, 0.17, 0.16, 0.94) if not is_turret else Color(0.20, 0.24, 0.22, 0.96)
	var base_hi := Color(0.32, 0.37, 0.34, 0.96) if not is_turret else Color(0.44, 0.49, 0.45, 0.98)
	var edge_col := Color(0.84, 0.88, 0.82, 0.98) if is_turret else Color(0.72, 0.78, 0.72, 0.95)
	var crease_col := Color(0.68, 0.74, 0.68, 0.95)

	for py in range(n):
		var row := py * n
		for px in range(n):
			var idx := row + px
			var h := zbuf[idx]
			if h < -1e8:
				img.set_pixel(px, py, Color(0, 0, 0, 0))
				continue
			# Check outer silhouette edge & internal height creases (hatches, grilles, mantlet, tracks)
			var is_outer := false
			var max_dh := 0.0
			for dy: int in [-1, 0, 1]:
				var ny_i: int = py + dy
				for dx: int in [-1, 0, 1]:
					if dx == 0 and dy == 0:
						continue
					var nx_i: int = px + dx
					if nx_i < 0 or nx_i >= n or ny_i < 0 or ny_i >= n:
						is_outer = true
					else:
						var nh := zbuf[ny_i * n + nx_i]
						if nh < -1e8:
							is_outer = true
						else:
							max_dh = maxf(max_dh, absf(h - nh))
			if is_outer:
				img.set_pixel(px, py, edge_col)
			else:
				var c := base_lo.lerp(base_hi, shade[idx])
				if max_dh > 0.14:
					c = c.lerp(crease_col, clampf((max_dh - 0.14) * 1.4, 0.0, 0.55))
				img.set_pixel(px, py, c)
	return ImageTexture.create_from_image(img)
