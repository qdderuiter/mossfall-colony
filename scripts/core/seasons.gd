class_name Seasons
extends RefCounted
## The planet's year: four seasons of `DAYS_PER_SEASON` game days (blossom, lush, amber, frost), repeating.
## The current season is a pure function of the day number, so a save stores nothing for it and an older save
## simply lands in the right season for its day. Turning `GameSettings.seasons` off removes every effect:
## the `*_now` helpers return the lush look (no tint) and neutral multipliers.
## Row: id, name, tint (colour multiplier on terrain; lush is white, the look the game had before seasons),
## solar (multiplier on solar output), grow (multiplier on garden crops), weights ({weather event id: weight},
## 1.0 when missing; how likely an event is to be the one picked for a cycle window, see `Weather.is_on_day`).
## Blossom comes first and is only a mild look: a faint pink tint and rainier weather, no solar or growth change.

static var DAYS_PER_SEASON: int:
	get:
		return Tuning.count("days_per_season")
const BLEND_HOURS := 24.0  # the tint eases from the old season's to the new one's over the new season's first day
const HOURS_PER_DAY := 24.0

const SEASONS := [
	{"id": "blossom", "name": "Blossom", "tint": Color(1.0, 0.95, 0.98), "solar": 1.0, "grow": 1.0,
		"weights": {"rain": 1.5, "fog": 1.0}},
	{"id": "lush", "name": "Lush", "tint": Color.WHITE, "solar": 1.1, "grow": 1.25,
		"weights": {"jungle_bloom": 2.0, "clear_spell": 1.5, "dust_storm": 0.5}},
	{"id": "amber", "name": "Amber", "tint": Color(1.08, 0.96, 0.82), "solar": 0.95, "grow": 1.0,
		"weights": {"dust_storm": 1.5, "fog": 1.5, "rain": 0.5}},
	{"id": "frost", "name": "Frost", "tint": Color(0.86, 0.95, 1.1), "solar": 0.8, "grow": 0.5,
		"weights": {"aurora": 2.0, "fog": 2.0, "dust_storm": 0.5, "rain": 0.5, "jungle_bloom": 0.25}},
]


## Index into `SEASONS` of game day `day` (1-based); the year repeats forever.
static func index_at(day: int) -> int:
	return posmod((maxi(day, 1) - 1) / DAYS_PER_SEASON, SEASONS.size())


## The `SEASONS` row of day `day`.
static func season_at(day: int) -> Dictionary:
	return SEASONS[index_at(day)]


static func id_at(day: int) -> String:
	return str(season_at(day).id)


## 1-based day within its season (1..DAYS_PER_SEASON).
static func day_in_season(day: int) -> int:
	return (maxi(day, 1) - 1) % DAYS_PER_SEASON + 1


## True on the day a season begins (day 1, 9, 17 ...).
static func is_first_day(day: int) -> bool:
	return day >= 1 and day_in_season(day) == 1


static func solar_mult(day: int) -> float:
	return float(season_at(day).solar)


static func grow_mult(day: int) -> float:
	return float(season_at(day).grow)


## Weight of weather event `event_id` on day `day` (1.0 when the season does not name it).
static func event_weight(event_id: String, day: int) -> float:
	var weights: Dictionary = season_at(day).weights
	return float(weights.get(event_id, 1.0))


## How far the tint has eased from the previous season's to the current one's at absolute game hour `hours`:
## 0 at the start of a season, 1 once `BLEND_HOURS` have passed (always 1 in the first season, which has no previous one).
static func blend_at(hours: float) -> float:
	var day := int(floorf(hours / HOURS_PER_DAY)) + 1
	if day <= DAYS_PER_SEASON:
		return 1.0
	var season_start := float(day - day_in_season(day)) * HOURS_PER_DAY  # hours at the start of this season
	return smoothstep(0.0, 1.0, clampf((hours - season_start) / BLEND_HOURS, 0.0, 1.0))


## Terrain tint at absolute game hour `hours`: the season's colour, eased in from the previous season's by `blend_at`.
static func tint_at(hours: float) -> Color:
	var day := int(floorf(hours / HOURS_PER_DAY)) + 1
	var current: Color = season_at(day).tint
	var previous: Color = SEASONS[posmod(index_at(day) - 1, SEASONS.size())].tint
	return previous.lerp(current, blend_at(hours))


## Text for the HUD chip, e.g. "Lush 3/8".
static func chip_text(day: int) -> String:
	return "%s %d/%d" % [season_at(day).name, day_in_season(day), DAYS_PER_SEASON]


# --- Now (this clock, this setting) ------------------------------------------------

static func enabled() -> bool:
	return GameSettings.seasons


static func solar_mult_now() -> float:
	return solar_mult(GameClock.day_number()) if enabled() else 1.0


static func grow_mult_now() -> float:
	return grow_mult(GameClock.day_number()) if enabled() else 1.0


static func tint_now() -> Color:
	return tint_at(GameClock.absolute_hours()) if enabled() else Color.WHITE


## The chip text for today, "" when seasons are off.
static func chip_now() -> String:
	return chip_text(GameClock.day_number()) if enabled() else ""
