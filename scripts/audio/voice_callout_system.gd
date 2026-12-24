class_name VoiceCalloutSystem
extends Node3D
## Tactical faction voice callout system ready for German (de) and Russian (ru) external audio clips.
## Enforces per-squad cooldowns, max concurrent voice cap, priority preemption, and 3D/radio routing.
##
## Expected external folder layout (auto-discovered by SoundBank):
##   res://assets/audio/voices/de/<event>_01.ogg  (or .wav / .mp3)
##   res://assets/audio/voices/ru/<event>_01.ogg
## Supported events: select, move, attack, under_fire, reload, grenade, casualty, capture, retreat, victory

const MAX_CONCURRENT_VOICES := 3
const SQUAD_COOLDOWN_S := 2.4
const GLOBAL_COOLDOWN_S := 0.45

const PRIORITY := {
	"victory": 10,
	"capture": 9,
	"grenade": 8,
	"casualty": 7,
	"under_fire": 6,
	"retreat": 6,
	"attack": 5,
	"move": 4,
	"select": 3,
	"reload": 2,
}

var bank: SoundBank
var _players_3d: Array = []
var _radio_player: AudioStreamPlayer
var _squad_last_time: Dictionary = {}
var _global_last_time := -10.0
var _next_call := {}
var _clock := 0.0


func setup(sound_bank: SoundBank) -> void:
	bank = sound_bank
	var vbus := "Voices" if AudioServer.get_bus_index("Voices") >= 0 else "Master"
	for i in range(MAX_CONCURRENT_VOICES):
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 52.0
		p.max_db = -2.0
		p.max_distance = 320.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.bus = vbus
		add_child(p)
		_players_3d.append(p)
	_radio_player = AudioStreamPlayer.new()
	_radio_player.bus = vbus
	add_child(_radio_player)


func _process(delta: float) -> void:
	_clock += delta


## Trigger a German ("de") or Russian ("ru") tactical callout.
func trigger(faction_lang: String, event_name: String, world_pos: Vector3, squad_id: int = -1, radio_2d: bool = false) -> bool:
	if bank == null:
		return false
	var lang := "ru" if faction_lang.to_lower() in ["ru", "soviet", "su", "red"] else "de"
	# Combat calls are sparse. Movement and attack orders may share an actor and a take.
	var key := "voices/%s/%s" % [lang, event_name]
	if lang == "de" and event_name == "attack":
		key = "voices/de/move"
	if not bank.has_key(key) or _clock < float(_next_call.get(key, 0.0)):
		return false
	var prio: int = int(PRIORITY.get(event_name, 3))
	if _clock - _global_last_time < GLOBAL_COOLDOWN_S and prio < 8:
		return false
	if squad_id >= 0:
		var last_sq: float = float(_squad_last_time.get(squad_id, -99.0))
		if _clock - last_sq < SQUAD_COOLDOWN_S and prio < 8:
			return false

	var st := bank.pick_stream(key)
	if st == null:
		return false

	if radio_2d:
		if _radio_player.playing and prio < 8:
			return false
		_radio_player.stream = st
		_radio_player.volume_db = -6.0
		_radio_player.play()
	else:
		var slot: AudioStreamPlayer3D = null
		for p in _players_3d:
			if not (p as AudioStreamPlayer3D).playing:
				slot = p
				break
		if slot == null:
			if prio < 7:
				return false
			slot = _players_3d[0]
		slot.global_position = world_pos
		slot.stream = st
		slot.pitch_scale = 1.0
		slot.volume_db = -2.0
		slot.play()

	var wait := 3.0 if radio_2d else 12.0
	if key == "voices/ru/move":
		wait = 6.0
	_next_call[key] = _clock + wait
	_global_last_time = _clock
	if squad_id >= 0:
		_squad_last_time[squad_id] = _clock
	return true
