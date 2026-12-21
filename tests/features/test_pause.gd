extends "res://tests/test_base.gd"
## The pause menu.


func run() -> bool:
	await _test_pause_menu()
	await _test_pause_banner()
	return true


## Esc opens the pause menu only when nothing else is open; Esc again closes it.
func _test_pause_menu() -> void:
	print("Pause menu")
	var main := await _fresh_run()
	GameClock.set_speed_index(1)
	check(GameClock.SPEEDS == [0.0, 1.0], "GameClock only supports pause (0x) and normal play (1x)")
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
