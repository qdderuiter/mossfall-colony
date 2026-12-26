extends "res://tests/test_base.gd"
## #235: settler speech bubbles, deterministic bark selection, rate limits, conditions, and layout.


func run() -> bool:
	print("Settler speech bubbles")
	await _test_barks()
	await _test_new_building_talk()
	return true


## #921: settlers talk about a building type for two days after the first one goes up.
func _test_new_building_talk() -> void:
	var main := await _fresh_run(["world", "players", "goals", "camera", "lamps"])
	var world: World = main.world
	var bubbles: SettlerBubbles = main.settler_bubbles
	var hab := world.place_building("habitat", _spot_near(world, "habitat", world.gen.spawn_cell + Vector2i(8, 6))) as Habitat
	var smelter := world.place_building("smelter", _spot_near(world, "smelter", hab.cell + Vector2i(4, 0)))
	var s := world.colony.spawn_settler(hab)
	s.at_home = false
	s.global_position = smelter.global_position
	var built_at := GameClock.elapsed
	var news := Barks.line_by_id("new_smelter")
	var talks := func() -> bool: return Barks.eligible_lines(Barks.context_for(s, world)).has(news)

	var at_once: bool = talks.call()
	s.global_position = smelter.global_position + Vector2((Barks.NEW_BUILDING_CELLS + 1.0) * World.TILE, 0.0)
	var far_off: bool = talks.call()
	s.global_position = smelter.global_position
	GameClock.elapsed = built_at + GameClock.DAY_LENGTH * 1.9
	world.place_building("smelter", _spot_near(world, "smelter", smelter.cell + Vector2i(4, 0)))
	var second_day: bool = talks.call()
	var saved: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	GameClock.elapsed = built_at + GameClock.DAY_LENGTH * 2.1
	var third_day: bool = talks.call()
	check(at_once and not far_off and second_day and not third_day,
		"settlers near a new building type have a line about it for 2 days, a second one does not restart it (%s)" % [[at_once, far_off, second_day, third_day]])

	var types := {}
	for row in Barks.LINES:
		if row.has("new_building") and Buildings.DEFS.has(str(row.new_building)):
			types[row.new_building] = row.text
	var texts := {}
	for text: String in types.values():
		texts[text] = true
	check(types.size() >= 15 and texts.size() == types.size(), "at least 15 building types have their own line (%d)" % types.size())

	bubbles.clear()
	GameSettings.chatter = true
	var only_news := {"traits": [], "mood": Mood.NEUTRAL, "weather": ["none"], "hour": 12.0, "near_buildings": [], "new_buildings": ["smelter"]}
	var said := false
	for i in 30:  # the pick is weighted, so ask until the news comes up
		bubbles.trigger_line(s, 100.0 + i * Barks.SETTLER_COOLDOWN, only_news)
		said = said or bubbles.active_bubbles().any(func(e: Dictionary) -> bool: return e.text == news.text)
	check(said, "the line about a new building shows in a speech bubble")

	world.restore(saved)
	var kept := world.hours_since_first_built("smelter")
	saved.erase("first_built")
	world.restore(saved)
	world.place_building("smelter", _spot_near(world, "smelter", world.gen.spawn_cell + Vector2i(-8, 6)))
	var third_smelter := world.hours_since_first_built("smelter")
	world.place_building("refinery", _spot_near(world, "refinery", world.gen.spawn_cell + Vector2i(-8, -6)))
	check(kept < Barks.NEW_BUILDING_HOURS and kept > 0.0 and third_smelter > Barks.NEW_BUILDING_HOURS and world.hours_since_first_built("refinery") == 0.0,
		"what is new survives save and load; in an older save only a type it did not have yet is new (%.1f h)" % kept)

	main.queue_free()
	await get_tree().process_frame


func _test_barks() -> void:
	# 1. Line selection deterministic per (settler, day, seed).
	var ctx_a := {"traits": ["green_thumb"], "mood": 8, "weather": ["rain"], "hour": 8.0, "near_buildings": ["lamp"]}
	var first := Barks.pick_line("Ada", 2, 42, ctx_a, 0)
	var repeat := Barks.pick_line("Ada", 2, 42, ctx_a, 0)
	var diff_seed_hits := 0
	for s in range(1, 20):
		var other := Barks.pick_line("Ada", 2, 42 + s, ctx_a, 0)
		if other.id != first.id:
			diff_seed_hits += 1
	check(not first.is_empty() and first.id == repeat.id and first.text == repeat.text and diff_seed_hits > 0,
		"line selection is deterministic per (settler, day, seed) (%s)" % [str(first.get("id", ""))])

	# 2. Rate limit: 25 s per settler and 6 bubbles total.
	var main := await _fresh_run(["world", "players", "goals", "camera", "lamps"])
	var world: World = main.world
	var bubbles: SettlerBubbles = main.settler_bubbles
	var hab := world.place_building("habitat", _spot_near(world, "habitat", world.gen.spawn_cell + Vector2i(8, 6))) as Habitat
	var settlers: Array[Settler] = []
	for i in 8:
		var st := world.colony.spawn_settler(hab)
		st.at_home = false
		st.global_position = world.center_of(hab.door_cell() + Vector2i(i, 0))
		settlers.append(st)
	bubbles.clear()
	GameSettings.chatter = true
	var t0 := 100.0
	var ok_first := bubbles.trigger_line(settlers[0], t0)
	var blocked_early := not bubbles.trigger_line(settlers[0], t0 + Barks.SETTLER_COOLDOWN - 0.5)
	var ok_after_cd := bubbles.trigger_line(settlers[0], t0 + Barks.SETTLER_COOLDOWN)
	bubbles.clear()
	var started := 0
	for st in settlers:
		if bubbles.trigger_line(st, t0):
			started += 1
	var capped := bubbles.active_count() == Barks.MAX_BUBBLES and started == Barks.MAX_BUBBLES
	bubbles.step(Barks.BUBBLE_DURATION + 0.1, t0 + Barks.BUBBLE_DURATION + 0.1)
	var expired_ok := bubbles.active_count() == 0
	check(ok_first and blocked_early and ok_after_cd and capped and expired_ok,
		"rate limit is 25 s per settler and 6 bubbles total with 3 s duration (started=%d)" % started)

	# 3. Conditions use trait, mood, weather and time of day (test 4 conditions).
	var trait_row := Barks.line_by_id("trait_green_thumb")
	var mood_row := Barks.line_by_id("mood_low_1")
	var wx_row := Barks.line_by_id("wx_rain")
	var time_row := Barks.line_by_id("time_morning")
	var trait_ok := Barks.matches_condition(trait_row, {"traits": ["green_thumb"]}) \
		and not Barks.matches_condition(trait_row, {"traits": ["shy"]})
	var mood_ok := Barks.matches_condition(mood_row, {"mood": Mood.LOW_AT}) \
		and not Barks.matches_condition(mood_row, {"mood": Mood.HAPPY_AT})
	var wx_ok := Barks.matches_condition(wx_row, {"weather": ["rain"]}) \
		and not Barks.matches_condition(wx_row, {"weather": []})
	var time_ok := Barks.matches_condition(time_row, {"hour": 8.0}) \
		and not Barks.matches_condition(time_row, {"hour": 22.0})
	check(trait_ok and mood_ok and wx_ok and time_ok,
		"conditions filter by trait, mood, weather, and time of day")

	# 4. Bubbles avoid overlapping name tags and lamps at 1600x900.
	var view := Rect2(Vector2.ZERO, Vector2(1600.0, 900.0))
	var tag_rect := Rect2(Vector2(760.0, 420.0), Vector2(110.0, 26.0))
	var lamp_rect := Rect2(Vector2(800.0, 390.0), Vector2(40.0, 40.0))
	var wanted: Array[Rect2] = [
		Rect2(Vector2(770.0, 416.0), Vector2(120.0, 28.0)),
		Rect2(Vector2(775.0, 414.0), Vector2(120.0, 28.0)),
	]
	var obs: Array[Rect2] = [tag_rect, lamp_rect]
	var laid := TagLayout.resolve(wanted, obs, view)
	var clear_of_obs := true
	for r in laid:
		if r.intersects(tag_rect) or r.intersects(lamp_rect):
			clear_of_obs = false
	var no_bubble_overlap := not laid[0].grow(TagLayout.GAP * 0.5).intersects(laid[1].grow(TagLayout.GAP * 0.5))
	var cam: CameraRig = main.camera
	cam.centre_on(settlers[0].global_position)
	cam.snap_to_target()
	var settler_obs := bubbles.collect_obstacles(cam)
	var sh := world.terrain_view.height_at_px(settlers[0].global_position) if world.terrain_view != null else 0.0
	var stag3 := Space.to_3d(settlers[0].global_position, sh + SettlerBubbles.SETTLER_TAG_M)
	var sat: Vector2 = cam.unproject_position(stag3)
	var has_settler_tag_obs := settler_obs.any(func(r: Rect2) -> bool: return r.has_point(sat - Vector2(0.0, 12.0)))
	check(clear_of_obs and no_bubble_overlap and has_settler_tag_obs,
		"bubbles avoid overlapping name tags, settler hover tags, and lamps at 1600x900")

	# 5. Text lives in one data file (no hard-coded lines in overlay) and Chatter off hides bubbles.
	var valid_table := not Barks.LINES.is_empty() and not Barks.EXCHANGES.is_empty()
	var seen_ids := {}
	for row in Barks.LINES:
		var id := str(row.get("id", ""))
		var txt := str(row.get("text", ""))
		valid_table = valid_table and id != "" and txt != "" and not seen_ids.has(id)
		seen_ids[id] = true
	var overlay_src := FileAccess.get_file_as_string("res://scripts/ui/settler_bubbles.gd")
	var no_hardcoded := true
	for row in Barks.LINES:
		var quoted := "\"%s\"" % str(row.text)
		if overlay_src.contains(quoted):
			no_hardcoded = false
			break
	bubbles.clear()
	GameSettings.chatter = true
	var seeded_bubble := bubbles.trigger_line(settlers[0], t0)
	GameSettings.chatter = false
	bubbles.step(SettlerBubbles.SCAN_INTERVAL + 0.1, t0 + 0.5)
	var hidden_when_off := seeded_bubble and bubbles.active_count() == 0
	GameSettings.chatter = true
	check(valid_table and no_hardcoded and hidden_when_off,
		"all chatter text lives in barks.gd with no hard-coded lines in overlay and respects chatter setting")

	# 6. Camera distance limit (20 cells) and two-settler exchange (3 cells, 120 s cooldown).
	var focus := settlers[0].global_position
	var far_s := settlers[7]
	far_s.global_position = focus + Vector2((Barks.MAX_CAMERA_CELLS + 2.0) * float(World.TILE), 0.0)
	var cam_limit_ok := bubbles.is_within_camera(settlers[0], focus) and not bubbles.is_within_camera(far_s, focus)
	bubbles.clear()
	settlers[1].global_position = settlers[0].global_position + Vector2(2.0 * float(World.TILE), 0.0)
	settlers[2].global_position = settlers[0].global_position + Vector2(5.0 * float(World.TILE), 0.0)
	var ex_far_blocked := not bubbles.trigger_exchange(settlers[0], settlers[2], t0)
	var ex_ok := bubbles.trigger_exchange(settlers[0], settlers[1], t0)
	var ex_cd_blocked := not bubbles.trigger_exchange(settlers[3], settlers[4], t0 + Barks.EXCHANGE_COOLDOWN - 1.0)
	var ex_after_cd := bubbles.trigger_exchange(settlers[3], settlers[4], t0 + Barks.EXCHANGE_COOLDOWN)
	check(cam_limit_ok and ex_far_blocked and ex_ok and ex_cd_blocked and ex_after_cd,
		"bubbles hide past 20 cells and exchanges enforce 3-cell range and 120 s cooldown")

	# 7. Freed settlers are pruned cleanly from active bubbles without script errors.
	bubbles.clear()
	var doomed := Settler.new()
	doomed.settler_name = "Temp"
	doomed.at_home = false
	doomed.global_position = world.center_of(hab.door_cell())
	var triggered_doomed := bubbles.trigger_line(doomed, t0)
	var before_free_count := bubbles.active_count()
	doomed.free()
	var freed_layout := bubbles.compute_layout(cam, view)
	var freed_layout_empty := freed_layout.size() == before_free_count and freed_layout[0].size == Vector2.ZERO
	bubbles.step(0.0, t0 + 0.1)
	var pruned_after_free := bubbles.active_count() == 0
	check(triggered_doomed and before_free_count == 1 and freed_layout_empty and pruned_after_free,
		"freed settlers are ignored in layout and pruned cleanly from active bubbles")

	main.queue_free()
	await get_tree().process_frame
