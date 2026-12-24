class_name Fishing
extends RefCounted
## One player's fishing line: charge and cast, wait for a seeded bite, reel in during a short window. A missed
## bite lets the fish escape. Which species can be caught comes from Items.FISH. Pure state, no nodes.

signal splashed(cell: Vector2i)  # the float hit the water (sound and splash hook)
signal bit(cell: Vector2i)  # a fish took the float

enum State { IDLE, CHARGING, WAITING, BITE }

const ROD := "fishing_rod"
const BITE_MIN := 2.0  # seconds from cast to bite, shortest and longest
const BITE_MAX := 8.0
const CATCH_WINDOW := 1.0  # seconds after the bite during which reeling in lands the fish
const CHARGE_SECONDS := 1.2  # holding the fish key this long fills the cast power bar
const MAX_CAST_CELLS := 5  # cells out from the shore a full bar reaches
const DAWN_FROM := 5.0  # hours of the day between which dawn fish bite
const DAWN_TO := 8.0
const DEEP_BONUS := 0.5  # extra pick weight, per cell past the first, of the species rarer than common

var state := State.IDLE
var cell := Vector2i.ZERO  # the water cell the float is on
var wait_left := 0.0  # seconds until the bite
var charge := 0.0  # 0..1, how full the cast power bar is
var depth := 1  # cells out from the shore the float landed
var catch_cm := 0  # length of the last fish landed
var _window_left := 0.0
var _rng := RandomNumberGenerator.new()


## The windows (Items.Bite) open at an hour of the day (0..24), in the dark or not, in the rain or not.
static func open_windows(hour: float, dark: bool, raining: bool) -> Array[int]:
	var out: Array[int] = [Items.Bite.ANY]
	if hour >= DAWN_FROM and hour < DAWN_TO:
		out.append(Items.Bite.DAWN)
	if dark:
		out.append(Items.Bite.NIGHT)
	if raining:
		out.append(Items.Bite.RAIN)
	return out


static func windows_now() -> Array[int]:
	return open_windows(GameClock.time_of_day() * 24.0, GameClock.daylight() <= Player.DAY_LIGHT_MIN, "rain" in Weather.active_now())


## The species that bite in this water region (WorldGen.Region) while `windows` are open.
static func species(region: int, windows: Array[int]) -> Array[String]:
	var out: Array[String] = []
	for id: String in Items.FISH:
		if Items.FISH[id].region == region and int(Items.FISH[id].bite) in windows:
			out.append(id)
	return out


## When `id` bites, for the colony log and the catch card, e.g. "at dawn (05:00 to 08:00)".
static func window_text(id: String) -> String:
	match int(Items.FISH[id].bite):
		Items.Bite.DAWN:
			return "at dawn (%02d:00 to %02d:00)" % [DAWN_FROM, DAWN_TO]
		Items.Bite.NIGHT:
			return "at night"
		Items.Bite.RAIN:
			return "in the rain"
	return "at any time"


## Does `id` bite only part of the time?
static func is_choosy(id: String) -> bool:
	return Items.FISH[id].bite != Items.Bite.ANY


## How many cells out a cast lands, counting `first` (the water at the player's feet) as 1. The distance is
## proportional to `power` (0..1) and stops short of the first cell along `step` that `is_open_water` rejects.
static func cast_reach(first: Vector2i, step: Vector2i, power: float, is_open_water: Callable) -> int:
	var wanted := clampi(roundi(power * MAX_CAST_CELLS), 1, MAX_CAST_CELLS)
	var reach := 1
	while reach < wanted and is_open_water.call(first + step * reach):
		reach += 1
	return reach


func seed_rng(value: int) -> void:
	_rng.seed = value


## True while the line is out (not while the cast is still charging).
func is_active() -> bool:
	return state == State.WAITING or state == State.BITE


func is_charging() -> bool:
	return state == State.CHARGING


func has_bite() -> bool:
	return state == State.BITE


## The share of the reel window still left, 1 at the bite and 0 when the fish escapes.
func window_ratio() -> float:
	return clampf(_window_left / CATCH_WINDOW, 0.0, 1.0)


func start_charge() -> void:
	state = State.CHARGING
	charge = 0.0


func cast(water_cell: Vector2i, cells_out := 1) -> void:
	cell = water_cell
	depth = cells_out
	state = State.WAITING
	wait_left = _rng.randf_range(BITE_MIN, BITE_MAX)
	splashed.emit(cell)


func stop() -> void:
	state = State.IDLE


func tick(delta: float) -> void:
	match state:
		State.CHARGING:
			charge = minf(charge + delta / CHARGE_SECONDS, 1.0)
		State.WAITING:
			wait_left -= delta
			if wait_left <= 0.0:
				state = State.BITE
				_window_left = CATCH_WINDOW
				bit.emit(cell)
		State.BITE:
			_window_left -= delta
			if _window_left < 0.0:
				stop()


## Pulls the line in. During a bite this returns the caught item, sets `catch_cm` and ends the cast; too
## early it casts again and returns "".
func reel(region: int, windows: Array[int]) -> String:
	if state != State.BITE:
		if state == State.WAITING:
			cast(cell, depth)
		return ""
	stop()
	var item := _pick(species(region, windows))
	if item != "":
		var cm: Vector2i = Items.FISH[item].cm
		catch_cm = _rng.randi_range(cm.x, cm.y)
	return item


## A species' pick weight at the float: deeper water favours the ones rarer than common.
func _weight(id: String) -> int:
	var base: int = Items.FISH[id].weight
	if base >= Items.FISH_COMMON:
		return base
	return roundi(base * (1.0 + DEEP_BONUS * (depth - 1)))


## A weighted choice among `ids`, or "" when nothing lives there.
func _pick(ids: Array[String]) -> String:
	var total := 0
	for id in ids:
		total += _weight(id)
	if total == 0:
		return ""
	var roll := _rng.randi_range(1, total)
	for id in ids:
		roll -= _weight(id)
		if roll <= 0:
			return Items.FISH[id].item
	return ""
