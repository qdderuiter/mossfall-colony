extends "res://tests/test_base.gd"
## One computer is one player: a second gamepad and the arrow keys add nobody, a friend on another machine brings their
## own inventory and input into the shared colony, and a gamepad that drops out pauses until it is back.

const PAD := 1  # a synthetic gamepad no player holds (headless runs have no real pads)
const SPARE_PAD := 2  # another one
const HOLD_FRAMES := 6  # physics frames a movement key is held: about 0.1 s, a few cells at most
const STOCK := 5
const DUSK_HOUR := 18.0  # sitting down at this hour passes time at 4x


func run() -> bool:
	await _test_solo_run_adds_nobody()
	await _test_friend_in_the_run()
	await _test_leave_while_seated()
	await _test_pad_drops_out()
	return true


func _test_solo_run_adds_nobody() -> void:
	print("One player on this computer")
	var main := await _fresh_run()
	GameClock.set_speed_index(1)  # players only walk while game time runs
	var coop: Coop = main.coop
	var p1 := coop.player(1)
	Input.joy_connection_changed.emit(PAD, true)
	Input.joy_connection_changed.emit(SPARE_PAD, true)
	await _frames(2)
	var from := p1.global_position
	for key: Key in [KEY_DOWN, KEY_ENTER, KEY_UP, KEY_LEFT, KEY_RIGHT]:
		await _tap(_key(key))
	_send(_key(KEY_RIGHT))
	await _frames(HOLD_FRAMES, true)
	_send(_key(KEY_RIGHT, false))
	var spare := _button(JOY_BUTTON_A)
	spare.device = SPARE_PAD
	for press in 2:
		await _tap(spare)
	var told: String = main.hud.message_toast()
	check(coop.players().size() == 1 and main.hud.players.size() == 1 and p1.global_position.distance_to(from) < 0.5
		and coop.owner_of(InputSetup.pad_device(SPARE_PAD)) == 0 and not told.to_lower().contains("join"),
		"in a solo run a second gamepad and the arrow keys add no player and show no join toast (\"%s\")" % told)
	main.pause_menu.open()
	var labels: Array = main.pause_menu.panel.find_children("*", "Button", true, false).map(
			func(b: Button) -> String: return b.text)
	main.pause_menu.close()
	check(labels.has("RESUME") and not labels.any(func(text: String) -> bool:
		return text.contains("JOIN") or text.contains("PLAYER") or text == "LEAVE"),
		"the pause menu has no join or leave entry for a second player (%s)" % [labels])
	main.queue_free()
	await get_tree().process_frame


func _test_friend_in_the_run() -> void:
	print("A friend in the run")
	var main := await _fresh_run()
	GameClock.set_speed_index(1)
	var world: World = main.world
	var p1: Player = main.coop.player(1)
	var friend := _join_friend(main)
	p1.inventory.add("regolith", STOCK)
	var stash := world.place_building("crate", _spot_near(world, "crate", world.cell_of(friend.global_position) + Vector2i(2, 0))) as Building
	friend.inventory.add("iron_plate", STOCK)
	friend.inventory.transfer_all_to(stash.storage)
	var fp: Array[Vector2i] = [world.cell_of(p1.global_position)]
	check(p1.inventory != friend.inventory and friend.inventory.count("regolith") == 0 and p1.inventory.count("iron_plate") == 0
		and Inventory.total_in(p1.stock_sources(fp), "iron_plate") == STOCK and p1.world == friend.world
		and main.goals == world.goals and p1.world.power == friend.world.power,
		"each player has their own inventory; crates, goals and power are shared")
	world.remove_building(stash.cell)

	var start := _find_block(world, world.cell_of(p1.global_position), 4, 4)
	friend.global_position = world.center_of(start)
	p1.global_position = world.center_of(start + Vector2i(0, 3))
	friend.velocity = Vector2.ZERO
	p1.velocity = Vector2.ZERO
	var frame := PlayerInput.new()
	frame.pressed.append("build")
	friend.inject_input(frame)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var edge_opened := friend.build_state == Player.BuildState.MENU and p1.build_state == Player.BuildState.NONE
	friend.close_build()
	var crate_cell := start + Vector2i(2, 1)
	var crate := world.place_building("crate", crate_cell) as Building
	var other := world.place_building("crate", start + Vector2i(3, 1)) as Building
	friend.start_painting("ff0000")
	frame = PlayerInput.new()
	frame.cursor_cell = crate_cell
	frame.mouse_left_pressed = true
	frame.shift = true
	friend.inject_input(frame)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(edge_opened and crate.paint_color == "ff0000" and other.paint_color == "ff0000",
		"injected pressed actions, mouse, cursor and Shift drive only the friend's colonist")
	friend.close_build()
	world.remove_building(crate_cell)
	world.remove_building(start + Vector2i(3, 1))
	var deposit_cell := world.cell_of(friend.global_position + Vector2.RIGHT * Player.REACH)
	world.gen.deposits[deposit_cell] = {"type": "iron", "hits": 2, "size": 1, "jitter": 0}
	friend.mine_progress = 0.999
	var before1 := p1.global_position
	var before2 := friend.global_position
	frame = PlayerInput.new()
	frame.direction = Vector2.RIGHT
	frame.held.append("use")
	friend.inject_input(frame)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(friend.global_position.x > before2.x and p1.global_position == before1 and world.deposit_at(deposit_cell).get("hits", 0) == 1,
		"the friend walks and mines one hit from an injected frame while player 1 stands still")
	world.gen.deposits.erase(deposit_cell)
	friend.velocity = Vector2.ZERO
	before2 = friend.global_position
	var cam: CameraRig = main.camera
	var was_screen_relative := GameSettings.camera_screen_relative_move
	GameSettings.camera_screen_relative_move = true
	cam.yaw_deg = 0.0
	cam.target_yaw_deg = 0.0
	Input.action_press("p2_right")
	frame = PlayerInput.capture(friend, "p2_", false)
	Input.action_release("p2_right")
	cam.yaw_deg = 90.0
	cam.target_yaw_deg = 90.0
	friend.inject_input(frame)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var moved := friend.global_position - before2
	check(moved.x > 0.0 and absf(moved.y) < 0.01,
		"an injected map-space direction stays fixed after the camera turns (%s)" % moved)
	GameSettings.camera_screen_relative_move = was_screen_relative
	main.queue_free()
	await get_tree().process_frame


func _test_leave_while_seated() -> void:
	var main := await _fresh_run()
	GameClock.set_speed_index(1)
	GameClock.elapsed = (DUSK_HOUR / 24.0 - GameClock.START_TIME) * GameClock.DAY_LENGTH
	var friend := _join_friend(main)
	var world: World = main.world
	var bench := world.place_building("bench", _spot_near(world, "bench", world.cell_of(friend.global_position))) as Decor
	bench.interact(friend)
	var seated := GameClock.speed()
	main.coop.leave(friend.player_index)
	check(is_equal_approx(seated, Player.SIT_TIME_SCALE) and main.coop.players().size() == 1 and is_equal_approx(GameClock.speed(), 1.0),
		"a friend leaving while seated at 18:00 puts time back at 1x (seated=%.1f left=%.1f)" % [seated, GameClock.speed()])
	main.queue_free()
	await get_tree().process_frame


func _test_pad_drops_out() -> void:
	print("The gamepad drops out")
	var main := await _fresh_run()
	GameClock.set_speed_index(1)
	var coop: Coop = main.coop
	var p1 := coop.player(1)
	Input.joy_connection_changed.emit(PAD, true)
	var from := p1.global_position
	_send(_stick(1.0))
	await _frames(HOLD_FRAMES, true)
	var walked := p1.global_position.distance_to(from) > 2.0
	from = p1.global_position
	Input.joy_connection_changed.emit(PAD, false)
	await _frames(HOLD_FRAMES, true)
	var banner_up: bool = coop.overlay.banner.visible and coop.overlay.banner_label.text == "PLAYER 1 · RECONNECT CONTROLLER" \
		and main.pause_menu.is_open
	var released := not Input.is_action_pressed("p1_right")
	var still := p1.global_position.distance_to(from) < 0.5
	Input.joy_connection_changed.emit(PAD, true)
	_send(_stick(0.0))
	await _frames(2)  # the overlay redraws on the frame after the reconnect
	check(walked and banner_up and released and still and not coop.overlay.banner.visible and not main.pause_menu.is_open
		and coop.owner_of(InputSetup.pad_device(PAD)) == 1,
		"a pad disconnect shows the reconnect banner and pauses, and the pad is theirs again when it is back")
	main.queue_free()
	await get_tree().process_frame


func _key(key: Key, down := true) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = down
	return event


func _button(button: JoyButton, down := true) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.device = PAD
	event.button_index = button
	event.pressed = down
	return event


func _stick(x: float) -> InputEventJoypadMotion:
	var event := InputEventJoypadMotion.new()
	event.device = PAD
	event.axis = JOY_AXIS_LEFT_X
	event.axis_value = x
	return event


func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## Presses and releases `event` (a key or button; a stick motion is sent once).
func _tap(event: InputEvent) -> void:
	_send(event)
	await _frames(2, true)
	if event is InputEventKey or event is InputEventJoypadButton:
		var up: InputEvent = event.duplicate()
		up.set("pressed", false)
		_send(up)
		await _frames(2, true)


## Holds `event` down for `frames` frames (physics frames when `physics`), then lets go.
func _frames(n: int, physics := false) -> void:
	for i in n:
		await (get_tree().physics_frame if physics else get_tree().process_frame)
