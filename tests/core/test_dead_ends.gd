extends "res://tests/test_base.gd"
## No progression dead ends.


func run() -> bool:
	await _test_dead_ends()
	return true


## Issue #152: Space on storage takes (issue #441: the load key stores), prompts say what Space does, no silent dead ends.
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
	check(pod.use_hint(p).begins_with("Space: take"), tag + "the prompt says take with full hands (%s)" % pod.use_hint(p))
	var msg := pod.interact(p)
	check(msg == "Inventory full" and pod.storage.count("iron_plate") == 5 and p.inventory.count("regolith") == Inventory.STACK_MAX, tag + "maxed hands take nothing and keep their load (%s)" % msg)
	check(pod.load_interact(p).begins_with("Stored"), tag + "the load key stores a maxed load")
	p.inventory = Inventory.new(2)
	p.inventory.add("regolith", Inventory.STACK_MAX)
	p.inventory.add("iron_ore", 10)
	pod.storage.clear()
	pod.storage.add("iron_ore", 3)
	check(pod.use_hint(p).begins_with("Space: take"), tag + "a full slot row still means take")
	var stored := pod.storage.count("regolith")
	msg = pod.interact(p)
	check(msg.begins_with("Took") and pod.storage.count("regolith") == stored and p.inventory.count("iron_ore") == 13, tag + "full hands take stock and store nothing (%s)" % msg)
	p.inventory = Inventory.new(8)
	p.inventory.add("regolith", 4)
	check(pod.use_hint(p).contains("F: store what you carry") and pod.load_interact(p).begins_with("Stored"), tag + "free slots and a load still store")
	# machines: prompt for empty hands, panel hint closes with Esc
	var sm := world.place_building("smelter", _spot_near(world, "smelter", pod.cell + Vector2i(5, 3))) as Machine
	p.inventory = Inventory.new(8)
	check(sm.use_hint(p).contains("Needs iron ore") and sm.use_hint(p).contains("recipe"), tag + "an empty smelter says what it needs (%s)" % sm.use_hint(p))
	check(sm.interact(p) == "", tag + "empty hands and nothing to take opens the panel")
	p.inventory.add("iron_ore", 6)
	check(sm.use_hint(p) == "F: load iron ore · Space: pick a recipe · Shift+Q: overdrive on", tag + "carrying ore says load (%s)" % sm.use_hint(p))
	sm.load_interact(p)
	sm.storage.add("iron_plate", 2)
	check(sm.use_hint(p).contains("take 2 iron plate"), tag + "finished plates say take (%s)" % sm.use_hint(p))
	check(FileAccess.get_file_as_string("res://scripts/ui/hud.gd").contains("{cancel} or {build} closes"), tag + "the recipe panel says how to close")
	# drones: the hub and the machine explain where output goes
	var hub: DroneHub = world.place_building("drone_hub", _spot_near(world, "drone_hub", sm.cell + Vector2i(3, 2)))
	check(hub.use_hint(p).contains("crate or the pod"), tag + "the hub says output goes to a crate or the pod")
	sm.storage.clear()
	sm.inputs["iron_ore"] = 6
	check(sm.use_hint(p).contains("Drones move output"), tag + "a smelter in hub range says drones carry its output (%s)" % sm.use_hint(p))
	# chapter waiting hint: a crate built early waits for chapter 1 to finish
	world.place_building("crate", _spot_near(world, "crate", pod.cell + Vector2i(-5, 3)))
	check(GoalOverlay.waiting_note(main.goals).contains("waiting on this chapter"), tag + "a later-chapter building says it is waiting (%s)" % GoalOverlay.waiting_note(main.goals))
	main.queue_free()
	await get_tree().process_frame
