class_name GameRules
extends RefCounted
## Game rule presets and custom slider ranges chosen for a new run.
## Presets and limits are pure data so menus (#299), world generation, weather, and saves can share them.

const DEFAULT_PRESET: String = "standard"
const PRESET_ORDER: Array[String] = ["cozy", "standard", "challenge", "creative"]

const MAP_SIZES: Array[int] = [128, 192, 256, 512]
const MAP_SIZE_NAMES: Array[String] = ["Smallest", "Small", "Medium", "Large"]  # in MAP_SIZES order
const DEFAULT_MAP_SIZE: int = 256
const RESOURCE_RICHNESS_MIN: float = 0.5
const RESOURCE_RICHNESS_MAX: float = 2.0
const STORM_FREQUENCY_MIN: float = 0.0
const STORM_FREQUENCY_MAX: float = 2.0

## Guarded no-op until #163 (wildlife) lands; keeps the toggle stored and readable without spawning fauna.
const WILDLIFE_SUPPORTED: bool = false

## Documented presets: Cozy (rich resources, rare storms), Standard (default balance),
## Challenge (sparser resources, frequent storms), Creative (free building, no weather damage, goal rewards off).
const PRESETS: Dictionary = {
	"cozy": {
		"id": "cozy",
		"label": "Cozy",
		"description": "Rich resources and rare storms for relaxed building.",
		"map_size": DEFAULT_MAP_SIZE,
		"resource_richness": 1.5,
		"storm_frequency": 0.5,
		"wildlife": true,
		"creative": false,
		"free_building": false,
		"weather_damage": true,
		"goal_rewards": true,
	},
	"standard": {
		"id": "standard",
		"label": "Standard",
		"description": "Balanced resources and storm cadence.",
		"map_size": DEFAULT_MAP_SIZE,
		"resource_richness": 1.0,
		"storm_frequency": 1.0,
		"wildlife": true,
		"creative": false,
		"free_building": false,
		"weather_damage": true,
		"goal_rewards": true,
	},
	"challenge": {
		"id": "challenge",
		"label": "Challenge",
		"description": "Sparser resources and more frequent storms.",
		"map_size": DEFAULT_MAP_SIZE,
		"resource_richness": 0.7,
		"storm_frequency": 1.5,
		"wildlife": true,
		"creative": false,
		"free_building": false,
		"weather_damage": true,
		"goal_rewards": true,
	},
	"creative": {
		"id": "creative",
		"label": "Creative",
		"description": "Free building with no costs or weather damage. Goal rewards are off; the log stays visible.",
		"map_size": DEFAULT_MAP_SIZE,
		"resource_richness": 2.0,
		"storm_frequency": 0.0,
		"wildlife": false,
		"creative": true,
		"free_building": true,
		"weather_damage": false,
		"goal_rewards": false,
	},
}


## Ordered preset ids for menus and tests.
static func preset_ids() -> Array[String]:
	return PRESET_ORDER.duplicate()


## Returns a copy of the named preset dictionary, falling back to Standard if unknown.
static func preset(id: String) -> Dictionary:
	var key: String = id.strip_edges().to_lower()
	if PRESETS.has(key):
		var entry: Dictionary = PRESETS[key]
		return entry.duplicate(true)
	var fallback: Dictionary = PRESETS[DEFAULT_PRESET]
	return fallback.duplicate(true)


## What players call a map size, e.g. 512 is "Large".
static func map_size_name(size: int) -> String:
	return MAP_SIZE_NAMES[MAP_SIZES.find(clamp_map_size(size))]


## Snaps a requested map size to the nearest allowed size (see MAP_SIZES).
static func clamp_map_size(size: int) -> int:
	var best: int = MAP_SIZES[0]
	var best_dist: int = absi(size - best)
	for candidate: int in MAP_SIZES:
		var dist: int = absi(size - candidate)
		if dist < best_dist:
			best = candidate
			best_dist = dist
	return best


## Clamps resource richness to [RESOURCE_RICHNESS_MIN, RESOURCE_RICHNESS_MAX].
static func clamp_resource_richness(value: float) -> float:
	return clampf(value, RESOURCE_RICHNESS_MIN, RESOURCE_RICHNESS_MAX)


## Clamps storm frequency multiplier to [STORM_FREQUENCY_MIN, STORM_FREQUENCY_MAX].
static func clamp_storm_frequency(value: float) -> float:
	return clampf(value, STORM_FREQUENCY_MIN, STORM_FREQUENCY_MAX)


## Merges arbitrary rule values over the named preset (or Standard) and clamps sliders to valid ranges.
static func normalize(raw: Dictionary) -> Dictionary:
	var raw_id: String = str(raw.get("id", DEFAULT_PRESET))
	var out: Dictionary = preset(raw_id)
	if raw.has("map_size"):
		out["map_size"] = clamp_map_size(int(raw["map_size"]))
	if raw.has("resource_richness"):
		out["resource_richness"] = clamp_resource_richness(float(raw["resource_richness"]))
	if raw.has("storm_frequency"):
		out["storm_frequency"] = clamp_storm_frequency(float(raw["storm_frequency"]))
	if raw.has("wildlife"):
		out["wildlife"] = bool(raw["wildlife"])
	if raw.has("creative"):
		out["creative"] = bool(raw["creative"])
	if raw.has("free_building"):
		out["free_building"] = bool(raw["free_building"])
	if raw.has("weather_damage"):
		out["weather_damage"] = bool(raw["weather_damage"])
	if raw.has("goal_rewards"):
		out["goal_rewards"] = bool(raw["goal_rewards"])
	return out


## True when the rules use Creative mode.
static func is_creative(rules: Dictionary) -> bool:
	return bool(rules.get("creative", false))


## Multiplier applied to building costs (0.0 in Creative/free-building mode, 1.0 otherwise).
static func building_cost_multiplier(rules: Dictionary) -> float:
	var free: bool = bool(rules.get("free_building", false)) or is_creative(rules)
	return 0.0 if free else 1.0


## True when storms and bad weather may apply damage or penalties.
static func has_weather_damage(rules: Dictionary) -> bool:
	return bool(rules.get("weather_damage", true))


## True when drilled deposits run thin over time (#869). The relaxed presets keep them full.
static func thins_deposits(rules: Dictionary) -> bool:
	return not is_creative(rules) and str(rules.get("id", DEFAULT_PRESET)) != "cozy"


## True when completing colony goals grants item rewards (false in Creative mode).
static func has_goal_rewards(rules: Dictionary) -> bool:
	return bool(rules.get("goal_rewards", true))
