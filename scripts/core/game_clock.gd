extends Node
## Game time, separate from real time. Machines, the day cycle and needs use
## GameClock.scaled(delta), so speed controls (pause, 1x to 5x) affect them all
## while players still walk at normal speed. At speed 0 the whole world stops, players included (see
## `is_paused`); only the menus, the camera and build planning respond. Autoloaded as `GameClock`.

## A new in-game day began (the day number just reached).
signal day_started(day: int)

const SPEEDS := [0.0, 1.0, 2.0, 3.0, 5.0]
const ANIM_TIME_WRAP := 3600.0  # seconds, the same rollover as the shaders' built-in TIME

var speed_index := 1
var elapsed := 0.0  # total game seconds
## Real seconds the world has run unpaused. Shader and cosmetic animation reads this (global shader
## uniform `anim_time`) instead of TIME or the system clock, so it stops on pause but ignores 2x to 5x.
var anim_time := 0.0
var _last_day := 1

## One full day in game seconds (10 minutes at 1x). Runs start in the morning.
const DAY_LENGTH := 600.0
const START_TIME := 0.29  # fraction of a day, 0.29 = about 07:00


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


## Forget the day that was last announced; call after jumping `elapsed` (a loaded save) so no
## `day_started` fires for the jump.
func sync_day() -> void:
	_last_day = day_number()


func speed() -> float:
	return SPEEDS[speed_index]


## True at speed 0 (the pause key, or the pause menu): nothing in the world may move.
func is_paused() -> bool:
	return speed() == 0.0


func scaled(delta: float) -> float:
	return delta * speed()


func set_speed_index(i: int) -> void:
	speed_index = clampi(i, 0, SPEEDS.size() - 1)


func _process(delta: float) -> void:
	elapsed += scaled(delta)
	if not is_paused():
		anim_time = fmod(anim_time + delta, ANIM_TIME_WRAP)
		RenderingServer.global_shader_parameter_set("anim_time", anim_time)
	var day := day_number()
	if day > _last_day:
		_last_day = day
		day_started.emit(day)


func _unhandled_input(event: InputEvent) -> void:
	if GameSession.menu_open or GameSession.typing:  # pause menu or text input active
		return
	if event.is_action_pressed("game_pause"):
		set_speed_index(1 if speed_index == 0 else 0)
	elif event.is_action_pressed("game_faster"):
		set_speed_index(speed_index + 1)
	elif event.is_action_pressed("game_slower"):
		set_speed_index(max(1, speed_index - 1) if speed_index > 0 else 0)
