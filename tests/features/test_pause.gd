extends "res://tests/test_base.gd"
## The pause menu.


func run() -> bool:
	await _test_pause_menu()
	await _test_pause_banner()
	await _test_speed_keys()
	return true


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
	main.queue_free()
	await get_tree().process_frame
	GameClock.set_speed_index(0)


## Event pause banner (#386): hidden unless paused by an event, shows reason + Space hint, Space resumes.
func _test_pause_banner() -> void:
	print("Pause banner")
	var main := await _fresh_run()
	var hud: CanvasLayer = main.hud
	GameClock.set_speed_index(1)
	await get_tree().process_frame
	check(not hud.pause_banner.visible and hud.pause_banner_text() == "", "pause banner is hidden during normal play")

	GameClock.set_speed_index(0)
	await get_tree().process_frame
	check(not GameClock.is_event_paused() and not hud.pause_banner.visible, "pause banner is hidden on manual pause without an event reason")

	GameClock.pause_for_event("Storm in 12 h")
	await get_tree().process_frame
	check(GameClock.is_event_paused() and hud.pause_banner.visible and hud.pause_banner_text() == "Paused: Storm in 12 h", "pause banner shows Paused: <reason> when paused by an event")
	check(hud._pause_hint.text.to_lower().contains("space"), "pause banner shows the Space hint")

	GameSession.menu_open = true
	await get_tree().process_frame
	check(not hud.pause_banner.visible, "pause banner is hidden while the pause menu is open")
	GameSession.menu_open = false
	await get_tree().process_frame
	check(hud.pause_banner.visible, "pause banner returns when the pause menu closes")

	var space := InputEventKey.new()
	space.keycode = KEY_SPACE
	space.pressed = true
	GameClock._unhandled_input(space)
	await get_tree().process_frame
	check(GameClock.speed_index == 1 and GameClock.pause_reason == "" and not hud.pause_banner.visible, "Space resumes from an event pause and hides the banner")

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

	main.queue_free()
	await get_tree().process_frame
	GameClock.set_speed_index(0)


## #384: Keys 1, 2 and 3 set 1x, 2x and 3x, and the speed chip shows the change and pulses once.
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
		ev.pressed = true
		GameClock._unhandled_input(ev)
		await get_tree().process_frame
		all_ok = all_ok and GameClock.speed() == float(row[1]) and hud.speed_chip_text() == String(row[2])
	check(all_ok, "keys 1, 2 and 3 set 1x, 2x and 3x on GameClock and the speed chip")

	var ev2 := InputEventKey.new()
	ev2.keycode = KEY_2
	ev2.pressed = true
	GameClock._unhandled_input(ev2)
	hud._update_speed_chip(0.16)
	var mid_scale: float = hud.speed_chip.scale.x
	hud._update_speed_chip(0.32)
	var end_scale: float = hud.speed_chip.scale.x
	check(mid_scale > 1.05 and is_equal_approx(end_scale, 1.0), "speed chip pulses once on change and settles back to 1.0 (mid=%.2f end=%.2f)" % [mid_scale, end_scale])

	var ctrl2 := InputEventKey.new()
	ctrl2.keycode = KEY_2
	ctrl2.ctrl_pressed = true
	ctrl2.pressed = true
	GameClock.set_speed_index(1)
	GameClock._unhandled_input(ctrl2)
	check(GameClock.speed() == 1.0, "Ctrl+2 does not change game speed")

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
	await get_tree().process_frame
	await get_tree().physics_frame
	GameClock.set_speed_index(1)
	await _send_key_tap(KEY_2)
	check(GameClock.speed_index == 2 and hud.speed_chip_text() == "2x", "bare 2 with build dock closed sets speed to 2x")

	main.queue_free()
	await get_tree().process_frame
	GameClock.set_speed_index(0)


func _send_key_tap(key: Key) -> void:
	var down := InputEventKey.new()
	down.keycode = key
	down.physical_keycode = key
	down.pressed = true
	Input.parse_input_event(down)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var up := InputEventKey.new()
	up.keycode = key
	up.physical_keycode = key
	up.pressed = false
	Input.parse_input_event(up)
	await get_tree().process_frame
	await get_tree().physics_frame
