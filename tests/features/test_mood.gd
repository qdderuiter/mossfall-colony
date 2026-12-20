extends "res://tests/test_base.gd"
## #179: mood thoughts, decor comfort and the work speed that follows. One check per acceptance bullet.


func run() -> bool:
	print("Mood and decor")
	await _test_mood()
	return true


func _test_mood() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	var colony := world.colony
	GameClock.elapsed = (0.5 - GameClock.START_TIME) * GameClock.DAY_LENGTH  # noon
	world.note_item("frame")
	var hab := world.place_building("habitat", _spot_near(world, "habitat", world.gen.spawn_cell + Vector2i(8, 6))) as Habitat
	var st := colony.spawn_settler(hab)
	st.like = "benches"
	var fire: Dictionary = Festivals.EVENTS.festival

	# Starting thoughts, each off before its cause and on after it.
	var fresh := _ids(st)
	var goal := Goals.row("happy_colony")
	var at_seven := [Mood.average(colony), main.goals._measure(goal)]
	st.hungry = true
	var hungry := _ids(st)
	st.hungry = false
	world.upgrade_building(hab)
	var upgraded := _ids(st)
	var planter := _place_by(world, "planter", hab)
	var decorated := _ids(st)
	var bench := _place_by(world, "bench", hab)
	var liked := _ids(st)
	var liked_text := Mood.thoughts(st).filter(func(t: Dictionary) -> bool: return t.id == "liked_nearby")
	var computed: bool = "well_fed" in fresh and "slept_in_bed" in fresh and not "hungry" in fresh \
		and not "upgraded_home" in fresh and not "decor_near_home" in fresh \
		and "hungry" in hungry and not "well_fed" in hungry and "upgraded_home" in upgraded \
		and "decor_near_home" in decorated and not "liked_nearby" in decorated \
		and "liked_nearby" in liked and liked_text[0].text == "Likes the bench by the door"
	check(computed, "well fed, hungry, slept in a bed, slept in an upgraded home, decor near home and a liked item nearby are computed (%s)" % [liked])

	# The table, and the clamped sum.
	var seen := {}
	var valid := true
	for row in Mood.THOUGHTS:
		valid = valid and not seen.has(row.id) and row.id != "" and row.text != "" and row.value is int \
			and (str(row.get("condition", "")) != "" or float(row.get("duration", 0.0)) > 0.0)
		seen[row.id] = true
	var sum := Mood.NEUTRAL
	for t in Mood.thoughts(st):
		sum += int(t.value)
	var plain_score := Mood.score(st)
	hab.furniture.append("bed_upgrade")
	st.festival_mood_until = GameClock.elapsed + float(fire.mood_days) * GameClock.DAY_LENGTH
	check(valid and plain_score == sum and Mood.score(st) == Mood.MAX and sum + 2 + int(fire.mood) > Mood.MAX, "the THOUGHTS table is valid and mood is the sum clamped to 0..10 (%d, then %d)" % [plain_score, Mood.score(st)])

	# Card and colony card.
	main.hud.show_settler(st)
	var shown: Array = main.hud.settler_card.reason_labels.map(func(l: Label) -> String: return l.text)
	var wanted: Array = Mood.reasons(st).map(func(t: Dictionary) -> String: return "%+d  %s" % [t.value, t.text])
	main.pause_menu.open()
	var card_text: Array = main.pause_menu._card.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	main.pause_menu.close()
	check(shown == wanted and shown.size() == Mood.thoughts(st).size() and "+2  Comfortable bed" in shown and "Average mood" in card_text and "10.0 / 10" in card_text, "the settler card lists every active thought with its value and the colony card shows the average (%s)" % [shown])
	main.hud.settler_card.close()

	# Comfort: repeats count 100%, 50%, 25%; nothing beyond the radius counts.
	world.remove_building(bench.cell)
	var one := Decor.comfort_of(hab.decor_near())
	_place_by(world, "planter", hab)
	var two := Decor.comfort_of(hab.decor_near())
	_place_by(world, "planter", hab)
	var three := Decor.comfort_of(hab.decor_near())
	var spot := Rect2i(planter.cell, Vector2i.ONE)
	var reach := int(Buildings.def("planter").comfort_radius)
	var edge := Decor.near(world, Rect2i(planter.cell + Vector2i(reach, 0), Vector2i.ONE)).get("planter", 0) as int
	var beyond := Decor.near(world, Rect2i(spot.position + Vector2i(reach + 3, 0), Vector2i.ONE)).get("planter", 0) as int
	var mixed := Decor.comfort_of({"planter": 2, "bench": 1, "fountain": 1})
	check(reach == 4 and is_equal_approx(one, 1.0) and is_equal_approx(two, 1.5) and is_equal_approx(three, 1.75) and is_equal_approx(mixed, 4.5) and edge >= 1 and beyond == 0, "comfort sums the decor within 4 cells, repeats at 100, 50 and 25%% (%.2f, %.2f, %.2f)" % [one, two, three])

	# Work speed, and nobody is lost over a bad mood.
	var steps := [Mood.speed_for(0), Mood.speed_for(3), Mood.speed_for(4), Mood.speed_for(5), Mood.speed_for(6), Mood.speed_for(10)]
	var smelter := world.place_building("smelter", _spot_near(world, "smelter", hab.cell + Vector2i(-4, 0)))
	smelter.tended_by = st
	st.job = smelter
	st.at_home = false
	st.global_position = world.center_of(st.cell_beside(smelter))
	var tend := smelter.tend_mult()
	var bonus := Building.TEND_BONUS + SettlerTraits.tend_bonus(st.traits, "smelter")
	st.hungry = true
	for day in range(2, 12):
		_set_hour(day, Colony.MEAL_HOUR)
		colony.update()
		st.step(1.0)
	check(steps == [0.9, 0.9, 1.0, 1.0, 1.1, 1.1] and is_equal_approx(tend, bonus * 1.1) and colony.settlers == [st] and is_instance_valid(st.home) and Mood.work_speed(st) >= Mood.LOW_SPEED, "work is 10%% faster from mood 6, 10%% slower from 3 down, and nobody leaves (%s)" % [steps])

	# Derived on load: nothing about mood is in the save, and a save without likes still loads.
	st.hungry = false
	var before := Mood.score(st)
	var snap: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	var mood_saved := "\"mood\":" in JSON.stringify(snap).to_lower() or "thought" in JSON.stringify(snap).to_lower()
	world.restore(snap)
	var after := Mood.score(colony.settlers[0])
	for sd: Dictionary in snap.colony.settlers:
		sd.erase("like")
		sd.erase("traits")
		sd.erase("festival_mood_until")
	world.restore(snap)
	check(not mood_saved and after == before and colony.settlers.size() == 1 and Mood.score(colony.settlers[0]) > Mood.NEUTRAL, "mood is derived on load (%d, %d), nothing about it is saved and an old save loads" % [before, after])

	# The colony log goal: a fed, housed settler sits at 7, which is not above it.
	var happy := [Mood.average(colony), main.goals._measure(goal)]
	check(goal.title == "Colony mood above 7" and at_seven == [7.0, 0] and happy[0] > 7.0 and happy[1] == 1, "the colony log goal \"Colony mood above 7\" follows the average (%s, %s)" % [at_seven, happy])

	main.queue_free()
	await get_tree().process_frame


func _ids(s: Settler) -> Array:
	return Mood.thoughts(s).map(func(t: Dictionary) -> String: return t.id)


## Places `id` within reach of the home.
func _place_by(world: World, id: String, hab: Habitat) -> Building:
	return world.place_building(id, _spot_near(world, id, hab.door_cell() + Vector2i(0, 1)))


func _set_hour(day: int, hour: float) -> void:
	GameClock.elapsed = (day - 1 + hour / 24.0 - GameClock.START_TIME) * GameClock.DAY_LENGTH
	GameClock.sync_day()
