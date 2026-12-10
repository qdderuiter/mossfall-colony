extends Node
## Game time, separate from real time. Machines, the day cycle and needs use
## GameClock.scaled(delta), so speed controls (pause, 1x to 5x) affect them all
## while players still walk at normal speed. Autoloaded as `GameClock`.

signal speed_changed(speed: float)

const SPEEDS := [0.0, 1.0, 2.0, 3.0, 5.0]

var speed_index := 1
var elapsed := 0.0  # total game seconds


func speed() -> float:
	return SPEEDS[speed_index]


func scaled(delta: float) -> float:
	return delta * speed()


func set_speed_index(i: int) -> void:
	speed_index = clampi(i, 0, SPEEDS.size() - 1)
	speed_changed.emit(speed())


func _process(delta: float) -> void:
	elapsed += scaled(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("game_pause"):
		set_speed_index(1 if speed_index == 0 else 0)
	elif event.is_action_pressed("game_faster"):
		set_speed_index(speed_index + 1)
	elif event.is_action_pressed("game_slower"):
		set_speed_index(max(1, speed_index - 1) if speed_index > 0 else 0)
