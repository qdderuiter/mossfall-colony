class_name Forestry
extends RefCounted
## Renewable wood: the saplings the player plants, the stumps felled trees leave, and the trees that grew
## from saplings (the only trees the world seed cannot rebuild). Game logic only; ForestryView draws it.

## A sapling or stump at `cell` appeared, changed stage or went away.
signal changed(cell: Vector2i)

const WORLD_PART := {"key": "forestry", "setup": [World.Setup.ON_WORKER, 50],
	"tick": [World.Tick.ON_HOST, 50, World.Clock.GAME],
	"blocks": [40, 30],
	"phase": World.Phase.BEFORE_BUILDINGS, "order": 40, "default": {},
	"shape": {"trees?": [[SnapshotShape.NUMBER, SnapshotShape.NUMBER, SnapshotShape.TEXT, SnapshotShape.NUMBER]],
		"saplings?": [SnapshotShape.TIMED_CELL], "stumps?": [SnapshotShape.TIMED_CELL]}}
const SAPLING_ITEM := "sapling"
const SAPLING_CHANCE := 0.4  # share of felled trees that drop a sapling
const GROW_DAYS := 4.0  # game days from sprout to tree in dry weather
const YOUNG_FROM := 0.5  # share of GROW_DAYS after which the sprout is a young tree
const STUMP_DAYS := 1.0  # game days a stump stays
const STAGE_SPROUT := "sprout"
const STAGE_YOUNG := "young"
## Soil and meadow. Highland crystal ground and lake beds take no saplings.
const PLANT_REGIONS: Array[int] = [WorldGen.Region.RED_PLAINS, WorldGen.Region.JUNGLE, WorldGen.Region.SHORE]
const FALLBACK_TREE := "tree_jungle"  # for regions with no tree of their own (the plains)
const SEED_FACTOR := 7411  # spreads neighbouring world seeds apart in the drop dice

var world: World
var saplings := {}  # Vector2i cell -> game days of growth so far, weather bonuses included
var stumps := {}  # Vector2i cell -> GameClock.elapsed at which the stump is gone
var planted := {}  # Vector2i cell -> true: a standing tree that grew from a sapling
var _rng := RandomNumberGenerator.new()


func setup(p_world: World) -> void:
	world = p_world
	_rng.seed = world.gen.seed_value * SEED_FACTOR


func build_error(cell: Vector2i, _rule: String) -> String:
	return "A sapling grows there" if saplings.has(cell) else ""


## Whether a dice `roll` (0..1) yields a sapling.
static func drops_sapling(roll: float) -> bool:
	return roll < SAPLING_CHANCE


func roll_sapling() -> bool:
	return drops_sapling(_rng.randf())


## The tree at `cell` was cut down: it leaves a stump.
func fell(cell: Vector2i) -> void:
	planted.erase(cell)
	stumps[cell] = GameClock.elapsed + STUMP_DAYS * GameClock.DAY_LENGTH
	changed.emit(cell)


## Bare soil or meadow: dry land with nothing standing on it (a stump is fine, the sapling replaces it).
func can_plant(cell: Vector2i) -> bool:
	return world.gen.in_bounds(cell) and world.gen.region_at(cell) in PLANT_REGIONS and not world.gen.is_water(cell) \
		and not saplings.has(cell) and not world.gen.deposits.has(cell) and world.building_at(cell) == null \
		and not world.forage.plants.has(cell) and not world.poi.spots.has(cell) and world.survey_map.build_error(cell, "") == "" \
		and not world.vents.covers(cell)


func plant(cell: Vector2i) -> void:
	stumps.erase(cell)
	saplings[cell] = 0.0
	changed.emit(cell)


## Removes the sapling at `cell`; false when there is none.
func take(cell: Vector2i) -> bool:
	if not saplings.erase(cell):
		return false
	changed.emit(cell)
	return true


## Drops the stumps under `cells` (something was built or landed there).
func clear_stumps(cells: Array[Vector2i]) -> void:
	for cell in cells:
		if stumps.erase(cell):
			changed.emit(cell)


## A client mirror takes the host's sapling and stump at `cell` (null = none) and whether its tree was planted.
func mirror_cell(cell: Vector2i, sapling: Variant, stump: Variant, is_planted: bool) -> void:
	var before := [stage(cell), stumps.has(cell)]
	_put(saplings, cell, sapling)
	_put(stumps, cell, stump)
	_put(planted, cell, true if is_planted else null)
	if [stage(cell), stumps.has(cell)] != before:
		changed.emit(cell)


## A client mirror takes how far the host's saplings have grown. It redraws nothing: a new stage comes by `mirror_cell`.
func mirror_growth(cells: PackedVector2Array, days: PackedFloat64Array) -> void:
	for i in cells.size():
		saplings[Vector2i(cells[i])] = days[i]


static func _put(entries: Dictionary, cell: Vector2i, value: Variant) -> void:
	if value == null:
		entries.erase(cell)
	else:
		entries[cell] = value


## STAGE_SPROUT or STAGE_YOUNG for a sapling, "" where there is none.
func stage(cell: Vector2i) -> String:
	if not saplings.has(cell):
		return ""
	return STAGE_YOUNG if saplings[cell] >= GROW_DAYS * YOUNG_FROM else STAGE_SPROUT


## `seconds` of game time pass: saplings grow (faster in rain and jungle bloom) and old stumps rot.
func update(seconds: float) -> void:
	for cell: Vector2i in stumps.keys():
		if GameClock.elapsed >= float(stumps[cell]):
			stumps.erase(cell)
			changed.emit(cell)
	if saplings.is_empty() or seconds <= 0.0:
		return
	var days := seconds / GameClock.day_seconds() * Weather.grow_mult_now()
	for cell: Vector2i in saplings.keys():
		var before := stage(cell)
		saplings[cell] += days
		if saplings[cell] >= GROW_DAYS and not _occupied_by_someone(cell):
			saplings.erase(cell)
			var type := _tree_for(cell)
			planted[cell] = true
			world.grow_tree(cell, type, Items.DEPOSITS[type].hits)
			changed.emit(cell)
		elif stage(cell) != before:
			changed.emit(cell)


## A trunk must not close around a colonist or an animal; the tree waits until they move.
func _occupied_by_someone(cell: Vector2i) -> bool:
	if world.colony.settler_at(cell) != null or world.fauna.animal_at(cell) != null:
		return true
	return world.is_inside_tree() and world.get_tree().get_nodes_in_group("players").any(
		func(p: Node2D) -> bool: return world.cell_of(p.global_position) == cell)


func _tree_for(cell: Vector2i) -> String:
	var tree: String = WorldGen.REGION_STYLE.get(world.gen.region_at(cell), {}).get("tree", "")
	return tree if tree != "" else FALLBACK_TREE


func to_save() -> Dictionary:
	var out := {"saplings": [], "stumps": [], "trees": []}
	for cell: Vector2i in saplings:
		out.saplings.append([cell.x, cell.y, saplings[cell]])
	for cell: Vector2i in stumps:
		out.stumps.append([cell.x, cell.y, stumps[cell]])
	for cell: Vector2i in planted:
		var d: Dictionary = world.gen.deposits.get(cell, {})
		if not d.is_empty():
			out.trees.append([cell.x, cell.y, d.type, d.hits])
	return out


## Forgets everything, taking the grown trees off the map.
func clear() -> void:
	for cell: Vector2i in planted.keys():
		planted.erase(cell)
		world.remove_tree(cell)
	var marked := saplings.keys() + stumps.keys()
	saplings.clear()
	stumps.clear()
	for cell: Vector2i in marked:
		changed.emit(cell)


## Puts back what `to_save` described, on a cleared map (old saves have none: the trees stay as generated).
func from_save(d: Dictionary) -> void:
	for t: Array in d.get("trees", []):
		var cell := Vector2i(int(t[0]), int(t[1]))
		var type := str(t[2])
		if Items.is_tree(type) and not world.gen.deposits.has(cell):
			planted[cell] = true
			world.grow_tree(cell, type, int(t[3]))
	for s: Array in d.get("saplings", []):
		var cell := Vector2i(int(s[0]), int(s[1]))
		saplings[cell] = float(s[2])
		changed.emit(cell)
	for s: Array in d.get("stumps", []):
		var cell := Vector2i(int(s[0]), int(s[1]))
		stumps[cell] = float(s[2])
		changed.emit(cell)
