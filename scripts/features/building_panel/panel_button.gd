class_name PanelButton
extends Button
## A button of a building panel. The panel keeps the focus itself, so keys, gamepad and mouse press the same thing. One
## that cannot be used now stays in place, looks dim and says `why` when it is pressed.

signal chosen
signal refused(why: String)
signal pointed_at  # the mouse moved over it

enum Kind { PLAIN, MAIN, QUIET }  # MAIN is the amber one, at most one in a panel; QUIET steps back

const MIN_SIZE := Vector2(112, 40)
const TEXT_SIZE := 16
const FOCUS_WIDTH := 3.0
const FOCUS_GAP := 2.0  # between the button and its focus outline

var kind := Kind.PLAIN:
	set(value):
		if value != kind:
			kind = value
			_restyle()
var why := "":  # why it cannot be used now, "" when it can
	set(value):
		var was_usable := why == ""
		why = value
		if was_usable != (why == ""):
			_restyle()
var is_focused := false:
	set(value):
		if value != is_focused:
			is_focused = value
			queue_redraw()


func _init(label := "", p_kind := Kind.PLAIN) -> void:
	text = label
	kind = p_kind
	focus_mode = FOCUS_NONE
	custom_minimum_size = MIN_SIZE
	add_theme_font_override("font", MenuTheme.font(0, 0.3))
	add_theme_font_size_override("font_size", TEXT_SIZE)
	pressed.connect(activate)
	_restyle()


## What a click does; the panel calls it for the use key.
func activate() -> void:
	if why != "":
		refused.emit(why)
		return
	Sfx.trigger("ui_click")
	chosen.emit()


func _gui_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null and motion.relative != Vector2.ZERO:  # not when the panel moves under a mouse that lies still
		pointed_at.emit()


## The corner radius its focus outline follows.
func _radius() -> float:
	return UiSpace.RADIUS_CONTROL


func _restyle() -> void:
	var fill := MenuTheme.BUTTON
	var ink := MenuTheme.TEXT
	if why != "":
		fill = MenuTheme.BUTTON_QUIET
		ink = MenuTheme.DIM
	elif kind == Kind.MAIN:
		fill = MenuTheme.SUN
		ink = MenuTheme.ON_SUN
	elif kind == Kind.QUIET:
		fill = MenuTheme.BUTTON_QUIET
		ink = MenuTheme.DIM
	var lit := fill if why != "" else fill.lightened(0.15) if kind == Kind.MAIN else Color(fill, fill.a + 0.08)
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		add_theme_stylebox_override(state, MenuTheme.flat_box(fill if state == "normal" else lit, UiSpace.RADIUS_CONTROL, UiSpace.M))
	for color: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		add_theme_color_override(color, ink)
	queue_redraw()


func _draw() -> void:
	if is_focused:
		var around := Rect2(Vector2.ZERO, size).grow(FOCUS_GAP + FOCUS_WIDTH * 0.5)
		MenuTheme.draw_rounded_outline(self, around, _radius() + FOCUS_GAP, MenuTheme.SUN, FOCUS_WIDTH)
