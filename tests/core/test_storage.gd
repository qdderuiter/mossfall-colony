extends "res://tests/test_base.gd"
## Building, paying and loading from storage.


func run() -> bool:
	await _test_build_from_storage()
	await _test_silo_pays_anywhere()
	await _test_load_from_storage()
	await _test_take_and_load()
	await _test_quick_stack()
	await _test_storage_full_lamp_state()
	await _test_storage_nearly_full_threshold_and_shapes()
	await _test_storage_lamp_clears_live_no_alloc()
	await _test_storage_map_badges()
	await _test_storage_lamp_save_compat_and_coop()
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
	var cap := sm.input_cap(ore)
	p.inventory = Inventory.new(8)
	GameClock.set_speed_index(1)  # a paused game loads and takes nothing
	p.open_panel(sm)
	p.building_panel.sync()
	var page := p.building_panel.page as MachinePage
	var why_empty := page.load_button.why
	far.storage.add(ore, cap + 3)
	page.refresh()
	check(why_empty == "No %s in your bag or crates" % Items.item_name(ore).to_lower() and page.load_button.why == "",
		tag + "Load says '%s' only when the inventory and silos are short (%s)" % [why_empty, page.load_button.why])
	p.screen.close()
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
	main.hud.machine_tags.update(main.get_viewport().get_camera_3d(), main.hud.players, main.hud.icons)
	var tag_over: MachineTag = main.hud.machine_tags.tag(0)
	check(tag_over != null and tag_over.action.text == "Take", tag + "the tag over the machine offers take")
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
	await _tap_key(KEY_SPACE)  # opens the crate's panel with Take all focused (#1119)
	await _tap_key(KEY_SPACE)
	var crate_took := p.inventory.count("glass") == STOCK and p.inventory.count("coal") == COAL and crate.storage.count("coal") == 0
	crate.storage.add("iron_plate", STOCK)
	await _tap_key(KEY_F)
	var crate_stored := crate.storage.count("coal") == COAL and crate.storage.count("iron_plate") == STOCK and p.inventory.count("iron_plate") == 0
	p.screen = null
	p.inventory = Inventory.new(8)
	p.inventory.add("coal", COAL)
	await _face_building(p, world, burner)
	await _tap_key(KEY_SPACE)
	var burner_kept := p.inventory.count("coal") == COAL and burner.fuel_count() == 0
	var burner_hint := burner.use_hint(p)
	await _tap_key(KEY_F)
	check(crate_took and crate_stored and burner_kept and burner_hint == "F: load coal" and p.inventory.count("coal") == 0 and burner.is_burning(),
		tag + "crates and the burner follow the same split (%s %s %s %s)" % [crate_took, crate_stored, burner_kept, burner_hint])
	p.screen = null  # use opened the burner's panel (#1127)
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
	p.screen = null  # use opened the bot's panel (#1129)
	# a Habitat loads with the load key and use only opens its panel; use still loads the Signal spire, as the README says
	var home := world.place_building("habitat", _spot_near(world, "habitat", pod.cell + Vector2i(0, -8))) as Habitat
	p.inventory = Inventory.new(8)
	p.inventory.add(Habitat.FOOD, STOCK)
	await _face_building(p, world, home)
	await _tap_key(KEY_F)
	var load_key_stocks := home.pantry == STOCK and p.inventory.count(Habitat.FOOD) == 0
	p.inventory.add(Habitat.FOOD, STOCK)
	home.pantry = 0
	await _tap_key(KEY_SPACE)
	check(load_key_stocks and p.screen is HabitatScreen and home.pantry == 0 and p.inventory.count(Habitat.FOOD) == STOCK,
		tag + "F stocks a Habitat's pantry, and Space opens its panel without loading")
	p.screen = null
	var spire := world.place_building("signal_spire", _spot_near(world, "signal_spire", pod.cell + Vector2i(8, -8))) as SignalSpire
	p.inventory.add("frame", STOCK)
	await _face_building(p, world, spire)
	await _tap_key(KEY_SPACE)
	check(spire.delivered.get("frame", 0) == STOCK and p.inventory.count("frame") == 0,
		tag + "Space still loads the Signal spire, as the README says")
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


## Fills `slots` slots of `inv` with full stacks of `item_id`.
func _fill_full_stacks(inv: Inventory, item_id: String, count: int) -> void:
	inv.clear()
	for i in mini(count, inv.slots.size()):
		inv.slots[i] = {"id": item_id, "count": Inventory.STACK_MAX}


## Issue #612 bullet 1: full rule, real capacities (silo 24, crate 16), edge cases, zoom 1.25 and far zoom 0.8.
func _test_storage_full_lamp_state() -> void:
	var tag := "storage full lamp: "
	var main := await _fresh_run(["world", "players", "goals", "camera", "lamps"])
	var world: World = main.world
	var lamps: StatusLamps = main.status_lamps
	var focus_cell := world.cell_of(main.camera.focus_px())
	var silo_cell := _spot_near(world, "silo", focus_cell + Vector2i(3, 0))
	var crate_cell := _spot_near(world, "crate", focus_cell + Vector2i(-3, 0))
	var far_silo_cell := _spot_near(world, "silo", focus_cell + Vector2i(24, 0))
	var silo := world.place_building("silo", silo_cell)
	var crate := world.place_building("crate", crate_cell)
	var far_silo := world.place_building("silo", far_silo_cell)
	check(silo.storage.slots.size() == 24 and crate.storage.slots.size() == 16, tag + "real capacities are silo 24 and crate 16")

	# Empty silo/crate report IDLE and draw no lamp.
	lamps.refresh()
	check(silo.status_state() == Building.State.IDLE and lamps.lamp_state_for(silo) == -1, tag + "empty silo shows no lamp")
	check(crate.status_state() == Building.State.IDLE and lamps.lamp_state_for(crate) == -1, tag + "empty crate shows no lamp")

	# Silo edge cases: 23/24 full, 24/24 with 1 partial stack, 24/24 all full.
	_fill_full_stacks(silo.storage, "iron_ore", 23)
	check(not silo.call("is_full") and silo.status_state() == Building.State.STORAGE_NEARLY_FULL, tag + "23/24 silo is nearly full, not full")
	silo.storage.slots[23] = {"id": "iron_ore", "count": Inventory.STACK_MAX - 1}
	check(not silo.call("is_full") and silo.status_state() == Building.State.STORAGE_NEARLY_FULL, tag + "24/24 silo with partial stack is nearly full, not full")
	silo.storage.slots[23] = {"id": "iron_ore", "count": Inventory.STACK_MAX}
	check(silo.call("is_full") and silo.status_state() == Building.State.STORAGE_FULL, tag + "24/24 full silo reports STORAGE_FULL")

	# Filtered silo edge cases.
	silo.set("filters", ["iron_ore"] as Array[String])
	_fill_full_stacks(silo.storage, "coal", 24)
	check(silo.call("is_full") and silo.status_state() == Building.State.STORAGE_FULL, tag + "filtered silo full of other items reports STORAGE_FULL")
	silo.storage.slots[0] = {"id": "iron_ore", "count": 30}
	check(not silo.call("is_full") and silo.status_state() == Building.State.STORAGE_NEARLY_FULL, tag + "filtered silo with room in a matching stack is not full")
	silo.storage.slots[0] = {"id": "copper_ore", "count": 30}
	check(silo.call("is_full") and silo.status_state() == Building.State.STORAGE_FULL, tag + "filtered silo with room only in a non-matching stack is still full")
	silo.set("filters", [] as Array[String])
	_fill_full_stacks(silo.storage, "iron_ore", 24)

	# Crate edge cases: 15/16 full, 16/16 with 1 partial stack, 16/16 all full.
	_fill_full_stacks(crate.storage, "regolith", 15)
	check(not crate.call("is_full") and crate.status_state() == Building.State.STORAGE_NEARLY_FULL, tag + "15/16 crate is nearly full, not full")
	crate.storage.slots[15] = {"id": "regolith", "count": Inventory.STACK_MAX - 1}
	check(not crate.call("is_full") and crate.status_state() == Building.State.STORAGE_NEARLY_FULL, tag + "16/16 crate with partial stack is nearly full, not full")
	crate.storage.slots[15] = {"id": "regolith", "count": Inventory.STACK_MAX}
	check(crate.call("is_full") and crate.status_state() == Building.State.STORAGE_FULL, tag + "16/16 full crate reports STORAGE_FULL")

	# A request alone does not stop drones from bringing other items, so it must not read as full.
	crate.request = {"item": "iron_ore", "count": 20}
	check(crate.call("is_full"), tag + "16/16 full crate with a request reports STORAGE_FULL")
	crate.storage.slots[15] = {"id": "regolith", "count": 10}
	check(crate.accepts_delivery("regolith") and not crate.call("is_full"), tag + "unfiltered crate with a request that still takes other items is not full")
	crate.set("filters", ["coal"] as Array[String])
	check(not crate.accepts_delivery("regolith") and crate.call("is_full"), tag + "filtered crate with no room for its filter or request is full")
	crate.set("filters", [] as Array[String])
	crate.request = {}
	crate.storage.slots[15] = {"id": "regolith", "count": Inventory.STACK_MAX}

	# Visible at zoom 1.25 and far zoom (GameSettings.CAMERA_ZOOM_MIN = 0.8), including 24 cells away.
	_fill_full_stacks(far_silo.storage, "iron_ore", 24)
	main.camera.base_zoom = 1.25
	main.camera.snap_to_target()
	lamps.refresh()
	check(lamps.lamp_state_for(silo) == Building.State.STORAGE_FULL and lamps.lamp_state_for(crate) == Building.State.STORAGE_FULL,
		tag + "full silo and crate show STORAGE_FULL lamps at zoom 1.25")
	main.camera.base_zoom = GameSettings.CAMERA_ZOOM_MIN
	main.camera.snap_to_target()
	lamps.refresh()
	check(lamps.lamp_state_for(far_silo) == Building.State.STORAGE_FULL and lamps.batch_node().visible,
		tag + "full silo 24 cells away stays visible at far zoom %.2f" % GameSettings.CAMERA_ZOOM_MIN)
	main.queue_free()
	await get_tree().process_frame


## Issue #612 bullet 2: 80% nearly-full threshold and distinct shapes/colours for both storage states.
func _test_storage_nearly_full_threshold_and_shapes() -> void:
	var tag := "storage nearly full: "
	var main := await _fresh_run(["world", "players", "goals"])
	var world: World = main.world
	var silo := world.place_building("silo", _spot_near(world, "silo", world.gen.spawn_cell + Vector2i(4, 0)))
	var crate := world.place_building("crate", _spot_near(world, "crate", world.gen.spawn_cell + Vector2i(-4, 0)))

	_fill_full_stacks(silo.storage, "iron_ore", 19)
	check(silo.status_state() == Building.State.IDLE, tag + "19/24 silo (79.2%) is below 80% threshold")
	_fill_full_stacks(silo.storage, "iron_ore", 20)
	check(silo.status_state() == Building.State.STORAGE_NEARLY_FULL, tag + "20/24 silo (83.3%) is nearly full")

	_fill_full_stacks(crate.storage, "regolith", 12)
	check(crate.status_state() == Building.State.IDLE, tag + "12/16 crate (75.0%) is below 80% threshold")
	_fill_full_stacks(crate.storage, "regolith", 13)
	check(crate.status_state() == Building.State.STORAGE_NEARLY_FULL, tag + "13/16 crate (81.25%) is nearly full")

	var all_states := [
		Building.State.RUNNING,
		Building.State.NO_INPUT,
		Building.State.OUTPUT_FULL,
		Building.State.NO_POWER,
		Building.State.IDLE,
		Building.State.STORAGE_NEARLY_FULL,
		Building.State.STORAGE_FULL,
	]
	var shapes := {}
	var tiles := {}
	for st: Building.State in all_states:
		shapes[StatusLamps.state_shape(st)] = true
		tiles[StatusLamps.state_tile(st)] = true
	check(shapes.size() == 7 and tiles.size() == 7, tag + "all 7 lamp states have distinct shapes and atlas tiles")
	var full_col := StatusLamps.state_color(Building.State.STORAGE_FULL)
	var near_col := StatusLamps.state_color(Building.State.STORAGE_NEARLY_FULL)
	check(full_col.r > full_col.b and full_col.r > full_col.g, tag + "STORAGE_FULL uses coral colour")
	check(near_col.r > near_col.b and near_col.g > near_col.b, tag + "STORAGE_NEARLY_FULL uses amber colour")
	check(StatusLamps.build_atlas_image().get_width() == StatusLamps.ATLAS_TILE_PX * 7, tag + "atlas holds 7 tiles")
	main.queue_free()
	await get_tree().process_frame


## Issue #612 bullet 3: live clear when space frees up and zero node growth across frames.
func _test_storage_lamp_clears_live_no_alloc() -> void:
	var tag := "storage live clear: "
	var main := await _fresh_run()
	var world: World = main.world
	var lamps: StatusLamps = main.status_lamps
	var focus_cell := world.cell_of(main.camera.focus_px())
	var silo := world.place_building("silo", _spot_near(world, "silo", focus_cell + Vector2i(3, 0)))
	var saved_speed := GameClock.speed_index
	GameClock.set_speed_index(1)

	var lamp_children_before := lamps.get_child_count()
	var tree_nodes_before := main.get_tree().get_node_count()

	_fill_full_stacks(silo.storage, "iron_ore", 24)
	lamps._process(1.0)
	check(lamps.lamp_state_for(silo) == Building.State.STORAGE_FULL, tag + "full silo lamp turns on live")

	silo.storage.remove("iron_ore", 1)
	lamps._process(1.0)
	check(lamps.lamp_state_for(silo) == Building.State.STORAGE_NEARLY_FULL, tag + "freeing 1 unit downgrades lamp to STORAGE_NEARLY_FULL live")

	for i in range(19, 24):
		silo.storage.slots[i] = null
	lamps._process(1.0)
	check(lamps.lamp_state_for(silo) == -1, tag + "dropping below 80% clears lamp live")

	for i in 10:
		if i % 2 == 0:
			_fill_full_stacks(silo.storage, "iron_ore", 24)
		else:
			silo.storage.clear()
		lamps._process(0.5)
	check(lamps.get_child_count() == lamp_children_before and lamp_children_before == 2,
		tag + "StatusLamps reuses the existing 2 MultiMesh batches (%d)" % lamps.get_child_count())
	check(main.get_tree().get_node_count() == tree_nodes_before,
		tag + "tree node count does not grow across lamp updates (%d -> %d)" % [tree_nodes_before, main.get_tree().get_node_count()])
	GameClock.set_speed_index(saved_speed)
	main.queue_free()
	await get_tree().process_frame


## Issue #612 bullet 4: minimap and world map both show storage fullness badges.
func _test_storage_map_badges() -> void:
	var tag := "storage map badges: "
	var main := await _fresh_run()
	var world: World = main.world
	var mm: Minimap = main.hud.minimap
	var wm: WorldMap = main.hud.world_map
	var full_silo := world.place_building("silo", _spot_near(world, "silo", world.gen.spawn_cell + Vector2i(5, 0)))
	var near_crate := world.place_building("crate", _spot_near(world, "crate", world.gen.spawn_cell + Vector2i(-5, 0)))
	var _empty_silo := world.place_building("silo", _spot_near(world, "silo", world.gen.spawn_cell + Vector2i(0, 6)))
	_fill_full_stacks(full_silo.storage, "iron_ore", 24)
	_fill_full_stacks(near_crate.storage, "regolith", 13)
	wm.open(world, main.get_node("Logic/Objects/Player1"), mm.texture)

	var mm_counts := mm.marker_counts()
	var wm_counts := wm.storage_marker_counts()
	check(int(mm_counts.storage_full) == 1 and int(mm_counts.storage_nearly_full) == 1,
		tag + "minimap shows 1 full and 1 nearly-full badge (%s)" % str(mm_counts))
	check(int(wm_counts.storage_full) == 1 and int(wm_counts.storage_nearly_full) == 1,
		tag + "world map shows 1 full and 1 nearly-full badge (%s)" % str(wm_counts))

	full_silo.storage.remove("iron_ore", 1)
	mm_counts = mm.marker_counts()
	wm_counts = wm.storage_marker_counts()
	check(int(mm_counts.storage_full) == 0 and int(mm_counts.storage_nearly_full) == 2,
		tag + "freeing space updates minimap badges immediately")
	check(int(wm_counts.storage_full) == 0 and int(wm_counts.storage_nearly_full) == 2,
		tag + "freeing space updates world map badges immediately")
	wm.close()
	main.queue_free()
	await get_tree().process_frame


## Issue #612 bullet 5: derived from building state (co-op safe, old saves load unchanged).
func _test_storage_lamp_save_compat_and_coop() -> void:
	var tag := "storage save/coop: "
	var main := await _fresh_run(["world", "players", "goals"])
	var world: World = main.world
	var silo := world.place_building("silo", _spot_near(world, "silo", world.gen.spawn_cell + Vector2i(5, 2)))
	_fill_full_stacks(silo.storage, "iron_ore", 24)
	var saved := silo.to_save()
	check(not saved.has("full") and not saved.has("nearly_full") and not saved.has("status_state"),
		tag + "to_save stores no derived fullness state")

	var slots: Array = []
	for i in 24:
		slots.append({"id": "iron_ore", "count": Inventory.STACK_MAX})
	var legacy := {"id": "silo", "cell": [silo.cell.x, silo.cell.y], "rot": 0, "storage": slots}
	silo.storage.clear()
	silo.from_save(legacy)
	check(silo.status_state() == Building.State.STORAGE_FULL, tag + "old save with 24 full stacks derives STORAGE_FULL on load")
	silo.storage.remove("iron_ore", 5)
	check(silo.status_state() == Building.State.STORAGE_NEARLY_FULL, tag + "derived state updates directly for every viewer (co-op)")
	main.queue_free()
	await get_tree().process_frame
