extends "res://tests/test_base.gd"
## Play after the Signal spire.


func run() -> bool:
	await _test_after_spire()
	return true


## Issue #153: the chapters after the spire, the meteor shower and jungle bloom, and the drone-delivery goal fix.
func _test_after_spire() -> void:
	print("After the spire")
	check(Goals.chapter_count() == 8 and Goals.in_chapter(7).size() + Goals.in_chapter(8).size() >= 6, "the log has at least 6 goals after the signal")
	check(Goals.row("send_signal").chapter == 6 and Goals.row("six_settlers").chapter == 7, "the new chapters follow the signal")
	check(Weather.EVENTS.has("meteor_shower") and Weather.EVENTS.has("jungle_bloom"), "the weather table has a meteor shower and a bloom")
	var meteor: Dictionary = Weather.EVENTS.meteor_shower
	check(float(meteor.start) >= 20.0 or float(meteor.start) < 5.0, "meteors fall at night")
	var shower_day := Weather.first_day_of(42, "meteor_shower")
	var bloom_day := Weather.first_day_of(42, "jungle_bloom")
	var bloom_mid := Weather.start_hour("jungle_bloom", bloom_day) + 40.0
	check(shower_day == Weather.first_day_of(42, "meteor_shower") and shower_day >= 4, "the shower day follows from the seed")
	check(is_equal_approx(Weather.grow_mult(42, bloom_mid), 1.5), "a bloom speeds grow domes up by half")
	check(Weather.intensity(42, "jungle_bloom", Weather.start_hour("jungle_bloom", bloom_day) + 47.0) > 0.0 and Weather.intensity(42, "jungle_bloom", Weather.start_hour("jungle_bloom", bloom_day) + 50.0) == 0.0,
		"a bloom lasts two days")
	var warned := false
	for seed_value in range(1, 30):  # a seed where no storm is near its first shower
		var day := Weather.first_day_of(seed_value, "meteor_shower")
		var text := Weather.status_text(seed_value, Weather.start_hour("meteor_shower", day) - 3.0)
		if text.begins_with("Meteor shower in 3 h"):
			warned = true
			break
	check(warned, "the HUD warns three hours before a meteor shower")
	var both := Weather.warning(42, Weather.start_hour("meteor_shower", shower_day) - 3.0)
	check(both.get("id", "") in ["meteor_shower", "dust_storm"], "one warning at a time, a storm before a shower")
	check(Weather.status_text(42, Weather.start_hour("meteor_shower", shower_day) + 1.0).begins_with("Meteor shower until"), "and says when it is on")

	var main := await _fresh_run(["world", "players", "goals"])
	var world: World = main.world
	var tracker: GoalTracker = main.goals
	var hours := Weather.start_hour("meteor_shower", shower_day) + 0.5
	GameClock.elapsed = (hours / 24.0 - GameClock.START_TIME) * GameClock.DAY_LENGTH
	var before := world.gen.deposits.size()
	var buildings_before := world.buildings.size()
	world._process(0.016)
	world.land_meteor()
	var found := _meteors_of(world)
	check(found.size() == 1 and world.gen.deposits.size() == before + 1, "a meteor shower leaves one deposit")
	var pod := world.find_building("crash_pod")
	var c: Vector2i = found[0] if not found.is_empty() else Vector2i.ZERO
	check(not found.is_empty() and Items.DEPOSITS[world.gen.deposits[c].type].item in ["crystal", "gold_ore", "uranium_ore"], "it is a rare mineral")
	check(not found.is_empty() and pod != null and Vector2(c).distance_to(Vector2(pod.cell)) <= float(World.METEOR_RADIUS_MAX) + 2.0, "and lies near the base")
	check(world.weather_seen.get("meteor_shower", 0) == 0 and world.buildings.size() == buildings_before, "nothing is damaged")
	world._process(0.016)
	check(_meteors_of(world).size() == 1, "it lands once per shower")

	# Saving: the deposit and its wear survive JSON; an older snapshot clears it.
	world.gen.deposits[c].hits = 2
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	check(parsed.version == World.SAVE_VERSION and parsed.weather.meteors.size() == 1, "the snapshot lists the meteor deposit")
	world.hit_deposit(c)
	world.hit_deposit(c)
	check(not world.gen.deposits.has(c), "mining it out removes it")
	world.restore(parsed)
	check(world.gen.deposits.has(c) and world.gen.deposits[c].hits == 2 and world.gen.deposits[c].get("meteor", false), "loading puts it back with its wear")
	var old := parsed.duplicate(true)
	old.weather.erase("meteors")
	old.weather.erase("craters")
	old["version"] = 3
	world.restore(old)
	check(not world.gen.deposits.has(c) and world.buildings.size() == parsed.buildings.size(), "a version 3 save without meteors loads and has none")
	world.restore(parsed)
	var mined_events := []
	world.goal_event.connect(func(e: String, _n: int) -> void: mined_events.append(e))
	for i in 2:
		world.hit_deposit(c)
	check("meteor_mined" in mined_events, "mining the deposit out counts for the log")

	# Bloom: a grow dome runs faster while it is on.
	var dome := world.place_building("grow_dome", _spot_near(world, "grow_dome", world.gen.spawn_cell + Vector2i(-8, 4))) as GrowDome
	GameClock.elapsed = ((Weather.start_hour("jungle_bloom", bloom_day) + 10.0) / 24.0 - GameClock.START_TIME) * GameClock.DAY_LENGTH
	check(is_equal_approx(dome.tend_mult(), 1.5), "a grow dome is 50%% faster in a bloom (%.2f)" % dome.tend_mult())
	GameClock.elapsed = ((Weather.start_hour("jungle_bloom", bloom_day) - 20.0) / 24.0 - GameClock.START_TIME) * GameClock.DAY_LENGTH
	check(is_equal_approx(dome.tend_mult(), 1.0), "and normal outside one")
	tracker.paused = false
	world.weather_started.emit("jungle_bloom")
	world.weather_ended.emit("jungle_bloom")
	check(int(tracker.progress.get("bloom_dome", 0)) == 1, "a dome that stood through a bloom ticks its goal")
	world.remove_building(dome.cell)
	world.weather_started.emit("jungle_bloom")
	world.weather_ended.emit("jungle_bloom")
	check(int(tracker.progress.get("bloom_dome", 0)) == 1, "no dome, no credit")

	# Stocked storms need charge left at the end.
	world.place_building("battery", _spot_near(world, "battery", world.gen.spawn_cell + Vector2i(-6, 8)))
	world.power.update(world.buildings.values(), 0.0)
	world.weather_started.emit("dust_storm")
	world.power.ratio = 1.0
	world.power.stored = 0.0
	tracker._process(0.1)
	world.weather_ended.emit("dust_storm")
	check(int(tracker.progress.get("storm_stocked", 0)) == 0, "a storm that drained the batteries does not count as stocked")
	world.weather_started.emit("dust_storm")
	world.power.stored = world.power.capacity
	tracker._process(0.1)
	world.weather_ended.emit("dust_storm")
	check(int(tracker.progress.get("storm_stocked", 0)) == 1, "a storm ridden out with charge left does")

	# Production rate: the best total within one game day.
	GameClock.elapsed = 1000.0
	world.item_made.emit("iron_plate", 40)
	GameClock.elapsed = 1000.0 + GameClock.DAY_LENGTH * 0.5
	world.item_made.emit("iron_plate", 25)
	check(int(tracker.progress.get("plate_day", 0)) == 65, "plates made within one game day add up (%d)" % int(tracker.progress.get("plate_day", 0)))
	GameClock.elapsed = 1000.0 + GameClock.DAY_LENGTH * 3.0
	world.item_made.emit("iron_plate", 10)
	check(int(tracker.progress.get("plate_day", 0)) == 65, "old plates leave the window but the best day stays")
	var crate := world.place_building("crate", _spot_near(world, "crate", world.gen.spawn_cell + Vector2i(4, 6)))
	crate.storage.add("iron_plate", 100)
	check(tracker._measure_medal(Medals.row("well_stocked")) >= 100, "stored plates count for the stockpile medal")

	# Drone goal: only fresh output counts, never stock moved between buildings.
	var smelter := world.place_building("smelter", _spot_near(world, "smelter", world.gen.spawn_cell + Vector2i(6, 6))) as Machine
	var hub := world.place_building("drone_hub", _spot_near(world, "drone_hub", world.gen.spawn_cell + Vector2i(3, 8)))
	var drone: Drone = hub.drones[0]
	var got := []
	world.goal_event.connect(func(e: String, n: int) -> void:
		if e == "drone_delivery":
			got.append([e, n]))
	drone.cargo_id = "iron_plate"
	drone.cargo = 5
	drone.dest = crate
	drone._delivery = {"source": crate, "dest": crate, "item": "iron_plate", "count": 5}
	drone.global_position = crate.global_position + Vector2(0, -30)
	drone._deliver(0.1)
	check(got.is_empty(), "stock hauled out of a crate does not count as delivered")
	drone.cargo_id = "iron_plate"
	drone.cargo = 5
	drone.dest = crate
	drone._delivery = {"source": smelter, "dest": crate, "item": "iron_plate", "count": 5}
	drone.global_position = crate.global_position + Vector2(0, -30)
	drone._deliver(0.1)
	check(not got.is_empty() and got[0][1] == 5, "fresh output hauled from a machine does")
	GameClock.elapsed = 0.0
	main.queue_free()
	await get_tree().process_frame
