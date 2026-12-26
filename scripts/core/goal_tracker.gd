class_name GoalTracker
extends Node
## Ticks off the colony log's goals (see `Goals`). Owned by main.gd; it listens to the world
## (mining, buildings, machine output, settlers) and to `World.goal_event` for the rest. After
## `setup`, call `refresh()` (new run) or `from_save()` (loaded run).
## Event and make/collect counters count for every unfinished goal, so nothing done early is lost;
## a goal can only finish once its chapter is open. A goal that waits for a storm that is never called holds no chapter back.
## A finished chapter stays finished: a goal added to it by a later version is an extra for that colony.

## A goal finished. `reward` is what was handed out ({} for none); not emitted while loading an old save.
signal goal_done(goal: Dictionary, reward: Dictionary)
## A medal was earned; not emitted while loading an old save.
signal medal_earned(medal: Dictionary)
## A dust storm ended without counting for the storm goal the player is on. `text` says why, and when the next one comes.
signal storm_failed(text: String)
signal changed

const NIGHT_START := 20.0  # hour the night check starts
const NIGHT_END := 5.0  # hour it ends and the check is made
const NIGHT_MIN_POWER := 0.5  # grid ratio that must hold in between
const STORM := "dust_storm"
const STORM_READY: Array[String] = ["build_solar", "build_battery", "night_power"]  # done: the first dust storm is called
const STORM_FAILED := "The dust storm did not count: %s. %s"  # why, then the countdown
const NO_BATTERY := "no battery on the power grid"
const LOW_POWER := "power fell below half"
const HOURS_SHOWN := 48.0  # a countdown longer than this is in days
const POLL_SECONDS := 1.0  # real seconds between checks of goals and medals that watch stock, mood or the spire (nothing signals when they change)

var world: World
var done := {}  # goal id -> day it was finished (day number plus fraction of the day)
var progress := {}  # goal id -> counter of collect/make/event goals
var chapters_closed := {}  # finished chapter (as text, a JSON key) -> day its last goal was finished
var medals_done := {}  # medal id -> day it was earned (day number plus fraction of the day)
var medal_progress := {}  # medal id -> counter of collect/make/event/daily medals
var _night_min := 1.0
var _night_full := false  # the night being watched began at dusk (not a load in the middle of it)
var _was_night := false
var _watched := {}  # id of a running weather event -> {low: lowest grid ratio, battery: one stood in the grid} since it began
var _poll := 0.0
var paused := false  # the world is being restored: ignore everything
var _silent := false  # finishing goals while loading: no toast, no reward


func setup(p_world: World) -> void:
	world = p_world
	world.deposit_mined.connect(_on_mined)
	world.vein_bonus.connect(_on_vein_bonus)
	world.item_made.connect(_on_made)
	world.building_placed.connect(_on_building_changed)
	world.building_removed.connect(_on_building_changed)
	world.building_upgraded.connect(_on_building_changed)
	world.goal_event.connect(note)
	world.colony.settler_added.connect(_on_settler_added)
	world.colony.wishes.granted.connect(_on_wish_granted)
	world.find_collected.connect(_on_find_collected)
	world.fish_discovered.connect(_on_fish_discovered)
	world.weather_started.connect(_on_weather_started)
	world.weather_ended.connect(_on_weather_ended)
	_was_night = _is_night()


func _process(delta: float) -> void:
	if world == null or world.mirror_mode:
		return
	if not GameClock.is_paused():
		_poll += delta
	if _poll >= POLL_SECONDS:
		_poll = 0.0
		refresh()
	for id: String in _watched:
		var seen: Dictionary = _watched[id]
		seen.low = minf(float(seen.low), world.power.ratio)
		seen.battery = bool(seen.battery) or world.power.capacity > 0.0
	var night := _is_night()
	if night:
		if not _was_night:
			_night_full = true
			_night_min = 1.0
		_night_min = minf(_night_min, world.power.ratio)
	elif _was_night:
		if _night_full and _night_min >= NIGHT_MIN_POWER:
			note("night_powered")
		_night_full = false
	_was_night = night


static func _is_night() -> bool:
	var hour := GameClock.time_of_day() * 24.0
	return hour >= NIGHT_START or hour < NIGHT_END


## A storm or aurora began: from here on the grid is watched (a goal needs the whole event).
func _on_weather_started(id: String) -> void:
	_watched[id] = {"low": 1.0, "battery": false}


## A storm counts when the grid held above half with a battery in it; an aurora when a battery was there to charge.
func _on_weather_ended(id: String) -> void:
	if not _watched.has(id):
		return
	var seen: Dictionary = _watched[id]
	_watched.erase(id)
	if id == "aurora" and seen.battery:
		note("aurora_seen")
	elif id == STORM:
		if seen.battery and float(seen.low) >= NIGHT_MIN_POWER:
			note("storm_survived")
		elif not paused and _can_retry_storm():
			_call_next_storm()
			storm_failed.emit(STORM_FAILED % [LOW_POWER if seen.battery else NO_BATTERY, countdown_of(Goals.row("storm_survived"))])


## Is the storm goal being worked on in a run where the story can call a storm?
func _can_retry_storm() -> bool:
	return Weather.has_calls() and is_waiting("storm_survived")


## While the storm goal is open and its first storm has been, another is always on its way.
func _call_next_storm() -> void:
	var now := GameClock.absolute_hours()
	if Weather.is_uncalled(STORM):
		if STORM_READY.all(is_done):
			Weather.call_event(STORM, now)
	elif Weather.hours_to_called(STORM, now) == 0.0 and Weather.storm_now() == 0.0 \
			and (Weather.called.has(STORM) or world.weather_seen.has(STORM)) and _can_retry_storm():
		Weather.call_again(STORM, now)


# --- Questions ----------------------------------------------------------------

## The chapter being worked on (1-based); chapter_count() + 1 once every goal is done.
func current_chapter() -> int:
	for c in range(1, Goals.chapter_count() + 1):
		if chapters_closed.has(str(c)):
			continue
		for g in Goals.in_chapter(c):
			if not done.has(g.id) and not Goals.is_optional(g):
				return c
	return Goals.chapter_count() + 1


## Unfinished goals of the open chapter in table order, then those left open by earlier chapters (see `left_over_goals`).
func active_goals() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for g in goals_shown(current_chapter()):
		if not done.has(g.id):
			out.append(g)
	out.append_array(left_over_goals())
	return out


## Unfinished goals of the chapters already finished: those added after the chapter was finished.
func left_over_goals() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c in range(1, current_chapter()):
		for g in goals_shown(c):
			if not done.has(g.id):
				out.append(g)
	return out


## The goals of chapter `chapter` the player sees: an optional one that waits for a called event appears with its warning.
func goals_shown(chapter: int) -> Array[Dictionary]:
	return Goals.in_chapter(chapter).filter(func(g: Dictionary) -> bool:
		return done.has(g.id) or not g.has("called") or not Goals.is_optional(g) or Weather.is_announced(g.called, GameClock.absolute_hours()))


## "Storm in 9 h" or "Storm in 3 days" until the event that goal `g` waits for, "" while it is on or not called yet.
func countdown_of(g: Dictionary) -> String:
	var id: String = g.get("called", "")
	if id == "" or not Weather.has_calls() or Weather.is_uncalled(id) or Weather.intensity_now(id) > 0.0:
		return ""
	var now := GameClock.absolute_hours()
	var ahead := Weather.next_start(Weather.world_seed, id, now) - now
	if ahead <= 0.0:
		return ""
	return "Storm in %d h" % ceili(ahead) if ahead <= HOURS_SHOWN else "Storm in %d days" % roundi(ahead / Weather.HOURS_PER_DAY)


## The goal the HUD line shows, or {} when everything is done.
func next_goal() -> Dictionary:
	var list := active_goals()
	return list[0] if not list.is_empty() else {}


func is_done(id: String) -> bool:
	return done.has(id)


## Is goal `id` still to do, with its chapter reached?
func is_waiting(id: String) -> bool:
	return not done.has(id) and int(Goals.row(id).chapter) <= current_chapter()


## `Goals.hint_of`, led by who asks for what while the wish goal is open and a wish is up. The wish that lapses
## first is named: host and co-op client hold the same settlers, not always in the same order.
func hint_of(g: Dictionary) -> String:
	var hint := Goals.hint_of(g)
	if g.id != "first_wish" or done.has(g.id):
		return hint
	var asker: Settler = null
	for s in world.colony.settlers:
		if s.wish != "" and (asker == null or s.wish_until < asker.wish_until
				or (s.wish_until == asker.wish_until and s.settler_name < asker.settler_name)):
			asker = s
	if asker == null:
		return hint
	var wanted: String = Wishes.row(asker.wish).text
	return "%s asks for %s%s. %s" % [asker.settler_name, wanted.left(1).to_lower(), wanted.substr(1), hint]


func is_medal_done(id: String) -> bool:
	return medals_done.has(id)


func medal_count() -> int:
	return medals_done.size()


## How far along a goal is (capped at its count).
func progress_of(g: Dictionary) -> int:
	if done.has(g.id):
		return Goals.count_of(g)
	return mini(_measure(g), Goals.count_of(g))


## Day number the goal was finished on (0 when it is not done).
func day_done(id: String) -> int:
	return int(floorf(float(done[id]))) if done.has(id) else 0


## Day the last goal of a chapter was finished on (0 while it is open).
func chapter_day(chapter: int) -> int:
	if chapters_closed.has(str(chapter)):
		return int(chapters_closed[str(chapter)])
	var required: Array = Goals.in_chapter(chapter).filter(func(g: Dictionary) -> bool: return not Goals.is_optional(g))
	return _last_day(required.map(func(g: Dictionary) -> String: return g.id), done)


## Day the last of the goals `ids` was finished on by `finished` (goal id -> day), 0 while one is missing.
static func _last_day(ids: Array, finished: Dictionary) -> int:
	var last := 0.0
	for id: String in ids:
		if not finished.has(id):
			return 0
		last = maxf(last, float(finished[id]))
	return int(floorf(last))


# --- Events -------------------------------------------------------------------

## Something happened that a goal may be waiting for (`GoalTracker.note("settler_arrived")`).
func note(event: String, n := 1) -> void:
	_reset_on(event)
	_count_where(func(c: Dictionary) -> bool: return Goals.counts(c, "event", event), n)


## Starts the count of every unfinished goal that `event` resets over.
func _reset_on(event: String) -> void:
	if paused or world.mirror_mode:
		return
	for g in Goals.GOALS:
		if not done.has(g.id) and g.check.get("reset") == event and int(progress.get(g.id, 0)) > 0:
			progress[g.id] = 0  # not erased: a co-op client only takes over the entries it is sent
			changed.emit()


func _on_mined(_cell: Vector2i, item: String) -> void:
	_count_where(func(c: Dictionary) -> bool: return Goals.counts(c, "collect", item), 1)


func _on_vein_bonus(_cell: Vector2i, item: String, n: int) -> void:
	_count_where(func(c: Dictionary) -> bool: return Goals.counts(c, "collect", item), n)


func _on_made(item: String, n: int) -> void:
	_count_where(func(c: Dictionary) -> bool: return Goals.counts(c, "make", item), n)


func _on_building_changed(_b: Building) -> void:
	refresh()


func _on_settler_added(_s: Settler) -> void:
	note("settler_arrived")
	refresh()


func _on_wish_granted(_s: Settler, _wish: Dictionary) -> void:
	note("wish_granted")


func _on_find_collected(_kind: String) -> void:
	refresh()


func _on_fish_discovered(_item: String) -> void:
	refresh()


## Adds `n` to the counter of every unfinished goal or medal whose check `match_check` accepts. Refreshes only when one
## reaches its count: this runs for every item a colony makes, and a refresh walks every building and settler (#525).
func _count_where(match_check: Callable, n: int) -> void:
	if paused or world.mirror_mode:
		return
	var reached := false
	for g in Goals.GOALS:
		if not done.has(g.id) and match_check.call(g.check):
			reached = _set_counter(progress, str(g.id), int(progress.get(g.id, 0)) + n, Goals.count_of(g)) or reached
	for m: Dictionary in Medals.MEDALS:
		var id: String = str(m.id)
		if not medals_done.has(id) and match_check.call(m.check):
			reached = _set_counter(medal_progress, id, int(medal_progress.get(id, 0)) + n, Medals.count_of(m)) or reached
	if reached:
		refresh()


## Stores a counter. True when it reaches `target` with this step: later steps, while the chapter is still closed, do
## not count, because opening a chapter checks its goals anyway.
func _set_counter(counts_table: Dictionary, id: String, value: int, target: int) -> bool:
	var before := int(counts_table.get(id, 0))
	counts_table[id] = value
	return before < target and value >= target


## The current value of a goal's counter.
func _measure(g: Dictionary) -> int:
	if g.id == "first_wish" and world != null and world.colony.wishes.none_possible():
		return Goals.count_of(g)  # nothing is left to ask for, so the chapter must not wait for it
	return _measure_check(g.check, str(g.id), progress)


## The current value of a medal's counter.
func _measure_medal(m: Dictionary) -> int:
	return _measure_check(m.check, str(m.id), medal_progress)


func _measure_check(c: Dictionary, counter_id: String, counts_table: Dictionary) -> int:
	match str(c.kind):
		"build":
			return _built([c.id])
		"build_any":
			return _built(c.ids)
		"grid":
			return 1 if _on_pod_grid(c.id) else 0
		"settlers":
			return world.colony.settlers.size() if world != null else 0
		"stock":
			return _stored(c.item)
		"mood":
			return 1 if world != null and Mood.average(world.colony) > float(c.above) else 0
		"spire_base":
			var spire := world.find_building(SignalSpire.ID) as SignalSpire if world != null else null
			return 1 if spire != null and spire.repaired else 0
		"fish_rare":
			return _rare_fish_caught()
		"fish_all":
			return 1 if world != null and world.caught_fish.size() >= Items.FISH.size() else 0
		"finds":
			return world.finds.collected_count() if world != null else 0
		"goals":
			return done.size()
		"day":
			return GameClock.day_number()
		_:
			return int(counts_table.get(counter_id, 0))


func _rare_fish_caught() -> int:
	if world == null:
		return 0
	var n := 0
	for item: String in world.caught_fish:
		if Items.FISH.has(item) and int(Items.FISH[item].weight) <= Items.FISH_RARE:
			n += 1
	return n


## How many of `item` sit in crates, silos and the crash pod.
func _stored(item: String) -> int:
	var n := 0
	if world == null:
		return 0
	for b: Building in world.buildings.values():
		if b.is_storage() and b.storage != null:
			n += b.storage.count(item)
	return n


## Does a building `id` share a power network with the crash pod?
func _on_pod_grid(id: String) -> bool:
	if world == null:
		return false
	var net := world.power.net_of(world.find_building("crash_pod"))
	return net != null and net.members.any(func(b: Building) -> bool: return Buildings.counts_as(b.id, id))


func _built(ids: Array) -> int:
	if world == null:
		return 0
	var standing := {}  # building id -> how many; a big colony has hundreds of buildings but few kinds
	for b: Building in world.buildings.values():
		standing[b.id] = int(standing.get(b.id, 0)) + 1
	var n := 0
	for built_id: String in standing:
		if ids.any(func(id: String) -> bool: return Buildings.counts_as(built_id, id)):
			n += int(standing[built_id])
	return n


## Finishes every goal of the open chapter that is met, and checks every unearned medal.
func refresh() -> void:
	if world == null or paused or world.mirror_mode:
		return
	var any := false
	var again := true
	while again:
		again = false
		for g in active_goals():
			if _measure(g) >= Goals.count_of(g):
				_finish(g)
				any = true
				again = true  # may have opened a chapter whose goals are already true
	_close_chapters()
	for m: Dictionary in Medals.MEDALS:
		var id: String = str(m.id)
		if not medals_done.has(id) and _measure_medal(m) >= Medals.count_of(m):
			_earn_medal(m)
			any = true
	_call_next_storm()
	if any:
		changed.emit()


## Records the chapters before the open one as finished.
func _close_chapters() -> void:
	for c in range(1, current_chapter()):
		if not chapters_closed.has(str(c)):
			chapters_closed[str(c)] = chapter_day(c)


func _finish(g: Dictionary) -> void:
	done[g.id] = float(GameClock.day_number()) + GameClock.time_of_day()
	var reward: Dictionary = {} if _silent else Goals.reward_of(g)
	if not reward.is_empty():
		world.give_items(reward)
	if not _silent:
		goal_done.emit(g, reward)
		world.goal_finished.emit()


func _earn_medal(m: Dictionary) -> void:
	var id: String = str(m.id)
	if medals_done.has(id):
		return
	medals_done[id] = float(GameClock.day_number()) + GameClock.time_of_day()
	if not _silent:
		medal_earned.emit(m)


# --- Mirroring ----------------------------------------------------------------

## A co-op client takes over the host's `entries` (goal id, medal id or chapter -> value) of one `to_save` table. A goal or medal
## that is new here is announced as on the host, where its reward was paid.
func mirror(table: String, entries: Dictionary) -> void:
	match table:
		"done":
			for id: String in entries:
				var is_new := not done.has(id)
				done[id] = float(entries[id])
				if is_new:
					var g := Goals.row(id)
					goal_done.emit(g, Goals.reward_of(g))
					world.goal_finished.emit()
		"medals_done":
			for id: String in entries:
				var is_new := not medals_done.has(id)
				medals_done[id] = float(entries[id])
				if is_new:
					medal_earned.emit(Medals.row(id))
		"chapters_closed":
			chapters_closed.merge(entries, true)
		"progress":
			progress.merge(entries, true)
		"medal_progress":
			medal_progress.merge(entries, true)
	changed.emit()


# --- Saving -------------------------------------------------------------------

func to_save() -> Dictionary:
	return {
		"done": done.duplicate(),
		"chapters_closed": chapters_closed.duplicate(),
		"progress": progress.duplicate(),
		"medals_done": medals_done.duplicate(),
		"medal_progress": medal_progress.duplicate(),
	}


## Restores the log and medals. Without saved data (an old save) goals and medals that are
## already true from world state are ticked off quietly.
func from_save(d: Dictionary) -> void:
	done.clear()
	chapters_closed.clear()
	progress.clear()
	medals_done.clear()
	medal_progress.clear()
	var saved: Dictionary = d.get("done", {})
	var closed: Dictionary = d.get("chapters_closed", _closed_before(saved))
	for chapter: String in closed:
		chapters_closed[chapter] = int(closed[chapter])
	for id: String in saved:
		if not Goals.row(id).is_empty():
			done[id] = float(saved[id])
	var counts: Dictionary = d.get("progress", {})
	for id: String in counts:
		if not Goals.row(id).is_empty():  # ids from an older version (stay_alive) are dropped
			progress[id] = int(counts[id])
	var saved_medals: Dictionary = d.get("medals_done", {})
	for id: String in saved_medals:
		if not Medals.row(id).is_empty():
			medals_done[id] = float(saved_medals[id])
	var m_counts: Dictionary = d.get("medal_progress", {})
	for id: String in m_counts:
		if not Medals.row(id).is_empty():
			medal_progress[id] = int(m_counts[id])
	for g in Goals.GOALS:
		var medal: String = g.get("medal", "")
		if medals_done.has(medal) and not done.has(g.id):
			done[g.id] = medals_done[medal]
	_watched.clear()
	if Weather.storm_now() > 0.0:
		_on_weather_started(STORM)  # saved in the middle of a storm: the rest of it counts
	_silent = d.is_empty() or not d.has("medals_done")
	refresh()
	_silent = false
	changed.emit()


## The finished chapters of a save from before they were saved (#927), from its finished goals. `finished` still holds
## ids this version no longer has.
static func _closed_before(finished: Dictionary) -> Dictionary:
	var out := {}
	for i in Goals.REQUIRED_BEFORE_CLOSING.size():
		var day := _last_day(Goals.REQUIRED_BEFORE_CLOSING[i], finished)
		if day > 0:
			out[str(i + 1)] = day
	return out
