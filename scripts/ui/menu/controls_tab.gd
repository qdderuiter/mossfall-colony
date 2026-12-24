class_name ControlsTab
extends VBoxContainer
## The Settings "Controls" tab: every action with its key. Clicking a key captures the next one;
## a key already in use warns and offers to swap (see InputSetup.rebind).

const SCROLL_MIN_H := 120.0  # the list takes whatever height is left
const KEY_BUTTON_W := 92.0
const PROMPT_H := 40.0  # two lines, so a long conflict warning does not move the list
const TOP_GAP := UiSpace.M  # keeps SWAP, CANCEL and RESET KEYS from reading as one word
const FONT := 13
const IDLE_TEXT := "Click a key to change it."
## A lone modifier binds when released, so that Ctrl+1 can still be pressed as one key.
const MODIFIERS: Array[Key] = [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]
const ACTION_LABELS := {
	"up": "Move up", "down": "Move down", "left": "Move left", "right": "Move right",
	"use": "Use / Mine / Greet", "build": "Build menu", "next": "Next", "prev": "Previous",
	"demolish": "Demolish", "rotate": "Rotate building", "cancel": "Cancel / Pause menu",
	"undo": "Undo build", "load": "Load machine / crate", "quick_stack": "Quick-stack", "fish": "Long cast / crystal slot", "copy": "Copy building",
	"slow": "Walk slowly", "scan": "Scanner pulse", "game_pause": "Pause world", "toggle_help": "Help",
	"paste_layout": "Paste layout", "toggle_zones": "Zones", "toggle_names": "Always show names", "toggle_log": "Colony log",
	"toggle_stats": "Stats", "toggle_recipe_book": "Recipe book", "toggle_world_map": "World map",
	"quick_save": "Quick save", "quick_load": "Quick load",
	"camera_rotate_left": "Camera turn left", "camera_rotate_right": "Camera turn right",
	"photo_mode": "Photo mode", "creative_tools": "Creative tools",
}

var key_buttons := {}  # action -> Button showing its keys
var prompt: Label
var swap_button: Button
var cancel_button: Button
var reset_button: Button
var _action := ""  # the action being rebound, or ""
var _pending_key := 0  # the clashing key waiting for SWAP, or 0 while listening
var _held_modifier := KEY_NONE


## One row per action: [label, key text, action]. The fixed F3 row has no action.
static func controls_rows() -> Array[Array]:
	var rows: Array[Array] = []
	for action: String in InputSetup.rebindable_actions():
		var texts := InputSetup.keys_of(action).map(InputSetup.key_text)
		rows.append([action_label(action), " / ".join(texts), action])
	rows.append(["FPS overlay", "F3", ""])
	return rows


static func action_label(action: String) -> String:
	if action.begins_with(InputSetup.HOTBAR_PREFIX):
		return "Quick build " + action.trim_prefix(InputSetup.HOTBAR_PREFIX)
	var is_player := action.begins_with("p1_") or action.begins_with("p2_")
	var plain := action.substr(3) if is_player else action  # "p2_up" -> "up"
	var label: String = ACTION_LABELS.get(plain, plain.capitalize())
	return "P2 " + label if action.begins_with("p2_") else label


func _init(describe: Callable) -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", UiSpace.M)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", TOP_GAP)
	prompt = MenuTheme.label(IDLE_TEXT, FONT, MenuTheme.DIM, 1)
	prompt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt.custom_minimum_size.y = PROMPT_H
	top.add_child(prompt)
	swap_button = _button("SWAP", func() -> void: _assign(_pending_key))
	cancel_button = _button("CANCEL", cancel)
	reset_button = _button("RESET KEYS", _reset)
	describe.call(reset_button, "Puts every key back to its default, for both players.")
	for button: Button in [swap_button, cancel_button, reset_button]:
		top.add_child(button)
	add_child(top)
	add_child(_build_list(describe))
	cancel()


func _build_list(describe: Callable) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.name = "ControlsScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.custom_minimum_size.y = SCROLL_MIN_H
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", UiSpace.M)
	grid.add_theme_constant_override("v_separation", UiSpace.TIGHT)
	for entry: Array in controls_rows():
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var label := MenuTheme.label(String(entry[0]), FONT, MenuTheme.DIM, 1)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.tooltip_text = String(entry[0])
		row.add_child(label)
		var action := String(entry[2])
		if action.is_empty():
			row.add_child(MenuTheme.label(String(entry[1]), FONT, MenuTheme.TEXT, 1))
		else:
			var button := _button(String(entry[1]), _listen.bind(action))
			button.custom_minimum_size.x = KEY_BUTTON_W
			button.clip_text = true
			describe.call(button, "Change the key for %s." % entry[0])
			key_buttons[action] = button
			row.add_child(button)
		grid.add_child(row)
	var gutter := MarginContainer.new()  # keeps the scrollbar off the key names
	gutter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gutter.add_theme_constant_override("margin_right", UiSpace.M)
	gutter.add_child(grid)
	scroll.add_child(gutter)
	return scroll


func _button(text: String, on_press: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size", FONT)
	button.pressed.connect(on_press)
	return button


func _listen(action: String) -> void:
	cancel()
	_action = action
	var escape_note := "" if action.ends_with("_cancel") else " Esc cancels."
	prompt.text = "Press a key for %s.%s" % [action_label(action), escape_note]
	cancel_button.visible = true


## Drops a capture or an unanswered conflict warning.
func cancel() -> void:
	_action = ""
	_pending_key = 0
	_held_modifier = KEY_NONE
	prompt.text = IDLE_TEXT
	swap_button.visible = false
	cancel_button.visible = false


## Runs before the menus see the key, so Esc or an arrow being bound does not also act on them.
func _input(event: InputEvent) -> void:
	if _action.is_empty() or not is_visible_in_tree():
		return
	# Pad B backs out of the capture or the conflict warning only, not out of the whole panel.
	if event is InputEventJoypadButton and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		var button: Button = key_buttons[_action]
		cancel()
		button.grab_focus()
		return
	var key := event as InputEventKey
	if key == null or _pending_key != 0:
		return
	get_viewport().set_input_as_handled()
	if key.echo:
		return
	if key.physical_keycode in MODIFIERS:
		if key.pressed:
			_held_modifier = key.physical_keycode
		elif key.physical_keycode == _held_modifier:
			_offer(_held_modifier)
	elif not key.pressed:
		return
	elif key.physical_keycode == KEY_ESCAPE and not _action.ends_with("_cancel"):
		cancel()
	else:
		_offer(key.get_physical_keycode_with_modifiers())


func _offer(code: int) -> void:
	var text := InputSetup.key_text(code)
	if (code & KEY_CODE_MASK) in InputSetup.RESERVED_KEYS:
		prompt.text = "%s is reserved. Press another key." % text
		return
	var old := InputSetup.keys_of(_action)[0]
	var clashes := InputSetup.conflicts(_action, code)
	if code == old or clashes.is_empty():
		_assign(code)
		return
	_pending_key = code
	# Actions sharing the old key move along, so name them too.
	var moved := clashes + InputSetup.conflicts(_action, old).filter(func(a: String) -> bool: return not a in clashes)
	prompt.text = "%s is already used by %s. Swap with %s? Changes: %s." % [text,
		", ".join(clashes.map(action_label)), InputSetup.key_text(old), ", ".join(moved.map(action_label))]
	swap_button.visible = true
	swap_button.grab_focus()


func _assign(code: int) -> void:
	var button: Button = key_buttons[_action]
	InputSetup.rebind(_action, code)
	_save_and_refresh()
	button.grab_focus()


func _reset() -> void:
	InputSetup.reset_key_bindings()
	_save_and_refresh()


func _save_and_refresh() -> void:
	GameSettings.save()
	for entry: Array in controls_rows():
		if key_buttons.has(entry[2]):
			(key_buttons[entry[2]] as Button).text = entry[1]
	cancel()
