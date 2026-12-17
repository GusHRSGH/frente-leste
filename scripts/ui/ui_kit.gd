class_name UiKit
extends RefCounted
## Shared look for menus: sober dark panels, field-grey accents, typewriter-ish mono for data.

const C_TEXT := Color(0.92, 0.90, 0.84)
const C_DIM := Color(0.62, 0.62, 0.58)
const C_ACCENT := Color(0.78, 0.70, 0.48)
const C_PANEL := Color(0.07, 0.08, 0.07, 0.86)
const C_GOOD := Color(0.55, 0.85, 0.55)
const C_BAD := Color(0.95, 0.45, 0.40)

static var _sans: SystemFont
static var _mono: SystemFont


static func sans() -> SystemFont:
	if _sans == null:
		_sans = SystemFont.new()
		_sans.font_names = PackedStringArray(["DejaVu Sans", "Segoe UI", "Helvetica", "Arial", "sans-serif"])
	return _sans


static func mono() -> SystemFont:
	if _mono == null:
		_mono = SystemFont.new()
		_mono.font_names = PackedStringArray(["DejaVu Sans Mono", "Consolas", "Menlo", "monospace"])
	return _mono


static func panel_style(alpha := 0.86) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(C_PANEL.r, C_PANEL.g, C_PANEL.b, alpha)
	sb.border_color = Color(0.45, 0.42, 0.32, 0.8)
	sb.set_border_width_all(1)
	sb.border_width_top = 3
	sb.set_content_margin_all(22)
	return sb


static func panel(alpha := 0.86) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", panel_style(alpha))
	return p


static func label(text: String, size := 16, color := C_TEXT, use_mono := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", mono() if use_mono else sans())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func title(text: String, size := 34) -> Label:
	var l := label(text.to_upper(), size, C_TEXT)
	l.add_theme_constant_override("outline_size", 0)
	return l


static func button(text: String, size := 19, min_w := 260.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, 0)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_override("font", sans())
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", C_TEXT)
	b.add_theme_color_override("font_hover_color", C_ACCENT)
	b.add_theme_color_override("font_pressed_color", C_ACCENT)
	b.add_theme_color_override("font_focus_color", C_ACCENT)
	b.add_theme_color_override("font_disabled_color", Color(0.45, 0.45, 0.42))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.12, 0.13, 0.11, 0.7)
	normal.set_content_margin_all(10)
	normal.content_margin_left = 16
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.20, 0.20, 0.16, 0.9)
	hover.border_color = C_ACCENT
	hover.border_width_left = 3
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("focus", hover)
	b.add_theme_stylebox_override("disabled", normal)
	return b


## A row of mutually exclusive choices; calls on_pick(index).
static func choice_row(options: Array, current: int, on_pick: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var group := ButtonGroup.new()
	for i in range(options.size()):
		var b := button(str(options[i]), 16, 0.0)
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == current
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		var sel := StyleBoxFlat.new()
		sel.bg_color = Color(0.30, 0.28, 0.18, 0.95)
		sel.border_color = C_ACCENT
		sel.set_border_width_all(1)
		sel.set_content_margin_all(10)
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
	s.custom_minimum_size = Vector2(260, 24)
	s.value_changed.connect(on_change)
	return s


static func check(text: String, on: bool, on_toggle: Callable) -> CheckButton:
	var c := CheckButton.new()
	c.text = text
	c.button_pressed = on
	c.add_theme_font_override("font", sans())
	c.add_theme_font_size_override("font_size", 16)
	c.add_theme_color_override("font_color", C_TEXT)
	c.add_theme_color_override("font_hover_color", C_ACCENT)
	c.add_theme_color_override("font_pressed_color", C_TEXT)
	c.toggled.connect(on_toggle)
	return c


## Label on the left, control on the right.
static func field(caption: String, control: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var l := label(caption, 16, C_DIM)
	l.custom_minimum_size = Vector2(230, 0)
	row.add_child(l)
	row.add_child(control)
	return row


static func vbox(sep := 10) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v
