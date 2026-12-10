class_name MenuTheme
## Shared look for the menu screens: colors, fonts, button and panel styles.

const CYAN := Color(0.35, 0.9, 1.0)
const GOLD := Color(1.0, 0.78, 0.38)
const TEXT := Color(0.88, 0.95, 1.0)
const DIM := Color(0.55, 0.68, 0.78)
const PANEL_BG := Color(0.025, 0.05, 0.085, 0.86)


## The built-in font with extra letter spacing, which reads as "sci-fi" UI.
static func font(spacing := 0, bold := 0.0) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = ThemeDB.fallback_font
	f.spacing_glyph = spacing
	f.variation_embolden = bold
	return f


static func make() -> Theme:
	var t := Theme.new()
	t.default_font = font(2)
	t.default_font_size = 20

	t.set_stylebox("normal", "Button", _box(Color(0.04, 0.09, 0.14, 0.55), CYAN * Color(1, 1, 1, 0.3)))
	t.set_stylebox("hover", "Button", _box(Color(0.07, 0.2, 0.28, 0.8), CYAN))
	t.set_stylebox("pressed", "Button", _box(Color(0.18, 0.45, 0.55, 0.9), Color.WHITE))
	t.set_stylebox("hover_pressed", "Button", _box(Color(0.18, 0.45, 0.55, 0.9), Color.WHITE))
	t.set_stylebox("disabled", "Button", _box(Color(0.04, 0.06, 0.08, 0.4), DIM * Color(1, 1, 1, 0.2)))
	var focus := _box(Color(0, 0, 0, 0), CYAN)
	focus.draw_center = false
	t.set_stylebox("focus", "Button", focus)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_focus_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_hover_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", DIM * Color(1, 1, 1, 0.5))
	t.set_font("font", "Button", font(5, 0.35))
	t.set_font_size("font_size", "Button", 24)

	t.set_color("font_color", "Label", TEXT)

	var panel := StyleBoxFlat.new()
	panel.bg_color = PANEL_BG
	panel.border_color = CYAN * Color(1, 1, 1, 0.45)
	panel.set_border_width_all(1)
	panel.border_width_left = 4
	panel.set_content_margin_all(28)
	panel.shadow_color = Color(0.2, 0.8, 1.0, 0.12)
	panel.shadow_size = 18
	t.set_stylebox("panel", "PanelContainer", panel)

	for name in ["CheckButton", "CheckBox"]:
		t.set_stylebox("normal", name, StyleBoxEmpty.new())
		t.set_stylebox("hover", name, StyleBoxEmpty.new())
		t.set_stylebox("pressed", name, StyleBoxEmpty.new())
		t.set_stylebox("hover_pressed", name, StyleBoxEmpty.new())
		var f := StyleBoxFlat.new()
		f.draw_center = false
		f.border_color = CYAN * Color(1, 1, 1, 0.6)
		f.border_width_bottom = 1
		t.set_stylebox("focus", name, f)
		t.set_font("font", name, font(3))
		t.set_color("font_color", name, TEXT)
		t.set_color("font_hover_color", name, Color.WHITE)
		t.set_color("font_focus_color", name, Color.WHITE)
		t.set_color("font_pressed_color", name, Color.WHITE)
		t.set_color("font_hover_pressed_color", name, Color.WHITE)

	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.12)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", track)
	var fill := StyleBoxFlat.new()
	fill.bg_color = CYAN
	fill.content_margin_top = 3
	fill.content_margin_bottom = 3
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	return t


static func _box(bg: Color, border: Color) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.border_color = border
	b.border_width_left = 4
	b.border_width_top = 1
	b.border_width_bottom = 1
	b.border_width_right = 1
	b.skew = Vector2(0.28, 0)
	b.content_margin_left = 34
	b.content_margin_right = 34
	b.content_margin_top = 12
	b.content_margin_bottom = 12
	b.anti_aliasing = true
	return b


## Text label with the menu fonts.
static func label(text: String, size := 20, color := TEXT, spacing := 2, bold := 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(spacing, bold))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l
