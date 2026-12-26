class_name Colony
extends RefCounted
## The settlers of one run, owned by World: arriving visitors, the evening meal and the path grids.
## `update()` is called every frame by World; the actions themselves (`arrive`, `accept_visitor`, `feed`) are public so tests can drive them.
## A visitor stands in the yard until the player accepts (it gets a bed) or asks it to wait; it never leaves.

signal settler_added(s: Settler)
signal settler_removed(s: Settler)
signal visitor_arrived(s: Settler)  # someone walked in and waits for the player to accept
signal visitor_asked(s: Settler)  # the waiting visitor asks again
signal deposit_marked(s: Settler, cell: Vector2i)  # a prospector added a deposit to the list

const WORLD_PART := {"key": "colony", "setup": [World.Setup.BEFORE_MAP, 30],
	"tick": [World.Tick.ON_HOST, 30, World.Clock.REAL]}
const ARRIVAL_HOUR := 7.0  # a settler may arrive from this time each day
const ARRIVAL_FOOD := 1  # biomass the habitat pantry needs before someone moves in
const FIRST_ARRIVAL_DAY := 2  # no visitor on the first day
const ARRIVAL_GAP_MIN := 1  # days between two arrivals, 1 to 2 (always 1 after the Signal spire has sent its message)
const ARRIVAL_GAP_MAX := 2
const WAIT_DAYS := 1.0  # game days a visitor waits before asking again
const MEAL_HOUR := 19.0  # residents eat at the end of the working day
const PATH_WINDOW := 48  # cells (square) the path grid covers around a home
const WIDE_WINDOW := 160  # the grid used for walks that leave PATH_WINDOW (prospectors)
const PROSPECT_RANGE := 60  # cells from the crash pod a prospector looks for deposits
const MARK_RADIUS := 6  # one mark stands for every deposit of its type this close
const WORK_RANGE := 12  # cells from home within which a settler looks for a machine
const SPAWN_SEARCH := 4  # cells around the pod to look for a free spawn cell
const NO_BED := "No free bed. Build a habitat and stock its pantry"  # why a visitor can't move in

var world: World
var festivals: Festivals
var wishes: Wishes
var milestones: Milestones
var settlers: Array[Settler] = []
var signal_sent := false
var arrivals := 0  # settlers that ever arrived, picks the next name and tint
var grid_version := 0  # grows whenever a building is placed or removed, so walkers re-plan
var visitor: Settler = null  # the arrival waiting in the yard, if any
var auto_jobs := true  # "Let settlers choose": jobs are handed out again when settlers or buildings change
var _jobs_dirty := true
var _arrival_day := 0
var _next_arrival_day := FIRST_ARRIVAL_DAY
var _ask_at := 0.0  # GameClock.elapsed after which the waiting visitor asks again
var _meal_day := 0
var _grids := {}  # window Rect2i -> AStarGrid2D
var _tuned := Tuning.revision  # the road weights in `_grids`


func setup(p_world: World) -> void:
	world = p_world
	festivals = Festivals.new(world)
	wishes = Wishes.new(world)
	milestones = Milestones.new(world)
	world.building_placed.connect(_on_building_changed)
	world.building_removed.connect(_on_building_removed)
	world.building_upgraded.connect(_on_building_upgraded)
	world.roads.changed.connect(_on_road_changed)


func update(_delta := 0.0) -> void:
	if _tuned != Tuning.revision:
		_tuned = Tuning.revision
		_on_road_changed(Vector2i.ZERO)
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
	rebalance_if_needed()
	festivals.update()
	wishes.update()
	milestones.update()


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
	var s := bring_visitor()
	var gap := ARRIVAL_GAP_MIN if signal_sent else ARRIVAL_GAP_MIN + (world.gen.seed_value + arrivals) % (ARRIVAL_GAP_MAX - ARRIVAL_GAP_MIN + 1)
	_next_arrival_day = GameClock.day_number() + gap
	out.append(s)
	return out


## Someone walks up to the crash pod's side and waits for the player, bed or no bed. The yard must be free
## (`visitor` is null).
func bring_visitor() -> Settler:
	var s := _make_settler(SettlerTraits.generate(world.gen.seed_value, arrivals))
	arrivals += 1
	s.visitor = true
	visitor = s
	_ask_at = GameClock.elapsed + WAIT_DAYS * GameClock.DAY_LENGTH
	var pod := world.find_building("crash_pod")
	var home := open_habitat()
	var yard := world.gen.spawn_cell if home == null else home.door_cell()
	_place(s, yard if pod == null else pod.cell + Vector2i(1, 1))
	visitor_arrived.emit(s)
	return s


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
	_jobs_dirty = true
	settler_added.emit(s)


## Everyone in a habitat eats (called once a day at MEAL_HOUR).
func feed() -> void:
	for b: Building in world.buildings.values():
		if b is Habitat:
			b.eat()


## The nearest building `s` may tend that nobody tends yet and lies within WORK_RANGE of the home; or null.
## A garden plot with work goes before any other building.
func assign_job(s: Settler) -> Building:
	var best: Building = null
	var best_d := INF
	for b: Building in world.buildings.values():
		if not may_tend(s, b) or not _in_reach(s, b):
			continue
		if b.tended_by != null and is_instance_valid(b.tended_by) and b.tended_by != s:
			continue
		var d := Vector2(b.cell - s.home.cell).length()
		var first_kind := best != null and b is GardenPlot and not best is GardenPlot
		var same_kind := best == null or (b is GardenPlot) == (best is GardenPlot)
		if first_kind or (same_kind and d < best_d):
			best_d = d
			best = b
	if best != null:
		best.tended_by = s
	return best


## Is tending `b` part of the job of `s`? Technicians leave farms to the farmers, when there are any.
func may_tend(s: Settler, b: Building) -> bool:
	var row: Dictionary = Jobs.JOBS[s.job_id]
	if not row.has("buildings") or not _tendable(b):
		return false
	if b is GardenPlot:  # only farmers, and only while there is something to do
		return row.buildings.has(b.id) and (b as GardenPlot).has_work()
	if not row.buildings.is_empty():
		return row.buildings.has(b.id)
	return not Jobs.FARM_IDS.has(b.id) or not settlers.any(func(o: Settler) -> bool: return o.job_id == "farmer")


## Is there a garden plot `s` could go and work right now?
func plot_work_waiting(s: Settler) -> bool:
	return world.buildings.values().any(func(b: Building) -> bool:
		return b is GardenPlot and (b.tended_by == null or b.tended_by == s) and _in_reach(s, b) and may_tend(s, b))


## Can anyone speed `b` up now? A machine that uses power must be linked to a network.
func _tendable(b: Building) -> bool:
	if not b.can_be_tended() or b.world == null:
		return false
	return world.power.is_linked(b) if b.power_use() > 0.0 else Jobs.FARM_IDS.has(b.id)


func _in_reach(s: Settler, b: Building) -> bool:
	return maxi(absi(b.cell.x - s.home.cell.x), absi(b.cell.y - s.home.cell.y)) <= WORK_RANGE


## Turns "Let settlers choose" on or off.
func set_auto_jobs(on: bool) -> void:
	auto_jobs = on
	_jobs_dirty = true


func rebalance_if_needed() -> void:
	if _jobs_dirty:
		_jobs_dirty = false
		if auto_jobs:
			_rebalance()


## Hands out jobs: first one tender per building that wants one (rows in table order), then the
## spare settlers spread over the other jobs. A settler keeps its job when the plan still has it.
func _rebalance() -> void:
	var plan: Array[String] = []
	var spare_jobs: Array[String] = []
	for id: String in Jobs.JOBS:
		var row: Dictionary = Jobs.JOBS[id]
		if not row.has("buildings"):
			spare_jobs.append(id)
			continue
		var plots_counted := false
		for b: Building in world.buildings.values():
			var wanted: bool = not Jobs.FARM_IDS.has(b.id) if row.buildings.is_empty() else row.buildings.has(b.id)
			if wanted and _tendable(b) and settlers.any(func(s: Settler) -> bool: return _in_reach(s, b)):
				if b.id == Jobs.PLOT_ID:
					if plots_counted:
						continue
					plots_counted = true
				plan.append(id)
	for id: String in Jobs.JOBS:  # tending jobs with named buildings take spares last
		if not Jobs.JOBS[id].get("buildings", []).is_empty():
			spare_jobs.append(id)
	plan.resize(mini(plan.size(), settlers.size()))
	while plan.size() < settlers.size() and not spare_jobs.is_empty():
		var pick := spare_jobs[0]
		for id in spare_jobs:
			if plan.count(id) < plan.count(pick):
				pick = id
		plan.append(pick)
	var free := settlers.duplicate()
	for id in plan:  # in plan order: whoever already does the job keeps it, else the first one free
		var holders := free.filter(func(s: Settler) -> bool: return s.job_id == id)
		var s: Settler = free[0] if holders.is_empty() else holders[0]
		free.erase(s)
		s.set_job(id)


## The unmarked deposit nearest the crash pod that no other prospector is heading for; NO_CELL when none is left.
func next_prospect(s: Settler) -> Vector2i:
	var pod := world.find_building("crash_pod")
	var centre := s.home.cell if pod == null else pod.cell
	var taken := world.prospected.duplicate()
	for o in settlers:
		if o != s and o.prospect != Settler.NO_CELL:
			taken[o.prospect] = world.deposit_at(o.prospect).get("type", "")
	var best := Settler.NO_CELL
	var best_d := float(PROSPECT_RANGE)
	for c: Vector2i in world.gen.deposits:
		var type: String = world.gen.deposits[c].type
		var d := Vector2(c - centre).length()
		if d > best_d or Items.is_tree(type) or _is_marked(taken, c, type):
			continue
		best = c
		best_d = d
	return best


func _is_marked(marks: Dictionary, c: Vector2i, type: String) -> bool:
	for m: Vector2i in marks:
		if marks[m] == type and maxi(absi(m.x - c.x), absi(m.y - c.y)) <= MARK_RADIUS:
			return true
	return false


## Adds the deposit at `cell` to the list, unless it was mined away on the way there.
func mark_deposit(s: Settler, cell: Vector2i) -> void:
	var d := world.deposit_at(cell)
	if d.is_empty():
		return
	world.prospected[cell] = d.type
	deposit_marked.emit(s, cell)


## The colony as JSON-safe data: counters, the signal flag, the waiting visitor and every settler.
func to_save() -> Dictionary:
	var list: Array[Dictionary] = []
	for s in settlers:
		list.append(s.to_save())
	var d := counters_to_save()
	d["settlers"] = list
	if visitor != null:
		d["visitor"] = {"name": visitor.settler_name, "suit": visitor.suit_color.to_html(false),
			"accent": visitor.accent_color.to_html(false), "traits": visitor.traits, "like": visitor.like}
	return d


## What `to_save` holds besides the settlers and the visitor.
func counters_to_save() -> Dictionary:
	return {"arrivals": arrivals, "signal_sent": signal_sent, "arrival_day": _arrival_day,
		"next_arrival_day": _next_arrival_day, "meal_day": _meal_day, "festival": festivals.to_save(),
		"auto_jobs": auto_jobs, "milestones": milestones.to_save(),
		"wish_rewards": wishes.rewards.duplicate()}


## Restores `counters_to_save` data; an old save lacks some.
func load_counters(d: Dictionary) -> void:
	arrivals = int(d.get("arrivals", 0))
	signal_sent = bool(d.get("signal_sent", false))
	_arrival_day = int(d.get("arrival_day", 0))
	_next_arrival_day = int(d.get("next_arrival_day", FIRST_ARRIVAL_DAY))
	_meal_day = int(d.get("meal_day", 0))
	auto_jobs = bool(d.get("auto_jobs", not d.has("settlers")))  # an old save keeps its technicians
	festivals.from_save(d.get("festival", {}))
	milestones.from_save(d.get("milestones", {}))
	wishes.load_rewards(d.get("wish_rewards", {}))


## A co-op client takes over the host's `counters_to_save`; a stage that is new here is announced as on the host.
func mirror_counters(d: Dictionary) -> void:
	var stage_before := milestones.stage
	load_counters(d)
	milestones.announce_since(stage_before)


## Replaces the settlers with the saved ones; each moves into the habitat at its home cell and sleeps there.
## Settlers of an old save have no traits: they get them from their name.
func from_save(d: Dictionary) -> void:
	for s in settlers.duplicate():
		remove_settler(s)
	if visitor != null:
		visitor.queue_free()
		visitor = null
	load_counters(d)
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
		s.load_job(sd)
		s.load_wish(sd)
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
	s.return_cargo()
	_jobs_dirty = true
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
func grid_for(center: Vector2i, window := PATH_WINDOW) -> AStarGrid2D:
	var region := Rect2i(center - Vector2i.ONE * (window / 2), Vector2i.ONE * window)
	if _grids.has(region):
		return _grids[region]
	var g := AStarGrid2D.new()
	g.region = region
	g.cell_size = Vector2.ONE
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	g.update()
	for y in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var c := Vector2i(x, y)
			if not is_open(c):
				g.set_point_solid(c, true)
	if not world.roads.cells.is_empty():
		g.fill_weight_scale_region(region, Roads.OFF_ROAD_WEIGHT)
		for c: Vector2i in world.roads.cells:
			if region.has_point(c):
				g.set_point_weight_scale(c, 1.0)
	_grids[region] = g
	return g


## Cells from `from` to `to` (both inclusive) for a walker living near `center`; empty when there is no way.
func find_path(center: Vector2i, from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var g := grid_for(center)
	if not g.region.has_point(from) or not g.region.has_point(to):
		g = grid_for(center, WIDE_WINDOW)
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


## Walkers plan again, over the new weights.
func _on_road_changed(_cell: Vector2i) -> void:
	_grids.clear()
	grid_version += 1


func _on_building_changed(_b: Building) -> void:
	_grids.clear()
	grid_version += 1
	_jobs_dirty = true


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
