class_name UITheme
extends RefCounted
## 统一视觉：维多利亚 + 蒸汽工业 + 神秘学。
## 深色底、黄铜边、衬线感的暖白字；所有面板共用同一套 StyleBox。

const FONT_PATH := "res://assets/fonts/NotoSansCJKsc-Regular.otf"

const C_BG := Color(0.055, 0.06, 0.075)
const C_PANEL := Color(0.105, 0.1, 0.12, 0.96)
const C_PANEL_LIGHT := Color(0.14, 0.13, 0.155, 0.98)
const C_BORDER := Color(0.42, 0.35, 0.22)
const C_BORDER_LIGHT := Color(0.62, 0.52, 0.32)
const C_GOLD := Color(0.78, 0.66, 0.42)
const C_TEXT := Color(0.86, 0.83, 0.75)
const C_TEXT_DIM := Color(0.62, 0.6, 0.55)
const C_ACCENT := Color(0.55, 0.47, 0.72)
const C_DANGER := Color(0.72, 0.28, 0.28)
const C_GOOD := Color(0.42, 0.68, 0.45)
const C_SPIRIT := Color(0.45, 0.6, 0.85)


static func font() -> Font:
	return load(FONT_PATH)


static func style(bg: Color, border: Color, width: int = 1, radius: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb


static func build() -> Theme:
	var t := Theme.new()
	var f := font()
	t.default_font = f
	t.default_font_size = 14

	t.set_stylebox("panel", "PanelContainer", style(C_PANEL, C_BORDER, 1))
	t.set_stylebox("panel", "Panel", style(C_PANEL, C_BORDER, 1))

	var btn_normal := style(C_PANEL_LIGHT, C_BORDER, 1)
	btn_normal.content_margin_left = 10
	btn_normal.content_margin_right = 10
	btn_normal.content_margin_top = 5
	btn_normal.content_margin_bottom = 5
	var btn_hover := style(Color(0.2, 0.18, 0.22), C_BORDER_LIGHT, 1)
	btn_hover.content_margin_left = 10
	btn_hover.content_margin_right = 10
	btn_hover.content_margin_top = 5
	btn_hover.content_margin_bottom = 5
	var btn_pressed := style(Color(0.26, 0.22, 0.16), C_GOLD, 1)
	btn_pressed.content_margin_left = 10
	btn_pressed.content_margin_right = 10
	btn_pressed.content_margin_top = 5
	btn_pressed.content_margin_bottom = 5
	var btn_disabled := style(Color(0.1, 0.1, 0.11), Color(0.25, 0.24, 0.22), 1)
	btn_disabled.content_margin_left = 10
	btn_disabled.content_margin_right = 10
	btn_disabled.content_margin_top = 5
	btn_disabled.content_margin_bottom = 5
	t.set_stylebox("normal", "Button", btn_normal)
	t.set_stylebox("hover", "Button", btn_hover)
	t.set_stylebox("pressed", "Button", btn_pressed)
	t.set_stylebox("disabled", "Button", btn_disabled)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", C_TEXT)
	t.set_color("font_hover_color", "Button", Color(1, 0.96, 0.86))
	t.set_color("font_pressed_color", "Button", C_GOLD)
	t.set_color("font_disabled_color", "Button", Color(0.45, 0.44, 0.42))

	t.set_color("font_color", "Label", C_TEXT)
	t.set_color("default_color", "RichTextLabel", C_TEXT)
	t.set_stylebox("panel", "PopupPanel", style(C_PANEL, C_BORDER, 1))
	t.set_stylebox("panel", "LineEdit", style(Color(0.07, 0.07, 0.085), C_BORDER, 1))
	t.set_color("font_color", "LineEdit", C_TEXT)
	t.set_color("caret_color", "LineEdit", C_GOLD)

	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.06, 0.06, 0.07)
	track.set_corner_radius_all(1)
	var fill := StyleBoxFlat.new()
	fill.bg_color = C_GOOD
	fill.set_corner_radius_all(1)
	t.set_stylebox("background", "ProgressBar", track)
	t.set_stylebox("fill", "ProgressBar", fill)

	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	t.set_color("font_color", "CheckBox", C_TEXT)
	return t


static func panel_style_light() -> StyleBoxFlat:
	return style(C_PANEL_LIGHT, C_BORDER, 1)


static func dim_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.55)
	return sb
