extends "res://tests/test_base.gd"
## Fishing.


func run() -> bool:
	await _test_fishing()
	return true


## A land cell and the water cell beside it (in `side` direction) of the wanted water region.
func _fishing_spot(world: World, region: int) -> Array[Vector2i]:
	for y in WorldGen.BASE_GRID:
		for x in WorldGen.BASE_GRID:
			var land := Vector2i(x, y)
			var water := land + Vector2i.RIGHT
			if world.gen.is_walkable(land) and world.gen.region_at(water) == region and world.building_at(land) == null:
				return [land, water]
	return []


## Fishing: seeded bite timer, fish table, catch window, water-edge casting, inventory and journal.
func _test_fishing() -> void:
	print("Fishing")
	var a := Fishing.new()
	var b := Fishing.new()
	a.seed_rng(42)
	b.seed_rng(42)
	var in_range := true
	var same := true
	for i in 200:
		a.cast(Vector2i.ZERO)
		b.cast(Vector2i.ZERO)
		in_range = in_range and a.wait_left >= 2.0 and a.wait_left <= 8.0
		same = same and a.wait_left == b.wait_left
	check(in_range and same, "bite time is 2 to 8 s and the same seed gives the same times")

	var valid := Items.FISH.size() == 6
	for id: String in Items.FISH:
		var f: Dictionary = Items.FISH[id]
		valid = valid and Items.ITEMS.has(f.item) and f.weight > 0 and f.region in [WorldGen.Region.LAKE, WorldGen.Region.OCEAN]
	var restricted := true
	for region: int in [WorldGen.Region.LAKE, WorldGen.Region.OCEAN]:
		for is_day: bool in [true, false]:
			var list := Fishing.species(region, is_day)
			restricted = restricted and list.size() == 2
			for id: String in list:
				var f: Dictionary = Items.FISH[id]
				restricted = restricted and f.region == region and f.light != (Items.Light.NIGHT if is_day else Items.Light.DAY)
	check(valid and restricted, "six valid species, restricted by water region and daylight")

	var f := Fishing.new()
	f.seed_rng(7)
	f.cast(Vector2i.ZERO)
	f.tick(f.wait_left)
	check(f.has_bite(), "the bite arrives when the wait runs out")
	f.tick(0.9)
	check(f.has_bite() and f.reel(WorldGen.Region.LAKE, true) != "" and not f.is_active(), "reeling in within 1 s catches a fish")
	f.cast(Vector2i.ZERO)
	f.tick(f.wait_left)
	f.tick(1.01)
	check(not f.is_active(), "a missed reel window lets the fish go and ends the cast")

	f.start_charge()
	f.tick(Fishing.CHARGE_SECONDS * 0.5)
	var half := f.charge
	f.tick(Fishing.CHARGE_SECONDS)
	var open := func(c: Vector2i) -> bool: return c.x < 10
	var thrown := func(power: float, from_x: int) -> int:
		return Fishing.cast_reach(Vector2i(from_x, 0), Vector2i.RIGHT, power, open)
	check(is_equal_approx(half, 0.5) and f.charge == 1.0 and not f.is_active()
		and thrown.call(0.0, 0) == 1 and thrown.call(0.4, 0) == 2 and thrown.call(0.8, 0) == 4 and thrown.call(1.0, 0) == 5
		and thrown.call(1.0, 7) == 3, "the bar fills 0-100%, casts in proportion and stops at the last water cell")
	f.stop()

	var rare_at := func(cells_out: int) -> Array[String]:
		var line := Fishing.new()
		line.seed_rng(42)
		var got: Array[String] = []
		for i in 400:
			line.cast(Vector2i.ZERO, cells_out)
			line.tick(line.wait_left)
			got.append(line.reel(WorldGen.Region.LAKE, false))
		return got
	var near: Array[String] = rare_at.call(1)
	var far: Array[String] = rare_at.call(Fishing.MAX_CAST_CELLS)
	check(far.count("lantern_eel") > near.count("lantern_eel") * 2 and far == rare_at.call(Fishing.MAX_CAST_CELLS),
		"a deep cast hooks more rare fish, the same ones for the same seed")

	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	p.collision_mask = 0  # earlier tests leak whole scenes, whose water would shove this player off its spot
	var spot := _fishing_spot(world, WorldGen.Region.LAKE)
	check(spot.size() == 2, "a lake shore to fish from")
	var deep := Vector2i.ZERO  # open sea in the map corner: water with water all round
	check(world.is_water_edge(spot[1]) and not world.is_water_edge(spot[0]) and not world.is_water_edge(deep), "only water edge cells accept a cast")
	p.global_position = world.center_of(spot[0])
	p.facing = Vector2.RIGHT
	p.inventory = Inventory.new(8)
	p.inventory.add(Fishing.ROD)
	GameClock.set_speed_index(1)
	var said: Array[String] = []
	p.message.connect(func(text: String) -> void: said.append(text))
	await _hold_fish(3)
	check(p.fishing.is_active() and p.fishing.cell == spot[1] and p.inventory.count("water") == 0, "a short press of the fish key casts to the nearest water")
	p.fishing.tick(p.fishing.wait_left)
	for i in 70:  # longer than the reel window
		await get_tree().physics_frame
	check(not p.fishing.is_active() and said.has("The fish got away"), "a missed reel window lets the fish escape with a message")
	await _hold_fish(90)
	var reach := Fishing.cast_reach(spot[1], Vector2i.RIGHT, 1.0, func(c: Vector2i) -> bool: return world.gen.is_water(c))
	check(p.fishing.is_active() and p.fishing.depth == reach and p.fishing.cell == spot[1] + Vector2i.RIGHT * (reach - 1),
		"then a full bar casts again, as far as the water reaches")
	var found: Array[String] = []
	world.fish_discovered.connect(func(item: String) -> void: found.append(item))
	p.fishing.tick(p.fishing.wait_left)
	await _tap_use()
	var caught := 0
	for id: String in Items.FISH:
		caught += p.inventory.count(id)
	check(caught == 1 and found.size() == 1 and world.caught_fish.has(found[0]), "the catch enters the inventory and unlocks its journal entry")
	var card: CatchCard = main.hud.fishing_hud.card
	var fish: Dictionary = Items.FISH[found[0]]
	check(card.visible and card.lines() == PackedStringArray(["New!", Items.item_name(found[0]), "%d cm" % card.cm])
		and card.cm >= fish.cm.x and card.cm <= fish.cm.y, "the card shows New!, the species and its length")
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	Input.parse_input_event(esc)
	await get_tree().process_frame
	await get_tree().process_frame
	check(not card.visible and not main.pause_menu.is_open, "Esc closes the catch card without opening the pause menu")
	esc = esc.duplicate()
	esc.pressed = false
	Input.parse_input_event(esc)
	main.pause_menu.close()
	p.fish_caught.emit(found[0], card.cm, true)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_H
	key.pressed = true
	Input.parse_input_event(key)
	await get_tree().process_frame
	await get_tree().process_frame
	var closed_by_key := not card.visible
	key = key.duplicate()
	key.pressed = false
	Input.parse_input_event(key)
	main.hud._help.visible = false
	p.fish_caught.emit(found[0], card.cm, false)
	var repeat := card.visible and not card.lines().has("New!")
	card._process(CatchCard.SECONDS + 0.1)
	check(closed_by_key and repeat and not card.visible, "a key press or a few seconds closes it, and a repeat catch is not New")
	var data: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	world.caught_fish.clear()
	world.restore(data)
	check(found.size() == 1 and world.caught_fish.has(found[0]), "caught fish survive save and load")
	await _hold_fish(3)
	Input.action_press("p1_left")
	for i in 3:
		await get_tree().physics_frame
	Input.action_release("p1_left")
	check(not p.fishing.is_active(), "walking away pulls the line in")
	p.global_position = world.center_of(spot[0])
	p.facing = Vector2.RIGHT
	p.velocity = Vector2.ZERO
	for i in 10:  # let the walk stop
		await get_tree().physics_frame
	p.global_position = world.center_of(spot[0])
	p.facing = Vector2.RIGHT
	Input.action_press("p1_use")
	for i in 70:
		await get_tree().physics_frame
	Input.action_release("p1_use")
	for i in 3:
		await get_tree().physics_frame
	check(p.inventory.count("water") >= 1 and not p.fishing.is_active(), "holding use with a rod still fills water")
	await _tap_use()
	check(p.fishing.is_active() and p.fishing.cell == spot[1], "a quick tap of use at the shore casts")
	main.queue_free()
	await get_tree().process_frame
	_clear_test_saves()


## Holds player 1's fish key for `frames` physics frames, then lets go.
func _hold_fish(frames: int) -> void:
	Input.action_press("p1_fish")
	for i in frames:
		await get_tree().physics_frame
	Input.action_release("p1_fish")
	for i in 3:
		await get_tree().physics_frame


## Presses use for a few physics frames.
func _tap_use() -> void:
	Input.action_press("p1_use")
	for i in 3:
		await get_tree().physics_frame
	Input.action_release("p1_use")
	for i in 3:
		await get_tree().physics_frame
