extends "res://tests/test_base.gd"
## The wind turbine.


func run() -> bool:
	await _test_wind_turbine()
	return true


## The wind turbine: deterministic wind, the highlands, storm and calm multipliers, rotor speed, a producer on a
## pole network, and the storm goal.
func _test_wind_turbine() -> void:
	print("Wind turbines")
	var stable := true
	var bounded := true
	for seed_value in [42, 7, 1234]:
		for hour in range(72):
			var w := Weather.wind(seed_value, hour + 0.5)
			stable = stable and w == Weather.wind(seed_value, hour + 0.5)
			bounded = bounded and w >= 0.0 and w <= 1.0
	var across := Weather.wind(42, 10.5) != Weather.wind(7, 10.5) and Weather.wind(7, 10.5) != Weather.wind(1234, 10.5)
	check(stable and bounded and across, "wind is the same for a seed and hour every time, stays 0 to 1, and differs between seeds (3 seeds, 72 hours)")
	check(is_equal_approx(WindTurbine.output_for(false, 0.5, 0.0), 3.0) and is_equal_approx(WindTurbine.output_for(true, 0.5, 0.0), 4.5) and is_equal_approx(WindTurbine.output_for(false, 0.5, 1.0), 6.0) and is_equal_approx(WindTurbine.output_for(false, 0.1, 0.0), 1.5), "output is 3 on an ordinary hour, x1.5 on the highlands, x2 in a full dust storm and x0.5 on a calm hour")

	var main := await _fresh_run(["world", "players", "goals"])
	var world: World = main.world
	var pod := world.find_building("crash_pod")
	var turbine := world.place_building("wind_turbine", _spot_near(world, "wind_turbine", pod.cell + Vector2i(3, 0))) as WindTurbine
	var on_highlands := world.gen.region_at(turbine.cell) == WorldGen.Region.HIGHLANDS
	var at_hour := func(h: float) -> void: GameClock.elapsed = (h / Weather.HOURS_PER_DAY - GameClock.START_TIME) * GameClock.DAY_LENGTH
	var storm_hour := Weather.start_hour("dust_storm", Weather.first_day_of(Weather.world_seed, "dust_storm")) + 6.0  # mid-storm
	at_hour.call(storm_hour)
	check(Weather.storm_now() > 0.99 and is_equal_approx(turbine.power_output(), WindTurbine.output_for(on_highlands, Weather.wind_now(), 1.0)), "mid-storm the turbine makes the output for that hour (storm x2, highlands %s)" % on_highlands)
	var ratio_ok := true
	var levels := {}
	for k in range(48):  # a day either side of the storm, half an hour apart
		at_hour.call(storm_hour - 12.0 + k * 0.5)
		var out := turbine.power_output()
		levels[snappedf(out, 0.01)] = true
		ratio_ok = ratio_ok and is_equal_approx(turbine.spin_speed("anim_rotor"), WindTurbine.ROTOR_RAD_PER_SECOND * out / WindTurbine.BASE_POWER)
	check(ratio_ok and levels.size() > 1, "the rotor turns at 2 rad/s on 3 power and in step with the output (%d output levels seen)" % levels.size())

	var grid := world.power
	var pole := world.place_building("power_pole", _spot_near(world, "power_pole", turbine.cell + Vector2i(3, 0)))
	grid.update(world.buildings.values(), 0.0)
	check(turbine.is_power_source() and grid.net_of(turbine) == grid.net_of(pole) and grid.net_of(pole).supply >= turbine.power_output() - 0.001, "a wind turbine is a producer the pole network counts")

	var turbine_goal := Goals.row("turbine_storm")
	check(turbine_goal.get("title", "") == "Run a turbine through a storm" and turbine_goal.get("chapter", 0) == 3 and turbine_goal.check == {"kind": "event", "name": "turbine_storm"}, "the goal Run a turbine through a storm is in chapter 3 and counts a storm with a turbine standing")
	var before := int(main.goals.progress.get("turbine_storm", 0))
	world.weather_started.emit("dust_storm")
	world.weather_ended.emit("dust_storm")
	check(int(main.goals.progress.get("turbine_storm", 0)) == before + 1, "a turbine standing through a dust storm counts toward its goal")
	main.queue_free()
	await get_tree().process_frame
