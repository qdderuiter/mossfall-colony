class_name Colony
extends RefCounted
## The settlers of one run, owned by World: morning arrivals, the evening meal and the path grids.
## `update()` is called every frame by World; the actions themselves (`arrive`, `feed`) are public so tests can drive them.

signal settler_added(s: Settler)
signal settler_removed(s: Settler)

const ARRIVAL_HOUR := 7.0  # a settler may arrive from this time each day
const ARRIVAL_FOOD := 3  # biomass the habitat pantry needs before someone moves in
const ARRIVALS_PER_DAY := 1
const ARRIVALS_PER_DAY_SIGNAL := 2  # after the Signal spire has sent its message
const MEAL_HOUR := 19.0  # residents eat at the end of the working day
const PATH_WINDOW := 48  # cells (square) the path grid covers around a home
const WORK_RANGE := 12  # cells from home within which a settler looks for a machine
const SPAWN_SEARCH := 4  # cells around the pod to look for a free spawn cell

var world: World
var settlers: Array[Settler] = []
var signal_sent := false
var arrivals := 0  # settlers that ever arrived, picks the next name and tint
var grid_version := 0  # grows whenever a building is placed or removed, so walkers re-plan
var _arrival_day := 0
var _meal_day := 0
var _grids := {}  # window origin -> AStarGrid2D


func setup(p_world: World) -> void:
	world = p_world
	world.building_placed.connect(_on_building_changed)
	world.building_removed.connect(_on_building_removed)


func update() -> void:
	var hours := GameClock.time_of_day() * 24.0
	var day := GameClock.day_number()
	if hours >= ARRIVAL_HOUR and day > _arrival_day:
		_arrival_day = day
		arrive()
	if hours >= MEAL_HOUR and day > _meal_day:
		_meal_day = day
		feed()


## A habitat with a free bed, air and enough food in the pantry, or null.
func open_habitat() -> Habitat:
	for b: Building in world.buildings.values():
		if b is Habitat and b.free_beds() > 0 and b.is_aired() and b.pantry >= ARRIVAL_FOOD:
			return b
	return null


## The morning arrival: up to ARRIVALS_PER_DAY settlers walk out of the crash pod's side towards a home.
func arrive() -> Array[Settler]:
	var out: Array[Settler] = []
	for i in ARRIVALS_PER_DAY_SIGNAL if signal_sent else ARRIVALS_PER_DAY:
		var h := open_habitat()
		if h == null:
			break
		out.append(spawn_settler(h))
	return out


## Creates a settler living in `h`, standing next to the crash pod (or the habitat door without a pod).
func spawn_settler(h: Habitat) -> Settler:
	var s := Settler.new()
	var n := Characters.SETTLER_NAMES.size()
	s.settler_name = Characters.SETTLER_NAMES[(world.gen.seed_value + arrivals * Characters.SETTLER_NAME_STEP) % n]
	var tint: Dictionary = Characters.SETTLER_TINTS[arrivals % Characters.SETTLER_TINTS.size()]
	s.suit_color = tint.suit
	s.accent_color = tint.accent
	arrivals += 1
	s.colony = self
	s.world = world
	s.home = h
	h.residents.append(s)
	settlers.append(s)
	var pod := world.find_building("crash_pod")
	var from := h.door_cell() if pod == null else pod.cell + Vector2i(1, 1)
	s.position = (world.objects_parent if world.objects_parent else world).to_local(world.center_of(nearest_free(from)))
	s.at_home = false
	(world.objects_parent if world.objects_parent else world).add_child(s)
	settler_added.emit(s)
	return s


## Everyone in a habitat eats (called once a day at MEAL_HOUR).
func feed() -> void:
	for b: Building in world.buildings.values():
		if b is Habitat:
			b.eat()


## The nearest powered building that can be tended, nobody tends yet and lies within WORK_RANGE of the home; or null.
func assign_job(s: Settler) -> Building:
	var best: Building = null
	var best_d := INF
	for b: Building in world.buildings.values():
		if not b.can_be_tended() or b.power_use() <= 0.0 or b.world == null:
			continue
		if b.tended_by != null and is_instance_valid(b.tended_by) and b.tended_by != s:
			continue
		var d := Vector2(b.cell - s.home.cell).length()
		if maxi(absi(b.cell.x - s.home.cell.x), absi(b.cell.y - s.home.cell.y)) > WORK_RANGE:
			continue
		if d < best_d:
			best_d = d
			best = b
	if best != null:
		best.tended_by = s
	return best


## The colony as JSON-safe data: counters, the signal flag and every settler.
func to_save() -> Dictionary:
	var list: Array[Dictionary] = []
	for s in settlers:
		list.append(s.to_save())
	return {"arrivals": arrivals, "signal_sent": signal_sent, "arrival_day": _arrival_day,
		"meal_day": _meal_day, "settlers": list}


## Replaces the settlers with the saved ones; each moves into the habitat at its home cell and sleeps there.
func from_save(d: Dictionary) -> void:
	for s in settlers.duplicate():
		remove_settler(s)
	arrivals = int(d.get("arrivals", 0))
	signal_sent = bool(d.get("signal_sent", false))
	_arrival_day = int(d.get("arrival_day", 0))
	_meal_day = int(d.get("meal_day", 0))
	for sd: Dictionary in d.get("settlers", []):
		var home := world.building_at(Vector2i(int(sd.home[0]), int(sd.home[1])))
		if not home is Habitat:
			continue
		var s := spawn_settler(home)
		arrivals -= 1  # spawn_settler counts an arrival; the saved counter already has it
		s.settler_name = sd.name
		s.suit_color = Color.html(sd.suit)
		s.accent_color = Color.html(sd.accent)
		s.hungry = bool(sd.hungry)
		s.at_home = true
		s.enter_home()


func remove_settler(s: Settler) -> void:
	settlers.erase(s)
	s.drop_job()
	if is_instance_valid(s.home):
		s.home.residents.erase(s)
	settler_removed.emit(s)
	s.queue_free()


## The settler standing on `cell` (not one asleep indoors), or null.
func settler_at(cell: Vector2i) -> Settler:
	for s in settlers:
		if not s.at_home and world.cell_of(s.global_position) == cell:
			return s
	return null


func is_open(c: Vector2i) -> bool:
	return world.gen.in_bounds(c) and world.gen.is_walkable(c) and not world.gen.deposits.has(c) and world.building_at(c) == null


## `c` itself when open, otherwise the closest open cell around it (c if none is found).
func nearest_free(c: Vector2i) -> Vector2i:
	if is_open(c):
		return c
	for r in range(1, SPAWN_SEARCH * 2):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if (absi(dx) == r or absi(dy) == r) and is_open(c + Vector2i(dx, dy)):
					return c + Vector2i(dx, dy)
	return c


## The path grid of the window around `center`: water, deposits, buildings and the map edge are solid.
func grid_for(center: Vector2i) -> AStarGrid2D:
	var origin := center - Vector2i.ONE * (PATH_WINDOW / 2)
	if _grids.has(origin):
		return _grids[origin]
	var g := AStarGrid2D.new()
	g.region = Rect2i(origin, Vector2i.ONE * PATH_WINDOW)
	g.cell_size = Vector2.ONE
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	g.update()
	for y in range(origin.y, origin.y + PATH_WINDOW):
		for x in range(origin.x, origin.x + PATH_WINDOW):
			var c := Vector2i(x, y)
			if not is_open(c):
				g.set_point_solid(c, true)
	_grids[origin] = g
	return g


## Cells from `from` to `to` (both inclusive) for a walker living near `center`; empty when there is no way.
func find_path(center: Vector2i, from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var g := grid_for(center)
	var out: Array[Vector2i] = []
	if not g.region.has_point(from) or not g.region.has_point(to):
		return out
	if g.is_point_solid(from):  # the walker stands on a cell that closed behind it: start from the nearest open one
		from = nearest_free(from)
	if not g.region.has_point(from) or g.is_point_solid(from) or g.is_point_solid(to):
		return out
	for c in g.get_id_path(from, to):
		out.append(c)
	return out


func _on_building_changed(_b: Building) -> void:
	_grids.clear()
	grid_version += 1


func _on_building_removed(b: Building) -> void:
	_on_building_changed(b)
	if b is Habitat:
		for s in (b.residents as Array).duplicate():
			remove_settler(s)
