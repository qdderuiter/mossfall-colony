extends "res://tests/test_base.gd"
## The buddy bot.


func run() -> bool:
	await _test_buddy_bot()
	return true


## The buddy bot: crafting, following, the bag, reactions, saving and a long walk.
func _test_buddy_bot() -> void:
	print("Buddy bot")
	var main := await _fresh_run()
	GameClock.set_speed_index(1)  # a paused player and buddy ignore their ticks
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	p.set_physics_process(false)  # positions are set by hand
	p.inventory = Inventory.new(8)
	check(not Recipes.is_unlocked("buddy_bot", {"iron_plate": true}) and Recipes.is_unlocked("buddy_bot", {"circuit": true}),
		"the first circuit unlocks the buddy bot recipe")
	p.inventory.add("buddy_bot", 2)
	p._physics_process(0.016)
	var bot := p.buddy
	check(bot != null and p.inventory.count("buddy_bot") == 1, "a carried kit becomes the player's buddy, one per player")
	p._physics_process(0.016)
	check(p.buddy == bot and p.inventory.count("buddy_bot") == 1, "a second kit stays in the inventory")
	bot.set_physics_process(false)
	p.inventory.clear()

	var cell := World.TILE
	var dt := 1.0 / 60.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 232
	var area := world.map_rect().grow(-cell * 8)
	p.global_position = area.get_center()
	bot.global_position = p.global_position
	var dir := Vector2.RIGHT
	var turn_in := 0.0
	p.gear.boots = Gear.max_tier("boots")  # the fastest the player can walk
	var pace := p.walk_speed()
	var worst := 0.0
	var fastest := 0.0
	for i in 36000:  # 10 minutes at 60 ticks a second
		turn_in -= dt
		if turn_in <= 0.0:
			turn_in = rng.randf_range(0.2, 3.0)
			dir = Vector2.from_angle(rng.randf() * TAU)
		if not area.has_point(p.global_position + dir * pace * dt):
			dir = (area.get_center() - p.global_position).normalized()
		p.global_position += dir * pace * dt
		var before := bot.global_position
		bot.step(dt)
		worst = maxf(worst, bot.global_position.distance_to(p.global_position))
		fastest = maxf(fastest, bot.global_position.distance_to(before) / dt)
	check(worst <= 2.0 * cell, "10 minutes of walking: the buddy stays within 2 cells (%.0f px)" % worst)
	check(fastest <= BuddyBot.MAX_SPEED + 0.5, "and never exceeds its speed cap (%.0f px/s)" % fastest)
	for i in 120:
		bot.step(dt)
	check(bot.global_position.distance_to(p.global_position) <= BuddyBot.REST_DISTANCE + 2.0 and bot.velocity.length() < 5.0,
		"it settles beside a standing player: no deadlock")
	check(not (bot as Node) is CollisionObject2D and bot.find_children("*", "CollisionObject2D", true, false).is_empty(),
		"the buddy has no collision body, so it cannot block the player")

	var spot := _spot_near(world, "crate", world.gen.spawn_cell + Vector2i(-5, 0))
	var crate := world.place_building("crate", spot)
	for item: String in ["iron_ore", "coal", "salt", "wood", "water"]:
		p.inventory.add(item, 3)
	bot.use_bag(p)
	check(bot.bag.count("iron_ore") == 0 and p.inventory.count("iron_ore") == 3, "use on an empty bag loads nothing")
	bot.load_bag(p)
	check(bot.bag.slots.size() == 4 and bot.bag.count("wood") == 3 and p.inventory.count("water") == 3,
		"the bag takes 4 slots and leaves the fifth stack with the player")
	bot.global_position = world.center_of(spot + Vector2i(-7, 0))
	bot.empty_into_crate()
	check(crate.storage.count("iron_ore") == 0 and bot.bag.count("iron_ore") == 3, "a crate 7 cells away is out of reach")
	bot.global_position = world.center_of(spot + Vector2i(-6, 0))
	bot.empty_into_crate()
	check(crate.storage.count("iron_ore") == 3 and crate.storage.count("wood") == 3 and bot.bag.count("iron_ore") == 0,
		"it empties into a crate 6 cells away")

	p.global_position = area.get_center()
	bot.global_position = p.global_position + Vector2(cell, 0)
	p.facing = Vector2.RIGHT
	check(bot.is_faced_by(p), "a player facing it can use it")
	p.facing = Vector2.LEFT
	check(not bot.is_faced_by(p), "but not with their back turned")
	p.inventory = Inventory.new(1)
	p.inventory.add("iron_ore", Inventory.STACK_MAX)
	var drop := preload("res://scripts/world/pickup.gd").new()
	drop.item_id = "coal"
	drop.set_physics_process(false)
	main.get_node("Logic/Objects").add_child(drop)
	drop.global_position = p.global_position + Vector2(0, cell)
	for i in 120:
		bot.step(dt)
	check(bot.bag.count("coal") == 1, "it fetches a drop the player's full hands cannot take")
	var parked := bot.global_position
	p.global_position += Vector2(cell * 5, 0)
	GameClock.set_speed_index(0)
	bot._physics_process(dt)
	check(bot.global_position == parked, "a paused world holds it still")
	GameClock.set_speed_index(1)
	p.global_position -= Vector2(cell * 5, 0)
	p.global_position += Vector2(cell * 30, 0)
	p.travel.arrived.emit()
	check(bot.global_position.distance_to(p.global_position) <= 2.0 * cell, "a beacon jump brings a following buddy along")
	p.global_position -= Vector2(cell * 30, 0)
	p.travel.arrived.emit()
	bot.toggle_mode()
	var held := bot.global_position
	p.global_position += Vector2(cell * 5, 0)
	for i in 120:
		bot.step(dt)
	check(bot.mode == BuddyBot.Mode.HOLD and bot.global_position.distance_to(held) < 1.0, "told to hold, it stays put")

	var seen: Array[String] = []
	bot.reacted.connect(func(kind: String) -> void: seen.append(kind))
	main.goals._silent = false
	main.goals._finish(Goals.GOALS[0])
	check(bot.reaction() == "goal", "a finished goal makes it celebrate")
	for i in int(BuddyBot.HAPPY_SECONDS / dt) + 1:
		bot.step(dt)
	check(bot.reaction() == "", "and it calms down again")
	world.weather_started.emit("dust_storm")
	check(bot.reaction() == "storm", "it shivers in a storm")
	world.weather_ended.emit("dust_storm")
	check(bot.reaction() == "", "until the storm is over")
	var ping := world.cell_of(bot.global_position) + Vector2i(3, 0)
	world.scanned.emit(ping)
	var start_gap := bot.global_position.distance_to(world.center_of(ping))
	for i in 90:
		bot.step(dt)
	check(bot.reaction() == "scan" and bot.global_position.distance_to(world.center_of(ping)) < start_gap / 4.0,
		"a scan sends it flying to the deposit")
	check(seen == ["goal", "storm", "scan"], "each reaction is announced once %s" % [seen])

	bot.buddy_name = "Pip"
	var saved: Dictionary = JSON.parse_string(JSON.stringify(p.to_save()))  # save_data would also list leaked players
	var pos := bot.global_position
	var fresh: Dictionary = saved.duplicate()
	fresh.buddy = {}
	p.from_save(fresh)
	check(p.buddy == null, "a save without a buddy loads without one")
	p.from_save(saved)
	var back := p.buddy
	check(back != null and back != bot and back.buddy_name == "Pip" and back.mode == BuddyBot.Mode.HOLD \
		and back.bag.count("coal") == 1 and back.global_position.distance_to(pos) < 1.0, "name, mode, bag and position come back")
	main.queue_free()
	await get_tree().process_frame
