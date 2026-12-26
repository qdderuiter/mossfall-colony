extends "res://tests/test_base.gd"
## The colony log.


## Counts how often every goal is checked: each time walks all buildings and settlers.
class CountingTracker:
	extends GoalTracker
	var refreshes := 0

	func refresh() -> void:
		refreshes += 1
		super()


func run() -> bool:
	await _test_goals()
	await _test_cable_goal()
	_test_first_costs()
	await _test_goals_checked_when_reached()
	await _test_chapters_stay_finished()
	await _test_waiting_goals_are_optional()
	await _test_hands_off()
	await _test_first_wish()
	await _test_wishmaker_save()
	return true


## #525: a big colony makes many items a second, so an item only has all goals checked when it completes a count.
func _test_goals_checked_when_reached() -> void:
	print("Goals checked when a count is reached")
	var main := await _fresh_run(["world", "players", "goals"])
	var tracker := CountingTracker.new()
	add_child(tracker)
	tracker.set_process(false)  # no one-second poll in between
	tracker.setup(main.world)
	var medal := Medals.row("iron_age")
	var count := Medals.count_of(medal)
	tracker.done["first_plate"] = 1.0  # so only the medal still counts plates
	for i in count - 1:
		tracker._on_made("iron_plate", 1)
	check(tracker.refreshes == 0 and int(tracker.medal_progress.get(medal.id, 0)) == count - 1, "%d plates are counted without checking every goal" % (count - 1))
	tracker._on_made("iron_plate", 1)
	check(tracker.refreshes == 1 and tracker.is_medal_done(medal.id), "plate %d checks the goals once and earns '%s'" % [count, medal.name])
	tracker._on_made("iron_plate", 1)
	check(tracker.refreshes == 1, "plates nobody counts any more check nothing")
	tracker.queue_free()
	main.queue_free()
	await get_tree().process_frame


## #929: chapter 5 asks for one granted wish, and its hint says whose.
func _test_first_wish() -> void:
	print("Do something a settler asked for")
	var main := await _fresh_run()
	var world: World = main.world
	var colony := world.colony
	var tracker: GoalTracker = main.goals
	for chapter in range(1, 5):
		for id in _required(chapter):
			tracker.done[id] = 1.0
	tracker.refresh()
	world.note_item("frame")
	var hab := world.place_building("habitat", _spot_near(world, "habitat", world.gen.spawn_cell + Vector2i(8, 6))) as Habitat
	var first := colony.spawn_settler(hab)
	var second := colony.spawn_settler(hab)
	var goal := Goals.row("first_wish")
	first.wish = "crate"
	first.wish_until = GameClock.elapsed + 200.0
	second.wish = "bench"
	second.wish_until = GameClock.elapsed + 100.0
	var named := tracker.hint_of(goal)
	colony.settlers.reverse()
	var same_in_any_order := tracker.hint_of(goal) == named
	var open := not tracker.is_done("first_wish")
	world.place_building("bench", _spot_near(world, "bench", hab.door_cell() + Vector2i(0, 1)))
	colony.wishes.update()
	check(goal.chapter == 5 and not Goals.is_optional(goal) and goal.title == "Do something a settler asked for"
		and named.begins_with("%s asks for a bench by the door. " % second.settler_name) and same_in_any_order and open and tracker.is_done("first_wish"),
		"the required chapter 5 goal ticks on a granted wish, and its hint names the settler and the wish (%s)" % named)
	main.queue_free()
	await get_tree().process_frame


## #929: a save that already granted a wish (the "Wishmaker" medal) has done the goal.
func _test_wishmaker_save() -> void:
	var main := await _fresh_run(["world", "players", "goals"])
	var tracker: GoalTracker = main.goals
	tracker.from_save({"medals_done": {}})
	var without := tracker.is_done("first_wish")
	tracker.from_save({"medals_done": {"first_wish": 2.5}})
	check(Medals.row("first_wish").name == "Wishmaker" and not without and tracker.is_done("first_wish") and tracker.day_done("first_wish") == 2,
		"a save with the Wishmaker medal gets the goal ticked on load")
	main.queue_free()
	await get_tree().process_frame


## #927: a colony in chapter 7 stays there when a goal it has never done turns up in chapter 2.
func _test_chapters_stay_finished() -> void:
	print("Finished chapters stay finished")
	const NEW_GOAL := "build_hub"  # stands in for a goal added to chapter 2 later
	const DAY := 4.5
	var main := await _fresh_run(["world", "players", "goals"])
	var tracker: GoalTracker = main.goals
	for g in Goals.GOALS:
		if g.chapter <= 6 and not Goals.is_optional(g):
			tracker.done[g.id] = DAY
	tracker.refresh()
	var saved: Dictionary = JSON.parse_string(JSON.stringify(tracker.to_save()))
	check(saved.chapters_closed.keys() == ["1", "2", "3", "4", "5", "6"] and tracker.chapter_day(2) == 4, "a save lists the six finished chapters with their day")
	saved.done.erase(NEW_GOAL)
	tracker.from_save(saved)
	check(tracker.current_chapter() == 7 and tracker.chapter_day(2) == 4 and tracker.active_goals()[0].chapter == 7
		and tracker.left_over_goals().has(Goals.row(NEW_GOAL)), "a new required goal in chapter 2 leaves the colony in chapter 7 and shows as a leftover")
	var paid: Array[String] = []
	tracker.goal_done.connect(func(g: Dictionary, _reward: Dictionary) -> void: paid.append(g.id))
	var hub := _spot_near(main.world, "drone_hub", main.world.gen.spawn_cell)
	main.world.place_building("drone_hub", hub)
	check(tracker.is_done(NEW_GOAL) and paid == [NEW_GOAL], "the leftover can still be finished")

	var old: Dictionary = JSON.parse_string(JSON.stringify(tracker.to_save()))
	old.erase("chapters_closed")
	old.done["gone_goal"] = DAY
	tracker.from_save(old)
	check(tracker.chapters_closed.size() == 6 and tracker.current_chapter() == 7 and SaveSystem.FORMAT == 1, "a save from before the list gets its six finished chapters on load")
	old.done.erase("send_signal")
	tracker.from_save(old)
	check(tracker.current_chapter() == 6 and not tracker.chapters_closed.has("6"), "a chapter an old save had not finished stays open")
	tracker.from_save({})
	check(tracker.chapters_closed.is_empty(), "an empty log has no finished chapters")
	main.queue_free()
	await get_tree().process_frame


## #928: goals that wait for random weather or a calendar day never hold a chapter back. One check per acceptance bullet.
func _test_waiting_goals_are_optional() -> void:
	print("Waiting goals are optional")
	const WAITING := {"turbine_storm": 3, "zones": 3, "build_extractor": 4, "aurora_charge": 4, "plate_day": 7, "storm_stocked": 7,
		"meteor_found": 8, "bloom_dome": 8, "circuit_day": 8, "ten_settlers": 8, "hold_festival": 8}
	var main := await _fresh_run()
	var tracker: GoalTracker = main.goals
	for chapter in range(1, 4):
		for id in _required(chapter):
			tracker.done[id] = 1.0
	tracker.refresh()

	var wrong: Array = WAITING.keys().filter(func(id: String) -> bool:
		return not Goals.is_optional(Goals.row(id)) or int(Goals.row(id).get("chapter", 0)) != WAITING[id])
	check(wrong.is_empty() and tracker.current_chapter() == 4,
		"the %d waiting goals are optional under their old ids, and chapter 3 closes without them (wrong: %s)" % [WAITING.size(), wrong])

	var first: String = tracker.next_goal().id
	tracker.done["first_glass"] = 1.0
	var second: String = tracker.next_goal().id
	check(first == "first_glass" and second == "build_refinery", "the HUD line asks for glass first, then for the refinery (%s, %s)" % [first, second])

	var saved: Dictionary = JSON.parse_string(JSON.stringify(tracker.to_save()))
	saved.done["stock_plates"] = 2.0
	saved.progress["stock_plates"] = 100
	tracker.from_save(saved)
	check(Goals.row("stock_plates").is_empty() and not tracker.is_done("stock_plates") and tracker.current_chapter() == 4 and tracker.is_done("first_glass")
		and _required(7) == ["six_settlers"] and _required(8) == ["raise_lodge"],
		"the plate stockpile goal is gone, a save that finished it loads, and chapters 7 and 8 still require 6 settlers and a Lodge")
	check(_required(3) == ["build_solar", "build_battery", "night_power", "storm_survived"], "surviving a dust storm stays required")
	main.queue_free()
	await get_tree().process_frame


## #931: cabling the smelter is its own step of chapter 1.
func _test_cable_goal() -> void:
	print("Cable the smelter")
	var main := await _fresh_run(["world", "players", "goals"])
	var world: World = main.world
	var tracker: GoalTracker = main.goals
	_need_cables(world)
	var smelter := world.place_building("smelter", _spot_near(world, "smelter", world.gen.spawn_cell + Vector2i(-4, 3)))
	var uncabled := tracker.is_done("wire_smelter")
	_cable_to_pod(world, smelter)
	GameClock.set_speed_index(1)  # a cable drag is picked up by the poll, which stands still while paused
	tracker._process(GoalTracker.POLL_SECONDS)
	GameClock.set_speed_index(0)
	var ids := _required(1)
	var at := ids.find("wire_smelter")
	check(Goals.row("wire_smelter").title == "Cable the smelter to the crash pod" and at > 0 and ids.slice(at - 1, at + 2) == ["build_smelter", "wire_smelter", "first_plate"]
		and not uncabled and tracker.is_done("wire_smelter"),
		"'Cable the smelter to the crash pod' sits between the smelter and the first plate and ticks once a smelter is on the pod's grid")
	var smelter_hint: String = Goals.row("build_smelter").hint
	var wire_hint: String = Goals.row("wire_smelter").hint
	check(not smelter_hint.to_lower().contains("cable") and wire_hint.contains("Power cable") and wire_hint.contains("crash pod"),
		"the cable is explained by the cable goal's hint, no longer by the smelter's")
	main.queue_free()
	await get_tree().process_frame


## #1178: the first goals say what the ore and the wood are for, with the real costs.
func _test_first_costs() -> void:
	print("The first goals explain their costs")
	var smelter_ore := int(Buildings.DEFS.smelter.cost.iron_ore)
	var plate_ore := int(Recipes.RECIPES.iron_plate["in"].iron_ore)
	var iron := Goals.row("mine_iron")
	var iron_hint: String = iron.hint
	check(iron_hint.contains("%d ore go into the smelter, %d into your first iron plate" % [smelter_ore, plate_ore])
		and Goals.count_of(iron) == smelter_ore + plate_ore, "the iron goal's hint splits its ore over the smelter and the first plate (%s)" % iron_hint)
	var wood := int(Recipes.RECIPES.cable["in"].wood)
	var cables := int(Recipes.RECIPES.cable.out.cable)
	var wire_hint: String = Goals.row("wire_smelter").hint
	check(wire_hint.contains("%d wood pays for %d cables" % [wood, cables]) and Buildings.DEFS.cable.cost == {"cable": 1},
		"the cable goal's hint says the wood pays for the cable (%s)" % wire_hint)


## #930: drones store plates while nobody works a drill or machine by hand. One check per acceptance bullet.
func _test_hands_off() -> void:
	print("Hands off")
	var main := await _fresh_run()
	var world: World = main.world
	var tracker: GoalTracker = main.goals
	var p: Player = main.get_node("Logic/Objects/Player1")
	var near := world.gen.spawn_cell
	var hub := world.place_building("drone_hub", _spot_near(world, "drone_hub", near + Vector2i(4, 2))) as DroneHub
	var smelter := world.place_building("smelter", _spot_near(world, "smelter", near + Vector2i(-4, 3))) as Machine
	var crate := world.place_building("crate", _spot_near(world, "crate", near + Vector2i(-4, -3)))
	var iron := Vector2i(-1, -1)
	for c: Vector2i in world.gen.deposits:
		if world.gen.deposits[c].type == "iron" and world.placement_error("drill", c) == "":
			iron = c
			break
	var drill := world.place_building("drill", iron) as Drill
	var goal := Goals.row("hands_off")

	_drone_brings(hub, smelter, crate, "iron_plate", 3)
	var stored := tracker.progress_of(goal)
	_drone_brings(hub, drill, smelter, "iron_ore", 4)  # another item
	_drone_brings(hub, drill, crate, "iron_ore", 4)  # another item, into storage
	_drone_brings(hub, smelter, hub, "iron_plate", 2)  # the hub's own hold is no crate, silo or pod
	_drone_brings(hub, crate, crate, "iron_plate", 2)  # moved stock
	var others := tracker.progress_of(goal)
	var daily: Array[Dictionary] = [{"day": 1, "id": "drone_runs", "count": 30, "progress": 0, "claimed": false}]
	world.daily.tasks = daily
	var medal: Dictionary = Medals.MEDALS.filter(func(m: Dictionary) -> bool: return m.check.get("name") == "drone_delivery")[0]
	var medal_before := int(tracker.medal_progress.get(medal.id, 0))
	_drone_brings(hub, drill, smelter, "iron_ore", 4)
	_drone_brings(hub, smelter, crate, "iron_plate", 3)
	var medal_gain := int(tracker.medal_progress.get(medal.id, 0)) - medal_before
	check(goal.title == "Let drones store 10 iron plates while nobody touches a machine" and goal.chapter == 2 and goal.count == 10
		and Goals.row("auto_plates").is_empty() and stored == 3 and others == 3 and tracker.progress_of(goal) == 6,
		"'hands_off' replaces 'auto_plates' and counts only iron plates drones bring to storage (%d, %d, %d)" % [stored, others, tracker.progress_of(goal)])
	check(medal_gain == 7 and int(world.daily.tasks[0].progress) == 7,
		"the medal and the daily task still count every drone delivery (%d, %d)" % [medal_gain, int(world.daily.tasks[0].progress)])

	var extractor := world.place_building("vein_extractor", _spot_near(world, "crate", near + Vector2i(0, 8))) as VeinExtractor
	extractor.ore = "iron"  # placed outside a vein
	var pump := world.place_building("shore_pump", _spot_near(world, "crate", near + Vector2i(5, 8))) as ShorePump
	var friend := _join_friend(main)
	var requests := Requests.new()  # the host's end of what a friend on another machine asks for
	var paths := {
		"take from a drill": func() -> void:
			drill.storage.add(drill.item_id())
			p.press_on(drill, "use"),
		"take from a vein extractor": func() -> void:
			extractor.storage.add(extractor.item_id())
			p.press_on(extractor, "use"),
		"take from a shore pump": func() -> void:
			pump.storage.add("water")
			p.press_on(pump, "use"),
		"load key": func() -> void:
			p.inventory.add("iron_ore", 3)
			p.press_on(smelter, "load"),
		"load the whole queue": func() -> void:
			smelter.queue_recipe("iron_plate", 4)
			p.inventory.add("iron_ore", 8)
			p.press_on(smelter, "load"),
		"take a machine's output": func() -> void:
			smelter.storage.add("iron_plate")
			p.press_on(smelter, "use"),
		"a new recipe hands the inputs back": func() -> void:
			smelter.inputs = {"iron_ore": 3}
			MachineScreen.pick_recipe(p, smelter, "glass"),
		"a cleared queue hands inputs back": func() -> void:
			smelter.queue_recipe("iron_plate", 1)
			smelter.inputs = {"salt": 2}
			smelter.recipe = "iron_plate"
			MachineScreen.clear_queue(p, smelter),
		"slot a crystal": func() -> void:
			p.inventory.add(Items.CRYSTAL_AMBER)
			MachineScreen.toggle_crystal(p, smelter),
		"remove a crystal": func() -> void:
			MachineScreen.toggle_crystal(p, smelter),
		"a friend's load request": func() -> void:
			friend.inventory.add("iron_ore", 3)
			friend.global_position = world.center_of(smelter.cell + Vector2i(-1, 0))
			requests._perform(friend, Requests.Act.PRESS, [smelter.cell, PlayerInput.to_bits(["load"]), false]),
		"a friend's take request": func() -> void:
			drill.storage.add(drill.item_id())
			friend.global_position = world.center_of(drill.cell + Vector2i(-1, 0))
			requests._perform(friend, Requests.Act.PRESS, [drill.cell, PlayerInput.to_bits(["use"]), false]),
	}
	var missed: Array[String] = []
	for path: String in paths:
		p.inventory.slots.fill(null)
		smelter.cancel_queue()
		smelter.inputs = {}
		smelter.recipe = "iron_plate"
		tracker.progress["hands_off"] = 5
		GameClock.set_speed_index(1)  # the host drops a friend's presses while the world is paused
		(paths[path] as Callable).call()
		GameClock.set_speed_index(0)
		if tracker.progress_of(goal) != 0:
			missed.append(path)

	tracker.progress["hands_off"] = 5
	p.inventory.slots.fill(null)
	smelter.inputs = {}
	drill.storage.slots.fill(null)
	p.press_on(drill, "use")  # nothing to take
	p.press_on(smelter, "load")  # nothing to load
	smelter.queue_recipe("iron_plate", 1)  # queueing moves nothing
	p.inventory.add("iron_ore", 4)
	p.press_on(crate, "load")  # storage is no machine
	smelter.inputs = {"iron_ore": 2}
	p.demolish_at(smelter.cell)  # removing gives the contents back, it is no hand load or empty
	var kept := tracker.progress_of(goal)
	check(missed.is_empty() and kept == 5 and world.building_at(smelter.cell) == null and (goal.hint as String).contains("by hand sets the count back to 0"),
		"loading or emptying a drill or machine by hand, by any player, resets the count, and the hint says so (missed: %s, kept %d)" % [missed, kept])
	requests.free()
	main.queue_free()
	await get_tree().process_frame


## A drone of `hub` puts down `count` of `item`, picked up at `source`, in `dest`.
func _drone_brings(hub: DroneHub, source: Building, dest: Building, item: String, count: int) -> void:
	var drone: Drone = hub.drones[0]
	drone.cargo_id = item
	drone.cargo = count
	drone.dest = dest
	drone._delivery = {"source": source, "dest": dest, "item": item, "count": count}
	drone._deliver(1000.0)


## The test runner starts worlds on the old shared grid, where nothing needs a cable.
func _need_cables(world: World) -> void:
	world.power.legacy_shared_grid = false
	world.power.rebuild(world.buildings.values())


func _cable_to_pod(world: World, b: Building) -> void:
	world.lay_cable(CableRoute.plan(world, b, world.find_building("crash_pod").cell).cells)


## The ids of a chapter's required goals, in table order.
func _required(chapter: int) -> Array:
	return Goals.in_chapter(chapter).filter(func(g: Dictionary) -> bool: return not Goals.is_optional(g)).map(func(g: Dictionary) -> String: return g.id)


## The colony log: goal table, ticking, rewards, chapters, saving, the L panel and the toast.
func _test_goals() -> void:
	print("Colony log")
	var made_items := {}
	for r: String in Recipes.RECIPES:
		for item: String in Recipes.RECIPES[r].out:
			made_items[item] = true
	var ids_ok := true
	var seen := {}
	for g in Goals.GOALS:
		var c: Dictionary = g.check
		ids_ok = ids_ok and not seen.has(g.id) and g.chapter >= 1 and g.chapter <= Goals.chapter_count() and g.hint != "" and g.title != ""
		seen[g.id] = true
		match c.kind:
			"collect":
				ids_ok = ids_ok and Items.ITEMS.has(c.item)
			"make":
				ids_ok = ids_ok and Items.ITEMS.has(c.item) and made_items.has(c.item)
			"build":
				ids_ok = ids_ok and Buildings.DEFS.has(c.id)
			"build_any":
				ids_ok = ids_ok and c.ids.all(func(i: String) -> bool: return Buildings.DEFS.has(i))
			"daily":
				ids_ok = ids_ok and Items.ITEMS.has(c.item) and made_items.has(c.item)
			"stock":
				ids_ok = ids_ok and Items.ITEMS.has(c.item)
			"mood":
				ids_ok = ids_ok and c.above < Mood.MAX
			"event", "settlers", "spire_base":
				pass
			"grid":
				ids_ok = ids_ok and Buildings.DEFS.has(c.id)
			_:
				ids_ok = false
		for item: String in g.get("reward", {}):
			ids_ok = ids_ok and Items.ITEMS.has(item)
	check(ids_ok and Goals.GOALS.size() >= 20, "every goal's items, buildings and recipes exist (%d goals)" % Goals.GOALS.size())

	var main := await _fresh_run()
	var world: World = main.world
	var tracker: GoalTracker = main.goals
	var hud: Node = main.hud
	var p: Player = main.get_node("Logic/Objects/Player1")
	var pod: Building = world.find_building("crash_pod")
	_need_cables(world)
	check(tracker.current_chapter() == 1 and tracker.next_goal().id == "mine_regolith", "chapter 1 is active at the start")
	check(tracker.active_goals().size() == 5, "chapter 1 has five goals open")
	var finished: Array[String] = []
	tracker.goal_done.connect(func(g: Dictionary, _r: Dictionary) -> void: finished.append(g.id))
	for i in 14:
		world.deposit_mined.emit(Vector2i.ZERO, "regolith")
	var done_early := tracker.is_done("mine_regolith")
	world.deposit_mined.emit(Vector2i.ZERO, "regolith")
	var rock_goal := Goals.row("mine_regolith")
	check(not done_early and finished == ["mine_regolith"] and rock_goal.title == "Mine 15 rock" and rock_goal.count == Buildings.DEFS.smelter.cost.regolith, "goal 1 is 'Mine 15 rock', the smelter's rock cost, and ticks on the 15th rock")
	check(hud.goal_overlay.toast_text() == "Mine 15 rock", "the toast appears on completion (%s)" % hud.goal_overlay.toast_text())
	var mined := Inventory.new()  # only what the two mining goals ask for
	mined.add("regolith", rock_goal.count)
	mined.add("iron_ore", Goals.row("mine_iron").count)
	check(Buildings.can_afford("smelter", mined), "the rock and iron from the first two goals pay for the smelter without re-mining")
	check(tracker.day_done("mine_regolith") == 1, "the log records the day a goal was done")

	var before: int = pod.storage.count("regolith")
	var smelter_cell := _spot_near(world, "smelter", world.gen.spawn_cell + Vector2i(-4, 3))
	var smelter := world.place_building("smelter", smelter_cell) as Machine
	check(tracker.is_done("build_smelter") and pod.storage.count("regolith") == before + 4, "building a smelter ticks goal 3 and pays 4 regolith into the crash pod")
	check(hud.goal_overlay.toasts.size() == 2 and "+4 rock" in hud.goal_overlay.toasts[1].reward, "the toast names the reward")
	_cable_to_pod(world, smelter)
	var made: Array = []
	world.item_made.connect(func(item: String, n: int) -> void: made.append([item, n]))
	smelter.recipe = "iron_plate"
	smelter.deliver("iron_ore", 3)
	_run_machine(smelter, 4.0)
	check(made == [["iron_plate", 1]], "a machine output emits item_made %s" % [made])
	check(tracker.is_done("first_plate") and pod.storage.count("iron_plate") == 4, "making a plate ticks goal 5 and pays 4 plates")
	var fp_hint: String = Goals.row("first_plate").hint
	check(not fp_hint.contains("holding") and fp_hint.contains("inventory"), "first_plate hint clarifies auto-load from inventory instead of holding (#435)")

	check(tracker.current_chapter() == 1, "chapter 2 stays closed while chapter 1 has goals left")
	var iron := Vector2i(-1, -1)
	for c: Vector2i in world.gen.deposits:
		if world.gen.deposits[c].type == "iron" and world.placement_error("drill", c) == "":
			iron = c
			break
	world.place_building("drill", iron)
	check(not tracker.is_done("build_drill"), "a drill built before chapter 2 waits")
	for i in 6:
		world.deposit_mined.emit(Vector2i.ZERO, "iron_ore")
	check(tracker.current_chapter() == 2, "chapter 2 opens once chapter 1 is done")
	check(tracker.is_done("build_drill"), "the drill built earlier ticks when chapter 2 opens")
	check(tracker.chapter_day(1) == 1, "the finished chapter shows the day it was done")

	var tv := world.terrain_view
	var zkey := InputEventAction.new()
	zkey.action = "toggle_zones"
	zkey.pressed = true
	tv._unhandled_input(zkey)
	check(int(tracker.progress.get("zones", 0)) == 1, "opening the zone view counts for the zone goal")
	tv._unhandled_input(zkey)
	world.goal_event.emit(Goals.STORED_PLATE, 7)
	check(tracker.progress_of(Goals.row("hands_off")) == 7, "plates stored by drones count towards goal 8")

	# Night power: dusk to dawn with the grid above half.
	var dusk := (20.0 / 24.0 - GameClock.START_TIME) * GameClock.DAY_LENGTH
	GameClock.elapsed = dusk - 60.0
	tracker._process(0.0)
	GameClock.elapsed = dusk + 60.0
	world.power.ratio = 1.0
	tracker._process(0.0)
	GameClock.elapsed = dusk + GameClock.DAY_LENGTH * 10.0 / 24.0
	tracker._process(0.0)
	check(int(tracker.progress.get("night_power", 0)) == 1, "a night with power above half counts")
	GameClock.elapsed = dusk + GameClock.DAY_LENGTH - 60.0
	tracker._process(0.0)
	GameClock.elapsed = dusk + GameClock.DAY_LENGTH + 60.0
	world.power.ratio = 0.2
	tracker._process(0.0)
	GameClock.elapsed = dusk + GameClock.DAY_LENGTH * 11.0 / 24.0
	tracker._process(0.0)
	check(int(tracker.progress.get("night_power", 0)) == 1, "a night with a brownout does not count")
	world.power.ratio = 1.0
	GameClock.elapsed = 0.0  # back to day 1, so no dawn autosave fires
	GameClock.sync_day()

	# Saving
	var saved: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	check(saved.has("goals") and saved.goals.done.has("mine_regolith"), "the snapshot holds the colony log")
	var copy := GoalTracker.new()
	main.add_child(copy)
	copy.world = world
	copy.from_save(saved.goals)
	check(copy.done.size() == tracker.done.size() and copy.current_chapter() == tracker.current_chapter(), "restore keeps the finished goals")
	check(copy.progress_of(Goals.row("hands_off")) == 7 and copy.day_done("mine_regolith") == 1, "restore keeps counters and days")
	var quiet_toasts: int = hud.goal_overlay.toasts.size()
	var loud: Array[String] = []
	copy.goal_done.connect(func(g: Dictionary, _r: Dictionary) -> void: loud.append(g.id))
	var rich_before: int = pod.storage.count("regolith")
	copy.from_save({})  # an old snapshot: no "goals"
	check(copy.is_done("build_smelter") and not copy.is_done("mine_regolith") and not copy.is_done("build_drill"), "an old save starts with an empty log that ticks the buildings already there")
	check(loud.is_empty() and pod.storage.count("regolith") == rich_before and hud.goal_overlay.toasts.size() == quiet_toasts, "an old save loads without toasts or rewards")
	copy.free()
	var legacy: Dictionary = saved.duplicate(true)
	legacy.erase("goals")
	world.restore(legacy)
	check(main.goals.is_done("build_smelter"), "a snapshot without goals restores the world")

	# The L panel
	var lkey := InputEventAction.new()
	lkey.action = "toggle_log"
	lkey.pressed = true
	check(not p.log_open and not main.hud.colony_log.visible, "the colony log starts closed")
	p._unhandled_input(lkey)
	await get_tree().process_frame
	check(p.log_open and main.hud.colony_log.visible, "L opens the colony log")
	var spot := p.global_position
	Input.action_press("p1_right")
	for i in 10:
		await get_tree().physics_frame
	Input.action_release("p1_right")
	check(p.global_position.distance_to(spot) < 0.5, "the player stands still while the log is open")
	var esc := InputEventAction.new()
	esc.action = "p1_cancel"
	esc.pressed = true
	check(main.pause_menu._something_open(), "Esc does not open the pause menu while the log is open")
	p._unhandled_input(esc)
	await get_tree().process_frame
	await get_tree().process_frame
	check(not p.log_open and not main.hud.colony_log.visible, "Esc closes the colony log")
	p._unhandled_input(lkey)
	p._unhandled_input(lkey)
	check(not p.log_open, "L again closes the colony log")
	main.queue_free()
	await get_tree().process_frame
	_clear_test_saves()
