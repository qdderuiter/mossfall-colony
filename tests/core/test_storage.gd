extends "res://tests/test_base.gd"
## Building, paying and loading from storage.


func run() -> bool:
	await _test_build_from_storage()
	await _test_silo_pays_anywhere()
	await _test_load_from_storage()
	await _test_take_and_load()
	await _test_quick_stack()
	return true


## Issue #438: storage pays from anywhere on the map, after the inventory and nearest first.
func _test_silo_pays_anywhere() -> void:
	var tag := "silo pays anywhere: "
	const COST := 10
	const FAR_CELLS := 40
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	GameClock.set_speed_index(0)
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	Buildings.test_defs["_c438"] = {"name": "c", "cost": {"regolith": COST}, "size": Vector2i.ONE,
		"script": Buildings.DEFS.crate.script, "model": "", "color": Color.WHITE}
	var near := world.place_building("silo", _find_block(world, world.gen.spawn_cell, 2, 2))
	var site := _find_block(world, near.cell, 1, 1)  # over 20 cells from every building
	var far := world.place_building("silo", _find_block(world, site + Vector2i(FAR_CELLS * 2, 0), 2, 2))
	var gap := Logistics.cell_gap([site], far.cells())
	check(gap >= FAR_CELLS and Logistics.cell_gap([site], near.cells()) < gap, tag + "the far silo is 40+ cells from the site (%d)" % gap)
	p.inventory = Inventory.new(8)
	p.start_placing("_c438")
	p.cursor_cell = site
	far.storage.add("regolith", 6)
	check(p.ghost_error() == "Need 4 more Rock", tag + "the ghost counts 6 in a far silo, so 4 are missing (%s)" % p.ghost_error())
	var ghost := BuildGhost.new()
	ghost.player = p
	ghost.world = world
	var part: Dictionary = ghost.cost_parts()[0]
	ghost.free()
	check(part.have == 6 and part.need == COST and part.missing, tag + "the ghost cost tag counts the far silo (%s)" % part.text)
	far.storage.add("regolith", 4)
	check(p.ghost_valid(), tag + "the ghost accepts a cost held only in a far silo")
	p.place_here()
	check(world.building_at(site) != null and far.storage.count("regolith") == 0, tag + "a cost only in a silo 40+ cells away is placed and paid from it")
	world.remove_building(site)
	p.inventory.add("regolith", 4)
	near.storage.add("regolith", 4)
	far.storage.add("regolith", COST)
	p.place_here()
	check(p.inventory.count("regolith") == 0 and near.storage.count("regolith") == 0 and far.storage.count("regolith") == 8,
		tag + "4 carried, then 4 from the nearer silo, then 2 from the far one")
	p.close_build()
	p.recent_buildings.clear()
	world.remove_building(site)  # before its test def goes, or the yard cannot size it
	Buildings.test_defs.erase("_c438")
	main.queue_free()
	await get_tree().process_frame


## Issue #439: loading a machine draws on the inventory first, then crates and silos anywhere.
func _test_load_from_storage() -> void:
	var tag := "load from storage: "
	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var sm := world.place_building("smelter", _find_block(world, world.gen.spawn_cell, 2, 2)) as Machine
	var near := world.place_building("silo", _find_block(world, sm.cell, 2, 2))
	var far := world.place_building("silo", _find_block(world, sm.cell + Vector2i(80, 0), 2, 2))
	var ore: String = sm.request_candidates()[0]
	var needs := "Needs " + Items.item_name(ore).to_lower()
	var cap := sm.input_cap(ore)
	p.inventory = Inventory.new(8)
	var empty_hint := sm.use_hint(p)
	far.storage.add(ore, cap + 3)
	check(empty_hint.contains(needs) and sm.use_hint(p) == "F: load %s · Space: pick a recipe" % Items.item_name(ore).to_lower(),
		tag + "the hint says %s only when the inventory and silos are short (%s)" % [needs, sm.use_hint(p)])
	sm.interact(p)
	check(sm.inputs.get(ore, 0) == 0 and far.storage.count(ore) == cap + 3, tag + "Space loads nothing from storage")
	sm.load_interact(p)
	check(Logistics.cell_gap(sm.cells(), far.cells()) >= 40 and sm.inputs.get(ore, 0) == cap and far.storage.count(ore) == 3,
		tag + "a silo 40+ cells away fills the machine to its cap of %d" % cap)
	sm.inputs.clear()
	far.storage.add(ore, cap)
	near.storage.add(ore, 4)
	p.inventory.add(ore, 4)
	sm.load_interact(p)
	check(p.inventory.count(ore) == 0 and near.storage.count(ore) == 0 and far.storage.count(ore) == 3 + 8,
		tag + "4 carried are used before 4 from the nearer silo and the rest from the far one")
	sm.storage.add("iron_plate", 2)
	sm.interact(p)
	check(p.inventory.count("iron_plate") == 2 and near.storage.count("iron_plate") + far.storage.count("iron_plate") == 0,
		tag + "machine output still goes to the player")
	main.queue_free()
	await get_tree().process_frame


## Issue #441: Space takes output only, the load key puts inputs in only.
func _test_take_and_load() -> void:
	var tag := "take and load: "
	const PLATES := 3
	const ORE := 4
	const STOCK := 2
	const COAL := 5
	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var pod: Building = world.find_building("crash_pod")
	var sm := world.place_building("smelter", _spot_near(world, "smelter", pod.cell + Vector2i(5, 3))) as Machine
	GameClock.set_speed_index(1)  # building keys are ignored while paused
	p.inventory = Inventory.new(8)
	p.inventory.add("iron_ore", ORE)
	sm.storage.add("iron_plate", PLATES)
	await _face_building(p, world, sm)
	var hint := sm.use_hint(p)
	check(hint == "Space: take 3 iron plate · F: load iron ore", tag + "the hint shows both keys (%s)" % hint)
	await _tap_key(KEY_SPACE)
	check(p.inventory.count("iron_plate") == PLATES and sm.storage.count("iron_plate") == 0 and p.inventory.count("iron_ore") == ORE and sm.inputs.get("iron_ore", 0) == 0,
		tag + "Space takes the output only and loads nothing")
	sm.storage.add("iron_plate", PLATES)
	await _tap_key(KEY_F)
	check(sm.inputs.get("iron_ore", 0) == ORE and p.inventory.count("iron_ore") == 0 and sm.storage.count("iron_plate") == PLATES and p.inventory.count("iron_plate") == PLATES,
		tag + "F loads the inputs only and takes no output")
	var crate := world.place_building("crate", _spot_near(world, "crate", pod.cell + Vector2i(-5, 3)))
	var burner := world.place_building("burner_gen", _spot_near(world, "burner_gen", pod.cell + Vector2i(-5, -4))) as BurnerGen
	p.inventory = Inventory.new(8)
	p.inventory.add("coal", COAL)
	crate.storage.add("glass", STOCK)
	await _face_building(p, world, crate)
	await _tap_key(KEY_SPACE)
	var crate_took := p.inventory.count("glass") == STOCK and p.inventory.count("coal") == COAL and crate.storage.count("coal") == 0
	crate.storage.add("iron_plate", STOCK)
	await _tap_key(KEY_F)
	var crate_stored := crate.storage.count("coal") == COAL and crate.storage.count("iron_plate") == STOCK and p.inventory.count("iron_plate") == 0
	p.inventory = Inventory.new(8)
	p.inventory.add("coal", COAL)
	await _face_building(p, world, burner)
	await _tap_key(KEY_SPACE)
	var burner_kept := p.inventory.count("coal") == COAL and burner.fuel_count() == 0
	var burner_hint := burner.use_hint(p)
	await _tap_key(KEY_F)
	check(crate_took and crate_stored and burner_kept and burner_hint == "F: load coal" and p.inventory.count("coal") == 0 and burner.is_burning(),
		tag + "crates and the burner follow the same split (%s %s %s %s)" % [crate_took, crate_stored, burner_kept, burner_hint])
	var open_cell := _spot_near(world, "crate", pod.cell + Vector2i(0, 6))
	world.forage.plants.erase(open_cell)
	p.inventory = Inventory.new(8)
	p.inventory.add("coal", COAL)
	p.global_position = world.center_of(open_cell + Vector2i.LEFT)
	p.facing = Vector2.RIGHT
	var bot := p.add_buddy()
	bot.set_physics_process(false)  # it stays in front of the player
	bot.global_position = world.center_of(open_cell)
	for i in 3:
		await get_tree().physics_frame
	await _tap_key(KEY_SPACE)
	var bag_left := p.inventory.count("coal") == COAL and bot.bag.count("coal") == 0
	await _tap_key(KEY_F)
	check(bag_left and bot.bag.count("coal") == COAL and p.inventory.count("coal") == 0,
		tag + "the buddy bag follows the same split")
	# the README's exceptions: use still loads the Habitat and the Signal spire
	var home := world.place_building("habitat", _spot_near(world, "habitat", pod.cell + Vector2i(0, -8))) as Habitat
	p.inventory = Inventory.new(8)
	p.inventory.add(Habitat.FOOD, STOCK)
	await _face_building(p, world, home)
	await _tap_key(KEY_F)
	var load_key_idle := home.pantry == 0 and p.inventory.count(Habitat.FOOD) == STOCK
	await _tap_key(KEY_SPACE)
	check(load_key_idle and home.pantry == STOCK and p.inventory.count(Habitat.FOOD) == 0,
		tag + "Space still stocks a Habitat's pantry, as the README says")
	var spire := world.place_building("signal_spire", _spot_near(world, "signal_spire", pod.cell + Vector2i(8, -8))) as SignalSpire
	p.inventory.add("frame", STOCK)
	await _face_building(p, world, spire)
	await _tap_key(KEY_SPACE)
	check(spire.delivered.get("frame", 0) == STOCK and p.inventory.count("frame") == 0,
		tag + "Space still loads the Signal spire, as the README says")
	var p2_keys := InputMap.action_get_events("p2_load")
	check(p2_keys.any(func(e: InputEvent) -> bool: return e is InputEventKey and e.physical_keycode == KEY_INSERT) \
		and p2_keys.any(func(e: InputEvent) -> bool: return e is InputEventJoypadButton and e.button_index == JOY_BUTTON_DPAD_DOWN),
		tag + "player two loads with Insert or d-pad down")
	GameClock.set_speed_index(0)
	main.queue_free()
	await get_tree().process_frame


## Stands player `p` in the cell left of `b`, facing it.
func _face_building(p: Player, world: World, b: Building) -> void:
	p.global_position = world.center_of(b.cell + Vector2i.LEFT)
	p.facing = Vector2.RIGHT
	for i in 3:
		await get_tree().physics_frame


## Presses and releases a physical key, so the input map decides which action it is.
func _tap_key(key: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		for i in 3:
			await get_tree().physics_frame


## Issue #214: a build is paid from the player first, then crates and silos anywhere on the map.
func _test_build_from_storage() -> void:
	var tag := "build from storage: "
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	GameClock.set_speed_index(0)
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	Buildings.test_defs["_c10"] = {"name": "c", "cost": {"regolith": 10}, "size": Vector2i.ONE,
		"script": Buildings.DEFS.crate.script, "model": "", "color": Color.WHITE}
	# a free straight row: the crate at its west end, sites 10 and 12 cells east of it
	var west := Vector2i(-1, -1)
	for r in range(4, 40):
		for dx in range(-r, r + 1):
			var c := world.gen.spawn_cell + Vector2i(dx - 6, r)
			if west.x < 0 and range(13).all(func(i: int) -> bool: return world.placement_error("crate", c + Vector2i(i, 0)) == ""):
				west = c
	check(west.x >= 0, tag + "found a free row of 13 cells")
	var crate := world.place_building("crate", west)
	var near := west + Vector2i(10, 0)
	var far := west + Vector2i(12, 0)
	p.global_position = world.center_of(near + Vector2i(0, -2))
	p.inventory = Inventory.new(8)
	p.inventory.add("regolith", 4)
	crate.storage.add("regolith", 10)
	p.start_placing("_c10")
	p.cursor_cell = far
	p.place_here()
	check(world.building_at(far) != null and p.inventory.count("regolith") == 0 and crate.storage.count("regolith") == 4,
		tag + "a crate 12 cells away pays too")
	check(p.undo_last(), tag + "that placement is undone")
	p.cursor_cell = near
	p.place_here()
	check(world.building_at(near) != null and p.inventory.count("regolith") == 0 and crate.storage.count("regolith") == 4,
		tag + "4 carried plus 10 in a crate 10 cells away pays 10 and leaves 0 + 4")
	check(p.undo_last() and p.inventory.count("regolith") == 4 and crate.storage.count("regolith") == 10,
		tag + "undo returns each share to where it came from")
	# all or nothing across two items
	var sources: Array[Inventory] = [p.inventory, crate.storage]
	check(Inventory.take_across(sources, {"regolith": 10, "iron_plate": 1}).is_empty()
		and p.inventory.count("regolith") == 4 and crate.storage.count("regolith") == 10, tag + "nothing is taken when any item is missing")
	# deconstruct: the storage share survives a save round trip and goes back to the crate
	p.place_here()
	var built := world.building_at(near)
	built.from_save(JSON.parse_string(JSON.stringify(built.to_save())))
	p.demolish_at(near)
	check(p.inventory.count("regolith") == 4 and crate.storage.count("regolith") == 10, tag + "deconstruct returns the crate's share to the crate")
	check(p.undo_last() and p.inventory.count("regolith") == 0 and crate.storage.count("regolith") == 4, tag + "undo of a removal charges the same places")
	# a full crate cannot take its share back, so the player gets it
	for i in crate.storage.slots.size():
		crate.storage.slots[i] = {"id": "iron_plate", "count": Inventory.STACK_MAX}
	p.demolish_at(near)
	check(p.inventory.count("regolith") == 10, tag + "a full crate's share goes to the player")
	p.close_build()  # the ghost must not outlive the test building
	p.recent_buildings.clear()  # nor may the hotbar
	Buildings.test_defs.erase("_c10")
	main.queue_free()
	await get_tree().process_frame


## Issue #389: quick-stack moves only matching item types into crates and silos within 3 cells.
func _test_quick_stack() -> void:
	var tag := "quick-stack: "
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	GameClock.set_speed_index(0)
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var base := Vector2i(-1, -1)
	for r in range(4, 40):
		for dx in range(-r, r + 1):
			var c := world.gen.spawn_cell + Vector2i(dx - 5, r)
			if base.x < 0 and range(10).all(func(i: int) -> bool:
				return world.placement_error("crate", c + Vector2i(i, 0)) == "" and world.placement_error("silo", c + Vector2i(i, 1)) == ""):
				base = c
	check(base.x >= 0, tag + "found a free area for quick-stack test")
	var crate_in := world.place_building("crate", base + Vector2i(3, 0))
	var crate_out := world.place_building("crate", base + Vector2i(4, 0))
	var silo_edge := world.place_building("silo", base + Vector2i(3, 1))
	p.global_position = world.center_of(base)
	p.inventory = Inventory.new(8)
	crate_in.storage.add("regolith", 5)
	crate_out.storage.add("wood", 5)
	silo_edge.storage.add("iron_ore", 5)
	p.inventory.add("regolith", 12)
	p.inventory.add("wood", 7)
	p.inventory.add("iron_ore", 9)
	p.inventory.add("glass", 4)
	# Crate at 3 cells and silo with cell gap 3 accept only their matching items; crate at 4 cells and unmatched glass stay.
	var moved := p.quick_stack()
	check(moved == 21
		and crate_in.storage.count("regolith") == 17 and p.inventory.count("regolith") == 0
		and silo_edge.storage.count("iron_ore") == 14 and p.inventory.count("iron_ore") == 0
		and crate_out.storage.count("wood") == 5 and p.inventory.count("wood") == 7
		and p.inventory.count("glass") == 4,
		tag + "moves only matching types into crate/silo within 3 cells (moved=%d)" % moved)
	# Key press triggers quick-stack as well (building keys are ignored while paused).
	GameClock.set_speed_index(1)
	p.inventory.add("regolith", 3)
	await _tap_key(KEY_T)
	check(crate_in.storage.count("regolith") == 20 and p.inventory.count("regolith") == 0,
		tag + "pressing T triggers quick-stack")
	GameClock.set_speed_index(0)
	# Hint reflects quick-stack on a crate with items when carrying items.
	p.inventory.add("glass", 1)
	check(crate_in.use_hint(p).contains("T: quick-stack"),
		tag + "crate use_hint advertises T: quick-stack (%s)" % crate_in.use_hint(p))
	# Full storage keeps overflow with zero item loss.
	for i in crate_in.storage.slots.size():
		crate_in.storage.slots[i] = {"id": "coal", "count": Inventory.STACK_MAX}
	crate_in.storage.slots[0] = {"id": "regolith", "count": Inventory.STACK_MAX - 2}
	p.inventory.clear()
	p.inventory.add("regolith", 10)
	var partial := p.quick_stack()
	check(partial == 2 and crate_in.storage.count("regolith") == Inventory.STACK_MAX and p.inventory.count("regolith") == 8,
		tag + "nearly full crate takes only what fits and keeps overflow (%d moved)" % partial)
	var rejected := p.quick_stack()
	check(rejected == 0 and crate_in.storage.count("regolith") == Inventory.STACK_MAX and p.inventory.count("regolith") == 8,
		tag + "full crate rejects quick-stack with zero item loss")
	# Empty crate receives nothing.
	crate_in.storage.clear()
	silo_edge.storage.clear()
	var none := p.quick_stack()
	check(none == 0 and p.inventory.count("regolith") == 8, tag + "empty nearby storage takes nothing")
	main.queue_free()
	await get_tree().process_frame
