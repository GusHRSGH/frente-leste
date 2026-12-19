class_name MapPreview2D
extends Control
## Real-time 2D topographic military map preview rendered directly from a MapBlueprint.
## Supports layer inspection debug modes: ALL, ELEV, MASK, ROADS, URBAN, OBJ.

var blueprint: MapBlueprint
var debug_layer := "ALL"  # ALL | ELEV | MASK | ROADS | URBAN | OBJ
var _tex: ImageTexture
var _img_res := 192


func _ready() -> void:
	custom_minimum_size = Vector2(248, 248)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_blueprint(bp: MapBlueprint) -> void:
	blueprint = bp
	_bake_base_texture()
	queue_redraw()


func set_debug_layer(layer: String) -> void:
	debug_layer = layer
	_bake_base_texture()
	queue_redraw()


func _bake_base_texture() -> void:
	if blueprint == null:
		return
	var pal: Dictionary = MapGenConfig.BIOME_PALETTE.get(str(blueprint.params.get("biome", "WINTER")), MapGenConfig.BIOME_PALETTE["WINTER"])
	var c_low: Color = pal["land_low"]
	var c_high: Color = pal["land_high"]
	var c_cont: Color = pal["contour"]
	var c_water: Color = pal["water"]
	var c_bank: Color = pal["water_bank"]
	var c_woods: Color = pal["woods"]

	var w := _img_res
	var img := Image.create(w, w, false, Image.FORMAT_RGBA8)
	var max_h := maxf(2.0, blueprint.max_elev_m)
	var contour_step := maxf(1.6, max_h / 7.5)
	var sun := Vector2(-0.65, -0.76).normalized()

	for py in range(w):
		var vz := float(py) / float(w - 1)
		var wz := lerpf(-blueprint.half_m, blueprint.half_m, vz)
		for px in range(w):
			var ux := float(px) / float(w - 1)
			var wx := lerpf(-blueprint.half_m, blueprint.half_m, ux)
			var h := blueprint.sample_height(wx, wz)
			var h_norm := clampf(h / max_h, 0.0, 1.0)

			if debug_layer == "MASK":
				var g := blueprint.world_to_grid(wx, wz)
				var ex := blueprint.exclusion_mask[blueprint.idx(int(round(g.x)), int(round(g.y)))]
				var mc := Color(0.14, 0.16, 0.18)
				if (ex & 2) != 0:
					mc = Color(0.22, 0.48, 0.78)  # water
				elif (ex & 1) != 0:
					mc = Color(0.86, 0.68, 0.25)  # road
				elif (ex & 4) != 0:
					mc = Color(0.82, 0.34, 0.28)  # urban
				elif (ex & 8) != 0:
					mc = Color(0.32, 0.78, 0.44)  # spawn
				img.set_pixel(px, py, mc)
				continue

			# Directional hillshade
			var hx := blueprint.sample_height(wx + 6.0, wz) - h
			var hz := blueprint.sample_height(wx, wz + 6.0) - h
			var shade := clampf(1.0 + (hx * sun.x + hz * sun.y) * 0.24, 0.78, 1.18)

			var col := c_low.lerp(c_high, h_norm) * shade
			if debug_layer == "ELEV":
				col = Color(0.18, 0.24, 0.28).lerp(Color(0.92, 0.86, 0.68), h_norm) * shade

			# Subtle topographic contour lines
			if h > 0.2:
				var f := fmod(h, contour_step)
				if f < 0.19:
					col = col.lerp(Color(c_cont.r, c_cont.g, c_cont.b), c_cont.a)

			# Woods granulated texture
			if debug_layer == "ALL":
				var wd := blueprint.sample_woods(wx, wz)
				if wd > 0.08:
					var grain := float(((px * 73856093) ^ (py * 19349663)) & 255) / 255.0
					if grain < wd * 0.88 + 0.12:
						col = col.lerp(Color(c_woods.r, c_woods.g, c_woods.b), c_woods.a * (0.55 + 0.45 * grain))

			# River water & defined banks
			if debug_layer in ["ALL", "ROADS", "OBJ"]:
				var rv := blueprint.sample_river(wx, wz)
				if rv > 0.28:
					col = c_water.lerp(c_bank, clampf((0.55 - rv) * 2.2, 0.0, 0.55))
				elif rv > 0.10:
					col = col.lerp(c_bank, 0.55)

			col.a = 1.0
			img.set_pixel(px, py, col)

	if _tex == null:
		_tex = ImageTexture.create_from_image(img)
	else:
		_tex.update(img)


func _world_to_rect(wp: Vector2, r: Rect2) -> Vector2:
	var u := (wp.x + blueprint.half_m) / maxf(1.0, blueprint.size_m)
	var v := (wp.y + blueprint.half_m) / maxf(1.0, blueprint.size_m)
	return Vector2(r.position.x + u * r.size.x, r.position.y + v * r.size.y)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.08, 0.09, 0.10, 0.95), true)
	if blueprint == null or _tex == null:
		return

	var pad := 3.0
	var mr := Rect2(pad, pad, size.x - pad * 2.0, size.y - pad * 2.0)
	draw_texture_rect(_tex, mr, false)

	var pal: Dictionary = MapGenConfig.BIOME_PALETTE.get(str(blueprint.params.get("biome", "WINTER")), MapGenConfig.BIOME_PALETTE["WINTER"])

	# 1. Agricultural field / bocage hedge lines
	if debug_layer == "ALL":
		var fl: Color = pal["field_line"]
		for h in blueprint.field_hedges:
			draw_line(_world_to_rect(h["a"], mr), _world_to_rect(h["b"], mr), fl, 1.0, true)

	# 2. Road network + bridges
	if debug_layer in ["ALL", "ROADS", "MASK"]:
		for rd in blueprint.roads:
			var pts: PackedVector2Array = rd["pts"]
			if pts.size() < 2:
				continue
			var mapped := PackedVector2Array()
			for p in pts:
				mapped.append(_world_to_rect(p, mr))
			var tier := int(rd["tier"])
			var col: Color = pal["road_main"] if tier == 1 else pal["road_sec"]
			if debug_layer == "ROADS":
				col = Color(0.95, 0.68, 0.24) if tier == 1 else Color(0.86, 0.84, 0.78)
			draw_polyline(mapped, col, 2.2 if tier == 1 else 1.3, true)
		for br in blueprint.bridges:
			var bp := _world_to_rect(br["pos"], mr)
			draw_rect(Rect2(bp - Vector2(3.5, 3.5), Vector2(7.0, 7.0)), Color(0.18, 0.16, 0.14), true)
			draw_rect(Rect2(bp - Vector2(3.5, 3.5), Vector2(7.0, 7.0)), Color(0.92, 0.86, 0.72), false, 1.0)

	# 3. Urban buildings (rotated dark footprints)
	if debug_layer in ["ALL", "URBAN"]:
		var px_per_m := mr.size.x / maxf(1.0, blueprint.size_m)
		for b in blueprint.buildings:
			var center := _world_to_rect(b["pos"], mr)
			var sz: Vector2 = b["size"] * px_per_m
			var hw := maxf(1.5, sz.x * 0.5)
			var hh := maxf(1.3, sz.y * 0.5)
			var yaw: float = float(b["yaw"])
			var ca := cos(yaw); var sa := sin(yaw)
			var poly := PackedVector2Array()
			for corner in [Vector2(-hw, -hh), Vector2(hw, -hh), Vector2(hw, hh), Vector2(-hw, hh)]:
				poly.append(center + Vector2(corner.x * ca - corner.y * sa, corner.x * sa + corner.y * ca))
			var bcol: Color = pal["industry"] if str(b["kind"]) == "factory" else pal["building"]
			if debug_layer == "URBAN":
				bcol = Color(0.95, 0.58, 0.24) if str(b["kind"]) == "factory" else Color(0.94, 0.92, 0.86)
			draw_colored_polygon(poly, bcol)

	# 4. Spawns & Capture Objectives (A, B, C)
	if debug_layer in ["ALL", "OBJ"]:
		var font := UiKit.mono()
		for sp in blueprint.spawns:
			var p := _world_to_rect(sp["pos"], mr)
			var sc := Color(0.32, 0.76, 0.45, 0.92) if int(sp["team"]) == 0 else Color(0.84, 0.34, 0.30, 0.92)
			draw_circle(p, 5.5, Color(0.06, 0.07, 0.08, 0.75))
			draw_circle(p, 3.8, sc)
		for obj in blueprint.objectives:
			var p := _world_to_rect(obj["pos"], mr)
			var d := 6.0
			var dia := PackedVector2Array([p + Vector2(0, -d), p + Vector2(d, 0), p + Vector2(0, d), p + Vector2(-d, 0)])
			draw_colored_polygon(dia, Color(0.07, 0.08, 0.10, 0.88))
			draw_polyline(PackedVector2Array([dia[0], dia[1], dia[2], dia[3], dia[0]]), Color(0.92, 0.72, 0.34, 0.95), 1.3, true)
			draw_string(font, p + Vector2(-3.5, 3.5), str(obj["letter"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.95, 0.93, 0.88))

	# Outer crisp map frame
	draw_rect(r, Color(1, 1, 1, 0.22), false, 1.0)
	draw_rect(mr, Color(0, 0, 0, 0.45), false, 1.0)
