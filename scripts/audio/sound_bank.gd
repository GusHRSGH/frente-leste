class_name SoundBank
extends RefCounted
## Discovers, caches and serves external audio files (.ogg / .wav / .mp3) from res://assets/audio/.
## Supports multi-variation prefixes (e.g. rifle_01.ogg, rifle_02.ogg) and returns null cleanly
## when no external file exists so callers fall back seamlessly to procedural audio.

const AUDIO_ROOT := "res://assets/audio/"
const VALID_EXTS := ["ogg", "wav", "mp3"]

var _local := {}  # keys whose takes come from the player's own folder
var _index: Dictionary = {}   # key ("sfx/rifle", "voices/de/move", "ambience/wind") -> Array[String] paths
var _cache: Dictionary = {}   # path -> AudioStream
var _bags := {}
var _last: Dictionary = {}   # key -> index played last
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()
	scan_external_audio()


func scan_external_audio() -> void:
	_index.clear()
	_bags.clear()
	_last.clear()
	_scan_dir(AUDIO_ROOT, "")
	_scan_local()


## The player's own sounds: "sounds_local" beside the game, laid out like assets/audio. A key found there replaces ours.
## They are read from the disk as they are; nothing of them belongs to the project or goes into the build.
func _scan_local() -> void:
	_local.clear()
	var root := ProjectSettings.globalize_path("res://build/") if OS.has_feature("editor") else OS.get_executable_path().get_base_dir() + "/"
	root += "sounds_local/"
	if not DirAccess.dir_exists_absolute(root):
		return
	var ours := _index
	_index = {}
	_scan_dir(root, "")
	for k in _index:
		var good := []
		for path in _index[k]:
			if str(path).get_extension().to_lower() == "ogg":
				var st := AudioStreamOggVorbis.load_from_file(path)
				if st != null:
					_cache[path] = st
					good.append(path)
		if not good.is_empty():
			ours[k] = good
			_local[k] = true
	_index = ours


## Whole sounds of the player's own need no layers of ours on top.
func is_local(key: String) -> bool:
	return _local.has(key)


func _scan_dir(abs_dir: String, rel_prefix: String) -> void:
	var d := DirAccess.open(abs_dir)
	if d == null:
		return
	d.list_dir_begin()
	var fn := d.get_next()
	while fn != "":
		if not fn.begins_with("."):
			var full := abs_dir + fn
			if d.current_is_dir():
				_scan_dir(full + "/", rel_prefix + fn + "/")
			else:
				# In the exported game only "name.ogg.import" is listed; load() still takes the plain name.
				if fn.ends_with(".import"):
					fn = fn.trim_suffix(".import")
					full = abs_dir + fn
				var ext := fn.get_extension().to_lower()
				if ext in VALID_EXTS:
					var base := fn.get_basename().to_lower()
					# Strip trailing _01 / _02 variation index to group variants under one logical key
					var logical := _strip_variant_suffix(base)
					var key := (rel_prefix + logical).to_lower()
					if not _index.has(key):
						_index[key] = []
					if not full in _index[key]:
						(_index[key] as Array).append(full)
		fn = d.get_next()
	d.list_dir_end()


static func _strip_variant_suffix(name_str: String) -> String:
	var parts := name_str.split("_")
	if parts.size() >= 2 and parts[parts.size() - 1].is_valid_int():
		parts.remove_at(parts.size() - 1)
		return "_".join(parts)
	return name_str


func has_key(key: String) -> bool:
	return _index.has(key.to_lower()) and not (_index[key.to_lower()] as Array).is_empty()


func takes(key: String) -> int:
	return (_index.get(key.to_lower(), []) as Array).size()


## The folders right under this one that hold any sound: "voices/de/" -> ["a", "c"].
func folders(under: String) -> Array:
	var out := []
	for k in _index:
		var rest := str(k).trim_prefix(under)
		if str(k).begins_with(under) and "/" in rest and not rest.get_slice("/", 0) in out:
			out.append(rest.get_slice("/", 0))
	out.sort()
	return out


func pick_stream(key: String) -> AudioStream:
	var k := key.to_lower()
	if not _index.has(k):
		return null
	var arr: Array = _index[k]
	if arr.is_empty():
		return null
	# Exhaust a shuffled set of takes before reusing any one of them.
	# Keep audio randomisation isolated from the simulation RNG.
	var bag: Array = _bags.get(k, [])
	if bag.is_empty():
		bag = range(arr.size())
		for i in range(bag.size() - 1, 0, -1):
			var j := _rng.randi_range(0, i)
			var swap: int = bag[j]
			bag[j] = bag[i]
			bag[i] = swap
		if bag.size() > 1 and bag.back() == _last.get(k, -1):
			var other := _rng.randi_range(0, bag.size() - 2)
			var last: int = bag.back()
			bag[-1] = bag[other]
			bag[other] = last
		_bags[k] = bag
	var pick: int = bag.pop_back()
	_last[k] = pick
	var path: String = str(arr[pick])
	if _cache.has(path):
		return _cache[path]
	if ResourceLoader.exists(path):
		var st := load(path) as AudioStream
		if st != null:
			_cache[path] = st
			return st
	return null


## Bring everything under these folders into memory now.
func load_all(prefixes: Array) -> void:
	for k in _index:
		if prefixes.any(func(x): return str(k).begins_with(x)):
			for path in _index[k]:
				if not _cache.has(path) and ResourceLoader.exists(path):
					_cache[path] = load(path)


func stats() -> Dictionary:
	var total_files := 0
	for arr in _index.values():
		total_files += (arr as Array).size()
	return {"keys": _index.size(), "files": total_files}
