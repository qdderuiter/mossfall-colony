extends "res://tests/test_base.gd"
## The Mk2 drone hub (#617): auto-restock from storage, the upgrade from a placed hub, the toggle, saves and cost.

const HUB := "drone_hub"
const HUB_MK2 := "drone_hub_mk2"
const ORE := "iron_ore"
const PLATE := "iron_plate"
const LOOP_ORE := 12  # ore in the silo for the full loop: more than one smelter buffer (10)
const LOOP_SECONDS := 120.0  # game seconds the loop may take; 12 plates at 3 s each are 36 s of smelting
const FAIR_ORE := 10  # split over two empty smelters: 5 each
const PLENTY := 200  # more ore than every buffer together
const PERF_FRAMES := 120  # frames of idle drones timed per hub
const FRAME_SECONDS := 1.0 / 60.0

var _main: Node
var _world: World
var _player: Player


func run() -> bool:
	print("Drone hub Mk2 restocking")
	await _test_full_loop()
	await _test_mk1_unchanged()
	await _test_fair_and_reserved()
	await _test_toggle_saves_and_upgrade()
	await _test_coop_shares_drones()
	await _test_search_cost()
	await _test_ui_and_card()
	return true


## A fresh run whose pod holds nothing and takes only glass, so just the test's own storage takes part.
func _start() -> void:
	_main = await _fresh_run()
	_world = _main.world
	_player = _main.get_node("Logic/Objects/Player1")
	_player.inventory.clear()
	var pod := _world.find_building("crash_pod")
	pod.storage.clear()
	pod.set("filters", ["glass"] as Array[String])


func _stop() -> void:
	GameClock.set_speed_index(0)
	_main.queue_free()  # a leftover game would answer the next test's key presses
	await get_tree().process_frame


## Places `id` on the first free spot around the crash pod, inside its power reach.
func _place(id: String) -> Building:
	var near := _world.find_building("crash_pod").cell
	return _world.place_building(id, _spot_near(_world, id, near))


func _give(items: Dictionary) -> void:
	for item: String in items:
		_player.inventory.add(item, items[item])


## A hub placed as Mk1 and upgraded by the player at its real price.
func _place_mk2() -> DroneHub:
	var hub := _place(HUB) as DroneHub
	_give(Buildings.upgrade_of(HUB).cost)
	hub.prev_interact(_player)
	return hub


## Takes every job the hub finds, reserving as real drones do.
func _claim_all(hub: DroneHub) -> Array[Dictionary]:
	var jobs: Array[Dictionary] = []
	while true:
		var job := _world.logistics.find_job(hub, hub.carry())
		if job.is_empty():
			return jobs
		jobs.append(job)
	return jobs


func _drop(jobs: Array[Dictionary]) -> void:
	for job in jobs:
		_world.logistics.release_source(job)
		_world.logistics.release_dest(job)


## Units of `jobs` going to `dest`.
func _bound_for(jobs: Array[Dictionary], dest: Building) -> int:
	var n := 0
	for job in jobs:
		if job.dest == dest:
			n += int(job.count)
	return n


func _job_rows(hub: DroneHub) -> Array:
	return _world.logistics.status(hub, hub.carry()).jobs.map(
		func(j: Dictionary) -> Array: return [j.source.cell, j.dest.cell, j.item, j.count])


func _test_full_loop() -> void:
	await _start()
	var hub := _place_mk2()
	var smelter := _place("smelter") as Machine
	var silo := _place("silo")
	silo.storage.add(ORE, LOOP_ORE)
	GameClock.set_speed_index(3)
	var from := GameClock.elapsed
	var restocked := false
	while silo.storage.count(PLATE) < LOOP_ORE and GameClock.elapsed - from < LOOP_SECONDS:
		await get_tree().process_frame
		restocked = restocked or int(smelter.inputs.get(ORE, 0)) > 0
	check(hub.id == HUB_MK2 and smelter.request.is_empty() and restocked and smelter.made == LOOP_ORE and silo.storage.count(PLATE) == LOOP_ORE
		and silo.storage.count(ORE) == 0,
		"Mk2 drones restock an empty smelter from the silo without a request and bring all %d plates back (%d in %.0f game s)"
		% [LOOP_ORE, silo.storage.count(PLATE), GameClock.elapsed - from])
	# The same goes for a refinery with two inputs; a machine without a recipe is skipped.
	_world.note_item("glass")  # unlocks the refinery
	var refinery := _place("refinery") as Machine
	refinery.set_recipe("acid")
	smelter.recipe = ""
	for item: String in ["sulfur", "water", ORE]:
		silo.storage.add(item, LOOP_ORE)
	var jobs := _claim_all(hub)
	var brought := jobs.filter(func(j: Dictionary) -> bool: return j.dest == refinery).map(func(j: Dictionary) -> String: return j.item)
	brought.sort()
	check(brought == ["sulfur", "water"] and _bound_for(jobs, smelter) == 0,
		"a refinery is stocked with every input of its recipe, a machine without a recipe with nothing (%s)" % [brought])
	_drop(jobs)
	await _stop()


func _test_mk1_unchanged() -> void:
	await _start()
	var hub := _place(HUB) as DroneHub
	var smelter := _place("smelter") as Machine
	_place("silo").storage.add(ORE, PLENTY)
	smelter.auto_restock = false  # a Mk2 setting: a Mk1 hub keeps following the machine's own wants
	var first := _claim_all(hub)
	_drop(first)
	smelter.inputs[ORE] = Machine.INPUT_CAP_MIN / 2  # 5 of 10: below the Mk2 target of 6, but Mk1 waits for under half
	var half := _claim_all(hub)
	check(hub.drones.size() == 3 and hub.carry() == 10 and hub.power_use() == 2.0 and not hub.auto_restocks()
		and first.size() == 1 and first[0].count == 10 and half.is_empty() and smelter.restock_text() == "",
		"a Mk1 hub keeps its 3 drones, carry of 10, 2 power and refill below half, whatever the auto-restock toggle says")
	await _stop()


func _test_fair_and_reserved() -> void:
	await _start()
	var hub := _place_mk2()
	var second_hub := _place_mk2()
	var a := _place("smelter") as Machine
	var b := _place("smelter") as Machine
	var silo := _place("silo")
	var crate := _place("crate")
	silo.storage.add(ORE, FAIR_ORE)
	var same := _job_rows(hub) == _job_rows(hub) and not _job_rows(hub).is_empty()
	var scarce := _claim_all(hub)
	var fair := _bound_for(scarce, a) == FAIR_ORE / 2 and _bound_for(scarce, b) == FAIR_ORE / 2
	_drop(scarce)
	silo.storage.add(ORE, PLENTY)
	var many := _claim_all(hub)
	many.append_array(_claim_all(second_hub))
	var cap := a.input_cap(ORE)
	var not_over := _bound_for(many, a) == cap and _bound_for(many, b) == cap
	_drop(many)
	# Stores: the low priority crate is drawn down before the silo, and keeps what its own request asks for.
	b.auto_restock = false
	crate.storage.add(ORE, FAIR_ORE)
	crate.set("priority", Building.PRIORITY_LOW)
	var low_first: bool = _world.logistics.status(hub, hub.carry()).jobs[0].source == crate
	crate.request = {"item": ORE, "count": FAIR_ORE}
	var kept: bool = _world.logistics.status(hub, hub.carry()).jobs.all(func(j: Dictionary) -> bool: return j.source != crate)
	check(same and fair and not_over and low_first and kept,
		"scarce ore is split evenly, two hubs never overfill a buffer or claim twice, jobs come in a fixed order, storage settings count (%s)"
		% [[same, fair, not_over, low_first, kept]])
	await _stop()


func _test_toggle_saves_and_upgrade() -> void:
	await _start()
	var hub := _place(HUB) as DroneHub
	var smelter := _place("smelter") as Machine
	_place("silo").storage.add(ORE, PLENTY)
	# The upgrade happens with a drone under way, cargo in the hub and paint on it.
	var fleet := hub.drones.duplicate()
	(fleet[0] as Drone).cargo_id = PLATE
	(fleet[0] as Drone).cargo = 4
	hub.storage.add("coal", 3)
	hub.set_paint("ff8800")
	var refused := hub.prev_interact(_player)
	var price: Dictionary = Buildings.upgrade_of(HUB).cost
	_give(price)
	hub.prev_interact(_player)
	var paid := price.keys().all(func(item: String) -> bool: return _player.inventory.count(item) == 0)
	var kept := hub.drones.slice(0, 3) == fleet and (fleet[0] as Drone).cargo == 4 and hub.storage.count("coal") == 3 and hub.has_paint()
	check(refused.begins_with("Need") and paid and kept and hub.id == HUB_MK2 and hub.drones.size() == 5 and hub.carry() == 15 and hub.power_use() == 4.0
		and hub.build_cost() == {"regolith": 12, "iron_plate": 20, "circuit": 3},
		"upgrading a placed hub charges the difference and keeps its drones, cargo, storage and paint (%s)" % hub.build_cost())

	(fleet[0] as Drone).cargo = 0
	var on := _bound_for(_claim_and_drop(hub), smelter)
	smelter.prev_interact(_player)
	var off := _bound_for(_claim_and_drop(hub), smelter)
	hub.prev_interact(_player)  # Q on a Mk2 steps the stock level: 1 to 2 batches
	var machine_save: Dictionary = JSON.parse_string(JSON.stringify(smelter.to_save()))
	var hub_save: Dictionary = JSON.parse_string(JSON.stringify(hub.to_save()))
	smelter.auto_restock = true
	hub.restock_batches = 1
	smelter.from_save(machine_save)
	hub.from_save(hub_save)
	var loaded := not smelter.auto_restock and hub.restock_batches == 2
	machine_save.erase("auto_restock")  # what a save from before #617 looks like
	hub_save.erase("restock_batches")
	smelter.from_save(machine_save)
	hub.from_save(hub_save)
	check(on == smelter.input_cap(ORE) and off == 0 and loaded and smelter.auto_restock and hub.restock_batches == 1 and smelter.recipe == PLATE,
		"the auto-restock toggle stops the drones and survives a save; an old save without it loads with restocking on (%d, %d)" % [on, off])
	await _stop()


func _claim_and_drop(hub: DroneHub) -> Array[Dictionary]:
	var jobs := _claim_all(hub)
	_drop(jobs)
	return jobs


func _test_coop_shares_drones() -> void:
	await _start()
	var hub := _place_mk2()
	var smelter := _place("smelter") as Machine
	var other := _join_friend(_main)
	await get_tree().process_frame
	var before := smelter.to_save()
	smelter.prev_interact(other)
	var sent := BuildingStream._changed(before, smelter.to_save())
	check(sent.get("auto_restock") == false, "the building stream sends an online client the machine's toggle %s" % sent)
	var client_hub := _place("drone_hub") as DroneHub
	var had := client_hub.drones.duplicate()
	BuildingStream._upgrade(_world, client_hub, HUB_MK2)
	check(client_hub.id == HUB_MK2 and client_hub.drones.size() == 5 and client_hub.drones.slice(0, had.size()) == had,
		"a hub the host upgraded grows in place on the client: %d drones, the first %d kept" % [client_hub.drones.size(), had.size()])
	_world.remove_building(client_hub.cell)
	var stream := MoverStream.new()
	var streamed: Array = stream._movers(_main).values().filter(func(entry: Array) -> bool: return entry[1] is Drone)
	stream.free()
	GameClock.set_speed_index(1)
	var switches := [_player, other].map(func(p: Player) -> Array:
		var page := MachinePage.new(MachineScreen.new(p, smelter))
		page.icons = _main.hud.icons
		page.refresh()
		var shown := [page.refill_switch.is_on, page.refill_switch.why]
		page.free()
		return shown)
	check(other.world == _player.world and streamed.map(func(entry: Array) -> Object: return entry[1]) == hub.drones
		and switches == [[false, ""], [false, ""]],
		"both players share one fleet of %d drones, each streamed once, and one toggle per machine" % streamed.size())
	await _stop()


## Microseconds `hub` spends on job searches while its whole fleet idles for PERF_FRAMES frames.
func _idle_cost(hub: DroneHub) -> int:
	var from := Time.get_ticks_usec()
	for i in PERF_FRAMES:
		hub._tick(FRAME_SECONDS)
		for d in hub.fleet_size():
			hub.request_job()
	return Time.get_ticks_usec() - from


## Microseconds of one job search of `hub`, averaged.
func _search_cost(hub: DroneHub) -> float:
	var from := Time.get_ticks_usec()
	for i in PERF_FRAMES:
		_world.logistics.status(hub, hub.carry())
	return float(Time.get_ticks_usec() - from) / PERF_FRAMES


func _test_search_cost() -> void:
	await _start()
	var hub := _place(HUB) as DroneHub
	for i in 8:
		_place("smelter")
	var crate: Building = null
	for i in 4:
		crate = _place("crate")
		crate.storage.add("coal", PLENTY)  # on offer, wanted by nobody: the search runs in full and finds nothing
	var mk1_idle := _idle_cost(hub)
	crate.storage.add(ORE, PLENTY)  # now every smelter wants ore
	var mk1_search := _search_cost(hub)
	crate.storage.remove(ORE, PLENTY)
	_give(Buildings.upgrade_of(HUB).cost)
	hub.prev_interact(_player)
	var mk2_idle := _idle_cost(hub)
	crate.storage.add(ORE, PLENTY)
	var mk2_search := _search_cost(hub)
	check(hub.id == HUB_MK2 and mk2_idle < mk1_idle,
		"five idle Mk2 drones cost less than three Mk1 ones (per frame %.0f us before, %.0f us after; per search with 8 jobs %.0f and %.0f us)"
		% [float(mk1_idle) / PERF_FRAMES, float(mk2_idle) / PERF_FRAMES, mk1_search, mk2_search])
	await _stop()


func _test_ui_and_card() -> void:
	await _start()
	var menu := _player.menu
	for item: String in Items.ITEMS:
		if item != "circuit":
			_world.note_item(item)
	var hidden := not HUB_MK2 in menu.card_ids()
	var hub := _place(HUB) as DroneHub
	check(not HUB_MK2 in menu.card_ids(), "the Mk2 card stays out of the menu until the colony has made a circuit")
	_world.note_item("circuit")
	var listed := HUB_MK2 in menu.card_ids()
	var hint := hub.use_hint(_player)
	# The card: point at the placed hub, pay the difference, and the same building is a Mk2.
	_player.start_placing(HUB_MK2)
	_player.cursor_cell = hub.cell + Vector2i(0, -1)
	var aimed_off := _player.ghost_error()
	_player.cursor_cell = hub.cell
	var broke := _player.ghost_error()
	_give(Buildings.upgrade_of(HUB).cost)
	var ready := _player.ghost_error() == ""
	_player.place_here()
	_player.close_build()
	check(hidden and listed and hint.contains("Q: Upgrade, 12 Iron plate + 3 Circuit") and aimed_off == "Point at a drone hub to upgrade it"
		and broke == "Need 12 more Iron plate" and ready and _world.building_at(hub.cell) == hub and hub.id == HUB_MK2
		and menu.icons.icon_for(HUB_MK2) != null,
		"the build menu lists the Mk2 once a hub stands and a circuit was made, and its card upgrades that hub in place (%s; %s)" % [aimed_off, broke])

	var smelter := _place("smelter") as Machine
	smelter.inputs[ORE] = 2  # of the 6 the drones keep there
	var why := "Needs 4 iron ore: none in storage in range"
	_world.terrain_view.zone_overlay_user = true
	_world.terrain_view._process(1.0)
	(_main.views.buildings.find_child("DroneRangeView", false, false) as DroneRangeView)._process(0.0)
	var edge := hub.cell + Vector2i(DroneHub.RADIUS, 0)
	var shown := _world.terrain_view.range_img.get_pixelv(edge).a > 0.0 and is_zero_approx(_world.terrain_view.range_img.get_pixelv(edge + Vector2i.RIGHT).a)
	check(smelter.info_text().contains(why) and hub.idle_reason() == why + " (Smelter)" and hub.card_text().contains("0/5 drones active")
		and is_equal_approx(absf(Buildings.power_of(HUB_MK2)), 4.0) and shown,
		"the machine and the hub say what is missing, and the Z overlay shows the Mk2 range (%s)" % hub.idle_reason())

	var model: Node3D = _main.views.buildings._buildings[hub]
	var recoloured := ModelLoader.mesh_instances(model).any(func(mi: MeshInstance3D) -> bool: return mi.get_surface_override_material(0) != null)
	check(recoloured, "the Mk2 pad is a recolour of the hub model")
	await _stop()
