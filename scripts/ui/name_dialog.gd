class_name NameDialog
extends PanelContainer
## The small field a player writes a sign post, crate, silo or beacon name in. Enter saves, Esc or a pad's B leaves it as it was.
## While it is open `GameSession.typing` is set, so letters do not act as hotkeys.

const WIDTH := 340.0
const PAD := 16
const TITLE_SIZE := 18
const TEXT_SIZE := 18

var player: Player
var building: Building
var input := LineEdit.new()
var _title := Label.new()


func _ready() -> void:
	visible = false
	custom_minimum_size.x = WIDTH
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.09, 0.14, 0.95)
	style.border_color = MenuTheme.SUN
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(PAD)
	add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	_title.add_theme_font_size_override("font_size", TITLE_SIZE)
	_title.add_theme_color_override("font_color", MenuTheme.SUN)
	box.add_child(_title)
	input.max_length = Building.NAME_MAX
	input.add_theme_font_size_override("font_size", TEXT_SIZE)
	input.text_submitted.connect(func(_text: String) -> void: confirm())
	input.gui_input.connect(func(event: InputEvent) -> void:
		var key := event as InputEventKey
		if key != null and key.pressed and key.physical_keycode == KEY_ESCAPE:
			cancel()
			input.accept_event())
	input.focus_entered.connect(func() -> void: GameSession.typing = true)
	input.focus_exited.connect(func() -> void: GameSession.typing = false)
	box.add_child(input)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(buttons)
	for entry: Array in [["Cancel", cancel], ["Save", confirm]]:
		var button := Button.new()
		button.text = entry[0]
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(entry[1])
		buttons.add_child(button)


## A pad cannot type here, but it must be able to get out: B on any pad, since `ui_cancel` has no pad button in a run.
func _input(event: InputEvent) -> void:
	var button := event as InputEventJoypadButton
	if visible and button != null and button.pressed and button.button_index == JOY_BUTTON_B:
		cancel()
		get_viewport().set_input_as_handled()


func open(p_player: Player, p_building: Building) -> void:
	player = p_player
	building = p_building
	_title.text = "Name this %s" % str(Buildings.def(building.id).name).to_lower()
	input.text = building.given_name()
	visible = true
	GameSession.typing = true  # now, so the rest of this frame already ignores keys
	_focus.call_deferred()


func _focus() -> void:
	if visible:
		input.grab_focus()
		input.edit()
		input.select_all()


func confirm() -> void:
	if visible and is_instance_valid(building):
		player.name_building(building, input.text)
	cancel()


## Closes without saving.
func cancel() -> void:
	if not visible:
		return
	visible = false
	_unlock_after_press()


## The key that closed the field (Enter is player 2's use key) still reads as just pressed in the coming physics tick.
func _unlock_after_press() -> void:
	for i in 2:
		await get_tree().physics_frame
	if not visible:
		input.release_focus()
		GameSession.typing = false


func _process(_delta: float) -> void:
	if visible and (not is_instance_valid(building) or building.is_queued_for_deletion()):
		cancel()


func _exit_tree() -> void:
	if visible:
		GameSession.typing = false
