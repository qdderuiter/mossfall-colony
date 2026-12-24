extends "res://tests/features/test_mover_stream.gd"
## Streamed world edits (#593): this process hosts and tests/net_client.gd shows it. The client's `snapshot()` and
## the pickups on its ground are compared with the host's.

const LOAD_MS := 3000  # the client stays busy loading this long after it has the snapshot
const PARTS: Array[String] = ["deposits", "forestry", "forage", "finds"]  # the snapshot keys the ticket names
const DROP := "regolith"
const DROP_CELLS := 8  # from the nearer player, well past Pickup.MAGNET_CELLS
const BESIDE_PX := 80.0  # both players stand this close to the drop, inside Pickup.MAGNET_RANGE
const APART_PX := 40.0  # and this far from each other
const SAPLINGS := 40  # over the bandwidth budget at the old cost (#710)
const SAPLING_SECONDS := 10.0  # game seconds a send rate is measured over: two growth messages
const MAX_SAPLING_BYTES := 30.0  # a second for each growing sapling; about 370 before #710


func _run_tests() -> bool:
	await _test_world_events()
	return true


func _test_world_events() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	var session := NetSession.of(get_tree())
	var hosted := session.host_run(main, 0, LOOPBACK) == OK
	var edited: Array[bool] = []  # filled by `_edit_while_loading`
	_edit_while_loading(main, edited)
	var joined := await _client(["block_ms=%d" % LOAD_MS])

	var theirs := await _ask("world")
	var mine := NET_CLIENT.Map.of(main)
	check(hosted and not joined.is_empty() and edited == ([true] as Array[bool]) and _same(mine, theirs, PARTS)
		and theirs.snapshot.pickups.size() == 1,
		"a rock mined out, a sapling planted, a plant picked and a pickup dropped while the client loaded are there once it has loaded")

	_edit(main)
	GameClock.set_speed_index(1)  # the other saplings grow a little
	for i in FPS:
		await _frame()
	theirs = await _stopped_world()
	mine = NET_CLIENT.Map.of(main)
	var grown := (mine.snapshot.forestry.trees as Array).size()
	check(_same(mine, theirs, PARTS) and grown == 1 and not (mine.snapshot.forestry.saplings as Array).is_empty(),
		"mining out a deposit, felling a tree, planting and growing saplings, picking a plant and collecting a find give equal deposits, forestry, forage and finds (%s)"
		% [PARTS.map(func(key: String) -> String: return "%s %d" % [key, _count(mine.snapshot[key])])])

	await _test_pickup(main)
	await _test_meteor(main)
	await _test_comet(main)
	await _test_sapling_bandwidth(main)
	await _end_run(main)
	session.free()  # the next test gets a session with the real streams


## The host edits the map once the client has its snapshot and has not asked for more, so it is still loading.
func _edit_while_loading(main: Node, done: Array[bool]) -> void:
	var session := NetSession.of(get_tree())
	await _until(func() -> bool: return main.coop.player(2) != null)
	var world: World = main.world
	var loading := session.events._watchers.is_empty()
	_mine_out(world, "rock")
	world.forestry.plant(_plantable(world))
	world.pick_plant(world.forage.plants.keys()[0])
	(main.coop.player(1) as Player)._spawn_pickup(DROP, _far_spot(main))
	done.append(loading and session.events._watchers.is_empty())


## One of each edit the ticket names, made by the host.
func _edit(main: Node) -> void:
	var world: World = main.world
	_mine_out(world, "rock")
	var tree: Array = world.gen.deposits.keys().filter(func(c: Vector2i) -> bool: return Items.is_tree(world.gen.deposits[c].type))
	while not world.deposit_at(tree[0]).is_empty():
		world.hit_deposit(tree[0])
	var part: Vector2i = world.gen.deposits.keys().filter(func(c: Vector2i) -> bool: return world.gen.deposits[c].type == "iron")[0]
	world.hit_deposit(part)  # one hit, so it stands with fewer hits
	var host: Player = main.coop.player(1)
	host.inventory.add(Forestry.SAPLING_ITEM, 2)
	for i in 2:
		host.target_cell = _plantable(world)
		host.plant_sapling()
	world.forestry.saplings[host.target_cell] = Forestry.GROW_DAYS  # grows on the next tick of the clock
	world.pick_plant(world.forage.plants.keys()[1])
	world.collect_find(world.finds.spots.keys()[0])


func _test_pickup(main: Node) -> void:
	var mine := NET_CLIENT.Map.of(main)
	var theirs := await _ask("world")
	var same_pop: bool = mine.drops.size() == 1 and theirs.drops.size() == 1 \
		and theirs.drops[0].slice(0, 4) == mine.drops[0].slice(0, 4)
	var carried := _sum(mine.bags)
	GameClock.set_speed_index(1)
	for i in FPS:  # past the pop arc, with nobody in reach
		await _frame()
	var at: Vector2 = main.get_tree().get_nodes_in_group("pickups")[0].global_position
	for p: Player in main.coop.players():
		p.global_position = at + Vector2(BESIDE_PX, (p.player_index - 1) * APART_PX)
	for i in FPS:
		await _frame()
	theirs = await _stopped_world()
	mine = NET_CLIENT.Map.of(main)
	check(same_pop and mine.drops.is_empty() and theirs.drops.is_empty() and _sum(mine.bags) == carried + 1
		and theirs.bags == mine.bags,  # the host's bags reach the client (#594), and the client collects nothing
		"a pickup shows on both screens with the host's pop direction and goes to one player only (host bags %s, client %s)" % [mine.bags, theirs.bags])


func _test_meteor(main: Node) -> void:
	var world: World = main.world
	world.spawn_meteor(1)
	await _frame()
	var theirs := await _stopped_world()
	var seen_falling: bool = theirs.falling.get("cell") == world.falling_meteor().cell
	world.land_meteor()
	theirs = await _stopped_world()
	var mine := NET_CLIENT.Map.of(main)
	check(seen_falling and theirs.falling.is_empty() and theirs.snapshot.weather.meteors == mine.snapshot.weather.meteors
		and theirs.snapshot.weather.craters == mine.snapshot.weather.craters and mine.snapshot.weather.meteors.size() == 1,
		"a meteor is seen falling on the client, then lands there with the host's deposit and crater")


## A comet on the host: the joined player sees the same night and the same crystals.
func _test_comet(main: Node) -> void:
	var world: World = main.world
	var before := GameClock.elapsed
	var day := Weather.first_day_of(world.gen.seed_value, "comet")
	GameClock.elapsed = ((Weather.start_hour("comet", day) + 1.0) / 24.0 - GameClock.START_TIME) * GameClock.DAY_LENGTH
	world._process(0.016)
	var theirs := await _stopped_world()
	var mine := NET_CLIENT.Map.of(main)
	check(mine.drops.size() == SkyEvents.COMET_CRYSTALS and theirs.drops.size() == mine.drops.size(),
		"a comet's crystals show on the joined player's screen too (%d of %d)" % [theirs.drops.size(), mine.drops.size()])
	GameClock.elapsed = before
	for p in get_tree().get_nodes_in_group("pickups"):
		p.remove_from_group("pickups")
		p.queue_free()
	await _stopped_world()


func _test_sapling_bandwidth(main: Node) -> void:
	var world: World = main.world
	await _sent_per_second()  # not measured: what the meteor test left to send goes out
	var without := await _sent_per_second()
	for i in SAPLINGS:
		world.forestry.plant(_plantable(world))
	await _stopped_world()  # the planting itself is not measured
	var growing := await _sent_per_second()
	var each := (growing - without) / SAPLINGS
	var theirs := await _stopped_world()
	check(each <= MAX_SAPLING_BYTES and _same(NET_CLIENT.Map.of(main), theirs, ["forestry"] as Array[String]),
		"%d growing saplings cost %.0f B/s each (at most %.0f; the host sends %.0f B/s with them, %.0f without) and the client has the host's growth once the clock stops"
		% [SAPLINGS, each, MAX_SAPLING_BYTES, growing, without])


## Bytes a second the host sends while the colony plays at 1x.
func _sent_per_second() -> float:
	var host := (multiplayer.multiplayer_peer as ENetMultiplayerPeer).host
	GameClock.set_speed_index(1)
	host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA)
	for i in roundi(SAPLING_SECONDS * FPS):
		await _frame()
	return host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA) / SAPLING_SECONDS


## Stops the clock, gives the messages SETTLE to arrive and returns what the client then shows.
func _stopped_world() -> Dictionary:
	GameClock.set_speed_index(0)
	for i in roundi(SETTLE * FPS):
		await _frame()
	return await _ask("world")


func _same(mine: Dictionary, theirs: Dictionary, keys: Array[String]) -> bool:
	var same := true
	for key: String in keys:
		if theirs.get("snapshot", {}).get(key) != mine.snapshot[key]:
			print("  %s: host %s\n  client %s" % [key, mine.snapshot[key], theirs.get("snapshot", {}).get(key)])
			same = false
	return same


## Rows in a snapshot part; forestry is three lists.
func _count(part: Variant) -> int:
	if part is Dictionary:
		return _sum((part as Dictionary).values().map(func(rows: Array) -> int: return rows.size()))
	return (part as Array).size()


func _sum(counts: Array) -> int:
	return counts.reduce(func(total: int, n: int) -> int: return total + n, 0)


func _mine_out(world: World, type: String) -> void:
	var cell: Vector2i = world.gen.deposits.keys().filter(func(c: Vector2i) -> bool: return world.gen.deposits[c].type == type)[0]
	while not world.deposit_at(cell).is_empty():
		world.hit_deposit(cell)


func _plantable(world: World) -> Vector2i:
	for r in range(2, WorldGen.BASE_GRID):
		for dx in range(-r, r + 1):
			var cell := world.gen.spawn_cell + Vector2i(dx, r)
			if world.forestry.can_plant(cell):
				return cell
	return Vector2i(-1, -1)


## Ground where nobody is near enough to pull a pickup.
func _far_spot(main: Node) -> Vector2:
	var world: World = main.world
	return world.center_of(world.gen.spawn_cell + Vector2i(DROP_CELLS, DROP_CELLS))
