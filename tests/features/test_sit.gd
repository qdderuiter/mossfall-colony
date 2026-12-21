extends "res://tests/test_base.gd"
## #255: sit on benches and bonfires, 4x dusk time, settler social mood/bark, camera zoom, storm block.


func run() -> bool:
	print("Sit on benches")
	await _test_sit()
	await _test_reload_while_seated()
	return true


func _test_sit() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	var p := main.camera.player as Player
	var cam: CameraRig = main.camera
	var colony := world.colony

	# Pick a calm midday hour on Day 1 (before any dust_storm can occur; first_day = 3).
	_set_hour(1, 12.0)
	GameClock.set_speed_index(1)

	var bench_cell := _spot_near(world, "bench", world.gen.spawn_cell + Vector2i(3, 0))
	var bench := world.place_building("bench", bench_cell) as Decor
	var bonfire_cell := _spot_near(world, "bonfire", world.gen.spawn_cell + Vector2i(6, 0))
	var bonfire := world.place_building("bonfire", bonfire_cell) as Bonfire

	# 1. Sit and stand transitions work and never trap the player (bench, bonfire, removal).
	var bench_msg := bench.interact(p)
	var sat_bench := p.is_sitting() and p.sitting_on == bench and bench_msg.begins_with("Sitting")
	var p1_msg_ok := bench_msg.contains("E for 4x") and not bench_msg.contains("R ")
	p.stand()
	var stood_bench := not p.is_sitting() and p.sitting_on == null
	var fire_msg := bonfire.interact(p)
	var sat_fire := p.is_sitting() and p.sitting_on == bonfire and fire_msg.begins_with("Sitting")
	world.remove_building(bonfire.cell)
	p._physics_process(0.016)
	var freed_on_remove := not p.is_sitting() and p.sitting_on == null
	check(sat_bench and stood_bench and sat_fire and freed_on_remove and Decor.is_seat_id("hot_spring"),
		"sit and stand transitions work on bench and bonfire and never trap the player (bench=%s stood=%s fire=%s freed=%s)" % [sat_bench, stood_bench, sat_fire, freed_on_remove])

	# 2. Time speed returns to the previous value on stand (dusk 4x auto-enable and explicit toggle).
	GameClock.set_speed_index(2)  # 2x speed before sitting
	_set_hour(1, 18.0)  # dusk hour
	var dusk_msg := bench.interact(p)
	var dusk_msg_ok := dusk_msg.contains("E toggles") and not dusk_msg.contains("R ")
	var during_dusk_speed := GameClock.speed()
	var during_ff := p.sit_fast_forward
	p.stand()
	var restored_speed := GameClock.speed()
	var restored_idx := GameClock.speed_index
	check(during_ff and is_equal_approx(during_dusk_speed, Player.SIT_TIME_SCALE)
		and restored_idx == 2 and is_equal_approx(restored_speed, 2.0),
		"time speed jumps to %.1fx at dusk and returns to previous value on stand (during=%.1f after=%.1f)" % [Player.SIT_TIME_SCALE, during_dusk_speed, restored_speed])
	check(p1_msg_ok and dusk_msg_ok,
		"sit message names the `next` key instead of R (day=%s dusk=%s)" % [bench_msg, dusk_msg])

	# 2b. Co-op: two players seated at dusk; first standing keeps 4x, second standing restores previous speed.
	GameClock.set_speed_index(2)
	_set_hour(1, 18.0)
	var p2 := main.spawn_player(2, Color.WHITE, Color.CYAN) as Player
	var bench2_cell := _spot_near(world, "bench", bench.cell + Vector2i(2, 0))
	var bench2 := world.place_building("bench", bench2_cell) as Decor
	bench.interact(p)
	var p2_dusk_msg := bench2.interact(p2)
	var p2_msg_ok := p2_dusk_msg.contains("PageDown toggles") and not p2_dusk_msg.contains("R ")
	var both_speed := GameClock.speed()
	p.stand()
	var after_p1_stands := GameClock.speed()
	p2.stand()
	var after_p2_stands := GameClock.speed()
	check(p2_msg_ok and is_equal_approx(both_speed, Player.SIT_TIME_SCALE)
		and is_equal_approx(after_p1_stands, Player.SIT_TIME_SCALE)
		and GameClock.speed_index == 2 and is_equal_approx(after_p2_stands, 2.0),
		"co-op speed override stays 4x until the last seated player stands (both=%.1f p1_stood=%.1f p2_stood=%.1f p2_msg=%s)" % [both_speed, after_p1_stands, after_p2_stands, p2_dusk_msg])

	# 2c. Event pause/resume while seated at dusk keeps 4x override and restores pre-sit speed only on last stand.
	GameClock.set_speed_index(2)
	_set_hour(1, 18.0)
	bench.interact(p)
	bench2.interact(p2)
	GameClock.pause_for_event("Test event")
	var paused_ok := GameClock.is_paused() and is_equal_approx(GameClock.speed(), 0.0)
	GameClock.resume_from_pause()
	var resumed_speed := GameClock.speed()
	var resumed_flags := p.sit_fast_forward and p2.sit_fast_forward
	p.stand()
	var resumed_p1_stood := GameClock.speed()
	p2.stand()
	var resumed_p2_stood := GameClock.speed()
	var resumed_idx := GameClock.speed_index
	check(paused_ok and is_equal_approx(resumed_speed, Player.SIT_TIME_SCALE) and resumed_flags
		and is_equal_approx(resumed_p1_stood, Player.SIT_TIME_SCALE)
		and resumed_idx == 2 and is_equal_approx(resumed_p2_stood, 2.0),
		"pause/resume keeps 4x override while seated until last stand (paused=%s resumed=%.1f flags=%s p1_stood=%.1f p2_stood=%.1f idx=%d)" % [paused_ok, resumed_speed, resumed_flags, resumed_p1_stood, resumed_p2_stood, resumed_idx])

	# 3. Mood bonus (+1 social) applied once per hour and triggers a bark near settlers.
	_set_hour(1, 12.0)
	GameClock.set_speed_index(1)
	var hab_cell := _spot_near(world, "habitat", bench.cell + Vector2i(2, 0))
	var hab := world.place_building("habitat", hab_cell) as Habitat
	var st := colony.spawn_settler(hab)
	st.at_home = false
	st.global_position = bench.global_position + Vector2(World.TILE * 0.5, 0.0)
	var base_mood := Mood.score(st)
	var barks_seen: Array[String] = []
	var on_bark := func(_s: Settler, text: String) -> void: barks_seen.append(text)
	p.settler_bark_requested.connect(on_bark)
	bench.interact(p)
	var after_first := Mood.score(st)
	p.stand()
	bench.interact(p)
	var after_second_same_hour := Mood.score(st)
	p.stand()
	var social_count := Mood.thoughts(st).filter(func(t: Dictionary) -> bool: return t.id == "social_sit").size()
	_set_hour(1, 13.5)  # next hour
	var applied_next_hour := st.apply_social_sit()
	p.settler_bark_requested.disconnect(on_bark)
	check(after_first == base_mood + 1 and after_second_same_hour == after_first and social_count == 1
		and applied_next_hour and not barks_seen.is_empty(),
		"mood bonus (+1 social) applies once per hour and triggers a bark (base=%d first=%d second=%d barks=%d)" % [base_mood, after_first, after_second_same_hour, barks_seen.size()])

	# 4. Camera eases to 1.1x while sitting and restores base zoom on stand.
	_set_hour(1, 12.0)
	cam.base_zoom = 1.25
	cam.snap_to_target()
	var start_zoom := cam.zoom
	bench.interact(p)
	for _i in 60:
		cam._process(0.05)
	var sit_zoom := cam.zoom
	p.stand()
	for _i in 60:
		cam._process(0.05)
	var end_zoom := cam.zoom
	check(is_equal_approx(sit_zoom, start_zoom * CameraRig.SIT_ZOOM) and is_equal_approx(end_zoom, start_zoom),
		"camera eases to %.2fx while sitting and restores zoom on stand (start=%.3f sit=%.3f end=%.3f)" % [CameraRig.SIT_ZOOM, start_zoom, sit_zoom, end_zoom])

	# 5. Does not allow sitting during a storm warning.
	var storm_day := Weather.first_day_of(world.gen.seed_value, "dust_storm")
	var storm_warn_hour := Weather.start_hour("dust_storm", storm_day) - 2.0
	GameClock.elapsed = (storm_warn_hour / 24.0 - GameClock.START_TIME) * GameClock.DAY_LENGTH
	var warn_msg := bench.interact(p)
	var blocked_during_warn := not p.is_sitting() and Player.is_storm_warning() and warn_msg.contains("Storm")
	check(blocked_during_warn,
		"does not allow sitting during a storm warning (day=%d msg=%s)" % [storm_day, warn_msg])

	GameClock.set_speed_index(0)
	main.queue_free()
	await get_tree().process_frame


func _set_hour(day: int, hour: float) -> void:
	GameClock.elapsed = (day - 1 + hour / 24.0 - GameClock.START_TIME) * GameClock.DAY_LENGTH
	GameClock.sync_day()


## Loading a save while seated frees the old Player without stand(); the new run must start at normal speed.
func _test_reload_while_seated() -> void:
	var old_run := await _fresh_run()
	var old_world: World = old_run.world
	var old_player := old_run.camera.player as Player
	_set_hour(1, 18.0)
	GameClock.set_speed_index(1)
	var bench := old_world.place_building("bench", _spot_near(old_world, "bench", old_world.gen.spawn_cell + Vector2i(3, 0))) as Decor
	bench.interact(old_player)
	var seated_speed := GameClock.speed()
	old_run.queue_free()
	await get_tree().process_frame
	var new_run := await _fresh_run()
	GameClock.set_speed_index(1)
	check(is_equal_approx(seated_speed, Player.SIT_TIME_SCALE) and is_equal_approx(GameClock.speed(), 1.0),
		"a new run after loading while seated starts at normal speed (seated=%.1f new=%.1f)" % [seated_speed, GameClock.speed()])
	GameClock.set_speed_index(0)
	new_run.queue_free()
	await get_tree().process_frame
