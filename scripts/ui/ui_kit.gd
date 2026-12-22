class_name UiKit
extends RefCounted
## Shared visual language: realistic military diorama aesthetic.
## Dark frosted glass panels (#111316 @ ~75%), thin 1px borders rgba(255,255,255,0.18),
## straight corners (0-2px), condensed technical uppercase sans-serif typography.

const C_BG := Color(0.067, 0.075, 0.086, 0.78)        # #111316 frosted charcoal
const C_PANEL := Color(0.067, 0.075, 0.086, 0.78)     # alias kept for compatibility
const C_BORDER := Color(1.0, 1.0, 1.0, 0.18)          # 1px crisp hairline
const C_BORDER_HI := Color(1.0, 1.0, 1.0, 0.42)
const C_TEXT := Color(0.918, 0.910, 0.886)            # #EAE8E2 bone-white
const C_DIM := Color(0.557, 0.573, 0.600)             # #8E9299 technical mid-grey
const C_DISABLED := Color(0.38, 0.40, 0.43)
const C_ACCENT := Color(0.878, 0.569, 0.220)          # #E09138 tactical amber
const C_GOOD := Color(0.345, 0.757, 0.443)            # #58C171 subtle green
const C_BAD := Color(0.788, 0.353, 0.294)             # #C95A4B soft crimson

static var _sans: SystemFont
static var _mono: SystemFont
static var _stencil: SystemFont


static func sans() -> SystemFont:
	if _sans == null:
		_sans = SystemFont.new()
		_sans.font_names = PackedStringArray(["Bahnschrift", "DIN Alternate", "Segoe UI Semibold", "DejaVu Sans", "Arial", "sans-serif"])
	return _sans


static func mono() -> SystemFont:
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
	sb.bg_color = Color(C_BG.r, C_BG.g, C_BG.b, alpha)
	sb.border_color = C_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	return sb


static func panel_style(alpha := 0.80) -> StyleBoxFlat:
	return glass_style(alpha, 20, 1)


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
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.99, 0.96))
	b.add_theme_color_override("font_pressed_color", C_ACCENT)
	b.add_theme_color_override("font_focus_color", Color(1.0, 0.99, 0.96))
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
	sb.bg_color = Color(0.067, 0.075, 0.086, 0.45)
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
	b.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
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
	normal.bg_color = Color(0.24, 0.16, 0.08, 0.92)
	normal.border_color = C_ACCENT
	normal.set_border_width_all(1)
	var hover := glass_style(0.96, 9, 1)
	hover.bg_color = Color(0.36, 0.23, 0.10, 0.96)
	hover.border_color = Color(0.98, 0.72, 0.36, 1.0)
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
		sel.bg_color = Color(0.18, 0.20, 0.22, 0.94)
		sel.border_color = C_ACCENT
		b.add_theme_stylebox_override("pressed", sel)
		b.add_theme_stylebox_override("hover_pressed", sel)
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
	if _box_tex == null:
		var im := Image.create(16, 16, false, Image.FORMAT_RGBA8)
		im.fill_rect(Rect2i(1, 1, 14, 14), Color(0.62, 0.64, 0.66))
		im.fill_rect(Rect2i(2, 2, 12, 12), Color(0.10, 0.11, 0.12))
		_box_tex = ImageTexture.create_from_image(im)
	return _box_tex


static func check(text: String, on: bool, on_toggle: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = on
	c.add_theme_font_override("font", sans())
	c.add_theme_font_size_override("font_size", 14)
	c.add_theme_color_override("font_color", C_TEXT)
	c.add_theme_icon_override("unchecked", _empty_box())  # the default one is invisible on dark panels
	c.toggled.connect(on_toggle)
	return c
