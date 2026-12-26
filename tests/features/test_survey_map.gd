extends "res://tests/features/test_mover_stream.gd"
## The survey case (#476): where it lies, what M and the minimap do before and after it is found, saves, and co-op.

const SEEDS := 10
const ANSWER_MS := 5000  # a request and its answer take a few frames
const MIN_CELLS := 8.0  # the ticket's numbers, kept apart from SurveyMap's so the test notices a changed constant
const MAX_CELLS := 16.0


func _run_tests() -> bool:
	_test_survey_case_placement()
	await _test_survey_before_pickup()
	await _test_survey_pickup()
	await _test_survey_save()
	await _test_survey_coop()
	return true


func _test_survey_case_placement() -> void:
	print("Survey case placement")
	var bad: Array[String] = []
	var nearest := INF
	var farthest := 0.0
	for map_size: int in GameRules.MAP_SIZES:
		for seed_value in range(1, SEEDS + 1):
			var gen := WorldGen.new().generate(seed_value, map_size)
			var sites := Poi.place(gen)
			var finds := Finds.place(gen)
			var taken := finds.duplicate()
			taken.merge(sites)
			var at := SurveyMap.place(gen, taken)
			var pod := Buildings.footprint("crash_pod", gen.spawn_cell, 0)
			var far := SurveyMap.pod_distance(at, pod)
			nearest = minf(nearest, far)
			farthest = maxf(farthest, far)
			# MIN_CELLS from the pod also keeps the case out of the pod's yard
			if at != SurveyMap.place(gen, taken) or (seed_value == 1 and at != SurveyMap.place(WorldGen.new().generate(seed_value, map_size), taken)) \
					or not Finds.reachable_land(gen).has(at) or gen.is_water(at) or gen.deposits.has(at) or at in pod or taken.has(at):
				bad.append("seed %d size %d at %s" % [seed_value, map_size, at])
	check(bad.is_empty() and nearest >= MIN_CELLS and farthest <= MAX_CELLS,
		"survey case: one seed gives one cell, %.1f to %.1f cells from the pod over %d seeds and every map size, walkable and clear of water, deposits, sites and the pod (%s)"
			% [nearest, farthest, SEEDS, bad])


func _press_map(main: Node) -> void:
	var event := InputEventAction.new()
	event.action = "toggle_world_map"
	event.pressed = true
	main.hud._unhandled_input(event)


## Puts `player` left of the case, facing it, and presses use.
func _use_case(world: World, player: Player) -> void:
	player.global_position = world.center_of(world.survey_map.cell + Vector2i.LEFT)
	var press := PlayerInput.new()
	press.pressed.append("use")
	player.target_cell = world.survey_map.cell
	player._process_use(0.0, press)


func _test_survey_before_pickup() -> void:
	print("Survey case: no map yet")
	var main := await _fresh_run([], false)
	var world: World = main.world
	await get_tree().process_frame
	_press_map(main)
	check(not world.survey_map.has_map() and not main.hud.world_map.is_open and not main.hud.minimap.visible
			and main.hud.message_toast() == SurveyMap.NO_MAP_TEXT and main.survey_case_view.shows_case()
			and world.placement_error("crate", world.survey_map.cell) != "",
		"survey case: a new run shows the case, M says \"%s\", no map opens and no minimap is drawn" % main.hud.message_toast())
	main.queue_free()
	await get_tree().process_frame


func _test_survey_pickup() -> void:
	print("Survey case: pickup")
	var main := await _fresh_run([], false)
	var world: World = main.world
	var player: Player = main.get_node("Logic/Objects/Player1")
	var bag := JSON.stringify(player.inventory.to_save())
	_use_case(world, player)
	var toast: String = main.hud.message_toast()
	await get_tree().process_frame
	var removed: bool = not main.survey_case_view.shows_case() and not world.survey_map.case_at(world.survey_map.cell)
	var shown: bool = main.hud.minimap.visible
	_press_map(main)
	check(world.survey_map.has_map() and removed and shown and main.hud.world_map.is_open
			and toast == InputSetup.with_keys(SurveyMap.FOUND_TEXT) and JSON.stringify(player.inventory.to_save()) == bag,
		"survey case: use gives the map and removes the case, toast \"%s\", then M opens the map and the minimap shows; nothing goes in the bag" % toast)
	main.queue_free()
	await get_tree().process_frame


func _test_survey_save() -> void:
	print("Survey case: saves")
	var main := await _fresh_run([], false)
	var world: World = main.world
	var unfound: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	_use_case(world, main.get_node("Logic/Objects/Player1"))
	var found: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	world.restore(unfound)
	var lost: bool = not world.survey_map.has_map() and not main.hud.minimap.visible and main.survey_case_view.shows_case()
	world.restore(found)
	var kept: bool = world.survey_map.has_map() and main.hud.minimap.visible and not main.survey_case_view.shows_case()
	world.restore(unfound)
	var old := unfound.duplicate()
	old.erase("survey_map")
	world.restore(old)
	check(lost and kept and world.survey_map.has_map() and main.hud.minimap.visible and SnapshotShape.fits({"world": old}, SnapshotShape.SAVE),
		"survey case: having the map survives save and load, not having it too, and an older save already has it")
	main.queue_free()
	await get_tree().process_frame


func _test_survey_coop() -> void:
	print("Survey case: co-op")
	var main := await _fresh_run([], false)
	var world: World = main.world
	var session := NetSession.of(get_tree())
	var joined := session.host_run(main, 0, LOOPBACK) == OK and not (await _client([])).is_empty()
	var before: Array = []
	var after: Array = []
	if joined:
		GameClock.set_speed_index(1)
		before = (await _ask("sections")).get("survey_map", [])
		var guest: Player = main.coop.player(2)
		guest.global_position = world.center_of(world.survey_map.cell + Vector2i.LEFT)
		guest.facing = Vector2.RIGHT
		# Frames are not paced, so wait on the clock: first until the client shows its colonist there.
		var deadline := Time.get_ticks_msec() + ANSWER_MS
		while Time.get_ticks_msec() < deadline:
			var shown: Vector2 = (await _ask("movers")).get("at", {}).get("player 2", Vector2.INF)
			if shown.distance_to(guest.global_position) <= 2.0:
				break
			await _frame()
		await _ask("do tap p1_use")
		deadline = Time.get_ticks_msec() + ANSWER_MS
		while Time.get_ticks_msec() < deadline and after != [true, true]:
			after = (await _ask("sections")).get("survey_map", [])
			await _frame()
	check(joined and before == [false, false] and after == [true, true] and world.survey_map.has_map() and main.hud.minimap.visible,
		"survey case: a co-op guest picks it up and the host and guest both have the map (guest before %s, after %s)" % [before, after])
	await _end_run(main)
