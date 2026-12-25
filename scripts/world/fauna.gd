class_name Fauna
extends RefCounted
## Wild animals: the species table, where they spawn (a pure function of the generated map) and the one
## state machine they all share. Game logic only; FaunaView draws them. An animal stands on two cells,
## tail and head, and only ever steps onto a free cell, so it cannot enter water, a building or a deposit.

## Species id -> everything that differs between species. Speeds are logic px per game second, radii are
## cells, `clips` maps each state to the animation it plays.
const SPECIES := {
	"luminant_hart": {
		"name": "Luminant Hart",
		"model": "res://assets/models/characters/luminant_hart.glb",
		"region": WorldGen.Region.JUNGLE,
		"count_min": 2,
		"count_max": 4,
		"walk_speed": 58.0,  # the walk clip covers 1.6 m in 1.2 s
		"gallop_speed": 300.0,  # faster than a colonist (240), so it gets away
		"notice_radius": 6.0,
		"flee_radius": 4.0,
		"safe_radius": 10.0,
		"wander_radius": 4,
		"offer_item": "biomass",
		"offer_count": 1,
		"trust_needed": 3,
		"clips": {"idle": "idle", "grazing": "grazing", "walk": "walk", "curious": "curious",
			"alert": "alert", "gallop": "gallop", "rest": "rest"},
	},
}
const WORLD_PART := {"key": "fauna", "setup": [World.Setup.ON_WORKER, 60],
	"tick": [World.Tick.ON_HOST, 60, World.Clock.GAME],
	"blocks": [10, 50],
	"phase": World.Phase.AFTER_BUILDINGS, "order": 20, "default": [],
	"shape": [{"home?": SnapshotShape.CELL}]}
const NO_CELL := Vector2i(-1, -1)
const FOOTPRINT := Vector2i(1, 2)  # cells at spawn: the home cell and the one south of it
const POD_CLEAR_CELLS := 30.0  # no home closer than this to the crash site
const HOME_SPACING := 24.0  # cells between two homes, so they are met one at a time (no herds)
const ROOM_RADIUS := 2  # cells around a home that are checked for room to wander
const ROOM_MIN_FREE := 18  # of the 25 cells in that square
const FAST_SPEED := 150.0  # px per second above which an approaching colonist startles (walking is 240)
const REST_BELOW := 0.5  # daylight under which it is night
const ALERT_SECONDS := 1.0
const FLEE_MAX_SECONDS := 4.0
const CALM_SECONDS := 5.0  # stands still after a flight before it walks home
const RETRY_SECONDS := 5.0  # wait before looking again for a way home
const GRAZE_CHANCE := 0.5
const WALK_CHANCE := 0.3  # the rest of the time it idles
const BOUT_SECONDS_MIN := 5.0
const BOUT_SECONDS_MAX := 14.0
const HOME_SEARCH_CELLS := 40  # how far from where it stands the way home is searched
const RELOCATE_CELLS := 20  # how far it is moved when something ends up on top of it
const SEED_FACTOR := 9973  # spreads neighbouring world seeds apart in the placement dice
const STEPS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1),
	Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]


## One animal in the wild.
class Animal extends RefCounted:
	var species := "luminant_hart"
	var home := Vector2i.ZERO
	var tail := Vector2i.ZERO  # the cell under its rump
	var cell := Vector2i.ZERO  # the cell under its chest
	var next := Fauna.NO_CELL  # the cell it is stepping onto, NO_CELL when standing
	var progress := 0.0  # 0..1 of the step to `next`
	var state := "idle"
	var timer := 0.0  # game seconds left in the state
	var path: Array[Vector2i] = []
	var returning := false  # on the way home after a flight
	var trust := 0  # offerings accepted
	var offered_day := 0  # day number of the last offering
	var rng := RandomNumberGenerator.new()
	var mirrored_at := Vector2.INF  # a co-op client: where the host has it (see MoverStream), INF = on its cells
	var mirrored_facing := Vector2.ZERO

	func is_calm() -> bool:
		return state != "alert" and state != "gallop"

	func is_trusting() -> bool:
		return trust >= int(Fauna.SPECIES[species].trust_needed)

	func clip() -> String:
		return Fauna.SPECIES[species].clips[state]

	## The cells it covers right now.
	func cells() -> Array[Vector2i]:
		var out: Array[Vector2i] = [tail, cell]
		if next != Fauna.NO_CELL:
			out.append(next)
		return out


var world: World
var animals: Array[Animal] = []


func setup(p_world: World) -> void:
	world = p_world
	_spawn()


## The home cells of `species` on a generated map; the same seed always gives the same ones.
static func spawn_cells(gen: WorldGen, species := "luminant_hart") -> Array[Vector2i]:
	var spec: Dictionary = SPECIES[species]
	var open: Array[Vector2i] = []
	for y in gen.grid:
		for x in gen.grid:
			var c := Vector2i(x, y)
			if gen.region_at(c) == spec.region and Vector2(c - gen.spawn_cell).length() >= POD_CLEAR_CELLS \
					and _fits_home(gen, c, spec.region):
				open.append(c)
	var rng := RandomNumberGenerator.new()
	rng.seed = gen.seed_value * SEED_FACTOR + species.hash()
	var wanted := rng.randi_range(spec.count_min, spec.count_max) * gen.area_scale()
	var out: Array[Vector2i] = []
	while out.size() < wanted and not open.is_empty():
		var i := rng.randi() % open.size()
		var c := open[i]
		open[i] = open[-1]  # draw without repeats: move the last candidate into the drawn slot
		open.pop_back()
		if out.all(func(o: Vector2i) -> bool: return Vector2(o - c).length() >= HOME_SPACING):
			out.append(c)
	return out


## Is the whole footprint at `c` in the home region and walkable, with room around it to wander?
static func _fits_home(gen: WorldGen, c: Vector2i, region: int) -> bool:
	for y in FOOTPRINT.y:
		var part := c + Vector2i(0, y)
		if gen.region_at(part) != region or not gen.is_walkable(part):
			return false
	var free := 0
	for dy in range(-ROOM_RADIUS, ROOM_RADIUS + 1):
		for dx in range(-ROOM_RADIUS, ROOM_RADIUS + 1):
			if gen.in_bounds(c + Vector2i(dx, dy)) and gen.is_walkable(c + Vector2i(dx, dy)):
				free += 1
	return free >= ROOM_MIN_FREE


## Puts every animal of the seed on its home cell, with no trust.
func _spawn() -> void:
	animals.clear()
	for species: String in SPECIES:
		var homes: Array[Vector2i] = WorldReuse.take_cells("fauna " + species, world.gen, {}, spawn_cells.bind(world.gen, species))
		for home in homes:
			var a := Animal.new()
			a.species = species
			a.rng.seed = world.gen.seed_value + animals.size()
			_put_home(a, home)
			animals.append(a)


func _put_home(a: Animal, home: Vector2i) -> void:
	a.home = home
	a.tail = home
	a.cell = home + Vector2i(0, FOOTPRINT.y - 1)
	a.next = NO_CELL
	a.progress = 0.0
	a.path.clear()
	a.returning = false
	a.state = "idle"
	a.timer = 0.0
	_unstick(a)


## Dry, open ground with no deposit and no building.
func is_free(c: Vector2i) -> bool:
	return world.gen.in_bounds(c) and world.gen.is_walkable(c) and world.building_at(c) == null


func _can_step(from: Vector2i, to: Vector2i) -> bool:
	# A diagonal step also needs both cells beside it, so the body never cuts a wet or built corner.
	return is_free(to) and is_free(Vector2i(to.x, from.y)) and is_free(Vector2i(from.x, to.y))


## The animal covering `cell`, or null.
func animal_at(c: Vector2i) -> Animal:
	for a in animals:
		if c in a.cells():
			return a
	return null


func build_error(cell: Vector2i, _rule: String) -> String:
	return "An animal is standing there" if animal_at(cell) != null else ""


## Logic position (px) of the middle of the body.
func position_of(a: Animal) -> Vector2:
	if a.mirrored_at.is_finite():
		return a.mirrored_at
	var here := (world.center_of(a.tail) + world.center_of(a.cell)) / 2.0
	if a.next == NO_CELL:
		return here
	return here.lerp((world.center_of(a.cell) + world.center_of(a.next)) / 2.0, a.progress)


## The direction the body points.
func facing_of(a: Animal) -> Vector2:
	if a.mirrored_at.is_finite():
		return a.mirrored_facing
	var ahead := a.cell - a.tail if a.next == NO_CELL else a.next - a.cell
	return Vector2(ahead).normalized()


func update(dt: float) -> void:
	step(dt, world.get_tree().get_nodes_in_group("players"))


## One tick of game time for every animal. `people` are the colonists (global_position and velocity).
func step(dt: float, people: Array) -> void:
	if dt <= 0.0:
		return
	for a in animals:
		_unstick(a)
		_step_animal(a, dt, people)


func _step_animal(a: Animal, dt: float, people: Array) -> void:
	var spec: Dictionary = SPECIES[a.species]
	if a.state != "walk" and a.state != "gallop" and a.next != NO_CELL:
		# Interrupted mid-step: the step is committed, so finish it at a walk and take no new one.
		_move(a, float(spec.walk_speed) * dt, func() -> Vector2i: return NO_CELL)
	var at := position_of(a)
	a.timer -= dt
	match a.state:
		"alert":
			if a.timer <= 0.0:
				a.state = "gallop"
				a.timer = FLEE_MAX_SECONDS
			return
		"gallop":
			_flee(a, dt, people)
			return
	var noticed := false
	for p: Node2D in people:
		var away: Vector2 = at - p.global_position
		var cells := away.length() / World.TILE
		var velocity: Vector2 = p.get("velocity")
		if velocity.length() <= FAST_SPEED:
			noticed = noticed or cells <= float(spec.notice_radius)
		elif not a.is_trusting() and cells <= float(spec.flee_radius) and velocity.dot(away) > 0.0:
			a.state = "alert"
			a.timer = ALERT_SECONDS
			a.path.clear()
			return
	if noticed:
		a.state = "curious"
		a.timer = 0.0
		a.path.clear()
		return
	_routine(a, dt)


## Gallops away from the nearest colonist until far enough or out of breath, then settles down.
func _flee(a: Animal, dt: float, people: Array) -> void:
	var spec: Dictionary = SPECIES[a.species]
	var at := position_of(a)
	var threat := at
	var nearest := INF
	for p: Node2D in people:
		if at.distance_to(p.global_position) < nearest:
			nearest = at.distance_to(p.global_position)
			threat = p.global_position
	if a.timer <= 0.0 or nearest >= float(spec.safe_radius) * World.TILE:
		a.state = "idle"
		a.timer = CALM_SECONDS
		a.returning = true
		return
	_move(a, float(spec.gallop_speed) * dt, func() -> Vector2i: return _away_from(a, threat))


## The neighbouring cell furthest from `threat`; doubling back only when there is nothing else.
func _away_from(a: Animal, threat: Vector2) -> Vector2i:
	var best := NO_CELL
	var best_score := -INF
	for d in STEPS:
		var to := a.cell + d
		if not _can_step(a.cell, to):
			continue
		var score := world.center_of(to).distance_to(threat)
		if to == a.tail:
			score -= float(SPECIES[a.species].safe_radius) * World.TILE
		if score > best_score:
			best = to
			best_score = score
	return best


## Life without company: go home if it strayed, rest at night, else graze, idle and stroll.
func _routine(a: Animal, dt: float) -> void:
	var spec: Dictionary = SPECIES[a.species]
	if a.state == "curious":
		a.state = "idle"
		a.timer = 0.0
	if a.returning and a.state == "idle" and a.timer > 0.0:
		return  # catching its breath
	var from_home := (a.cell - a.home).abs()
	var near := 1 if a.returning else int(spec.wander_radius)
	if maxi(from_home.x, from_home.y) <= near:
		a.returning = false
	var strayed := a.returning or maxi(from_home.x, from_home.y) > int(spec.wander_radius)
	if strayed:
		if a.state != "walk" or a.path.is_empty() and a.next == NO_CELL:
			if a.state == "idle" and a.timer > 0.0:
				return  # no way home was found a moment ago
			a.path = _path_to(_standing_cell(a), a.home, 1)
			a.state = "walk" if not a.path.is_empty() else "idle"
			a.timer = RETRY_SECONDS
	elif GameClock.daylight() < REST_BELOW:
		a.state = "rest"
		a.path.clear()
		return
	elif a.state == "rest" or (a.state != "walk" and a.timer <= 0.0):
		_new_bout(a)
	if a.state == "walk":
		_move(a, float(spec.walk_speed) * dt, func() -> Vector2i:
			return a.path.pop_front() if not a.path.is_empty() else NO_CELL)
		if a.path.is_empty() and a.next == NO_CELL:
			a.state = "idle"
			a.timer = 0.0


## Starts grazing, idling or a stroll to a spot near home.
func _new_bout(a: Animal) -> void:
	a.timer = a.rng.randf_range(BOUT_SECONDS_MIN, BOUT_SECONDS_MAX)
	var roll := a.rng.randf()
	if roll < GRAZE_CHANCE:
		a.state = "grazing"
		return
	a.state = "idle"
	if roll < GRAZE_CHANCE + WALK_CHANCE:
		var radius: int = SPECIES[a.species].wander_radius
		var goal := a.home + Vector2i(a.rng.randi_range(-radius, radius), a.rng.randi_range(-radius, radius))
		a.path = _path_to(_standing_cell(a), goal, 0)
		if not a.path.is_empty():
			a.state = "walk"


## The cell its chest is on once the step under way is done: where a new path starts.
func _standing_cell(a: Animal) -> Vector2i:
	return a.cell if a.next == NO_CELL else a.next


## Walks `distance` px along the cells `pick` hands out, one at a time.
func _move(a: Animal, distance: float, pick: Callable) -> void:
	var left := distance
	while left > 0.0:
		if a.next == NO_CELL:
			var to: Vector2i = pick.call()
			if to == NO_CELL or not _can_step(a.cell, to):
				a.path.clear()
				return
			a.next = to
		var length := Vector2(a.next - a.cell).length() * World.TILE
		var need := (1.0 - a.progress) * length
		if left < need:
			a.progress += left / length
			return
		left -= need
		a.tail = a.cell
		a.cell = a.next
		a.next = NO_CELL
		a.progress = 0.0


## Breadth-first way from `from` to within `near` cells of `goal`; empty when there is none close by.
func _path_to(from: Vector2i, goal: Vector2i, near: int) -> Array[Vector2i]:
	var came := {from: from}
	var queue: Array[Vector2i] = [from]
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		var off := (c - goal).abs()
		if maxi(off.x, off.y) <= near:
			var path: Array[Vector2i] = []
			while c != from:
				path.push_front(c)
				c = came[c]
			return path
		for d in STEPS:
			var to := c + d
			var reach := (to - from).abs()
			if not came.has(to) and maxi(reach.x, reach.y) <= HOME_SEARCH_CELLS and _can_step(c, to):
				came[to] = c
				queue.append(to)
	return []


## Moves an animal whose ground was taken (a meteor, a loaded save) to the nearest free spot.
func _unstick(a: Animal) -> void:
	if a.cells().all(is_free):
		return
	for r in range(0, RELOCATE_CELLS):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := a.cell + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) == r and is_free(c) and is_free(c + Vector2i.UP):
					a.tail = c + Vector2i.UP
					a.cell = c
					a.next = NO_CELL
					a.progress = 0.0
					a.path.clear()
					return


## Use on an animal: offers the food it likes once a day, otherwise just greets it.
## Returns the message for the player, or "" when it is too startled for either.
func interact(a: Animal, player: Player) -> String:
	if not a.is_calm():
		return ""
	var spec: Dictionary = SPECIES[a.species]
	a.state = "curious"
	a.path.clear()
	var day := GameClock.day_number()
	if a.offered_day == day or player.inventory.count(spec.offer_item) < int(spec.offer_count):
		return "The %s watches you calmly" % spec.name
	player.inventory.remove(spec.offer_item, spec.offer_count)
	a.offered_day = day
	a.trust = mini(a.trust + 1, int(spec.trust_needed))
	if a.is_trusting():
		return "The %s trusts your colony and will not run from you" % spec.name
	return "The %s takes the %s (trust %d/%d)" % [spec.name, Items.item_name(spec.offer_item).to_lower(), a.trust, spec.trust_needed]


## Home cell, trust and the day of the last offering; where it stands right now is not kept.
func to_save() -> Array:
	return animals.map(func(a: Animal) -> Dictionary:
		return {"home": [a.home.x, a.home.y], "trust": a.trust, "offered_day": a.offered_day})


## Starts from the seed's animals and applies the saved ones (older saves have none). Call after the
## buildings are back, so nobody is put under one.
func from_save(list: Array) -> void:
	_spawn()
	for i in mini(list.size(), animals.size()):
		var d: Dictionary = list[i]
		var home: Array = d.get("home", [animals[i].home.x, animals[i].home.y])
		animals[i].trust = int(d.get("trust", 0))
		animals[i].offered_day = int(d.get("offered_day", 0))
		_put_home(animals[i], Vector2i(int(home[0]), int(home[1])))
