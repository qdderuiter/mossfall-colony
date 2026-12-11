class_name CameraRig
extends Camera2D
## Follow camera for one player: smooth follow, scroll-wheel zoom (also +/- on
## the keypad) and a slight push-in while mining.

const ZOOM_MIN := 0.8
const ZOOM_MAX := 2.5
const ZOOM_STEP := 1.1  # multiplier per wheel notch
const ZOOM_SMOOTH := 8.0
const MINE_ZOOM := 1.08  # extra zoom factor while mining
const FOLLOW_SPEED := 8.0

var base_zoom := 1.25
var player: Player


func _ready() -> void:
	position_smoothing_enabled = true
	position_smoothing_speed = FOLLOW_SPEED
	zoom = Vector2.ONE * base_zoom


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_by(ZOOM_STEP)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_by(1.0 / ZOOM_STEP)


func zoom_by(factor: float) -> void:
	base_zoom = clampf(base_zoom * factor, ZOOM_MIN, ZOOM_MAX)


func _process(delta: float) -> void:
	var want := base_zoom * (MINE_ZOOM if player != null and player.is_swinging() else 1.0)
	zoom = zoom.lerp(Vector2.ONE * want, clampf(delta * ZOOM_SMOOTH, 0.0, 1.0))
