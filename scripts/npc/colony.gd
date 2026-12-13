class_name Colony
extends RefCounted
## The settlers of one run, owned by World: arriving visitors, the evening meal and the path grids.
## `update()` is called every frame by World; the actions themselves (`arrive`, `accept_visitor`, `feed`) are public so tests can drive them.
## A visitor stands in the yard until the player accepts (it gets a bed) or asks it to wait; it never leaves.

signal settler_added(s: Settler)
signal settler_removed(s: Settler)
signal visitor_arrived(s: Settler)  # someone walked in and waits for the player to accept
signal visitor_asked(s: Settler)  # the waiting visitor asks again

const ARRIVAL_HOUR := 7.0  # a settler may arrive from this time each day
const ARRIVAL_FOOD := 1  # biomass the habitat pantry needs before someone moves in
const FIRST_ARRIVAL_DAY := 2  # no visitor on the first day
const ARRIVAL_GAP_MIN := 1  # days between two arrivals, 1 to 2 (always 1 after the Signal spire has sent its message)
const ARRIVAL_GAP_MAX := 2
const WAIT_DAYS := 1.0  # game days a visitor waits before asking again
const MEAL_HOUR := 19.0  # residents eat at the end of the working day
const PATH_WINDOW := 48  # cells (square) the path grid covers around a home
const WORK_RANGE := 12  # cells from home within which a settler looks for a machine
const SPAWN_SEARCH := 4  # cells around the pod to look for a free spawn cell

var world: World
var festivals: Festivals
var settlers: Array[Settler] = []
var signal_sent := false
var arrivals := 0  # settlers that ever arrived, picks the next name and tint
var grid_version := 0  # grows whenever a building is placed or removed, so walkers re-plan
var visitor: Settler = null  # the arrival waiting in the yard, if any
var _arrival_day := 0
var _next_arrival_day := FIRST_ARRIVAL_DAY
var _ask_at := 0.0  # GameClock.elapsed after which the waiting visitor asks again
var _meal_day := 0
var _grids := {}  # window origin -> AStarGrid2D


func setup(p_world: World) -> void:
	world = p_world
	festivals = Festivals.new(world)
	world.building_placed.connect(_on_building_changed)
	world.building_removed.connect(_on_building_removed)
	world.building_upgraded.connect(_on_building_upgraded)


func update() -> void:
	var hours := GameClock.time_of_day() * 24.0
	var day := GameClock.day_number()
	if hours >= ARRIVAL_HOUR and day > _arrival_day:
		_arrival_day = day
		arrive()
	if visitor != null and GameClock.elapsed >= _ask_at:  # waited a day: ask again, never leave
		_ask_at = GameClock.elapsed + WAIT_DAYS * GameClock.DAY_LENGTH
		visitor_asked.emit(visitor)
	if hours >= MEAL_HOUR and day > _meal_day:
		_meal_day = day
		feed()
	festivals.update()


## A habitat with a free bed and food in the pantry, or null.
func open_habitat() -> Habitat:
	for b: Building in world.buildings.values():
		if b is Habitat and b.free_beds() > 0 and b.pantry >= ARRIVAL_FOOD:
			return b
	return null


## May a visitor arrive now? Needs no one waiting already, day 2 or later, the cadence gap passed,
## a free bed and food in a pantry. Visitors never outnumber the free beds.
func can_receive() -> bool:
	return visitor == null and GameClock.day_number() >= _next_arrival_day and open_habitat() != null


## The arrival: a visitor walks up to the crash pod's side and waits for the player. Returns the visitor
## (an empty list when the rules say no).
func arrive() -> Array[Settler]:
	var out: Array[Settler] = []
	if not can_receive():
		return out
	var s := _make_settler(SettlerTraits.generate(world.gen.seed_value, arrivals))
	arrivals += 1
	var gap := ARRIVAL_GAP_MIN if signal_sent else ARRIVAL_GAP_MIN + (world.gen.seed_value + arrivals) % (ARRIVAL_GAP_MAX - ARRIVAL_GAP_MIN + 1)
	_next_arrival_day = GameClock.day_number() + gap
	s.visitor = true
	visitor = s
	_ask_at = GameClock.elapsed + WAIT_DAYS * GameClock.DAY_LENGTH
	var pod := world.find_building("crash_pod")
	_place(s, open_habitat().door_cell() if pod == null else pod.cell + Vector2i(1, 1))
	visitor_arrived.emit(s)
	out.append(s)
	return out


## The player accepts the visitor: it gets a bed in an open habitat. False when no bed is free any more.
func accept_visitor() -> bool:
	var h := open_habitat()
	if visitor == null or h == null:
		return false
	var s := visitor
	visitor = null
	s.visitor = false
	_move_in(s, h)
	return true


## The player asks the visitor to wait: it stays in the yard and asks again after WAIT_DAYS.
func wait_visitor() -> void:
	if visitor != null:
		_ask_at = GameClock.elapsed + WAIT_DAYS * GameClock.DAY_LENGTH


## Creates a settler living in `h` with a generated identity, standing next to the crash pod (or the habitat door without a pod).
func spawn_settler(h: Habitat) -> Settler:
	var s := _make_settler(SettlerTraits.generate(world.gen.seed_value, arrivals))
	arrivals += 1
	var pod := world.find_building("crash_pod")
	_place(s, h.door_cell() if pod == null else pod.cell + Vector2i(1, 1))
	_move_in(s, h)
	return s


func _make_settler(identity: Dictionary) -> Settler:
	var s := Settler.new()
	s.apply_identity(identity)
	s.colony = self
	s.world = world
	s.at_home = false
	return s


func _place(s: Settler, from: Vector2i) -> void:
	var parent: Node = world.objects_parent if world.objects_parent else world
	s.position = parent.to_local(world.center_of(nearest_free(from)))
	parent.add_child(s)


func _move_in(s: Settler, h: Habitat) -> void:
	s.home = h
	h.residents.append(s)
	settlers.append(s)
	settler_added.emit(s)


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


## The colony as JSON-safe data: counters, the signal flag, the waiting visitor and every settler.
func to_save() -> Dictionary:
	var list: Array[Dictionary] = []
	for s in settlers:
		list.append(s.to_save())
	var d := {"arrivals": arrivals, "signal_sent": signal_sent, "arrival_day": _arrival_day,
		"next_arrival_day": _next_arrival_day, "meal_day": _meal_day, "settlers": list,
		"festival": festivals.to_save()}
	if visitor != null:
		d["visitor"] = {"name": visitor.settler_name, "suit": visitor.suit_color.to_html(false),
			"accent": visitor.accent_color.to_html(false), "traits": visitor.traits, "like": visitor.like}
	return d


## Replaces the settlers with the saved ones; each moves into the habitat at its home cell and sleeps there.
## Settlers of an old save have no traits: they get them from their name.
func from_save(d: Dictionary) -> void:
	for s in settlers.duplicate():
		remove_settler(s)
	if visitor != null:
		visitor.queue_free()
		visitor = null
	arrivals = int(d.get("arrivals", 0))
	signal_sent = bool(d.get("signal_sent", false))
	_arrival_day = int(d.get("arrival_day", 0))
	_next_arrival_day = int(d.get("next_arrival_day", FIRST_ARRIVAL_DAY))
	_meal_day = int(d.get("meal_day", 0))
	festivals.from_save(d.get("festival", {}))
	for sd: Dictionary in d.get("settlers", []):
		var home := world.building_at(Vector2i(int(sd.home[0]), int(sd.home[1])))
		if not home is Habitat:
			continue
		var s := _make_settler_from(sd)
		s.hungry = bool(sd.hungry)
		s.festival_attended = bool(sd.get("festival_attended", false))
		s.festival_mood_until = float(sd.get("festival_mood_until", 0.0))
		_place(s, home.door_cell())
		_move_in(s, home)
		s.at_home = true
		s.enter_home()
	if d.has("visitor"):
		visitor = _make_settler_from(d.visitor)
		visitor.visitor = true
		_ask_at = GameClock.elapsed + WAIT_DAYS * GameClock.DAY_LENGTH
		var pod := world.find_building("crash_pod")
		_place(visitor, world.gen.spawn_cell if pod == null else pod.cell + Vector2i(1, 1))
		visitor_arrived.emit(visitor)


## A settler from saved identity data; traits missing from an old save come from the name.
func _make_settler_from(sd: Dictionary) -> Settler:
	var s := _make_settler({"name": sd.name, "traits": sd.get("traits", []), "like": sd.get("like", ""),
		"suit": Color.html(sd.suit), "accent": Color.html(sd.accent)})
	if not sd.has("traits"):
		s.derive_identity()
	return s


func remove_settler(s: Settler) -> void:
	settlers.erase(s)
	if s == visitor:
		visitor = null
	s.drop_job()
	if is_instance_valid(s.home):
		s.home.residents.erase(s)
	settler_removed.emit(s)
	s.queue_free()


## The settler (or the waiting visitor) standing on `cell`, not one asleep indoors; or null.
func settler_at(cell: Vector2i) -> Settler:
	for s in settlers:
		if not s.at_home and world.cell_of(s.global_position) == cell:
			return s
	if visitor != null and world.cell_of(visitor.global_position) == cell:
		return visitor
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


## Anyone outdoors on a cell the bigger footprint took steps aside.
func _on_building_upgraded(b: Building) -> void:
	_on_building_changed(b)
	var outdoors: Array[Settler] = settlers.filter(func(s: Settler) -> bool: return not s.at_home)
	if visitor != null:
		outdoors.append(visitor)
	for s in outdoors:
		var c := world.cell_of(s.global_position)
		if world.building_at(c) == b:
			s.global_position = world.center_of(nearest_free(c))


func _on_building_removed(b: Building) -> void:
	_on_building_changed(b)
	if b is Habitat:
		for s in (b.residents as Array).duplicate():
			remove_settler(s)
