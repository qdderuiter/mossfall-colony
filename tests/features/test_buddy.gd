extends "res://tests/features/test_building_panel.gd"
## The buddy bot. And its panel (#1129), one test for each acceptance criterion, driven with real keys, pad buttons and
## clicks; the co-op presses are in test_requests.

const CRATE_AWAY := 4  # cells from the bot, within reach

var _bot: BuddyBot


func run() -> bool:
	await _test_buddy_bot()
	await _test_panel()
	return true


func _test_panel() -> void:
	print("Buddy panel")
	await _start_panel_run([IRON, "coal", "salt", "wood", BuddyBot.KIT_ITEM])
	ControlHints.pad_in_use = false  # an earlier area's pad presses would turn the key caps into button names
	GameClock.set_speed_index(1)
	_player.add_buddy()
	_bot = _player.buddy
	await _test_panel_use()
	await _test_mode()
	await _test_bag()
	await _test_all_and_crate()
	await _test_keeps_still()
	await _test_panel_inputs()
	await _free_run(_main)


## A player with an empty bag, facing open ground where the bot, with an empty bag too, follows. Nothing is open.
func _fresh_bot() -> void:
	_player.screen = null
	_player.inventory.clear()
	_bot.bag.clear()
	_bot.mode = BuddyBot.Mode.FETCH
	for crate in _world.buildings.values().filter(func(b: Building) -> bool: return b.id == "crate"):
		if is_instance_valid(crate):
			_world.remove_building(crate.cell)
	var spot := _spot_near(_world, "crate", _world.find_building("crash_pod").cell + Vector2i(8, 8))
	_player.global_position = _world.center_of(spot + Vector2i.LEFT)
	_player.velocity = Vector2.ZERO
	_player.facing = Vector2.RIGHT
	_bot.global_position = _world.center_of(spot)
	_bot.velocity = Vector2.ZERO
	_said.clear()
	await _frames(3)


func _show_bot() -> BuddyPage:
	BuddyScreen.open(_player, _bot)
	await _frames(2)
	return _panel.page as BuddyPage


func _test_panel_use() -> void:
	var keys: Array = InputSetup.keys_of("p1_use")
	var failed: Array[String] = []
	for key: int in keys:  # E is bound to next as well, and opens it too
		await _fresh_bot()
		var faced := _player.faces_buddy()
		var tag: MachineTag = _main.hud.machine_tags.tag(0)
		var words := _texts(tag) if tag != null else ([] as Array[String])
		for down: bool in [true, false]:
			var event := InputEventKey.new()
			event.physical_keycode = key as Key
			event.pressed = down
			Input.parse_input_event(event)
			Input.flush_buffered_events()
			await _frames(2)
		var opened := _player.screen is BuddyScreen and _panel.visible and _bot.mode == BuddyBot.Mode.FETCH
		var hidden: bool = _main.hud.machine_tags.tag(0) == null
		if not (faced and words == [_key_name("use"), "Open"] and opened and hidden):
			failed.append("%s: %s" % [OS.get_keycode_string(key), [faced, words, opened, hidden]])
	check(keys.size() >= 2 and failed.is_empty(),
		"use: pressing use (%d keys) on your buddy bot opens its panel, and the tag above it says Open (%s)" % [keys.size(), failed])


func _test_mode() -> void:
	await _fresh_bot()
	var page := await _show_bot()
	var follows := page.follow_button.is_on and not page.wait_button.is_on
	await _press_with_mouse(page.wait_button)
	var waits := _bot.mode == BuddyBot.Mode.HOLD and page.wait_button.is_on and not page.follow_button.is_on
	await _press_with_mouse(page.wait_button)
	var stays := _bot.mode == BuddyBot.Mode.HOLD
	await _press_with_mouse(page.follow_button)
	var back := _bot.mode == BuddyBot.Mode.FETCH and page.follow_button.is_on and not page.wait_button.is_on
	check(follows and waits and stays and back,
		"mode: Follow me and Wait here show which one is active, and pressing one switches to it (%s)" % [[follows, waits, stays, back]])


func _test_bag() -> void:
	await _fresh_bot()
	_bot.bag.add("coal", 5)
	_bot.bag.add("salt", 7)
	var page := await _show_bot()
	var shown := page.slot_tiles.filter(func(t: ItemTile) -> bool: return t.is_visible_in_tree()).size()
	await _press_with_mouse(page.slot_tiles[1])
	var took := _player.inventory.count("salt") == 7 and _bot.bag.count("salt") == 0 and _bot.bag.count("coal") == 5 \
		and _player.inventory.count("coal") == 0
	var bar: InventoryBar = _main.hud.bars[0]
	_click(bar.get_global_rect().position + bar.slot_rect(0).get_center())
	await _frames(1)
	var gave := _bot.bag.count("salt") == 7 and _player.inventory.count("salt") == 0
	check(shown == 4 and took and gave,
		"bag: the panel shows the 4 slots; pressing a stack takes only that stack, and pressing one in your bag gives it (%s)" % [[shown, took, gave]])


func _test_all_and_crate() -> void:
	var stack: int = Inventory.STACK_MAX
	await _fresh_bot()
	var page := await _show_bot()
	var at_close := _panel.focused == _panel.close_button
	_player.screen = null
	_player.inventory.add("wood", 3)
	page = await _show_bot()
	var at_give := _panel.focused == page.give_button
	_player.screen = null
	_bot.bag.slots[0] = {"id": "wood", "count": stack - 4}
	for i in range(1, BuddyBot.BAG_SLOTS):
		_bot.bag.slots[i] = {"id": "salt", "count": stack}
	_player.inventory.clear()
	_player.inventory.add("wood", 10)
	page = await _show_bot()
	var at_take := _panel.focused == page.take_button
	var amber := _panel._buttons().filter(func(b: PanelButton) -> bool: return b.kind == PanelButton.Kind.MAIN) == [page.take_button]
	check(at_close and at_give and at_take and amber,
		"focus: Take all, else Give all when you carry something, else Close (%s)" % [[at_close, at_give, at_take, amber]])
	await _press_with_mouse(page.give_button)
	var gave := _bot.bag.count("wood") == stack and _player.inventory.count("wood") == 6
	for i in _player.inventory.slots.size():  # room for 4 wood
		_player.inventory.slots[i] = {"id": "wood" if i == 0 else "salt", "count": stack - 4 if i == 0 else stack}
	await _frames(1)
	await _press_with_mouse(page.take_button)
	var taken := _player.inventory.count("wood") == stack and _bot.bag.count("wood") == stack - 4 \
		and _bot.bag.count("salt") == stack * 3
	_said.clear()
	await _press_with_mouse(page.crate_button)
	var none := _said == (["No crate with room within 6 cells"] as Array[String]) and _bot.bag.count("wood") == stack - 4
	var crate := _world.place_building("crate",
		_spot_near(_world, "crate", _world.cell_of(_bot.global_position) + Vector2i(CRATE_AWAY, 0)))
	for i in crate.storage.slots.size():  # room for 4 wood and nothing else
		crate.storage.slots[i] = {"id": "wood" if i == 0 else IRON, "count": stack - 4 if i == 0 else stack}
	await _press_with_mouse(page.crate_button)
	var sent := crate.storage.count("wood") == stack and _bot.bag.count("wood") == stack - 8 \
		and _bot.bag.count("salt") == stack * 3
	check(gave and taken and none and sent,
		"take all, give all, send to crate: all buttons; what does not fit stays, and without a crate it says so (%s)" % [[gave, taken, none, sent]])


func _test_keeps_still() -> void:
	await _fresh_bot()
	await _show_bot()
	var parked := _bot.global_position
	_player.global_position += Vector2.LEFT * World.TILE * 5
	await _frames(60)
	var still := _bot.global_position == parked and _bot.mode == BuddyBot.Mode.FETCH
	_player.screen.close()
	await _frames(60)
	var follows := _bot.global_position.distance_to(parked) > World.TILE
	check(still and follows,
		"keeps still: while its panel is open the bot stays where it is, also in follow mode (%s)" % [[still, follows]])


func _test_panel_inputs() -> void:
	for how: String in ["mouse", "keyboard", "gamepad"]:
		var failed: Array[String] = []
		for id: String in ["follow", "wait", "stack", "crate", "give", "take", "close"]:
			await _fresh_bot()
			_bot.bag.add("salt", 2)
			_player.inventory.add("wood", 3)
			if id == "follow":
				_bot.mode = BuddyBot.Mode.HOLD
			var crate := _world.place_building("crate",
				_spot_near(_world, "crate", _world.cell_of(_bot.global_position) + Vector2i(CRATE_AWAY, 0)))
			var page := await _show_bot()
			var button: PanelButton = {"follow": page.follow_button, "wait": page.wait_button, "stack": page.slot_tiles[0],
				"crate": page.crate_button, "give": page.give_button, "take": page.take_button, "close": _panel.close_button}[id]
			var is_reached := true
			if how == "mouse":
				await _press_with_mouse(button)
			else:
				is_reached = await _press_with_keys(button, how == "gamepad")
			var done: bool = _bot.mode == BuddyBot.Mode.FETCH if id == "follow" \
				else _bot.mode == BuddyBot.Mode.HOLD if id == "wait" \
				else _player.inventory.count("salt") == 2 if id in ["stack", "take"] \
				else crate.storage.count("salt") == 2 if id == "crate" \
				else _bot.bag.count("wood") == 3 if id == "give" \
				else _player.screen == null
			if not (is_reached and done):
				failed.append("%s (%s)" % [id, is_reached])
		check(failed.is_empty(), "input (%s): Follow me, Wait here, a stack, Send to crate, Give all, Take all and Close work (%s)" % [how, failed])
	_player.screen = null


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
	main.views._sync_buddy(p)
	var shown: Node3D = main.views._buddies[p].model
	var clips: AnimationPlayer = main.views._buddies[p].anim
	check(shown.is_visible_in_tree() and shown.scene_file_path == StopgapViews.BUDDY_MODEL and clips.current_animation == "happy",
		"the game shows the buddy bot model, playing its happy clip (#1277)")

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
	main.views._sync_buddy(p)
	check(clips.current_animation == "shiver", "and its model plays the shiver clip")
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
	await _free_run(main)
