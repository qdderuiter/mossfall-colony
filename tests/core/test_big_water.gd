extends "res://tests/test_base.gd"
## The big lake, its island and the river of new worlds, and the maps of older saves (#944). That every site can be reached is checked by test_poi.

const SEEDS := 20
const SMALLEST := 128
const FORD_REACH := 3.0  # cells around a ford where the river may be narrow
## Map fingerprints of generator 1, taken before generator 2 existed: [seed, map size, hash].
const OLD_MAPS: Array[Array] = [[42, 256, "1c819d5e"], [7, 128, "2bd82ed7"], [1234, 192, "33b61811"]]


func run() -> bool:
	print("Big water")
	_test_new_worlds()
	_test_old_generator()
	await _test_old_save()
	return true


## Every seed at every size. The worlds are independent, so they are made and judged on worker threads.
func _test_new_worlds() -> void:
	var sizes := GameRules.MAP_SIZES
	var faults: Array = []  # per world: [what is wrong with the water, what is wrong with the ground]
	faults.resize(SEEDS * sizes.size())
	var judge := func(i: int) -> void:
		var g := WorldGen.new().generate(i / sizes.size() + 1, sizes[i % sizes.size()])
		var land := Finds.reachable_land(g)
		faults[i] = [_water_faults(g, land), _ground_faults(g, land)]
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(judge, faults.size()))
	var dry: Array[String] = []
	var cut_off: Array[String] = []
	for i in faults.size():
		var world_name := "seed %d size %d: " % [i / sizes.size() + 1, sizes[i % sizes.size()]]
		for fault: String in faults[i][0]:
			dry.append(world_name + fault)
		for fault: String in faults[i][1]:
			cut_off.append(world_name + fault)
	check(dry.is_empty(), "%d seeds at every map size have a big lake with a rich island nobody can walk to, and a long river to the sea %s" % [SEEDS, dry.slice(0, 6)])
	check(cut_off.is_empty(), "their water covers its share of the island, the start is dry, and every kind of deposit can be walked to %s" % [cut_off.slice(0, 6)])


func _water_faults(g: WorldGen, land: Dictionary) -> Array[String]:
	var small := g.map_size == SMALLEST
	var out: Array[String] = []
	var columns := {}  # x -> lake cells in it
	var rows := {}
	var cells := 0
	for i in g.big_water.parts.size():
		if g.big_water.parts[i] == BigWater.Part.LAKE:
			cells += 1
			columns[i % g.grid] = true
			rows[i / g.grid] = true
	if cells < (500 if small else 1500) or mini(columns.size(), rows.size()) < (18 if small else 30):
		out.append("lake %d cells, %d x %d" % [cells, columns.size(), rows.size()])
	var island := g.big_water.island
	if not (str(g.deposits.get(island, {}).get("type", "")) in WorldGen.ISLAND_ORES and g.purity_at(island) == "rich"):
		out.append("no rich ore on the island")
	if _piece(g, island).keys().any(func(c: Vector2i) -> bool: return land.has(c)):
		out.append("the island can be walked to")
	var river := g.big_water.river
	if river.size() < (20 if small else 40) or not _reaches_sea(g, river):
		out.append("river %d cells, or it stops before the sea" % river.size())
	var fords := river.filter(func(c: Vector2i) -> bool: return not g.is_water(c))
	for c in river:
		var by_ford := fords.any(func(ford: Vector2i) -> bool: return ford.distance_to(c) <= FORD_REACH)
		if not by_ford and not World.NEIGHBOURS.all(func(d: Vector2i) -> bool: return g.is_water(c + d)):
			out.append("river narrower than 3 cells at %s" % c)
			break
	return out


func _ground_faults(g: WorldGen, land: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var mass := 0
	var wet := 0
	for region in g.regions:
		mass += 0 if region == WorldGen.Region.OCEAN else 1
		wet += 1 if region == WorldGen.Region.LAKE else 0
	var share := wet / float(mass)
	if share > (0.18 if g.map_size == SMALLEST else 0.25) or (share < 0.2 and g.map_size != SMALLEST):
		out.append("%.1f%% water" % (share * 100.0))
	for i in g.regions.size():
		var c := Vector2i(i % g.grid, i / g.grid)
		if g.regions[i] == WorldGen.Region.LAKE and c.distance_to(g.spawn_cell) < BigWater.DRY_START * g.map_size / 2.0 - 1.0:
			out.append("water at the start")
			break
	var kinds := {}
	for c: Vector2i in g.deposits:
		var type: String = g.deposits[c].type
		if not kinds.get(type, false):
			kinds[type] = World.NEIGHBOURS.any(func(d: Vector2i) -> bool: return land.has(c + d))
	for type: String in WorldGen.MIN_COUNT:
		if not kinds.get(type, false):
			out.append("no %s in reach" % type)
	return out


## The connected land around `from`, as a set.
func _piece(g: WorldGen, from: Vector2i) -> Dictionary:
	var out := {from: true}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		for d: Vector2i in World.NEIGHBOURS:
			if not out.has(c + d) and not g.is_water(c + d):
				out[c + d] = true
				queue.append(c + d)
	return out


## Does the last cell of the river lie beside the sea?
func _reaches_sea(g: WorldGen, river: Array[Vector2i]) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if g.region_at(river[-1] + Vector2i(dx, dy)) == WorldGen.Region.OCEAN:
				return true
	return false


func _test_old_generator() -> void:
	var changed := OLD_MAPS.filter(func(row: Array) -> bool:
		return NetSession.map_hash(WorldGen.new().generate(row[0], row[1], 1.0, WorldGen.FIRST_VERSION)) != row[2])
	check(changed.is_empty(), "generator 1 still makes exactly the maps of older saves (changed: %s)" % [changed])


## A save from before the generator number loads on the old map, a new one on its own, and saving keeps the number.
func _test_old_save() -> void:
	var main := await _fresh_run()
	var seed_value: int = main.world.gen.seed_value
	var world: Dictionary = main.world.snapshot()
	check(main.world.gen.version == WorldGen.VERSION and int(world.gen_version) == WorldGen.VERSION, "a new run uses the newest generator and its save says so")
	main.queue_free()
	await get_tree().process_frame
	world.erase("gen_version")
	GameSession.pending_load = {"world": world}
	main = await _fresh_run()
	var old := WorldGen.new().generate(seed_value, main.world.gen.map_size, 1.0, WorldGen.FIRST_VERSION)
	check(main.world.gen.regions == old.regions and int(main.world.snapshot().gen_version) == WorldGen.FIRST_VERSION,
		"a save without a generator number loads on its old map and keeps it when saved again")
	main.queue_free()
	await get_tree().process_frame
