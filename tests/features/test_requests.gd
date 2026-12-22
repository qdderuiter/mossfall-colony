extends "res://tests/features/test_mover_stream.gd"
## Client requests (#595): this process hosts and tests/net_client.gd uses its panels and keys. What that does is
## checked in the host's run, and on the client where it shows the answer.

const GUEST := 2  # the client's slot
const UNPAID := "smelter"  # the building the client can't pay for, and later can
const LAST_ITEM := "glass"
const NEW_NAME := "Zephyr"
const COLONY_NAME := "Cobalt"
const HAND_GEAR := "boots_1"
const ANSWER_MS := 5000  # a request and its answer take a few frames
const KEPT: Array[String] = ["players", "goals", "daily", "letters", "colony", "seen", "identity"]  # what a cheat must leave alone


## Lets the host's player act in the same call, so in the same tick, as the client's next request.
class RacingRequests extends Requests:
	var rival := Callable()
	var rival_first := false

	func _perform(player: Player, act: int, args: Array) -> void:
		var racing := rival
		rival = Callable()
		if racing.is_valid() and rival_first:
			racing.call()
		super(player, act, args)
		if racing.is_valid() and not rival_first:
			racing.call()


func _run_tests() -> bool:
	await _test_requests()
	return true


func _test_requests() -> void:
	var main := await _colony_run()
	var world: World = main.world
	var session := NetSession.of(get_tree())
	var requests := RacingRequests.new()
	session.requests.free()
	session.requests = requests
	session.add_child(requests)
	var joined := session.host_run(main, 0, LOOPBACK) == OK and not (await _client([])).is_empty()
	check(joined, "a client joins the colony")
	if not joined:
		await _end_run(main)
		return
	var crate := _place_crate_between(world, main.coop.player(1), main.coop.player(GUEST))
	GameClock.set_speed_index(1)
	await _second()

	await _test_last_item(main, crate, requests)
	await _test_unpaid(main)
	await _test_paid(main, crate)
	await _test_cheats(main)
	GameClock.set_speed_index(0)  # nobody hauls anything while the panels are compared
	await _test_panels(main, crate)
	await _end_run(main)
	session.free()  # the next test gets a session with the real requests


## A seed 42 run at ten in the morning with two habitats, one settler, a visitor, a done task and a parcel in the mailbox.
func _colony_run() -> Node:
	var main := await _fresh_run()
	var world: World = main.world
	for item: String in Items.ITEMS:
		world.note_item(item)
	world.colony.set_auto_jobs(false)
	var pod := world.find_building("crash_pod")
	for i in 2:
		var home: Habitat = world.place_building("habitat", _spot_near(world, "habitat", pod.cell))
		home.pantry = PANTRY
		if i == 0:
			world.colony.spawn_settler(home)
	GameClock.elapsed = GameClock.DAY_LENGTH * (START_HOUR / 24.0 - GameClock.START_TIME)
	GameClock.sync_day()
	world.colony._next_arrival_day = GameClock.day_number()
	world.colony.arrive()
	world.daily.tasks[0].progress = world.daily.tasks[0].count
	return main


## A crate near the pod with the host's player on its right and the guest on its left, both facing it.
func _place_crate_between(world: World, host: Player, guest: Player) -> Building:
	var pod := world.find_building("crash_pod")
	var taken: Array[Vector2i] = []
	var at := _free_cell_near(world, pod.cell, taken)
	while not (world.colony.is_open(at + Vector2i.LEFT) and world.colony.is_open(at + Vector2i.RIGHT)):
		taken.append(at)
		at = _free_cell_near(world, pod.cell, taken)
	_stand(world, host, at + Vector2i.RIGHT, Vector2.LEFT)
	_stand(world, guest, at + Vector2i.LEFT, Vector2.RIGHT)
	return world.place_building("crate", at)


func _stand(world: World, player: Player, cell: Vector2i, facing: Vector2) -> void:
	player.global_position = world.center_of(cell)
	player.facing = facing


func _second() -> void:
	for i in FPS:
		await _frame()


## Waits until `done`, at most ANSWER_MS of real time; returns whether it got there.
func _soon(done: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + ANSWER_MS
	while not done.call() and Time.get_ticks_msec() < deadline:
		await _frame()
	return done.call()


## The last thing the client's player was told.
func _last_told() -> String:
	var told: Array = (await _ask("sections")).get("told", [])
	return str(told.back()) if not told.is_empty() else ""


func _on(cell: Vector2i) -> String:
	return " %d %d" % [cell.x, cell.y]


func _test_last_item(main: Node, crate: Building, requests: RacingRequests) -> void:
	var host: Player = main.coop.player(1)
	var guest: Player = main.coop.player(GUEST)
	var held: Array = []  # per round: [host, guest, crate, guest's bag as the client shows it]
	for host_first: bool in [true, false]:
		host.inventory.remove(LAST_ITEM, 1)
		guest.inventory.remove(LAST_ITEM, 1)
		crate.storage.add(LAST_ITEM, 1)
		await _second()
		requests.rival_first = host_first
		requests.rival = func() -> void: host.press_on(crate, "use")
		await _ask("do press use" + _on(crate.cell))
		await _soon(func() -> bool: return not requests.rival.is_valid())
		await _second()
		var shown: Array = (await _ask("sections")).get("players", {}).get(GUEST, {}).get("inventory", [])
		held.append([host.inventory.count(LAST_ITEM), guest.inventory.count(LAST_ITEM), crate.storage.count(LAST_ITEM), shown == guest.inventory.to_save()])
	check(held == [[1, 0, 0, true], [0, 1, 0, true]],
		"two players taking the last item from one crate in the same tick end with exactly one between them, whoever is first %s" % [held])
	host.inventory.clear()
	guest.inventory.clear()


func _test_unpaid(main: Node) -> void:
	var world: World = main.world
	var guest: Player = main.coop.player(GUEST)
	var cost: Dictionary = Buildings.def(UNPAID).cost
	var item: String = cost.keys()[0]
	guest.inventory.add(item, int(cost[item]) - 1)
	var spot := _spot_near(world, UNPAID, world.cell_of(guest.global_position))
	await _ask("do pretend " + UNPAID)  # the client's own copy of the bag says it can pay
	guest.start_placing(UNPAID)
	guest.cursor_cell = spot
	var expected := guest.ghost_error()
	guest.close_build()
	var before := [world.buildings.size(), _stock_of(main)]
	await _ask("do place %s%s" % [UNPAID, _on(spot)])
	await _second()
	var told := await _last_told()
	check(expected.begins_with("Need ") and told == expected and before == [world.buildings.size(), _stock_of(main)],
		"placing what the client can't pay for is refused with the text of ghost_error() and nothing is spent (\"%s\")" % told)


## Every bag and every storage.
func _stock_of(main: Node) -> Array:
	var out: Array = main.coop.players().map(func(p: Player) -> Array: return p.inventory.to_save())
	for b: Building in main.world.buildings.values():
		if b.storage != null:
			out.append(b.storage.to_save())
	return out


func _test_paid(main: Node, crate: Building) -> void:
	var world: World = main.world
	var guest: Player = main.coop.player(GUEST)
	guest.inventory.clear()
	for item: String in Buildings.def(UNPAID).cost:
		guest.inventory.add(item, Buildings.def(UNPAID).cost[item])
	var spot := _spot_near(world, UNPAID, world.cell_of(guest.global_position))
	await _ask("do place %s%s" % [UNPAID, _on(spot)])
	var built := await _soon(func() -> bool: return world.building_at(spot) is Machine)
	var emptied := guest.inventory.slots.all(func(s: Variant) -> bool: return s == null)
	await _second()  # so the client has the building too
	var chose := false
	if built:
		var machine := world.building_at(spot) as Machine
		var recipe: String = machine.available_recipes().filter(func(id: String) -> bool: return id != machine.recipe)[0]
		var by_crate := guest.global_position
		var beside: Vector2i = machine.cells().map(func(c: Vector2i) -> Vector2i: return c + Vector2i.LEFT)[0]
		_stand(world, guest, beside, Vector2.RIGHT)
		await _ask("do recipe %s%s" % [recipe, _on(spot)])
		chose = await _soon(func() -> bool: return machine.recipe == recipe)
		guest.global_position = by_crate
	guest.inventory.add("regolith", 3)
	await _ask("do press load" + _on(crate.cell))
	var stored := await _soon(func() -> bool: return crate.storage.count("regolith") == 3 and guest.inventory.count("regolith") == 0)
	await _ask("do press use" + _on(crate.cell))
	var took := await _soon(func() -> bool: return crate.storage.count("regolith") == 0 and guest.inventory.count("regolith") == 3)
	check(built and emptied and chose and stored and took,
		"the client builds what it can pay for, picks its recipe and trades with a crate (built %s, paid %s, recipe %s, stored %s, took %s)"
		% [built, emptied, chose, stored, took])


func _test_cheats(main: Node) -> void:
	var world: World = main.world
	var far := world.place_building("silo", _spot_far(world, main.coop.player(GUEST)))
	far.storage.add("circuit", 5)
	(main.coop.player(1) as Player).inventory.slots[3] = {"id": "wood", "count": 1}  # sorting would move it
	await _second()
	var before := [NET_CLIENT.Built.of(world), NET_CLIENT.Sections.of(main)]
	await _ask("do cheat" + _on(far.cell))
	await _second()
	var after := [NET_CLIENT.Built.of(world), NET_CLIENT.Sections.of(main)]
	var changed := KEPT.filter(func(key: String) -> bool: return before[1][key] != after[1][key])
	var told: Array = (await _ask("sections")).get("told", [])
	check(before[0] == after[0] and changed.is_empty() and told.has(Requests.NOT_YOURS) and told.has(Requests.TOO_FAR),
		"another player's slot, unknown acts, wrong arguments, free or far buildings and storages out of reach change nothing (changed: %s)" % [changed])


## Where a silo fits out of `player`'s reach.
func _spot_far(world: World, player: Player) -> Vector2i:
	return _spot_near(world, "silo", world.cell_of(player.global_position) + Vector2i(6, 6))


## Every row of "UI that writes to the world directly" in docs/plan-online-coop.md, one after the other.
func _test_panels(main: Node, crate: Building) -> void:
	var world: World = main.world
	var colony := world.colony
	var guest: Player = main.coop.player(GUEST)
	var settler: Settler = colony.settlers[0]
	var visitor := colony.visitor
	var gift: String = world.letters.delivered[0]
	guest.inventory.clear()
	guest.inventory.slots[1] = {"id": "wood", "count": 5}
	guest.inventory.slots[2] = {"id": HAND_GEAR, "count": 1}
	guest.recent_buildings.assign(["drill", "crate"])
	crate.storage.clear()
	colony.set_auto_jobs(false)
	colony._ask_at = GameClock.elapsed + 1.0  # about to ask again, but the clock stands still
	await _second()
	var missing: Array[String] = []
	var writes := {  # what the client does -> how the host's run shows it
		"wait_visitor": func() -> bool: return colony._ask_at > GameClock.elapsed + 1.0 and colony.visitor == visitor,
		"accept_visitor": func() -> bool: return colony.visitor == null and colony.settlers.has(visitor),
		"auto_jobs on": func() -> bool: return colony.auto_jobs,
		"auto_jobs off": func() -> bool: return not colony.auto_jobs,
		"job prospector": func() -> bool: return settler.job_id == "prospector",
		"job hauler": func() -> bool: return settler.job_id == "hauler",
		"route_from" + _on(crate.cell): func() -> bool: return settler.haul_from == crate.cell,
		"route_to" + _on(crate.cell): func() -> bool: return settler.haul_to == crate.cell,
		"rename_settler " + NEW_NAME: func() -> bool: return settler.settler_name == NEW_NAME,
		"move_stack 1": func() -> bool: return crate.storage.count("wood") == 3 and guest.inventory.count("wood") == 2,  # half, rounded up
		"sort_bag": func() -> bool: return guest.inventory.slots[0] != null,
		"claim_task 0": func() -> bool: return world.daily.tasks[0].claimed,
		"claim_gift " + gift: func() -> bool: return world.letters.is_gift_claimed(gift),
		"identity %s 4 2" % COLONY_NAME: func() -> bool: return world.colony_identity() == {"name": COLONY_NAME, "emblem": 4, "palette": 2},
	}
	for what: String in writes:
		await _ask("do " + what)
		if not await _soon(writes[what]):
			missing.append(what)
		await _second()  # the client shows it before the next one
	var gear_slot := guest.inventory.slots.find_custom(func(s: Variant) -> bool: return s != null and s.id == HAND_GEAR)
	await _ask("do equip %d" % gear_slot)
	if not await _soon(func() -> bool: return guest.gear.boots == 1 and guest.inventory.count(HAND_GEAR) == 0):
		missing.append("equip")
	await _ask("do hotbar 0")
	await _second()
	var theirs := await _ask("sections")
	var mine := NET_CLIENT.Sections.of(main)
	if theirs.get("placing") != guest.recent_buildings[0]:
		missing.append("hotbar")
	var differs := KEPT.filter(func(key: String) -> bool: return theirs.get(key) != mine[key])
	var log := _client_log()
	var clean := log.contains("World seed") and not log.contains("SCRIPT ERROR")
	check(missing.is_empty() and differs.is_empty() and clean,
		"every direct UI write in the plan reaches the host as a request from the client and shows on both sides (missing: %s, differs: %s)" % [missing, differs])


func _client_log() -> String:
	return FileAccess.get_file_as_string(ProjectSettings.globalize_path(CLIENT_DIR).path_join("client.log"))
