class_name PanelChoice
extends PanelButton
## A button of a building panel that is one of several settings: teal while it is the chosen one.

const RIM := 1.5

var is_on := false:
	set(value):
		if value != is_on:
			is_on = value
			_restyle()


func _restyle() -> void:
	var fill := Color(MenuTheme.TEAL, 0.22) if is_on else MenuTheme.BUTTON_QUIET
	var ink := MenuTheme.DIM if why != "" else MenuTheme.TEXT
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		var box := MenuTheme.flat_box(fill if state == "normal" else Color(fill, fill.a + 0.08), UiSpace.RADIUS_CONTROL)
		if is_on:
			box.border_color = MenuTheme.TEAL
			box.set_border_width_all(ceili(RIM))
		add_theme_stylebox_override(state, box)
	for color: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		add_theme_color_override(color, ink)
	queue_redraw()
