class_name UiKit
extends RefCounted
## Shared visual language: realistic military diorama aesthetic.
## Dark frosted glass panels (#111316 @ ~75%), thin 1px borders rgba(255,255,255,0.18),
## straight corners (0-2px), condensed technical uppercase sans-serif typography.

# Two palettes: the dark glass of the battle, and the ink on paper of the main menu (set_paper).
static var C_BG := Color(0.067, 0.075, 0.086, 0.78)        # #111316 frosted charcoal
static var C_BORDER := Color(1.0, 1.0, 1.0, 0.18)          # 1px crisp hairline
static var C_BORDER_HI := Color(1.0, 1.0, 1.0, 0.42)
static var C_TEXT := Color(0.918, 0.910, 0.886)            # #EAE8E2 bone-white
static var C_DIM := Color(0.557, 0.573, 0.600)             # #8E9299 technical mid-grey
static var C_DISABLED := Color(0.38, 0.40, 0.43)
static var C_ACCENT := Color(0.878, 0.569, 0.220)          # #E09138 tactical amber
static var C_GOOD := Color(0.345, 0.757, 0.443)            # #58C171 subtle green
static var C_BAD := Color(0.788, 0.353, 0.294)             # #C95A4B soft crimson
static var C_STRONG := Color(1.0, 0.99, 0.96)              # text under the mouse
static var C_CARD := Color(0.08, 0.09, 0.11, 0.88)         # small cards on a panel
static var C_CARD_HI := Color(0.14, 0.15, 0.18, 0.94)
static var C_BLUE := Color(0.32, 0.64, 0.98)
static var C_RED := Color(0.92, 0.34, 0.26)

static var paper := false
static var _dark := {}


## The main menu writes with ink on paper; the battle keeps its dark glass.
static func set_paper(on: bool) -> void:
	if on == paper:
		return
	paper = on
	if on:
		_dark = {"bg": C_BG, "border": C_BORDER, "border_hi": C_BORDER_HI, "text": C_TEXT, "dim": C_DIM, "disabled": C_DISABLED, "accent": C_ACCENT,
			"good": C_GOOD, "bad": C_BAD, "strong": C_STRONG, "card": C_CARD, "card_hi": C_CARD_HI, "blue": C_BLUE, "red": C_RED}
		_palette({"bg": Color(0.87, 0.81, 0.67, 1.0), "border": Color(0.20, 0.15, 0.10, 0.45), "border_hi": Color(0.20, 0.15, 0.10, 0.85), "text": Color(0.13, 0.10, 0.08),
			"dim": Color(0.36, 0.30, 0.23), "disabled": Color(0.50, 0.44, 0.35), "accent": Color(0.62, 0.13, 0.10), "good": Color(0.16, 0.38, 0.17), "bad": Color(0.62, 0.13, 0.10),
			"strong": Color(0.50, 0.08, 0.06), "card": Color(0.98, 0.94, 0.82, 0.40), "card_hi": Color(1.0, 0.97, 0.88, 0.85), "blue": Color(0.13, 0.24, 0.48), "red": Color(0.62, 0.13, 0.10)})
	else:
		_palette(_dark)


static func _palette(p: Dictionary) -> void:
	C_BG = p["bg"]
	C_BORDER = p["border"]
	C_BORDER_HI = p["border_hi"]
	C_TEXT = p["text"]
	C_DIM = p["dim"]
	C_DISABLED = p["disabled"]
	C_ACCENT = p["accent"]
	C_GOOD = p["good"]
	C_BAD = p["bad"]
	C_STRONG = p["strong"]
	C_CARD = p["card"]
	C_CARD_HI = p["card_hi"]
	C_BLUE = p["blue"]
	C_RED = p["red"]


static var _sans: SystemFont
static var _mono: SystemFont
static var _stencil: SystemFont
static var _type: SystemFont


## The staff's typewriter.
## The game's own mouse pointer, the needle of the emblem.
static func arrow() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tex: Texture2D = load("res://assets/branding/pointer.png")  # not preload: the first import has not made it yet
	for shape in [Input.CURSOR_ARROW, Input.CURSOR_POINTING_HAND]:
		Input.set_custom_mouse_cursor(tex, shape, Vector2(1, 1))


static func typed() -> SystemFont:
	if _type == null:
		_type = SystemFont.new()
		_type.font_names = PackedStringArray(["Courier New", "Consolas", "DejaVu Sans Mono", "monospace"])
		_type.font_weight = 700
	return _type


static func sans() -> SystemFont:
	if paper:
		return typed()
	if _sans == null:
		_sans = SystemFont.new()
		_sans.font_names = PackedStringArray(["Bahnschrift", "DIN Alternate", "Segoe UI Semibold", "DejaVu Sans", "Arial", "sans-serif"])
	return _sans


static func mono() -> SystemFont:
	if paper:
		return typed()
	if _mono == null:
		_mono = SystemFont.new()
		_mono.font_names = PackedStringArray(["Consolas", "Bahnschrift", "DejaVu Sans Mono", "monospace"])
	return _mono


static func stencil() -> SystemFont:
	if _stencil == null:
		_stencil = SystemFont.new()
		_stencil.font_names = PackedStringArray(["Stencil", "Bahnschrift", "Impact", "Arial Black", "sans-serif"])
	return _stencil


static func glass_style(alpha := 0.78, pad := 16, radius := 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.96, 0.84, (alpha - 0.55) * 1.6) if paper else Color(C_BG.r, C_BG.g, C_BG.b, alpha)
	sb.border_color = C_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	return sb


## A sheet of paper, stretched over the panel (paper look only).
static func sheet_style(kind := "sheet", pad := 26) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = load("res://assets/ui/menu/%s.jpg" % kind)
	sb.set_texture_margin_all(40)
	sb.set_content_margin_all(pad)
	return sb


static func panel_style(alpha := 0.80) -> StyleBox:
	return sheet_style() if paper else glass_style(alpha, 20, 1)


static func panel(alpha := 0.80) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", panel_style(alpha))
	return p


static func label(text: String, size := 15, color := C_TEXT, use_mono := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", mono() if use_mono else sans())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func title(text: String, size := 38) -> Label:
	var l := Label.new()
	l.text = text.to_upper()
	l.add_theme_font_override("font", stencil())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", C_TEXT)
	return l


## Purely typographic menu item (ZERO background, ZERO borders, subtle hover highlight).
static func ghost_button(text: String, size := 19, enabled := true) -> Button:
	var b := Button.new()
	b.text = text.to_upper()
	b.disabled = not enabled
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_ARROW
	b.add_theme_font_override("font", sans())
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", C_TEXT if enabled else C_DISABLED)
	b.add_theme_color_override("font_hover_color", C_STRONG)
	b.add_theme_color_override("font_pressed_color", C_ACCENT)
	b.add_theme_color_override("font_focus_color", C_STRONG)
	b.add_theme_color_override("font_disabled_color", C_DISABLED)
	var empty := StyleBoxEmpty.new()
	empty.content_margin_top = 4
	empty.content_margin_bottom = 4
	empty.content_margin_left = 0
	empty.content_margin_right = 8
	var hov := StyleBoxFlat.new()
	hov.bg_color = Color(1, 1, 1, 0.0)
	hov.border_color = C_ACCENT
	hov.border_width_left = 2
	hov.content_margin_top = 4
	hov.content_margin_bottom = 4
	hov.content_margin_left = 10
	hov.content_margin_right = 8
	b.add_theme_stylebox_override("normal", empty)
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", hov)
	b.add_theme_stylebox_override("focus", hov)
	b.add_theme_stylebox_override("disabled", empty)
	return b


## Small outline pill badge (e.g. "COMING SOON").
static func pill(text: String, color := C_DIM) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.0, 0.0, 0.0, 0.0) if paper else Color(0.067, 0.075, 0.086, 0.45)
	sb.border_color = Color(color.r, color.g, color.b, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 9
	sb.content_margin_right = 9
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	p.add_theme_stylebox_override("panel", sb)
	var l := label(text.to_upper(), 10, color, true)
	p.add_child(l)
	return p


static func button(text: String, size := 16, min_w := 220.0) -> Button:
	var b := Button.new()
	b.text = text.to_upper()
	b.custom_minimum_size = Vector2(min_w, 0)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_override("font", sans())
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", C_TEXT)
	b.add_theme_color_override("font_hover_color", C_STRONG)
	b.add_theme_color_override("font_pressed_color", C_ACCENT)
	b.add_theme_color_override("font_focus_color", C_ACCENT)
	b.add_theme_color_override("font_disabled_color", C_DISABLED)
	var normal := glass_style(0.72, 9, 1)
	normal.content_margin_left = 14
	var hover := glass_style(0.90, 9, 1)
	hover.border_color = C_BORDER_HI
	hover.border_width_left = 2
	hover.content_margin_left = 14
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("focus", hover)
	b.add_theme_stylebox_override("disabled", normal)
	return b


static func accent_button(text: String, size := 16, min_w := 200.0) -> Button:
	var b := button(text, size, min_w)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var normal := glass_style(0.90, 9, 1)
	normal.bg_color = C_ACCENT if paper else Color(0.24, 0.16, 0.08, 0.92)
	normal.border_color = C_ACCENT
	normal.set_border_width_all(1)
	var hover := glass_style(0.96, 9, 1)
	hover.bg_color = C_ACCENT.lightened(0.14) if paper else Color(0.36, 0.23, 0.10, 0.96)
	hover.border_color = Color(0.25, 0.04, 0.03) if paper else Color(0.98, 0.72, 0.36, 1.0)
	hover.set_border_width_all(1)
	b.add_theme_color_override("font_color", Color(1.0, 0.96, 0.88))
	b.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	b.add_theme_color_override("font_focus_color", Color(1.0, 0.96, 0.88))
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("focus", hover)
	return b


## A row of mutually exclusive choices; calls on_pick(index).
static func choice_row(options: Array, current: int, on_pick: Callable, uniform_min_w: float = 0.0) -> Control:
	var row: Container = HBoxContainer.new() if uniform_min_w > 0.0 else HFlowContainer.new()
	if row is HFlowContainer:
		(row as HFlowContainer).add_theme_constant_override("h_separation", 6)
		(row as HFlowContainer).add_theme_constant_override("v_separation", 6)
	else:
		(row as HBoxContainer).add_theme_constant_override("separation", 6)
	var group := ButtonGroup.new()
	for i in range(options.size()):
		var b := button(str(options[i]), 13, uniform_min_w)
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == current
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		if uniform_min_w > 0.0:
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.custom_minimum_size = Vector2(uniform_min_w, 34)
		var sel := glass_style(0.94, 8, 1)
		sel.bg_color = C_TEXT if paper else Color(0.18, 0.20, 0.22, 0.94)
		sel.border_color = C_ACCENT
		b.add_theme_stylebox_override("pressed", sel)
		b.add_theme_stylebox_override("hover_pressed", sel)
		if paper:  # the choice made is stamped in ink, with the paper showing through as letters
			b.add_theme_color_override("font_pressed_color", Color(0.93, 0.88, 0.75))
			b.add_theme_color_override("font_hover_pressed_color", Color(1.0, 0.96, 0.86))
		var idx := i
		b.pressed.connect(func(): on_pick.call(idx))
		row.add_child(b)
	return row


static func slider(value: float, min_v: float, max_v: float, step: float, on_change: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(240, 22)
	s.value_changed.connect(on_change)
	return s


static func field(name_text: String, control: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var l := label(name_text.to_upper(), 13, C_DIM, true)
	l.custom_minimum_size = Vector2(150, 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	return row


static func vbox(sep := 10) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static var _box_tex: ImageTexture


static func _empty_box() -> ImageTexture:
	if paper:
		return _paper_box(false)
	if _box_tex == null:
		var im := Image.create(16, 16, false, Image.FORMAT_RGBA8)
		im.fill_rect(Rect2i(1, 1, 14, 14), Color(0.62, 0.64, 0.66))
		im.fill_rect(Rect2i(2, 2, 12, 12), Color(0.10, 0.11, 0.12))
		_box_tex = ImageTexture.create_from_image(im)
	return _box_tex


static func _paper_box(ticked: bool) -> ImageTexture:
	var im := Image.create(18, 18, false, Image.FORMAT_RGBA8)
	im.fill_rect(Rect2i(1, 1, 16, 16), C_TEXT)
	im.fill_rect(Rect2i(3, 3, 12, 12), Color(0.95, 0.90, 0.78))
	if ticked:  # a cross in red pencil
		for i in range(12):
			for k in range(3):
				im.set_pixel(3 + i, clampi(2 + i + k, 3, 14), C_ACCENT)
				im.set_pixel(3 + i, clampi(13 - i + k, 3, 14), C_ACCENT)
	return ImageTexture.create_from_image(im)


static func check(text: String, on: bool, on_toggle: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = on
	c.add_theme_font_override("font", sans())
	c.add_theme_font_size_override("font_size", 14)
	c.add_theme_color_override("font_color", C_TEXT)
	c.add_theme_icon_override("unchecked", _empty_box())  # the default one is invisible on dark panels
	if paper:
		c.add_theme_icon_override("checked", _paper_box(true))
	c.toggled.connect(on_toggle)
	return c


## What the engine's own widgets (text fields, lists, sliders, scroll bars) look like on paper.
static func paper_theme() -> Theme:
	var t := Theme.new()
	t.default_font = typed()
	var box := glass_style(0.80, 7, 1)
	var hi := glass_style(1.0, 7, 1)
	hi.border_color = C_BORDER_HI
	for w in ["LineEdit", "OptionButton", "Button"]:
		t.set_stylebox("normal", w, box)
		t.set_stylebox("focus", w, hi)
		t.set_stylebox("read_only", w, box)
		t.set_stylebox("hover", w, hi)
		t.set_stylebox("pressed", w, hi)
		for c in ["font_color", "font_uneditable_color", "caret_color"]:
			t.set_color(c, w, C_TEXT)
		for c in ["font_hover_color", "font_pressed_color", "font_focus_color"]:
			t.set_color(c, w, C_STRONG)
		t.set_color("font_placeholder_color", w, C_DIM)
	for c in ["font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, "CheckBox", C_STRONG)
	var none := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		t.set_stylebox(st, "CheckBox", none)
	var pop := glass_style(1.0, 8, 1)
	pop.bg_color = C_BG
	t.set_stylebox("panel", "PopupMenu", pop)
	t.set_color("font_color", "PopupMenu", C_TEXT)
	t.set_color("font_hover_color", "PopupMenu", C_STRONG)
	var wash := StyleBoxFlat.new()
	wash.bg_color = Color(0.2, 0.15, 0.1, 0.16)
	t.set_stylebox("hover", "PopupMenu", wash)
	var groove := StyleBoxFlat.new()
	groove.bg_color = Color(0.2, 0.15, 0.1, 0.30)
	groove.content_margin_top = 2
	groove.content_margin_bottom = 2
	t.set_stylebox("slider", "HSlider", groove)
	var done := groove.duplicate()
	done.bg_color = C_ACCENT
	t.set_stylebox("grabber_area", "HSlider", done)
	t.set_stylebox("grabber_area_highlight", "HSlider", done)
	var knob := Image.create(12, 20, false, Image.FORMAT_RGBA8)
	knob.fill(C_TEXT)
	var kt := ImageTexture.create_from_image(knob)
	for i in ["grabber", "grabber_highlight", "grabber_disabled"]:
		t.set_icon(i, "HSlider", kt)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.2, 0.15, 0.1, 0.10)
	track.content_margin_left = 5
	track.content_margin_right = 5
	t.set_stylebox("scroll", "VScrollBar", track)
	for g in ["grabber", "grabber_highlight", "grabber_pressed"]:
		var gb := StyleBoxFlat.new()
		gb.bg_color = Color(0.2, 0.15, 0.1, 0.45 if g == "grabber" else 0.8)
		t.set_stylebox(g, "VScrollBar", gb)
	return t
