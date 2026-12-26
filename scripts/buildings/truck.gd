class_name Truck
extends Node2D
## The haul truck of one route (#198). It drives the road between two depots, unloads what it carries and takes back
## what the other end wants more (Logistics.find_load). HaulRoutes owns and steps it on game time; TruckView draws it.
## On a co-op client it only shows where the host's truck is (see MoverStream).

static var SPEED: float:  # px per game second
	get:
		return Tuning.num("truck_speed") * World.TILE
const STACKS := 24  # it carries this many full stacks
const DWELL := 2.0  # game seconds at a depot before it unloads and loads, and between two looks for a load
const WORK_LIGHT := 0.5  # daylight it needs to work: 06:00 to 20:00

var ends: Array[Vector2i] = []  # anchor cells of the route's depots, home first
var target := 0  # index in `ends` of the depot it drives to, or stands at while `parked`
var parked := true
var wait := DWELL
var cargo := Inventory.new(STACKS)  # each unit aboard is claimed at the target depot, as a drone's delivery is
var facing := Vector2.DOWN
var moving := false
var loaded := false
var _routes: HaulRoutes  # null on a co-op client
var _path: Array[Vector2i] = []  # road cells still to drive
var _path_version := -1  # HaulRoutes.version the path was worked out for


func setup(routes: HaulRoutes, p_ends: Array[Vector2i]) -> void:
	_routes = routes
	ends = p_ends


func _ready() -> void:
	add_to_group("trucks")


static func is_working_hours() -> bool:
	return GameClock.daylight() >= WORK_LIGHT


## One step of `dt` game seconds. At night and on a blocked route it stands where it is.
func advance(dt: float) -> void:
	moving = false
	var here := _routes.depot_at(ends[target])
	if not is_working_hours() or here == null or _routes.is_blocked(here):
		return
	if _path_version != _routes.version:
		_plan_path(here)
	if parked:
		_work(here, dt)
	else:
		_drive(dt)


## Finds the road from where it stands to `to`. A truck cut off from an open route is put back at its start.
func _plan_path(to: Depot) -> void:
	_path_version = _routes.version
	_path = _routes.path_from(_routes.cell_at(global_position), to)
	if _path.is_empty():
		var route := _routes.route_of(to)
		global_position = _routes.world.center_of(route[0])
		_path = _routes.path_from(route[0], to)
	var is_past_first := _path.size() > 1 \
		and (global_position - _routes.world.center_of(_path[0])).dot(Vector2(_path[1] - _path[0])) > 0.0
	if is_past_first:
		_path.pop_front()  # else it would back up to the middle of the cell it is leaving
	if _path.size() > 1:
		parked = false  # the road beside the depot moved, so its stop did too


func _drive(dt: float) -> void:
	var left := SPEED * dt
	while left > 0.0 and not _path.is_empty():
		var stop := _routes.world.center_of(_path[0])
		var to := stop - global_position
		if to.length() > left:
			global_position += to.normalized() * left
			left = 0.0
		else:
			global_position = stop
			left -= to.length()
			_path.pop_front()
		if not to.is_zero_approx():
			facing = to.normalized()
			moving = true
	if _path.is_empty():
		parked = true
		wait = DWELL


## Standing at `here`: unloads, then leaves with a load, or empty when the other end has one for this side.
func _work(here: Depot, dt: float) -> void:
	wait -= dt
	if wait > 0.0:
		return
	wait = DWELL
	_unload(here)
	if loaded:
		return  # `here` is full: the rest stays aboard until there is room
	var there := _routes.depot_at(ends[1 - target])
	var logistics := _routes.world.logistics
	var load_up := logistics.find_load(here, there, STACKS)
	if load_up.is_empty() and logistics.find_load(there, here, STACKS).is_empty():
		return
	for item: String in load_up:
		cargo.add(item, here.take_item(item, load_up[item]))
	target = 1 - target
	claim_cargo()
	parked = false
	_plan_path(there)


func _unload(here: Depot) -> void:
	var aboard := cargo_counts()
	for item: String in aboard:
		var put: int = aboard[item] - here.deliver(item, aboard[item])
		cargo.remove(item, put)
		_routes.world.logistics.release_dest({"dest": here, "item": item, "count": put})
	loaded = not cargo_counts().is_empty()


## Tells the job system what is on its way, so no drone brings the same units.
func claim_cargo() -> void:
	var aboard := cargo_counts()
	loaded = not aboard.is_empty()
	for item: String in aboard:
		_routes.world.logistics.claim_dest(_routes.depot_at(ends[target]), item, aboard[item])


## The route is gone: gives up its claims and puts the cargo in the nearest storage, or on the ground.
func shut_down() -> void:
	var aboard := cargo_counts()
	for item: String in aboard:
		_routes.world.logistics.release_dest({"dest": _routes.depot_at(ends[target]), "item": item, "count": aboard[item]})
		_routes.world.stow_items(item, aboard[item], global_position)
	cargo.clear()


## What is aboard, item -> count.
func cargo_counts() -> Dictionary:
	var out := {}
	for s: Variant in cargo.slots:
		if s != null:
			out[s.id] = out.get(s.id, 0) + s.count
	return out


func to_save() -> Dictionary:
	return {"home": [ends[0].x, ends[0].y], "away": [ends[1].x, ends[1].y], "x": global_position.x, "y": global_position.y,
		"facing": [facing.x, facing.y], "target": target, "parked": parked, "wait": wait, "cargo": cargo.to_save()}


## Call it once the truck is in the tree.
func from_save(d: Dictionary) -> void:
	global_position = Vector2(float(d.x), float(d.y))
	facing = Vector2(float(d.facing[0]), float(d.facing[1]))
	target = clampi(int(d.target), 0, 1)
	parked = bool(d.parked)
	wait = float(d.wait)
	cargo.from_save(d.cargo)
	loaded = not cargo_counts().is_empty()
