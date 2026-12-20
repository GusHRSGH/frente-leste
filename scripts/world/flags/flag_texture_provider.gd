class_name FlagTextureProvider
extends RefCounted
## Loads external flag PNGs if present in res://assets/flags/, otherwise generates sharp 512x320
## weathered military campaign cloth textures (linen weave, stitched hem, sun fade, lower dirt,
## brass grommets on hoist edge):
## - GERMAN:  Feldgrau infantry banner with Iron Cross (Eisernes Kreuz) or Balkenkreuz (NO swastika)
## - SOVIET:  Aged crimson banner with detailed Coat of Arms (wheat wreath, rising sun, globe, red star)
## - NEUTRAL: Weathered light-grey/beige canvas with clean tactical neutral marking

static var _cache: Dictionary = {}


static func get_texture(faction: String, cfg: FlagConfig = null) -> Texture2D:
	var key := faction.to_upper()
	var variant := cfg.german_variant if cfg != null else "IRON_CROSS"
	var cache_key := "%s_%s" % [key, variant] if key == "GERMAN" else key
	if _cache.has(cache_key):
		return _cache[cache_key]

	var ext_path: String = str(FlagConfig.EXTERNAL_TEXTURES.get(key, ""))
	if ext_path != "" and ResourceLoader.exists(ext_path):
		var ext := load(ext_path)
		if ext is Texture2D:
			_cache[cache_key] = ext
			return ext

	var tex: ImageTexture
	match key:
		"GERMAN":
			tex = _build_german_flag(variant, cfg.german_waffenfarbe_stripe if cfg != null else true)
		"SOVIET":
			tex = _build_soviet_flag()
		_:
			tex = _build_neutral_flag()
	_cache[cache_key] = tex
	return tex


# ---------------------------------------------------------------- 1. GERMAN (Iron Cross / Balkenkreuz)

static func _build_german_flag(variant: String, waffenfarbe: bool) -> ImageTexture:
	var w := 512; var h := 320
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var bg := Color(0.22, 0.25, 0.21)       # dark feldgrau infantry cloth
	var off_white := Color(0.88, 0.86, 0.81)
	var charcoal := Color(0.08, 0.09, 0.09)
	img.fill(bg)

	# Thin horizontal infantry Waffenfarbe white stripe + dark trim
	if waffenfarbe:
		_fill_rect(img, 0, h / 2 - 18, w, 36, charcoal)
		_fill_rect(img, 0, h / 2 - 12, w, 24, off_white)
		_fill_rect(img, 0, h / 2 - 4, w, 8, charcoal)

	var cx := int(w * 0.50)
	var cy := int(h * 0.50)
	if variant == "BALKENKREUZ":
		# Straight black cross outlined in crisp off-white
		_fill_rect(img, cx - 28, cy - 86, 56, 172, off_white)
		_fill_rect(img, cx - 86, cy - 28, 172, 56, off_white)
		_fill_rect(img, cx - 20, cy - 78, 40, 156, charcoal)
		_fill_rect(img, cx - 78, cy - 20, 156, 40, charcoal)
		_fill_rect(img, cx - 14, cy - 72, 28, 144, off_white)
		_fill_rect(img, cx - 72, cy - 14, 144, 28, off_white)
		_fill_rect(img, cx - 10, cy - 68, 20, 136, charcoal)
		_fill_rect(img, cx - 68, cy - 10, 136, 20, charcoal)
	else:
		# Classic flared Eisernes Kreuz (Iron Cross) — white border + black core
		_draw_iron_cross(img, cx, cy, 88.0, off_white)
		_draw_iron_cross(img, cx, cy, 78.0, charcoal)
		_draw_iron_cross(img, cx, cy, 66.0, off_white)
		_draw_iron_cross(img, cx, cy, 58.0, charcoal)

	_apply_cloth_weathering(img, 194101)
	return ImageTexture.create_from_image(img)


static func _draw_iron_cross(img: Image, cx: int, cy: int, arm_len: float, col: Color) -> void:
	var w := img.get_width(); var h := img.get_height()
	var r := int(ceil(arm_len))
	for py in range(maxi(0, cy - r), mini(h - 1, cy + r) + 1):
		var dy := absf(float(py - cy))
		for px in range(maxi(0, cx - r), mini(w - 1, cx + r) + 1):
			var dx := absf(float(px - cx))
			if dx > arm_len or dy > arm_len:
				continue
			# Flared Maltese/Iron Cross arm profile
			var half_w_x := 14.0 + pow(dx / arm_len, 1.45) * 28.0
			var half_w_y := 14.0 + pow(dy / arm_len, 1.45) * 28.0
			if dy <= half_w_x or dx <= half_w_y:
				img.set_pixel(px, py, col)


# ---------------------------------------------------------------- 2. SOVIET (Coat of Arms)

static func _build_soviet_flag() -> ImageTexture:
	var w := 512; var h := 320
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var crimson := Color(0.52, 0.125, 0.11)  # aged washed crimson (#85201C)
	var gold := Color(0.78, 0.62, 0.24)      # aged metallic ochre gold
	var gold_hi := Color(0.88, 0.74, 0.34)
	var red_ribbon := Color(0.62, 0.14, 0.11)
	var globe_col := Color(0.68, 0.56, 0.28)
	img.fill(crimson)

	var cx := int(w * 0.44)  # slightly toward hoist side for classic campaign banner look
	var cy := int(h * 0.52)

	# 1. Rising sun & rays at bottom of emblem
	_fill_circle(img, cx, cy + 48, 22.0, gold_hi)
	for ri in range(9):
		var a := lerpf(-PI * 0.85, -PI * 0.15, float(ri) / 8.0)
		_draw_line_px(img, Vector2(cx, cy + 46), Vector2(cx + cos(a) * 52.0, cy + 46 + sin(a) * 44.0), 1.6, gold)

	# 2. Central globe with latitude/longitude meridians
	_fill_circle(img, cx, cy - 2, 34.0, Color(0.36, 0.16, 0.12))
	_draw_ring(img, cx, cy - 2, 34.0, 2.5, gold)
	for lat in [-18, -6, 6, 18]:
		var span := sqrt(maxf(0.0, 33.0 * 33.0 - float(lat * lat)))
		_draw_line_px(img, Vector2(cx - span, cy - 2 + lat), Vector2(cx + span, cy - 2 + lat), 1.0, globe_col)
	for lon in [-16, 0, 16]:
		_draw_line_px(img, Vector2(cx + lon, cy - 34), Vector2(cx + lon, cy + 30), 1.0, globe_col)

	# 3. Wheat wreath framing left and right arcs + red ribbon bands
	for side_v in [-1.0, 1.0]:
		var side: float = float(side_v)
		for i in range(18):
			var t := float(i) / 17.0
			var ang := lerpf(PI * 0.42, -PI * 0.36, t)
			var wx: float = float(cx) + side * (56.0 + sin(t * PI) * 18.0) * cos(ang * 0.35)
			var wy := float(cy) + 64.0 - t * 124.0
			_fill_circle(img, int(wx), int(wy), 8.5, gold)
			_fill_circle(img, int(wx + side * 4.0), int(wy - 2.0), 4.5, gold_hi)
		# Red ribbon wraps binding the wheat sheaves
		for ry in [-34, -8, 18, 42]:
			var rx := cx + int(side * (62.0 - absf(float(ry)) * 0.15))
			_fill_rect(img, rx - 10, cy + ry - 4, 20, 8, red_ribbon)
			_fill_rect(img, rx - 10, cy + ry - 4, 20, 2, gold)

	# Bottom ribbon knot tying both wheat sheaves
	_fill_rect(img, cx - 34, cy + 56, 68, 12, red_ribbon)
	_fill_rect(img, cx - 34, cy + 56, 68, 2, gold)

	# 4. Central golden emblem over the globe
	_draw_ring(img, cx, cy - 2, 17.0, 3.0, gold_hi)
	_draw_line_px(img, Vector2(cx - 16, cy + 12), Vector2(cx + 16, cy - 16), 3.2, gold_hi)
	_draw_line_px(img, Vector2(cx - 12, cy - 12), Vector2(cx + 14, cy + 12), 2.8, gold_hi)

	# 5. Five-pointed red star outlined in gold at the crest
	_draw_star(img, cx, cy - 76, 17.0, 7.0, gold_hi)
	_draw_star(img, cx, cy - 76, 13.0, 5.2, Color(0.70, 0.13, 0.10))

	_apply_cloth_weathering(img, 194102)
	return ImageTexture.create_from_image(img)


# ---------------------------------------------------------------- 3. NEUTRAL

static func _build_neutral_flag() -> ImageTexture:
	var w := 512; var h := 320
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var canvas := Color(0.71, 0.69, 0.64)  # #B5B0A3 weathered off-white/beige
	var mark := Color(0.42, 0.41, 0.38)
	img.fill(canvas)

	# Discreet geometric neutral diamond mark
	var cx := w / 2; var cy := h / 2
	for s in range(-42, 43):
		var span := 42 - absi(s)
		_fill_rect(img, cx - span, cy + s, 4, 1, mark)
		_fill_rect(img, cx + span - 4, cy + s, 4, 1, mark)

	_apply_cloth_weathering(img, 194103)
	return ImageTexture.create_from_image(img)


# ---------------------------------------------------------------- Linen Weave, Hem, Dirt & Grommets

static func _apply_cloth_weathering(img: Image, seed_val: int) -> void:
	var w := img.get_width(); var h := img.get_height()
	var noise := FastNoiseLite.new()
	noise.seed = seed_val
	noise.frequency = 0.018

	for py in range(h):
		var vy := float(py) / float(h - 1)
		# Lower-fly grime gradient
		var grime := smoothstep(0.58, 1.0, vy) * 0.24
		for px in range(w):
			var ux := float(px) / float(w - 1)
			var c := img.get_pixel(px, py)
			# Fine linen warp/weft fabric weave
			var weave := (((px & 1) ^ (py & 1)) * 0.045 - 0.022)
			# Subtle sun fade toward outer fly + organic wear patches
			var wear := noise.get_noise_2d(float(px), float(py)) * 0.07
			var sun_fade := ux * 0.06
			var dirt := grime * (0.45 + 0.55 * ux)
			c.r = clampf(c.r + weave + wear + sun_fade - dirt, 0.0, 1.0)
			c.g = clampf(c.g + weave + wear + sun_fade - dirt * 1.05, 0.0, 1.0)
			c.b = clampf(c.b + weave + wear + sun_fade - dirt * 1.15, 0.0, 1.0)

			# Stitched hem border & reinforced hoist strip (left edge x < 18)
			if px < 18:
				c = c.darkened(0.14)
				if px == 16 and (py % 6) < 3:
					c = c.lightened(0.18)
			elif px > w - 10 or py < 8 or py > h - 8:
				c = c.darkened(0.10)
				if (px == w - 9 or py == 7 or py == h - 7) and ((px + py) % 6) < 3:
					c = c.lightened(0.12)
			img.set_pixel(px, py, c)

	# Metallic brass/iron grommets at top and bottom of hoist edge
	for gy in [26, h - 26]:
		_draw_ring(img, 9, gy, 6.5, 2.2, Color(0.55, 0.48, 0.34))
		_fill_circle(img, 9, gy, 3.2, Color(0.08, 0.08, 0.08))


static func _fill_rect(img: Image, x0: int, y0: int, rw: int, rh: int, col: Color) -> void:
	var w := img.get_width(); var h := img.get_height()
	for py in range(maxi(0, y0), mini(h, y0 + rh)):
		for px in range(maxi(0, x0), mini(w, x0 + rw)):
			img.set_pixel(px, py, col)


static func _fill_circle(img: Image, cx: int, cy: int, rad: float, col: Color) -> void:
	var w := img.get_width(); var h := img.get_height()
	var r := int(ceil(rad))
	for py in range(maxi(0, cy - r), mini(h - 1, cy + r) + 1):
		var dy := float(py - cy)
		for px in range(maxi(0, cx - r), mini(w - 1, cx + r) + 1):
			var dx := float(px - cx)
			if dx * dx + dy * dy <= rad * rad:
				img.set_pixel(px, py, col)


static func _draw_ring(img: Image, cx: int, cy: int, rad: float, thick: float, col: Color) -> void:
	var w := img.get_width(); var h := img.get_height()
	var r := int(ceil(rad + thick))
	for py in range(maxi(0, cy - r), mini(h - 1, cy + r) + 1):
		var dy := float(py - cy)
		for px in range(maxi(0, cx - r), mini(w - 1, cx + r) + 1):
			var dx := float(px - cx)
			var d := sqrt(dx * dx + dy * dy)
			if absf(d - rad) <= thick * 0.5:
				img.set_pixel(px, py, col)


static func _draw_line_px(img: Image, a: Vector2, b: Vector2, half_w: float, col: Color) -> void:
	var steps := maxi(4, int(a.distance_to(b)))
	for i in range(steps + 1):
		var p := a.lerp(b, float(i) / float(steps))
		_fill_circle(img, int(p.x), int(p.y), half_w, col)


static func _draw_star(img: Image, cx: int, cy: int, r_out: float, r_in: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(10):
		var a := -PI * 0.5 + float(i) * PI / 5.0
		var r := r_out if (i % 2 == 0) else r_in
		pts.append(Vector2(float(cx) + cos(a) * r, float(cy) + sin(a) * r))
	var rad := int(ceil(r_out))
	var w := img.get_width(); var h := img.get_height()
	for py in range(maxi(0, cy - rad), mini(h - 1, cy + rad) + 1):
		for px in range(maxi(0, cx - rad), mini(w - 1, cx + rad) + 1):
			if Geometry2D.is_point_in_polygon(Vector2(float(px), float(py)), pts):
				img.set_pixel(px, py, col)
