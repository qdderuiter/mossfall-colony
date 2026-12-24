extends "res://tests/features/test_mover_stream.gd"
## Supply drops and meteor showers (#745): one check per acceptance bullet, plus the save, the co-op client and the
## rules a crate follows.

const STEP := 0.05  # seconds per simulated frame
const NO_CELL := Vector2i(-1, -1)


func _run_tests() -> bool:
	await _test_sky_drops()
	await _test_sky_drop_rules()
	await _test_sky_drops_coop()
	return true


func _test_sky_drops() -> void:
	print("Supply drops and meteor showers")
	var main := await _fresh_run()
	var world: World = main.world
	var minimap: Minimap = main.hud.minimap
	var bases := _base_records(world)

	# 1. A warning ahead of each, then a marker for everything that comes down.
	var before := int(minimap.marker_counts().sky_drops)
	var warned := _warns("supply_drop") and _warns("meteor_shower")
	_start_event(world, "supply_drop")
	var crate_markers := int(minimap.marker_counts().sky_drops)
	_fall(world)
	var crate_cell := _cell_of_kind(world, SkyEvents.CRATE)

	# 2. Reached: the gift is in the bag. (A second crate and the shower below are left alone.)
	var player: Player = main.coop.player(1)
	var gift := world.sky_drops.gift_at(crate_cell)
	var carried := _bag(player, gift)
	player.global_position = world.center_of(crate_cell)
	GameClock.set_speed_index(1)
	world.sky_drops.update(STEP)
	for i in 60:
		for p: Pickup in get_tree().get_nodes_in_group("pickups"):
			if not p.is_queued_for_deletion():
				p.step(STEP)
	var opened := not world.sky_drops.drops.has(crate_cell) and _bag(player, gift) == carried + gift.size()
	player.global_position = world.center_of(world.gen.spawn_cell)

	_start_event(world, "meteor_shower")
	_fall(world)
	var shower_markers := int(minimap.marker_counts().sky_drops)
	check(before == 0 and warned and crate_markers == 1 and shower_markers == int(SkyEvents.FALLS.meteor_shower.count) + 1,
		"a supply drop and a meteor shower are each announced ahead and marked on the minimap (%d crate, %d shower markers)" % [crate_markers, shower_markers])

	var stones := _meteors_of(world)
	_set_hours(GameClock.absolute_hours() + float(SkyEvents.KINDS[SkyEvents.METEOR].hours) + 0.1)
	GameClock.set_speed_index(1)
	world.sky_drops.update(STEP)
	check(opened and stones.size() == 1 and world.sky_drops.drops.is_empty() and _meteors_of(world).is_empty(),
		"a crate gives its %d items to the player who reaches it, and shards and meteor that nobody collects are gone in time" % gift.size())

	# 3. Nothing is damaged, and a save keeps what is falling and what lies there.
	_start_event(world, "supply_drop", 1)
	_drop_salvage(world)  # a distress signal may share the day
	var falling: Dictionary = world.sky_drops.drops.duplicate(true)
	world.restore(JSON.parse_string(JSON.stringify(world.snapshot())))
	var kept_falling := world.sky_drops.drops.size() == 1 and world.sky_drops.drops.keys() == falling.keys() \
		and float(world.sky_drops.drops.values()[0].left) > 0.0
	world._weather_active = []  # the same event starting a second time
	world._process(STEP)
	var once := world.sky_drops.drops.size() == 1
	_fall(world)
	var lying := world.sky_drops.to_save()
	world.restore(JSON.parse_string(JSON.stringify(world.snapshot())))
	check(kept_falling and once and lying.size() == 1 and str(world.sky_drops.to_save()[0][2]) == SkyEvents.CRATE
		and is_equal_approx(world.sky_drops.to_save()[0][3], lying[0][3]) and _base_records(world) == bases,
		"no building is touched, and a crate survives a save in the air and on the ground without falling twice")

	var old: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	old.weather.erase("sky_drops")
	old.weather.erase("sky_fallen")
	world.restore(old)
	check(world.sky_drops.drops.is_empty() and _base_records(world) == bases, "a save from before sky drops loads without any")
	await _leave(main)


## Where a crate may land, what may be built there, and that the event's text tells the truth.
func _test_sky_drop_rules() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	var pod := world.find_building("crash_pod").cell
	var reached := Finds.reachable_land(world.gen)
	var fits := func(c: Vector2i) -> bool: return world.gen.is_walkable(c) and world.building_at(c) == null
	var bad := 0
	for salt in 40:
		for id: String in SkyEvents.FALLS:
			var cells := SkyEvents.fall_cells(id, 42, salt, pod, world.gen.is_walkable, fits)
			var again := SkyEvents.fall_cells(id, 42, salt, pod, world.gen.is_walkable, fits)
			if cells != again or cells.size() != int(SkyEvents.FALLS[id].count) or not cells.all(func(c: Vector2i) -> bool: return reached.has(c)):
				bad += 1
	check(bad == 0, "sky drops land on ground a walker can reach, on the same cells per seed")
	_start_event(world, "supply_drop")
	var cell := _cell_of_kind(world, SkyEvents.CRATE)
	check(world.placement_error("crate", cell) == SkyDrops.BLOCKED_HINT, "nothing can be built where a crate comes down")
	check(float(SkyEvents.KINDS[SkyEvents.CRATE].hours) == float(Weather.EVENTS.supply_drop.hours),
		"a crate goes when its event ends, as the warning says")
	_check_distress_signal(world, pod)
	await _leave(main)


## #870: every 4th day, far off, on the map until 20:00, one fabricated part and a log, and nothing lost if missed.
func _check_distress_signal(world: World, pod: Vector2i) -> void:
	world.sky_drops.drops.clear()  # an earlier jump may have started a signal already
	world.sky_drops.fallen.clear()
	world._weather_active = []
	var first := _begin_of("distress_signal")
	var next := _begin_of("distress_signal", 1)
	_start_event(world, "distress_signal")
	_fall(world)
	var cell := _cell_of_kind(world, SkyEvents.SALVAGE)
	var away := maxi(absi(cell.x - pod.x), absi(cell.y - pod.y))  # the ring is a square, see `SkyEvents.ring_cells`
	check(next - first == 4 * 24.0 and cell != NO_CELL and away >= 40 and away <= 70
		and is_equal_approx(fposmod(float(world.sky_drops.drops[cell].until), 24.0), 20.0),
		"every 4th day a signal appears 40 to 70 cells from the pod until 20:00 (%d cells)" % away)
	var gift := world.sky_drops.gift_at(cell)
	check(gift.size() == 1 and gift[0] in ["circuit", "frame", "power_cell"] and SkyEvents.lore(world.gen.seed_value, cell) != "",
		"reaching it gives one circuit, frame or power cell and a lore line (%s)" % [gift])
	var bases := _base_records(world)
	_set_hours(float(world.sky_drops.drops[cell].until) + 0.1)
	GameClock.set_speed_index(1)
	world.sky_drops.update(STEP)
	var gone := not world.sky_drops.drops.has(cell) and _base_records(world) == bases
	world._weather_active = []  # in play the event ended days ago
	_start_event(world, "distress_signal", 1)
	var again := _cell_of_kind(world, SkyEvents.SALVAGE) != NO_CELL
	check(gone and again, "a missed signal costs nothing and the next one still comes (gone=%s again=%s)" % [gone, again])


func _drop_salvage(world: World) -> void:
	for cell: Vector2i in world.sky_drops.drops.keys():
		if world.sky_drops.drops[cell].kind == SkyEvents.SALVAGE:
			world.sky_drops.drops.erase(cell)


## The joined player sees the host's crate fall, lie there and go when it is opened.
func _test_sky_drops_coop() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	var session := NetSession.of(get_tree())
	var hosted := session.host_run(main, 0, LOOPBACK) == OK
	var joined := await _client([])
	_start_event(world, "supply_drop")
	GameClock.set_speed_index(0)
	var cell := _cell_of_kind(world, SkyEvents.CRATE)
	var theirs := await _stopped_map()
	var seen := _their_cells(theirs)
	_fall(world)
	GameClock.set_speed_index(1)
	var guest: Player = main.coop.player(2)
	guest.global_position = world.center_of(cell)
	world.sky_drops.update(STEP)
	var gift_size := get_tree().get_nodes_in_group("pickups").size()
	theirs = await _stopped_map()
	check(hosted and not joined.is_empty() and seen == [cell] and gift_size > 0 and _their_cells(theirs).is_empty() and world.sky_drops.drops.is_empty(),
		"in co-op the joined player sees the same crate, and opening it takes it away on both screens (%s, %d items)" % [seen, gift_size])
	await _end_run(main)
	session.free()
	GameClock.elapsed = 0.0
	_clear_test_saves()


func _stopped_map() -> Dictionary:
	GameClock.set_speed_index(0)
	for i in roundi(SETTLE * FPS):
		await _frame()
	return await _ask("world")


func _their_cells(theirs: Dictionary) -> Array:
	var rows: Array = theirs.get("snapshot", {}).get("weather", {}).get("sky_drops", [])
	return rows.map(func(row: Array) -> Vector2i: return Vector2i(row[0], row[1]))


func _leave(main: Node) -> void:
	GameClock.elapsed = 0.0
	_clear_test_saves()  # jumping days autosaves
	main.queue_free()
	await get_tree().process_frame


func _set_hours(hours: float) -> void:
	GameClock.elapsed = (hours / 24.0 - GameClock.START_TIME) * GameClock.DAY_LENGTH


## Start hour of the event's run number `skip` (0 = the first of the world).
func _begin_of(id: String, skip := 0) -> float:
	var day := Weather.first_day_of(Weather.world_seed, id)
	for i in skip:
		day += 1
		while not Weather.is_on_day(Weather.world_seed, id, day):
			day += 1
	return Weather.start_hour(id, day)


func _warns(id: String) -> bool:
	return Weather.dialog_events(Weather.world_seed, _begin_of(id) - 1.0).any(func(e: Dictionary) -> bool:
		return e.id == id and e.phase == "warn")


func _start_event(world: World, id: String, skip := 0) -> void:
	_set_hours(_begin_of(id, skip) + 0.1)
	GameClock.set_speed_index(1)
	world._process(STEP)


## Long enough for everything in the air to land; the clock does not move.
func _fall(world: World) -> void:
	GameClock.set_speed_index(1)
	for i in 200:
		world._process(STEP)


func _cell_of_kind(world: World, kind: String) -> Vector2i:
	for cell: Vector2i in world.sky_drops.drops:
		if world.sky_drops.drops[cell].kind == kind:
			return cell
	return NO_CELL


func _bag(player: Player, items: Array[String]) -> int:
	var total := 0
	var counted := {}
	for item in items:
		if not counted.has(item):
			counted[item] = true
			total += player.inventory.count(item)
	return total


func _base_records(world: World) -> Array:
	return world.buildings.values().map(func(b: Building) -> Array: return [b.id, b.cell, b.rot])
