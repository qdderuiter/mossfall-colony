class_name Barks
extends RefCounted
## Data-driven settler chatter lines and pure deterministic selection/rate-limit rules.
## All spoken dialogue strings live in `LINES` and `EXCHANGES` so no UI code hard-codes text.

const SETTLER_COOLDOWN := 25.0  # game seconds before the same settler may speak again
const MAX_BUBBLES := 6  # max simultaneous bubbles on screen
const BUBBLE_DURATION := 3.0  # game seconds a single bubble stays visible
const MAX_CAMERA_CELLS := 20.0  # hide bubbles farther than this from the camera focus
const EXCHANGE_RANGE_CELLS := 3.0  # two settlers within this range may exchange a pair of lines
const EXCHANGE_COOLDOWN := 120.0  # game seconds between two-settler exchanges
const NEAR_BUILDING_CELLS := 4.0  # distance for `near_building` conditions
const NEW_BUILDING_HOURS := 48.0  # two game days: how long settlers talk about a new building type
const NEW_BUILDING_CELLS := 12.0  # distance for `new_building` conditions
const EXCHANGE_REPLY_DELAY := 1.4  # game seconds after line A before line B appears
const SEED_MIX_A := 73856093
const SEED_MIX_B := 19349663
const SEED_MIX_C := 83492791

## Each row: id, text, weight, and optional condition keys:
##   trait (String), mood ("happy"|"neutral"|"low"), weather (event id or "clear"),
##   time ("morning"|"day"|"evening"|"night"), near_building (building id),
##   new_building (building id, first built within NEW_BUILDING_HOURS).
const LINES: Array[Dictionary] = [
	# Generic fallback lines (always eligible)
	{"id": "gen_good_work", "text": "Good work today.", "weight": 1.0},
	{"id": "gen_quiet_base", "text": "Nice and quiet here.", "weight": 1.0},
	{"id": "gen_needs_glass", "text": "Needs more glass.", "weight": 0.9},
	{"id": "gen_stretch", "text": "Good day to stretch.", "weight": 0.8},
	{"id": "gen_tidy_yard", "text": "Yard looks tidy.", "weight": 0.8},
	{"id": "gen_check_stores", "text": "Stores look steady.", "weight": 0.7},

	# Trait lines
	{"id": "trait_green_thumb", "text": "Leaves look lively!", "weight": 2.0, "trait": "green_thumb"},
	{"id": "trait_tinkerer", "text": "Just a quick tune.", "weight": 2.0, "trait": "tinkerer"},
	{"id": "trait_steady_hands", "text": "Nice clean drill line.", "weight": 2.0, "trait": "steady_hands"},
	{"id": "trait_water_sense", "text": "Hear that spring?", "weight": 2.0, "trait": "water_sense"},
	{"id": "trait_refiner", "text": "Slow batch, pure batch.", "weight": 2.0, "trait": "refiner"},
	{"id": "trait_night_owl", "text": "Best air after dusk.", "weight": 2.0, "trait": "night_owl"},
	{"id": "trait_early_bird", "text": "First light, best start.", "weight": 2.0, "trait": "early_bird"},
	{"id": "trait_nature_lover", "text": "Love this greenery.", "weight": 2.0, "trait": "nature_lover"},
	{"id": "trait_social", "text": "Always good seeing folks.", "weight": 2.0, "trait": "social"},
	{"id": "trait_shy", "text": "A quiet corner is nice.", "weight": 2.0, "trait": "shy"},
	{"id": "trait_cheerful", "text": "Humming along!", "weight": 2.0, "trait": "cheerful"},
	{"id": "trait_handy", "text": "Give me a wrench.", "weight": 2.0, "trait": "handy"},

	# Mood band lines
	{"id": "mood_happy_1", "text": "Feeling great today!", "weight": 1.8, "mood": "happy"},
	{"id": "mood_happy_2", "text": "Colony feels like home.", "weight": 1.6, "mood": "happy"},
	{"id": "mood_neutral_1", "text": "Steady as she goes.", "weight": 1.2, "mood": "neutral"},
	{"id": "mood_low_1", "text": "Could use a break.", "weight": 2.0, "mood": "low"},
	{"id": "mood_low_2", "text": "Long shift today...", "weight": 1.8, "mood": "low"},

	# Weather lines
	{"id": "wx_rain", "text": "Good rain for crops.", "weight": 2.2, "weather": "rain"},
	{"id": "wx_dust_storm", "text": "Hold onto your visor!", "weight": 2.4, "weather": "dust_storm"},
	{"id": "wx_fog", "text": "Can barely see the pod.", "weight": 2.0, "weather": "fog"},
	{"id": "wx_aurora", "text": "Sky is glowing tonight.", "weight": 2.4, "weather": "aurora"},
	{"id": "wx_meteor", "text": "Make a wish!", "weight": 2.2, "weather": "meteor_shower"},
	{"id": "wx_bloom", "text": "Everything is blooming.", "weight": 2.2, "weather": "jungle_bloom"},
	{"id": "wx_clear", "text": "Clear skies ahead.", "weight": 1.4, "weather": "clear"},

	# Time-of-day lines
	{"id": "time_morning", "text": "Nice morning!", "weight": 1.8, "time": "morning"},
	{"id": "time_day", "text": "Bright midday sun.", "weight": 1.5, "time": "day"},
	{"id": "time_evening", "text": "Golden hour already.", "weight": 1.8, "time": "evening"},
	{"id": "time_night", "text": "Stars are sharp.", "weight": 1.8, "time": "night"},

	# Near-building lines
	{"id": "bld_lamp", "text": "Love this lamp.", "weight": 2.2, "near_building": "lamp"},
	{"id": "bld_bonfire", "text": "Warm by the fire.", "weight": 2.2, "near_building": "bonfire"},
	{"id": "bld_grow_dome", "text": "Dome smells fresh.", "weight": 2.0, "near_building": "grow_dome"},
	{"id": "bld_smelter", "text": "Toasty near the smelter.", "weight": 1.8, "near_building": "smelter"},
	{"id": "bld_bench", "text": "Comfy bench right there.", "weight": 2.0, "near_building": "bench"},

	# News: a building type the colony did not have before (heavy, so it is what people talk about)
	{"id": "new_smelter", "text": "That smelter runs hot!", "weight": 5.0, "new_building": "smelter"},
	{"id": "new_refinery", "text": "A refinery! Fancy.", "weight": 5.0, "new_building": "refinery"},
	{"id": "new_fabricator", "text": "Fabricator is up at last!", "weight": 5.0, "new_building": "fabricator"},
	{"id": "new_vein_extractor", "text": "That extractor digs deep.", "weight": 5.0, "new_building": "vein_extractor"},
	{"id": "new_grow_dome", "text": "Fresh greens soon!", "weight": 5.0, "new_building": "grow_dome"},
	{"id": "new_garden_plot", "text": "We have a garden now!", "weight": 5.0, "new_building": "garden_plot"},
	{"id": "new_drill", "text": "The drill does the digging!", "weight": 5.0, "new_building": "drill"},
	{"id": "new_drill_mk2", "text": "New drill has some bite.", "weight": 5.0, "new_building": "drill_mk2"},
	{"id": "new_drill_mk3", "text": "Never seen a drill like it.", "weight": 5.0, "new_building": "drill_mk3"},
	{"id": "new_silo", "text": "That silo holds a lot.", "weight": 5.0, "new_building": "silo"},
	{"id": "new_shore_pump", "text": "Water on tap!", "weight": 5.0, "new_building": "shore_pump"},
	{"id": "new_drone_hub", "text": "Drones! Mind your head.", "weight": 5.0, "new_building": "drone_hub"},
	{"id": "new_drone_hub_mk2", "text": "Even more drones now.", "weight": 5.0, "new_building": "drone_hub_mk2"},
	{"id": "new_solar", "text": "Free power from the sun.", "weight": 5.0, "new_building": "solar"},
	{"id": "new_wind_turbine", "text": "Turbine sounds peaceful.", "weight": 5.0, "new_building": "wind_turbine"},
	{"id": "new_battery", "text": "Lights stay on at night!", "weight": 5.0, "new_building": "battery"},
	{"id": "new_burner_gen", "text": "Generator smells smoky.", "weight": 5.0, "new_building": "burner_gen"},
	{"id": "new_habitat", "text": "New dome, new neighbours!", "weight": 5.0, "new_building": "habitat"},
	{"id": "new_cottage", "text": "That cottage is lovely.", "weight": 5.0, "new_building": "cottage"},
	{"id": "new_lodge", "text": "Seen the lodge yet?", "weight": 5.0, "new_building": "lodge"},
	{"id": "new_bonfire", "text": "Meet you at the bonfire?", "weight": 5.0, "new_building": "bonfire"},
	{"id": "new_lamp_post", "text": "No more stubbed toes!", "weight": 5.0, "new_building": "lamp_post"},
	{"id": "new_bench", "text": "Finally, a place to sit.", "weight": 5.0, "new_building": "bench"},
	{"id": "new_planter", "text": "Those flowers cheer me up.", "weight": 5.0, "new_building": "planter"},
	{"id": "new_fountain", "text": "Have you seen the fountain?", "weight": 5.0, "new_building": "fountain"},
	{"id": "new_star_lantern", "text": "That lantern is magic.", "weight": 5.0, "new_building": "star_lantern"},
	{"id": "new_flower_arch", "text": "Walk under the arch!", "weight": 5.0, "new_building": "flower_arch"},
	{"id": "new_wind_chime", "text": "Hear the new chime?", "weight": 5.0, "new_building": "wind_chime"},
	{"id": "new_beacon", "text": "Can't get lost now.", "weight": 5.0, "new_building": "beacon"},
	{"id": "new_sign_post", "text": "Signs! We're a real town.", "weight": 5.0, "new_building": "sign_post"},
	{"id": "new_signal_spire", "text": "The spire. We did that.", "weight": 5.0, "new_building": "signal_spire"},
	{"id": "new_trade_pad", "text": "A ship can land here now!", "weight": 5.0, "new_building": "trade_pad"},
	{"id": "new_rover", "text": "Can I drive the rover?", "weight": 5.0, "new_building": "rover"},
	{"id": "new_depot", "text": "Trucks right on time.", "weight": 5.0, "new_building": "depot"},
]

## Short two-settler exchanges triggered rarely when two settlers stand within EXCHANGE_RANGE_CELLS.
const EXCHANGES: Array[Dictionary] = [
	{"id": "ex_greeting", "a": "Morning!", "b": "Morning to you!", "weight": 1.0},
	{"id": "ex_weather", "a": "Nice breeze today.", "b": "Sure is.", "weight": 1.0},
	{"id": "ex_work", "a": "Need a hand?", "b": "All set, thanks!", "weight": 1.0},
	{"id": "ex_dinner", "a": "See you at supper?", "b": "Count me in.", "weight": 0.9},
]


## Maps a Mood.score (0..10) into "happy", "neutral", or "low".
static func mood_band(mood_score: int) -> String:
	if mood_score >= Mood.HAPPY_AT:
		return "happy"
	if mood_score <= Mood.LOW_AT:
		return "low"
	return "neutral"


## Maps an hour of day (0..24) into "morning", "day", "evening", or "night".
static func time_band(hour: float) -> String:
	var h := fposmod(hour, 24.0)
	if h >= 5.0 and h < 11.0:
		return "morning"
	if h >= 11.0 and h < 17.0:
		return "day"
	if h >= 17.0 and h < 21.0:
		return "evening"
	return "night"


## True when `row` has no unmet conditions for `ctx`.
## `ctx` may contain: traits (Array[String]), mood (int), weather (Array[String]),
## hour (float), near_buildings (Array[String]), new_buildings (Array[String]).
static func matches_condition(row: Dictionary, ctx: Dictionary) -> bool:
	if row.has("trait"):
		var wanted_trait := str(row["trait"])
		var has_trait := false
		var traits: Array = ctx.get("traits", [])
		for t in traits:
			if str(t) == wanted_trait:
				has_trait = true
				break
		if not has_trait:
			return false
	if row.has("mood"):
		var score := int(ctx.get("mood", Mood.NEUTRAL))
		if mood_band(score) != str(row["mood"]):
			return false
	if row.has("weather"):
		var wanted_wx := str(row["weather"])
		var active: Array = ctx.get("weather", [])
		if wanted_wx == "clear":
			if not active.is_empty():
				return false
		else:
			var found_wx := false
			for w in active:
				if str(w) == wanted_wx:
					found_wx = true
					break
			if not found_wx:
				return false
	if row.has("time"):
		var h := float(ctx.get("hour", 12.0))
		if time_band(h) != str(row["time"]):
			return false
	if row.has("near_building"):
		var wanted_b := str(row["near_building"])
		var nearby: Array = ctx.get("near_buildings", [])
		var found_b := false
		for b in nearby:
			if str(b) == wanted_b:
				found_b = true
				break
		if not found_b:
			return false
	if row.has("new_building"):
		var news: Array = ctx.get("new_buildings", [])
		if not news.has(str(row["new_building"])):
			return false
	return true


## True when `row` specifies at least one condition (trait, mood, weather, time, near_building, new_building).
static func is_conditional(row: Dictionary) -> bool:
	return row.has("trait") or row.has("mood") or row.has("weather") \
		or row.has("time") or row.has("near_building") or row.has("new_building")


## Returns all lines whose conditions match `ctx`. Falls back to generic lines if none match.
static func eligible_lines(ctx: Dictionary) -> Array[Dictionary]:
	var matched: Array[Dictionary] = []
	for row in LINES:
		if matches_condition(row, ctx):
			matched.append(row)
	if not matched.is_empty():
		return matched
	var generic: Array[Dictionary] = []
	for row in LINES:
		if not is_conditional(row):
			generic.append(row)
	return generic


## Deterministically picks a line from `LINES` for (settler_name, day, world_seed, slot).
static func pick_line(settler_name: String, day: int, world_seed: int, ctx: Dictionary = {}, slot: int = 0) -> Dictionary:
	var pool := eligible_lines(ctx)
	if pool.is_empty():
		return {}
	return _weighted_pick(pool, _seed_for(settler_name, day, world_seed, slot))


## Deterministically picks a two-settler exchange from `EXCHANGES`.
static func pick_exchange(a_name: String, b_name: String, day: int, world_seed: int, slot: int = 0) -> Dictionary:
	if EXCHANGES.is_empty():
		return {}
	var pair_key := a_name + "|" + b_name if a_name <= b_name else b_name + "|" + a_name
	return _weighted_pick(EXCHANGES, _seed_for(pair_key, day, world_seed, slot))


## True if a settler who last spoke at `last_spoken_at` may speak at `now` with `active_count` bubbles up.
static func can_speak(last_spoken_at: float, now: float, active_count: int) -> bool:
	if active_count >= MAX_BUBBLES:
		return false
	if last_spoken_at < 0.0:
		return true
	return (now - last_spoken_at) >= SETTLER_COOLDOWN


## True if two settlers `dist_cells` apart may start an exchange at `now`.
static func can_exchange(last_exchange_at: float, now: float, dist_cells: float, active_count: int) -> bool:
	if active_count + 1 >= MAX_BUBBLES:
		return false
	if dist_cells > EXCHANGE_RANGE_CELLS:
		return false
	if last_exchange_at < 0.0:
		return true
	return (now - last_exchange_at) >= EXCHANGE_COOLDOWN


## Looks up a line by `id`, or `{}` when not found.
static func line_by_id(id: String) -> Dictionary:
	for row in LINES:
		if str(row.get("id", "")) == id:
			return row
	return {}


## Builds the condition context dictionary for a live settler.
static func context_for(s: Settler, world: World) -> Dictionary:
	var near_ids: Array[String] = []
	var new_ids: Array[String] = []
	if world != null and is_instance_valid(s):
		var reach_px := NEAR_BUILDING_CELLS * float(World.TILE)
		var reach_sq := reach_px * reach_px
		var news_px := NEW_BUILDING_CELLS * float(World.TILE)
		var news_sq := news_px * news_px
		for b: Building in world.buildings.values():
			if not is_instance_valid(b):
				continue
			var dist_sq := b.global_position.distance_squared_to(s.global_position)
			if dist_sq <= reach_sq and not near_ids.has(b.id):
				near_ids.append(b.id)
			if dist_sq <= news_sq and not new_ids.has(b.id) and world.hours_since_first_built(b.id) < NEW_BUILDING_HOURS:
				new_ids.append(b.id)
	return {
		"traits": s.traits.duplicate() if s != null else ([] as Array[String]),
		"mood": Mood.score(s) if s != null and is_instance_valid(s) else Mood.NEUTRAL,
		"weather": Weather.active_now(),
		"hour": GameClock.time_of_day() * 24.0,
		"near_buildings": near_ids,
		"new_buildings": new_ids,
	}


static func _weighted_pick(pool: Array[Dictionary], seed_value: int) -> Dictionary:
	var total := 0.0
	for row in pool:
		total += maxf(float(row.get("weight", 1.0)), 0.0)
	if total <= 0.0:
		return pool[0]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var roll := rng.randf() * total
	var acc := 0.0
	for row in pool:
		acc += maxf(float(row.get("weight", 1.0)), 0.0)
		if roll <= acc:
			return row
	return pool[pool.size() - 1]


static func _seed_for(key: String, day: int, world_seed: int, slot: int) -> int:
	var h := absi(key.hash()) * SEED_MIX_A + day * SEED_MIX_B + world_seed * SEED_MIX_C + slot * 2654435761
	h = (h ^ (h >> 13)) * 1274126177
	return absi(h ^ (h >> 16))
