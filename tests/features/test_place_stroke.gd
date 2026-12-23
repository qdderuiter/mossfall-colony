extends "res://tests/test_base.gd"
## Place strokes (#616): one press places one machine, rows only for buildings that opt in, no lag.

const ROW_BLOCK := Vector2i(12, 5)  # open land the stroke tests need: the players on the top line, the rows below
const ROW_A := 2  # line of the block with the first row (a 2x2 building there still fits the block)
const ROW_B := 3  # line with a second row of single cells
const JUMP_CELLS := 10  # how far the cursor jumps in one frame in the issue's reproduction
const PLACEMENTS := 20  # placements of each machine timed, as the issue asks
const FRAME_BUDGET_MS := 16.0  # the issue's limit for a placement frame (script time); one spike per machine may exceed it
const DRAGGABLE: Array[String] = ["crate", "solar", "power_pole", "lamp_post", "planter", "road"]  # in Buildings.DEFS order
const MACHINES: Array[String] = ["smelter", "drill", "fabricator", "silo"]


func run() -> bool:
	await _test_jump_reproduction()
	await _test_one_building_per_press()
	_test_budget_rule()
	await _test_placement_lag()
	await _test_undo_and_coop()
	return true


## The issue's reproduction: press on a cell, then the cursor jumps JUMP_CELLS in one frame with the button held.
func _test_jump_reproduction() -> void:
	print("Cursor jump while placing a machine")
	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var row := _row_start(world, p, ROW_A)
	var cost: Dictionary = Buildings.def("smelter").cost  # {"regolith": 15, "iron_ore": 5}
	_fund(p, cost, JUMP_CELLS + 1)
	p.start_placing("smelter")
	await _feed(p, [_mouse(row, true), _mouse(row + Vector2i(JUMP_CELLS, 0), false)])
	var built := _count_on_row(world, "smelter", row, JUMP_CELLS + 1)
	check(built == 1, "a press and a %d-cell cursor jump place one smelter (%d on the row)" % [JUMP_CELLS, built])
	check(p.inventory.count("regolith") == cost.regolith * JUMP_CELLS and p.inventory.count("iron_ore") == cost.iron_ore * JUMP_CELLS,
		"the smelter is paid once (%d Rock, %d Iron ore left)" % [p.inventory.count("regolith"), p.inventory.count("iron_ore")])
	main.queue_free()
	await get_tree().process_frame


## Machines: one per press, whatever the cursor or a held key does. Rows only for the opt-in pieces, and only over
## cells the cursor crossed between two frames.
func _test_one_building_per_press() -> void:
	print("One building per press")
	var opted: Array[String] = []
	var small_and_cheap := true
	for id: String in Buildings.DEFS:
		if Buildings.is_draggable(id):
			opted.append(id)
			var items := 0
			for item: String in Buildings.def(id).cost:
				items += int(Buildings.def(id).cost[item])
			small_and_cheap = small_and_cheap and Buildings.size_of(id, 0) == Vector2i.ONE and items <= Buildings.DRAG_MAX_COST
	check(opted == DRAGGABLE, "only crate, solar, power pole, lamp post, planter and road lay rows (%s)" % [opted])
	check(small_and_cheap, "every row piece is one cell and costs at most %d items" % Buildings.DRAG_MAX_COST)
	check(MACHINES.all(func(id: String) -> bool: return not Buildings.is_draggable(id)), "smelter, drill, fabricator and silo never lay rows")
	Buildings.test_defs["big_crate"] = Buildings.def("crate").duplicate()
	Buildings.test_defs["big_crate"]["size"] = Vector2i(2, 2)
	check(not Buildings.is_draggable("big_crate"), "a building bigger than one cell lays no rows even with drag set")
	Buildings.test_defs.erase("big_crate")

	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var row := _row_start(world, p, ROW_A)
	_fund(p, Buildings.def("smelter").cost, 5)
	p.start_placing("smelter")
	await _feed(p, [_mouse(row, true), _mouse(row + Vector2i(1, 0), false), _mouse(row + Vector2i(2, 0), false),
		_mouse(row + Vector2i(3, 0), false), _mouse(row + Vector2i(4, 0), false)])
	var smelters := _count_on_row(world, "smelter", row, 5)
	check(smelters == 1, "holding the button over 4 more cells, one a frame, places one smelter (%d)" % smelters)
	_clear_row(world, row, ROW_BLOCK.x)

	_fund(p, Buildings.def("fabricator").cost, 4)  # {"iron_plate": 10, "copper_wire": 10, "glass": 2}
	world.note_item("copper_wire")  # the fabricator unlocks once wire was seen
	p.start_placing("fabricator")
	await _feed(p, [_key(row, true), _key(row + Vector2i(2, 0), false), _key(row + Vector2i(4, 0), false), _key(row + Vector2i(6, 0), false)])
	var fabricators := _count_on_row(world, "fabricator", row, ROW_BLOCK.x)
	check(fabricators == 1 and p.inventory.count("iron_plate") == 30,
		"holding the use key while the cursor moves places one fabricator, paid once (%d, %d Iron plate left)" % [fabricators, p.inventory.count("iron_plate")])
	_clear_row(world, row, ROW_BLOCK.x)

	var crate_cost: Dictionary = Buildings.def("crate").cost  # {"regolith": 8}
	_fund(p, crate_cost, ROW_BLOCK.x * 2)
	p.start_placing("crate")
	await _feed(p, [_mouse(row, true), _mouse(row + Vector2i(1, 0), false), _mouse(row + Vector2i(3, 0), false)])
	var walked := _count_on_row(world, "crate", row, ROW_BLOCK.x)
	check(walked == 4, "crates fill every cell the cursor crossed, 1 then 2 cells a frame (%d crates)" % walked)
	var row_b := row + Vector2i(0, ROW_B - ROW_A)
	await _feed(p, [_mouse(row_b, true), _mouse(row_b + Vector2i(JUMP_CELLS, 0), false), _mouse(row_b + Vector2i(JUMP_CELLS + 1, 0), false)])
	var jumped := _count_on_row(world, "crate", row_b, ROW_BLOCK.x)
	check(jumped == 2 and world.building_at(row_b + Vector2i(JUMP_CELLS, 0)) == null,
		"a %d-cell jump lays no crate on the cells it skipped, the stroke goes on after it (%d crates)" % [JUMP_CELLS, jumped])
	check(p.inventory.count("regolith") == crate_cost.regolith * (ROW_BLOCK.x * 2 - 6), "each of the 6 crates is paid once")
	main.queue_free()
	await get_tree().process_frame


## The timing rule on made-up frame times: one spike on a shared runner passes, the slow silo placement of #666 fails.
func _test_budget_rule() -> void:
	print("Placement budget rule")
	var spiked := PackedFloat32Array()
	spiked.resize(PLACEMENTS)
	spiked.fill(7.97)  # median and worst of the CI run that failed on one frame
	spiked[0] = 18.24
	check(_within_budget(PerfReport.placing_stats(spiked)), "one 18.24 ms spike among 7.97 ms frames passes")
	var regressed := PackedFloat32Array()
	regressed.resize(PLACEMENTS)
	regressed.fill(16.0)  # the regression's median, every frame at or over the budget
	check(not _within_budget(PerfReport.placing_stats(regressed)), "20 placements with a 16 ms median fail")
	var two_slow := spiked.duplicate()
	two_slow[1] = 16.99  # a slow silo frame measured before #666
	check(not _within_budget(PerfReport.placing_stats(two_slow)), "a second frame over the budget fails")


## Whether every placement but the single slowest stayed under FRAME_BUDGET_MS.
static func _within_budget(stats: Dictionary) -> bool:
	return float(stats.second_worst) < FRAME_BUDGET_MS


## Placing a smelter, drill, fabricator and silo PLACEMENTS times each on the reference colony (seed 42): all but one
## placement frame stay under FRAME_BUDGET_MS, and the cover that is rebuilt over the next frames ends up the same.
func _test_placement_lag() -> void:
	print("Placement frame time")
	var main := await _fresh_run()
	var world: World = main.world
	var scatter: MeadowScatter = main.meadow
	PerfReport.SCREENSHOT_TOOL.place_colony(world, main.get_node("Logic/Objects/Player1"))
	scatter.finish_pending()
	GameClock.set_speed_index(1)
	var times := await PerfReport.time_placing(main, PLACEMENTS)
	for id in MACHINES:
		var t: Dictionary = times[id]
		check(int(t.placed) == PLACEMENTS and _within_budget(t),
			"placing %d %ss: median %.2f ms, second worst %.2f ms (under %.0f ms), worst %.2f ms" % [t.placed, id, t.median, t.second_worst, FRAME_BUDGET_MS, t.worst])
	GameClock.set_speed_index(0)
	var spread := [scatter.instance_count(), scatter.edge_hash(), scatter.highland_hash()]
	scatter.rebuild_all()
	var whole := [scatter.instance_count(), scatter.edge_hash(), scatter.highland_hash()]
	check(spread == whole, "cover rebuilt over later frames equals a full rebuild (%s, %s)" % [spread, whole])
	main.queue_free()
	await get_tree().process_frame


## Undo takes back exactly what a stroke placed and refunds it once; in co-op each player has its own stroke.
func _test_undo_and_coop() -> void:
	print("Stroke undo and co-op strokes")
	var main := await _fresh_shared_run()
	var world: World = main.world
	var coop: Coop = main.coop
	coop.join(InputSetup.KEYS_RIGHT)
	coop.finish_join(coop.overlay.picker_choice())
	var p1 := coop.player(1)
	var p2 := coop.player(2)
	var row := _row_start(world, p1, ROW_A)
	var row_b := row + Vector2i(0, ROW_B - ROW_A)
	p2.global_position = world.center_of(row + Vector2i(ROW_BLOCK.x - 2, -ROW_A))  # top line, right end
	p2.velocity = Vector2.ZERO
	var crate_cost: Dictionary = Buildings.def("crate").cost
	_fund(p1, crate_cost, 4)
	p1.start_placing("crate")
	await _feed(p1, [_mouse(row, true), _mouse(row + Vector2i(1, 0), false), _mouse(row + Vector2i(2, 0), false)])
	check(_count_on_row(world, "crate", row, ROW_BLOCK.x) == 3 and p1.undo_last(), "a 3-crate stroke can be undone")
	check(_count_on_row(world, "crate", row, ROW_BLOCK.x) == 0 and p1.inventory.count("regolith") == crate_cost.regolith * 4,
		"undo removes the 3 crates and refunds exactly 24 Rock (%d Rock)" % p1.inventory.count("regolith"))

	var smelter_cost: Dictionary = Buildings.def("smelter").cost
	_fund(p1, smelter_cost, 2)
	p1.start_placing("smelter")
	await _feed(p1, [_mouse(row, true), _mouse(row + Vector2i(JUMP_CELLS, 0), false)])
	check(p1.undo_last() and _count_on_row(world, "smelter", row, ROW_BLOCK.x) == 0, "undo after a jump removes the one smelter")
	check(p1.inventory.count("regolith") == smelter_cost.regolith * 2 and p1.inventory.count("iron_ore") == smelter_cost.iron_ore * 2,
		"the smelter was paid and refunded once (%d Rock, %d Iron ore)" % [p1.inventory.count("regolith"), p1.inventory.count("iron_ore")])

	_fund(p1, crate_cost, 4)
	_fund(p2, crate_cost, 4)
	p1.start_placing("crate")
	p2.start_placing("crate")
	var p2_start := row_b + Vector2i(ROW_BLOCK.x - 4, 0)
	await _feed_pair(p1, [_mouse(row, true), _mouse(row + Vector2i(1, 0), false), _mouse(row + Vector2i(2, 0), false)],
		p2, [_mouse(p2_start, true), PlayerInput.new(), _mouse(p2_start + Vector2i(2, 0), false)])
	var mine := _count_on_row(world, "crate", row, ROW_BLOCK.x)
	var theirs := _count_on_row(world, "crate", row_b, ROW_BLOCK.x)
	check(mine == 3 and theirs == 1, "player 2 letting go ends only their stroke (player 1: %d crates, player 2: %d)" % [mine, theirs])
	p1.undo_last()
	check(_count_on_row(world, "crate", row, ROW_BLOCK.x) == 0 and world.building_at(p2_start) != null, "player 1's undo leaves player 2's crate")
	check(p2.undo_last() and world.building_at(p2_start) == null, "player 2's undo takes back their own crate")
	main.queue_free()
	await get_tree().process_frame


## The first cell of the row on `line` of an open ROW_BLOCK, with `p` standing on its top line, in build range of every cell.
func _row_start(world: World, p: Player, line: int) -> Vector2i:
	var block := _find_block(world, world.gen.spawn_cell, ROW_BLOCK.x, ROW_BLOCK.y)
	p.global_position = world.center_of(block + Vector2i(ROW_BLOCK.x / 2, 0))
	p.velocity = Vector2.ZERO
	return block + Vector2i(0, line)


## Gives `p` a fresh inventory holding `cost` `times` over.
func _fund(p: Player, cost: Dictionary, times: int) -> void:
	p.inventory = Inventory.new(Gear.BASE_SLOTS * 2)
	for item: String in cost:
		p.inventory.add(item, cost[item] * times)


## How many `id` buildings are anchored on the `length` cells right of `start`.
func _count_on_row(world: World, id: String, start: Vector2i, length: int) -> int:
	var n := 0
	for i in length:
		var b := world.building_at(start + Vector2i(i, 0))
		if b != null and b.id == id and b.cell == start + Vector2i(i, 0):
			n += 1
	return n


func _clear_row(world: World, start: Vector2i, length: int) -> void:
	for i in length:
		world.remove_building(start + Vector2i(i, 0))


## A mouse frame on `cell` with the left button held; `press`: the button went down this frame.
static func _mouse(cell: Vector2i, press: bool) -> PlayerInput:
	var f := PlayerInput.new()
	f.cursor_cell = cell
	f.mouse_left = true
	f.mouse_left_pressed = press
	return f


## A frame with the use key held and the cursor on `cell`; `press`: the key went down this frame.
static func _key(cell: Vector2i, press: bool) -> PlayerInput:
	var f := PlayerInput.new()
	f.cursor_cell = cell
	f.held.append("use")
	if press:
		f.pressed.append("use")
	return f


## Hands `p` one frame per physics tick, back to back, so a held button never sees a tick of local (empty) input.
func _feed(p: Player, frames: Array[PlayerInput]) -> void:
	await _feed_pair(p, frames, null, [])


## Like _feed, for two players at once: frame i of each goes into the same tick.
func _feed_pair(a: Player, frames_a: Array[PlayerInput], b: Player, frames_b: Array[PlayerInput]) -> void:
	await get_tree().physics_frame  # the start of a tick: the players have not read their input yet
	for i in frames_a.size():
		a.inject_input(frames_a[i])
		if b != null:
			b.inject_input(frames_b[i])
		await get_tree().physics_frame
