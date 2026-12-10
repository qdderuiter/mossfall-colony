extends Node
## Registers input actions per player in code, so each player has its own
## prefix ("p1_", "p2_") and co-op can be added without touching player code.

const ACTIONS := ["up", "down", "left", "right", "use"]

const KEYBOARD := {
	1: {"up": KEY_W, "down": KEY_S, "left": KEY_A, "right": KEY_D, "use": KEY_SPACE},
	2: {"up": KEY_UP, "down": KEY_DOWN, "left": KEY_LEFT, "right": KEY_RIGHT, "use": KEY_ENTER},
}

## Player N uses gamepad device N-1 when one is connected.
const PAD_AXES := {
	"up": [JOY_AXIS_LEFT_Y, -1.0], "down": [JOY_AXIS_LEFT_Y, 1.0],
	"left": [JOY_AXIS_LEFT_X, -1.0], "right": [JOY_AXIS_LEFT_X, 1.0],
}


func _ready() -> void:
	for player in KEYBOARD.keys():
		_register_player(player)
	# Second key for using/mining for player 1.
	_add_key("p1_use", KEY_E)


func _register_player(player: int) -> void:
	var prefix := "p%d_" % player
	for action in ACTIONS:
		var name: String = prefix + action
		if not InputMap.has_action(name):
			InputMap.add_action(name, 0.25)
		_add_key(name, KEYBOARD[player][action])
		if action in PAD_AXES:
			var motion := InputEventJoypadMotion.new()
			motion.device = player - 1
			motion.axis = PAD_AXES[action][0]
			motion.axis_value = PAD_AXES[action][1]
			InputMap.action_add_event(name, motion)
		else:
			var button := InputEventJoypadButton.new()
			button.device = player - 1
			button.button_index = JOY_BUTTON_A
			InputMap.action_add_event(name, button)


func _add_key(action: String, key: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = key
	InputMap.action_add_event(action, ev)
