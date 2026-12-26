extends "res://tests/test_base.gd"
## Every map size starts on flat land with iron and water in reach.

const START_SEEDS := 20  # seeds 1..START_SEEDS are tried at every map size
const START_IRON_CELLS := 20.0  # a new colony must find iron this close to the crash site, cells
const COAST_REACH := 0.54  # share of the map size from the middle past which all is ocean (island edge plus coast noise)


func run() -> bool:
	_test_start_areas()
	return true


func _test_start_areas() -> void:
	print("Start areas")
	var bad: Array[String] = []
	for size: int in GameRules.MAP_SIZES:
		for s in range(1, START_SEEDS + 1):
			var g := WorldGen.new().generate(s, size)
			var beyond := g.spawn_cell + Vector2i(ceili(size * COAST_REACH), 0)
			if g.map_size != size or g.region_at(beyond) != WorldGen.Region.OCEAN \
					or not (_start_is_flat(g) and _iron_near_start(g) and _water_reachable(g)):
				bad.append("seed %d size %d" % [s, size])
	check(bad.is_empty(), "%d seeds give a valid start area (flat land, iron within %d cells, water reachable) at map sizes %s (bad: %s)" \
		% [START_SEEDS, int(START_IRON_CELLS), GameRules.MAP_SIZES, bad])


## The crash site and everything closer than SPAWN_CLEAR is dry land without deposits.
func _start_is_flat(g: WorldGen) -> bool:
	var reach := ceili(WorldGen.SPAWN_CLEAR)
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var c := g.spawn_cell + Vector2i(dx, dy)
			if Vector2(dx, dy).length() < WorldGen.SPAWN_CLEAR and not g.is_walkable(c):
				return false
	return true


func _iron_near_start(g: WorldGen) -> bool:
	return g.deposits.keys().any(func(c: Vector2i) -> bool:
		return g.deposits[c].type == "iron" and Vector2(c).distance_to(Vector2(g.spawn_cell)) <= START_IRON_CELLS)


## Flood fill over walkable cells from the crash site until one borders water.
func _water_reachable(g: WorldGen) -> bool:
	var queue: Array[Vector2i] = [g.spawn_cell]
	var seen := {g.spawn_cell: true}
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		for step: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			var n := c + step
			if g.is_water(n):
				return true
			if g.is_walkable(n) and not seen.has(n):
				seen[n] = true
				queue.append(n)
	return false
