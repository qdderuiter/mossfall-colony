class_name CableLaying
extends RefCounted
## One player's laying of a cable: the structure it starts at, the planned route to the cursor, and paying for and
## laying it. The route itself is CableRoute.

var player: Player
var start := Player.NO_CELL  # the structure the cable starts at, NO_CELL until one is picked
var _picked_at := Player.NO_CELL  # the cursor when the start was picked: letting go there lays nothing
var _route: CableRoute  # the route to the cursor, planned again when _route_key changes
var _route_key := []


func _init(owner: Player) -> void:
	player = owner


## The route of the cable being laid, from the picked start to the cursor.
func route() -> CableRoute:
	var world := player.world
	var key := [start, player.cursor_cell, world.buildings.size(), world.gen.deposits.size(), world.forestry.saplings.size()]
	if _route == null or key != _route_key:
		_route_key = key
		_route = CableRoute.plan(world, world.building_at(start), player.cursor_cell)
	return _route


## The place key on a cable: the first press picks the structure to start at, the next one lays the route.
func press() -> void:
	if player.world.building_at(start) != null:
		_lay()
		return
	_route = null  # plan again: "" below must mean a structure is there now
	var err := player.ghost_error()
	if err == "":
		start = CableRoute.end_at(player.world, player.cursor_cell).cell  # the cursor itself may be free
		_picked_at = player.cursor_cell
		player._stroke_open = true
	player.message.emit(err if err != "" else "Now pick what to connect it to")


## The place key or button was let go. A cable dragged onto another structure is laid; after a plain click the
## start stays picked and waits for the second click.
func release() -> void:
	if start == Player.NO_CELL or player.cursor_cell == _picked_at:
		return
	var from := player.world.building_at(start)
	var over := CableRoute.end_at(player.world, player.cursor_cell, from)
	if over != null and over != from:
		_lay()


## The buildings bigger than one cell that the next press would wire up, for the ghost to light up.
func joining() -> Array[Building]:
	var ends: Array[Building] = []
	if not player.ghost_valid():
		return ends
	var from := player.world.building_at(start)
	for b: Building in [from, CableRoute.end_at(player.world, player.cursor_cell, from)]:
		if b != null and b.size != Vector2i.ONE:
			ends.append(b)
	return ends


## Pays for the planned route and lays it as one undo step. Cables that are short are made by hand on the spot.
func _lay() -> void:
	if player.ask_host(Requests.Act.PLACE, player._place_args()):
		start = Player.NO_CELL
		return
	_route = null  # plan again: an animal may have moved since
	var err := player.ghost_error()
	if err != "":
		player.message.emit(err)
		return
	var world := player.world
	var cells := route().cells
	var storages := Logistics.build_storages(world, cells)
	var shares := player.payment.take_cost(player.placing.cost(), storages)  # {} when building is free
	var laid := world.lay_cable(cells)
	var next := 0
	for share in shares:
		for i: int in share.count:
			if share.cell != Player.NO_CELL:
				laid[next].drawn.append({"cell": share.cell, "item": share.item, "count": 1})
			next += 1
	start = Player.NO_CELL
	player.remember_building(Buildings.CABLE)
	GameSettings.buildings_placed += 1
	player.undo.record(BuildUndo.Kind.PLACE, cells.map(func(c: Vector2i) -> Dictionary: return {"id": Buildings.CABLE, "anchor": c, "rot": 0}))
	PlacePulse.spawn(world, laid.back())
	player._announce_built(cells.size())
