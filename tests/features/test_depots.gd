extends "res://tests/test_base.gd"
## Depots and haul trucks (#198): routes over roads, the truck's trip, the blocked alert, requests shared with drones,
## saving, removal and paste, and the co-op copy of a truck (test_mover_stream.gd drives one between two games).

const BLOCK := Vector2i(18, 7)  # open land every test works in
const FAR := 16  # cells from the first depot to the second
const ROW := 2  # line of the block the road is laid on, right under the depots
const GAP := 8  # column of the road cell that is taken out
const ROUTE_CELLS := 16  # from under the first depot's right column to under the second's left one
const STEP := 0.25  # game seconds a haul step takes
const CELLS_PER_SECOND := 4.0
const TRUCK_STACKS := 24
const MAX_TRIP := 60.0  # game seconds after which a delivery that has not come is not coming
const NOON := 12.0
const MIDNIGHT := 24.0
const TOLERANCE_PX := 0.01

var _elapsed_before := 0.0


func run() -> bool:
	_elapsed_before = GameClock.elapsed
	await _test_route()
	await _test_trip()
	await _test_blocked_alert()
	await _test_shared_request()
	await _test_save()
	await _test_remove_and_paste()
	await _test_mirror()
	GameClock.elapsed = _elapsed_before
	return true


func _test_route() -> void:
	print("Depots: route")
	var main := await _fresh_run()
	var world: World = main.world
	var at := _find_block(world, world.gen.spawn_cell, BLOCK.x, BLOCK.y)
	var a := world.place_building("depot", at) as Depot
	var b := world.place_building("depot", at + Vector2i(FAR, 0)) as Depot
	a.storage.add("iron_ore", 1)
	a.alt_interact(null)  # the filter key of #180
	var filtered := a.filters == (["iron_ore"] as Array[String]) and a.accepts_delivery("iron_ore") and not a.accepts_delivery("coal")
	_lay_road(world, at)
	world.roads.lift(at + Vector2i(GAP, ROW))
	world.haul.update(0.0)
	var gap_breaks := world.haul.partner_of(a) == null and world.haul.trucks().is_empty()
	world.roads.lay(at + Vector2i(GAP, ROW))
	world.haul.update(0.0)
	check(a.size == Vector2i(2, 2) and filtered and gap_breaks and world.haul.partner_of(a) == b and world.haul.partner_of(b) == a
		and world.haul.route_of(b).size() == ROUTE_CELLS and world.haul.trucks().size() == 1,
		"two 2x2 depots with the drones' filter list become a route over %d road cells; a gap in the road makes none" % world.haul.route_of(b).size())
	await _end(main)


func _test_trip() -> void:
	print("Depots: trip")
	var main := await _fresh_run()
	var world: World = main.world
	var ends := _route(world)
	var a := ends[0]
	var b := ends[1]
	b.filters = ["iron_ore"] as Array[String]
	var first := _haul_full_load(world, a, b)
	var second := _haul_full_load(world, a, b)
	var full := TRUCK_STACKS * Inventory.STACK_MAX
	var truck: Truck = world.haul.trucks()[0]
	a.storage.add("iron_ore", full)
	b.storage.clear()
	var two_stacks: Dictionary = world.logistics.find_load(a, b, 2)
	_drive_off(world, truck)
	var start := truck.global_position
	world.haul.update(1.0)
	var cells := truck.global_position.distance_to(start) / World.TILE
	_set_hour(MIDNIGHT)
	var evening := truck.global_position
	for i in 40:
		world.haul.update(STEP)
	var slept := truck.global_position == evening and not truck.moving
	_set_hour(NOON)
	world.haul.update(STEP)
	check(first.delivered == full and two_stacks == {"iron_ore": 2 * Inventory.STACK_MAX} and is_equal_approx(cells, CELLS_PER_SECOND)
		and slept and truck.global_position != evening and first.track.size() > ROUTE_CELLS and first == second,
		"a truck brings %d stacks at %.1f cells/s, stands still at night, and the same trip twice takes the same %d steps"
		% [first.delivered / Inventory.STACK_MAX, cells, first.track.size()])
	await _end(main)


func _test_blocked_alert() -> void:
	print("Depots: blocked route")
	var muted := GameSettings.muted_alerts.duplicate()
	GameSettings.muted_alerts.clear()
	var main := await _fresh_run()
	var world: World = main.world
	var ends := _route(world)
	var a := ends[0]
	var b := ends[1]
	b.filters = ["iron_ore"] as Array[String]
	a.storage.add("iron_ore", 10)
	var truck: Truck = world.haul.trucks()[0]
	_drive_off(world, truck)
	var board := Alerts.new()
	board.update(world, 0.0)
	var quiet := _blocked_alerts(board) == 0
	var gap := a.cell + Vector2i(GAP, ROW)
	world.roads.lift(gap)
	var waits_at := truck.global_position
	for i in 40:
		world.haul.update(STEP)
	board.update(world, 1.0)
	var raised := _blocked_alerts(board) == 1 and truck.global_position == waits_at and b.storage.count("iron_ore") == 0
	world.roads.lay(gap)
	world.place_building("crate", gap)  # a building on the road is in the way too
	board.update(world, 2.0)
	var built_over := _blocked_alerts(board) == 1
	world.remove_building(gap)
	board.update(world, 3.0)
	var cleared := _blocked_alerts(board) == 0
	_haul_until(world, func() -> bool: return b.storage.count("iron_ore") == 10)
	check(quiet and raised and built_over and cleared and b.storage.count("iron_ore") == 10,
		"a gap or a building on the road raises '%s' and holds the truck; fixing the road clears it and the load arrives" % Alerts.text_of("route_blocked", 1))
	GameSettings.muted_alerts.assign(muted)
	await _end(main)


## One request slot of #180 on the second depot, served by the truck, by a drone, and by both without doubling it.
func _test_shared_request() -> void:
	print("Depots: one request, truck or drone")
	var main := await _fresh_run()
	var world: World = main.world
	var ends := _route(world)
	var a := ends[0]
	var b := ends[1]
	var asked := 10
	b.request = {"item": "iron_ore", "count": asked}
	a.storage.add("iron_ore", 30)
	_haul_until(world, func() -> bool: return b.storage.count("iron_ore") > 0)
	var by_truck := b.storage.count("iron_ore")
	b.storage.clear()
	var hub := world.place_building("drone_hub", b.cell + Vector2i(0, ROW + 1)) as DroneHub
	var crate := world.place_building("crate", b.cell + Vector2i(1, ROW + 1))
	crate.storage.add("iron_ore", 30)
	var logistics := world.logistics
	var job := logistics.find_job(hub, Drone.CARRY)  # claims the request for a drone
	var by_drone: bool = job.get("dest") == b and job.get("count") == asked
	var truck_stays := logistics.find_load(a, b, TRUCK_STACKS).is_empty()
	logistics.release_source(job)
	logistics.release_dest(job)
	_drive_off(world, world.haul.trucks()[0])  # now the truck has the claim
	var drone_stays := logistics.find_job(hub, Drone.CARRY).is_empty()
	_haul_until(world, func() -> bool: return b.storage.count("iron_ore") > 0)
	b.storage.clear()
	b.request = {}
	var idle := logistics.find_load(a, b, TRUCK_STACKS).is_empty()
	b.priority = Building.PRIORITY_HIGH
	var by_priority: bool = logistics.find_load(a, b, TRUCK_STACKS) == {"iron_ore": a.storage.count("iron_ore")}
	check(by_truck == asked and by_drone and truck_stays and drone_stays and idle and by_priority,
		"a request for %d is met by the truck or by a drone, and what one brings the other leaves; a higher priority draws the rest" % asked)
	await _end(main)


func _test_save() -> void:
	print("Depots: saving")
	var main := await _fresh_run()
	var world: World = main.world
	var ends := _route(world)
	var cells: Array[Vector2i] = [ends[0].cell, ends[1].cell]
	ends[0].storage.add("iron_ore", 70)
	ends[1].filters = ["iron_ore"] as Array[String]
	_drive_off(world, world.haul.trucks()[0])
	world.haul.update(1.1)
	var before: Dictionary = (world.haul.trucks()[0] as Truck).to_save()
	var saved: Variant = JSON.parse_string(JSON.stringify(world.snapshot()))
	var fits := SnapshotShape.fits({"world": saved}, SnapshotShape.SAVE)
	world.haul.update(1.0)
	world.restore(saved)
	_set_hour(NOON)
	world.haul.update(0.0)
	var truck: Truck = world.haul.trucks()[0]
	var a := world.building_at(cells[0]) as Depot
	var b := world.building_at(cells[1]) as Depot
	var same_place := truck.global_position.distance_to(Vector2(before.x, before.y)) < TOLERANCE_PX
	var same_state: bool = truck.cargo_counts() == {"iron_ore": 70} and truck.target == before.target and not truck.parked
	var linked := world.haul.partner_of(a) == b and world.haul.trucks().size() == 1
	_haul_until(world, func() -> bool: return b.storage.count("iron_ore") > 0)
	var arrives := b.storage.count("iron_ore") == 70
	(saved as Dictionary).erase("trucks")  # a save from before trucks
	world.restore(saved)
	world.haul.update(0.0)
	check(fits and same_place and same_state and linked and arrives and world.haul.trucks().size() == 1,
		"a save keeps the depots' route, and the truck's place on the road and its load, which then arrives")
	await _end(main)


## Removing a depot asks first (#743), loses no cargo and can be undone; a copied depot pastes as a plain one (#760).
func _test_remove_and_paste() -> void:
	print("Depots: remove question, undo and paste")
	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var ends := _route(world)
	var a := ends[0]
	var cell := a.cell
	p.global_position = world.center_of(cell + Vector2i(4, ROW + 2))
	a.storage.add("iron_ore", 20)
	ends[1].filters = ["iron_ore"] as Array[String]
	_drive_off(world, world.haul.trucks()[0])
	var asked_before := GameSettings.confirm_remove
	GameSettings.confirm_remove = true
	var ore_before := _ore_in_world(world)
	p.request_removal(cell)
	var asked := world.building_at(cell) == a and p.removal_cell == cell and p.removal.asked_name() == "Depot"
	p.removal.confirm()
	world.haul.update(0.0)
	var gone := world.building_at(cell) == null and world.haul.trucks().is_empty() and ends[1].partner == Depot.NO_PARTNER
	var kept := _ore_in_world(world) == ore_before
	p.undo_last()
	world.haul.update(0.0)
	var back := world.building_at(cell) as Depot
	var restored := back != null and world.haul.partner_of(back) == ends[1] and world.haul.trucks().size() == 1 and _ore_in_world(world) == ore_before
	GameSettings.confirm_remove = asked_before
	check(asked and gone and kept and restored, "removing a depot asks first, puts the truck's load in storage, and undo brings the route back")
	for item: String in Buildings.def("depot").cost:
		world.note_item(item)
		p.inventory.add(item, Buildings.def("depot").cost[item])
	var copied: Array[Dictionary] = Blueprint.sanitize(Blueprint.copy(world, Rect2i(cell, Vector2i.ONE)).pieces)
	var to := cell + Vector2i(8, ROW + 1)
	p.paste_for_client(copied, to)
	world.haul.update(0.0)
	var pasted := world.building_at(to) as Depot
	check(copied.size() == 1 and pasted != null and pasted.partner == Depot.NO_PARTNER and world.haul.partner_of(back) == ends[1],
		"a copied depot pastes as a depot of its own and leaves the route alone")
	await _end(main)


## A co-op client's truck is made from the roster, before its depot is here, and goes when the host drops it.
func _test_mirror() -> void:
	print("Depots: co-op copy")
	var main := await _fresh_run()
	var world: World = main.world
	var home := world.gen.spawn_cell + Vector2i(3, 3)
	var copy := world.haul.mirror_truck(home)
	var once := world.haul.mirror_truck(home) == copy and HaulRoutes.home_of(copy) == home
	world.haul.drop_unlisted({copy.get_instance_id(): true})
	var stays := world.haul.trucks() == [copy]
	world.haul.drop_unlisted({})
	check(once and stays and world.haul.trucks().is_empty(), "a client has one copy per host truck and drops it with the host's")
	await _end(main)


## Two depots joined by a road at noon, the first with the home end: [home, away].
func _route(world: World) -> Array[Depot]:
	_set_hour(NOON)
	var at := _find_block(world, world.gen.spawn_cell, BLOCK.x, BLOCK.y)
	var out: Array[Depot] = [world.place_building("depot", at) as Depot, world.place_building("depot", at + Vector2i(FAR, 0)) as Depot]
	_lay_road(world, at)
	world.haul.update(0.0)
	return out


func _lay_road(world: World, at: Vector2i) -> void:
	for x in BLOCK.x:
		world.roads.lay(at + Vector2i(x, ROW))


## Steps the trucks until `done`; false when MAX_TRIP passed first.
func _haul_until(world: World, done: Callable) -> bool:
	for i in int(MAX_TRIP / STEP):
		if done.call():
			return true
		world.haul.update(STEP)
	return done.call()


## Steps until `truck` is on the road with a load.
func _drive_off(world: World, truck: Truck) -> void:
	_haul_until(world, func() -> bool: return truck.loaded and not truck.parked)


## Hauls a full depot of ore from `a` to `b` and drives back: {delivered, track: the truck's place at every step}.
func _haul_full_load(world: World, a: Depot, b: Depot) -> Dictionary:
	a.storage.clear()
	b.storage.clear()
	a.storage.add("iron_ore", TRUCK_STACKS * Inventory.STACK_MAX)
	var truck: Truck = world.haul.trucks()[0]
	var track: Array[Vector2] = []
	_haul_until(world, func() -> bool:
		track.append(truck.global_position)
		return b.storage.count("iron_ore") > 0)
	var delivered := b.storage.count("iron_ore")
	b.storage.clear()
	a.storage.add("coal", 1)  # nothing for `b`: only a request brings the truck home
	b.storage.add("coal", 1)
	a.request = {"item": "coal", "count": 2}
	_haul_until(world, func() -> bool: return a.storage.count("coal") == 2)
	a.request = {}
	a.storage.clear()
	truck.wait = Truck.DWELL
	return {"delivered": delivered, "track": track}


func _blocked_alerts(board: Alerts) -> int:
	return board.hits.filter(func(hit: Dictionary) -> bool: return hit.id == "route_blocked").size()


func _ore_in_world(world: World) -> int:
	var total := 0
	for b: Building in world.buildings.values():
		if b.storage != null:
			total += b.storage.count("iron_ore")
	for truck: Truck in world.haul.trucks():
		total += int(truck.cargo_counts().get("iron_ore", 0))
	for drop: Pickup in get_tree().get_nodes_in_group("pickups"):
		if not drop.is_queued_for_deletion() and drop.world == world and drop.item_id == "iron_ore":
			total += 1
	return total


## Sets today's clock to `hour`.
func _set_hour(hour: float) -> void:
	GameClock.elapsed = GameClock.DAY_LENGTH * (hour / 24.0 - GameClock.START_TIME)


func _end(main: Node) -> void:
	main.queue_free()
	await get_tree().process_frame
