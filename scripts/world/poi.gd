class_name Poi
extends RefCounted
## Points of interest (#201): a crashed pod, an old survey station, a ring of ruins and a glowing grotto. The seed
## places a few of them far from the crash pod on land a walker can reach. Use opens one once for a rare reward and
## a story fragment; walking close marks it as seen, which puts it on the maps. Game logic only; PoiView draws them.

## The site at `cell` was seen or opened, or a load reset it.
signal changed(cell: Vector2i)

const WORLD_PART := {"key": "poi", "setup": [World.Setup.ON_WORKER, 30],
	"blocks": [20, 10],
	"phase": World.Phase.BEFORE_BUILDINGS, "order": 30, "default": {},
	"shape": {"seen?": [SnapshotShape.CELL], "opened?": [SnapshotShape.CELL]}}

## Kind id -> its name, the regions that suit it, what it pays out once and its story fragment.
const SITES := {
	"wrecked_pod": {"name": "Wrecked pod", "regions": [WorldGen.Region.RED_PLAINS, WorldGen.Region.SHORE],
		"item": "circuit", "count": 2,
		"lore": "A second pod, years older than yours. Its log stops at: 'Day 40. We go to find the others.'"},
	"survey_station": {"name": "Old survey station", "regions": [WorldGen.Region.HIGHLANDS, WorldGen.Region.RED_PLAINS],
		"item": "focus_lens", "count": 1,
		"lore": "A survey crew mapped this world before you. The last entry circles one spot: 'It glows at night.'"},
	"ruin_ring": {"name": "Ruin ring", "regions": [WorldGen.Region.JUNGLE, WorldGen.Region.HIGHLANDS],
		"item": "crystal_azure", "count": 1,
		"lore": "Standing stones, too even to be weather. Someone kept time here long before the first pod fell."},
	"glowing_grotto": {"name": "Glowing grotto", "regions": [WorldGen.Region.HIGHLANDS, WorldGen.Region.JUNGLE],
		"item": "crystal", "count": 8,
		"lore": "Cold light spills from the rock. Your breath echoes back a little late, as if the cave is listening."},
}
## Fixed order: placement deals the kinds out in turn, so every map has each one.
const KIND_IDS: Array[String] = ["wrecked_pod", "survey_station", "ruin_ring", "glowing_grotto"]
const MIN_PER_MAP := 6  # on the usual grid; a Large map holds WorldGen.area_scale() times as many
const MAX_PER_MAP := 10
const MIN_POD_CELLS := 40.0  # no site is closer than this to any cell of the crash pod
const POD_SPAN_CELLS := 2.0  # the pod reaches this far (rounded up) from the spawn cell its anchor stands on
const SPACING_CELLS := 8.0  # cells kept between two sites
const SEEN_CELLS := 12  # a walker this close (in cells, square distance) has seen the site
const SEED_FACTOR := 6271  # spreads neighbouring world seeds apart in the placement dice

var world: World
var spots := {}  # Vector2i cell -> kind id, the same for a seed every time
var _seen := {}  # Vector2i cell -> true, once a player has been close
var _opened := {}  # Vector2i cell -> true, once paid out


func setup(p_world: World) -> void:
	world = p_world
	var taken: Dictionary = world.finds.spots.duplicate()
	taken.merge(world.forage.plants)
	spots = WorldReuse.take_cells("poi", world.gen, taken, place.bind(world.gen, taken))


func build_error(cell: Vector2i, _rule: String) -> String:
	return "Something old lies here" if spots.has(cell) else ""


## Where the sites of a generated map lie: {cell: kind id}. `taken` cells (finds, wild plants) are left alone.
static func place(gen: WorldGen, taken := {}) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = gen.seed_value * SEED_FACTOR
	var land := _candidate_cells(gen, taken)
	for i in range(land.size() - 1, 0, -1):  # Fisher-Yates with our own dice, so a seed repeats
		var j := rng.randi() % (i + 1)
		var swap := land[i]
		land[i] = land[j]
		land[j] = swap
	var out := {}
	var wanted := rng.randi_range(MIN_PER_MAP, MAX_PER_MAP) * gen.area_scale()
	for i in wanted:
		var kind := KIND_IDS[i % KIND_IDS.size()]
		var cell: Variant = _first_free(gen, land, out, SITES[kind].regions)
		if cell == null:  # no room left in a region that suits it: any land will do
			cell = _first_free(gen, land, out, [])
		if cell != null:
			out[cell] = kind
	return out


## Reachable cells far enough from the pod, with open dry ground all round so the model never clips a deposit.
static func _candidate_cells(gen: WorldGen, taken: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var hidden := PalmFraming.hidden_cells(gen.framing_palms)
	for cell: Vector2i in Finds.reachable_land(gen):
		if hidden.has(cell) or Vector2(cell).distance_to(Vector2(gen.spawn_cell)) < MIN_POD_CELLS + POD_SPAN_CELLS or taken.has(cell):
			continue
		if _is_clear_around(gen, cell):
			out.append(cell)
	return out


static func _is_clear_around(gen: WorldGen, cell: Vector2i) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var c := cell + Vector2i(dx, dy)
			if not gen.in_bounds(c) or not gen.is_walkable(c):
				return false
	return true


## The first of `land` in one of `regions` (any when empty) with SPACING_CELLS to every placed site, or null.
static func _first_free(gen: WorldGen, land: Array[Vector2i], placed: Dictionary, regions: Array) -> Variant:
	for cell in land:
		if not regions.is_empty() and not gen.region_at(cell) in regions:
			continue
		if placed.keys().all(func(other: Vector2i) -> bool: return Vector2(cell).distance_to(Vector2(other)) >= SPACING_CELLS):
			return cell
	return null


## Marks every site within SEEN_CELLS of a walker on one of `from_cells` as seen.
func see(from_cells: Array[Vector2i]) -> void:
	for cell: Vector2i in spots:
		if _seen.has(cell):
			continue
		for at in from_cells:
			if maxi(absi(cell.x - at.x), absi(cell.y - at.y)) <= SEEN_CELLS:
				_seen[cell] = true
				changed.emit(cell)
				break


func is_seen(cell: Vector2i) -> bool:
	return _seen.has(cell)


func is_opened(cell: Vector2i) -> bool:
	return _opened.has(cell)


## False where no site is, or an old save has a building on top of it.
func is_uncovered(cell: Vector2i) -> bool:
	return spots.has(cell) and world.building_at(cell) == null


func can_open(cell: Vector2i) -> bool:
	return is_uncovered(cell) and not _opened.has(cell)


## The seen sites a map shows.
func mapped_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for cell: Vector2i in _seen:
		if is_uncovered(cell):
			out.append(cell)
	return out


## The unopened site nearest to `from` that no map shows yet, NO_CELL when there is none.
func nearest_unmapped(from: Vector2i) -> Vector2i:
	var best := Player.NO_CELL
	for cell: Vector2i in spots:
		if can_open(cell) and not _seen.has(cell) \
				and (best == Player.NO_CELL or from.distance_squared_to(cell) < from.distance_squared_to(best)):
			best = cell
	return best


## Puts the site at `cell` on the maps.
func reveal(cell: Vector2i) -> void:
	_seen[cell] = true
	changed.emit(cell)


## Opens the site at `cell` once. Returns its kind, or "" when there is nothing to open.
func open(cell: Vector2i) -> String:
	if not can_open(cell):
		return ""
	_opened[cell] = true
	_seen[cell] = true
	changed.emit(cell)
	return spots[cell]


## A client mirror takes the host's word on the site at `cell`.
func mirror_cell(cell: Vector2i, seen: bool, opened: bool) -> void:
	if seen == is_seen(cell) and opened == is_opened(cell):
		return
	_set_flag(_seen, cell, seen)
	_set_flag(_opened, cell, opened)
	changed.emit(cell)


static func _set_flag(flags: Dictionary, cell: Vector2i, on: bool) -> void:
	if on:
		flags[cell] = true
	else:
		flags.erase(cell)


## The seen and opened flags as [x, y] pairs; the sites themselves follow from the seed.
func to_save() -> Dictionary:
	return {"seen": _pairs(_seen), "opened": _pairs(_opened)}


## Replaces the flags with the saved ones (old saves have none: every site is unseen and unopened).
func from_save(d: Dictionary) -> void:
	_load_flags(_seen, d.get("seen", []))
	_load_flags(_opened, d.get("opened", []))
	for cell: Vector2i in spots:
		changed.emit(cell)


static func _pairs(flags: Dictionary) -> Array:
	return flags.keys().map(func(c: Vector2i) -> Array: return [c.x, c.y])


func _load_flags(flags: Dictionary, list: Array) -> void:
	flags.clear()
	for entry: Array in list:
		var cell := Vector2i(int(entry[0]), int(entry[1]))
		if spots.has(cell):
			flags[cell] = true
