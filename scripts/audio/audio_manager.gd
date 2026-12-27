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
	# Route the report itself through the room, including each round in a burst.
	# Returning both buses to SFX keeps the volume, limiter and voice ducking intact.
	_report_bus("Interior", 13.0, 0.28, 0.38, 0.63)
	_report_bus("OpenField", 156.0, 0.73, 0.64, 0.28)
	var sfx := AudioServer.get_bus_index("SFX")
	for i in AudioServer.get_bus_effect_count(sfx):
		if AudioServer.get_bus_effect(sfx, i) is AudioEffectLimiter:
			return
	var limiter := AudioEffectLimiter.new()
	limiter.ceiling_db = -2.0
	limiter.threshold_db = 0.0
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

