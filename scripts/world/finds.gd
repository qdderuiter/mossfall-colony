class_name Finds
extends RefCounted
## Hidden finds: glyph stones, message bottles and buried crystals scattered over a map. A find is placed
## by the seed on land a walker can reach from the start, away from the crash site. Walking close shows
## its sparkle, Use collects it once for a small reward and a lore note. Game logic only; FindsView draws them.

## A find at `cell` was collected, or was reset by loading a save.
signal changed(cell: Vector2i)

const WORLD_PART := {"key": "finds", "setup": [World.Setup.ON_WORKER, 20],
	"phase": World.Phase.BEFORE_BUILDINGS, "order": 20, "default": [],
	"shape": [SnapshotShape.CELL]}

## Kind id -> its name, the item it gives (one), and the note shown when it is found.
const KINDS := {
	"glyph_stone": {"name": "Glyph stone", "item": "glass",
		"lore": "Marks cut in a ring: the first colonists counted the days with them."},
	"message_bottle": {"name": "Message bottle", "item": "salt",
		"lore": "A note, half soaked: 'Hold the shore. The tide comes back.'"},
	"buried_crystal": {"name": "Buried crystal", "item": "crystal",
		"lore": "It hums faintly in the soil, as if something below is still warm."},
}
const KIND_IDS: Array[String] = ["glyph_stone", "message_bottle", "buried_crystal"]  # fixed order: the seed picks by index
const MIN_PER_MAP := 20  # on the usual grid; a Large map holds WorldGen.area_scale() times as many
const MAX_PER_MAP := 40
const SPACING := 3.0  # cells kept between two finds, so each is found on its own
const SPARKLE_CELLS := 2  # a walker this close (in cells, square distance) makes the sparkle show
const TRIES_PER_FIND := 20  # random draws allowed for each wanted find before giving up
const SEED_FACTOR := 7919  # spreads neighbouring world seeds apart in the placement dice

var world: World
var spots := {}  # Vector2i cell -> kind id, the same for a seed every time
var _collected := {}  # Vector2i cell -> true, once collected


func setup(p_world: World) -> void:
	world = p_world
	spots = WorldReuse.take_cells("finds", world.gen, {}, place.bind(world.gen))


## Where the finds of a generated map lie: {cell: kind id}.
static func place(gen: WorldGen) -> Dictionary:
	var out := {}
	var land := _placeable_cells(gen)
	var rng := RandomNumberGenerator.new()
	rng.seed = gen.seed_value * SEED_FACTOR
	var wanted := rng.randi_range(MIN_PER_MAP, MAX_PER_MAP) * gen.area_scale()
	for i in wanted * TRIES_PER_FIND:
		if out.size() == wanted or land.is_empty():
			break
		var cell: Vector2i = land[rng.randi() % land.size()]
		if _far_from_all(out, cell):
			out[cell] = KIND_IDS[rng.randi() % KIND_IDS.size()]
	return out


## Land cells a walker can reach from the start (water and deposits block the way).
static func reachable_land(gen: WorldGen) -> Dictionary:
	var seen := {gen.spawn_cell: true}
	var queue: Array[Vector2i] = [gen.spawn_cell]
	var head := 0
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		for d: Vector2i in World.NEIGHBOURS:
			var next: Vector2i = cell + d
			if not seen.has(next) and gen.in_bounds(next) and gen.is_walkable(next):
				seen[next] = true
				queue.append(next)
	return seen


## Reachable cells at least SPAWN_CLEAR from the crash site. The test checks the same distance rule.
static func _placeable_cells(gen: WorldGen) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for cell: Vector2i in reachable_land(gen):
		if Vector2(cell).distance_to(Vector2(gen.spawn_cell)) >= WorldGen.SPAWN_CLEAR:
			out.append(cell)
	return out


static func _far_from_all(placed: Dictionary, cell: Vector2i) -> bool:
	for other: Vector2i in placed:
		if Vector2(cell).distance_to(Vector2(other)) < SPACING:
			return false
	return true


## True when a walker standing on `walker` is close enough to make the sparkle of `cell` show.
static func in_sparkle_range(cell: Vector2i, walker: Vector2i) -> bool:
	return maxi(absi(cell.x - walker.x), absi(cell.y - walker.y)) <= SPARKLE_CELLS


## The item a find of this kind gives, or "" for an unknown kind.
static func reward_of(kind: String) -> String:
	return KINDS[kind].item if KINDS.has(kind) else ""


## How many finds have been collected on this map so far.
func collected_count() -> int:
	return _collected.size()


func is_collected(cell: Vector2i) -> bool:
	return _collected.has(cell)


## A client mirror takes the host's word on whether the find at `cell` is collected.
func mirror_cell(cell: Vector2i, collected: bool) -> void:
	if collected == is_collected(cell):
		return
	if collected:
		_collected[cell] = true
	else:
		_collected.erase(cell)
	changed.emit(cell)


## True when a find lies at `cell`, is not collected yet and no building covers it.
func is_visible_at(cell: Vector2i) -> bool:
	return spots.has(cell) and not _collected.has(cell) and world.building_at(cell) == null


## Collects the find at `cell` once. Returns its kind, or "" when there is nothing to collect.
func collect(cell: Vector2i) -> String:
	if not is_visible_at(cell):
		return ""
	_collected[cell] = true
	changed.emit(cell)
	return spots[cell]


## The finds that are collected, as [x, y] pairs; everything else follows from the seed.
func to_save() -> Array:
	var out := []
	for cell: Vector2i in _collected:
		out.append([cell.x, cell.y])
	return out


## Replaces the collected state with the saved one (old saves have none: every find is still there).
func from_save(list: Array) -> void:
	_collected.clear()
	for entry: Array in list:
		var cell := Vector2i(int(entry[0]), int(entry[1]))
		if spots.has(cell):
			_collected[cell] = true
	for cell: Vector2i in spots:
		changed.emit(cell)
