class_name AmbienceController
extends Node
## Manages layered Menu & In-Game ambient soundscapes (wind, distant front, birds, rain, crickets)
## with smooth combat-intensity ducking and seamless external .ogg/.mp3/.wav override via SoundBank.

var bank: SoundBank
var _layers: Dictionary = {}   # layer_name -> AudioStreamPlayer
var _target_db: Dictionary = {}
var _combat_intensity := 0.0


func setup(sound_bank: SoundBank) -> void:
	bank = sound_bank


func start_menu_ambience() -> void:
	_play_layer("menu_wind", "ambience/menu_wind", -18.0)
	_play_layer("menu_front", "ambience/distant_front", -24.0)


func start_battle_ambience(weather_preset: int) -> void:
	stop_all()
	_play_layer("wind", "ambience/wind", -20.0 if weather_preset == 3 else -26.0)
	if weather_preset == 1:
		_play_layer("crickets", "ambience/crickets", -28.0)
	elif weather_preset == 3:
		_play_layer("rain", "ambience/rain", -14.0)
	_play_layer("front", "ambience/distant_front", -22.0)


func set_combat_intensity(level: float) -> void:
	_combat_intensity = clampf(level, 0.0, 1.0)


func stop_all() -> void:
	for p in _layers.values():
		if is_instance_valid(p):
			(p as AudioStreamPlayer).stop()
			(p as AudioStreamPlayer).queue_free()
	_layers.clear()
	_target_db.clear()


func _play_layer(layer_name: String, bank_key: String, db: float) -> void:
	if bank == null:
		return
	var st := bank.pick_stream(bank_key)
	if st == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = st
	p.volume_db = -55.0
	p.bus = "Ambient" if AudioServer.get_bus_index("Ambient") >= 0 else "Master"
	add_child(p)
	p.play()
	_layers[layer_name] = p
	_target_db[layer_name] = db


func _process(delta: float) -> void:
	for lname in _layers.keys():
		var p: AudioStreamPlayer = _layers[lname]
		if not is_instance_valid(p):
			continue
		var tgt: float = float(_target_db.get(lname, -24.0))
		if lname == "crickets":
			tgt = lerpf(tgt, -58.0, _combat_intensity)
		p.volume_db = lerpf(p.volume_db, tgt, minf(1.0, delta * 2.5))
