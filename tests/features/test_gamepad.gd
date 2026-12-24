extends "res://tests/test_base.gd"
## Gamepad play and the controls docs (#302). Every input here is a synthetic pad event.

const PAD := 0  # player 1's pad
const HOLD_FRAMES := 240  # 4 s at 60 fps, more than one hit on any starting deposit
const BUTTON_NAMES := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_BACK: "Back",
	JOY_BUTTON_LEFT_STICK: "Left stick click", JOY_BUTTON_RIGHT_STICK: "Right stick click",
	JOY_BUTTON_DPAD_UP: "D-pad up", JOY_BUTTON_DPAD_DOWN: "D-pad down",
	JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_RIGHT: "D-pad right",
}


func run() -> bool:
	await _test_gamepad_run()
	await _test_pause_menu_pad()
	_test_controls_docs()
	return true


func _test_gamepad_run() -> void:
	print("Gamepad (#302)")
	var main := await _fresh_run()
	var world: World = main.get_node("Logic").find_children("*", "World", true, false)[0]
	var p: Player = main.get_node("Logic/Objects/Player1")
	var hud: Node = main.hud
	GameClock.set_speed_index(1)
	_give_player_1_the_pad(main)

	var from := p.global_position
	await _tilt(JOY_AXIS_LEFT_X, -1.0, 30)
	var walked := p.global_position.x < from.x - float(World.TILE) * 0.5

	var ore := _ore_with_room(world)
	p.global_position = world.center_of(ore + Vector2i.LEFT)
	p.velocity = Vector2.ZERO
	var item: String = Items.DEPOSITS[world.deposit_at(ore).type].item
	var had := p.inventory.count(item)
	await _tilt(JOY_AXIS_RIGHT_X, 1.0, 2)  # aim at the ore without walking into it
	var aimed := p.target_cell == ore
	await _press(JOY_BUTTON_A, HOLD_FRAMES)
	var mined := p.inventory.count(item) > had

	var site := _find_block(world, world.cell_of(p.global_position), 3, 3)
	p.global_position = world.center_of(site + Vector2i(0, 1))
	p.velocity = Vector2.ZERO
	world.note_item("iron_plate")  # unlocks a few more cards to step through
	await _press(JOY_BUTTON_Y)
	await _press(JOY_BUTTON_A)
	var picked := p.placing_id
	await _press(JOY_BUTTON_RIGHT_SHOULDER)
	var stepped := p.placing_id != picked
	await _press(JOY_BUTTON_LEFT_SHOULDER)
	stepped = stepped and p.placing_id == picked
	for i in p.menu.card_ids().size():  # a crate goes anywhere on open ground
		if p.placing_id == "crate":
			break
		await _press(JOY_BUTTON_RIGHT_SHOULDER)
	for cost_item: String in Buildings.def("crate").cost:
		p.inventory.add(cost_item, Buildings.def("crate").cost[cost_item])
	await _tilt(JOY_AXIS_RIGHT_X, 1.0, 2)
	var buildings := world.buildings.size()
	await _press(JOY_BUTTON_A)
	var placed := world.buildings.size() > buildings
	await _press(JOY_BUTTON_B)  # back to the build bar
	await _press(JOY_BUTTON_B)
	var left_build := p.build_state == Player.BuildState.NONE

	await _press(JOY_BUTTON_DPAD_LEFT)
	var log_opened := p.log_open
	await _press(JOY_BUTTON_B)
	var log_closed: bool = not p.log_open and not main.pause_menu.is_open
	await _press(JOY_BUTTON_DPAD_UP)
	var map_opened: bool = hud.world_map.is_open
	await _press(JOY_BUTTON_B)
	var map_closed: bool = not hud.world_map.is_open and not main.pause_menu.is_open

	var steps := {"walk": walked, "aim": aimed, "mine": mined, "bumpers": stepped, "place": placed,
		"cancel build": left_build, "open log": log_opened, "cancel log": log_closed,
		"open map": map_opened, "cancel map": map_closed}
	var failed := steps.keys().filter(func(step: String) -> bool: return not steps[step])
	check(failed.is_empty(), "a scripted gamepad run walks, aims, mines, places, steps buildings with the bumpers, opens the log and map and cancels (failed=%s)" % [failed])
	main.queue_free()
	await get_tree().process_frame


## #699: the pause menu's pages with A and B only, and the run keeps those buttons once it is closed.
func _test_pause_menu_pad() -> void:
	print("Pause menu with a gamepad (#699)")
	var main := await _fresh_run()
	var menu: PauseMenu = main.pause_menu
	_give_player_1_the_pad(main)
	await _press(JOY_BUTTON_B)
	var opened := menu.is_open
	await _press(JOY_BUTTON_DPAD_DOWN)  # RESUME -> SAVE GAME
	await _press(JOY_BUTTON_A)
	var picked := menu._page == "save"
	await _press(JOY_BUTTON_B)
	var back := menu.is_open and menu._page == "main"
	await _press(JOY_BUTTON_A)  # RESUME has the focus again
	var resumed := not menu.is_open
	var released := not _any_pad_has("ui_accept") and not _any_pad_has("ui_cancel")
	var steps := {"open": opened, "select": picked, "back": back, "resume": resumed, "release": released}
	var failed := steps.keys().filter(func(step: String) -> bool: return not steps[step])
	check(failed.is_empty(), "the pause menu is usable with a gamepad: A selects, B goes back (failed=%s)" % [failed])
	main.queue_free()
	await get_tree().process_frame


## As if the pad was plugged in before the run (headless runs have no real pads): player 1 keeps it.
func _give_player_1_the_pad(main: Node) -> void:
	main.coop.pads.assign([PAD])
	main.coop.devices.erase(1)
	main.coop.adopt(main.get_node("Logic/Objects/Player1"))


func _any_pad_has(action: String) -> bool:
	return InputMap.action_get_events(action).any(func(e: InputEvent) -> bool: return e is InputEventJoypadButton)


## A mineable deposit with a free walkable cell to its left.
func _ore_with_room(world: World) -> Vector2i:
	for cell: Vector2i in world.gen.deposits:
		var beside := cell + Vector2i.LEFT
		if not Items.is_tree(world.gen.deposits[cell].type) and world.gen.is_walkable(beside) \
				and not world.gen.deposits.has(beside) and world.building_at(beside) == null:
			return cell
	return Vector2i(-1, -1)


func _test_controls_docs() -> void:
	var readme := FileAccess.get_file_as_string("res://README.md")
	var controls := readme.get_slice("## Controls", 1).get_slice("\n## ", 0)
	var layout := controls.get_slice("### Gamepad layout", 1)
	var missing: Array[String] = []
	var buttons: Array = InputSetup.PAD_BUTTONS.values() + InputSetup.PAD_ONLY_BUTTONS.values() \
			+ InputSetup.PAD_SHARED_BUTTONS.values() + [InputSetup.PAD_LEAVE]
	for button: int in buttons:
		if not _has_word(layout, BUTTON_NAMES[button]):
			missing.append(BUTTON_NAMES[button])
	for name: String in ["Left stick", "Right stick", "Left trigger", "Right trigger"]:
		if not _has_word(layout, name):
			missing.append(name)
	for action: String in InputSetup.SHARED_KEYS:
		var key := InputSetup.key_text(InputSetup.SHARED_KEYS[action])
		if not _has_word(controls, key):
			missing.append("%s (%s)" % [key, action])
	check(missing.is_empty(), "README lists the gamepad layout and the default shared keys (missing=%s)" % [missing])


func _has_word(text: String, word: String) -> bool:
	# A "+" in a chord such as "Ctrl+V" is a regex quantifier unless escaped.
	var pattern := RegEx.create_from_string("\\b%s\\b" % word.replace("+", "\\+"))
	return pattern.search(text) != null


func _tilt(axis: JoyAxis, value: float, frames: int) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = PAD
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)
	await _frames(frames)
	event = event.duplicate()
	event.axis_value = 0.0
	Input.parse_input_event(event)
	await _frames(2)


func _press(button: JoyButton, frames := 2) -> void:
	var event := InputEventJoypadButton.new()
	event.device = PAD
	event.button_index = button
	event.pressed = true
	Input.parse_input_event(event)
	await _frames(frames)
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	await _frames(2)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
