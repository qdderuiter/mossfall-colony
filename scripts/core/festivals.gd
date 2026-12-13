class_name Festivals
extends RefCounted
## The colony festival, owned by Colony: every few days at dusk the settlers gather round the bonfire.
## Those who reach the fire get a mood thought and a rare item when it ends; dismissing it early gives nothing.
## Sim only: speech lines, lantern glow, music and the postcard toast hook onto the signals.

signal started
signal ended(attendees: Array[Settler])  # it ran its course; the rewards are already given
signal dismissed

const EVENTS := {
	"festival": {"day_interval": 10, "start_hour": 18.0, "hours": 3.0, "min_settlers": 3, "building": "bonfire",
		"mood": 3, "mood_days": 2.0, "mood_text": "Had a lovely festival", "reward": "crystal",
		"goal_event": "festival_held"},
}
const NO_SEAT := Vector2i(-1, -1)  # this settler has no place at the fire
const SEAT_RINGS := 3  # rings of cells round the bonfire that are used as seats

var world: World
var active := false
var _day := 0  # day the last festival began, so one day never holds two
var _seats := {}  # Settler -> cell to sit on
var _seats_version := -1  # Colony.grid_version the seats were planned for
var _seats_settlers := 0  # settler count the seats were planned for


func _init(p_world: World = null) -> void:
	world = p_world


## Starts and ends the festival by the clock (called every frame by Colony.update).
func update() -> void:
	var f: Dictionary = EVENTS.festival
	var day := GameClock.day_number()
	var hour := GameClock.time_of_day() * 24.0
	var in_window: bool = hour >= f.start_hour and hour < f.start_hour + f.hours
	if active:
		if world.find_building(f.building) == null:
			dismiss()
		elif day != _day or not in_window:
			_finish()
	elif in_window and day % int(f.day_interval) == 0 and day != _day and _conditions_met():
		_day = day
		active = true
		_seats_version = -1
		started.emit()


func _conditions_met() -> bool:
	var f: Dictionary = EVENTS.festival
	return world.colony.settlers.size() >= int(f.min_settlers) and world.find_building(f.building) != null


## The cell `s` sits on while the festival runs, NO_SEAT when there is none (or no festival).
func seat_of(s: Settler) -> Vector2i:
	if not active:
		return NO_SEAT
	var colony := world.colony
	if _seats_version != colony.grid_version or _seats_settlers != colony.settlers.size():
		_plan_seats()
	return _seats.get(s, NO_SEAT)


## Gives every settler its own open cell near the fire that it can walk to from home.
func _plan_seats() -> void:
	var colony := world.colony
	_seats.clear()
	_seats_version = colony.grid_version
	_seats_settlers = colony.settlers.size()
	var fire := world.find_building(EVENTS.festival.building)
	if fire == null:
		return
	var free := _ring_cells(fire.cell)
	for s in colony.settlers:
		var from := colony.nearest_free(s.home.door_cell())
		for c in free:
			if not colony.find_path(s.home.cell, from, c).is_empty():
				_seats[s] = c
				free.erase(c)
				break


## Open cells round `centre`, nearest first. The cell straight below it stays empty: a settler there hides the fire from the camera.
func _ring_cells(centre: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(-SEAT_RINGS, SEAT_RINGS + 1):
		for x in range(-SEAT_RINGS, SEAT_RINGS + 1):
			var c := centre + Vector2i(x, y)
			if c != centre and c != centre + Vector2i.DOWN and world.colony.is_open(c):
				out.append(c)
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a - centre).length_squared() < (b - centre).length_squared())
	return out


## The player sends everyone back to their routines: no thought, no items, and none until the next festival.
func dismiss() -> void:
	if not active:
		return
	active = false
	_seats.clear()
	for s in world.colony.settlers:
		s.festival_attended = false
	dismissed.emit()


func _finish() -> void:
	var f: Dictionary = EVENTS.festival
	active = false
	_seats.clear()
	var attendees: Array[Settler] = []
	for s in world.colony.settlers:
		if s.festival_attended:
			s.festival_attended = false
			s.festival_mood_until = GameClock.elapsed + float(f.mood_days) * GameClock.DAY_LENGTH
			attendees.append(s)
	if not attendees.is_empty():
		world.give_items({f.reward: attendees.size()})
		world.goal_event.emit(f.goal_event, 1)
	ended.emit(attendees)


func to_save() -> Dictionary:
	return {"active": active, "day": _day}


## Restores a save; {} (an old save) means no festival has been held.
func from_save(d: Dictionary) -> void:
	active = bool(d.get("active", false))
	_day = int(d.get("day", 0))
	_seats.clear()
	_seats_version = -1
