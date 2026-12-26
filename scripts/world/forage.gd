class_name Forage
extends RefCounted
## Wild plants the player picks by hand: where they grow (a pure function of the generated map), which
## are picked, and when they grow back. Game logic only; ForageView draws them. Plants are decor: they
## never block building or walking, and a building or deposit on their cell just hides them.

## A plant at `cell` was picked, grew back or was reset by loading a save.
signal changed(cell: Vector2i)

const WORLD_PART := {"key": "forage", "setup": [World.Setup.ON_WORKER, 10],
	"tick": [World.Tick.ON_HOST, 40, World.Clock.REAL],
	"phase": World.Phase.BEFORE_BUILDINGS, "order": 10, "default": [],
	"shape": [SnapshotShape.TIMED_CELL]}

## Plant id -> the region it grows in, the item it gives, game days to grow back, and `density`:
## the share of that region's leafy cells that hold one (kept between PER_PLANT_MIN and PER_PLANT_MAX,
## both times WorldGen.area_scale()).
const PLANTS := {
	"moss_berry": {"region": WorldGen.Region.JUNGLE, "item": "moss_berry", "regrow_days": 3, "density": 0.0035},
	"sun_herb": {"region": WorldGen.Region.RED_PLAINS, "item": "sun_herb", "regrow_days": 3, "density": 0.0028},
	"glow_petal": {"region": WorldGen.Region.HIGHLANDS, "item": "glow_petal", "regrow_days": 3, "density": 0.003},
}
const PICK_TIME := 0.6  # seconds of holding use, in game time
const PER_PLANT_MIN := 14  # times 3 plants: at least 42 on the usual grid
const PER_PLANT_MAX := 30  # times 3 plants: at most 90 on the usual grid
const SPACING := 3.0  # cells kept between two plants, so they are found one by one
const TRIES_PER_PLANT := 20  # random draws allowed for each wanted plant before giving up
const SEED_FACTOR := 6151  # spreads neighbouring world seeds apart in the placement dice

var world: World
var plants := {}  # Vector2i cell -> plant id, the same for a seed every time
var _regrow_at := {}  # Vector2i cell -> GameClock.elapsed at which a picked plant is back


func setup(p_world: World) -> void:
	world = p_world
	plants = WorldReuse.take_cells("forage", world.gen, {}, place.bind(world.gen))


## Where the plants of a generated map grow: {cell: plant id}.
static func place(gen: WorldGen) -> Dictionary:
	var out := {}
	var ground := _leafy_cells(gen)
	var rng := RandomNumberGenerator.new()
	rng.seed = gen.seed_value * SEED_FACTOR
	for id: String in PLANTS:
		var open: Array = ground.get(PLANTS[id].region, [])
		var wanted := clampi(roundi(open.size() * float(PLANTS[id].density)),
				PER_PLANT_MIN * gen.area_scale(), PER_PLANT_MAX * gen.area_scale())
		var placed := 0
		for i in wanted * TRIES_PER_PLANT:
			if placed == wanted or open.is_empty():
				break
			var cell: Vector2i = open[rng.randi() % open.size()]
			if _far_from_all(out, cell):
				out[cell] = id
				placed += 1
	return out


## Region -> the cells a plant may grow in: dry land off the water line, outside the start area, free of
## deposits and inside the meadow's leafy patches, so plants stand where the ground cover does.
static func _leafy_cells(gen: WorldGen) -> Dictionary:
	var patch := MeadowScatter.patch_noise(gen.seed_value)
	var out := {}
	for y in gen.grid:
		for x in gen.grid:
			var cell := Vector2i(x, y)
			var from_spawn := (cell - gen.spawn_cell).abs()
			if maxi(from_spawn.x, from_spawn.y) <= MeadowScatter.SPAWN_CLEAR or gen.is_water(cell) \
					or gen.deposits.has(cell) or patch.get_noise_2d(x + 0.5, y + 0.5) <= MeadowScatter.CLEARING \
					or World.NEIGHBOURS.any(func(d: Vector2i) -> bool: return gen.is_water(cell + d)):
				continue
			var region := gen.region_at(cell)
			if not out.has(region):
				out[region] = []
			out[region].append(cell)
	return out


static func _far_from_all(placed: Dictionary, cell: Vector2i) -> bool:
	for other: Vector2i in placed:
		if Vector2(cell).distance_to(Vector2(other)) < SPACING:
			return false
	return true


## True when a plant stands at `cell` and no building or deposit hides it (picked or not).
func is_visible_at(cell: Vector2i) -> bool:
	return plants.has(cell) and world.building_at(cell) == null and not world.gen.deposits.has(cell)


func is_picked(cell: Vector2i) -> bool:
	return _regrow_at.has(cell)


## GameClock.elapsed at which the picked plant at `cell` is back, null when it is not picked.
func regrow_at(cell: Vector2i) -> Variant:
	return _regrow_at.get(cell)


## A client mirror takes the host's `regrow_at`.
func mirror_cell(cell: Vector2i, at: Variant) -> void:
	if at == regrow_at(cell):
		return
	if at == null:
		_regrow_at.erase(cell)
	else:
		_regrow_at[cell] = at
	changed.emit(cell)


func can_pick(cell: Vector2i) -> bool:
	return is_visible_at(cell) and not is_picked(cell)


## The item the plant at `cell` gives, or "" when there is nothing to pick.
func item_at(cell: Vector2i) -> String:
	return PLANTS[plants[cell]].item if can_pick(cell) else ""


## Picks the plant at `cell` and starts its regrowth. Returns the item, or "" when there is nothing to pick.
func pick(cell: Vector2i) -> String:
	var item := item_at(cell)
	if item != "":
		var days: int = PLANTS[plants[cell]].regrow_days
		_regrow_at[cell] = GameClock.elapsed + days * GameClock.DAY_LENGTH
		changed.emit(cell)
	return item


## Grows back the plants whose time has come.
func update(_delta := 0.0) -> void:
	for cell: Vector2i in _regrow_at.keys():
		if GameClock.elapsed >= float(_regrow_at[cell]):
			_regrow_at.erase(cell)
			changed.emit(cell)


## The picked plants as [x, y, regrow time]; everything else follows from the seed.
func to_save() -> Array:
	var out := []
	for cell: Vector2i in _regrow_at:
		out.append([cell.x, cell.y, _regrow_at[cell]])
	return out


## Replaces the picked state with the saved one (old saves have none: every plant is fresh).
func from_save(list: Array) -> void:
	_regrow_at.clear()
	for entry: Array in list:
		var cell := Vector2i(int(entry[0]), int(entry[1]))
		if plants.has(cell):
			_regrow_at[cell] = float(entry[2])
	for cell: Vector2i in plants:
		changed.emit(cell)
