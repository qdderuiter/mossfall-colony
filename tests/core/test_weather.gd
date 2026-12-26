extends "res://tests/test_base.gd"
## Weather events.

const STORM := "dust_storm"
const STORM_GOALS: Array[String] = ["build_solar", "build_battery", "night_power"]
const NIGHT_OVER_HOUR := 5.0  # `night_power` is done at 05:00
const STORM_HOUR := 6.0
const WARNING_HOURS := 12.0
const NIGHT_DAY := 6  # the day `night_power` is done in the test; the storm then starts on the next
const SHOWN_HOURS := 9.0  # the ticket's "Storm in 9 h"
const LOOK_DAYS := 40  # days a schedule is compared over


func run() -> bool:
	await _test_weather()
	_test_schedule_cache()
	await _test_sky_events()
	await _test_first_storm()
	await _test_storm_retry()
	return true


## Rare sky events (#254): one check per acceptance bullet.
func _test_sky_events() -> void:
	print("Rare sky events")
	# Same days per seed: worked out twice, with another seed in between so nothing is remembered.
	var first_run := _sky_days(42)
	var other := _sky_days(7)
	check(first_run == _sky_days(42) and first_run != other, "rare sky events fall on the same days per seed (%s)" % [first_run])

	var main := await _fresh_run()
	var world: World = main.world
	var comet_day := Weather.first_day_of(42, "comet")
	_set_hours(Weather.start_hour("comet", comet_day) + 0.5)
	world._process(0.016)
	var dropped := _crystals_on_ground()
	world._process(0.016)
	world._weather_active = []  # the same night starting a second time
	world._process(0.016)
	var again := _crystals_on_ground()
	world.restore(JSON.parse_string(JSON.stringify(world.snapshot())))
	world._weather_active = []
	world._process(0.016)
	check(dropped == 3 and again == 3 and _crystals_on_ground() == 3 and main.goals.is_medal_done("comet_wisher"),
		"a comet's crystals are given once, also after a save and reload (%d, %d, %d)" % [dropped, again, _crystals_on_ground()])

	var solar := world.place_building("solar", _spot_near(world, "solar", world.gen.spawn_cell + Vector2i(-6, 4)))
	var eclipse_day := Weather.first_day_of(42, "eclipse")
	_set_hours(Weather.start_hour("eclipse", eclipse_day) + 1.0)
	var full: float = preload("res://scripts/buildings/solar.gd").MAX_POWER * solar.zone_mult * GameClock.daylight()
	check(is_equal_approx(Weather.solar_mult(42, GameClock.absolute_hours()), 0.4) and is_equal_approx(solar.power_output(), full * 0.4),
		"solar makes 40%% during an eclipse (%.2f of %.2f)" % [solar.power_output(), full])

	GameSession.apply_preset("creative")
	_set_hours(Weather.start_hour("eclipse", eclipse_day) + 1.0)  # a new moment, so nothing is remembered
	var popups := Weather.dialog_events(42, GameClock.absolute_hours()).filter(
		func(e: Dictionary) -> bool: return e.id == "eclipse")
	var body := str(popups[0].body) if not popups.is_empty() else ""
	check(Weather.solar_mult(42, GameClock.absolute_hours()) == 1.0 and body == "No slowdown here."
		and Weather.intensity_now("eclipse") == 1.0,
		"in Creative an eclipse darkens the sky but leaves solar alone (%s)" % body)
	GameSession.apply_preset(GameRules.DEFAULT_PRESET)

	var shown := true
	for id: String in SkyEvents.IDS:
		var day := Weather.first_day_of(42, id)
		var entry: Dictionary = Weather.forecast_for(42, day - 3, 3)[2]
		shown = shown and entry.day == day and entry.primary_id == id
	check(shown, "the forecast shows each rare event 3 days ahead")

	# Old saves: no reward key and a mid-comet clock. Nothing is dropped, and the older events keep their days.
	_set_hours(Weather.start_hour("comet", comet_day) + 0.5)
	var old: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	old.weather.erase("comet_reward")
	old.pickups = []
	world.restore(old)
	world._process(0.016)
	var storm_days := range(1, 40).filter(func(d: int) -> bool: return Weather.is_on_day(42, "dust_storm", d))
	check(_crystals_on_ground() == 0 and world.buildings.size() == old.buildings.size() and storm_days == [6, 9, 14, 17, 21, 25, 27, 32, 38],
		"an old save loads unchanged and keeps its storm days (%s)" % [storm_days])
	GameClock.elapsed = 0.0
	_clear_test_saves()
	await _free_run(main)


## The first dust storm waits for three goals (#932): one check per acceptance bullet.
func _test_first_storm() -> void:
	print("First dust storm")
	var seed_days := _storm_days()
	var calls_before := Weather.new_run_calls
	Weather.new_run_calls = {STORM: Weather.UNCALLED}  # as in the game; the runner turns the wait off for other tests
	GameSession.apply_preset(GameRules.DEFAULT_PRESET)
	var main := await _fresh_run()
	var world: World = main.world
	var tracker: GoalTracker = main.goals
	var line: GoalOverlay = main.hud.goal_overlay

	var none_at_first := _storm_days().is_empty()
	var early := true
	for missing in STORM_GOALS:
		_log_with(tracker, STORM_GOALS.filter(func(id: String) -> bool: return id != missing))
		early = early and _storm_days().is_empty()
	_log_with(tracker, STORM_GOALS.slice(0, 2))
	_set_hours((NIGHT_DAY - 1) * Weather.HOURS_PER_DAY + NIGHT_OVER_HOUR)
	tracker.note("night_powered")
	var start := NIGHT_DAY * Weather.HOURS_PER_DAY + STORM_HOUR
	var called: Dictionary = Weather.called.duplicate()
	var days := _storm_days()
	var later := seed_days.filter(func(d: int) -> bool: return d > NIGHT_DAY + 1)
	var forecast: Dictionary = Weather.forecast(NIGHT_DAY, 1)[0]
	var forecast_ok: bool = forecast.events.any(func(e: Dictionary) -> bool: return e.id == STORM and e.start == STORM_HOUR)
	_set_hours(start - WARNING_HOURS - 1.0)
	_set_hours(start - SHOWN_HOURS)
	var countdown := line._counter(tracker.next_goal())
	var warned: bool = Weather.warning(Weather.world_seed, GameClock.absolute_hours()).get("id", "") == STORM
	_set_hours(start + Weather.RAMP_HOURS)
	var blowing := Weather.storm_now() == 1.0 and line._counter(tracker.next_goal()) == ""
	Weather.call_event(STORM, start - WARNING_HOURS)
	var just_in_time: float = Weather.called[STORM]
	Weather.call_event(STORM, start - WARNING_HOURS + 0.5)
	var too_late: float = Weather.called[STORM]
	check(none_at_first and early and called == {STORM: start} and days == [NIGHT_DAY + 1] + later and forecast_ok
		and tracker.next_goal().id == "storm_survived" and countdown == "Storm in 9 h" and warned
		and blowing and just_in_time == start and too_late == start + Weather.HOURS_PER_DAY,
		"no dust storm before the three goals; done on day %d at 05:00 it starts on day %d at 06:00 and the goal line says '%s' (storm days %s)" % [
			NIGHT_DAY, days[0] if not days.is_empty() else 0, countdown, days])

	Weather.called = called
	_set_hours(start - SHOWN_HOURS)
	var save: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	Weather.called = {}
	world.restore(save.duplicate(true))
	var saved := Weather.called == called and _storm_days() == days
	var stream := SectionStream.new()
	var record := [SectionStream.WEATHER, SectionStream.ONLY, "called"]
	var sent: Dictionary = stream._records(main)[record]
	Weather.called = {STORM: Weather.UNCALLED}  # what a client that joined earlier has
	stream._mirror[[record[0], record[1]]] = {record[2]: sent}
	stream._apply(main, record[0], record[1])
	var mirrored := Weather.called == called
	stream.free()
	var old := save.duplicate(true)
	old.weather.erase("called")
	old.elapsed = 0.0
	old.goals = {}
	world.restore(old.duplicate(true))
	var waits := Weather.is_uncalled(STORM)
	old.weather.seen = {STORM: 1.0}
	world.restore(old.duplicate(true))
	var kept := _storm_days() == seed_days
	old.weather.seen = {}
	_set_hours(Weather.start_hour(STORM, seed_days[0]) + Weather.RAMP_HOURS)
	old.elapsed = GameClock.elapsed
	world.restore(old.duplicate(true))
	var kept_mid_storm := _storm_days() == seed_days and Weather.storm_now() == 1.0
	check(saved and mirrored and waits and kept and kept_mid_storm,
		"the first storm's day is saved and reaches a co-op client; an old save that had a dust storm keeps its days %s, one that had none waits (%s)" % [
			seed_days, [saved, mirrored, waits, kept, kept_mid_storm]])

	var runs := {}
	for run: Array in [["creative", 1.0], ["standard", 0.0], ["standard", 1.0]]:
		GameSession.apply_preset(run[0])
		GameSession.rules["storm_frequency"] = run[1]
		Weather.called = {STORM: Weather.UNCALLED}
		_set_hours(NIGHT_OVER_HOUR)
		_log_with(tracker, STORM_GOALS)
		var optional := Goals.is_optional(Goals.row("storm_survived"))
		runs[run] = [Weather.called == {STORM: Weather.UNCALLED}, optional, tracker.current_chapter(),
			Weather.next_full_hour(Weather.world_seed, STORM, GameClock.absolute_hours()) > 0.0]
	check(runs.values() == [[true, true, 4, true], [true, true, 4, false], [false, false, 3, true]],
		"in Creative or at storm frequency 0 no storm is called and chapter 3 finishes without one ([not called, optional, chapter, a storm to skip to]: %s)" % [runs])

	GameSession.apply_preset(GameRules.DEFAULT_PRESET)
	Weather.new_run_calls = calls_before
	Weather.called = calls_before.duplicate()
	GameClock.elapsed = 0.0
	_clear_test_saves()
	await _free_run(main)


## A storm that did not count says why and is followed by another (#1262): one check per acceptance bullet, then what
## made a storm fail unseen.
func _test_storm_retry() -> void:
	print("Dust storm again")
	var calls_before := Weather.new_run_calls
	Weather.new_run_calls = {STORM: Weather.UNCALLED}
	GameSession.apply_preset(GameRules.DEFAULT_PRESET)
	var main := await _fresh_run()
	var world: World = main.world
	var tracker: GoalTracker = main.goals
	var line: GoalOverlay = main.hud.goal_overlay
	_set_hours((NIGHT_DAY - 1) * Weather.HOURS_PER_DAY + NIGHT_OVER_HOUR)
	_log_with(tracker, STORM_GOALS)

	_blow_storm(main, 1.0, 0.0)
	var no_battery: String = main.hud.message_toast()
	_blow_storm(main, 0.2, 40.0)
	var low_power: String = main.hud.message_toast()
	check(no_battery == "The dust storm did not count: no battery on the power grid. Storm in 35 h"
		and low_power == "The dust storm did not count: power fell below half. Storm in 35 h",
		"a failed storm says that it did not count and why ('%s' | '%s')" % [no_battery, low_power])

	var hours_before := line._counter(tracker.next_goal())
	var save: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	Weather.called = {}
	_set_hours(NIGHT_OVER_HOUR)
	world.restore(save.duplicate(true))
	var hours_after := line._counter(tracker.next_goal())
	var called: Dictionary = Weather.called.duplicate()
	Weather.called = {STORM: GameClock.absolute_hours() + 2.5 * Weather.HOURS_PER_DAY}
	var days_before := line._counter(tracker.next_goal())
	save = JSON.parse_string(JSON.stringify(world.snapshot()))
	Weather.called = {}
	world.restore(save.duplicate(true))
	var days_after := line._counter(tracker.next_goal())
	Weather.called = called
	check(tracker.next_goal().id == "storm_survived" and hours_before == "Storm in 35 h" and hours_after == hours_before
		and days_before == "Storm in 3 days" and days_after == days_before,
		"the open goal counts down to the next storm, the same after saving and loading (%s, %s)" % [hours_after, days_after])

	var longest := 0.0
	var always := true
	for frequency: float in [0.5, 1.0, 2.0]:
		GameSession.rules["storm_frequency"] = frequency
		for first_call: Dictionary in [{STORM: Weather.UNCALLED}, {}]:  # {}: a save from before storms were called
			Weather.called = first_call
			_set_hours(NIGHT_OVER_HOUR)
			tracker.refresh()
			for i in 8:
				_blow_storm(main, 0.2, 40.0)
				var now := GameClock.absolute_hours()
				var wait := Weather.next_start(Weather.world_seed, STORM, now) - now
				always = always and wait > 0.0
				longest = maxf(longest, wait)
	check(always and longest <= 3.0 * Weather.HOURS_PER_DAY,
		"after each of 48 failures at three storm frequencies another storm comes, at most %.0f h later" % longest)
	GameSession.apply_preset(GameRules.DEFAULT_PRESET)

	Weather.called = {STORM: Weather.UNCALLED}
	_set_hours((NIGHT_DAY - 1) * Weather.HOURS_PER_DAY + NIGHT_OVER_HOUR)
	_log_with(tracker, STORM_GOALS)
	_blow_storm(main, 0.2, 40.0)
	var after_first: String = tracker.next_goal().id
	_blow_storm(main, 1.0, 40.0)
	check(after_first == "storm_survived" and tracker.is_done("storm_survived") and tracker.next_goal().id == "first_glass",
		"the first storm fails, the second counts and the next goal is '%s'" % tracker.next_goal().id)

	_log_with(tracker, STORM_GOALS)
	tracker._on_weather_started("jungle_bloom")
	world.power.ratio = 0.2
	tracker._process(0.1)
	_blow_storm(main, 1.0, 40.0)
	check(tracker.is_done("storm_survived"), "low power before the storm, in a bloom that is still on, does not fail it")

	_log_with(tracker, STORM_GOALS)
	_set_hours(Weather.next_start(Weather.world_seed, STORM, GameClock.absolute_hours()) + 1.0)
	world._process(0.0)
	save = JSON.parse_string(JSON.stringify(world.snapshot()))
	world.restore(save.duplicate(true))
	_end_storm(main, 1.0, 40.0)
	check(tracker.is_done("storm_survived"), "a storm that was loaded halfway counts")

	Weather.new_run_calls = calls_before
	Weather.called = calls_before.duplicate()
	GameClock.elapsed = 0.0
	_clear_test_saves()
	await _free_run(main)


## Lets the next dust storm start and end with this grid ratio and battery capacity.
func _blow_storm(main: Node, ratio: float, battery: float) -> void:
	_set_hours(Weather.next_start(Weather.world_seed, STORM, GameClock.absolute_hours()) + 1.0)
	main.world._process(0.0)
	_end_storm(main, ratio, battery)


func _end_storm(main: Node, ratio: float, battery: float) -> void:
	main.world.power.ratio = ratio
	main.world.power.capacity = battery
	main.goals._process(0.1)
	_set_hours(Weather.event_start(Weather.world_seed, STORM, GameClock.absolute_hours()) + float(Weather.EVENTS[STORM].hours) + 0.01)
	main.world._process(0.0)


func _storm_days() -> Array:
	return range(1, LOOK_DAYS).filter(func(day: int) -> bool: return Weather.is_on_day(42, STORM, day))


## Loads a colony log with chapters 1 and 2, the turbine (the storm does not wait for it) and the goals `ids` done.
func _log_with(tracker: GoalTracker, ids: Array) -> void:
	var finished := {}
	for g: Dictionary in Goals.in_chapter(1) + Goals.in_chapter(2):
		finished[g.id] = 1.0
	for id: String in ids + ["build_turbine"]:
		finished[id] = 1.0
	tracker.from_save({"done": finished, "chapters_closed": {}, "medals_done": {}})


func _sky_days(seed_value: int) -> Dictionary:
	var out := {}
	for id: String in SkyEvents.IDS:
		out[id] = range(1, 100).filter(func(d: int) -> bool: return Weather.is_on_day(seed_value, id, d))
	return out


func _set_hours(hours: float) -> void:
	GameClock.elapsed = (hours / 24.0 - GameClock.START_TIME) * GameClock.DAY_LENGTH


func _crystals_on_ground() -> int:
	return get_tree().get_nodes_in_group("pickups").filter(func(p: Pickup) -> bool:
		return p.item_id == SkyEvents.COMET_ITEM and not p.is_queued_for_deletion()).size()


## The schedule is worked out once per seed and setting (#525): switching either never leaves an old answer behind.
func _test_schedule_cache() -> void:
	var old_seed := Weather.world_seed
	var old_seasons := GameSettings.seasons
	var picks_ok := true
	var now_ok := true
	for hours: float in [12.0, 60.5, 107.0, 250.0, 420.0]:
		GameClock.elapsed = (hours / 24.0 - GameClock.START_TIME) * GameClock.DAY_LENGTH
		for with_seasons: bool in [true, false]:
			GameSettings.seasons = with_seasons
			for seed_value: int in [42, 7]:
				Weather.world_seed = seed_value
				for id: String in Weather.EVENTS:
					now_ok = now_ok and Weather.intensity_now(id) == Weather.intensity(seed_value, id, GameClock.absolute_hours())
					var first: int = Weather.EVENTS[id].first_day
					var cycle: int = Weather.EVENTS[id].cycle
					for window in 12:
						var start := first + window * cycle
						picks_ok = picks_ok and Weather.is_on_day(seed_value, id, start + Weather._pick_offset(seed_value, id, window, start, cycle))
	Weather.world_seed = old_seed
	GameSettings.seasons = old_seasons
	GameClock.elapsed = 0.0
	check(picks_ok, "the remembered schedule matches the worked-out one after switching seed and seasons")
	check(now_ok, "event strengths right now follow the clock, the seed and the seasons setting")


## Weather events: deterministic schedule, solar and battery effects, HUD text, haze, colony log goals, saving.
func _test_weather() -> void:
	print("Weather")
	check(Weather.EVENTS.has("dust_storm") and Weather.EVENTS.has("aurora"), "the weather table has a dust storm and an aurora")
	var good := 0
	for id: String in Weather.EVENTS:
		good += 1 if Weather.EVENTS[id].good else 0
	check(good >= 1, "at least one event is a positive one")
	var same := true
	var gap_ok := true
	for seed_value in [1, 7, 42, 1234, 99999]:
		for id: String in Weather.EVENTS:
			var first := Weather.first_day_of(seed_value, id)
			var e: Dictionary = Weather.EVENTS[id]
			same = same and first == Weather.first_day_of(seed_value, id)
			gap_ok = gap_ok and first >= int(e.first_day) and first < int(e.first_day) + int(e.cycle)
			var last := first
			for day in range(first + 1, 60):
				if Weather.is_on_day(seed_value, id, day):
					gap_ok = gap_ok and day - last <= 2 * int(e.cycle) - 1 and day - last >= 1
					last = day
	check(same, "the schedule is the same every time for a seed")
	check(gap_ok, "every event first shows in its first window and never more than 2 cycles apart")
	var days_a := []
	var days_b := []
	for day in range(1, 40):
		if Weather.is_on_day(42, "dust_storm", day):
			days_a.append(day)
		if Weather.is_on_day(43, "dust_storm", day):
			days_b.append(day)
	check(days_a != days_b and days_a.size() >= 6, "another seed has another storm schedule (%s vs %s)" % [days_a, days_b])

	var seed_value := 42
	var storm_day := Weather.first_day_of(seed_value, "dust_storm")
	var storm_start := Weather.start_hour("dust_storm", storm_day)
	var noon := storm_start + 6.0
	check(Weather.intensity(seed_value, "dust_storm", noon) == 1.0, "the storm is at full strength mid-day")
	check(Weather.intensity(seed_value, "dust_storm", storm_start - 0.5) == 0.0, "and not on before it starts")
	check(is_equal_approx(Weather.solar_mult(seed_value, noon), Weather.EVENTS.dust_storm.solar), "a storm multiplies solar output by its row")
	check(Weather.solar_mult(seed_value, storm_start - 1.0) == 1.0, "a clear sky leaves solar alone")
	var warn := Weather.warning(seed_value, storm_start - 11.0)
	check(warn.get("id", "") == "dust_storm" and is_equal_approx(float(warn.in_hours), 11.0), "the warning comes half a day ahead")
	check(Weather.warning(seed_value, storm_start - 13.0).get("id", "") != "dust_storm", "no storm warning more than half a day ahead")
	var warn_text := Weather.status_text(seed_value, storm_start - 11.0)
	check("Dust storm in 11 h" in warn_text and "batteries" in warn_text, "warning text names the storm and the hours (%s)" % warn_text)
	var on_text := Weather.status_text(seed_value, noon)
	check(on_text.begins_with("Dust storm until 19:00"), "the on-now text says when it ends (%s)" % on_text)
	check(Weather.status_text(seed_value, 0.0) == "", "a calm sky has no HUD line")
	check(float(Weather.haze(seed_value, noon).strength) > 0.0 and float(Weather.haze(seed_value, storm_start - 2.0).strength) == 0.0, "a storm brings a haze tint")
	var aurora_day := Weather.first_day_of(seed_value, "aurora")
	var aurora_mid := Weather.start_hour("aurora", aurora_day) + 4.0
	check(Weather.trickle(seed_value, aurora_mid) > 0.0 and Weather.trickle(seed_value, noon) == 0.0, "the aurora trickle-charges batteries only while it is on")
	check(Weather.intensity(seed_value, "aurora", Weather.start_hour("aurora", aurora_day) + 6.0) > 0.0, "an aurora runs past midnight")

	# Forecast (#219): deterministic and matches actual event days for 20 seeds over 30 days.
	var forecast_ok := true
	for s in range(1, 21):
		for d in range(1, 31):
			var fc := Weather.forecast_for(s, d, 3)
			if fc.size() != 3:
				forecast_ok = false
				break
			for i in range(3):
				var target_day := d + i + 1
				var entry: Dictionary = fc[i]
				if int(entry.day) != target_day:
					forecast_ok = false
					break
				var listed_ids: Array[String] = []
				for ev in entry.events:
					listed_ids.append(str(ev.id))
				for id: String in Weather.EVENTS:
					var expected := Weather.is_on_day(s, id, target_day)
					if (id in listed_ids) != expected:
						forecast_ok = false
						break
	check(forecast_ok, "Weather.forecast matches actual event days for 20 seeds over 30 days")
	var old_seed := Weather.world_seed
	Weather.world_seed = 42
	check(Weather.forecast(1, 3) == Weather.forecast_for(42, 1, 3), "Weather.forecast uses world_seed deterministically")
	Weather.world_seed = old_seed
	var storm_fc := Weather.forecast_for(42, storm_day - 1, 1)[0]
	var tip := Weather.forecast_tooltip(storm_fc)
	check("06:00" in tip and "solar 30%" in tip and "grow 100%" in tip, "forecast tooltip lists start hour, solar and grow effects (%s)" % tip)
	var empty_tip := Weather.forecast_tooltip({"day": 1, "events": [], "primary_id": ""})
	check("Clear sky" in empty_tip and "solar 100%" in empty_tip, "empty forecast day shows clear sky tooltip (%s)" % empty_tip)

	var wl := WorldLight.new()
	add_child(wl)
	wl.set_daylight(1.0)
	var clear_energy := wl.sun.light_energy
	wl.set_haze(Color(0.78, 0.46, 0.22), 0.75)
	check(wl.sun.light_energy < clear_energy and wl.sun.light_color.r > wl.sun.light_color.b, "haze dims and warms the sun")
	wl.set_haze(Color.WHITE, 0.0)
	check(is_equal_approx(wl.sun.light_energy, clear_energy), "clearing the haze restores the sun")
	wl.queue_free()

	var main := await _fresh_run(["world", "players", "goals"])
	var world: World = main.world
	check(Weather.world_seed == 42, "the world sets the weather seed")
	var solar := world.place_building("solar", _spot_near(world, "solar", world.gen.spawn_cell + Vector2i(-6, 4)))
	var battery := world.place_building("battery", _spot_near(world, "battery", world.gen.spawn_cell + Vector2i(-6, 8)))
	GameClock.elapsed = (noon / 24.0 - GameClock.START_TIME) * GameClock.DAY_LENGTH
	var stormy := solar.power_output()
	var base_out: float = preload("res://scripts/buildings/solar.gd").MAX_POWER * solar.zone_mult
	check(is_equal_approx(stormy, base_out * float(Weather.EVENTS.dust_storm.solar)), "a solar panel makes 30%% in a storm (%.2f of %.2f)" % [stormy, base_out])
	world.power.update(world.buildings.values(), 0.0)
	check("Solar 30%" in world.power.summary(), "the power readout shows the solar drop (%s)" % world.power.summary())
	GameClock.elapsed = (aurora_mid / 24.0 - GameClock.START_TIME) * GameClock.DAY_LENGTH
	world.power.stored = 0.0
	world.power.update(world.buildings.values(), 10.0)
	check(world.power.stored > 0.0 and "Solar" not in world.power.summary(), "an aurora night charges the battery a little (%.1f)" % world.power.stored)

	# The colony log: surviving a storm with a battery ticks its goal, an aurora its medal.
	var tracker: GoalTracker = main.goals
	check(Goals.row("storm_survived").check.name == "storm_survived" and Medals.row("aurora_gazer").check.name == "aurora_seen", "the colony log lists the storm goal and the aurora medal")
	world.weather_started.emit("dust_storm")
	world.power.ratio = 1.0
	tracker._process(0.1)
	world.weather_ended.emit("dust_storm")
	check(int(tracker.progress.get("storm_survived", 0)) == 1, "a storm with a battery and power above half ticks its goal")
	world.weather_started.emit("dust_storm")
	world.power.ratio = 0.2
	tracker._process(0.1)
	world.power.ratio = 1.0
	world.weather_ended.emit("dust_storm")
	check(int(tracker.progress.get("storm_survived", 0)) == 1, "a storm that browned the grid out does not")
	tracker.medals_done.erase("aurora_gazer")
	tracker.medal_progress.erase("aurora_gazer")
	world.weather_started.emit("aurora")
	tracker._process(0.1)
	world.weather_ended.emit("aurora")
	tracker.refresh()
	check(tracker.is_medal_done("aurora_gazer"), "an aurora over a battery earns its medal")

	# Saving: the tally round-trips through JSON; version 2 saves without it still load.
	world.weather_seen = {"dust_storm": 2, "aurora": 1}
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	check(parsed.version == World.SAVE_VERSION and parsed.weather.seen.dust_storm == 2, "the snapshot carries the weather tally")
	world.weather_seen = {}
	world.restore(parsed)
	check(int(world.weather_seen.get("dust_storm", 0)) == 2 and int(world.weather_seen.get("aurora", 0)) == 1, "the weather tally restores")
	var old := parsed.duplicate(true)
	old.erase("weather")
	old["version"] = 2
	world.restore(old)
	check(world.weather_seen.is_empty() and world.buildings.size() == parsed.buildings.size(), "a version 2 save without weather still loads")
	check(solar != null and battery != null, "weather test buildings were placed")
	await _free_run(main)
