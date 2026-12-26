class_name NightSleep
extends Node
## Sleeping the night away: the clock runs fast until dawn while the colony keeps simulating as usual,
## and what happened is tallied for the dawn summary. Owned by main.gd (`world.sleep`), never saved:
## a loaded run starts awake.

## Dawn was reached. Keys: items {item: count}, lowest_power (0..1), arrivals [names], events [texts], weather [names].
signal dawn(summary: Dictionary)

const BEDTIME_FROM_MINUTE := 20 * 60
const BEDTIME_UNTIL_MINUTE := 4 * 60  # inclusive
const WAKE_HOUR := 6.0
const SPEED := 8.0

var world: World
var coop: Coop  # tells which players are on another machine
var sleeper: Player  # null while nobody sleeps
var bed: Habitat
var _wake_at := 0.0  # GameClock.elapsed at which the sleeper gets up
var _started_at := 0.0
var _lowest_power := 1.0
var _arrivals: Array[String] = []
var _events: Array[String] = []


## Call after `world.goals` and `world.stats` exist.
func setup(p_world: World) -> void:
	world = p_world
	world.weather_started.connect(func(id: String) -> void: _note(str(Weather.EVENTS[id].name)))
	world.meteor_landed.connect(func(_cell: Vector2i) -> void: _note("A meteor landed"))
	world.colony.visitor_arrived.connect(_on_visitor_arrived)
	world.colony.wishes.granted.connect(func(s: Settler, _wish: Dictionary) -> void: _note("%s's wish came true" % s.settler_name))
	world.colony.festivals.started.connect(func() -> void: _note("A festival began"))
	world.goals.goal_done.connect(func(goal: Dictionary, _reward: Dictionary) -> void: _note("Goal complete: %s" % InputSetup.with_keys(str(goal.title))))
	world.goals.medal_earned.connect(func(medal: Dictionary) -> void: _note("Medal: %s" % medal.name))
	GameClock.season_changed.connect(func(_id: String) -> void: _note("%s season began" % Seasons.season_at(GameClock.day_number()).name))


## A night is being slept through (also in the frame a leaving co-op player's colonist is freed).
func is_active() -> bool:
	return _wake_at > 0.0


static func is_bedtime(minute_of_day: int) -> bool:
	return minute_of_day >= BEDTIME_FROM_MINUTE or minute_of_day <= BEDTIME_UNTIL_MINUTE


## Why nobody can be put to bed in `habitat` now, "" when this side's player can.
func sleep_why(habitat: Habitat) -> String:
	if GameClock.following_host:
		return "Only the host can sleep"
	if habitat.free_beds() <= 0:
		return "You need a free bed to sleep here"
	if not is_bedtime(GameClock.minutes_of_day()):
		return "You can sleep here from %02d:00" % (BEDTIME_FROM_MINUTE / 60)
	if is_active():
		return "Someone is already asleep"
	return "Storm warning: too windy to sleep" if Player.is_storm_warning() else ""


## Puts `player` to bed in `habitat`. Returns the message to show, or "" when this is no time or place to sleep.
func try_sleep(player: Player, habitat: Habitat) -> String:
	if not is_bedtime(GameClock.minutes_of_day()) or habitat.free_beds() <= 0:
		return ""
	if GameClock.following_host or (coop != null and coop.remotes.has(player.player_index)):  # only the host's player sleeps online
		return "Only the host can sleep the night away"
	if is_active():
		return "Someone is already asleep, time is passing"
	if Player.is_storm_warning():
		return "Storm warning: too windy to sleep"
	sleeper = player
	bed = habitat
	player.velocity = Vector2.ZERO
	player.mine_progress = 0.0
	var hours := GameClock.absolute_hours()
	var wake_hours := floorf(hours / Weather.HOURS_PER_DAY) * Weather.HOURS_PER_DAY + WAKE_HOUR
	if wake_hours <= hours:
		wake_hours += Weather.HOURS_PER_DAY
	_wake_at = (wake_hours / Weather.HOURS_PER_DAY - GameClock.START_TIME) * GameClock.DAY_LENGTH
	_started_at = GameClock.elapsed
	_lowest_power = world.power.ratio
	_arrivals.clear()
	_events.clear()
	GameClock.set_speed_override(SPEED, GameClock.SLEEP_OVERRIDE)
	return InputSetup.with_keys("Sleeping until %02d:00 (move or {cancel} to get up)" % int(WAKE_HOUR))


## Gets the sleeper up before dawn; `reason` is shown to them.
func wake(reason := "You got up") -> void:
	if not is_active():
		return
	if is_instance_valid(sleeper):
		sleeper.message.emit(reason)
	_end()


func _end() -> void:
	sleeper = null
	bed = null
	_wake_at = 0.0
	GameClock.clear_speed_override(GameClock.SLEEP_OVERRIDE)


func _process(_delta: float) -> void:
	if not is_active():
		return
	if not GameClock.is_asleep():  # a speed key dropped the override
		wake()
	elif not is_instance_valid(sleeper) or not is_instance_valid(bed) or world.building_at(bed.cell) != bed:
		wake("Your bed is gone")
	elif Player.is_storm_warning():
		wake("Storm warning! You got up")
	else:
		_lowest_power = minf(_lowest_power, world.power.ratio)
		if GameClock.elapsed >= _wake_at:
			GameClock.elapsed = _wake_at  # a fast frame must not run past dawn
			var summary := _summary()
			_end()
			dawn.emit(summary)


func _summary() -> Dictionary:
	var today: Array[String] = []
	for id: String in Weather.EVENTS:
		if Weather.is_on_day(Weather.world_seed, id, GameClock.day_number()):
			today.append(str(Weather.EVENTS[id].name))
	return {"items": world.stats.made_since(_started_at), "lowest_power": _lowest_power,
		"arrivals": _arrivals.duplicate(), "events": _events.duplicate(), "weather": today}


func _note(text: String) -> void:
	if is_active():
		_events.append(text)


func _on_visitor_arrived(s: Settler) -> void:
	if is_active():
		_arrivals.append(s.settler_name)
