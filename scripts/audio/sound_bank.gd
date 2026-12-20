class_name SoundBank
extends RefCounted
## Discovers, caches and serves external audio files (.ogg / .wav / .mp3) from res://assets/audio/.
## Supports multi-variation prefixes (e.g. rifle_01.ogg, rifle_02.ogg) and returns null cleanly
## when no external file exists so callers fall back seamlessly to procedural audio.

const AUDIO_ROOT := "res://assets/audio/"
const VALID_EXTS := ["ogg", "wav", "mp3"]

var _index: Dictionary = {}   # key ("sfx/rifle", "voices/de/move", "ambience/wind") -> Array[String] paths
var _cache: Dictionary = {}   # path -> AudioStream
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()
	scan_external_audio()


func scan_external_audio() -> void:
	_index.clear()
	_scan_dir(AUDIO_ROOT, "")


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
				var ext := fn.get_extension().to_lower()
				if ext in VALID_EXTS:
					var base := fn.get_basename().to_lower()
					# Strip trailing _01 / _02 variation index to group variants under one logical key
					var logical := _strip_variant_suffix(base)
					var key := (rel_prefix + logical).to_lower()
					if not _index.has(key):
						_index[key] = []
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


func pick_stream(key: String) -> AudioStream:
	var k := key.to_lower()
	if not _index.has(k):
		return null
	var arr: Array = _index[k]
	if arr.is_empty():
		return null
	var path: String = str(arr[_rng.randi() % arr.size()])
	if _cache.has(path):
		return _cache[path]
	if ResourceLoader.exists(path):
		var st := load(path) as AudioStream
		if st != null:
			_cache[path] = st
			return st
	return null


func stats() -> Dictionary:
	var total_files := 0
	for arr in _index.values():
		total_files += (arr as Array).size()
	return {"keys": _index.size(), "files": total_files}
