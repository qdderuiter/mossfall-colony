extends "res://tests/features/test_mover_stream.gd"
## Streamed records (#594): this process hosts and tests/net_client.gd shows it. The client's `Sections` and the toasts
## it saw are compared with the host's.

const RECORDS: Array[String] = ["players", "goals", "daily", "letters", "colony", "activities", "seen", "fish", "prospected", "called"]
const REWARD_GOAL := "build_smelter"  # chapter 1, pays its reward when the smelter stands
const REWARD_MEDAL := "first_light"  # earned by the first solar panel
const PICKED := "wood"
const NEWLY_SEEN := "circuit"  # the one item the colony has not seen when the client joins


## Counts how often the statistics are sent.
class CountingStream extends SectionStream:
	var statistics_sent := 0

	func _send_stats(peer: int, data: Dictionary) -> void:
		statistics_sent += 1
		super(peer, data)


func _run_tests() -> bool:
	await _test_section_stream()
	return true


func _test_section_stream() -> void:
	var main := await _settled_run()
	var world: World = main.world
	var session := NetSession.of(get_tree())
	var stream := CountingStream.new()
	session.sections.free()
	session.sections = stream
	session.add_child(stream)
	var hosted := session.host_run(main, 0, LOOPBACK) == OK
	var joined := not (await _client([])).is_empty()
	var toasts: Array = []
	NET_CLIENT.Sections.note_toasts(main, toasts)
	await _second()

	var before := NET_CLIENT.Sections.of(main)
	_change_records(main)
	await _second()
	var theirs := await _ask("sections")
	var mine := NET_CLIENT.Sections.of(main)
	var untouched := RECORDS.filter(func(key: String) -> bool: return before[key] == mine[key])
	check(hosted and joined and untouched.is_empty() and _same(mine, theirs, RECORDS),
		"inventories, gear, goals, daily tasks, letters and settler records on the client equal the host's 1 s after a change (not changed by the test: %s)" % [untouched])

	await _test_toasts(main, toasts)
	await _test_closed_chapter(main)
	await _test_statistics(main, stream)
	await _end_run(main)
	session.free()  # the next test gets a session with the real streams


## A seed 42 run at ten in the morning with two habitats, two settlers and a bot for the host's player.
func _settled_run() -> Node:
	var main := await _fresh_run()
	var world: World = main.world
	for item: String in Items.ITEMS:  # so everything the test builds is unlocked
		if item != NEWLY_SEEN:
			world.note_item(item)
	var pod := world.find_building("crash_pod")
	for i in 2:
		var home: Habitat = world.place_building("habitat", _spot_near(world, "habitat", pod.cell))
		home.pantry = PANTRY
		if i == 0:
			for bed in home.beds():
				world.colony.spawn_settler(home)
	GameClock.elapsed = GameClock.DAY_LENGTH * (START_HOUR / 24.0 - GameClock.START_TIME)
	GameClock.sync_day()
	(main.coop.player(1) as Player).add_buddy()
	return main


## One second of the host's game at about real time, standing still.
func _second() -> void:
	for i in FPS:
		await _frame()


## A change in every record the ticket names, made by the host.
func _change_records(main: Node) -> void:
	var world: World = main.world
	var host: Player = main.coop.player(1)
	var guest: Player = main.coop.player(2)
	host.wear("tool", 1)
	host.inventory.add("regolith", 3)
	host.buddy.bag.add("coal", 2)
	guest.wear("backpack", 1)
	guest.inventory.add("iron_plate", 7)
	guest.recent_buildings.assign(["drill", "crate"])
	guest.scanner.upgraded = true
	world.item_made.emit("biomass", 1)  # a later chapter's goal: only its counter moves
	world.daily.tasks[0].progress = world.daily.tasks[0].count
	world.daily.claim(0)
	world.letters.mark_read(world.letters.delivered[0])
	world.letters.claim_gift(world.letters.delivered[0])
	world.colony.set_auto_jobs(false)
	var renamed: Settler = world.colony.settlers[0]
	renamed.settler_name = "Renamed"
	renamed.set_job("hauler")
	renamed.cargo = {"item": "iron_ore", "count": 2}
	world.colony.settlers[1].hungry = true
	world.note_item(NEWLY_SEEN)
	world.caught_fish[Items.FISH.keys()[0]] = true
	world.prospected[world.gen.spawn_cell] = "iron"
	Weather.call_event("dust_storm", GameClock.absolute_hours())


func _test_toasts(main: Node, toasts: Array) -> void:
	var world: World = main.world
	var pod := world.find_building("crash_pod")
	var reward: Dictionary = Goals.row(REWARD_GOAL).reward
	var item: String = reward.keys()[0]
	var held := pod.storage.count(item)
	world.place_building("smelter", _spot_near(world, "smelter", pod.cell))
	var paid := pod.storage.count(item) - held
	world.place_building("solar", _spot_near(world, "solar", pod.cell))
	_finish_first_stage(main.goals)
	world.colony._next_arrival_day = GameClock.day_number()
	world.colony.arrive()
	await _second()
	world.colony._ask_at = GameClock.elapsed  # the visitor has waited its day
	(main.coop.player(2) as Player).collect_pickup(PICKED)
	await _second()
	var theirs := await _ask("sections")
	var shown: Array = theirs.get("toasts", [])
	var visitor := world.colony.visitor
	var expected := ["goal " + REWARD_GOAL, "medal " + REWARD_MEDAL, "stage " + str(Milestones.STAGES[0].name), "arrival " + visitor.settler_name,
		"still waiting " + visitor.settler_name, "pickup 2 %s 1" % PICKED]
	var once := expected.all(func(toast: String) -> bool: return toasts.count(toast) == 1 and shown.count(toast) == 1)
	var client_built := await _ask("built")
	var client_held: Array = client_built.get("buildings", {}).get(pod.cell, {}).get("storage", [])
	check(once and _sorted(toasts) == _sorted(shown) and paid == int(reward[item]) and client_held == pod.storage.to_save(),
		"goal, medal, colony stage, arrival and pickup toasts show once on each screen and the reward is paid once, on the host (%d %s paid, client shows %s)"
		% [paid, item, shown])


## Finishes the goals the first colony stage asks for (#744).
func _finish_first_stage(tracker: GoalTracker) -> void:
	for g in Goals.GOALS.slice(0, int(Milestones.STAGES[0].check.count)):
		if not tracker.is_done(g.id):
			tracker._finish(g)


## #927: a chapter the host has finished is finished on the client too, also with a goal in it that is not done.
func _test_closed_chapter(main: Node) -> void:
	var tracker: GoalTracker = main.goals
	var open := tracker.current_chapter()
	tracker.chapters_closed[str(open)] = GameClock.day_number()
	await _second()
	var shown := int((await _ask("sections")).get("chapter", 0))
	check(tracker.current_chapter() > open and shown == tracker.current_chapter(),
		"a client shows the same open chapter as the host after a chapter closes (%d, was %d)" % [shown, open])


func _test_statistics(main: Node, stream: CountingStream) -> void:
	var stats: Stats = main.stats
	await _sample(stats)
	var quiet := stream.statistics_sent == 0
	var old: Dictionary = (await _ask("sections")).get("stats", {})
	await _ask("open_stats")
	await _second()
	var opened: Dictionary = (await _ask("sections")).get("stats", {})
	var sent_on_open := stream.statistics_sent
	var expected := stats.to_save()
	await _sample(stats)
	check(quiet and old != expected and opened == expected and sent_on_open == 1 and stream.statistics_sent == 1,
		"statistics are sent when the client opens the panel, not while the host samples (sent %d time(s))" % stream.statistics_sent)


## Two game hours of production pass on the host, which pushes two samples.
func _sample(stats: Stats) -> void:
	stats.record_made("iron_plate", 3)
	GameClock.elapsed += Stats.hour_seconds() * 2
	stats.update()
	await _second()


func _sorted(list: Array) -> Array:
	var out := list.duplicate()
	out.sort()
	return out


func _same(mine: Dictionary, theirs: Dictionary, keys: Array[String]) -> bool:
	var same := true
	for key: String in keys:
		if theirs.get(key) != mine[key]:
			print("  %s: host %s\n  client %s" % [key, mine[key], theirs.get(key)])
			same = false
	return same
