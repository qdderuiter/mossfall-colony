extends "res://tests/test_base.gd"
## Creative mode (#376): free building, harmless storms, no goal rewards and a label on the HUD.


func run() -> bool:
	await _test_creative_mode()
	await _test_creative_tools()
	return true


func _test_creative_mode() -> void:
	print("Creative mode (#376)")
	GameSession.apply_preset("creative")
	var main := await _fresh_run()
	var world: World = main.world
	var player: Player = main.hud.players[0]
	var elapsed := GameClock.elapsed

	player.inventory.from_save([])
	var cell := _spot_near(world, "smelter", world.gen.spawn_cell)
	player.place_for_client("smelter", cell, 0, player.NO_CELL)
	var built := world.building_at(cell)
	var placed := built != null and built.id == "smelter"
	player.demolish_at(cell)
	var refunded: bool = Buildings.def("smelter").cost.keys().any(func(item: String) -> bool: return player.inventory.count(item) > 0)
	check(placed and world.building_at(cell) == null and not refunded,
		"Creative: a smelter costs 0 with an empty inventory and removing it refunds nothing")

	GameSession.rules["storm_frequency"] = 1.0  # a custom slider: the preset itself has no storms
	var storm_hours := 0.0
	for day in range(1, 60):
		var noon := (day - 1) * Weather.HOURS_PER_DAY + 12.0
		if Weather.active_ids(Weather.world_seed, noon) == ["dust_storm"]:
			storm_hours = noon
			break
	GameClock.elapsed = (storm_hours / Weather.HOURS_PER_DAY - GameClock.START_TIME) * GameClock.DAY_LENGTH
	check(Weather.storm_now() > 0.0 and is_equal_approx(Weather.solar_mult(Weather.world_seed, storm_hours), 1.0)
		and is_zero_approx(Weather.slowing_storm_now()),
		"Creative: no storm slowdown, solar stays at 100%% and crops keep growing (solar %.2f)" % Weather.solar_mult(Weather.world_seed, storm_hours))
	GameClock.elapsed = elapsed

	var goal: Dictionary = Goals.GOALS.filter(func(g: Dictionary) -> bool: return g.has("reward"))[0]
	var item: String = goal.reward.keys()[0]
	var pod := world.find_building("crash_pod")
	var before: int = pod.storage.count(item)
	main.goals._finish(goal)
	check(main.goals.done.has(goal.id) and pod.storage.count(item) == before,
		"Creative: goal rewards are off, finishing '%s' gives nothing" % goal.id)

	await get_tree().process_frame
	var label: Label = main.hud.creative_label
	check(label.is_visible_in_tree() and label.text == "Creative", "Creative: the label is visible on the HUD")

	var storm_goal := Goals.row("storm_survived")
	var log_row: Control = main.hud.colony_log._goal_row(storm_goal)
	var log_text := " ".join(log_row.find_children("*", "Label", true, false).map(
		func(l: Label) -> String: return l.text))
	log_row.free()
	check(log_text.contains("slows nothing") and not log_text.contains("cuts solar"),
		"Creative: the storm goal's hint claims no solar cut (%s)" % log_text)

	var storm_tip: Dictionary = Tips.TIPS.filter(func(t: Dictionary) -> bool: return t.id == "storm")[0]
	var tip_text := Tips.text_of(storm_tip)
	var menu := BuildMenu.new()
	menu.player = player
	var plot_text := " ".join(menu._header_rows("garden_plot")[1].map(func(seg: Dictionary) -> String: return seg.text))
	menu.free()
	check(not tip_text.contains("dim solar") and not plot_text.contains("pause"),
		"Creative: neither the storm tip nor the garden plot claims storm harm (%s | %s)" % [tip_text, plot_text])

	main.queue_free()
	await get_tree().process_frame
	GameSession.apply_preset(GameRules.DEFAULT_PRESET)


func _press_f1() -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_F1
		event.keycode = KEY_F1
		event.pressed = down
		get_viewport().push_input(event)


func _test_creative_tools() -> void:
	print("Creative tools (#252)")
	GameSession.apply_preset("creative")
	GameSession.rules["storm_frequency"] = 1.0  # a custom slider, so there is a storm to skip to
	var main := await _fresh_run()
	var panel: CreativePanel = main.creative_panel
	var world: World = main.world
	var bag: Inventory = main.hud.players[0].inventory

	_press_f1()
	var opened := panel.is_open
	_press_f1()
	check(opened and not panel.is_open, "Creative tools: F1 opens and closes the panel in Creative mode")

	panel.toggle()
	await get_tree().process_frame
	panel._search.grab_focus()
	var typing := GameSession.typing
	_click(get_viewport().get_visible_rect().size * 0.75)  # open ground, well right of the panel
	check(typing and not GameSession.typing and panel.is_open,
		"Creative tools: clicking the world leaves the search field and keeps the panel open")
	panel.toggle()

	bag.from_save([])
	var added := panel.spawn_item("circuit", 37)
	check(added and bag.count("circuit") == 37, "Creative tools: spawning 37 circuits adds exactly 37 (%d)" % bag.count("circuit"))
	for i in bag.slots.size():
		bag.slots[i] = {"id": "coal", "count": Inventory.STACK_MAX - (1 if i == 0 else 0)}
	check(not panel.spawn_item("coal", 2) and bag.count("coal") == bag.slots.size() * Inventory.STACK_MAX - 1,
		"Creative tools: a stack that does not fit adds nothing")

	var frame := Engine.get_process_frames()
	panel.set_time(12.0)
	var noon := GameClock.minutes_of_day()
	panel.set_weather("dust_storm")
	var storm := Weather.intensity_now("dust_storm")
	panel.clear_weather()
	var calm := Weather.active_now().is_empty()
	check(noon == 12 * 60 and storm == 1.0 and calm and Engine.get_process_frames() == frame,
		"Creative tools: noon (%d min), a dust storm (%.1f) and a clear sky all read back in the same frame" % [noon, storm])
	var before := GameClock.elapsed
	panel.set_time(0.0)
	check(GameClock.elapsed > before and GameClock.minutes_of_day() == 0, "Creative tools: a time skip only goes forward")
	var time_of_day := GameClock.time_of_day()
	panel.set_season(3)
	check(Seasons.index_at(GameClock.day_number()) == 3 and is_equal_approx(GameClock.time_of_day(), time_of_day),
		"Creative tools: skipping to Frost keeps the time of day (day %d)" % GameClock.day_number())
	panel.reveal_map()
	var minerals := Scanner.deposits_in_range(world, world.gen.spawn_cell, WorldGen.BASE_GRID * 2)
	check(not minerals.is_empty() and minerals.all(func(c: Vector2i) -> bool: return world.prospected.has(c)),
		"Creative tools: reveal map marks all %d mineral deposits" % minerals.size())

	var stream := BuildingStream.new()
	var sent: float = stream._update(world).elapsed
	stream.free()
	check(sent == GameClock.elapsed, "Creative tools online: the host's update carries the skipped clock to the client")
	world.mirror_mode = true  # what a joined client runs as
	before = GameClock.elapsed
	var bag_before := bag.slots.duplicate(true)
	_press_f1()
	var refused := not panel.spawn_item("coal", 1) and not panel.set_time(12.0) and not panel.set_weather("rain") \
		and not panel.clear_weather() and not panel.set_season(0) and not panel.reveal_map()
	check(refused and not panel.is_open and GameClock.elapsed == before and bag.slots == bag_before,
		"Creative tools online: a joined client can neither open the panel nor use a tool")
	world.mirror_mode = false

	var saved: Dictionary = main.save_data().world
	GameSession.apply_preset(GameRules.DEFAULT_PRESET)
	GameSession.set_rules(saved.get("rules", {}))
	check(GameRules.is_creative(GameSession.rules) and not GameRules.has_goal_rewards(GameSession.rules),
		"Creative tools: the save is marked Creative, so goal rewards stay off")
	main.queue_free()
	await get_tree().process_frame

	GameSession.apply_preset(GameRules.DEFAULT_PRESET)
	main = await _fresh_run()
	panel = main.creative_panel
	bag = main.hud.players[0].inventory
	bag.from_save([])
	before = GameClock.elapsed
	_press_f1()
	check(not panel.is_open and not panel.spawn_item("circuit", 1) and not panel.set_time(12.0) and not panel.reveal_map()
		and bag.count("circuit") == 0 and GameClock.elapsed == before,
		"Creative tools: a Standard save has no panel and no tools")
	main.queue_free()
	await get_tree().process_frame
