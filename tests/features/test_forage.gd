extends "res://tests/test_base.gd"
## Foraging.


func run() -> bool:
	await _test_forage()
	return true


## True when the cells round `cell` and to its left are dry land without deposits or buildings.
func _clear_around(world: World, cell: Vector2i) -> bool:
	for dy in range(-1, 2):
		for dx in range(-2, 2):
			var c := cell + Vector2i(dx, dy)
			if not world.gen.is_walkable(c) or world.gen.deposits.has(c) or world.building_at(c) != null:
				return false
	return true


const EARLY_RELEASE_FRAMES := 20  # a third of a second at 60 physics frames: well short of the 0.6 s pick


## #221: wild plants to pick by hand.
func _test_forage() -> void:
	print("Forage")
	var fewest := 999
	var most := 0
	var in_start := 0
	var same := true
	for seed_value in range(1, 21):
		var gen := WorldGen.new().generate(seed_value)
		var placed := Forage.place(gen)
		fewest = mini(fewest, placed.size())
		most = maxi(most, placed.size())
		for c: Vector2i in placed:
			in_start += 1 if Vector2(c).distance_to(Vector2(gen.spawn_cell)) <= WorldGen.SPAWN_CLEAR else 0
		if seed_value <= 3:
			same = same and placed == Forage.place(WorldGen.new().generate(seed_value))
	check(same, "plant placement is the same for the same seed")
	check(fewest >= 40 and most <= 90, "40 to 90 plants over 20 seeds (%d to %d)" % [fewest, most])
	check(in_start == 0, "no plant in the start area (%d)" % in_start)

	var main := await _fresh_run()
	var world: World = main.world
	var view: ForageView = main.forage_view
	var p: Player = main.get_node("Logic/Objects/Player1")
	var kinds := {}
	for c: Vector2i in world.forage.plants:
		kinds[world.forage.plants[c]] = true
	check(kinds.size() == Forage.PLANTS.size(), "seed 42 grows all three plants %s" % [kinds.keys()])
	var spot := Vector2i(-1, -1)
	for c: Vector2i in world.forage.plants:
		if world.placement_error("crate", c) == "" and _clear_around(world, c):
			spot = c
			break
	check(spot.x >= 0, "found a plant to pick")
	var item := world.forage.item_at(spot)
	check(view.shows_ripe(spot), "a ripe plant shows its berries and glint")
	check(view.shimmer_count(spot) == 2, "a ripe plant has the two shimmer effects, glow and glint")

	# Plants are decor: building over one works and hides it, and it is back when the building goes.
	check(world.placement_error("crate", spot) == "", "a plant does not block building")
	var crate := world.place_building("crate", spot)
	check(not view.shows_plant(spot) and not world.forage.can_pick(spot), "a building hides the plant")
	world.remove_building(spot)
	check(view.shows_ripe(spot) and world.forage.can_pick(spot), "removing the building brings the plant back")
	for i in 5:
		if not is_instance_valid(crate):
			break
		await get_tree().process_frame  # let queue_free() delete the crate
	await get_tree().physics_frame  # let physics server drop its collision body
	await get_tree().physics_frame
	var body := KinematicCollision2D.new()
	var start := Transform2D(0.0, world.center_of(spot + Vector2i.LEFT))
	var blocked := p.test_move(start, Vector2(World.TILE, 0), body)
	var why := ""
	if blocked:
		var col: Object = body.get_collider()
		why = " (hit %s at %s)" % [str((col as Node).get_path()) if col is Node else str(col), body.get_position()]
	check(not blocked, "a plant does not block walking" + why)

	# Holding use for 0.6 s picks it.
	p.global_position = world.center_of(spot + Vector2i.LEFT)
	p.velocity = Vector2.ZERO
	p.facing = Vector2.RIGHT
	p.inventory = Inventory.new(8)
	GameClock.set_speed_index(1)
	var frame := 1.0 / Engine.physics_ticks_per_second
	var foraged: Array[String] = []
	world.plant_foraged.connect(func(i: String) -> void: foraged.append(i))
	Input.action_press("p1_use")
	for i in EARLY_RELEASE_FRAMES:
		await get_tree().physics_frame
	Input.action_release("p1_use")
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(p.inventory.count(item) == 0 and p.mine_progress == 0.0, "letting go early picks nothing")
	Input.action_press("p1_use")
	var held := 0.0
	while p.inventory.count(item) == 0 and held < 2.0:
		await get_tree().physics_frame
		await get_tree().process_frame
		held += frame
	Input.action_release("p1_use")
	check(is_equal_approx(Forage.PICK_TIME, 0.6) and absf(held - Forage.PICK_TIME) <= 3.0 * frame,
		"picking takes 0.6 s of holding use (%.2f s)" % held)
	check(p.inventory.count(item) == 1 and foraged == [item], "the item lands in the inventory and is announced")
	check(world.forage.is_picked(spot) and view.shows_plant(spot) and not view.shows_ripe(spot), "a picked plant is bare")

	# It grows back after 3 game days, not before.
	var picked_at := GameClock.elapsed
	GameClock.set_speed_index(0)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	GameClock.elapsed = picked_at + 3.0 * GameClock.DAY_LENGTH - 1.0
	world.forage.update()
	check(world.forage.is_picked(spot), "still bare just before 3 days")
	GameClock.elapsed += 1.0
	world.forage.update()
	check(world.forage.can_pick(spot) and view.shows_ripe(spot), "grown back after 3 game days")

	# The picked state survives a save; saves from before foraging load with fresh plants.
	world.restore(saved)
	check(world.forage.is_picked(spot) and not view.shows_ripe(spot), "a loaded save keeps the plant picked")
	saved.erase("forage")
	world.restore(saved)
	check(world.forage.can_pick(spot) and view.shows_ripe(spot), "an old save loads with fresh plants")
	main.queue_free()
	await get_tree().process_frame
	GameClock.set_speed_index(1)
