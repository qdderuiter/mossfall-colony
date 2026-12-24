extends "res://tests/test_base.gd"
## Building data, world generation, resources and zones.

const START_SEEDS := 20  # seeds 1..START_SEEDS are tried at every map size
const START_IRON_CELLS := 20.0  # a new colony must find iron this close to the crash site, cells
const COAST_REACH := 0.54  # share of the map size from the middle past which all is ocean (island edge plus coast noise)


func run() -> bool:
	print("Building data")
	_test_building_data()
	_test_generation()
	_test_resources()
	_test_regolith_findable()
	_check_zones()
	_test_grid_width()
	_test_large_scatter()
	await _test_start_areas_and_old_saves()
	return true


func _test_generation() -> void:
	print("World generation")
	for s in [1, 2, 3, 42, 1234]:
		var g := WorldGen.new().generate(s)
		var counts := {}
		for t in Items.DEPOSITS:
			counts[t] = 0
		for c in g.deposits:
			counts[g.deposits[c].type] += 1
		var region_count := {}
		for r in g.regions:
			region_count[r] = region_count.get(r, 0) + 1
		check(not g.is_water(g.spawn_cell) and not g.deposits.has(g.spawn_cell), "seed %d: spawn is open land" % s)
		check(g.region_at(Vector2i(0, 0)) == WorldGen.Region.OCEAN, "seed %d: map edge is ocean" % s)
		var near := {"rock": 0, "iron": 0}
		for c in g.deposits:
			if c.distance_to(g.spawn_cell) < 12.0 and g.deposits[c].type in near:
				near[g.deposits[c].type] += 1
		check(near.rock >= 6 and near.iron >= 4, "seed %d: rock and iron near spawn %s" % [s, near])
		# Common resources are plentiful; rare ones (uranium, gold, titanium...) just need to exist.
		var all_present := true
		for t in counts:
			if counts[t] < WorldGen.MIN_COUNT[t]:
				all_present = false
		check(all_present, "seed %d: all deposit types present %s" % [s, counts])
		check(region_count.has(WorldGen.Region.LAKE) and region_count.has(WorldGen.Region.JUNGLE) and region_count.has(WorldGen.Region.HIGHLANDS), "seed %d: lakes, jungle and highlands exist" % s)

	_check_organic_placement()


## A new player can tell which deposits give regolith and finds some beside the pod.
func _test_regolith_findable() -> void:
	check(Items.deposit_name("rock") == "Rock", "a rock deposit is labelled Rock")
	var short_seeds: Array[int] = []
	for s in range(1, 21):
		var g := WorldGen.new().generate(s)
		var rocks := 0
		for c: Vector2i in g.deposits:
			if g.deposits[c].type == "rock" and Vector2(c).distance_to(Vector2(g.spawn_cell)) <= 10.0:
				rocks += 1
		if rocks < 2:
			short_seeds.append(s)
	check(short_seeds.is_empty(), "seeds 1..20 have at least 2 rock deposits within 10 cells of spawn (short: %s)" % [short_seeds])
	var hint := ""
	for goal in Goals.GOALS:
		if goal.id == "mine_regolith":
			hint = goal.hint
	check(hint.contains("nearby rocks"), "the first goal says to mine the nearby rocks")


func _test_resources() -> void:
	print("Resource sprites")
	var sprite_ok := true
	for t in Items.DEPOSITS:
		var sheet: Array = Items.TREE_SHEET if Items.is_tree(t) else Items.DEPOSIT_SHEET
		if not t in sheet:
			sprite_ok = false
			printerr("    no sprite for ", t)
	check(sprite_ok, "every deposit type has a column in a sprite sheet")
	check(World.DEPOSIT_SHEET.get_width() == Items.DEPOSIT_SHEET.size() * World.DEPOSIT_CELL.x \
		and World.DEPOSIT_SHEET.get_height() == Items.VARIANTS * World.DEPOSIT_CELL.y, "deposit sheet is 13x3 cells of 448x512")
	check(World.TREE_SHEET.get_width() == Items.TREE_SHEET.size() * World.TREE_CELL.x \
		and World.TREE_SHEET.get_height() == Items.VARIANTS * World.TREE_CELL.y, "tree sheet is 3x3 cells of 448x640")


## Deposits must read as natural clusters: deterministic, no rows, loose spacing, empty meadow.
func _check_organic_placement() -> void:
	print("Organic placement")
	check(World.JITTERS.size() == WorldGen.JITTER_COUNT, "jitter table matches WorldGen.JITTER_COUNT")
	for s in [1, 2, 3, 42, 1234]:
		var g := WorldGen.new().generate(s)
		var again := WorldGen.new().generate(s)
		check(g.deposits == again.deposits, "seed %d: generation is deterministic" % s)
		var fields_ok := true
		var pts: Array[Vector2i] = []
		var rocks := 0
		var anchored := 0
		for c in g.deposits:
			var d: Dictionary = g.deposits[c]
			if not (d.size >= 0 and d.size <= 2 and d.jitter >= 0 and d.jitter < WorldGen.JITTER_COUNT):
				fields_ok = false
			if not Items.is_tree(d.type):
				pts.append(c)
			if d.type == "rock":
				rocks += 1
				if _big_rock_within(g, c, 2):
					anchored += 1
		check(fields_ok, "seed %d: every deposit has size 0..2 and a valid jitter" % s)
		var land := 0
		for r in g.regions:
			if r != WorldGen.Region.OCEAN and r != WorldGen.Region.LAKE:
				land += 1
		var sum := 0.0
		var triples := 0
		for c in pts:
			var nearest := 12.0
			for dy in range(-12, 13):
				for dx in range(-12, 13):
					var o: Dictionary = g.deposits.get(c + Vector2i(dx, dy), {})
					if (dx != 0 or dy != 0) and not o.is_empty() and not Items.is_tree(o.type):
						nearest = minf(nearest, Vector2(dx, dy).length())
			sum += nearest
			for d in WorldGen.LINES:
				var a: Dictionary = g.deposits.get(c + d, {})
				var b: Dictionary = g.deposits.get(c + d * 2, {})
				if not a.is_empty() and not b.is_empty() and not Items.is_tree(a.type) and not Items.is_tree(b.type):
					triples += 1
		var clark_evans := (sum / pts.size()) / (0.5 / sqrt(float(pts.size()) / land))
		check(clark_evans < 0.8, "seed %d: deposits are clustered (Clark-Evans R=%.2f)" % [s, clark_evans])
		check(triples <= g.deposits.size() * 0.005, "seed %d: no rows of three (%d)" % [s, triples])
		var plains := 0
		var open := 0
		for y in WorldGen.BASE_GRID:
			for x in WorldGen.BASE_GRID:
				var c := Vector2i(x, y)
				if g.region_at(c) == WorldGen.Region.RED_PLAINS:
					plains += 1
					if not g._has_deposit_near(c, 3):
						open += 1
		check(float(open) / plains >= 0.35, "seed %d: open meadow share %.2f" % [s, float(open) / plains])
		# 2500 to 4500 deposits on the 37372 land cells seed 42 had before big water (#944).
		var density := g.deposits.size() / float(land)
		check(density >= 0.067 and density <= 0.12, "seed %d: %d deposits, %.3f per land cell" % [s, g.deposits.size(), density])
		check(anchored >= rocks * 0.3, "seed %d: rocks sit near a big anchor rock (%d of %d)" % [s, anchored, rocks])


## Zones: deterministic, a start iron and copper vein near spawn, valid sizes and ores, none on water.
func _check_zones() -> void:
	print("Zones")
	var started := Time.get_ticks_msec()
	for s in [1, 2, 3, 42]:
		var g := WorldGen.new().generate(s)
		var again := WorldGen.new().generate(s)
		check(g.zone_id == again.zone_id, "seed %d: zones are deterministic" % s)
		var types := {}
		var starts := {}
		var sizes_ok := true
		var water_ok := true
		var ore_ok := true
		for z in g.zones:
			types[z.type] = true
			if z.type == "vein":
				if z.cells < WorldGen.ZONE_MIN_CELLS:
					sizes_ok = false
				if Vector2(z.centre).distance_to(Vector2(g.spawn_cell)) <= WorldGen.START_VEIN_DIST:
					starts[z.ore] = true
				var ok := false
				for region in WorldGen.REGION_STYLE:
					ok = ok or WorldGen.REGION_STYLE[region].ores.has(z.ore)
				ore_ok = ore_ok and ok
		for i in g.zone_id.size():
			if g.zone_id[i] >= 0 and g.is_water(Vector2i(i % WorldGen.BASE_GRID, i / WorldGen.BASE_GRID)):
				water_ok = false
		check(types.size() == 4, "seed %d: all four zone types exist %s" % [s, types.keys()])
		check(starts.has("iron") and starts.has("copper"), "seed %d: start iron and copper veins within %d cells" % [s, WorldGen.START_VEIN_DIST])
		check(sizes_ok and ore_ok, "seed %d: vein zones are big enough and have valid ores" % s)
		check(water_ok, "seed %d: no zone on water" % s)
		check(g.zone_at(g.spawn_cell).is_empty() or g.zone_at(g.spawn_cell).type != "vein", "seed %d: spawn is not in a vein" % s)
		var names := {}
		for z in g.zones:
			names[z.name] = true
		check(names.size() == g.zones.size(), "seed %d: zone names are unique" % s)
	print("  (zones for 8 generations took %d ms)" % (Time.get_ticks_msec() - started))


func _big_rock_within(g: WorldGen, c: Vector2i, radius: int) -> bool:
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var d: Dictionary = g.deposits.get(c + Vector2i(dx, dy), {})
			if not d.is_empty() and d.type == "rock" and d.size == 2:
				return true
	return false


## Menu data: categories, sizes, footprints, costs and models of every building in the build menu.
func _test_building_data() -> void:
	var seen := {}
	var all_ok := true
	for id in Buildings.menu_ids():
		var cat := Buildings.category_of(id)
		all_ok = all_ok and cat in Buildings.CATEGORIES and Buildings.CATEGORY_NAMES.has(cat)
		var model: String = Buildings.DEFS[id].get("model", "")
		if model == "" and id != "wind_turbine" and id != Roads.ID:  # the turbine's stand-in is built by BuildingView
			var probe: Building = load(Buildings.DEFS[id].script).new()
			var stop := probe.stopgap_model()
			all_ok = all_ok and stop != null
			if stop != null:
				stop.free()
			probe.free()
		elif model != "":
			all_ok = all_ok and ResourceLoader.exists(model)
		for item: String in Buildings.DEFS[id].cost:
			all_ok = all_ok and Items.ITEMS.has(item)
		seen[id] = seen.get(id, 0) + 1
	check(all_ok, "every menu building has a category, an existing model and cost items that exist")
	var covered := 0
	for cat in Buildings.CATEGORIES:
		for id in Buildings.in_category(cat):
			covered += 1 if seen.get(id, 0) == 1 else 100
	check(covered == Buildings.menu_ids().size(), "in_category covers every menu id exactly once")
	var icons := ModelIcons.new()
	add_child(icons)
	var icons_ok := true
	for id in Buildings.menu_ids():
		var tex := icons.icon_for(id)
		icons_ok = icons_ok and tex != null and tex.get_width() > 0
	check(icons_ok, "ModelIcons gives every menu building a texture (the colour swatch when headless)")
	check(icons.icon_for("crate") == icons.icon_for("crate") and not icons.is_ready("crate"), "headless icons are cached swatches, never rendered")
	icons.queue_free()
	check(Buildings.category_of("crash_pod") == "" and not "crash_pod" in Buildings.menu_ids(), "the crash pod is not in the menu")
	check(Buildings.size_of("crate", 0) == Vector2i.ONE and Buildings.size_of("crate", 3) == Vector2i.ONE, "buildings default to 1x1")
	check(Buildings.place_rule("crate") == "land" and Buildings.place_rule("drill") == "deposit", "place rule defaults: land, and deposit for drills")
	check(Buildings.power_of("drill") == -3.0 and Buildings.power_of("solar") == 8.0 and Buildings.power_of("crate") == 0.0, "power_of is signed")
	check(Buildings.machine_of("crate") == "" and Buildings.unlock_of("crate").is_empty(), "missing optional fields have defaults")
	check(Buildings.footprint("crate", Vector2i(4, 5), 0) == [Vector2i(4, 5)], "a 1x1 footprint is its anchor cell")
	# Size helpers on a test-only def (restored right after).
	Buildings.test_defs["_test_2x1"] = {"name": "t", "cost": {}, "size": Vector2i(2, 1), "model": "", "color": Color.WHITE}
	check(Buildings.size_of("_test_2x1", 0) == Vector2i(2, 1) and Buildings.size_of("_test_2x1", 1) == Vector2i(1, 2) \
		and Buildings.size_of("_test_2x1", 2) == Vector2i(2, 1) and Buildings.size_of("_test_2x1", 3) == Vector2i(1, 2), "size_of swaps x and y on odd rotations")
	check(Buildings.is_rotatable("_test_2x1"), "a 2x1 is rotatable")
	check(not Buildings.is_rotatable(Buildings.CABLE) and not Buildings.is_rotatable(Roads.ID), "cables and roads have no facing")
	Buildings.test_defs["_test_2x2"] = {"name": "t", "cost": {}, "size": Vector2i(2, 2), "model": "", "color": Color.WHITE}
	var fp := Buildings.footprint("_test_2x2", Vector2i(10, 10), 0)
	var distinct := {}
	for c in fp:
		distinct[c] = true
	check(fp.size() == 4 and distinct.size() == 4 and Vector2i(11, 11) in fp, "a 2x2 footprint has four distinct cells")
	Buildings.test_defs.clear()

## Only the Large map widens the grid, so the other sizes generate as they always have.
func _test_grid_width() -> void:
	for size: int in GameRules.MAP_SIZES:
		var g := WorldGen.new().generate(42, size)
		var grid: int = WorldGen.MAX_GRID if size == 512 else WorldGen.BASE_GRID
		check(g.grid == grid and g.regions.size() == grid * grid and g.spawn_cell == Vector2i(grid / 2, grid / 2),
			"a %s map has a %d grid with the pod in the middle" % [GameRules.map_size_name(size), grid])
	var large := WorldGen.new().generate(42, WorldGen.MAX_GRID)
	check(large.deposits.keys().any(func(c: Vector2i) -> bool: return c.x >= WorldGen.BASE_GRID),
		"a Large map has deposits beyond the usual grid")


## A Large map covers four usual grids, so it holds four times the usual ranges of each scattered thing.
func _test_large_scatter() -> void:
	var medium := WorldGen.new().generate(42)
	var large := WorldGen.new().generate(42, WorldGen.MAX_GRID)
	var finds := Finds.place(large).size()
	check(finds >= 80 and finds <= 160, "a Large map hides 80 to 160 finds (%d)" % finds)
	var sites := Poi.place(large).size()
	check(sites >= 24 and sites <= 40, "a Large map has 24 to 40 points of interest (%d)" % sites)
	var plants := Forage.place(large).size()
	check(plants >= 168 and plants <= 360, "a Large map grows 168 to 360 wild plants (%d)" % plants)
	var harts := Fauna.spawn_cells(large).size()
	check(harts >= 8 and harts <= 16, "a Large map is home to 8 to 16 harts (%d)" % harts)
	var usual := _vein_zone_count(medium)
	var wide := _vein_zone_count(large)
	check(wide >= usual * 2, "a Large map keeps far more vein zones (%d, Medium %d)" % [wide, usual])


func _vein_zone_count(g: WorldGen) -> int:
	return g.zones.filter(func(z: Dictionary) -> bool: return z.type == "vein").size()


## Every map size starts on flat land with iron and water in reach, and a save without rules loads as Standard.
func _test_start_areas_and_old_saves() -> void:
	print("Start areas and old saves")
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

	var main := await _fresh_run()
	var old_world: Dictionary = main.world.snapshot()
	old_world.erase("rules")
	SaveSystem.write(1, {"world": old_world})
	main.queue_free()
	await get_tree().process_frame
	GameSession.apply_preset("challenge")  # left over from another run; the old save must not inherit it
	var data := SaveSystem.read(1)
	var loaded := await _load_run(data)
	check(data.world.rules == GameRules.preset("standard") and GameSession.rules == GameRules.preset("standard") \
		and loaded.world.gen.map_size == GameRules.DEFAULT_MAP_SIZE, "a save without rules loads with Standard rules")
	loaded.queue_free()
	await get_tree().process_frame

	for size: int in [GameRules.MAP_SIZES.front(), GameRules.MAP_SIZES.back()]:
		GameSession.set_rules({"map_size": size})
		main = await _fresh_run()
		var pin := {"cell": [main.world.gen.spawn_cell.x + 1, main.world.gen.spawn_cell.y], "name": "Camp"}
		SaveSystem.write(1, {"world": main.world.snapshot(), "map_pins": [pin]})
		main.queue_free()
		await get_tree().process_frame
		GameSession.apply_preset(GameRules.DEFAULT_PRESET)
		var saved := SaveSystem.read(1)
		loaded = await _load_run(saved)
		check(loaded.world.gen.map_size == size and loaded.world.gen.grid == maxi(WorldGen.BASE_GRID, size) \
			and saved.map_pins[0].cell == pin.cell, "a saved %d map loads at the same size, its pins in place" % size)
		loaded.queue_free()
		await get_tree().process_frame
		GameSession.apply_preset(GameRules.DEFAULT_PRESET)
	SaveSystem.delete(1)


## The main scene started from the save `data`.
func _load_run(data: Dictionary) -> Node:
	GameSession.pending_load = data
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	GameClock.set_speed_index(0)
	return main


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
