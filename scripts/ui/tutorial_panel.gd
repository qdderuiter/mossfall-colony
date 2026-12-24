class_name TutorialPanel
extends PanelContainer
## The tutorial's current step, in the goal line's place under the top bar: what to do, with which control, and how to leave.

signal leave_pressed

const LEAVE_TEXT := "LEAVE TUTORIAL"
const LEAVE_HINT := "Or leave from the menu: {cancel}"
const STEP_LABEL := "TUTORIAL  %d / %d"
const PANEL_WIDTH := 620.0
const LABEL_FONT := 13
const TITLE_FONT := 20
const TEXT_EXTRA := 4  # px over the hint text size of the settings: here the text is the point
const CORNER := 12

var goal_overlay: GoalOverlay  # knows where the top bar ends
var _step_label: Label
var _title: Label
var _counter: Label
var _text: Label
var _leave_hint: Label


func _ready() -> void:
	theme = MenuTheme.make()
	mouse_filter = Control.MOUSE_FILTER_STOP  # a click on the panel must not mine behind it
	add_theme_stylebox_override("panel", _box(GoalOverlay.COL_LINE_BG, Color(MenuTheme.SUN, 0.4)))
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", UiSpace.S)
	add_child(rows)
	var top := _row(rows)
	_step_label = MenuTheme.label("", LABEL_FONT, MenuTheme.TEAL, 2)
	_step_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_step_label)
	_leave_hint = MenuTheme.label("", LABEL_FONT, MenuTheme.DIM, 1)
	top.add_child(_leave_hint)
	var heading := _row(rows)
	_title = MenuTheme.label("", TITLE_FONT, MenuTheme.SUN, 1, 0.3)
	heading.add_child(_title)
	_counter = MenuTheme.label("", TITLE_FONT, MenuTheme.TEAL, 1)
	_counter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(_counter)
	heading.add_child(_leave_button())
	_text = MenuTheme.label("", TITLE_FONT, MenuTheme.TEXT, 1)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_text)


func show_step(tutorial: Tutorial) -> void:
	var steps := tutorial.available_steps()
	_step_label.text = STEP_LABEL % [steps.find(tutorial.step) + 1, steps.size()]
	_title.text = Tutorial.STEPS[tutorial.step].title
	_counter.text = tutorial.counter()
	_text.text = tutorial.instruction()
	_text.add_theme_font_size_override("font_size", GameSettings.hint_font_px() + TEXT_EXTRA)
	_leave_hint.text = ControlHints.fill(LEAVE_HINT)
	var place := goal_overlay.pill_rect(PANEL_WIDTH, 0.0)
	custom_minimum_size.x = place.size.x
	position = place.position
	reset_size()  # a shorter text gives its height back


func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiSpace.M)
	parent.add_child(row)
	return row


## For the mouse only: with the focus, Space would press it instead of mining. The pause menu has the same button.
func _leave_button() -> Button:
	var button := Button.new()
	button.name = "LeaveButton"
	button.text = LEAVE_TEXT
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", LABEL_FONT)
	button.add_theme_stylebox_override("normal", _box(MenuTheme.INDIGO, Color(MenuTheme.DIM, 0.5)))
	button.add_theme_stylebox_override("hover", _box(MenuTheme.INDIGO, MenuTheme.SUN))
	button.add_theme_stylebox_override("pressed", _box(MenuTheme.INDIGO, MenuTheme.SUN))
	button.pressed.connect(leave_pressed.emit)
	return button


static func _box(fill: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(CORNER)
	box.content_margin_left = UiSpace.M
	box.content_margin_right = UiSpace.M
	box.content_margin_top = UiSpace.S
	box.content_margin_bottom = UiSpace.S
	return box
