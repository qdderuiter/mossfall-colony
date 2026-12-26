class_name Mood
extends RefCounted
## How satisfied a resident is: NEUTRAL plus the thoughts that apply right now (THOUGHTS), worked out from
## what the simulation already tracks. Read-only and never saved. A good mood works a little faster, a low
## one a little slower; nobody ever leaves or stops working over it.

const NEUTRAL := 5  # mood with no thoughts
const MAX := 10
const HAPPY_AT := 6  # this mood or better works faster
const LOW_AT := 3  # this mood or worse works slower
const HAPPY_SPEED := 1.1  # work speed multipliers
const LOW_SPEED := 0.9

## Each row lasts while its `condition` holds (see `_holds`) or, for a memory, for `duration` game seconds.
## A "%s" in the text is filled in by `_text`. Rows worth 0 are only there to be read.
const THOUGHTS: Array[Dictionary] = [
	{"id": "well_fed", "text": "Well fed", "value": 1, "condition": "fed"},
	{"id": "hungry", "text": "Hungry", "value": -2, "condition": "hungry"},
	{"id": "slept_in_bed", "text": "Slept in a bed", "value": 1, "condition": "has_home"},
	{"id": "upgraded_home", "text": "Slept in an upgraded home", "value": 1, "condition": "upgraded_home"},
	{"id": "comfy_bed", "text": "Comfortable bed", "value": 2, "condition": "furnished"},
	{"id": "decor_near_home", "text": "Saw decor near home", "value": 1, "condition": "decor_near_home"},
	{"id": "liked_nearby", "text": "Likes the %s by the door", "value": 1, "condition": "liked_nearby"},
	{"id": "warm_spring", "text": "Warmed by a hot spring", "value": 2, "condition": "near_hot_spring"},
	{"id": "daylight", "text": "Working in daylight", "value": 0, "condition": "in_daylight"},
	{"id": "powered_home", "text": "Home has power", "value": 0, "condition": "powered_home"},
	{"id": "storm_worry", "text": "Watching the storm", "value": 0, "condition": "storm"},
	{"id": "festival", "text": Festivals.EVENTS.festival.mood_text, "value": Festivals.EVENTS.festival.mood,
		"duration": Festivals.EVENTS.festival.mood_days * GameClock.DAY_LENGTH},
]


## The bars of the card, {name: 0..1}: each need the simulation has, then the overall mood.
static func bars(s: Settler) -> Dictionary:
	return {
		"Food": 0.0 if s.hungry else 1.0,
		"Rest": 1.0 if is_instance_valid(s.home) else 0.0,
		"Comfort": clampf(_comfort(s) / _max_comfort(), 0.0, 1.0),
		"Mood": float(score(s)) / MAX,
	}


## Everything on the settler's mind, as {id, text, value}, in table order.
static func thoughts(s: Settler) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row in THOUGHTS:
		var holds := not s.festival_thought().is_empty() if row.has("duration") else _holds(s, row.condition)
		if holds:
			out.append({"id": row.id, "text": _text(s, row), "value": row.value})
	var wish := s.wish_thought()  # a granted wish, for a few days (see Wishes)
	if not wish.is_empty():
		out.append({"id": "wish_granted", "text": wish.text, "value": wish.value})
	var social := s.social_thought()  # sitting together with a player, once per game hour
	if not social.is_empty():
		out.append({"id": "social_sit", "text": social.text, "value": social.value})
	return out


## The overall mood, 0 to MAX.
static func score(s: Settler) -> int:
	var total := NEUTRAL
	for t in thoughts(s):
		total += int(t.value)
	return clampi(total, 0, MAX)


## The thoughts for the card: the ones that move the mood most first, ties keep the order of `thoughts`.
static func reasons(s: Settler) -> Array[Dictionary]:
	var left := thoughts(s)
	var out: Array[Dictionary] = []
	while not left.is_empty():
		var best := 0
		for i in left.size():
			if absi(left[i].value) > absi(left[best].value):
				best = i
		out.append(left.pop_at(best))
	return out


## Multiplier on how fast the settler works.
static func work_speed(s: Settler) -> float:
	return speed_for(score(s))


static func speed_for(mood: int) -> float:
	if mood >= HAPPY_AT:
		return HAPPY_SPEED
	return LOW_SPEED if mood <= LOW_AT else 1.0


## Mean mood of the residents, 0 with none.
static func average(colony: Colony) -> float:
	var total := 0
	for s in colony.settlers:
		total += score(s)
	return float(total) / maxi(colony.settlers.size(), 1)


static func _holds(s: Settler, condition: String) -> bool:
	var housed := is_instance_valid(s.home)
	match condition:
		"fed":
			return not s.hungry
		"hungry":
			return s.hungry
		"has_home":
			return housed
		"upgraded_home":
			return housed and s.home.id != "habitat"
		"furnished":
			return housed and s.home.comfort() > 0
		"decor_near_home":
			return housed and not s.home.decor_near().is_empty()
		"liked_nearby":
			return _liked_decor(s) != ""
		"near_hot_spring":
			return s.world != null and HotSpring.warms(s.world, s.world.cell_of(s.global_position))
		"in_daylight":
			return not s.at_home and GameClock.daylight() >= Habitat.LIT_BELOW
		"powered_home":
			return housed and s.world.power.is_linked(s.home)
		"storm":
			return Weather.storm_now() > 0.0
	push_error("Unknown mood condition " + condition)
	return false


static func _text(s: Settler, row: Dictionary) -> String:
	if row.id == "liked_nearby":
		return row.text % str(Buildings.def(_liked_decor(s)).name).to_lower()
	return row.text


## The id of a decor near home that matches what the settler likes, "" when there is none.
static func _liked_decor(s: Settler) -> String:
	if not is_instance_valid(s.home):
		return ""
	for id: String in s.home.decor_near():
		if s.like in Buildings.def(id).likes:
			return id
	return ""


## Comfort from the furniture and from the decor near home.
static func _comfort(s: Settler) -> float:
	return s.home.comfort() + Decor.comfort_of(s.home.decor_near()) if is_instance_valid(s.home) else 0.0


## The comfort of a home with every piece of furniture: a full Comfort bar.
static func _max_comfort() -> float:
	var total := 0.0
	for piece: Dictionary in Habitat.FURNITURE.values():
		total += float(piece.comfort)
	return total
