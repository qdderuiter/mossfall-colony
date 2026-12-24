class_name ControlHints
## Names player 1's controls for the device in use: the bound keys, or the bound buttons of a gamepad. For texts
## that teach the controls; hints for people who play already come from InputSetup.with_keys.

const BUTTON_NAMES := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_BACK: "Back", JOY_BUTTON_START: "Start",
	JOY_BUTTON_LEFT_STICK: "Left stick click", JOY_BUTTON_RIGHT_STICK: "Right stick click",
	JOY_BUTTON_DPAD_UP: "D-pad up", JOY_BUTTON_DPAD_DOWN: "D-pad down",
	JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_RIGHT: "D-pad right",
}
const AXIS_NAMES := {
	JOY_AXIS_LEFT_X: "Left stick", JOY_AXIS_LEFT_Y: "Left stick",
	JOY_AXIS_RIGHT_X: "Right stick", JOY_AXIS_RIGHT_Y: "Right stick",
	JOY_AXIS_TRIGGER_LEFT: "Left trigger", JOY_AXIS_TRIGGER_RIGHT: "Right trigger",
}

static var pad_in_use := false  # the last press came from a gamepad; kept from the menus into the run


## Remembers which device `event` came from. Drift of a resting stick does not count.
static func note(event: InputEvent) -> void:
	if not InputSetup.is_wake(event):
		return
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		pad_in_use = true
	elif event is InputEventKey or event is InputEventMouseButton:
		pad_in_use = false


## Do texts name gamepad buttons now? Only while a gamepad is connected: Coop binds player 1 to connected pads
## alone, and lets go of one that is unplugged. Then the texts are back to the keys at once.
static func names_pad() -> bool:
	return pad_in_use and _pad_name("p1_use") != ""


## `text` with each "{action}" and "{move}" replaced by the control on the device in use.
static func fill(text: String) -> String:
	if not names_pad():
		return InputSetup.with_keys(text)
	var names := {"move": "the " + _pad_name("p1_up").to_lower()}  # "the left stick", which holds all four directions
	for action: String in InputSetup.ACTIONS:
		names[action] = _pad_name("p1_" + action)
	return text.format(names)


## Read from the InputMap, so it is what the pad really does now. "" when no pad control has the action.
static func _pad_name(action: String) -> String:
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton:
			var button := (event as InputEventJoypadButton).button_index
			return BUTTON_NAMES.get(button, "Button %d" % button)
		if event is InputEventJoypadMotion:
			var axis := (event as InputEventJoypadMotion).axis
			return AXIS_NAMES.get(axis, "Axis %d" % axis)
	return ""
