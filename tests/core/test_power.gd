extends "res://tests/test_base.gd"
## Power poles and networks.


func run() -> bool:
	await _test_power_poles()
	await _test_one_tile_reach()
	await _test_producer_reach()
	await _test_sums_count_every_building()
	await _test_networks_follow_connects()
	await _test_spare_power_charges_spire()
	return true


const POD_POWER := 6.0  # what the crash pod makes
const BOOST_STEP := 10.0  # game seconds the spire is ticked
const POLE_PROBE_SEEDS := 20  # maps checked for the early goals without a pole
const POD_ROOM := 5  # cells around the pod where the first machines go
const POD_ROOM_MIN := 12  # free cells the early machines need there
const SCATTER_IDS: Array[String] = ["power_pole", "power_pole", "cable", "cable", "smelter", "solar", "battery", "silo"]
const SCATTER_SEED := 7
const SCATTER_TRIES := 220
const SCATTER_REACH := 30  # cells round the pod
const SCATTER_MIN_NETS := 10  # fewer would test little


## Power poles: networks by touching, pole reach and link, the pod as a free hub, separate networks, saves.
func _test_power_poles() -> void:
	print("Power poles and networks")
	PowerGrid.new_world_legacy = false
	var main := await _fresh_run()
	PowerGrid.new_world_legacy = true
	var world: World = main.world
	var grid := world.power
	check(not grid.legacy_shared_grid, "a new run starts with networks, not the shared grid")
	for item: String in Items.ITEMS:
		world.note_item(item)
	GameClock.elapsed = GameClock.DAY_LENGTH * (0.5 - GameClock.START_TIME)  # noon
	var pole_def := Buildings.def("power_pole")
	check(Buildings.category_of("power_pole") == "power" and pole_def.cost == {"iron_plate": 1, "copper_wire": 2} and Buildings.power_link_of("power_pole") == 6 and Buildings.power_reach_of("power_pole") == 3, "the power pole is a cheap power building that links 6 and reaches 3")
	check(Buildings.is_listed("power_pole", world.seen_items) and ResourceLoader.exists(pole_def.model), "the pole is in the build menu and has a model")
	# A pod, a solar panel and a smelter near it run with no pole at all (rule 2).
	var pod := world.find_building("crash_pod")
	var solar := world.place_building("solar", _spot_near(world, "solar", pod.cell + Vector2i(3, 0)))
	var smelter := world.place_building("smelter", _spot_near(world, "smelter", pod.cell + Vector2i(0, 3))) as Machine
	smelter.set_recipe("iron_plate")
	smelter.inputs["iron_ore"] = 1
	smelter._tick(1.0)
	check(PowerGrid.cell_distance(pod, smelter) <= 6 and smelter.power_ratio() > 0.0 and smelter.progress > 0.0 and smelter.link_text() == "", "pod + solar + smelter start work with zero poles")
	check(grid.net_of(solar) == grid.net_of(smelter), "the pod's reach joins the solar panel and the smelter into one network")
	var block := _open_block(world, POLE_BLOCK, 8)
	check(block.x >= 0, "found open ground for the pole tests")
	if block.x < 0:
		main.queue_free()
		return
	var at := func(x: int, y: int) -> Vector2i: return block + Vector2i(x, y)
	var pole := world.place_building("power_pole", at.call(3, 4))
	var hubs: Array[Building] = []
	for x in [4, 5, 6, 2, 1, 0]:
		hubs.append(world.place_building("drone_hub", at.call(x, 4)))
	var sun := world.place_building("solar", at.call(3, 5))  # touches the pole
	var miss := world.place_building("drone_hub", at.call(3, 8))  # 4 cells from the pole
	var pole2 := world.place_building("power_pole", at.call(9, 0))  # 6 cells from the first pole
	var near2 := world.place_building("drone_hub", at.call(10, 0))
	var pole3 := world.place_building("power_pole", at.call(16, 0))  # 7 cells from pole 2
	var far3 := world.place_building("drone_hub", at.call(17, 0))
	var sun_b := world.place_building("solar", at.call(18, 8))  # a row of touching buildings, no pole
	var bat_b := world.place_building("battery", at.call(19, 8))
	var hub_b := world.place_building("drone_hub", at.call(20, 8))
	grid.update(world.buildings.values(), 0.0)
	check(grid.net_of(hubs[2]) == grid.net_of(pole) and grid.net_of(hubs[5]) == grid.net_of(pole), "buildings within 3 cells of a pole join its network (rule 1)")
	check(grid.net_of(miss) != grid.net_of(pole) and miss.power_ratio() == 0.0, "a building 4 cells from the pole is a one-cell miss")
	check(grid.net_of(pole2) == grid.net_of(pole) and grid.net_of(near2) == grid.net_of(pole), "poles within 6 cells link, and pass the network on")
	check(grid.net_of(pole3) != grid.net_of(pole2) and far3.power_ratio() == 0.0, "a pole 7 cells away does not link")
	check(grid.net_of(sun) == grid.net_of(pole), "a building touching a pole shares its network")
	check(grid.net_of(sun_b) == grid.net_of(bat_b) and grid.net_of(bat_b) == grid.net_of(hub_b) and hub_b.power_ratio() == 1.0, "a solar row, a battery and a consumer that touch run with no pole")
	# Separate networks run apart.
	check(sun.power_output() > 0.0 and grid.net_of(pole).demand > grid.net_of(pole).supply, "network A is short of power")
	check(hubs[0].power_ratio() < 1.0 and hubs[0].power_ratio() > 0.0 and hub_b.power_ratio() == 1.0, "network A is starved while network B stays at 1.0")
	var b_stored: float = bat_b.get("charge")
	grid.update(world.buildings.values(), 5.0)
	check(float(bat_b.get("charge")) > b_stored and not is_equal_approx(grid.net_of(pole).stored, grid.net_of(bat_b).stored), "each network keeps its own battery")
	# Unlinked consumers.
	var demand_before := grid.demand
	check(far3.power_ratio() == 0.0 and far3.link_text() == "No power link" and far3.status_text() == "" and grid.unlinked >= 1, "a consumer with no link has ratio 0 and says No power link")
	grid.update(world.buildings.values(), 1.0)
	check(is_equal_approx(grid.demand, demand_before) and "unlinked" in grid.summary(), "an unlinked consumer takes nothing from any network and the summary counts it")
	check("Power" in grid.summary(hubs[0]) and grid.summary(hubs[0]) != grid.summary(hub_b), "the summary can show the network under the cursor")
	# Removing the only pole splits the network the same frame; rebuilding merges it again.
	var hub_net := grid.net_of(hubs[0])
	world.remove_building(pole.cell)
	check(grid.net_of(hubs[0]) != grid.net_of(near2) and near2.power_ratio() == 0.0 and near2.link_text() == "No power link", "removing the only pole splits the network on the same frame")
	var again := world.place_building("power_pole", at.call(3, 4))
	check(grid.net_of(hubs[0]) == grid.net_of(near2) and hubs[0].power_ratio() > 0.0 and again != null and hub_net != null, "rebuilding the pole merges it again")
	# The ghost: link lines, the reach ring and the hint.
	var ghost: BuildGhost = main.find_children("*", "BuildGhost", true, false)[0]
	var preview := grid.preview("drone_hub", at.call(12, 4), 0)
	check(preview.hint == PowerGrid.NO_POWER_HINT and preview.links.is_empty(), "a powered building out of reach says what is missing")
	preview = grid.preview("drone_hub", at.call(5, 6), 0)
	check(preview.hint == "" and preview.links.size() > 0, "a powered building in reach has no hint and shows its links")
	check(grid.preview("crate", at.call(12, 4), 0).hint == "", "a building that needs no power has no hint")
	ghost._rebuild("power_pole")
	ghost._centre_px = world.center_of(at.call(12, 4))
	ghost._update_links("power_pole", at.call(12, 4), 0)
	var drawn := ghost._links.filter(func(l: MeshInstance3D) -> bool: return l.visible)
	check(ghost._rings.size() == 4 and drawn.size() > 0, "the pole ghost draws its reach ring and link lines (%d)" % drawn.size())
	ghost._rebuild("drone_hub")
	ghost._update_links("drone_hub", at.call(12, 14), 0)
	check(ghost.link_hint() == PowerGrid.NO_POWER_HINT, "the ghost hint asks for power or a cable")
	# Saves.
	for b: Building in world.buildings.values():
		if b.battery_capacity() > 0.0:
			b.set("charge", 123.0)
	var text := JSON.stringify(world.snapshot())
	var parsed = JSON.parse_string(text)
	world.restore(parsed)
	check(JSON.stringify(world.snapshot()) == text, "the save round trip keeps every building and charge")
	check(not grid.legacy_shared_grid and grid.net_of(world.building_at(at.call(0, 4))) == grid.net_of(world.building_at(at.call(10, 0))) and world.building_at(at.call(3, 8)).power_ratio() == 0.0, "the networks are rebuilt after a load")
	var old: Dictionary = parsed.duplicate(true)
	old.version = 4
	old.erase("legacy_shared_grid")
	var kept: Array = []
	for bd: Dictionary in old.buildings:
		if bd.id != "power_pole":
			kept.append(bd)
	old.buildings = kept
	world.restore(old)
	grid.update(world.buildings.values(), 0.0)
	var lone := world.building_at(at.call(3, 8))
	check(grid.legacy_shared_grid and lone.power_ratio() > 0.0 and lone.link_text() == "", "an old save loads with legacy_shared_grid and its machines still run")
	world.place_building("power_pole", at.call(12, 4))
	check(not grid.legacy_shared_grid and lone.power_ratio() == 0.0, "placing the first pole clears legacy_shared_grid")
	main.queue_free()
	await get_tree().process_frame
	# Balance: the first goals (smelter, hub, crate, and a drill beside the pod) stay doable without a pole.
	var thin := 0
	var nearest := 0
	for seed_value in POLE_PROBE_SEEDS:
		var gen := WorldGen.new()
		gen.generate(seed_value)
		var free := 0
		for dy in range(-POD_ROOM, POD_ROOM + 1):
			for dx in range(-POD_ROOM, POD_ROOM + 1):
				var c := gen.spawn_cell + Vector2i(dx, dy)
				if gen.in_bounds(c) and gen.is_walkable(c) and not gen.deposits.has(c):
					free += 1
		if free < POD_ROOM_MIN:
			thin += 1
		var best := 1 << 20
		for c: Vector2i in gen.deposits:
			if gen.deposits[c].type == "iron":
				best = mini(best, maxi(absi(c.x - gen.spawn_cell.x), absi(c.y - gen.spawn_cell.y)))
		nearest = maxi(nearest, best)
	check(thin == 0, "every one of %d maps has room for a smelter, hub and crate within the pod's reach (farthest iron deposit %d cells)" % [POLE_PROBE_SEEDS, nearest])


## #731: a one-tile gap joins by itself, a new run has cables, and the warning says what to do.
func _test_one_tile_reach() -> void:
	print("Power across a one-tile gap")
	PowerGrid.new_world_legacy = false
	var main := await _fresh_run()
	PowerGrid.new_world_legacy = true
	var world: World = main.world
	var player: Player = get_tree().get_nodes_in_group("players")[0]
	for item: String in Items.ITEMS:
		world.note_item(item)
	var block := _open_block(world, POLE_BLOCK, 8)
	check(block.x >= 0, "found open ground for the gap test")
	if block.x < 0:
		main.queue_free()
		return
	var at := func(x: int, y: int) -> Vector2i: return block + Vector2i(x, y)
	var first := world.place_building("drone_hub", at.call(2, 2))
	var one_gap := world.place_building("drone_hub", at.call(4, 2))
	var diagonal := world.place_building("drone_hub", at.call(6, 4))
	var two_gap := world.place_building("drone_hub", at.call(9, 4))
	var grid := world.power
	check(grid.net_of(first) == grid.net_of(one_gap) and grid.net_of(one_gap) == grid.net_of(diagonal) and grid.net_of(diagonal) != grid.net_of(two_gap),
		"one empty tile joins, also diagonally, and two do not")
	check(Buildings.is_listed("cable", {}) and player.inventory.count("cable") == 20 and Recipes.RECIPES["cable"]["in"] == {"wood": 1} and Recipes.RECIPES["cable"]["out"] == {"cable": 4},
		"a new run starts with 20 cables, and 1 wood still makes 4")
	check(grid.preview("drone_hub", at.call(12, 12), 0).hint == "No power: place it next to a powered structure, or run a cable",
		"a structure with nothing to connect to says what to do")
	main.queue_free()
	await get_tree().process_frame


## #608: solar panels and wind turbines are only placed where they join a network.
func _test_producer_reach() -> void:
	print("Producers only within reach")
	PowerGrid.new_world_legacy = false
	var main := await _fresh_run()
	PowerGrid.new_world_legacy = true
	var world: World = main.world
	for item: String in Items.ITEMS:
		world.note_item(item)
	var refusal := PowerGrid.NO_POWER_HINT
	var pod := world.find_building("crash_pod")
	# A straight line out from the pod with dry land 6 and 7 cells away.
	var out := Vector2i.ZERO
	for dir: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if not world.gen.is_water(pod.cell + dir * 6) and not world.gen.is_water(pod.cell + dir * 7):
			out = dir
	var block := _open_block(world, POLE_BLOCK, 10)
	check(out != Vector2i.ZERO and block.x >= 0, "found ground beside the pod and far from it")
	if out == Vector2i.ZERO or block.x < 0:
		main.queue_free()
		return
	var pod_edge := pod.cell + out * 6
	var pod_miss := pod.cell + out * 7
	world.gen.deposits.erase(pod_edge)
	world.gen.deposits.erase(pod_miss)
	var at := func(x: int, y: int) -> Vector2i: return block + Vector2i(x, y)
	world.place_building("power_pole", at.call(3, 4))
	world.place_building("crate", at.call(15, 4))  # nothing powers it
	var error := func(id: String, c: Vector2i) -> String: return world.placement_error(id, c)
	var pole_edge: Vector2i = at.call(6, 4)  # 3 cells from the pole
	var pole_miss: Vector2i = at.call(7, 4)  # 4 cells from the pole
	var by_lone: Vector2i = at.call(16, 4)
	var bare_pole: bool = error.call("solar", pole_edge) == ""  # nothing feeds the pole yet
	world.place_building("battery", at.call(2, 4))  # a source on the pole's network
	var crate := world.place_building("crate", pole_edge)
	check(bare_pole and error.call("solar", pod_edge) == "" and error.call("solar", pod_miss) == refusal
		and error.call("solar", at.call(3, 7)) == "" and error.call("solar", at.call(3, 8)) == refusal
		and error.call("solar", pole_miss) == "" and error.call("solar", by_lone) == refusal,
		"solar goes 6 from the pod, 3 from a pole or touching a powered building, not 7, 4 or beside a dead crate, and says why")
	# The rule is the grid's own membership: what is allowed joins the network it was promised.
	var panel := world.place_building("solar", pole_miss)
	check(world.power.net_of(panel) == world.power.net_of(crate) and world.power.is_linked(panel) and not world.power.would_join("solar", by_lone, 0),
		"an allowed panel is on the powered network as soon as it stands")
	check(error.call("wind_turbine", by_lone) == refusal and error.call("wind_turbine", pod_edge) == ""
		and error.call("burner_gen", by_lone) == "" and error.call("battery", by_lone) == "",
		"wind turbines follow the same rule, burner generators and batteries stay free to place")
	var players := get_tree().get_nodes_in_group("players")
	var same_anywhere := not players.is_empty()
	for stand: Vector2i in [at.call(17, 6), pod.cell + Vector2i(1, 1)]:
		for p: Node2D in players:
			p.global_position = world.center_of(stand)
		same_anywhere = same_anywhere and error.call("solar", by_lone) == refusal and error.call("solar", at.call(3, 7)) == ""
	check(same_anywhere, "the shared network decides, wherever a player stands")
	world.place_building("solar", at.call(20, 8))  # far from everything, as an older save may hold
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	world.restore(parsed.duplicate(true))
	var kept: bool = world.building_at(at.call(20, 8)) != null and not world.power.legacy_shared_grid
	var old: Dictionary = parsed.duplicate(true)
	old.version = 4  # from before power networks existed
	old.erase("legacy_shared_grid")
	old.buildings = (old.buildings as Array).filter(func(bd: Dictionary) -> bool: return bd.id != "power_pole")
	world.restore(old)
	check(kept and world.building_at(at.call(20, 8)) != null and world.building_at(at.call(20, 8)).id == "solar"
		and world.placement_error("solar", by_lone, 0, true) == "",
		"saves keep a far solar panel, old and new, and undo may put one back")
	main.queue_free()
	await get_tree().process_frame


## #525: a network asks only the members that can make, draw or store power, so none may be missed.
func _test_sums_count_every_building() -> void:
	print("Power sums count every building")
	var main := await _fresh_run()
	var world: World = main.world
	for item: String in Items.ITEMS:
		world.note_item(item)
	world.note_item(Buildings.SIGNAL_SENT)  # unlocks the trade pad
	GameClock.elapsed = GameClock.DAY_LENGTH * (0.5 - GameClock.START_TIME)  # noon, so solar panels work
	var pod := world.find_building("crash_pod")
	var unplaced: Array[String] = []
	for id: String in Buildings.DEFS:
		if id == Roads.ID or Buildings.is_reward(id):  # a road is no building, and reward decor must be earned first
			continue
		var spot := _spot_near(world, id, pod.cell)
		if spot.x >= 0:
			world.place_building(id, spot)
		elif world.find_building(id) == null:
			unplaced.append(id)
	world.find_building("burner_gen").deliver("coal", 1)
	(world.find_building("signal_spire") as SignalSpire).delivered = SignalSpire.NEEDS.duplicate()  # full: it charges
	(world.find_building("smelter") as Machine).crystal = Items.CRYSTAL_AZURE  # draws less than its definition says
	world.power.legacy_shared_grid = true  # the pole ended it; one network makes every sum count
	world.power.rebuild(world.buildings.values())
	world.power.update(world.buildings.values(), 0.0)
	var made := 0.0
	var used := 0.0
	var held := 0.0
	var consumers := 0
	for b: Building in world.buildings.values():
		made += b.power_output()
		used += b.power_use()
		held += b.battery_capacity()
		consumers += 1 if b.power_use() > 0.0 else 0
	check(unplaced.is_empty(), "every kind of building stands on the map (missing: %s)" % ", ".join(unplaced))
	check(made > 0.0 and is_equal_approx(world.power.supply, made), "supply counts everything that makes power (%.1f of %.1f)" % [world.power.supply, made])
	check(used > 0.0 and is_equal_approx(world.power.demand, used), "demand counts everything that draws power (%.1f of %.1f)" % [world.power.demand, used])
	check(held > 0.0 and is_equal_approx(world.power.capacity, held), "capacity counts every battery (%.0f of %.0f)" % [world.power.capacity, held])
	check(consumers == world.power.net_of(pod).consumers, "every running consumer is counted (%d)" % consumers)
	main.queue_free()
	await get_tree().process_frame


## The networks are found by looking round each building (#525). They must be the ones `connects` gives when it is asked
## about every pair: scattered poles, cables and machines of all sizes make many networks at every distance.
func _test_networks_follow_connects() -> void:
	print("Networks follow connects")
	PowerGrid.new_world_legacy = false
	var main := await _fresh_run()
	PowerGrid.new_world_legacy = true
	var world: World = main.world
	var rng := RandomNumberGenerator.new()
	rng.seed = SCATTER_SEED
	world.power.defer = true
	for _i in SCATTER_TRIES:
		var cell := world.gen.spawn_cell + Vector2i(rng.randi_range(-SCATTER_REACH, SCATTER_REACH), rng.randi_range(-SCATTER_REACH, SCATTER_REACH))
		var id := SCATTER_IDS[rng.randi_range(0, SCATTER_IDS.size() - 1)]
		if world.placement_error(id, cell) == "":
			world.place_building(id, cell)
	world.power.defer = false
	world.power.rebuild(world.buildings.values())
	var left := {}  # buildings no expected network holds yet
	for b: Building in world.buildings.values():
		left[b] = true
	var expected := 0
	var wrong := 0
	while not left.is_empty():
		var first: Building = left.keys()[0]
		left.erase(first)
		var group: Array[Building] = [first]
		for b in group:  # grows while it is walked
			for other: Building in left.keys():
				if PowerGrid.connects(b, other):
					left.erase(other)
					group.append(other)
		expected += 1
		var net := world.power.net_of(first)
		if net.members.size() != group.size() or not group.all(func(b: Building) -> bool: return world.power.net_of(b) == net):
			wrong += 1
	check(expected > SCATTER_MIN_NETS and world.power.nets.size() == expected and wrong == 0,
		"%d scattered buildings form the %d networks `connects` gives (%d wrong)" % [world.buildings.size(), expected, wrong])
	main.queue_free()
	await get_tree().process_frame


## #860: spare power charges the spire up to twice as fast.
func _test_spare_power_charges_spire() -> void:
	print("Spare power charges the spire")
	var main := await _fresh_run()
	var world: World = main.world
	world.note_item("circuit")
	GameClock.elapsed = GameClock.DAY_LENGTH * (0.5 - GameClock.START_TIME)  # noon
	var pod := world.find_building("crash_pod")
	var spire := world.place_building("signal_spire", _spot_near(world, "signal_spire", pod.cell + Vector2i(-6, -4))) as SignalSpire
	var solar := world.place_building("solar", _spot_near(world, "solar", pod.cell + Vector2i(4, 0)))
	spire.delivered = SignalSpire.NEEDS.duplicate()
	# Scales the one solar panel so the network makes exactly `supply`.
	var make := func(supply: float) -> void:
		solar.zone_mult = 1.0
		solar.zone_mult = (supply - POD_POWER) / solar.power_output()
		world.power.update(world.buildings.values(), 0.0)
	var gained := func() -> float:
		var before := spire.charge
		spire._tick(BOOST_STEP)
		return spire.charge - before

	make.call(SignalSpire.CHARGE_POWER + 20.0)
	var fast: float = gained.call()
	make.call(SignalSpire.CHARGE_POWER + 50.0)
	var capped: float = gained.call()
	spire.charge = 0.0
	spire._tick(GameClock.DAY_LENGTH)
	check(is_equal_approx(fast, 2.0 * BOOST_STEP) and is_equal_approx(capped, 2.0 * BOOST_STEP) and spire.signal_sent,
		"20 or more spare power charges at 2x, done in 1 game day (%.1f, %.1f)" % [fast, capped])
	spire.signal_sent = false
	spire.charge = 0.0

	make.call(SignalSpire.CHARGE_POWER + 10.0)
	var half_boost: float = gained.call()
	check(is_equal_approx(half_boost, 1.5 * BOOST_STEP), "10 spare power charges at 1.5x (%.1f)" % half_boost)

	make.call(SignalSpire.CHARGE_POWER)
	var even: float = gained.call()
	var even_text := spire.info_text()
	make.call(SignalSpire.CHARGE_POWER / 2.0)
	var short: float = gained.call()
	check(is_equal_approx(even, BOOST_STEP) and not "(x" in even_text and is_equal_approx(short, BOOST_STEP / 2.0) and spire.info_text().ends_with("[Low power]"),
		"no spare power charges at 1x and a shortage slows it as before (%.1f, %.1f)" % [even, short])

	var battery := world.place_building("battery", _spot_near(world, "battery", pod.cell + Vector2i(0, 4)))
	make.call(SignalSpire.CHARGE_POWER + 20.0)
	var filling: float = gained.call()
	world.power.update(world.buildings.values(), 1.0)
	var filled: float = battery.get("charge")
	battery.set("charge", battery.battery_capacity())
	world.power.update(world.buildings.values(), 1.0)
	var boosted: float = gained.call()
	check(is_equal_approx(filling, BOOST_STEP) and is_equal_approx(filled, 20.0) and is_equal_approx(boosted, 2.0 * BOOST_STEP)
		and battery.get("charge") == battery.battery_capacity() and is_equal_approx(world.power.demand, SignalSpire.CHARGE_POWER) and world.power.ratio == 1.0,
		"the boost waits for full batteries, never drains them and adds no demand (%.1f, %.1f, %.1f)" % [filling, filled, boosted])

	make.call(SignalSpire.CHARGE_POWER + 10.0)
	spire.charge = 0.4 * spire.charge_seconds()
	check(spire.info_text() == "Signal spire: charging 40% (x1.5)", "the info text shows the boosted speed (%s)" % spire.info_text())

	var host_speed := spire.charge_speed()
	world.power.mirror(world.buildings.values(), world.power.legacy_shared_grid, world.power.numbers())
	var client_speed := spire.charge_speed()
	var client_before := spire.charge
	spire._run_clocks(BOOST_STEP)
	var client_gain := spire.charge - client_before
	var saved_charge := spire.charge
	world.restore(JSON.parse_string(JSON.stringify(world.snapshot())))
	var loaded := world.find_building("signal_spire") as SignalSpire
	check(is_equal_approx(client_speed, host_speed) and is_equal_approx(client_gain, host_speed * BOOST_STEP) and is_equal_approx(loaded.charge, saved_charge),
		"a co-op client charges at the host's speed (%.2f, %.2f) and a save keeps the charge" % [client_speed, host_speed])
	main.queue_free()
	await get_tree().process_frame
