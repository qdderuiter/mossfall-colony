extends Node
## Headless checks. Run with:
##   godot --headless --path . res://tests/test_runner.tscn --fixed-fps 60
## Exits with code 0 when everything passes, 1 otherwise.

var failures := 0


func check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		failures += 1
		printerr("  FAIL ", what)


func _ready() -> void:
	print("Inventory")
	var inv := Inventory.new(2)
	check(inv.add("regolith", 60) == 0, "60 regolith fits in 2 slots")
	check(inv.add("iron_ore", 1) == 1, "full inventory rejects new item type")
	check(inv.remove("regolith", 15) == 15 and inv.count("regolith") == 45, "remove reduces count")
	check(inv.can_add("iron_ore"), "freed slot can take a new type")

	print("World generation")
	for s in [1, 2, 3, 42, 1234]:
		var g := WorldGen.new().generate(s)
		var counts := {"rock": 0, "iron": 0, "plant": 0, "crystal": 0}
		for c in g.deposits:
			counts[g.deposits[c].type] += 1
		var region_count := {}
		for r in g.regions:
			region_count[r] = region_count.get(r, 0) + 1
		check(not g.is_water(g.spawn_cell) and not g.deposits.has(g.spawn_cell), "seed %d: spawn is open land" % s)
		check(g.region_at(Vector2i(0, 0)) == WorldGen.Region.OCEAN, "seed %d: map edge is ocean" % s)
		var near := {"rock": 0, "iron": 0}
		for c in g.deposits:
			if c.distance_to(g.spawn_cell) < 12.0 and g.deposits[c].type in near:
				near[g.deposits[c].type] += 1
		check(near.rock >= 6 and near.iron >= 4, "seed %d: rock and iron near spawn %s" % [s, near])
		var all_present := true
		for t in counts:
			if counts[t] < 20:
				all_present = false
		check(all_present, "seed %d: all deposit types present %s" % [s, counts])
		check(region_count.has(WorldGen.Region.LAKE) and region_count.has(WorldGen.Region.JUNGLE) and region_count.has(WorldGen.Region.HIGHLANDS), "seed %d: lakes, jungle and highlands exist" % s)

	print("Mining in the real scene")
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_seed = 42
	add_child(main)
	await get_tree().process_frame
	var p: Player = main.get_node("Objects/Player1")
	var world: World = main.world
	# Find the nearest deposit with open land to its left, put the player there facing right.
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	for c in world.gen.deposits:
		var stand: Vector2i = c + Vector2i(-1, 0)
		if world.gen.is_walkable(stand):
			var d: float = c.distance_to(world.gen.spawn_cell)
			if d < best_d:
				best_d = d
				best = c
	var dep_type: String = world.deposit_at(best).type
	var item: String = Items.DEPOSITS[dep_type].item
	p.global_position = world.center_of(best + Vector2i(-1, 0))
	p.facing = Vector2.RIGHT
	Input.action_press("p1_right")
	await get_tree().physics_frame
	Input.action_release("p1_right")
	Input.action_press("p1_use")
	for i in 60 * 8:
		await get_tree().physics_frame
	Input.action_release("p1_use")
	for i in 60:
		await get_tree().physics_frame
	var hits: int = Items.DEPOSITS[dep_type].hits
	check(world.deposit_at(best).is_empty(), "%s deposit at %s is used up" % [dep_type, best])
	check(p.inventory.count(item) == hits, "player picked up %d %s (has %d)" % [hits, item, p.inventory.count(item)])

	main.queue_free()
	await _test_menus()

	print("\n%s" % ("ALL PASSED" if failures == 0 else "%d FAILED" % failures))
	get_tree().quit(1 if failures else 0)


func _test_menus() -> void:
	print("Menus")
	var menu: Control = load("res://scenes/menu/main_menu.tscn").instantiate()
	add_child(menu)
	await get_tree().process_frame
	var labels := []
	for b in menu.buttons.values():
		labels.append(b.text)
	check(labels == ["SINGLE PLAYER", "MULTIPLAYER", "SETTINGS", "QUIT"], "main menu has the four options %s" % [labels])
	menu._on_settings()
	await get_tree().process_frame
	check(menu._panel != null and not menu._menu.visible, "settings panel opens in place of the menu")
	menu._close_panel()
	check(menu._panel == null and menu._menu.visible, "back closes the settings panel")
	menu.queue_free()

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
	var p: Player = game.get_node("Objects/Player1")
	check(p.suit_color == Characters.PRESETS[2].suit, "player spawns in the chosen suit color")
	game.queue_free()
	GameSession.character_ids.clear()
