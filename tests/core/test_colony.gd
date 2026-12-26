extends "res://tests/test_base.gd"
## Settlers arriving and home upgrades.


func run() -> bool:
	await _test_colony()
	await _test_home_upgrades()
	return true


## Issue #176: habitat -> cottage -> lodge in place, furniture, the Raise a Lodge goal and old saves.
func _test_home_upgrades() -> void:
	print("Home upgrades")
	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var inv := p.inventory
	world.note_item("frame")
	check(Buildings.upgrade_of("habitat") == {"to": "cottage", "cost": {"glass": 6, "iron_plate": 10}}, "a habitat upgrades to a cottage for 6 glass and 10 iron plate")
	check(Buildings.upgrade_of("cottage") == {"to": "lodge", "cost": {"frame": 6, "circuit": 4}} and Buildings.upgrade_of("lodge").is_empty(), "a cottage upgrades to a lodge for 6 frames and 4 circuits, the last tier")
	check(Buildings.def("habitat").beds == 2 and Buildings.def("cottage").beds == 3 and Buildings.def("lodge").beds == 4 and Buildings.def("lodge").furniture_slots == 1, "2, 3 and 4 beds, one furniture slot in the lodge")
	check(Buildings.size_of("cottage", 0) == Vector2i(2, 2) and Buildings.size_of("lodge", 0) == Vector2i(3, 2) and not "cottage" in Buildings.menu_ids() and not "lodge" in Buildings.menu_ids(), "cottage 2x2, lodge 3x2, neither in the build menu")

	var block := _find_block(world, world.gen.spawn_cell + Vector2i(8, 4), 6, 5)
	var hab := world.place_building("habitat", block + Vector2i(1, 1)) as Habitat
	hab.pantry = 7
	var resident := world.colony.spawn_settler(hab)
	inv.clear()
	var offer := hab.upgrade_offer(p)
	check(offer.title == "Upgrade to Cottage" and offer.cost == {"glass": 6, "iron_plate": 10} and offer.blocked == "", "the panel's offer is the cottage (%s)" % offer)
	inv.add("glass", 6)
	check(hab.prev_interact(p) == "Need 10 more Iron plate" and hab.id == "habitat" and inv.count("glass") == 6, "missing items refuse the upgrade, say why and take nothing")
	inv.add("iron_plate", 10)
	var msg := hab.prev_interact(p)
	check(hab.id == "cottage" and msg == "Upgraded to Cottage, 3 beds" and inv.count("glass") == 0 and inv.count("iron_plate") == 0, "Q upgrades to a cottage and consumes the cost (%s)" % msg)
	check(hab.pantry == 7 and hab.residents == [resident] and resident.home == hab and hab.free_beds() == 2, "residents and pantry stay")

	var blocker := world.place_building("crate", hab.cell + Vector2i(2, 1))
	inv.add("frame", 6)
	inv.add("circuit", 4)
	check(hab.upgrade_offer(p).blocked == "Something is already here", "the offer says the bigger footprint is blocked (%s)" % hab.upgrade_offer(p))
	check(hab.prev_interact(p) == "Can't upgrade: Something is already here" and hab.id == "cottage" and inv.count("frame") == 6 and inv.count("circuit") == 4, "a blocked footprint refuses the upgrade and takes nothing")
	world.remove_building(blocker.cell)

	var new_cell := hab.cell + Vector2i(2, 0)
	resident.at_home = false
	resident.global_position = world.center_of(new_cell)
	hab.prev_interact(p)
	check(hab.id == "lodge" and hab.size == Vector2i(3, 2) and world.building_at(new_cell) == hab and hab.global_position == world.center_of(hab.cell) + Vector2(World.TILE, World.TILE / 2.0), "the lodge takes the new column")
	check(world.colony.settlers == [resident] and resident.home == hab and world.building_at(world.cell_of(resident.global_position)) == null, "a settler outdoors on the new column steps aside and is not lost")
	check((main.views.buildings._buildings[hab] as Node3D).scale.x == 1.5 and main.views.buildings._buildings.size() == world.buildings.size(), "one model per building, the lodge one stretched over 3 cells")

	offer = hab.upgrade_offer(p)
	check(hab.comfort() == 0 and offer.title == "Bed upgrade" and offer.cost == {"wood": 6, "glass": 2}, "the free slot offers the bed upgrade (%s)" % offer)
	inv.add("wood", 6)
	inv.add("glass", 2)
	msg = hab.prev_interact(p)
	check(msg == "Bed upgrade placed, +2 comfort" and hab.comfort() == 2 and inv.count("wood") == 0, "the bed upgrade raises comfort by 2 (%s)" % msg)
	check(hab.prev_interact(p) == "" and hab.upgrade_offer(p).is_empty(), "a lodge has one slot")
	check(hab.build_cost() == {"wood": 18, "regolith": 12, "glass": 12, "frame": 8, "iron_plate": 10, "circuit": 4}, "removing it returns every tier and the furniture (%s)" % hab.build_cost())

	var cell := hab.cell
	var data: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	world.restore(data)
	var loaded := world.building_at(cell) as Habitat
	check(loaded.id == "lodge" and loaded.furniture == ["bed_upgrade"] and loaded.comfort() == 2 and loaded.pantry == 7 and loaded.residents.size() == 1, "the lodge and its furniture survive save and load")

	# An old save: a plain habitat without the furniture field
	for bd: Dictionary in data.buildings:
		if bd.id == "lodge":
			bd.id = "habitat"
			bd.erase("furniture")
	world.restore(data)
	var old := world.building_at(cell) as Habitat
	check(old.id == "habitat" and old.beds() == 2 and old.furniture.is_empty() and old.pantry == 7 and old.residents.size() == 1 and world.building_at(cell + Vector2i(2, 0)) == null, "an old save with a plain habitat loads unchanged")

	var tracker: GoalTracker = main.goals
	for g in Goals.GOALS:
		if g.chapter < Goals.row("raise_lodge").chapter:
			tracker.done[g.id] = 1.0
	tracker.refresh()
	check(Goals.row("raise_lodge").title == "Raise a Lodge" and not tracker.is_done("raise_lodge"), "the log has an unfinished Raise a Lodge goal")
	world.upgrade_building(old)
	check(not tracker.is_done("raise_lodge"), "a cottage is not enough")
	world.upgrade_building(old)
	check(tracker.is_done("raise_lodge"), "the first lodge completes Raise a Lodge")
	check(Buildings.counts_as("lodge", "habitat") and not Buildings.counts_as("habitat", "lodge") and tracker._built(["habitat"]) == 1, "a lodge still counts as a habitat for goals")
	main.queue_free()
	await get_tree().process_frame


## Habitats, settlers, tending, needs, the Signal spire and save state.
func _test_colony() -> void:
	print("Habitat")
	var main := await _fresh_run()
	var world: World = main.world
	var pod := world.find_building("crash_pod")
	world.note_item("frame")  # unlocks the habitat
	var spot := _spot_near(world, "habitat", world.gen.spawn_cell + Vector2i(2, 1))
	var hab := world.place_building("habitat", spot) as Habitat
	check(hab != null and hab.cells().size() == 4 and Buildings.category_of("habitat") == "base", "the habitat is a 2x2 base building")
	check(hab.beds() == 2 and hab.free_beds() == 2 and hab.pantry == 0, "a new habitat has 2 free beds and an empty pantry")
	check(not hab.accepts_delivery("iron_plate") and hab.accepts_delivery("biomass"), "the pantry takes biomass only")
	check(hab.deliver("biomass", 25) == 15 and hab.pantry == Habitat.PANTRY_MAX, "the pantry holds at most 10 biomass")
	check(hab.wants().is_empty() and not hab.accepts_delivery("biomass"), "a full pantry wants nothing")
	hab.pantry = 6
	check(hab.wants() == {"biomass": 4} and hab.info_text() == "Habitat: 0/2 beds, 6 biomass", "wants the missing biomass; info text (%s)" % hab.info_text())
	var fake := Player.new()
	fake.inventory = Inventory.new(8)
	fake.inventory.add("biomass", 9)
	check(hab.load_interact(fake) == "Stocked 4 biomass" and fake.inventory.count("biomass") == 5, "the load key loads biomass from the player into the habitat")
	fake.free()
	var hmodel := ModelLoader.instance(Buildings.def("habitat").model)
	var emit_names: Array[String] = []
	for mi in ModelLoader.mesh_instances(hmodel):
		for i in mi.mesh.get_surface_count():
			emit_names.append(mi.mesh.surface_get_material(i).resource_name)
	check("emit_window" in emit_names and hmodel.find_child("lamp_porch", true, false) != null, "the habitat model has lit windows and a porch lamp")
	hmodel.free()
	check(hab.emission_scale("emit_window") == Habitat.WINDOW_DIM and hab.emission_scale("emit_other") == 1.0, "windows stay dim with nobody home")

	print("Settlers: arrival, schedule, paths")
	var colony := world.colony
	GameClock.elapsed = 0.0  # 06:57 of day 1
	hab.pantry = 0
	check(colony.arrive().is_empty(), "no arrival with an empty pantry")
	hab.pantry = Colony.ARRIVAL_FOOD
	var full := world.place_building("habitat", _spot_near(world, "habitat", hab.cell + Vector2i(4, 0))) as Habitat
	full.residents = [null, null]
	full.pantry = 10
	check(colony.open_habitat() == hab and full.free_beds() == 0, "a habitat with no free bed is skipped")
	full.residents.clear()
	world.remove_building(full.cell)
	hab.pantry = 0
	check(colony.open_habitat() == null, "no arrival without food")
	hab.pantry = Colony.ARRIVAL_FOOD
	check(colony.open_habitat() == hab, "a free bed and 3 biomass make a habitat open")
	GameClock.elapsed = GameClock.DAY_LENGTH * (7.0 / 24.0 - GameClock.START_TIME) + 1.0  # 07:00 of day 1
	await get_tree().process_frame
	check(colony.visitor == null and colony.settlers.is_empty(), "nobody arrives on day 1")
	GameClock.elapsed += GameClock.DAY_LENGTH  # 07:00 of day 2
	await get_tree().process_frame
	check(colony.visitor != null and colony.settlers.is_empty() and hab.residents.is_empty(), "a visitor arrives at 07:00 of day 2 and waits in the yard")
	check(colony.accept_visitor() and colony.settlers.size() == 1 and hab.residents.size() == 1, "accepting gives the visitor a bed")
	var st: Settler = colony.settlers[0]
	st.traits.clear()  # these older checks are about the base rules, not trait bonuses
	check(Characters.SETTLER_NAMES.has(st.settler_name) and st.is_in_group("settlers") and st.collision_layer == Settler.LAYER_SETTLER and st.collision_mask == 0, "the settler has a name and its own collision layer")
	check(st.suit_color == Characters.SETTLER_TINTS[0].suit, "the settler has a tint from the palette")
	await get_tree().process_frame
	check(colony.settlers.size() == 1, "max one arrival per day")
	check(main.views._settlers.has(st) and (main.views._settlers[st].model as Node3D).get_child_count() > 0, "the stop-gap views draw the settler with the colonist model")
	# Daytime: outside, wandering near home.
	for i in 40:
		st.step(1.0)
	check(not st.at_home and st.global_position.distance_to(hab.global_position) < World.TILE * 12, "by day the settler is outside near home")
	# Evening: walks home and sleeps.
	GameClock.elapsed = GameClock.DAY_LENGTH * (20.0 / 24.0 - GameClock.START_TIME)
	for i in 200:
		st.step(0.5)
	check(st.at_home, "at 20:00 the settler is home")
	main.views._sync_settlers(0.016)
	check(not (main.views._settlers[st].model as Node3D).visible, "a sleeping settler is hidden")
	hab.emission_scale("emit_window")
	GameClock.elapsed = GameClock.DAY_LENGTH * (21.0 / 24.0 - GameClock.START_TIME)
	check(hab.someone_home() and hab.emission_scale("emit_window") == Habitat.WINDOW_LIT, "the windows glow at night with a resident home")
	# Paths avoid water: a path between two land cells never crosses a water cell.
	var from := hab.door_cell()
	var shore_goal := Vector2i(-1, -1)
	for r in range(6, 20):
		for dx in range(-r, r + 1):
			var c := from + Vector2i(dx, -r)
			if colony.is_open(c) and world.gen.in_bounds(c) and colony.find_path(hab.cell, from, c).size() > 0:
				shore_goal = c
		if shore_goal.x >= 0:
			break
	var path := colony.find_path(hab.cell, from, shore_goal)
	var dry := not path.is_empty() and path[0] == from and path[-1] == shore_goal
	for c in path:
		dry = dry and not world.gen.is_water(c) and world.building_at(c) == null and not world.gen.deposits.has(c)
	check(dry, "a settler path avoids water, buildings and deposits (%d cells)" % path.size())
	var wet := Vector2i(1, 1)
	check(colony.find_path(hab.cell, from, wet).is_empty(), "no path to a cell outside the window or in the water")
	var blocked := colony.grid_version
	world.place_building("crate", from + Vector2i(0, 3))
	check(colony.grid_version > blocked, "placing a building rebuilds the path grids")

	print("Technician job")
	GameClock.elapsed = GameClock.DAY_LENGTH * (10.0 / 24.0 - GameClock.START_TIME)  # 10:00
	st.step(0.0)
	var sm1 := world.place_building("smelter", _spot_near(world, "smelter", hab.cell + Vector2i(4, -2))) as Machine
	var sm2 := world.place_building("smelter", _spot_near(world, "smelter", hab.cell + Vector2i(4, 3))) as Machine
	var far_sm := world.place_building("smelter", _find_block(world, hab.cell + Vector2i(30, 0), 1, 1)) as Machine
	st.job = null
	st.step(1.0)
	check(st.job == sm1 or st.job == sm2, "a settler picks the nearest powered machine in range (%s)" % st.job)
	check(st.job != far_sm and not far_sm.tended_by, "a machine out of WORK_RANGE is ignored")
	hab.pantry = 10
	var st2 := colony.spawn_settler(hab)
	st2.step(1.0)
	st2.step(1.0)
	check(st2.job != null and st2.job != st.job and st2.job.tended_by == st2, "two settlers never pick the same machine")
	var tended := st.job
	for i in 80:
		st.step(0.5)
	check(st.is_tending(tended) and tended.tended_by == st, "the settler walks to the machine and stands next to it")
	check(is_equal_approx(tended.tend_mult(), Building.TEND_BONUS * Mood.work_speed(st)) and tended.info_text().contains("Tended by " + st.settler_name), "a tended machine is 25%% faster and says who tends it (%s)" % tended.info_text())
	var plain := world.place_building("smelter", _find_block(world, hab.cell + Vector2i(-25, 5), 1, 1)) as Machine
	for m in [tended as Machine, plain]:
		m.set_recipe("iron_plate")
		m.inputs["iron_ore"] = 10
	world.power.ratio = 1.0
	(tended as Machine)._tick(2.5)
	plain._tick(2.5)
	check((tended as Machine).made == 1 and plain.made == 0, "a tended smelter finishes a 3 s batch in 2.5 s, an untended one does not")
	GameClock.elapsed = GameClock.DAY_LENGTH * (19.5 / 24.0 - GameClock.START_TIME)  # 19:30
	for i in 20:
		st.step(0.5)
	check(tended.tend_mult() == 1.0 and tended.tended_by == null and st.job == null, "at 19:00 tending stops")
	GameClock.elapsed = GameClock.DAY_LENGTH * (10.0 / 24.0 - GameClock.START_TIME)
	st.job = null
	world.remove_building(plain.cell)
	world.remove_building(sm1.cell)
	world.remove_building(sm2.cell)
	st.step(0.5)
	check(st.job == null or st.job.world != null, "a removed machine is dropped")

	print("Settler needs")
	hab.pantry = 5
	st.hungry = false
	st2.hungry = false
	hab.eat()
	check(hab.pantry == 3 and not st.hungry and not st2.hungry, "the evening meal takes 1 biomass per resident (%d left)" % hab.pantry)
	hab.pantry = 1
	hab.eat()
	check(hab.pantry == 0 and (st.hungry != st2.hungry), "with 1 biomass left only one resident eats")
	hab.eat()
	check(st.hungry and st2.hungry and hab.need_tag() == "Hungry" and st.need_tag() == "Hungry", "an empty pantry leaves both hungry, with a tag")
	GameClock.elapsed = GameClock.DAY_LENGTH * (10.0 / 24.0 - GameClock.START_TIME)
	var tend2 := world.place_building("smelter", _spot_near(world, "smelter", hab.cell + Vector2i(4, -2))) as Machine
	st.job = null
	for i in 10:
		st.step(1.0)
	check(st.at_home and st.job == null and tend2.tended_by == null, "a hungry settler stays home and does not tend")
	check(st.status_text().contains("Hungry"), "using a hungry settler shows Hungry (%s)" % st.status_text())
	hab.pantry = 4
	GameClock.elapsed = GameClock.DAY_LENGTH * (19.5 / 24.0 - GameClock.START_TIME) + GameClock.DAY_LENGTH
	await get_tree().process_frame  # the evening meal runs on its own
	check(not st.hungry and not st2.hungry and hab.pantry == 2, "refilled, they eat at 19:00 and are fed again")
	GameClock.elapsed = GameClock.DAY_LENGTH * (10.0 / 24.0 - GameClock.START_TIME) + 2 * GameClock.DAY_LENGTH
	for i in 10:
		st.step(1.0)
	check(not st.at_home and st.job != null, "fed again, the settler works the next day")
	# No air rule: a habitat far from the pod works the same
	var far3 := world.place_building("habitat", _find_block(world, world.gen.spawn_cell + Vector2i(14, 8), 2, 2)) as Habitat
	far3.pantry = 10
	var lone := colony.spawn_settler(far3)
	check(far3.need_tag() == "" and lone.need_tag() == "" and lone.can_work() and lone.status_text().ends_with("fed"), "a habitat far from the pod has no air need (%s)" % lone.status_text())

	print("Signal spire")
	world.note_item("circuit")
	var sp_spot := _spot_near(world, "signal_spire", world.gen.spawn_cell + Vector2i(-8, -6))
	check(Buildings.size_of("signal_spire", 0) == Vector2i(3, 3) and sp_spot.x >= 0, "the spire is a 3x3 colony building with a free spot")
	var spire := world.place_building("signal_spire", sp_spot) as SignalSpire
	check(world.placement_error("signal_spire", _spot_near(world, "crate", sp_spot + Vector2i(6, 0))) == "Only one spire", "a second spire is refused")
	check(spire.wants() == SignalSpire.NEEDS and spire.power_use() == 0.0 and not spire.is_charging(), "a new spire wants every part and draws no power")
	check(spire.accepts_delivery("frame") and not spire.accepts_delivery("iron_plate"), "it accepts spire parts only")
	check(spire.deliver("frame", 12) == 2 and not spire.wants().has("frame"), "frames fill up to 10 and the rest comes back")
	for item: String in SignalSpire.NEEDS:
		spire.deliver(item, 99)
	check(spire.is_full() and spire.wants().is_empty() and spire.is_charging() and spire.power_use() == SignalSpire.CHARGE_POWER, "full delivery starts charging at 20 power")
	spire._tick(10.0)
	world.power.ratio = 0.5
	var half := spire.charge
	spire._tick(10.0)
	check(is_equal_approx(spire.charge - half, 5.0), "charging scales with the power ratio")
	world.power.ratio = 1.0
	spire._tick(2.0 * GameClock.DAY_LENGTH)
	check(spire.signal_sent and world.colony.signal_sent and spire.info_text() == "Signal spire: signal sent", "charging for two days sends the signal")
	check(spire.power_use() == 0.0 and spire.emission_scale("emit_lens") == SignalSpire.LENS_FULL and spire.spin_speed("anim_ring") == SignalSpire.RING_SPIN_DONE, "the lens stays lit and the ring turns slowly")
	check(not spire.is_charging() and spire.info_text().contains("sent"), "play continues after the signal")
	for b: Building in world.buildings.values():
		if b is Habitat:
			b.residents.clear()
			b.pantry = 10
	for s in colony.settlers.duplicate():
		colony.remove_settler(s)
	if colony.visitor != null:
		colony.remove_settler(colony.visitor)
	colony._next_arrival_day = 0
	check(colony.arrive().size() == 1 and colony.accept_visitor(), "after the signal a settler can arrive every day")
	await get_tree().process_frame
	check(main.hud._big_label.text == SignalSpire.MESSAGE and main.hud._big_time > 0.0, "the HUD shows the big Signal sent message")

	print("Drones feed the colony")
	hab.pantry = 0
	var hub: DroneHub = world.place_building("drone_hub", _spot_near(world, "drone_hub", hab.cell + Vector2i(-3, 0)))
	var stock := world.place_building("crate", _spot_near(world, "crate", hab.cell + Vector2i(-2, 3)))
	stock.storage.add("biomass", 20)
	GameClock.elapsed = GameClock.DAY_LENGTH * (10.0 / 24.0 - GameClock.START_TIME)
	GameClock.set_speed_index(1)
	for i in 60 * 60:
		await get_tree().process_frame
		if hab.pantry > 0:
			break
	GameClock.set_speed_index(0)
	check(hab.pantry > 0, "drones fill the habitat pantry with biomass from a crate (%d)" % hab.pantry)
	main.queue_free()
	await get_tree().process_frame
