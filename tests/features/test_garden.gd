extends "res://tests/test_base.gd"
## Garden plots: one check() per acceptance bullet of #188, and the 3D plants of #327.


func run() -> bool:
	await _test_garden()
	return true


## Puts the game clock on absolute hour `hours` without announcing new days (that would autosave).
func _at_hour(hours: float) -> void:
	GameClock.elapsed = (hours / Weather.HOURS_PER_DAY - GameClock.START_TIME) * GameClock.DAY_LENGTH
	GameClock.sync_day()


## The first mid-hour with the given strengths (0 or 1) of jungle bloom, rain and dust storm.
func _weather_hour(bloom: float, storm: float) -> float:
	for h in range(24, 2000):
		var at := h + 0.5
		var s := Weather.world_seed
		if is_equal_approx(Weather.intensity(s, "jungle_bloom", at), bloom) and Weather.intensity(s, "rain", at) == 0.0 \
				and is_equal_approx(Weather.intensity(s, "dust_storm", at), storm):
			return at
	return -1.0


## Sows `crop` in the empty `plot` and ticks it for `days` game days under the current weather.
func _grow(plot: GardenPlot, crop: String, days: float) -> void:
	plot.crop = crop
	plot.growth = 0.0
	plot._tick(days * GameClock.DAY_LENGTH)


## The crop model the 3D view shows on `plot` ("crop_sun_bean_ripe"), "" for bare soil or anything but 3x3 plants.
func _shown_crop(main: Node, plot: GardenPlot) -> String:
	var bed: Node3D = main.views.buildings._buildings[plot]
	var plants: MultiMesh = (bed.get_node(GardenPlot.CROP_NODE) as MultiMeshInstance3D).multimesh
	if plants == null or plants.instance_count != 9:
		return ""
	return plants.mesh.resource_path.get_slice("::", 0).get_file().get_basename()


## The first placeable anchor where the fertile bonus is `mult`.
func _plot_cell(world: World, mult: float) -> Vector2i:
	for y in WorldGen.BASE_GRID:
		for x in WorldGen.BASE_GRID:
			var c := Vector2i(x, y)
			if Buildings.zone_mult("garden_plot", world.gen, Buildings.footprint("garden_plot", c, 0)) == mult \
					and world.placement_error("garden_plot", c) == "":
				return c
	return Vector2i(-1, -1)


func _test_garden() -> void:
	print("Garden plots (#188)")
	var main := await _fresh_run()
	var world: World = main.world
	var player: Player = main.get_node("Logic/Objects/Player1")
	var pod := world.find_building("crash_pod")

	# Placement, planting and harvest (world seed 42).
	var water := Vector2i(-1, -1)
	for x in WorldGen.BASE_GRID:
		for y in WorldGen.BASE_GRID:
			if water.x < 0 and world.gen.is_water(Vector2i(x, y)):
				water = Vector2i(x, y)
	var rules := Buildings.size_of("garden_plot", 0) == Vector2i(2, 2) and Buildings.power_of("garden_plot") == 0.0 \
		and world.placement_error("garden_plot", water) == "Can't build on water"
	var plot := world.place_building("garden_plot", _spot_near(world, "garden_plot", pod.cell + Vector2i(4, 2))) as GardenPlot
	player.inventory.clear()
	player.inventory.add("moss_berry_seed", 1)
	var cycles := true
	for i in 3:  # one seed is enough for three harvests in a row
		GardenScreen.plant(player, plot, "moss_berry")
		cycles = cycles and plot.crop == "moss_berry" and player.inventory.count("moss_berry_seed") == 0
		plot.interact(player)  # not ripe: nothing happens
		cycles = cycles and plot.crop == "moss_berry" and player.inventory.count("moss_berry") == 3 * i
		plot.growth = plot.days_needed()
		plot.interact(player)
		cycles = cycles and plot.crop == "" and player.inventory.count("moss_berry") == 3 * (i + 1) \
			and player.inventory.count("moss_berry_seed") == 1
	check(rules and cycles, "the plot is land-only, 2x2 and unpowered; planting takes one seed and each ripe harvest gives the yield and the seed back")

	# Growth days and weather.
	var plain := world.place_building("garden_plot", _plot_cell(world, 1.0)) as GardenPlot
	var fertile := world.place_building("garden_plot", _plot_cell(world, 1.25)) as GardenPlot
	_at_hour(_weather_hour(0.0, 0.0))
	var days_ok := true
	for row: Array in [["moss_berry", 2.0], ["sun_bean", 3.0], ["glow_root", 4.0]]:
		_grow(plain, row[0], row[1] - 0.01)
		days_ok = days_ok and not plain.is_ripe()
		plain._tick(0.02 * GameClock.DAY_LENGTH)
		days_ok = days_ok and plain.is_ripe()
	_grow(fertile, "glow_root", 1.0)
	var fertile_ok := is_equal_approx(fertile.growth, 1.25)
	_at_hour(_weather_hour(1.0, 0.0))
	_grow(plain, "glow_root", 1.0)
	var bloom_ok := is_equal_approx(plain.growth, 1.25)
	_at_hour(_weather_hour(0.0, 1.0))
	_grow(fertile, "glow_root", 1.0)
	var storm_ok := fertile.growth == 0.0
	check(days_ok and fertile_ok and bloom_ok and storm_ok, "moss berry takes 2, sun bean 3, glow root 4 game days (%s); +25%% fertile (%s), +25%% jungle bloom (%s), paused in a dust storm (%s)" % [days_ok, fertile_ok, bloom_ok, storm_ok])

	# The 3D view follows the bed (#327).
	_at_hour(_weather_hour(0.0, 0.0))
	var shown: Array[String] = []
	for days: float in [0.0, 1.5, 3.0]:
		_grow(plain, "sun_bean", days)
		shown.append(_shown_crop(main, plain))
	plain.harvest()
	shown.append(_shown_crop(main, plain))
	player.inventory.add("glow_root_seed", 1)
	GardenScreen.plant(player, plain, "glow_root")
	shown.append(_shown_crop(main, plain))
	check(shown == ["crop_sun_bean_seed", "crop_sun_bean_sprout", "crop_sun_bean_ripe", "", "crop_glow_root_seed"], "the 3x3 plants follow the crop as it grows, is harvested and is replanted: %s" % [shown])

	# The farmer.
	_at_hour(Weather.HOURS_PER_DAY + 9.0)
	world.note_item("frame")
	for b: Building in [plot, plain, fertile]:
		world.remove_building(b.cell)
	var hab := world.place_building("habitat", _spot_near(world, "habitat", pod.cell + Vector2i(3, 3))) as Habitat
	var bed := world.place_building("garden_plot", _spot_near(world, "garden_plot", hab.cell + Vector2i(3, 0))) as GardenPlot
	var farmer := world.colony.spawn_settler(hab)
	farmer.traits.clear()
	world.colony.set_auto_jobs(false)
	farmer.set_job("farmer")
	pod.storage.add("sun_bean_seed", 1)
	_work_until(farmer, func() -> bool: return bed.crop != "")
	var planted := bed.crop == "sun_bean" and pod.storage.count("sun_bean_seed") == 0
	bed.growth = bed.days_needed()
	var before := pod.storage.count("sun_bean")
	_work_until(farmer, func() -> bool: return pod.storage.count("sun_bean") > before and bed.crop != "")
	check(planted and pod.storage.count("sun_bean") == before + 3 and bed.crop == "sun_bean" and bed.growth < bed.days_needed(), "an assigned farmer plants from storage, harvests into it and replants")

	# Saving.
	bed.growth = 1.25
	var saved: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	world.restore(saved)
	var back := world.building_at(bed.cell) as GardenPlot
	var kept := back != null and back.crop == "sun_bean" and is_equal_approx(back.growth, 1.25) and back.stage() == "sprout"
	saved.buildings = (saved.buildings as Array).filter(func(d: Dictionary) -> bool: return d.id != "garden_plot")
	world.restore(saved)
	var old_ok := world.find_building("garden_plot") == null and world.find_building("habitat") != null and world.find_building("crash_pod") != null
	check(kept and old_ok, "stage and timer come back from a save; a save without plots loads as before")

	# The colony log.
	var opened := {}
	for g: Dictionary in Goals.in_chapter(1):
		opened[g.id] = 1.0
	main.goals.from_save({"done": opened})
	main.goals.refresh()
	var open: bool = not main.goals.is_done("build_garden")
	var last := world.place_building("garden_plot", _spot_near(world, "garden_plot", pod.cell + Vector2i(4, 2))) as GardenPlot
	main.goals.refresh()
	last.from_save({"crop": "moss_berry", "growth": 2.0})
	last.harvest()
	main.goals.refresh()
	check(open and main.goals.is_done("build_garden") and main.goals.is_medal_done("first_harvest"),
		"placing a garden plot ticks its goal, and the first harvest earns its medal")

	await _free_run(main)


## Steps the clock and `s` until `done` is true, for at most one minute of game time.
func _work_until(s: Settler, done: Callable) -> void:
	var dt := 0.5
	for i in 120:
		if done.call():
			return
		GameClock.elapsed += dt
		s.step(dt)
