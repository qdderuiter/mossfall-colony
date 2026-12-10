extends Node2D
## A small hauler drone owned by a DroneHub. Flies in straight lines (ignores
## terrain), carries up to CARRY items per trip. Moves in game time.

const SPEED := 150.0  # px per game second
const CARRY := 10

var hub
var home := Vector2.ZERO
var source: Building = null
var dest: Building = null
var cargo_id := ""
var cargo := 0
var _bob := 0.0


func _ready() -> void:
	top_level = true
	z_index = 20  # flies above everything
	global_position = home


func _process(delta: float) -> void:
	var dt: float = GameClock.scaled(delta) * hub.power_ratio()
	_bob += dt * 5.0
	if cargo > 0:
		if dest == null or not is_instance_valid(dest) or not dest.accepts_delivery(cargo_id):
			dest = hub.find_destination(cargo_id, global_position)
		if dest == null:
			_fly_to(home, dt)  # nowhere to put it; wait at home
		elif _fly_to(dest.global_position + Vector2(0, -30), dt):
			cargo = dest.deliver(cargo_id, cargo)
			if cargo == 0:
				cargo_id = ""
				dest = null
	else:
		if source == null or not is_instance_valid(source) or not source.has_output():
			source = hub.find_source(self)
		if source == null:
			_fly_to(home, dt)
		elif _fly_to(source.global_position + Vector2(0, -30), dt):
			var got: Dictionary = source.take_output(CARRY)
			source = null
			if not got.is_empty() and got.count > 0:
				cargo_id = got.id
				cargo = got.count
	queue_redraw()


## Moves toward `target`; returns true once there.
func _fly_to(target: Vector2, dt: float) -> bool:
	var to := target - global_position
	var step := SPEED * dt
	if to.length() <= step:
		global_position = target
		return true
	global_position += to.normalized() * step
	return false


func _draw() -> void:
	var y := sin(_bob) * 3.0
	# shadow far below to sell the height
	draw_set_transform(Vector2(0, 30), 0, Vector2(1, 0.35))
	draw_circle(Vector2.ZERO, 9, Color(0, 0, 0, 0.2))
	draw_set_transform(Vector2(0, y))
	draw_line(Vector2(-12, -2), Vector2(12, -2), Color(0.2, 0.2, 0.25), 2)
	draw_circle(Vector2(-12, -3), 4, Color(0.8, 0.9, 1.0, 0.5))
	draw_circle(Vector2(12, -3), 4, Color(0.8, 0.9, 1.0, 0.5))
	draw_circle(Vector2.ZERO, 7, Color(0.92, 0.92, 0.95))
	draw_circle(Vector2(0, 1), 3, Color(0.3, 0.85, 1.0))
	if cargo > 0:
		draw_circle(Vector2(0, 10), 5, Items.item_color(cargo_id))
