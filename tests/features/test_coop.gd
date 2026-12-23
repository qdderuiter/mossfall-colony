extends "res://tests/test_base.gd"
## Local co-op (#200): in a run opened from Multiplayer, Same screen a second player joins from an unused device, gets
## their own inventory and HUD, shares the camera, leaves and rejoins, waits out a gamepad that drops out, and is saved.
## In any other run nobody joins.

const PAD := 1  # a synthetic gamepad no player holds (headless runs have no real pads)
const SPARE_PAD := 2  # another one
const LOOPBACK := "127.0.0.1"
const FRIEND_PEER := 7  # a network peer id
const SAVE_SLOT := 2
const HOLD_FRAMES := 6  # physics frames a movement key is held: about 0.1 s, a few cells at most
const SETTLE_FRAMES := 90  # process frames for the camera's smooth zoom and the nudge to settle (1.5 s)
const LEAVE_FRAMES := 110  # process frames the leave button is held: past Coop.LEAVE_HOLD at 60 fps
const MIN_MOVE_PX := 2.0  # a held key that drives a player moves them at least this far
const STOCK := 5  # items the leaving player carries
const FILL := 100000  # more units than any store holds, so nothing else fits
const DUSK_HOUR := 18.0  # sitting down at this hour passes time at 4x


func run() -> bool:
	await _test_local_coop()
	await _test_leave_while_seated()
	await _test_left_player_in_save()
	await _test_save_without_left_players()
	await _test_input_frames()
	await _test_other_runs_stay_alone()
	await _test_two_player_save_alone()
	await _test_online_friend_leaves_player_2_alone()
	return true


func _test_local_coop() -> void:
	print("Local co-op")
	_clear_test_saves()
	var main := await _fresh_shared_run()
	GameClock.set_speed_index(1)  # players only walk while game time runs
	var coop: Coop = main.coop
	var world: World = main.world
	var p1 := coop.player(1)

	# 1a. Arrow keys: a press adds nobody; the pause menu's join opens the colonist choice, Right then Enter joins.
	await _tap(_key(KEY_DOWN))
	await _tap(_key(KEY_ENTER))
	var ignored := not coop.toast_showing() and coop.picker_index == 0 and coop.player(2) == null
	await _join_from_pause_menu(main)
	var picking := coop.picker_index == 2 and coop.overlay.picker.visible
	await _tap(_key(KEY_RIGHT))
	var chosen := coop.overlay.picker_choice()
	await _tap(_key(KEY_ENTER))
	var p2 := coop.player(2)
	var keys_join := ignored and picking and _joined_near(world, p1, p2, chosen)

	# 5. Separate inventories; storage, goals and power are the colony's.
	p1.inventory.add("regolith", STOCK)
	var crate := world.place_building("crate", _spot_near(world, "crate", world.cell_of(p2.global_position) + Vector2i(2, 0))) as Building
	p2.inventory.add("iron_plate", STOCK)
	p2.inventory.transfer_all_to(crate.storage)
	var fp: Array[Vector2i] = [world.cell_of(p1.global_position)]
	check(p1.inventory != p2.inventory and p2.inventory.count("regolith") == 0 and p1.inventory.count("iron_plate") == 0
		and Inventory.total_in(p1.stock_sources(fp), "iron_plate") == STOCK and p1.world == p2.world
		and main.goals == world.goals and p1.world.power == p2.world.power,
		"each player has their own inventory; crates, goals and power are shared")
	p1.inventory.remove("regolith", STOCK)

	# 4. The camera frames both, widens at most 1.6x, then nudges the far player back with an edge arrow.
	var cam: CameraRig = main.camera
	p2.global_position = p1.global_position + Vector2(cam.max_span_px().x * 0.7, 0.0)
	await _frames(SETTLE_FRAMES)
	var view := get_viewport().get_visible_rect()
	var both_framed := view.has_point(cam.unproject_position(Space.to_3d(p1.global_position))) \
		and view.has_point(cam.unproject_position(Space.to_3d(p2.global_position))) and cam.zoom < cam.base_zoom
	var far_cell := _free_cell_near(world, world.cell_of(p1.global_position + Vector2(cam.max_span_px().x * 1.5, 0.0)), [])
	p2.global_position = world.center_of(far_cell)
	var gap_before := p2.global_position.distance_to(p1.global_position)
	await _frames(SETTLE_FRAMES)
	check(both_framed and is_equal_approx(snappedf(cam.zoom * CameraRig.COOP_ZOOM_OUT, 0.01), snappedf(cam.base_zoom, 0.01))
		and cam.far_player == p2 and coop.overlay.arrow_tip() != Vector2.INF
		and p2.global_position.distance_to(p1.global_position) < gap_before,
		"the camera frames both, stops zooming out at 1.6x, nudges the far player back and points an edge arrow at them (%.2f / %.2f)" % [cam.zoom, cam.base_zoom])

	# 6. Holding Backspace leaves: the inventory goes into the nearest crate; joining again takes the same slot.
	p2.global_position = world.center_of(Coop.spawn_cell(world, world.cell_of(p1.global_position)))
	await _frames(SETTLE_FRAMES)
	var name2 := p2.colonist_name
	p2.inventory.add("wood", STOCK)
	var crate_wood := crate.storage.count("wood")
	await _hold(_key(KEY_BACKSPACE), LEAVE_FRAMES)
	var gone: bool = coop.player(2) == null and not is_instance_valid(p2) and main.hud.players.size() == 1
	var stored := crate.storage.count("wood") == crate_wood + STOCK
	await _join_from_pause_menu(main)
	p2 = coop.player(2)
	check(gone and stored and p2 != null and p2.colonist_name == name2 and p2.inventory.count("wood") == 0
		and GameSession.character_for(2).id == chosen and not coop.overlay.picker.visible,
		"holding cancel leaves, dropping the inventory into the nearest crate; joining again takes the same slot")

	# 2. Plugging in a gamepad mid-run shows the join toast.
	coop.leave(2)
	coop._left.clear()  # a fresh slot, so the pad join below goes through the colonist choice
	await get_tree().process_frame
	Input.joy_connection_changed.emit(PAD, true)
	await get_tree().process_frame
	check(coop.toast_showing() and coop.toast_device == InputSetup.pad_device(PAD) and coop.overlay.toast.visible
		and coop.overlay.toast_label.text.begins_with("Gamepad"),
		"plugging in a gamepad while playing shows the join toast")
	await _join_from_pause_menu(main)
	check(coop.owner_of(InputSetup.KEYS_RIGHT) == 2 and coop.owner_of(InputSetup.pad_device(PAD)) == 2,
		"with a gamepad free, the pause menu's join still gives player 2 the arrow keys, and the pad too")
	coop.cancel_join()

	# 1b. Pad: A opens the colonist choice, the stick moves it, A joins.
	await _tap(_button(JOY_BUTTON_A))
	var pad_picking := coop.picker_index == 2
	await _tap(_stick(1.0))
	await _tap(_stick(0.0))
	chosen = coop.overlay.picker_choice()
	await _tap(_button(JOY_BUTTON_A))
	p2 = coop.player(2)
	check(keys_join and pad_picking and _joined_near(world, p1, p2, chosen),
		"arrow keys join from the pause menu only and a free gamepad by its join button; player 2 spawns within 3 cells with the chosen preset")

	# 3. Each device drives only its own player, and both can move in the same frames.
	var s1 := p1.global_position
	var s2 := p2.global_position
	await _hold(_key(KEY_RIGHT), HOLD_FRAMES, true)  # the arrow keys are nobody's now
	var idle := p1.global_position.distance_to(s1) < 0.5 and p2.global_position.distance_to(s2) < 0.5
	var away := signf(p2.global_position.x - p1.global_position.x)  # they walk apart, never into each other
	if away == 0.0:
		away = 1.0
	s1 = p1.global_position
	s2 = p2.global_position
	_send(_key(KEY_D if away < 0.0 else KEY_A, true))
	_send(_stick(away))
	await _frames(HOLD_FRAMES, true)
	_send(_key(KEY_D if away < 0.0 else KEY_A, false))
	_send(_stick(0.0))
	await _frames(2, true)
	var p1_moved := (p1.global_position.x - s1.x) * -away
	var p2_moved := (p2.global_position.x - s2.x) * away
	check(idle and p1_moved > MIN_MOVE_PX and p2_moved > MIN_MOVE_PX and absf(p1.global_position.y - s1.y) < MIN_MOVE_PX,
		"a device drives only its own player, and both players act in the same frames (P1 %.1f px, P2 %.1f px)" % [p1_moved, p2_moved])

	# 7. A pad that drops out pauses with a banner for its player and moves nobody.
	_send(_stick(1.0))
	await _frames(2, true)
	s1 = p1.global_position
	Input.joy_connection_changed.emit(PAD, false)
	await _frames(HOLD_FRAMES, true)
	var banner_up: bool = coop.overlay.banner.visible and coop.overlay.banner_label.text == "PLAYER 2 · RECONNECT CONTROLLER" and main.pause_menu.is_open
	var released := not Input.is_action_pressed("p2_right")
	var p1_still := p1.global_position.distance_to(s1) < 0.5
	Input.joy_connection_changed.emit(PAD, true)
	_send(_stick(0.0))
	await _frames(2)  # the overlay redraws on the frame after the reconnect
	check(banner_up and released and p1_still and not coop.overlay.banner.visible and not main.pause_menu.is_open
		and coop.owner_of(InputSetup.pad_device(PAD)) == 2,
		"a pad disconnect shows the reconnect banner for its player and does not move the other player")

	# 8. A save holds both players; loading brings both back; an old single-player save still loads.
	p2.inventory.add("glass", STOCK)
	main.save_to(SAVE_SLOT)
	var data := SaveSystem.read(SAVE_SLOT)
	main.queue_free()
	await get_tree().process_frame
	var two_saved: bool = (data.get("players", []) as Array).size() == 2
	GameSession.pending_load = data
	var loaded := await _fresh_shared_run()
	var lp2: Player = loaded.coop.player(2)
	var two_back: bool = lp2 != null and lp2.inventory.count("glass") == STOCK and GameSession.character_for(2).id == chosen \
		and loaded.coop.owner_of(InputSetup.KEYS_RIGHT) == 2 and loaded.camera.players.size() == 2
	loaded.queue_free()
	await get_tree().process_frame
	var old := data.duplicate(true)
	old.players = [(data.players as Array)[0]]
	GameSession.pending_load = old
	var single := await _fresh_shared_run()
	var one_back: bool = single.coop.players().size() == 1 and single.coop.player(1) != null and single.coop.free_index() == 2
	single.queue_free()
	await get_tree().process_frame
	check(two_saved and two_back and one_back, "a save stores and restores both players; a single-player save still loads")
	_clear_test_saves()


## #588: a player who leaves from their seat lets go of the 4x they held on the clock.
func _test_leave_while_seated() -> void:
	var main := await _fresh_shared_run()
	GameClock.set_speed_index(1)
	GameClock.elapsed = (DUSK_HOUR / 24.0 - GameClock.START_TIME) * GameClock.DAY_LENGTH
	var p2 := await _join_with_keys(main)
	var world: World = main.world
	var bench := world.place_building("bench", _spot_near(world, "bench", world.cell_of(p2.global_position))) as Decor
	bench.interact(p2)
	var seated := GameClock.speed()
	await _leave_from_pause_menu(main)
	check(is_equal_approx(seated, Player.SIT_TIME_SCALE) and main.coop.player(2) == null and is_equal_approx(GameClock.speed(), 1.0),
		"player 2 leaving through the pause menu while seated at 18:00 puts time back at 1x (seated=%.1f left=%.1f)" % [seated, GameClock.speed()])
	main.queue_free()
	await get_tree().process_frame


## #588: a save made after player 2 left still holds them, so they rejoin the loaded run as themselves.
func _test_left_player_in_save() -> void:
	var main := await _fresh_shared_run()
	GameClock.set_speed_index(1)
	var p2 := await _join_with_keys(main)
	var chosen: String = GameSession.character_for(2).id
	p2.colonist_name = "Juniper"
	p2.wear("boots", 1)
	(main.world as World).find_building(Coop.POD_ID).storage.add("regolith", FILL)  # the only store there is
	p2.inventory.add("glass", STOCK)
	await _leave_from_pause_menu(main)
	main.save_to(SAVE_SLOT)
	main.queue_free()
	await get_tree().process_frame

	GameSession.character_ids.clear()  # a restarted game remembers no choices
	GameSession.character_names.clear()
	GameSession.pending_load = SaveSystem.read(SAVE_SLOT)
	var loaded := await _fresh_shared_run()
	GameClock.set_speed_index(1)
	var away: bool = loaded.coop.player(2) == null
	await _join_from_pause_menu(loaded)
	var back: Player = loaded.coop.player(2)
	check(away and back != null and back.colonist_name == "Juniper" and int(back.gear.boots) == 1 and back.inventory.count("glass") == STOCK
		and GameSession.character_for(2).id == chosen and back.suit_color == Characters.by_id(chosen).suit,
		"player 2 left, the run was saved and loaded: rejoining brings back their name, look, gear and the items storage had no room for")
	var resaved: Dictionary = loaded.save_data()
	check((resaved.players as Array).size() == 2 and (resaved.left_players as Dictionary).is_empty(),
		"a player who rejoined is saved as present, not also as left")
	loaded.queue_free()
	await get_tree().process_frame
	_clear_test_saves()


## #588: saves from before `left_players` load as they did: whoever was present is back, and the free slot picks a colonist.
func _test_save_without_left_players() -> void:
	var main := await _fresh_shared_run()
	var p1: Player = main.coop.player(1)
	p1.inventory.add("glass", STOCK)
	var old: Dictionary = main.save_data()
	old.erase("left_players")
	SaveSystem.write(SAVE_SLOT, old)
	main.queue_free()
	await get_tree().process_frame
	var data := SaveSystem.read(SAVE_SLOT)
	GameSession.pending_load = data
	var loaded := await _fresh_shared_run()
	GameClock.set_speed_index(1)
	var host: Player = loaded.coop.player(1)
	var host_back: bool = host != null and host.inventory.count("glass") == STOCK and loaded.coop.players().size() == 1
	await _join_from_pause_menu(loaded)
	check(not data.has("left_players") and host_back and loaded.coop.picker_index == 2,
		"a save from before players who left were kept still loads, and player 2 picks a colonist")
	loaded.queue_free()
	await get_tree().process_frame
	_clear_test_saves()


## Not opened for two on this screen: a gamepad plugged in is player 1's, and no button or menu entry adds a player.
func _test_other_runs_stay_alone() -> void:
	print("A run that was not opened for two")
	var main := await _fresh_run()
	GameClock.set_speed_index(1)
	var coop: Coop = main.coop
	Input.joy_connection_changed.emit(PAD, true)
	await _frames(2)
	var pad_is_theirs := coop.owner_of(InputSetup.pad_device(PAD)) == 1 and not coop.toast_showing()
	for press in 2:  # the first A opened the colonist choice, the second one joined
		await _tap(_button(JOY_BUTTON_A))
	Input.joy_connection_changed.emit(SPARE_PAD, true)
	var spare := _button(JOY_BUTTON_A)
	spare.device = SPARE_PAD
	for press in 2:
		await _tap(spare)
	var quiet := not coop.toast_showing() and coop.picker_index == 0
	main.pause_menu.open()
	var labels: Array = main.pause_menu.panel.find_children("*", "Button", true, false).map(
			func(b: Button) -> String: return b.text)
	main.pause_menu.close()
	coop.join_from_menu()
	check(pad_is_theirs and quiet and labels.has("RESUME") and not labels.has(PauseMenu.JOIN_TEXT)
		and coop.picker_index == 0 and coop.players().size() == 1,
		"outside Same screen a plugged-in gamepad is player 1's, and neither A on a gamepad nor the pause menu adds a player (%s)" % [labels])
	main.queue_free()
	await get_tree().process_frame


## Continue and Load game: the save's player 2 waits with their things, also through the next save, until Same screen.
func _test_two_player_save_alone() -> void:
	var main := await _fresh_shared_run()
	GameClock.set_speed_index(1)
	var p2 := await _join_with_keys(main)
	p2.colonist_name = "Juniper"
	p2.inventory.add("glass", STOCK)
	main.save_to(SAVE_SLOT)
	main.queue_free()
	await get_tree().process_frame

	GameSession.pending_load = SaveSystem.read(SAVE_SLOT)
	var alone := await _fresh_run()
	await _frames(2)
	var one: bool = alone.coop.players().size() == 1 and alone.hud.players.size() == 1 and alone.camera.players.size() == 1
	var told: String = alone.hud.message_toast()
	alone.save_to(SAVE_SLOT)
	alone.queue_free()
	await get_tree().process_frame

	GameSession.pending_load = SaveSystem.read(SAVE_SLOT)
	var together := await _fresh_shared_run()
	GameClock.set_speed_index(1)
	await _join_from_pause_menu(together)
	var back: Player = together.coop.player(2)
	check(one and told.begins_with("Juniper is waiting") and back != null and back.colonist_name == "Juniper"
		and back.inventory.count("glass") == STOCK,
		"a two-player save opened alone sets player 2 aside and says so; from Same screen they rejoin with their things (alone=%s \"%s\")" % [one, told])
	together.queue_free()
	await get_tree().process_frame
	_clear_test_saves()


## Host saved with a two-player save: the host reads that player 2 waits, and someone who joins online gets a colonist
## of their own.
func _test_online_friend_leaves_player_2_alone() -> void:
	var main := await _fresh_shared_run()
	GameClock.set_speed_index(1)
	var p2 := await _join_with_keys(main)
	p2.colonist_name = "Kael"
	p2.inventory.add("glass", STOCK)
	var save: Dictionary = main.save_data()
	main.queue_free()
	await get_tree().process_frame

	GameSession.pending_load = save
	var hosted := await _fresh_run()
	hosted._open_to_network(0, LOOPBACK)
	var told: String = hosted.hud.message_toast()
	check(told.begins_with("Hosting on port") and told.contains("Kael is waiting"),
		"hosting a two-player save says both that it is open and that player 2 waits (%s)" % told.replace("\n", " | "))
	NetSession.of(get_tree()).close()
	var coop: Coop = hosted.coop
	var friend := coop.player(coop.join_remote(FRIEND_PEER, "friend"))
	var kept: Dictionary = coop.left_to_save()
	var bag := Inventory.new()
	bag.from_save(kept.get("2", {}).get("inventory", []))
	check(friend != null and friend.inventory.count("glass") == 0 and bag.count("glass") == STOCK,
		"a friend who joins online gets their own colonist, and the set-aside player 2 keeps their things")
	hosted.queue_free()
	await get_tree().process_frame


## Player 2 joins on the arrow keys, one preset past the one first shown.
func _join_with_keys(main: Node) -> Player:
	await _join_from_pause_menu(main)
	await _tap(_key(KEY_RIGHT))
	await _tap(_key(KEY_ENTER))
	return main.coop.player(2)


## Player 1 presses Esc and picks the join button.
func _join_from_pause_menu(main: Node) -> void:
	await _tap(_key(KEY_ESCAPE))
	for b: Button in main.pause_menu.panel.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.text == PauseMenu.JOIN_TEXT:
			b.pressed.emit()
			break
	await get_tree().process_frame


## Player 1 presses Esc and picks the leave button for player 2.
func _leave_from_pause_menu(main: Node) -> void:
	await _tap(_key(KEY_ESCAPE))
	for b: Button in main.pause_menu.panel.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.text == PauseMenu.LEAVE_TEXT:
			b.pressed.emit()
			break
	await get_tree().process_frame


## Player 2 is in the run with preset `id`, within Coop.SPAWN_CELLS cells of player 1.
func _joined_near(world: World, p1: Player, p2: Player, id: String) -> bool:
	if p2 == null:
		return false
	var cells := Vector2(world.cell_of(p2.global_position) - world.cell_of(p1.global_position)).length()
	return cells <= Coop.SPAWN_CELLS and GameSession.character_for(2).id == id and p2.suit_color == Characters.by_id(id).suit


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
func _hold(event: InputEvent, frames: int, physics := false) -> void:
	_send(event)
	await _frames(frames, physics)
	var up: InputEvent = event.duplicate()
	up.set("pressed", false)
	_send(up)
	await _frames(2, physics)


func _frames(n: int, physics := false) -> void:
	for i in n:
		await (get_tree().physics_frame if physics else get_tree().process_frame)


func _test_input_frames() -> void:
	print("Per-player input frames")
	var main := await _fresh_shared_run()
	GameClock.set_speed_index(1)
	var coop: Coop = main.coop
	coop.join(InputSetup.KEYS_RIGHT)
	coop.finish_join(coop.overlay.picker_choice())
	var p1 := coop.player(1)
	var p2 := coop.player(2)
	var world: World = main.world
	var start := _find_block(world, world.cell_of(p1.global_position), 4, 4)
	p2.global_position = world.center_of(start)
	p1.global_position = world.center_of(start + Vector2i(0, 3))
	p2.velocity = Vector2.ZERO
	p1.velocity = Vector2.ZERO
	var frame := PlayerInput.new()
	frame.pressed.append("build")
	p2.inject_input(frame)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var edge_opened := p2.build_state == Player.BuildState.MENU and p1.build_state == Player.BuildState.NONE
	p2.close_build()
	var crate_cell := start + Vector2i(2, 1)
	var crate := world.place_building("crate", crate_cell) as Building
	var other := world.place_building("crate", start + Vector2i(3, 1)) as Building
	p2.start_painting("ff0000")
	frame = PlayerInput.new()
	frame.cursor_cell = crate_cell
	frame.mouse_left_pressed = true
	frame.shift = true
	p2.inject_input(frame)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(edge_opened and crate.paint_color == "ff0000" and other.paint_color == "ff0000",
		"injected pressed actions, mouse, cursor and Shift drive only player 2")
	p2.close_build()
	world.remove_building(crate_cell)
	world.remove_building(start + Vector2i(3, 1))
	var deposit_cell := world.cell_of(p2.global_position + Vector2.RIGHT * Player.REACH)
	world.gen.deposits[deposit_cell] = {"type": "iron", "hits": 2, "size": 1, "jitter": 0}
	p2.mine_progress = 0.999
	var before1 := p1.global_position
	var before2 := p2.global_position
	frame = PlayerInput.new()
	frame.direction = Vector2.RIGHT
	frame.held.append("use")
	p2.inject_input(frame)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(p2.global_position.x > before2.x and p1.global_position == before1 and world.deposit_at(deposit_cell).get("hits", 0) == 1,
		"player 2 walks and mines one hit from an injected frame while player 1 stands still")
	world.gen.deposits.erase(deposit_cell)
	p2.velocity = Vector2.ZERO
	before2 = p2.global_position
	var cam: CameraRig = main.camera
	var was_screen_relative := GameSettings.camera_screen_relative_move
	GameSettings.camera_screen_relative_move = true
	cam.yaw_deg = 0.0
	cam.target_yaw_deg = 0.0
	Input.action_press("p2_right")
	frame = PlayerInput.capture(p2, "p2_", false)
	Input.action_release("p2_right")
	cam.yaw_deg = 90.0
	cam.target_yaw_deg = 90.0
	p2.inject_input(frame)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var moved := p2.global_position - before2
	check(moved.x > 0.0 and absf(moved.y) < 0.01,
		"an injected map-space direction stays fixed after the camera turns (%s)" % moved)
	GameSettings.camera_screen_relative_move = was_screen_relative
	main.queue_free()
	await get_tree().process_frame
