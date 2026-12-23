extends "res://tests/test_base.gd"
## The stats panel.


func run() -> bool:
	await _test_stats()
	return true


## Issue #185: production and power statistics (Stats), the G panel, one counter source for daily goals, saving.
func _test_stats() -> void:
	var tag := "stats: "
	var main := await _fresh_run()
	var world: World = main.world
	var stats: Stats = main.stats
	var hud = main.hud
	var hour := Stats.hour_seconds()
	var pod := world.find_building("crash_pod")
	var spot := _spot_near(world, "smelter", pod.cell + Vector2i(4, 0))
	var smelter: Machine = world.place_building("smelter", spot)
	smelter.set_recipe("iron_plate")
	world.power.ratio = 1.0
	# Align to a game hour boundary, then run one game day in half second steps.
	GameClock.elapsed += (ceilf(GameClock.absolute_hours()) - GameClock.absolute_hours() + 0.01) * hour  # just past a boundary
	stats.update()
	var samples_before := stats.samples
	var steps := int(GameClock.DAY_LENGTH / 0.5)
	for i in steps:
		smelter.deliver("iron_ore", 1)
		GameClock.elapsed += 0.5
		smelter._tick(0.5)
		smelter.storage.remove("iron_plate", smelter.storage.count("iron_plate"))
		stats.update()
	check(stats.samples - samples_before == 24, tag + "one sample per game hour (24 in one game day)")
	var expected := 60.0 / float(Recipes.RECIPES.iron_plate.time)
	check(absf(stats.made_per_min("iron_plate") - expected) < 0.001, tag + "one smelter makes exactly %.1f iron plates a minute (%.3f)" % [expected, stats.made_per_min("iron_plate")])
	check(absf(stats.used_per_min("iron_ore") - expected) < 0.001, tag + "and uses exactly that much iron ore")
	check(stats.items_sorted().has("iron_plate") and stats.items_sorted().has("iron_ore"), tag + "the items tab lists made and used items")
	# Glass and biomass appear once they are reported.
	world.item_made.emit("glass", 3)
	world.item_made.emit("biomass", 2)
	stats.record_used("regolith", 6)
	GameClock.elapsed += hour
	stats.update()
	check(stats.series_of(stats.made, "glass")[-1] == 3 and stats.series_of(stats.made, "biomass")[-1] == 2, tag + "glass and biomass are tracked")
	# Buffers cover 72 game hours and stay small.
	for i in Stats.HOURS_KEPT + 30:
		GameClock.elapsed += hour
		stats.update()
	check(stats.samples == Stats.HOURS_KEPT and stats.series_of(stats.made, "iron_plate").size() == Stats.HOURS_KEPT, tag + "buffers hold 72 game hours")
	check(stats.memory_bytes() < 50 * 1024, tag + "buffers stay under 50 KB (%d bytes)" % stats.memory_bytes())
	check(stats.power.supply.size() == Stats.HOURS_KEPT and stats.power.stored.size() == Stats.HOURS_KEPT, tag + "power buffers sampled with the rest")
	# Daily goals read the same counter.
	var before := stats.made_last_day("circuit")
	for i in 5:
		world.item_made.emit("circuit", 1)
	check(stats.made_last_day("circuit") == before + 5, tag + "made_last_day counts what was reported")
	check(main.goals.progress_of(Goals.row("circuit_day")) == 5 or main.goals.is_done("circuit_day"), tag + "the daily goal reads the stats counter")
	_test_last_day(stats, tag)
	# Panel: G opens, G or Esc closes, the game keeps running.
	var panel: StatsPanel = hud.stats_panel
	check(panel != null and not panel.visible and InputMap.action_get_events("toggle_stats").any(
		func(e: InputEvent) -> bool: return e is InputEventKey and e.physical_keycode == KEY_G), tag + "G opens the panel")
	var press := InputEventAction.new()
	press.action = "toggle_stats"
	press.pressed = true
	hud._unhandled_input(press)
	await get_tree().process_frame
	check(panel.visible and GameClock.speed_index == 0 and not GameSession.menu_open, tag + "the panel opens without pausing or opening a menu")
	var shot_items := panel.get_child_count() > 0
	panel.set_tab(1)
	await get_tree().process_frame
	panel.set_tab(2)
	await get_tree().process_frame
	panel.set_tab(0)
	panel.select_item("iron_plate")
	await get_tree().process_frame
	check(shot_items and panel._box.get_child_count() >= 4, tag + "the tabs and the item chart build")
	var esc := InputEventAction.new()
	esc.action = "p1_cancel"
	esc.pressed = true
	hud._unhandled_input(esc)
	check(not panel.visible, tag + "Esc closes the panel")
	hud._unhandled_input(press)
	hud._unhandled_input(press)
	check(not panel.visible, tag + "G closes it again")
	# Saving: buffers survive, an old save starts empty.
	var saved := stats.to_save()
	var json := JSON.parse_string(JSON.stringify(saved)) as Dictionary
	var made_before := Array(stats.series_of(stats.made, "iron_plate"))
	stats.from_save(json)
	check(Array(stats.series_of(stats.made, "iron_plate")) == made_before and stats.samples == Stats.HOURS_KEPT, tag + "buffers save and load")
	stats.from_save({})
	check(stats.samples == 0 and stats.made.is_empty() and stats.power.supply.is_empty(), tag + "an old save starts with empty buffers")
	check(world.snapshot().has("stats"), tag + "the world snapshot carries the stats")
	main.queue_free()
	await get_tree().process_frame


## #525: the last game day is kept per game second, so a big colony's count stays as cheap as a small one's.
func _test_last_day(stats: Stats, tag: String) -> void:
	var began := GameClock.elapsed
	GameClock.elapsed = ceilf(began) + 1.0  # a whole second in which nothing was made yet
	var kept := stats._recent.size()
	var before := stats.made_last_day("glass")
	for i in 1000:
		stats.record_made("glass")
	GameClock.elapsed += 10.0
	stats.record_made("glass", 7)
	check(stats._recent.size() <= kept + 2 and stats.made_last_day("glass") == before + 1007,
		tag + "1007 items made in two seconds take two entries and all count")
	check(stats.made_since(GameClock.elapsed - 5.0) == {"glass": 7}, tag + "made_since leaves out what was made before")
	GameClock.elapsed += GameClock.DAY_LENGTH - 5.0
	check(stats.made_last_day("glass") == 7, tag + "after a day only the later items count")
	GameClock.elapsed += 10.0
	check(stats.made_last_day("glass") == 0 and stats._recent.is_empty(), tag + "and after that none")
	GameClock.elapsed = began
