extends "res://tests/test_base.gd"
## #194: sleep in a free habitat bed to pass the night, with a dawn summary. #672: pause and popups around it. #687: the keys.

const FRAME_LIMIT := 4000  # frames a slept night may take; 20:00 to 06:00 at 8x and 60 fps is about 2160
const BEDTIME := 20.01  # just past 20:00, so float error cannot land on 19:59
const DAWN_MINUTE := 360


func run() -> bool:
	print("Sleep the night away")
	await _test_sleep()
	await _test_polish()
	await _test_keys()
	return true


func _test_sleep() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	var p := main.camera.player as Player
	var sleep := world.sleep
	var habitat := world.place_building("habitat", _spot_near(world, "habitat", world.gen.spawn_cell + Vector2i(3, 0))) as Habitat
	p.inventory.remove(Habitat.FOOD, p.inventory.count(Habitat.FOOD))

	# 1. The window, the fade, 8x and waking at 06:00.
	var window := NightSleep.is_bedtime(20 * 60) and NightSleep.is_bedtime(4 * 60) \
		and not NightSleep.is_bedtime(20 * 60 - 1) and not NightSleep.is_bedtime(4 * 60 + 1)
	_set_hour(1, 19.9)
	GameClock.set_speed_index(1)
	var too_early := sleep.try_sleep(p, habitat) == "" and not sleep.is_active()
	_set_hour(1, BEDTIME)
	for i in habitat.beds():
		habitat.residents.append(null)
	var full_house := sleep.try_sleep(p, habitat) == "" and not sleep.is_active()
	habitat.residents.clear()
	var offered := habitat.use_hint(p).contains("Sleep")
	habitat.interact(p)
	var fast := sleep.is_active() and is_equal_approx(GameClock.speed(), NightSleep.SPEED)
	for i in 30:
		await get_tree().process_frame
	var faded: bool = main.get_node("SleepFade").rect.color.a > 0.0
	await _sleep_out(sleep)
	var woke_at := GameClock.minutes_of_day()
	check(window and too_early and full_house and offered and fast and faded and not sleep.is_active()
		and absi(woke_at - DAWN_MINUTE) <= 1 and GameClock.day_number() == 2 and is_equal_approx(GameClock.speed(), 1.0),
		"a free bed from 20:00 to 04:00 starts a fade and 8x until 06:00 (window=%s early=%s full=%s hint=%s fade=%s woke at minute %d)" % [window, too_early, full_house, offered, faded, woke_at])

	# 2. The colony keeps working and the night's events are listed.
	var drill_cell := Vector2i(-1, -1)
	for cell: Vector2i in world.gen.deposits:
		if not Items.is_tree(world.gen.deposits[cell].type) and world.placement_error("drill", cell) == "":
			drill_cell = cell
			break
	world.place_building("drill", drill_cell)
	for i in 2:
		world.place_building("wind_turbine", _spot_near(world, "wind_turbine", drill_cell + Vector2i(3, i * 3)))
	var aurora := _night_of("aurora")
	_set_hour(aurora, BEDTIME)
	habitat.pantry = Habitat.PANTRY_MAX
	var settler := world.colony.spawn_settler(habitat)
	var settler_from := settler.global_position
	world._track_weather()
	sleep.try_sleep(p, habitat)
	for i in 60:
		await get_tree().process_frame
	world.colony.arrive()  # the colony may have let the visitor in by itself already
	var card := main.get_node("DawnCard") as DawnCard
	var summaries: Array[Dictionary] = []
	var keep := func(s: Dictionary) -> void: summaries.append(s)
	sleep.dawn.connect(keep)
	await _sleep_out(sleep)
	sleep.dawn.disconnect(keep)
	var summary: Dictionary = summaries[0] if not summaries.is_empty() else {"items": {}, "events": []}
	var walked := settler.global_position.distance_to(settler_from) > 1.0
	check(not summary.items.is_empty() and walked and summary.events.has(Weather.EVENTS.aurora.name),
		"machines, settlers and weather keep running and events are listed (items=%s walked=%s events=%s)" % [summary.items, walked, summary.events])

	# 3. The card from that night, skippable with any key (Esc must not open the pause menu).
	var text := "\n".join(card.lines())
	var shown := card.is_open() and text.contains("Made while you slept") and text.contains("Lowest power: ") \
		and world.colony.visitor != null and text.contains("Arrivals: " + world.colony.visitor.settler_name)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	get_viewport().push_input(esc)
	check(shown and not card.is_open() and not main.pause_menu.is_open,
		"the dawn card shows items, lowest power and arrivals, and any key skips it (%s)" % text.replace("\n", " | "))

	# 4. A storm warning, moving or cancelling ends the sleep at once.
	_set_hour(1, BEDTIME)
	sleep.try_sleep(p, habitat)
	var move := PlayerInput.new()
	move.direction = Vector2.RIGHT
	p.inject_input(move)
	p._physics_process(0.016)
	var moved_up := not sleep.is_active() and is_equal_approx(GameClock.speed(), 1.0)
	sleep.try_sleep(p, habitat)
	var cancel := PlayerInput.new()
	cancel.pressed.append("cancel")
	p.inject_input(cancel)
	p._physics_process(0.016)
	var cancelled := not sleep.is_active() and is_equal_approx(GameClock.speed(), 1.0)
	var guest := main.spawn_player(2, Color.WHITE, Color.CYAN) as Player
	main.coop.remotes[2] = 999  # as if the guest played from another machine
	var client_refused := sleep.try_sleep(guest, habitat).begins_with("Only the host") and not sleep.is_active()
	main.coop.remotes.erase(2)
	sleep.try_sleep(guest, habitat)
	main.coop.leave(2)
	for i in 2:
		await get_tree().process_frame
	var left := not sleep.is_active() and is_equal_approx(GameClock.speed(), 1.0)
	sleep.try_sleep(p, habitat)
	_set_hour(_night_of("dust_storm") - 1, BEDTIME)
	await get_tree().process_frame
	var stormed := not sleep.is_active() and is_equal_approx(GameClock.speed(), 1.0)
	var refused := sleep.try_sleep(p, habitat).begins_with("Storm warning") and not sleep.is_active()
	check(moved_up and cancelled and client_refused and left and stormed and refused,
		"sleep ends at once on a storm warning, moving or cancelling (move=%s cancel=%s client=%s left=%s storm=%s refused=%s)" % [moved_up, cancelled, client_refused, left, stormed, refused])

	# 5. The day rollover inside a slept night still autosaves exactly once.
	SaveSystem.delete(SaveSystem.AUTOSAVE)
	_set_hour(1, 23.8)
	var rollovers: Array[int] = []
	var count := func(day: int) -> void: rollovers.append(day)
	GameClock.day_started.connect(count)
	sleep.try_sleep(p, habitat)
	await _sleep_out(sleep)
	GameClock.day_started.disconnect(count)
	var saved: Dictionary = SaveSystem.read(SaveSystem.AUTOSAVE)
	check(rollovers.size() == 1 and not saved.is_empty() and GameClock.day_number() == 2,
		"the autosave still fires exactly once over a slept night (rollovers=%d saved=%s)" % [rollovers.size(), not saved.is_empty()])

	main.queue_free()
	await get_tree().process_frame


func _test_polish() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	var p := main.camera.player as Player
	var sleep := world.sleep
	var card := main.get_node("DawnCard") as DawnCard
	var popup: EventDialog = main.hud.event_dialog
	var habitat := world.place_building("habitat", _spot_near(world, "habitat", world.gen.spawn_cell + Vector2i(3, 0))) as Habitat

	# Esc while paused mid-sleep.
	_set_hour(1, BEDTIME)
	GameClock.set_speed_index(1)
	sleep.try_sleep(p, habitat)
	GameClock.set_speed_index(0)  # the pause key
	_press(KEY_ESCAPE)
	await get_tree().process_frame
	var opened: bool = main.pause_menu.is_open
	check(opened or not sleep.is_active(), "Esc while paused mid-sleep opens the pause menu or wakes the player (menu=%s)" % opened)
	main.pause_menu.close()
	sleep.wake()

	# A popup left open over the night (the pause key resumed play under it), then one that is due at 06:00.
	var held: Array[bool] = []
	for left_open: bool in [true, false]:
		while popup.is_open:
			popup.dismiss()
		world.weather_dialog_seen.clear()
		_set_hour(_night_with_dawn_popup(), BEDTIME)
		if left_open:
			popup.enqueue({"key": "test:left_open", "title": "Left open"})
		GameClock.set_speed_index(1)
		sleep.try_sleep(p, habitat)
		await _sleep_out(sleep)
		for i in 3:  # the HUD queues due popups, and the popup takes focus
			await get_tree().process_frame
		var under := card.is_open() and popup.visible
		_press(KEY_SPACE)
		var first_key_to_card := not card.is_open()
		for i in 3:
			await get_tree().process_frame
		held.append(not under and first_key_to_card and popup.is_open and popup.visible)
	check(held == [true, true], "the dawn card and weather popups never stack with the popup hidden underneath (left open=%s due at dawn=%s)" % held)

	main.queue_free()
	await get_tree().process_frame


func _test_keys() -> void:
	var main := await _fresh_shared_run()
	var world: World = main.world
	var p := main.camera.player as Player
	var coop: Coop = main.coop
	var card := main.get_node("DawnCard") as DawnCard
	var habitat := world.place_building("habitat", _spot_near(world, "habitat", world.gen.spawn_cell + Vector2i(3, 0))) as Habitat

	_set_hour(1, BEDTIME)
	GameClock.set_speed_index(1)
	world.sleep.try_sleep(p, habitat)
	await _sleep_out(world.sleep)
	var shown := card.is_open() and coop.can_join()
	_press(KEY_ENTER)
	await get_tree().process_frame
	check(shown and not card.is_open() and coop.picker_index == 0 and coop.players().size() == 1,
		"Enter on the dawn card closes it and adds no player (open=%s choosing=%d)" % [card.is_open(), coop.picker_index])
	coop.cancel_join()

	var bench := world.place_building("bench", _spot_near(world, "bench", world.gen.spawn_cell + Vector2i(-3, 0))) as Decor
	bench.interact(p)
	GameClock.set_speed_index(0)  # the pause key
	var sat := p.is_sitting()
	_press(KEY_ESCAPE)
	await get_tree().process_frame
	check(sat and main.pause_menu.is_open, "Esc while paused and sitting opens the pause menu (sat=%s menu=%s)" % [sat, main.pause_menu.is_open])
	main.pause_menu.close()

	main.queue_free()
	await get_tree().process_frame


func _press(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		get_viewport().push_input(event)


## The first evening whose next 06:00 has a weather popup due, with no storm warning to keep the sleeper up.
func _night_with_dawn_popup() -> int:
	for day in range(2, 80):
		if not Weather.is_on_day(Weather.world_seed, "dust_storm", day + 1) \
				and not Weather.dialog_events(Weather.world_seed, day * Weather.HOURS_PER_DAY + NightSleep.WAKE_HOUR).is_empty():
			return day
	return 0


func _sleep_out(sleep: NightSleep) -> void:
	for i in FRAME_LIMIT:
		if not sleep.is_active():
			return
		await get_tree().process_frame


## The first evening with event `id` within a month. An aurora night must not have a storm warning on it.
func _night_of(id: String) -> int:
	for day in range(2, 40):
		if Weather.is_on_day(Weather.world_seed, id, day) \
				and (id == "dust_storm" or not Weather.is_on_day(Weather.world_seed, "dust_storm", day + 1)):
			return day
	return 0


func _set_hour(day: int, hour: float) -> void:
	GameClock.elapsed = (day - 1 + hour / 24.0 - GameClock.START_TIME) * GameClock.DAY_LENGTH
	GameClock.sync_day()
