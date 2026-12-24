extends "res://tests/test_base.gd"
## The sparkle (#878): one running machine at a time asks for a tap that doubles its speed, and ignoring it costs nothing.

const STEP := 0.5  # game seconds
const WATCHED_SECONDS := 1800.0
const EVERY_EXPECTED := 90.0
const EVERY_TOLERANCE := 15.0
const SPARKLE_EXPECTED := 20.0
const BURST_EXPECTED := 30.0


func run() -> bool:
	print("Machine sparkle")
	var main := await _fresh_run()
	var world: World = main.world
	world.power.ratio = 1.0
	var spot := _open_block(world, Vector2i(8, 3), 2)
	var idle := world.place_building("smelter", spot + Vector2i(6, 0)) as Machine
	var machines: Array[Machine] = [world.place_building("smelter", spot) as Machine, world.place_building("smelter", spot + Vector2i(3, 0)) as Machine]
	for m in machines:
		m.zone_mult = 1.0
		_stock(m)

	var starts: Array[float] = []
	var ends: Array[float] = []
	var most := 0
	var was := 0
	for i in int(WATCHED_SECONDS / STEP):
		world.machine_sparkle.update(STEP)
		for m in machines:
			_stock(m)
			m._tick(STEP)
		idle._tick(STEP)
		var now := machines.filter(func(m: Machine) -> bool: return m.sparkle_left > 0.0).size() + int(idle.sparkle_left > 0.0)
		most = maxi(most, now)
		if now > was:
			starts.append(i * STEP)
		elif now < was:
			ends.append(i * STEP)
		was = now
	var gap := (starts[-1] - starts[0]) / (starts.size() - 1)
	check(most == 1 and idle.sparkle_left == 0.0 and absf(gap - EVERY_EXPECTED) < EVERY_TOLERANCE,
		"at most one running machine sparkles at a time, on average every %.0f s" % gap)
	var m := machines[0]
	check(absf(ends[0] - starts[0] - SPARKLE_EXPECTED) <= STEP and m._work_rate() == 1.0 and m.made == machines[1].made,
		"an ignored sparkle goes after %.1f s and changes nothing" % (ends[0] - starts[0]))

	var lamps: StatusLamps = main.status_lamps
	var player: Player = main.get_node("Logic/Objects/Player1")
	player.global_position = m.global_position
	lamps.camera = null  # then lamps show round the player
	m.start_sparkle()
	lamps.refresh()
	var shown := lamps.icon_tile_for(m) == StatusLamps.icon_tile(StatusLamps.SPARKLE)
	var message: String = player.press_on(m, "use")
	lamps.refresh()
	var gone := lamps.icon_tile_for(m) == StatusLamps.icon_tile("iron_plate")
	var copy: Dictionary = JSON.parse_string(JSON.stringify(m.to_save()))
	var fast := 0.0
	while m._work_rate() == 2.0 and fast <= BURST_EXPECTED * 2.0:
		_stock(m)
		m._tick(STEP)
		fast += STEP
	check(shown and gone and is_equal_approx(fast, BURST_EXPECTED) and m._work_rate() == 1.0,
		"Use on the sparkle icon gives double speed for %.0f s (\"%s\")" % [fast, message])
	m.from_save(copy)
	check(m.burst_left == BURST_EXPECTED and m.sparkle_left == 0.0, "a burst survives save and load")

	var cell := m.cell
	m.start_sparkle()
	player.demolish_at(cell)
	machines[1].start_sparkle()
	player.global_position = world.center_of(cell + Vector2i(0, 4))  # undo refuses to rebuild under the player
	var undone := player.undo_last()
	var back := world.building_at(cell) as Machine
	check(undone and back.sparkle_left == 0.0, "undoing a removal brings the machine back without its sparkle")

	main.queue_free()
	await get_tree().process_frame
	return true


## Keeps `m` running: ore in, plates out.
func _stock(m: Machine) -> void:
	m.inputs["iron_ore"] = 5
	m.storage.clear()
