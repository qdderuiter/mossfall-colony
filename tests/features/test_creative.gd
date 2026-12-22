extends "res://tests/test_base.gd"
## Creative mode (#376): free building, harmless storms, no goal rewards and a label on the HUD.


func run() -> bool:
	await _test_creative_mode()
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
