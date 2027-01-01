class_name CampaignKit
extends RefCounted
## The metal the grand campaign's papers are mounted on: plates, buttons and signs painted by tools/campaign_ui.py.

const DIR := "res://assets/campaign/ui/"
const AMBER := Color(0.94, 0.66, 0.30)
const TEXT := Color(0.90, 0.89, 0.85)
const DIM := Color(0.60, 0.62, 0.62)

static var _boxes := {}


static func art(what: String) -> Texture2D:
	return load(DIR + what + ".png")


static func plate(what: String, pad: float, edge := 14.0) -> StyleBoxTexture:
	var key := "%s %.0f %.0f" % [what, pad, edge]
	if not _boxes.has(key):
		var s := StyleBoxTexture.new()
		s.texture = art(what)
		s.set_texture_margin_all(edge)
		s.set_content_margin_all(pad)
		_boxes[key] = s
	return _boxes[key]


## kind: "button" plain, "on" the one that holds, "strong" the one that matters.
static func button(text: String, px: int, kind := "button", icon := "") -> Button:
	var b := Button.new()
	b.text = text.to_upper()
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", UiKit.sans())
	b.add_theme_font_size_override("font_size", px)
	var ink := TEXT if kind == "button" else Color(1.0, 0.93, 0.80)
	for c in ["font_color", "font_focus_color", "icon_normal_color", "icon_focus_color"]:
		b.add_theme_color_override(c, ink)
	for c in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color"]:
		b.add_theme_color_override(c, Color(1.0, 0.97, 0.90))
	for c in ["font_disabled_color", "icon_disabled_color"]:
		b.add_theme_color_override(c, Color(0.40, 0.42, 0.43))
	var pad := px * 0.55
	var face: String = {"on": "button_on", "strong": "strong"}.get(kind, "button")
	b.add_theme_stylebox_override("normal", plate(face, pad, 7.0))
	b.add_theme_stylebox_override("hover", plate({"on": "button_on", "strong": "strong_hot"}.get(kind, "button_hot"), pad, 7.0))
	b.add_theme_stylebox_override("pressed", plate("button_on" if kind != "strong" else "strong_hot", pad, 7.0))
	b.add_theme_stylebox_override("disabled", plate("button_off", pad, 7.0))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	if icon != "":
		b.icon = art(icon)
		b.add_theme_constant_override("icon_max_width", roundi(px * 1.25))
		b.add_theme_constant_override("h_separation", roundi(px * 0.35))
	return b


static func sign_(what: String, px: float, col := DIM) -> TextureRect:
	var t := TextureRect.new()
	t.texture = art(what)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(px, px)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.modulate = col
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t
