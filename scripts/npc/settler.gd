class_name Settler
extends CharacterBody2D
## A settler who lives in a habitat: walks out in the morning, spends the working day near home
## and goes back to sleep indoors at night. Moves along grid paths, so it needs no physics:
## it sits on its own collision layer and never blocks the player.

const SPEED := 110.0  # px per game second
const WORK_START := 7.0  # hours
const WORK_END := 19.0
const ARRIVE_DIST := 6.0  # px from a waypoint that counts as reached
const WANDER_RADIUS := 3  # cells around the door for idle wandering
const WANDER_PAUSE_MIN := 3.0  # game seconds between idle strolls
const WANDER_PAUSE_MAX := 9.0
const LAYER_SETTLER := 2  # collision layer bit

var settler_name := ""
var suit_color := Color.WHITE
var accent_color := Color.WHITE
var home: Habitat
var colony: Colony
var world: World
var at_home := true  # indoors (asleep, or staying in): hidden and not walking
var hungry := false
var facing := Vector2.DOWN
var moving := false  # moved during the last step, for the walk animation
var _path: Array[Vector2] = []  # world positions still to visit
var _goal := Vector2i(-1, -1)
var _path_version := -1
var _wait := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("settlers")
	collision_layer = LAYER_SETTLER
	collision_mask = 0
	_rng.seed = hash(settler_name)
	_wait = _rng.randf_range(WANDER_PAUSE_MIN, WANDER_PAUSE_MAX)


func _process(delta: float) -> void:
	step(GameClock.scaled(delta))


## Does the day plan say work now (07:00 to 19:00)?
func is_work_time() -> bool:
	var hours := GameClock.time_of_day() * 24.0
	return hours >= WORK_START and hours < WORK_END


## Needs met: fed and the home has air.
func can_work() -> bool:
	return not hungry and is_instance_valid(home) and home.is_aired()


## One tick of game time: wake and work by day, walk home and sleep at night or when a need is unmet.
func step(dt: float) -> void:
	moving = false
	if not is_instance_valid(home) or dt <= 0.0:
		return
	if is_work_time() and can_work():
		if at_home:
			_leave_home()
		_work(dt)
	elif not at_home:
		if _walk_to(home.door_cell(), dt):
			_enter_home()


func _leave_home() -> void:
	at_home = false
	position = _local(world.center_of(colony.nearest_free(home.door_cell())))
	_path.clear()
	_goal = Vector2i(-1, -1)


func _enter_home() -> void:
	at_home = true
	_path.clear()
	_goal = Vector2i(-1, -1)
	position = _local(world.center_of(home.door_cell()))


## Free time: stroll around the door now and then.
func _work(dt: float) -> void:
	if not _path.is_empty():
		_follow(dt)
		return
	_wait -= dt
	if _wait > 0.0:
		return
	_wait = _rng.randf_range(WANDER_PAUSE_MIN, WANDER_PAUSE_MAX)
	var offset := Vector2i(_rng.randi_range(-WANDER_RADIUS, WANDER_RADIUS), _rng.randi_range(-WANDER_RADIUS, WANDER_RADIUS))
	_walk_to(colony.nearest_free(home.door_cell() + offset), 0.0)


## Walks along the path to `cell`; true once standing on it (or when no path exists).
func _walk_to(cell: Vector2i, dt: float) -> bool:
	if cell != _goal or _path_version != colony.grid_version:
		_goal = cell
		_path_version = colony.grid_version
		_path.clear()
		for c in colony.find_path(home.cell, world.cell_of(global_position), cell):
			_path.append(world.center_of(c))
		if _path.is_empty():
			return true  # already there, or no way: the caller settles it where it stands
	_follow(dt)
	return _path.is_empty()


func _follow(dt: float) -> void:
	var left := SPEED * dt
	while left > 0.0 and not _path.is_empty():
		var to := _path[0] - global_position
		var d := to.length()
		if d <= maxf(left, ARRIVE_DIST * 0.5):
			global_position = _path[0]
			left -= d
			_path.remove_at(0)
		else:
			global_position += to / d * left
			left = 0.0
		if d > 0.01:
			facing = to / d
			moving = true


func _local(world_pos: Vector2) -> Vector2:
	return get_parent().to_local(world_pos) if get_parent() else world_pos


## Name and state in one line, for the tag and for using the settler.
func status_text() -> String:
	return "%s: %s" % [settler_name, "at home" if at_home else "outside"]
