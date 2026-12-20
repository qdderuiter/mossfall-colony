extends "res://tests/test_base.gd"
## Boots the main scene, mines, places a building, saves and loads. Runs with every selection.


func run() -> bool:
	print("Mining in the real scene")
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_seed = 42
	add_child(main)
	await get_tree().process_frame
	await _test_mining(main)
	main.queue_free()
	await get_tree().process_frame
	await _test_save_run()
	return true


func _test_mining(main: Node) -> void:
	var p: Player = main.get_node("Logic/Objects/Player1")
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
	var layer := world.tree_layer if Items.is_tree(dep_type) else world.deposit_layer
	check(layer.get_cell_alternative_tile(best) == world.deposit_at(best).jitter, "deposit tile uses its jitter as alternative id")
	var item: String = Items.DEPOSITS[dep_type].item
	p.global_position = world.center_of(best + Vector2i(-1, 0))
	p.facing = Vector2.RIGHT
	Input.action_press("p1_right")
	await get_tree().physics_frame
	Input.action_release("p1_right")
	Input.action_press("p1_use")
	for i in 20:
		await get_tree().physics_frame
	check(p.is_swinging() and p.sprite.mining and p.sprite.frame >= ColonistSprite.MINE_FRAMES and p.sprite.frame < 2 * ColonistSprite.MINE_FRAMES, "player swings the pickaxe facing right while mining")
	for i in 60 * 8 - 20:
		await get_tree().physics_frame
	Input.action_release("p1_use")
	for i in 60:
		await get_tree().physics_frame
	var hits: int = Items.DEPOSITS[dep_type].hits
	check(world.deposit_at(best).is_empty(), "%s deposit at %s is used up" % [dep_type, best])
	check(p.inventory.count(item) == hits, "player picked up %d %s (has %d)" % [hits, item, p.inventory.count(item)])


## A whole run saved from one main scene loads into another: players, buildings, time.
func _test_save_run() -> void:
	print("Save: full run load")
	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	p.global_position = world.center_of(world.gen.spawn_cell + Vector2i(4, 2))
	p.facing = Vector2.LEFT
	p.inventory = Inventory.new(8)
	p.inventory.add("iron_ore", 5)
	GameSession.set_character(1, Characters.PRESETS[1].id)
	GameClock.elapsed = 123.0
	var spot := _spot_near(world, "crate", world.gen.spawn_cell + Vector2i(-5, 0))
	world.place_building("crate", spot)
	var count := world.buildings.size()
	var data: Dictionary = main.save_data()
	var player_data: Dictionary = JSON.parse_string(JSON.stringify(data)).players[0]
	check(player_data.character == Characters.PRESETS[1].id and not player_data.has("oxygen"), "player save has the character and no oxygen %s" % [player_data])
	var pos := p.global_position
	check(main.save_to(1), "main saves into slot 1")
	main.queue_free()
	await get_tree().process_frame
	GameSession.set_character(1, Characters.PRESETS[0].id)
	GameClock.elapsed = 0.0
	GameSession.pending_load = SaveSystem.read(1)
	var loaded: Node = load("res://scenes/main.tscn").instantiate()
	add_child(loaded)
	await get_tree().process_frame
	GameClock.set_speed_index(0)
	var w2: World = loaded.world
	var p2: Player = loaded.get_node("Logic/Objects/Player1")
	check(GameSession.pending_load.is_empty(), "pending_load is cleared once used")
	check(w2.buildings.size() == count, "the loaded run has the same buildings (%d)" % count)
	var pods := 0
	for b: Building in w2.buildings.values():
		if b.id == "crash_pod":
			pods += 1
	check(pods == 1, "exactly one crash pod after loading")
	check(absf(GameClock.elapsed - 123.0) < 1.0, "elapsed time is back (%f)" % GameClock.elapsed)
	check(p2.global_position.distance_to(pos) < 1.0 and w2.cell_of(p2.global_position) == w2.cell_of(pos), "the player is at the saved spot %s %s" % [p2.global_position, pos])
	check(p2.inventory.count("iron_ore") == 5 and p2.facing == Vector2.LEFT, "inventory and facing are back")
	p2.from_save({"x": pos.x, "y": pos.y, "facing": [1.0, 0.0], "oxygen": 12.5, "inventory": []})
	check(p2.global_position.distance_to(pos) < 1.0 and p2.facing == Vector2.RIGHT and not ("oxygen" in p2), "an old player save with an oxygen field still loads and ignores it")
	check(GameSession.character_for(1).id == Characters.PRESETS[1].id, "the saved character is chosen again")
	check(w2.building_at(spot) != null, "the crate is where it was placed")
	loaded.queue_free()
	await get_tree().process_frame
	GameSession.set_character(1, Characters.PRESETS[0].id)
	_clear_test_saves()
