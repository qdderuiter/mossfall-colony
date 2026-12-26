extends "res://tests/features/test_mover_stream.gd"
## The pause menu, the pause key and the clock, offline and shared online (#596).

const GUEST := 2  # the client's slot
const WALK_FRAMES := 20
const WALKED_PX := 8.0  # further than a settling body drifts
const BANNER_FRAMES := 20  # for the clock message to arrive and the HUD to draw it


func _run_tests() -> bool:
	await _test_pause_menu()
	await _test_esc_on_postcard()
	await _test_rules_line()
	await _test_pause_banner()
	await _test_pause_card_over_tags()
	await _test_speed_keys()
	await _test_auto_pause_once_per_event()
	await _test_auto_pause_resume_speed()
	await _test_auto_pause_settings_persist()
	await _test_shared_time()
	return true


## #380: the rules picked are saved with the world and read back onto the pause menu.
func _test_rules_line() -> void:
	print("Rules on the pause menu (#380)")
	GameSession.set_rules({"id": "cozy", "storm_frequency": 0.3, "map_size": 128})
	var main := await _fresh_run(["world", "players", "goals"])
	SaveSystem.write(1, {"world": main.world.snapshot()})
	await _free_run(main)
	GameSession.apply_preset(GameRules.DEFAULT_PRESET)  # only the save still knows the choice
	GameSession.pending_load = SaveSystem.read(1)
	main = await _fresh_run()
	main.pause_menu.open()
	var line := main.pause_menu.find_child("CardRules", true, false) as Label
	var text := line.text if line != null else ""
	check(line != null and line.is_visible_in_tree() and text == "COZY  ·  RES 1.5x  ·  STORMS 0.3x  ·  MAP SMALLEST",
		"the chosen rules are saved with the world and shown on the pause menu (\"%s\")" % text)
	main.pause_menu.close()
	await _free_run(main)
	GameSession.apply_preset(GameRules.DEFAULT_PRESET)
	SaveSystem.delete(1)


## #596: one check per acceptance box, with a real client on 127.0.0.1.
func _test_shared_time() -> void:
	print("Shared time online")
	var main := await _fresh_run()
	var session := NetSession.of(get_tree())
	GameClock.set_speed_index(1)
	main.pause_menu.open()  # open while the guest joins: it must let go of the clock
	var joined := session.host_run(main, 0, LOOPBACK) == OK and not (await _client([])).is_empty()
	check(joined, "a client joins the run")
	if joined:
		await _test_own_menus(main)
		_test_no_remote_leave(main)
		await _test_shared_pause_key(main)
		await _test_shared_sitting(main)
	await _end_run(main)
	session.close()
	GameClock.set_speed_index(0)


func _test_own_menus(main: Node) -> void:
	await _test_menu_title(main)  # #678, while the menu from before the join is still up
	await _test_menu_audio(main)
	await _test_menu_sound_timers(main)
	var host: Player = main.coop.player(1)
	var guest: Player = main.coop.player(GUEST)
	await get_tree().process_frame
	var results: Array[String] = []
	var ok := true
	for screen: String in ["pause menu", "world map", "rename field"]:
		match screen:
			"world map":
				main.pause_menu.close()
				main.hud.world_map.open(main.world, host)
			"rename field":
				main.hud.world_map.close()
				GameSession.typing = true
		var before := GameClock.elapsed
		var walked := await _walk([host, guest])
		var passed: bool = walked[0] < 0.5 and walked[1] > WALKED_PX and GameClock.speed() == 1.0 and GameClock.elapsed > before
		ok = ok and passed
		results.append("%s: own %.0f px, friend %.0f px" % [screen, walked[0], walked[1]])
	GameSession.typing = false
	var theirs := await _ask("do menu_open")
	var before := GameClock.elapsed
	var walked := await _walk([host])
	ok = ok and theirs.get("clock", [])[1] == 1.0 and walked[0] > WALKED_PX and GameClock.speed() == 1.0 and GameClock.elapsed > before
	await _ask("do menu_close")
	check(ok, "online, a pause menu, world map or rename field stops only that player's input, and the clock runs (%s; friend's menu: host %.0f px)"
		% [", ".join(results), walked[0]])


## #699: the second seat is the other machine's, so the menu has no local leave button for it.
func _test_no_remote_leave(main: Node) -> void:
	main.pause_menu.open()
	var labels: Array = main.pause_menu.panel.find_children("*", "Button", true, false).map(
			func(b: Button) -> String: return b.text)
	main.pause_menu.close()
	check(main.coop.player(GUEST) != null and labels.has("RESUME") and not labels.any(func(t: String) -> bool: return "LEAVE" in t or "PLAYER 2" in t),
		"online, the pause menu does not offer to remove the remote player (%s)" % [labels])


## How far each player walks with a direction held, in px; each tries whichever side is open.
func _walk(players: Array) -> Array[float]:
	var far: Array[float] = []
	far.resize(players.size())
	for direction: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN, Vector2.UP]:
		var from: Array = players.map(func(p: Player) -> Vector2: return p.global_position)
		for i in WALK_FRAMES:
			for p: Player in players:
				var frame := PlayerInput.new()
				frame.direction = direction
				p.inject_input(frame)
			await get_tree().physics_frame
		for i in players.size():
			far[i] = maxf(far[i], (players[i] as Player).global_position.distance_to(from[i]))
	return far


func _test_shared_pause_key(main: Node) -> void:
	var host: Player = main.coop.player(1)
	var guest: Player = main.coop.player(GUEST)
	var press := InputEventAction.new()
	press.action = "game_pause"
	press.pressed = true
	GameClock._unhandled_input(press)
	var theirs := await _banner()
	var by_host := "Paused by %s" % host.colonist_name
	var ok: bool = GameClock.speed() == 0.0 and main.hud.pause_banner_text() == by_host and theirs.banner == by_host and theirs.clock[1] == 0.0
	await _ask("do pause_key")  # the guest resumes the host's pause
	await _until(func() -> bool: return not GameClock.is_paused())
	ok = ok and GameClock.speed() == 1.0 and (await _banner()).banner == ""
	await _ask("do pause_key")
	await _until(func() -> bool: return GameClock.is_paused())
	theirs = await _banner()
	var by_guest := "Paused by %s" % guest.colonist_name
	ok = ok and GameClock.speed() == 0.0 and main.hud.pause_banner_text() == by_guest and theirs.banner == by_guest
	GameClock._unhandled_input(press)  # the host resumes the guest's pause
	theirs = await _banner()
	ok = ok and GameClock.speed() == 1.0 and theirs.clock[1] == 1.0 and theirs.banner == ""
	check(ok, "the pause key stops time for both, the banner reads \"%s\" or \"%s\", and either player resumes" % [by_host, by_guest])


## The client's clock and banner once the host's latest has reached it.
func _banner() -> Dictionary:
	for i in BANNER_FRAMES:
		await _frame()
	return await _ask("built")


func _test_shared_sitting(main: Node) -> void:
	var world: World = main.world
	var host: Player = main.coop.player(1)
	var guest: Player = main.coop.player(GUEST)
	var saved := GameSettings.auto_pause_arrival
	for p: Player in [host, guest]:
		var seat := world.place_building("bench", _spot_near(world, "bench", world.cell_of(p.global_position)))
		p.try_sit(seat)
	guest.set_sit_fast_forward(true)
	var guest_alone := GameClock.speed()
	var theirs := await _banner()
	var seen_by_guest: float = theirs.clock[1]
	host.set_sit_fast_forward(true)
	guest.stand()
	var host_alone := GameClock.speed()
	host.stand()
	var ok := guest_alone == Player.SIT_TIME_SCALE and seen_by_guest == Player.SIT_TIME_SCALE \
			and host_alone == Player.SIT_TIME_SCALE and GameClock.speed() == 1.0
	GameSettings.auto_pause_arrival = false
	await _ask("do auto_pause")  # on at the guest's machine only
	await _banner()
	ok = ok and not GameClock.request_auto_pause(GameSettings.AUTO_PAUSE_ARRIVAL, "", "Mira arrived") and GameClock.speed() == 1.0
	GameSettings.auto_pause_arrival = true
	ok = ok and GameClock.request_auto_pause(GameSettings.AUTO_PAUSE_ARRIVAL, "", "Mira arrived")
	theirs = await _banner()
	ok = ok and theirs.clock[1] == 0.0 and theirs.banner == "Paused: Mira arrived"
	GameSettings.auto_pause_arrival = saved
	GameClock.resume_from_pause()
	check(ok, "online, one player sitting at 4x sets it for both, and only the host's auto-pause settings count")


## Esc opens the pause menu only when nothing else is open; Esc again closes it.
func _test_pause_menu() -> void:
	print("Pause menu")
	var main := await _fresh_run()
	GameClock.set_speed_index(1)
	check(GameClock.SPEEDS == [0.0, 1.0, 2.0, 3.0], "GameClock supports pause (0x) and speeds 1x, 2x, 3x")
	check(not InputMap.has_action("game_faster") and not InputMap.has_action("game_slower"), "fast-forward and slow-down hotkeys are removed")
	var pm: PauseMenu = main.pause_menu
	var p: Player = main.get_node("Logic/Objects/Player1")
	var esc := InputEventAction.new()
	esc.action = "p1_cancel"
	esc.pressed = true
	pm._unhandled_input(esc)
	check(pm.is_open and GameClock.speed_index == 0 and GameSession.menu_open, "Esc opens the pause menu and stops time")
	check(pm._root.visible, "the menu is visible")
	check(pm._root.get_children().any(func(c: Node) -> bool: return c is Label and c.text == GameVersion.text()), "the pause menu shows the version")
	check(pm.panel is GlassPanel and pm.panel.is_visible_in_tree(), "the pause menu panel is a GlassPanel")
	check(pm._card.visible, "the colony card shows in a run")
	check(pm._shade.material is ShaderMaterial and (pm._shade.material as ShaderMaterial).shader != null, "the pause blur shader loads")
	pm._unhandled_input(esc)
	check(not pm.is_open and GameClock.speed_index == 1 and GameClock.speed() == 1.0 and not GameSession.menu_open, "Esc again closes it and resumes at 1x")
	p.start_placing("crate")
	pm._unhandled_input(esc)
	check(not pm.is_open, "Esc while placing does not open the menu")
	Input.action_press("p1_cancel")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("p1_cancel")
	check(p.build_state == Player.BuildState.NONE and not pm.is_open, "Esc while placing cancels the placement")
	p.open_menu()
	pm._unhandled_input(esc)
	check(not pm.is_open, "Esc with the build panel open does not open the pause menu")
	p.close_build()
	pm.open()
	var before := p.global_position
	Input.action_press("p1_right")
	for i in 10:
		await get_tree().physics_frame
	Input.action_release("p1_right")
	check(p.global_position.distance_to(before) < 0.5, "the player stands still while the menu is open")
	pm._show_slots(true)
	pm._unhandled_input(esc)
	check(pm.is_open and pm._page == "main", "Esc in the slot list steps back to the main page")
	pm.close()
	await _free_run(main)
	GameClock.set_speed_index(0)


## #1104: one Esc press closes one thing. Both presses are real key events.
func _test_esc_on_postcard() -> void:
	print("Esc on a postcard (#1104)")
	var main := await _fresh_run()
	GameClock.set_speed_index(1)
	var pm: PauseMenu = main.pause_menu
	var p: Player = main.get_node("Logic/Objects/Player1")
	main.world.letters.update()
	MailboxScreen.open(p)
	await get_tree().process_frame
	var reading := p.mailbox_open
	await _send_key_tap(KEY_ESCAPE)
	check(reading and not p.mailbox_open and not pm.is_open,
		"Esc on a postcard closes it and the pause menu stays closed (%s)" % [[reading, p.mailbox_open, pm.is_open]])
	await _send_key_tap(KEY_ESCAPE)
	check(pm.is_open, "a second Esc opens the pause menu")
	pm.close()
	await _free_run(main)
	GameClock.set_speed_index(0)


## #1231: facing a machine, its tag used to draw over the pause card.
func _test_pause_card_over_tags() -> void:
	print("Pause card over world tags (#1231)")
	var main := await _fresh_run()
	var hud: CanvasLayer = main.hud
	var p: Player = main.coop.player(1)
	var world: World = main.world
	var cell: Vector2i = world.gen.spawn_cell + Vector2i(0, 4)
	for side: Vector2i in [Vector2i.ZERO, Vector2i.DOWN]:
		world.gen.deposits.erase(cell + side)
	var smelter := world.place_building("smelter", cell) as Machine
	p.global_position = world.center_of(cell + Vector2i.DOWN)
	p.facing = Vector2.UP
	GameClock.set_speed_index(1)
	for i in 3:
		await get_tree().process_frame
	var tag := func() -> bool: return hud.machine_tags.get_children().any(
			func(c: Node) -> bool: return c is MachineTag and (c as MachineTag).visible)
	GameClock.set_speed_index(0)
	for i in 2:
		await get_tree().process_frame
	var card: Control = hud.pause_card
	var over: bool = card.is_visible_in_tree() and card.get_index() > hud._panel.get_index() \
			and card.get_index() > hud.machine_tags.get_index() and card.get_index() < hud.event_dialog.get_index()
	var bubbles: SettlerBubbles = main.settler_bubbles
	check(smelter != null and tag.call() and over and not bubbles._canvas.is_visible_in_tree(),
		"the pause card draws over the world tags and machine tag, and the settler bubbles hide")
	GameClock.set_speed_index(1)
	for i in 2:
		await get_tree().process_frame
	check(tag.call() and not card.visible and bubbles._canvas.is_visible_in_tree(),
		"resuming hides the card and keeps the machine tag and settler bubbles showing")
	var fishing: FishingHud = hud.fishing_hud
	p.inventory.add(Fishing.ROD, 1)  # without a rod the running game pulls the line in
	var bars: Array[int] = []
	for speed: int in [1, 0, 1]:
		p.fishing.state = Fishing.State.BITE
		p.fishing._window_left = 60.0  # a staged bite has no window of its own
		GameClock.set_speed_index(speed)
		for i in 2:
			await get_tree().process_frame
		bars.append(fishing.bars_drawn)
	p.fishing.state = Fishing.State.IDLE
	check(bars == ([1, 0, 1] as Array[int]), "the reel-in prompt leaves the screen while paused and returns on resume (%s)" % [bars])
	await _free_run(main)


## Event pause banner (#386): hidden unless paused by an event, shows reason + Space hint, Space resumes.
func _test_pause_banner() -> void:
	print("Pause banner")
	var main := await _fresh_run()
	var hud: CanvasLayer = main.hud
	GameClock.set_speed_index(1)
	await get_tree().process_frame
	check(not hud.pause_banner.visible and hud.pause_banner_text() == "", "pause banner is hidden during normal play")
	var shade: ColorRect = hud.pause_backdrop
	var card: GlassPanel = hud.pause_card
	var texts := func() -> Array: return card.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	check(not shade.visible, "pause backdrop is hidden during normal play")

	GameClock.set_speed_index(0)
	await get_tree().process_frame
	check(not GameClock.is_event_paused() and not hud.pause_banner.visible, "pause banner is hidden on manual pause without an event reason")
	check(card.is_visible_in_tree() and "GAME PAUSED" in texts.call() and shade.material is ShaderMaterial, "a manual pause shows Game paused over the gray backdrop")
	check(InputSetup.key_name("game_pause") in texts.call(), "the pause card names the key that resumes")
	check(shade.mouse_filter == Control.MOUSE_FILTER_IGNORE and shade.get_index() < hud._bar_canvas.get_index(), "the pause backdrop sits under the HUD and lets the mouse through")

	GameClock.pause_for_event("Storm in 12 h")
	await get_tree().process_frame
	check(GameClock.is_event_paused() and hud.pause_banner.visible and hud.pause_banner_text() == "Paused: Storm in 12 h", "pause banner shows Paused: <reason> when paused by an event")
	check(hud._pause_hint.text.to_lower().contains("space"), "pause banner shows the Space hint")
	check(card.is_visible_in_tree(), "an event pause shows Game paused too")
	check(not card.get_global_rect().intersects(hud.pause_banner.get_global_rect()), "the pause card clears the event banner")

	GameSession.menu_open = true
	await get_tree().process_frame
	check(not hud.pause_banner.visible, "pause banner is hidden while the pause menu is open")
	check(not shade.visible, "pause backdrop is hidden while the pause menu is open")
	GameSession.menu_open = false
	await get_tree().process_frame
	check(hud.pause_banner.visible, "pause banner returns when the pause menu closes")

	var space := InputEventKey.new()
	space.keycode = KEY_SPACE
	space.pressed = true
	GameClock._unhandled_input(space)
	await get_tree().process_frame
	check(GameClock.speed_index == 1 and GameClock.pause_reason == "" and not hud.pause_banner.visible, "Space resumes from an event pause and hides the banner")
	check(not shade.visible, "resuming hides Game paused and the backdrop")

	var dlg: EventDialog = hud.event_dialog
	check(dlg.enqueue({"key": "banner_test:1:warn", "title": "Dust storm", "body": "Take cover.", "icon": "!"}, true), "event dialog opens for pause banner check")
	await get_tree().process_frame
	check(GameClock.is_event_paused() and GameClock.pause_reason == "Dust storm", "event dialog pauses GameClock with its title as pause_reason")
	check(hud.pause_banner.visible and hud.pause_banner_text() == "Paused: Dust storm", "pause banner displays while event dialog is open")
	dlg.dismiss()
	await get_tree().process_frame
	check(not GameClock.is_event_paused() and GameClock.pause_reason == "" and not hud.pause_banner.visible, "dismissing event dialog clears pause_reason and hides the banner")

	GameClock.set_speed_index(0)
	check(dlg.enqueue({"key": "banner_manual_pause:1:warn", "title": "Solar flare", "body": "Shields down.", "icon": "!"}, true), "event dialog opens while manually paused")
	dlg.dismiss()
	await get_tree().process_frame
	check(GameClock.speed_index == 0 and GameClock.pause_reason == "" and not hud.pause_banner.visible, "dismissing event dialog opened during manual pause keeps game paused without stale banner")

	await _free_run(main)
	GameClock.set_speed_index(0)


## #810: Ctrl+1, Ctrl+2 and Ctrl+3 (Cmd on macOS) set 1x, 2x and 3x, and the speed chip shows the change and pulses once.
func _test_speed_keys() -> void:
	print("Speed keys")
	var main := await _fresh_run()
	var hud: CanvasLayer = main.hud
	GameClock.set_speed_index(1)
	await get_tree().process_frame
	var keys := [[KEY_1, 1.0, "1x"], [KEY_2, 2.0, "2x"], [KEY_3, 3.0, "3x"]]
	var all_ok := true
	for row: Array in keys:
		var ev := InputEventKey.new()
		ev.keycode = row[0] as Key
		ev.ctrl_pressed = true
		ev.pressed = true
		GameClock._unhandled_input(ev)
		await get_tree().process_frame
		all_ok = all_ok and GameClock.speed() == float(row[1]) and hud.speed_chip_text() == String(row[2])
	check(all_ok, "Ctrl+1, Ctrl+2 and Ctrl+3 set 1x, 2x and 3x on GameClock and the speed chip")

	var ev2 := InputEventKey.new()
	ev2.keycode = KEY_2
	ev2.ctrl_pressed = true
	ev2.pressed = true
	GameClock.set_speed_index(1)
	GameClock._unhandled_input(ev2)
	hud._update_speed_chip(0.16)
	var mid_scale: float = hud.speed_chip.scale.x
	hud._update_speed_chip(0.32)
	var end_scale: float = hud.speed_chip.scale.x
	check(mid_scale > 1.05 and is_equal_approx(end_scale, 1.0), "speed chip pulses once on change and settles back to 1.0 (mid=%.2f end=%.2f)" % [mid_scale, end_scale])

	var bare_ok := true
	for key: Key in [KEY_1, KEY_2, KEY_3]:
		GameClock.set_speed_index(0 if key == KEY_1 else 1)
		var before := GameClock.speed_index
		await _send_key_tap(key)
		bare_ok = bare_ok and GameClock.speed_index == before
	check(bare_ok, "bare 1, 2 and 3 leave the game speed unchanged")

	var p: Player = main.get_node("Logic/Objects/Player1")
	main.world.note_item("iron_plate")
	p.open_menu()
	await get_tree().process_frame
	await get_tree().physics_frame
	GameClock.set_speed_index(1)
	var open_ids := p.menu.open_card_ids()
	await _send_key_tap(KEY_2)
	check(GameClock.speed_index == 1 and hud.speed_chip_text() == "1x", "bare 2 with build dock open leaves speed unchanged (speed=%d chip=%s)" % [GameClock.speed_index, hud.speed_chip_text()])
	check(open_ids.size() >= 2 and p.build_state == Player.BuildState.PLACING and p.placing_id == open_ids[1], "bare 2 with build dock open still picks the second card (state=%d placing=%s open=%s)" % [p.build_state, p.placing_id, str(open_ids)])
	p.close_build()
	p.remember_building("crate")
	p.remember_building("silo")  # so slot 2 has something a leaked Ctrl+2 would place
	await get_tree().process_frame
	await get_tree().physics_frame
	GameClock.set_speed_index(1)
	await _send_key_tap(KEY_2, true)
	check(GameClock.speed_index == 2 and p.build_state == Player.BuildState.NONE, "Ctrl+2 sets 2x and leaves the hotbar alone")
	p.open_menu()
	await get_tree().process_frame
	await get_tree().physics_frame
	await _send_key_tap(KEY_3, true)
	check(GameClock.speed_index == 3 and p.build_state == Player.BuildState.MENU, "Ctrl+3 sets 3x with the build dock open")

	await _free_run(main)
	GameClock.set_speed_index(0)


func _send_key_tap(key: Key, ctrl := false) -> void:
	var down := InputEventKey.new()
	down.keycode = key
	down.physical_keycode = key
	down.ctrl_pressed = ctrl
	down.pressed = true
	Input.parse_input_event(down)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var up := InputEventKey.new()
	up.keycode = key
	up.physical_keycode = key
	up.ctrl_pressed = ctrl
	up.pressed = false
	Input.parse_input_event(up)
	await get_tree().process_frame
	await get_tree().physics_frame


## #385 bullet 1: Each pause trigger pauses exactly once per event.
func _test_auto_pause_once_per_event() -> void:
	print("Auto-pause triggers")
	var saved := [
		GameSettings.auto_pause_storm_warning,
		GameSettings.auto_pause_arrival,
		GameSettings.auto_pause_goal,
		GameSettings.auto_pause_alert,
	]
	GameClock.clear_auto_pause_history()
	var cases := [
		[GameSettings.AUTO_PAUSE_STORM, "dust_storm:3:warn", "Dust storm approaching"],
		[GameSettings.AUTO_PAUSE_ARRIVAL, "arrival:Mira", "Mira arrived"],
		[GameSettings.AUTO_PAUSE_GOAL, "goal:first_ore", "Goal complete: First ore"],
		[GameSettings.AUTO_PAUSE_ALERT, "alert:drill_full", "Drill is full"],
	]

	# Off by default: none of the triggers pause.
	GameSettings.auto_pause_storm_warning = false
	GameSettings.auto_pause_arrival = false
	GameSettings.auto_pause_goal = false
	GameSettings.auto_pause_alert = false
	for row: Array in cases:
		GameClock.set_speed_index(1)
		var fired := GameClock.request_auto_pause(str(row[0]), str(row[1]), str(row[2]))
		check(not fired and not GameClock.is_paused(), "auto-pause off ignores %s" % str(row[0]))

	# On: each trigger pauses once per event key, and repeats do not re-pause.
	GameSettings.auto_pause_storm_warning = true
	GameSettings.auto_pause_arrival = true
	GameSettings.auto_pause_goal = true
	GameSettings.auto_pause_alert = true
	for row: Array in cases:
		var trigger := str(row[0])
		var key := str(row[1])
		var reason := str(row[2])
		GameClock.set_speed_index(1)
		var first := GameClock.request_auto_pause(trigger, key, reason)
		check(first and GameClock.is_event_paused() and GameClock.pause_reason == reason, "%s auto-pauses once with its reason" % trigger)
		GameClock.resume_from_pause()
		var second := GameClock.request_auto_pause(trigger, key, reason)
		check(not second and not GameClock.is_paused(), "%s does not pause again for the same event (%s)" % [trigger, key])
		var next_key := key + ":2"
		var third := GameClock.request_auto_pause(trigger, next_key, reason + " again")
		check(third and GameClock.is_event_paused(), "%s pauses once for a distinct new event (%s)" % [trigger, next_key])

	# Manual pause is not converted into an event pause when a trigger fires.
	GameClock.set_speed_index(1)
	GameClock.set_speed_index(0)
	var while_manual := GameClock.request_auto_pause(GameSettings.AUTO_PAUSE_GOAL, "goal:manual_check", "Goal complete: Manual")
	check(not while_manual and GameClock.is_paused() and not GameClock.is_event_paused(), "auto-pause leaves an active manual pause untouched")

	GameSettings.auto_pause_storm_warning = saved[0]
	GameSettings.auto_pause_arrival = saved[1]
	GameSettings.auto_pause_goal = saved[2]
	GameSettings.auto_pause_alert = saved[3]
	GameClock.clear_auto_pause_history()
	GameClock.set_speed_index(0)


## #385 bullet 2: Resume restores the previous speed.
func _test_auto_pause_resume_speed() -> void:
	print("Auto-pause resume speed")
	var prev_goal := GameSettings.auto_pause_goal
	GameSettings.auto_pause_goal = true
	GameClock.clear_auto_pause_history()

	GameClock.set_speed_index(1)
	var fired := GameClock.request_auto_pause(GameSettings.AUTO_PAUSE_GOAL, "goal:resume_1", "Goal complete: Resume")
	check(fired and GameClock.is_paused() and GameClock.resume_speed_index() == 1, "event auto-pause remembers the active speed index before pausing")
	# Pausing again while already paused must not overwrite the saved resume speed with 0.
	GameClock.pause_for_event("Second event")
	GameClock.set_speed_index(0)
	check(GameClock.resume_speed_index() == 1, "repeated pause does not lose the previous speed")
	GameClock.resume_from_pause()
	check(GameClock.speed_index == 1 and GameClock.speed() == 1.0 and not GameClock.is_event_paused(), "resume_from_pause restores the previous speed and clears pause_reason")

	# Space key resumes from an event pause to the saved speed.
	GameClock.request_auto_pause(GameSettings.AUTO_PAUSE_GOAL, "goal:resume_space", "Goal complete: Space")
	var space := InputEventKey.new()
	space.keycode = KEY_SPACE
	space.pressed = true
	GameClock._unhandled_input(space)
	check(GameClock.speed_index == 1 and GameClock.pause_reason == "", "Space restores the previous speed from an auto-pause")

	# Manual game_pause toggle also restores the saved speed.
	GameClock.set_speed_index(0)
	check(GameClock.resume_speed_index() == 1, "manual pause remembers the previous speed")
	GameClock.resume_from_pause()
	check(GameClock.speed_index == 1, "resuming from manual pause restores the previous speed")

	# 3x speed: auto-pause and manual pause both restore 3x.
	GameClock.set_speed_index(3)
	var fired_3x := GameClock.request_auto_pause(GameSettings.AUTO_PAUSE_GOAL, "goal:resume_3x", "Goal complete: 3x")
	check(fired_3x and GameClock.is_paused() and GameClock.resume_speed_index() == 3, "event auto-pause at 3x remembers speed index 3")
	GameClock.resume_from_pause()
	check(GameClock.speed_index == 3 and GameClock.speed() == 3.0 and not GameClock.is_event_paused(), "resuming from auto-pause restores 3x speed")
	GameClock.set_speed_index(0)
	check(GameClock.resume_speed_index() == 3, "manual pause at 3x remembers speed index 3")
	GameClock.resume_from_pause()
	check(GameClock.speed_index == 3 and GameClock.speed() == 3.0, "resuming from manual pause restores 3x speed")

	GameSettings.auto_pause_goal = prev_goal
	GameClock.clear_auto_pause_history()
	GameClock.set_speed_index(0)


## #385 bullet 3: Auto-pause settings persist across save/load.
func _test_auto_pause_settings_persist() -> void:
	print("Auto-pause settings persistence")
	var had_file := FileAccess.file_exists(GameSettings.path)
	var old_bytes := FileAccess.get_file_as_bytes(GameSettings.path) if had_file else PackedByteArray()
	var prev := [
		GameSettings.auto_pause_storm_warning,
		GameSettings.auto_pause_arrival,
		GameSettings.auto_pause_goal,
		GameSettings.auto_pause_alert,
	]

	GameSettings.auto_pause_storm_warning = true
	GameSettings.auto_pause_arrival = false
	GameSettings.auto_pause_goal = true
	GameSettings.auto_pause_alert = true
	GameSettings.save()

	GameSettings.auto_pause_storm_warning = false
	GameSettings.auto_pause_arrival = true
	GameSettings.auto_pause_goal = false
	GameSettings.auto_pause_alert = false
	GameSettings.load_and_apply()

	check(
		GameSettings.auto_pause_storm_warning == true
		and GameSettings.auto_pause_arrival == false
		and GameSettings.auto_pause_goal == true
		and GameSettings.auto_pause_alert == true,
		"auto-pause settings persist through save and load_and_apply"
	)

	# Restore the user's original settings file and in-memory flags.
	if had_file:
		var f := FileAccess.open(GameSettings.path, FileAccess.WRITE)
		if f != null:
			f.store_buffer(old_bytes)
			f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	GameSettings.auto_pause_storm_warning = prev[0]
	GameSettings.auto_pause_arrival = prev[1]
	GameSettings.auto_pause_goal = prev[2]
	GameSettings.auto_pause_alert = prev[3]


## #678: the menu was opened before the guest joined, so its title has to change while it is up.
func _test_menu_title(main: Node) -> void:
	await get_tree().process_frame
	var labels: Array = main.pause_menu.panel.find_children("*", "Label", true, false).map(
			func(l: Label) -> String: return l.text)
	check(main.pause_menu.is_open and labels.has(PauseMenu.ONLINE_TITLE) and not labels.has(PauseMenu.HOLD_TITLE),
		"online, the pause menu title does not say the colony is on hold (%s)" % [labels])


## #678: footsteps, ambience and music go on under your own menu while the clock runs.
func _test_menu_audio(main: Node) -> void:
	var music := main.get_node("Music") as Music
	var ambience := main.get_node("Ambience") as Ambience
	for i in BANNER_FRAMES:
		await get_tree().process_frame
	var steps := Footsteps.new()
	add_child(steps)
	var stepped := steps.walk(Footsteps.STRIDE, WorldGen.Region.RED_PLAINS)
	steps.queue_free()
	var full_music := is_equal_approx(music.gains[music.active_track], Music.LEVEL)
	check(main.pause_menu.is_open and GameClock.speed() == 1.0 and stepped and full_music and not ambience._last_paused,
		"online, footsteps, ambience and music keep playing under your own menu (step %s, music full %s, ambience paused %s)"
		% [stepped, full_music, ambience._last_paused])


## #706: a scan's ping gap and the chime's pitch streak run on under your own menu while the clock runs.
func _test_menu_sound_timers(main: Node) -> void:
	var ping := ScannerPing.new()
	var chime := PickupChime.new()
	add_child(ping)
	add_child(chime)
	ping.play_find(false)
	chime.next_pitch()
	for i in BANNER_FRAMES:
		await get_tree().process_frame
	check(main.pause_menu.is_open and ping._cooldown == 0.0 and chime.idle_time > 0.0,
		"online, scan pings and pickup chimes keep running under your own menu (ping gap left %.2f s, chime idle %.2f s)"
		% [ping._cooldown, chime.idle_time])
	ping.queue_free()
	chime.queue_free()
