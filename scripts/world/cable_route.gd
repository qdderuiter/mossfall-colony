class_name CableRoute
extends RefCounted
## The ground cable between two structures: the free cells it needs, or why it can't be laid.

const MAX_CELLS := 32  # longest single run; go on from the cable for more
## Sideways first, so in the open the shortest route is straight lines with one corner.
const STEPS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
const PICK_START := "Start at a building, pole or cable"
const PICK_END := "End at a building, pole or cable"
const SAME_ENDS := "Pick another building to connect to"
const TOO_FAR := "Too far, %d cells at most" % MAX_CELLS
const BLOCKED := "No free way through"
const CONNECTED := "Already connected"

var cells: Array[Vector2i] = []  # where new cable goes, in order from the start
var error := ""


## What a cable picked or dropped on `cell` joins: whatever stands there, else a building bigger than one cell with a
## side against it, so a big one is easy to hit. `from`, where the cable starts, is picked only when no other is there.
static func end_at(world: World, cell: Vector2i, from: Building = null) -> Building:
	var here := world.building_at(cell)
	if here != null:
		return here
	var found: Building = null
	for side in PowerGrid.SIDES:
		var b := world.building_at(cell + side)
		if b != null and b.size != Vector2i.ONE:
			if b != from:
				return b
			found = b
	return found


## The route from `start` (null while the player has not picked one) to what `to` joins (see `end_at`). On open ground it
## still finds the way, so the ghost can follow the cursor, but `error` says it has to end somewhere.
static func plan(world: World, start: Building, to: Vector2i) -> CableRoute:
	var route := CableRoute.new()
	var goal := end_at(world, to, start)
	if start == null:
		route.error = "" if goal != null else PICK_START
		return route
	if goal == start:
		route.error = SAME_ENDS
		return route
	# Side by side and already joined: a cable against one of them, or a pole beside it.
	if goal != null and PowerGrid.cell_distance(start, goal) == 1 and PowerGrid.connects(start, goal):
		route.error = CONNECTED
		return route
	var ends: Array[Vector2i] = [to]
	if goal != null:
		ends = goal.cells()
	var path := _shortest(world, start.cells(), ends, goal != null)
	for c in path:
		if world.building_at(c) == null:  # cable that already lies there is reused
			route.cells.append(c)
	if goal == null:
		route.error = PICK_END
	elif path.is_empty():
		var away := (to - start.cell).abs()
		route.error = TOO_FAR if away.x + away.y > MAX_CELLS else BLOCKED
	elif route.cells.is_empty():
		route.error = CONNECTED
	return route


## Breadth-first search over free cells and cable, at most MAX_CELLS between the two ends. The path runs from a cell
## of `from` to one of `ends`, both included; empty when there is none. With `between_structures` it never steps straight
## from the start onto the end: two structures that touch still need cable between them, laid round the outside.
static func _shortest(world: World, from: Array[Vector2i], ends: Array[Vector2i], between_structures: bool) -> Array[Vector2i]:
	var came := {}  # cell -> the cell before it
	var walked := {}  # cell -> steps from the start
	var queue: Array[Vector2i] = from.duplicate()
	for c in from:
		came[c] = c
		walked[c] = 0
	var next := 0
	while next < queue.size():
		var at := queue[next]
		next += 1
		if at in ends:
			var path: Array[Vector2i] = [at]
			while came[at] != at:
				at = came[at]
				path.append(at)
			path.reverse()
			return path
		var away := (at - ends[0]).abs()
		# The second half skips cells too far from the goal to matter, so the search stays small.
		if walked[at] > MAX_CELLS or walked[at] + away.x + away.y > MAX_CELLS + ends.size():
			continue
		for step in STEPS:
			var c := at + step
			if between_structures and came[at] == at and c in ends and not world.building_at(at) is Cable \
					and not world.building_at(c) is Cable:
				continue
			if not came.has(c) and (c in ends or _passable(world, c)):
				came[c] = at
				walked[c] = int(walked[at]) + 1
				queue.append(c)
	return []


static func _passable(world: World, c: Vector2i) -> bool:
	return world.building_at(c) is Cable or world.placement_error(Buildings.CABLE, c) == ""
