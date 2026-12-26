extends Node
## Game time, separate from real time. Machines, the day cycle and needs use
## GameClock.scaled(delta), so pause affects them all while the menus, camera
## and build planning still respond. At speed 0 the whole world stops, players included (see
## `is_paused`). Autoloaded as `GameClock`.

## A new in-game day began (the day number just reached).
signal day_started(day: int)
## A new season began on the day just reached (only while `GameSettings.seasons` is on); `season_id` is a Seasons row id.
signal season_changed(season_id: String)
## The speed index changed (0 = paused, 1 = 1x, 2 = 2x, 3 = 3x).
signal speed_changed(speed_index: int)
## Online co-op client: its player used the pause key; the host decides (see Requests).
signal pause_asked(paused: bool)

const SPEEDS := [0.0, 1.0, 2.0, 3.0]
const NOT_HELD := -1  # see `hold_for_menu`
const ANIM_TIME_WRAP := 3600.0  # seconds, the same rollover as the shaders' built-in TIME
const HOST_OVERRIDE := 0  # owner of a followed host's speed in `_speed_overrides`; players are 1 to Coop.MAX_PLAYERS
const SLEEP_OVERRIDE := -1  # owner of the night's fast-forward (see NightSleep)

var speed_index := 1
var _speed_overrides: Dictionary = {}  # owner_id -> multiplier while a temporary override (e.g. sitting at 4x) is active
## A co-op client (see BuildingStream): pause and speed are the host's, so what this side asks for is ignored.
var following_host := false
var pause_reason: String = ""  # non-empty when paused by an event (drives the HUD pause banner)
var paused_by := ""  # who used the pause key while the run was shared online; the HUD banner names them
var _resume_speed := 1  # non-zero speed index restored when resuming from pause
var _paused_event_keys: Dictionary = {}  # event_key -> true so each trigger pauses once per event
var elapsed := 0.0  # total game seconds
## Real seconds the world has run unpaused. Shader and cosmetic animation reads this (global shader
## uniform `anim_time`) instead of TIME or the system clock, so it stops on pause.
var anim_time := 0.0
var _last_day := 1

## One full day in game seconds (11.5 minutes at 1x, ~13% slower than 600 s). Runs start in the morning.
const DAY_LENGTH := 690.0
const START_TIME := 0.29  # fraction of a day, 0.29 = about 07:00
## Game seconds a jump lands past its mark, so float error can't read 12:00 as 11:59.
const JUMP_NUDGE := 0.001


## Game seconds one day takes. `DAY_LENGTH` is what a day measures on `elapsed`.
func day_seconds() -> float:
	return Tuning.num("day_length")


## 0..1 through the current day, 0 = midnight, 0.5 = noon.
func time_of_day() -> float:
	return fposmod(START_TIME + elapsed / DAY_LENGTH, 1.0)


## Game hours since the first midnight (day N starts at (N - 1) * 24); the weather schedule runs on this.
func absolute_hours() -> float:
	return (START_TIME + elapsed / DAY_LENGTH) * 24.0


func day_number() -> int:
	return int((START_TIME + elapsed / DAY_LENGTH)) + 1


## 0 at night, 1 in full daylight, with soft dawn and dusk (06:00 to 20:00).
func daylight() -> float:
	var hours := time_of_day() * 24.0
	if hours < 5.0 or hours > 21.0:
		return 0.0
	if hours < 7.0:
		return (hours - 5.0) / 2.0
	if hours > 19.0:
		return (21.0 - hours) / 2.0
	return 1.0


## Minutes since midnight in the current day.
func minutes_of_day() -> int:
	return int(time_of_day() * 24.0 * 60.0)


func clock_text() -> String:
	var minutes := minutes_of_day()
	return "Day %d  %02d:%02d" % [day_number(), minutes / 60, minutes % 60]


## The absolute hour (see `absolute_hours`) at which the clock next reads `hour_of_day` (0..24).
func next_hours_at(hour_of_day: float) -> float:
	var now := absolute_hours()
	return now + fposmod(hour_of_day - fposmod(now, 24.0), 24.0)


## Skips ahead to absolute hour `hours`. Never goes back: timers in the run only count up.
func jump_to_hours(hours: float) -> void:
	elapsed = maxf(elapsed, (hours / 24.0 - START_TIME) * DAY_LENGTH + JUMP_NUDGE)


## Forget the day that was last announced; call after jumping `elapsed` (a loaded save) so no
## `day_started` fires for the jump.
func sync_day() -> void:
	_last_day = day_number()


## Stops time while a menu is open (`on`) and the run is offline, and puts the speed back when that no longer holds.
## Call it again when a friend may have joined or left. `held` is what the last call returned, first NOT_HELD: the
## speed to go back to.
func hold_for_menu(on: bool, held: int) -> int:
	on = on and not is_shared_online()
	if on == (held != NOT_HELD):
		return held
	var before := speed_index
	set_speed_index(0 if on else held)
	return before if on else NOT_HELD


func speed() -> float:
	if speed_index == 0:
		return 0.0
	if not _speed_overrides.is_empty():
		var best := 0.0
		for v: Variant in _speed_overrides.values():
			best = maxf(best, float(v))
		if best > 0.0:
			return best
	return SPEEDS[speed_index]


## Temporarily overrides the simulation speed multiplier for `owner_id` (e.g. player index while sitting at 4x).
func set_speed_override(mult: float, owner_id: int = 0) -> void:
	if following_host:
		return
	if mult > 0.0:
		_speed_overrides[owner_id] = mult
	else:
		_speed_overrides.erase(owner_id)


## Clears the temporary speed override held by `owner_id`; returns true when no overrides remain.
func clear_speed_override(owner_id: int = 0) -> bool:
	_speed_overrides.erase(owner_id)
	return _speed_overrides.is_empty()


## Clears every temporary speed override and resets any player's sit fast-forward flag.
func clear_speed_overrides() -> void:
	_speed_overrides.clear()
	for n: Node in get_tree().get_nodes_in_group("players"):
		if n is Player:
			(n as Player).sit_fast_forward = false


## True while a player on another machine shares this run, on either side.
func is_shared_online() -> bool:
	return following_host or get_tree().get_nodes_in_group("players").any(
			func(n: Node) -> bool: return n is Player and (n as Player).remote)


## True while this side's pause menu also stops the world. Online it stops only its own player's input.
func menu_freezes_world() -> bool:
	return GameSession.menu_open and not is_shared_online()


## True while the night is being slept through (see NightSleep).
func is_asleep() -> bool:
	return _speed_overrides.has(SLEEP_OVERRIDE)


## True at speed 0 (the pause key, or the pause menu): nothing in the world may move.
func is_paused() -> bool:
	return speed() == 0.0


## True when paused by an event (a non-empty pause reason is active).
func is_event_paused() -> bool:
	return is_paused() and not pause_reason.is_empty()


## The non-zero speed index that resuming restores.
func resume_speed_index() -> int:
	return clampi(_resume_speed, 1, SPEEDS.size() - 1)


## Forget previously auto-paused event keys (call on a new run or test reset).
func clear_auto_pause_history() -> void:
	_paused_event_keys.clear()


## Pause the game because of an event, showing `reason` in the HUD pause banner.
func pause_for_event(reason: String) -> void:
	if following_host:
		return
	if not is_paused():
		_resume_speed = speed_index
	pause_reason = reason.strip_edges()
	set_speed_index(0)


## The pause key of a player: stops time or resumes it. `by` is named in the banner, "" offline.
func pause_by_player(paused: bool, by: String) -> void:
	if not paused:
		resume_from_pause()
	elif speed_index != 0:  # already paused: the first name stays
		set_speed_index(0)
		paused_by = by


## Pause once for `event_key` if auto-pause is enabled for `trigger`.
## Returns true when this call paused the game. A sleeping colony is never paused: the dawn card reports instead.
func request_auto_pause(trigger: String, event_key: String, reason: String) -> bool:
	if following_host or is_asleep() or not GameSettings.auto_pause_enabled(trigger):
		return false
	if event_key != "" and _paused_event_keys.has(event_key):
		return false
	if event_key != "":
		_paused_event_keys[event_key] = true
	if is_paused() and not is_event_paused():
		return false
	pause_for_event(reason)
	return true


## Resume play at the speed that was active before pausing.
func resume_from_pause() -> void:
	set_speed_index(resume_speed_index())


func scaled(delta: float) -> float:
	return delta * speed()


func set_speed_index(i: int) -> void:
	if following_host:
		return
	var prev := speed_index
	var target := clampi(i, 0, SPEEDS.size() - 1)
	if target > 0:
		_resume_speed = target
	elif not is_paused():
		_resume_speed = speed_index
	speed_index = target
	if not is_paused():
		pause_reason = ""
		paused_by = ""
	if speed_index != prev:
		speed_changed.emit(speed_index)


## Takes over the host's pause and speed. `multiplier` is what it runs at, e.g. 4.0 while a seated player passes time.
func follow_host(index: int, multiplier: float, reason: String, by: String = "") -> void:
	following_host = true
	var changed := index != speed_index
	speed_index = index
	pause_reason = reason
	paused_by = by
	_speed_overrides = {HOST_OVERRIDE: multiplier} if multiplier > 0.0 and multiplier != SPEEDS[index] else {}
	if index > 0:
		_resume_speed = index  # for the pause key once the session ends
	if changed:
		speed_changed.emit(speed_index)


func stop_following_host() -> void:
	if following_host:
		following_host = false
		_speed_overrides.clear()


func _process(delta: float) -> void:
	# A tuned day length changes how fast the clock runs, so the day, the time and every stored timestamp stay.
	elapsed += scaled(delta) * DAY_LENGTH / day_seconds()
	if not is_paused():
		anim_time = fmod(anim_time + delta, ANIM_TIME_WRAP)
		RenderingServer.global_shader_parameter_set("anim_time", anim_time)
	var day := day_number()
	if day > _last_day:
		_last_day = day
		day_started.emit(day)
		if GameSettings.seasons and Seasons.is_first_day(day):
			season_changed.emit(Seasons.id_at(day))


func _unhandled_input(event: InputEvent) -> void:
	if GameSession.menu_open or GameSession.typing:  # pause menu or text input
		return
	if event.is_action_pressed("game_pause"):
		_press_pause(speed_index != 0)
	elif (is_event_paused() or paused_by != "") and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		_press_pause(false)
		get_viewport().set_input_as_handled()
	elif following_host:  # the speed is the host's
		return
	elif event is InputEventKey and event.pressed and not event.echo and event.is_command_or_control_pressed() and not event.alt_pressed:  # Cmd on macOS
		match event.keycode:
			KEY_1:
				clear_speed_overrides()
				set_speed_index(1)
				get_viewport().set_input_as_handled()
			KEY_2:
				clear_speed_overrides()
				set_speed_index(2)
				get_viewport().set_input_as_handled()
			KEY_3:
				clear_speed_overrides()
				set_speed_index(3)
				get_viewport().set_input_as_handled()


func _press_pause(paused: bool) -> void:
	if following_host:
		pause_asked.emit(paused)
		return
	var by := ""
	if is_shared_online():  # the keys at the host's machine are player 1's
		for n: Node in get_tree().get_nodes_in_group("players"):
			if n is Player and (n as Player).player_index == 1:
				by = (n as Player).colonist_name
	pause_by_player(paused, by)
