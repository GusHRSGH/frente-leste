class_name MenuSound
extends Node
## What the command post hears: wind, a field set between stations, the front kilometres away, steel
## plates going home, and nine pieces of music that take turns: three laments of our own (compose_laments.py) and
## six old marching songs of both armies as funeral marches, played by recorded instruments
## (compose_songs.py). Everything is recorded, the choir too.

## By the number kept in the settings. 4 has always meant all of them, so the later pieces come after it.
const MUSIC := ["", "menu_elegy", "menu_lacrimosa", "menu_chorus", "", "menu_korobeiniki", "menu_internationale", "menu_comrades", "menu_heller", "menu_soldaten", "menu_kamerad"]
const MUSIC_NAMES := ["Off", "Elegy", "Lacrimosa", "Chorus", "All in turn", "Korobeiniki", "The Internationale", "Smelo, tovarishchi", "Ein Heller", "Wenn die Soldaten", "Der gute Kamerad"]
const LISTED := [0, 4, 1, 2, 3, 5, 6, 7, 8, 9, 10]  # the order shown in the options
const ALL := 4  # every piece once, shuffled, before any comes back

signal gun  # a big one: the horizon flashes now, the thunder comes later

var weather := ""  # one more bed under the wind, set before it enters the tree
var _music: AudioStreamPlayer
var _choice := -1
var _piece := 0  # the one playing
var _bag: Array = []  # those still to come in this round
var _plate: AudioStreamPlayer
var _far: Array = []
var _next := 1.5
var _fades := {}
var _due: Array = []  # [seconds left, stream, dB]


func _ready() -> void:
	_loop("ambience/menu_wind", -13.0)
	_loop("ambience/menu_radio", -25.0)
	if weather != "":
		_loop("ambience/" + weather, -15.0)
	for i in range(4):
		_far.append(_player("Ambient"))
	_plate = _player("UI")
	_music = _player("Music")
	_music.finished.connect(func(): if is_processing(): _start(_another(), 0.5))
	set_piece(int(Settings.audio.get("menu_tune", ALL)))
	Settings.changed.connect(func(): set_piece(int(Settings.audio.get("menu_tune", ALL))))


func _player(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


func _stream(path: String) -> AudioStream:
	return load("res://assets/audio/%s.ogg" % path)


func _loop(path: String, db: float) -> void:
	var p := _player("Ambient")
	var st: AudioStreamOggVorbis = _stream(path)
	st.loop = true
	p.stream = st
	p.volume_db = -50.0
	p.play()
	_fade(p, db, 2.5)


## One fade at a time on each player: a new one takes over from the last.
func _fade(p: AudioStreamPlayer, db: float, secs: float) -> void:
	if _fades.has(p):
		_fades[p].kill()
	_fades[p] = create_tween()
	_fades[p].tween_property(p, "volume_db", db, secs)


func set_piece(i: int) -> void:
	if i < 0 or i >= MUSIC.size():
		i = ALL
	if i == _choice:
		return
	_choice = i
	if i == 0:
		_music.stop()
	else:
		_start(_another() if i == ALL else i, 3.0)


func _another() -> int:
	if _bag.is_empty():
		_bag = range(1, MUSIC.size()).filter(func(i): return i != ALL)
		_bag.shuffle()
		if _bag[-1] == _piece:
			_bag.push_front(_bag.pop_back())
	return _bag.pop_back()


func _start(i: int, fade: float) -> void:
	_piece = i
	var st: AudioStreamOggVorbis = _stream("music/" + MUSIC[i])
	st.loop = _choice != ALL
	_music.stream = st
	_music.volume_db = -36.0
	_music.play()
	_fade(_music, -8.0, fade)


## A panel slides in and locks.
func plate() -> void:
	_strike("foley/hatch_06", randf_range(0.72, 0.80), -13.0)


## The order is given: a hatch falls shut.
func shut() -> void:
	_strike("foley/hatch_01", 0.80, -6.0)


func _strike(what: String, pitch: float, db: float) -> void:
	_plate.stream = _stream(what)
	_plate.pitch_scale = pitch
	_plate.volume_db = db
	_plate.play()


## Everything dies away before the battle loads.
func fade_out(secs: float) -> void:
	set_process(false)
	for p in get_children():
		if p != _plate:
			_fade(p, -60.0, secs)


func _process(delta: float) -> void:
	_next -= delta
	if _next <= 0.0:
		_next = randf_range(4.0, 11.0)
		var r := randf()
		if r < 0.5:
			gun.emit()
			_due.append([randf_range(0.9, 2.2), "ambience/far_gun_0%d" % randi_range(1, 3), randf_range(-15.0, -8.0)])
		elif r < 0.7:
			gun.emit()
			_due.append([randf_range(0.7, 1.6), "ambience/far_blast_0%d" % randi_range(1, 2), randf_range(-16.0, -10.0)])
		else:
			_due.append([0.0, "ambience/far_burst_0%d" % randi_range(1, 3), randf_range(-23.0, -16.0)])
	for d in _due.duplicate():
		d[0] -= delta
		if d[0] <= 0.0:
			_due.erase(d)
			for p in _far:
				if not p.playing:
					p.stream = _stream(d[1])
					p.volume_db = d[2]
					p.pitch_scale = randf_range(0.88, 1.08)
					p.play()
					break
