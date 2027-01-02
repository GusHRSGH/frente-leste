class_name SoldierChat
extends CanvasLayer
## Talk between the fights, and shouts in them. When the player's men stand idle and it is quiet, two who are close
## together chat in speech bubbles over their heads. Text only: the voices of a fight are recorded (VoiceCalloutSystem).
## With the enemy about nobody tells stories: then a bubble is one short line about what is happening to that man
## (`cry`: contact, a hit, reloading; `_look_round`: pinned, flanked, crossing water), and perhaps a comrade's answer.
## Three kinds: something that has just happened (a wound, a flag, a burning tank), a story one of them tells,
## or small talk. The first shot, an order or a zoom out ends it; a story goes on later where it stopped.
## Lines and when they fit: tools/soldier_chats.txt, soldier_stories.txt and soldier_combat.txt, built into
## data/soldier_chats.json by tools/soldier_chats.py. The bubble is frosted glass in the colours of his side.

const MAX_CAM := 78.0  # above this the bubbles would hide more than they tell
const NEAR := 9.0  # metres between the two men
const QUIET := 12.0  # seconds without fire around them
const WIDTH := 236.0
const SIZE := 14
const HOMES := [
	["Kassel", "Bamberg", "Emden", "Passau", "Görlitz", "Trier", "Celle", "Ulm", "Rostock", "Erfurt", "Siegen", "Bayreuth"],
	["Tula", "Vologda", "Saratov", "Omsk", "Ryazan", "Kostroma", "Penza", "Perm", "Tambov", "Irkutsk", "Vyatka", "Murom"],
]
const INK := Color(0.97, 0.96, 0.92)
const TINT := [Color(0.27, 0.29, 0.31, 0.66), Color(0.46, 0.055, 0.05, 0.68)]
const NAME := [Color(0.80, 0.85, 0.90), Color(1.0, 0.80, 0.42)]
const EMBLEM := ["res://assets/ui/chat/iron_cross.png", "res://assets/ui/chat/hammer_sickle.png"]
const EMBLEM_INK := [Color(0.93, 0.95, 0.97, 0.26), Color(1.0, 0.77, 0.33, 0.34)]
const TAIL := 10.0
const FIGHT_CAM := 95.0  # shouts are short, so they may be read from higher up
const FIGHT_NEAR := 100.0  # an enemy in sight this close, or a man under fire, is a fight
const GAP := 2.6  # seconds between two shouts
## How much a cry matters: a greater one cuts in on a lesser one.
const WEIGHT := {"grenade_in": 5, "pain": 4, "tank": 4, "medic": 4, "flank": 4, "casualty": 3, "panic": 3, "retreat": 3, "tank_dead": 3, "contact": 3,
	"pinned": 2, "low_ammo": 2, "medic_answer": 2, "fear": 2, "grenade_out": 2, "hit": 2, "reload": 1, "water": 1, "advance": 1, "tree": 1, "quiet": 1, "fight": 0}
const ROOM := 14.0  # for the shadow round the glass
const AGAIN := ["Where was I? Right.", "So, as I was saying.", "Now, where did I stop? Yes.", "Anyway. My story."]
const GLASS := """
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D emblem : repeat_disable, filter_linear_mipmap;
uniform vec2 size;
uniform vec4 box;  // where the glass lies in this rectangle: x, y, width, height
uniform vec2 tip;  // the end of the tail
uniform float tail_x;
uniform vec4 tint;
uniform vec4 emblem_ink;
uniform float alpha;

float grain(vec2 p) {
	return fract(sin(dot(floor(p), vec2(12.9898, 78.233))) * 43758.5453);
}

float shape(vec2 p) {
	vec2 h = box.zw * 0.5;
	vec2 q = abs(p - box.xy - h) - h + 10.0;
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 10.0;
	float t = clamp((p.y - box.y - box.w) / max(tip.y - box.y - box.w, 1.0), 0.0, 1.0);
	float below = max(abs(p.x - mix(tail_x, tip.x, t)) - 8.0 * (1.0 - t), max(box.y + box.w - 1.0 - p.y, p.y - tip.y));
	return min(d, below);
}

void fragment() {
	vec2 p = UV * size;
	float d = shape(p);
	float on = smoothstep(0.6, -0.6, d);
	// What lies behind, seen through ground glass
	vec3 back = vec3(0.0);
	for (int i = 0; i < 12; i++) {
		float a = float(i) * 2.39996;
		back += textureLod(screen, SCREEN_UV + vec2(cos(a), sin(a)) * sqrt(float(i) + 0.5) * 5.5 * SCREEN_PIXEL_SIZE, 2.5).rgb;
	}
	back /= 12.0;
	back = mix(vec3(dot(back, vec3(0.3, 0.59, 0.11))), back, 0.75);
	float v = clamp((p.y - box.y) / box.w, 0.0, 1.0);
	vec3 c = mix(back, tint.rgb * mix(1.18, 0.86, v), tint.a);
	c += (grain(p) - 0.5) * 0.028;
	c += vec3(0.05) * smoothstep(0.35, 0.0, v);  // light falling on the upper half
	// The emblem, pressed in at the right and cut off by the edge
	float s = clamp(box.w * 1.05, 62.0, 104.0);
	vec2 e = (p - vec2(box.x + box.z - s * 0.5 - 3.0, box.y + box.w * 0.5)) / s + 0.5;
	if (e.x > 0.0 && e.y > 0.0 && e.x < 1.0 && e.y < 1.0) {
		float m = texture(emblem, e).a;
		float lit = m - texture(emblem, e + vec2(0.012, 0.016)).a;
		c = mix(c, emblem_ink.rgb, m * emblem_ink.a) + lit * 0.10;
	}
	c += vec3(0.20) * smoothstep(-1.8, -0.6, d) * mix(1.0, 0.35, v);  // the cut edge
	float shade = 0.34 * smoothstep(12.0, 0.0, shape(p - vec2(0.0, 3.0)));
	COLOR = vec4(mix(vec3(0.0), c, on), mix(shade, 1.0, on) * alpha);
}
"""

var battle
var said: Array = []  # [line, who], for the tests

var _canvas: Control
var _all := {}
var _left := {}  # small talk not used yet this round
var _told := {}  # stories and events: once per battle
var _broken := {}  # the story that was broken off: pair, lines, at
var _kind := ""
var _flags := -1  # how many flags we held at the start
var _glass: ColorRect
var _used := {}  # line -> how often it was said
var _pair: Array = []
var _lines: Array = []
var _at := 0
var _t := 0.0
var _len := 0.0
var _rest := 4.0
var _rng := RandomNumberGenerator.new()
var _hold := 0.0  # until the next shout
var _look := 0.0
var _again := {}  # cry -> when it may come back
var _weight := 0
var _hot := -1000.0  # when there was last a fight in the picture
var _wrecks := 0


func _ready() -> void:
	layer = 41
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_glass = ColorRect.new()
	_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glass.visible = false
	var sh := Shader.new()
	sh.code = GLASS
	_glass.material = ShaderMaterial.new()
	_glass.material.shader = sh
	add_child(_glass)
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_bubble)
	add_child(_canvas)
	var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/soldier_chats.json"))
	if d is Dictionary:
		_all = d


func _process(delta: float) -> void:
	if battle == null or battle.background or battle.camera_rig == null or not battle.ready_done:
		return
	if not _pair.is_empty():
		_canvas.queue_redraw()
	if get_tree().paused:
		return
	if _flags < 0:
		_flags = _held()
	delta /= maxf(Engine.time_scale, 0.01)
	_hold -= delta
	_look -= delta
	if _look <= 0.0:
		_look = 1.1
		_look_round()
	if _kind == "combat" and not _pair.is_empty():
		_t += delta
		var who = _pair[int(_lines[_at][0])]
		if not is_instance_valid(who) or not (who.is_active() or who.is_down()):
			_end(6.0)
		elif _t >= _len:
			_at += 1
			if _at < _lines.size() and is_instance_valid(_pair[1]) and _pair[1].is_active():
				_line()
			else:
				_end(6.0)
		return
	if _pair.is_empty():
		_rest -= delta
		if _rest <= 0.0:
			_rest = 1.5
			if bool(Settings.game.get("soldier_chats", true)) and battle.camera_rig.distance <= MAX_CAM:
				_begin()
		return
	if not _idle(_pair[0]) or not _idle(_pair[1]) or _fight_at(_pair[0]) or battle.camera_rig.distance > MAX_CAM * 1.15:
		if _kind == "story" and _at > 0 and _at < _lines.size() - 1:
			_broken = {"pair": _pair, "lines": _lines, "at": _at}
		_end(6.0)
		return
	_t += delta
	if _t >= _len:
		_at += 1
		if _at >= _lines.size():
			_end(_rng.randf_range(9.0, 20.0))
		else:
			_line()


## The story that a fight or an order cut short, when both men sit together again.
func _resume() -> bool:
	if _broken.is_empty():
		return false
	var two: Array = _broken["pair"]
	for s in two:
		if not is_instance_valid(s) or not s.is_active():
			_broken = {}
			return false
	if not (_idle(two[0]) and _idle(two[1]) and _on_screen(two[0]) and two[0].global_position.distance_to(two[1].global_position) < NEAR * 1.5):
		return false
	var at: int = _broken["at"]
	while at > 0 and _broken["lines"][at][0] != 0:
		at -= 1
	_pair = two
	_lines = [[0, AGAIN[_rng.randi() % AGAIN.size()]]] + _broken["lines"].slice(at)
	_kind = "story"
	_broken = {}
	_at = 0
	_line()
	return true


func _begin() -> void:
	if battle.sim_time - _hot > 15.0 and _resume():
		return
	var men: Array = battle.active_soldiers(battle.player_team).filter(func(s): return _idle(s) and _on_screen(s))
	if men.size() < 2 or battle.sim_time - _hot < 15.0 or _fight_at(men[0]):
		return
	var best: Array = []
	var top := INF
	for i in men.size():
		for j in range(i + 1, men.size()):
			var d: float = men[i].global_position.distance_to(men[j].global_position)
			if d > NEAR:
				continue
			var c: Vector3 = (men[i].global_position + men[j].global_position) * 0.5 - battle.camera_rig.global_position
			var score := Vector2(c.x, c.z).length() + _rng.randf() * 14.0
			if score < top:
				top = score
				best = [men[i], men[j]]
	if best.is_empty():
		return
	if _rng.randf() < 0.5:
		best.reverse()
	_pair = best
	var chat := _pick("de" if battle.player_team == 0 else "ru")
	if chat.is_empty():
		_pair = []
		return
	_kind = chat["kind"]
	_lines = _compose(chat["turns"], chat["who"])
	_at = 0
	_line()


## First what has just happened, then a story, then small talk that fits the hour and the weather.
func _pick(side: String) -> Dictionary:
	var fits := func(c): return _fits(str(c.get("when", "")))
	for kind in ["event", "story"]:
		if _rng.randf() < 0.35:
			continue
		var fresh: Array = _all.get(side, []).filter(func(c): return c["kind"] == kind and not _told.has(c["turns"][0][0]) and _fits(str(c["when"])))
		if not fresh.is_empty():
			var c: Dictionary = fresh[_rng.randi() % fresh.size()]
			_told[c["turns"][0][0]] = true
			if c["when"] in ["hurt", "ace"] and not _is(c["when"], _pair[1]):
				_pair.reverse()  # it is about the one who listens
			return c
	var left: Array = _left.get(side, []).filter(fits)
	if left.is_empty():
		_left[side] = _all.get(side, []).filter(func(c): return c["kind"] == "talk")
		left = _left[side].filter(fits)
	if left.is_empty():
		return {}
	var c: Dictionary = left[_rng.randi() % left.size()]
	_left[side].erase(c)
	return c


## One version of every turn, the least used first, so a subject that comes back is another conversation.
func _compose(turns: Array, who_says: Array) -> Array:
	var out := []
	for i in turns.size():
		var best := ""
		var top := INF
		for t in turns[i]:
			var score := float(_used.get(t, 0)) + _rng.randf() * 0.9
			if score < top:
				top = score
				best = t
		_used[best] = int(_used.get(best, 0)) + 1
		var me: int = who_says[i]
		var who = _pair[me]
		var dead = _fallen()
		out.append([me, best.format({"mate": _surname(_pair[1 - me]), "home": HOMES[who.team][who.get_instance_id() / 5 % HOMES[who.team].size()],
			"fallen": _surname(dead) if dead != null else ""})])
	return out


## The last of ours to die, or null.
func _fallen():
	for i in range(battle.soldiers.size() - 1, -1, -1):
		var s = battle.soldiers[i]
		if is_instance_valid(s) and s.team == battle.player_team and s.state == s.State.DEAD:
			return s
	return null


func _surname(s) -> String:
	var parts := str(s.display_name).split(" ", false)
	return parts[parts.size() - 1] if parts.size() > 0 else ""


func _held() -> int:
	return battle.capture.owned(battle.player_team) if battle.capture != null else 0


func _is(what: String, s) -> bool:
	return s.bandaged if what == "hurt" else s.kills >= 2


func _fits(when: String) -> bool:
	match when:
		"hurt", "ace":
			return _is(when, _pair[0]) or _is(when, _pair[1])
		"flag":
			return _held() > _flags
		"tank":
			return battle.tanks.any(func(t): return is_instance_valid(t) and t.team != battle.player_team and not t.is_alive())
		"start":
			return battle.sim_time < 300.0 and int(battle.stats["kills"][0]) + int(battle.stats["kills"][1]) == 0
		"":
			return true
		"rain":
			return battle.weather != null and battle.weather.raining
		"fallen":
			return _fallen() != null
		"after":
			return int(battle.stats["kills"][0]) + int(battle.stats["kills"][1]) > 2
	return battle.weather != null and battle.weather.time_key == when


# ---------------------------------------------------------------- in the fight

## An enemy we see near him, or one of ours near him under fire.
func _fight_at(s) -> bool:
	var at: Vector3 = s.global_position
	var r2 := FIGHT_NEAR * FIGHT_NEAR
	for o in battle.active_soldiers(battle.player_team):
		if (o.target != null or battle.sim_time - float(o.last_hit_time) < QUIET or battle.sim_time - float(o.last_suppressed_time) < QUIET) \
				and o.global_position.distance_squared_to(at) < r2:
			return true
	return battle.visible_enemies(battle.player_team).any(func(e): return e.global_position.distance_squared_to(at) < r2)


## Something happens to `who` that he would shout about (Sound.shout). Most of it nobody hears.
func cry(ev: String, who) -> void:
	if not WEIGHT.has(ev) or battle == null or battle.background or battle.camera_rig == null or not battle.ready_done or not bool(Settings.game.get("soldier_chats", true)):
		return
	if not is_instance_valid(who) or not "squad_id" in who or who.team != battle.player_team or battle.camera_rig.distance > FIGHT_CAM:
		return
	var w: int = WEIGHT[ev]
	var busy: bool = not _pair.is_empty() and _kind == "combat"
	if (busy and (w <= _weight or _t < 0.7)) or (not busy and _hold > 0.0 and w < 4) or battle.sim_time < float(_again.get(ev, -1.0)) or not _on_screen(who):
		return
	var side := "de" if battle.player_team == 0 else "ru"
	var fits: Array = _all.get(side, []).filter(func(c): return c["kind"] == "combat" and c["when"] == ev)
	if fits.is_empty():
		return
	var foe = _foe_of(who)
	if ev in ["contact", "tank", "flank"] and foe == null:
		return
	if ev in ["contact", "tank", "flank"] and foe != null and battle.soldier_mode != null and is_instance_valid(battle.soldier_mode):
		var pkind := "tank" if foe.has_method("is_tank") else ("gun" if foe.has_method("is_field_gun") else "inf")
		battle.soldier_mode.add_enemy_ping(foe.global_position, pkind, _surname(who), 15.0)
	var mate = null
	var near := 14.0 * 14.0
	for o in battle.squad_members(who.team, who.squad_id):
		var d: float = o.global_position.distance_squared_to(who.global_position)
		if o != who and o.is_active() and o.state != o.State.PANIC and o.riding_vehicle == null and d < near:
			near = d
			mate = o
	if _kind == "story" and _at > 0 and _at < _lines.size() - 1 and not _pair.is_empty():
		_broken = {"pair": _pair, "lines": _lines, "at": _at}
	var c: Dictionary = fits[_rng.randi() % fits.size()]
	_pair = [who, mate if mate != null else who]
	_lines = _compose(c["turns"], c["who"])
	if mate == null:
		_lines = _lines.filter(func(l): return l[0] == 0 and not str(l[1]).contains(_surname(who)))
		if _lines.is_empty():
			_pair = []
			return
	elif _lines.size() > 1 and _rng.randf() < 0.35:
		_lines.resize(1)
	if foe != null:
		for l in _lines:
			l[1] = str(l[1]).replace("{where}", _where(foe.global_position, who.global_position))
	_kind = "combat"
	_weight = w
	_at = 0
	_again[ev] = battle.sim_time + (9.0 if w >= 3 else 16.0)
	who.speech_timer = 0.0  # one bubble says it, not two
	_line()


## A line written for this moment: the sergeant's orders and what comrades say in soldier mode.
func speak(who, text: String, weight := 3) -> void:
	if battle == null or battle.background or not is_instance_valid(who):
		return
	if not _pair.is_empty() and _kind == "combat" and weight <= _weight and _t < _len * 0.7:
		return
	_pair = [who, who]
	_lines = [[0, text]]
	_kind = "combat"
	_weight = weight
	_at = 0
	_line()
	_len += 0.9
	_hold = 4.0


## The tank or man he would mean.
func _foe_of(who):
	if who.target != null and is_instance_valid(who.target):
		return who.target
	var best = null
	var top := 160.0 * 160.0
	for e in battle.visible_enemies(who.team) + battle.visible_tanks[who.team].keys():
		if is_instance_valid(e) and e.is_active():
			var d: float = e.global_position.distance_squared_to(who.global_position)
			if d < top:
				top = d
				best = e
	return best


## Where that is, in words: by what stands there, else by the compass (north is up on the map).
func _where(at: Vector3, from: Vector3) -> String:
	for h in battle.grid.rooms:
		if h.contains(at):
			return "in the house"
	for h in battle.grid.rooms:
		if at.distance_to(h.global_position) < 11.0:
			return "by the house"
	if battle.river != null and battle.river.water_over(battle.terrain, at.x, at.z) > 0.0:
		return "in the river"
	if OrganicTrees.trunk_near(at, 5.0) != Vector3.INF:
		return "in the trees"
	var d := at - from
	return "to the " + ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"][posmod(roundi(atan2(d.x, -d.z) / (PI / 4.0)), 8)]


## What a man says without anybody having made a noise about it.
func _look_round() -> void:
	if battle.camera_rig.distance > FIGHT_CAM or not bool(Settings.game.get("soldier_chats", true)):
		return
	var dead := 0
	for t in battle.tanks:
		if is_instance_valid(t) and t.team != battle.player_team and not t.is_alive():
			dead += 1
	var men: Array = battle.active_soldiers(battle.player_team).filter(func(s): return s.riding_vehicle == null and s.manned_gun == null and s.state != s.State.PANIC and _on_screen(s))
	if men.is_empty():
		_wrecks = dead
		return
	men.shuffle()
	var in_fight := _fight_at(men[0])
	if in_fight:
		_hot = battle.sim_time
	if dead > _wrecks:
		_wrecks = dead
		cry("tank_dead", men[0])
	if _hold > 0.0 or not _pair.is_empty():
		return
	if not in_fight:
		if battle.sim_time - _hot > 7.0 and battle.sim_time - _hot < 13.0:
			cry("quiet", men[0])
		return
	for s in men.slice(0, 8):
		var ev := ""
		if s.is_moving():
			if battle.river != null and battle.river.water_over(battle.terrain, s.global_position.x, s.global_position.z) > 0.15:
				ev = "water"
			elif s.suppression > 8.0 or s.target != null:
				ev = "advance"
		elif s.suppression > 50.0:
			ev = "pinned"
		else:
			var foe = s.target if s.target != null and is_instance_valid(s.target) else null
			if foe != null and s.facing.dot((foe.global_position - s.global_position).normalized()) < -0.2 and foe.global_position.distance_to(s.global_position) < 70.0:
				ev = "flank"
			elif foe != null and OrganicTrees.trunk_near(s.global_position, 1.3) != Vector3.INF and _rng.randf() < 0.5:
				ev = "tree"
			elif foe != null:
				ev = "fight"
		if ev != "":
			cry(ev, s)
			if not _pair.is_empty():
				return


func _line() -> void:
	var text: String = _lines[_at][1]
	_t = 0.0
	_len = (1.25 + text.length() * 0.036) if _kind == "combat" else 1.7 + text.length() * 0.055 + (0.9 if text.begins_with("...") else 0.0)
	said.append([text, _pair[int(_lines[_at][0])]])
	if battle.test_chat:
		print("[chat] %s %d/%d %s: %s" % [_kind, _at + 1, _lines.size(), _surname(said[-1][1]), text])


func _end(rest: float) -> void:
	_pair = []
	_hold = GAP if _kind == "combat" else 0.0
	_rest = 1.0 if battle.test_chat else rest
	_canvas.queue_redraw()


func _idle(s) -> bool:
	return s != null and is_instance_valid(s) and s.is_active() and s.state != s.State.PANIC and s.state != s.State.RETREATING \
		and not s.is_moving() and s.target == null and not s.digging and s.flag_job == null and s.suppression < 5.0 and s.rescuing == null \
		and battle.sim_time - float(s.last_hit_time) > QUIET and battle.sim_time - float(s.last_suppressed_time) > QUIET


func _on_screen(s) -> bool:
	var cam: Camera3D = battle.camera_rig.cam
	var p: Vector3 = s.global_position + Vector3(0, 1.6, 0)
	var view := _canvas.get_viewport_rect()
	return view.size.x > 180 and view.size.y > 180 and not cam.is_position_behind(p) and view.grow(-90.0).has_point(cam.unproject_position(p))


func _draw_bubble() -> void:
	_glass.visible = false
	if _pair.is_empty() or _at >= _lines.size() or battle.hud.menu_open():
		return
	var who = _pair[int(_lines[_at][0])]
	if not is_instance_valid(who):
		return
	var cam: Camera3D = battle.camera_rig.cam
	var head: Vector3 = who.global_position + Vector3(0.0, SoldierMoveConfig.HEAD_TAG_HEIGHT_OFFSET, 0.0)
	if cam.is_position_behind(head):
		return
	var tip := cam.unproject_position(head) - Vector2(0, 24)  # over his name tag
	var a := smoothstep(0.0, 0.18, _t) * (1.0 - smoothstep(_len - 0.2, _len, _t))
	var font := ThemeDB.fallback_font
	var text: String = _lines[_at][1]
	var ts := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, WIDTH, SIZE)
	var name_text := _surname(who)
	var w := maxf(ts.x, font.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x) + 40.0
	var h := ts.y + 29.0
	var view := _canvas.get_viewport_rect()
	var r := Rect2(clampf(tip.x - w * 0.5, 6.0, view.size.x - w - 6.0), tip.y - h - TAIL + (1.0 - smoothstep(0.0, 0.18, _t)) * 6.0, w, h)
	if battle.driver != null and battle.driver.active() or battle.soldier_driver != null and battle.soldier_driver.active():
		# The middle of the sight belongs to the target and what is written over it.
		var keep := Rect2(view.size * 0.5 - Vector2(250, 64), Vector2(500, 128))
		if r.intersects(keep):
			r.position.y = maxf(6.0, keep.position.y - h - TAIL - 4.0)
	var side: int = who.team
	_glass.position = r.position - Vector2(ROOM, ROOM)
	_glass.size = r.size + Vector2(ROOM, ROOM) * 2.0
	var m: ShaderMaterial = _glass.material
	m.set_shader_parameter("size", _glass.size)
	m.set_shader_parameter("box", Vector4(ROOM, ROOM, w, h))
	m.set_shader_parameter("tail_x", clampf(tip.x, r.position.x + 18.0, r.end.x - 18.0) - _glass.position.x)
	m.set_shader_parameter("tip", Vector2(clampf(tip.x, r.position.x + 2.0, r.end.x - 2.0) - _glass.position.x, ROOM + h + TAIL))
	m.set_shader_parameter("tint", TINT[side])
	m.set_shader_parameter("emblem", load(EMBLEM[side]))
	m.set_shader_parameter("emblem_ink", EMBLEM_INK[side])
	m.set_shader_parameter("alpha", a)
	_glass.visible = true
	var at := r.position + Vector2(13, 17)
	_canvas.draw_string_outline(font, at, name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 3, Color(0, 0, 0, 0.45 * a))
	_canvas.draw_string(font, at, name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(NAME[side], a))
	at = r.position + Vector2(13, 22 + font.get_ascent(SIZE))
	_canvas.draw_multiline_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, WIDTH, SIZE, -1, 3, Color(0, 0, 0, 0.45 * a))
	_canvas.draw_multiline_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, WIDTH, SIZE, -1, Color(INK, a))
