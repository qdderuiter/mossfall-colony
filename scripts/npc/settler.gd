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
const NO_CELL := Vector2i(-1, -1)  # "no cell chosen"
const ROUTE_REACH := 20  # cells from home a route end may lie, inside the settlers' path grid
const LAYER_SETTLER := 2  # collision layer bit

var settler_name := ""
var suit_color := Color.WHITE
var accent_color := Color.WHITE
var traits: Array[String] = []  # ids in SettlerTraits.TRAITS, two per settler
var like := ""  # id in SettlerTraits.LIKES, the decor this settler likes
var visitor := false  # waiting in the yard for the player to accept (no home yet)
var home: Habitat
var colony: Colony
var world: World
var at_home := true  # indoors (asleep, or staying in): hidden and not walking
var hungry := false
var job_id := Jobs.DEFAULT  # a row of Jobs.JOBS
var job: Building = null  # the machine this settler tends
var job_wait := 0.0  # game seconds until the job looks for something to do again
var haul := {}  # the hauler's claimed trip {source, dest, item, count}
var cargo := {}  # {item, count} in the hauler's hands; kept over night
var haul_from := NO_CELL  # the hauler's chosen source, NO_CELL = any producer
var haul_to := NO_CELL  # the hauler's chosen storage, NO_CELL = the best one
var prospect := NO_CELL  # the deposit the prospector is walking to
var survey := 0.0  # game seconds of studying left at that deposit
var festival_attended := false  # reached the bonfire in the running festival
var festival_mood_until := 0.0  # GameClock.elapsed until which the festival thought lasts
var wish := ""  # a row id of Wishes.WISHES: the small thing this settler asked for, "" for none
var wish_day := -1  # the day this settler was last offered a wish (one offer a day)
var wish_until := 0.0  # GameClock.elapsed when that wish lapses unless it is granted first
var wishes_used: Array[String] = []  # wishes asked for and then granted or lapsed: never asked for again
var wish_mood := 0  # mood the last granted wish is worth
var wish_mood_until := 0.0  # GameClock.elapsed until which that thought lasts
var social_mood_until := 0.0  # GameClock.elapsed until which the +1 social thought lasts
var last_social_hour := -1  # floor(GameClock.absolute_hours()) when +1 social was last applied
var facing := Vector2.DOWN
var moving := false  # moved during the last step, for the walk animation
var _path: Array[Vector2] = []  # world positions still to visit
var _goal := Vector2i(-1, -1)
var _path_version := -1
var _wait := 0.0
var _gathering := false  # walking to or sitting at the festival
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("settlers")
	collision_layer = LAYER_SETTLER
	collision_mask = 0
	_rng.seed = hash(settler_name)
	_wait = _rng.randf_range(WANDER_PAUSE_MIN, WANDER_PAUSE_MAX)


func _process(delta: float) -> void:
	if world != null and world.mirror_mode:
		return
	step(GameClock.scaled(delta))


## Does the day plan say work now (07:00 to 19:00, moved by Early bird and Night owl)?
func is_work_time() -> bool:
	var hours := GameClock.time_of_day() * 24.0
	return hours >= SettlerTraits.work_start(traits, WORK_START) and hours < SettlerTraits.work_end(traits, WORK_END)


## Needs met: fed, with a home to return to.
func can_work() -> bool:
	return not hungry and is_instance_valid(home)


## One tick of game time: wake and work by day, walk home and sleep at night or when a need is unmet.
func step(dt: float) -> void:
	moving = false
	if not is_instance_valid(home) or dt <= 0.0:
		return
	colony.rebalance_if_needed()
	var seat := colony.festivals.seat_of(self)
	if seat != Festivals.NO_SEAT:
		_gather(seat, dt)
		return
	if _gathering:  # the festival is over: forget the way to the fire
		_gathering = false
		_path.clear()
		_goal = Vector2i(-1, -1)
	if not (is_work_time() and can_work()):
		drop_job()
	if is_work_time() and can_work():
		if at_home:
			_leave_home()
		_work(dt)
	elif not at_home:
		drop_job()
		if walk_to(home.door_cell(), dt):
			enter_home()


## The festival beats the day plan: walk to the seat and stay there.
func _gather(seat: Vector2i, dt: float) -> void:
	_gathering = true
	drop_job()
	if at_home:
		_leave_home()
	if walk_to(seat, dt) and world.cell_of(global_position) == seat:
		festival_attended = true
		var fire := world.find_building(Festivals.EVENTS.festival.building)
		facing = (fire.global_position - global_position).normalized()


## The mood thought the last festival left, {text, value}; {} once it has worn off.
func festival_thought() -> Dictionary:
	if GameClock.elapsed >= festival_mood_until:
		return {}
	return {"text": Festivals.EVENTS.festival.mood_text, "value": Festivals.EVENTS.festival.mood}


## The mood thought the last granted wish left, {text, value}; {} once it has worn off (or none was granted).
func wish_thought() -> Dictionary:
	if wish_mood <= 0 or GameClock.elapsed >= wish_mood_until:
		return {}
	return {"text": Wishes.MOOD_TEXT, "value": wish_mood}


## Applies the +1 social mood bonus from sitting near a player, at most once per game hour.
## Returns true when the bonus was applied on this call.
func apply_social_sit() -> bool:
	var cur_hour := int(floorf(GameClock.absolute_hours()))
	if last_social_hour == cur_hour:
		return false
	last_social_hour = cur_hour
	social_mood_until = GameClock.elapsed + GameClock.DAY_LENGTH / 24.0
	return true


## The mood thought from sitting together with a player, {text, value}; {} once it has worn off.
func social_thought() -> Dictionary:
	if GameClock.elapsed >= social_mood_until:
		return {}
	return {"text": "Relaxed together", "value": 1}


## Lets go of the machine, the claimed trip and the prospecting target (end of the working day,
## a need, or the machine was removed). Items in hand stay there.
func drop_job() -> void:
	if job != null and is_instance_valid(job) and job.tended_by == self:
		job.tended_by = null
	job = null
	release_haul()
	prospect = NO_CELL


## Gives up the claimed trip.
func release_haul() -> void:
	if haul.is_empty():
		return
	if world.mirror_mode:  # the claim is the host's
		haul = {}
		return
	if cargo.is_empty():  # not picked up yet: the units are still claimed at the source
		world.logistics.release_source(haul)
	world.logistics.release_dest(haul)
	haul = {}


## May `b` be an end of this settler's haul: a storage near home, or also a producer to haul from?
func can_haul_at(b: Building, is_to: bool) -> bool:
	var gap := maxi(absi(b.cell.x - home.cell.x), absi(b.cell.y - home.cell.y))
	return gap <= ROUTE_REACH and (b.is_storage() or (not is_to and b.has_output()))


## Picks one end of the haul; NO_CELL leaves it to the settler.
func set_route_end(is_to: bool, cell: Vector2i) -> void:
	release_haul()
	if is_to:
		haul_to = cell
	else:
		haul_from = cell
	job_wait = 0.0


## Switches to another job; it starts on the next step.
func set_job(id: String) -> void:
	if id == job_id or not Jobs.JOBS.has(id):
		return
	drop_job()
	return_cargo()
	job_id = id
	job_wait = 0.0


## Puts what the hauler holds back into the colony's stores, so no item is lost.
func return_cargo() -> void:
	if not cargo.is_empty() and not world.mirror_mode:  # a client's copy leaves that to the host
		world.give_items({cargo.item: cargo.count})
	cargo = {}


## Does the settler stand within one cell of the building's footprint?
func is_tending(b: Building) -> bool:
	if b != job or at_home:
		return false
	return is_beside(b)


## Does the settler stand within one cell of the building's footprint?
func is_beside(b: Building) -> bool:
	return Rect2i(b.cell, b.size).grow(1).has_point(world.cell_of(global_position))


## An open cell next to the machine, the closest to where the settler is.
func tend_cell() -> Vector2i:
	return cell_beside(job)


## An open cell next to `b`, the closest to where the settler is.
func cell_beside(b: Building) -> Vector2i:
	var best := b.cell
	var best_d := INF
	var here := world.cell_of(global_position)
	for c in _ring(b):
		if Vector2(c - here).length() < best_d and colony.is_open(c):  # the cheap test first
			best_d = Vector2(c - here).length()
			best = c
	return best


func _ring(b: Building) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var r := Rect2i(b.cell, b.size).grow(1)
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if not Rect2i(b.cell, b.size).has_point(Vector2i(x, y)):
				out.append(Vector2i(x, y))
	return out


func _leave_home() -> void:
	at_home = false
	position = _local(world.center_of(colony.nearest_free(home.door_cell())))
	_path.clear()
	_goal = Vector2i(-1, -1)


func enter_home() -> void:
	at_home = true
	_path.clear()
	_goal = Vector2i(-1, -1)
	position = _local(world.center_of(home.door_cell()))


## Does the job; with nothing to do, strolls near home.
func _work(dt: float) -> void:
	if Jobs.JOBS[job_id].work.call(self, dt):
		return
	if not _path.is_empty():
		_follow(dt)
		return
	_wait -= dt
	if _wait > 0.0:
		return
	_wait = _rng.randf_range(WANDER_PAUSE_MIN, WANDER_PAUSE_MAX)
	var offset := Vector2i(_rng.randi_range(-WANDER_RADIUS, WANDER_RADIUS), _rng.randi_range(-WANDER_RADIUS, WANDER_RADIUS))
	walk_to(colony.nearest_free(home.door_cell() + offset), 0.0)


## Walks along the path to `cell`; true once standing on it (or when no path exists).
func walk_to(cell: Vector2i, dt: float) -> bool:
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
	var left := SPEED * dt * world.roads.speed_mult(world.cell_of(global_position))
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


## Name, tint, traits, liked item, home habitat cell and hunger as JSON-safe data. Where the settler stands is not saved:
## it wakes at home and walks out again with the day plan.
func to_save() -> Dictionary:
	return {"name": settler_name, "suit": suit_color.to_html(false), "accent": accent_color.to_html(false),
		"traits": traits, "like": like, "home": [home.cell.x, home.cell.y], "hungry": hungry,
		"festival_attended": festival_attended, "festival_mood_until": festival_mood_until,
		"job": job_id, "cargo": cargo.duplicate(), "route": [haul_from.x, haul_from.y, haul_to.x, haul_to.y],
		"wish": wish, "wish_day": wish_day, "wish_until": wish_until, "wishes_used": wishes_used.duplicate(),
		"wish_mood": wish_mood, "wish_mood_until": wish_mood_until}


## What a co-op client shows of this settler: `to_save` without what the mover stream carries (home and colours), and
## what it is doing now. The visitor in the yard has only who it is.
func to_mirror() -> Dictionary:
	if visitor:
		return {"name": settler_name, "traits": traits.duplicate(), "like": like}
	var out := to_save()
	for key: String in ["home", "suit", "accent"]:
		out.erase(key)
	out["traits"] = traits.duplicate()
	out["job_cell"] = job.cell if job != null and is_instance_valid(job) else NO_CELL
	out["haul_item"] = haul.get("item", "")
	out["prospect"] = prospect
	out["gathering"] = _gathering
	out["social_mood_until"] = social_mood_until
	return out


## Takes over the host's `to_mirror`.
func from_mirror(d: Dictionary) -> void:
	settler_name = d.name
	traits.assign(d.traits)
	like = d.like
	if not d.has("job"):  # the visitor
		return
	hungry = d.hungry
	festival_attended = d.festival_attended
	festival_mood_until = d.festival_mood_until
	load_job(d)
	load_wish(d)
	job = world.building_at(d.job_cell)
	haul = {} if d.haul_item == "" else {"item": d.haul_item}
	prospect = d.prospect
	_gathering = d.gathering
	social_mood_until = d.social_mood_until


## Restores the wish board state from `to_save` data; an old save has none, so nobody has a wish yet.
func load_wish(d: Dictionary) -> void:
	wish = str(d.get("wish", ""))
	if Wishes.row(wish).is_empty():
		wish = ""
	wish_day = int(d.get("wish_day", -1))
	wish_until = float(d.get("wish_until", 0.0))
	wishes_used.assign(d.get("wishes_used", []))
	wish_mood = int(d.get("wish_mood", 0))
	wish_mood_until = float(d.get("wish_mood_until", 0.0))


## Restores the job, the hauler's route and the load from `to_save` data; an old save has none.
func load_job(d: Dictionary) -> void:
	job_id = str(d.get("job", Jobs.DEFAULT))
	if not Jobs.JOBS.has(job_id):
		job_id = Jobs.DEFAULT
	var c: Dictionary = d.get("cargo", {})
	cargo = {"item": str(c.item), "count": int(c.count)} if c.has("item") and c.has("count") else {}
	var r: Array = d.get("route", [-1, -1, -1, -1])
	haul_from = Vector2i(int(r[0]), int(r[1]))
	haul_to = Vector2i(int(r[2]), int(r[3]))


## The unmet need, "Hungry"; "" when all is well.
func need_tag() -> String:
	return "Hungry" if hungry else ""


func needs_text() -> String:
	var tag := need_tag()
	return tag if tag != "" else "fed"


## Name and state in one line, for the tag and for using the settler.
func status_text() -> String:
	if visitor:
		return "%s: new arrival, waiting for a bed" % settler_name
	var what := "at home" if at_home else ("tending the %s" % job.display_name() if job != null and is_tending(job) else "outside")
	return "%s: %s, %s" % [settler_name, what, needs_text()]


## Takes a generated identity ({name, traits, like, suit, accent}) as this settler's own.
func apply_identity(d: Dictionary) -> void:
	settler_name = d.name
	traits.assign(d.traits)
	like = d.like
	suit_color = d.suit
	accent_color = d.accent


## Old saves have no traits: derive them from the name so they are the same every load.
func derive_identity() -> void:
	var d := SettlerTraits.from_name(settler_name)
	traits.assign(d.traits)
	like = d.like


## What the settler is doing right now, for the card.
func activity_text() -> String:
	if visitor:
		return "waiting in the yard"
	if at_home:
		return "resting at home"
	if _gathering:
		return "at the festival"
	if job != null and is_tending(job):
		return "tending the %s" % job.display_name()
	if not cargo.is_empty():
		return "carrying %d %s" % [cargo.count, Items.item_name(cargo.item)]
	if not haul.is_empty():
		return "fetching %s" % Items.item_name(haul.item)
	if prospect != NO_CELL:
		return "off to prospect %s" % Items.deposit_name(world.deposit_at(prospect).get("type", "rock"))
	return "walking to the %s" % job.display_name() if job != null else "looking around"
