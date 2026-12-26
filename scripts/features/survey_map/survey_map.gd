class_name SurveyMap
extends RefCounted
## The survey case (#476): the colony starts without a map and finds it in a case thrown out near the crash pod. The
## seed places one case per world. The map belongs to the colony, so in co-op whoever picks it up gets it for everyone.
## It is not an item: it cannot be dropped, traded or lost. Game logic only; SurveyCaseView draws the case.

## The map was found, or a load or the host changed that.
signal changed

const WORLD_PART := {"key": "survey_map", "setup": [World.Setup.ON_WORKER, 45],
	"blocks": [25, 25],
	# A save without the key is older than the case: that colony always had the map.
	"phase": World.Phase.BEFORE_BUILDINGS, "order": 25, "default": true, "shape": SnapshotShape.FLAG}

const MIN_POD_CELLS := 8.0  # the case lies this far from the nearest cell of the crash pod
const MAX_POD_CELLS := 16.0
const SEED_FACTOR := 5303  # spreads neighbouring world seeds apart in the placement dice
const NO_MAP_TEXT := "You have no map yet"
const FOUND_TEXT := "Survey map found. Press {toggle_world_map} to open it."
const HINT := "Your survey case was thrown clear of the crash: look for its blinking lamp near the pod."

var world: World
var cell := Player.NO_CELL  # where the case lies, the same for a seed every time
var _found := false


func setup(p_world: World) -> void:
	world = p_world
	_found = GameRules.is_creative(GameSession.rules)
	var taken: Dictionary = world.finds.spots.duplicate()
	taken.merge(world.forage.plants)
	taken.merge(world.poi.spots)
	for c: Vector2i in world.vents.spots:
		for dy in Vents.SIZE_CELLS:
			for dx in Vents.SIZE_CELLS:
				taken[c + Vector2i(dx, dy)] = true
	cell = place(world.gen, taken)


## The case's cell on a generated map, outside `taken`: reachable land with open dry ground all round, 8 to 16 cells
## from the pod. NO_CELL when a map has no such spot.
static func place(gen: WorldGen, taken := {}) -> Vector2i:
	var pod := Buildings.footprint("crash_pod", gen.spawn_cell, 0)
	var hidden := PalmFraming.hidden_cells(gen.framing_palms)
	var land := Finds.reachable_land(gen)
	var clear: Array[Vector2i] = []
	var any: Array[Vector2i] = []  # crowded maps: any reachable ground at the right distance
	var reach := int(MAX_POD_CELLS) + 2
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var at := gen.spawn_cell + Vector2i(dx, dy)
			var far := pod_distance(at, pod)
			if far < MIN_POD_CELLS or far > MAX_POD_CELLS or not land.has(at) or taken.has(at) or hidden.has(at):
				continue
			any.append(at)
			if _is_clear_around(gen, at):
				clear.append(at)
	var pool := clear if not clear.is_empty() else any
	if pool.is_empty():
		return Player.NO_CELL
	var rng := RandomNumberGenerator.new()
	rng.seed = gen.seed_value * SEED_FACTOR
	return pool[rng.randi() % pool.size()]


## Cells from `at` to the nearest of the pod's cells.
static func pod_distance(at: Vector2i, pod: Array[Vector2i]) -> float:
	var best := INF
	for part in pod:
		best = minf(best, Vector2(at).distance_to(Vector2(part)))
	return best


static func _is_clear_around(gen: WorldGen, at: Vector2i) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var c := at + Vector2i(dx, dy)
			if not gen.in_bounds(c) or not gen.is_walkable(c):
				return false
	return true


func has_map() -> bool:
	return _found


## Whether the case still lies on `at`, to be picked up.
func case_at(at: Vector2i) -> bool:
	return not _found and at == cell and world.building_at(at) == null


## Picks the case up. False when there is none on `at`.
func take(at: Vector2i) -> bool:
	if not case_at(at):
		return false
	_set_found(true)
	return true


func build_error(at: Vector2i, _rule: String) -> String:
	return "Your survey case lies here" if not _found and at == cell else ""


func to_save() -> bool:
	return _found


func from_save(saved: Variant) -> void:
	_set_found(bool(saved))


func _set_found(found: bool) -> void:
	if found == _found:
		return
	_found = found
	changed.emit()
