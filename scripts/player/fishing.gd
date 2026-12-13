class_name Fishing
extends RefCounted
## One player's fishing line: cast, wait for a seeded bite, reel in during a short window. A missed bite
## just casts again. Which species can be caught comes from Items.FISH. Pure state, no nodes.

signal splashed(cell: Vector2i)  # the float hit the water (sound and splash hook)
signal bit(cell: Vector2i)  # a fish took the float

enum State { IDLE, WAITING, BITE }

const ROD := "fishing_rod"
const BITE_MIN := 2.0  # seconds from cast to bite, shortest and longest
const BITE_MAX := 8.0
const CATCH_WINDOW := 1.0  # seconds after the bite during which reeling in lands the fish

var state := State.IDLE
var cell := Vector2i.ZERO  # the water cell the float is on
var wait_left := 0.0  # seconds until the bite
var _window_left := 0.0
var _rng := RandomNumberGenerator.new()


## The species that bite in this water region (WorldGen.Region) by day or by night.
static func species(region: int, is_day: bool) -> Array[String]:
	var wrong_light := Items.Light.NIGHT if is_day else Items.Light.DAY
	var out: Array[String] = []
	for id: String in Items.FISH:
		if Items.FISH[id].region == region and Items.FISH[id].light != wrong_light:
			out.append(id)
	return out


func seed_rng(value: int) -> void:
	_rng.seed = value


func is_active() -> bool:
	return state != State.IDLE


func has_bite() -> bool:
	return state == State.BITE


func cast(water_cell: Vector2i) -> void:
	cell = water_cell
	state = State.WAITING
	wait_left = _rng.randf_range(BITE_MIN, BITE_MAX)
	splashed.emit(cell)


func stop() -> void:
	state = State.IDLE


func tick(delta: float) -> void:
	match state:
		State.WAITING:
			wait_left -= delta
			if wait_left <= 0.0:
				state = State.BITE
				_window_left = CATCH_WINDOW
				bit.emit(cell)
		State.BITE:
			_window_left -= delta
			if _window_left < 0.0:
				cast(cell)


## Pulls the line in. During a bite this returns the caught item and ends the cast; too early it
## casts again and returns "".
func reel(region: int, is_day: bool) -> String:
	if state != State.BITE:
		if state == State.WAITING:
			cast(cell)
		return ""
	stop()
	return _pick(species(region, is_day))


## A weighted choice among `ids`, or "" when nothing lives there.
func _pick(ids: Array[String]) -> String:
	var total := 0
	for id in ids:
		total += Items.FISH[id].weight
	if total == 0:
		return ""
	var roll := _rng.randi_range(1, total)
	for id in ids:
		roll -= Items.FISH[id].weight
		if roll <= 0:
			return Items.FISH[id].item
	return ""
