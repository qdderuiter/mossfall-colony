class_name Vents
extends RefCounted
## Geothermal vents (#242): a few 2x2 warm spots on the highlands, far from the crash pod. A geothermal tap
## stands only on one. The seed places them with its own dice after everything else, so no deposit, find, plant or
## site of an existing map moves. Saves from before vents existed carry no "vents" key and keep none
## (`enabled` false) until a new map is generated. Game logic only; VentView draws them.

## A vent was walked close to for the first time, or a load reset them.
signal changed

const WORLD_PART := {"key": "vents", "setup": [World.Setup.ON_WORKER, 40],
	"blocks": [30, 20],
	"phase": World.Phase.BEFORE_BUILDINGS, "order": 60, "default": null,
	"saved_if": &"enabled",
	"shape": {"seen?": [SnapshotShape.CELL]}}
const SIZE_CELLS := 2  # a vent covers SIZE_CELLS x SIZE_CELLS, the footprint of the tap
const MIN_PER_MAP := 3
const MAX_PER_MAP := 8
const MIN_POD_CELLS := 24.0  # the start area: no vent cell is closer to the spawn cell than this
const SPACING_CELLS := 12.0  # cells kept between two vents
const SEEN_CELLS := 12  # a walker this close (in cells, square distance) has seen the vent
const SEED_FACTOR := 7411  # spreads neighbouring world seeds apart in the placement dice

var world: World
var enabled := true
var spots := {}:  # Vector2i anchor (top-left cell) -> true, the same for a seed every time
	set(value):
		spots = value
		_anchor_of.clear()
		for anchor: Vector2i in spots:
			for cell in cells_of(anchor):
				_anchor_of[cell] = anchor
var _anchor_of := {}  # Vector2i vent cell -> its anchor: the plant scatters ask for every cell of the map
var _seen := {}  # Vector2i anchor -> true


func setup(p_world: World) -> void:
	world = p_world
	var taken: Dictionary = world.finds.spots.duplicate()
	taken.merge(world.forage.plants)
	taken.merge(world.poi.spots)
	spots = WorldReuse.take_cells("vents", world.gen, taken, place.bind(world.gen, taken))


## The vent anchors of a generated map: {anchor: true}. Highlands first; a map with too little highland room
## (small maps) fills up to MIN_PER_MAP on any open land. `taken` cells are left alone.
static func place(gen: WorldGen, taken := {}) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = gen.seed_value * SEED_FACTOR
	var highlands: Array[Vector2i] = []
	var elsewhere: Array[Vector2i] = []
	taken = taken.merged(PalmFraming.hidden_cells(gen.framing_palms))
	for cell: Vector2i in Finds.reachable_land(gen):
		if not _has_room(gen, cell, taken):
			continue
		var high := cells_of(cell).all(func(c: Vector2i) -> bool: return gen.region_at(c) == WorldGen.Region.HIGHLANDS)
		(highlands if high else elsewhere).append(cell)
	var out := {}
	_pick(rng, highlands, out, rng.randi_range(MIN_PER_MAP, MAX_PER_MAP))
	_pick(rng, elsewhere, out, MIN_PER_MAP)
	return out


## Adds random `candidates` that keep their spacing to `out` until it holds `wanted`.
static func _pick(rng: RandomNumberGenerator, candidates: Array[Vector2i], out: Dictionary, wanted: int) -> void:
	for i in range(candidates.size() - 1, 0, -1):  # Fisher-Yates with our own dice, so a seed repeats
		var j := rng.randi() % (i + 1)
		var swap := candidates[i]
		candidates[i] = candidates[j]
		candidates[j] = swap
	for cell in candidates:
		if out.size() >= wanted:
			return
		if out.keys().all(func(other: Vector2i) -> bool: return Vector2(cell).distance_to(Vector2(other)) >= SPACING_CELLS):
			out[cell] = true


## Open dry ground for the vent and one cell all round, so a tap can be reached from every side.
static func _has_room(gen: WorldGen, anchor: Vector2i, taken: Dictionary) -> bool:
	for dy in range(-1, SIZE_CELLS + 1):
		for dx in range(-1, SIZE_CELLS + 1):
			var c := anchor + Vector2i(dx, dy)
			if not gen.in_bounds(c) or not gen.is_walkable(c) or taken.has(c):
				return false
			if Vector2(c).distance_to(Vector2(gen.spawn_cell)) < MIN_POD_CELLS:
				return false
	return true


static func cells_of(anchor: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in SIZE_CELLS:
		for x in SIZE_CELLS:
			out.append(anchor + Vector2i(x, y))
	return out


func is_vent(anchor: Vector2i) -> bool:
	return enabled and spots.has(anchor)


## The anchor of the vent covering `cell` (a Vector2i), or null.
func anchor_at(cell: Vector2i) -> Variant:
	return _anchor_of.get(cell) if enabled else null


func covers(cell: Vector2i) -> bool:
	return anchor_at(cell) != null


func build_error(cell: Vector2i, rule: String) -> String:
	return World.VENT_HINT if rule != "vent" and covers(cell) else ""


## The cells of every vent the seed placed, also while `enabled` is off.
func all_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	out.assign(_anchor_of.keys())
	return out


## Is some cell of a vent at most `reach` cells (square distance) from one of `cells`?
func near(cells: Array[Vector2i], reach: int) -> bool:
	if not enabled:
		return false
	for anchor: Vector2i in spots:
		for vent_cell in cells_of(anchor):
			for c in cells:
				if maxi(absi(c.x - vent_cell.x), absi(c.y - vent_cell.y)) <= reach:
					return true
	return false


## Marks every vent within SEEN_CELLS of a walker on one of `from_cells` as seen.
func see(from_cells: Array[Vector2i]) -> void:
	if not enabled:
		return
	for anchor: Vector2i in spots:
		if _seen.has(anchor):
			continue
		for at in from_cells:
			if maxi(absi(anchor.x - at.x), absi(anchor.y - at.y)) <= SEEN_CELLS:
				_seen[anchor] = true
				changed.emit()
				break


## The seen vents, which the maps and the journal show.
func mapped_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if enabled:
		out.assign(_seen.keys())
	return out


## The seen flags as [x, y] pairs; the vents themselves follow from the seed. Only saved while `enabled`.
func to_save() -> Dictionary:
	return {"seen": _seen.keys().map(func(c: Vector2i) -> Array: return [c.x, c.y])}


## `d` is the save's "vents" entry, or null for a save from before vents: that map has none.
func from_save(d: Variant) -> void:
	enabled = d != null
	_seen.clear()
	if enabled:
		for entry: Array in d.get("seen", []):
			var anchor := Vector2i(int(entry[0]), int(entry[1]))
			if spots.has(anchor):
				_seen[anchor] = true
	changed.emit()
