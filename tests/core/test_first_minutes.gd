extends "res://tests/test_base.gd"
## A new player's first minutes.


func run() -> bool:
	await _test_first_minutes()
	await _test_slow_start()
	return true


const PLAYTEST_MINUTES := 3  # game minutes the scripted new player plays inside the main test run


## First-ten-minutes playtest fixes (#135): goal hints name real menu groups, the goal line shows its how-to,
## rewards say where they are, a power shortage is announced, and the scripted playthrough still reaches
## its early milestones in time (tests/playtest_sim.gd runs the whole ten minutes).
func _test_first_minutes() -> void:
	print("First minutes (playtest)")
	var group_names: Array = Buildings.CATEGORY_NAMES.values()
	var hints_ok := true
	var rx := RegEx.create_from_string("\\{build\\}, (\\w+), ([A-Za-z ]+)")
	for g in Goals.GOALS:
		var hint: String = g.hint
		if "tab" in hint.to_lower().split(" ") or "tab," in hint:
			hints_ok = false
			printerr("    stale tab in hint of ", g.id)
		var m := rx.search(hint)
		if m != null:
			var group := m.get_string(1)
			var named := m.get_string(2).strip_edges()
			var found := false
			for id in Buildings.in_category(Buildings.CATEGORIES[group_names.find(group)] if group in group_names else ""):
				found = found or named.begins_with(Buildings.def(id).name)
			if not found:
				hints_ok = false
				printerr("    hint of %s names '%s' in '%s', not a menu entry" % [g.id, named, group])
	check(hints_ok, "every goal hint names a real build menu group and building")
	var grid := PowerGrid.new()
	grid.supply = 6.0
	grid.demand = 8.0
	check(grid.shortage_hint(true).contains("solar") and grid.shortage_hint(false).contains("battery"), "a short grid tells what to build, by day and by night")
	grid.capacity = 600.0
	check(grid.shortage_hint(true) == "", "no warning when a battery carries the load")
	# #644: the card shows with the first crystal, so it must not wait for a fabricator part.
	var turbine_parts: Array = Buildings.def("wind_turbine").cost.keys()
	check(turbine_parts.all(func(item: String) -> bool: return Recipes.RECIPES[item].machine == "smelter"), "the wind turbine is built from smelter goods alone (%s)" % ", ".join(turbine_parts))
	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var hud = main.hud
	var line: GoalOverlay = hud.goal_overlay
	check(not main.goals.next_goal().is_empty() and main.goals.next_goal().hint != "", "the first goal has a how-to line the HUD can show")
	p.build_state = Player.BuildState.MENU
	check(line._menu_open(), "the goal line steps aside for the open build menu")
	p.build_state = Player.BuildState.NONE
	check(not line._menu_open(), "and is back when the menu closes")
	line._on_goal_done(Goals.row("first_plate"), {"iron_plate": 4})
	check(line.toasts.back().detail == "at the crash pod", "a reward notice says where the reward is (%s)" % line.toasts.back().detail)
	# Power: drill + smelter fit the pod's 6; a drone hub on top is announced.
	GameClock.elapsed = GameClock.DAY_LENGTH * (0.5 - GameClock.START_TIME)  # noon
	p.inventory = Inventory.new(8)
	for item in ["regolith", "iron_plate", "iron_ore"]:
		p.inventory.add(item, 40)
	var told := []
	p.message.connect(func(t: String) -> void: told.append(t))
	world.place_building("smelter", _free_cell_near(world, world.gen.spawn_cell, []))
	world.place_building("drill", _nearest_of(world, "iron"))
	p.start_placing("drone_hub")
	p.cursor_cell = _free_cell_near(world, world.gen.spawn_cell + Vector2i(3, 3), [])
	p.place_here()
	check(not told.is_empty() and "Power is short" in told.back(), "placing the drone hub on a pod-only grid warns about power (%s)" % str(told.back() if not told.is_empty() else ""))
	p.close_build()
	main.queue_free()
	await get_tree().process_frame
	var sim := PlaytestSim.new()
	sim.autorun = false
	add_child(sim)
	await sim.run(PLAYTEST_MINUTES * 60.0)
	failures += sim.failures
	check(sim.milestones.has("first iron plate") and sim.milestones.has("drill built") and sim.milestones.has("first solar"), "a scripted new player reaches the first plate, drill and solar in %d game minutes" % PLAYTEST_MINUTES)
	sim.queue_free()
	await get_tree().process_frame


## #853: the early game is slower, hints quote the new costs, and loading a save charges nothing.
func _test_slow_start() -> void:
	print("Slow start (#853)")
	check(Drill.INTERVAL == 4.0 and Items.DEPOSITS.rock.hit_time == 0.65 and Items.DEPOSITS.iron.hit_time == 1.1 \
		and Buildings.def("drill").cost == {"regolith": 15, "iron_plate": 6} \
		and Buildings.def("solar").cost == {"regolith": 6, "iron_plate": 9} \
		and Buildings.def("drone_hub").cost == {"regolith": 18, "iron_plate": 12}, "drill interval, hit times and costs have the new values")
	check(Goals.row("build_drill").hint.contains("(15 rock, 6 iron plate)") and Goals.row("build_solar").hint.contains("(6 rock, 9 iron plate)"), "goal hints quote the new drill and solar costs")
	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	world.place_building("drill", _nearest_of(world, "iron"))
	for id in ["solar", "drone_hub"]:
		world.place_building(id, _free_cell_near(world, world.gen.spawn_cell, []))
	var count := world.buildings.size()
	p.inventory = Inventory.new(8)
	p.inventory.add("regolith", 40)
	p.inventory.add("iron_plate", 40)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	world.restore(saved)
	check(world.buildings.size() == count and p.inventory.count("regolith") == 40 and p.inventory.count("iron_plate") == 40, "a loaded save keeps its buildings and charges nothing")
	main.queue_free()
	await get_tree().process_frame


func _nearest_of(world: World, type: String) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	for c in world.gen.deposits:
		if world.gen.deposits[c].type == type and Vector2(c).distance_to(Vector2(world.gen.spawn_cell)) < best_d:
			best_d = Vector2(c).distance_to(Vector2(world.gen.spawn_cell))
			best = c
	return best
