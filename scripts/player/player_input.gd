class_name PlayerInput
extends RefCounted
## A single player's controls, sampled in map space for one physics tick.

const ACTIONS := ["left", "right", "up", "down", "slow", "cancel", "next", "prev", "use", "load", "fish", "demolish", "build", "undo", "scan", "quick_stack", "rotate", "item_next", "item_prev", "name", "copy", "scan_ore"]
const NO_CELL := Vector2i(-1, -1)

var direction := Vector2.ZERO
var aim := Vector2.ZERO  # right stick tilt in map space
var held: Array[String] = []
var pressed: Array[String] = []
var shift := false
var mouse_left := false
var mouse_moved := false
var mouse_left_pressed := false
var mouse_left_released := false
var mouse_right_pressed := false
var mouse_middle_pressed := false
var pointer := Vector2.ZERO  # where the mouse is on screen, for the player who has it
var cursor_cell := NO_CELL


## `keys` as one number for a network message: bit i stands for ACTIONS[i].
static func to_bits(keys: Array) -> int:
	var bits := 0
	for i in ACTIONS.size():
		if keys.has(ACTIONS[i]):
			bits |= 1 << i
	return bits


## The keys in `bits` that `allowed` lists too.
static func from_bits(bits: int, allowed: Array[String]) -> Array[String]:
	return allowed.filter(func(key: String) -> bool: return bits & (1 << ACTIONS.find(key)) != 0)


## Reads the local device once; remote frames can provide the same data directly.
static func capture(player: Player, prefix: String, mouse_active: bool) -> PlayerInput:
	var frame := PlayerInput.new()
	frame.direction = Input.get_vector(prefix + "left", prefix + "right", prefix + "up", prefix + "down")
	frame.aim = Input.get_vector(prefix + "aim_left", prefix + "aim_right", prefix + "aim_up", prefix + "aim_down")
	var cam := player.get_viewport().get_camera_3d()
	var rig := cam as CameraRig
	if rig != null:
		frame.direction = rig.map_move_input(frame.direction)
		frame.aim = rig.map_move_input(frame.aim)
	for action: String in ACTIONS:
		if Input.is_action_pressed(prefix + action):
			frame.held.append(action)
		if Input.is_action_just_pressed(prefix + action):
			frame.pressed.append(action)
	frame.shift = Input.is_key_pressed(KEY_SHIFT)
	frame.mouse_left = player.controls_index() == 1 and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if player.controls_index() == 1:
		frame.pointer = player.get_viewport().get_mouse_position()
	if player.controls_index() == 1 and mouse_active and cam != null and player.world != null:
		frame.cursor_cell = CameraRig.mouse_cell(cam, player.world, player.get_viewport().get_mouse_position(), player.global_position)
	return frame


## Samples a mouse or action event at the time it arrives, before the next physics tick.
static func capture_event(player: Player, prefix: String, event: InputEvent) -> PlayerInput:
	var frame := capture(player, prefix, true)
	frame.pressed.clear()
	for action: String in ACTIONS:
		if event.is_action_pressed(prefix + action):
			frame.pressed.append(action)
	if player.controls_index() == 1:
		if event.is_action_pressed("toggle_log"):
			frame.pressed.append("toggle_log")
		if event.is_action_pressed("paste_layout"):
			frame.pressed.append("paste_layout")
		for i in Player.HOTBAR_SIZE:
			var action := "hotbar_%d" % (i + 1)
			if event.is_action_pressed(action, false, true):  # exact: Ctrl+1 sets the game speed, not slot 1
				frame.pressed.append(action)
	var cam := player.get_viewport().get_camera_3d()
	if event is InputEventMouse and player.controls_index() == 1 and cam != null and player.world != null:
		# the event's own position: where the click happened, not where the pointer is by now
		frame.cursor_cell = CameraRig.mouse_cell(cam, player.world, event.position, player.global_position)
	if event is InputEventMouseMotion:
		frame.mouse_moved = true
	elif event is InputEventMouseButton:
		frame.shift = frame.shift or event.shift_pressed
		frame.mouse_left_pressed = event.button_index == MOUSE_BUTTON_LEFT and event.pressed
		frame.mouse_left_released = event.button_index == MOUSE_BUTTON_LEFT and not event.pressed
		frame.mouse_right_pressed = event.button_index == MOUSE_BUTTON_RIGHT and event.pressed
		frame.mouse_middle_pressed = event.button_index == MOUSE_BUTTON_MIDDLE and event.pressed
	return frame
