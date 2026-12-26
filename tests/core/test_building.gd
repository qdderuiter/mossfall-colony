extends "res://tests/test_base.gd"
## Building, production, survival and drone logistics, sharing one main scene.

const BLOCKING_PART := preload("res://tests/fixtures/blocking_part/blocking_part.gd")
const ANIMAL := "An animal is standing there"
const SITE := "Something old lies here"
const VENT := "A vent steams there"
const SAPLING := "A sapling grows there"
const DROP := "Collect what fell from the sky first"


func run() -> bool:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_seed = 42
	add_child(main)
	await get_tree().process_frame
	# The tests expect to start inside a physics step: only then does their next physics_frame
	# await span a whole tick, so the player has updated its target cell.
	await get_tree().physics_frame
	print("Building and drones")
	await _test_buildings(main)
	await _test_click_mining(main)
	print("Production: recipes, machines, unlocks")
	await _test_production(main)
	print("Machine panel")
	await _test_machine_panel(main)
	print("Machine states")
	_test_machine_states(main)
	print("Machine turns")
	_test_machine_turns(main)
	print("Zones: bonuses and grow dome")
	_test_zone_buildings(main)
	print("Survival: day, power")
	await _test_survival(main)
	print("Drone logistics")
	await _test_logistics(main)
	print("Adjacent hand-off")
	await _test_hand_off(main)
	print("Crafting queue (#224)")
	_test_crafting_queue(main)
	main.queue_free()
	await get_tree().process_frame
	await _test_part_blocks()
	return true


func _test_click_mining(main: Node) -> void:
	print("Click to mine")
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	# A rock with open ground diagonally up-left of it, a cell the facing keys cannot reach.
	var rock := Vector2i(-1, -1)
	for c: Vector2i in world.gen.deposits:
		if world.gen.deposits[c].type == "rock" and world.gen.is_walkable(c - Vector2i.ONE) and world.deposit_at(c - Vector2i.ONE).is_empty() \
				and world.building_at(c - Vector2i.ONE) == null:
			rock = c
			break
	p.global_position = world.center_of(rock - Vector2i.ONE)
	await _hold_click(p, rock)
	check(p.target_cell == rock and p.mine_progress > 0.0, "holding the left button on a neighbouring rock mines it")
	# A joined player: the host can only mine what the colonist faces, never a diagonal.
	world.requests = Requests.new()
	p._mine_click = true
	p._input_frame = PlayerInput.new()
	p._input_frame.mouse_left = true
	p._input_frame.cursor_cell = rock
	check(p._aim_click_mining() == PlayerInput.NO_CELL and p._input_frame.held.is_empty(), "a joined player's diagonal click holds nothing")
	p._mine_click = false
	world.requests.free()
	world.requests = null
	p.global_position = world.center_of(rock - Vector2i(3, 3))
	await _hold_click(p, rock)
	check(p.mine_progress == 0.0, "a rock three cells away is not mined")


func _hold_click(p: Player, cell: Vector2i) -> void:
	p._mine_click = true
	for i in 3:
		var frame := PlayerInput.new()
		frame.mouse_left = true
		frame.cursor_cell = cell
		p.inject_input(frame)
		await get_tree().physics_frame
	p._mine_click = false


func _test_buildings(main: Node) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	# Placement rules
	var water := Vector2i(0, 0)
	check(world.placement_error("crate", water) != "", "can't build on water")
	check(world.terrain_view != null and world.terrain_view.material != null, "painted terrain view is set up")
	check(not world.terrain.visible and world.terrain.collision_enabled, "hidden tile layer still blocks water")
	var land := _free_cell_near(world, world.gen.spawn_cell, [])
	check(world.cell_of(world.center_of(land)) == land, "land coordinates round trip")
	check(world.terrain.get_cell_source_id(land) == -1, "land has no collision tile")
	var query := PhysicsPointQueryParameters2D.new()
	var space := world.get_world_2d().direct_space_state
	query.position = world.center_of(water)
	check(not space.intersect_point(query).is_empty(), "water blocks movement in physics")
	query.position = world.center_of(land)
	check(space.intersect_point(query).is_empty(), "open land has no physics obstacle")
	var iron_cell := Vector2i(-1, -1)
	var best_d := 1e9
	for c in world.gen.deposits:
		if world.gen.deposits[c].type == "iron" and c.distance_to(world.gen.spawn_cell) < best_d:
			best_d = c.distance_to(world.gen.spawn_cell)
			iron_cell = c
	check(world.placement_error("crate", iron_cell) != "", "crate can't go on a deposit")
	check(world.placement_error("drill", iron_cell) == "", "drill can go on an iron deposit")
	for c in world.gen.deposits:
		if Items.is_tree(world.gen.deposits[c].type):
			check(world.placement_error("drill", c) != "", "drill can't go on a tree")
			break

	# Build through the player's controls: walk next to a free cell, enter build mode, place a crate.
	p.inventory = Inventory.new(8)
	main.hud.players.clear()
	p.inventory.add("regolith", 50)
	p.inventory.add("iron_plate", 40)
	p.inventory.add("iron_ore", 10)
	var taken: Array = []
	var hub_cell := _free_cell_near(world, iron_cell, taken)
	taken.append(hub_cell)
	var crate_cell := _free_cell_near(world, hub_cell, taken)
	taken.append(crate_cell)
	var smelter_cell := _free_cell_near(world, crate_cell, taken)
	taken.append(smelter_cell)
	# Stand so that the crate cell is the target.
	p.global_position = world.center_of(crate_cell) + Vector2(0, -World.TILE)
	p.facing = Vector2.DOWN
	await get_tree().physics_frame
	check(p.target_cell == crate_cell, "player targets the crate cell")
	Input.action_press("p1_build")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("p1_build")
	check(p.build_state == Player.BuildState.MENU, "B opens the build panel")
	p.start_placing("crate")
	Input.action_press("p1_use")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("p1_use")
	await get_tree().physics_frame
	var crate := world.building_at(crate_cell)
	check(crate != null and crate.id == "crate", "crate placed with Space")
	check(p.inventory.count("regolith") == 42, "crate cost 8 regolith (have %d)" % p.inventory.count("regolith"))
	p.close_build()
	p.global_position = world.center_of(crate_cell) + Vector2(0, -World.TILE * 3)

	world.place_building("smelter", smelter_cell)
	var iron_before: Dictionary = world.deposit_at(iron_cell).duplicate()
	var drill := world.place_building("drill", iron_cell)
	world.place_building("drone_hub", hub_cell)
	check(world.deposit_at(iron_cell).is_empty(), "drill replaces the deposit")

	# Run at 1x for up to 100 game seconds, stopping once plates arrive.
	GameClock.set_speed_index(1)
	var pod := world.find_building("crash_pod")
	for i in 60 * 100:
		await get_tree().process_frame
		if crate.storage.count("iron_plate") + pod.storage.count("iron_plate") > 0:
			break
	var smelter := world.building_at(smelter_cell)
	print("    drill: ", drill.info_text(), " | smelter: ", smelter.info_text(), " | crate: ", crate.info_text())
	var plates: int = crate.storage.count("iron_plate") + pod.storage.count("iron_plate")
	check(plates > 0, "drones brought ore to the smelter and plates to storage (%d plates)" % plates)

	# Pause stops machines.
	GameClock.set_speed_index(0)
	var before := smelter.info_text() + crate.info_text() + drill.info_text()
	for i in 120:
		await get_tree().process_frame
	check(before == smelter.info_text() + crate.info_text() + drill.info_text(), "pause freezes machines")
	GameClock.set_speed_index(1)

	# Removing the drill puts the deposit back.
	world.remove_building(iron_cell)
	check(not world.deposit_at(iron_cell).is_empty(), "removing a drill restores the deposit")
	check(world.deposit_at(iron_cell).size == iron_before.size and world.deposit_at(iron_cell).jitter == iron_before.jitter, "restored deposit keeps its size and jitter")
	_test_footprints(main)
	await _test_build_menu(main)
	_test_new_buildings(main)
	_test_3d_shell(main)


## The build panel: B opens it, tabs and cards, choosing starts placement, it never pauses the game.
func _test_build_menu(main: Node) -> void:
	print("Build menu")
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var menu: BuildMenu = p.menu
	check(menu != null and main.hud.menus.has(menu) and not menu.visible, "the HUD gives each player a closed build menu")
	p.close_build()
	world.note_item("iron_plate")  # lists every early building so the panel has several groups
	p.global_position = world.center_of(world.gen.spawn_cell) + Vector2(World.TILE * 6, World.TILE * 6)
	p.velocity = Vector2.ZERO
	await get_tree().physics_frame
	var elapsed := GameClock.elapsed
	var speed_before := GameClock.speed()
	Input.action_press("p1_build")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("p1_build")
	await get_tree().process_frame
	check(p.build_state == Player.BuildState.MENU and menu.visible, "B opens the panel (state MENU)")
	check(menu.focus == 0 and menu.card_ids().size() >= 5 and "drill" in menu.card_ids(), "the panel is one flat list of cards, focus on the first")
	var pos := p.global_position
	Input.action_press("p1_right")
	for i in 20:
		await get_tree().physics_frame
	Input.action_release("p1_right")
	check(p.global_position.distance_to(pos) < 1.0, "the player does not move while the panel is open")
	check(menu.focus == 1 or menu.card_ids().size() == 1, "the movement keys move the focus")
	Input.action_press("p1_next")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("p1_next")
	check(Buildings.category_of(menu.focused_id()) == "make", "next (E) jumps to the first card of the next group")
	menu.focus = menu.card_ids().find("crate")
	check(menu.focused_id() == "crate", "the base group lists the crate")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_2
	key.pressed = true
	Input.parse_input_event(key)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var expected_second := menu.open_card_ids()[1]
	check(p.build_state == Player.BuildState.PLACING and p.placing_id == expected_second, "the 2 key picks the second card in the open group and starts placing it")
	key.pressed = false
	Input.parse_input_event(key)
	await get_tree().physics_frame
	p.open_menu()
	await get_tree().process_frame
	menu.focus = menu.card_ids().find("crate")
	check(GameClock.speed() == speed_before and GameClock.elapsed > elapsed, "game time keeps running while the panel is open")
	check(",".join(Buildings.in_category("make")) == "smelter,refinery,fabricator,grow_dome,garden_plot,road,depot", "the make group lists the machines in progression order, then the road and depot")
	world.seen_items.erase("glass")
	check(menu.is_locked("refinery") and menu._pick("refinery") == "", "a locked building can't be picked from the panel")
	world.note_item("glass")
	check(not menu.is_locked("refinery") and menu._pick("refinery") == "refinery", "the building unlocks when its item is first seen")
	var inv_before := p.inventory
	p.inventory = Inventory.new(8)
	p.inventory.add("regolith", 3)
	var lines := Buildings.cost_lines("crate", p.inventory)
	check(lines.size() == 1 and lines[0].have == 3 and lines[0].need == 8 and not lines[0].ok, "cost lines show have and need and flag a shortage")
	check(Buildings.missing_text("crate", p.inventory) == "Need 5 more Rock", "missing_text names the shortfall")
	p.inventory.add("regolith", 5)
	check(Buildings.cost_lines("crate", p.inventory)[0].ok and Buildings.missing_text("crate", p.inventory) == "", "costs update live as the inventory changes")
	p.inventory = inv_before
	menu.focus = menu.card_ids().find("crate")
	Input.action_press("p1_use")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("p1_use")
	check(p.build_state == Player.BuildState.PLACING and p.placing_id == "crate", "choosing a card starts placement of that building")
	await get_tree().process_frame
	check(menu.visible, "the bar stays while placing from it")
	Input.action_press("p1_cancel")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("p1_cancel")
	await get_tree().physics_frame
	check(p.build_state == Player.BuildState.MENU, "Esc goes back to the bar")
	Input.action_press("p1_cancel")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("p1_cancel")
	check(p.build_state == Player.BuildState.NONE, "Esc closes the panel")
	await get_tree().physics_frame
	await get_tree().physics_frame
	await _test_placement(main)
	await _test_faced_footprint(main)
	await _test_rotate_preview(main)


## Shore pump, silo and burner generator.
func _test_new_buildings(main: Node) -> void:
	print("Shore pump, silo and burner generator")
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	p.global_position = world.center_of(world.gen.spawn_cell) + Vector2(World.TILE * 30, 0)
	var spawn := world.gen.spawn_cell
	# Shore pump: water edge only, 1 water per 2 s, full at 30.
	var shore := _find_anchor(world, "shore_pump", 0, spawn, func(fp: Array[Vector2i]) -> bool: return world.placement_error("shore_pump", fp[0]) == "")
	var inland := _find_anchor(world, "crate", 0, spawn, func(fp: Array[Vector2i]) -> bool:
		return world.placement_error("crate", fp[0]) == "" and not world._touches_water(fp[0]))
	check(world.placement_error("shore_pump", inland) == "Needs water next to it", "the pump can't go on an inland cell")
	check(shore.x >= 0 and world.placement_error("shore_pump", shore) == "", "the pump can go on a land cell by the water")
	check(Buildings.place_rule("shore_pump") == "water_edge" and Buildings.category_of("shore_pump") == "gather", "the pump is a gather building with the water edge rule")
	var pump := world.place_building("shore_pump", shore)
	world.power.ratio = 1.0
	var spring: bool = world.gen.zone_at(shore).get("type", "") == "spring"
	check(pump.zone_mult == (1.5 if spring else 1.0), "pump bonus matches its zone (%s)" % world.gen.zone_at(shore).get("name", "none"))
	if spring:
		pump._tick(10.0)
		check(pump.storage.count("water") == 7, "a pump in a spring fills 1.5x faster (%d)" % pump.storage.count("water"))
		pump.storage.remove("water", 99)
		check(pump.info_text().contains("+50% spring"), "pump info shows the spring bonus")
	pump.zone_mult = 1.0  # the numbers below are for ground without a bonus
	pump._tick(10.0)
	check(pump.storage.count("water") == 5, "the pump holds 5 water after 10 s at full power (%d)" % pump.storage.count("water"))
	pump.storage.remove("water", 99)
	world.power.ratio = 0.5
	pump._tick(10.0)
	check(pump.storage.count("water") >= 2 and pump.storage.count("water") <= 3, "at half power it makes about half (%d)" % pump.storage.count("water"))
	world.power.ratio = 1.0
	pump._tick(1000.0)
	check(pump.storage.count("water") == ShorePump.CAPACITY, "the pump stops when its tank is full")
	check(pump.has_output() and pump.info_text().begins_with("Shore pump: 30/30 water"), "the pump offers its water to drones and shows the tank")
	var taker := Inventory.new(8)
	var fake := Player.new()
	fake.inventory = taker
	check(pump.interact(fake) == "Took 30 water" and taker.count("water") == 30 and pump.storage.count("water") == 0, "using the pump hands over its water")
	fake.free()
	world.remove_building(shore)

	# Silo: 2x2, 24 slots, drones deliver here before crates.
	var block := _find_block(world, spawn + Vector2i(0, 24), 9, 3)
	check(block.x >= 0, "found open ground for the silo test")
	var silo_at := block + Vector2i(5, 0)
	check(world.placement_error("silo", silo_at) == "", "the silo can go on four free cells")
	var silo := world.place_building("silo", silo_at)
	var all_same := true
	for c in Buildings.footprint("silo", silo_at, 0):
		all_same = all_same and world.building_at(c) == silo
	check(all_same and silo.storage.slots.size() == 24 and silo.is_storage(), "the silo covers four cells and has 24 slots")
	check(silo.has_output() == false and silo.info_text() == "Silo: 0 items (0/24 slots)", "the silo shows its fill and is not emptied by drones")
	silo.storage.add("regolith", 70)
	check(silo.info_text() == "Silo: 70 items (2/24 slots)", "the silo counts items and used slots")
	silo.storage.remove("regolith", 70)
	var hub: DroneHub = world.place_building("drone_hub", block)
	var crate := world.place_building("crate", block + Vector2i(2, 0))
	var dest: Building = hub.find_destination("iron_ore", crate.global_position)
	check(dest == silo, "a drone delivers to the silo before a nearer crate")
	silo.storage = Inventory.new(1)
	silo.storage.add("coal", 50)
	check(hub.find_destination("iron_ore", crate.global_position) == crate, "a full silo falls through to the crate")
	check(Building.RANK_MACHINE < Building.RANK_SILO and Building.RANK_SILO < Building.RANK_CRATE and silo.storage_rank() == Building.RANK_SILO and crate.storage_rank() == Building.RANK_CRATE, "storage ranks order machines, silos, crates")
	world.remove_building(block)
	world.remove_building(block + Vector2i(2, 0))
	world.remove_building(silo_at + Vector2i(1, 1))

	# Burner generator: 2x1, power only while it has fuel.
	var spot := _find_block(world, spawn + Vector2i(0, 30), 2, 2)
	var burner := world.place_building("burner_gen", spot)
	check(world.building_at(spot + Vector2i(1, 0)) == burner and burner.size == Vector2i(2, 1), "the burner covers two cells in a row")
	check(burner.power_output() == 0.0 and burner.info_text().begins_with("Burner: no fuel"), "an empty burner makes no power")
	check(burner.accepts_delivery("coal") and not burner.accepts_delivery("iron_ore") and burner.deliver("iron_ore", 3) == 3, "the burner refuses non-fuel")
	check(burner.deliver("coal", 2) == 0 and burner.power_output() == BurnerGen.POWER, "with coal loaded it adds 10 power")
	var energy := 0.0
	for i in 70:
		energy += burner.power_output()
		burner._tick(1.0)
	check(is_equal_approx(energy, 600.0) and burner.power_output() == 0.0, "2 coal burn 60 game seconds at +10 (%.0f)" % energy)
	burner.deliver("wood", 1)
	energy = 0.0
	for i in 30:
		energy += burner.power_output()
		burner._tick(1.0)
	check(is_equal_approx(energy, 150.0), "1 wood burns 15 game seconds (%.0f)" % energy)
	check(burner.deliver("coal", 25) == 5 and burner.fuel_count() == BurnerGen.MAX_FUEL and not burner.accepts_delivery("coal"), "the hopper holds 20 fuel")
	burner.fuel.clear()
	var loader := Player.new()
	loader.inventory = Inventory.new(8)
	loader.inventory.add("coal", 3)
	check(burner.load_interact(loader) == "Loaded 3 Coal" and burner.fuel_count() == 3 and loader.inventory.count("coal") == 0, "the load key loads burner fuel from the inventory")
	loader.free()
	check(burner.info_text().begins_with("Burner: coal 3"), "the burner shows its fuel")
	var grid := PowerGrid.new()
	grid.update([burner], 1.0)
	check(grid.supply == BurnerGen.POWER, "the burner feeds the power grid")
	world.remove_building(spot + Vector2i(1, 0))
	check(world.building_at(spot) == null, "removing from the second cell frees the burner")
	Buildings.test_defs.clear()


## Without a mouse a multi-cell footprint starts on the faced cell, whichever way the colonist faces.
func _test_faced_footprint(main: Node) -> void:
	print("Faced footprint")
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var here := world.cell_of(world.center_of(world.gen.spawn_cell + Vector2i(0, 8)))
	p.global_position = world.center_of(here)
	for id: String in ["trade_pad", "silo"]:
		for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			p.facing = dir
			p.start_placing(id)
			await get_tree().physics_frame
			await get_tree().physics_frame
			var cells := p.ghost_cells()
			check(cells.has(p.target_cell) and not cells.has(here) and p.ghost_error() != "Step out of the way",
				"a %s placed facing %s starts on the faced cell, clear of the colonist" % [id, dir])
	var pod := world.find_building(Coop.POD_ID)
	p.global_position = world.center_of(pod.cell + Vector2i(0, 4))
	p.facing = Vector2.DOWN
	p.start_placing("silo")
	await get_tree().physics_frame
	p._input_frame.cursor_cell = pod.cell
	check(p.pipette_target() == pod, "copy while placing takes the building the mouse aims at, also after walking")
	p.close_build()


## One rotate press turns the preview a quarter turn, for square footprints too, and the building keeps it (#851).
func _test_rotate_preview(main: Node) -> void:
	print("Rotate preview")
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var ghost: BuildGhost = null
	for g: BuildGhost in get_tree().get_nodes_in_group("build_ghosts"):
		if g.player == p:
			ghost = g
	p.inventory = Inventory.new(8)
	var stuck: Array[String] = []
	var yaw_of := func(rot: int) -> float: return wrapf(rot * -PI / 2.0, -PI, PI)
	for id in Buildings.menu_ids():
		if id in [Buildings.CABLE, Roads.ID] or Buildings.upgrade_from(id) != "" or not Buildings.def(id).has("model"):
			continue
		p.start_placing(id)
		var turns_ok := true
		for press in range(1, 5):
			await _press_rotate()
			turns_ok = turns_ok and p.placing_rot == press % 4 and is_equal_approx(wrapf(ghost._model.rotation.y, -PI, PI), yaw_of.call(press % 4))
		if not turns_ok:
			stuck.append(id)
	check(stuck.is_empty(), "each press of rotate turns the preview 90 degrees, four return it (stuck: %s)" % [stuck])

	p.inventory.add("wood", 4)
	var free := _find_anchor(world, "bench", 0, world.gen.spawn_cell + Vector2i(0, 16), func(fp: Array[Vector2i]) -> bool:
		return world.placement_error("bench", fp[0]) == "" and world.gen.is_walkable(fp[0] + Vector2i(0, -1)))
	p.global_position = world.center_of(free + Vector2i(0, -1))
	p.facing = Vector2.DOWN
	p.start_placing("smelter")
	await _press_rotate()
	var smelter_rot := p.placing_rot
	p.start_placing("bench")
	await _press_rotate()
	Input.action_press("p1_use")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("p1_use")
	var placed := world.building_at(free)
	var placed_yaw: float = main.views.buildings._buildings[placed].rotation.y if placed != null else 0.0
	var preview_yaw: float = ghost._model.rotation.y
	world.restore(JSON.parse_string(JSON.stringify(world.snapshot())))
	var loaded := world.building_at(free)
	check(smelter_rot == 1 and placed != null and is_equal_approx(placed_yaw, preview_yaw) and loaded != null and loaded.rot == 1
			and is_equal_approx(main.views.buildings._buildings[loaded].rotation.y, preview_yaw), "the placed building faces like the preview, also after save and load")
	world.remove_building(free)

	var block := _find_block(world, world.gen.spawn_cell + Vector2i(0, 20), 3, 4)
	p.global_position = world.center_of(block + Vector2i(1, -1))
	p.start_placing("burner_gen")
	await _press_rotate()
	var cells := p.ghost_cells()
	var crate := world.place_building("crate", cells[1])
	await get_tree().process_frame
	await get_tree().process_frame
	var shown: Array = ghost._cells.map(func(m: MeshInstance3D) -> Vector2i: return world.cell_of(Vector2(m.global_position.x, m.global_position.z) / Space.PX_TO_M))
	var colours: Array = ghost._cells.map(func(m: MeshInstance3D) -> Color: return (m.material_override as StandardMaterial3D).albedo_color)
	check(cells[1] - cells[0] == Vector2i(0, 1) and shown == Array(cells) and colours == [BuildGhost.WAITING_CELL, BuildGhost.BLOCKED_CELL],
		"a turned 2x1 shows turned footprint cells and their validity colours (%s %s)" % [shown, colours])
	world.remove_building(crate.cell)
	p.close_build()


func _press_rotate() -> void:
	Input.action_press("p1_rotate")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("p1_rotate")
	await get_tree().process_frame
	await get_tree().process_frame


## Placing with the ghost: validity, mouse fallback, rotation, keeping the tool, Esc and placing while paused.
func _test_placement(main: Node) -> void:
	print("Placement ghost")
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var crate_def: Dictionary = Buildings.DEFS.crate
	Buildings.test_defs["_g2x1"] = {"name": "g", "cost": {"regolith": 1}, "size": Vector2i(2, 1), "script": crate_def.script, "model": "", "color": Color.WHITE}
	p.inventory = Inventory.new(8)
	p.inventory.add("regolith", 50)
	var free := _find_anchor(world, "_g2x1", 0, world.gen.spawn_cell + Vector2i(0, 8), func(fp: Array[Vector2i]) -> bool:
		return fp.all(func(c: Vector2i) -> bool: return world.gen.is_walkable(c) and not world.gen.deposits.has(c) and world.placement_error("crate", c) == ""))
	# Stand above the free cell so it is the facing target.
	p.global_position = world.center_of(free + Vector2i(0, -1))
	p.facing = Vector2.DOWN
	p.start_placing("crate")
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(p.build_state == Player.BuildState.PLACING and p.cursor_cell == p.target_cell, "the cursor follows the facing cell without a mouse")
	check(p.ghost_valid() == (world.placement_error("crate", p.ghost_anchor()) == "" and Buildings.can_afford("crate", p.inventory)), "ghost validity is placement_error plus can_afford")
	check(p.ghost_error() == "" and p.ghost_valid(), "a free cell with enough regolith gives a valid ghost")
	var poor := p.inventory
	p.inventory = Inventory.new(8)
	check(p.ghost_error() == "Need 8 more Rock" and not p.ghost_valid(), "a missing cost makes the ghost invalid and says why")
	p.inventory = poor
	# A mouse cell far away falls back to the facing cell; a near one wins.
	var here := world.cell_of(p.global_position)
	check(p.pick_cursor(here + Vector2i(20, 0)) == p.target_cell, "a mouse cell 20 cells away falls back to the facing cell")
	check(p.pick_cursor(Player.NO_CELL) == p.target_cell, "no mouse cell falls back to the facing cell")
	check(p.pick_cursor(here + Vector2i(3, 2)) == here + Vector2i(3, 2), "a mouse cell in range is used")
	# Water is invalid.
	var wet := Vector2i(-1, -1)
	for y in range(0, WorldGen.BASE_GRID, 2):
		for x in range(0, WorldGen.BASE_GRID, 2):
			if wet.x < 0 and world.gen.is_water(Vector2i(x, y)):
				wet = Vector2i(x, y)
	check(p.pick_cursor(wet) == p.target_cell, "the water cell is out of range from here")
	p.cursor_cell = wet
	check(not p.ghost_valid() and p.ghost_error() == "Can't build on water", "the ghost on water is invalid")
	# Rotation: a 2x1 turns its footprint.
	p.start_placing("_g2x1")
	p.rotate_placing()
	check(p.placing_rot == 1 and Buildings.size_of("_g2x1", p.placing_rot) == Vector2i(1, 2), "R turns a 2x1 building")
	# The cursor sits in the middle of a 3x3 footprint and at the top-left of a 2x2.
	Buildings.test_defs["_g3x3"] = {"name": "g", "cost": {}, "size": Vector2i(3, 3), "script": crate_def.script, "model": "", "color": Color.WHITE}
	p.start_placing("_g3x3")
	p.cursor_cell = Vector2i(10, 10)
	check(p.ghost_anchor() == Vector2i(9, 9), "the cursor is the centre cell of a 3x3")
	# Placing keeps PLACING, works while paused, and costs the price.
	p.start_placing("crate")
	await get_tree().physics_frame
	GameClock.set_speed_index(0)
	var regolith := p.inventory.count("regolith")
	Input.action_press("p1_use")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("p1_use")
	var placed := world.building_at(free)
	check(placed != null and placed.id == "crate", "Space places the building while the game is paused")
	check(p.build_state == Player.BuildState.PLACING and p.placing_id == "crate", "placing stays active after a building is placed")
	check(p.inventory.count("regolith") == regolith - 8, "placing paid the cost")
	# X removes the building under the cursor and refunds it.
	Input.action_press("p1_demolish")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("p1_demolish")
	Input.action_press("p1_use")  # answers "Are you sure?" (#743)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("p1_use")
	check(world.building_at(free) == null and p.inventory.count("regolith") == regolith, "X removes the building under the cursor with a full refund")
	GameClock.set_speed_index(1)
	Input.action_press("p1_cancel")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("p1_cancel")
	check(p.build_state == Player.BuildState.NONE, "Esc cancels placement")
	# The ghost node exists for the player and shows only while placing.
	var ghost: BuildGhost = null
	for g: BuildGhost in get_tree().get_nodes_in_group("build_ghosts"):
		if g.player == p:
			ghost = g
	check(ghost != null, "each player has a build ghost")
	check(ghost != null and not ghost.visible, "the ghost is hidden when not placing")
	p.start_placing("crate")
	await get_tree().process_frame
	await get_tree().process_frame
	check(ghost != null and ghost.visible and ghost.get_child_count() > 1, "the ghost shows its model and footprint while placing")
	p.close_build()
	Buildings.test_defs.clear()


## Multi-cell buildings on test-only defs: footprints, rotation, placement rules and removal.
func _test_footprints(main: Node) -> void:
	print("Footprints")
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	p.global_position = world.center_of(world.gen.spawn_cell) + Vector2(World.TILE * 30, 0)
	var crate_def: Dictionary = Buildings.DEFS.crate
	Buildings.test_defs["_t2x2"] = {"name": "t2x2", "cost": {}, "size": Vector2i(2, 2), "script": crate_def.script, "model": "", "color": Color.WHITE}
	Buildings.test_defs["_t2x1"] = {"name": "t2x1", "cost": {}, "size": Vector2i(2, 1), "script": crate_def.script, "model": "", "color": Color.WHITE}
	Buildings.test_defs["_tpump"] = {"name": "tp", "cost": {}, "place": "water_edge", "script": crate_def.script, "model": "", "color": Color.WHITE}
	Buildings.test_defs["_tvein"] = {"name": "tv", "cost": {}, "place": "zone_vein", "script": crate_def.script, "model": "", "color": Color.WHITE}
	var spawn := world.gen.spawn_cell
	var before := world.buildings.size()
	var a := _find_anchor(world, "_t2x2", 0, spawn, func(fp: Array[Vector2i]) -> bool: return fp.all(func(c: Vector2i) -> bool: return world.gen.is_walkable(c) and not world.gen.deposits.has(c) and world.building_at(c) == null))
	check(world.placement_error("_t2x2", a) == "", "a 2x2 fits on four free land cells")
	var b := world.place_building("_t2x2", a)
	check(world.buildings.size() == before + 1, "buildings counts a 2x2 once")
	var same := true
	for c in Buildings.footprint("_t2x2", a, 0):
		same = same and world.building_at(c) == b
	check(same and b.cell == a and b.size == Vector2i(2, 2), "building_at returns the same node for all four cells")
	check(b.global_position.is_equal_approx(world.center_of(a) + Vector2(World.TILE, World.TILE) / 2.0), "a 2x2 is centred on its four cells")
	check(world.placement_error("_t2x2", a + Vector2i(1, 1)) == "Something is already here", "overlapping one cell is refused")
	check(world.placement_error("crate", a + Vector2i(1, 0)) == "Something is already here", "a crate can't go on a covered cell")
	var other: Vector2i = a + Vector2i(1, 1)
	world.remove_building(other)
	var freed := true
	for c in Buildings.footprint("_t2x2", a, 0):
		freed = freed and world.building_at(c) == null
	check(freed and world.buildings.size() == before and b.is_queued_for_deletion(), "removing from a non-anchor cell frees all four cells")
	check(world.placement_error("_t2x2", a) == "", "freed cells are buildable again")
	# One blocked cell blocks the whole footprint.
	var wet := _find_anchor(world, "_t2x2", 0, spawn, func(fp: Array[Vector2i]) -> bool:
		return fp.any(func(c: Vector2i) -> bool: return world.gen.is_water(c)) and fp.any(func(c: Vector2i) -> bool: return not world.gen.is_water(c)))
	check(world.placement_error("_t2x2", wet) == "Can't build on water", "one water cell blocks a 2x2")
	var rocky := _find_anchor(world, "_t2x2", 0, spawn, func(fp: Array[Vector2i]) -> bool:
		return fp.any(func(c: Vector2i) -> bool: return world.gen.deposits.has(c)) and fp.all(func(c: Vector2i) -> bool: return not world.gen.is_water(c) and world.building_at(c) == null))
	check(world.placement_error("_t2x2", rocky) == "Clear the deposit first", "one deposit cell blocks a 2x2")
	# Rotation swaps a 2x1.
	var h := _find_anchor(world, "_t2x1", 0, spawn, func(fp: Array[Vector2i]) -> bool: return fp.all(func(c: Vector2i) -> bool: return world.gen.is_walkable(c) and not world.gen.deposits.has(c) and world.placement_error("_t2x1", c) == ""))
	var horiz := world.place_building("_t2x1", h, 0)
	check(world.building_at(h + Vector2i(1, 0)) == horiz and world.building_at(h + Vector2i(0, 1)) != horiz, "rot 0 covers two cells in a row")
	check(horiz.global_position.is_equal_approx(world.center_of(h) + Vector2(World.TILE / 2.0, 0)), "a 2x1 is centred between its two cells")
	world.remove_building(h)
	var v := _find_anchor(world, "_t2x1", 1, spawn, func(fp: Array[Vector2i]) -> bool: return fp.all(func(c: Vector2i) -> bool: return world.gen.is_walkable(c) and not world.gen.deposits.has(c) and world.placement_error("crate", c) == ""))
	var vert := world.place_building("_t2x1", v, 1)
	check(vert.rot == 1 and vert.size == Vector2i(1, 2) and world.building_at(v + Vector2i(0, 1)) == vert and world.building_at(v + Vector2i(1, 0)) != vert, "rot 1 covers two cells in a column")
	world.remove_building(v + Vector2i(0, 1))
	# Placement rules.
	var shore := _find_anchor(world, "_tpump", 0, spawn, func(fp: Array[Vector2i]) -> bool: return world.gen.is_walkable(fp[0]) and not world.gen.deposits.has(fp[0]) and world.placement_error("_tpump", fp[0]) == "")
	var inland := _find_anchor(world, "crate", 0, spawn, func(fp: Array[Vector2i]) -> bool: return world.gen.is_walkable(fp[0]) and not world.gen.deposits.has(fp[0]) and world.placement_error("crate", fp[0]) == "" and not world._touches_water(fp[0]))
	check(world.placement_error("_tpump", inland) == "Needs water next to it", "water_edge rule refuses an inland cell")
	check(world.placement_error("_tpump", shore) == "", "water_edge rule accepts a cell by the water")
	check(world._touches_water(shore), "the accepted cell touches water")
	check(world.placement_error("_tvein", inland) == "Needs a vein zone", "zone_vein rule refuses until zones exist")
	Buildings.test_defs.clear()


## First anchor (searching outward from `near`) whose footprint at `rot` satisfies `ok`.
func _find_anchor(world: World, id: String, rot: int, near: Vector2i, ok: Callable) -> Vector2i:
	for r in range(2, 60):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var c := near + Vector2i(dx, dy)
				var fp := Buildings.footprint(id, c, rot)
				if fp.all(func(x: Vector2i) -> bool: return world.gen.in_bounds(x)) and ok.call(fp):
					return c
	return Vector2i(-1, -1)


## The 3D scene around the hidden 2D logic: space mapping, terrain chunks, camera, sun.
func _test_3d_shell(main: Node) -> void:
	print("3D shell")
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var v := Space.to_3d(Vector2(128.0, 64.0), 2.0)
	check(is_equal_approx(v.x, 2.0 * Space.CELL_M) and is_equal_approx(v.z, Space.CELL_M) and is_equal_approx(v.y, 2.0), "Space maps map +x to X, map +y to Z and height to Y")
	check(Space.to_2d(v).is_equal_approx(Vector2(128.0, 64.0)), "Space round-trips 2D positions")
	check(not main.get_node("Logic").visible and main.get_node("Logic/Objects") == main.objects, "game logic lives in the hidden Logic layer")
	var tv: TerrainView = world.terrain_view
	var per_side := WorldGen.BASE_GRID / TerrainView.CHUNK_CELLS
	check(tv.get_parent() == main.get_node("Terrain") and tv.chunks.size() == per_side * per_side, "terrain is %dx%d chunk meshes" % [per_side, per_side])
	var lo := INF
	var hi := -INF
	for cy in range(0, WorldGen.BASE_GRID, 4):
		for cx in range(0, WorldGen.BASE_GRID, 4):
			var h := tv.height_at(Vector2(cx + 0.5, cy + 0.5))
			lo = minf(lo, h)
			hi = maxf(hi, h)
	check(hi - lo > 0.8 and lo >= TerrainView.HEIGHT_MIN_M and hi <= TerrainView.HEIGHT_MAX_M, "terrain relief is %.2f m and fits the chunk bounds" % (hi - lo))
	var wet := Vector2i(-1, -1)
	var dry := Vector2i(-1, -1)
	for y in range(0, WorldGen.BASE_GRID, 3):
		for x in range(0, WorldGen.BASE_GRID, 3):
			var c := Vector2i(x, y)
			if wet.x < 0 and world.gen.region_at(c) == WorldGen.Region.LAKE:
				wet = c
			if dry.x < 0 and world.gen.region_at(c) == WorldGen.Region.RED_PLAINS:
				dry = c
	check(wet.x >= 0 and tv.height_at(Vector2(wet) + Vector2(0.5, 0.5)) < tv.height_at(Vector2(dry) + Vector2(0.5, 0.5)) - 0.3, "lakes sit lower than the plains")
	var cam: CameraRig = main.camera
	cam.snap_to_target()
	check(cam.projection == Camera3D.PROJECTION_ORTHOGONAL and is_equal_approx(cam.rotation_degrees.x, -CameraRig.PITCH_DEG), "camera is orthographic and tilted 48 degrees")
	var ground := Space.to_3d(p.global_position)
	var looking := cam.position + (-cam.global_transform.basis.z) * CameraRig.DISTANCE
	check(Vector2(looking.x, looking.z).distance_to(Vector2(ground.x, ground.z)) < 0.2, "camera looks at the player")
	var size_before := cam.size
	cam.base_zoom *= 2.0
	cam.snap_to_target()
	check(is_equal_approx(cam.size * 2.0, size_before), "zooming in halves the visible height")
	cam.base_zoom /= 2.0
	cam.snap_to_target()
	var far := cam.clamp_focus(Vector3(-1000.0, 0.0, -1000.0))
	check(far.x > 0.0 and far.z > 0.0, "camera stops at the map edge")
	check(main.light.sun.light_energy > 0.5, "sun is up at the start of a run")
	check(is_equal_approx(main.light.sun.shadow_blur, WorldLight.SHADOW_BLUR) and is_equal_approx(main.light.sun.shadow_opacity, WorldLight.SHADOW_OPACITY), "sun shadows use the soft blur and opacity constants")
	check(tv.material != null and tv.material.shader != null, "terrain shader material is loaded")
	main.light.set_daylight(0.0)
	check(main.light.sun.light_energy < 0.05 and main.light.env.ambient_light_energy < 0.6, "night dims the sun and the ambient light")
	main.light.set_daylight(1.0)
	var any_cell := world.gen.deposits.keys()[0] as Vector2i
	check(main.views.props.has_prop(any_cell), "every deposit has a stop-gap prop")
	check(main.views.get_node("Colonist1") != null and main.views.props.batch_count() > 0 and main.views.props.has_prop(any_cell), "colonist and buildings have stop-gap models")
	_test_rock_clumps(main)


## One grass clump beside each exposed plains rock: placement, determinism and the prop lifecycle.
func _test_rock_clumps(main: Node) -> void:
	print("Rock grass clumps")
	var world: World = main.world
	var views: StopgapViews = main.views
	var clumps: Dictionary = views.props._clumps
	check(clumps.size() > 0, "seed 42 has grass clumps (%d)" % clumps.size())
	var all_rocks := true
	for c: Vector2i in clumps:
		all_rocks = all_rocks and world.gen.deposits.has(c) and world.gen.deposits[c].type == "rock" \
			and world.gen.region_at(c) == WorldGen.Region.RED_PLAINS
	check(all_rocks, "every clump belongs to a plains rock")
	var rocks := 0
	for c: Vector2i in world.gen.deposits:
		if world.gen.deposits[c].type == "rock" and world.gen.region_at(c) == WorldGen.Region.RED_PLAINS:
			rocks += 1
	check(rocks == clumps.size(), "every plains rock has exactly one clump (%d of %d)" % [clumps.size(), rocks])
	var other := PropView.new()
	main.add_child(other)
	other.setup(world, world.terrain_view)
	var same: bool = other._clumps.size() == clumps.size()
	for c: Vector2i in clumps:
		same = same and other._clumps.has(c) and (other._clumps[c].xf as Transform3D).origin.is_equal_approx((clumps[c].xf as Transform3D).origin)
	check(same, "a second build with the same seed puts the clumps in the same places")
	other.queue_free()
	var cell: Vector2i = clumps.keys()[0]
	var rock_pos: Vector3 = (clumps[cell].xf as Transform3D).origin
	var ground := Space.to_3d((Vector2(cell) + Vector2(0.5, 0.5)) * float(World.TILE))
	var gap := Vector2(rock_pos.x - ground.x, rock_pos.z - ground.z).length() / Space.PX_TO_M
	check(gap > 30.0 and gap < 90.0, "a clump sits just outside its rock (%.0f px away)" % gap)
	var before := _live_clump_nodes(views)
	var saved: Dictionary = world.gen.deposits[cell].duplicate()
	world.gen.deposits.erase(cell)
	world.deposit_depleted.emit(cell)
	check(not clumps.has(cell) and _live_clump_nodes(views) == before - 1, "removing the rock removes its clump")
	world.gen.deposits[cell] = saved
	world.deposit_restored.emit(cell)
	check(clumps.has(cell) and _live_clump_nodes(views) == clumps.size(), "restoring the rock gives exactly one clump")
	var pod := world.place_building("crate", cell)
	if pod != null:
		check(not clumps.has(cell), "covering the rock with a building removes its clump")
		world.remove_building(cell)
	check(clumps.has(cell), "removing the building brings the clump back")


## Clump instances drawn by the batches (a freed batch that is still queued does not count).
func _live_clump_nodes(views: StopgapViews) -> int:
	return views.props.batched_count(true)


## A free land cell inside a zone of `type` (no deposit, no building), or (-1, -1).
func _zone_cell(world: World, type: String, taken: Array) -> Vector2i:
	for z in world.gen.zones:
		if z.type != type:
			continue
		for dy in range(-6, 7):
			for dx in range(-6, 7):
				var c: Vector2i = z.centre + Vector2i(dx, dy)
				if world.gen.zone_at(c).get("type", "") == type and world.placement_error("crate", c) == "" and not taken.has(c):
					return c
	return Vector2i(-1, -1)


## The first free land cell near the pod in no zone at all, with another one to its right for a second building.
func _no_zone_cell(world: World, taken: Array) -> Vector2i:
	var free := func(c: Vector2i) -> bool:
		return world.gen.zone_at(c).is_empty() and world.placement_error("crate", c) == "" and not taken.has(c)
	for dy in range(-30, 31):
		for dx in range(-30, 31):
			var c := world.gen.spawn_cell + Vector2i(dx, dy)
			if free.call(c) and free.call(c + Vector2i.RIGHT):
				return c
	return Vector2i(-1, -1)


func _test_zone_buildings(main: Node) -> void:
	var world: World = main.world
	var taken: Array = []
	GameClock.elapsed = GameClock.DAY_LENGTH * (0.5 - GameClock.START_TIME)  # noon
	var sunny := _zone_cell(world, "sunny", taken)
	taken.append(sunny)
	var plain := _no_zone_cell(world, taken)
	taken.append(plain)
	check(sunny != Vector2i(-1, -1) and plain != Vector2i(-1, -1), "found a sunny cell and a zone-free cell")
	var s1 := world.place_building("solar", sunny)
	var s2 := world.place_building("solar", plain)
	check(is_equal_approx(s1.power_output(), 10.0), "solar on a sunny flat makes 10 at noon")
	check(is_equal_approx(s2.power_output(), 8.0), "solar elsewhere makes 8 at noon")
	check(s1.info_text().contains("+25% sunny flat"), "solar info shows the zone bonus")
	GameClock.elapsed = 0.0
	# Grow dome: water 1 -> biomass 2 per 8 s, 1.5x in fertile ground
	world.note_item("glass")
	check(Recipes.for_machine("grow_dome") == ["biomass"], "grow dome has the biomass recipe")
	var fertile := _zone_cell(world, "fertile", taken)
	taken.append(fertile)
	var d1 := world.place_building("grow_dome", plain + Vector2i(1, 0)) as Machine
	var d2 := world.place_building("grow_dome", fertile) as Machine
	world.power.ratio = 1.0
	check(d1.recipe == "biomass", "grow dome runs biomass")
	d1.deliver("water", 5)
	d2.deliver("water", 5)
	_run_machine(d1, 8.25)
	check(d1.storage.count("biomass") == 2 and d1.inputs.water == 4, "grow dome: 1 water makes 2 biomass in 8 s")
	_run_machine(d2, 5.0)
	check(d2.zone_mult == 1.5 and d2.storage.count("biomass") == 0, "dome in fertile ground has the 1.5x bonus (not done at 5 s)")
	_run_machine(d2, 0.5)
	check(d2.storage.count("biomass") == 2, "fertile dome finishes a batch in 8/1.5 s")
	check(d1.accepts_delivery("water") and not d1.accepts_delivery("iron_ore"), "grow dome accepts water only")
	check(d1.has_output(), "drones can collect biomass from the dome")
	for b in [s1, s2, d1, d2]:
		world.remove_building(b.cell)
	# Vein extractor: only inside a vein, mines the vein's ore, covers deposits and restores them
	world.note_item("aluminium")
	var vein: Dictionary = {}
	for z in world.gen.zones:
		if z.type == "vein" and z.ore == "iron":
			vein = z
			break
	var covered := Vector2i(-1, -1)
	var empty := Vector2i(-1, -1)
	for dy in range(-12, 13):
		for dx in range(-12, 13):
			var c: Vector2i = vein.centre + Vector2i(dx, dy)
			if world.gen.zone_at(c).get("id", -2) != vein.id or not world.placement_error("vein_extractor", c) == "":
				continue
			if world.gen.deposits.has(c) and covered == Vector2i(-1, -1):
				covered = c
			elif not world.gen.deposits.has(c) and empty == Vector2i(-1, -1):
				empty = c
	check(world.placement_error("vein_extractor", plain) == "Needs a vein zone", "extractor can't be placed outside a vein")
	check(empty != Vector2i(-1, -1), "extractor can be placed inside the iron vein")
	var ext := world.place_building("vein_extractor", empty) as VeinExtractor
	vein["purity"] = "normal"  # this test counts ore at the base rate
	world.power.ratio = 1.0
	for i in 60:
		ext._tick(0.25)
	check(ext.storage.count("iron_ore") == 10, "extractor holds 10 iron ore after 15 game s (%d)" % ext.storage.count("iron_ore"))
	check(ext.info_text().begins_with("Vein extractor (Iron vein"), "extractor info names the vein")
	for i in 400:
		ext._tick(0.25)
	check(ext.storage.count("iron_ore") == VeinExtractor.CAPACITY, "extractor stops at capacity")
	if covered != Vector2i(-1, -1):
		var type: String = world.gen.deposits[covered].type
		var e2 := world.place_building("vein_extractor", covered)
		check(not world.gen.deposits.has(covered), "extractor covers the deposit under it")
		world.remove_building(e2.cell)
		check(world.gen.deposits.has(covered) and world.gen.deposits[covered].type == type, "removal restores the covered deposit")
	world.remove_building(empty)
	# the 2x2 footprint must sit fully in one vein zone
	var edge_anchor := Vector2i(-1, -1)
	for dy in range(-14, 15):
		for dx in range(-14, 15):
			var a: Vector2i = vein.centre + Vector2i(dx, dy)
			var ids := {}
			for c in Buildings.footprint("vein_extractor", a, 0):
				ids[world.gen.zone_at(c).get("id", -1)] = true
			if ids.size() > 1 and edge_anchor == Vector2i(-1, -1):
				edge_anchor = a
	check(edge_anchor == Vector2i(-1, -1) or world.placement_error("vein_extractor", edge_anchor) != "", "extractor can't straddle the edge of a vein")
	# overlay fades in while placing a zone-aware building
	var tv: TerrainView = world.terrain_view
	var pl: Player = main.get_node("Logic/Objects/Player1")
	pl.start_placing("vein_extractor")
	check(tv.zone_overlay_target == 1.0, "placing an extractor fades the zone overlay in")
	pl.close_build()
	check(tv.zone_overlay_target == 0.0, "cancelling placement fades it out again")
	pl.start_placing("crate")
	check(tv.zone_overlay_target == 0.0, "a crate does not show the overlay")
	pl.close_build()
	check(Buildings.zone_bonus_text("solar", world.gen, [sunny]) == "+25% sunny flat", "ghost bonus tag text for solar on a sunny cell")


func _test_production(main: Node) -> void:
	var world: World = main.world
	var taken: Array = []
	var near := world.gen.spawn_cell + Vector2i(6, 0)
	# Data
	var plate: Dictionary = Recipes.RECIPES.iron_plate
	check(plate.machine == "smelter" and plate["in"] == {"iron_ore": 1} and plate.out == {"iron_plate": 1}, "iron plate is a 1-to-1 smelter recipe")
	var info_w := BuildMenu.CARD_W - 2.0 * BuildMenu.CARD_PAD.x  # the text width of the card
	var info_font := ThemeDB.fallback_font
	var too_long: Array[String] = []
	for id in Buildings.menu_ids():  # the card shows the focused building's text on one line
		var lines_h := info_font.get_multiline_string_size(String(Buildings.def(id).get("info", "")), HORIZONTAL_ALIGNMENT_LEFT, info_w, BuildMenu.FONT_TEXT).y
		if lines_h > info_font.get_height(BuildMenu.FONT_TEXT) + 1.0:
			too_long.append("%s %.0f" % [id, lines_h])
	check(too_long.is_empty(), "every building's info text fits in one line of the build card %s" % [too_long])
	for r in Recipes.RECIPES:
		var rec: Dictionary = Recipes.RECIPES[r]
		if rec.machine == Recipes.HAND:
			check(rec.time == 0.0, "recipe %s is made by hand, at once" % r)
			continue
		check(rec.time > 0.0, "recipe %s has a time" % r)
		var mach := false
		for b in Buildings.DEFS:
			if Buildings.DEFS[b].get("machine", "") == rec.machine:
				mach = true
		check(mach, "recipe %s has a machine building" % r)
		for item in rec["in"]:
			check(Items.ITEMS.has(item), "recipe %s input %s is an item" % [r, item])
		for item in rec.out:
			check(Items.ITEMS.has(item), "recipe %s output %s is an item" % [r, item])
	for id in Buildings.DEFS:
		for item in Buildings.DEFS[id].cost:
			check(Items.ITEMS.has(item), "%s cost item %s exists" % [id, item])
	for id in ["refinery", "fabricator"]:
		check(ResourceLoader.exists(Buildings.DEFS[id].model), "%s model exists" % id)
	# Unlocks
	world.seen_items.clear()
	check(not Recipes.is_unlocked("glass", world.seen_items), "glass is locked at the start")
	world.note_item("regolith")
	world.note_item("salt")
	check(Recipes.is_unlocked("glass", world.seen_items), "glass unlocks once regolith and salt are seen")
	var c1 := _find_block(world, near, 2, 2)  # clear of the wreck by the pod
	taken.append(c1)
	check(world.placement_error("refinery", c1) != "", "refinery is locked before glass")
	check(Buildings.unlock_hint("refinery", world.seen_items) == "Make Glass to unlock", "unlock hint names the item")
	world.note_item("glass")
	check(world.placement_error("refinery", c1) == "", "refinery unlocks after glass is seen")
	# Smelter: iron plate takes 3 s, glass 4 s, half speed at half power
	var sm := world.place_building("smelter", c1) as Machine
	check(sm.recipe == "iron_plate", "smelter starts on iron plates")
	check(sm.deliver("iron_ore", 3) == 0 and sm.inputs.iron_ore == 3, "smelter takes ore")
	check(sm.deliver("salt", 1) == 1, "smelter refuses inputs its recipe does not use")
	world.power.ratio = 1.0
	_run_machine(sm, 3.25)
	check(sm.storage.count("iron_plate") == 1 and sm.inputs.iron_ore == 2, "smelter makes a plate in 3 s")
	world.power.ratio = 0.5
	_run_machine(sm, 3.25)
	check(sm.storage.count("iron_plate") == 1, "half power: half speed")
	world.power.ratio = 1.0
	sm.set_recipe("glass")
	check(sm.recipe == "glass" and sm.progress == 0.0, "recipe switch resets progress")
	sm.deliver("regolith", 2)
	sm.deliver("salt", 1)
	_run_machine(sm, 4.25)
	check(sm.storage.count("glass") == 1 and sm.inputs.get("regolith", 0) == 0, "glass recipe consumes 2 regolith + 1 salt")
	_run_machine(sm, 20.0)
	check(sm.storage.count("glass") == 1, "no input: smelter idles")
	check(sm.status() == "No input", "idle machine says why")
	# Output full stops the machine
	sm.set_recipe("iron_plate")
	sm.inputs["iron_ore"] = 5
	sm.storage.add("iron_plate", Machine.OUTPUT_MAX - sm.storage.count("iron_plate"))
	sm.storage.add("glass", 0)
	_run_machine(sm, 10.0)
	check(sm.storage.count("iron_plate") == Machine.OUTPUT_MAX and sm.inputs.iron_ore == 5 or sm.status() == "Output full",
		"machine stops when its output is full")
	# Recipe switch returns the buffered inputs to the player
	var p: Player = main.get_node("Logic/Objects/Player1")
	p.inventory = Inventory.new(8)
	sm.inputs = {"iron_ore": 4}
	sm.set_recipe("copper_wire", p)
	check(p.inventory.count("iron_ore") == 4 and sm.inputs.is_empty(), "recipe switch hands buffered inputs back")
	# Refinery and fabricator
	var c2 := _free_cell_near(world, near, taken)
	taken.append(c2)
	var rf := world.place_building("refinery", c2) as Machine
	check(rf.machine_type() == "refinery" and rf.recipe == "acid", "refinery starts on acid")
	rf.deliver("sulfur", 1)
	rf.deliver("water", 2)
	_run_machine(rf, 4.25)
	check(rf.storage.count("acid") == 1, "refinery makes acid from sulfur and water in 4 s")
	rf.set_recipe("iron_plate")
	check(rf.recipe == "acid", "refinery refuses a smelter recipe")
	var c3 := _free_cell_near(world, near, taken)
	taken.append(c3)
	var fb := world.place_building("fabricator", c3) as Machine
	world.note_item("iron_plate")
	world.note_item("bauxite")
	world.note_item("coal")
	world.note_item("aluminium")
	check(fb.available_recipes().has("frame") and not fb.available_recipes().has("circuit"), "fabricator lists only unlocked recipes")
	fb.set_recipe("frame")
	fb.deliver("iron_plate", 2)
	fb.deliver("aluminium", 1)
	_run_machine(fb, 6.25)
	check(fb.storage.count("frame") == 1, "fabricator makes a frame in 6 s")
	check(world.seen_items.has("frame"), "made items count as seen")
	# Panel: using a machine with nothing to take opens its panel
	p.inventory = Inventory.new(8)
	check(fb.interact(p) == "Took 1 Frame" or fb.interact(p) == "", "interact collects goods")
	p.open_panel(fb)
	check(p.panel_building == fb, "machine panel opens")
	p.screen.close()
	check(p.panel_building == null, "machine panel closes")
	for c in [c1, c2, c3]:
		world.remove_building(c)


func _test_machine_panel(main: Node) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var smelter := world.place_building("smelter", _spot_near(world, "smelter", world.gen.spawn_cell)) as Machine
	var list := smelter.available_recipes()
	smelter.set_recipe(list[1])
	var sides: Array[Vector2i] = [Vector2i.LEFT, Vector2i.UP]
	var side := sides[sides.find_custom(func(s: Vector2i) -> bool: return world.colony.is_open(smelter.cell + s))]
	p.global_position = world.center_of(smelter.cell + side)
	p.facing = Vector2(-side)
	p.velocity = Vector2.ZERO
	var away := Vector2(side)

	var closed_reads := [p.panel_building, p.building_panel.focused]
	await _panel_frame(p, ["use"])
	var opened := p.panel_building == smelter  # had the same press also picked a recipe, the panel would be closed again
	var spot := p.global_position
	await _panel_frame(p, [], away)
	var stood := p.global_position == spot
	await _panel_frame(p, ["cancel"])
	var closed := p.panel_building == null and not p.has_own_cancel()
	await _panel_frame(p, [], away)
	check(opened and stood and closed and p.global_position != spot,
		"machine panel: the use press that opens it picks nothing in it, a held direction moves nobody while it is open, and one cancel press closes it (%s)"
		% [[opened, stood, closed, p.global_position != spot]])

	p.open_panel(smelter)
	await _panel_frame(p, [])
	await get_tree().process_frame
	var first := p.building_panel.focused
	var open_reads := [p.panel_building, first != null]
	await _panel_frame(p, ["up"])
	var moved_reads := [p.panel_building, p.building_panel.focused != null and p.building_panel.focused != first]
	var shown := func() -> Array[bool]: return [p.panel_building == smelter, p.board_open, p.mailbox_open, p.trade_open]
	var screens := [shown.call()]
	for open: Callable in [LogScreen.open_board, MailboxScreen.open, TradeScreen.open]:
		open.call(p)
		screens.append(shown.call())
	p.screen = null
	screens.append(shown.call())
	check(closed_reads == [null, null] and open_reads == [smelter, true] and moved_reads == [smelter, true] and screens == [
			[true, false, false, false], [false, true, false, false], [false, false, true, false], [false, false, false, true],
			[false, false, false, false]],
		"machine panel: panel_building and the focus follow the open panel, and panel, board, mailbox and trade each read as open only while the one field holds them (focus %s, %s, %s, open %s)"
		% [closed_reads[1], open_reads[1], moved_reads[1], screens])

	var source: String = (load("res://scripts/player/player.gd") as GDScript).source_code
	var named: Array[String] = []
	for function: String in ["_physics_process", "_process_in_place"]:
		var from := source.find("\nfunc %s(" % function)
		var body := source.substr(from, source.find("\nfunc ", from + 1) - from)
		for word: String in ["panel", "MachineScreen", "board", "mailbox", "trade", "log_open", "LogScreen"]:
			if from < 0 or body.containsn(word):
				named.append("%s: %s" % [function, word])
	check(named.is_empty(), "machine panel: no branch of the player's frame loop names one of the four screens %s" % [named])
	world.remove_building(smelter.cell)


## One physics step in which `p` presses `keys` and holds `direction`.
func _panel_frame(p: Player, keys: Array[String], direction := Vector2.ZERO) -> void:
	var frame := PlayerInput.new()
	frame.pressed = keys
	frame.held = keys.duplicate()
	frame.direction = direction
	p.inject_input(frame)
	await get_tree().physics_frame
	await get_tree().physics_frame


func _test_machine_states(main: Node) -> void:
	var world: World = main.world
	var cell := _free_cell_near(world, world.gen.spawn_cell + Vector2i(14, 0), [])
	var sm := world.place_building("smelter", cell) as Machine
	var prev_ratio := world.power.ratio
	var prev_legacy := world.power.legacy_shared_grid

	# IDLE: no recipe selected while powered
	world.power.ratio = 1.0
	sm.recipe = ""
	check(sm.status_state() == Building.State.IDLE, "machine with no recipe reports IDLE")

	# NO_INPUT: recipe selected, powered, missing input
	sm.recipe = "iron_plate"
	sm.inputs.clear()
	check(sm.status_state() == Building.State.NO_INPUT, "machine without inputs reports NO_INPUT")

	# RUNNING: recipe selected, powered, has inputs and output room
	sm.inputs["iron_ore"] = 2
	check(sm.status_state() == Building.State.RUNNING, "powered machine with inputs and room reports RUNNING")

	# RUNNING: half power still runs (only NO_POWER at 0 or unlinked)
	world.power.ratio = 0.5
	check(sm.status_state() == Building.State.RUNNING, "half-power machine with inputs and room reports RUNNING")

	# OUTPUT_FULL: recipe selected, powered, has inputs, output at cap
	world.power.ratio = 1.0
	sm.storage.add("iron_plate", Machine.OUTPUT_MAX)
	check(sm.status_state() == Building.State.OUTPUT_FULL, "machine with full output reports OUTPUT_FULL")

	# NO_POWER: zero power ratio on a powered grid
	world.power.ratio = 0.0
	check(sm.status_state() == Building.State.NO_POWER, "machine with zero power ratio reports NO_POWER")

	# NO_POWER: unlinked from any power source
	world.power.ratio = 1.0
	world.power.legacy_shared_grid = false
	world.power.rebuild(world.buildings.values())
	check(sm.status_state() == Building.State.NO_POWER, "unlinked machine reports NO_POWER")

	world.power.legacy_shared_grid = prev_legacy
	world.power.ratio = prev_ratio
	world.power.rebuild(world.buildings.values())
	world.remove_building(cell)


## #525: a machine works in one of every four frames, and makes as much as when it worked in all of them.
func _test_machine_turns(main: Node) -> void:
	var world: World = main.world
	var near: Vector2i = world.gen.spawn_cell + Vector2i(0, 14)
	var machines: Array[Machine] = []
	for i in Machine.TURN_FRAMES:
		machines.append(world.place_building("smelter", _spot_near(world, "smelter", near)) as Machine)
		machines[i].inputs["iron_ore"] = 5
	world.power.ratio = 1.0
	const FRAME := 1.0 / 60.0
	for i in Machine.TURN_FRAMES:
		var worked := 0
		for m in machines:
			var before := m.progress
			m._process(FRAME)
			worked += 1 if m.progress > before else 0
		check(worked == 1, "frame %d: one of the %d machines works" % [i + 1, machines.size()])
	var sm := machines[0]
	for i in 240 - Machine.TURN_FRAMES:  # 4 seconds in all, and a plate takes 3
		sm._process(FRAME)
	check(sm.storage.count("iron_plate") == 1 and absf(sm.progress - 1.0) <= Machine.TURN_FRAMES * FRAME,
		"4 seconds of frames make one plate and a third of the next (%.2f s)" % sm.progress)
	var slow_before := sm.progress
	sm._process(Machine.WAIT_MAX)
	check(sm.progress >= slow_before + Machine.WAIT_MAX, "a slow frame does not wait for the machine's turn")

	# Pause and speed changes between turns must neither drop unpaused work nor bill paused frames.
	GameClock.set_speed_index(1)
	sm._frame = 1
	sm._waited = 0.0
	sm._waited_dt = 0.0
	sm.progress = 0.0
	sm._process(FRAME)
	sm._process(FRAME)
	GameClock.set_speed_index(0)
	sm._process(FRAME)
	check(is_equal_approx(sm.progress, 2.0 * FRAME),
		"pausing on the turn frame keeps the two unpaused frames before it (%.4f s)" % sm.progress)
	sm._frame = 1
	sm._waited = 0.0
	sm._waited_dt = 0.0
	sm.progress = 0.0
	sm._process(FRAME)
	sm._process(FRAME)
	GameClock.set_speed_index(3)
	sm._process(FRAME)
	check(is_equal_approx(sm.progress, 3.0 * FRAME),
		"unpausing at 3x on the turn frame bills only the unpaused frame, not paused time (%.4f s)" % sm.progress)
	GameClock.set_speed_index(1)
	for m in machines:
		world.remove_building(m.cell)


func _test_logistics(main: Node) -> void:
	var world: World = main.world
	# Start from a bare base: earlier tests left a drill, crate and hub that would join the jobs.
	for c: Vector2i in world.buildings.keys():
		if world.buildings[c].id != "crash_pod":
			world.remove_building(c)
	var near := world.gen.spawn_cell + Vector2i(-8, 6)
	var taken: Array = []
	var cells: Array[Vector2i] = []
	for i in 5:
		var c := _free_cell_near(world, near, taken)
		taken.append(c)
		cells.append(c)
	for item in ["iron_plate", "iron_ore", "aluminium", "glass", "copper_wire"]:
		world.note_item(item)
	var hub: DroneHub = world.place_building("drone_hub", cells[0])
	for d in hub.drones:
		d.set_process(false)  # these checks call the job system by hand
	var sm := world.place_building("smelter", cells[1]) as Machine
	var fab := world.place_building("fabricator", cells[2]) as Machine
	var crate := world.place_building("crate", cells[3])
	fab.set_recipe("frame")
	check(hub.RADIUS == 10 and hub.drones.size() == 3, "hub has 3 drones and radius 10")
	check(fab.wants().has("iron_plate") and fab.wants().has("aluminium"), "machine asks for its inputs")
	check(sm.wants().has("iron_ore") and not sm.wants().has("iron_plate"), "smelter asks only for its recipe input")
	# Priority 1: producer output goes to a request before storage does.
	sm.storage.add("iron_plate", 10)
	crate.storage.add("iron_plate", 10)
	var jobs: Array = []
	for i in 4:  # carry 4: three jobs fill the machine's request of 10, the fourth finds nothing
		jobs.append(world.logistics.find_job(hub, 4))
	check(jobs[0].get("source") == sm and jobs[0].get("dest") == fab and jobs[0].item == "iron_plate", "producer output serves a request before storage")
	check(jobs[1].get("source") == sm and jobs[1].count == 4, "second drone takes other units, not the same ones")
	check(jobs[2].get("count") == 2, "last job is only what is still missing")
	check(jobs[3].is_empty(), "a fully reserved request is not overfilled")
	for j in jobs:
		if not j.is_empty():
			world.logistics.release_source(j)
			world.logistics.release_dest(j)
	check(world.logistics.free_units(sm, "iron_plate") == 10, "released units are free again")
	# Priority 2: storage serves a request when no producer has the item.
	sm.storage.remove("iron_plate", 10)
	var job := world.logistics.find_job(hub, Drone.CARRY)
	check(job.get("source") == crate and job.get("dest") == fab, "storage supplies a machine when no producer can")
	world.logistics.release_source(job)
	world.logistics.release_dest(job)
	# Storage is never emptied into other storage.
	fab.inputs = {"iron_plate": 10, "aluminium": 10}
	check(world.logistics.find_job(hub, Drone.CARRY).is_empty(), "no storage ping-pong and nothing to do")
	# Producer output with no request goes to storage.
	sm.storage.add("iron_plate", 4)
	job = world.logistics.find_job(hub, Drone.CARRY)
	check(job.get("source") == sm and job.get("dest") == crate, "unwanted output goes to storage")
	world.logistics.release_source(job)
	world.logistics.release_dest(job)
	# Range: a machine beyond the hub radius is ignored.
	sm.storage.remove("iron_plate", 4)
	var far := Vector2i(-1, -1)
	for dx in range(12, 40):
		var c := cells[0] + Vector2i(dx, 0)
		if world.gen.is_walkable(c) and world.placement_error("smelter", c) == "":
			far = c
			break
	if far != Vector2i(-1, -1):
		var far_sm := world.place_building("smelter", far) as Machine
		far_sm.storage.add("iron_plate", 3)
		check(world.logistics.find_job(hub, Drone.CARRY).is_empty(), "machines out of range are ignored")
		world.remove_building(far)
	# Silo: preferred over crates, filter steers drones.
	var silo_cell := _free_cell_near(world, near, taken)
	if silo_cell != Vector2i(-1, -1) and world.placement_error("silo", silo_cell) == "":
		var silo := world.place_building("silo", silo_cell)
		sm.storage.add("iron_plate", 4)
		job = world.logistics.find_job(hub, Drone.CARRY)
		check(job.get("dest") == silo, "drones prefer a silo over a crate")
		world.logistics.release_source(job)
		world.logistics.release_dest(job)
		silo.filters = ["glass"] as Array[String]
		check(not silo.accepts_delivery("iron_plate") and silo.prefers_item("glass"), "a filtered silo only takes its item")
		job = world.logistics.find_job(hub, Drone.CARRY)
		check(job.get("dest") == crate, "iron plates go to the crate when the silo is filtered to glass")
		world.logistics.release_source(job)
		world.logistics.release_dest(job)
		silo.storage.add("glass", 1)
		silo.storage.add("iron_plate", 1)
		silo.filters.clear()
		check(silo.alt_interact(null).begins_with("Filter:") and not silo.filters.is_empty(), "the second action key adds a silo filter")
		world.remove_building(silo_cell)
		sm.storage.remove("iron_plate", 4)
	# End to end: drones carry ore from the crate into the smelter.
	crate.storage.add("iron_ore", 8)
	for d in hub.drones:
		d.set_process(true)
	GameClock.set_speed_index(1)
	for i in 4500:
		await get_tree().physics_frame
		if sm.inputs.get("iron_ore", 0) + sm.storage.count("iron_plate") >= 6:
			break
	GameClock.set_speed_index(1)
	check(sm.inputs.get("iron_ore", 0) + sm.storage.count("iron_plate") >= 6, "drones supplied the smelter from storage")
	for d in hub.drones:
		d.set_process(false)
	for c in cells.slice(0, 4):
		world.remove_building(c)


## The top-left cell of a free `w` x `h` block where every cell takes a crate.
func _hand_off_block(world: World, w: int, h: int) -> Vector2i:
	var near := world.gen.spawn_cell + Vector2i(-8, 8)
	for r in range(0, 30):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var anchor := near + Vector2i(dx, dy)
				var free := true
				for y in h:
					for x in w:
						free = free and world.placement_error("crate", anchor + Vector2i(x, y)) == ""
				if free:
					return anchor
	return Vector2i(-1, -1)


## Steps only the hand-off of `b`, in quarter seconds like `_run_machine`.
func _run_hand_off(b: Building, seconds: float) -> void:
	for i in int(seconds / 0.25):
		b.hand_off(0.25)


## A drill on `cell`, with a deposit put there first so the layout does not depend on the map.
func _drill_at(world: World, cell: Vector2i) -> Drill:
	world.gen.deposits[cell] = {"type": "iron", "hits": Items.DEPOSITS.iron.hits, "size": 1, "jitter": 0}
	return world.place_building("drill", cell) as Drill


func _test_hand_off(main: Node) -> void:
	var world: World = main.world
	for c: Vector2i in world.buildings.keys():
		if world.buildings[c].id != "crash_pod":
			world.remove_building(c)
	GameSettings.adjacent_handoff = true
	GameClock.set_speed_index(0)
	world.power.ratio = 1.0
	var a := _hand_off_block(world, 6, 4)
	check(a != Vector2i(-1, -1), "open ground for the hand-off tests")
	var mid := a + Vector2i(1, 1)
	# Drill beside a crate: one item per second, until the crate is full.
	var drill := _drill_at(world, mid)
	var crate := world.place_building("crate", mid + Vector2i.RIGHT)
	drill.storage.add("iron_ore", Drill.CAPACITY)
	_run_hand_off(drill, 0.75)
	check(crate.storage.count("iron_ore") == 0, "nothing moves before a full second")
	_run_hand_off(drill, 4.25)
	check(crate.storage.count("iron_ore") == 5 and drill.storage.count("iron_ore") == 15, "drill fills the adjacent crate at 1 item per second")
	var room := 3
	crate.storage.add("iron_ore", crate.storage.slots.size() * Inventory.STACK_MAX - 5 - room)
	_run_hand_off(drill, 10.0)
	check(crate.storage.count("iron_ore") == crate.storage.slots.size() * Inventory.STACK_MAX and drill.storage.count("iron_ore") == 15 - room,
		"hand-off stops when the crate is full and the drill keeps the rest")
	# Units a drone has claimed stay for the drone.
	crate.storage.clear()
	var job := {"source": drill, "dest": crate, "item": "iron_ore", "count": 15 - room}
	world.logistics._reserve(job)
	_run_hand_off(drill, 3.0)
	check(crate.storage.count("iron_ore") == 0, "hand-off leaves units a drone has claimed")
	world.logistics.release_source(job)
	world.logistics.release_dest(job)
	# The setting turns it off.
	GameSettings.adjacent_handoff = false
	_run_hand_off(drill, 5.0)
	check(crate.storage.count("iron_ore") == 0, "with the setting off nothing is pushed")
	GameSettings.adjacent_handoff = true
	# Clockwise from north, skipping filtered storage; the same layout gives the same result twice.
	world.remove_building(mid + Vector2i.RIGHT)
	var north := world.place_building("crate", mid + Vector2i.UP)
	var east := world.place_building("crate", mid + Vector2i.RIGHT)
	var west := world.place_building("crate", mid + Vector2i.LEFT)
	var runs: Array = []
	for run in 2:
		for c: Building in [north, east, west]:
			c.storage.clear()
		north.filters = ["glass"] as Array[String]
		drill.storage.clear()
		drill.storage.add("iron_ore", 4)
		_run_hand_off(drill, 4.0)
		runs.append([north.storage.count("iron_ore"), east.storage.count("iron_ore"), west.storage.count("iron_ore")])
	check(runs[0] == [0, 4, 0] and runs[1] == runs[0], "a filtered crate is skipped and east comes before west, the same both runs")
	north.filters.clear()
	drill.storage.add("iron_ore", 2)
	_run_hand_off(drill, 2.0)
	check(north.storage.count("iron_ore") == 2, "north is first in the push order")
	for c in [mid, mid + Vector2i.UP, mid + Vector2i.RIGHT, mid + Vector2i.LEFT]:
		world.remove_building(c)
	# Chain: drill -> smelter -> crate.
	drill = _drill_at(world, mid)
	var smelter := world.place_building("smelter", mid + Vector2i.RIGHT) as Machine
	var out_cell := smelter.cell + Vector2i(smelter.size.x, 0)
	var sink := world.place_building("crate", out_cell)
	drill.storage.add("iron_ore", 2)
	for i in 40:
		drill.hand_off(0.25)
		smelter._tick(0.25)
		smelter.hand_off(0.25)
	check(drill.storage.count("iron_ore") == 0 and sink.storage.count("iron_plate") == 2, "drill feeds the smelter and its plates reach a second crate")
	# The ghost arrow: shown when the placed building would push somewhere.
	var p: Player = main.get_node("Logic/Objects/Player1")
	var ghost: BuildGhost = get_tree().get_nodes_in_group("build_ghosts")[0]
	world.remove_building(mid)
	world.remove_building(smelter.cell)
	p.start_placing("smelter")
	p.cursor_cell = sink.cell + Vector2i.LEFT * smelter.size.x + (p.cursor_cell - p.ghost_anchor())
	ghost._process(0.0)
	check(ghost.has_push_arrow(), "ghost beside a crate shows the hand-off arrow")
	GameSettings.adjacent_handoff = false
	ghost._process(0.0)
	check(not ghost.has_push_arrow(), "no arrow with the setting off")
	GameSettings.adjacent_handoff = true
	p.cursor_cell += Vector2i.LEFT * 2
	ghost._process(0.0)
	check(not ghost.has_push_arrow(), "no arrow when nothing next to the ghost takes the output")
	p.close_build()
	world.remove_building(out_cell)


func _test_survival(main: Node) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	# Day cycle
	GameClock.elapsed = 0.0
	check(GameClock.clock_text().begins_with("Day 1  06:57") or GameClock.clock_text().begins_with("Day 1  06:5"), "run starts around 07:00 (%s)" % GameClock.clock_text())
	GameClock.elapsed = GameClock.DAY_LENGTH * (0.5 - GameClock.START_TIME)
	check(GameClock.daylight() == 1.0, "noon is full daylight")
	GameClock.elapsed = GameClock.DAY_LENGTH * (1.0 - GameClock.START_TIME)
	check(GameClock.daylight() == 0.0 and GameClock.day_number() == 2, "midnight is dark and day 2")

	# Power: a grid with only consumers runs at 0; solar fixes it by day, battery carries the night
	var grid := PowerGrid.new()
	var free := []
	for c in world.buildings:
		free.append(world.buildings[c])
	var drill_like := free.filter(func(b): return is_instance_valid(b) and b.power_use() > 0)
	grid.update(drill_like, 1.0)
	check(grid.ratio == 0.0, "no power source: machines stop")
	var taken: Array = []
	var solar_cell := _no_zone_cell(world, taken)  # outside zones, so the bonus does not change the numbers
	taken.append(solar_cell)
	var solar := world.place_building("solar", solar_cell)
	var bat_cell := _free_cell_near(world, solar_cell, taken)
	var battery := world.place_building("battery", bat_cell)
	GameClock.elapsed = GameClock.DAY_LENGTH * (0.5 - GameClock.START_TIME)  # noon
	grid.update([solar, battery], 10.0)
	check(grid.supply == 8.0 and grid.stored == 80.0, "solar makes 8 at noon and charges the battery (%s)" % grid.summary())
	GameClock.elapsed = GameClock.DAY_LENGTH * (1.0 - GameClock.START_TIME)  # midnight
	grid.update([solar, battery] + drill_like, 10.0)
	var need := 0.0
	for b in drill_like:
		need += b.power_use()
	check(need > 0 and grid.supply == 0.0 and grid.ratio == 1.0 and is_equal_approx(grid.stored, 80.0 - need * 10.0), "battery covers the night (%s)" % grid.summary())

	# No oxygen: players carry no tank and nothing drains
	GameClock.elapsed = 0.0
	check(not ("oxygen" in p) and not ("refilling" in p) and not p.has_method("pass_out") and not p.has_method("_process_oxygen"), "the player has no oxygen, refill state or pass-out")
	check(not p.to_save().has("oxygen"), "the player save has no oxygen field")
	check(not Buildings.DEFS.has("oxygen_gen") and not ResourceLoader.exists("res://scripts/buildings/oxygen_gen.gd"), "the oxygen generator is gone from the building list")
	var start_pos := p.global_position
	p.global_position = world.find_building("crash_pod").global_position + Vector2(World.TILE * 20, 0)
	GameClock.set_speed_index(1)
	p.inventory.add("regolith", 5)
	for i in 60 * 65:  # 65 s at 1x away from the pod
		await get_tree().physics_frame
	check(p.inventory.count("regolith") == 5 and p.global_position.distance_to(world.find_building("crash_pod").global_position) > World.TILE * 10, "far from the pod nothing drains and nobody passes out")
	p.global_position = start_pos
	# Audio and camera
	check(Footsteps.surface_for(WorldGen.Region.JUNGLE) == "grass" and Footsteps.surface_for(WorldGen.Region.HIGHLANDS) == "rock", "footsteps depend on the region")
	for f in ["wind", "water", "insects", "bird_0", "step_dust_0", "step_grass_2", "step_rock_1", "step_sand_0"]:
		check(ResourceLoader.exists("res://assets/audio/%s.wav" % f), "sound %s exists" % f)
	var rig := CameraRig.new()
	rig.zoom_by(100.0)
	check(is_equal_approx(rig.base_zoom, CameraRig.ZOOM_MAX), "zoom is capped at the maximum")
	rig.zoom_by(0.0001)
	check(is_equal_approx(rig.base_zoom, CameraRig.ZOOM_MIN), "zoom is capped at the minimum")
	rig.free()
	GameClock.set_speed_index(1)


## Crafting queue (#224): batch of 10 stops, next starts on finish/10s starvation, save/load, UI summary, cancel.
func _test_crafting_queue(main: Node) -> void:
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	world.power.ratio = 1.0
	var spot := _open_block(world, Vector2i(3, 3), 2)
	var m := world.place_building("smelter", spot) as Smelter
	check(m.queue.is_empty() and m.queue_remaining() == 0 and MachinePage.queue_entries(m, p).is_empty(), "new machine starts with empty crafting queue")

	# 1. Queue of 10 iron plates completes 10 and stops.
	check(m.queue_recipe("iron_plate", 10), "queued 10 iron_plate")
	m.inputs["iron_ore"] = 15
	var entries := MachinePage.queue_entries(m, p)
	check(entries == [["iron_plate", 10, false]], "the panel's queue shows the product and how many remain (%s)" % [entries])
	for _i in 45:
		m._tick(1.0)
	check(m.storage.count("iron_plate") == 10, "queue of 10 completes exactly 10 plates (%d)" % m.storage.count("iron_plate"))
	check(m.queue.is_empty() and m.status() == "Queue done" and not m.working(), "machine stops after completing queue of 10")

	# 2. Second queued recipe starts when first finishes, and the panel shows the next recipe.
	m.storage.clear()
	m.inputs.clear()
	check(m.queue_recipe("iron_plate", 1) and m.queue_recipe("copper_wire", 2), "queued two recipes")
	check(m.queue_recipe("glass", 1) and not m.queue_recipe("gold_bar", 1), "queue caps at 3 distinct recipes")
	var order := MachinePage.queue_entries(m, p).map(func(entry: Array) -> String: return entry[0])
	check(order == ["iron_plate", "copper_wire", "glass"], "the panel's queue shows the recipes in order (%s)" % [order])
	m.inputs["iron_ore"] = 1
	m.inputs["copper_ore"] = 2
	for _i in 12:
		m._tick(1.0)
	check(m.storage.count("iron_plate") == 1 and m.storage.count("copper_wire") >= 2,
		"second queued recipe runs after first completes (plates=%d, wire=%d)" % [m.storage.count("iron_plate"), m.storage.count("copper_wire")])

	# 3. Second queued recipe starts if first lacks input for 10 game seconds.
	m.cancel_queue()
	m.storage.clear()
	m.inputs.clear()
	m.queue_recipe("iron_plate", 2)
	m.queue_recipe("copper_wire", 1)
	m.inputs["copper_ore"] = 1
	m._tick(9.5)
	check(m.recipe == "iron_plate", "starved recipe stays active before 10 s")
	m._tick(0.6)
	check(m.recipe == "copper_wire", "second queued recipe starts after 10 s input starvation (got %s)" % m.recipe)

	# 4. Queue persists in saves; old saves without queue load empty.
	var snap: Dictionary = JSON.parse_string(JSON.stringify(m.to_save()))
	m.cancel_queue()
	m.from_save(snap)
	check(m.queue.size() == 2 and String(m.queue[0].recipe) == "copper_wire", "queue persists across save/load")
	var old_snap: Dictionary = snap.duplicate(true)
	old_snap.erase("queue")
	old_snap.erase("starve_timer")
	old_snap.erase("queue_stopped")
	m.from_save(old_snap)
	check(m.queue.is_empty() and not m._queue_stopped, "old save without queue loads with empty queue")

	# 5. Cancel clears the queue and keeps the inputs of the recipe that goes on (#838); test_machine_queue has the rest.
	p.inventory.clear()
	m.inputs.clear()
	m.queue_recipe("iron_plate", 5)
	m.inputs["iron_ore"] = 4
	m.cancel_queue(p)
	check(m.queue.is_empty() and p.inventory.count("iron_ore") == 0 and m.inputs == {"iron_ore": 4},
		"cancel clears the queue and keeps the inputs its recipe goes on with")

	# 6. Count clamps to 1..99 and manual set_recipe clears active queue without reverting.
	m.queue_recipe("iron_plate", 0)
	check(int(m.queue[0].count) == 1, "queue count clamps low values to 1")
	m.cancel_queue()
	m.queue_recipe("iron_plate", 250)
	check(int(m.queue[0].count) == 99, "queue count clamps high values to 99")
	m.set_recipe("iron_plate", p)
	check(m.queue.size() == 1 and int(m.queue[0].count) == 99,
		"re-selecting the active recipe keeps the queue intact")
	m.set_recipe("copper_wire", p)
	m._tick(0.1)
	check(m.recipe == "copper_wire" and m.queue.is_empty(),
		"manual set_recipe clears active queue and sticks after _tick")
	world.remove_building(spot)


## A world part says from its row why nothing can be built on a cell (#1054).
func _test_part_blocks() -> void:
	print("World parts that block building")
	var own_roots := World.part_roots
	World.part_roots = own_roots + PackedStringArray(["res://tests/fixtures/blocking_part"])
	var main := await _fresh_run(["world", "players", "goals"])
	var world: World = main.world

	var stub_cell := BLOCKING_PART.CELL
	for cell in Buildings.footprint("lodge", stub_cell - Vector2i(2, 0), 0):
		world.gen.regions[cell.y * world.gen.grid + cell.x] = WorldGen.Region.RED_PLAINS  # the corner of the map is sea
		world.gen.deposits.erase(cell)
	var cottage := world.place_building("cottage", stub_cell - Vector2i(2, 0))
	var placing := world.placement_error("crate", stub_cell)
	var growing := world.upgrade_error(cottage)
	check(placing == "Stub in the way" and growing == placing and world.placement_error("crate", stub_cell + Vector2i.DOWN) == "",
		"a part whose row blocks cell (10, 10) stops a crate there and a cottage growing into it: \"%s\", \"%s\"" % [placing, growing])

	_check_blocking_texts(world)

	var blocking := World.block_keys(World.Build.PLACE)
	var names: Array[String] = blocking.duplicate()
	for property in world.get_property_list():
		var value: Variant = world.get(property.name)
		if blocking.any(func(key: String) -> bool: return is_same(value, world.part(key))):
			names.append(property.name)
	names.append_array(blocking.map(func(key: String) -> String: return world.part(key).get_script().get_global_name()))
	var source: String = (World as Script).source_code
	var named: Array[String] = []
	for method: String in ["placement_error", "upgrade_error"]:
		var body := source.get_slice("\nfunc %s(" % method, 1).get_slice("\nfunc ", 0)
		check("_part_error(" in body, "%s asks the parts" % method)
		named.append_array(names.filter(func(part_name: String) -> bool:
			return part_name != "" and RegEx.create_from_string("\\b%s\\b" % part_name).search(body) != null))
	check(blocking.size() == 6 and "SkyDrops" in names and named.is_empty(),
		"placement_error and upgrade_error name none of the %d parts that block building (named: %s)" % [blocking.size(), named])
	World.part_roots = own_roots
	main.queue_free()
	await get_tree().process_frame


## Puts an animal, a site, a vent, a sapling and a sky drop on open ground, alone and all on one cell.
func _check_blocking_texts(world: World) -> void:
	for item in ["frame", "glass"]:  # unlocks the tap and the spring
		world.note_item(item)
	var animal := world.fauna.animals[0]
	world.fauna.animals.assign([animal])
	var corner := _open_block(world, Vector2i(7, 5), 8)
	var cottage := world.place_building("cottage", corner)
	var cell := corner + Vector2i(2, 0)  # the first cell a lodge covers beside the cottage
	var away := animal.cell
	var put := {
		ANIMAL: func(there: bool) -> void:
			animal.cell = cell if there else away
			animal.tail = animal.cell
			animal.next = Fauna.NO_CELL,
		SITE: func(there: bool) -> void: _set_cell(world.poi.spots, cell, there, "ruin_ring"),
		VENT: func(there: bool) -> void: world.vents.spots = {cell: true} if there else {},
		SAPLING: func(there: bool) -> void: _set_cell(world.forestry.saplings, cell, there, 0.0),
		DROP: func(there: bool) -> void: _set_cell(world.sky_drops.drops, cell, there, {"kind": SkyEvents.CRATE}),
	}
	put[VENT].call(false)
	var errors := func() -> Array[String]: return [world.placement_error("crate", cell), world.upgrade_error(cottage)]
	check(errors.call() == ["", ""], "with nothing on the cell a crate fits there and the cottage can grow")
	for text: String in put:
		put[text].call(true)
		var got: Array[String] = errors.call()
		check(got == [text, text], "one reason on the cell gives its own text: \"%s\"" % got[0])
		put[text].call(false)

	var orders: Array[Array] = [[], []]
	for i in orders.size():
		for text: String in put:
			put[text].call(true)
		while orders[i].size() < put.size():
			var first: String = errors.call()[i]
			if not put.has(first):
				break
			orders[i].append(first)
			put[first].call(false)
	check(orders == [[ANIMAL, SITE, VENT, SAPLING, DROP], [SITE, VENT, SAPLING, DROP, ANIMAL]],
		"with every reason on one cell an animal comes first for a new building and last for an upgrade")

	world.remove_building(corner)
	put[VENT].call(true)
	check(world.placement_error("geothermal_tap", cell) == "" and world.placement_error("hot_spring", cell + Vector2i(2, 0)) == "",
		"a tap can be placed on the vent and a hot spring next to it")


func _set_cell(cells: Dictionary, cell: Vector2i, there: bool, value: Variant) -> void:
	if there:
		cells[cell] = value
	else:
		cells.erase(cell)
