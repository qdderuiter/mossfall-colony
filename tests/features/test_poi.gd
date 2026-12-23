extends "res://tests/test_base.gd"
## Points of interest (#201): placement over many seeds, one payout that saves, the map markers and the frame cost.

const SEEDS := 20
const MIN_KINDS := 4  # the ticket's numbers, kept apart from Poi's so the test notices a changed constant
const MIN_SITES := 6
const MAX_SITES := 10
const POD_CLEAR_CELLS := 40.0
const MAX_MESHES_PER_SITE := 12  # frame cost budget: ten sites stay under 120 draws, and only when on screen
const SEE_CALLS := 1000


func run() -> bool:
	await _test_poi()
	return true


func _test_poi() -> void:
	print("Points of interest")
	var fewest := 999
	var most := 0
	var fewest_kinds := 999
	var nearest := INF
	var misplaced := 0
	var unreachable := 0
	for map_size: int in GameRules.MAP_SIZES:
		for seed_value in range(1, SEEDS + 1):
			var gen := WorldGen.new().generate(seed_value, map_size)
			var placed := Poi.place(gen)
			var land := Finds.reachable_land(gen)
			var pod := Buildings.footprint("crash_pod", gen.spawn_cell, 0)
			# Per usual grid: a Large map covers four of them.
			fewest = mini(fewest, placed.size() / gen.area_scale())
			most = maxi(most, ceili(placed.size() / float(gen.area_scale())))
			var kinds := {}
			for c: Vector2i in placed:
				kinds[placed[c]] = true
				for part: Vector2i in pod:
					nearest = minf(nearest, Vector2(c).distance_to(Vector2(part)))
				misplaced += 1 if gen.is_water(c) or c in pod else 0
				unreachable += 0 if land.has(c) else 1
			fewest_kinds = mini(fewest_kinds, kinds.size())

	var main := await _fresh_run()
	var world: World = main.world
	var view: PoiView = main.poi_view
	var built := 0
	for c: Vector2i in world.poi.spots:
		built += 0 if world.building_at(c) == null else 1
	check(Poi.SITES.size() >= MIN_KINDS and fewest_kinds >= MIN_KINDS and fewest >= MIN_SITES and most <= MAX_SITES
			and nearest >= POD_CLEAR_CELLS and misplaced == 0 and built == 0,
		"%d kinds, %d to %d sites per usual grid over %d seeds and every map size, nearest %.1f cells from the pod, %d on water or the pod, %d under a building"
			% [fewest_kinds, fewest, most, SEEDS, nearest, misplaced, built])
	var hostile := Poi.SITES.values().filter(func(s: Dictionary) -> bool: return s.has("enemy") or s.has("damage") or s.has("trap"))
	check(unreachable == 0 and hostile.is_empty(), "every site is reachable on land (%d not) and none is hostile" % unreachable)

	var player: Player = main.get_node("Logic/Objects/Player1")
	var minimap: Minimap = main.hud.minimap
	var spot: Vector2i = world.poi.spots.keys()[0]
	await get_tree().process_frame
	var unseen: int = minimap.marker_counts().sites
	player.global_position = world.center_of(spot + Vector2i(Poi.SEEN_CELLS, 0))
	await get_tree().process_frame
	check(unseen == 0 and spot in world.poi.mapped_cells() and minimap.marker_counts().sites >= 1,
		"a site appears on the map once a player has been within %d cells" % Poi.SEEN_CELLS)

	# Use pays out once, through the real input path, and the flag survives a save.
	var site: Dictionary = Poi.SITES[world.poi.spots[spot]]
	var before := player.inventory.count(site.item)
	player.global_position = world.center_of(spot + Vector2i.LEFT)
	var press := PlayerInput.new()
	press.pressed.append("use")
	player.target_cell = spot
	player._process_use(0.0, press)
	var first: int = player.inventory.count(site.item) - before
	player._process_use(0.0, press)
	var second: int = player.inventory.count(site.item) - before - first
	var saved: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	world.restore(saved)
	var kept := world.poi.is_opened(spot) and world.poi.is_seen(spot) and not view.shows_glint(spot)
	saved.erase("poi")
	world.restore(saved)
	check(first == site.count and second == 0 and kept and world.poi.can_open(spot),
		"a site pays %d %s once (%d, then %d), stays opened in a save, and an old save loads it unopened"
			% [site.count, site.item, first, second])

	var meshes := 0
	for c: Vector2i in world.poi.spots:
		meshes = maxi(meshes, view.mesh_count(c))
	var walkers: Array[Vector2i] = [world.gen.spawn_cell, world.gen.spawn_cell]
	var started := Time.get_ticks_usec()
	for i in SEE_CALLS:
		world.poi.see(walkers)
	var see_usec := float(Time.get_ticks_usec() - started) / SEE_CALLS
	started = Time.get_ticks_usec()
	Poi.place(world.gen)
	var place_msec := float(Time.get_ticks_usec() - started) / 1000.0
	check(meshes <= MAX_MESHES_PER_SITE,
		"frame cost: at most %d meshes per site, %d sites, the seen check takes %.1f us per frame, placement %.0f ms once at load"
			% [meshes, world.poi.spots.size(), see_usec, place_msec])
	for c: Vector2i in world.poi.spots:
		print("  site %s %s" % [world.poi.spots[c], c])
	main.queue_free()
	await get_tree().process_frame
