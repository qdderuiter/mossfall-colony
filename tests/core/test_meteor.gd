extends "res://tests/test_base.gd"
## Meteor impact and crater.


func run() -> bool:
	await _test_meteor_impact()
	return true


## Issue #444: the meteor is seen falling, the deposit and a crater appear on impact and survive a save.
func _test_meteor_impact() -> void:
	print("Meteor impact")
	var main := await _fresh_run()
	var world: World = main.world
	var fx: WeatherFx = main.get_node("WeatherFx")
	var tracker: GoalTracker = main.goals
	var day := Weather.first_day_of(world.gen.seed_value, "meteor_shower")
	var hours := Weather.start_hour("meteor_shower", day) + 0.5
	GameClock.elapsed = (hours / 24.0 - GameClock.START_TIME) * GameClock.DAY_LENGTH
	var landed: Array[Vector2i] = []
	world.meteor_landed.connect(func(cell: Vector2i) -> void: landed.append(cell))
	world._process(0.016)
	var target: Vector2i = world.falling_meteor().get("cell", Vector2i(-1, -1))
	fx._process(0.016)
	check(target.x >= 0 and fx.meteor.visible and world.deposit_at(target).is_empty() and _meteors_of(world).is_empty(),
		"a shower shows a meteor falling and its deposit is not there yet")
	GameClock.set_speed_index(0)
	world._process(World.METEOR_FALL_SECONDS)
	check(landed.is_empty(), "a paused game holds the meteor in the air")
	GameClock.set_speed_index(1)
	world.restore(JSON.parse_string(JSON.stringify(world.snapshot())))  # saved and loaded mid-fall
	world._process(0.016)
	var falls_again: bool = world.falling_meteor().get("cell", Vector2i(-1, -1)) == target and world.craters.is_empty()
	world._process(World.METEOR_FALL_SECONDS)
	fx._process(0.016)
	check(falls_again and world.craters.size() == 1, "a save made mid-fall drops the meteor again on load and leaves one crater (%d)" % world.craters.size())
	check(landed == [target] and world.deposit_at(target).get("meteor", false) and not fx.meteor.visible and fx.has_node("ImpactFlash") and fx.has_node("ImpactDust"),
		"the deposit appears with a flash and dust on the cell the meteor fell to")
	check(main.hud.message_toast() == "Meteor impact %s of the crash pod" % DepositList.bearing_text(world, target),
		"a toast says where it landed (%s)" % main.hud.message_toast())

	var parsed: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	world.restore(parsed)
	world._process(0.016)
	check(fx.crater_decals.has(target) and fx.crater_decals.size() == 1 and world.deposit_at(target).get("meteor", false) and world.falling_meteor().is_empty(),
		"the crater and its deposit survive a save and reload, with no second meteor")

	tracker.paused = false  # restore pauses it; a real load unpauses it through GoalTracker.from_save
	for g: Dictionary in Goals.GOALS:  # open the last chapter, where the meteor goal sits
		if g.chapter < Goals.row("meteor_found").chapter:
			tracker.done[g.id] = 1.0
	var mined := 0
	while not world.deposit_at(target).is_empty():
		world.hit_deposit(target)
		mined += 1
	check(mined > 0 and tracker.done.has("meteor_found"), "mining it out completes the meteor_found goal")
	check(fx.crater_decals.has(target) and not fx.glows.has(target), "and the crater stays, without the deposit's glow")

	var spot := world.spawn_meteor(1)
	var crate := world.place_building("crate", spot)
	world.land_meteor()
	check(crate != null and world.deposit_at(spot).is_empty() and world.falling_meteor().get("cell", spot) != spot,
		"a cell built over during the fall sends the meteor elsewhere")
	GameClock.elapsed = 0.0
	_clear_test_saves()  # the jump to day 5 autosaved, which the menu tests must not see
	main.queue_free()
	await get_tree().process_frame
