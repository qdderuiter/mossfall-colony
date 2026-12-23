extends "res://tests/features/test_net_session.gd"
## Streamed movers (#591): this process hosts the spike's typical colony (#522) and tests/net_client.gd shows it.
## The client is asked what moves there, and that is compared by name with what moves here.

const NET_CLIENT := preload("res://tests/net_client.gd")
const TYPICAL := {"drill": 5, "shore_pump": 1, "smelter": 3, "refinery": 1, "fabricator": 1, "drone_hub": 3, "solar": 8,
	"battery": 4, "burner_gen": 1, "crate": 4, "silo": 1, "habitat": 3, "grow_dome": 1, "wind_turbine": 1}
const PANTRY := 10
const TRUCK_BLOCK := Vector2i(18, 3)  # open ground for two depots over a road that takes the truck about 4 s
const MOVERS := 19  # 2 players, 9 drones, 6 settlers, 2 animals
const DRONES := 9  # three hubs of three
const MAX_BYTES_PER_SECOND := 2500.0
const RATE_HZ := 20.0
const MAX_ERROR_PX := 1.0
const LOSS := 0.05
const WARM_UP := 8.0  # game seconds before the client joins, so drones and settlers are busy
const MEASURED := 20.0
const LOSSY := 10.0
const CHANGED := 2.0  # game seconds for a new mover to walk about
const SETTLE := 1.0  # seconds after everything stops
const FPS := 60  # the runner's --fixed-fps
const FRAME_MS := 16  # holds a host second at about a real one, so the client keeps up
const START_HOUR := 10.0  # settlers are out working


## Counts the payload the host sends and, with `loss` set, drops that share of the unreliable messages.
class LossyStream extends MoverStream:
	var bytes := 0
	var loss := 0.0
	var dropped := 0
	var _dice := RandomNumberGenerator.new()

	func _init() -> void:
		super()
		_dice.seed = 591

	func _send_roster(peer: int, list: Dictionary) -> void:
		bytes += var_to_bytes(list).size()
		super(peer, list)

	func _send_records(peer: int, data: PackedByteArray) -> void:
		bytes += data.size()
		if _dice.randf() < loss:
			dropped += 1
			return
		super(peer, data)


func _run_tests() -> bool:
	await _test_mover_stream()
	return true


func _test_mover_stream() -> void:
	check((WorldGen.MAX_GRID * World.TILE - 1) * MoverStream.QUANT <= MoverStream.MAX_COORD,
		"a mover anywhere on a Large map fits the wire format")
	var main := await _typical_run()
	var world: World = main.world
	await _play(main, WARM_UP)
	var session := NetSession.of(get_tree())
	var stream := LossyStream.new()
	session.movers.free()
	session.movers = stream
	session.add_child(stream)
	GameClock.set_speed_index(0)
	check(session.host_run(main, 0, LOOPBACK) == OK and not (await _client([])).is_empty(), "a client joins the typical colony")

	var sent_before := stream.bytes
	var ticks_before := stream._tick
	await _play(main, MEASURED)
	var rate := (stream.bytes - sent_before) / MEASURED
	var hz := (stream._tick - ticks_before) / MEASURED
	var theirs := await _stopped()
	var worst := _worst(NET_CLIENT.Movers.of(main), theirs)
	check(absf(hz - RATE_HZ) < 0.5 and theirs.get("at", {}).size() == MOVERS and rate <= MAX_BYTES_PER_SECOND and worst <= MAX_ERROR_PX,
		"at %.1f Hz, %d movers cost %.2f kB/s of payload (at most 2.5) and settle within %.2f px (at most 1)" % [hz, theirs.get("at", {}).size(), rate / 1000.0, worst])

	# A hub built and one removed (the first, so every later drone moves up the list), a settler gone, another arriving.
	var truck := _truck_route(world)  # with a loaded truck that drives off meanwhile
	var old_hub := world.find_building("drone_hub") as DroneHub
	var new_cell := _spot_near(world, "drone_hub", old_hub.cell)
	world.place_building("drone_hub", new_cell)
	world.remove_building(old_hub.cell)
	var gone: Settler = world.colony.settlers[0]
	var gone_name := gone.settler_name
	world.colony.remove_settler(gone)
	world.colony._next_arrival_day = GameClock.day_number()
	world.colony.arrive()
	var visitor := world.colony.visitor
	for p: Player in main.coop.players():
		p.add_buddy()
	await _play(main, CHANGED)
	theirs = await _stopped()
	var mine := NET_CLIENT.Movers.of(main)
	var arrived: bool = visitor != null and theirs.get("visitor") == visitor.settler_name
	var changed_worst := _worst(mine, theirs)
	var truck_drove := truck.moving or not truck.parked
	var drawn: bool = theirs.get("drone_models") == DRONES and not theirs.get("at", {}).has("settler " + gone_name)
	world.colony.accept_visitor()
	await _play(main, CHANGED)
	theirs = await _stopped()
	var moved_in: bool = theirs.get("visitor") == "" and theirs.get("residents") == world.colony.settlers.size()
	var housed_worst := _worst(NET_CLIENT.Movers.of(main), theirs)
	check(arrived and drawn and moved_in and theirs.get("drone_models") == DRONES and maxf(changed_worst, housed_worst) <= MAX_ERROR_PX,
		"a settler, two buddy bots and a new hub's drones appear, a removed hub's drones and settler disappear (arrived %s, moved in %s, worst %.2f, %.2f px)"
		% [arrived, moved_in, changed_worst, housed_worst])

	check(truck_drove and mine.at.has("truck %s" % HaulRoutes.home_of(truck)) and changed_worst <= MAX_ERROR_PX,
		"a haul truck of depots built after joining drives on the client too, within %.2f px" % changed_worst)

	stream.loss = LOSS
	await _play(main, LOSSY)
	theirs = await _stopped()
	mine = NET_CLIENT.Movers.of(main)
	worst = _worst(mine, theirs)
	check(stream.dropped > 0 and worst <= MAX_ERROR_PX,
		"with %d messages (5%%) dropped, %d movers are within %.2f px one second after everything stops" % [stream.dropped, mine.at.size(), worst])

	await _end_run(main)
	session.free()  # the next test gets a session with the real stream


## Two depots joined by a road with ore to haul; returns their truck.
func _truck_route(world: World) -> Truck:
	var at := _find_block(world, world.gen.spawn_cell, TRUCK_BLOCK.x, TRUCK_BLOCK.y)
	for x in TRUCK_BLOCK.x:
		world.roads.lay(at + Vector2i(x, 2))
	var from := world.place_building("depot", at)
	from.storage.add("iron_ore", Inventory.STACK_MAX)
	world.place_building("depot", at + Vector2i(TRUCK_BLOCK.x - 2, 0)).request = {"item": "iron_ore", "count": Inventory.STACK_MAX}
	world.haul.update(0.0)
	var truck: Truck = world.haul.trucks()[0]
	truck.wait = 0.0  # loads and leaves at once
	return truck


## A seed 42 run with the typical colony, at ten in the morning.
func _typical_run() -> Node:
	var main := await _fresh_run()
	var world: World = main.world
	for item: String in Items.ITEMS:
		world.note_item(item)
	var spawn := world.gen.spawn_cell
	var iron: Array[Vector2i] = []
	for c: Vector2i in world.gen.deposits:
		if world.gen.deposits[c].type == "iron":
			iron.append(c)
	iron.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.distance_squared_to(spawn) < b.distance_squared_to(spawn))
	var left := TYPICAL.duplicate()
	while not left.is_empty():  # one of each kind per round, so hubs, drills and smelters end up mixed
		for id: String in left.keys():
			var at := _spot_near(world, id, iron[0])
			if id == "drill":
				var open := iron.filter(func(c: Vector2i) -> bool: return world.placement_error("drill", c) == "")
				at = open[0]
			_stock(world.place_building(id, at))
			left[id] -= 1
			if left[id] == 0:
				left.erase(id)
	for b: Building in world.buildings.values():
		if b is Habitat:
			(b as Habitat).pantry = PANTRY
			for i in (b as Habitat).beds():
				world.colony.spawn_settler(b)
	GameClock.elapsed = GameClock.DAY_LENGTH * (START_HOUR / 24.0 - GameClock.START_TIME)
	GameClock.sync_day()
	return main


func _stock(b: Building) -> void:
	if b is Machine:
		(b as Machine).set_recipe("iron_plate" if b.id == "smelter" else (b as Machine).available_recipes()[0])
	if b is BurnerGen:
		b.deliver("coal", BurnerGen.MAX_FUEL)


## `seconds` of the host's game while both colonists walk a square, a second a side.
func _play(main: Node, seconds: float) -> void:
	var sides: Array[Vector2] = [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]
	for frame in roundi(seconds * FPS):
		GameClock.set_speed_index(1)
		for p: Player in main.coop.players():
			var input := PlayerInput.new()
			input.direction = sides[floori(float(frame) / FPS) % sides.size()]
			p.inject_input(input)
		await _frame()


func _frame() -> void:
	OS.delay_msec(FRAME_MS)
	await get_tree().process_frame


## Stops everything, waits SETTLE and returns what the client then shows.
func _stopped() -> Dictionary:
	GameClock.set_speed_index(0)
	for i in roundi(SETTLE * FPS):
		await _frame()
	return await _ask("movers")


## The farthest a client's mover is from the host's of the same name, INF when the two sides have different ones
## or a drone carries something else.
func _worst(mine: Dictionary, theirs: Dictionary) -> float:
	var at: Dictionary = theirs.get("at", {})
	var names: Array = mine.at.keys()
	names.sort()
	var their_names := at.keys()
	their_names.sort()
	if names != their_names or mine.cargo != theirs.get("cargo"):
		print("  host %s %s\n  client %s %s" % [names, mine.cargo, their_names, theirs.get("cargo")])
		return INF
	var worst := 0.0
	for mover: String in names:
		worst = maxf(worst, (mine.at[mover] as Vector2).distance_to(at[mover]))
	return worst
