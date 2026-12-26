extends "res://tests/test_base.gd"
## The client mirror leaves the host's colony state and its collision bodies intact.

const FRAMES_PER_SECOND := 60
const MIRROR_SECONDS := 60


func run() -> bool:
	await _test_frozen_colony()
	await _test_mining_and_saves()
	await _test_collisions()
	return true


func _test_frozen_colony() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	for item: String in Items.ITEMS:
		world.note_item(item)
	var sim := ProductionSim.new()
	var iron := sim._nearest_deposit(world, "iron", world.gen.spawn_cell, [])
	var drill := world.place_building("drill", iron)
	var hub := sim.place_near(world, "drone_hub", iron + Vector2i(1, 2))
	var smelter := sim.place_near(world, "smelter", iron + Vector2i(-1, 2)) as Machine
	var solar := sim.place_near(world, "solar", iron + Vector2i(4, 2))
	var habitat := sim.place_near(world, "habitat", iron + Vector2i(3, 3)) as Habitat
	var settler := world.colony.spawn_settler(habitat)
	var animal: Fauna.Animal = world.fauna.animals[0]
	var player: Player = main.get_node("Logic/Objects/Player1")
	player._spawn_pickup("regolith", player.global_position)
	smelter.set_recipe("iron_plate")
	smelter.inputs["iron_ore"] = 10
	world.power.update(world.buildings.values(), 1.0)
	world.mirror_mode = true
	await get_tree().process_frame
	var before := world.snapshot().duplicate(true)
	var elapsed_before: float = before.elapsed
	before.erase("elapsed")
	var settler_position := settler.global_position
	var animal_position := world.fauna.position_of(animal)
	GameClock.set_speed_index(1)
	for i in MIRROR_SECONDS * FRAMES_PER_SECOND:
		await get_tree().process_frame
	var after := world.snapshot()
	after.erase("elapsed")
	check(drill != null and hub != null and smelter != null and solar != null and before == after \
		and GameClock.elapsed - elapsed_before >= MIRROR_SECONDS - 0.1 \
		and settler.global_position == settler_position and world.fauna.position_of(animal) == animal_position,
		"mirror keeps a drill, smelter, hub, settler and animal unchanged for 60 s of frames except elapsed")
	sim.free()
	main.queue_free()
	await get_tree().process_frame


func _test_mining_and_saves() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	var cell := Vector2i(-1, -1)
	for c: Vector2i in world.gen.deposits:
		if world.gen.deposits[c].type == "rock":
			cell = c
			break
	world.gen.deposits[cell].hits = 1
	world.daily.tasks = [{"day": 1, "id": "bring_regolith", "count": 6, "progress": 0, "claimed": false}]
	var goals_before: Dictionary = main.goals.to_save().duplicate(true)
	var daily_before := world.daily.to_save().duplicate(true)
	var stats_before: Dictionary = main.stats.to_save().duplicate(true)
	var made_before: Dictionary = main.stats._made_now.duplicate(true)
	var used_before: Dictionary = main.stats._used_now.duplicate(true)
	var depleted: Array[Vector2i] = []
	world.deposit_depleted.connect(func(c: Vector2i) -> void: depleted.append(c))
	SaveSystem.write(SaveSystem.AUTOSAVE, {"world": {"seed": 42}})
	var path := SaveSystem.slot_path(SaveSystem.AUTOSAVE)
	var saved := FileAccess.get_file_as_string(path)
	world.mirror_mode = true
	var item := world.hit_deposit(cell)
	main._on_day_started(2)
	var f5 := InputEventAction.new()
	f5.action = "quick_save"
	f5.pressed = true
	main._unhandled_input(f5)
	var roots := get_tree().root.get_children()
	main.pause_menu._quit_to_menu()
	for child: Node in get_tree().root.get_children():
		if child not in roots:
			child.queue_free()  # cancel the menu transition before it changes the test scene
	check(item == "regolith" and world.deposit_at(cell).is_empty() and depleted == [cell] \
		and world.deposit_layer.get_cell_source_id(cell) == -1 and world.sprite_info(cell).is_empty() \
		and main.goals.to_save() == goals_before and world.daily.to_save() == daily_before \
		and main.stats.to_save() == stats_before and main.stats._made_now == made_before \
		and main.stats._used_now == used_before and FileAccess.get_file_as_string(path) == saved,
		"mirror mining updates map and views without counts, and dawn, F5 and quit do not save")
	main.queue_free()
	await get_tree().process_frame


func _test_collisions() -> void:
	var main := await _fresh_run(["world", "players", "goals"])
	var world: World = main.world
	var spot := _spot_near(world, "crate", world.gen.spawn_cell)
	var building := world.place_building("crate", spot)
	var deposit := Vector2i(-1, -1)
	for c: Vector2i in world.gen.deposits:
		if not Items.is_tree(world.gen.deposits[c].type):
			deposit = c
			break
	var jitter: int = world.gen.deposits[deposit].jitter
	world.mirror_mode = true
	await get_tree().physics_frame
	await get_tree().physics_frame
	var query := PhysicsPointQueryParameters2D.new()
	var space := world.get_world_2d().direct_space_state
	query.position = building.global_position
	var building_hit := not space.intersect_point(query).is_empty()
	query.position = world.center_of(deposit) + World.JITTERS[jitter] * 0.5 + Vector2(0, (World.DEPOSIT_GROUND_DROP - 16) * World.DEPOSIT_SCALE)
	var deposit_hit := not space.intersect_point(query).is_empty()
	query.position = world.center_of(Vector2i.ZERO)
	var water_hit := not space.intersect_point(query).is_empty()
	check(building_hit and deposit_hit and water_hit, "buildings, deposits and water still collide in mirror mode")
	main.queue_free()
	await get_tree().process_frame
