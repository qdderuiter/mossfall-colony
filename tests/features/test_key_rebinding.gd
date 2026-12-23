extends "res://tests/test_base.gd"
## Rebinding keys in the Controls tab (#300), and the hints that name them (#659).


func run() -> bool:
	await _test_key_rebinding()
	await _test_key_hints()
	await _test_pad_back_while_rebinding()
	return true


func _test_key_rebinding() -> void:
	print("Key rebinding (#300)")
	var saved_bindings := GameSettings.key_bindings.duplicate()
	InputSetup.reset_key_bindings()
	var host := VBoxContainer.new()
	add_child(host)
	var panel := SettingsPanel.build_into(host, func() -> void: pass, func(_tab: int) -> void: pass, 2)
	await get_tree().process_frame
	var tab: ControlsTab = host.find_child("ControlsTab", true, false)

	var every_action: Array[String] = []
	for action: String in InputMap.get_actions():
		var ours := action.begins_with("p1_") or action.begins_with("p2_") or action.begins_with("hotbar_") \
				or InputSetup.SHARED_KEYS.has(action)
		var pad_only := InputSetup.PAD_ONLY.any(func(name: String) -> bool: return action.ends_with("_" + name))
		if ours and not pad_only and not action.ends_with("_" + InputSetup.LEAVE):
			every_action.append(action)
	var stuck: Array[String] = []
	for action: String in every_action:
		if not tab.key_buttons.has(action):
			stuck.append(action)
			continue
		(tab.key_buttons[action] as Button).pressed.emit()
		_press(KEY_F7)
		if not _has_key(action, KEY_F7):
			stuck.append(action)
		tab.reset_button.pressed.emit()
	check(every_action.size() == InputSetup.rebindable_actions().size() and stuck.is_empty(),
		"every action in input_setup.gd can be rebound from the Controls tab (%d actions, stuck=%s)" % [every_action.size(), stuck])

	var hint_before := InputSetup.with_keys("{build}")
	(tab.key_buttons["p1_build"] as Button).pressed.emit()
	_press(KEY_Z)  # toggle_zones holds Z
	var warned := tab.swap_button.visible and "already used by Zones" in tab.prompt.text and _has_key("p1_build", KEY_B)
	tab.swap_button.pressed.emit()
	check(warned and _has_key("p1_build", KEY_Z) and _has_key("toggle_zones", KEY_B) and not _has_key("toggle_zones", KEY_Z),
		"a key already in use warns, and SWAP trades the two keys")
	check(hint_before == "B" and InputSetup.with_keys("{build}") == "Z", "hint texts name the new key right after a rebind")

	(tab.key_buttons["hotbar_1"] as Button).pressed.emit()
	_press(KEY_MASK_SHIFT | KEY_J)
	tab.reset_button.pressed.emit()
	check(GameSettings.key_bindings.is_empty() and _has_key("p1_build", KEY_B) and _has_key("toggle_zones", KEY_Z)
			and _has_key("hotbar_1", KEY_MASK_CTRL | KEY_1) and _has_key("p1_use", KEY_E)
			and (tab.key_buttons["p1_use"] as Button).text == "Space / E",
		"RESET KEYS puts every default key back")

	(tab.key_buttons["p1_slow"] as Button).pressed.emit()
	_press(KEY_CTRL)  # a lone modifier
	(tab.key_buttons["p2_use"] as Button).pressed.emit()
	_press(KEY_J)
	var written := ConfigFile.new()
	var on_disk := written.load(GameSettings.path) == OK and written.has_section_key("controls", "p2_use")
	GameSettings.key_bindings.clear()
	InputSetup.apply_key_bindings()
	var cleared := _has_key("p2_use", KEY_ENTER)
	GameSettings.load_and_apply()
	check(on_disk and cleared and _has_key("p2_use", KEY_J) and _has_key("p1_slow", KEY_CTRL)
			and InputSetup.join_text(InputSetup.KEYS_RIGHT) == "J"
			and InputSetup.device_of(_key_event(KEY_J, true)) == InputSetup.KEYS_RIGHT,
		"rebound keys are saved in settings.cfg and load back")

	InputSetup.rebind("p2_use", KEY_MASK_CTRL | KEY_J)
	var combo := _key_event(KEY_MASK_CTRL | KEY_J, true)
	var plain := _key_event(KEY_J, true)
	check(InputSetup.device_of(combo) == InputSetup.KEYS_RIGHT and InputSetup.is_join_press(combo, InputSetup.KEYS_RIGHT)
			and InputSetup.device_of(plain) == "" and not InputSetup.is_join_press(plain, InputSetup.KEYS_RIGHT),
		"player 2 can join with a Use key rebound to a combo")

	panel.select_tab(0)
	host.queue_free()
	InputSetup.reset_key_bindings()
	GameSettings.key_bindings = saved_bindings
	InputSetup.apply_key_bindings()
	GameSettings.save()


## #700: pad B while the tab waits for a key drops the capture and leaves the settings panel open.
func _test_pad_back_while_rebinding() -> void:
	print("Pad B while rebinding (#700)")
	var menu: Control = load("res://scenes/menu/main_menu.tscn").instantiate()
	add_child(menu)
	await get_tree().process_frame
	menu._on_settings()
	menu.select_settings_tab(SettingsPanel.TAB_NAMES.find("CONTROLS"))
	await get_tree().process_frame  # the menu focuses its tab button a frame late
	var tab: ControlsTab = menu.find_child("ControlsTab", true, false)
	var button: Button = tab.key_buttons["p1_build"]
	button.pressed.emit()
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = JOY_BUTTON_B
		event.pressed = down
		get_viewport().push_input(event)
	await get_tree().process_frame
	var still_open: bool = is_instance_valid(tab) and tab.is_visible_in_tree()
	check(still_open and tab.prompt.text == ControlsTab.IDLE_TEXT and not tab.cancel_button.visible and button.has_focus(),
		"pad B while waiting for a key cancels only the rebinding (settings open=%s)" % still_open)
	menu.queue_free()
	await get_tree().process_frame


## #659: prompts, goal hints and the H help name the keys bound now, each player's own.
func _test_key_hints() -> void:
	print("Key hints follow rebinding (#659)")
	var saved_bindings := GameSettings.key_bindings.duplicate()
	InputSetup.reset_key_bindings()
	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	main.coop.join(InputSetup.KEYS_RIGHT)
	main.coop.finish_join(main.coop.overlay.picker_choice())
	var p2: Player = main.coop.player(2)
	InputSetup.rebind("p1_load", KEY_J)
	InputSetup.rebind("p2_load", KEY_PAGEUP)
	InputSetup.rebind("toggle_help", KEY_F7)
	var crate := world.place_building("crate", _spot_near(world, "crate", world.gen.spawn_cell + Vector2i(12, 12)))
	p.inventory.add("regolith", 1)
	p2.inventory.add("regolith", 1)
	var prompt := crate.use_hint(p)
	var prompt2 := crate.use_hint(p2)
	var chip: String = main.hud.compact_use_hint(prompt2)
	p.log_open = true
	await get_tree().process_frame
	await get_tree().process_frame
	var goal_shown: bool = main.hud.colony_log.find_children("*", "Label", true, false).any(
		func(label: Label) -> bool: return "press J to auto-load" in label.text)
	var help: String = main.hud.help_text()
	check(prompt.begins_with("J: store what you carry") and prompt2.begins_with("PageUp: store what you carry")
			and chip.begins_with("[PageUp] Store") and goal_shown and "\nJ  load a machine" in help
			and "F7  close this help" in help and main.hud.badge_text().begins_with("F7 help"),
		"prompts, goal hints and the H help name each player's bound keys (%s | %s | %s | goal=%s)" % [prompt, prompt2, chip, goal_shown])
	var saved_goal_pause := GameSettings.auto_pause_goal
	GameSettings.auto_pause_goal = true
	InputSetup.rebind("toggle_zones", KEY_F8)
	GameClock.set_speed_index(1)  # an event pause never takes over a manual one
	main.goals.goal_done.emit(Goals.row("zones"), {})
	await get_tree().process_frame
	var banner: String = main.hud.pause_banner_text()
	check(banner == "Paused: Goal complete: Open the zone view with F8",
		"the goal auto-pause banner names the bound zones key (%s)" % banner)
	GameClock.resume_from_pause()
	GameSettings.auto_pause_goal = saved_goal_pause
	main.queue_free()
	await get_tree().process_frame
	InputSetup.reset_key_bindings()
	GameSettings.key_bindings = saved_bindings
	InputSetup.apply_key_bindings()


## A key press and release as the engine delivers it, `code` with its modifier mask.
func _press(code: int) -> void:
	for down: bool in [true, false]:
		get_viewport().push_input(_key_event(code, down))


func _key_event(code: int, down: bool) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = (code & KEY_CODE_MASK) as Key
	event.ctrl_pressed = code & KEY_MASK_CTRL != 0
	event.shift_pressed = code & KEY_MASK_SHIFT != 0
	event.pressed = down
	return event


## Whether the InputMap, which the game reads, has `code` on `action`.
func _has_key(action: String, code: int) -> bool:
	return InputMap.action_get_events(action).any(func(e: InputEvent) -> bool:
		return e is InputEventKey and (e as InputEventKey).get_physical_keycode_with_modifiers() == code)
