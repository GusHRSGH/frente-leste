class_name MenuSound
extends Node
## What the command post hears: wind, a field set between stations, the front kilometres away, paper
## under the hand, and one of three pieces of music. All of it is synthesised by our own
## tools/compose_menu_audio.py; nothing is a recording.

const MUSIC := ["", "menu_elegy", "menu_lacrimosa", "menu_chorus"]
const MUSIC_NAMES := ["Off", "Elegy", "Lacrimosa", "Chorus"]

signal gun  # a big one: the horizon flashes now, the thunder comes later

var _music: AudioStreamPlayer
var _piece := -1
var _paper: AudioStreamPlayer
var _far: Array = []
var _next := 1.5
var _due: Array = []  # [seconds left, stream, dB]


func _ready() -> void:
	_loop("ambience/menu_wind", -13.0)
	_loop("ambience/menu_radio", -25.0)
	for i in range(4):
		_far.append(_player("Ambient"))
	_paper = _player("UI")
	_music = _player("Music")
	set_piece(int(Settings.audio.get("menu_music", 1)))
	Settings.changed.connect(func(): set_piece(int(Settings.audio.get("menu_music", 1))))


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
	create_tween().tween_property(p, "volume_db", db, 2.5)


func set_piece(i: int) -> void:
	i = clampi(i, 0, MUSIC.size() - 1)
	if i == _piece:
		return
	_piece = i
	if i == 0:
		_music.stop()
		return
	var st: AudioStreamOggVorbis = _stream("music/" + MUSIC[i])
	st.loop = true
	_music.stream = st
	_music.volume_db = -36.0
	_music.play()
	create_tween().tween_property(_music, "volume_db", -8.0, 3.0)


func paper() -> void:
	_paper.stream = _stream("ui/paper_0%d" % randi_range(1, 4))
	_paper.pitch_scale = randf_range(0.9, 1.12)
	_paper.volume_db = -11.0
	_paper.play()


func stamp() -> void:
	_paper.stream = _stream("ui/stamp_01")
	_paper.pitch_scale = 1.0
	_paper.volume_db = -5.0
	_paper.play()


## Everything dies away before the battle loads.
func fade_out(secs: float) -> void:
	set_process(false)
	for p in get_children():
		if p != _paper:
			create_tween().tween_property(p, "volume_db", -60.0, secs)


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
