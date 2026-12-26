class_name HaulRoutes
extends RefCounted
## The truck routes (#198), owned by World. Two depots that no route uses yet become one as soon as an unbroken line of
## road cells joins them, the nearest pair first. They stay partners while both stand: a gap in the road only blocks
## the route until the road is whole again. Each route has one truck. The pairs are saved on the depots and the
## trucks here. A co-op client works out the paths itself, and MoverStream moves its trucks.

const WORLD_PART := {"key": "trucks", "setup": [World.Setup.BEFORE_MAP, 20],
	"tick": [World.Tick.ON_HOST, 10, World.Clock.GAME],
	"phase": World.Phase.AFTER_BUILDINGS, "order": 10, "default": [],
	"shape": [{"home": SnapshotShape.CELL, "away": SnapshotShape.CELL, "x": SnapshotShape.NUMBER, "y": SnapshotShape.NUMBER,
		"facing": SnapshotShape.CELL, "target": SnapshotShape.NUMBER, "parked": SnapshotShape.FLAG, "wait": SnapshotShape.NUMBER,
		"cargo": [SnapshotShape.SLOT]}]}
const NO_PATH: Array[Vector2i] = []

var world: World
var version := 0  # goes up whenever a road or building changes, so paths from before are stale
var _trucks := {}  # home depot cell -> Truck
var _routes := {}  # home depot cell -> the route's road cells from home to away, [] while blocked; for `version`
var _needs_relink := false


func setup(p_world: World) -> void:
	world = p_world
	world.roads.changed.connect(func(_cell: Vector2i) -> void: _on_map_changed())
	world.building_placed.connect(func(_b: Building) -> void: _on_map_changed())
	world.building_removed.connect(func(_b: Building) -> void: _on_map_changed())


func _on_map_changed() -> void:
	version += 1
	_routes.clear()
	_needs_relink = true


## Pairs up depots after a change on the map, then moves every truck by `dt` game seconds. Not on a co-op client.
func update(dt: float) -> void:
	if _needs_relink:
		_needs_relink = false
		_relink()
	if dt <= 0.0:
		return
	for truck: Truck in _trucks.values():
		truck.advance(dt)


func trucks() -> Array:
	return _trucks.values()


## The depot with its anchor on `cell`, null when there is none.
func depot_at(cell: Vector2i) -> Depot:
	return world.buildings.get(cell) as Depot


func cell_at(px: Vector2) -> Vector2i:
	return world.cell_of(px)


## The depot at the other end of `depot`'s route, null without one.
func partner_of(depot: Depot) -> Depot:
	var other := depot_at(depot.partner)
	return other if other != null and other.partner == depot.cell else null


## The road cells of `depot`'s route, from its home depot to the other; [] when it has none or it is blocked.
func route_of(depot: Depot) -> Array[Vector2i]:
	var other := partner_of(depot)
	if other == null:
		return NO_PATH
	var home := depot if _comes_first(depot, other) else other
	if not _routes.has(home.cell):
		_routes[home.cell] = _path(_stops(home), _stops(other if home == depot else depot))
	return _routes[home.cell]


## Does `depot` have a route whose road is broken or built over?
func is_blocked(depot: Depot) -> bool:
	return partner_of(depot) != null and route_of(depot).is_empty()


## Is `depot` the end that stands for its whole route (one alert and one truck per route)?
func is_home(depot: Depot) -> bool:
	var other := partner_of(depot)
	return other != null and _comes_first(depot, other)


## The road cells from `cell` to the nearest stop of `depot`, both included; [] when no road leads there.
func path_from(cell: Vector2i, depot: Depot) -> Array[Vector2i]:
	return _path([cell] as Array[Vector2i], _stops(depot))


static func _comes_first(a: Depot, b: Depot) -> bool:
	return [a.cell.y, a.cell.x] < [b.cell.y, b.cell.x]


## A truck drives on roads. A building on one is in its way; cables are not, people walk over those too.
func _is_drivable(cell: Vector2i) -> bool:
	if not world.roads.has(cell):
		return false
	var b := world.building_at(cell)
	return b == null or b.id == Buildings.CABLE


## The road cells that touch `depot`, clockwise from north.
func _stops(depot: Depot) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for edge in Logistics.edge_cells(depot.cell, depot.size):
		if _is_drivable(edge.cell):
			out.append(edge.cell)
	return out


## The shortest way over road cells, side by side, from any of `starts` to any of `goals`; [] when there is none.
## Breadth first in a fixed order, so the same map always gives the same path.
func _path(starts: Array[Vector2i], goals: Array[Vector2i]) -> Array[Vector2i]:
	var came_from := {}  # cell -> the cell before it, itself for a start
	for cell in starts:
		came_from[cell] = cell
	var queue := starts.duplicate()
	var next := 0
	while next < queue.size():
		var cell: Vector2i = queue[next]
		next += 1
		if goals.has(cell):
			return _walk_back(came_from, cell)
		for arm in Roads.ARMS:
			var beside := cell + arm
			if not came_from.has(beside) and _is_drivable(beside):
				came_from[beside] = cell
				queue.append(beside)
	return []


static func _walk_back(came_from: Dictionary, last: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = [last]
	while came_from[out[-1]] != out[-1]:
		out.append(came_from[out[-1]])
	out.reverse()
	return out


## Ends the routes that lost a depot, pairs free depots and gives every route its truck.
func _relink() -> void:
	var depots := _depots()
	for depot in depots:
		_check_partner(depot)
	for depot in depots:
		if depot.partner == Depot.NO_PARTNER:
			_find_partner(depot, depots)
	for cell: Vector2i in _trucks.keys():
		var home := depot_at(cell)
		var truck: Truck = _trucks[cell]
		if home == null or not is_home(home) or home.partner != truck.ends[1]:
			truck.shut_down()
			_drop(cell)
	for depot in depots:
		if is_home(depot) and not _trucks.has(depot.cell) and not is_blocked(depot):
			_add_truck([depot.cell, depot.partner] as Array[Vector2i]).global_position = world.center_of(route_of(depot)[0])


## Every depot, top row first, then left to right.
func _depots() -> Array[Depot]:
	var out: Array[Depot] = []
	for b: Building in world.buildings.values():
		if b is Depot:
			out.append(b as Depot)
	out.sort_custom(_comes_first)
	return out


## Forgets a partner that is gone or has another one. A depot put back by undo gets its old partner back if that is free.
func _check_partner(depot: Depot) -> void:
	var other := depot_at(depot.partner)
	if other != null and other != depot and other.partner == Depot.NO_PARTNER:
		other.partner = depot.cell
	if other == null or other.partner != depot.cell:
		depot.partner = Depot.NO_PARTNER


## Joins `depot` to the free depot with the shortest road to it.
func _find_partner(depot: Depot, depots: Array[Depot]) -> void:
	var best: Depot = null
	var best_length := 0
	for other in depots:
		if other == depot or other.partner != Depot.NO_PARTNER:
			continue
		var length := _path(_stops(depot), _stops(other)).size()
		if length > 0 and (best == null or length < best_length):
			best = other
			best_length = length
	if best != null:
		depot.partner = best.cell
		best.partner = depot.cell


func _add_truck(ends: Array[Vector2i]) -> Truck:
	var truck := Truck.new()
	truck.setup(self, ends)
	(world.objects_parent if world.objects_parent else world).add_child(truck)
	_trucks[ends[0]] = truck
	return truck


func _drop(home: Vector2i) -> void:
	(_trucks[home] as Truck).queue_free()
	_trucks.erase(home)


# --- Saves --------------------------------------------------------------------

func to_save() -> Array:
	return _trucks.values().map(func(truck: Truck) -> Dictionary: return truck.to_save())


## Replaces the trucks with the saved ones (older saves have none). After the buildings: their claims need the depots.
func from_save(rows: Array) -> void:
	for home: Vector2i in _trucks.keys():
		_drop(home)
	for row: Dictionary in rows:
		var ends: Array[Vector2i] = [Vector2i(int(row.home[0]), int(row.home[1])), Vector2i(int(row.away[0]), int(row.away[1]))]
		var truck := _add_truck(ends)
		truck.from_save(row)
		truck.claim_cargo()


# --- Co-op client -------------------------------------------------------------

## This side's copy of the host's truck with its home depot on `home`, made when there is none yet. The depot itself
## may still be on its way.
func mirror_truck(home: Vector2i) -> Truck:
	if _trucks.has(home):
		return _trucks[home]
	var truck := _add_truck([home, Depot.NO_PARTNER] as Array[Vector2i])
	truck.global_position = world.center_of(home)
	return truck


## The home cell of `truck`, as `mirror_truck` takes it.
static func home_of(truck: Truck) -> Vector2i:
	return truck.ends[0]


## Removes the copies the host no longer has: those not among `kept` (instance id -> true).
func drop_unlisted(kept: Dictionary) -> void:
	for home: Vector2i in _trucks.keys():
		if not kept.has((_trucks[home] as Truck).get_instance_id()):
			_drop(home)
