class_name ClickWalk
extends RefCounted
## Steers a colonist to the deposit the left button is held on until it is in reach (#828). It only hands back a
## walk direction, the same thing the movement keys make, so a co-op host walks a joined player too.

const RANGE := 48  # cells the route search spreads from the colonist, more than one screen shows
const ARRIVE_PX := 4.0  # this close to a cell's centre counts as there
const MOVED_PX := 8.0  # screen pixels the mouse travels before it counts as pointed somewhere else
const SIDES: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]

var _goal := PlayerInput.NO_CELL  # the deposit walked to
var _route: Array[Vector2i] = []  # cells still to walk through
var _pointer := Vector2.ZERO  # where the mouse was on screen when it picked _goal
var _keys_took_over := false  # a movement key was pressed: no more walking until the button is let go


## The button is up: forget the walk.
func reset() -> void:
	_goal = PlayerInput.NO_CELL
	_route.clear()
	_keys_took_over = false


## The cells the button counts as held on. The camera follows the walk, so a mouse held still drifts over other
## cells: once a walk has a deposit, it stays that one until the mouse itself moves onto another.
func held_on(world: World, clicked: Array[Vector2i], pointer: Vector2) -> Array[Vector2i]:
	if _goal == PlayerInput.NO_CELL or _keys_took_over:
		return clicked
	if pointer.distance_to(_pointer) > MOVED_PX:
		for cell in clicked:
			if _is_target(world, cell):
				_goal = PlayerInput.NO_CELL  # steer() takes the new one
				return clicked
	return [_goal] as Array[Vector2i]


## The direction to walk this tick while the button is held over `clicked` cells, `keys` being what the movement keys
## ask for. `in_reach`: the deposit under the cursor is next to the colonist already.
func steer(world: World, from_px: Vector2, clicked: Array[Vector2i], keys: Vector2, in_reach: bool, pointer: Vector2) -> Vector2:
	_keys_took_over = _keys_took_over or keys != Vector2.ZERO
	if _keys_took_over:
		return keys
	if in_reach:
		return Vector2.ZERO
	for cell in clicked:
		if _is_target(world, cell):
			if cell != _goal:
				_goal = cell
				_pointer = pointer
				_route = route(world, world.cell_of(from_px), cell)
			break
	if not _is_target(world, _goal):  # mined out, or nothing picked yet
		return Vector2.ZERO
	while not _route.is_empty() and from_px.distance_to(world.center_of(_route[0])) <= ARRIVE_PX:
		_route.pop_front()
	return Vector2.ZERO if _route.is_empty() else from_px.direction_to(world.center_of(_route[0]))


## Open cells from `from` to one next to `target`, around everything solid. Ends straight beside it when it can,
## since a co-op host only mines the cell the colonist faces. Empty when there is no way there.
static func route(world: World, from: Vector2i, target: Vector2i) -> Array[Vector2i]:
	var came_from := {from: from}
	var queue: Array[Vector2i] = [from]
	var corner := PlayerInput.NO_CELL  # the first cell that only touches the target diagonally
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		var offset := (target - cell).abs()
		if offset.x + offset.y == 1:
			return _walked(came_from, from, cell)
		if corner == PlayerInput.NO_CELL and offset == Vector2i.ONE:
			corner = cell
		for side in SIDES:
			var next := cell + side
			var away := (next - from).abs()
			if not came_from.has(next) and maxi(away.x, away.y) <= RANGE and world.colony.is_open(next):
				came_from[next] = cell
				queue.append(next)
	return [] as Array[Vector2i] if corner == PlayerInput.NO_CELL else _walked(came_from, from, corner)


## The cells that lead from `from` to `to`. Just `from` when they are the same, to step to its centre.
static func _walked(came_from: Dictionary, from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = [to]
	while cells[0] != from and came_from[cells[0]] != from:
		cells.push_front(came_from[cells[0]])
	return cells


func _is_target(world: World, cell: Vector2i) -> bool:
	return cell != PlayerInput.NO_CELL and not world.deposit_at(cell).is_empty() and world.building_at(cell) == null
