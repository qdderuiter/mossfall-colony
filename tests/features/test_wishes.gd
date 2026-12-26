extends "res://tests/test_base.gd"
## #250: settler wishes. One check per acceptance bullet: a wish per settler and day is deterministic, at most three
## are up and each is granted once, the reward is applied once and ignoring a wish costs nothing, the board is saved
## and an old save loads, and the hearts are big enough to read.
## #748: the request names its reward, and the reward is earned only by granting, saved with the colony.

const MIN_HEART_PX := 12.0  # smallest a wish heart may be on screen (the 1.25 zoom capture reads at this size)


func run() -> bool:
	print("Settler wishes")
	await _test_wishes()
	await _test_wish_goal()
	return true


func _test_wishes() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	var colony := world.colony
	world.note_item("frame")
	var hab := world.place_building("habitat", _spot_near(world, "habitat", world.gen.spawn_cell + Vector2i(8, 6))) as Habitat
	var first := colony.spawn_settler(hab)
	var day := GameClock.day_number()
	var seed_value: int = world.gen.seed_value

	# Deterministic: the same settler, day and seed always get the same wish.
	var picked := Wishes.pick(first, day, seed_value)
	check(not Wishes.row(picked).is_empty() and picked == Wishes.pick(first, day, seed_value), "a settler's wish is the same every time for one day and seed (%s)" % picked)

	# Board: five residents ask on one day, but only three wishes are up at once.
	for i in 4:
		colony.spawn_settler(hab)
	var granted: Array[String] = []
	colony.wishes.granted.connect(func(s: Settler, w: Dictionary) -> void: granted.append("%s:%s" % [s.settler_name, w.id]))
	colony.wishes.update()
	var asking := colony.settlers.filter(func(s: Settler) -> bool: return s.wish != "")
	var asked_first: int = asking.size()

	# #748: the request names what they want and what you get.
	var card: SettlerCard = main.hud.settler_card
	card.open(asking[0])
	var want: String = Wishes.row(asking[0].wish).text
	var reward: String = Wishes.row(asking[0].wish).reward
	var reward_name: String = Buildings.def(reward).name
	var card_text := "\n".join(PackedStringArray(card.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)))
	check(card_text.contains("Wish: " + want) and card_text.contains("Reward: %s decoration" % reward_name),
		"a settler's request names what they want (%s) and what you get (%s)" % [want, reward_name])
	card.close()

	# #748: nothing earned, so the reward can't be built or picked in the build menu.
	var menu: BuildMenu = main.hud.menus[0]
	var chime_spot := _spot_near(world, "bench", hab.door_cell() + Vector2i(3, 3))
	var locked := world.placement_error("wind_chime", chime_spot) == Wishes.EARN_HINT and not "wind_chime" in menu.card_ids()

	# Granting: the first asker gets a bench by the door, and the wish is granted once and never again.
	var target: Settler = asking[0]
	var target_name := target.settler_name
	target.wish = "bench"
	target.wish_until = GameClock.elapsed + float(Wishes.row("bench").cooldown) * GameClock.DAY_LENGTH
	world.place_building("bench", _spot_near(world, "bench", hab.door_cell() + Vector2i(0, 1)))
	colony.wishes.update()
	var up_after: int = colony.settlers.filter(func(s: Settler) -> bool: return s.wish != "").size()
	colony.wishes.update()
	var thoughts := Mood.thoughts(target).filter(func(t: Dictionary) -> bool: return t.id == "wish_granted")
	var thanks: String = Wishes.row("bench").thanks
	var bubbled: bool = main.settler_bubbles.active_bubbles().any(func(b: Dictionary) -> bool: return b.text == thanks)
	var toasted: bool = main.hud.message_toast().contains(thanks)
	check(asked_first == Wishes.MAX_ACTIVE and up_after <= Wishes.MAX_ACTIVE and granted.count("%s:bench" % target_name) == 1 \
		and target.wish == "" and "bench" in target.wishes_used,
		"at most three wishes are up, and a granted wish completes once (%d up, granted %s)" % [asked_first, granted])
	check(thoughts.size() == 1 and int(thoughts[0].value) == int(Wishes.row("bench").mood) and bubbled and toasted,
		"the reward is applied once, with a thank-you bubble and toast")

	# #748: granting earned one wind chime, which builds once and no more, and survives a save and a load.
	var listed: bool = "wind_chime" in menu.card_ids()
	var buildable := world.placement_error("wind_chime", chime_spot) == ""
	world.place_building("wind_chime", chime_spot)
	var used_up := world.limit_error("wind_chime") == Wishes.EARN_HINT
	var kept: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	world.restore(kept)
	var survived := colony.wishes.earned("wind_chime") == 1 and world.find_building("wind_chime") != null
	kept.colony.erase("wish_rewards")
	world.restore(kept)
	check(locked and listed and buildable and used_up and survived and colony.wishes.earned("wind_chime") == 0 and world.find_building("wind_chime") != null,
		"granting a request earns a decoration not available otherwise, saved with the colony (locked %s, built %s, saved %s)" % [locked, buildable, survived])

	# Ignoring a wish: it lapses with no penalty and is never asked for again.
	var waiting := colony.settlers.filter(func(s: Settler) -> bool: return s.wish != "")
	var lapse: Settler = waiting[0] if not waiting.is_empty() else null
	var lapsed_wish := lapse.wish if lapse != null else ""
	var score_before := Mood.score(lapse) if lapse != null else -1
	if lapse != null:
		lapse.wish_until = GameClock.elapsed - 1.0
		colony.wishes.update()
	check(lapse != null and lapse.wish != lapsed_wish and lapsed_wish in lapse.wishes_used and Mood.score(lapse) == score_before \
		and not granted.has("%s:%s" % [lapse.settler_name, lapsed_wish]) and Mood.thoughts(lapse).all(func(t: Dictionary) -> bool: return t.id != "wish_granted"),
		"an ignored wish lapses with no penalty and no thought")

	# Saved and loaded: the board comes back as it was, and an old save without it loads with no wishes.
	var before := _board(colony)
	var snap: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	world.restore(snap)
	var after := _board(colony)
	var same := before.size() == after.size() and before.size() > 0
	for name: String in before:
		same = same and after.has(name) and after[name][0] == before[name][0] and after[name][1] == before[name][1] \
			and after[name][2] == before[name][2] and is_equal_approx(after[name][3], before[name][3])
	for sd: Dictionary in snap.colony.settlers:
		for key: String in ["wish", "wish_day", "wish_until", "wishes_used", "wish_mood", "wish_mood_until"]:
			sd.erase(key)
	world.restore(snap)
	var old_save_clear := colony.settlers.all(func(s: Settler) -> bool: return s.wish == "" and s.wishes_used.is_empty())
	check(same and old_save_clear, "the wish board is saved and loaded, and an old save loads with no wishes (%d settlers)" % before.size())

	# Hearts: a fixed on-screen size large enough to read at the 1.25 zoom.
	check(SettlerBubbles.HEART_PX >= MIN_HEART_PX, "wish hearts are at least %d px wide (%.1f)" % [MIN_HEART_PX, SettlerBubbles.HEART_PX])

	main.queue_free()
	await get_tree().process_frame


## #929: the wish goal never gets stuck.
func _test_wish_goal() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	var colony := world.colony
	var tracker: GoalTracker = main.goals
	world.note_item("frame")
	var hab := world.place_building("habitat", _spot_near(world, "habitat", world.gen.spawn_cell + Vector2i(8, 6))) as Habitat
	var s := colony.spawn_settler(hab)
	for w: Dictionary in Wishes.WISHES:
		s.wishes_used.append(w.id)  # every wish has lapsed once
	colony.wishes.update()
	var before_chapter := s.wish
	for g in Goals.GOALS:
		if g.chapter <= 4 and not Goals.is_optional(g):
			tracker.done[g.id] = 1.0
	tracker.refresh()
	s.wish_day = -1
	colony.wishes.update()
	var again := s.wish
	s.wish = ""
	var open := not tracker.is_done("first_wish")
	for w: Dictionary in Wishes.WISHES:
		var id: String = w.check.id
		world.place_building(id, _spot_near(world, id, hab.door_cell() + Vector2i(0, 1)))
	var unmet: Array = Wishes.WISHES.filter(func(w: Dictionary) -> bool: return not Wishes.is_met(s, w))
	tracker.refresh()
	check(before_chapter == "" and again != "" and open and unmet.is_empty() and tracker.is_done("first_wish") and not tracker.is_medal_done("first_wish"),
		"a lapsed wish is asked again while the goal is open, and the goal finishes with no wish left to ask (asked %s, unmet %d)" % [again, unmet.size()])
	main.queue_free()
	await get_tree().process_frame


## name -> [wish, wishes_used, wish_mood, wish_until] for every settler, to compare across a save.
func _board(colony: Colony) -> Dictionary:
	var out := {}
	for s in colony.settlers:
		out[s.settler_name] = [s.wish, s.wishes_used.duplicate(), s.wish_mood, s.wish_until]
	return out
