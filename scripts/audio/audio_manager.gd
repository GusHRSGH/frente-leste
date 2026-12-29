class_name AudioManager
extends Node3D
## Holds the sound files (SoundBank), the ambience, the voices and the interface sounds.
## Guns and soldiers are played by scripts/fx/sound.gd.

var bank: SoundBank
var ambience: AmbienceController
var voices: VoiceCalloutSystem
var _ui_players: Array[AudioStreamPlayer] = []
var _ui_idx := 0


func _ready() -> void:
	_ensure_audio_buses()
	bank = SoundBank.new()
	ambience = AmbienceController.new()
	add_child(ambience)
	ambience.setup(bank)
	voices = VoiceCalloutSystem.new()
	add_child(voices)
	voices.setup(bank)

	for _i in 3:
		var p := AudioStreamPlayer.new()
		p.bus = "UI" if AudioServer.get_bus_index("UI") >= 0 else "Master"
		add_child(p)
		_ui_players.append(p)


static func _ensure_audio_buses() -> void:
	for bus_name in ["Music", "Ambient", "SFX", "Voices", "UI"]:
		if AudioServer.get_bus_index(bus_name) < 0:
			var idx := AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")
	# Keep headroom for other buses during concentrated volleys.
	# Interior uses a tight, dry room reflection; OpenField stays 100% dry (no synthetic digital
	# metallic reverb — natural field tails + real recorded echo_open/echo_wood + d/343m/s delay handle outdoors).
	_report_bus("Interior", 11.0, 0.22, 0.55, 0.28)
	if AudioServer.get_bus_index("OpenField") < 0:
		var of_idx := AudioServer.bus_count
		AudioServer.add_bus(of_idx)
		AudioServer.set_bus_name(of_idx, "OpenField")
		AudioServer.set_bus_send(of_idx, "SFX")
	# Dedicated FarField bus: physical air-absorption low-pass filter (2.2 kHz) + wide steppe reverb tail
	# so distant artillery & tank cannons sound deep, rolling and thunderous across the Eastern Front!
	if AudioServer.get_bus_index("FarField") < 0:
		var ff_idx := AudioServer.bus_count
		AudioServer.add_bus(ff_idx)
		AudioServer.set_bus_name(ff_idx, "FarField")
		AudioServer.set_bus_send(ff_idx, "SFX")
		var lpf := AudioEffectLowPassFilter.new()
		lpf.cutoff_hz = 2250.0
		lpf.resonance = 0.55
		AudioServer.add_bus_effect(ff_idx, lpf)
		var steppe := AudioEffectReverb.new()
		steppe.predelay_msec = 58.0
		steppe.predelay_feedback = 0.12
		steppe.room_size = 0.82
		steppe.damping = 0.65
		steppe.dry = 0.92
		steppe.wet = 0.18
		AudioServer.add_bus_effect(ff_idx, steppe)
	var sfx := AudioServer.get_bus_index("SFX")
	for i in AudioServer.get_bus_effect_count(sfx):
		if AudioServer.get_bus_effect(sfx, i) is AudioEffectLimiter:
			return
	# Balanced RTS / Hell Let Loose tonal shaping: tight controlled sub-bass, reduced 250Hz mud during volleys.
	var eq := AudioEffectEQ6.new()
	eq.set_band_gain_db(0, 1.8)   # 32 Hz sub weight (tanks & artillery)
	eq.set_band_gain_db(1, 1.2)   # 100 Hz punch
	eq.set_band_gain_db(2, -1.4)  # 320 Hz clean out boxy mud when 30 men fire together
	eq.set_band_gain_db(3, 0.4)   # 1 kHz body
	eq.set_band_gain_db(4, 1.0)   # 3.2 kHz crisp rifle crack / metal bite
	eq.set_band_gain_db(5, -0.5)  # 10 kHz smooth air
	AudioServer.add_bus_effect(sfx, eq)
	# Gentle bus glue compressor so heavy multi-squad + tank battles stay punchy without clipping or mud.
	var glue := AudioEffectCompressor.new()
	glue.threshold = -14.0
	glue.ratio = 2.6
	glue.attack_us = 12000.0
	glue.release_ms = 160.0
	glue.gain = 1.4
	AudioServer.add_bus_effect(sfx, glue)
	var limiter := AudioEffectLimiter.new()
	limiter.ceiling_db = -1.5
	limiter.threshold_db = -0.5
	AudioServer.add_bus_effect(sfx, limiter)
	# While somebody speaks, guns and wind step back so the words get through.
	for pair in [["SFX", 2.4], ["Ambient", 2.0]]:
		var duck := AudioEffectCompressor.new()
		duck.sidechain = "Voices"
		duck.threshold = -26.0
		duck.ratio = pair[1]
		duck.attack_us = 15000.0
		duck.release_ms = 280.0
		AudioServer.add_bus_effect(AudioServer.get_bus_index(pair[0]), duck)


static func _report_bus(bus_name: String, delay_ms: float, size: float, damping: float, wet: float) -> void:
	if AudioServer.get_bus_index(bus_name) >= 0:
		return
	var idx := AudioServer.bus_count
	AudioServer.add_bus(idx)
	AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, "SFX")
	var room := AudioEffectReverb.new()
	room.predelay_msec = delay_ms
	room.predelay_feedback = 0.08
	room.room_size = size
	room.damping = damping
	room.dry = 1.0
	room.wet = wet
	AudioServer.add_bus_effect(idx, room)


func play_ui(event_name: String, db := -6.0) -> bool:
	var st := bank.pick_stream("ui/" + event_name)
	if st == null and event_name == "order_confirm":
		st = bank.pick_stream("ui/radio")
	if st == null or _ui_players.is_empty():
		return false
	var p: AudioStreamPlayer = _ui_players[_ui_idx]
	_ui_idx = (_ui_idx + 1) % _ui_players.size()
	p.stream = st
	p.volume_db = db
	p.pitch_scale = randf_range(0.96, 1.04)
	p.play()
	return true

