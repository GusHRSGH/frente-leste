extends Node
## Interface language. The game is written in English; data/lang/pt.json holds the
## Portuguese text:
##   "ui":    English text -> Portuguese (same printf placeholders, same order)
##   "log":   English log format -> Portuguese with {0}, {1}... (any order)
##   "words": short words that appear inside log lines (reasons, crew posts, verbs...)
## Log lines are stored in English and translated when shown, so switching the
## language mid-battle also translates what is already on screen.

var _ui := {}
var _words := {}
var _patterns: Array = []  # [RegEx, template]
var _cache := {}
var _scache := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var f := FileAccess.open("res://data/lang/pt.json", FileAccess.READ)
	if f == null:
		return
	var data = JSON.parse_string(f.get_as_text())
	if not data is Dictionary:
		return
	_ui = data.get("ui", {})
	_words = data.get("words", {})
	var log_fmts: Dictionary = data.get("log", {})
	var keys: Array = log_fmts.keys()
	# Most specific (most literal text) first, so "%s %s: %s" doesn't swallow everything.
	keys.sort_custom(func(a, b): return _literal_len(a) > _literal_len(b))
	for k in keys:
		var re := RegEx.new()
		if re.compile(_to_regex(k)) == OK:
			_patterns.append([re, log_fmts[k]])


func is_pt() -> bool:
	# Standardized single-locale English UI across the entire game.
	return false


## Translate an interface string.
func t(s: String) -> String:
	if not is_pt():
		return s
	return str(_ui.get(s, s))


## Translate a format string, then fill it.
func tf(s: String, args: Array) -> String:
	return t(s) % args


## Translate one short word or phrase (falls back to the original).
func w(s: String) -> String:
	if not is_pt():
		return s
	if _words.has(s):
		return _words[s]
	if _words.has(s.to_lower()):
		return _words[s.to_lower()]
	if _ui.has(s):
		return _ui[s]
	# "Red Army MG team 2": the side's name, then the unit's name and number.
	for side in ["Red Army ", "Wehrmacht "]:
		if s.begins_with(side) and s.length() > side.length():
			return w(side.strip_edges()) + " " + w(s.substr(side.length()))
	var sp := s.rfind(" ")
	if sp > 0 and s.substr(sp + 1).is_valid_int():
		return w(s.substr(0, sp)) + s.substr(sp)
	# A generated sentence inside another one ("X is down! - SPACE to continue").
	if s.contains(" "):
		return sentence(s)
	return s


## Translate an event-log line ("[mm:ss] text").
func log_line(line: String) -> String:
	if not is_pt():
		return line
	if _cache.has(line):
		return _cache[line]
	var prefix := ""
	var body := line
	if line.begins_with("[") and line.find("] ") > 0:
		var i := line.find("] ")
		prefix = line.substr(0, i + 2)
		body = line.substr(i + 2)
	var out := prefix + sentence(body)
	if _cache.size() > 4000:
		_cache.clear()
	_cache[line] = out
	return out


## Translate text made of several parts joined by sep (overhead labels, tank status).
func parts(text: String, sep: String) -> String:
	if not is_pt() or text == "":
		return text
	var out: PackedStringArray = []
	for p in text.split(sep, false):
		out.append(sentence(p))
	return sep.join(out)


## Translate a whole generated sentence by matching it against the known formats.
func sentence(body: String) -> String:
	if not is_pt():
		return body
	if _ui.has(body):
		return _ui[body]
	if _words.has(body):
		return _words[body]
	if _scache.has(body):
		return _scache[body]
	var res := _match(body)
	if _scache.size() > 4000:
		_scache.clear()
	_scache[body] = res
	return res


func _match(body: String) -> String:
	for p in _patterns:
		var m: RegExMatch = p[0].search(body)
		if m == null:
			continue
		var out: String = p[1]
		for gi in range(1, m.get_group_count() + 1):
			out = out.replace("{%d}" % (gi - 1), w(m.get_string(gi)))
		return out
	return body


func _literal_len(fmt: String) -> int:
	var r := RegEx.new()
	r.compile("%[-+ 0#]*[0-9]*(\\.[0-9]+)?[sdf]")
	return r.sub(fmt, "", true).length()


func _to_regex(fmt: String) -> String:
	var out := "^"
	var i := 0
	while i < fmt.length():
		var ch := fmt[i]
		if ch == "%" and i + 1 < fmt.length() and fmt[i + 1] == "%":
			out += "%"
			i += 2
			continue
		if ch == "%":
			var j := i + 1
			while j < fmt.length() and "-+ 0#.0123456789".contains(fmt[j]):
				j += 1
			if j < fmt.length() and "sdf".contains(fmt[j]):
				out += "(.*?)"
				i = j + 1
				continue
		if "\\.^$|?*+()[]{}".contains(ch):
			out += "\\" + ch
		else:
			out += ch
		i += 1
	return out + "$"
