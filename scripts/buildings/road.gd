class_name Roads
extends RefCounted
## The road cells (#196). A road is a build menu card but not a Building: it is only a set of cells, so it never
## blocks building, walking or pathing. Players and settlers walk faster on it and settler paths prefer it.
## RoadView draws it in the terrain shader and ColonyYard thins its soil over it.

signal changed(cell: Vector2i)

const WORLD_PART := {"key": "roads", "setup": [World.Setup.BEFORE_MAP, 10],
	"phase": World.Phase.BEFORE_BUILDINGS, "order": 50, "default": [],
	"shape": [SnapshotShape.CELL]}
const ID := "road"
static var SPEED_MULT: float:  # walking speed on a road cell, for players and settlers
	get:
		return Tuning.num("road_bonus")
## Path weight of a cell without a road, against 1.0 on a road: equal to SPEED_MULT, so the cheapest path is the
## quickest one. Weighting the other cells (not discounting roads) keeps the A* distance estimate from overshooting.
static var OFF_ROAD_WEIGHT: float:
	get:
		return SPEED_MULT
## Neighbour bits of `mask_at`: the four sides first, then the four corners.
const ARMS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const CORNERS: Array[Vector2i] = [Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)]
const CORNER_BIT := 4  # the bit of CORNERS[0]
## Drawn shape, in cells: keep in sync with road_cover() in terrain3d.gdshader.
const HALF_WIDTH := 0.36
const EDGE_FEATHER := 0.06

var cells := {}  # Vector2i -> true
var _world: World


func setup(world: World) -> void:
	_world = world


func has(cell: Vector2i) -> bool:
	return cells.has(cell)


## Why a road can't go on `cell`, "" when it can. People and animals walk over roads, so they are no obstacle.
func placement_error(cell: Vector2i) -> String:
	if not _world.gen.in_bounds(cell) or _world.gen.is_water(cell):
		return "Can't build on water"
	if cells.has(cell):
		return "There is a road here"
	if _world.building_at(cell) != null:
		return "Something is already here"
	if _world.gen.deposits.has(cell):
		return "Clear the deposit first"
	if _world.poi.spots.has(cell):
		return "Something old lies here"
	if _world.vents.covers(cell):
		return World.VENT_HINT
	if _world.forestry.saplings.has(cell):
		return "A sapling grows there"
	if _world.sky_drops.blocks(cell):
		return SkyDrops.BLOCKED_HINT
	return ""


func lay(cell: Vector2i) -> void:
	_set_road(cell, true)


func lift(cell: Vector2i) -> void:
	_set_road(cell, false)


func speed_mult(cell: Vector2i) -> float:
	return SPEED_MULT if cells.has(cell) else 1.0


## Which neighbours of `cell` are road too: bit i for ARMS[i], bit CORNER_BIT + i for CORNERS[i].
func mask_at(cell: Vector2i) -> int:
	var mask := 0
	for i in ARMS.size():
		if cells.has(cell + ARMS[i]):
			mask |= 1 << i
		if cells.has(cell + CORNERS[i]):
			mask |= 1 << (CORNER_BIT + i)
	return mask


## How much of the point `local` (cells from the centre of a road cell) the road covers, 0..1: a disc in the
## middle, an arm to every side neighbour, and a filled quarter where a 2x2 block of road meets. Thread safe.
static func cover(local: Vector2, mask: int) -> float:
	var d := local.length()
	for i in ARMS.size():
		if mask & (1 << i):
			var arm := Vector2(ARMS[i]) * 0.5
			var t := clampf(local.dot(arm) / arm.length_squared(), 0.0, 1.0)
			d = minf(d, local.distance_to(arm * t))
	for i in CORNERS.size():
		var sides := (1 << i) | (1 << posmod(i + 1, ARMS.size()))  # CORNERS[i] lies between ARMS[i] and the next
		var corner := Vector2(CORNERS[i])
		if mask & (1 << (CORNER_BIT + i)) and mask & sides == sides and local.x * corner.x >= 0.0 and local.y * corner.y >= 0.0:
			d = 0.0
	return 1.0 - smoothstep(HALF_WIDTH - EDGE_FEATHER, HALF_WIDTH + EDGE_FEATHER, d)


## The road cells as [x, y] rows.
func to_save() -> Array:
	return cells.keys().map(func(c: Vector2i) -> Array: return [c.x, c.y])


## Replaces the roads with the saved rows (older saves have none).
func from_save(rows: Array) -> void:
	for cell: Vector2i in cells.keys():
		lift(cell)
	for row: Array in rows:
		lay(Vector2i(int(row[0]), int(row[1])))


## A co-op client takes over what the host says about `cell`.
func mirror_cell(cell: Vector2i, is_road: bool) -> void:
	_set_road(cell, is_road)


func _set_road(cell: Vector2i, on: bool) -> void:
	if cells.has(cell) == on:
		return
	if on:
		cells[cell] = true
	else:
		cells.erase(cell)
	changed.emit(cell)
