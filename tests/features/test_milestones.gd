extends "res://tests/test_base.gd"
## Colony stages: reached from progress, saved, announced once, drawn round the colony, each with its arrival (#744).

const HOMES := 4  # two beds each: a bed stays free for the arrivals of the last stages
const SETTLERS_PER_STAGE: Array[int] = [0, 0, 3, 6]  # residents that reach stage 1, 2 and 3
const DECOR_PER_STAGE: Array[String] = ["", "lamps", "paths", "banners"]
const LAST_STAGE := 3
const FAR_OFF := Vector2i(12, 0)  # cells: nobody can build where a player stands


func run() -> bool:
	await _test_milestones()
	return true


func _test_milestones() -> void:
	print("Milestones: colony stages (#744)")
	var main := await _fresh_run()
	var world: World = main.world
	var decor: MilestoneDecor = main.milestone_decor
	var announced: Array[String] = []
	world.colony.milestones.reached.connect(func(row: Dictionary) -> void: announced.append(row.name))
	var homes := _build_homes(world)
	await _frames(2)
	var early := world.colony.milestones.stage

	# Each stage: the stage number, what stands for it, and who came.
	var stages: Array[int] = []
	var decorated := true
	var visitors: Array[int] = []  # how many arrived with each stage
	_finish_goals(main.goals, 8)
	await _frames(2)
	var at_eight := world.colony.milestones.stage
	for stage in range(1, LAST_STAGE + 1):
		if stage == 1:
			_finish_goals(main.goals, 9)
		var before := world.colony.arrivals
		var moved_in := 0
		while world.colony.settlers.size() < SETTLERS_PER_STAGE[stage]:
			world.colony.spawn_settler(_home_with_bed(homes))
			moved_in += 1
		await _frames(2)
		stages.append(world.colony.milestones.stage)
		decorated = decorated and not decor.cells_of(DECOR_PER_STAGE[stage]).is_empty()
		for later in range(stage + 1, LAST_STAGE + 1):
			decorated = decorated and decor.cells_of(DECOR_PER_STAGE[later]).is_empty()
		visitors.append(world.colony.arrivals - before - moved_in if world.colony.visitor != null else 0)
		if stage < LAST_STAGE and world.colony.visitor != null:
			world.colony.remove_settler(world.colony.visitor)

	var toasts: Array = main.hud.goal_overlay.toasts.map(func(t: Dictionary) -> String: return t.text)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	var lamps := decor.cells_of("lamps")
	world.colony.remove_settler(world.colony.visitor)
	world.restore(saved)
	await _frames(2)
	var restored := world.colony.milestones.stage
	world.colony.remove_settler(world.colony.settlers[0])  # fewer settlers do not take a stage back
	world.colony.spawn_settler(_home_with_bed(_homes_of(world)))
	await _frames(2)
	var toasted := Milestones.STAGES.all(func(row: Dictionary) -> bool:
		return toasts.count(Milestones.announcement(row)) == 1)
	check(early == 0 and stages == [1, 2, 3] and announced == ["Outpost", "Hamlet", "Village"] and toasted
		and restored == LAST_STAGE and world.colony.milestones.stage == LAST_STAGE,
		"three stages come from 9 goals, 3 and 6 settlers, each announced once, also after a save and load (%s)" % [announced])

	check(at_eight == 0 and stages[0] == 1 and Goals.in_chapter(1).size() + Goals.in_chapter(2).filter(
		func(g: Dictionary) -> bool: return not Goals.is_optional(g)).size() == 9,
		"the first stage asks for the 9 goals of the first two chapters, 8 are not enough")

	check(decorated and decor.cells_of("lamps") == lamps and await _is_only_decoration(world, decor),
		"each stage adds its decoration, lamps, paths, then banners, and building and walking go on through it (%d lamps, %d path cells, %d banners)"
		% [decor.cells_of("lamps").size(), decor.cells_of("paths").size(), decor.cells_of("banners").size()])

	check(visitors == [0, 1, 1], "stages 2 and 3 each bring one visitor (%s)" % [visitors])
	await _test_old_save(main, saved)
	main.queue_free()
	await get_tree().process_frame


## A save from before stages catches up from its own progress, and an arrival waits while someone is in the yard.
func _test_old_save(main: Node, saved: Dictionary) -> void:
	var world: World = main.world
	var old := saved.duplicate(true)
	(old.colony as Dictionary).erase("milestones")
	(old.colony as Dictionary).erase("visitor")
	if world.colony.visitor != null:
		world.colony.remove_settler(world.colony.visitor)
	world.restore(old)
	await _frames(2)
	var milestones := world.colony.milestones
	var first := world.colony.visitor
	var first_came := first != null
	var owed := milestones.arrivals_owed
	if first_came:
		world.colony.remove_settler(first)
	await _frames(2)
	check(milestones.stage == LAST_STAGE and first_came and owed == 1 and world.colony.visitor != null
		and milestones.arrivals_owed == 0,
		"an old save reaches its stages after loading, and its two arrivals come one after the other")


## Nothing of the decoration is in the way: every cell can be built on and walked, no part of it collides, and a
## building put on a lamp makes it stand elsewhere.
func _is_only_decoration(world: World, decor: MilestoneDecor) -> bool:
	(get_tree().get_first_node_in_group("players") as Player).global_position = world.center_of(world.gen.spawn_cell + FAR_OFF)
	var cells: Array = decor.cells_of("lamps") + decor.cells_of("paths") + decor.cells_of("banners")
	var free := cells.all(func(c: Vector2i) -> bool: return world.colony.is_open(c) and world.placement_error("crate", c) == "")
	var solid := decor.find_children("*", "CollisionObject3D", true, false).size()
	var lamp: Vector2i = decor.cells_of("lamps")[0]
	var crossed := world.colony.find_path(lamp, lamp + Vector2i.LEFT, lamp + Vector2i.RIGHT)
	world.place_building("crate", lamp)
	await _frames(2)
	return free and solid == 0 and crossed.size() > 0 and not decor.cells_of("lamps").has(lamp)


func _build_homes(world: World) -> Array[Habitat]:
	world.note_item("frame")
	for i in HOMES:
		var home := world.place_building("habitat", _spot_near(world, "habitat", world.gen.spawn_cell + Vector2i(4, -4))) as Habitat
		home.pantry = Habitat.PANTRY_MAX
	return _homes_of(world)


func _homes_of(world: World) -> Array[Habitat]:
	var out: Array[Habitat] = []
	for b: Building in world.buildings.values():
		if b is Habitat:
			out.append(b)
	return out


func _home_with_bed(homes: Array[Habitat]) -> Habitat:
	return homes.filter(func(h: Habitat) -> bool: return h.free_beds() > 0)[0]


func _finish_goals(tracker: GoalTracker, count: int) -> void:
	for i in count:
		tracker.done[Goals.GOALS[i].id] = 1.0


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame
