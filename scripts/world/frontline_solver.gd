class_name FrontlineSolver
extends RefCounted
## Pure algorithmic Influence Map solver (100% decoupled from rendering):
## Produces a single continuous signed scalar field F(x, y) in [-1.0 (RED), +1.0 (BLUE)]:
##   1. Home Edge Anchoring + Rear Supply Backfill (territory always closes to own map border;
##      pocket isolation only occurs if a continuous enemy band cuts the rear supply corridor)
##   2. Wide Emitters + Multi-Pass Separable Gaussian Diffusion (merges A+B and D+E into two
##      broad continuous opposing fronts instead of peanut bubbles or isolated sector islands)
##   3. Low-Frequency Domain Warp + Terrain Relief Friction (organic military front curvature)
##   4. Smooth Temporal Interpolation (display_field -> target_field) + Contested mask

var config: FrontlineConfig
var res := 128
var half := 150.0
var home_axis := Vector2(1.0, 0.0)  # points from BLUE home edge (-1) toward RED home edge (+1)

var display_field := PackedFloat32Array()
var target_field := PackedFloat32Array()
var contested_field := PackedFloat32Array()

var _blue_raw := PackedFloat32Array()
var _red_raw := PackedFloat32Array()
var _scratch := PackedFloat32Array()
var _warp_x := PackedFloat32Array()
var _warp_z := PackedFloat32Array()
var _relief_bias := PackedFloat32Array()


func setup(cfg: FrontlineConfig, half_size: float, terrain = null, blue_spawn := Vector2(-120, 0), red_spawn := Vector2(120, 0)) -> void:
	config = cfg if cfg != null else FrontlineConfig.default_config()
	res = config.grid_res
	half = half_size
	var axis := red_spawn - blue_spawn
	home_axis = axis.normalized() if axis.length() > 1.0 else Vector2(1.0, 0.0)

	var n := res * res
	display_field.resize(n); display_field.fill(0.0)
	target_field.resize(n); target_field.fill(0.0)
	contested_field.resize(n); contested_field.fill(0.0)
	_blue_raw.resize(n)
	_red_raw.resize(n)
	_scratch.resize(n)
	_warp_x.resize(n)
	_warp_z.resize(n)
	_relief_bias.resize(n)

	# Precompute low-frequency domain warp + terrain relief friction
	var nx := FastNoiseLite.new(); nx.seed = 19411; nx.noise_type = FastNoiseLite.TYPE_SIMPLEX; nx.frequency = 0.032 * 128.0 / res
	var nz := FastNoiseLite.new(); nz.seed = 19412; nz.noise_type = FastNoiseLite.TYPE_SIMPLEX; nz.frequency = 0.032 * 128.0 / res
	for gz in range(res):
		for gx in range(res):
			var i := gz * res + gx
			_warp_x[i] = nx.get_noise_2d(float(gx), float(gz)) * config.terrain_warp_strength * float(res) * 0.45
			_warp_z[i] = nz.get_noise_2d(float(gx), float(gz)) * config.terrain_warp_strength * float(res) * 0.45
			var rb := 0.0
			if terrain != null:
				var wx := lerpf(-half, half, float(gx) / float(res - 1))
				var wz := lerpf(-half, half, float(gz) / float(res - 1))
				rb = clampf(terrain.height_at(wx, wz) * 0.015, -0.08, 0.08)
			_relief_bias[i] = rb


## Recomputes target_field from live emitters:
## emitters: Array of {pos: Vector2, side: int (+1 BLUE, -1 RED), kind: "unit"|"tank"|"sector"}
func solve(emitters: Array, snap_immediately := false) -> void:
	var n := res * res
	var map_w := half * 2.0
	var blue_edge_w := config.home_edge_width
	var edge_str := config.home_edge_strength

	# 1. Home Edge Anchoring along each faction's base side of the board
	for gz in range(res):
		var nz := lerpf(-1.0, 1.0, float(gz) / float(res - 1))
		for gx in range(res):
			var nx := lerpf(-1.0, 1.0, float(gx) / float(res - 1))
			# s in [-1..+1]: -1 = BLUE home border, +1 = RED home border
			var s := clampf(nx * home_axis.x + nz * home_axis.y, -1.0, 1.0)
			var dist_blue := (s + 1.0) * 0.5  # 0 at BLUE edge, 1 at RED edge
			var dist_red := (1.0 - s) * 0.5   # 0 at RED edge, 1 at BLUE edge
			var i := gz * res + gx
			_blue_raw[i] = maxf(0.0, 1.0 - dist_blue / maxf(0.05, blue_edge_w)) * edge_str
			_red_raw[i] = maxf(0.0, 1.0 - dist_red / maxf(0.05, blue_edge_w)) * edge_str

	# 2. Wide Emitters + Rear Supply Backfill (closes territory cleanly behind own troops/sectors)
	var unit_r := config.unit_influence_radius * map_w
	var sector_r := config.sector_influence_radius * map_w
	var perp_axis := home_axis.orthogonal()

	for em in emitters:
		var p: Vector2 = em["pos"]
		var side: int = int(em["side"])
		var kind: String = str(em["kind"])
		var rad := sector_r if kind == "sector" else unit_r
		var strength := config.sector_strength if kind == "sector" else (config.tank_strength if kind == "tank" else config.unit_strength)
		var arr := _blue_raw if side > 0 else _red_raw

		# A. Wide soft radial emitter
		_splat_radial(arr, p, rad, strength)

		# B. Supply Backfill: fill the rear corridor between this emitter and its own home edge
		if config.backfill_weight > 0.01:
			var back_dir := -home_axis if side > 0 else home_axis
			var rear_r := rad * 0.85
			var rear_str := strength * config.backfill_weight
			# Step backward toward home border in wide overlapping stamps
			for step_i in range(1, 7):
				var bp := p + back_dir * (float(step_i) * rad * 0.42)
				if absf(bp.x) > half * 1.15 or absf(bp.y) > half * 1.15:
					break
				_splat_radial(arr, bp, rear_r, rear_str * (1.0 - float(step_i) * 0.08))
				# Slight lateral spread so neighbouring sectors fuse cleanly into a broad front
				if kind == "sector" and step_i <= 3:
					_splat_radial(arr, bp + perp_axis * (rad * 0.35), rear_r * 0.85, rear_str * 0.45)
					_splat_radial(arr, bp - perp_axis * (rad * 0.35), rear_r * 0.85, rear_str * 0.45)

	# 3. Multi-pass separable Gaussian diffusion (merges neighbouring sectors & troops seamlessly)
	for _p in range(config.diffusion_passes):
		_blur_pass(_blue_raw)
		_blur_pass(_red_raw)

	# 4. Combine signed field F = blue - red, apply domain warp & terrain friction
	#    (Pocket rule: enemy influence naturally cuts friendly backfill if enemy is stronger!)
	var raw_signed := PackedFloat32Array()
	raw_signed.resize(n)
	for i in range(n):
		var b := clampf(_blue_raw[i], 0.0, 1.35)
		var r := clampf(_red_raw[i], 0.0, 1.35)
		raw_signed[i] = clampf(b - r, -1.0, 1.0)
		contested_field[i] = clampf(minf(b, r) * 2.4, 0.0, 1.0)

	for gz in range(res):
		for gx in range(res):
			var i := gz * res + gx
			var sx := clampf(float(gx) + _warp_x[i], 0.0, float(res - 1))
			var sz := clampf(float(gz) + _warp_z[i], 0.0, float(res - 1))
			var v := _sample_bilinear(raw_signed, sx, sz)
			if absf(v) > 0.03:
				v = clampf(v + _relief_bias[i] * signf(v), -1.0, 1.0)
			target_field[i] = v
			if snap_immediately:
				display_field[i] = v


func step_temporal(dt: float) -> void:
	var k := minf(1.0, dt * config.frontline_lerp_speed)
	var n := res * res
	for i in range(n):
		display_field[i] = lerpf(display_field[i], target_field[i], k)


func _splat_radial(arr: PackedFloat32Array, p: Vector2, rad: float, strength: float) -> void:
	var inv_r2 := 1.0 / maxf(1.0, rad * rad)
	var map_w := half * 2.0
	var gx0 := clampi(int(floor(((p.x - rad) + half) / map_w * float(res - 1))), 0, res - 1)
	var gx1 := clampi(int(ceil(((p.x + rad) + half) / map_w * float(res - 1))), 0, res - 1)
	var gz0 := clampi(int(floor(((p.y - rad) + half) / map_w * float(res - 1))), 0, res - 1)
	var gz1 := clampi(int(ceil(((p.y + rad) + half) / map_w * float(res - 1))), 0, res - 1)
	for gz in range(gz0, gz1 + 1):
		var wz := lerpf(-half, half, float(gz) / float(res - 1))
		var dz2 := (wz - p.y) * (wz - p.y)
		for gx in range(gx0, gx1 + 1):
			var wx := lerpf(-half, half, float(gx) / float(res - 1))
			var d2 := (wx - p.x) * (wx - p.x) + dz2
			if d2 < rad * rad:
				var u := 1.0 - d2 * inv_r2
				var add := u * u * strength
				var idx := gz * res + gx
				# Smooth-max blend so overlapping friendly units merge smoothly without runaway spikes
				arr[idx] = maxf(arr[idx], add) + minf(arr[idx], add) * 0.25


## Separable 5-tap Gaussian diffusion pass (horizontal + vertical).
func _blur_pass(arr: PackedFloat32Array) -> void:
	# Horizontal
	for gz in range(res):
		var row := gz * res
		for gx in range(res):
			var xm2 := maxi(0, gx - 2); var xm1 := maxi(0, gx - 1)
			var xp1 := mini(res - 1, gx + 1); var xp2 := mini(res - 1, gx + 2)
			_scratch[row + gx] = arr[row + xm2] * 0.08 + arr[row + xm1] * 0.22 + arr[row + gx] * 0.40 + arr[row + xp1] * 0.22 + arr[row + xp2] * 0.08
	# Vertical
	for gz in range(res):
		var zm2 := maxi(0, gz - 2) * res; var zm1 := maxi(0, gz - 1) * res
		var z0 := gz * res
		var zp1 := mini(res - 1, gz + 1) * res; var zp2 := mini(res - 1, gz + 2) * res
		for gx in range(res):
			arr[z0 + gx] = _scratch[zm2 + gx] * 0.08 + _scratch[zm1 + gx] * 0.22 + _scratch[z0 + gx] * 0.40 + _scratch[zp1 + gx] * 0.22 + _scratch[zp2 + gx] * 0.08


func _sample_bilinear(arr: PackedFloat32Array, fx: float, fz: float) -> float:
	var x0 := int(floor(fx)); var z0 := int(floor(fz))
	var x1 := mini(x0 + 1, res - 1); var z1 := mini(z0 + 1, res - 1)
	var tx := fx - float(x0); var tz := fz - float(z0)
	var a := arr[z0 * res + x0]; var b := arr[z0 * res + x1]
	var c := arr[z1 * res + x0]; var d := arr[z1 * res + x1]
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), tz)
