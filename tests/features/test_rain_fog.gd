extends "res://tests/test_base.gd"
## Rain and fog.


func run() -> bool:
	await _test_rain_and_fog()
	return true


## Sets the clock to absolute game hour `hours` (see `GameClock.absolute_hours`).
func _jump_to_hour(hours: float) -> void:
	GameClock.elapsed = (hours / 24.0 - GameClock.START_TIME) * GameClock.DAY_LENGTH


## The days up to day 40 on which event `id` falls for `seed_value`.
func _event_days(seed_value: int, id: String) -> Array[int]:
	var days: Array[int] = []
	for day in range(1, 41):
		if Weather.is_on_day(seed_value, id, day):
			days.append(day)
	return days


## Rain, morning fog and the clear spell (#218): schedule, multipliers, water refill and what they look like.
func _test_rain_and_fog() -> void:
	print("Rain and fog")
	var ids := ["rain", "fog", "clear_spell"]
	var first_run := {}
	var main := await _fresh_run(["world", "players", "goals"])
	for id: String in ids:
		first_run[id] = _event_days(Weather.world_seed, id)
	main.queue_free()
	await get_tree().process_frame
	main = await _fresh_run()
	for id: String in ids:
		check(not first_run[id].is_empty() and _event_days(Weather.world_seed, id) == first_run[id],
			"%s falls on the same days in a second run of the seed (%s)" % [id, first_run[id].slice(0, 5)])
	var quiet := true
	for seed_value in [1, 7, 42, 1234, 99999]:
		for hour in 24:
			quiet = quiet and Weather.active_ids(seed_value, hour).is_empty()
	check(quiet, "no event strikes before day 2")

	var rain: Dictionary = Weather.EVENTS.rain
	check(rain.first_day == 2 and rain.cycle == 3 and rain.hours == 8.0, "rain: first day 2, cycle 3, 8 hours")
	check(rain.solar == 0.6 and rain.grow == 1.25 and rain.water == 1, "rain: solar 0.6, grow 1.25, 1 water per hour")
	var fog: Dictionary = Weather.EVENTS.fog
	check(fog.hours == 6.0 and fog.start == 5.0 and fog.haze == Color.WHITE and fog.haze_strength == 0.5,
		"fog: 6 hours from dawn, white haze 0.5")
	check(fog.solar == 1.0 and fog.get("grow", 1.0) == 1.0 and fog.trickle == 0.0, "fog has no gameplay penalty")
	check(Weather.EVENTS.clear_spell.solar == 1.15, "clear spell: solar 1.15")
	# A day on which only the one event is on, so its multiplier stands alone.
	for id: String in ids:
		var mid := -1.0
		for day in _event_days(42, id):
			var hour := Weather.start_hour(id, day) + 3.0
			# A distress signal changes neither sun nor growth, so it may share the hour.
			if Weather.active_ids(42, hour).filter(func(other: String) -> bool: return other != "distress_signal") == [id]:
				mid = hour
				break
		check(mid > 0.0 and is_equal_approx(Weather.solar_mult(42, mid), Weather.EVENTS[id].solar),
			"%s multiplies solar by %s" % [id, Weather.EVENTS[id].solar])
		check(mid > 0.0 and is_equal_approx(Weather.grow_mult(42, mid), Weather.EVENTS[id].get("grow", 1.0)),
			"%s multiplies growth by %s" % [id, Weather.EVENTS[id].get("grow", 1.0)])

	var fog_start := Weather.start_hour("fog", Weather.first_day_of(42, "fog"))
	var fades := {0.0: 0.0, 0.5: 0.5, 1.0: 1.0, 5.0: 1.0, 5.5: 0.5, 6.0: 0.0}
	for after: float in fades:
		check(is_equal_approx(Weather.intensity(42, "fog", fog_start + after), fades[after]),
			"fog is at %s strength %s h after it starts" % [fades[after], after])

	var world: World = main.world
	var views: StopgapViews = main.views
	var fx: WeatherFx = main.get_node("WeatherFx")
	var pump := world.place_building("shore_pump", _spot_near(world, "shore_pump", world.gen.spawn_cell)) as ShorePump
	if pump == null:  # no water within reach of the spawn: take any shore on the map
		for y in WorldGen.BASE_GRID:
			for x in WorldGen.BASE_GRID:
				if pump == null and world.placement_error("shore_pump", Vector2i(x, y)) == "":
					pump = world.place_building("shore_pump", Vector2i(x, y)) as ShorePump
	var dome := world.place_building("grow_dome", _spot_near(world, "grow_dome", world.gen.spawn_cell)) as GrowDome
	var smelter := world.place_building("smelter", _spot_near(world, "smelter", world.gen.spawn_cell)) as Machine
	var rain_start := Weather.start_hour("rain", Weather.first_day_of(42, "rain"))
	_jump_to_hour(rain_start - 0.5)
	world._rain_hour = -1
	await get_tree().process_frame
	check(pump != null and pump.storage.count("water") == 0 and not fx.rain.emitting, "a dry hour brings no water and no drops")
	_jump_to_hour(rain_start + 1.5)
	await get_tree().process_frame
	check(pump.storage.count("water") == 1 and dome.inputs.get("water", 0) == 1,
		"the first hour of rain adds 1 water to the pump tank and the grow dome")
	check(smelter.inputs.get("water", 0) == 0, "a machine that runs on no water gets none")
	check(fx.rain.emitting and fx.rain.amount == WeatherFx.RAIN_DROPS and WeatherFx.RAIN_DROPS <= 400,
		"one rain emitter of at most 400 drops")
	check(fx.rain.speed_scale == 0.0, "the drops hang still while the game is paused")
	check(world.terrain_view.material.get_shader_parameter("wetness") == 1.0, "the ground is wet")
	GameClock.set_speed_index(1)
	await get_tree().process_frame
	check(fx.rain.speed_scale == 1.0, "and fall at their normal pace at 1x")
	GameClock.set_speed_index(0)
	_jump_to_hour(rain_start + 12.0)
	await get_tree().process_frame
	check(pump.storage.count("water") == 8, "an 8 hour shower adds 8 water (%d)" % pump.storage.count("water"))
	check(not fx.rain.emitting and world.terrain_view.material.get_shader_parameter("wetness") == 0.0,
		"after the shower the drops stop and the ground is dry")
	pump.storage.add("water", ShorePump.CAPACITY - 1 - pump.storage.count("water"))
	pump.rain_refill(5)
	check(pump.storage.count("water") == ShorePump.CAPACITY, "rain never overfills a tank")

	# The buildings themselves, on a day where only rain is on at 13:00 (the clock is at noon light both times).
	var solar := world.place_building("solar", _spot_near(world, "solar", world.gen.spawn_cell + Vector2i(-6, 4)))
	var lone_rain := -1.0
	for day in _event_days(42, "rain"):
		var hour := Weather.start_hour("rain", day) + 3.0
		if lone_rain < 0.0 and Weather.active_ids(42, hour) == ["rain"]:
			lone_rain = hour
	_jump_to_hour(13.0)  # day 1: no weather
	var dry_growth := dome.tend_mult()
	var dry_output := solar.power_output()
	_jump_to_hour(lone_rain)
	check(is_equal_approx(dome.tend_mult(), dry_growth * 1.25), "a grow dome runs 25% faster in rain")
	check(dry_output > 0.0 and is_equal_approx(solar.power_output(), dry_output * 0.6), "a solar panel makes 60% in rain")

	_jump_to_hour(fog_start + 3.0)
	await get_tree().process_frame
	GameClock.set_speed_index(1)
	views.buildings._update_effects(BuildingView.EFFECT_EASE_SECONDS)
	GameClock.set_speed_index(0)
	check(fx.veil.visible and not views.buildings._glows.is_empty(), "fog draws the veil over the far map")
	var lamp: Dictionary = views.buildings._glows.values()[0][0]
	var lit: float = views.buildings._glows.keys()[0].emission_scale(lamp.name)
	check(lit == 0.0 or is_equal_approx(lamp.mat.emission_energy_multiplier, lamp.base * lit * (1.0 + BuildingView.FOG_LAMP_BOOST)),
		"and lamps glow brighter in it")
	_jump_to_hour(fog_start - 0.5)
	await get_tree().process_frame
	check(not fx.veil.visible, "the veil is gone outside the fog")

	var old: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	old.erase("weather")
	old["version"] = 2
	var count := world.buildings.size()
	world.restore(old)
	check(world.weather_seen.is_empty() and world.buildings.size() == count, "an old save without weather loads")
	main.queue_free()
	await get_tree().process_frame
