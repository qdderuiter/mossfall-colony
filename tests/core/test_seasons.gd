extends "res://tests/test_base.gd"
## Seasons (#241): the calendar, its multipliers, the tint blend, the setting, the weather mix and legacy saves.

const YEAR_DAYS := 32  # four seasons of 8 days
const BALANCE_SEEDS := 20
const MIN_SEASON_SOLAR := 0.75  # the weakest sun a colony may have to plan around
const TINT_STEP_LIMIT := 0.05  # largest colour change between two samples 15 minutes apart at the boundary
const QUARTER_HOUR := 0.25


func run() -> bool:
	_test_calendar()
	_test_multipliers()
	_test_tint_blend()
	_test_toggle_off()
	_test_balance()
	_test_legacy_save()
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
	var old_tint: Color = Seasons.SEASONS[0].tint
	var new_tint: Color = Seasons.SEASONS[1].tint
	var starts_old := Seasons.tint_at(boundary).is_equal_approx(old_tint) and Seasons.tint_at(boundary - 1.0).is_equal_approx(old_tint)
	var ends_new := Seasons.tint_at(boundary + Seasons.BLEND_HOURS).is_equal_approx(new_tint)
	var smooth := true
	var previous := Seasons.tint_at(boundary - QUARTER_HOUR)
	var at := boundary
	while at <= boundary + Seasons.BLEND_HOURS + 1.0:
		var current := Seasons.tint_at(at)
		smooth = smooth and absf(current.r - previous.r) < TINT_STEP_LIMIT and absf(current.b - previous.b) < TINT_STEP_LIMIT
		previous = current
		at += QUARTER_HOUR
	check(starts_old and ends_new and smooth, "the tint eases from the old season's to the new one's over the first game day with no jump")


func _test_toggle_off() -> void:
	print("Seasons: setting")
	_at_hour(_noon_of(26))
	GameSettings.seasons = false
	var neutral := is_equal_approx(Seasons.solar_mult_now(), 1.0) and is_equal_approx(Seasons.grow_mult_now(), 1.0)
	var lush_look := Seasons.tint_now().is_equal_approx(Color.WHITE) and Seasons.chip_now() == "" and TopBar.make_model(26, 0, null).season_text == ""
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
	return day == first + window * cycle + Weather._mix(seed_value, id, window) % cycle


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


func _test_legacy_save() -> void:
	print("Seasons: saves")
	var legacy_day := 20  # a save from before seasons stores only elapsed game seconds
	GameClock.elapsed = (float(legacy_day - 1) - GameClock.START_TIME) * GameClock.DAY_LENGTH + GameClock.DAY_LENGTH * 0.5
	GameClock.sync_day()
	check(GameClock.day_number() == legacy_day and Seasons.id_at(GameClock.day_number()) == "amber" and Seasons.chip_now() == "Amber 4/8", "an older save lands in the right season from its day alone (%s)" % Seasons.chip_now())
	_at_hour(0.0)
