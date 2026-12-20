class_name AudioManager
extends Node3D
## Unified modular audio facade for Menu, Battle SFX, Ambience and German/Russian Voices.
## Automatically prefers external .ogg/.wav/.mp3 assets dropped into res://assets/audio/
## and seamlessly delegates missing SFX to the procedural Sound engine so nothing is ever silent.

var bank: SoundBank
var ambience: AmbienceController
var voices: VoiceCalloutSystem
var _ui_player: AudioStreamPlayer
var _sfx_pool: Array = []
var _sfx_next := 0
const SFX_POOL_SIZE := 20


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

	var sfx_bus := "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	for i in range(SFX_POOL_SIZE):
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 16.0
		p.max_distance = 220.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.bus = sfx_bus
		add_child(p)
		_sfx_pool.append(p)


static func _ensure_audio_buses() -> void:
	for bus_name in ["Music", "Ambient", "SFX", "Voices", "UI"]:
		if AudioServer.get_bus_index(bus_name) < 0:
			var idx := AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")


func play_ui(event_name: String, db := -6.0) -> bool:
	var st := bank.pick_stream("ui/" + event_name)
	if st == null:
		return false
	_ui_player.stream = st
	_ui_player.volume_db = db
	_ui_player.play()
	return true


func play_sfx_3d(event_name: String, world_pos: Vector3, db := -2.0, pitch_var := 0.06) -> bool:
	var st := bank.pick_stream("sfx/" + event_name)
	if st == null:
		return false
	var p: AudioStreamPlayer3D = _sfx_pool[_sfx_next]
	_sfx_next = (_sfx_next + 1) % SFX_POOL_SIZE
	p.global_position = world_pos
	p.stream = st
	p.volume_db = db
	p.pitch_scale = randf_range(1.0 - pitch_var, 1.0 + pitch_var)
	p.play()
	return true


func voice(faction_lang: String, event_name: String, world_pos: Vector3, squad_id := -1, radio_2d := false) -> bool:
	return voices.trigger(faction_lang, event_name, world_pos, squad_id, radio_2d)
