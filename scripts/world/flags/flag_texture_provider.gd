class_name FlagTextureProvider
extends RefCounted
## The flags drawn by tools/flags.py: the German national flag of 1935-45 (or the Balkenkreuz, by
## the player's choice in Options / Game), the Soviet one of 1936 and a plain canvas for nobody.

const DIR := "res://assets/flags/"

static var _cache: Dictionary = {}


static func get_texture(faction: String, back := false) -> Texture2D:
	var id := "neutral"
	match faction.to_upper():
		"GERMAN": id = "german" if historical() else "german_cross"
		"SOVIET": id = "soviet"
	if back:
		id += "_back"
	if not _cache.has(id):
		_cache[id] = load(DIR + id + ".png")
	return _cache[id]


## Width over height: the Soviet flag is longer than the German one.
static func ratio(faction: String) -> float:
	return 2.0 if faction.to_upper() == "SOVIET" else 5.0 / 3.0


static func historical() -> bool:
	var s := settings()
	return s == null or int(s.game.get("german_flag", 0)) == 0


## Null in the tools that run without the game's autoloads.
static func settings() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("Settings") if tree != null else null
