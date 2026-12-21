extends "res://tests/test_base.gd"
## Event dialog (#442): queuing, pause/resume on OK/Esc, compact reopen chip, save/load dedupe.


func run() -> bool:
	await _test_event_dialog()
	return true


func _test_event_dialog() -> void:
	print("Event dialog (#442)")
	var dlg := EventDialog.new()
	add_child(dlg)
	var prev_speed := GameClock.speed_index
	GameClock.set_speed_index(1)

	# 1. Enqueue two concurrent events: only one displays at a time, second stays queued.
	var ev1 := {"key": "fog:2:start", "title": "Morning fog", "body": "Hard to see far.", "icon": "☁"}
	var ev2 := {"key": "meteor_shower:4:warn", "title": "Meteor shower approaching", "body": "A rare deposit lands near the base.", "icon": "✦"}
	check(dlg.enqueue(ev1), "first event dialog opens")
	check(dlg.is_open and dlg.visible and dlg.current_event.key == "fog:2:start", "dialog shows first event")
	check(GameClock.speed_index == 0, "opening an event dialog pauses GameClock")
	check(dlg.enqueue(ev2), "second concurrent event queues cleanly")
	check(dlg.current_event.key == "fog:2:start" and dlg.queue.size() == 1, "concurrent events queue instead of stacking")

	# 2. Deduplication: same key is ignored.
	check(not dlg.enqueue(ev1), "duplicate occurrence key is ignored")

	# 3. Dismiss advances queue while staying paused, second dismiss resumes previous speed.
	dlg.dismiss()
	check(dlg.is_open and dlg.current_event.key == "meteor_shower:4:warn" and GameClock.speed_index == 0,
		"dismissing advances queue and stays paused")
	dlg.dismiss()
	check(not dlg.is_open and not dlg.visible and GameClock.speed_index == 1,
		"dismissing final event closes dialog and resumes previous speed")

	# 4. Reopen last event works cleanly (compact icon chip).
	check(dlg.reopen_last() and dlg.is_open and dlg.current_event.key == "meteor_shower:4:warn",
		"reopen_last shows the most recent event again")
	dlg.dismiss()

	# 4b. Opening while already paused keeps the game paused on dismiss.
	GameClock.set_speed_index(0)
	check(dlg.enqueue({"key": "pause_test:1:start", "title": "Paused test", "body": "Stays paused.", "icon": "●"}),
		"dialog opens while already paused")
	dlg.dismiss()
	check(not dlg.is_open and GameClock.speed_index == 0,
		"dismissing preserves pause when game was already paused")
	GameClock.set_speed_index(1)

	# 5. Save/load round trip prevents re-showing seen events (including World.snapshot/restore).
	var saved: Array = JSON.parse_string(JSON.stringify(dlg.to_save()))
	var dlg2 := EventDialog.new()
	add_child(dlg2)
	dlg2.from_save(saved)
	check(not dlg2.enqueue(ev1) and not dlg2.enqueue(ev2),
		"shown occurrence keys survive save/load and do not re-trigger")

	var main := await _fresh_run()
	var world: World = main.world
	var dlg3 := EventDialog.new()
	add_child(dlg3)
	dlg3.shown_keys = world.weather_dialog_seen
	check(dlg3.enqueue({"key": "rain:3:start", "title": "Soft rain", "body": "Water everywhere.", "icon": "☁"}),
		"dialog records occurrence key into world.weather_dialog_seen")
	dlg3.dismiss()
	var snap: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	world.restore(snap)
	var dlg4 := EventDialog.new()
	add_child(dlg4)
	dlg4.shown_keys = world.weather_dialog_seen
	check(not dlg4.enqueue({"key": "rain:3:start", "title": "Soft rain", "body": "Water everywhere.", "icon": "☁"}),
		"world.snapshot/restore persists weather_dialog_seen and suppresses repeat dialogs")
	dlg3.queue_free()
	dlg4.queue_free()

	# 5b. Pressing Esc (p1_cancel) closes EventDialog and resumes speed without opening PauseMenu.
	GameClock.set_speed_index(1)
	var hud_dlg: EventDialog = main.hud.event_dialog
	check(hud_dlg.enqueue({"key": "esc_test:1:warn", "title": "Esc test", "body": "Press Esc.", "icon": "✦"}, true),
		"live HUD event dialog opens for Esc test")
	var esc := InputEventAction.new()
	esc.action = "p1_cancel"
	esc.pressed = true
	Input.parse_input_event(esc)
	await get_tree().process_frame
	check(not hud_dlg.is_open and not main.pause_menu.is_open and GameClock.speed_index == 1,
		"Esc closes EventDialog and resumes game without opening PauseMenu")
	main.queue_free()

	# 6. Weather.dialog_events returns warning/start entries with occurrence keys.
	var found_warn := false
	for h in range(0, 24 * 8):
		var evs := Weather.dialog_events(42, float(h))
		for e: Dictionary in evs:
			if e.has("key") and e.has("title") and e.has("body"):
				found_warn = true
				break
		if found_warn:
			break
	check(found_warn, "Weather.dialog_events produces structured event entries")

	dlg.queue_free()
	dlg2.queue_free()
	GameClock.set_speed_index(prev_speed)
	await get_tree().process_frame
