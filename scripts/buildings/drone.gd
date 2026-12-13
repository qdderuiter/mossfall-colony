class_name Drone
extends Node2D
## A small hauler drone owned by a DroneHub. Flies in straight lines (ignores terrain),
## carries up to CARRY items per trip. Jobs come from the world's Logistics; moves in game time.

const SPEED := 150.0  # px per game second
const CARRY := 10

var hub
var home := Vector2.ZERO
var job := {}  # {source, dest, item, count} while heading to pick up
var _delivery := {}  # the job being delivered: its claim on the destination is dropped when the cargo is down
var dest: Building = null  # where the cargo goes
var cargo_id := ""
var cargo := 0
var _bob := 0.0


func _ready() -> void:
	top_level = true
	z_index = 20  # flies above everything
	global_position = home


func _process(delta: float) -> void:
	if GameClock.is_paused():  # a zero step would still load or unload a drone that is already there
		return
	var dt: float = GameClock.scaled(delta) * hub.power_ratio()
	_bob += dt * 5.0
	if cargo > 0:
		_deliver(dt)
	elif not job.is_empty():
		_pick_up(dt)
	elif dt > 0.0:
		job = hub.request_job()
		if job.is_empty():
			_fly_to(home, dt)
	queue_redraw()


func _pick_up(dt: float) -> void:
	var source = job.source  # untyped: it may have been freed since the job was made
	if not is_instance_valid(source) or not is_instance_valid(job.dest):
		_end_job()
		return
	if not _fly_to(source.global_position + Vector2(0, -30), dt):
		return
	var got: int = source.take_item(job.item, job.count)
	hub.world.logistics.release_source(job)
	if got > 0:
		cargo_id = job.item
		cargo = got
		dest = job.dest
		_delivery = job
	else:
		hub.world.logistics.release_dest(job)
	job = {}


func _deliver(dt: float) -> void:
	if dest == null or not is_instance_valid(dest) or not dest.accepts_delivery(cargo_id):
		_finish_delivery()
		dest = hub.find_destination(cargo_id, global_position)
	if dest == null:
		_fly_to(home, dt)  # nowhere to put it; wait at home
	elif _fly_to(dest.global_position + Vector2(0, -30), dt):
		var before := cargo
		cargo = dest.deliver(cargo_id, cargo)
		# Only fresh production counts for the colony log (not stock moved between buildings).
		if is_instance_valid(_delivery.get("source")) and not _delivery.source.is_storage():
			hub.world.goal_event.emit("drone_delivery", before - cargo)
		if cargo == 0:
			cargo_id = ""
			dest = null
			_finish_delivery()


## Drops the delivery claim of the job that brought the cargo (else the destination stops asking for more).
func _finish_delivery() -> void:
	if not _delivery.is_empty():
		hub.world.logistics.release_dest(_delivery)
		_delivery = {}


func _end_job() -> void:
	if not job.is_empty():
		hub.world.logistics.release_source(job)
		hub.world.logistics.release_dest(job)
	job = {}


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
