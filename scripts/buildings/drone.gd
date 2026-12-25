class_name Drone
extends Node2D
## A small hauler drone owned by a DroneHub. Flies in straight lines (ignores terrain),
## carries up to CARRY items per trip (more from a Mk2 hub, see DroneHub.carry). Jobs come from the world's Logistics; moves in game time.

static var SPEED: float:  # px per game second
	get:
		return Tuning.num("drone_speed")
static var CARRY: int:
	get:
		return Tuning.count("drone_load")

var hub
var home := Vector2.ZERO
var job := {}  # {source, dest, item, count} while heading to pick up
var _delivery := {}  # the job being delivered: its claim on the destination is dropped when the cargo is down
var dest: Building = null  # where the cargo goes
var cargo_id := ""
var cargo := 0


func _ready() -> void:
	add_to_group("drones")
	top_level = true
	global_position = home


func _process(delta: float) -> void:
	# A drone without a hub is a copy of one on a co-op host (see MoverStream).
	if hub == null or hub.world.mirror_mode or GameClock.is_paused():  # a zero step would still load or unload a drone that is already there
		return
	var dt: float = GameClock.scaled(delta) * hub.power_ratio()
	if cargo > 0 or not job.is_empty():
		hub.nothing_to_do = false  # a pick-up or delivery can make work for the next drone
	if cargo > 0:
		_deliver(dt)
	elif not job.is_empty():
		_pick_up(dt)
	elif dt > 0.0:
		job = hub.request_job()
		if job.is_empty():
			_fly_to(home, dt)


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
			if cargo_id == "iron_plate" and dest.is_storage():
				hub.world.goal_event.emit(Goals.STORED_PLATE, before - cargo)
		if cargo == 0:
			cargo_id = ""
			dest = null
			_finish_delivery()


## The hub is going away: gives up both claims and puts the cargo in storage, or on the ground at the hub.
func shut_down() -> void:
	_end_job()
	_finish_delivery()
	if cargo > 0:
		hub.world.stow_items(cargo_id, cargo, hub.global_position)
		cargo = 0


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
	var step: float = SPEED * hub.world.trade.drone_speed_mult() * dt
	if to.length() <= step:
		global_position = target
		return true
	global_position += to.normalized() * step
	return false
