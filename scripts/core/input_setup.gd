extends Node
## Registers input actions per player in code, so each player has its own
## prefix ("p1_", "p2_") and co-op can be added without touching player code.
## A player's actions are bound to whole devices (a keyboard half or one gamepad), so a device
## drives exactly one player; `bind_player` moves a device when someone joins (see Coop).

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
	"cancel": JOY_BUTTON_B, "scan": JOY_BUTTON_DPAD_UP,
}

const PAD_AXES := {
	"up": [JOY_AXIS_LEFT_Y, -1.0], "down": [JOY_AXIS_LEFT_Y, 1.0],
	"left": [JOY_AXIS_LEFT_X, -1.0], "right": [JOY_AXIS_LEFT_X, 1.0],
}

const DEADZONE := 0.25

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
const AXIS_WAKE := 0.5  # stick tilt that counts as someone picking up an unused pad


func _ready() -> void:
	add_child(FpsCounter.new())  # here because this autoload outlives every scene
	DevChat.attach(self)  # debug builds with user://dev_chat.cfg only
	reset_bindings()
	for slot in Player.HOTBAR_SIZE:  # Ctrl+1..5: player 1's quick-build hotbar
		var action := "hotbar_%d" % (slot + 1)
		InputMap.add_action(action)
		var ctrl_digit := InputEventKey.new()
		ctrl_digit.physical_keycode = (KEY_1 + slot) as Key
		ctrl_digit.ctrl_pressed = true
		InputMap.action_add_event(action, ctrl_digit)
	# Shared pause, overlay, and camera keys.
	for a in ["game_pause", "toggle_help", "toggle_zones", "toggle_names", "toggle_log", "toggle_stats", "toggle_recipe_book", "toggle_world_map", "quick_save", "quick_load", "camera_rotate_left", "camera_rotate_right"]:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
	_add_key("game_pause", KEY_P)
	_add_key("toggle_help", KEY_H)
	_add_key("toggle_zones", KEY_Z)
	_add_key("toggle_names", KEY_N)
	_add_key("toggle_log", KEY_L)
	_add_key("toggle_stats", KEY_G)
	_add_key("toggle_recipe_book", KEY_K)
	_add_key("toggle_world_map", KEY_M)
	_add_key("quick_save", KEY_F5)
	_add_key("quick_load", KEY_F9)
	_add_key("camera_rotate_left", KEY_Q)
	_add_key("camera_rotate_right", KEY_E)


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
	var prefix := "p%d_" % player
	for action: String in ACTIONS + [LEAVE]:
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


## Lets go of every action of player `player`, so a pad that vanished mid-press leaves nothing held.
func release_player(player: int) -> void:
	for action: String in ACTIONS + [LEAVE]:
		Input.action_release("p%d_%s" % [player, action])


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
	for half: String in HALVES:
		if _half_keys(HALVES[half]).has(key.physical_keycode):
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
		return event is InputEventKey and (event as InputEventKey).physical_keycode == KEYBOARD[HALVES[device]].use
	return event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == PAD_JOIN


## What the join toast tells `device` to press ("Enter", "A").
static func join_text(device: String) -> String:
	if HALVES.has(device):
		return OS.get_keycode_string(KEYBOARD[HALVES[device]].use)
	return PAD_JOIN_TEXT


## Every key of keyboard layout `layout`, the extra player 1 keys included.
static func _half_keys(layout: int) -> Array:
	var keys: Array = KEYBOARD[layout].values()
	if layout == 1:
		keys.append(KEY_E)  # E also uses
	return keys


func _bind_keys(prefix: String, layout: int) -> void:
	var keys: Dictionary = KEYBOARD[layout]
	for action: String in ACTIONS:
		_add_key(prefix + action, keys[action])
	_add_key(prefix + LEAVE, keys.cancel)
	if layout == 1:
		_add_key(prefix + "use", KEY_E)  # a second key for using and mining
		var ctrl_z := InputEventKey.new()  # Ctrl+Z undoes too
		ctrl_z.physical_keycode = KEY_Z
		ctrl_z.ctrl_pressed = true
		InputMap.action_add_event(prefix + "undo", ctrl_z)


func _bind_pad(prefix: String, id: int) -> void:
	for action: String in ACTIONS:
		if action in PAD_AXES:
			var motion := InputEventJoypadMotion.new()
			motion.device = id
			motion.axis = PAD_AXES[action][0]
			motion.axis_value = PAD_AXES[action][1]
			InputMap.action_add_event(prefix + action, motion)
		elif PAD_BUTTONS.has(action):
			_add_button(prefix + action, id, PAD_BUTTONS[action])
	_add_button(prefix + LEAVE, id, PAD_LEAVE)


func _add_button(action: String, id: int, button: JoyButton) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device = id
	ev.button_index = button
	InputMap.action_add_event(action, ev)


func _add_key(action: String, key: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = key
	InputMap.action_add_event(action, ev)
