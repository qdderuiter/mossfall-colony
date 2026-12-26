class_name PanelSwitch
extends PanelButton
## An on/off switch in a building panel.

const SIZE := Vector2(52, 30)
const KNOB_RADIUS := 10.0

var is_on := false:
	set(value):
		if value != is_on:
			is_on = value
			queue_redraw()


func _init() -> void:
	super()
	custom_minimum_size = SIZE
	size_flags_vertical = SIZE_SHRINK_CENTER


func _radius() -> float:
	return SIZE.y * 0.5


func _restyle() -> void:
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	queue_redraw()


func _draw() -> void:
	var box := Rect2(Vector2.ZERO, size)
	var can_use := why == ""
	var track := Color(MenuTheme.TEAL, 0.45) if is_on else MenuTheme.BUTTON if can_use else MenuTheme.BUTTON_QUIET
	var rim := MenuTheme.TEAL if is_on else Color(MenuTheme.TEXT, 0.3 if can_use else 0.12)
	MenuTheme.draw_gradient_box(self, box, _radius(), track, track)
	MenuTheme.draw_rounded_outline(self, box, _radius(), rim)
	var knob := Vector2(size.x - size.y * 0.5 if is_on else size.y * 0.5, size.y * 0.5)
	draw_circle(knob, KNOB_RADIUS, Color.WHITE if is_on else Color(MenuTheme.DIM, 1.0 if can_use else 0.5), true, -1.0, true)
	super()
