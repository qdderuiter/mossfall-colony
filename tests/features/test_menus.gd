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
	# #449: four tabs (Video, Audio, Controls, Gameplay), helper description, and Reset Defaults.
	check(menu._settings_tab_pages.size() == 4 and menu.settings_tab_index() == 0, "settings opens on VIDEO tab with 4 tabs")
	check(menu._panel.find_child("VideoTab", true, false).visible and not menu._panel.find_child("AudioTab", true, false).visible,
		"VIDEO tab is visible and AUDIO tab is hidden initially")
	menu.select_settings_tab(1)
	check(menu.settings_tab_index() == 1 and menu._panel.find_child("AudioTab", true, false).visible,
		"switching to AUDIO tab shows the four volume sliders and alert chime")
	menu.select_settings_tab(2)
	check(menu._panel.find_child("ControlsTab", true, false).visible, "CONTROLS tab is reachable")
	menu.select_settings_tab(3)
	check(menu._panel.find_child("GameplayTab", true, false).visible, "GAMEPLAY tab is reachable")
	var saved_vol := GameSettings.master_volume
	var saved_lamps := GameSettings.machine_lamps
	GameSettings.master_volume = 0.25
	GameSettings.machine_lamps = false
	GameSettings.reset_defaults()
	check(is_equal_approx(GameSettings.master_volume, 0.8) and GameSettings.machine_lamps,
		"reset_defaults restores master_volume and machine_lamps")
	GameSettings.master_volume = saved_vol
	GameSettings.machine_lamps = saved_lamps
	GameSettings.save()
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
