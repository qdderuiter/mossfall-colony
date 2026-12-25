extends "res://tests/test_base.gd"
## Wild animals: the Luminant Hart (#458).

const TICK := 0.1  # game seconds per hand-made fauna step
const CHASE_TICKS := 6000  # ten minutes of game time, long enough to be driven into every obstacle nearby
const CHASE_TURN_TICKS := 70  # ticks before the chaser comes from another side
const NIGHT_ELAPSED := 426.0  # game seconds: midnight, (1.0 - GameClock.START_TIME) * DAY_LENGTH
static var CHASE_SPEED := Player.SPEED  # a colonist at a run
const OPEN_CELLS := 5  # cells cleared round the home for the interrupted-step tests
const SETTLE_FRAMES := 30  # physics frames for the colonist to reach full speed


func run() -> bool:
	_test_fauna_spawn()
	await _test_fauna()
	return true


func _test_fauna_spawn() -> void:
	print("Fauna")
	var good := true
	var counts: Array[int] = []
	for seed_value in [1, 2, 3, 42, 99]:
		var gen := WorldGen.new().generate(seed_value)
		var cells := Fauna.spawn_cells(gen)
		good = good and cells == Fauna.spawn_cells(WorldGen.new().generate(seed_value))
		counts.append(cells.size())
		good = good and cells.size() >= 2 and cells.size() <= 4
		for home in cells:
			for part: Vector2i in [home, home + Vector2i.DOWN]:
				good = good and gen.region_at(part) == WorldGen.Region.JUNGLE and gen.is_walkable(part) \
					and Vector2(part - gen.spawn_cell).length() >= Fauna.POD_CLEAR_CELLS - 1.0
	check(good, "the same seed gives the same 2 to 4 Hart cells, in jungle, walkable, clear of the pod yard %s" % [counts])


func _test_fauna() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	var view: FaunaView = main.fauna_view
	var fauna := world.fauna
	var p: Player = main.get_node("Logic/Objects/Player1")
	var hart: Fauna.Animal = fauna.animals[0]
	var home := hart.home

	# A slow walk up, then a run.
	_stand(p, fauna, hart, 5.0, 0.0)
	p.velocity = Vector2.RIGHT * Player.SLOW_SPEED
	fauna.step(TICK, [p])
	var slow_state := hart.state
	_stand(p, fauna, hart, 3.0, CHASE_SPEED)
	fauna.step(TICK, [p])
	var fast_state := hart.state
	_advance(fauna, p, Fauna.ALERT_SECONDS + TICK)
	var from := fauna.position_of(hart)
	_advance(fauna, p, 1.0)
	var fled := fauna.position_of(hart).distance_to(p.global_position) - from.distance_to(p.global_position)
	var key_speed := await _slow_key_speed(p)
	check(slow_state == "curious" and fast_state == "alert" and hart.state == "gallop" and fled > World.TILE \
		and key_speed > 0.0 and key_speed < Fauna.FAST_SPEED,
		"a slow approach gives curious, a run inside the flee radius alert then gallop (slow key %.0f px/s)" % key_speed)

	# Chased round and round, with crates going up in its way.
	fauna.from_save([])
	hart = fauna.animals[0]
	var bad := 0
	var crates := 0
	var cells_seen := {}
	for i in CHASE_TICKS:
		var side := Vector2.from_angle(i / CHASE_TURN_TICKS * 2.4)  # radians: a new side each turn
		p.global_position = fauna.position_of(hart) + side * World.TILE * 3.0
		p.velocity = -side * CHASE_SPEED
		fauna.step(TICK, [p])
		if i % CHASE_TURN_TICKS == 0:
			var spot := hart.cell + Vector2i((-side * 3.0).round())
			if world.placement_error("crate", spot) == "":
				world.place_building("crate", spot)
				crates += 1
		cells_seen[hart.cell] = true
		for c in hart.cells():
			if not world.gen.in_bounds(c) or world.is_water(c) or world.building_at(c) != null or world.gen.deposits.has(c):
				bad += 1
		if world.is_water(world.cell_of(fauna.position_of(hart))):
			bad += 1
	check(bad == 0 and crates > 0 and cells_seen.size() > 20,
		"a chased Hart never walks into water, a building or off the map (%d cells, %d crates, %d bad)" % [cells_seen.size(), crates, bad])
	for b: Building in world.buildings.values().duplicate():
		if b.id == "crate":
			world.remove_building(b.cell)

	# Each state on screen, then nightfall.
	fauna.from_save([])
	hart = fauna.animals[0]
	var wrong: Array[String] = []
	for state: String in ["idle", "grazing", "walk", "curious", "alert", "gallop", "rest"]:
		hart.state = state
		view._sync(TICK)
		if view.clip_of(0) != state:
			wrong.append(state)
	var day_glow := view.glow_of(0)
	hart.state = "idle"
	var noon := GameClock.elapsed
	GameClock.elapsed = NIGHT_ELAPSED
	fauna.step(TICK, [])
	view._sync(TICK)
	check(wrong.is_empty() and hart.state == "rest" and view.clip_of(0) == "rest",
		"every state plays its named clip and the Hart rests at night (wrong: %s)" % [wrong])
	check(view.glow_of(0) > day_glow, "the Hart glows brighter at night (%.2f, day %.2f)" % [view.glow_of(0), day_glow])
	GameClock.elapsed = noon

	# Greet and offer with the use key.
	p.inventory = Inventory.new(8)
	p.inventory.add("biomass", 5)
	var said: Array[String] = []
	p.message.connect(func(text: String) -> void: said.append(text))
	await _press_use(p, fauna, hart)
	var offered := hart.trust == 1 and p.inventory.count("biomass") == 4
	await _press_use(p, fauna, hart)
	var greeted := hart.trust == 1 and p.inventory.count("biomass") == 4
	check(offered and greeted and said.size() == 2 and said[1].contains("watches you"),
		"the use key offers 1 biomass to the Hart in front, and greets it after that %s" % [said])
	var daily := offered and greeted
	for i in 2:
		GameClock.elapsed += GameClock.DAY_LENGTH
		fauna.interact(hart, p)
		fauna.interact(hart, p)
		daily = daily and hart.trust == i + 2 and p.inventory.count("biomass") == 3 - i
	hart.state = "idle"
	_stand(p, fauna, hart, 3.0, CHASE_SPEED)
	fauna.step(TICK, [p])
	check(daily and hart.is_calm(),
		"one offering a day costs 1 biomass, and after 3 the Hart no longer flees (trust %d, %s)" % [hart.trust, hart.state])

	# Save, lose it all, load; then a save from before there were Harts.
	hart.home = home + Vector2i.RIGHT  # proves the home comes from the save, not from the seed
	var data: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	fauna.from_save([])
	var forgot := fauna.animals[0].trust == 0 and fauna.animals[0].home == home
	world.restore(data)
	var kept := fauna.animals[0].trust == 3 and fauna.animals[0].home == home + Vector2i.RIGHT \
		and fauna.animals[0].offered_day == hart.offered_day
	data.erase("fauna")
	data.version = 5
	world.restore(data)
	var seeded: Array = fauna.animals.map(func(a: Fauna.Animal) -> Vector2i: return a.home)
	check(forgot and kept and seeded == Array(Fauna.spawn_cells(world.gen)) and fauna.animals[0].trust == 0,
		"home cell and trust survive save and load, and an older save gets the seed's Harts")

	_test_fauna_interrupted(world, p)

	GameClock.set_speed_index(1)
	main.queue_free()
	await get_tree().process_frame


## A step that was under way when something interrupted the walk.
func _test_fauna_interrupted(world: World, p: Player) -> void:
	var fauna := world.fauna
	fauna.from_save([])
	var hart: Fauna.Animal = fauna.animals[0]
	_mid_step(fauna, hart, Vector2i.RIGHT)
	_stand(p, fauna, hart, 3.0, 0.0)  # a colonist standing by keeps it curious
	_advance(fauna, p, 3.0)
	check(hart.state == "curious" and hart.next == Fauna.NO_CELL,
		"a Hart interrupted mid-step finishes the step instead of hanging in it (%s, at %.2f)" % [hart.state, hart.progress])

	_mid_step(fauna, hart, Vector2i.LEFT)
	var onto := hart.next
	hart.home = hart.cell + Vector2i.RIGHT * OPEN_CELLS  # strayed, so it plans a way home at once
	hart.state = "idle"
	hart.timer = 0.0
	fauna.step(TICK, [])
	var first: Vector2i = hart.path[0] if not hart.path.is_empty() else Fauna.NO_CELL
	var gap := (first - onto).abs()
	check(hart.state == "walk" and maxi(gap.x, gap.y) == 1,
		"a path planned mid-step starts next to the cell being stepped onto (%s, onto %s)" % [first, onto])


## Clears the deposits round the Hart's home and leaves it walking, partway into a step towards `way`.
func _mid_step(fauna: Fauna, hart: Fauna.Animal, way: Vector2i) -> void:
	for dy in range(-OPEN_CELLS, OPEN_CELLS + 1):
		for dx in range(-OPEN_CELLS * 2, OPEN_CELLS * 2 + 1):
			fauna.world.gen.deposits.erase(hart.home + Vector2i(dx, dy))
	hart.tail = hart.home + Vector2i.UP
	hart.cell = hart.home
	hart.next = Fauna.NO_CELL
	hart.progress = 0.0
	hart.returning = false
	hart.state = "walk"
	hart.path.assign([hart.cell + way])
	fauna.step(TICK, [])


## Puts `p` `cells` to the left of the Hart, moving right at `speed`.
func _stand(p: Player, fauna: Fauna, hart: Fauna.Animal, cells: float, speed: float) -> void:
	p.global_position = fauna.position_of(hart) + Vector2.LEFT * World.TILE * cells
	p.velocity = Vector2.RIGHT * speed


func _advance(fauna: Fauna, p: Player, seconds: float) -> void:
	for i in ceili(seconds / TICK):
		fauna.step(TICK, [p])


## The colonist's speed with the slow-walk key and a direction held.
func _slow_key_speed(p: Player) -> float:
	var back := p.global_position
	GameClock.set_speed_index(1)
	Input.action_press("p1_slow")
	Input.action_press("p1_left")
	for i in SETTLE_FRAMES:
		await get_tree().physics_frame
	var speed := p.velocity.length()
	Input.action_release("p1_left")
	Input.action_release("p1_slow")
	GameClock.set_speed_index(0)
	p.velocity = Vector2.ZERO
	p.global_position = back
	return speed


## Stands `p` beside the Hart's chest cell, facing it, and presses use once.
func _press_use(p: Player, fauna: Fauna, hart: Fauna.Animal) -> void:
	for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]:
		if fauna.is_free(hart.cell + d):
			p.global_position = fauna.world.center_of(hart.cell + d)
			p.facing = -Vector2(d)
			break
	p.velocity = Vector2.ZERO
	GameClock.set_speed_index(1)
	await get_tree().physics_frame
	Input.action_press("p1_use")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("p1_use")
	await get_tree().physics_frame
	GameClock.set_speed_index(0)
