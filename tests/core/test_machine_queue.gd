extends "res://tests/test_base.gd"
## The machine queue (#838): one load for every queued recipe, from nonstop to a queue, and clearing it.

const IRON := "iron_ore"
const COPPER := "copper_ore"
const PLATE := "iron_plate"
const WIRE := "copper_wire"
const BATCHES := 20
const BATCH_SECONDS := 3.0  # of plates and of wire

var _main: Node
var _world: World
var _player: Player


func run() -> bool:
	print("Machine queue")
	_main = await _fresh_run()
	_world = _main.world
	_player = _main.get_node("Logic/Objects/Player1")
	_world.power.ratio = 1.0
	_test_queue_counts()
	_test_load_for_the_queue()
	_test_nonstop_to_queue()
	_test_queue_done_and_saves()
	_test_load_by_hand()
	_test_clear()
	_test_removal()
	_test_contents_come_back()
	_test_drones_supply_the_queue()
	await _free_run(_main)
	return true


## An empty smelter that makes plates nonstop, and a player with an empty bag.
func _smelter() -> Machine:
	_player.inventory.clear()
	return _place("smelter") as Machine


func _place(id: String) -> Building:
	return _world.place_building(id, _spot_near(_world, id, _world.find_building("crash_pod").cell))


## The queue as "recipe left/count" per entry.
func _queue_of(m: Machine) -> Array:
	return m.queue.map(func(e: Dictionary) -> String: return "%s %d/%d" % [e.recipe, int(e.count) - int(e.done), e.count])


func _run_batches(m: Machine, count: int) -> void:
	for _i in count:
		m._tick(BATCH_SECONDS)


func _test_queue_counts() -> void:
	var m := _smelter()
	m.queue_recipe(PLATE, 5)
	m.queue_recipe(WIRE, 5)
	m.inputs = {IRON: 5}
	m._tick(BATCH_SECONDS * 1.5)
	var progress := m.progress
	m.queue_recipe(PLATE, 10)
	var raised := _queue_of(m)
	check(raised == ["iron_plate 14/15", "copper_wire 5/5"] and progress > 0.0 and m.progress == progress,
		"queueing a recipe that is already in the queue raises its count and leaves the running batch alone (%s)" % [raised])
	m.queue_recipe(PLATE, 99)
	var full := _queue_of(m)
	m._tick(BATCH_SECONDS)
	m.queue_recipe(PLATE, 1)
	check(full == ["iron_plate 99/99", "copper_wire 5/5"] and _queue_of(m)[0] == "iron_plate 99/99",
		"a count goes up to 99 batches still to make, also when some are done (%s)" % [full])


func _test_load_for_the_queue() -> void:
	var m := _smelter()
	var nonstop := m.input_cap(IRON) == Machine.INPUT_CAP_MIN and not m.accepts_delivery(COPPER) and m.wants() == {IRON: 10}
	m.queue_recipe(PLATE, BATCHES)
	m.queue_recipe(WIRE, BATCHES)
	var wanted := m.wants()
	var accepts := m.accepts_delivery(IRON) and m.accepts_delivery(COPPER) and not m.accepts_delivery("salt")
	_player.inventory.add(IRON, BATCHES + 5)
	_player.inventory.add(COPPER, BATCHES + 5)
	var said := m.load_interact(_player)
	var loaded := m.inputs.duplicate()
	check(nonstop and wanted == {IRON: BATCHES, COPPER: BATCHES} and accepts and loaded == {IRON: BATCHES, COPPER: BATCHES}
		and _player.inventory.count(IRON) == 5 and _player.inventory.count(COPPER) == 5 and m.wants().is_empty() and not m.accepts_delivery(COPPER),
		"with 20 plates and 20 wire queued one load takes 20 iron ore and 20 copper ore (%s)" % said)
	_run_batches(m, BATCHES * 2)
	check(m.storage.count(PLATE) == BATCHES and m.storage.count(WIRE) == BATCHES * 2 and m.queue.is_empty() and m.status() == "Queue done",
		"the machine makes both without another visit: %d plates and %d wire" % [m.storage.count(PLATE), m.storage.count(WIRE)])

	m = _smelter()
	m.queue_recipe("glass", 1)
	m.inputs = {"regolith": 1, "salt": 1}
	check(m.wants() == {"regolith": 1}, "a last batch that is half loaded still asks for the rest (%s)" % m.wants())

	m = _smelter()
	m.queue_recipe("aluminium", 3)
	m.queue_recipe("titanium_bar", 4)
	check(m.input_caps() == {"bauxite": 6, "coal": 7, "titanium_ore": 8},
		"a material that two queued recipes use is loaded for both (%s)" % m.input_caps())


func _test_nonstop_to_queue() -> void:
	var m := _smelter()
	m.inputs = {IRON: 4}
	m._tick(BATCH_SECONDS * 0.5)
	var progress := m.progress
	m.queue_recipe(WIRE, 10)
	var first := _queue_of(m)
	var kept := m.recipe == PLATE and progress > 0.0 and m.progress == progress
	var others := m.queue_recipe("glass", 1) and not m.queue_recipe("gold_bar", 1) and m.queue.size() == Machine.MAX_QUEUE
	m.inputs[COPPER] = 1
	_run_batches(m, 5)
	check(first == ["iron_plate 4/4", "copper_wire 10/10"] and kept and m.storage.count(PLATE) == 4 and m.recipe == WIRE and m.storage.count(WIRE) == 2,
		"a nonstop machine first finishes its 4 loaded batches, then goes on with the queue (%s)" % [first])
	check(others, "the loaded batches take one of the 3 places, so two more recipes fit and a fourth is refused")

	m = _smelter()
	m.queue_recipe(WIRE, 10)
	var empty := _queue_of(m)
	var switched := m.recipe
	m = _smelter()
	m.set_recipe("glass")
	m.inputs = {"regolith": 5}
	m.queue_recipe(WIRE, 10)
	check(empty == ["copper_wire 10/10"] and switched == WIRE and _queue_of(m) == empty and m.recipe == WIRE and m.inputs == {"regolith": 5},
		"without a whole batch loaded it switches at once and keeps what is in it")


func _test_queue_done_and_saves() -> void:
	var m := _smelter()
	m.inputs = {IRON: 3}
	m.queue_recipe(PLATE, 1)
	m.queue_recipe(WIRE, 2)
	m.inputs[COPPER] = 1
	m._tick(BATCH_SECONDS)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(m.to_save()))
	var copy := _smelter()
	copy.from_save(saved)
	check(_queue_of(copy) == ["copper_wire 2/2"] and copy.inputs == {IRON: 2, COPPER: 1} and copy.wants() == {COPPER: 1},
		"a save keeps the queue with the materials of every recipe (%s)" % copy.inputs)
	copy.inputs[COPPER] = 2
	_run_batches(copy, 5)
	var stopped := copy.status() == "Queue done" and not copy.working() and copy.storage.count(WIRE) == 4 and copy.storage.count(PLATE) == 1
	copy.queue_recipe(PLATE, 1)
	check(stopped and _queue_of(copy) == ["iron_plate 1/1"] and copy.working(),
		"the machine stops when the queue is done, and a stopped machine starts on a new queue at once")


## A load by hand puts the ore to work or says why not, in every state of the smelter (#1261).
func _test_load_by_hand() -> void:
	var made := []
	for from_bag: bool in [false, true]:
		var m := _smelter()
		m.queue_recipe(PLATE, 1)
		m.inputs = {IRON: 1}
		_run_batches(m, 1)
		_player.inventory.add(IRON, 4)
		if from_bag:
			MachineScreen.load_stack(_player, m, 0)
		else:
			m.load_interact(_player)
		_run_batches(m, 4)
		made.append(m.storage.count(PLATE))
	check(made == [5, 5], "a smelter whose queue is done smelts what the load key or a bag stack puts in (%s plates)" % [made])

	var said := {}
	var lost: Array[String] = []
	for state: String in ["empty", "full", "wire recipe", "glass queued", "no power", "queue done and full"]:
		var m := _smelter()
		match state:
			"full":
				m.inputs = {IRON: 10}
			"wire recipe":
				m.set_recipe(WIRE)
			"glass queued":
				m.queue_recipe("glass", 1)
			"no power":
				_world.power.ratio = 0.0
			"queue done and full":
				m.queue_recipe(PLATE, 1)
				m.inputs = {IRON: 1}
				_run_batches(m, 1)
				m.inputs = {IRON: 10}
		_player.inventory.add(IRON, 20)
		var total := 20 + int(m.inputs.get(IRON, 0))
		said[state] = m.load_interact(_player)
		if _player.inventory.count(IRON) + int(m.inputs.get(IRON, 0)) != total:
			lost.append(state)
		_world.power.ratio = 1.0
	var expected := {"empty": "Loaded 10 Iron ore", "full": "Everything is loaded", "wire recipe": "No copper ore in your bag or crates",
		"glass queued": "No rock in your bag or crates", "no power": "Loaded 10 Iron ore",
		"queue done and full": "The queue is done. Queue more to go on"}
	check(said == expected and lost.is_empty(), "the load key loads or says why not, and no ore is lost or doubled (%s, %s)" % [said, lost])


func _test_clear() -> void:
	var m := _smelter()
	m.queue_recipe(PLATE, 2)
	m.queue_recipe(WIRE, 5)
	m.inputs = {IRON: 6, COPPER: 5}
	m._tick(BATCH_SECONDS * 0.5)
	var progress := m.progress
	var guest := _join_friend(_main)
	MachineScreen.clear_queue(guest, m)
	var back := guest.inventory.count(COPPER) == 5 and guest.inventory.count(IRON) == 0 and _player.inventory.count(COPPER) == 0
	var kept := m.queue.is_empty() and m.recipe == PLATE and m.inputs == {IRON: 6} and progress > 0.0 and m.progress == progress
	_run_batches(m, 6)
	check(back and kept and m.storage.count(PLATE) == 6 and m.status() == "No input",
		"clear goes on with the current recipe without a limit, and the other materials go to the bag of who pressed it")

	m = _smelter()
	m.queue_recipe(PLATE, 1)
	m.queue_recipe(WIRE, 60)
	m.inputs = {IRON: 1, COPPER: 60}
	for i in range(1, _player.inventory.slots.size()):
		_player.inventory.slots[i] = {"id": "wood", "count": Inventory.STACK_MAX}
	m.cancel_queue(_player)
	check(_player.inventory.count(COPPER) == Inventory.STACK_MAX and m.inputs == {IRON: 1, COPPER: 10},
		"what does not fit in the bag stays in the machine (%s)" % m.inputs)


func _test_removal() -> void:
	var m := _smelter()
	m.queue_recipe(PLATE, BATCHES)
	m.queue_recipe(WIRE, BATCHES)
	m.inputs = {IRON: BATCHES, COPPER: BATCHES}
	var cell := m.cell
	_player.demolish_at(cell)
	var gone := _world.building_at(cell) == null
	_player.undo_last()
	var again := _world.building_at(cell) as Machine
	check(gone and again != null and again.inputs == {IRON: BATCHES, COPPER: BATCHES} and _queue_of(again) == ["iron_plate 20/20", "copper_wire 20/20"],
		"undoing the removal of a machine brings back its queue and the materials of every recipe")


## A smelter with 20 iron ore, 20 copper ore, 12 iron plates and an amber crystal in it (#1133).
func _full_smelter() -> Machine:
	var m := _smelter()
	m.queue_recipe(PLATE, BATCHES)
	m.queue_recipe(WIRE, BATCHES)
	m.inputs = {IRON: BATCHES, COPPER: BATCHES}
	m.storage.add(PLATE, 12)
	m.crystal = Items.CRYSTAL_AMBER
	return m


## Whether `bag` holds exactly `items`, item -> count.
func _bag_is(bag: Inventory, items: Dictionary) -> bool:
	var held := {}
	for stack in bag.stacks():
		if stack != null:
			held[stack.id] = int(held.get(stack.id, 0)) + int(stack.count)
	return held == items


func _test_contents_come_back() -> void:
	var said: Array[String] = []
	var hear := func(text: String) -> void: said.append(text)
	_player.message.connect(hear)
	var held := {IRON: BATCHES, COPPER: BATCHES, PLATE: 12, Items.CRYSTAL_AMBER: 1}
	var expected := held.duplicate()
	var cost := Buildings.cost_of("smelter")
	for item: String in cost:
		expected[item] = int(expected.get(item, 0)) + int(cost[item])

	var m := _full_smelter()
	var cell := m.cell
	_player.demolish_at(cell)
	var all_back: bool = _bag_is(_player.inventory, expected) and said.back() == "Removed Smelter"
	var bag := _player.inventory
	m = _full_smelter()
	for i in bag.slots.size():
		bag.slots[i] = {"id": "wood", "count": Inventory.STACK_MAX}
	_player.demolish_at(m.cell)
	check(all_back and said.back() == "Removed Smelter (some items lost, inventory full)",
		"removing a machine puts its materials, items and crystal in the bag with the refund, and says when some are lost (%s)" % said.back())

	m = _full_smelter()
	cell = m.cell
	var queued := _queue_of(m)
	_player.demolish_at(cell)
	_player.inventory.remove(COPPER, 1)
	var refused: bool = not _player.undo_last() and said.back() == "Can't undo: Need 1 more %s" % Items.item_name(COPPER) \
		and _world.building_at(cell) == null and _player.inventory.count(IRON) == int(expected[IRON])
	_player.inventory.add(COPPER, 1)
	var undone := _player.undo_last()
	var again := _world.building_at(cell) as Machine
	check(refused and undone and again != null and again.held_items() == held and again.crystal == Items.CRYSTAL_AMBER
		and _queue_of(again) == queued and _bag_is(_player.inventory, {}),
		"undoing a removal restores contents and queue and takes them out of the bag, and is refused when some are gone (%s)" % said.back())

	_player.inventory.clear()
	for item: String in cost:
		_player.inventory.add(item, cost[item])
	_player.start_placing("smelter")
	_player.cursor_cell = _spot_near(_world, "smelter", _world.find_building("crash_pod").cell)
	cell = _player.ghost_anchor()
	_player.place_here()
	m = _world.building_at(cell) as Machine
	m.inputs = {IRON: BATCHES, COPPER: BATCHES}
	m.storage.add(PLATE, 12)
	m.crystal = Items.CRYSTAL_AMBER
	undone = _player.undo_last()
	_player.close_build()
	check(undone and _world.building_at(cell) == null and _bag_is(_player.inventory, expected),
		"undoing the placement of a machine returns its loaded materials, its items and its crystal")
	_player.message.disconnect(hear)

	_player.inventory.clear()
	var guest := _join_friend(_main)
	guest.inventory.clear()
	m = _full_smelter()
	guest.demolish_at(m.cell)
	check(_bag_is(guest.inventory, expected) and _bag_is(_player.inventory, {}),
		"in co-op the contents go to the bag of who asked for the removal")


func _test_drones_supply_the_queue() -> void:
	for b: Building in _world.buildings.values():
		if b is Machine:
			_world.remove_building(b.cell)
	var m := _smelter()
	m.queue_recipe(PLATE, BATCHES)
	m.queue_recipe(WIRE, BATCHES)
	var silo := _place("silo")
	silo.storage.add(IRON, BATCHES * 2)
	silo.storage.add(COPPER, BATCHES * 2)
	var brought := []
	for id: String in ["drone_hub", "drone_hub_mk2"]:
		var hub := _place(id) as DroneHub
		var jobs: Array[Dictionary] = []
		while true:
			var job := _world.logistics.find_job(hub, hub.carry())
			if job.is_empty():
				break
			jobs.append(job)
		var total := {}
		for job in jobs:
			if job.dest == m:
				total[job.item] = int(total.get(job.item, 0)) + int(job.count)
			_world.logistics.release_source(job)
			_world.logistics.release_dest(job)
		brought.append(total)
		_world.remove_building(hub.cell)
	check(brought == [{IRON: BATCHES, COPPER: BATCHES}, {IRON: BATCHES, COPPER: BATCHES}],
		"drones of both hubs bring the materials of the whole queue and no more (%s)" % [brought])
