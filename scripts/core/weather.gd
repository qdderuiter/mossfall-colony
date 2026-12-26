class_name Weather
extends RefCounted
## Planet weather and sky events: rows in `EVENTS`. Which day an event falls on is a pure function of the world
## seed, except for an event the story calls (`called`): that one waits, and falls on random days only after it.
## A save needs the seed, `called` and the small `seen` tally the world keeps.
## Every `cycle` days one day is picked per event at random, never before `first_day`, so a storm is never
## more than 2 * cycle - 1 days away. The rules' storm frequency shortens or stretches the dust storm's cycle.
## Hours are absolute game hours: 0 is the first midnight, day N starts at
## hour (N - 1) * 24 (see `GameClock.absolute_hours`). Nothing here hurts anything: machines just slow down.
## Row: name, first_day, cycle (days), start (hour of day), hours (duration), warn (hours of warning, 0 = none),
## solar (multiplier on solar output), trickle (battery charge per game second as a share of capacity),
## haze (tint colour) and haze_strength (0..1 at full effect), good (a positive event), note (HUD line),
## tip (what the warning adds), grow (optional multiplier on grow domes, default 1), water (optional units of water
## per game hour that reach shore pump tanks and machines that run on water, default 0), ramp (optional hours the
## event takes to fade in and out, default RAMP_HOURS), rare (optional; wins the day's forecast icon), icon
## (optional dialog glyph).

const EVENTS := {
	"dust_storm": {"name": "Dust storm", "first_day": 3, "cycle": 4, "start": 6.0, "hours": 13.0, "warn": 12.0,
		"solar": 0.3, "trickle": 0.0, "haze": Color(0.78, 0.46, 0.22), "haze_strength": 0.75, "good": false,
		"note": "solar down 70%", "tip": "Charge your batteries!"},
	"aurora": {"name": "Aurora night", "first_day": 2, "cycle": 5, "start": 21.0, "hours": 8.0, "warn": 0.0,
		"solar": 1.0, "trickle": 0.0025, "haze": Color(0.45, 0.95, 0.75), "haze_strength": 0.0, "good": true,
		"note": "batteries charge from the sky", "tip": ""},
	# A few hours after dusk: a rare deposit (World.spawn_meteor) and star shards (`SkyEvents`) land near the base. Harmless.
	"meteor_shower": {"name": "Meteor shower", "first_day": 4, "cycle": 8, "start": 22.0, "hours": 3.0, "warn": 6.0,
		"solar": 1.0, "trickle": 0.0, "haze": Color(0.95, 0.8, 0.6), "haze_strength": 0.0, "good": true,
		"note": "a rare deposit and star shards land near the base", "tip": "Gather them before they fade."},
	# From orbit, by parachute: a crate with a gift (see `SkyEvents`). It is gone again when the event ends.
	"supply_drop": {"name": "Supply drop", "first_day": 3, "cycle": 4, "start": 10.0, "hours": 8.0, "warn": 3.0,
		"solar": 1.0, "trickle": 0.0, "haze": Color.WHITE, "haze_strength": 0.0, "good": true,
		"note": "a crate lands away from the base", "tip": "Follow the map marker and open it before 18:00.", "icon": "▼"},
	# Two days of lush growth: grow domes run faster.
	"jungle_bloom": {"name": "Jungle bloom", "first_day": 5, "cycle": 8, "start": 6.0, "hours": 48.0, "warn": 12.0,
		"solar": 1.0, "trickle": 0.0, "haze": Color(0.55, 0.9, 0.5), "haze_strength": 0.0, "good": true,
		"note": "grow domes grow 50% faster", "tip": "Keep your grow domes watered.", "grow": 1.5},
	# Soft daytime rain: dimmer solar, lusher crops, and tanks slowly fill.
	"rain": {"name": "Rain", "first_day": 2, "cycle": 3, "start": 10.0, "hours": 8.0, "warn": 6.0,
		"solar": 0.6, "trickle": 0.0, "haze": Color(0.55, 0.64, 0.76), "haze_strength": 0.3, "good": true,
		"note": "water tanks refill, crops grow 25% faster", "tip": "Solar will dip.", "grow": 1.25, "water": 1},
	# From first light: looks only (WeatherFx hides the far map, lamps glow).
	"fog": {"name": "Morning fog", "first_day": 2, "cycle": 4, "start": 5.0, "hours": 6.0, "warn": 0.0,
		"solar": 1.0, "trickle": 0.0, "haze": Color.WHITE, "haze_strength": 0.5, "good": false,
		"note": "hard to see far", "tip": ""},
	"clear_spell": {"name": "Clear spell", "first_day": 2, "cycle": 5, "start": 8.0, "hours": 9.0, "warn": 0.0,
		"solar": 1.15, "trickle": 0.0, "haze": Color(1.0, 0.95, 0.8), "haze_strength": 0.0, "good": true,
		"note": "solar up 15%", "tip": ""},
	# Rare sky events (#254, see `SkyEvents`). Comet: a lit night, and 3 crystals land near the base.
	"comet": {"name": "Comet night", "first_day": 6, "cycle": 20, "start": 21.0, "hours": 8.0, "warn": 12.0,
		"solar": 1.0, "trickle": 0.0, "haze": Color.WHITE, "haze_strength": 0.0, "good": true,
		"note": "a comet drops crystals near the base", "tip": "Look around the crash pod.", "rare": true, "icon": "☄"},
	# A short gentle dimming around midday; the quick ramp keeps solar at its full cut for most of it.
	"eclipse": {"name": "Eclipse", "first_day": 9, "cycle": 30, "start": 11.0, "hours": 2.0, "warn": 12.0,
		"solar": 0.4, "trickle": 0.0, "haze": Color.WHITE, "haze_strength": 0.0, "good": true,
		"note": "solar down 60% for 2 hours", "tip": "Charge your batteries!", "ramp": 0.25, "rare": true, "icon": "◐"},
	# A meteor shower's harmless cousin: nothing lands, the sky just fills with shooting stars.
	"star_rain": {"name": "Star rain", "first_day": 7, "cycle": 12, "start": 22.0, "hours": 4.0, "warn": 6.0,
		"solar": 1.0, "trickle": 0.0, "haze": Color.WHITE, "haze_strength": 0.0, "good": true,
		"note": "shooting stars everywhere", "tip": "Make a wish.", "rare": true, "icon": "★"},
}

# What a dust storm's or eclipse's row says instead when the rules turn weather damage off (Creative).
const HARMLESS_STORM := {"solar": 1.0, "note": "no slowdown here", "tip": ""}
const RAMP_HOURS := 1.0  # an event fades in and out over this long, unless its row has a `ramp`
const HOURS_PER_DAY := 24.0
const MID_HOUR := 0.5  # game hours into an hour where `water_between` asks whether it rained
const SEASON_PICK_STEPS := 10000  # resolution of the seasonal weighted pick
const WIND_LEVELS := 1000  # distinct wind values an hour can take before they are scaled to 0..1
const SEARCH_DAYS := 40  # how far ahead a skip looks; at normal storm frequency most events come round in time
const FREQUENCY_STEPS := 10  # storm frequency is counted in tenths, the step of its slider: 1.5x is 15
const UNCALLED := -1.0  # in `called`: this event stays away until the story calls it

const CALL_AGAIN_HOURS := 3.0 * HOURS_PER_DAY  # a storm that did not count is followed by another within this time

## The world seed, set when a world is built (World.build); the `_now` helpers read it and the game clock.
static var world_seed := 0

static var new_run_calls := {"dust_storm": UNCALLED}  # `called` at the start of a run
## Event id -> absolute hour the story called it for, or UNCALLED. An event that is not in here only follows the seed.
## Saved, and sent to co-op clients. Assign a new Dictionary to change it, so that remembered answers are dropped.
static var called := {}:
	set(value):
		called = value
		_strengths_hours = NAN

# The schedule only depends on the seed and the seasons setting, but every frame asks for it dozens of times.
static var _picks := {}  # event id -> {cycle window: day offset}, for the three values below
static var _picks_seed := 0
static var _picks_seasons := false
static var _picks_storm_rate := 0
static var _strengths := {}  # what `_strengths_at` last returned, for the four values below
static var _strengths_seed := 0
static var _strengths_seasons := false
static var _strengths_storm_rate := 0
static var _strengths_hours := NAN  # equals nothing, so the first question is always worked out


# --- Schedule -------------------------------------------------------------------

## False when the rules turn weather damage off: a storm still blows and an eclipse still darkens, but neither
## slows anything down.
static func storm_slows() -> bool:
	return GameRules.has_weather_damage(GameSession.rules)


## The `EVENTS` row of `id` as this run feels it.
static func row_of(id: String) -> Dictionary:
	if (id == "dust_storm" or id == "eclipse") and not storm_slows():
		return EVENTS[id].merged(HARMLESS_STORM, true)
	return EVENTS[id]


## Whether the story calls events in this run: not in Creative and not without storms.
static func has_calls() -> bool:
	return not GameRules.is_creative(GameSession.rules) and _storm_rate() > 0


## True while event `id` stays away because the story has not called it yet.
static func is_uncalled(id: String) -> bool:
	return has_calls() and float(called.get(id, 0.0)) == UNCALLED


## Calls event `id` for the first time its row's start hour comes round with the full warning still ahead.
static func call_event(id: String, now: float) -> void:
	var start: float = EVENTS[id].start
	var days := ceilf((now + float(EVENTS[id].warn) - start) / HOURS_PER_DAY)
	called = called.merged({id: days * HOURS_PER_DAY + start}, true)


## Calls event `id` after one that did not count: the seed's next one when it is near enough, so that a forecast the
## player has seen stays true, else the first one that leaves the full warning.
static func call_again(id: String, now: float) -> void:
	var next := next_start(world_seed, id, now)
	if next < 0.0 or next - now > CALL_AGAIN_HOURS:
		call_event(id, now)
	else:
		called = called.merged({id: next}, true)


## The absolute hour event `id` next starts, from `from` on; -1 if none is near.
static func next_start(seed_value: int, id: String, from: float) -> float:
	var today := _day_of(from)
	for day in range(today, today + SEARCH_DAYS):
		if is_on_day(seed_value, id, day) and start_hour(id, day) >= from:
			return start_hour(id, day)
	return -1.0


## Hours until the event `id` that the story called starts; 0 when it is not called or has started.
static func hours_to_called(id: String, now: float) -> float:
	return maxf(0.0, float(called.get(id, UNCALLED)) - now) if has_calls() else 0.0


## False while event `id` waits to be called, or is called and its warning has not begun.
static func is_announced(id: String, now: float) -> bool:
	return not is_uncalled(id) and hours_to_called(id, now) <= float(EVENTS[id].warn)


## The day (1-based) that holds absolute hour `hours`.
static func _day_of(hours: float) -> int:
	return int(floorf(hours / HOURS_PER_DAY)) + 1


## True when event `id` falls on day `day` (1-based) of a world with this seed.
static func is_on_day(seed_value: int, id: String, day: int) -> bool:
	if called.has(id) and has_calls():
		if is_uncalled(id):
			return false
		var first_day := _day_of(called[id])
		if day <= first_day:
			return day == first_day
	return _is_picked(seed_value, id, day)


## True when the seed puts event `id` on day `day`.
static func _is_picked(seed_value: int, id: String, day: int) -> bool:
	var e: Dictionary = EVENTS[id]
	var first: int = e.first_day
	var rate := _storm_rate() if id == "dust_storm" else FREQUENCY_STEPS
	if day < first or rate == 0:
		return false
	# A window averages cycle / frequency days, in whole numbers: 4 days at 1.5x gives windows of 3, 3 and 2.
	var period: int = int(e.cycle) * FREQUENCY_STEPS  # window length in 1/rate days
	var window := (day - first) * rate / period
	var window_start := first + _ceil_div(window * period, rate)
	var length := first + _ceil_div((window + 1) * period, rate) - window_start
	return day == window_start + _offset_of(seed_value, id, window, window_start, length)


## The rules' storm frequency in tenths, 0 for no dust storms.
static func _storm_rate() -> int:
	return roundi(float(GameSession.rules.get("storm_frequency", 1.0)) * FREQUENCY_STEPS)


static func _ceil_div(value: int, by: int) -> int:
	return (value + by - 1) / by


## `_pick_offset`, worked out once per window.
static func _offset_of(seed_value: int, id: String, window: int, window_start: int, cycle: int) -> int:
	if seed_value != _picks_seed or GameSettings.seasons != _picks_seasons or _storm_rate() != _picks_storm_rate:
		_picks.clear()
		_picks_storm_rate = _storm_rate()
		_picks_seed = seed_value
		_picks_seasons = GameSettings.seasons
	var picks: Dictionary = _picks.get_or_add(id, {})
	if not picks.has(window):
		picks[window] = _pick_offset(seed_value, id, window, window_start, cycle)
	return picks[window]


## Which day of a cycle window (0-based offset from `window_start`) event `id` falls on. Every window still holds
## exactly one day, so the gap limits hold; with seasons on, days whose season favours the event are likelier.
## The pick reads the setting, so flipping it (or loading a save from before seasons, which defaults to on) can move
## the event of a window that is already running: a player-facing shift, not a save-format change.
static func _pick_offset(seed_value: int, id: String, window: int, window_start: int, cycle: int) -> int:
	var raw := _mix(seed_value, id, window)
	if not GameSettings.seasons:
		return raw % cycle
	var weights: Array[float] = []
	var total := 0.0
	var even := true
	for offset in cycle:
		var weight := Seasons.event_weight(id, window_start + offset)
		weights.append(weight)
		total += weight
		even = even and is_equal_approx(weight, weights[0])
	if even:  # one season for the whole window: the plain pick, so such windows match the unseasoned schedule
		return raw % cycle
	var target := float(raw % SEASON_PICK_STEPS) / float(SEASON_PICK_STEPS) * total
	var running := 0.0
	for offset in cycle:
		running += weights[offset]
		if target < running:
			return offset
	return cycle - 1


## Hours into the run the event of day `day` starts at (the event must be on that day).
static func start_hour(id: String, day: int) -> float:
	if called.has(id) and has_calls() and _day_of(called[id]) == day:
		return called[id]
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
	for day in range(today, today - _reach_days(id) - 1, -1):  # an event that began earlier may run past midnight
		if day < 1 or not is_on_day(seed_value, id, day):
			continue
		var begin := start_hour(id, day)
		var end: float = begin + float(e.hours)
		if hours >= begin and hours <= end:
			return clampf(minf(hours - begin, end - hours) / float(e.get("ramp", RAMP_HOURS)), 0.0, 1.0)
	return 0.0


## {event id: strength} of the events that are on at absolute hour `hours`, in `EVENTS` order. Do not change the
## result: the many callers that ask about the same moment share it.
static func _strengths_at(seed_value: int, hours: float) -> Dictionary:
	if hours == _strengths_hours and seed_value == _strengths_seed and GameSettings.seasons == _strengths_seasons \
			and _storm_rate() == _strengths_storm_rate:
		return _strengths
	var out := {}
	for id: String in EVENTS:
		var s := intensity(seed_value, id, hours)
		if s > 0.0:
			out[id] = s
	_strengths = out
	_strengths_hours = hours
	_strengths_seed = seed_value
	_strengths_seasons = GameSettings.seasons
	_strengths_storm_rate = _storm_rate()
	return out


## The first absolute hour from `from` on at which event `id` is at full strength, -1 if none is near.
static func next_full_hour(seed_value: int, id: String, from: float) -> float:
	if intensity(seed_value, id, from) >= 1.0:
		return from
	var today := int(floorf(from / HOURS_PER_DAY)) + 1
	for day in range(maxi(1, today - _reach_days(id)), today + SEARCH_DAYS):
		if is_on_day(seed_value, id, day) and start_hour(id, day) + RAMP_HOURS >= from:
			return start_hour(id, day) + RAMP_HOURS
	return -1.0


## The first absolute hour from `from` on with no event at all, then or half an hour later; -1 if none is near.
static func next_calm_hour(seed_value: int, from: float) -> float:
	var hours := from
	while hours < from + SEARCH_DAYS * HOURS_PER_DAY:
		# Half an hour on too: an event has no strength yet at the very moment it starts.
		if active_ids(seed_value, hours).is_empty() and active_ids(seed_value, hours + MID_HOUR).is_empty():
			return hours
		hours = floorf(hours) + 1.0
	return -1.0


## Ids of the events that are on at absolute hour `hours`.
static func active_ids(seed_value: int, hours: float) -> Array[String]:
	var out: Array[String] = []
	out.assign(_strengths_at(seed_value, hours).keys())
	return out


## The event to warn about: one that has a warning and starts within its warning time, a hard one (storm)
## before a good one, then the soonest. {id, in_hours}, or {}.
static func warning(seed_value: int, hours: float) -> Dictionary:
	var today := int(floorf(hours / HOURS_PER_DAY)) + 1
	var best := {}
	for id: String in EVENTS:
		var warn: float = EVENTS[id].warn
		if warn <= 0.0:
			continue
		for day in [today, today + 1]:
			if not is_on_day(seed_value, id, day):
				continue
			var ahead := start_hour(id, day) - hours
			if ahead <= 0.0 or ahead > warn:
				continue
			var better: bool = best.is_empty() or (not EVENTS[id].good and EVENTS[best.id].good) \
				or (EVENTS[id].good == EVENTS[best.id].good and ahead < float(best.in_hours))
			if better:
				best = {"id": id, "in_hours": ahead}
	return best


# --- Effects --------------------------------------------------------------------

## Multiplier on solar output (1 = clear sky).
static func solar_mult(seed_value: int, hours: float) -> float:
	var m := 1.0
	var strengths := _strengths_at(seed_value, hours)
	for id: String in strengths:
		m *= lerpf(1.0, float(row_of(id).solar), strengths[id])
	return m


## Multiplier on grow dome speed (1 = no bloom).
static func grow_mult(seed_value: int, hours: float) -> float:
	var m := 1.0
	var strengths := _strengths_at(seed_value, hours)
	for id: String in strengths:
		m *= lerpf(1.0, float(EVENTS[id].get("grow", 1.0)), strengths[id])
	return m


## Units of water the rain delivers for the whole game hours after `from_hour` up to `to_hour`. An hour counts
## when the event was on halfway through it, so an 8 h shower gives exactly 8 hours of water.
static func water_between(seed_value: int, from_hour: int, to_hour: int) -> int:
	var total := 0
	for hour in range(from_hour + 1, to_hour + 1):
		for id: String in EVENTS:
			if intensity(seed_value, id, hour - 1 + MID_HOUR) > 0.0:
				total += int(EVENTS[id].get("water", 0))
	return total


## Battery charge per game second as a share of total capacity (the aurora trickle).
static func trickle(seed_value: int, hours: float) -> float:
	var t := 0.0
	var strengths := _strengths_at(seed_value, hours)
	for id: String in strengths:
		t += float(EVENTS[id].trickle) * float(strengths[id])
	return t


## Wind strength 0..1 at absolute hour `hours`: one value per game hour, a function of the seed, eased between
## neighbouring hours so the wind drifts instead of jumping. Same seed and hour, same wind.
static func wind(seed_value: int, hours: float) -> float:
	var whole := floorf(hours)
	var t := hours - whole
	var eased := t * t * (3.0 - 2.0 * t)  # smoothstep: each hour is flat where its neighbour takes over
	return lerpf(_wind_at_hour(seed_value, int(whole)), _wind_at_hour(seed_value, int(whole) + 1), eased)


## The wind value of one whole hour: `_mix` is 0 or more, so the modulo gives one of WIND_LEVELS steps.
static func _wind_at_hour(seed_value: int, hour: int) -> float:
	return float(_mix(seed_value, "wind", hour) % WIND_LEVELS) / float(WIND_LEVELS - 1)


## Sky tint {color, strength}: the strongest haze among the active events (strength 0 = clear).
static func haze(seed_value: int, hours: float) -> Dictionary:
	var best := {"color": Color.WHITE, "strength": 0.0}
	var strengths := _strengths_at(seed_value, hours)
	for id: String in strengths:
		var s := float(strengths[id]) * float(EVENTS[id].haze_strength)
		if s > float(best.strength):
			best = {"color": EVENTS[id].haze, "strength": s}
	return best


## The HUD line for this moment ("" when the sky is calm): a warning ahead of an event, or what is on now.
static func status_text(seed_value: int, hours: float) -> String:
	for id in active_ids(seed_value, hours):
		var e := row_of(id)
		var end := fposmod(event_start(seed_value, id, hours) + float(e.hours), HOURS_PER_DAY)
		return "%s until %02d:%02d: %s" % [e.name, int(end), int((end - floorf(end)) * 60.0), e.note]
	var w := warning(seed_value, hours)
	if not w.is_empty():
		var e := row_of(w.id)
		return ("%s in %d h: %s. %s" % [e.name, int(ceilf(float(w.in_hours))), e.note, e.tip]).strip_edges()
	return ""


## Pure forecast for the next `n` days after `day` (day + 1 .. day + n) using `seed_value`.
## Each entry: {day, events: [{id, name, start, hours, solar, grow, water, good, note}], primary_id}.
static func forecast_for(seed_value: int, day: int, n := 3) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for offset in range(1, n + 1):
		var d := day + offset
		var events: Array[Dictionary] = []
		var primary_id := ""
		for id: String in EVENTS:
			if is_on_day(seed_value, id, d):
				var e := row_of(id)
				events.append({
					"id": id,
					"name": str(e.name),
					"start": fposmod(start_hour(id, d), HOURS_PER_DAY),
					"hours": float(e.hours),
					"solar": float(e.solar),
					"grow": float(e.get("grow", 1.0)),
					"water": int(e.get("water", 0)),
					"good": bool(e.good),
					"note": str(e.note),
				})
		if not events.is_empty():
			primary_id = _icon_event(events)
		out.append({"day": d, "events": events, "primary_id": primary_id})
	return out


## The event a forecast day shows: a rare one, else a hard one, else the first.
static func _icon_event(events: Array[Dictionary]) -> String:
	for ev in events:
		if EVENTS[ev.id].get("rare", false):
			return str(ev.id)
	for ev in events:
		if not bool(ev.good):
			return str(ev.id)
	return str(events[0].id)


## Next `n` days of weather using the current world seed.
static func forecast(day: int, n := 3) -> Array[Dictionary]:
	return forecast_for(world_seed, day, n)


## Hover card text for a forecast day entry, listing start hour and solar/grow effects from the data row.
static func forecast_tooltip(entry: Dictionary) -> String:
	var d := int(entry.get("day", 1))
	var events: Array = entry.get("events", [])
	if events.is_empty():
		return "Day %d: Clear sky (solar 100%%, grow 100%%)" % d
	var lines: Array[String] = ["Day %d:" % d]
	for ev in events:
		var h := int(ev.start)
		var m := int((float(ev.start) - float(h)) * 60.0)
		var solar_pct := roundi(float(ev.solar) * 100.0)
		var grow_pct := roundi(float(ev.grow) * 100.0)
		lines.append("%s at %02d:%02d — solar %d%%, grow %d%% (%s)" % [
			str(ev.name), h, m, solar_pct, grow_pct, str(ev.note)
		])
	return "\n".join(lines)


## How many days before today a run of event `id` that is still on can have begun.
static func _reach_days(id: String) -> int:
	return ceili(float(EVENTS[id].hours) / HOURS_PER_DAY)


## Start hour of the run of event `id` that contains `hours` (the event must be on).
static func event_start(seed_value: int, id: String, hours: float) -> float:
	var today := int(floorf(hours / HOURS_PER_DAY)) + 1
	for day in range(today, today - _reach_days(id) - 1, -1):
		if day >= 1 and is_on_day(seed_value, id, day):
			var begin := start_hour(id, day)
			if hours >= begin and hours <= begin + float(EVENTS[id].hours):
				return begin
	return 0.0


# --- Now (this world, this clock) ------------------------------------------------

static func solar_mult_now() -> float:
	return solar_mult(world_seed, GameClock.absolute_hours()) * Seasons.solar_mult_now()


static func trickle_now() -> float:
	return trickle(world_seed, GameClock.absolute_hours())


static func grow_mult_now() -> float:
	return grow_mult(world_seed, GameClock.absolute_hours())


static func haze_now() -> Dictionary:
	return haze(world_seed, GameClock.absolute_hours())


static func active_now() -> Array[String]:
	return active_ids(world_seed, GameClock.absolute_hours())


static func wind_now() -> float:
	return wind(world_seed, GameClock.absolute_hours())


## Dust storm strength 0..1 right now (wind turbines read it).
static func storm_now() -> float:
	return intensity_now("dust_storm")


## `storm_now` for whatever a storm holds back: 0 when storms slow nothing.
static func slowing_storm_now() -> float:
	return storm_now() if storm_slows() else 0.0


static func intensity_now(id: String) -> float:
	return _strengths_at(world_seed, GameClock.absolute_hours()).get(id, 0.0)


## Returns warning and start dialog entries active at `abs_hour` (#442).
static func dialog_events(seed_value: int, abs_hour: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var today := int(floor(abs_hour / HOURS_PER_DAY)) + 1
	for d in range(maxi(1, today - 1), today + 2):
		for id: String in EVENTS:
			if not is_on_day(seed_value, id, d):
				continue
			var s := start_hour(id, d)
			var warn_h := float(EVENTS[id].get("warn", 0.0))
			var dur_h := float(EVENTS[id].get("hours", 0.0))
			if abs_hour < s - warn_h or abs_hour >= s + dur_h:
				continue
			var row := row_of(id)
			var icon := "☀" if id == "clear_spell" else ("☁" if id == "fog" or id == "rain" else ("✦" if id == "meteor_shower" or id == "aurora" else ("❀" if id == "jungle_bloom" else "▲")))
			icon = str(row.get("icon", icon))
			var col := Color(0.96, 0.72, 0.24) if not bool(row.get("good", false)) else Color(0.42, 0.88, 0.82)
			var note_raw := str(row.note)
			var note := note_raw.left(1).to_upper() + note_raw.substr(1)
			if warn_h > 0.0 and abs_hour >= s - warn_h and abs_hour < s:
				var tip := str(row.get("tip", ""))
				out.append({
					"key": "%s:%d:warn" % [id, d],
					"id": id,
					"phase": "warn",
					"title": "%s approaching" % str(row.name),
					"body": "%s. %s" % [note, tip] if tip != "" else note + ".",
					"icon": icon,
					"color": col,
				})
			elif abs_hour >= s and abs_hour < s + dur_h:
				out.append({
					"key": "%s:%d:start" % [id, d],
					"id": id,
					"phase": "start",
					"title": str(row.name),
					"body": note + ".",
					"icon": icon,
					"color": col,
				})
	return out


## Small integer hash of seed, event id and window number (stable across runs and platforms).
static func _mix(seed_value: int, id: String, window: int) -> int:
	var h := seed_value * 73856093 + window * 19349663 + id.hash() % 1000003 * 83492791
	h = (h ^ (h >> 13)) * 1274126177
	return absi(h ^ (h >> 16))
