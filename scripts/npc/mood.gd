class_name Mood
extends RefCounted
## How satisfied a resident is, worked out from what the simulation already tracks (meals, the bed,
## furniture comfort, the festival thought). Read-only and never saved. Decor thoughts and work speed
## come with #179.

const NEUTRAL := 5  # mood with no thoughts
const MAX := 10
const FED := 1  # thought values
const HUNGRY := -2
const BED := 1
const REASONS_SHOWN := 2


## The bars of the card, {name: 0..1}: each need the simulation has, then the overall mood.
static func bars(s: Settler) -> Dictionary:
	return {
		"Food": 0.0 if s.hungry else 1.0,
		"Rest": 1.0 if is_instance_valid(s.home) else 0.0,
		"Comfort": float(_comfort(s)) / _max_comfort(),
		"Mood": float(score(s)) / MAX,
	}


## Everything on the settler's mind, as {text, value}.
static func thoughts(s: Settler) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append({"text": "Hungry", "value": HUNGRY} if s.hungry else {"text": "Ate a meal", "value": FED})
	if is_instance_valid(s.home):
		out.append({"text": "Has a bed", "value": BED})
	if _comfort(s) > 0:
		out.append({"text": "Comfortable bed", "value": _comfort(s)})
	if not s.festival_thought().is_empty():
		out.append(s.festival_thought())
	return out


## The overall mood, 0 to MAX.
static func score(s: Settler) -> int:
	var total := NEUTRAL
	for t in thoughts(s):
		total += int(t.value)
	return clampi(total, 0, MAX)


## The REASONS_SHOWN thoughts that move the mood most, either way; ties keep the order of `thoughts`.
static func reasons(s: Settler) -> Array[Dictionary]:
	var left := thoughts(s)
	var out: Array[Dictionary] = []
	while out.size() < REASONS_SHOWN and not left.is_empty():
		var best := 0
		for i in left.size():
			if absi(left[i].value) > absi(left[best].value):
				best = i
		out.append(left.pop_at(best))
	return out


static func _comfort(s: Settler) -> int:
	return s.home.comfort() if is_instance_valid(s.home) else 0


## The comfort of a home with every piece of furniture.
static func _max_comfort() -> int:
	var total := 0
	for piece: Dictionary in Habitat.FURNITURE.values():
		total += int(piece.comfort)
	return total
