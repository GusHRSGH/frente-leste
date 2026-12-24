class_name CropMap
extends Node
## What grows where, and what has been trodden down.
## One small texture says where the wheat stands, which way its rows run and the tone of each field.
## An array of small textures keeps every trail through the wheat and the grass: soldiers part it
## where they stand, tanks flatten a lane. The plants (GrassField) and the ground (Terrain) read
## both, so a trail shows up close and from far away. Only the squares that change are sent to the card.

const SoldierScript := preload("res://scripts/units/soldier.gd")
const RES := 256
const MIN_TILE := 96.0
const EVERY := 0.12  # seconds between looks at who has moved

## Colours and shapes shared by the plants and the ground below them.
const GLSL := """
uniform sampler2D field_map : filter_linear, repeat_disable;  // r wheat, g direction of the rows, b tone of the field
uniform sampler2DArray trample : filter_linear, repeat_disable;
uniform float trample_tile = 96.0;
uniform float trample_n = 1.0;
uniform float crop_half = 150.0;
uniform float crop_cells = 301.0;
vec4 crop_at(vec2 p) {
	return textureLod(field_map, ((p + crop_half) / (crop_half * 2.0) * (crop_cells - 1.0) + 0.5) / crop_cells, 0.0);
}
float trod(vec2 p) {
	vec2 q = (p + crop_half) / trample_tile;
	vec2 c = floor(q);
	if (min(c.x, c.y) < 0.0 || max(c.x, c.y) >= trample_n) { return 0.0; }
	return textureLod(trample, vec3(q - c, c.y * trample_n + c.x), 0.0).r;
}
// Fields differ, and no field is one colour: ripe, pale and still greenish parts.
vec3 crop_tint(vec2 p, float tone) {
	float a = fbm3(p * 0.028 + tone * 40.0);
	float b = vnoise(p * 0.21 + 7.0);
	vec3 c = mix(vec3(0.41, 0.335, 0.175), vec3(0.6, 0.52, 0.325), clamp(a * 1.5 - 0.25 + (tone - 0.5) * 0.6, 0.0, 1.0));
	c = mix(c, vec3(0.37, 0.375, 0.17), smoothstep(0.52, 0.74, fbm3(p * 0.04 + 31.0 + tone * 9.0)) * 0.6);
	return c * (0.88 + 0.24 * b);
}
// Parts the wind and the rain have laid down.
float crop_lodged(vec2 p, float tone) { return smoothstep(0.62, 0.71, fbm3(p * 0.062 + tone * 23.0)); }
// Uneven borders: thin and ragged over the last couple of metres.
float crop_edge(vec2 p, float r) { return smoothstep(0.4, 0.75, r + (fbm3(p * 0.55) - 0.5) * 0.9 * (1.0 - r) + (fbm3(p * 0.19 + 5.0) - 0.5) * 0.5); }
"""

var battle = null
var has_fields := false
var field_tex: ImageTexture
var trample_tex: Texture2DArray
var tile := MIN_TILE
var tiles := 1

var _half := 150.0
var _cells := 301
var _imgs: Array[Image] = []
var _dirty := {}
var _last := {}
var _t := 0.0


func setup(b, terrain) -> void:
	name = "CropMap"
	battle = b
	terrain.crops = self
	_half = terrain.HALF
	_cells = terrain.N
	_paint_fields(terrain)
	tile = maxf(MIN_TILE, _half * 2.0 / 16.0)
	tiles = ceili(_half * 2.0 / tile)
	for i in range(tiles * tiles):
		_imgs.append(Image.create(RES, RES, false, Image.FORMAT_L8))
	trample_tex = Texture2DArray.new()
	trample_tex.create_from_images(_imgs)
	give(terrain.material)
	if terrain.material is ShaderMaterial:
		terrain.material.set_shader_parameter("has_fields", has_fields)


## Hands the textures to a material whose shader includes GLSL.
func give(m) -> void:
	if not (m is ShaderMaterial):
		return
	m.set_shader_parameter("field_map", field_tex)
	m.set_shader_parameter("trample", trample_tex)
	m.set_shader_parameter("trample_tile", tile)
	m.set_shader_parameter("trample_n", float(tiles))
	m.set_shader_parameter("crop_half", _half)
	m.set_shader_parameter("crop_cells", float(_cells))


func _paint_fields(terrain) -> void:
	var n := _cells
	var step: float = terrain.STEP
	var px := PackedByteArray()
	px.resize(n * n * 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(terrain.layout.get("seed", 1941)) ^ 0x3C1
	var angles := {}
	for pc in terrain.layout.get("parcels", []):
		if str(pc["kind"]) == "wheat":
			angles[pc["rect"]] = float(pc["angle"])
	var fields: Array = [] if terrain.layout.get("flat_sandbox", false) else terrain.FIELDS
	for r: Rect2 in fields:
		var ang: float = angles.get(r, 0.0 if r.size.x > r.size.y else PI * 0.5)
		var g := int(fposmod(ang, PI) / PI * 255.0)
		var b := rng.randi_range(0, 255)
		var x0 := maxi(0, floori((r.position.x + _half) / step) - 2)
		var x1 := mini(n - 1, ceili((r.end.x + _half) / step) + 2)
		for iz in range(maxi(0, floori((r.position.y + _half) / step) - 2), mini(n - 1, ceili((r.end.y + _half) / step) + 2) + 1):
			for ix in range(x0, x1 + 1):
				var i := iz * n + ix
				var on: bool = terrain.zone_at(ix * step - _half, iz * step - _half) == "field"
				if on and terrain.layout.has("plots") and terrain.parcel_at(ix * step - _half, iz * step - _half)["rect"] != r:
					continue  # a neighbour's corn, sown in his direction
				if px[i * 4] > 0:
					continue
				px[i * 4] = 255 if on and (terrain._blend_uv[i] as Vector2).x < 0.2 and (terrain._blend_uv[i] as Vector2).y < 0.3 else 0
				px[i * 4 + 1] = g
				px[i * 4 + 2] = b
				has_fields = has_fields or on
	field_tex = ImageTexture.create_from_image(Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, px))


## Takes the crop away where the alpha of these pixels (one for each point of the map) says so.
func keep_out(px: PackedByteArray) -> void:
	var img := field_tex.get_image()
	var fd := img.get_data()
	for i in range(_cells * _cells):
		fd[i * 4] = fd[i * 4] * px[i * 4 + 3] / 255
	field_tex.update(Image.create_from_data(_cells, _cells, false, Image.FORMAT_RGBA8, fd))


## Presses the plants down in a circle; soft at the rim.
func stamp(x: float, z: float, r: float, power := 1.0) -> void:
	var k := RES / tile
	var tx0 := floori((x - r + _half) / tile)
	var tx1 := floori((x + r + _half) / tile)
	var tz0 := floori((z - r + _half) / tile)
	var tz1 := floori((z + r + _half) / tile)
	for tz in range(maxi(0, tz0), mini(tiles - 1, tz1) + 1):
		for tx in range(maxi(0, tx0), mini(tiles - 1, tx1) + 1):
			var id := tz * tiles + tx
			var img := _imgs[id]
			var cx := (x + _half - tx * tile) * k - 0.5
			var cz := (z + _half - tz * tile) * k - 0.5
			var pr := r * k
			for pz in range(maxi(0, floori(cz - pr)), mini(RES - 1, ceili(cz + pr)) + 1):
				for px in range(maxi(0, floori(cx - pr)), mini(RES - 1, ceili(cx + pr)) + 1):
					var d := Vector2(px - cx, pz - cz).length() / pr
					var v := clampf((1.0 - d) * 2.4, 0.0, 1.0) * power
					if v > img.get_pixel(px, pz).r + 0.02:
						img.set_pixel(px, pz, Color(v, v, v))
						_dirty[id] = true


func pressed(x: float, z: float) -> float:
	var tx := floori((x + _half) / tile)
	var tz := floori((z + _half) / tile)
	if tx < 0 or tz < 0 or tx >= tiles or tz >= tiles:
		return 0.0
	return _imgs[tz * tiles + tx].get_pixel(clampi(int((x + _half - tx * tile) * RES / tile), 0, RES - 1), clampi(int((z + _half - tz * tile) * RES / tile), 0, RES - 1)).r


func _process(dt: float) -> void:
	_t += dt
	if _t < EVERY or battle == null:
		return
	_t = 0.0
	for s in battle.soldiers:
		if not is_instance_valid(s) or not s.visible:
			continue
		var p: Vector3 = s.global_position
		var id: int = s.get_instance_id()
		var was: Vector3 = _last.get(id, Vector3(INF, 0, 0))
		var flat: bool = s.posture == SoldierScript.Posture.PRONE or s.state in [SoldierScript.State.DOWN, SoldierScript.State.DEAD]
		var gap := Vector2(p.x - was.x, p.z - was.z).length()
		if gap < 0.3 and was.y == float(flat):
			continue
		_last[id] = Vector3(p.x, float(flat), p.z)
		if flat:
			var f: Vector3 = -s.pivot.global_basis.z
			stamp(p.x + f.x * 0.5, p.z + f.z * 0.5, 0.7)
			stamp(p.x - f.x * 0.5, p.z - f.z * 0.5, 0.7)
		else:
			stamp(p.x, p.z, 0.8)
			if gap < 4.0 and gap > 0.6:  # running, or the game sped up: no gaps in the trail
				stamp((p.x + was.x) * 0.5, (p.z + was.z) * 0.5, 0.8)
	for tk in battle.tanks:
		if not is_instance_valid(tk):
			continue
		var p: Vector3 = tk.global_position
		var id: int = tk.get_instance_id()
		var was: Vector3 = _last.get(id, Vector3(INF, 0, 0))
		var gap := Vector2(p.x - was.x, p.z - was.z).length()
		if gap < 0.7:
			continue
		_last[id] = p
		var w := float(tk.def.get("width", 2.4)) * WorldMetrics.VEHICLE_SCALE
		var steps := clampi(ceili(gap / (w * 0.6)), 1, 6) if gap < 12.0 else 1
		var fwd := Vector2(-sin(tk.heading), -cos(tk.heading)) * w * 0.45
		for i in range(steps):
			var q := p.lerp(was, float(i) / steps) if gap < 12.0 else p
			stamp(q.x + fwd.x, q.z + fwd.y, w * 0.68)
			if gap >= 12.0:
				stamp(q.x - fwd.x, q.z - fwd.y, w * 0.68)
	for id in _dirty:
		trample_tex.update_layer(_imgs[id], id)
	_dirty.clear()
