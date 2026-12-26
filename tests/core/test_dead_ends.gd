extends "res://tests/test_base.gd"
## No progression dead ends.


func run() -> bool:
	await _test_dead_ends()
	return true


## Issue #152: the pod takes (#1179: from its panel, so Space opens; issue #441: the load key stores), prompts say what Space does, no silent dead ends.
func _test_dead_ends() -> void:
	var tag := "dead ends: "
	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var pod: Building = world.find_building("crash_pod")
	check(GoalOverlay.waiting_note(main.goals) == "", tag + "no waiting note before anything later is built")
	# maxed hands: Space takes nothing and stores nothing, the load key stores
	p.inventory = Inventory.new(2)
	p.inventory.add("regolith", Inventory.STACK_MAX)
	p.inventory.add("iron_ore", Inventory.STACK_MAX)
	pod.storage.add("iron_plate", 5)
	check(pod.use_hint(p).begins_with("Space: open"), tag + "the prompt says open with full hands (%s)" % pod.use_hint(p))
	var msg := pod.interact(p)
	check(msg == "Inventory full" and pod.storage.count("iron_plate") == 5 and p.inventory.count("regolith") == Inventory.STACK_MAX, tag + "maxed hands take nothing and keep their load (%s)" % msg)
	check(pod.load_interact(p).begins_with("Stored"), tag + "the load key stores a maxed load")
	p.inventory = Inventory.new(2)
	p.inventory.add("regolith", Inventory.STACK_MAX)
	p.inventory.add("iron_ore", 10)
	pod.storage.clear()
	pod.storage.add("iron_ore", 3)
	check(pod.use_hint(p).begins_with("Space: open"), tag + "a full slot row still means open")
	var stored := pod.storage.count("regolith")
	msg = pod.interact(p)
	check(msg.begins_with("Took") and pod.storage.count("regolith") == stored and p.inventory.count("iron_ore") == 13, tag + "full hands take stock and store nothing (%s)" % msg)
	p.inventory = Inventory.new(8)
	p.inventory.add("regolith", 4)
	check(pod.use_hint(p).begins_with("Space: open") and not pod.use_hint(p).contains("F:") and pod.load_interact(p).begins_with("Stored"), tag + "free slots and a load still store")
	# machines: the panel says what it needs, what it can load and take, and has a way out
	var sm := world.place_building("smelter", _spot_near(world, "smelter", pod.cell + Vector2i(5, 3))) as Machine
	p.inventory = Inventory.new(8)
	GameClock.set_speed_index(1)  # a paused game loads and takes nothing
	p.open_panel(sm)
	p.building_panel.sync()
	var page := p.building_panel.page as MachinePage
	check(page.state_text() == "Needs iron ore" and page.change_button.why == "" and sm.stopped_item() == "iron_ore",
		tag + "an empty smelter says what it needs, and its recipe can change (%s)" % page.state_text())
	check(sm.interact(p) == "", tag + "empty hands and nothing to take opens the panel")
	p.inventory.add("iron_ore", 6)
	page.refresh()
	check(page.load_button.why == "" and page.overdrive_switch.why == "" and page.take_button.why == MachinePage.NOTHING_READY,
		tag + "carrying ore offers load and overdrive, and take says why not (%s)" % page.take_button.why)
	sm.load_interact(p)
	sm.storage.add("iron_plate", 2)
	page.refresh()
	var ready := page.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text.begins_with("2 / "))
	check(page.take_button.why == "" and ready, tag + "finished plates offer take and say how many")
	check(p.building_panel.close_button.is_visible_in_tree(), tag + "the machine panel has a Close button")
	# drones: the hub and the machine explain where output goes
	var hub: DroneHub = world.place_building("drone_hub", _spot_near(world, "drone_hub", sm.cell + Vector2i(3, 2)))
	var stores := world.buildings.values().filter(func(b: Building) -> bool: return b.is_storage())
	for b: Building in stores:
		b.filters = ["glass"] as Array[String]
	check(hub.status_line() == DroneHub.FULL, tag + "the hub says why the output stays when no storage takes it (%s)" % hub.status_line())
	for b: Building in stores:
		b.filters.clear()
	sm.storage.clear()
	sm.inputs["iron_ore"] = 6
	page.refresh()
	check(page.refill_switch.why == Machine.NO_HUB, tag + "a smelter in range of a first hub says which hub refills it (%s)" % page.refill_switch.why)
	p.screen.close()
	# chapter waiting hint: a crate built early waits for chapter 1 to finish
	world.place_building("crate", _spot_near(world, "crate", pod.cell + Vector2i(-5, 3)))
	check(GoalOverlay.waiting_note(main.goals).contains("waiting on this chapter"), tag + "a later-chapter building says it is waiting (%s)" % GoalOverlay.waiting_note(main.goals))
	await _free_run(main)
