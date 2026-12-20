extends "res://tests/test_base.gd"
## The pause menu.


func run() -> bool:
	await _test_pause_menu()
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
