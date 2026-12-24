extends "res://tests/test_base.gd"
## The drill, deposit purity and drill tiers.


func run() -> bool:
	await _test_drill()
	_test_purity_maps()
	await _test_purity_and_tiers()
	await _test_thinning()
	await _test_machine_ease_and_glow()
	await _test_effects_on_screen()
	await _test_smelter_steam()
	return true


## #869: a near deposit runs thin after 200 items, a far one after 600, and relaxed rules never thin.
func _test_thinning() -> void:
	print("Thinning deposits")
	var main := await _fresh_run()
	var world: World = main.world
	var pod := world.find_building("crash_pod").cell
	var near := Vector2i(-1, -1)
	var far := Vector2i(-1, -1)
	for c: Vector2i in world.gen.deposits:
		if world.gen.deposits[c].type != "iron" or world.placement_error("drill", c) != "":
			continue
		if Vector2(c - pod).length() >= Drill.FAR_CELLS:
			far = c
		else:
			near = c
	var drill := world.place_building("drill", near) as Drill
	var rich := world.place_building("drill", far) as Drill
	var full_rate := drill.rate_mult()
	world.drilled[near] = Drill.THIN_AFTER - 1
	var not_yet := not drill.is_thin()
	world.power.ratio = 1.0
	drill._tick(Drill.INTERVAL * 2.0 / drill.rate_mult())
	check(not_yet and drill.is_thin() and is_equal_approx(drill.rate_mult(), full_rate * 0.25) and drill.info_text().contains("thin"),
		"after 200 items a deposit is thin and its drill runs at 25%% speed (%d drilled)" % world.drilled[near])
	world.drilled[far] = 599
	var rich_full := not rich.is_thin()
	world.drilled[far] = 600
	check(rich_full and rich.is_thin(), "a deposit 30+ cells from the pod holds three times as many items before thinning")
	var standard := GameSession.rules
	GameSession.rules = GameRules.preset("cozy")
	var cozy := drill.is_thin()
	GameSession.rules = GameRules.preset("creative")
	var creative := drill.is_thin()
	GameSession.rules = standard
	check(not cozy and not creative, "Creative and Cozy rules never thin deposits")
	world.remove_building(near)
	var rebuilt := (world.place_building("drill", near) as Drill).is_thin()
	world.restore(JSON.parse_string(JSON.stringify(world.snapshot())))
	check(rebuilt and (world.building_at(near) as Drill).is_thin(), "a rebuilt drill and a loaded save keep the deposit thin")
	main.queue_free()
	await get_tree().process_frame


## The drill: bit spin, the "output full" beacon and tag, and that production is unchanged.
func _test_drill() -> void:
	print("Drill")
	var main := await _fresh_run()
	var world: World = main.world
	var spots: Array[Vector2i] = []
	for c in world.gen.deposits:
		if world.gen.deposits[c].type == "iron" and world.placement_error("drill", c) == "":
			spots.append(c)
			if spots.size() == 2:
				break
	check(spots.size() == 2, "two iron deposits to put drills on")
	var drill := world.place_building("drill", spots[0]) as Drill
	var other := world.place_building("drill", spots[1]) as Drill
	world.gen.purity[spots[0]] = "normal"  # this test counts ore at the base rate
	var bit := "anim_drill_bit"
	world.power.ratio = 1.0
	check(drill.spin_speed(bit) == Drill.SPIN_SPEED and Drill.SPIN_SPEED == 6.0, "an untended drill spins its bit at 6 at full power")
	world.power.ratio = 0.5
	check(is_equal_approx(drill.spin_speed(bit), 3.0), "half power halves the spin")
	world.power.ratio = 0.0
	check(drill.spin_speed(bit) == 0.0, "no power, no spin")
	world.power.ratio = 1.0
	check(drill.spin_speed("anim_other") == 0.0, "other nodes do not spin")
	var item := drill.item_id()
	for i in Drill.CAPACITY - 1:
		drill.storage.add(item)
	check(drill.spin_speed(bit) > 0.0 and drill.emission_scale(Drill.BEACON_MAT) == 0.0 and drill.status_text() == "", "19/20: still spinning, beacon dark, no tag")
	drill.storage.add(item)
	check(drill.spin_speed(bit) == 0.0 and drill.emission_scale(Drill.BEACON_MAT) == 1.0, "20/20: the bit stops and the beacon lights")
	check(drill.emission_scale("emit_other") == 1.0 and drill.status_text() == "Output full", "other materials are untouched and the tag says Output full")
	check(other.emission_scale(Drill.BEACON_MAT) == 0.0 and other.status_text() == "", "only the full drill is lit")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(drill.to_save()))
	world.remove_building(spots[0])
	var loaded := world.place_building("drill", spots[0]) as Drill
	loaded.from_save(saved)
	check(loaded.is_full() and loaded.emission_scale(Drill.BEACON_MAT) == 1.0 and loaded.status_text() == "Output full", "a drill saved full is lit after loading")
	drill = loaded
	check(drill.take_item(item, 5) == 5 and drill.emission_scale(Drill.BEACON_MAT) == 0.0 and drill.status_text() == "" and drill.spin_speed(bit) > 0.0, "collecting darkens the beacon, clears the tag and restarts the bit")
	# Production: one item per 2.5 game seconds at full power.
	var n := drill.storage.count(item)
	for i in 25:
		drill._tick(0.1)
	check(drill.storage.count(item) == n + 1, "full power still makes one item per 2.5 s")
	main.queue_free()
	await get_tree().process_frame


## Deposit and vein purity over 20 seeds: deterministic, the split, richer deeper in, no poor iron at the start.
func _test_purity_maps() -> void:
	print("Purity maps")
	var count := {"poor": 0, "normal": 0, "rich": 0}
	var deep := [0, 0]  # [rich, all] in highlands and veins
	var open := [0, 0]
	var poor_start: Array[int] = []
	for s in range(1, 21):
		var gen := WorldGen.new().generate(s)
		for c: Vector2i in gen.purity:
			var p: String = gen.purity[c]
			count[p] += 1
			var bucket: Array = deep if gen.region_at(c) == WorldGen.Region.HIGHLANDS or gen.zone_at(c).get("type", "") == "vein" else open
			bucket[0] += 1 if p == "rich" else 0
			bucket[1] += 1
		for c: Vector2i in gen.deposits:
			if gen.deposits[c].type == "iron" and c.distance_to(gen.spawn_cell) <= 20.0 and gen.purity_at(c) == "poor":
				poor_start.append(s)
		for y in range(-20, 21):
			for x in range(-20, 21):
				var c := gen.spawn_cell + Vector2i(x, y)
				if Vector2(x, y).length() <= 20.0 and gen.zone_at(c).get("ore", "") == "iron" and gen.vein_purity_at(c) == "poor":
					poor_start.append(s)
		if s == 1:
			var again := WorldGen.new().generate(s)
			check(again.purity == gen.purity and again.zones == gen.zones, "the same seed gives the same deposit and vein purities")
			check(gen.purity.size() == gen.deposits.keys().filter(func(c: Vector2i) -> bool: return not Items.is_tree(gen.deposits[c].type)).size(),
				"every deposit but the trees has a purity")
	var total: float = count.poor + count.normal + count.rich
	var split := [count.poor / total, count.normal / total, count.rich / total]
	print("    poor %.3f, normal %.3f, rich %.3f" % split)
	check(absf(split[0] - 0.25) < 0.03 and absf(split[1] - 0.55) < 0.04 and absf(split[2] - 0.20) < 0.03, "split is about 25/55/20 over 20 seeds")
	check(float(deep[0]) / deep[1] > float(open[0]) / open[1] + 0.1, "rich deposits are commoner in highlands and veins")
	check(poor_start.is_empty(), "no poor iron within 20 cells of the pod on 20 seeds %s" % [poor_start])


## Items a drill or extractor makes from `ticks` base intervals.
func _made_in(b: Building, ticks: int, interval: float) -> int:
	b.storage.clear()
	b.set("_timer", 0.0)
	for i in ticks:
		b._tick(interval)
	return b.storage.count(b.item_id())


## Purity multipliers on drills and extractors, where it shows, the Mk2 and Mk3 upgrades and saves.
func _test_purity_and_tiers() -> void:
	print("Purity and drill tiers")
	var main := await _fresh_run()
	var world: World = main.world
	var player: Player = main.get_node("Logic/Objects/Player1")
	world.power.ratio = 1.0
	var c := Vector2i(-1, -1)
	for spot: Vector2i in world.gen.deposits:
		if world.gen.deposits[spot].type == "iron" and world.placement_error("drill", spot) == "":
			c = spot
			break
	world.gen.purity[c] = "rich"
	check(world.deposit_label(c) == "Iron deposit (rich)" and main.hud._name_at(world, c).name == "Iron deposit (rich)", "the deposit tag shows the purity")
	var drill := world.place_building("drill", c) as Drill
	var mults := {"poor": 4, "normal": 8, "rich": 16}
	for p: String in mults:
		world.gen.purity[c] = p
		check(_made_in(drill, 8, Drill.INTERVAL) == mults[p], "a %s deposit makes %d ore where normal makes 8" % [p, mults[p]])
		check(drill.info_text().contains("%s x%.1f" % [p, WorldGen.PURITY[p].mult]), "the drill card shows %s (%s)" % [p, drill.info_text()])

	world.gen.purity[c] = "normal"
	drill.storage.clear()
	drill.storage.add("iron_ore", 3)
	player.inventory.clear()
	check(drill.use_hint(player).contains("Q: Drill Mk2"), "the hint offers Mk2 (%s)" % drill.use_hint(player))
	check(drill.prev_interact(player).begins_with("Need") and drill.id == "drill", "no upgrade without the parts")
	for item: String in {"circuit": 2, "frame": 1}:
		player.inventory.add(item, {"circuit": 2, "frame": 1}[item])
	drill.prev_interact(player)
	check(drill.id == "drill_mk2" and world.building_at(c) == drill and drill.storage.count("iron_ore") == 3, "Mk2 is the same drill in place, ore kept")
	check(player.inventory.count("circuit") == 0 and player.inventory.count("frame") == 0, "the circuits and frame are used up")
	check(drill.power_use() == 4.0 and _made_in(drill, 8, Drill.INTERVAL) == 12, "Mk2 makes 50% more and draws 4 power")
	check(Buildings.counts_as("drill_mk2", "drill") and SettlerTraits.tend_bonus(["steady_hands"] as Array[String], "drill_mk2") > 0.0,
		"a Mk2 still counts as a drill")
	drill.storage.clear()
	drill.storage.add("iron_ore", 3)
	var mk3: Dictionary = Buildings.upgrade_of("drill_mk2").cost
	for item: String in mk3:
		player.inventory.add(item, mk3[item])
	drill.prev_interact(player)
	check(drill.id == "drill_mk3" and drill.storage.count("iron_ore") == 3 and mk3.keys().all(func(i: String) -> bool: return player.inventory.count(i) == 0),
		"Mk3 upgrades in place, keeps the ore and uses the parts")
	check(drill.power_use() == 6.0 and _made_in(drill, 8, Drill.INTERVAL) == 16, "Mk3 makes twice as much and draws 6 power")
	check(drill.prev_interact(player) == "" and not drill.use_hint(player).contains("Q:"), "Mk3 is the last tier")
	check(drill.build_cost() == {"regolith": 10, "iron_plate": 4, "circuit": 6, "frame": 3, "power_cell": 1}, "removal returns every part (%s)" % drill.build_cost())

	world.note_item("aluminium")
	var at := Vector2i(-1, -1)
	for z in world.gen.zones:
		if z.type != "vein" or at.x >= 0:
			continue
		for dy in range(-6, 7):
			for dx in range(-6, 7):
				if at.x < 0 and world.placement_error("vein_extractor", z.centre + Vector2i(dx, dy)) == "":
					at = z.centre + Vector2i(dx, dy)
	var extractor := world.place_building("vein_extractor", at) as VeinExtractor
	var zone := world.gen.zone_at(at)
	for p: String in mults:
		zone["purity"] = p
		check(_made_in(extractor, 8, VeinExtractor.INTERVAL) == mults[p], "an extractor on a %s vein makes %d where normal makes 8" % [p, mults[p]])
	check(extractor.info_text().contains("rich x2.0"), "the extractor card shows the vein's purity (%s)" % extractor.info_text())

	world.gen.purity[c] = "rich"
	var snap: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	world.restore(snap)
	var loaded := world.building_at(c) as Drill
	check(loaded != null and loaded.id == "drill_mk3" and loaded.storage.count("iron_ore") == 16 and not world.gen.flat_purity, "a Mk3 and purity survive a save")
	snap.erase("purity")
	world.restore(snap)
	loaded = world.building_at(c) as Drill
	check(loaded.purity() == "normal" and (world.building_at(at) as VeinExtractor).purity() == "normal", "a save from before purity loads as normal")
	check(JSON.parse_string(JSON.stringify(world.snapshot())).purity == false, "and stays normal when saved again")
	main.queue_free()
	await get_tree().process_frame


## Machine ease in/out (0.5 s ± 0.1) and smelter furnace glow when running (#363).
func _test_machine_ease_and_glow() -> void:
	print("Machine ease and smelter glow")
	var main := await _fresh_run()
	var world: World = main.world
	var views: StopgapViews = main.views
	GameClock.set_speed_index(1)
	world.power.ratio = 1.0

	var spot := _open_block(world, Vector2i(3, 3), 2)
	var smelter := world.place_building("smelter", spot) as Smelter
	var drill_cell := Vector2i(-1, -1)
	for c: Vector2i in world.gen.deposits:
		if world.gen.deposits[c].type == "iron" and world.placement_error("drill", c) == "":
			drill_cell = c
			break
	var drill := world.place_building("drill", drill_cell) as Drill
	await get_tree().process_frame

	# Smelter idle vs running emit strength
	var idle_emit := smelter.emission_scale(Smelter.FURNACE_MAT)
	check(smelter.status_state() != Building.State.RUNNING, "empty smelter starts idle")
	smelter.deliver("iron_ore", 10)
	smelter.deliver("coal", 10)
	var run_emit := smelter.emission_scale(Smelter.FURNACE_MAT)
	if smelter.status_state() != Building.State.RUNNING:
		# Pick a recipe that uses iron_ore or coal
		for r: String in Recipes.for_machine("smelter"):
			for item: String in Recipes.RECIPES[r]["in"]:
				smelter.deliver(item, 10)
			if smelter.status_state() == Building.State.RUNNING:
				run_emit = smelter.emission_scale(Smelter.FURNACE_MAT)
				break
	check(smelter.status_state() == Building.State.RUNNING and run_emit > idle_emit,
		"smelter emit strength is higher when running (%.2f > %.2f)" % [run_emit, idle_emit])
	check(smelter.emission_scale("emit_other") == 1.0, "other smelter materials are untouched")

	# Ease-in over 0.5 s ± 0.1 for drill spinner and smelter glow
	var d_spin: Dictionary = views.buildings._spinners[drill][0]
	var s_glow: Dictionary = views.buildings._glows[smelter][0]
	d_spin.cur = 0.0
	d_spin.rate = 0.0
	s_glow.cur = idle_emit
	s_glow.target = idle_emit
	s_glow.span = 0.0
	var ease_in_time := 0.0
	for _i in 60:
		views.buildings._update_effects(0.05)
		ease_in_time += 0.05
		if is_equal_approx(float(d_spin.cur), Drill.SPIN_SPEED) and is_equal_approx(float(s_glow.cur), run_emit):
			break
	check(absf(ease_in_time - 0.5) <= 0.1, "ease in takes ~0.5 s (%.2f s)" % ease_in_time)

	# Ease-out over 0.5 s ± 0.1 when drill stops (power loss) and smelter stops (no input)
	world.power.ratio = 0.0
	var ease_out_time := 0.0
	for _i in 60:
		views.buildings._update_effects(0.05)
		ease_out_time += 0.05
		if float(d_spin.cur) <= 0.001:
			break
	check(absf(ease_out_time - 0.5) <= 0.1, "ease out takes ~0.5 s (%.2f s)" % ease_out_time)

	main.queue_free()
	await get_tree().process_frame
	GameClock.set_speed_index(0)


## The buildings on screen are looked up again only after the view moved SEEN_STEP px, and still none comes within
## EFFECT_MARGIN of the screen without being animated.
func _test_effects_on_screen() -> void:
	print("Effects on screen")
	const STEPS := 100
	const STEP_PX := 30.0
	var main := await _fresh_run()
	var world: World = main.world
	var view: BuildingView = main.views.buildings
	var cam: CameraRig = main.camera
	var smelter := world.place_building("smelter", _open_block(world, Vector2i(3, 3), 2))
	view._update_effects(0.0)
	check(view._seen.has(smelter), "a machine placed on screen is animated at once")

	var step := cam.global_basis.x * STEP_PX / Space.px_per_metre(cam)
	cam.global_position += step * STEPS
	view._update_effects(0.0)
	check(not view._seen.has(smelter), "%d px away it is not" % (STEPS * STEP_PX))
	var screen := cam.get_viewport().get_visible_rect().grow(BuildingView.EFFECT_MARGIN)
	var late := 0
	var looks := 0
	for i in STEPS:
		cam.global_position -= step
		var from := view._seen_from
		view._update_effects(0.0)
		looks += int(view._seen_from != from)
		late += int(view._in_view(smelter, cam, screen) and not view._seen.has(smelter))
	check(view._seen.has(smelter) and late == 0, "sliding back, it is animated in time (%d steps late)" % late)
	check(looks > 0 and looks <= STEPS * STEP_PX / BuildingView.SEEN_STEP, "%d looks in %d steps" % [looks, STEPS])

	cam.size *= 2.0
	view._update_effects(0.0)
	check(view._seen_view[-1] == cam.size, "a zoom looks again")
	world.remove_building(smelter.cell)
	check(not view._seen.has(smelter), "a removed machine leaves the list")
	main.queue_free()
	await get_tree().process_frame


## Pooled smelter chimney steam puffs (#364): <= 6 per machine, 0 when idle, 30-machine frame cost.
func _test_smelter_steam() -> void:
	print("Smelter steam puffs")
	var main := await _fresh_run()
	var world: World = main.world
	var views: StopgapViews = main.views
	GameClock.set_speed_index(1)
	world.power.ratio = 1.0

	var spot := _open_block(world, Vector2i(3, 3), 2)
	var smelter := world.place_building("smelter", spot) as Smelter
	await get_tree().process_frame
	views.buildings._update_steam(0.05)
	check(views.buildings.steam_count(smelter) == 0, "idle smelter emits no steam puffs")
	check(views.buildings.steam_pool_capacity() == 180, "shared steam pool capacity is 180 (30x6)")

	smelter.deliver("iron_ore", 10)
	if smelter.status_state() != Building.State.RUNNING:
		for r: String in Recipes.for_machine("smelter"):
			for item: String in Recipes.RECIPES[r]["in"]:
				smelter.deliver(item, 10)
			if smelter.status_state() == Building.State.RUNNING:
				break
	views.buildings._update_steam(0.05)
	check(views.buildings.steam_count(smelter) == BuildingView.STEAM_MAX_PER_MACHINE and views.buildings.steam_count(smelter) <= 6,
		"running smelter emits at most 6 pooled puffs (%d)" % views.buildings.steam_count(smelter))

	# Stopping the smelter clears its puffs back to 0.
	world.power.ratio = 0.0
	views.buildings._update_steam(0.05)
	check(views.buildings.steam_count(smelter) == 0 and views.buildings.total_steam_count() == 0,
		"stopping smelter drops steam count to 0")

	# Benchmark 30 running smelters in the shared MultiMesh pool.
	world.power.ratio = 1.0
	var extra: Array[Smelter] = [smelter]
	for ry in range(-20, 25, 3):
		for rx in range(-20, 25, 3):
			if extra.size() >= 30:
				break
			var c := world.gen.spawn_cell + Vector2i(rx, ry)
			if world.placement_error("smelter", c) == "":
				var s := world.place_building("smelter", c) as Smelter
				s.deliver("iron_ore", 10)
				extra.append(s)
		if extra.size() >= 30:
			break
	await get_tree().process_frame
	var t0 := Time.get_ticks_usec()
	for _i in 60:
		views.buildings._update_steam(0.016)
	var avg_ms := float(Time.get_ticks_usec() - t0) / 1000.0 / 60.0
	check(extra.size() == 30 and views.buildings.total_steam_count() <= 30 * 6,
		"30 running smelters stay within pooled limit (%d puffs, %.3f ms/update)" % [views.buildings.total_steam_count(), avg_ms])

	main.queue_free()
	await get_tree().process_frame
	GameClock.set_speed_index(0)
