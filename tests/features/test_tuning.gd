extends "res://tests/test_base.gd"
## The live tuning panel (#996): one test per acceptance bullet.

const FILE := "user://test_tuning.json"


func run() -> bool:
	var real_path := Tuning.path
	Tuning.path = FILE
	Tuning.forget()
	await _test_tuning_defaults()
	await _test_tuning_live()
	await _test_tuning_day_length()
	await _test_tuning_lowered_limits()
	await _test_tuning_highlight_and_reset()
	await _test_tuning_export()
	await _test_tuning_release()
	await _test_tuning_coop()
	await _test_tuning_tests_use_defaults()
	await _test_tuning_saves()
	Tuning.forget()
	Tuning.path = real_path
	DirAccess.remove_absolute(FILE)
	return true


func _done(main: Node) -> void:
	Tuning.forget()
	DirAccess.remove_absolute(FILE)
	main.queue_free()
	await get_tree().process_frame


## What the game reads for each setting, from the script that owns it.
func _game_values() -> Dictionary:
	var solar := preload("res://scripts/buildings/solar.gd")
	var battery := preload("res://scripts/buildings/battery.gd")
	return {
		"day_length": GameClock.day_seconds(), "days_per_season": Seasons.DAYS_PER_SEASON, "walk_speed": Player.SPEED,
		"chop_time": Tuning.num("chop_time"), "solar_power": solar.MAX_POWER, "wind_power": WindTurbine.BASE_POWER,
		"burner_power": BurnerGen.POWER, "battery_capacity": battery.CAPACITY, "coal_burn": BurnerGen.FUELS.coal,
		"drill_interval": Drill.INTERVAL, "pump_interval": preload("res://scripts/buildings/shore_pump.gd").INTERVAL,
		"vein_interval": preload("res://scripts/buildings/vein_extractor.gd").INTERVAL,
		"overdrive_speed": Machine.OVERDRIVE_SPEED, "overdrive_power": Machine.OVERDRIVE_POWER,
		"drone_speed": Drone.SPEED, "drone_load": Drone.CARRY, "hub_radius": DroneHub.RADIUS,
		"truck_speed": preload("res://scripts/buildings/truck.gd").SPEED / World.TILE, "road_bonus": Roads.SPEED_MULT,
		"stack_size": Inventory.STACK_MAX,
	}


func _test_tuning_defaults() -> void:
	print("Tuning: defaults (#996)")
	var today := {"day_length": 690, "days_per_season": 8, "walk_speed": 240, "chop_time": 1.5, "solar_power": 8,
		"wind_power": 3, "burner_power": 10, "battery_capacity": 600, "coal_burn": 30, "drill_interval": 2.5,
		"pump_interval": 2, "vein_interval": 1.5, "overdrive_speed": 1.5, "overdrive_power": 2.5, "drone_speed": 150,
		"drone_load": 10, "hub_radius": 10, "truck_speed": 4, "road_bonus": 1.3, "stack_size": 50}
	var read := _game_values()
	var wrong: Array = today.keys().filter(func(key: String) -> bool: return not is_equal_approx(read[key], today[key]))
	check(Tuning.SETTINGS.size() == 20 and today.size() == 20 and wrong.is_empty(),
		"with no changes all 20 settings equal today's values (wrong: %s)" % ", ".join(wrong))


func _test_tuning_live() -> void:
	print("Tuning: a running game follows (#996)")
	var main := await _fresh_run()
	var world: World = main.world
	var player: Player = main.hud.players[0]
	var spot := Vector2i(-1, -1)
	for c: Vector2i in world.gen.deposits:
		if world.gen.deposits[c].type == "iron" and world.placement_error("drill", c) == "":
			spot = c
			break
	var drill := world.place_building("drill", spot) as Drill
	var solar := world.place_building("solar", _spot_near(world, "solar", world.gen.spawn_cell))
	var hub := world.place_building("drone_hub", _spot_near(world, "drone_hub", world.gen.spawn_cell)) as DroneHub
	world.gen.purity[spot] = "normal"
	world.power.ratio = 1.0
	GameClock.elapsed = GameClock.DAY_LENGTH * (0.5 - GameClock.START_TIME)  # noon
	var sun: float = solar.power_output()
	for key: String in Tuning.SETTINGS:
		Tuning.set_value(key, Tuning.SETTINGS[key].max)
	var read := _game_values()
	var stale: Array = read.keys().filter(
		func(key: String) -> bool: return not is_equal_approx(read[key], Tuning.SETTINGS[key].max))
	Tuning.reset_all()
	Tuning.set_value("drill_interval", 0.5)
	Tuning.set_value("solar_power", 16.0)
	Tuning.set_value("hub_radius", 20.0)
	Tuning.set_value("chop_time", 3.0)
	var made := drill.storage.count(drill.item_id())
	for i in 20:
		drill._tick(0.1)
	var tree_time := player.hit_time("tree_jungle")
	var rock_time := player.hit_time("rock")
	Tuning.set_value("chop_time", 1.5)
	check(stale.is_empty() and drill.storage.count(drill.item_id()) == made + 4
		and is_equal_approx(solar.power_output(), sun * 2.0) and DroneHub.range_cells(hub.cell).size == Vector2i(41, 41)
		and is_equal_approx(tree_time, player.hit_time("tree_jungle") * 2.0) and is_equal_approx(rock_time, player.hit_time("rock")),
		"a change reaches a running game and placed buildings (stale: %s, drill made %d)"
		% [", ".join(stale), drill.storage.count(drill.item_id()) - made])
	await _done(main)


func _test_tuning_day_length() -> void:
	print("Tuning: day length (#996)")
	var main := await _fresh_run(["world"])
	GameClock.elapsed = GameClock.DAY_LENGTH * 2.3
	var day := GameClock.day_number()
	var minutes := GameClock.minutes_of_day()
	Tuning.set_value("day_length", 1380.0)
	var same := GameClock.day_number() == day and GameClock.minutes_of_day() == minutes
	var before := GameClock.elapsed
	GameClock.set_speed_index(1)
	GameClock._process(10.0)
	GameClock.set_speed_index(0)
	check(same and is_equal_approx(GameClock.elapsed - before, 5.0),
		"a new day length keeps day %d at minute %d and runs the clock at the new pace" % [day, minutes])
	await _done(main)


func _test_tuning_lowered_limits() -> void:
	print("Tuning: lowered stack size and capacity (#996)")
	var main := await _fresh_run()
	var world: World = main.world
	var bag: Inventory = main.hud.players[0].inventory
	bag.clear()
	bag.add("iron_ore", 50)
	var battery := world.place_building("battery", _spot_near(world, "battery", world.gen.spawn_cell))
	battery.charge = 500.0
	var cell := battery.cell
	Tuning.set_value("stack_size", 10.0)
	Tuning.set_value("battery_capacity", 100.0)
	battery._tick(0.1)
	var kept := bag.count("iron_ore")
	var other := Inventory.new(1)
	other.slots[0] = {"id": "iron_ore", "count": 20}
	var moved := bag.move_stack(1, 1, bag)  # an empty slot: nothing to move
	moved += other.move_stack(0, 5, bag, 0)  # onto a stack already over the limit
	bag.add("iron_ore", 5)
	bag.sort()
	var save: Dictionary = JSON.parse_string(JSON.stringify(main.save_data()))
	var other_count := other.count("iron_ore")
	main.queue_free()
	await get_tree().process_frame
	GameSession.pending_load = save
	main = await _fresh_run()
	var loaded: Building = main.world.building_at(cell)
	check(kept == 50 and moved == 0 and other_count == 20
		and main.hud.players[0].inventory.count("iron_ore") == 55 and loaded != null and is_equal_approx(loaded.charge, 100.0),
		"lowering stack size or capacity keeps every item through a save and caps stored power (%d ore, %.0f power)"
		% [main.hud.players[0].inventory.count("iron_ore"), loaded.charge])
	await _done(main)


func _test_tuning_highlight_and_reset() -> void:
	print("Tuning: highlight and reset (#996)")
	var main := await _fresh_run()
	var panel: TuningPanel = main.tuning_panel
	panel.toggle()
	panel.sliders.walk_speed.value = 300.0
	panel.sliders.stack_size.value = 60.0
	var label: Label = panel.names.walk_speed
	var lit: bool = label.get_theme_color("font_color") == MenuTheme.SUN and panel.resets.walk_speed.visible \
		and panel.names.solar_power.get_theme_color("font_color") == MenuTheme.TEXT and panel.footer.text == "2 changed"
	panel.resets.walk_speed.pressed.emit()
	var one: bool = is_equal_approx(Player.SPEED, 240.0) and Inventory.STACK_MAX == 60 and not panel.resets.walk_speed.visible \
		and label.get_theme_color("font_color") == MenuTheme.TEXT
	panel.sliders.walk_speed.value = 300.0
	panel.reset_all()
	check(lit and one and Tuning.changed_count() == 0 and Inventory.STACK_MAX == 50 and is_equal_approx(Player.SPEED, 240.0),
		"a changed value is highlighted, Reset restores one and Reset all restores every value")
	await _done(main)


func _test_tuning_export() -> void:
	print("Tuning: export (#996)")
	var main := await _fresh_run()
	Tuning.set_value("drill_interval", 1.2)
	Tuning.set_value("truck_speed", 6.5)
	main.tuning_panel.export_values()
	var written: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	Tuning.forget()  # the restart
	Tuning.load_at_start(true)
	check(written.size() == 2 and is_equal_approx(Drill.INTERVAL, 1.2) and is_equal_approx(Tuning.num("truck_speed"), 6.5)
		and Tuning.changed_count() == 2, "Export followed by a restart gives the same values (%s)" % written)
	await _done(main)


func _test_tuning_release() -> void:
	print("Tuning: release build (#996)")
	var main := await _fresh_run(["world"])
	FileAccess.open(FILE, FileAccess.WRITE).store_string('{"walk_speed": 500}')
	Tuning.load_at_start(true, false)
	var panel := TuningPanel.attach(main, false)
	check(panel == null and main.get_node_or_null("TuningPanel") == null and is_equal_approx(Player.SPEED, 240.0),
		"a release build has no panel and ignores tuning.json")
	await _done(main)


func _test_tuning_coop() -> void:
	print("Tuning: co-op (#996)")
	var main := await _fresh_run()
	var panel: TuningPanel = main.tuning_panel
	Tuning.set_value("walk_speed", 300.0)
	panel.toggle()
	var solo := panel.is_open and is_equal_approx(Player.SPEED, 300.0)
	_join_friend(main)
	await get_tree().process_frame
	panel.toggle()
	var host := not panel.is_open and is_equal_approx(Player.SPEED, 240.0)
	main.coop.players().filter(func(p: Player) -> bool: return p.remote).map(func(p: Player) -> void: p.remote = false)
	main.world.mirror_mode = true
	await get_tree().process_frame
	panel.toggle()
	var client := not panel.is_open and is_equal_approx(Player.SPEED, 240.0)
	check(solo and host and client, "the panel is off and values are default in co-op, for host and client")
	await _done(main)


func _test_tuning_tests_use_defaults() -> void:
	print("Tuning: tests play the defaults (#996)")
	FileAccess.open(FILE, FileAccess.WRITE).store_string('{"walk_speed": 500}')
	var main := await _fresh_run()
	check(is_equal_approx(Player.SPEED, 240.0) and Tuning.changed_count() == 0,
		"a test run keeps the default values although tuning.json exists")
	await _done(main)


func _test_tuning_saves() -> void:
	print("Tuning: save files (#996)")
	var main := await _fresh_run()
	var plain := JSON.stringify(main.save_data())
	for key: String in ["day_length", "walk_speed", "stack_size", "hub_radius"]:
		Tuning.set_value(key, Tuning.SETTINGS[key].max)
	var tuned := JSON.stringify(main.save_data())
	check(tuned == plain and not tuned.contains("day_length") and not tuned.contains("tuning"),
		"the save file is the same with tuned values: it stores none of them")
	await _done(main)
