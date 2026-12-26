extends "res://tests/test_base.gd"
## Confirm before removing (#743). The keys, the mouse and the pad are all real input events.

const PAD := 0  # player 1's pad
const PRESS_FRAMES := 2


func run() -> bool:
	await _test_remove_confirm()
	return true


func _test_remove_confirm() -> void:
	print("Confirm before removing (#743)")
	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var dialog: RemoveDialog = main.hud.find_child("RemoveDialog1", true, false)
	GameClock.set_speed_index(1)
	GameSettings.confirm_remove = true
	var site := _find_block(world, world.cell_of(p.global_position), 3, 3) + Vector2i(1, 1)
	var cell := site + Vector2i.RIGHT
	p.global_position = world.center_of(site)
	p.facing = Vector2.RIGHT
	await _frames(PRESS_FRAMES)
	var cost := int(Buildings.def("crate").cost.regolith)
	var question := "Are you sure you want to delete %s?" % Buildings.def("crate").name
	p.inventory.clear()
	world.place_building("crate", cell)
	var bad: Array[String] = []

	# Keyboard: X asks, Esc keeps, X again keeps, Space removes and refunds.
	await _key("p1_demolish")
	_expect(bad, "key asks", world.building_at(cell) != null and dialog.visible and dialog.title.text == question)
	await _key("p1_cancel")
	_expect(bad, "Esc keeps", world.building_at(cell) != null and not dialog.visible and p.inventory.count("regolith") == 0)
	await _key("p1_demolish")
	await _key("p1_demolish")
	_expect(bad, "a second X keeps", world.building_at(cell) != null and not dialog.visible)
	await _key("p1_demolish")
	await _key("p1_use")
	_expect(bad, "Space removes", world.building_at(cell) == null and not dialog.visible and p.inventory.count("regolith") == cost)

	# Mouse: remove key on the mouse cursor while placing, then the dialog's buttons; a world click places nothing.
	p.inventory.clear()
	p.inventory.add("regolith", cost)
	var aimed := site + Vector2i.DOWN
	world.place_building("crate", aimed)
	p.start_placing("crate")
	await _remove_at_mouse(p, aimed)
	_expect(bad, "mouse cursor asks", world.building_at(aimed) != null and dialog.visible)
	var buildings := world.buildings.size()
	await _mouse_press(Vector2(5, 5), MOUSE_BUTTON_LEFT)
	_expect(bad, "a world click places nothing", world.buildings.size() == buildings and dialog.visible)
	await _mouse_press(dialog.cancel_button.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	_expect(bad, "Cancel button keeps", world.building_at(aimed) != null and not dialog.visible and p.build_state == Player.BuildState.PLACING)
	await _remove_at_mouse(p, aimed)
	await _mouse_press(Vector2(5, 5), MOUSE_BUTTON_RIGHT)
	_expect(bad, "right click keeps", world.building_at(aimed) != null and not dialog.visible and p.build_state == Player.BuildState.PLACING)
	await _remove_at_mouse(p, aimed)
	await _mouse_press(dialog.delete_button.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	_expect(bad, "Delete button removes", world.building_at(aimed) == null and p.inventory.count("regolith") == 2 * cost)
	p.close_build()

	# Gamepad: X asks, B keeps, A removes.
	main.coop.pads.assign([PAD])  # as if plugged in before the run: player 1 keeps it
	main.coop.devices.erase(1)
	main.coop.adopt(p)
	p.inventory.clear()
	world.place_building("crate", cell)
	p.facing = Vector2.RIGHT
	await _pad(JOY_BUTTON_X)
	_expect(bad, "pad X asks", world.building_at(cell) != null and dialog.visible)
	await _pad(JOY_BUTTON_B)
	_expect(bad, "pad B keeps", world.building_at(cell) != null and not dialog.visible and p.inventory.count("regolith") == 0)
	await _pad(JOY_BUTTON_X)
	await _pad(JOY_BUTTON_A)
	_expect(bad, "pad A removes", world.building_at(cell) == null and p.inventory.count("regolith") == cost)

	# Saplings ask too.
	world.forestry.plant(cell)
	await _key("p1_demolish")
	_expect(bad, "sapling asks", world.forestry.saplings.has(cell) and dialog.title.text == "Are you sure you want to delete Sapling?")
	await _key("p1_use")
	_expect(bad, "sapling dug up", not world.forestry.saplings.has(cell) and p.inventory.count(Forestry.SAPLING_ITEM) == 1)
	check(bad.is_empty(), "removing asks by name; confirm removes and refunds, cancel changes nothing, by keyboard, mouse and pad (failed: %s)" % [bad])

	# The toggle in Settings, saved to disk.
	bad.clear()
	var box := VBoxContainer.new()
	add_child(box)
	var panel := SettingsPanel.build_into(box, func() -> void: pass, func(_tab: int) -> void: pass)
	var toggle: CheckButton = null
	for cb: CheckButton in box.find_children("*", "CheckButton", true, false):
		if cb.text == "CONFIRM BEFORE REMOVING":
			toggle = cb
	_expect(bad, "on by default in Settings", toggle != null and toggle.button_pressed)
	if toggle != null:
		toggle.button_pressed = false
	var saved := ConfigFile.new()
	saved.load(GameSettings.path)
	_expect(bad, "off is written", saved.get_value("game", "confirm_remove", true) == false)
	GameSettings.confirm_remove = true
	GameSettings.load_and_apply()
	_expect(bad, "off is read back", not GameSettings.confirm_remove)
	world.place_building("crate", cell)
	p.facing = Vector2.RIGHT
	await _key("p1_demolish")
	_expect(bad, "removal is immediate", world.building_at(cell) == null and not dialog.visible)
	check(bad.is_empty(), "with the toggle off removal is immediate, and the toggle is saved (failed: %s)" % [bad])

	GameSettings.confirm_remove = true
	GameSettings.save()
	panel = null
	box.queue_free()
	main.queue_free()
	await get_tree().process_frame


func _expect(bad: Array[String], what: String, ok: bool) -> void:
	if not ok:
		bad.append(what)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
	await get_tree().process_frame  # the dialog follows the player in _process


func _key(action: String) -> void:
	Input.action_press(action)
	await _frames(PRESS_FRAMES)
	Input.action_release(action)
	await _frames(PRESS_FRAMES)


## The remove key with the mouse resting on `cell`: headless runs have no pointer, so the frame is injected.
func _remove_at_mouse(p: Player, cell: Vector2i) -> void:
	var frame := PlayerInput.new()
	frame.cursor_cell = cell
	frame.pressed.append("demolish")
	p.inject_input(frame)
	await _frames(PRESS_FRAMES)


func _mouse_press(at: Vector2, button: MouseButton) -> void:
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.pressed = down
		event.position = at
		event.global_position = at
		get_viewport().push_input(event, true)
		await _frames(PRESS_FRAMES)


func _pad(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = PAD
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
		await _frames(PRESS_FRAMES)
