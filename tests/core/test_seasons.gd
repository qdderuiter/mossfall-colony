extends "res://tests/test_base.gd"
## Seasons (#241): the calendar, its multipliers, the tint blend, the setting, the weather mix and legacy saves.

const YEAR_DAYS := 32  # four seasons of 8 days
const BALANCE_SEEDS := 20
const MIN_SEASON_SOLAR := 0.75  # the weakest sun a colony may have to plan around
const BLEND_STEP_LIMIT := 0.05  # largest change of the blend factor between two samples 15 minutes apart
const QUARTER_HOUR := 0.25
const GOALS_TO_REACH := 11  # the opening goals every season must leave reachable
const FROST_DAY := 26


func run() -> bool:
	_test_calendar()
	_test_multipliers()
	_test_tint_blend()
	_test_toggle_off()
	_test_balance()
	_test_goals_reachable()
	_test_legacy_save()
	_test_weather_schedule_shape()
	await _test_shipped_path()
	return true


## Puts the game clock on absolute game hour `hours` without announcing a new day.
func _at_hour(hours: float) -> void:
	GameClock.elapsed = (hours / Seasons.HOURS_PER_DAY - GameClock.START_TIME) * GameClock.DAY_LENGTH
	GameClock.sync_day()


## Absolute hour of noon on game day `day`.
func _noon_of(day: int) -> float:
	return float(day - 1) * Seasons.HOURS_PER_DAY + 12.0


func _test_calendar() -> void:
	print("Seasons: calendar")
	var order: Array[String] = ["blossom", "lush", "amber", "frost"]
	var right := true
	for day in range(1, 41):
		var expected: String = order[((day - 1) / 8) % 4]
		right = right and Seasons.id_at(day) == expected
	check(right, "season_at returns the right season for 40 days (blossom, lush, amber, frost, then blossom again)")
	check(Seasons.id_at(8) == "blossom" and Seasons.id_at(9) == "lush" and Seasons.id_at(33) == "blossom", "seasons change on days 9, 17, 25 and 33")
	check(Seasons.chip_text(11) == "Lush 3/8", "the HUD chip names the season and its day (%s)" % Seasons.chip_text(11))


func _test_multipliers() -> void:
	print("Seasons: multipliers")
	check(is_equal_approx(Seasons.grow_mult(10), 1.25) and is_equal_approx(Seasons.grow_mult(26), 0.5), "crops grow x1.25 in lush and x0.5 in frost")
	check(Seasons.solar_mult(26) < Seasons.solar_mult(18) and Seasons.solar_mult(18) < Seasons.solar_mult(10), "the sun is strongest in lush and weakest in frost")
	var frost_noon := _noon_of(26)
	_at_hour(frost_noon)
	var applied := is_equal_approx(Weather.solar_mult_now(), Weather.solar_mult(Weather.world_seed, frost_noon) * Seasons.solar_mult(26))
	check(applied and is_equal_approx(Seasons.grow_mult_now(), 0.5), "the clock's season scales solar output and crop growth")
	check(is_equal_approx(Crops.growth_rate(1.0, 0.0, 0.0, 0.0, Seasons.grow_mult(26)), 0.5) \
		and is_equal_approx(Crops.growth_rate(1.0, 0.0, 0.0, 0.0), 1.0), "a garden plot's growth rate takes the season's multiplier")
	_at_hour(0.0)


func _test_tint_blend() -> void:
	print("Seasons: tint blend")
	var boundary := float(Seasons.DAYS_PER_SEASON) * Seasons.HOURS_PER_DAY  # start of day 9
	var ends_right := is_zero_approx(Seasons.blend_at(boundary)) and is_equal_approx(Seasons.blend_at(boundary + Seasons.BLEND_HOURS), 1.0)
	var smooth := true
	var rising := true
	var previous := Seasons.blend_at(boundary)
	var at := boundary + QUARTER_HOUR
	while at <= boundary + Seasons.BLEND_HOURS:
		var current := Seasons.blend_at(at)
		smooth = smooth and absf(current - previous) < BLEND_STEP_LIMIT
		rising = rising and current >= previous
		previous = current
		at += QUARTER_HOUR
	check(ends_right and smooth and rising, "the tint blend factor rises from 0 to 1 over the first game day of a season in small steps")


func _test_toggle_off() -> void:
	print("Seasons: setting")
	_at_hour(_noon_of(FROST_DAY))
	GameSettings.seasons = false
	var neutral := is_equal_approx(Seasons.solar_mult_now(), 1.0) and is_equal_approx(Seasons.grow_mult_now(), 1.0)
	var lush_look: bool = Seasons.chip_now() == "" and StatusBlock.make_model(26, 0, null).season_text == ""
	var sky_only := is_equal_approx(Weather.solar_mult_now(), Weather.solar_mult(Weather.world_seed, _noon_of(26)))
	var plain_pick := true
	for day in range(1, YEAR_DAYS + 1):  # off: every event day matches what the plain pick (no weighting) gives
		for id: String in Weather.EVENTS:
			plain_pick = plain_pick and Weather.is_on_day(7, id, day) == _plain_is_on_day(7, id, day)
	GameSettings.seasons = true
	check(neutral and lush_look and sky_only and plain_pick, "turning seasons off removes the tint, multipliers, chip and weather weights")
	check(Seasons.chip_now() != "" and Seasons.solar_mult_now() < 1.0, "turning them back on restores the frost effects")
	_at_hour(0.0)


## The pre-seasons schedule rule, restated: one day per cycle window, picked by the seed alone.
func _plain_is_on_day(seed_value: int, id: String, day: int) -> bool:
	var e: Dictionary = Weather.EVENTS[id]
	var first: int = e.first_day
	if day < first:
		return false
	var cycle: int = e.cycle
	var window := (day - first) / cycle
	var offset := 0 if e.get("fixed", false) else Weather._mix(seed_value, id, window) % cycle
	return day == first + window * cycle + offset


func _test_balance() -> void:
	print("Seasons: balance")
	var sun_ok := true
	for day in range(1, YEAR_DAYS + 1):
		sun_ok = sun_ok and Seasons.solar_mult(day) >= MIN_SEASON_SOLAR and Seasons.grow_mult(day) > 0.0
	var events_ok := true
	for seed_value in range(1, BALANCE_SEEDS + 1):
		for id: String in Weather.EVENTS:
			var cycle: int = Weather.EVENTS[id].cycle
			var last := Weather.first_day_of(seed_value, id)
			events_ok = events_ok and last > 0
			for day in range(last + 1, YEAR_DAYS * 2):
				if Weather.is_on_day(seed_value, id, day):
					events_ok = events_ok and day - last <= 2 * cycle - 1
					last = day
	check(sun_ok and events_ok, "20 seeds: every season keeps solar at 75 percent or more and every weather event still comes within its cycle limit")


## The first `GOALS_TO_REACH` goals in every season: each is a collect, make, build, cable or crop goal that needs no
## particular weather, and what a season can change (solar output, crop growth) never drops to zero.
func _test_goals_reachable() -> void:
	print("Seasons: goals")
	var weather_free := true
	var crops_needed := false
	for goal in Goals.GOALS.slice(0, GOALS_TO_REACH):
		var check_row: Dictionary = goal.check
		var kind: String = check_row.kind
		var is_crop: bool = kind == "event" and check_row.name == "harvest"
		crops_needed = crops_needed or is_crop
		weather_free = weather_free and (kind in ["collect", "make", "build", "build_any", "grid"] or kind == "event" and (is_crop or check_row.name == Goals.STORED_PLATE))
	var every_season := true
	for season in Seasons.SEASONS:
		every_season = every_season and float(season.solar) > 0.0 and float(season.grow) > 0.0
	check(weather_free and crops_needed and every_season, "the first %d goals stay reachable in every season (no weather goal, solar and crop growth stay above zero)" % GOALS_TO_REACH)


## Flipping the setting never changes how many event days a window holds, so no window loses or gains its event.
func _test_weather_schedule_shape() -> void:
	print("Seasons: weather schedule")
	var one_per_window := true
	for enabled: bool in [true, false]:
		GameSettings.seasons = enabled
		for id: String in Weather.EVENTS:
			var first: int = Weather.EVENTS[id].first_day
			var cycle: int = Weather.EVENTS[id].cycle
			for window in 8:
				var days := 0
				for offset in cycle:
					days += 1 if Weather.is_on_day(7, id, first + window * cycle + offset) else 0
				one_per_window = one_per_window and days == 1
	GameSettings.seasons = true
	check(one_per_window, "with seasons on or off every weather window still holds exactly one event day")


func _test_legacy_save() -> void:
	print("Seasons: saves")
	var legacy_day := 20  # a save from before seasons stores only elapsed game seconds
	GameClock.elapsed = (float(legacy_day - 1) - GameClock.START_TIME) * GameClock.DAY_LENGTH + GameClock.DAY_LENGTH * 0.5
	GameClock.sync_day()
	check(GameClock.day_number() == legacy_day and Seasons.id_at(GameClock.day_number()) == "amber" and Seasons.chip_now() == "Amber 4/8", "an older save lands in the right season from its day alone (%s)" % Seasons.chip_now())
	_at_hour(0.0)


## The season on the real status block and the season tint on the real terrain, with seasons on.
func _test_shipped_path() -> void:
	print("Seasons: shipped path")
	var main := await _fresh_run()
	_at_hour(_noon_of(FROST_DAY))
	var bar: StatusBlock = main.hud.status_block
	bar._process(0.0)
	check(bar._model.season_text == Seasons.chip_text(FROST_DAY) and bar._lay.has("season_y"), "the status block shows the season under the clock (%s)" % bar._model.season_text)
	var terrain: TerrainView = main.world.terrain_view
	main.world._process(0.0)
	var frost_tint: Vector3 = terrain.material.get_shader_parameter("season_tint")
	GameSettings.seasons = false
	main.world._process(0.0)
	var off_tint: Vector3 = terrain.material.get_shader_parameter("season_tint")
	GameSettings.seasons = true
	check(frost_tint != off_tint, "the terrain shader's season tint is set from the season and changes when seasons are off")
	main.queue_free()
	_at_hour(0.0)
