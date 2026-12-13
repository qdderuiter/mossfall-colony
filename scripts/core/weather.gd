class_name Weather
extends RefCounted
## Planet weather and sky events: rows in `EVENTS`, no state. Which day an event falls on is a pure function
## of the world seed, so a save only needs the seed (and the small `seen` tally the world keeps).
## Every `cycle` days one day is picked per event at random, never before `first_day`, so a storm is never
## more than 2 * cycle - 1 days away. Hours are absolute game hours: 0 is the first midnight, day N starts at
## hour (N - 1) * 24 (see `GameClock.absolute_hours`). Nothing here hurts anything: machines just slow down.
## Row: name, first_day, cycle (days), start (hour of day), hours (duration), warn (hours of warning, 0 = none),
## solar (multiplier on solar output), trickle (battery charge per game second as a share of capacity),
## haze (tint colour) and haze_strength (0..1 at full effect), good (a positive event), note (HUD line).

const EVENTS := {
	"dust_storm": {"name": "Dust storm", "first_day": 3, "cycle": 4, "start": 6.0, "hours": 13.0, "warn": 12.0,
		"solar": 0.3, "trickle": 0.0, "haze": Color(0.78, 0.46, 0.22), "haze_strength": 0.75, "good": false,
		"note": "solar down 70%"},
	"aurora": {"name": "Aurora night", "first_day": 2, "cycle": 5, "start": 21.0, "hours": 8.0, "warn": 0.0,
		"solar": 1.0, "trickle": 0.0025, "haze": Color(0.45, 0.95, 0.75), "haze_strength": 0.0, "good": true,
		"note": "batteries charge from the sky"},
}

const RAMP_HOURS := 1.0  # an event fades in and out over this long
const HOURS_PER_DAY := 24.0

## The world seed, set when a world is built (World.build); the `_now` helpers read it and the game clock.
static var world_seed := 0


# --- Schedule -------------------------------------------------------------------

## True when event `id` falls on day `day` (1-based) of a world with this seed.
static func is_on_day(seed_value: int, id: String, day: int) -> bool:
	var e: Dictionary = EVENTS[id]
	var first: int = e.first_day
	if day < first:
		return false
	var cycle: int = e.cycle
	var window := (day - first) / cycle
	var pick := _mix(seed_value, id, window) % cycle
	return day == first + window * cycle + pick


## Hours into the run the event of day `day` starts at (the event must be on that day).
static func start_hour(id: String, day: int) -> float:
	return (day - 1) * HOURS_PER_DAY + float(EVENTS[id].start)


## First day (1-based) on which event `id` happens, searching up to `limit` days.
static func first_day_of(seed_value: int, id: String, limit := 40) -> int:
	for day in range(1, limit + 1):
		if is_on_day(seed_value, id, day):
			return day
	return 0


## Strength 0..1 of event `id` at absolute hour `hours`: fades in and out over RAMP_HOURS.
static func intensity(seed_value: int, id: String, hours: float) -> float:
	var e: Dictionary = EVENTS[id]
	var today := int(floorf(hours / HOURS_PER_DAY)) + 1
	for day in [today, today - 1]:  # an event that began yesterday may run past midnight
		if day < 1 or not is_on_day(seed_value, id, day):
			continue
		var begin := start_hour(id, day)
		var end: float = begin + float(e.hours)
		if hours >= begin and hours <= end:
			return clampf(minf(hours - begin, end - hours) / RAMP_HOURS, 0.0, 1.0)
	return 0.0


## Ids of the events that are on at absolute hour `hours`.
static func active_ids(seed_value: int, hours: float) -> Array[String]:
	var out: Array[String] = []
	for id: String in EVENTS:
		if intensity(seed_value, id, hours) > 0.0:
			out.append(id)
	return out


## The next event that has a warning and starts within its warning time: {id, in_hours}, or {}.
static func warning(seed_value: int, hours: float) -> Dictionary:
	var today := int(floorf(hours / HOURS_PER_DAY)) + 1
	for id: String in EVENTS:
		var warn: float = EVENTS[id].warn
		if warn <= 0.0:
			continue
		for day in [today, today + 1]:
			if not is_on_day(seed_value, id, day):
				continue
			var ahead := start_hour(id, day) - hours
			if ahead > 0.0 and ahead <= warn:
				return {"id": id, "in_hours": ahead}
	return {}


# --- Effects --------------------------------------------------------------------

## Multiplier on solar output (1 = clear sky).
static func solar_mult(seed_value: int, hours: float) -> float:
	var m := 1.0
	for id: String in EVENTS:
		var s := intensity(seed_value, id, hours)
		if s > 0.0:
			m *= lerpf(1.0, float(EVENTS[id].solar), s)
	return m


## Battery charge per game second as a share of total capacity (the aurora trickle).
static func trickle(seed_value: int, hours: float) -> float:
	var t := 0.0
	for id: String in EVENTS:
		t += float(EVENTS[id].trickle) * intensity(seed_value, id, hours)
	return t


## Sky tint {color, strength}: the strongest haze among the active events (strength 0 = clear).
static func haze(seed_value: int, hours: float) -> Dictionary:
	var best := {"color": Color.WHITE, "strength": 0.0}
	for id: String in EVENTS:
		var s := intensity(seed_value, id, hours) * float(EVENTS[id].haze_strength)
		if s > float(best.strength):
			best = {"color": EVENTS[id].haze, "strength": s}
	return best


## The HUD line for this moment ("" when the sky is calm): a warning ahead of an event, or what is on now.
static func status_text(seed_value: int, hours: float) -> String:
	for id in active_ids(seed_value, hours):
		var e: Dictionary = EVENTS[id]
		var end := fposmod(_event_start(seed_value, id, hours) + float(e.hours), HOURS_PER_DAY)
		return "%s until %02d:%02d: %s" % [e.name, int(end), int((end - floorf(end)) * 60.0), e.note]
	var w := warning(seed_value, hours)
	if not w.is_empty():
		var e: Dictionary = EVENTS[w.id]
		return "%s in %d h: %s. Charge your batteries!" % [e.name, int(ceilf(float(w.in_hours))), e.note]
	return ""


## Start hour of the run of event `id` that contains `hours` (the event must be on).
static func _event_start(seed_value: int, id: String, hours: float) -> float:
	var today := int(floorf(hours / HOURS_PER_DAY)) + 1
	for day in [today, today - 1]:
		if day >= 1 and is_on_day(seed_value, id, day):
			var begin := start_hour(id, day)
			if hours >= begin and hours <= begin + float(EVENTS[id].hours):
				return begin
	return 0.0


# --- Now (this world, this clock) ------------------------------------------------

static func solar_mult_now() -> float:
	return solar_mult(world_seed, GameClock.absolute_hours())


static func trickle_now() -> float:
	return trickle(world_seed, GameClock.absolute_hours())


static func haze_now() -> Dictionary:
	return haze(world_seed, GameClock.absolute_hours())


static func status_now() -> String:
	return status_text(world_seed, GameClock.absolute_hours())


static func active_now() -> Array[String]:
	return active_ids(world_seed, GameClock.absolute_hours())


## Small integer hash of seed, event id and window number (stable across runs and platforms).
static func _mix(seed_value: int, id: String, window: int) -> int:
	var h := seed_value * 73856093 + window * 19349663 + id.hash() % 1000003 * 83492791
	h = (h ^ (h >> 13)) * 1274126177
	return absi(h ^ (h >> 16))
