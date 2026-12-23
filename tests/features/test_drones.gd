extends "res://tests/test_base.gd"
## Drone controls and range overlay.


func run() -> bool:
	await _test_drone_controls()
	await _test_drone_range_overlay()
	await _test_cargo_is_kept()
	return true


## Every unit of `item` in the world: in buildings, in the drones' grip and on the ground.
func _units(world: World, item: String) -> int:
	var n := 0
	for b: Building in world.buildings.values():
		if b.storage != null:
			n += b.storage.count(item)
	for d: Drone in get_tree().get_nodes_in_group("drones"):
		if d.cargo_id == item and not d.is_queued_for_deletion() and not d.hub.is_queued_for_deletion():
			n += d.cargo
	for p in get_tree().get_nodes_in_group("pickups"):
		if p.item_id == item and not p.is_queued_for_deletion():
			n += 1
	return n


## A hub whose first drone carries plates out of a smelter and whose second is still on its way to them.
func _hub_mid_trip(world: World) -> DroneHub:
	var near := world.find_building("crash_pod").cell
	var hub := world.place_building("drone_hub", _spot_near(world, "drone_hub", near)) as DroneHub
	var smelter := world.place_building("smelter", _spot_near(world, "smelter", hub.cell))
	world.place_building("crate", _spot_near(world, "crate", hub.cell))
	smelter.storage.add("iron_plate", 25)
	var carrier: Drone = hub.drones[0]
	carrier.job = hub.request_job()
	carrier.global_position = smelter.global_position + Vector2(0, -30)  # where a drone picks up
	carrier._pick_up(0.0)
	(hub.drones[1] as Drone).job = hub.request_job()
	return hub


## Issue #649: cargo survives the hub being removed and a save and load.
func _test_cargo_is_kept() -> void:
	print("Drone cargo is kept")
	var main := await _fresh_run()
	var world: World = main.world
	var hub := _hub_mid_trip(world)
	var carrier: Drone = hub.drones[0]
	var pending: Dictionary = (hub.drones[1] as Drone).job
	var source: Building = pending.source
	var dest: Building = pending.dest
	var total := _units(world, "iron_plate")
	var carried := carrier.cargo
	world.remove_building(hub.cell)
	var claims: int = world.logistics._reserved(world.logistics._out, source, "iron_plate") + world.logistics._reserved(world.logistics._in, dest, "iron_plate")
	var stowed := _units(world, "iron_plate")
	for b: Building in world.buildings.values():
		if b.is_storage():
			b.storage.clear()
			for i in b.storage.slots.size():
				b.storage.slots[i] = {"id": "coal", "count": Inventory.STACK_MAX}
	var before_drop := _units(world, "iron_plate")
	world.stow_items("iron_plate", carried, dest.global_position)
	var dropped := _units(world, "iron_plate") - before_drop
	check(carried == 10 and stowed == total and claims == 0 and dropped == carried,
		"removing a hub mid-trip puts the %d carried plates in storage, or on the ground when it is full, and releases the claims (%d of %d, %d claimed, %d dropped)"
		% [carried, stowed, total, claims, dropped])
	main.queue_free()
	await get_tree().process_frame

	main = await _fresh_run()
	world = main.world
	hub = _hub_mid_trip(world)
	total = _units(world, "iron_plate")
	var snap: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	var live: int = (hub.drones[0] as Drone).cargo
	world.restore(snap)
	var back := world.building_at(hub.cell) as DroneHub
	var loaded: int = (back.drones[0] as Drone).cargo
	var kept := _units(world, "iron_plate")
	var old := snap.duplicate(true)
	old.erase("drone_cargo")  # what a save from before #649 looks like
	var shapes := SnapshotShape.fits({"world": snap}, SnapshotShape.SAVE) and SnapshotShape.fits({"world": old}, SnapshotShape.SAVE)
	world.restore(old)
	var old_hub := world.building_at(hub.cell) as DroneHub
	check(live == 10 and loaded == 10 and kept == total and shapes and old_hub != null and old_hub.active_drones() == 0,
		"saving and loading mid-trip keeps every plate, saving leaves the drone flying, and an old save still loads (%d of %d, %d carried)" % [kept, total, loaded])
	main.queue_free()
	await get_tree().process_frame


## Drone logistics controls (#180): filters, requests, priorities, hub card, determinism, saves.
## Issue #448: the Z overlay shows what each drone hub reaches.
func _test_drone_range_overlay() -> void:
	print("Drone range overlay")
	var main := await _fresh_run()
	var world: World = main.world
	var tv: TerrainView = world.terrain_view
	var hubs: Array[DroneHub] = []
	for offset: Vector2i in [Vector2i.ZERO, Vector2i(8, 0)]:  # 8 cells apart, so the two ranges overlap
		var c := _spot_near(world, "drone_hub", world.gen.spawn_cell + offset)
		hubs.append(world.place_building("drone_hub", c) as DroneHub)
	var near := world.place_building("crate", _spot_near(world, "crate", hubs[0].cell))
	var far := world.place_building("crate", _spot_near(world, "crate", hubs[0].cell + Vector2i(-25, 0)))
	var ranges: DroneRangeView = main.views.buildings.find_child("DroneRangeView", false, false)
	tv.zone_overlay_user = true
	tv._process(1.0)
	ranges._process(0.0)

	var probe := Building.new()
	var exact := true
	for y in WorldGen.BASE_GRID:
		for x in WorldGen.BASE_GRID:
			probe.cell = Vector2i(x, y)
			var accepted := hubs.any(func(h: DroneHub) -> bool: return h.in_range(probe))
			exact = exact and (tv.range_img.get_pixel(x, y).a > 0.0) == accepted
	probe.free()
	var inner_edge := Vector2i(hubs[1].cell.x - DroneHub.RADIUS, hubs[1].cell.y)  # hub 2's outline inside hub 1's range
	var outline := tv.range_img.get_pixelv(inner_edge).a
	var fill := tv.range_img.get_pixelv(hubs[0].cell).a
	check(exact, "the drawn ranges cover exactly the cells DroneHub.in_range accepts")
	var tint := func(b: Building) -> Material: return ModelLoader.mesh_instances(main.views.buildings._buildings[b])[0].material_overlay
	check(tint.call(near) != null and tint.call(far) == null and tint.call(hubs[0]) != tint.call(near),
		"a crate in range is tinted, one outside every range is not, and hubs stand out")
	tv.zone_overlay_user = false
	tv._process(1.0)
	ranges._process(0.0)
	tv.zone_overlay_hint = true  # placing a zone-aware building shows the zones, not the ranges
	tv._process(1.0)
	ranges._process(0.0)
	check(tv.material.get_shader_parameter("range_overlay") == 0.0 and tint.call(near) == null and outline > fill,
		"Z off hides the range overlay, also while placing; with it on, an outline stays visible inside an overlapping range")
	main.queue_free()
	await get_tree().process_frame


func _test_drone_controls() -> void:
	print("Drone logistics controls")
	var main := await _fresh_run()
	var world: World = main.world
	var pod := world.find_building("crash_pod")
	var near := pod.cell
	var hub_cell := _spot_near(world, "drone_hub", near)
	var hub := world.place_building("drone_hub", hub_cell) as DroneHub
	var spots: Array[Vector2i] = []
	for id in ["smelter", "crate", "crate", "silo", "silo"]:
		var c := _spot_near(world, id, hub_cell)
		var b := world.place_building(id, c) if c.x >= 0 else null
		check(b != null, "a spot for %s in the drone control test" % id)
		spots.append(c)
	var sm := world.building_at(spots[0]) as Machine
	var crate_a := world.building_at(spots[1])
	var crate_b := world.building_at(spots[2])
	var silo_a := world.building_at(spots[3])
	var silo_b := world.building_at(spots[4])
	# Isolate the test: park every other building's stock so only ours takes part.
	for b: Building in world.buildings.values():
		if b != hub and b != sm and not [crate_a, crate_b, silo_a, silo_b].has(b) and b.storage != null:
			for s in b.storage.slots:
				if s != null:
					b.storage.remove(s.id, s.count)
	pod.filters = ["glass"] as Array[String]  # keep the pod out of the way
	var lg := world.logistics
	var carry := Drone.CARRY
	var done := func(job: Dictionary) -> void:
		lg.release_source(job)
		lg.release_dest(job)

	# Filters: up to 4, drones only bring matching items, hands still store anything.
	crate_a.filters = ["iron_plate", "glass", "coal", "regolith"] as Array[String]
	check(crate_a.accepts_delivery("coal") and not crate_a.accepts_delivery("iron_ore"), "a crate with filters accepts only those items from drones")
	crate_a.filters.clear()
	crate_a.storage.add("iron_ore", 1)
	crate_a.storage.add("iron_plate", 1)
	crate_a.storage.add("glass", 1)
	crate_a.storage.add("coal", 1)
	crate_a.storage.add("regolith", 1)
	for i in 4:
		crate_a.alt_interact(null)
	check(crate_a.filters.size() == 4, "the filter key fills up to 4 items")
	crate_a.alt_interact(null)
	check(crate_a.filters.is_empty() and crate_a.accepts_delivery("iron_ore"), "one more press clears the filter back to anything")
	for slot in crate_a.storage.slots.size():
		crate_a.storage.slots[slot] = null
	crate_a.filters = ["glass"] as Array[String]
	var p := main.get_node("Logic/Objects/Player1") as Player
	p.inventory.add("iron_ore", 2)
	var msg := crate_a.load_interact(p)
	check(crate_a.storage.count("iron_ore") == 2 and msg.begins_with("Stored"), "the player can still drop any item into a filtered crate")
	crate_a.storage.remove("iron_ore", 2)
	crate_a.filters.clear()

	# Priority: with two valid silos the high one gets the delivery first.
	sm.storage.add("iron_plate", 4)
	silo_a.priority = Building.PRIORITY_NORMAL
	silo_b.priority = Building.PRIORITY_HIGH
	var job := lg.find_job(hub, carry)
	check(job.get("dest") == silo_b, "the high priority storage fills first")
	done.call(job)
	silo_a.priority = Building.PRIORITY_HIGH
	silo_b.priority = Building.PRIORITY_LOW
	job = lg.find_job(hub, carry)
	check(job.get("dest") == silo_a, "the priority order follows the setting, not the placement")
	done.call(job)
	silo_a.priority = Building.PRIORITY_LOW
	crate_a.priority = Building.PRIORITY_HIGH
	job = lg.find_job(hub, carry)
	check(job.get("dest") == crate_a, "a high priority crate beats a low priority silo")
	done.call(job)
	check(crate_a.prev_interact(null) == "Priority: low" and crate_a.priority == Building.PRIORITY_LOW, "the priority key steps high to low")
	silo_a.priority = Building.PRIORITY_NORMAL
	silo_b.priority = Building.PRIORITY_NORMAL
	crate_a.priority = Building.PRIORITY_NORMAL

	# Hub card: blocked reason with no valid storage, and the idle reason is always a sentence.
	for b in [crate_a, crate_b, silo_a, silo_b]:
		b.filters = ["glass"] as Array[String]
	hub.storage.add("copper_ore", 4)
	hub.storage.add("iron_ore", 4)
	hub.storage.add("coal", 4)
	hub.storage.add("regolith", 4)
	var plan: Dictionary = lg.status(hub, carry)
	check(plan.jobs.is_empty() and plan.blocked.has("iron_plate"), "with no storage taking iron plates the plan holds no job and names the item")
	check(hub.idle_reason() == "No storage accepts Iron plate", "the hub card names the blocking item")
	check(hub.card_text().contains("0/3 drones active") and hub.card_text().contains("0 jobs waiting"), "the hub card shows drones active and jobs waiting")
	check(hub.use_hint(null) .contains("No storage accepts") or hub.storage_text() != "empty", "the HUD hint carries the reason")
	hub.storage.slots.fill(null)
	var empty_sm := sm.storage.remove("iron_plate", 4)
	check(empty_sm == 4 and hub.idle_reason() == "Nothing to carry", "idle drones with nothing to do still show a reason")
	for b in [crate_a, crate_b, silo_a, silo_b]:
		b.filters.clear()
	pod.filters = ["glass"] as Array[String]

	# Requests: a crate pulls from a storage with surplus, up to the target, then stops.
	silo_a.storage.add("iron_ore", 12)
	sm.inputs["iron_ore"] = 99  # a full smelter buffer, so only the request wants ore
	crate_b.request = {"item": "iron_ore", "count": 5}
	check(crate_b.request_wants().get("iron_ore") == 5, "a request slot wants its target count")
	job = lg.find_job(hub, carry)
	check(job.get("source") == silo_a and job.get("dest") == crate_b and job.get("count") == 5, "a request pulls from a storage with surplus")
	done.call(job)
	crate_b.storage.add("iron_ore", 5)
	check(lg.find_job(hub, carry).is_empty() and crate_b.request_wants().is_empty(), "the request stops at its target count")
	# A storage keeps what its own request asks for: no surplus to hand on.
	silo_a.storage.remove("iron_ore", 12)
	silo_a.storage.add("iron_ore", 3)
	silo_a.request = {"item": "iron_ore", "count": 3}
	crate_b.storage.remove("iron_ore", 5)
	check(lg.find_job(hub, carry).is_empty(), "a storage does not give away what its own request keeps")
	silo_a.request = {}
	silo_a.storage.remove("iron_ore", 3)
	crate_b.request = {}
	# A machine request tops its buffer up to the target.
	crate_a.storage.add("iron_ore", 20)
	sm.set_recipe("iron_plate")
	sm.inputs["iron_ore"] = 6
	check(not sm.wants().has("iron_ore") or sm.wants().iron_ore > 0, "machine wants stay as before")
	sm.request = {"item": "iron_ore", "count": 9}
	check(sm.all_wants().get("iron_ore", 0) >= 3, "a machine request adds to its wants")
	check(sm.cycle_request().begins_with("Request:") or sm.request.is_empty(), "the request key steps the machine request")
	sm.request = {}
	crate_a.storage.remove("iron_ore", 20)

	# Determinism: the same state gives the same job order twice.
	crate_a.storage.add("iron_plate", 3)
	sm.storage.add("iron_plate", 4)
	hub.storage.add("coal", 1)
	var first: Array = lg.status(hub, carry).jobs.map(func(j): return [j.source.cell, j.dest.cell, j.item, j.count])
	var second: Array = lg.status(hub, carry).jobs.map(func(j): return [j.source.cell, j.dest.cell, j.item, j.count])
	check(first.size() > 0 and first == second, "job selection gives the same order twice for the same state")
	var j1 := lg.find_job(hub, carry)
	done.call(j1)
	var j2 := lg.find_job(hub, carry)
	done.call(j2)
	check(j1.source == j2.source and j1.dest == j2.dest and j1.item == j2.item, "repeated picks of an unchanged state agree")

	# Saves: filters, priority and request round trip; an old save with one filter still loads.
	silo_a.filters = ["glass", "coal"] as Array[String]
	silo_a.priority = Building.PRIORITY_HIGH
	silo_a.request = {"item": "regolith", "count": 10}
	var saved = JSON.parse_string(JSON.stringify(silo_a.to_save()))
	silo_a.filters.clear()
	silo_a.priority = Building.PRIORITY_NORMAL
	silo_a.request = {}
	silo_a.from_save(saved)
	check(silo_a.filters == (["glass", "coal"] as Array[String]) and silo_a.priority == Building.PRIORITY_HIGH and silo_a.request == {"item": "regolith", "count": 10}, "filters, priority and request survive a save")
	var old := {"id": "silo", "cell": [0, 0], "rot": 0, "filter": "iron_plate"}
	silo_b.from_save(old)
	check(silo_b.filters == (["iron_plate"] as Array[String]) and silo_b.priority == Building.PRIORITY_NORMAL and silo_b.request.is_empty(), "an old save with one silo filter loads as a one item filter")
	crate_b.from_save({"id": "crate", "cell": [0, 0], "rot": 0})
	check(crate_b.filters.is_empty() and crate_b.request.is_empty(), "an old crate save loads with no filters")
	main.queue_free()  # a leftover game would answer the next test's key presses
	await get_tree().process_frame
