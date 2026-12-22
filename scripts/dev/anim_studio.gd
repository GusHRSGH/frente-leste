class_name AnimStudio
extends Node3D
## Dev Mode animation studio: plays every captured clip on a real game soldier, frame by frame,
## with the pose the battle uses today beside it, and lets each clip be rated.
## Checks: res://scenes/anim_studio.tscn -- --studio-clip=N --studio-time=T --studio-shot=FILE.png

const SoldierModel := preload("res://scripts/units/soldier_model.gd")
const RATINGS := "user://anim_ratings.json"
const FPS := 30.0
## Poses the battle calculates today: what a clip has to beat.
const POSES := [
	["Stand, carry", {"pose": "stand", "gun": "carry"}],
	["Stand, aim", {"pose": "stand", "gun": "aim"}],
	["Walk", {"pose": "stand", "gun": "carry", "moving": true, "speed": 1.6}],
	["Run", {"pose": "stand", "gun": "carry", "moving": true, "speed": 3.6}],
	["Crouch, aim", {"pose": "crouch", "gun": "aim"}],
	["Crouch walk", {"pose": "crouch", "gun": "carry", "moving": true, "speed": 1.05}],
	["Crouch, under fire", {"pose": "crouch", "gun": "carry", "suppression": 90.0, "suppressed": true}],
	["Prone, aim", {"pose": "prone", "gun": "aim"}],
	["Crawl", {"pose": "crawl", "gun": "carry", "moving": true, "speed": 0.55}],
	["Reload", {"pose": "crouch", "gun": "carry", "reload": true}],
	["Throw", {"pose": "throw", "gun": "slung", "throw": true}],
	["Wounded, down", {"pose": "down", "gun": "none"}],
]
## Which of those poses to show next to a clip, by words in its file name.
const MATCH := [["crouch-walk", 5], ["tactical_cr", 4], ["crou", 4], ["kneel", 4], ["crawl", 8], ["prone", 7], ["diving", 7], ["lying", 11], ["injured_person", 2],
	["run", 3], ["sprint", 3], ["jog", 3], ["march", 2], ["walk", 2], ["aim", 1], ["strafing", 1]]

var clips: Array = []
var clip_a := ""
var clip_b := ""  # when set, A fades into B at its end
var fade := 0.3
var pose_i := 0
var t := 0.0
var speed := 1.0
var playing := true
var loop := true
var _ratings := {}
var _left  # plays the clip
var _right  # the game's own pose
var _bones := ImmediateMesh.new()
var _show_bones := false
var _show_gun := true
var _compare := true
var _soviet := false
var _cam: Camera3D
var _yaw := 200.0
var _pitch := 12.0
var _dist := 5.0
var _focus := Vector3(0.0, 0.55, 0.0)
var _list: ItemList
var _b_pick: OptionButton
var _pose_pick: OptionButton
var _scrub: HSlider
var _time_lbl: Label
var _name_lbl: Label
var _play_btn: Button
var _game_t := 0.0
var _posed := -1  # the game pose already settled on the right soldier
var _shot := ""
var _shot_frames := 0


func _ready() -> void:
	clips = ClipLibrary.files()
	_load_ratings()
	_build_stage()
	_build_soldiers()
	_build_ui()
	_pick_clip(0)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--studio-clip="):
			_pick_clip(clampi(int(a.get_slice("=", 1)), 0, clips.size() - 1))
			_list.select(clips.find(clip_a))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--studio-time="):
			t = float(a.get_slice("=", 1))
			playing = false
		elif a.begins_with("--studio-shot="):
			_shot = a.get_slice("=", 1)


func _build_stage() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.30, 0.32, 0.34)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.77, 0.8)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, 150.0, 0.0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	add_child(sun)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(20, 20)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.24, 0.25, 0.24)
	fm.roughness = 1.0
	floor_mi.material_override = fm
	add_child(floor_mi)
	var grid := ImmediateMesh.new()
	grid.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in range(-10, 11):
		for v in [Vector3(i, 0.004, -10), Vector3(i, 0.004, 10), Vector3(-10, 0.004, i), Vector3(10, 0.004, i)]:
			grid.surface_add_vertex(v)
	grid.surface_end()
	_overlay(grid, Color(1, 1, 1, 0.14), false)
	_overlay(_bones, Color(1.0, 0.75, 0.2), true)
	_cam = Camera3D.new()
	_cam.fov = 30.0
	add_child(_cam)


func _overlay(mesh: Mesh, col: Color, on_top: bool) -> void:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = col
	m.no_depth_test = on_top
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _flat(_x: float, _z: float) -> float:
	return 0.0


func _build_soldiers() -> void:
	for m in [_left, _right]:
		if m != null:
			m.queue_free()
	_posed = -1
	var fac: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/factions.json"))["soviet" if _soviet else "germany"]
	var gun := "Mosin-Nagant 91/30" if _soviet else "Kar98k"
	for i in range(2):
		var m := SoldierModel.new()
		m.build(fac, "rifle", "rifleman", {"rank": "private", "seed": 77, "weapon_name": gun})
		m.height_fn = _flat
		add_child(m)
		var tag := Label3D.new()
		tag.text = "CAPTURED CLIP" if i == 0 else "IN GAME TODAY"
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.font_size = 40
		tag.pixel_size = 0.0018
		tag.position.y = 2.05
		m.add_child(tag)
		if i == 0:
			_left = m
		else:
			_right = m


# ---------------------------------------------------------------- playing

func _length() -> float:
	var la := float(ClipLibrary.clip(clip_a).get("length", 0.0))
	if clip_b == "":
		return la
	return la - fade + float(ClipLibrary.clip(clip_b).get("length", 0.0))


func _pose_at(time: float) -> Dictionary:
	if clip_b == "":
		return ClipLibrary.sample(clip_a, time)
	var start_b := float(ClipLibrary.clip(clip_a).get("length", 0.0)) - fade
	if time <= start_b:
		return ClipLibrary.sample(clip_a, time)
	var w := clampf((time - start_b) / fade, 0.0, 1.0)
	w = w * w * (3.0 - 2.0 * w)
	return ClipLibrary.blend(ClipLibrary.sample(clip_a, time), ClipLibrary.sample(clip_b, time - start_b), w)


func _process(delta: float) -> void:
	if playing:
		t += delta * speed
		if t > _length():
			t = 0.0 if loop else _length()
	_apply_clip(_pose_at(t))
	_right.visible = _compare
	_left.position.x = -0.6 if _compare else 0.0
	_right.position.x = 0.6
	if _compare:
		_animate_game(delta * speed if playing else 0.0)
	_draw_bones()
	_scrub.max_value = _length()
	_scrub.set_value_no_signal(t)
	_time_lbl.text = "%.2f / %.2f s   frame %d" % [t, _length(), int(t * FPS)]
	_play_btn.text = "PAUSE" if playing else "PLAY"
	_place_camera()
	if _shot != "":
		_shot_frames += 1
		if _shot_frames == 20:
			get_viewport().get_texture().get_image().save_png(_shot)
			get_tree().quit()


func _apply_clip(p: Dictionary) -> void:
	var sk: Skeleton3D = _left.skel
	for i in range(sk.get_bone_count()):
		sk.set_bone_pose_rotation(i, p["rot"].get(i, Quaternion()))
	if p["pelvis"] != null:
		sk.set_bone_pose_position(sk.find_bone("pelvis"), p["pelvis"])
	# The clips were filmed with a stick: lay the rifle along the line between the hands.
	var r := sk.get_bone_global_pose(sk.find_bone("hand_r")).origin
	var l := sk.get_bone_global_pose(sk.find_bone("hand_l")).origin
	var dir := l - r
	var gun: Node3D = _left.gun_mi
	gun.visible = _show_gun
	if dir.length() > 0.08:
		dir = dir.normalized()
		var up := Vector3.UP if absf(dir.y) < 0.9 else Vector3.BACK
		var b := Basis.looking_at(dir, up)
		gun.transform = Transform3D(b, r - b * Vector3(0.0, -0.035, 0.03))


func _animate_game(dt: float) -> void:
	_game_t += dt
	var p: Dictionary = (POSES[pose_i][1] as Dictionary).duplicate()
	if p.has("reload"):
		p["reload_t"] = fmod(_game_t / 3.0, 1.0)
	if p.has("throw"):
		p["throw_t"] = fmod(_game_t / 1.6, 1.0)
	if _posed != pose_i:  # settle into a newly picked pose even while paused
		_posed = pose_i
		for i in range(40):
			_right.animate(1.0 / FPS, p)
	if dt > 0.0:
		_right.animate(dt, p)


func _draw_bones() -> void:
	_bones.clear_surfaces()
	if not _show_bones:
		return
	_bones.surface_begin(Mesh.PRIMITIVE_LINES)
	for m in ([_left, _right] if _compare else [_left]):
		var sk: Skeleton3D = m.skel
		for i in range(2, 19):
			_bones.surface_add_vertex(sk.global_transform * sk.get_bone_global_pose(sk.get_bone_parent(i)).origin)
			_bones.surface_add_vertex(sk.global_transform * sk.get_bone_global_pose(i).origin)
	_bones.surface_end()


func _place_camera() -> void:
	var y := deg_to_rad(_yaw)
	var p := deg_to_rad(_pitch)
	_cam.position = _focus + Vector3(sin(y) * cos(p), sin(p), cos(y) * cos(p)) * _dist
	_cam.look_at(_focus, Vector3.UP)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			_yaw -= event.relative.x * 0.35
			_pitch = clampf(_pitch + event.relative.y * 0.25, -5.0, 88.0)
		elif event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			var b := _cam.global_transform.basis
			_focus += (-b.x * event.relative.x + b.y * event.relative.y) * _dist * 0.0009
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_dist = maxf(0.8, _dist * 0.9)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_dist = minf(16.0, _dist * 1.1)
	elif event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_SPACE:
				playing = not playing
			KEY_LEFT, KEY_COMMA:
				_step(-1)
			KEY_RIGHT, KEY_PERIOD:
				_step(1)
			KEY_ESCAPE:
				_leave()


func _step(frames: int) -> void:
	playing = false
	t = clampf((roundf(t * FPS) + frames) / FPS, 0.0, _length())


func _leave() -> void:
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


# ---------------------------------------------------------------- choosing and rating

static func nice_name(file: String) -> String:
	var n := file.trim_suffix(".glb").replace("_1080p", "")
	var cut := n.rfind("_")
	if cut > 0:
		n = n.substr(0, cut)
	return n.replace("_", " ").replace("…", "").replace("Person ", "").replace("wooden dowel", "rifle").replace("wooden stick", "rifle").replace("dowel", "rifle").strip_edges().capitalize()


func _pick_clip(i: int) -> void:
	clip_a = clips[i]
	t = 0.0
	_name_lbl.text = nice_name(clip_a)
	var low := clip_a.to_lower()
	var best := 0
	for m in MATCH:
		if low.contains(m[0]):
			best = m[1]
			break
	pose_i = best
	_pose_pick.select(best)


func _load_ratings() -> void:
	if FileAccess.file_exists(RATINGS):
		var d = JSON.parse_string(FileAccess.get_file_as_string(RATINGS))
		if d is Dictionary:
			_ratings = d


func _rate(r: String) -> void:
	_ratings[clip_a] = r
	var f := FileAccess.open(RATINGS, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_ratings, "\t"))
	_paint_item(clips.find(clip_a))


func _paint_item(i: int) -> void:
	var c: Color = {"good": UiKit.C_GOOD, "fix": UiKit.C_ACCENT, "bad": UiKit.C_BAD}.get(_ratings.get(clips[i], ""), UiKit.C_TEXT)
	_list.set_item_custom_fg_color(i, c)


# ---------------------------------------------------------------- interface

func _btn(text: String, cb: Callable, w := 60.0) -> Button:
	var b := UiKit.button(text, 12, w)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = Vector2(w, 30)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b


func _tick(text: String, on: bool, cb: Callable) -> CheckBox:
	var c := UiKit.check(text, on, cb)
	c.focus_mode = Control.FOCUS_NONE
	return c


func _build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	var left := UiKit.panel(0.86)
	left.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	left.offset_left = 12
	left.offset_top = 12
	left.offset_right = 330
	left.offset_bottom = -12
	ui.add_child(left)
	var lv := UiKit.vbox(8)
	left.add_child(lv)
	lv.add_child(UiKit.label("ANIMATION STUDIO", 16, UiKit.C_ACCENT, true))
	lv.add_child(UiKit.label("%d captured clips" % clips.size(), 11, UiKit.C_DIM, true))
	_list = ItemList.new()
	_list.focus_mode = Control.FOCUS_NONE
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.add_theme_font_size_override("font_size", 12)
	for i in range(clips.size()):
		_list.add_item(nice_name(clips[i]))
		_paint_item(i)
	_list.item_selected.connect(_pick_clip)
	_list.select(0)
	lv.add_child(_list)
	lv.add_child(_btn("BACK TO MENU", _leave, 120.0))

	var dock := UiKit.panel(0.86)
	dock.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	dock.offset_left = 342
	dock.offset_right = -12
	dock.offset_top = -196
	dock.offset_bottom = -12
	ui.add_child(dock)
	var v := UiKit.vbox(6)
	dock.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	_name_lbl = UiKit.label("", 15, UiKit.C_TEXT)
	_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_name_lbl)
	_time_lbl = UiKit.label("", 12, UiKit.C_DIM, true)
	top.add_child(_time_lbl)
	_scrub = UiKit.slider(0.0, 0.0, 4.0, 0.001, func(x): t = x; playing = false)
	_scrub.focus_mode = Control.FOCUS_NONE
	v.add_child(_scrub)
	var r1 := HBoxContainer.new()
	r1.add_theme_constant_override("separation", 8)
	v.add_child(r1)
	r1.add_child(_btn("< FRAME", func(): _step(-1), 76))
	_play_btn = _btn("PAUSE", func(): playing = not playing, 76)
	r1.add_child(_play_btn)
	r1.add_child(_btn("FRAME >", func(): _step(1), 76))
	for s in [0.1, 0.25, 0.5, 1.0]:
		r1.add_child(_btn("x%s" % str(s), func(): speed = s, 48))
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r1.add_child(gap)
	r1.add_child(UiKit.label("RATE", 11, UiKit.C_DIM, true))
	r1.add_child(_btn("GOOD", func(): _rate("good"), 60))
	r1.add_child(_btn("FIX", func(): _rate("fix"), 60))
	r1.add_child(_btn("BAD", func(): _rate("bad"), 60))
	var r2 := HBoxContainer.new()
	r2.add_theme_constant_override("separation", 10)
	v.add_child(r2)
	r2.add_child(UiKit.label("THEN", 11, UiKit.C_DIM, true))
	_b_pick = OptionButton.new()
	_b_pick.focus_mode = Control.FOCUS_NONE
	_b_pick.add_item("(nothing)")
	for c in clips:
		_b_pick.add_item(nice_name(c))
	_b_pick.item_selected.connect(func(i):
		clip_b = clips[i - 1] if i > 0 else ""
		t = maxf(0.0, float(ClipLibrary.clip(clip_a).get("length", 0.0)) - 1.0) if i > 0 else 0.0)
	r2.add_child(_b_pick)
	r2.add_child(UiKit.label("IN GAME TODAY", 11, UiKit.C_DIM, true))
	_pose_pick = OptionButton.new()
	_pose_pick.focus_mode = Control.FOCUS_NONE
	for p in POSES:
		_pose_pick.add_item(p[0])
	_pose_pick.item_selected.connect(func(i): pose_i = i)
	r2.add_child(_pose_pick)
	var r3 := HBoxContainer.new()
	r3.add_theme_constant_override("separation", 12)
	v.add_child(r3)
	r3.add_child(_tick("Compare", true, func(on): _compare = on))
	r3.add_child(_tick("Rifle", true, func(on): _show_gun = on))
	r3.add_child(_tick("Bones", false, func(on): _show_bones = on))
	r3.add_child(_tick("Loop", true, func(on): loop = on))
	r3.add_child(_tick("Soviet", false, func(on): _soviet = on; _build_soldiers()))
	r3.add_child(UiKit.label("Right mouse: turn   Wheel: zoom   Middle: move", 11, UiKit.C_DIM, true))
