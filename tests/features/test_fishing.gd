extends "res://tests/test_base.gd"
## Fishing.


func run() -> bool:
	await _test_fishing()
	await _test_fish_windows()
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
	check(valid, "six valid species")

	var f := Fishing.new()
	f.seed_rng(7)
	f.cast(Vector2i.ZERO)
	f.tick(f.wait_left)
	check(f.has_bite(), "the bite arrives when the wait runs out")
	f.tick(0.9)
	check(f.has_bite() and f.reel(WorldGen.Region.LAKE, [Items.Bite.ANY] as Array[int]) != "" and not f.is_active(), "reeling in within 1 s catches a fish")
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
			got.append(line.reel(WorldGen.Region.LAKE, [Items.Bite.ANY, Items.Bite.NIGHT] as Array[int]))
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
	check(card.visible and card.lines().slice(0, 3) == PackedStringArray(["Rare catch!" if Fishing.is_choosy(found[0]) else "New!", Items.item_name(found[0]), "%d cm" % card.cm])
		and card.cm >= fish.cm.x and card.cm <= fish.cm.y, "the card shows that it is a first, the species and its length")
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


## #912: some fish only bite at dawn, at night or in the rain; the log and the catch card say so.
func _test_fish_windows() -> void:
	var lake := WorldGen.Region.LAKE
	var ocean := WorldGen.Region.OCEAN
	var at := func(region: int, hour: float, dark: bool, raining: bool) -> String:
		return ", ".join(Fishing.species(region, Fishing.open_windows(hour, dark, raining)))
	check(at.call(lake, 13.0, false, false) == "reed_minnow" and at.call(lake, 6.0, false, false) == "reed_minnow, amber_perch"
		and at.call(lake, 23.0, true, false) == "reed_minnow, lantern_eel"
		and at.call(ocean, 13.0, false, false) == "silver_dart" and at.call(ocean, 13.0, false, true) == "silver_dart, coral_flounder"
		and at.call(ocean, 23.0, true, false) == "silver_dart, moon_ray",
		"each fish bites in its window: any time, dawn, night or rain")

	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var panel: ColonyLog = main.hud.colony_log
	world.discover_fish("amber_perch")
	p.log_open = true
	panel.set_journal_tab("fish")
	panel._process(0.0)
	var shown: Array = panel.find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return not l.is_queued_for_deletion()).map(func(l: Label) -> String: return l.text)
	check(shown.has("Amber perch") and shown.has("Lakes  ·  bites at dawn (05:00 to 08:00)") and shown.count("???") == 5 and not shown.has("Moon ray"),
		"the colony log shows the window of a fish once it is caught, and hides the others")
	_check_windows_now()
	var notes := {}
	for id: String in Items.FISH:
		notes[Fishing.window_text(id)] = true
	check(notes.size() == 4, "any time, dawn, night and rain each have their own words %s" % [notes.keys()])

	var card: CatchCard = main.hud.fishing_hud.card
	p.fish_caught.emit("amber_perch", 20, true)
	var rare := card.lines() == PackedStringArray(["Rare catch!", "Amber perch", "20 cm", "Only bites at dawn (05:00 to 08:00)"])
	p.fish_caught.emit("amber_perch", 21, false)
	var again := card.lines() == PackedStringArray(["Amber perch", "21 cm"])
	p.fish_caught.emit("reed_minnow", 9, true)
	check(rare and again and card.lines()[0] == "New!", "a first catch in a narrow window is announced as a rare catch")
	main.queue_free()
	await get_tree().process_frame


## The open windows follow the running game's own clock and weather.
func _check_windows_now() -> void:
	var elapsed := GameClock.elapsed
	var at_hour := func(absolute_hours: float) -> Array[int]:
		GameClock.elapsed = (absolute_hours / Weather.HOURS_PER_DAY - GameClock.START_TIME) * GameClock.DAY_LENGTH
		return Fishing.windows_now()
	var dawn: Array[int] = at_hour.call(7.5)
	var midday: Array[int] = at_hour.call(13.0)
	var night: Array[int] = at_hour.call(23.0)
	check(Items.Bite.DAWN in dawn and not Items.Bite.NIGHT in dawn and Items.Bite.NIGHT in night and not Items.Bite.DAWN in night
		and not Items.Bite.DAWN in midday and not Items.Bite.NIGHT in midday, "the dawn and night windows follow the game clock")
	var rain_hour := Weather.next_full_hour(Weather.world_seed, "rain", 0.0)
	var rain: Array[int] = at_hour.call(rain_hour)
	var calm: Array[int] = at_hour.call(Weather.next_calm_hour(Weather.world_seed, rain_hour))
	check(rain_hour >= 0.0 and Items.Bite.RAIN in rain and not Items.Bite.RAIN in calm, "the rain window follows the weather")
	GameClock.elapsed = elapsed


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
