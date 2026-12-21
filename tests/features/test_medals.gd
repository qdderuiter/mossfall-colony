extends "res://tests/test_base.gd"
## Collectable medals catalog, earning, hidden-text masking, legacy saves, and ColonyLog shelf (#246).


func run() -> bool:
	await _test_catalog()
	await _test_earning_and_persistence()
	await _test_hidden_and_shelf_layout()
	await _test_legacy_save_compute()
	return true


func _test_catalog() -> void:
	print("Medals: catalog (#246)")
	check(Medals.MEDALS.size() == 30, "30 medals are defined (%d)" % Medals.MEDALS.size())
	check(Medals.hidden_count() == 10, "10 medals are hidden (%d)" % Medals.hidden_count())
	var seen := {}
	var valid := true
	var made_items := {}
	for r: String in Recipes.RECIPES:
		for item: String in Recipes.RECIPES[r].out:
			made_items[item] = true
	for m: Dictionary in Medals.MEDALS:
		var id: String = str(m.get("id", ""))
		var c: Dictionary = m.get("check", {})
		var kind: String = str(c.get("kind", ""))
		valid = valid and id != "" and not seen.has(id)
		valid = valid and str(m.get("name", "")) != "" and str(m.get("text", "")) != ""
		valid = valid and m.has("hidden") and m.hidden is bool
		valid = valid and kind in Medals.VALID_CHECKS
		seen[id] = true
		match kind:
			"collect":
				valid = valid and Items.ITEMS.has(str(c.item))
			"make", "daily":
				valid = valid and Items.ITEMS.has(str(c.item)) and made_items.has(str(c.item))
			"build":
				valid = valid and Buildings.DEFS.has(str(c.id))
			"build_any":
				valid = valid and (c.ids as Array).all(func(i: String) -> bool: return Buildings.DEFS.has(i))
			"stock":
				valid = valid and Items.ITEMS.has(str(c.item))
			"mood":
				valid = valid and float(c.above) < Mood.MAX
			"event":
				valid = valid and str(c.get("name", "")) != ""
			"settlers", "fish_rare", "fish_all", "finds", "goals", "day":
				pass
			_:
				valid = false
	check(valid, "all medal ids are unique and every check kind and target exists")


func _test_earning_and_persistence() -> void:
	print("Medals: earning once and persistence (#246)")
	var main := await _fresh_run()
	var world: World = main.world
	var tracker: GoalTracker = main.goals
	var hud: Node = main.hud
	var earned_ids: Array[String] = []
	tracker.medal_earned.connect(func(m: Dictionary) -> void: earned_ids.append(str(m.id)))

	var solar_cell := _spot_near(world, "solar", world.gen.spawn_cell + Vector2i(-3, 2))
	world.place_building("solar", solar_cell)
	check(tracker.is_medal_done("first_light") and earned_ids.count("first_light") == 1,
		"building a solar panel earns First light once")
	check(hud.goal_overlay.toast_text() == "Medal earned: First light",
		"medal toast appears on earn (%s)" % hud.goal_overlay.toast_text())

	# Triggering the same condition again must not re-emit.
	var solar2_cell := _spot_near(world, "solar", solar_cell + Vector2i(2, 0))
	world.place_building("solar", solar2_cell)
	tracker.refresh()
	check(earned_ids.count("first_light") == 1, "earning triggers strictly once per medal")

	# Rare fish hook via World.fish_discovered.
	world.caught_fish["lantern_eel"] = true
	world.fish_discovered.emit("lantern_eel")
	check(tracker.is_medal_done("rare_fish"), "catching a rare fish earns the rare_fish medal")

	# Save and restore keeps earned medals without re-emitting.
	var saved := tracker.to_save()
	earned_ids.clear()
	tracker.from_save(saved)
	check(tracker.is_medal_done("first_light") and tracker.is_medal_done("rare_fish") and earned_ids.is_empty(),
		"earned medals persist across save/load without re-emitting")

	main.queue_free()
	await get_tree().process_frame


func _test_hidden_and_shelf_layout() -> void:
	print("Medals: hidden text masking and shelf layout (#246)")
	var main := await _fresh_run()
	var tracker: GoalTracker = main.goals
	var player: Player = main.get_node("Logic/Objects/Player1")
	var log_panel: ColonyLog = main.hud.colony_log

	var hidden_m := Medals.row("aurora_gazer")
	check(Medals.display_name(hidden_m, false) == ""
		and Medals.display_text(hidden_m, false) == ""
		and Medals.tooltip_for(hidden_m, false) == "",
		"hidden unearned medal exposes no text")
	check(Medals.display_name(hidden_m, true) == "Aurora gazer"
		and Medals.display_text(hidden_m, true) != ""
		and Medals.tooltip_for(hidden_m, true) != "",
		"hidden medal reveals its text once earned")

	player.log_open = true
	await get_tree().process_frame
	await get_tree().process_frame
	check(log_panel.medal_pins.size() == 30, "ColonyLog shelf displays all 30 medal pins (%d)" % log_panel.medal_pins.size())
	var hidden_leaked := false
	for m: Dictionary in Medals.MEDALS:
		if Medals.is_hidden(m) and not tracker.is_medal_done(str(m.id)):
			var pin := log_panel.find_child("Medal_" + str(m.id), true, false) as Control
			if pin == null or pin.tooltip_text != "" or pin.get_child_count() > 0:
				hidden_leaked = true
	check(not hidden_leaked, "locked hidden medal pins show no tooltip or child text on the shelf")

	var view := log_panel.get_viewport_rect().size
	var panel_rect := Rect2(log_panel.position, log_panel.size)
	check(panel_rect.size.x <= ColonyLog.WIDTH and panel_rect.end.x <= view.x and panel_rect.end.y <= view.y,
		"ColonyLog with medal shelf fits within viewport (%s in %s)" % [str(panel_rect), str(view)])

	# Verify ColonyLog clears the bottom-right minimap even at 1600x900 with Chapter 2's 5 open goals.
	var prev_size: Vector2i = get_viewport().get_window().size
	get_viewport().get_window().size = Vector2i(1600, 900)
	for g: Dictionary in Goals.in_chapter(1):
		tracker.done[str(g.id)] = 1.0
	log_panel._dirty = true
	await get_tree().process_frame
	await get_tree().process_frame
	var view_900 := Vector2(1600.0, 900.0)
	var minimap_rect := Rect2(
		Vector2(view_900.x - Minimap.FRAME_PX - Minimap.MARGIN_PX, view_900.y - Minimap.FRAME_PX - Minimap.MARGIN_PX),
		Vector2(Minimap.FRAME_PX, Minimap.FRAME_PX))
	var ch2_rect := Rect2(log_panel.position, log_panel.size)
	check(ch2_rect.size.x <= ColonyLog.WIDTH and ch2_rect.end.y <= minimap_rect.position.y and not ch2_rect.intersects(minimap_rect),
		"ColonyLog with 5 Chapter 2 goals and medal shelf clears minimap at 1600x900 (%s vs %s)" % [str(ch2_rect), str(minimap_rect)])
	get_viewport().get_window().size = prev_size

	main.queue_free()
	await get_tree().process_frame


func _test_legacy_save_compute() -> void:
	print("Medals: legacy save computation (#246)")
	var main := await _fresh_run()
	var world: World = main.world
	var tracker: GoalTracker = main.goals
	var earned_ids: Array[String] = []
	tracker.medal_earned.connect(func(m: Dictionary) -> void: earned_ids.append(str(m.id)))

	# Build state that satisfies medals without any saved medals_done.
	var solar_cell := _spot_near(world, "solar", world.gen.spawn_cell + Vector2i(-3, 2))
	world.place_building("solar", solar_cell)
	var legacy_data := {"done": {"mine_regolith": 1.0, "mine_iron": 1.0, "build_smelter": 1.0, "first_plate": 1.0, "build_drill": 1.0}, "progress": {}}
	world.caught_fish["moon_ray"] = true
	earned_ids.clear()
	tracker.from_save(legacy_data)
	check(tracker.is_medal_done("first_light")
		and tracker.is_medal_done("settled_in")
		and tracker.is_medal_done("rare_fish")
		and earned_ids.is_empty(),
		"old saves compute earned medals silently from existing state on load")

	main.queue_free()
	await get_tree().process_frame
