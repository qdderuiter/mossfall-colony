extends "res://tests/test_base.gd"
## Hidden finds (#248): the sparkle range, one collection that saves, and the journal hook.


func run() -> bool:
	await _test_finds()
	return true


## #248: glyph stones, message bottles and buried crystals to collect with Use.
func _test_finds() -> void:
	print("Finds")
	var main := await _fresh_run()
	var world: World = main.world
	var view: FindsView = main.finds_view
	var spot := Vector2i(-1, -1)
	for c: Vector2i in world.finds.spots:
		if world.finds.is_visible_at(c):
			spot = c
			break
	check(spot.x >= 0, "seed 42 has a find to collect")

	# The sparkle shows only within 2 cells of a walker.
	var near: Array[Vector2i] = [spot + Vector2i(Finds.SPARKLE_CELLS, 0)]
	view.update_sparkles(near)
	var inside := view.shows_sparkle(spot)
	var far: Array[Vector2i] = [spot + Vector2i(Finds.SPARKLE_CELLS + 1, 0)]
	view.update_sparkles(far)
	var outside := view.shows_sparkle(spot)
	check(inside and not outside, "a sparkle shows inside 2 cells and not beyond")
	var walker: Player = main.get_node("Logic/Objects/Player1")
	var walker_home := walker.global_position
	walker.global_position = world.center_of(near[0])
	view._process(0.0)
	var followed := view.shows_sparkle(spot)
	walker.global_position = world.center_of(far[0])
	view._process(0.0)
	check(followed and not view.shows_sparkle(spot), "the sparkle follows the player as they walk up and away")
	walker.global_position = walker_home

	# The journal hook fires with the kind, and a second use collects nothing.
	var fired: Array[String] = []
	world.find_collected.connect(func(kind: String) -> void: fired.append(kind))
	var kind := world.collect_find(spot)
	check(kind == world.finds.spots.get(spot, "") and kind != "" and fired == [kind],
		"collecting a find fires the journal hook with its kind (%s)" % kind)

	# Collected once, and the collection is saved; saves from before finds load with every find hidden.
	check(world.collect_find(spot) == "" and not view.shows_find(spot), "a collected find is gone and does not come back")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	world.restore(saved)
	check(world.finds.is_visible_at(spot) == false, "a loaded save keeps the find collected")
	saved.erase("finds")
	world.restore(saved)
	check(world.finds.is_visible_at(spot), "an old save loads with every find in place")
	main.queue_free()
	await get_tree().process_frame
