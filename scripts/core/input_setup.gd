extends Node
## Registers input actions per player in code, so each player has its own
## prefix ("p1_", "p2_") and co-op can be added without touching player code.
## A player's actions are bound to whole devices (a keyboard half or one gamepad), so a device
## drives exactly one player; `bind_player` moves a device when someone joins (see Coop).
## Keyboard keys can be rebound (see `rebind`). A key is a physical keycode plus modifier mask,
## e.g. KEY_MASK_CTRL | KEY_1; the changed ones live in `GameSettings.key_bindings`.

const ACTIONS := ["up", "down", "left", "right", "use", "build", "next", "prev", "demolish", "rotate", "cancel", "undo", "load", "quick_stack", "fish", "slow", "scan"]

const KEYBOARD := {
	1: {"up": KEY_W, "down": KEY_S, "left": KEY_A, "right": KEY_D, "use": KEY_SPACE,
		"build": KEY_B, "next": KEY_E, "prev": KEY_Q, "demolish": KEY_X, "rotate": KEY_R, "cancel": KEY_ESCAPE, "undo": KEY_U, "load": KEY_F, "quick_stack": KEY_T, "fish": KEY_C, "slow": KEY_SHIFT, "scan": KEY_V},
	2: {"up": KEY_UP, "down": KEY_DOWN, "left": KEY_LEFT, "right": KEY_RIGHT, "use": KEY_ENTER,
		"build": KEY_KP_0, "next": KEY_PAGEDOWN, "prev": KEY_PAGEUP, "demolish": KEY_DELETE,
		"rotate": KEY_END, "cancel": KEY_BACKSPACE, "undo": KEY_HOME, "load": KEY_INSERT, "quick_stack": KEY_KP_2, "fish": KEY_KP_3, "slow": KEY_KP_PERIOD, "scan": KEY_KP_1},
}

## Gamepad buttons, the same for every player. "next"/"prev" also switch menu tabs. A pad has no
## slow-walk button: tilting the stick lightly walks slowly.
const PAD_BUTTONS := {
	"use": JOY_BUTTON_A, "build": JOY_BUTTON_Y, "next": JOY_BUTTON_RIGHT_SHOULDER,
	"prev": JOY_BUTTON_LEFT_SHOULDER, "demolish": JOY_BUTTON_X, "undo": JOY_BUTTON_LEFT_STICK,
	"load": JOY_BUTTON_DPAD_DOWN, "fish": JOY_BUTTON_DPAD_RIGHT, "rotate": JOY_BUTTON_RIGHT_STICK,
	"cancel": JOY_BUTTON_B,
}

## Actions only a pad has, so they stay out of ACTIONS (and the Controls tab): the right stick aims,
## the bumpers step through the buildings while placing one, the left trigger names what you face (the keyboard's
## Shift+use).
const PAD_ONLY := ["aim_up", "aim_down", "aim_left", "aim_right", "item_next", "item_prev", "name"]
const PAD_ONLY_BUTTONS := {"item_next": JOY_BUTTON_RIGHT_SHOULDER, "item_prev": JOY_BUTTON_LEFT_SHOULDER}

## Shared actions that player 1's pad presses too: only player 1 has the log and the map.
const PAD_SHARED_BUTTONS := {"toggle_log": JOY_BUTTON_DPAD_LEFT, "toggle_world_map": JOY_BUTTON_DPAD_UP}

const PAD_AXES := {
	"up": [JOY_AXIS_LEFT_Y, -1.0], "down": [JOY_AXIS_LEFT_Y, 1.0],
	"left": [JOY_AXIS_LEFT_X, -1.0], "right": [JOY_AXIS_LEFT_X, 1.0],
	"aim_up": [JOY_AXIS_RIGHT_Y, -1.0], "aim_down": [JOY_AXIS_RIGHT_Y, 1.0],
	"aim_left": [JOY_AXIS_RIGHT_X, -1.0], "aim_right": [JOY_AXIS_RIGHT_X, 1.0],
	"scan": [JOY_AXIS_TRIGGER_RIGHT, 1.0], "name": [JOY_AXIS_TRIGGER_LEFT, 1.0],
}

const DEADZONE := 0.25

## The game's own mouse pointers, larger than the system's so they stand out on the meadow.
const CURSOR_ARROW := preload("res://assets/ui/cursor_arrow.svg")
const CURSOR_HAND := preload("res://assets/ui/cursor_hand.svg")
const ARROW_TIP := Vector2(5.5, 4.4)  # the click point, in drawn pixels (53 per 48 of viewBox)
const FINGER_TIP := Vector2(18.8, 4.4)

## Shared pause, overlay and camera actions and their default keys.
const SHARED_KEYS := {
	"game_pause": KEY_P, "toggle_help": KEY_H, "toggle_zones": KEY_Z, "toggle_names": KEY_N,
	"toggle_log": KEY_L, "toggle_stats": KEY_G, "toggle_recipe_book": KEY_K, "toggle_world_map": KEY_M,
	"quick_save": KEY_F5, "quick_load": KEY_F9, "camera_rotate_left": KEY_Q, "camera_rotate_right": KEY_E,
	"photo_mode": KEY_F12, "creative_tools": KEY_F1, "paste_layout": KEY_MASK_CTRL | KEY_V,
}
const HOTBAR_PREFIX := "hotbar_"  # Ctrl+1..5: player 1's quick-build hotbar
## Fixed shortcuts (FPS overlay, dev chat, fullscreen) that no action may take.
const RESERVED_KEYS: Array[int] = [KEY_F3, KEY_F10, KEY_F11]

## Devices a player can be bound to: a keyboard half, or one gamepad as PAD_PREFIX + its device id.
const KEYS_LEFT := "keys_left"  # the WASD half, with the mouse: always player 1's
const KEYS_RIGHT := "keys_right"  # the arrow-key half
const PAD_PREFIX := "pad_"
const HALVES := {KEYS_LEFT: 1, KEYS_RIGHT: 2}  # keyboard half -> its layout in KEYBOARD

## Per-player hold-to-leave action ("p2_leave"): the cancel key or the pad's Back button. Kept out of
## ACTIONS so the controls list does not offer it to player 1, who hosts the run and never leaves it.
const LEAVE := "leave"
const PAD_LEAVE := JOY_BUTTON_BACK
const PAD_JOIN := JOY_BUTTON_A  # what an unused pad presses to join
const PAD_JOIN_TEXT := "A"
const MENU_PAD_BUTTONS := {"ui_accept": JOY_BUTTON_A, "ui_cancel": JOY_BUTTON_B}  # the engine only maps keys
const AXIS_WAKE := 0.5  # stick tilt that counts as someone picking up an unused pad


var _devices := {}  # player -> the devices `bind_player` last gave them
static var _placeholders_of := {}  # keyboard half -> what `_placeholders` worked out, for _placeholders_for
static var _placeholders_for := 0  # hash of the key bindings those names belong to


func _ready() -> void:
	add_child(FpsCounter.new())  # here because this autoload outlives every scene
	DevChat.attach(self)  # debug builds with user://dev_chat.cfg only
	Input.set_custom_mouse_cursor(CURSOR_ARROW, Input.CURSOR_ARROW, ARROW_TIP)
	Input.set_custom_mouse_cursor(CURSOR_HAND, Input.CURSOR_POINTING_HAND, FINGER_TIP)
	for action: String in _global_actions():
		InputMap.add_action(action)
	apply_key_bindings()
	reset_bindings()


func _unhandled_key_input(event: InputEvent) -> void:
	# F11 or Alt+Enter toggles fullscreen from any scene and saves the choice.
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_F11 or (key.keycode == KEY_ENTER and key.alt_pressed):
		GameSettings.fullscreen = not GameSettings.fullscreen
		GameSettings.apply()
		GameSettings.save()
		get_viewport().set_input_as_handled()


## The bindings outside a co-op run: player N has keyboard half N and gamepad N-1.
func reset_bindings() -> void:
	bind_player(1, [KEYS_LEFT, pad_device(0)])
	bind_player(2, [KEYS_RIGHT, pad_device(1)])


## Binds player `player`'s actions to exactly `devices` (KEYS_LEFT, KEYS_RIGHT, pad_device(id)); [] unbinds them.
func bind_player(player: int, devices: Array[String]) -> void:
	_devices[player] = devices
	var prefix := "p%d_" % player
	for action: String in ACTIONS + PAD_ONLY + [LEAVE]:
		var name := prefix + action
		if InputMap.has_action(name):
			InputMap.action_erase_events(name)
		else:
			InputMap.add_action(name, DEADZONE)
	for device in devices:
		if HALVES.has(device):
			_bind_keys(prefix, HALVES[device])
		elif device.begins_with(PAD_PREFIX):
			_bind_pad(prefix, int(device.trim_prefix(PAD_PREFIX)))
	if player == 1:
		_bind_shared_pad(devices)


## Lets go of every action of player `player`, so a pad that vanished mid-press leaves nothing held.
func release_player(player: int) -> void:
	for action: String in ACTIONS + PAD_ONLY + [LEAVE]:
		Input.action_release("p%d_%s" % [player, action])


## Every action whose keyboard key can be changed. LEAVE is not one: it follows the player's cancel key.
static func rebindable_actions() -> Array[String]:
	var out: Array[String] = []
	for action: String in ACTIONS:
		out.append("p1_" + action)
	out.append_array(_global_actions())
	for action: String in ACTIONS:
		out.append("p2_" + action)
	return out


static func default_keys(action: String) -> Array[int]:
	var keys: Array[int] = []
	if SHARED_KEYS.has(action):
		keys.append(SHARED_KEYS[action])
	elif action.begins_with(HOTBAR_PREFIX):
		keys.append(KEY_MASK_CTRL | (KEY_1 + int(action.trim_prefix(HOTBAR_PREFIX)) - 1))
	else:
		var layout := int(action.substr(1, 1))  # "p2_up" -> 2
		var move := action.substr(3)  # "p2_up" -> "up"
		keys.append(KEYBOARD[layout][move])
		if layout == 1 and move == "use":
			keys.append(KEY_E)  # a second key for using and mining
		elif layout == 1 and move == "undo":
			keys.append(KEY_MASK_CTRL | KEY_Z)  # Ctrl+Z undoes too
	return keys


## The keys `action` has now, the main one first.
static func keys_of(action: String) -> Array[int]:
	var keys: Array[int] = []
	keys.assign(GameSettings.key_bindings.get(action, default_keys(action)))
	return keys


static func key_text(code: int) -> String:
	return OS.get_keycode_string(code)  # e.g. "Ctrl+1"


## The main key of `action` as hints show it, e.g. "PageDown".
static func key_name(action: String) -> String:
	return key_text(keys_of(action)[0])


## `text` with each "{action}" replaced by that action's key now on `player`'s keyboard half, so hints
## follow a rebind: "{load}: load ore" -> "F: load ore". Also takes "{move}" ("WASD"), "{use_keys}" and
## "{undo_keys}" (every key, "Space / E") and "{hotbar}" ("Ctrl+1-5"). No player means player 1.
static func with_keys(text: String, player: Player = null) -> String:
	if not "{" in text:
		return text
	var layout := player.controls_index() if player != null and KEYBOARD.has(player.controls_index()) else 1
	return text.format(_placeholders(layout))


## {placeholder of `with_keys`: key name} for keyboard half `layout`. Hints ask on every frame, so the names are
## kept until a binding changes.
static func _placeholders(layout: int) -> Dictionary:
	var bindings := GameSettings.key_bindings.hash()
	if bindings != _placeholders_for:
		_placeholders_for = bindings
		_placeholders_of.clear()
	if _placeholders_of.has(layout):
		return _placeholders_of[layout]
	var names := {}
	for action: String in ACTIONS:
		names[action] = _hint_key(keys_of("p%d_%s" % [layout, action])[0])
	for action: String in SHARED_KEYS:
		names[action] = _hint_key(keys_of(action)[0])
	for action: String in ["use", "undo"]:
		names[action + "_keys"] = " / ".join(keys_of("p%d_%s" % [layout, action]).map(_hint_key))
	names["move"] = _move_text(layout)
	names["hotbar"] = _hotbar_text()
	_placeholders_of[layout] = names
	return names


static func _hint_key(code: int) -> String:
	var text := key_text(code)
	return "Esc" if text == "Escape" else text


static func _move_text(layout: int) -> String:
	var names: Array[String] = []
	for direction: String in ["up", "left", "down", "right"]:  # this order spells WASD
		names.append(_hint_key(keys_of("p%d_%s" % [layout, direction])[0]))
	if names == ["Up", "Left", "Down", "Right"]:
		return "Arrows"
	var letters := names.all(func(key: String) -> bool: return key.length() == 1)
	return ("" if letters else "/").join(names)


static func _hotbar_text() -> String:
	var names: Array[String] = []
	var untouched := true
	for slot in Player.HOTBAR_SIZE:
		var action := HOTBAR_PREFIX + str(slot + 1)
		names.append(_hint_key(keys_of(action)[0]))
		untouched = untouched and keys_of(action) == default_keys(action)
	return "Ctrl+1-%d" % Player.HOTBAR_SIZE if untouched else " / ".join(names)


## The other actions that already use `code`.
static func conflicts(action: String, code: int) -> Array[String]:
	return rebindable_actions().filter(func(other: String) -> bool: return other != action and code in keys_of(other))


## Makes `code` the only key of `action`. If other actions use `code`, it trades places with the
## action's old main key in all of them, so a swap never creates a new clash.
func rebind(action: String, code: int) -> void:
	var old := keys_of(action)[0]
	if code != old and not conflicts(action, code).is_empty():
		for other: String in rebindable_actions():
			if other != action:
				_store_keys(other, _exchanged(keys_of(other), old, code))
	var only: Array[int] = [code]
	_store_keys(action, only)
	apply_key_bindings()


func reset_key_bindings() -> void:
	GameSettings.key_bindings.clear()
	apply_key_bindings()


## Rebuilds the InputMap after `GameSettings.key_bindings` changed; devices stay with their players.
func apply_key_bindings() -> void:
	for action: String in _global_actions():
		InputMap.action_erase_events(action)
		for code in keys_of(action):
			_add_key(action, code)
	for player: int in _devices:
		bind_player(player, _devices[player])


static func _global_actions() -> Array[String]:
	var out: Array[String] = []
	out.assign(SHARED_KEYS.keys())
	for slot in Player.HOTBAR_SIZE:
		out.append(HOTBAR_PREFIX + str(slot + 1))
	return out


static func _exchanged(keys: Array[int], first: int, second: int) -> Array[int]:
	var out: Array[int] = []
	for code in keys:
		var swapped := second if code == first else (first if code == second else code)
		if not swapped in out:
			out.append(swapped)
	return out


## Stores only keys that differ from the default, so settings.cfg holds the player's changes.
static func _store_keys(action: String, keys: Array[int]) -> void:
	if keys == default_keys(action):
		GameSettings.key_bindings.erase(action)
	else:
		GameSettings.key_bindings[action] = PackedInt32Array(keys)


static func pad_device(id: int) -> String:
	return PAD_PREFIX + str(id)


## The device an event came from (KEYS_LEFT, KEYS_RIGHT or a pad), or "" for a key outside both halves.
static func device_of(event: InputEvent) -> String:
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		return pad_device(event.device)
	if event is InputEventMouse:
		return KEYS_LEFT
	var key := event as InputEventKey
	if key == null:
		return ""
	# Combos first: with J on one half and Ctrl+J on the other, pressing Ctrl+J means the Ctrl+J half.
	for combos: bool in [true, false]:
		for half: String in HALVES:
			for code: int in _half_keys(HALVES[half]):
				if (code & KEY_MODIFIER_MASK != 0) == combos and _presses(key, code):
					return half
	return ""


## True when `event` is someone reaching for a device: a fresh key or button press, or a firm stick tilt.
static func is_wake(event: InputEvent) -> bool:
	if event is InputEventJoypadMotion:
		return absf((event as InputEventJoypadMotion).axis_value) >= AXIS_WAKE
	return event.is_pressed() and not event.is_echo()


## True when `event` presses the join button of `device`: its use key, or A on a pad.
static func is_join_press(event: InputEvent, device: String) -> bool:
	if not event.is_pressed() or event.is_echo():
		return false
	if HALVES.has(device):
		return event is InputEventKey and _presses(event as InputEventKey, keys_of("p%d_use" % HALVES[device])[0])
	return event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == PAD_JOIN


## Lets any pad confirm and go back in the menus. Off in a run, where A and B belong to the players.
static func set_menu_pad(on: bool) -> void:
	for action: String in MENU_PAD_BUTTONS:
		var press := InputEventJoypadButton.new()
		press.device = -1  # every pad
		press.button_index = MENU_PAD_BUTTONS[action]
		if on and not InputMap.action_has_event(action, press):
			InputMap.action_add_event(action, press)
		elif not on and InputMap.action_has_event(action, press):
			InputMap.action_erase_event(action, press)


## What the join toast tells `device` to press ("Enter", "A").
static func join_text(device: String) -> String:
	if HALVES.has(device):
		return key_name("p%d_use" % HALVES[device])
	return PAD_JOIN_TEXT


## Whether `event` is the key `code`. Like the InputMap, extra held modifiers do not matter,
## but the ones in `code` must be held: Shift+Enter presses Enter, plain J does not press Ctrl+J.
static func _presses(event: InputEventKey, code: int) -> bool:
	return event.physical_keycode == (code & KEY_CODE_MASK) \
			and code & KEY_MODIFIER_MASK & ~event.get_modifiers_mask() == 0


## Every key of keyboard layout `layout`, the extra player 1 keys included.
static func _half_keys(layout: int) -> Array:
	var out: Array = []
	for action: String in ACTIONS:
		for code in keys_of("p%d_%s" % [layout, action]):
			out.append(code)
	return out


func _bind_keys(prefix: String, layout: int) -> void:
	for action: String in ACTIONS:
		for code in keys_of("p%d_%s" % [layout, action]):
			_add_key(prefix + action, code)
	_add_key(prefix + LEAVE, keys_of("p%d_cancel" % layout)[0])


func _bind_pad(prefix: String, id: int) -> void:
	for action: String in ACTIONS + PAD_ONLY:
		if action in PAD_AXES:
			var motion := InputEventJoypadMotion.new()
			motion.device = id
			motion.axis = PAD_AXES[action][0]
			motion.axis_value = PAD_AXES[action][1]
			InputMap.action_add_event(prefix + action, motion)
		elif PAD_BUTTONS.has(action):
			_add_button(prefix + action, id, PAD_BUTTONS[action])
		elif PAD_ONLY_BUTTONS.has(action):
			_add_button(prefix + action, id, PAD_ONLY_BUTTONS[action])
	_add_button(prefix + LEAVE, id, PAD_LEAVE)


## Swaps the pad buttons of the shared actions for those of player 1's pads; their keys stay.
func _bind_shared_pad(devices: Array[String]) -> void:
	for action: String in PAD_SHARED_BUTTONS:
		for event in InputMap.action_get_events(action):
			if event is InputEventJoypadButton:
				InputMap.action_erase_event(action, event)
		for device in devices:
			if device.begins_with(PAD_PREFIX):
				_add_button(action, int(device.trim_prefix(PAD_PREFIX)), PAD_SHARED_BUTTONS[action])


func _add_button(action: String, id: int, button: JoyButton) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device = id
	ev.button_index = button
	InputMap.action_add_event(action, ev)


func _add_key(action: String, code: int) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = (code & KEY_CODE_MASK) as Key
	ev.ctrl_pressed = code & KEY_MASK_CTRL != 0
	ev.shift_pressed = code & KEY_MASK_SHIFT != 0
	ev.alt_pressed = code & KEY_MASK_ALT != 0
	InputMap.action_add_event(action, ev)
