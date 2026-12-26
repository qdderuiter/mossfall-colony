extends "res://tests/test_base.gd"
## The Signal spire from its broken state on (#854) and play after it. What a co-op client sees of it is in the
## building_stream area.

const HALF_FILLED := {"frame": 10, "circuit": 4}  # 14 of the 33 parts


func run() -> bool:
	await _test_spire_from_the_start()
	await _test_spire_base_repair()
	await _test_spire_hud_line()
	await _test_spire_looks()
	await _test_spire_charges_and_sends()
	await _test_spire_save_load()
	await _test_spire_old_saves()
	await _test_after_spire()
	return true


func _test_spire_from_the_start() -> void:
	print("Broken spire from the start (#854)")
	var main := await _fresh_run()
	var spire := _spire(main)
	var pod: Building = main.world.find_building("crash_pod")
	var middle := spire.cell + Vector2i.ONE  # of its 3x3 cells
	var cells_off := (middle - pod.cell).abs()
	check(not spire.repaired and spire.parts_done() == 0 and maxi(cells_off.x, cells_off.y) == SignalSpire.NEAREST_RING,
		"a new run starts with a broken spire near the crash pod (%d, %d cells off)" % [cells_off.x, cells_off.y])
	main.world.power.legacy_shared_grid = false  # test runs share one grid unless they say so
	main.world.power.rebuild(main.world.buildings.values())
	var asked := spire.link_text()
	var broken_sign := spire.bottleneck_sign()
	spire.repaired = true
	check(asked == "" and spire.link_text() == Building.NO_LINK_TEXT, "it asks for a power link only once its base is repaired")
	check(broken_sign == "" and spire.bottleneck_sign() == "frame", "bottleneck view flags missing parts only once its base is repaired")
	await _leave(main)


## The step that used to build the spire repairs its base, for the same price.
func _test_spire_base_repair() -> void:
	print("Repairing the spire's base (#854)")
	var main := await _fresh_run()
	var spire := _spire(main)
	var p: Player = main.get_node("Logic/Objects/Player1")
	var goal := Goals.row("build_spire")
	p.inventory = Inventory.new(8)
	p.inventory.add("frame", 1)
	var refused := spire.interact(p)
	check(refused.ends_with("to repair the spire's base") and not spire.repaired and spire.wants().is_empty() and p.inventory.count("frame") == 1
		and main.goals.progress_of(goal) == 0, "without the materials the base stays broken and takes no parts (\"%s\")" % refused)
	var cost := Buildings.price(Buildings.cost_of(SignalSpire.ID))
	p.inventory = Inventory.new(8)
	for item: String in cost:
		p.inventory.add(item, cost[item])
	spire.interact(p)
	check(spire.repaired and cost.keys().all(func(item: String) -> bool: return p.inventory.count(item) == 0) and spire.wants() == SignalSpire.NEEDS
		and main.goals.progress_of(goal) == 1, "the build cost repairs it, which ticks the goal, and then it asks for all its parts")
	await _leave(main)


func _test_spire_hud_line() -> void:
	print("Spire progress on the HUD (#854)")
	var main := await _fresh_run()
	var world: World = main.world
	var spire := _spire(main)
	var overlay: GoalOverlay = main.hud.goal_overlay
	check(overlay.spire_text() == "Signal: 0/33 parts" and overlay.is_visible_in_tree(), "the HUD starts at \"%s\"" % overlay.spire_text())

	spire.repaired = true
	var p: Player = main.get_node("Logic/Objects/Player1")
	p.inventory = Inventory.new(8)
	p.inventory.add("frame", 2)
	spire.interact(p)
	check(overlay.spire_text() == "Signal: 2/33 parts" and p.inventory.count("frame") == 0, "2 frames by hand: \"%s\"" % overlay.spire_text())

	var hub := world.place_building("drone_hub", _spot_near(world, "drone_hub", spire.cell + Vector2i(6, 6))) as DroneHub
	var drone: Drone = hub.drones[0]
	drone.cargo_id = "circuit"
	drone.cargo = 3
	drone.dest = hub.find_destination("circuit", spire.global_position)
	drone.global_position = spire.global_position + Vector2(0, -30)  # where it hovers to unload
	drone._deliver(0.1)
	check(overlay.spire_text() == "Signal: 5/33 parts" and drone.cargo == 0, "3 circuits by drone: \"%s\"" % overlay.spire_text())
	await _leave(main)


func _test_spire_looks() -> void:
	print("Spire looks (#854)")
	var main := await _fresh_run()
	var spire := _spire(main)
	var model: Node3D = main.views.buildings._buildings[spire]
	var broken := _shown_pieces(model)
	spire.repaired = true
	spire.parts_changed.emit()
	var looks: Array[Array] = [_shown_pieces(model)]
	for item: String in SignalSpire.NEEDS:
		for i: int in SignalSpire.NEEDS[item]:
			spire.deliver(item, 1)
			looks.append(_shown_pieces(model))
	var grows := range(1, looks.size()).all(func(i: int) -> bool: return looks[i].size() > looks[i - 1].size())
	check(not broken.is_empty() and broken != looks[0] and looks.size() == 34 and grows,
		"the spire looks broken at first, whole at the base once repaired, and bigger with each of the 33 parts (%d to %d pieces)"
		% [looks[0].size(), looks[-1].size()])
	await _leave(main)


func _test_spire_charges_and_sends() -> void:
	print("Spire charging and sending (#854)")
	var main := await _fresh_run()
	var world: World = main.world
	var spire := _spire(main)
	spire.from_save({"delivered": SignalSpire.NEEDS})
	spire.delivered["frame"] -= 1
	spire._tick(1.0)
	check(spire.power_use() == 0.0 and spire.charge == 0.0, "with a part missing it draws no power and does not charge")
	spire.deliver("frame", 1)
	check(spire.power_use() == SignalSpire.CHARGE_POWER, "with all parts in it draws %d power" % roundi(spire.power_use()))
	world.power.ratio = 1.0
	var half_time := spire.charge_seconds() / 2.0 / spire.charge_speed()  # spare power speeds it up
	spire._tick(half_time)
	var half: String = main.hud.goal_overlay.spire_text()
	spire._tick(half_time)
	check(half == "Signal: 33/33 parts, charging 50%" and spire.signal_sent and world.colony.signal_sent and main.hud.goal_overlay.spire_text() == "",
		"a full charge sends the signal (halfway: \"%s\")" % half)
	await _leave(main)


func _test_spire_save_load() -> void:
	print("Spire save and load (#854)")
	var main := await _fresh_run()
	var fresh: Dictionary = main.save_data()
	var spire := _spire(main)
	spire.repaired = true
	for item: String in HALF_FILLED:
		spire.deliver(item, HALF_FILLED[item])
	var cell := spire.cell
	var filled: Dictionary = main.save_data()
	await _leave(main)

	main = await _loaded_run(fresh)
	check(not _spire(main).repaired and _spire(main).cell == cell, "a broken spire is still broken after loading")
	await _leave(main)
	main = await _loaded_run(filled)
	spire = _spire(main)
	check(spire.repaired and spire.delivered == HALF_FILLED and spire.cell == cell and main.hud.goal_overlay.spire_text() == "Signal: 14/33 parts",
		"14 parts are still in after loading (\"%s\")" % main.hud.goal_overlay.spire_text())
	await _leave(main)


## Saves from before #854: their spire record has no `repaired`, or there is no spire at all.
func _test_spire_old_saves() -> void:
	print("Spire in old saves (#854)")
	var main := await _fresh_run()
	var data: Dictionary = main.save_data()
	var count: int = main.world.buildings.size()
	await _leave(main)

	main = await _loaded_run(_with_spire(data, {}))
	var spire := _spire(main)
	check(spire != null and not spire.repaired and main.world.buildings.size() == count and main.hud.goal_overlay.spire_text() == "Signal: 0/33 parts",
		"a save with no spire gets the broken one")
	await _leave(main)

	main = await _loaded_run(_with_spire(data, {"delivered": HALF_FILLED, "charge": 0.0, "signal_sent": false}))
	spire = _spire(main)
	check(spire.repaired and spire.delivered == HALF_FILLED and main.hud.goal_overlay.spire_text() == "Signal: 14/33 parts",
		"a half-filled spire keeps its 14 parts")
	await _leave(main)

	var sent := {"delivered": SignalSpire.NEEDS, "charge": SignalSpire.CHARGE_DAYS * GameClock.DAY_LENGTH, "signal_sent": true}
	var sent_data := _with_spire(data, sent)
	sent_data.world.colony.signal_sent = true
	main = await _loaded_run(sent_data)
	spire = _spire(main)
	check(spire.signal_sent and spire.is_full() and main.world.colony.signal_sent and main.hud.goal_overlay.spire_text() == "",
		"a sent signal is still sent")
	await _leave(main)

	var demolished := _with_spire(data, {})
	demolished.world.colony.signal_sent = true
	main = await _loaded_run(demolished)
	spire = _spire(main)
	check(spire != null and spire.repaired and spire.is_full() and spire.signal_sent and main.hud.goal_overlay.spire_text() == "",
		"a sent signal whose spire was demolished loads with a sent spire (\"%s\")" % main.hud.goal_overlay.spire_text())
	await _leave(main)


## `data` as an older version wrote it: its spire holds only `fields`, or is missing when there are none.
func _with_spire(data: Dictionary, fields: Dictionary) -> Dictionary:
	var old := data.duplicate(true)
	var records: Array = old.world.buildings
	var record: Dictionary = records.filter(func(b: Dictionary) -> bool: return b.id == SignalSpire.ID)[0]
	records.erase(record)
	if not fields.is_empty():
		records.append({"id": record.id, "cell": record.cell, "rot": record.rot}.merged(fields))
	return old


func _spire(main: Node) -> SignalSpire:
	return main.world.find_building(SignalSpire.ID) as SignalSpire


## A run that continues from `data`, which goes through JSON like a save file.
func _loaded_run(data: Dictionary) -> Node:
	GameSession.pending_load = JSON.parse_string(JSON.stringify(data))
	return await _fresh_run()


func _leave(main: Node) -> void:
	main.queue_free()
	await get_tree().process_frame


## The meshes of `model` that show.
func _shown_pieces(model: Node3D) -> Array:
	return ModelLoader.mesh_instances(model).filter(func(mesh: MeshInstance3D) -> bool: return mesh.is_visible_in_tree())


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
