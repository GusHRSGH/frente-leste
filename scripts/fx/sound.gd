extends Node3D
## Procedural, positional audio (no asset files needed).
## Sounds are synthesised once (cached for the whole session) from filtered noise and
## decaying sines, then played through pools of AudioStreamPlayer3D nodes.
##
## Battle sounds: near shots have a slapback echo; past ~110 m from what the camera
## looks at, a muffled, echoing "far" version is played instead, heard up to 900 m.
## Ambience (Ambient bus): wind, birds that fall silent once the shooting starts and
## come back after a long quiet spell, crickets in the evening, rain, and a distant
## front with artillery and machine guns far away.

const RATE := 22050
const POOL := 28
const FAR_POOL := 10
const FAR_DIST := 110.0
const FAR_OF := {"rifle": "far_small", "smg": "far_small", "mg": "far_small", "cannon": "far_big", "explosion": "far_big", "mortar": "far_small", "artillery": "far_big"}

static var _cache := {}

var _streams := {}
var _players: Array = []
var _far_players: Array = []
var _next := 0
var _next_far := 0
var _crack_cooldown := 0.0

## What the camera looks at: decides near or far versions and where birds sing.
var focus: Node3D
var weather_preset := 1
## Rises with nearby shooting, falls slowly in quiet: birds and crickets go silent.
var combat := 0.0
var _wind: AudioStreamPlayer
var _crickets: AudioStreamPlayer
var _rain: AudioStreamPlayer
var _front: AudioStreamPlayer
var _birds: Array = []
var _bird_timer := 3.0
var _front_timer := 8.0
var _burst_left := 0
var _burst_timer := 0.0
var manager: AudioManager


func _ready() -> void:
	manager = AudioManager.new()
	add_child(manager)
	_streams = _all_streams()
	for i in range(POOL):
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 12.0
		p.max_distance = 170.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.bus = "SFX"
		add_child(p)
		_players.append(p)
	for i in range(FAR_POOL):
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 60.0
		p.max_distance = 900.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.attenuation_filter_cutoff_hz = 2500.0
		p.bus = "SFX"
		add_child(p)
		_far_players.append(p)
	for i in range(4):
		var b := AudioStreamPlayer3D.new()
		b.unit_size = 18.0
		b.max_distance = 220.0
		b.bus = "Ambient"
		add_child(b)
		_birds.append(b)
	_wind = _loop_player("wind", -26.0)
	_front = AudioStreamPlayer.new()
	_front.bus = "Ambient"
	add_child(_front)


## Called by the battle once the weather is known.
func setup(focus_node: Node3D, preset: int) -> void:
	focus = focus_node
	weather_preset = preset
	if manager != null and manager.ambience != null:
		manager.ambience.start_battle_ambience(preset)
	if preset == 1:
		_crickets = _loop_player("crickets", -30.0)
	elif preset == 3:
		_rain = _loop_player("rain", -15.0)
		_wind.volume_db = -20.0
	elif preset == 2:
		_wind.volume_db = -32.0  # still morning air
		_bird_timer = 1.0


func _loop_player(kind: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = _streams[kind]
	p.volume_db = db
	p.bus = "Ambient"
	add_child(p)
	p.play()
	return p


func _process(delta: float) -> void:
	_crack_cooldown -= delta
	combat = maxf(0.0, combat - delta * (0.06 + combat * 0.02))
	var calm := clampf(1.0 - combat / 1.5, 0.0, 1.0)
	if _crickets != null:
		_crickets.volume_db = lerpf(-60.0, -30.0, calm)
	# Birds: only when it has been quiet for a while, never in the rain.
	if weather_preset != 3 and focus != null:
		_bird_timer -= delta
		if _bird_timer <= 0.0:
			_bird_timer = randf_range(1.2, 4.0) if weather_preset == 2 else randf_range(2.5, 7.0)
			if combat < 0.4:
				_sing()
	# The distant front: artillery thuds and the odd machine-gun burst far away.
	_front_timer -= delta
	if _front_timer <= 0.0:
		_front_timer = randf_range(7.0, 22.0)
		if randf() < 0.65:
			_front.stream = _streams["far_big"]
			_front.volume_db = randf_range(-24.0, -15.0)
			_front.pitch_scale = randf_range(0.55, 0.8)
			_front.play()
		else:
			_burst_left = randi_range(5, 12)
			_burst_timer = 0.0
	if _burst_left > 0:
		_burst_timer -= delta
		if _burst_timer <= 0.0:
			_burst_timer = 0.09
			_burst_left -= 1
			var p: AudioStreamPlayer3D = _far_players[_next_far]
			_next_far = (_next_far + 1) % FAR_POOL
			p.stream = _streams["far_small"]
			p.pitch_scale = randf_range(0.8, 0.9)
			p.volume_db = -14.0
			if focus != null:
				p.global_position = focus.global_position + Vector3(420.0, 0.0, -200.0)
			p.play()


func _sing() -> void:
	for b in _birds:
		if not b.playing:
			var a := randf() * TAU
			var r := randf_range(25.0, 70.0)
			b.global_position = focus.global_position + Vector3(cos(a) * r, randf_range(3.0, 9.0), sin(a) * r)
			b.stream = _streams["bird%d" % randi_range(0, 5)]
			b.pitch_scale = randf_range(0.9, 1.15)
			b.volume_db = randf_range(-10.0, -4.0)
			b.play()
			return


func play(kind: String, pos: Vector3, volume_db := 0.0) -> void:
	if manager != null and manager.play_sfx_3d(kind, pos, volume_db):
		if FAR_OF.has(kind):
			combat += 0.35
		return
	if not _streams.has(kind):
		return
	var d := 0.0
	if focus != null:
		d = Vector2(pos.x - focus.global_position.x, pos.z - focus.global_position.z).length()
	if FAR_OF.has(kind):
		combat += (1.2 if kind in ["cannon", "explosion"] else 0.12) * clampf(1.4 - d / 300.0, 0.2, 1.0)
		if d > FAR_DIST:
			var fp: AudioStreamPlayer3D = _far_players[_next_far]
			_next_far = (_next_far + 1) % FAR_POOL
			fp.stream = _streams[FAR_OF[kind]]
			fp.global_position = pos
			fp.pitch_scale = randf_range(0.85, 1.05) * (0.8 if FAR_OF[kind] == "far_big" and kind == "explosion" else 1.0)
			fp.volume_db = volume_db - 6.0
			fp.play()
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


func voice(faction_lang: String, event_name: String, pos: Vector3, squad_id := -1, radio_2d := false) -> void:
	if manager != null:
		manager.voice(faction_lang, event_name, pos, squad_id, radio_2d)


func play_ui(event_name: String, db := -6.0) -> void:
	if manager != null:
		manager.play_ui(event_name, db)


## Soldier foley: footsteps, kit rattling, bolts, reloads, falls. Its own small pool, so it
## never steals a voice from the gunfire, and only heard close to the camera.
var _foley: Array = []
var _next_foley := 0
const FOLEY_POOL := 10
const FOLEY_DIST := 32.0


func foley(kind: String, pos: Vector3, volume_db := 0.0) -> void:
	if not _streams.has(kind) or focus == null:
		return
	var cam := get_viewport().get_camera_3d()
	var ref: Vector3 = cam.global_position if cam != null else focus.global_position
	if pos.distance_to(ref) > FOLEY_DIST + 10.0 and pos.distance_to(focus.global_position) > FOLEY_DIST:
		return
	if _foley.is_empty():
		for i in range(FOLEY_POOL):
			var p := AudioStreamPlayer3D.new()
			p.unit_size = 4.0
			p.max_distance = FOLEY_DIST + 20.0
			p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
			p.bus = "SFX"
			add_child(p)
			_foley.append(p)
	var pl: AudioStreamPlayer3D = _foley[_next_foley]
	_next_foley = (_next_foley + 1) % FOLEY_POOL
	pl.stream = _streams[kind]
	pl.global_position = pos
	pl.pitch_scale = randf_range(0.85, 1.15)
	pl.volume_db = volume_db
	pl.play()


## Supersonic snap of a bullet passing close to one of the player's men.
func near_miss(pos: Vector3) -> void:
	if _crack_cooldown > 0.0:
		return
	_crack_cooldown = 0.05
	play("crack", pos, -8.0)


# ---------------------------------------------------------------- synthesis

func _all_streams() -> Dictionary:
	if not _cache.is_empty():
		return _cache
	_cache["rifle"] = _make_shot(0.55, 0.06, 70.0, 0.9, 0.5)
	_cache["mg"] = _make_shot(0.28, 0.035, 85.0, 0.75, 0.35)
	_cache["smg"] = _make_shot(0.22, 0.03, 110.0, 0.6, 0.55)
	_cache["impact"] = _make_impact()
	_cache["crack"] = _make_crack()
	_cache["explosion"] = _make_explosion()
	_cache["cannon"] = _make_cannon()
	_cache["clang"] = _make_clang()
	_cache["mortar"] = _make_shot(0.7, 0.015, 48.0, 0.9, 0.12)
	_cache["artillery"] = _make_cannon()
	_cache["whistle"] = _make_whistle()
	_cache["far_small"] = _make_far(false)
	_cache["far_big"] = _make_far(true)
	_cache["wind"] = _make_wind()
	_cache["rain"] = _make_rain()
	_cache["crickets"] = _make_crickets()
	for i in range(6):
		_cache["bird%d" % i] = _make_bird(i)
	_cache["step"] = _make_thud(0.07, 0.25, 0.012, 140.0, 0.0)
	_cache["step_mud"] = _make_thud(0.12, 0.12, 0.03, 90.0, 0.6)
	_cache["bodyfall"] = _make_thud(0.35, 0.08, 0.07, 60.0, 0.2)
	_cache["gear"] = _make_rattle(0.12, 5, 2600.0)
	_cache["gunfall"] = _make_rattle(0.25, 3, 1500.0)
	_cache["bolt"] = _make_rattle(0.45, 3, 3200.0)
	_cache["reload"] = _make_rattle(0.18, 2, 2900.0)
	return _cache


## A soft impact on the ground: boots, or a body. `squelch` adds a wet smack.
func _make_thud(length: float, bright: float, decay: float, hz: float, squelch: float) -> AudioStreamWAV:
	var n := int(length * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in range(n):
		var t := float(i) / RATE
		lp += (randf_range(-1.0, 1.0) - lp) * bright
		var body := sin(TAU * hz * t) * exp(-t / (decay * 1.5)) * 0.7
		var wet := 0.0
		if squelch > 0.0:
			wet = sin(TAU * (300.0 - 900.0 * t) * t) * exp(-t / 0.04) * squelch * 0.4
		s[i] = (lp * 1.4 * exp(-t / decay) + body + wet) * minf(1.0, t / 0.002)
	return _to_wav(s)


## Metal clicks: `clicks` short bright transients spread over the length (a bolt worked,
## a clip pressed in, kit jingling, a rifle hitting the ground).
func _make_rattle(length: float, clicks: int, hz: float) -> AudioStreamWAV:
	var n := int(length * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for c in range(clicks):
		var start := int(float(c) / float(clicks) * n * 0.85 + randf_range(0.0, 0.05) * n)
		var f := hz * randf_range(0.8, 1.25)
		var amp := randf_range(0.6, 1.0)
		for i in range(start, mini(n, start + int(0.06 * RATE))):
			var t := float(i - start) / RATE
			s[i] += (sin(TAU * f * t) * 0.6 + randf_range(-1.0, 1.0) * 0.5) * exp(-t / 0.008) * amp
	return _to_wav(s)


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


## Blend the end of a buffer into its start so the loop has no click.
func _seamless(s: PackedFloat32Array, fade: int) -> PackedFloat32Array:
	var n := s.size() - fade
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		out[i] = s[i]
	for i in range(fade):
		var k := float(i) / fade
		out[i] = s[i] * k + s[n + i] * (1.0 - k)
	return out


## Add a delayed, softer copy (an echo off the treeline or the houses).
func _echo(s: PackedFloat32Array, delay: float, gain: float) -> void:
	var d := int(delay * RATE)
	for i in range(s.size() - 1, d - 1, -1):
		s[i] += s[i - d] * gain


## Gunshot: a sharp noise crack, a low body thump, a lowpassed tail and a slapback echo.
func _make_shot(length: float, crack_decay: float, thump_hz: float, tail_gain: float, brightness: float) -> AudioStreamWAV:
	var n := int((length + 0.35) * RATE)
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
	_echo(s, 0.27, 0.18)
	return _to_wav(s)


## A shot or blast heard from far away: the crack is gone, only a dull thud and
## a long rolling echo are left.
func _make_far(big: bool) -> AudioStreamWAV:
	var length := 2.6 if big else 1.3
	var n := int(length * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	for i in range(n):
		var t := float(i) / RATE
		var noise := randf_range(-1.0, 1.0)
		lp += (noise - lp) * (0.05 if big else 0.12)
		lp2 += (lp - lp2) * 0.3
		var body := lp2 * exp(-t / (0.35 if big else 0.06))
		var boom := sin(TAU * (38.0 - 8.0 * t) * t) * exp(-t / 0.4) * 0.6 if big else 0.0
		var roll := lp2 * 0.5 * exp(-t / (0.9 if big else 0.35))
		s[i] = (body + boom + roll) * minf(1.0, t / 0.01)
	_echo(s, 0.42, 0.35)
	_echo(s, 0.9, 0.2)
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
	var n := int(2.2 * RATE)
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
	_echo(s, 0.38, 0.22)
	return _to_wav(s)


## An incoming bomb or shell: a falling whistle that ends in the burst.
func _make_whistle() -> AudioStreamWAV:
	var n := int(1.6 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var ph := 0.0
	var lp := 0.0
	for i in range(n):
		var t := float(i) / RATE
		var f := lerpf(1300.0, 520.0, t / 1.6)
		ph += TAU * f / RATE
		lp += (randf_range(-1.0, 1.0) - lp) * 0.2
		var env := minf(1.0, t / 0.9) * (1.0 - smoothstep(1.45, 1.6, t))
		s[i] = (sin(ph) * 0.35 + lp * 0.15) * env
	return _to_wav(s)


## Tank gun: a hard, short crack with a heavy thump and a long rolling echo.
func _make_cannon() -> AudioStreamWAV:
	var n := int(2.0 * RATE)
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
	_echo(s, 0.35, 0.25)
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


## Engine idle/drive loop shared by all tanks (pitch follows speed).
func engine_stream() -> AudioStreamWAV:
	if _cache.has("engine"):
		return _cache["engine"]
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
	_cache["engine"] = _to_wav(s, true)
	return _cache["engine"]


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


## Rain: a band of hiss plus single drops ticking on helmets and leaves.
func _make_rain() -> AudioStreamWAV:
	var fade := RATE / 2
	var n := RATE * 3 + fade
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	var drop := 0.0
	for i in range(n):
		var noise := randf_range(-1.0, 1.0)
		lp += (noise - lp) * 0.45
		lp2 += (noise - lp2) * 0.06
		if randf() < 0.004:
			drop = randf_range(0.5, 1.2)
		drop *= 0.985
		s[i] = (lp - lp2) * 0.45 + lp2 * 0.9 + randf_range(-1.0, 1.0) * drop * 0.5
	return _to_wav(_seamless(s, fade), true)


## Crickets: a high carrier chopped into short chirps, two insects out of step.
func _make_crickets() -> AudioStreamWAV:
	var n := RATE * 2
	var s := PackedFloat32Array()
	s.resize(n)
	for i in range(n):
		var t := float(i) / RATE
		var v := 0.0
		for c in [[4600.0, 0.5, 0.0, 1.0], [4100.0, 0.4, 0.13, 0.6]]:
			var period: float = c[1]
			var ph := fmod(t + c[2], period)
			var env := 0.0
			if ph < 0.09:
				env = pow(maxf(0.0, sin(PI * ph / 0.03)), 2.0)  # three pulses per chirp
			v += sin(TAU * c[0] * t) * env * c[3]
		s[i] = v
	return _to_wav(s, true)


## A short bird call: a few whistled notes sliding up or down.
func _make_bird(variant: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7 + variant * 31
	var notes := rng.randi_range(2, 6)
	var segs: Array = []
	var total := 0.0
	for k in range(notes):
		var dur := rng.randf_range(0.03, 0.09)
		segs.append([total, dur, rng.randf_range(2200.0, 4200.0), rng.randf_range(-1800.0, 1800.0)])
		total += dur + rng.randf_range(0.015, 0.07)
	var n := int((total + 0.05) * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / RATE
		var v := 0.0
		for sg in segs:
			var lt: float = t - sg[0]
			if lt >= 0.0 and lt < sg[1]:
				var k: float = lt / sg[1]
				var f: float = sg[2] + sg[3] * k + 260.0 * sin(TAU * 45.0 * lt)
				phase += TAU * f / RATE
				v = sin(phase) * sin(PI * k)
		s[i] = v
	return _to_wav(s)
