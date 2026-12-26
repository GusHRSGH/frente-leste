extends Node
## Player settings (video, audio, game, keys) and the setup of the next battle.
## Saved to user://settings.cfg; applied at start and whenever something changes.

signal changed

const PATH := "user://settings.cfg"

const RESOLUTIONS := ["1280x720", "1366x768", "1600x900", "1920x1080", "2560x1440"]

## Rebindable actions: id -> [default keycode, English label].
const ACTIONS := {
	"cam_forward": [KEY_W, "Camera forward"],
	"cam_back": [KEY_S, "Camera back"],
	"cam_left": [KEY_A, "Camera left"],
	"cam_right": [KEY_D, "Camera right"],
	"cam_rot_left": [KEY_Q, "Rotate camera left"],
	"cam_rot_right": [KEY_E, "Rotate camera right"],
	"follow": [KEY_F, "Follow soldier, squad or tank"],
	"follow_next": [KEY_TAB, "Follow the next one"],
	"pause": [KEY_SPACE, "Pause"],
	"stand": [KEY_Z, "Stand"],
	"crouch": [KEY_X, "Crouch"],
	"prone": [KEY_C, "Prone"],
	"auto_posture": [KEY_V, "Auto posture"],
	"order_assault": [KEY_U, "Order: assault"],
	"order_run": [KEY_R, "Order: run"],
	"order_sneak": [KEY_Y, "Order: sneak"],
	"order_defend": [KEY_I, "Order: defend"],
	"order_fall_back": [KEY_O, "Order: fall back"],
	"hold": [KEY_H, "Hold position"],
	"dig": [KEY_J, "Dig in"],
	"raise_flag": [KEY_K, "Raise the flag"],
	"inventory": [KEY_L, "Inventory"],
	"grenade": [KEY_G, "Throw grenade"],
	"select_all": [KEY_QUOTELEFT, "Select all"],
	"reinforce": [KEY_B, "Reinforcements"],
	"drive_tank": [KEY_T, "Drive the selected tank"],
	"support": [KEY_N, "Artillery and smoke"],
	"toggle_minimap": [KEY_M, "Show / hide minimap"],
	"toggle_help": [KEY_F1, "Show / hide help"],
	"restart": [KEY_F9, "Restart"],
	"speed_up": [KEY_EQUAL, "Faster battle"],
	"speed_down": [KEY_MINUS, "Slower battle"],
}

var video := {"fullscreen": false, "resolution": "1600x900", "quality": 1, "shadows": 2, "ui_scale": 1.0, "max_fps": 0, "menu_background": false, "soldier_detail": 2}
var audio := {"master": 0.8, "sfx": 1.0, "voices": 1.0, "ambient": 0.8, "music": 0.7, "menu_tune": 4}
var game := {"german_flag": 0, "move_ghosts": true, "camera_speed": 1.0, "show_help": true, "show_log": true, "soldier_chats": true, "language": "en", "autopause_down": false, "autopause_tank": true, "edge_pan": true, "slow_on_contact": true}
var keys := {}
## Best results: {mode: number}.
var records := {"last_stand": 0}
## The battle the menu sets up: read by main.gd when it starts.
var battle := {"mode": "platoon", "map": "eastern_sector_1941", "side": 0, "difficulty": 1, "tanks": true, "squads": 3, "weather": 0, "spectator": false,
	"blueprint_code": "", "seed": -1, "tank_roster": {}, "roster": {}}  # {side: {unit id: how many}}, the army picked for a platoon battle
## True while the main menu runs a battle in the background.
var background := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in ACTIONS.keys():
		keys[a] = ACTIONS[a][0]
	load_settings()
	_ensure_buses()
	apply()


func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	for k in video.keys():
		video[k] = cf.get_value("video", k, video[k])
	for k in audio.keys():
		audio[k] = cf.get_value("audio", k, audio[k])
	for k in game.keys():
		game[k] = cf.get_value("game", k, game[k])
	for k in keys.keys():
		keys[k] = int(cf.get_value("keys", k, keys[k]))
	if not cf.has_section_key("keys", "order_run") and keys["restart"] == KEY_R:
		keys["restart"] = KEY_F9  # R used to restart the battle; now the men run
	for k in records.keys():
		records[k] = cf.get_value("records", k, records[k])
	for k in battle.keys():
		battle[k] = cf.get_value("battle", k, battle[k])
	battle["spectator"] = false


func save() -> void:
	var cf := ConfigFile.new()
	for k in video.keys():
		cf.set_value("video", k, video[k])
	for k in audio.keys():
		cf.set_value("audio", k, audio[k])
	for k in game.keys():
		cf.set_value("game", k, game[k])
	for k in keys.keys():
		cf.set_value("keys", k, keys[k])
	for k in records.keys():
		cf.set_value("records", k, records[k])
	for k in battle.keys():
		cf.set_value("battle", k, battle[k])
	cf.save(PATH)


func set_value(section: String, key: String, value) -> void:
	var d: Dictionary = get(section)
	d[key] = value
	apply()
	save()
	changed.emit()


func apply() -> void:
	_apply_keys()
	_apply_audio()
	if DisplayServer.get_name() == "headless":
		return
	var win := get_window()
	if video["fullscreen"]:
		win.mode = Window.MODE_FULLSCREEN
	else:
		if win.mode == Window.MODE_FULLSCREEN:
			win.mode = Window.MODE_WINDOWED
		var r: PackedStringArray = str(video["resolution"]).split("x")
		if r.size() == 2:
			var sz := Vector2i(int(r[0]), int(r[1]))
			var screen := DisplayServer.screen_get_size()
			if screen.x > 0:
				sz = Vector2i(mini(sz.x, screen.x), mini(sz.y, screen.y))
			if win.size != sz:
				win.size = sz
				win.move_to_center()
	win.content_scale_factor = float(video["ui_scale"])
	Engine.max_fps = int(video["max_fps"])


func _ensure_buses() -> void:
	for b in ["SFX", "Ambient", "Music", "UI", "Voices"]:
		if AudioServer.get_bus_index(b) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, "Master")
			if b == "SFX":
				# A touch of open-air reverb: shots roll off the houses and the treeline.
				var rv := AudioEffectReverb.new()
				rv.room_size = 0.75
				rv.damping = 0.6
				rv.spread = 1.0
				rv.predelay_msec = 70.0
				rv.hipass = 0.15
				rv.dry = 1.0
				rv.wet = 0.055
				AudioServer.add_bus_effect(i, rv)


func _apply_audio() -> void:
	_set_bus("Master", float(audio["master"]))
	_set_bus("SFX", float(audio["sfx"]))
	_set_bus("Voices", float(audio["voices"]))
	_set_bus("Ambient", float(audio["ambient"]))
	_set_bus("Music", float(audio["music"]))
	_set_bus("UI", float(audio["sfx"]))


func _set_bus(bus: String, v: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i == -1:
		return
	AudioServer.set_bus_mute(i, v <= 0.001)
	# Apply the ambience trim after the player slider, including existing saves.
	var trim_db := -10.0 if bus == "Ambient" else 0.0
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.001)) + trim_db)


func _apply_keys() -> void:
	for a in ACTIONS.keys():
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		InputMap.action_erase_events(a)
		var ev := InputEventKey.new()
		ev.physical_keycode = keys[a]
		InputMap.action_add_event(a, ev)
	# Arrow keys always pan the camera as well.
	for pair in [["cam_forward", KEY_UP], ["cam_back", KEY_DOWN], ["cam_left", KEY_LEFT], ["cam_right", KEY_RIGHT]]:
		var e2 := InputEventKey.new()
		e2.physical_keycode = pair[1]
		InputMap.action_add_event(pair[0], e2)


func key_name(action: String) -> String:
	var code: int = keys.get(action, 0)
	match code:
		KEY_QUOTELEFT:
			return "`"
		KEY_EQUAL:
			return "="
		KEY_MINUS:
			return "-"
		KEY_SPACE:
			return "Espaço" if str(game["language"]) == "pt" else "Space"
	return OS.get_keycode_string(code)


## Which action already uses this key (to warn about conflicts), or "".
func action_for_key(code: int) -> String:
	for a in keys.keys():
		if keys[a] == code:
			return a
	return ""


func shadow_size() -> int:
	return [0, 2048, 4096][clampi(int(video["shadows"]), 0, 2)]
