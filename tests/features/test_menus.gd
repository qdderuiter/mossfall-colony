extends "res://tests/test_base.gd"
## Main menu, settings and save slots.


func run() -> bool:
	await _test_menus()
	return true


func _test_menus() -> void:
	print("Colonist sprite")
	var cs := ColonistSprite.new()
	check(cs.hframes * 256 == cs.texture.get_width() and cs.vframes * 256 == cs.texture.get_height(), "sprite sheet is 9x8 cells of 256px")
	cs.direction = 6
	check(cs.frame == 6 * ColonistSprite.COLS, "each direction shows its row's idle frame")
	cs.suit_color = Color.RED
	check((cs.material as ShaderMaterial).get_shader_parameter("suit_color") == Color.RED, "suit color reaches the recolor shader")
	cs.free()

	print("Menus")
	var menu: Control = load("res://scenes/menu/main_menu.tscn").instantiate()
	add_child(menu)
	await get_tree().process_frame
	var labels := []
	for b in menu.buttons.values():
		labels.append(b.text)
	check(labels == ["SINGLE PLAYER", "MULTIPLAYER", "SETTINGS", "QUIT"], "main menu has the four options %s" % [labels])
	check(not menu.buttons.has("continue") and not menu.buttons.has("load"), "no Continue or Load game without a save")
	check(menu.buttons.values().all(func(b: NeonButton) -> bool: return b.subtitle != ""), "every main menu button has a subtitle")
	check(menu._panel == null and menu._menu.get_child(0) is OrbitPath, "the orbit line sits behind the main menu buttons")
	for action in InputSetup.ACTIONS:
		var bindings := InputMap.action_get_events("p2_" + action)
		check(not bindings.is_empty(), "player two binding: " + action)
	menu._on_multi()
	var options: Array = menu._panel.find_children("*", "Button", true, false)
	check(options.size() == 3 and options[0].disabled and options[1].disabled, "co-op and online remain disabled")
	menu._close_panel()
	menu._on_settings()
	await get_tree().process_frame
	check(menu._panel is GlassPanel and not menu._menu.visible, "settings panel opens in place of the menu")
	# #449: four tabs (Video, Audio, Controls, Gameplay), real control assertions, PauseMenu sharing, helper desc, and full Reset Defaults restore.
	var video_tab: Control = menu._panel.find_child("VideoTab", true, false)
	var audio_tab: Control = menu._panel.find_child("AudioTab", true, false)
	var controls_tab: Control = menu._panel.find_child("ControlsTab", true, false)
	var gameplay_tab: Control = menu._panel.find_child("GameplayTab", true, false)
	check(menu._settings_panel != null and menu._settings_panel.tab_pages.size() == 4 and menu.settings_tab_index() == 0,
		"settings opens on VIDEO tab with 4 tabs")
	check(video_tab.visible and not audio_tab.visible and not controls_tab.visible and not gameplay_tab.visible,
		"VIDEO tab is visible and other tabs are hidden initially")
	var video_labels := video_tab.find_children("*", "CheckButton", true, false).map(func(c: Node) -> String: return (c as CheckButton).text)
	for want: String in ["FULLSCREEN", "V-SYNC", "SHOW FPS (F3)", "ALWAYS SHOW NAMES", "FLOATING NUMBERS", "MACHINE LAMPS"]:
		check(want in video_labels, "VIDEO tab has toggle: " + want)
	var ui_scale_slider: HSlider = video_tab.find_child("UiScaleSlider", true, false)
	var ui_scale_label: Label = video_tab.find_child("UiScaleSliderValue", true, false)
	var steps_ok := ui_scale_slider != null and is_equal_approx(ui_scale_slider.min_value, 0.8) and is_equal_approx(ui_scale_slider.max_value, 1.5) and is_equal_approx(ui_scale_slider.step, 0.1)
	if steps_ok:
		var saved_ui_scale := GameSettings.ui_scale
		for pct in [80, 90, 100, 110, 120, 130, 140, 150]:
			var target := float(pct) / 100.0
			ui_scale_slider.value = target
			steps_ok = steps_ok and is_equal_approx(GameSettings.ui_scale, target) and ui_scale_label != null and ui_scale_label.text == "%d%%" % pct
		GameSettings.ui_scale = saved_ui_scale
		GameSettings.apply()
	check(steps_ok, "UI scale slider selects 80% to 150% in 10% steps")
	var saved_clamp_scale := GameSettings.ui_scale
	GameSettings.ui_scale = 0.5
	var low_clamped := GameSettings.ui_scale
	GameSettings.ui_scale = 2.0
	var high_clamped := GameSettings.ui_scale
	GameSettings.ui_scale = 1.23
	var mid_snapped := GameSettings.ui_scale
	GameSettings.ui_scale = saved_clamp_scale
	GameSettings.apply()
	check(is_equal_approx(low_clamped, 0.8) and is_equal_approx(high_clamped, 1.5) and is_equal_approx(mid_snapped, 1.2)
		and is_equal_approx(GameSettings.clamp_ui_scale(0.1), 0.8) and is_equal_approx(GameSettings.clamp_ui_scale(3.0), 1.5),
		"UI scale clamps to 80%-150% and snaps to 10% steps")
	var hint_opt: OptionButton = video_tab.find_child("HintTextSizeOption", true, false)
	var hint_items: Array[String] = []
	if hint_opt != null:
		for i in hint_opt.item_count:
			hint_items.append(String(hint_opt.get_item_metadata(i)))
	var hint_ok := hint_opt != null and hint_items == ["small", "normal", "large"]
	if hint_ok:
		var saved_hint_size := GameSettings.hint_text_size
		var overlay := GoalOverlay.new()
		var sizes: Array[int] = []
		for i in hint_opt.item_count:
			hint_opt.select(i)
			hint_opt.item_selected.emit(i)
			hint_ok = hint_ok and GameSettings.hint_text_size == hint_items[i] and overlay.hint_font_size() == int(GameSettings.HINT_TEXT_PX[hint_items[i]])
			sizes.append(overlay.hint_font_size())
		hint_ok = hint_ok and sizes[0] < sizes[1] and sizes[1] < sizes[2]
		GameSettings.hint_text_size = "huge"
		hint_ok = hint_ok and GameSettings.hint_text_size == GameSettings.HINT_TEXT_NORMAL
		overlay.free()
		GameSettings.hint_text_size = saved_hint_size
		GameSettings.apply()
		GameSettings.save()
	check(hint_ok, "Settings offers hint text size small, normal and large, and the hint line follows the choice")
	menu.select_settings_tab(1)
	check(menu.settings_tab_index() == 1 and audio_tab.visible, "switching to AUDIO tab shows AUDIO page")
	var sliders := audio_tab.find_children("*", "HSlider", true, false).map(func(c: Node) -> String: return c.name)
	check(sliders == ["MASTERSlider", "MUSICSlider", "AMBIENCESlider", "SFXSlider"],
		"AUDIO tab exposes the four volume sliders (%s)" % [sliders])
	var audio_cbs := audio_tab.find_children("*", "CheckButton", true, false).map(func(c: Node) -> String: return (c as CheckButton).text)
	check("SOFT CHIME FOR NEW ALERTS" in audio_cbs, "AUDIO tab has SOFT CHIME FOR NEW ALERTS toggle")
	menu.select_settings_tab(2)
	check(controls_tab.visible and controls_tab.find_children("*", "Label", true, false).size() >= SettingsPanel.controls_rows().size() * 2,
		"CONTROLS tab lists live action/key pairs from InputSetup")
	# Keyboard tab switching (E / Right forward, Q / Left backward)
	menu.select_settings_tab(0)
	var ev_right := InputEventKey.new()
	ev_right.pressed = true
	ev_right.keycode = KEY_RIGHT
	menu._settings_panel.tab_buttons[0].gui_input.emit(ev_right)
	check(menu.settings_tab_index() == 1, "Right arrow advances from VIDEO to AUDIO tab")
	var ev_e := InputEventKey.new()
	ev_e.pressed = true
	ev_e.keycode = KEY_E
	menu._settings_panel.tab_buttons[1].gui_input.emit(ev_e)
	check(menu.settings_tab_index() == 2, "E key advances from AUDIO to CONTROLS tab")
	var ev_q := InputEventKey.new()
	ev_q.pressed = true
	ev_q.keycode = KEY_Q
	menu._settings_panel.tab_buttons[2].gui_input.emit(ev_q)
	check(menu.settings_tab_index() == 1, "Q key moves back from CONTROLS to AUDIO tab")
	var ev_left := InputEventKey.new()
	ev_left.pressed = true
	ev_left.keycode = KEY_LEFT
	menu._settings_panel.tab_buttons[1].gui_input.emit(ev_left)
	check(menu.settings_tab_index() == 0, "Left arrow moves back from AUDIO to VIDEO tab")
	menu.select_settings_tab(3)
	var gp_cbs := gameplay_tab.find_children("*", "CheckButton", true, false).map(func(c: Node) -> String: return (c as CheckButton).text)
	check(gameplay_tab.visible and "ADJACENT HAND-OFF" in gp_cbs and "CHATTER" in gp_cbs and "SEASONS" in gp_cbs and gp_cbs.size() == 3 + Alerts.ALERTS.size(),
		"GAMEPLAY tab has ADJACENT HAND-OFF, CHATTER, SEASONS, and alert filters")
	# Focus updates helper description
	var desc_lbl: Label = menu._panel.find_child("SettingsDescLabel", true, false)
	var first_cb := video_tab.find_children("*", "CheckButton", true, false)[0] as Control
	first_cb.focus_entered.emit()
	check(desc_lbl.text.contains("fullscreen"), "focusing a row updates SettingsDescLabel (%s)" % desc_lbl.text)
	# Snapshot & restore ALL GameSettings fields around reset_defaults so developer settings.cfg is untouched
	var snap := {
		"master": GameSettings.master_volume, "music": GameSettings.music_volume,
		"ambience": GameSettings.ambience_volume, "sfx": GameSettings.sfx_volume,
		"fullscreen": GameSettings.fullscreen, "vsync": GameSettings.vsync,
		"always_names": GameSettings.always_names, "show_fps": GameSettings.show_fps,
		"floating_numbers": GameSettings.floating_numbers, "machine_lamps": GameSettings.machine_lamps,
		"hint_text_size": GameSettings.hint_text_size,
		"muted_alerts": GameSettings.muted_alerts.duplicate(), "alert_chime": GameSettings.alert_chime,
		"adjacent_handoff": GameSettings.adjacent_handoff, "seasons": GameSettings.seasons,
		"ui_scale": GameSettings.ui_scale,
		"pinned_recipes": GameSettings.pinned_recipes.duplicate(),
	}
	GameSettings.master_volume = 0.25
	GameSettings.music_volume = 0.25
	GameSettings.ambience_volume = 0.25
	GameSettings.sfx_volume = 0.25
	GameSettings.fullscreen = false
	GameSettings.vsync = false
	GameSettings.always_names = true
	GameSettings.show_fps = true
	GameSettings.floating_numbers = false
	GameSettings.machine_lamps = false
	GameSettings.ui_scale = 1.4
	GameSettings.pinned_recipes = ["iron_ingot"]
	GameSettings.hint_text_size = GameSettings.HINT_TEXT_LARGE
	GameSettings.muted_alerts = ["low_power"]
	GameSettings.alert_chime = true
	GameSettings.adjacent_handoff = false
	GameSettings.reset_defaults()
	var reset_ok := (
		is_equal_approx(GameSettings.master_volume, 0.8)
		and is_equal_approx(GameSettings.music_volume, 0.7)
		and is_equal_approx(GameSettings.ambience_volume, 0.8)
		and is_equal_approx(GameSettings.sfx_volume, 0.8)
		and GameSettings.fullscreen
		and GameSettings.vsync
		and not GameSettings.always_names
		and not GameSettings.show_fps
		and GameSettings.floating_numbers
		and GameSettings.machine_lamps
		and is_equal_approx(GameSettings.ui_scale, GameSettings.UI_SCALE_DEFAULT)
		and GameSettings.pinned_recipes.is_empty()
		and GameSettings.hint_text_size == GameSettings.HINT_TEXT_DEFAULT
		and GameSettings.muted_alerts.is_empty()
		and not GameSettings.alert_chime
		and GameSettings.adjacent_handoff
	)
	check(reset_ok, "reset_defaults restores all 16 player-facing settings")
	GameSettings.master_volume = snap.master
	GameSettings.music_volume = snap.music
	GameSettings.ambience_volume = snap.ambience
	GameSettings.sfx_volume = snap.sfx
	GameSettings.fullscreen = snap.fullscreen
	GameSettings.vsync = snap.vsync
	GameSettings.always_names = snap.always_names
	GameSettings.show_fps = snap.show_fps
	GameSettings.floating_numbers = snap.floating_numbers
	GameSettings.machine_lamps = snap.machine_lamps
	GameSettings.ui_scale = snap.ui_scale
	GameSettings.pinned_recipes = snap.pinned_recipes
	GameSettings.hint_text_size = snap.hint_text_size
	GameSettings.muted_alerts = snap.muted_alerts
	GameSettings.alert_chime = snap.alert_chime
	GameSettings.adjacent_handoff = snap.adjacent_handoff
	GameSettings.seasons = snap.seasons
	GameSettings.apply()
	GameSettings.save()
	# Verify PauseMenu opens the same shared SettingsPanel
	var pm := PauseMenu.new()
	add_child(pm)
	pm._show_settings(0)
	check(pm._settings_panel != null and pm._settings_panel.tab_pages.size() == 4,
		"PauseMenu opens the shared 4-tab SettingsPanel")
	pm.queue_free()
	menu.select_settings_tab(0)
	menu._close_panel()
	check(menu._panel == null and menu._menu.visible, "back closes the settings panel")
	menu.queue_free()
	await get_tree().process_frame
	SaveSystem.write(1, {"world": {}, "players": [], "summary": {}})
	var menu2: Control = load("res://scenes/menu/main_menu.tscn").instantiate()
	add_child(menu2)
	await get_tree().process_frame
	check(menu2.buttons.has("continue") and menu2.buttons.has("load") and menu2.buttons.keys()[0] == "continue", "with a save the main menu shows Continue first, and Load game")
	menu2._on_load()
	await get_tree().process_frame
	var load_list: SaveSlotList = menu2._panel.get_child(0).get_child(1)
	var ys := {}
	for card: NeonButton in load_list.buttons.values():
		ys[card.get_global_rect().position.y] = true
	check(load_list.buttons.size() == 4 and ys.size() == 1 and load_list.buttons[0] is SlotCard, "four save slots lay out as one row of cards")
	check(menu2._panel != null and not menu2._menu.visible, "Load game opens the slot panel")
	menu2.queue_free()
	SaveSystem.delete(1)

	check(GameSession.character_for(1).id == Characters.PRESETS[0].id, "default character is the first preset")
	var sel: Control = load("res://scenes/menu/character_select.tscn").instantiate()
	add_child(sel)
	await get_tree().process_frame
	check(sel.cards.size() == Characters.PRESETS.size(), "one card per preset character")
	sel._on_card_pressed(sel.cards[2])
	check(sel.selected == sel.cards[2] and sel.cards[2].selected, "clicking a card selects it")
	GameSession.set_character(1, sel.selected.character.id)
	check(GameSession.character_for(1).id == Characters.PRESETS[2].id, "chosen character is remembered for the game")
	sel.queue_free()
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.world_seed = 7
	add_child(game)
	await get_tree().process_frame
	var p: Player = game.get_node("Logic/Objects/Player1")
	check(p.suit_color == Characters.PRESETS[2].suit, "player spawns in the chosen suit color")
	game.queue_free()
	await get_tree().process_frame
	GameSession.character_ids.clear()

	# #379: Game options screen between character select and game
	print("Game options (#379)")
	var prev_rules: Dictionary = GameSession.rules.duplicate(true)
	var prev_seed: int = GameSession.world_seed
	var opts: Control = load("res://scenes/menu/game_options.tscn").instantiate()
	add_child(opts)
	await get_tree().process_frame
	var all_descs_ok := true
	for pid: String in GameRules.preset_ids():
		var desc_node: Label = opts.preset_descriptions.get(pid)
		var expected_desc: String = str(GameRules.preset(pid)["description"])
		if desc_node == null or not desc_node.visible or desc_node.text != expected_desc:
			all_descs_ok = false
	check(all_descs_ok and opts.seed_input is LineEdit and opts.seed_input.visible and opts.back_button is NeonButton and opts.CHARACTER_SELECT == "res://scenes/menu/character_select.tscn",
		"options screen shows a description per preset, the seed field, and Back targets character select (#379)")
	opts.select_preset("challenge")
	opts.seed_input.text = "42"
	opts.apply_to_session()
	check(GameSession.rules["id"] == "challenge" and GameSession.world_seed == 42,
		"options screen applies selected preset and world seed to GameSession (#379)")
	opts.wildlife_toggle.button_pressed = true
	opts._on_wildlife_toggled(true)
	check(opts.wildlife_toggle.disabled and not GameRules.wildlife_enabled(GameSession.rules) and not GameRules.WILDLIFE_SUPPORTED,
		"wildlife richness is a guarded no-op until #163 unblocks (#379)")
	opts.queue_free()
	await get_tree().process_frame
	GameSession.rules = prev_rules
	GameSession.world_seed = prev_seed
