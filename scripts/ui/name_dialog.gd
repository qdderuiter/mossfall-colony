class_name NameDialog
extends PanelContainer
## The small field a player writes a sign post, crate, silo or beacon name in. Enter saves, Esc or a pad's B leaves it as it was.
## A pad writes on the keys under the field: the D-pad or left stick moves over them, A presses.
## While it is open `GameSession.typing` is set, so letters do not act as hotkeys.

## This panel's row in the HUD: see PANEL_SHAPE in hud.gd.
const HUD_PANEL := {"name": "NameDialog", "when": "start", "order": 900, "anchor": Control.PRESET_CENTER, "each_player": "add_player"}
const WIDTH := 760.0
const PAD := UiSpace.L
const TITLE_SIZE := 18
const TEXT_SIZE := 18
const HINT_SIZE := 14
const SHIFT_KEY := "Aa"
const SPACE_KEY := "SPACE"
const CHARACTERS := "abcdefghijklmnopqrstuvwxyz0123456789-'"
const KEY_COLUMNS := 10
const KEY_SIZE := Vector2(72, 36)  # as wide as the longest label, so the columns are even
const PAD_MOVES: Array[String] = ["ui_left", "ui_right", "ui_up", "ui_down"]

var player: Player
var building: Building
var input := LineEdit.new()
var keypad: Keypad
var _title := Label.new()


func _ready() -> void:
	visible = false
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	custom_minimum_size.x = WIDTH
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.09, 0.14, 0.95)
	style.border_color = MenuTheme.SUN
	style.set_border_width_all(1)
	style.set_corner_radius_all(UiSpace.RADIUS_PANEL)
	style.set_content_margin_all(PAD)
	add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UiSpace.M)
	add_child(box)
	_title.add_theme_font_size_override("font_size", TITLE_SIZE)
	_title.add_theme_color_override("font_color", MenuTheme.SUN)
	box.add_child(_title)
	input.max_length = Building.NAME_MAX
	input.add_theme_font_size_override("font_size", TEXT_SIZE)
	input.text_submitted.connect(func(_text: String) -> void: confirm())
	box.add_child(input)
	var keys: Array[String] = []
	keys.assign(CHARACTERS.split())
	keys.append_array([SHIFT_KEY, SPACE_KEY, Keypad.ERASE_KEY, Keypad.CLEAR_KEY])
	keypad = Keypad.new(keys, KEY_COLUMNS, KEY_SIZE)
	keypad.key_pressed.connect(_press_key)
	box.add_child(keypad)
	box.add_child(MenuTheme.label("Gamepad: A types, B leaves without saving", HINT_SIZE, MenuTheme.DIM, 1))
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(buttons)
	for entry: Array in [["Cancel", cancel], ["Save", confirm]]:
		var button := Button.new()
		button.text = entry[0]
		button.add_theme_stylebox_override("normal", Keypad.box(false))
		for state: String in ["hover", "focus", "pressed"]:
			button.add_theme_stylebox_override(state, Keypad.box(true))  # a pad player must see where they are
		button.pressed.connect(entry[1])
		buttons.add_child(button)


## Any pad works the field, and a keyboard keeps typing wherever a pad or a click left the focus. A and B are read
## here because `ui_accept` and `ui_cancel` have no pad buttons in a run. A pause menu lying over the field (a pad
## unplugged) has the input to itself.
func _input(event: InputEvent) -> void:
	if not visible or GameSession.menu_open or not event.is_pressed():
		return
	var key := event as InputEventKey
	if key != null:
		if key.physical_keycode == KEY_ESCAPE:
			cancel()
			get_viewport().set_input_as_handled()
		elif not input.has_focus():
			_focus_field()  # before the field's own handling, so this key lands in it
		return
	var button := event as InputEventJoypadButton
	if button != null and button.button_index == JOY_BUTTON_B:
		cancel()
		get_viewport().set_input_as_handled()
		return
	var is_accept := button != null and button.button_index == JOY_BUTTON_A
	if not is_accept and not PAD_MOVES.any(func(action: String) -> bool: return event.is_action_pressed(action)):
		return
	var focused := get_viewport().gui_get_focus_owner()
	if focused == null or focused == input or not is_ancestor_of(focused):
		(keypad.get_child(0) as Control).grab_focus()  # the field itself would keep left and right for its caret
		get_viewport().set_input_as_handled()
	elif is_accept and focused is BaseButton:
		(focused as BaseButton).pressed.emit()
		get_viewport().set_input_as_handled()


## Opens for each building `p` asks to name.
func add_player(p: Player) -> void:
	p.name_requested.connect(func(b: Building) -> void: open(p, b))


func open(p_player: Player, p_building: Building) -> void:
	player = p_player
	building = p_building
	_title.text = "Name this %s" % str(Buildings.def(building.id).name).to_lower()
	input.text = building.given_name()
	_set_upper(false)
	visible = true
	move_to_front()  # over an open building panel, whose Rename button leads here
	GameSession.typing = true  # now, so the rest of this frame already ignores keys
	_focus.call_deferred()


func _focus() -> void:
	if visible:
		_focus_field()
		input.select_all()


func _focus_field() -> void:
	input.grab_focus()
	input.edit()


func _press_key(key: String) -> void:
	match key:
		SHIFT_KEY:
			_set_upper((keypad.get_child(0) as Button).text == "a")
		SPACE_KEY:
			input.text = Keypad.typed(input.text, " ", Building.NAME_MAX)
		_:
			input.text = Keypad.typed(input.text, key, Building.NAME_MAX)
	input.caret_column = input.text.length()


func _set_upper(upper: bool) -> void:
	for i in CHARACTERS.length():
		(keypad.get_child(i) as Button).text = CHARACTERS[i].to_upper() if upper else CHARACTERS[i]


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


## The key that closed the field still reads as just pressed in the coming physics tick (Enter may be bound to use).
func _unlock_after_press() -> void:
	for i in 2:
		await get_tree().physics_frame
	if not visible:
		input.release_focus()
		GameSession.typing = false


func _process(_delta: float) -> void:
	if not visible:
		return
	GameSession.typing = true  # the colony name field of a pause menu over this one clears it on losing focus
	if not is_instance_valid(building) or building.is_queued_for_deletion():
		cancel()


func _exit_tree() -> void:
	if visible:
		GameSession.typing = false
