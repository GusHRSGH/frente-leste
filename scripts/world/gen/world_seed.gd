class_name WorldSeed
extends RefCounted
## Deterministic hierarchical seed manager.
## Derives independent RandomNumberGenerators per subsystem from a single master seed
## so tweaking decoration/vegetation never shifts roads, buildings, objectives or spawns.

var master: int = 1941
var _cache: Dictionary = {}


func _init(seed_value: int) -> void:
	master = absi(seed_value)


func sub_seed(subsystem: String, salt: int = 0) -> int:
	# Deterministic FNV-1a 32-bit mix of master seed + subsystem name + optional salt.
	var h: int = 2166136261 ^ (master & 0x7fffffff)
	h = ((h * 16777619) ^ (salt & 0x7fffffff)) & 0x7fffffff
	for i in range(subsystem.length()):
		h = ((h ^ subsystem.unicode_at(i)) * 16777619) & 0x7fffffff
	# Final avalanche mix
	h = ((h ^ (h >> 16)) * 0x45d9f3b) & 0x7fffffff
	h = (h ^ (h >> 16)) & 0x7fffffff
	return h if h != 0 else 1


func sub(subsystem: String, salt: int = 0) -> RandomNumberGenerator:
	var key := "%s:%d" % [subsystem, salt]
	if _cache.has(key):
		return _cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = sub_seed(subsystem, salt)
	_cache[key] = rng
	return rng


func fresh(subsystem: String, salt: int = 0) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = sub_seed(subsystem, salt)
	return rng
