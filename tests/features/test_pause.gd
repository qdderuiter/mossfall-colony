extends "res://tests/test_base.gd"
## The pause menu.


func run() -> bool:
	await _test_pause_menu()
	await _test_pause_banner()
	await _test_speed_keys()
	await _test_auto_pause_once_per_event()
	await _test_auto_pause_resume_speed()
	await _test_auto_pause_settings_persist()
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
	var had_file := FileAccess.file_exists(GameSettings.PATH)
	var old_bytes := FileAccess.get_file_as_bytes(GameSettings.PATH) if had_file else PackedByteArray()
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
		var f := FileAccess.open(GameSettings.PATH, FileAccess.WRITE)
		if f != null:
			f.store_buffer(old_bytes)
			f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.PATH))
	GameSettings.auto_pause_storm_warning = prev[0]
	GameSettings.auto_pause_arrival = prev[1]
	GameSettings.auto_pause_goal = prev[2]
	GameSettings.auto_pause_alert = prev[3]
