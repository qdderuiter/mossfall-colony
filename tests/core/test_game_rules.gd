extends "res://tests/test_base.gd"
## GameRules presets, slider bounds, Creative flags, wildlife no-op guard, and GameSession wiring.


func run() -> bool:
	print("Game rules")
	var expected_ids: Array[String] = ["cozy", "standard", "challenge", "creative"]
	check(GameRules.preset_ids() == expected_ids, "four presets exist in order: Cozy, Standard, Challenge, Creative")
	var expected_sizes: Array[int] = [128, 192, 256, 512]
	check(GameRules.MAP_SIZES == expected_sizes, "map size options are 128, 192, 256, 512")
	check(
		is_equal_approx(GameRules.RESOURCE_RICHNESS_MIN, 0.5) and is_equal_approx(GameRules.RESOURCE_RICHNESS_MAX, 2.0),
		"resource richness slider spans 0.5 to 2.0"
	)
	check(
		is_equal_approx(GameRules.STORM_FREQUENCY_MIN, 0.0) and is_equal_approx(GameRules.STORM_FREQUENCY_MAX, 2.0),
		"storm frequency slider spans 0.0 to 2.0"
	)

	var cozy: Dictionary = GameRules.preset("cozy")
	var standard: Dictionary = GameRules.preset("standard")
	var challenge: Dictionary = GameRules.preset("challenge")
	var creative: Dictionary = GameRules.preset("creative")

	var all_documented := true
	for entry: Dictionary in [cozy, standard, challenge, creative]:
		var label: String = str(entry.get("label", ""))
		var desc: String = str(entry.get("description", ""))
		if label.is_empty() or desc.is_empty():
			all_documented = false
		if not (int(entry.get("map_size", -1)) in GameRules.MAP_SIZES):
			all_documented = false
	check(all_documented, "every preset has a label, description, and valid map size")

	var cozy_rich: float = float(cozy["resource_richness"])
	var std_rich: float = float(standard["resource_richness"])
	var chal_rich: float = float(challenge["resource_richness"])
	var cozy_storm: float = float(cozy["storm_frequency"])
	var std_storm: float = float(standard["storm_frequency"])
	var chal_storm: float = float(challenge["storm_frequency"])
	check(
		cozy_rich > std_rich and std_rich > chal_rich and cozy_storm < std_storm and std_storm < chal_storm,
		"Cozy > Standard > Challenge resources and Cozy < Standard < Challenge storms"
	)

	check(
		GameRules.is_creative(creative)
			and is_zero_approx(GameRules.building_cost_multiplier(creative))
			and not GameRules.has_weather_damage(creative)
			and not GameRules.has_goal_rewards(creative),
		"Creative preset enables free building and disables weather damage and goal rewards"
	)

	check(
		not GameRules.is_creative(standard)
			and is_equal_approx(GameRules.building_cost_multiplier(standard), 1.0)
			and GameRules.has_weather_damage(standard)
			and GameRules.has_goal_rewards(standard),
		"Standard preset charges full costs and enables weather damage and goal rewards"
	)

	var clamped: Dictionary = GameRules.normalize({
		"id": "unknown",
		"map_size": 150,
		"resource_richness": 5.0,
		"storm_frequency": -1.0,
		"wildlife": true,
	})
	check(
		str(clamped["id"]) == GameRules.DEFAULT_PRESET
			and int(clamped["map_size"]) == 128
			and is_equal_approx(float(clamped["resource_richness"]), GameRules.RESOURCE_RICHNESS_MAX)
			and is_equal_approx(float(clamped["storm_frequency"]), GameRules.STORM_FREQUENCY_MIN)
			and bool(clamped["wildlife"]),
		"normalize falls back to Standard and clamps out-of-range sliders"
	)

	check(
		not GameRules.WILDLIFE_SUPPORTED and clamped.has("wildlife"),
		"wildlife toggle is stored but guarded as a no-op until #163 lands"
	)

	GameSession.apply_preset("challenge")
	var session_id: String = str(GameSession.rules.get("id", ""))
	check(session_id == "challenge", "GameSession.apply_preset selects Challenge rules")
	GameSession.set_rules({"id": "cozy", "map_size": 192, "resource_richness": 1.8, "storm_frequency": 0.25, "wildlife": false})
	check(
		int(GameSession.rules["map_size"]) == 192
			and is_equal_approx(float(GameSession.rules["resource_richness"]), 1.8)
			and is_equal_approx(float(GameSession.rules["storm_frequency"]), 0.25)
			and not bool(GameSession.rules["wildlife"]),
		"GameSession.set_rules stores normalized custom slider values"
	)
	GameSession.apply_preset(GameRules.DEFAULT_PRESET)
	await _test_rules_change_the_world()
	return true


## Richness and storm frequency (#788): one check per acceptance bullet.
func _test_rules_change_the_world() -> void:
	var held := {}
	var storms := {}
	for id: String in GameRules.preset_ids():
		GameSession.apply_preset(id)
		held[id] = _hits_held(WorldGen.new().generate(42, WorldGen.BASE_GRID, float(GameSession.rules["resource_richness"])))
		storms[id] = _storm_days()
	check(held.cozy > held.standard and held.standard > held.challenge,
		"at one seed Cozy holds more than Standard, Challenge less (%d, %d, %d)" % [held.cozy, held.standard, held.challenge])
	var counts := [storms.challenge.size(), storms.standard.size(), storms.cozy.size(), storms.creative.size()]
	check(counts[0] > counts[1] and counts[1] > counts[2] and counts[2] > 0 and counts[3] == 0,
		"storms in 200 days: Challenge, Standard, Cozy, Creative %s" % [counts])

	GameSession.apply_preset(GameRules.DEFAULT_PRESET)
	var standard := WorldGen.new().generate(42, WorldGen.BASE_GRID, float(GameSession.rules["resource_richness"]))
	var as_before := standard.deposits.values().all(func(d: Dictionary) -> bool: return d.hits == Items.DEPOSITS[d.type].hits)
	var first_storms: Array = storms.standard.slice(0, 9)
	check(as_before and first_storms == [6, 9, 14, 17, 21, 25, 27, 32, 38],
		"Standard keeps its deposits and storm days (%s)" % [first_storms])

	# A Cozy host's save, read back from JSON by a client that had picked Challenge.
	GameSession.apply_preset("cozy")
	var main := await _fresh_run()
	var host_deposits: Dictionary = main.world.gen.deposits.duplicate(true)
	var data: Dictionary = JSON.parse_string(JSON.stringify(main.save_data()))
	main.queue_free()
	await get_tree().process_frame
	GameSession.apply_preset("challenge")
	data["mirror"] = true  # how NetSession hands a joining client the host's run
	GameSession.pending_load = data
	main = await _fresh_run()
	check(main.world.gen.deposits == host_deposits and _storm_days() == storms.cozy,
		"a co-op client loading a Cozy save gets the host's deposits and storm days")
	main.queue_free()
	await get_tree().process_frame
	GameSession.apply_preset(GameRules.DEFAULT_PRESET)


## Hand-mining hits left in the whole world.
func _hits_held(gen: WorldGen) -> int:
	var total := 0
	for d: Dictionary in gen.deposits.values():
		total += int(d.hits)
	return total


## The dust storm days among the first 200 of seed 42, under the current rules.
func _storm_days() -> Array:
	return range(1, 201).filter(func(day: int) -> bool: return Weather.is_on_day(42, "dust_storm", day))
