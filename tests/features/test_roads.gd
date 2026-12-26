extends "res://tests/test_base.gd"
## Roads (#196): placing by drag and removing, walking speed, settler paths, joining, and saving.

const BLOCK := Vector2i(13, 7)  # open land every test works in
const ROW := 3  # line of the block the road is laid on
const DRAG_LENGTH := 4
const WARMUP_FRAMES := 15  # physics frames for the player to reach full speed
const WALK_FRAMES := 30  # physics frames the walk is measured over
const RATIO_TOLERANCE := 0.01


func run() -> bool:
	await _test_place_and_remove()
	await _test_confirm_and_paste()
	await _test_walk_speed()
	await _test_settler_paths()
	await _test_never_blocks_and_saves()
	return true


func _test_place_and_remove() -> void:
	print("Roads: placing and removing")
	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var start := _stand_at_block(world, p) + Vector2i(1, ROW)
	p.inventory = Inventory.new(Gear.BASE_SLOTS)
	p.inventory.add("regolith", 10)
	p.start_placing(Roads.ID)
	var frames: Array[PlayerInput] = []
	for i in DRAG_LENGTH:
		frames.append(_mouse(start + Vector2i(i, 0), i == 0))
	await _feed(p, frames)
	var laid := range(DRAG_LENGTH).all(func(i: int) -> bool: return world.roads.has(start + Vector2i(i, 0)))
	var paid := 10 - p.inventory.count("regolith")
	var no_building := world.building_at(start) == null
	p.demolish_at(start)
	var removed := not world.roads.has(start) and p.inventory.count("regolith") == 10 - DRAG_LENGTH + 1
	p.undo_last()
	check(Buildings.menu_ids().has(Roads.ID) and Buildings.size_of(Roads.ID, 0) == Vector2i.ONE and Buildings.cost_of(Roads.ID) == {"regolith": 1}
		and Buildings.is_draggable(Roads.ID) and laid and paid == DRAG_LENGTH and no_building and removed and world.roads.has(start),
		"road is a 1x1 card costing 1 rock: a drag lays %d for %d, remove gives it back, undo relays it" % [DRAG_LENGTH, paid])
	p.demolish_at(start)
	check(world.roads.mask_at(start + Vector2i(1, 0)) == 1 << Roads.ARMS.find(Vector2i.RIGHT)
		and world.roads.mask_at(start + Vector2i(2, 0)) == (1 << Roads.ARMS.find(Vector2i.RIGHT)) | (1 << Roads.ARMS.find(Vector2i.LEFT)),
		"a road joins its road neighbours: an end has one arm, a straight two")
	main.queue_free()
	await get_tree().process_frame


## Removing a road asks like any structure (#743), and a layout can't smuggle a road into a paste (#760).
func _test_confirm_and_paste() -> void:
	print("Roads: remove question and paste")
	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var cell := _stand_at_block(world, p) + Vector2i(2, ROW)
	var asked_before := GameSettings.confirm_remove
	GameSettings.confirm_remove = true
	world.roads.lay(cell)
	p.request_removal(cell)
	var asked := world.roads.has(cell) and p.removal_cell == cell and p.removal.asked_name() == "Road"
	p.removal.cancel()
	var kept := world.roads.has(cell)
	p.request_removal(cell)
	p.removal.confirm()
	check(asked and kept and not world.roads.has(cell), "removing a road asks first: cancel keeps it, confirm removes it")
	GameSettings.confirm_remove = asked_before
	p.inventory = Inventory.new(Gear.BASE_SLOTS)
	p.inventory.add("regolith", 5)
	var pasted: Array = [{"id": Roads.ID, "offset": Vector2i.ZERO, "rot": 0}]
	var clean := Blueprint.sanitize(pasted)
	p.paste_for_client(clean, cell)
	check(not Blueprint.can_copy(Roads.ID) and clean.is_empty() and p.inventory.count("regolith") == 5,
		"a pasted road piece is rejected and takes no rock")
	main.queue_free()
	await get_tree().process_frame


func _test_walk_speed() -> void:
	print("Roads: walking speed")
	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var start := _stand_at_block(world, p) + Vector2i(1, ROW)
	var bare_player := await _walked(p, world.center_of(start))
	var settler := _settler(world, start)
	var bare_settler := _followed(world, settler, start)
	for i in BLOCK.x - 1:
		world.roads.lay(start + Vector2i(i - 1, 0))
	var road_player := await _walked(p, world.center_of(start))
	var road_settler := _followed(world, settler, start)
	check(absf(road_player / bare_player - 1.3) < RATIO_TOLERANCE and absf(road_settler / bare_settler - 1.3) < RATIO_TOLERANCE,
		"walking on road is 1.3x: player %.3f, settler %.3f" % [road_player / bare_player, road_settler / bare_settler])
	main.queue_free()
	await get_tree().process_frame


func _test_settler_paths() -> void:
	print("Roads: settler paths")
	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var from := _stand_at_block(world, p) + Vector2i(1, ROW)
	var to := from + Vector2i(10, 0)  # 10 steps straight
	var straight := world.colony.find_path(from, from, to)
	# A road one line up: up, along and down is 12 steps, 20% longer than 10.
	for i in 11:
		world.roads.lay(from + Vector2i(i, -1))
	var by_road := world.colony.find_path(from, from, to)
	var on_road := by_road.filter(world.roads.has).size()
	check(straight.size() == 11 and by_road.size() == 13 and on_road == 11,
		"a road route 20%% longer is preferred: %d steps straight, %d by road" % [straight.size() - 1, by_road.size() - 1])
	main.queue_free()
	await get_tree().process_frame


func _test_never_blocks_and_saves() -> void:
	print("Roads: never blocking, saving")
	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var cell := _stand_at_block(world, p) + Vector2i(3, ROW)
	world.roads.lay(cell)
	var sent := world.cell_state(cell)
	world.roads.lift(cell)
	world.mirror_cell(cell, sent)
	check(world.roads.has(cell), "a co-op client takes a road over from the host's cell state")
	var open := world.colony.is_open(cell) and world.gen.is_walkable(cell) and world.placement_error("crate", cell) == ""
	var old := world.snapshot()
	old.erase("roads")  # a save from before roads
	world.place_building("crate", cell)
	var built := world.building_at(cell) != null
	world.remove_building(cell)
	var saved: Variant = JSON.parse_string(JSON.stringify(world.snapshot()))
	world.roads.lift(cell)
	world.restore(saved)
	var came_back := world.roads.cells.keys() == [cell] and SnapshotShape.fits({"world": saved}, SnapshotShape.SAVE)
	world.restore(JSON.parse_string(JSON.stringify(old)))
	check(open and built and came_back and world.roads.cells.is_empty() and not world.buildings.is_empty(),
		"a road blocks no building or path, is saved as a cell set, and a save without roads loads")
	main.queue_free()
	await get_tree().process_frame


## Stands `p` in a fresh open block, out of the way of the test row; returns the block's top-left cell.
func _stand_at_block(world: World, p: Player) -> Vector2i:
	var block := _find_block(world, world.gen.spawn_cell, BLOCK.x, BLOCK.y)
	p.global_position = world.center_of(block)
	p.velocity = Vector2.ZERO
	return block


## Px walked by `p` to the right from `from` in WALK_FRAMES frames at full speed.
func _walked(p: Player, from: Vector2) -> float:
	p.global_position = from
	p.velocity = Vector2.ZERO
	GameClock.set_speed_index(1)  # nobody walks on a stopped clock
	var walk := PlayerInput.new()
	walk.direction = Vector2.RIGHT
	await get_tree().physics_frame
	var before := 0.0
	for i in WARMUP_FRAMES + WALK_FRAMES:
		if i == WARMUP_FRAMES:
			before = p.global_position.x
		p.inject_input(walk)
		await get_tree().physics_frame
	GameClock.set_speed_index(0)
	return p.global_position.x - before


func _settler(world: World, near: Vector2i) -> Settler:
	var hab := world.place_building("habitat", _spot_near(world, "habitat", near + Vector2i(0, 8))) as Habitat
	var s := world.colony.spawn_settler(hab)
	s.set_physics_process(false)
	s.set_process(false)
	return s


## Px `s` covers in one second of following a straight path from `from`.
func _followed(world: World, s: Settler, from: Vector2i) -> float:
	s.global_position = world.center_of(from)
	s._path = [world.center_of(from + Vector2i(8, 0))] as Array[Vector2]
	s._follow(0.25)
	return s.global_position.x - world.center_of(from).x


static func _mouse(cell: Vector2i, press: bool) -> PlayerInput:
	var f := PlayerInput.new()
	f.cursor_cell = cell
	f.mouse_left = true
	f.mouse_left_pressed = press
	return f


func _feed(p: Player, frames: Array[PlayerInput]) -> void:
	await get_tree().physics_frame
	for frame in frames:
		p.inject_input(frame)
		await get_tree().physics_frame
