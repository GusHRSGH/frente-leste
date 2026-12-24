class_name AudioManager
extends Node3D
## Holds the sound files (SoundBank), the ambience, the voices and the interface sounds.
## Guns and soldiers are played by scripts/fx/sound.gd.

var bank: SoundBank
var ambience: AmbienceController
var voices: VoiceCalloutSystem
var _ui_player: AudioStreamPlayer


func _ready() -> void:
	_ensure_audio_buses()
	bank = SoundBank.new()
	ambience = AmbienceController.new()
	add_child(ambience)
	ambience.setup(bank)
	voices = VoiceCalloutSystem.new()
	add_child(voices)
	voices.setup(bank)

	_ui_player = AudioStreamPlayer.new()
	_ui_player.bus = "UI" if AudioServer.get_bus_index("UI") >= 0 else "Master"
	add_child(_ui_player)


static func _ensure_audio_buses() -> void:
	for bus_name in ["Music", "Ambient", "SFX", "Voices", "UI"]:
		if AudioServer.get_bus_index(bus_name) < 0:
			var idx := AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")
	# Keep headroom for other buses during concentrated volleys.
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


func play_ui(event_name: String, db := -6.0) -> bool:
	var st := bank.pick_stream("ui/" + event_name)
	if st == null:
		return false
	_ui_player.stream = st
	_ui_player.volume_db = db
	_ui_player.play()
	return true

