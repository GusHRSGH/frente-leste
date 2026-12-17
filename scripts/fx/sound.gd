extends Node3D
## Procedural, positional placeholder audio (no asset files needed).
## Sounds are synthesised once at startup from filtered noise and decaying sines,
## then played through a pool of AudioStreamPlayer3D nodes.

const RATE := 22050
const POOL := 28

var _streams := {}
var _players: Array = []
var _next := 0
var _crack_cooldown := 0.0


func _ready() -> void:
	_streams["rifle"] = _make_shot(0.55, 0.06, 70.0, 0.9, 0.5)
	_streams["mg"] = _make_shot(0.28, 0.035, 85.0, 0.75, 0.35)
	_streams["smg"] = _make_shot(0.22, 0.03, 110.0, 0.6, 0.55)
	_streams["impact"] = _make_impact()
	_streams["crack"] = _make_crack()
	_streams["explosion"] = _make_explosion()
	_streams["cannon"] = _make_cannon()
	_streams["clang"] = _make_clang()
	for i in range(POOL):
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 12.0
		p.max_distance = 160.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.bus = "SFX"
		add_child(p)
		_players.append(p)
	var wind := AudioStreamPlayer.new()
	wind.stream = _make_wind()
	wind.volume_db = -26.0
	wind.bus = "Ambient"
	add_child(wind)
	wind.play()


func _process(delta: float) -> void:
	_crack_cooldown -= delta


func play(kind: String, pos: Vector3, volume_db := 0.0) -> void:
	if not _streams.has(kind):
		return
	var p: AudioStreamPlayer3D = _players[_next]
	_next = (_next + 1) % POOL
	p.stream = _streams[kind]
	p.global_position = pos
	p.pitch_scale = randf_range(0.9, 1.1)
	p.volume_db = volume_db
	p.play()


func shot(weapon_type: String, pos: Vector3) -> void:
	var kind := weapon_type if _streams.has(weapon_type) else "rifle"
	play(kind, pos, 2.0 if kind == "rifle" else 0.0)


## Supersonic snap of a bullet passing close to one of the player's men.
func near_miss(pos: Vector3) -> void:
	if _crack_cooldown > 0.0:
		return
	_crack_cooldown = 0.05
	play("crack", pos, -8.0)


# ---------------------------------------------------------------- synthesis

func _to_wav(samples: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var peak := 0.0001
	for v in samples:
		peak = maxf(peak, absf(v))
	var gain := 0.9 / peak  # normalise: no clipping, consistent loudness
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in range(samples.size()):
		data.encode_s16(i * 2, int(clampf(samples[i] * gain, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w


## Gunshot: a sharp noise crack, a low body thump and a lowpassed tail ("echo").
func _make_shot(length: float, crack_decay: float, thump_hz: float, tail_gain: float, brightness: float) -> AudioStreamWAV:
	var n := int(length * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	for i in range(n):
		var t := float(i) / RATE
		var noise := randf_range(-1.0, 1.0)
		lp += (noise - lp) * brightness
		lp2 += (noise - lp2) * 0.04
		var crack := lp * exp(-t / crack_decay)
		var thump := sin(TAU * thump_hz * t) * exp(-t / 0.05) * 0.8
		var tail := lp2 * 1.6 * exp(-t / (length * 0.45)) * tail_gain
		var attack := minf(1.0, t / 0.0015)
		s[i] = (crack + thump + tail) * attack * 0.8
	return _to_wav(s)


func _make_impact() -> AudioStreamWAV:
	var n := int(0.09 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in range(n):
		var t := float(i) / RATE
		lp += (randf_range(-1.0, 1.0) - lp) * 0.15
		s[i] = lp * exp(-t / 0.025) * 1.5
	return _to_wav(s)


func _make_crack() -> AudioStreamWAV:
	var n := int(0.05 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var prev := 0.0
	for i in range(n):
		var t := float(i) / RATE
		var noise := randf_range(-1.0, 1.0)
		var hp := noise - prev  # crude highpass: the snap is all high frequencies
		prev = noise
		s[i] = hp * exp(-t / 0.006) * 0.9
	return _to_wav(s)


## Grenade: a hard bang, a deep boom and a long rumbling, lowpassed tail.
func _make_explosion() -> AudioStreamWAV:
	var n := int(1.8 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	for i in range(n):
		var t := float(i) / RATE
		var noise := randf_range(-1.0, 1.0)
		lp += (noise - lp) * 0.35
		lp2 += (noise - lp2) * 0.015
		var bang := lp * exp(-t / 0.04)
		var boom := sin(TAU * (45.0 - 15.0 * t) * t) * exp(-t / 0.25) * 0.9
		var tail := lp2 * 6.0 * exp(-t / 0.55)
		var attack := minf(1.0, t / 0.002)
		s[i] = (bang + boom + tail) * attack
	return _to_wav(s)


## Tank gun: a hard, short crack with a heavy thump and a long rolling echo.
func _make_cannon() -> AudioStreamWAV:
	var n := int(1.6 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	for i in range(n):
		var t := float(i) / RATE
		var noise := randf_range(-1.0, 1.0)
		lp += (noise - lp) * 0.6
		lp2 += (noise - lp2) * 0.02
		var crack := lp * exp(-t / 0.025)
		var thump := sin(TAU * (60.0 - 20.0 * t) * t) * exp(-t / 0.12)
		var tail := lp2 * 5.0 * exp(-t / 0.5)
		s[i] = (crack * 1.2 + thump + tail) * minf(1.0, t / 0.001)
	return _to_wav(s)


## Steel on steel: a shell bouncing off or punching through armour.
func _make_clang() -> AudioStreamWAV:
	var n := int(0.6 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in range(n):
		var t := float(i) / RATE
		var ring := sin(TAU * 1150.0 * t) * 0.6 + sin(TAU * 1730.0 * t) * 0.4 + sin(TAU * 2480.0 * t) * 0.25
		var hit := randf_range(-1.0, 1.0) * exp(-t / 0.01)
		s[i] = ring * exp(-t / 0.18) + hit
	return _to_wav(s)


var _engine: AudioStreamWAV


## Engine idle/drive loop shared by all tanks (pitch follows speed).
func engine_stream() -> AudioStreamWAV:
	if _engine != null:
		return _engine
	var n := RATE
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in range(n):
		var t := float(i) / RATE
		lp += (randf_range(-1.0, 1.0) - lp) * 0.05
		var firing := pow(maxf(0.0, sin(TAU * 32.0 * t)), 6.0)  # cylinders firing, 32 Hz
		var rumble := sin(TAU * 32.0 * t) * 0.4 + sin(TAU * 64.0 * t) * 0.2
		s[i] = firing * 0.8 + rumble + lp * 2.0
	_engine = _to_wav(s, true)
	return _engine


func _make_wind() -> AudioStreamWAV:
	var n := RATE * 4
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in range(n):
		var t := float(i) / RATE
		lp += (randf_range(-1.0, 1.0) - lp) * 0.02
		var gust := 0.6 + 0.4 * sin(TAU * t / 4.0)  # one gust per loop, seamless
		s[i] = lp * 4.0 * gust
	return _to_wav(s, true)
