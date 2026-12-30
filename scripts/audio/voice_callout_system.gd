class_name VoiceCalloutSystem
extends Node3D
## Who speaks, and when. One man has the floor at a time, so every line can be understood.
##
## Men ask to speak (`man`), and the most pressing request near the view gets the floor. A line can
## call for another: one man shouts that he is reloading, a different one answers that he has him covered.
## When the view is close to a fight and nobody has asked, the men there find something to shout themselves.
## What the player's own order or selection brings back (`answer`) goes ahead of the battlefield.
##
## The recorded takes and their licenses are listed in docs/FIELD_AUDIO.md.
## A side that never recorded a cue says the nearest thing. Asked before the cooldowns, so synonyms cannot bypass them.
const CUES := {
	"de": {"fear": "panic", "steady": "order", "medic": "pain"},
	"ru": {"fear": "panic", "contact": "attack", "medic": "pain", "tank": "attack"},
}

## How pressing each line is. From URGENT up it cuts short small talk (CASUAL or less).
const PRESSING := {
	"pain": 10, "grenade_in": 10, "medic": 8, "surrender": 8, "tank": 8, "panic": 7, "retreat": 7, "bail": 9, "grenade_out": 7,
	"medic_answer": 6, "cover": 6, "reload": 6, "casualty": 5, "low_ammo": 5, "ammo_answer": 5, "contact": 5,
	"attack": 4, "steady": 4, "hit": 3, "order": 3, "fear": 5,
}
const URGENT := 10
const CASUAL := 4
## How long a request stays worth saying, in seconds.
const STALE := {"pain": 1.6, "grenade_in": 1.0, "grenade_out": 0.8, "reload": 1.6, "hit": 1.5, "contact": 2.0}
## Seconds before the same thing is shouted again by anybody on that side.
const AGAIN := {"pain": 4.0, "grenade_in": 3.0, "medic": 7.0, "reload": 7.0, "hit": 12.0, "contact": 9.0, "casualty": 18.0,
	"fear": 7.0, "order": 7.0, "steady": 6.0, "low_ammo": 15.0, "tank": 12.0, "attack": 12.0, "panic": 6.0, "retreat": 14.0}
## Line -> what a comrade may answer, and how often he does.
const REPLIES := {
	"reload": [["cover", "attack"], 0.75], "pain": [["steady", "order"], 0.45], "medic": [["medic_answer"], 0.8],
	"low_ammo": [["ammo_answer"], 0.8], "fear": [["steady"], 0.65], "casualty": [["steady", "order"], 0.5],
	"contact": [["order", "attack"], 0.8], "tank": [["attack"], 0.65],
	"panic": [["steady"], 0.65], "order": [["attack"], 0.55],
}
const TAKE_REST := 40.0  # seconds before one man's recording of a line is rather not heard again
const SPARE := 45.0  # seconds between two hearings of one recording: a line with three takes rests a third of this
const REACH := 62.0  # from the middle of the view: further off a voice is lost in the battle
const HIGH := 150.0  # camera distance above which nobody is overheard

var bank: SoundBank
var focus: Node3D
var battle
var spoken: Array = []  # [seconds, side, voice, event, "field"|"answer", length], for the tests

var _field: AudioStreamPlayer3D
var _reply: AudioStreamPlayer
var _man = null  # who has the floor
var _event := ""
var _wanted: Array = []  # {ev, man, due, until, reply}
var _again := {}
var _man_again := {}
var _last_voice := ""
var _heard := {}  # recording key -> when it was last heard
var _last_answer := ""
var _answer_at := -10.0
var _quiet := 1.0  # seconds until the next unprompted line
var _pause := 0.0  # breath between two lines
var _clock := 0.0
var _casts := {}
var _rng := RandomNumberGenerator.new()  # its own: the simulation's dice stay untouched


func setup(sound_bank: SoundBank) -> void:
	bank = sound_bank
	_rng.randomize()
	var vbus := "Voices" if AudioServer.get_bus_index("Voices") >= 0 else "Master"
	_field = AudioStreamPlayer3D.new()
	_field.max_db = 3.0
	_field.max_distance = 400.0
	_field.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	_field.attenuation_filter_cutoff_hz = 20500.0
	_field.panning_strength = 0.7
	_field.bus = vbus
	add_child(_field)
	_reply = AudioStreamPlayer.new()
	_reply.bus = vbus
	add_child(_reply)
	for lang in ["de", "ru"]:
		_casts[lang] = bank.folders("voices/%s/" % lang)


func _process(delta: float) -> void:
	# Speech runs in real time, whatever the speed of the battle.
	delta /= maxf(Engine.time_scale, 0.01)
	_clock += delta
	if _field.playing:
		if _man != null and is_instance_valid(_man):
			_field.global_position = _man.global_position + Vector3(0.0, 1.5, 0.0)
	else:
		_man = null
		_event = ""
		_pause -= delta
		_quiet -= delta
	if battle == null or focus == null or battle.background or get_tree().paused:
		return
	for i in range(_wanted.size() - 1, -1, -1):
		var w: Dictionary = _wanted[i]
		if _clock > float(w["until"]) or (float(w["due"]) < float(_again.get(_side_of(w["man"]) + w["ev"], -1.0))) or not _can_speak(w["man"], w["ev"]):
			_wanted.remove_at(i)
	_give_floor()


## A man wants to shout `ev`. He may not get to: somebody else is talking, or he is out of earshot.
func man(ev: String, who, wait := 0.0) -> void:
	if battle == null or focus == null or battle.background or not is_instance_valid(who) or focus.distance > HIGH:
		return
	ev = _cue(_side(who), ev)
	if not _can_speak(who, ev) or _far(who) > _reach():
		return
	if _clock + wait < float(_again.get(_side(who) + ev, -1.0)):
		return
	for w in _wanted:
		if w["man"] == who and w["ev"] == ev:
			return
	if _wanted.size() < 24:
		_wanted.append({"ev": ev, "man": who, "due": _clock + wait, "until": _clock + wait + float(STALE.get(ev, 2.5)), "reply": wait > 0.0})


## One of `units` answers the player: selected, or given an order. Heard at any zoom.
func answer(ev: String, units: Array) -> void:
	var men := units.filter(func(u): return u != null and is_instance_valid(u) and u.is_active())
	if men.is_empty():
		return
	var calm: bool = ev == "select"
	# Clicking about: the man who is talking finishes. An order is worth interrupting a greeting for.
	if _reply.playing and (calm or _last_answer != "select"):
		return
	if calm and _clock - _answer_at < 0.7:
		return
	var who = men[_rng.randi() % men.size()]
	for u in men:  # rather not the voice that spoke last
		if _worn(u, ev) < _worn(who, ev):
			who = u
	# Acknowledge hold, dig and withdrawal without calling out an unrelated order.
	if not bank.has_key(_key(who, ev)):
		ev = "select"
	if _resting(who, ev):  # better a silent nod than the same words again
		return
	var st := bank.pick_stream(_key(who, ev))
	if st == null:
		return
	_hush()
	_reply.stream = st
	_reply.pitch_scale = _pitch(who)
	_reply.volume_db = 1.0
	_reply.play()
	_last_answer = "select" if calm else ev
	_answer_at = _clock
	_pause = 0.35
	_note(who, ev, "answer", st)


## A line nobody in particular says ("victory"), heard at any zoom.
func announce(lang: String, ev: String) -> void:
	var cast: Array = _casts.get(lang, [])
	for v in cast:
		var key := "voices/%s/%s/%s" % [lang, v, ev]
		if bank.has_key(key):
			_hush()
			_reply.stream = bank.pick_stream(key)
			_reply.pitch_scale = 1.0
			_reply.play()
			return


## Stop on the same frame. A delayed stop can cut the next field line short.
func _hush() -> void:
	_field.stop()
	_reply.stop()
	_wanted.clear()


# ---------------------------------------------------------------- the floor

func _give_floor() -> void:
	if _reply.playing or focus.distance > HIGH:
		return
	var best := {}
	var top := -INF
	for w in _wanted:
		if _clock < float(w["due"]):
			continue
		var far := _far(w["man"])
		if far > _reach():
			continue
		var s := float(PRESSING.get(w["ev"], 3)) - far / 25.0 + (3.0 if w["reply"] else 0.0)
		s -= _worn(w["man"], w["ev"]) * 1.5
		if s > top:
			top = s
			best = w
	if best.is_empty():
		if not _field.playing and _quiet <= 0.0 and _pause <= 0.0:
			_chatter()
		return
	var pressing := int(PRESSING.get(best["ev"], 3))
	if _field.playing:
		if pressing < URGENT or int(PRESSING.get(_event, 3)) > CASUAL:
			return
	elif _pause > 0.0 and pressing < URGENT and not best["reply"]:
		return
	_wanted.erase(best)
	_speak(best["ev"], best["man"], best["reply"])


func _speak(ev: String, who, reply := false) -> void:
	var st := bank.pick_stream(_key(who, ev))
	if st == null:
		return
	var up: float = focus.distance
	var far := _far(who)
	_field.stop()
	_field.stream = st
	_field.pitch_scale = _pitch(who)
	# The ear is where the view points, not up where the camera hangs.
	_field.unit_size = clampf(up, 12.0, 170.0)
	_field.volume_db = 3.0 - maxf(0.0, up - 45.0) * 0.07 - far * 0.09
	_field.global_position = who.global_position + Vector3(0.0, 1.5, 0.0)
	_field.play()
	_man = who
	_event = ev
	if "model" in who and who.model != null and who.model.has_method("shout"):
		who.model.shout(st.get_length())
	var side := _side(who)
	_again[side + ev] = _clock + float(AGAIN.get(ev, 5.0))
	_man_again[who.get_instance_id()] = _clock + 6.0
	# From high up only the odd shout carries; close in it hardly stops.
	_pause = _rng.randf_range(0.12, 0.4) + clampf((up - 45.0) / 105.0, 0.0, 1.0) * _rng.randf_range(2.0, 4.5)
	_quiet = _next_quiet()
	_note(who, ev, "field", st)
	if REPLIES.has(ev) and (not reply or ev == "casualty"):
		var r: Array = REPLIES[ev]
		if _rng.randf() < float(r[1]):
			_call_reply(r[0], who, st.get_length() / _pitch(who))


func _call_reply(choices: Array, to, after: float) -> void:
	var ev: String = choices[_rng.randi() % choices.size()]
	var best = null
	var top := -INF
	for s in battle.soldiers:
		if s == to or s.team != to.team or not _can_speak(s, ev) or _far(s) > _reach():
			continue
		var d: float = s.global_position.distance_to(to.global_position)
		if d > 32.0:
			continue
		var score := -d / 10.0 + _rng.randf() * 1.5
		score -= _worn(s, ev) * 3.0
		if ev in ["steady", "order"] and _leads(s):
			score += 2.5
		if score > top:
			top = score
			best = s
	if best != null:
		man(ev, best, after + _rng.randf_range(0.15, 0.5))


## Nobody asked to speak, but there is a fight under the view: somebody there says what he is going through.
func _chatter() -> void:
	_quiet = 0.8
	if focus.distance > HIGH:
		return
	var best = null
	var line := ""
	var top := 0.0
	for s in battle.soldiers:
		if not s.is_alive() or _far(s) > _reach() or _clock < float(_man_again.get(s.get_instance_id(), -1.0)):
			continue
		var thought := _mind(s)
		var ev := _cue(_side(s), thought)
		if ev == "" or not _can_speak(s, ev) or _clock < float(_again.get(_side(s) + ev, -1.0)):
			continue
		var score := 3.0 - _far(s) / 25.0 + _rng.randf() * 2.0 - _worn(s, ev)
		if score > top:
			top = score
			best = s
			line = ev
	if best != null:
		_speak(line, best)


## What is on this man's mind.
func _mind(s) -> String:
	if s.is_down():
		return "medic" if s.rescuer == null else ""
	if not s.is_active():
		return ""
	if s.state == s.State.PANIC:
		return "panic"
	if not _under_fire(s) and s.target == null:
		return ""
	if _leads(s):
		return "steady" if s.suppression > 45.0 else "order"
	if (s.suppression > 40.0 or s.morale < 45.0) and (s.target == null or _rng.randf() < 0.45):
		return "fear"
	if s.target != null:
		return "contact" if _rng.randf() < 0.5 else "order"
	return ""


## The closer the view, the more is overheard.
func _next_quiet() -> float:
	return lerpf(0.7, 5.5, clampf((focus.distance - 25.0) / 110.0, 0.0, 1.0)) * _rng.randf_range(0.7, 1.4)


# ---------------------------------------------------------------- the men

func _can_speak(who, ev: String) -> bool:
	if who == null or not is_instance_valid(who):
		return false
	# Unseen enemies do not give themselves away.
	if who.team != battle.player_team and not who.seen:
		return false
	if not who.has_method("is_tank"):
		if ev in ["pain", "medic"]:
			return who.is_alive() and bank.has_key(_key(who, ev)) and not _resting(who, ev)
		if not who.is_active():
			return false
	return bank.has_key(_key(who, ev)) and not _resting(who, ev)


func _under_fire(who) -> bool:
	return "suppression" in who and (who.suppression > 12.0 or battle.sim_time - float(who.last_hit_time) < 6.0)


func _leads(who) -> bool:
	return who.role == "officer" or who._rank_kind() in ["nco", "corporal", "officer"]


func _side_of(who) -> String:
	return _side(who) if who != null and is_instance_valid(who) else ""


func _side(who) -> String:
	return "de" if who.team == 0 else "ru"


func _voice(who, ev: String) -> String:
	var side := _side(who)
	var cast: Array = _casts.get(side, [])
	if cast.is_empty():
		return ""
	var n: int = who.get_instance_id() / 7
	var own: String = cast[n % cast.size()]
	if bank.has_key("voices/%s/%s/%s" % [side, own, ev]):
		return side + own
	# Not every man recorded every line: those who did share out the rest.
	var can := cast.filter(func(v): return bank.has_key("voices/%s/%s/%s" % [side, v, ev]))
	return side + str(own if can.is_empty() else can[n / 13 % can.size()])


func _cue(side: String, ev: String) -> String:
	for v in _casts.get(side, []):
		if bank.has_key("voices/%s/%s/%s" % [side, v, ev]):
			return ev
	return CUES[side].get(ev, ev)


## How tired the ear is of this man saying this: 0 fresh, up to 3.
func _worn(who, ev: String) -> float:
	var ago := _clock - float(_heard.get(_key(who, ev), -TAKE_REST))
	return (1.0 if _voice(who, ev) == _last_voice else 0.0) + 2.0 * clampf(1.0 - ago / TAKE_REST, 0.0, 1.0)


## The game has few recorded words. The fewer the takes of a line, the longer it keeps quiet.
func _resting(who, ev: String) -> bool:
	var key := _key(who, ev)
	return _clock - float(_heard.get(key, -SPARE)) < SPARE / maxf(1.0, bank.takes(key))


func _key(who, ev: String) -> String:
	var v := _voice(who, ev)
	return "voices/%s/%s/%s" % [v.left(2), v.substr(2), ev]


func _pitch(who) -> float:
	return 0.95 + float(who.get_instance_id() / 11 % 11) * 0.01  # his own, always the same


## Metres across the ground from the middle of the view.
func _far(who) -> float:
	return Vector2(who.global_position.x - focus.global_position.x, who.global_position.z - focus.global_position.z).length()


func _reach() -> float:
	return REACH if focus.distance <= HIGH else 0.0


func _note(who, ev: String, how: String, st: AudioStream) -> void:
	_last_voice = _voice(who, ev)
	_heard[_key(who, ev)] = _clock
	spoken.append([_clock, _side(who), _last_voice, ev, how, st.get_length() / _pitch(who), who.get_instance_id()])
	if spoken.size() > 400:
		spoken.pop_front()
