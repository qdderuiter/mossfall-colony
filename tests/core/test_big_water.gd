extends "res://tests/test_base.gd"
## The maps of older saves, from before the big lake and the river (#944), the ore on their banks (#947) and the palms that are trees (#1180).

## Map fingerprints of the older generators, taken before the next one existed: [generator, seed, map size, hash].
const OLD_MAPS: Array[Array] = [[1, 42, 256, "1c819d5e"], [1, 7, 128, "2bd82ed7"], [1, 1234, 192, "33b61811"],
	[2, 42, 256, "4fcf3e09"], [2, 7, 128, "ed826ae6"], [2, 1234, 192, "531608fe"],
	[3, 42, 256, "4554f7c7"], [3, 7, 128, "478b955d"], [3, 1234, 192, "fa8d88d6"]]


func run() -> bool:
	print("Big water")
	_test_old_generators()
	await _test_old_save()
	return true


func _test_old_generators() -> void:
	var changed := OLD_MAPS.filter(func(row: Array) -> bool:
		return NetSession.map_hash(WorldGen.new().generate(row[1], row[2], 1.0, row[0])) != row[3])
	check(changed.is_empty(), "generators 1 to 3 still make exactly the maps of older saves (changed: %s)" % [changed])


## A save from before the generator number loads on the old map, a new one on its own, and saving keeps the number.
func _test_old_save() -> void:
	var main := await _fresh_run(["world", "players", "goals"])
	var seed_value: int = main.world.gen.seed_value
	var world: Dictionary = main.world.snapshot()
	check(main.world.gen.version == WorldGen.VERSION and int(world.gen_version) == WorldGen.VERSION, "a new run uses the newest generator and its save says so")
	main.queue_free()
	await get_tree().process_frame
	world.erase("gen_version")
	GameSession.pending_load = {"world": world}
	main = await _fresh_run(["world", "players", "goals"])
	var old := WorldGen.new().generate(seed_value, main.world.gen.map_size, 1.0, WorldGen.FIRST_VERSION)
	check(main.world.gen.regions == old.regions and int(main.world.snapshot().gen_version) == WorldGen.FIRST_VERSION,
		"a save without a generator number loads on its old map and keeps it when saved again")
	main.queue_free()
	await get_tree().process_frame
