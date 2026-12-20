extends "res://tests/test_base.gd"
## Main menu, settings and save slots.


func run() -> bool:
	await _test_menus()
	return true


func _test_menus() -> void:
	print("Colonist sprite")
	check(ColonistSprite.direction_for(Vector2.DOWN) == 0 and ColonistSprite.direction_for(Vector2.RIGHT) == 2 \
		and ColonistSprite.direction_for(Vector2.UP) == 4 and ColonistSprite.direction_for(Vector2.LEFT) == 6 \
		and ColonistSprite.direction_for(Vector2(1, 1)) == 1 and ColonistSprite.direction_for(Vector2(-1, 1)) == 7, \
		"movement directions map to the right sprite rows")
	var cs := ColonistSprite.new()
	check(cs.hframes * 256 == cs.texture.get_width() and cs.vframes * 256 == cs.texture.get_height(), "sprite sheet is 9x8 cells of 256px")
	cs.face(Vector2.LEFT)
	cs.move(0.0)
	check(cs.frame == 6 * ColonistSprite.COLS, "standing still shows the idle frame")
	var seen := {}
	for i in 16:
		cs.move(ColonistSprite.WALK_CYCLE_PX / 16.0)
		seen[cs.frame] = true
	check(seen.size() == ColonistSprite.WALK_FRAMES and not seen.has(6 * ColonistSprite.COLS), "walking cycles through all 8 walk frames")
	cs.swing(0.0, Vector2.RIGHT)
	check(cs.mining and cs.texture == ColonistSprite.MINE_COLOR_SHEET and cs.frame == 1 * ColonistSprite.MINE_FRAMES, "swinging right uses the mining sheet's right row")
	cs.swing(Player.SWING_IMPACT, Vector2.UP)
	check(cs.frame == 2 * ColonistSprite.MINE_FRAMES + 5, "impact phase shows the impact frame")
	check(cs.texture.get_width() == ColonistSprite.MINE_FRAMES * 256 and cs.texture.get_height() == 4 * 320, "mining sheet is 8x4 cells of 256x320")
	cs.move(0.0)
	check(not cs.mining and cs.frame == 4 * ColonistSprite.COLS, "after mining the colonist stands idle facing the same way")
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
	check(p.sprite.suit_color == Characters.PRESETS[2].suit and p.sprite.accent_color == Characters.PRESETS[2].accent, "player sprite is tinted with the chosen colors")
	game.queue_free()
	await get_tree().process_frame
	GameSession.character_ids.clear()
