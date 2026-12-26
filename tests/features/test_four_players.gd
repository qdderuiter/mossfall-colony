extends "res://tests/features/test_requests.gd"
## Four players online (#790): this process hosts and three tests/net_client.gd processes join one after another, leave
## and come back. The rover (#197) and the trade ship (#199) are used from a client on the way.

const CLIENTS := 3
const WATCHDOG := "watchdog=600"  # four games take turns on one PC
const DRIVE_FRAMES := 40
const NEAR_PX := 4.0
const TRADE_HOUR := 10.0
const TRADE_DAY := 2
const AWAY := Vector2i(20, 0)  # where the host stands while the others join


func _run_tests() -> bool:
	await _test_four()
	for i in range(1, CLIENTS + 2):
		_remove_dir(ProjectSettings.globalize_path(_dir_of(i)))
	return true


func _dir_of(client: int) -> String:
	return "%s_%d" % [CLIENT_DIR, client]


func _join_as(client: int) -> bool:
	_client_dir = _dir_of(client)
	var extra: Array[String] = [WATCHDOG]
	return not (await _client(extra)).is_empty()


## The player numbers client `client` has, sorted.
func _seats_of(client: int) -> Array:
	_client_dir = _dir_of(client)
	var seats: Array = (await _ask("sections")).get("players", {}).keys()
	seats.sort()
	return seats


## How far client `client` has any player from where the host has them, INF when the two differ in who there is.
func _apart(main: Node, client: int) -> float:
	_client_dir = _dir_of(client)
	var theirs: Dictionary = (await _ask("movers")).get("at", {})
	var worst := 0.0
	for p: Player in main.coop.players():
		var at: Vector2 = theirs.get("player %d" % p.player_index, Vector2.INF)
		worst = maxf(worst, at.distance_to(p.global_position))
	return worst


func _host_seats(main: Node) -> Array:
	return main.coop.players().map(func(p: Player) -> int: return p.player_index)


func _test_four() -> void:
	var main := await _colony_run()
	var world: World = main.world
	var session := NetSession.of(get_tree())
	var pod := world.find_building("crash_pod")
	main.coop.player(1).global_position = world.center_of(pod.cell + AWAY)
	var joined := session.host_run(main, 0, LOOPBACK) == OK
	for i in range(1, CLIENTS + 1):
		joined = joined and await _join_as(i)
	check(joined and _host_seats(main) == [1, 2, 3, 4], "three clients join one after another as players 2, 3 and 4 %s" % [_host_seats(main)])
	if not joined:
		await _end_run(main)
		return
	GameClock.set_speed_index(1)
	await _second()
	var cells := {}
	for p: Player in main.coop.players():
		cells[world.cell_of(p.global_position)] = true
	var by_pod: bool = main.coop.players().slice(1).all(func(p: Player) -> bool:
		return Vector2(world.cell_of(p.global_position) - pod.cell).length() <= Coop.SPAWN_CELLS)
	check(cells.size() == 4 and by_pod, "a new player online appears by the pod, on a cell of their own, wherever the host is")
	for i in range(1, CLIENTS + 1):
		var seats := await _seats_of(i)
		var apart := await _apart(main, i)
		check(seats == [1, 2, 3, 4] and apart <= NEAR_PX,
			"client %d sees all four players where the host has them (%s, %.1f px)" % [i, seats, apart])
	check(main.coop.join_remote(9999) == 0 and main.coop.free_index() == 0, "a fifth player finds the colony full")

	var field := _open_block(world, FIELD, 3)
	await _test_rover(main, field)
	await _test_trade(main, field)

	_client_dir = _dir_of(1)
	_let_client_quit()
	var left := await _soon(func() -> bool: return _host_seats(main) == [1, 3, 4])
	await _second()
	check(left and await _seats_of(2) == [1, 3, 4] and await _seats_of(3) == [1, 3, 4],
		"when a player leaves, the others drop them and keep their own numbers")
	_client_dir = _dir_of(2)
	_let_client_quit()
	await _soon(func() -> bool: return _host_seats(main) == [1, 4])
	var back := await _join_as(CLIENTS + 1)
	await _second()
	var late := await _seats_of(CLIENTS + 1)
	var old := await _seats_of(3)
	check(back and _host_seats(main) == [1, 2, 4] and late == [1, 2, 4] and old == [1, 2, 4],
		"a player who joins past an empty number sees every number right (host %s, new %s, old %s)" % [_host_seats(main), late, old])
	await _end_run(main)


## Player 4, the third client, drives.
func _test_rover(main: Node, field: Vector2i) -> void:
	var world: World = main.world
	var driver: Player = main.coop.player(4)
	var rover := world.place_building(Rover.ID, field + Vector2i(3, 1))
	await _place_guest_as(main, driver, field + Vector2i(2, 1), Vector2.RIGHT)
	_client_dir = _dir_of(CLIENTS)
	await _ask("do press use" + _on(rover.cell))
	# The first press opens the rover's panel, the second is Drive.
	await _second()
	await _tap("p1_use")
	var boarded := await _soon(func() -> bool: return driver.rover.is_driving())
	var start := driver.global_position
	await _ask("do hold p1_down")
	for i in DRIVE_FRAMES:
		await _frame()
	await _ask("do release p1_down")
	await _second()
	var driven := driver.global_position.distance_to(start)
	var mine := await _apart(main, CLIENTS)
	var others := await _apart(main, 1)
	check(boarded and driven > World.TILE and mine <= NEAR_PX and others <= NEAR_PX,
		"a client drives the rover and every screen agrees where (boarded %s, %.0f px, %.1f and %.1f px off)" % [boarded, driven, mine, others])
	_client_dir = _dir_of(CLIENTS)
	await _tap("p1_use")
	var parked := await _soon(func() -> bool: return not driver.rover.is_driving() and world.find_building(Rover.ID) != null)
	await _second()
	_client_dir = _dir_of(1)
	var at := world.find_building(Rover.ID).cell if parked else Player.NO_CELL
	check(parked and (await _ask("built")).get("buildings", {}).has(at), "getting out parks the rover on every screen")


func _place_guest_as(main: Node, guest: Player, cell: Vector2i, facing: Vector2) -> void:
	_stand(main.world, guest, cell, facing)
	await _second()


## Player 4 trades.
func _test_trade(main: Node, field: Vector2i) -> void:
	var world: World = main.world
	var buyer: Player = main.coop.player(4)
	var pad := world.place_building(Trade.PAD_ID, _spot_near(world, Trade.PAD_ID, field + Vector2i(0, 6)))
	GameClock.elapsed = GameClock.DAY_LENGTH * (TRADE_DAY - 1 + TRADE_HOUR / 24.0 - GameClock.START_TIME)
	GameClock.sync_day()
	var offer := world.trade.offers()[0]
	buyer.inventory.clear()
	for item: String in offer.give:
		buyer.inventory.add(item, offer.give[item])
	await _place_guest_as(main, buyer, pad.cell + Vector2i.LEFT, Vector2.RIGHT)
	_client_dir = _dir_of(CLIENTS)
	await _ask("do press use" + _on(pad.cell))
	await _second()
	var open: bool = (await _ask("screen")).get("trade", false)
	await _tap("p1_use")
	var traded := await _soon(func() -> bool: return world.trade.is_taken(offer.id))
	await _second()
	var theirs: Dictionary = (await _ask("sections")).get("players", {}).get(4, {})
	check(open and traded and theirs.get("inventory", []) == buyer.inventory.to_save(),
		"a client opens the trade screen and trades, and gets the goods (open %s, traded %s)" % [open, traded])
	await _tap("p1_cancel")
