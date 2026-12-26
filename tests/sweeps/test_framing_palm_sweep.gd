extends "res://tests/test_base.gd"
## The palms that frame a clearing are trees (#1180), and trees block: over many seeds they close no way and leave the ground
## around the pod free.

const SEEDS := 20  # seeds 1..SEEDS are tried at every map size
const RING_FREE_MIN := 0.5  # share of the ground from the pod to the far edge of the ring that stays free to walk and build on
const VIEW_HALF := Vector2i(10, 8)  # half the cells the 1.25 zoom shows at 1600x900, round the pod
const MIN_VIEW_PALMS := 6  # framing palms inside that view, to read as a frame
const OPEN_SHARE_MIN := 0.35  # of the red plains, without a deposit within 3 cells, on the usual size and up
const SMALL_MAP_KEPT := 0.75  # of the open meadow a smaller map has without framing palms


func run() -> bool:
	print("Framing palms over many seeds")
	_test_room()
	return true


## The worlds are independent, so they are made and judged on worker threads.
func _test_room() -> void:
	var sizes := GameRules.MAP_SIZES
	var rows: Array[Dictionary] = []
	rows.resize(SEEDS * sizes.size())
	var judge := func(i: int) -> void:
		rows[i] = _judge(WorldGen.new().generate(i / sizes.size() + 1, sizes[i % sizes.size()]))
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(judge, rows.size()))
	var closed: Array[String] = []
	var crowded: Array[String] = []
	var bare: Array[String] = []
	var closed_in: Array[String] = []
	var fewest_palms := 9999
	var fewest_in_view := 9999
	var least_free := 1.0
	for i in rows.size():
		var world_name := "seed %d size %d" % [i / sizes.size() + 1, sizes[i % sizes.size()]]
		if rows[i].cut_off > 0:
			closed.append("%s: %d cells" % [world_name, rows[i].cut_off])
		if rows[i].near_pod > 0 or rows[i].free < RING_FREE_MIN:
			crowded.append("%s: %d palms, %.2f free" % [world_name, rows[i].near_pod, rows[i].free])
		if rows[i].in_view < MIN_VIEW_PALMS:
			bare.append("%s: %d" % [world_name, rows[i].in_view])
		var small: bool = sizes[i % sizes.size()] < WorldGen.BASE_GRID
		var enough := SMALL_MAP_KEPT * float(rows[i].open_before) if small else minf(OPEN_SHARE_MIN, rows[i].open_before)
		if rows[i].open < enough:
			closed_in.append("%s: %.3f of %.3f" % [world_name, rows[i].open, rows[i].open_before])
		fewest_in_view = mini(fewest_in_view, rows[i].in_view)
		fewest_palms = mini(fewest_palms, rows[i].palms)
		least_free = minf(least_free, rows[i].free)
	check(closed.is_empty() and fewest_palms > 0,
		"%d seeds at every map size: framing palms (at least %d a map) leave every cell in reach of the pod in reach %s" % [SEEDS, fewest_palms, closed.slice(0, 6)])
	check(crowded.is_empty(), "and none stands within %d cells of the pod, with at least %d%% of the ground within %d cells free %s"
		% [int(PalmFraming.CLEAR_CELLS), int(least_free * 100.0), int(PalmFraming.RING_CELLS), crowded.slice(0, 6)])
	check(bare.is_empty(), "at least %d framing palms stand in view of the pod in every world %s" % [fewest_in_view, bare])
	check(closed_in.is_empty(), "framing palms leave %d%% of the plains open meadow, or all there was, and small maps %d%% of theirs %s"
		% [int(OPEN_SHARE_MIN * 100.0), int(SMALL_MAP_KEPT * 100.0), closed_in.slice(0, 6)])


func _judge(g: WorldGen) -> Dictionary:
	var with_palms := {}
	for cell: Vector2i in Finds.reachable_land(g):
		with_palms[cell] = true
	var near_pod := 0
	var free := 0
	var around := 0
	var reach := ceili(PalmFraming.RING_CELLS)
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var from_pod := Vector2(dx, dy).length()
			if from_pod <= PalmFraming.RING_CELLS:
				around += 1
				free += 1 if g.is_walkable(g.spawn_cell + Vector2i(dx, dy)) else 0
				near_pod += 1 if from_pod < PalmFraming.CLEAR_CELLS and g.framing_palms.has(g.spawn_cell + Vector2i(dx, dy)) else 0
	var in_view := 0
	var open := _open_share(g)
	for cell: Vector2i in g.framing_palms:
		var from_pod := (cell - g.spawn_cell).abs()
		in_view += 1 if from_pod.x <= VIEW_HALF.x and from_pod.y <= VIEW_HALF.y else 0
		g.deposits.erase(cell)
	var cut_off := 0
	for cell: Vector2i in Finds.reachable_land(g):
		cut_off += 0 if with_palms.has(cell) or g.framing_palms.has(cell) else 1
	return {"palms": g.framing_palms.size(), "cut_off": cut_off, "near_pod": near_pod, "free": float(free) / around,
		"in_view": in_view, "open": open, "open_before": _open_share(g)}


## Share of the red plains with no deposit within 3 cells.
func _open_share(g: WorldGen) -> float:
	var near := {}
	for cell: Vector2i in g.deposits:
		for dy in range(-3, 4):
			for dx in range(-3, 4):
				near[cell + Vector2i(dx, dy)] = true
	var plains := 0
	var open := 0
	for y in g.grid:
		for x in g.grid:
			var c := Vector2i(x, y)
			if g.region_at(c) == WorldGen.Region.RED_PLAINS:
				plains += 1
				open += 0 if near.has(c) else 1
	return float(open) / plains
