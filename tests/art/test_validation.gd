extends "res://tests/test_base.gd"
## Ground-cover smoke check.


func run() -> bool:
	await _test_p1_validation()
	return true


## Lightweight ground-cover smoke check (replaces the old 2-seed MultiMesh buffer hashing suite).
const VALIDATION_BUILDINGS: Array = [  # [id, rotation, offset from the crash pod]
	["crate", 0, Vector2i(-7, 0)], ["solar", 0, Vector2i(-4, 3)], ["burner_gen", 1, Vector2i(-9, 3)],
	["silo", 0, Vector2i(-6, -5)], ["battery", 0, Vector2i(-3, -4)], ["drone_hub", 0, Vector2i(-10, -2)],
]


func _test_p1_validation() -> void:
	print("Ground-cover smoke check")
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_seed = 42
	add_child(main)
	await get_tree().process_frame
	GameClock.set_speed_index(0)
	var world: World = main.world
	var scatter: MeadowScatter = main.meadow
	var spawn := world.gen.spawn_cell
	check(scatter.instance_count() > 1000 and scatter.edge_count() > 0,
		"seed 42: meadow has %d plants and %d edge items" % [scatter.instance_count(), scatter.edge_count()])
	var buildings_before := world.buildings.size()
	var plan: Array = []
	for entry: Array in VALIDATION_BUILDINGS:
		var spot := _spot_near(world, entry[0], spawn + (entry[2] as Vector2i))
		if spot.x < 0:
			continue
		if world.place_building(entry[0], spot, entry[1]) != null:
			plan.append(spot)
	await get_tree().process_frame
	check(plan.size() == VALIDATION_BUILDINGS.size(), "seed 42: all %d buildings placed" % plan.size())
	for spot: Vector2i in plan:
		world.remove_building(spot)
	await get_tree().process_frame
	check(world.buildings.size() == buildings_before, "seed 42: removing placed buildings leaves only the starting buildings")
	main.queue_free()
	await get_tree().process_frame
