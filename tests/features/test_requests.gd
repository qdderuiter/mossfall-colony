extends "res://tests/features/test_mover_stream.gd"
## Client requests (#595, #667): this process hosts and tests/net_client.gd uses its panels and keys. What that does is
## checked in the host's run, and on the client where it shows the answer.

const GUEST := 2  # the client's slot
const UNPAID := "smelter"  # the building the client can't pay for, and later can
const LAST_ITEM := "glass"
const NEW_NAME := "Zephyr"
const COLONY_NAME := "Cobalt"
const HAND_GEAR := "boots_1"
const ANSWER_MS := 5000  # a request and its answer take a few frames
const FIELD := Vector2i(9, 6)  # open ground in cells, clear of the pod, for the guest's own keys
const WALK_FRAMES := 60
const SAME_SPOT_PX := 1.0
const HIT_SLACK := 0.05  # game seconds: a hit lands on a frame
const TAP_FRAMES := 20  # host frames in which a tap of a key on the client is over
const SWATCH := "e85d4a"  # coral, the first of ModelLoader.PAINT_PALETTE
const KEPT: Array[String] = ["players", "goals", "daily", "letters", "colony", "seen", "identity"]  # what a cheat must leave alone


## Lets the host's player act in the same call, so in the same tick, as the client's next request.
class RacingRequests extends Requests:
	var rival := Callable()
	var rival_first := false
	var upgrades: Array = []  # the args of each upgrade asked for

	func _perform(player: Player, act: int, args: Array) -> void:
		var racing := rival
		rival = Callable()
		if act == Act.UPGRADE:
			upgrades.append(args)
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
	await _test_storage_panel(main, crate)
	await _test_drill_panel(main)
	await _test_hub_panel(main)
	await _test_upgrade_seen_tier(main, requests)
	await _test_garden_panel(main)
	await _test_habitat_panel(main)
	await _test_beacon_panel(main)
	await _test_burner_panel(main)
	await _test_rover_panel(main)
	await _test_buddy_panel(main)
	await _test_cheats(main)
	GameClock.set_speed_index(0)  # nobody hauls anything while the panels are compared
	await _test_panels(main, crate)
	GameClock.set_speed_index(1)
	await _tap("p1_cancel")  # the client is still placing what the hotbar gave it
	var field := _open_block(world, FIELD, 3)
	await _test_walking(main, field)
	await _test_only_own_moves(main)
	await _test_mining(main)
	await _test_building_keys(main, field)
	await _test_other_keys(main, field)
	await _test_use_key_on_machine(main, field)
	await _test_naming(main, field)
	await _test_lens_scan(main, field)
	await _test_ore_choice(main, field)
	await _test_edge_of_range(main, field)
	await _test_row_range(main, field)
	await _test_stroke_runs_out(main, field)
	await _test_panel_overlap(main, field)
	await _test_board(main)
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
		await _open_storage(crate)
		requests.rival_first = host_first
		requests.rival = func() -> void: host.press_on(crate, "use")
		await _ask("do panel_button take_button")
		await _soon(func() -> bool: return not requests.rival.is_valid())
		await _second()
		var shown: Array = (await _ask("sections")).get("players", {}).get(GUEST, {}).get("inventory", [])
		held.append([host.inventory.count(LAST_ITEM), guest.inventory.count(LAST_ITEM), crate.storage.count(LAST_ITEM), shown == guest.inventory.to_save()])
		await _ask("do panel_button Close")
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
	await _second()  # the client shows what is inside before it can take it
	await _open_storage(crate)
	await _ask("do panel_button take_button")
	var took := await _soon(func() -> bool: return crate.storage.count("regolith") == 0 and guest.inventory.count("regolith") == 3)
	await _ask("do panel_button Close")
	check(built and emptied and chose and stored and took,
		"the client builds what it can pay for, picks its recipe and trades with a crate (built %s, paid %s, recipe %s, stored %s, took %s)"
		% [built, emptied, chose, stored, took])


## The client presses use on the crate and waits for the panel the host opens for it.
func _open_storage(crate: Building) -> bool:
	await _ask("do close_build")  # a ghost left from placing would take the use key
	await _ask("do press use" + _on(crate.cell))
	var deadline := Time.get_ticks_msec() + ANSWER_MS
	while Time.get_ticks_msec() < deadline:
		if (await _ask("screen")).get("recipes", Player.NO_CELL) == crate.cell:  # "recipes": the building of the open panel
			return true
		await _frame()
	return false


func _test_storage_panel(main: Node, crate: Building) -> void:
	var box := crate as StorageScreen.CRATE
	var guest: Player = main.coop.player(GUEST)
	guest.inventory.clear()
	guest.inventory.slots[0] = {"id": "wood", "count": 4}
	guest.inventory.slots[1] = {"id": "salt", "count": 2}
	box.storage.clear()
	box.storage.add("wood", 1)
	await _second()
	var missing: Array[String] = []
	if not await _open_storage(crate):
		missing.append("open")
	var presses := [  # what the client presses -> how the host's run shows it
		["panel_button match_button", func() -> bool: return box.storage.count("wood") == 5 and box.storage.count("salt") == 0],
		["bag_slot 1", func() -> bool: return box.storage.count("salt") == 2 and guest.inventory.count("salt") == 0],
		["panel_button slot_tiles:1", func() -> bool: return guest.inventory.count("salt") == 2 and box.storage.count("salt") == 0 and box.storage.count("wood") == 5],
		["panel_button store_button", func() -> bool: return box.storage.count("salt") == 2 and guest.inventory.count("salt") == 0],
		["panel_button priority_buttons:2", func() -> bool: return box.priority == Building.PRIORITY_HIGH],
		["panel_button filter_tiles:0", func() -> bool: return box.filters == ["wood"]],
		["panel_button label_tiles:2", func() -> bool: return box.label == "salt"],
		["panel_button take_button", func() -> bool: return box.used_slots() == 0 and guest.inventory.count("wood") == 5 and guest.inventory.count("salt") == 2],
	]
	for press: Array in presses:
		await _ask("do " + press[0])
		if not await _soon(press[1]):
			missing.append(press[0])
		await _second()  # the client shows it before the next one
	await _ask("do panel_button rename_button")
	await _second()
	await _ask("do write_name " + NEW_NAME)
	if not await _soon(func() -> bool: return box.given_name() == NEW_NAME):
		missing.append("rename")
	await _ask("do panel_button Close")
	check(missing.is_empty() and not _client_log().contains("SCRIPT ERROR"),
		"co-op: a client's presses on a crate's panel reach the host, single stacks included (missing: %s)" % [missing])
	box.set_given_name("")
	box.filters.clear()
	box.priority = Building.PRIORITY_NORMAL
	box.label = ""


## Use, Take and Upgrade of a drill, pressed by the client.
func _test_drill_panel(main: Node) -> void:
	var world: World = main.world
	var guest: Player = main.coop.player(GUEST)
	var spots := world.gen.deposits.keys().filter(func(c: Vector2i) -> bool:
		return world.gen.deposits[c].type == "iron" and world.placement_error("drill", c) == "" and world.colony.is_open(c + Vector2i.LEFT))
	var drill := world.place_building("drill", spots[0]) as Drill
	drill.storage.add("iron_ore", 3)
	var bag := guest.inventory.slots.duplicate(true)  # the tests after this one use what is in it
	guest.inventory.clear()
	var cost: Dictionary = Buildings.upgrade_of("drill").cost
	for item: String in cost:
		guest.inventory.add(item, cost[item])
	await _place_guest(main, drill.cell + Vector2i.LEFT, Vector2.RIGHT)
	var missing: Array[String] = []
	await _ask("do press use" + _on(drill.cell))
	if not await _soon(func() -> bool: return guest.inventory.count("iron_ore") >= 3):
		missing.append("use takes")
	await _second()
	await _ask("do press use" + _on(drill.cell))
	var deadline := Time.get_ticks_msec() + ANSWER_MS
	var shown := Player.NO_CELL
	while shown != drill.cell and Time.get_ticks_msec() < deadline:
		shown = (await _ask("screen")).get("recipes", Player.NO_CELL)
	if shown != drill.cell:
		missing.append("use opens")
	drill.storage.add("iron_ore", 2)
	var held := guest.inventory.count("iron_ore")
	await _second()
	await _ask("do panel_button take_button")
	if not await _soon(func() -> bool: return guest.inventory.count("iron_ore") >= held + 2):
		missing.append("take")
	await _second()
	await _ask("do panel_button Upgrade")
	if not await _soon(func() -> bool: return drill.id == "drill_mk2"):
		missing.append("upgrade")
	await _second()
	await _second()
	var title := str((await _ask("screen")).get("panel_name", ""))
	if title != "Drill Mk2":
		missing.append("new tier shown (%s)" % title)
	await _ask("do panel_button Close")
	check(missing.is_empty() and not _client_log().contains("SCRIPT ERROR"),
		"co-op: a client's use, Take and Upgrade on a drill reach the host (missing: %s)" % [missing])
	world.remove_building(drill.cell)
	for i in bag.size():
		guest.inventory.slots[i] = bag[i]
	await _place_guest(main, world.find_building("crate").cell + Vector2i.LEFT, Vector2.RIGHT)


## Use and Upgrade of a drone hub, pressed by the client.
func _test_hub_panel(main: Node) -> void:
	var world: World = main.world
	var guest: Player = main.coop.player(GUEST)
	var near := world.find_building("crash_pod").cell + Vector2i(5, 5)
	var hub := world.place_building("drone_hub", _spot_near(world, "drone_hub", near)) as DroneHub
	var bag := guest.inventory.slots.duplicate(true)  # the tests after this one use what is in it
	guest.inventory.clear()
	var cost: Dictionary = Buildings.upgrade_of("drone_hub").cost
	for item: String in cost:
		guest.inventory.add(item, cost[item])
	await _place_guest(main, hub.cell + Vector2i.LEFT, Vector2.RIGHT)
	var missing: Array[String] = []
	await _ask("do press use" + _on(hub.cell))
	var deadline := Time.get_ticks_msec() + ANSWER_MS
	var title := ""
	while title != "Drone hub" and Time.get_ticks_msec() < deadline:
		title = str((await _ask("screen")).get("panel_name", ""))
	if title != "Drone hub":
		missing.append("use opens (%s)" % title)
	await _second()
	await _ask("do panel_button Upgrade")
	if not await _soon(func() -> bool: return hub.id == "drone_hub_mk2"):
		missing.append("upgrade")
	await _second()
	await _second()
	title = str((await _ask("screen")).get("panel_name", ""))
	if title != "Drone hub Mk2":
		missing.append("new tier shown (%s)" % title)
	await _ask("do panel_button Close")
	check(missing.is_empty() and not _client_log().contains("SCRIPT ERROR"),
		"co-op: a client's use and Upgrade on a drone hub reach the host (missing: %s)" % [missing])
	world.remove_building(hub.cell)
	for i in bag.size():
		guest.inventory.slots[i] = bag[i]
	await _place_guest(main, world.find_building("crate").cell + Vector2i.LEFT, Vector2.RIGHT)


## One upgrade press buys only the tier its player saw (#1167). `rival` changes the building in the tick the client's
## press arrives, before the client can have seen it.
func _test_upgrade_seen_tier(main: Node, requests: RacingRequests) -> void:
	var world: World = main.world
	var host: Player = main.coop.player(1)
	var guest: Player = main.coop.player(GUEST)
	var bags := [host.inventory.slots.duplicate(true), guest.inventory.slots.duplicate(true)]
	var mk2: Dictionary = Buildings.price(Buildings.upgrade_of("drill").cost)
	var mk3: Dictionary = Buildings.price(Buildings.upgrade_of("drill_mk2").cost)
	var items := {}
	for cost: Dictionary in [mk2, mk3]:
		for item: String in cost:
			items[item] = int(items.get(item, 0)) + int(cost[item])
	var stock := func() -> void:
		for player: Player in [host, guest]:
			player.inventory.clear()
			for item: String in items:
				player.inventory.add(item, items[item])
	var total := func() -> Dictionary:
		var out := {}
		for item: String in items:
			out[item] = guest.inventory.count(item) + Recipes.in_stock(item, host.count_sources())
		return out
	var spent := func(before: Dictionary) -> Dictionary:
		var out := {}
		var now: Dictionary = total.call()
		for item: String in before:
			if before[item] != now[item]:
				out[item] = before[item] - now[item]
		return out
	var spots := world.gen.deposits.keys().filter(func(c: Vector2i) -> bool:
		return world.gen.deposits[c].type == "iron" and world.placement_error("drill", c) == "" and world.colony.is_open(c + Vector2i.LEFT))
	var cell: Vector2i = spots[0]
	var fresh := func() -> Drill:
		var d := world.place_building("drill", cell) as Drill
		stock.call()
		await _place_guest(main, cell + Vector2i.LEFT, Vector2.RIGHT)
		return d
	var open := func() -> void:
		await _ask("do press use" + _on(cell))
		await _panel_is("Drill")
	var answered := func() -> void:
		await _soon(func() -> bool: return not requests.rival.is_valid())
		await _second()

	# Same tier: the host has bought Mk2 when the client's press for it arrives, from the panel and from the Q key.
	var seen: Array = []
	for how: String in ["button", "key"]:
		var drill: Drill = await fresh.call()
		if how == "button":
			await open.call()
		var before: Dictionary = total.call()
		requests.upgrades.clear()
		requests.rival_first = true
		requests.rival = func() -> void: world.upgrade_building(drill)
		if how == "button":
			await _ask("do panel_button Upgrade")
		else:
			await _tap("p1_prev")
		await answered.call()
		seen.append([how, requests.upgrades == [[cell, "drill_mk2"]], drill.id, spent.call(before)])
		await _ask("do panel_button Close" if how == "button" else "do tap p1_cancel")
		world.remove_building(cell)
	check(seen == [["button", true, "drill_mk2", {}], ["key", true, "drill_mk2", {}]],
		"same tier: a client's Upgrade press names the tier it saw, and the host does nothing when the drill already has it (%s)" % [seen])

	# Two players: both panels offer Mk2, and both press in one tick, in either order.
	var races: Array = []
	for host_first: bool in [true, false]:
		var drill: Drill = await fresh.call()
		await open.call()
		DrillScreen.open(host, drill)
		await _second()
		var button := host.building_panel.page.upgrade.button
		var before: Dictionary = total.call()
		requests.rival_first = host_first
		requests.rival = func() -> void: button.pressed.emit()
		await _ask("do panel_button Upgrade")
		await answered.call()
		races.append([drill.id, spent.call(before) == mk2])
		host.screen = null
		await _ask("do panel_button Close")
		world.remove_building(cell)
	check(races == [["drill_mk2", true], ["drill_mk2", true]],
		"two players: pressing Upgrade on the same drill at once raises it one tier and pays once (%s)" % [races])

	# Focus: on the host and the client, one more use press after an upgrade buys nothing.
	var focus: Array = []
	var drill: Drill = await fresh.call()
	DrillScreen.open(host, drill)
	await _second()
	var panel := host.building_panel
	panel.focus_on(panel.page.upgrade.button)
	panel.press_focused()
	await _second()
	focus.append([drill.id, panel.focused != panel.page.upgrade.button])
	host.screen = null
	world.remove_building(cell)
	drill = await fresh.call()
	await open.call()
	await _ask("do panel_button Upgrade")
	await _soon(func() -> bool: return drill.id == "drill_mk2")
	await _second()
	var on_upgrade: bool = (await _ask("screen")).get("upgrade_focused", true)
	await _tap("p1_use")
	await _second()
	focus.append([drill.id, not on_upgrade])
	await _tap("p1_cancel")
	world.remove_building(cell)
	check(focus == [["drill_mk2", true], ["drill_mk2", true]],
		"focus: after an upgrade the focus is not on Upgrade, for the host and a client (%s)" % [focus])

	await _test_other_upgrades_seen(main, requests)
	host.inventory.slots.assign(bags[0])
	guest.inventory.slots.assign(bags[1])
	await _place_guest(main, world.find_building("crate").cell + Vector2i.LEFT, Vector2.RIGHT)


## The same for the other upgrade buttons: a drone hub, and a home through its two tiers and its better bed.
func _test_other_upgrades_seen(main: Node, requests: RacingRequests) -> void:
	var world: World = main.world
	var guest: Player = main.coop.player(GUEST)
	var near := world.find_building("crash_pod").cell + Vector2i(5, 5)
	var seen: Array = []
	for steps: Array in [["drone_hub", "drone_hub_mk2"], ["habitat", "cottage", "lodge", "bed_upgrade"]]:
		# a home needs the room of its last tier around it
		var b := world.place_building(steps[0], _spot_near(world, "lodge" if steps[0] == "habitat" else steps[0], near))
		guest.inventory.clear()
		await _place_guest(main, b.cell + Vector2i.LEFT, Vector2.RIGHT)
		await _ask("do press use" + _on(b.cell))
		await _panel_is(b.display_name())
		for tier: String in steps.slice(1):
			guest.inventory.clear()
			var cost: Dictionary = Habitat.FURNITURE.bed_upgrade.cost if tier == "bed_upgrade" else Buildings.upgrade_of(b.id).cost
			cost = Buildings.price(cost)
			for item: String in cost:
				guest.inventory.add(item, cost[item])
			await _second()
			var bag := guest.inventory.slots.duplicate(true)
			requests.upgrades.clear()
			requests.rival_first = true
			requests.rival = func() -> void:
				if tier == "bed_upgrade":
					(b as Habitat).furniture.append(tier)
				else:
					world.upgrade_building(b)
			var before_id := b.id
			await _ask("do panel_button " + ("Add" if tier == "bed_upgrade" else "Upgrade"))
			await _soon(func() -> bool: return not requests.rival.is_valid())
			await _second()
			requests.rival = Callable()
			var focused: bool = (await _ask("screen")).get("upgrade_focused", true)
			# only the rival's step happened
			var one_step: bool = b.id == (before_id if tier == "bed_upgrade" else tier) \
				and (tier != "bed_upgrade" or (b as Habitat).furniture == [tier])
			seen.append([requests.upgrades == [[b.cell, tier]], one_step, guest.inventory.slots == bag, not focused])
		await _ask("do panel_button Close")
		world.remove_building(b.cell)
	var good: Array = [true, true, true, true]
	check(seen == [good, good, good, good] and not _client_log().contains("SCRIPT ERROR"),
		"other upgrades: a drone hub and a home follow the same rule, the better bed included (%s)" % [seen])


## Use, "Add biomass" and Upgrade of a habitat, pressed by the client, whose panel then shows what the host has.
func _test_habitat_panel(main: Node) -> void:
	var world: World = main.world
	var guest: Player = main.coop.player(GUEST)
	var near := world.find_building("crash_pod").cell + Vector2i(5, 5)
	var home := world.place_building("habitat", _spot_near(world, "habitat", near)) as Habitat
	var bag := guest.inventory.slots.duplicate(true)  # the tests after this one use what is in it
	guest.inventory.clear()
	guest.inventory.add(Habitat.FOOD, 4)
	var cost := Buildings.price(Buildings.upgrade_of("habitat").cost)
	for item: String in cost:
		guest.inventory.add(item, cost[item])
	await _place_guest(main, home.cell + Vector2i.LEFT, Vector2.RIGHT)
	var missing: Array[String] = []
	await _ask("do press use" + _on(home.cell))
	if not await _panel_shows("Habitat dome", "Food 0 / 10"):
		missing.append("use opens")
	if not await _panel_shows("Habitat dome", "Only the host can sleep"):
		missing.append("only the host sleeps")
	await _second()
	await _ask("do panel_button add_button")
	if not await _soon(func() -> bool: return home.pantry == 4):
		missing.append("add biomass reaches the host")
	if not await _panel_shows("Habitat dome", "Food 4 / 10"):
		missing.append("food shown")
	home.pantry = 9
	if not await _panel_shows("Habitat dome", "Food 9 / 10"):
		missing.append("host's pantry shown")
	var settler := world.colony.spawn_settler(home)
	if not await _panel_shows("Habitat dome", "%s lives here" % settler.settler_name):
		missing.append("host's resident shown")
	await _second()
	await _ask("do panel_button Upgrade")
	if not await _soon(func() -> bool: return home.id == "cottage"):
		missing.append("upgrade reaches the host")
	if not await _panel_shows("Cottage", "Upgrade to Lodge"):
		missing.append("new tier shown")
	await _ask("do panel_button Close")
	check(missing.is_empty() and not _client_log().contains("SCRIPT ERROR"),
		"co-op: a client's use, Add biomass and Upgrade on a habitat reach the host, and its panel shows the host's state (missing: %s)" % [missing])
	world.remove_building(home.cell)
	for i in bag.size():
		guest.inventory.slots[i] = bag[i]
	await _place_guest(main, world.find_building("crate").cell + Vector2i.LEFT, Vector2.RIGHT)


## The seconds of the first "m:ss" among a panel's texts, -1 when there is none.
static func _clock_on(texts: Array) -> int:
	for text: String in texts:
		var parts := text.split(":")
		if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
			return parts[0].to_int() * 60 + parts[1].to_int()
	return -1


## Use and a fuel button of a burner, pressed by the client, whose panel then shows the host's fuel and counts it down.
func _test_burner_panel(main: Node) -> void:
	var world: World = main.world
	var guest: Player = main.coop.player(GUEST)
	var near := world.find_building("crash_pod").cell + Vector2i(5, 5)
	var burner := world.place_building("burner_gen", _spot_near(world, "burner_gen", near)) as BurnerGen
	var bag := guest.inventory.slots.duplicate(true)  # the tests after this one use what is in it
	guest.inventory.clear()
	guest.inventory.add("coal", 4)
	await _place_guest(main, burner.cell + Vector2i.LEFT, Vector2.RIGHT)
	var missing: Array[String] = []
	await _ask("do press use" + _on(burner.cell))
	if not await _panel_shows("Burner generator", "No fuel, so no power"):
		missing.append("use opens")
	await _second()
	await _ask("do panel_button fuel_buttons:0")
	if not await _soon(func() -> bool: return burner.fuel_count() == 3 and guest.inventory.count("coal") == 0):
		missing.append("add fuel reaches the host")
	if not await _panel_shows("Burner generator", "Generates 10 power") or not await _panel_shows("Burner generator", "3 / 20"):
		missing.append("fuel shown")
	var first := _clock_on((await _ask("screen")).get("panel_texts", []))
	await _ask("do panel_button Close")
	await _panel_is("")
	await _ask("do tap toggle_world_map")
	for i in 5:
		await _second()
	await _ask("do tap toggle_world_map")
	await _second()
	await _ask("do press use" + _on(burner.cell))
	await _panel_is("Burner generator")
	var after_map := _clock_on((await _ask("screen")).get("panel_texts", []))
	if not (after_map > 0 and first - after_map >= 5):
		missing.append("time counts down behind the map (%d s, then %d s)" % [first, after_map])
	# A unit lights and another goes in between two updates: only the timer of the burning one differs.
	burner.fuel = {"coal": 0}
	burner._left = 4.0
	await _second()
	await _second()
	burner._left = 30.0
	for i in 4:
		await _second()
	if not await _panel_shows("Burner generator", "Generates 10 power"):
		missing.append("a restarted unit reaches the client")
	await _ask("do panel_button Close")
	check(missing.is_empty() and not _client_log().contains("SCRIPT ERROR"),
		"co-op: a client's use and fuel button on a burner reach the host, and its panel shows the host's fuel and counts down (missing: %s)" % [missing])
	world.remove_building(burner.cell)
	for i in bag.size():
		guest.inventory.slots[i] = bag[i]
	await _place_guest(main, world.find_building("crate").cell + Vector2i.LEFT, Vector2.RIGHT)


## Use on the guest's buddy bot and each button of its panel, pressed by the client; the host's bot keeps still while it is open.
func _test_buddy_panel(main: Node) -> void:
	var world: World = main.world
	var guest: Player = main.coop.player(GUEST)
	var bag := guest.inventory.slots.duplicate(true)  # the tests after this one use what is in it
	guest.inventory.clear()
	guest.inventory.add("wood", 4)
	var spot := _spot_near(world, "crate", world.find_building("crash_pod").cell + Vector2i(8, 8))
	await _place_guest(main, spot + Vector2i.LEFT, Vector2.RIGHT)
	var bot := guest.add_buddy()
	bot.bag.add("salt", 2)
	bot.mode = BuddyBot.Mode.FETCH
	bot.global_position = world.center_of(spot)
	bot.velocity = Vector2.ZERO
	await _second()
	var missing: Array[String] = []
	await _ask("do tap p1_use")
	if not (await _panel_shows(bot.buddy_name, "1 / 4") and bot.is_held):
		missing.append("use opens")
	var presses := [  # what the client presses -> how the host's run shows it
		["panel_button wait_button", func() -> bool: return bot.mode == BuddyBot.Mode.HOLD],
		["panel_button follow_button", func() -> bool: return bot.mode == BuddyBot.Mode.FETCH],
		["panel_button slot_tiles:0", func() -> bool: return guest.inventory.count("salt") == 2 and bot.bag.count("salt") == 0],
		["panel_button give_button", func() -> bool: return bot.bag.count("wood") == 4 and bot.bag.count("salt") == 2],
		["panel_button take_button", func() -> bool: return bot.bag.slots.count(null) == 4 and guest.inventory.count("wood") == 4],
		["bag_slot 0", func() -> bool: return bot.bag.slots.count(null) == 3],
	]
	for press: Array in presses:
		await _second()  # the client shows the last one before the next
		await _ask("do " + press[0])
		if not await _soon(press[1]):
			missing.append(press[0])
	var crate := world.place_building("crate", _spot_near(world, "crate", spot + Vector2i(4, 0)))
	await _second()
	await _ask("do panel_button crate_button")
	if not await _soon(func() -> bool: return bot.bag.slots.count(null) == 4 and crate.storage.slots.count(null) < crate.storage.slots.size()):
		missing.append("crate_button")
	var parked := bot.global_position
	_stand(world, guest, spot + Vector2i(-4, 0), Vector2.RIGHT)
	await _second()
	var still := bot.global_position == parked
	await _ask("do tap p1_cancel")
	var released := await _soon(func() -> bool: return not bot.is_held)
	check(missing.is_empty() and not _client_log().contains("SCRIPT ERROR"),
		"co-op: a client's presses on its buddy bot's panel reach the host (missing: %s)" % [missing])
	check(still and released,
		"co-op: the host's bot keeps still while the client's panel is open, and moves again after (%s)" % [[still, released]])
	world.remove_building(crate.cell)
	guest.buddy.queue_free()
	guest.buddy = null
	for i in bag.size():
		guest.inventory.slots[i] = bag[i]
	await _place_guest(main, world.find_building("crate").cell + Vector2i.LEFT, Vector2.RIGHT)


## Use on a parked rover and each button of its panel, pressed by the client; then use to get out again.
func _test_rover_panel(main: Node) -> void:
	var world: World = main.world
	var guest: Player = main.coop.player(GUEST)
	var near := world.find_building("crash_pod").cell + Vector2i(5, 5)
	var rover := world.place_building(Rover.ID, _spot_near(world, Rover.ID, near)) as Rover
	var bag := guest.inventory.slots.duplicate(true)  # the tests after this one use what is in it
	guest.inventory.clear()
	guest.inventory.add("wood", 4)
	rover.storage.add("salt", 2)
	await _place_guest(main, rover.cell + Vector2i.LEFT, Vector2.RIGHT)
	var missing: Array[String] = []
	await _ask("do press use" + _on(rover.cell))
	if not await _panel_shows("Rover", "1 / 16"):
		missing.append("use opens")
	var presses := [  # what the client presses -> how the host's run shows it
		["panel_button slot_tiles:0", func() -> bool: return guest.inventory.count("salt") == 2 and rover.storage.count("salt") == 0],
		["panel_button store_button", func() -> bool: return rover.storage.count("wood") == 4 and rover.storage.count("salt") == 2],
		["panel_button take_button", func() -> bool: return rover.storage.slots.count(null) == 16 and guest.inventory.count("wood") == 4],
		["bag_slot 0", func() -> bool: return rover.storage.slots.count(null) == 15],
		["panel_button drive_button", func() -> bool: return guest.rover.is_driving()],
	]
	for press: Array in presses:
		await _second()  # the client shows the last one before the next
		await _ask("do " + press[0])
		if not await _soon(press[1]):
			missing.append(press[0])
	await _second()
	await _ask("do tap p1_use")  # the key itself: there is no building to name while driving
	if not await _soon(func() -> bool: return not guest.rover.is_driving()):
		missing.append("get out")
	check(missing.is_empty() and not _client_log().contains("SCRIPT ERROR"),
		"co-op: a client's presses on a rover's panel reach the host, Drive and getting out included (missing: %s)" % [missing])
	var parked := world.find_building(Rover.ID)
	if parked != null:
		world.remove_building(parked.cell)
	for i in bag.size():
		guest.inventory.slots[i] = bag[i]
	await _place_guest(main, world.find_building("crate").cell + Vector2i.LEFT, Vector2.RIGHT)


## Use and Travel on a beacon, pressed by the client, whose panel shows the host's power links, its cells and recharge.
func _test_beacon_panel(main: Node) -> void:
	var world: World = main.world
	var guest: Player = main.coop.player(GUEST)
	var block := _open_block(world, POLE_BLOCK, 8)
	var from := world.place_building("beacon", block + Vector2i(1, 1)) as Beacon
	var to := world.place_building("beacon", from.cell + Vector2i(15, 0)) as Beacon
	var dark := world.place_building("beacon", from.cell + Vector2i(0, 9)) as Beacon
	var pole := world.place_building("power_pole", to.cell + Vector2i.RIGHT)
	var solar := world.place_building("solar", to.cell + Vector2i(2, 0))
	var bag := guest.inventory.slots.duplicate(true)  # the tests after this one use what is in it
	guest.inventory.clear()
	guest.inventory.add(BeaconTravel.FUEL, 3)
	await _place_guest(main, from.cell + Vector2i.DOWN, Vector2.UP)
	await _second()
	var missing: Array[String] = []
	await _ask("do press use" + _on(from.cell))
	if not await _panel_shows(from.beacon_name, "You have 3"):
		missing.append("use opens, with the cells")
	if not await _panel_shows(from.beacon_name, "15 tiles away"):
		missing.append("host's power link shown")
	if not await _panel_shows(from.beacon_name, "9 tiles away · No power there"):
		missing.append("unpowered shown")
	await _second()
	await _ask("do panel_button travel_buttons:0")
	if not await _soon(func() -> bool: return guest.inventory.count(BeaconTravel.FUEL) == 2 and Vector2(world.cell_of(guest.global_position) - to.cell).length() <= 1.5):
		missing.append("Travel reaches the host")
	if not await _panel_is(""):
		missing.append("closes")
	await _second()
	await _ask("do press use" + _on(to.cell))
	await _panel_is(to.beacon_name)
	var first := str((await _ask("screen")).get("panel_state", ""))
	for i in 3:
		await _second()
	var later := str((await _ask("screen")).get("panel_state", ""))
	if not (first.begins_with("Recharging, ") and later.begins_with("Recharging, ") \
			and first.get_slice(" ", 1).to_int() > later.get_slice(" ", 1).to_int()):
		missing.append("recharge shown and counting down (%s, then %s)" % [first, later])
	await _ask("do panel_button Close")
	await _panel_is("")
	await _ask("do tap toggle_world_map")
	for i in 5:
		await _second()
	await _ask("do tap toggle_world_map")
	await _second()
	await _ask("do press use" + _on(to.cell))
	await _panel_is(to.beacon_name)
	var after_map := str((await _ask("screen")).get("panel_state", ""))
	if not (after_map.begins_with("Recharging, ") \
			and later.get_slice(" ", 1).to_int() - after_map.get_slice(" ", 1).to_int() >= 5):
		missing.append("recharge counts down behind the map (%s, then %s)" % [later, after_map])
	await _ask("do panel_button Close")
	check(missing.is_empty() and not _client_log().contains("SCRIPT ERROR"),
		"co-op: a client's use and Travel on a beacon reach the host, and its panel shows the host's power, cells and recharge (missing: %s)" % [missing])
	guest.travel.cooldown_left = 0.0
	for b: Building in [from, to, dark, pole, solar]:
		world.remove_building(b.cell)
	for i in bag.size():
		guest.inventory.slots[i] = bag[i]
	await _place_guest(main, world.find_building("crate").cell + Vector2i.LEFT, Vector2.RIGHT)


## Whether the client's panel comes to show `title` in its header and `text` on one of its lines.
func _panel_shows(title: String, text: String) -> bool:
	var deadline := Time.get_ticks_msec() + ANSWER_MS
	while Time.get_ticks_msec() < deadline:
		var screen: Dictionary = await _ask("screen")
		if str(screen.get("panel_name", "")) == title and screen.get("panel_texts", []).has(text):
			return true
	return false


## Planting, use on a ripe plot and the Harvest button, pressed by the client.
func _test_garden_panel(main: Node) -> void:
	var world: World = main.world
	var guest: Player = main.coop.player(GUEST)
	var near := world.find_building("crash_pod").cell + Vector2i(5, 5)
	var plot := world.place_building("garden_plot", _spot_near(world, "garden_plot", near)) as GardenPlot
	var bag := guest.inventory.slots.duplicate(true)  # the tests after this one use what is in it
	guest.inventory.clear()
	guest.inventory.add("moss_berry_seed", 1)
	await _place_guest(main, plot.cell + Vector2i.LEFT, Vector2.RIGHT)
	await _second()
	var missing: Array[String] = []
	await _ask("do press use" + _on(plot.cell))
	if not await _panel_is("Garden plot"):
		missing.append("use opens")
	await _second()
	await _ask("do panel_button crop_cards:0")
	if not await _soon(func() -> bool: return plot.crop == "moss_berry" and guest.inventory.count("moss_berry_seed") == 0):
		missing.append("plant")
	if not await _panel_is(""):
		missing.append("closes")
	plot.growth = plot.days_needed()
	await _second()
	await _ask("do press use" + _on(plot.cell))
	if not await _soon(func() -> bool: return plot.crop == "" and guest.inventory.count("moss_berry") == 3):
		missing.append("use harvests")
	plot.crop = "moss_berry"
	await _second()
	await _ask("do press use" + _on(plot.cell))
	await _panel_is("Garden plot")
	plot.growth = plot.days_needed()
	await _second()
	await _ask("do panel_button harvest_button")
	if not await _soon(func() -> bool: return plot.crop == "" and guest.inventory.count("moss_berry") == 6):
		missing.append("Harvest")
	await _ask("do panel_button Close")
	check(missing.is_empty() and not _client_log().contains("SCRIPT ERROR"),
		"co-op: a client's planting, use and Harvest on a garden plot reach the host (missing: %s)" % [missing])
	plot.crop = "moss_berry"
	plot.growth = plot.days_needed()
	await _second()
	var seeds := Inventory.new(1)
	seeds.add("moss_berry_seed", 1)
	plot.harvest()  # a farmer's two turns, both between two building updates
	plot.plant_from([seeds])
	await _second()
	await _ask("do press use" + _on(plot.cell))
	await _panel_is("Garden plot")
	var state := str((await _ask("screen")).get("panel_state", ""))
	check(plot.crop == "moss_berry" and not plot.is_ripe() and state == "Growing",
		"co-op: a plot harvested and sown again between two updates is growing for a client (got %s)" % state)
	await _ask("do panel_button Close")
	world.remove_building(plot.cell)
	for i in bag.size():
		guest.inventory.slots[i] = bag[i]
	await _place_guest(main, world.find_building("crate").cell + Vector2i.LEFT, Vector2.RIGHT)


## Waits until the client's open panel is named `title`, "" for none.
func _panel_is(title: String) -> bool:
	var deadline := Time.get_ticks_msec() + ANSWER_MS
	var shown := "?"
	while shown != title and Time.get_ticks_msec() < deadline:
		shown = str((await _ask("screen")).get("panel_name", ""))
	return shown == title


func _test_cheats(main: Node) -> void:
	var world: World = main.world
	var far := world.place_building("silo", _spot_far(world, main.coop.player(GUEST)))
	far.storage.add("circuit", 5)
	(main.coop.player(1) as Player).inventory.slots[3] = {"id": "wood", "count": 1}  # sorting would move it
	await _second()
	var near := world.find_building("crate") as StorageScreen.CRATE
	var settings := [near.priority, near.filters.duplicate(), near.label]
	var before := [NET_CLIENT.Built.of(world), NET_CLIENT.Sections.of(main)]
	await _ask("do cheat" + _on(far.cell))
	await _second()
	var after := [NET_CLIENT.Built.of(world), NET_CLIENT.Sections.of(main)]
	var changed := KEPT.filter(func(key: String) -> bool: return before[1][key] != after[1][key])
	var told: Array = (await _ask("sections")).get("told", [])
	if settings != [near.priority, near.filters, near.label]:
		changed.append("crate settings")
	check(before[0] == after[0] and changed.is_empty() and told.has(Requests.NOT_YOURS) and told.has(Requests.TOO_FAR),
		"another player's slot, unknown acts, wrong arguments, free or far buildings and storages out of reach change nothing (changed: %s)" % [changed])


## Where a silo fits out of `player`'s reach.
func _spot_far(world: World, player: Player) -> Vector2i:
	return _spot_near(world, "silo", world.cell_of(player.global_position) + Vector2i.ONE * int(player.build_range()))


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


## A short press of the key of `action` at the client; over when this returns.
func _tap(action: String) -> void:
	await _ask("do tap " + action)
	for i in TAP_FRAMES:
		await _frame()


## Puts the guest on `cell` in the host's run and waits until the client shows it there.
func _place_guest(main: Node, cell: Vector2i, facing: Vector2) -> void:
	var guest: Player = main.coop.player(GUEST)
	_stand(main.world, guest, cell, facing)
	await _second()
	# These frames are not paced, so under load they can pass before the message gets there.
	var deadline := Time.get_ticks_msec() + ANSWER_MS
	while Time.get_ticks_msec() < deadline:
		var shown: Vector2 = (await _ask("movers")).get("at", {}).get("player %d" % GUEST, Vector2.INF)
		if shown.distance_to(guest.global_position) <= SAME_SPOT_PX:
			break
		await _frame()


func _test_walking(main: Node, field: Vector2i) -> void:
	var guest: Player = main.coop.player(GUEST)
	await _place_guest(main, field + Vector2i(1, 1), Vector2.RIGHT)
	var start := guest.global_position
	await _ask("do lie")
	await _ask("do hold p1_right")
	var fastest := 0.0
	for i in WALK_FRAMES:
		await _frame()
		fastest = maxf(fastest, guest.velocity.length())
	await _ask("do release p1_right")
	await _second()
	var end := guest.global_position
	await _second()
	var stopped := guest.global_position == end
	var theirs: Vector2 = (await _ask("movers")).get("at", {}).get("player %d" % GUEST, Vector2.INF)
	var walked := end - start
	check(walked.x > World.TILE and absf(walked.y) < SAME_SPOT_PX and walked.length() < NET_CLIENT.Panels.LIE_PX / 2.0
		and fastest <= guest.walk_speed() + SAME_SPOT_PX and stopped and theirs.distance_to(end) <= SAME_SPOT_PX,
		"the host walks the client's colonist while the client holds a direction, at the host's speed and whatever position the client claims (%.0f px at %.0f px/s, client shows it %.2f px off)"
		% [walked.x, fastest, theirs.distance_to(end)])
	await _ask("do hold p1_aim_down")
	await _soon(func() -> bool: return guest.facing == Vector2.DOWN)
	await _ask("do release p1_aim_down")
	await _second()  # a message still on its way would turn it again
	check(guest.facing == Vector2.DOWN and guest.global_position.distance_to(end) <= SAME_SPOT_PX,
		"the client's right stick turns its colonist on the host without walking it")


## One computer is one player: what a client presses and clicks moves its colonist and no other.
func _test_only_own_moves(main: Node) -> void:
	var world: World = main.world
	var guest: Player = main.coop.player(GUEST)
	var host: Player = main.coop.player(1)
	var rock := _rock_near(world, world.find_building("crash_pod").cell)
	await _place_guest(main, _free_cell_near(world, rock + Vector2i(-3, 0), []), Vector2.RIGHT)
	var host_at := host.global_position
	var from := guest.global_position
	await _ask("do hold p1_down")
	var by_key := await _soon(func() -> bool: return guest.global_position.distance_to(from) > World.TILE * 0.5)
	await _ask("do release p1_down")
	await _second()
	from = guest.global_position
	await _ask("do mouse_hold %d %d" % [rock.x, rock.y])
	var by_mouse := await _soon(func() -> bool: return guest.global_position.distance_to(from) > World.TILE * 0.5)
	await _ask("do mouse_release %d %d" % [rock.x, rock.y])
	await _second()
	var theirs: Vector2 = (await _ask("movers")).get("at", {}).get("player 1", Vector2.INF)
	check(by_key and by_mouse and host.global_position == host_at and theirs.distance_to(host_at) <= SAME_SPOT_PX,
		"a client's keys and mouse move only its own colonist (key %s, mouse %s, host moved %.1f px, client shows the host %.1f px off)"
		% [by_key, by_mouse, host.global_position.distance_to(host_at), theirs.distance_to(host_at)])


func _test_mining(main: Node) -> void:
	var world: World = main.world
	var guest: Player = main.coop.player(GUEST)
	var rock := _rock_near(world, world.find_building("crash_pod").cell)
	var hits: int = world.deposit_at(rock).hits
	await _place_guest(main, rock + Vector2i.LEFT, Vector2.RIGHT)
	await _ask("do wear_best_tool")
	var mined_at: Array[float] = []
	var note := func(cell: Vector2i, _item: String) -> void:
		if cell == rock:
			mined_at.append(GameClock.elapsed)
	world.deposit_mined.connect(note)
	await _ask("do hold p1_use")
	await _soon(func() -> bool: return mined_at.size() >= 3)
	await _ask("do release p1_use")
	world.deposit_mined.disconnect(note)
	var fastest := INF
	for i in range(1, mined_at.size()):
		fastest = minf(fastest, mined_at[i] - mined_at[i - 1])
	var expected := guest.hit_time("rock")
	await _second()
	var left: int = world.deposit_at(rock).get("hits", 0)
	check(mined_at.size() >= 3 and left == hits - mined_at.size() and absf(fastest - expected) <= HIT_SLACK,
		"holding use at a deposit on the client mines it in the host's run at the host's mining speed (%d hits, %.2f s each, the host's tool takes %.2f s)"
		% [mined_at.size(), fastest, expected])


## The untouched rock nearest `near` with room to stand left of it.
func _rock_near(world: World, near: Vector2i) -> Vector2i:
	var rocks := world.gen.deposits.keys().filter(func(c: Vector2i) -> bool:
		var deposit: Dictionary = world.gen.deposits[c]
		return deposit.type == "rock" and deposit.hits >= Items.DEPOSITS.rock.hits and world.colony.is_open(c + Vector2i.LEFT))
	rocks.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.distance_squared_to(near) < b.distance_squared_to(near))
	return rocks[0]


func _test_building_keys(main: Node, field: Vector2i) -> void:
	var world: World = main.world
	var guest: Player = main.coop.player(GUEST)
	var here := field + Vector2i(1, 1)
	var by_key := here + Vector2i.RIGHT
	var by_click := here + Vector2i(1, 2)
	guest.inventory.clear()
	guest.inventory.add("regolith", 2 * int(Buildings.def("crate").cost.regolith))
	await _place_guest(main, here, Vector2.RIGHT)
	await _tap("p1_build")
	var dock: bool = (await _ask("screen")).get("dock", false)
	await _ask("do card crate")
	await _tap("p1_use")
	var ghost := await _ask("screen")
	var untouched := world.building_at(by_key) == null
	await _tap("p1_use")
	var placed := await _soon(func() -> bool: return _crate_at(world, by_key) != null)
	await _ask("do click" + _on(by_click))
	var clicked := await _soon(func() -> bool: return _crate_at(world, by_click) != null)
	await _tap("p1_cancel")  # back to the build bar
	await _tap("p1_cancel")
	var closed: bool = (await _ask("screen")).get("placing", "?") == ""
	var paid := guest.inventory.count("regolith") == 0
	check(dock and ghost.get("ghost", false) and ghost.get("placing") == "crate" and ghost.get("ghost_error") == "" and untouched and placed and clicked and paid and closed,
		"the client's keys open its build menu, pick a crate and show its ghost, and the use key and a click each place one the host builds and charges (menu %s, ghost %s, key %s, click %s, paid %s, closed %s)"
		% [dock, ghost, placed, clicked, paid, closed])


func _crate_at(world: World, cell: Vector2i) -> Building:
	var b := world.building_at(cell)
	return b if b != null and b.id == "crate" else null


## Each key action #595 left out, one after the other on a crate and a smelter in the field.
func _test_other_keys(main: Node, field: Vector2i) -> void:
	var world: World = main.world
	var guest: Player = main.coop.player(GUEST)
	var missing: Array[String] = []
	var expect := func(what: String, done: Callable) -> void:
		if not await _soon(done):
			missing.append(what)
	var here := field + Vector2i(1, 1)
	var at := here + Vector2i.RIGHT  # the crate the test before this one placed
	var crate := _crate_at(world, at)
	guest.inventory.clear()
	crate.storage.clear()
	crate.storage.add("wood", 1)
	guest.inventory.slots[0] = {"id": "wood", "count": 4}
	await _place_guest(main, here, Vector2.RIGHT)
	await _tap("p1_quick_stack")
	await expect.call("quick stack", func() -> bool: return crate.storage.count("wood") == 5 and guest.inventory.count("wood") == 0)
	await _ask("do swatch " + SWATCH)
	await _tap("p1_use")
	await expect.call("paint", func() -> bool: return crate.paint_color == SWATCH)
	await _tap("p1_undo")
	await expect.call("undo paint", func() -> bool: return crate.paint_color == "")
	await _tap("p1_cancel")
	await _tap("p1_demolish")
	await _tap("p1_use")  # the client answers "Are you sure?" before it sends the request (#743)
	await expect.call("demolish", func() -> bool: return world.building_at(at) == null)
	await _tap("p1_undo")
	await expect.call("undo", func() -> bool: return _crate_at(world, at) != null and _crate_at(world, at).storage.count("wood") == 5)

	guest.inventory.clear()
	guest.inventory.add("regolith", 2 * int(Buildings.def("crate").cost.regolith))
	await _tap("p1_build")
	await _ask("do card crate")
	await _tap("p1_use")
	var row := here + Vector2i(3, 2)
	await _ask("do stroke" + _on(row))
	await expect.call("place a row", func() -> bool: return _crate_at(world, row) != null and _crate_at(world, row + Vector2i.DOWN) != null)
	await _tap("p1_cancel")  # back to the build bar
	await _tap("p1_cancel")
	await _tap("p1_undo")
	await expect.call("undo a row", func() -> bool: return _crate_at(world, row) == null and _crate_at(world, row + Vector2i.DOWN) == null)

	guest.inventory.clear()
	guest.inventory.slots[0] = {"id": "wood", "count": 4}
	guest.inventory.slots[1] = {"id": "glass", "count": 2}
	await _second()
	await _ask("do drag_stack 0 1")
	await expect.call("drag to a taken slot", func() -> bool: return guest.inventory.slots[1].id == "wood" and guest.inventory.slots[0].id == "glass")
	await _ask("do drag_stack 0 3")
	await _second()
	await _ask("do drag_stack 0 3")
	await expect.call("drag to a free slot", func() -> bool: return guest.inventory.slots[0] == null and guest.inventory.slots[3] != null)

	var smelter: Machine = world.place_building("smelter", field + Vector2i(5, 1))
	guest.inventory.add(Items.CRYSTAL_AMBER, 1)
	await _place_guest(main, smelter.cell + Vector2i.LEFT, Vector2.RIGHT)
	await _tap("p1_use")
	await _ask("do panel_button change_button")
	await _second()
	await _ask("do panel_button iron_plate")
	await _ask("do panel_button queue_one")
	await expect.call("queue 1", func() -> bool: return smelter.queue.size() == 1 and int(smelter.queue[0].count) == 1)
	await _ask("do panel_button queue_many")
	await expect.call("queue 10", func() -> bool: return smelter.queue.size() == 1 and int(smelter.queue[0].count) == 11)
	await _ask("do panel_button Back")
	await _second()
	await _ask("do panel_button crystal_button")
	await expect.call("crystal", func() -> bool: return smelter.crystal == Items.CRYSTAL_AMBER and guest.inventory.count(Items.CRYSTAL_AMBER) == 0)
	guest.inventory.add("iron_ore", 4)
	await _second()
	await _ask("do panel_button load_button")
	await expect.call("load", func() -> bool: return smelter.inputs.get("iron_ore", 0) == 4 and guest.inventory.count("iron_ore") == 0)
	guest.inventory.slots[0] = {"id": "iron_ore", "count": 3}
	await _second()
	await _ask("do bag_slot 0")
	await expect.call("load one stack", func() -> bool: return smelter.inputs.get("iron_ore", 0) == 7 and guest.inventory.count("iron_ore") == 0)
	smelter.storage.add("iron_plate", 2)
	await _second()
	await _ask("do panel_button take_button")
	await expect.call("take", func() -> bool: return smelter.storage.count("iron_plate") == 0 and guest.inventory.count("iron_plate") == 2)
	var was_shared := world.power.legacy_shared_grid
	world.power.legacy_shared_grid = true
	for i in 3:
		world.place_building("solar", field + Vector2i(1 + i, 4))
	await _second()
	await _ask("do panel_button overdrive_switch")
	await expect.call("overdrive", func() -> bool: return smelter.overdrive)
	var hub := world.place_building("drone_hub", smelter.cell + Vector2i(0, 3)) as DroneHub
	for item: String in Buildings.upgrade_of("drone_hub").cost:
		guest.inventory.add(item, Buildings.upgrade_of("drone_hub").cost[item])
	hub.prev_interact(guest)
	await _second()
	await _ask("do panel_button refill_switch")
	await expect.call("drone refill", func() -> bool: return not smelter.auto_restock)
	smelter.auto_restock = true
	world.remove_building(hub.cell)
	world.power.legacy_shared_grid = was_shared
	for i in 3:
		world.remove_building(field + Vector2i(1 + i, 4))
	await _second()  # the client sees the queue before it presses the button that clears it
	await _ask("do panel_button clear_button")
	await expect.call("clear queue", func() -> bool: return smelter.queue.is_empty())
	await _ask("do panel_button Close")
	smelter.inputs.clear()  # no plates left or made while the next test counts them
	smelter.storage.clear()

	var mailbox := world.find_building("mailbox")
	world.letters.read.clear()
	world.letters.claimed.clear()
	await _second()
	var unread := world.letters.unread_ids()
	var beside: Array = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN].filter(
		func(side: Vector2i) -> bool: return world.colony.is_open(mailbox.cell + side))
	await _place_guest(main, mailbox.cell + beside[0], Vector2(-beside[0]))
	var floats: Dictionary = (await _ask("screen")).get("mail", {})
	if floats.is_empty() or floats != mailbox.call("waiting_mail"):
		missing.append("the same mail above the mailbox, client %s" % floats)
	await _tap("p1_use")
	await expect.call("mark letter read", func() -> bool: return not unread.is_empty() and world.letters.read.has(unread[0]))
	var reader: bool = (await _ask("screen")).get("reader", false)
	await _tap("p1_build")  # closes it
	check(missing.is_empty() and reader and not _client_log().contains("SCRIPT ERROR"),
		"quick stack, demolish, undo, paint, the buttons of a machine's panel (queue 1 and 10, crystal, load, take, overdrive, drone refill, clear), loading a bag stack, mark letter read and dragging bag slots on the client all reach the host, and the client floats the host's mail above the mailbox (missing: %s, postcard reader open: %s)" % [missing, reader])


func _test_use_key_on_machine(main: Node, field: Vector2i) -> void:
	var world: World = main.world
	var guest: Player = main.coop.player(GUEST)
	var smelter := world.building_at(field + Vector2i(5, 1)) as Machine
	for s in world.colony.settlers:
		s.set_job("prospector")  # a hauler takes plates away before the guest does
	smelter.storage.add("iron_plate", 3)
	guest.inventory.clear()
	await _place_guest(main, smelter.cell + Vector2i.LEFT, Vector2.RIGHT)
	await _tap("p1_use")
	var took := await _soon(func() -> bool: return guest.inventory.count("iron_plate") == 3 and smelter.storage.count("iron_plate") == 0)
	await _second()
	var after_taking: Vector2i = (await _ask("screen")).get("recipes", smelter.cell)
	await _tap("p1_use")
	await _second()
	var when_empty: Vector2i = (await _ask("screen")).get("recipes", Player.NO_CELL)
	await _tap("p1_cancel")
	check(took and after_taking == Player.NO_CELL and when_empty == smelter.cell and guest.panel_building == null,
		"the use key on a machine that hands over its output opens no panel on the client, and on an empty one it does (took %s, panel then %s, panel when empty %s)"
		% [took, after_taking != Player.NO_CELL, when_empty == smelter.cell])


## #251: the joined player names a crate, and a name the host writes reaches them.
func _test_naming(main: Node, field: Vector2i) -> void:
	var world: World = main.world
	var here := field + Vector2i(1, 1)
	var crate := world.place_building("crate", here + Vector2i.UP)
	await _place_guest(main, here, Vector2.UP)
	await _second()
	await _ask("do shift_use" + _on(crate.cell))
	await _second()
	await _ask("do write_name " + NEW_NAME)
	var written := await _soon(func() -> bool: return crate.given_name() == NEW_NAME)
	var sign_post := world.place_building("sign_post", here + Vector2i.LEFT)
	sign_post.set_given_name(COLONY_NAME)
	await _second()
	var theirs: Dictionary = (await _ask("buildings")).get("buildings", {})
	var crate_seen: String = theirs.get(crate.cell, {}).get("name", "")
	var sign_seen: String = theirs.get(sign_post.cell, {}).get("name", "")
	check(written and crate_seen == NEW_NAME and sign_seen == COLONY_NAME,
		"a joined player names a crate through the host, and reads that name and the host's sign (%s, %s, %s)" % [written, crate_seen, sign_seen])
	world.remove_building(crate.cell)
	world.remove_building(sign_post.cell)


## #684: the lens is fitted by the host's scan, and the client's own ring must reach as far.
func _test_lens_scan(main: Node, field: Vector2i) -> void:
	var guest: Player = main.coop.player(GUEST)
	guest.inventory.clear()
	guest.inventory.add(Scanner.ITEM, 1)
	guest.inventory.add(Scanner.LENS_ITEM, 1)
	await _place_guest(main, field + Vector2i(1, 1), Vector2.RIGHT)
	await _tap("p1_scan")
	var drawn: int = (await _ask("screen")).get("scan_range", 0)
	check(guest.scanner.pulse_range == Scanner.LENS_RANGE and drawn == Scanner.LENS_RANGE,
		"the first scan after fitting a focus lens reaches 45 cells on the client as on the host (host %d, client %d)" % [guest.scanner.pulse_range, drawn])


## #1009: the guest picks an ore on the client, and the pulse the host fires for it points there and marks it.
func _test_ore_choice(main: Node, field: Vector2i) -> void:
	var world: World = main.world
	var guest: Player = main.coop.player(GUEST)
	guest.inventory.clear()
	guest.inventory.add(Scanner.ITEM, 1)
	await _place_guest(main, field + Vector2i(1, 1), Vector2.RIGHT)
	await _second()  # the client hears of the scanner in its bag
	await _tap("p1_scan_ore")
	await _tap("p1_down")
	await _tap("p1_use")
	var type := OreScreen.minerals_of(world)[0]
	var target := Scanner.nearest_of(world, world.cell_of(guest.global_position), type)
	world.prospected.clear()
	guest.scanner.cooldown_left = 0.0
	await _tap("p1_scan")
	await _second()
	var theirs := await _ask("screen")
	var marks: Array = theirs.get("marks", [])
	check(theirs.get("ore") == type and guest.scanner.choice == type and theirs.get("arrow") == target
		and guest.scanner.arrow_target == target and world.prospected.get(target, "") == type and marks.has(target),
		"a joined player picks an ore: the host's pulse marks the nearest one and the client's arrow points to it (%s, %s, host %s, client %s)" % [
		type, target, guest.scanner.arrow_target, theirs.get("arrow")])


## #684: a row whose start is past the build range places nothing, as a press past it does.
## #694: the client's colonist walks ahead of the host's copy, so a cell at the edge of range on the client's screen
## can be one cell past it on the host.
func _test_edge_of_range(main: Node, field: Vector2i) -> void:
	var world: World = main.world
	var guest: Player = main.coop.player(GUEST)
	var here := field + Vector2i(1, 1)
	await _place_guest(main, here, Vector2.RIGHT)
	var reach := int(guest.build_range())
	var side := _side_past_range(world, here, reach)
	var ahead := here + side * (reach + 1)
	guest.inventory.clear()
	guest.inventory.add("regolith", 3 * int(Buildings.def("crate").cost.regolith))
	await _second()
	await _ask("do place crate" + _on(ahead))
	await _second()
	var pressed := _crate_at(world, ahead) != null
	await _ask("do ask_demolish" + _on(ahead))
	await _second()
	var removed := _crate_at(world, ahead) == null
	await _ask("do row%s%s" % [_on(ahead), _on(here + side * reach)])
	await _second()
	var dragged := _crate_at(world, ahead) != null
	check(pressed and removed and dragged,
		"a walking client's press, demolish and drag one cell past the host's range are done (%s, %s, %s)" % [pressed, removed, dragged])
	var far := here + side * (reach + 2)
	await _ask("do place crate" + _on(far))
	await _second()
	var told := await _last_told()
	check(_crate_at(world, far) == null and told == Requests.TOO_FAR,
		"a hand-made press two cells past the range is refused (told \"%s\")" % told)
	if dragged:
		world.remove_building(ahead)
	await _tap("p1_cancel")  # the client is still placing


## A side of `here` with three free cells across the edge of the build range.
func _side_past_range(world: World, here: Vector2i, reach: int) -> Vector2i:
	for dir: Vector2i in [Vector2i.LEFT, Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN]:
		if range(reach, reach + 3).all(func(i: int) -> bool: return world.placement_error("crate", here + dir * i, 0) == ""):
			return dir
	return Vector2i.DOWN


func _test_row_range(main: Node, field: Vector2i) -> void:
	var world: World = main.world
	var guest: Player = main.coop.player(GUEST)
	var here := field + Vector2i(1, 1)
	await _place_guest(main, here, Vector2.RIGHT)
	var reach := int(guest.build_range())
	var side := _side_past_range(world, here, reach)
	var to := here + side * reach
	var from := here + side * (reach + 3)
	guest.inventory.clear()
	guest.inventory.add("regolith", 3 * int(Buildings.def("crate").cost.regolith))
	await _second()
	var before := world.buildings.size()
	await _ask("do row%s%s" % [_on(to), _on(from)])
	await _second()
	var told := await _last_told()
	check(world.buildings.size() == before and told == Requests.TOO_FAR,
		"a row that starts past the build range places nothing and says so (%d built, told \"%s\")" % [world.buildings.size() - before, told])
	# Dragged at the edge of range while walking a cell away: the start is the cell the cursor was on before the step.
	await _ask("do row%s%s" % [_on(to), _on(here + side * (reach + 1))])
	await _second()
	check(_crate_at(world, to) != null,
		"a drag while walking at the edge of the build range lays its next cell, as on the host (%d built)" % (world.buildings.size() - before))


## #684: the host's stroke ends when the materials do, with one message.
func _test_stroke_runs_out(main: Node, field: Vector2i) -> void:
	var world: World = main.world
	var guest: Player = main.coop.player(GUEST)
	var start := field + Vector2i(3, 0)
	guest.inventory.clear()
	guest.inventory.add("regolith", int(Buildings.def("crate").cost.regolith))
	await _place_guest(main, field + Vector2i(1, 1), Vector2.RIGHT)
	var before := _shortages((await _ask("sections")).get("told", []))
	await _tap("p1_build")
	await _ask("do card crate")
	await _tap("p1_use")
	await _ask("do drag" + _on(start))
	await _second()
	var said := _shortages((await _ask("sections")).get("told", [])) - before
	check(_crate_at(world, start) != null and said == 1,
		"a stroke that runs out of materials says so once on the client, as on the host (said %d times)" % said)
	await _tap("p1_cancel")  # back to the build bar
	await _tap("p1_cancel")


func _shortages(told: Array) -> int:
	return told.filter(func(text: String) -> bool: return text.begins_with("Need ")).size()


## #684: the client's build dock and settler card take turns, and the goal hint steps aside, as on the host.
func _test_panel_overlap(main: Node, field: Vector2i) -> void:
	await _place_guest(main, field + Vector2i(1, 1), Vector2.RIGHT)
	await _tap("p1_build")
	var open := await _ask("screen")
	await _ask("do settler_card")
	await _second()
	var carded := await _ask("screen")
	await _tap("p1_build")
	var reopened := await _ask("screen")
	check(open.get("goal_hint_hidden", false) and carded.get("settler_card", false) and not carded.get("dock", true)
		and reopened.get("dock", false) and not reopened.get("settler_card", true),
		"the client's build menu hides the goal hint and only one of it and the settler card stays open (hint hidden %s, menu %s under card %s, card %s under menu %s)"
		% [open.get("goal_hint_hidden"), carded.get("dock"), carded.get("settler_card"), reopened.get("settler_card"), reopened.get("dock")])
	await _tap("p1_cancel")


## #1109: the bulletin board opened, used and closed with the joined player's own keys.
func _test_board(main: Node) -> void:
	var world: World = main.world
	var host: Player = main.coop.player(1)
	var guest: Player = main.coop.player(GUEST)
	for task: Dictionary in world.daily.tasks:  # more than one to claim, so a second claim would show
		task.progress = task.count
		task.claimed = false
	var claimed := func() -> int: return world.daily.tasks.filter(func(t: Dictionary) -> bool: return t.claimed).size()
	var host_open: Array[String] = []  # where the host's run showed the board or a log, after which press
	var look := func(after: String) -> void:
		if guest.log_open or guest.board_open:
			host_open.append("guest's copy after " + after)
		if host.log_open or host.board_open or (main.hud.colony_log as ColonyLog).visible:
			host_open.append("host's log after " + after)
	var board := world.find_building(DailyTasks.BOARD_ID)
	await _place_guest(main, board.cell + Vector2i.DOWN, Vector2.UP)
	await _tap("p1_use")
	await _second()  # a claim sent by the opening press would be here by now
	var opened: bool = (await _ask("screen")).get("board", false) and claimed.call() == 0
	look.call("the opening press")
	await _tap("p1_use")
	await _second()  # so would a second claim
	var claims: int = claimed.call()
	look.call("the claiming press")
	await _tap("p1_cancel")
	await _second()
	var closed: bool = not (await _ask("screen")).get("board", true)
	look.call("cancel")
	check(opened and claims == 1 and closed,
		"a joined player opens the bulletin board with use, which claims nothing, the next press claims one task on the host and cancel closes it (opened %s, claimed %d, closed %s)"
		% [opened, claims, closed])
	check(host_open.is_empty(), "while a joined player reads the board, the host's copy of them and the host's own log stay closed %s" % [host_open])


func _client_log() -> String:
	return FileAccess.get_file_as_string(ProjectSettings.globalize_path(CLIENT_DIR).path_join("client.log"))
