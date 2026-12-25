extends "res://tests/features/test_net_session.gd"
## Colony charter (#936), one test per acceptance bullet. The co-op one hosts and tests/net_client.gd shows it.

const FRAMES := 30  # past the dialog's look for a habitat
const ROW := "CardCharter"
const CLICK_WAIT_MS := 1000  # well past the dialog's guard on its options


func _run_tests() -> bool:
	await _test_charter_choice()
	await _test_charter_rows()
	await _test_charter_second_click()
	await _test_charter_kept()
	await _test_charter_coop()
	return true


## The first standing habitat opens a choice of three, with plain numbers, and it says the choice is permanent.
func _test_charter_choice() -> void:
	print("Colony charter (#936): the choice")
	var main := await _fresh_run()
	var world: World = main.world
	world.charter.deferred = false  # _fresh_run puts the choice off for other tests
	var dialog := CharterDialog.of(main.hud)
	var charter := world.charter
	await _frames(FRAMES)
	var closed_without_home := not dialog.visible
	GameClock.set_speed_index(1)
	world.place_building("habitat", _spot_near(world, "habitat", world.gen.spawn_cell))
	await _frames(FRAMES)
	var opened := dialog.visible and GameSession.menu_open and GameClock.speed_index == 0
	var texts: Array = dialog.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)

	# Mouse, keyboard and gamepad each pick one; "Decide later" has the focus, so a repeated key takes nothing.
	await _press_key(KEY_ENTER)
	var later := not dialog.visible and charter.id == "" and GameClock.speed_index == 1
	await _ask_again(dialog)
	await _outlast_click_guard()
	_click((dialog.buttons[Charter.SURVEY] as Control).get_global_rect().get_center())
	await _frames(2)
	var by_mouse := charter.id
	charter.from_save("")
	await _frames(FRAMES)
	await _press_key(KEY_DOWN)
	await _press_key(KEY_ENTER)
	var by_keys := charter.id
	charter.from_save("")
	await _frames(FRAMES)
	await _press_pad(JOY_BUTTON_DPAD_DOWN)
	await _press_pad(JOY_BUTTON_DPAD_DOWN)
	await _press_pad(JOY_BUTTON_A)
	var by_pad := charter.id
	charter.from_save("")
	await _frames(FRAMES)
	Input.joy_connection_changed.emit(0, true)  # a plugged in pad: its B is player 1's cancel
	await _press_pad(JOY_BUTTON_B)
	var pad_later: bool = not dialog.visible and charter.id == "" and not main.pause_menu.is_open

	var faster := _faster_by_charter(main)
	check(closed_without_home and opened and dialog.buttons.keys() == [Charter.WORKSHOP, Charter.GARDEN, Charter.SURVEY]
		and texts.any(func(t: String) -> bool: return "permanent" in t)
		and later and by_mouse == Charter.SURVEY and by_keys == Charter.WORKSHOP and by_pad == Charter.GARDEN and pad_later
		and str(faster) == str({Charter.WORKSHOP: {"smelter": 1.1, "fabricator": 1.1},
			Charter.GARDEN: {"grow_dome": 1.15, "garden_plot": 1.15}, Charter.SURVEY: {"walk": 1.1, "rover": 1.1}}),
		"the first habitat opens a permanent choice of three with their bonuses, by mouse %s, keys %s and pad %s, and each speeds up only its own: %s"
		% [by_mouse, by_keys, by_pad, faster])
	main.queue_free()
	await get_tree().process_frame


## #1164: each option is one full-width row that says what it gives, "Decide later" is quiet at the bottom right, and
## the focus still starts there.
func _test_charter_rows() -> void:
	print("Colony charter (#1164): rows you can press")
	var main := await _fresh_run()
	var world: World = main.world
	world.charter.deferred = false
	var dialog := CharterDialog.of(main.hud)
	world.place_building("habitat", _spot_near(world, "habitat", world.gen.spawn_cell))
	await _frames(FRAMES)
	var later: Button = dialog.later_button
	var start := get_viewport().gui_get_focus_owner() == later
	var width := dialog.size.x - UiSpace.L * 2  # the title may make the panel wider than WIDTH
	var later_at := later.get_global_rect()
	var content := dialog.get_global_rect().grow(-UiSpace.L)
	var quiet := later.theme_type_variation == MenuTheme.QUIET_BUTTON and later.size.y == UiSpace.CONTROL_H \
		and later.size.x < width * 0.5 and later_at.end.is_equal_approx(content.end)
	var rows: Array = []
	var clicked: Array = []
	await _outlast_click_guard()
	for id: String in Charter.CHOICES:
		var row: Button = dialog.buttons[id]
		var rect := row.get_global_rect()
		var words: Array = row.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
		rows.append([is_equal_approx(rect.size.x, width), words])
		# The corners and the middle: over the badge, the words, the bonus and the empty padding.
		for at: Vector2 in [Vector2(0.01, 0.05), Vector2(0.5, 0.5), Vector2(0.99, 0.95)]:
			world.charter.from_save("")
			await _frames(FRAMES)
			await _outlast_click_guard()
			_click(row.get_global_rect().position + row.size * at)
			await _frames(2)
			clicked.append(world.charter.id == id)
	check(clicked.size() == 9 and clicked.all(func(c: bool) -> bool: return c)
		and rows.all(func(r: Array) -> bool: return r[0]),
		"each charter is one full-width row and a click anywhere in it chooses that charter (%s)" % [clicked])
	check(str(rows.map(func(r: Array) -> Array: return r[1])) == str([
		["Workshop", "Smelters and fabricators", "+10%"], ["Garden", "Grow domes and garden plots", "+15%"],
		["Survey", "Walking and the rover", "+10%"]]),
		"each row shows the name, what it affects and the percentage (%s)" % [rows])
	check(quiet, "Decide later is a quiet button at the bottom right (%s in %s)" % [later_at, content])

	world.charter.from_save("")
	await _frames(FRAMES)
	start = start and get_viewport().gui_get_focus_owner() == later
	var order: Array = dialog.buttons.values() + [later]
	var reached: Array = []
	for press: Callable in [_press_key.bind(KEY_DOWN), _press_pad.bind(JOY_BUTTON_DPAD_DOWN),
			_press_key.bind(KEY_UP), _press_pad.bind(JOY_BUTTON_DPAD_UP)]:
		later.grab_focus()
		var seen: Array = []
		for i in order.size():
			await press.call()
			seen.append(order.find(get_viewport().gui_get_focus_owner()))
		reached.append(seen)
	check(start and str(reached) == str([[0, 1, 2, 3], [0, 1, 2, 3], [2, 1, 0, 3], [2, 1, 0, 3]]),
		"the focus starts on Decide later and arrows and D-pad move through all four buttons (%s)" % [reached])
	dialog.close()
	main.queue_free()
	await get_tree().process_frame


## The click after the one that placed the habitat must not pick a charter, nor a click as the dialog appears.
func _test_charter_second_click() -> void:
	print("Colony charter (#936): a second click")
	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.coop.player(1)
	var dialog := CharterDialog.of(main.hud)
	world.charter.deferred = false
	var first := world.place_building("habitat", _spot_near(world, "habitat", world.gen.spawn_cell))
	await _frames(FRAMES)
	var options: Array = dialog.buttons.values().map(func(b: Button) -> Rect2: return b.get_global_rect())
	dialog.close()
	world.remove_building(first.cell)
	world.charter.deferred = false
	await _frames(FRAMES)
	GameClock.set_speed_index(1)
	world.note_item("frame")  # unlocks the habitat
	for item: String in Buildings.cost_of("habitat"):
		p.inventory.add(item, Buildings.cost_of("habitat")[item])
	p.start_placing("habitat", false)
	var at := _placeable_point(world, p, options)
	_click(at)
	await _frames(FRAMES)
	var placed := world.charter.has_home() and p.build_state == Player.BuildState.PLACING
	_click(at)
	await _frames(FRAMES)
	var kept := world.charter.id == "" and not dialog.visible

	await _press_key(KEY_ESCAPE)
	for i in 600:
		if dialog.visible:
			break
		await get_tree().process_frame
	var opened := dialog.visible
	var option: Vector2 = (dialog.buttons[Charter.SURVEY] as Control).get_global_rect().get_center()
	_click(option)
	await _frames(2)
	var guarded := dialog.visible and world.charter.id == ""
	await _outlast_click_guard()
	_click(option)
	await _frames(2)
	check(placed and kept and opened and guarded and world.charter.id == Charter.SURVEY,
		"a second click after placing the habitat picks no charter: placed %s, kept %s, opened %s, guarded %s"
		% [placed, kept, opened, guarded])
	main.queue_free()
	await get_tree().process_frame


## A screen point inside one of `rects` where a click places the habitat `p` is placing.
func _placeable_point(world: World, p: Player, rects: Array) -> Vector2:
	var camera := get_viewport().get_camera_3d()
	for rect: Rect2 in rects:
		for i in 10:
			var at := rect.position + rect.size * Vector2((i + 0.5) / 10.0, 0.5)
			p.cursor_cell = CameraRig.mouse_cell(camera, world, at, p.global_position)
			if world.placement_error("habitat", p.ghost_anchor(), 0) == "":
				return at
	return Vector2.INF


func _outlast_click_guard() -> void:
	var until := Time.get_ticks_msec() + CLICK_WAIT_MS
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame


## The charter is saved, shown on the pause menu and cannot be changed; an old save is asked and may answer later.
func _test_charter_kept() -> void:
	print("Colony charter (#936): saved and kept")
	var main := await _fresh_run()
	var world: World = main.world
	world.charter.deferred = false
	var dialog := CharterDialog.of(main.hud)
	world.place_building("habitat", _spot_near(world, "habitat", world.gen.spawn_cell))
	var old: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	old.erase("charter")  # a save from before charters
	world.charter.choose(Charter.GARDEN)
	var chosen: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))

	world.restore(old)
	await _frames(FRAMES)
	var asked := dialog.visible and world.charter.id == ""
	dialog.later_button.pressed.emit()
	await _frames(FRAMES)
	var waits := not dialog.visible
	main.pause_menu.open()
	var unchosen := _card_text(main, ROW)
	var button := _charter_button(main)
	await _frames(2)
	var reachable := button != null and _focus_reaches(button)  # the arrows, the D-pad and the stick get there
	if button != null:
		button.pressed.emit()
	await _frames(FRAMES)
	var asked_again: bool = dialog.visible and not main.pause_menu.is_open
	dialog.close()

	world.restore(chosen)
	await _frames(FRAMES)
	var changed := world.charter.choose(Charter.SURVEY)
	main.pause_menu.open()
	var line := _card_text(main, ROW)
	var bonus := _card_text(main, ROW + "Bonus")
	var no_button := _charter_button(main) == null
	main.pause_menu.close()
	check(chosen.get("charter") == Charter.GARDEN and world.charter.id == Charter.GARDEN and not changed and not dialog.visible
		and line == "Charter: Garden" and bonus == "Grow domes and garden plots 15% faster" and no_button
		and asked and waits and unchosen == "Charter: Not chosen" and reachable and asked_again,
		"the charter survives save and load, shows on the pause menu and cannot change; an old save is asked and may answer later")
	main.queue_free()
	await get_tree().process_frame


## In co-op only the host chooses, and clients get the same charter and bonus.
func _test_charter_coop() -> void:
	print("Colony charter (#936): co-op")
	var main := await _hosted_run()
	var world: World = main.world
	world.charter.deferred = false
	GameClock.set_speed_index(1)
	await _frames(FRAMES)
	var held := CharterDialog.of(main.hud).visible and GameClock.speed_index == 0
	var joined := not (await _client([])).is_empty()
	await _frames(FRAMES)
	var from := GameClock.elapsed
	await _frames(FRAMES)
	check(held and joined and CharterDialog.of(main.hud).visible and GameClock.speed_index == 1 and GameClock.elapsed > from,
		"a friend who joins while the host is choosing finds the colony running (speed %d)" % GameClock.speed_index)
	var refused := await _ask("charter")
	var host_asked := CharterDialog.of(main.hud).visible and world.charter.id == ""
	var guest: Player = main.coop.player(2)
	var before := guest.walk_speed()
	CharterDialog.of(main.hud).choose(Charter.SURVEY)
	for i in 60:  # a second of real time for the stream
		OS.delay_msec(FRAME_WAIT_MS)
		await get_tree().process_frame
	var theirs := await _ask("charter")
	check(joined and host_asked and refused.get("took") == false and refused.get("id") == "" and refused.get("dialog") == false
		and world.charter.id == Charter.SURVEY and theirs.get("id") == Charter.SURVEY
		and is_equal_approx(guest.walk_speed(), before * 1.1) and is_equal_approx(theirs.get("walk", 0.0), guest.walk_speed()),
		"in co-op only the host chooses, and the client gets the same charter and bonus (client %s)" % [theirs])
	await _end_run(main)


## How much faster each thing gets under each charter, against no charter.
func _faster_by_charter(main: Node) -> Dictionary:
	var world: World = main.world
	var p: Player = main.coop.player(1)
	var near := world.gen.spawn_cell
	var machines := {}
	for id: String in ["smelter", "fabricator", "grow_dome"]:
		machines[id] = world.place_building(id, _spot_near(world, id, near))
	var plot := world.place_building("garden_plot", _spot_near(world, "garden_plot", near)) as GardenPlot
	plot.crop = Crops.CROPS.keys()[0]
	var measure := func() -> Dictionary:
		var out := {}
		for id: String in machines:
			out[id] = (machines[id] as Machine)._work_rate()
		plot.growth = 0.0
		plot._tick(1.0)
		out["garden_plot"] = plot.growth
		out["walk"] = p.walk_speed()
		p.rover.record = {"driving": true}
		out["rover"] = p.walk_speed() * RoverDrive.SPEED_MULT
		p.rover.record = {}
		return out
	world.charter.from_save("")
	var plain: Dictionary = measure.call()
	var faster := {}
	for id: String in Charter.CHOICES:
		world.charter.from_save(id)
		var now: Dictionary = measure.call()
		faster[id] = {}
		for what: String in now:
			var ratio := snappedf(float(now[what]) / float(plain[what]), 0.001)
			if ratio != 1.0:
				faster[id][what] = ratio
	world.charter.from_save("")
	return faster


func _ask_again(dialog: CharterDialog) -> void:
	dialog.ask()
	await _frames(3)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _press_key(key: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		Input.parse_input_event(event)
		await _frames(2)


func _press_pad(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
		await _frames(2)


## The words of the pause menu card's `node_name`, a label or a row of them; "" without one.
func _card_text(main: Node, node_name: String) -> String:
	var found: Node = main.pause_menu.find_child(node_name, true, false)
	if found == null or found is Label:
		return (found as Label).text if found != null else ""
	var words: Array = found.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	return ": ".join(words)


## Whether moving the focus from what has it can end on `target`.
func _focus_reaches(target: Control) -> bool:
	var seen: Array = [get_viewport().gui_get_focus_owner()]
	for from: Variant in seen:  # grows while it is walked
		if from != null:
			for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
				var next: Control = (from as Control).find_valid_focus_neighbor(side)
				if next != null and next not in seen:
					seen.append(next)
	return target in seen


## The "CHOOSE" button on the open pause menu's card, null without one.
func _charter_button(main: Node) -> Control:
	for button: Node in main.pause_menu.find_children("*", "Button", true, false):
		if str(button.get("text")) == PauseMenu.CHARTER_BUTTON and not button.is_queued_for_deletion():
			return button
	return null
