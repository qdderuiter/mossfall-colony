extends "res://tests/features/test_requests.gd"
## The client's own colonist walks ahead of the host (#598): this process hosts and answers late, tests/net_client.gd
## presses the keys and keeps the trail of its colonist, one spot per physics tick.

const ADDED_MS := 100  # on top of the real round trip
const MAX_FRAMES := 2  # from the key press to the first movement
const BLOCKED_FRAMES := 60  # two cells and then some, against whatever stands there
const EASED_PX := 20.0
const LEAPT_PX := 40.0
const FUEL_CELLS := 5
const TRIP_CELLS := 14.0  # between the two beacons
const ROOTED_FRAMES := 15  # until the client has heard that it is travelling
const PRESS_FRAMES := 10
const NEAR_PX := 0.01
const WALL_AT := Vector2(-10000, -10000)  # off the map


## Holds every mover message back for ADDED_MS. To the client that is the same as a slow way there and back.
class SlowStream extends MoverStream:
	var shortest_ms := INF  # the least any message waited
	var _waiting: Array = []  # [when it was packed, peer, data]

	func reset() -> void:
		super()
		_waiting.clear()

	func _process(delta: float) -> void:
		super(delta)
		while not _waiting.is_empty() and Time.get_ticks_msec() - int(_waiting[0][0]) >= ADDED_MS:
			var late: Array = _waiting.pop_front()
			shortest_ms = minf(shortest_ms, Time.get_ticks_msec() - int(late[0]))
			super._send_records(late[1], late[2])

	func _send_records(peer: int, data: PackedByteArray) -> void:
		_waiting.append([Time.get_ticks_msec(), peer, data])


func _run_tests() -> bool:
	await _test_prediction()
	return true


func _test_prediction() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	for item: String in Items.ITEMS:
		world.note_item(item)
	var session := NetSession.of(get_tree())
	var stream := SlowStream.new()
	session.movers.free()
	session.movers = stream
	session.add_child(stream)
	var joined := session.host_run(main, 0, LOOPBACK) == OK and not (await _client([])).is_empty()
	check(joined, "a client joins over a slow connection")
	if joined:
		GameClock.set_speed_index(1)
		var field := _open_block(world, FIELD, 3)
		await _test_moves_at_once(main, field, stream)
		await _test_obstacles(main, field)
		await _test_blocked_correction()
		await _test_corrections(main)
	await _end_run(main)
	session.free()  # the next test gets a session with the real stream


func _test_moves_at_once(main: Node, field: Vector2i, stream: SlowStream) -> void:
	await _place_guest(main, field + Vector2i(1, 1), Vector2.RIGHT)
	var trail := await _hold_right()
	await _ask("do release p1_right")
	var frames := _first_step(trail)
	check(stream.shortest_ms >= ADDED_MS and frames >= 1 and frames <= MAX_FRAMES,
		"with %d ms of added round trip the client's colonist moves %d frame(s) after the key press (at most %d)" % [ADDED_MS, frames, MAX_FRAMES])


func _test_obstacles(main: Node, field: Vector2i) -> void:
	var world: World = main.world
	var guest: Player = main.coop.player(GUEST)
	var crate := field + Vector2i(5, 1)
	world.place_building("crate", crate)
	var obstacles := {
		"building": crate,
		"deposit": _nearest_blocking(world, func(c: Vector2i) -> bool: return world.deposit_at(c).get("type", "") == "rock"),  # a tree is thin enough to slip past
		"water": _nearest_blocking(world, world.is_water),
	}
	var worst := 0.0
	var is_blocked := true
	var told: Array[String] = []
	for what: String in obstacles:
		var cell: Vector2i = obstacles[what]
		await _place_guest(main, cell + Vector2i.LEFT * 2, Vector2.RIGHT)
		var trail := await _hold_right()
		await _ask("do release p1_right")
		await _second()
		var here := guest.global_position
		var theirs: Vector2 = (await _ask("movers")).get("at", {}).get("player %d" % GUEST, Vector2.INF)
		var farthest := -INF  # the client must run into it by itself, not be fetched back out of it
		for spot: Vector2 in trail.get("spots", []):
			farthest = maxf(farthest, spot.x)
		is_blocked = is_blocked and here.x < world.center_of(cell).x and farthest <= here.x + SAME_SPOT_PX
		worst = maxf(worst, theirs.distance_to(here))
		told.append("%s %.2f px, stopped %.0f px before its middle, went %.2f px too far"
			% [what, theirs.distance_to(here), world.center_of(cell).x - here.x, maxf(farthest - here.x, 0.0)])
	check(is_blocked and worst <= SAME_SPOT_PX,
		"after walking into a building, a deposit and water the client's colonist rests within 1 px of the host's (%s)" % ", ".join(told))


## #1023: a correction does not push a walking colonist into what stops it.
func _test_blocked_correction() -> void:
	var wall := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2.ONE * World.TILE
	shape.shape = box
	wall.add_child(shape)
	wall.position = WALL_AT
	add_child(wall)
	var walker := Player.new()
	add_child(walker)
	walker.set_physics_process(false)
	var touching := WALL_AT.x - World.TILE / 2.0 - walker.body_shape.radius
	walker.global_position = Vector2(touching - 1.0, WALL_AT.y)
	walker.velocity = Vector2.RIGHT
	await get_tree().physics_frame  # until then the physics server does not know the wall
	await get_tree().physics_frame
	var prediction := Prediction.new()
	prediction.note(walker, true)
	prediction.correct(Engine.get_physics_frames(), walker.global_position + Vector2(EASED_PX, 0.0))
	prediction.settle(Prediction.EASE_SECONDS)
	var past := walker.global_position.x - touching
	check(past <= SAME_SPOT_PX and past > -SAME_SPOT_PX,
		"a correction stops a walking colonist at a wall (%.2f px past touching it)" % past)
	walker.free()
	wall.free()


func _test_corrections(main: Node) -> void:
	var walker := Player.new()
	add_child(walker)
	walker.set_physics_process(false)
	var prediction := Prediction.new()
	prediction.note(walker, false)
	prediction.correct(Engine.get_physics_frames(), Vector2(EASED_PX, 0.0))
	var eased: Array[float] = [walker.position.x]
	for i in 2:
		prediction.settle(Prediction.EASE_SECONDS / 2.0)
		eased.append(walker.position.x)
	prediction.correct(Engine.get_physics_frames(), Vector2(EASED_PX + LEAPT_PX, 0.0))
	var leapt := walker.position.x
	walker.free()

	var trip := await _beacon_trip(main)
	var is_eased := Prediction.EASE_SECONDS == 0.1 and eased[0] == 0.0 and absf(eased[1] - EASED_PX / 2.0) < NEAR_PX and absf(eased[2] - EASED_PX) < NEAR_PX
	check(is_eased and absf(leapt - EASED_PX - LEAPT_PX) < NEAR_PX and trip.size() == 1 and trip[0] >= (TRIP_CELLS - 2.0) * World.TILE,
		"a correction of 20 px is halfway after 50 ms and done after 100 ms, one of 40 px is done at once, and beacon travel is one jump on the client (px per move: %s)" % [trip])


## Sends the guest from one beacon to another while the client holds a key, and returns every move its colonist made there, in px.
func _beacon_trip(main: Node) -> Array[float]:
	var world: World = main.world
	var guest: Player = main.coop.player(GUEST)
	var block := _open_block(world, POLE_BLOCK, 8)
	var from := world.place_building("beacon", block + Vector2i(1, 1)) as Beacon
	var to := world.place_building("beacon", from.cell + Vector2i(roundi(TRIP_CELLS), 0)) as Beacon
	world.place_building("power_pole", to.cell + Vector2i.RIGHT)
	world.place_building("solar", to.cell + Vector2i(2, 0))
	guest.inventory.add(BeaconTravel.FUEL, FUEL_CELLS)
	await _place_guest(main, from.cell + Vector2i.DOWN, Vector2.UP)
	await _ask("mark")
	var said := guest.travel.start(guest, from, to)
	if not guest.travel.is_active():
		print("  no trip: ", said)
	for i in ROOTED_FRAMES:
		await _frame()
	await _ask("do hold p1_right")
	for i in PRESS_FRAMES:
		await _frame()
	await _ask("do release p1_right")
	await _soon(func() -> bool: return not guest.travel.is_active())
	await _second()
	var moves: Array[float] = []
	var spots: Array = (await _ask("trail")).get("spots", [])
	for i in range(1, spots.size()):
		var move: float = (spots[i] as Vector2).distance_to(spots[i - 1])
		if move > NEAR_PX:
			moves.append(move)
	return moves


## The client's trail from just before it holds the right key until BLOCKED_FRAMES later; it still holds it then.
func _hold_right() -> Dictionary:
	await _ask("mark")
	await _ask("do hold p1_right")
	for i in BLOCKED_FRAMES:
		await _frame()
	return await _ask("trail")


## How many physics ticks after the key press the client's colonist first moved, 0 when it never did.
func _first_step(trail: Dictionary) -> int:
	var spots: Array = trail.get("spots", [])
	for i in range(1, spots.size()):
		if spots[i] != spots[0]:
			return int(trail.ticks[i]) - int(trail.pressed) - 1  # a spot is noted before its tick moves anyone
	return 0


## The cell nearest the pod for which `is_solid` holds, with two open cells left of it.
func _nearest_blocking(world: World, is_solid: Callable) -> Vector2i:
	var near := world.find_building("crash_pod").cell
	var best := Player.NO_CELL
	for y in WorldGen.BASE_GRID:
		for x in WorldGen.BASE_GRID:
			var c := Vector2i(x, y)
			if is_solid.call(c) and world.colony.is_open(c + Vector2i.LEFT) and world.colony.is_open(c + Vector2i.LEFT * 2) \
					and (best == Player.NO_CELL or c.distance_squared_to(near) < best.distance_squared_to(near)):
				best = c
	return best
