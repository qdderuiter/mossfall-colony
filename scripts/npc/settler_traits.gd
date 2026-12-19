class_name SettlerTraits
extends RefCounted
## Who a settler is: a pair of traits, one liked decor item, a name and two colours, all made from a
## seed so the same arrival is the same person after saving. Pure data and static helpers.
## Effects are small and never negative: "tend" adds to the tending bonus on the listed buildings,
## "comfort" is the mood bonus the comfort system reads later, "hours" moves the work day.

const TRAIT_COUNT := 2  # traits per settler
const MAX_EFFECT := 0.25  # no effect is larger than +/-25%
const SEED_PRIME := 7919  # mixes the colony seed and the arrival number into one seed

const TRAITS := {
	"green_thumb": {"name": "Green thumb", "text": "Plants love them: +25% on grow domes.",
		"kind": "tend", "value": 0.25, "buildings": ["grow_dome"]},
	"tinkerer": {"name": "Tinkerer", "text": "Fiddles with machines: +10% on smelters and fabricators.",
		"kind": "tend", "value": 0.10, "buildings": ["smelter", "fabricator"]},
	"steady_hands": {"name": "Steady hands", "text": "Careful with drills: +10% on drills and vein extractors.",
		"kind": "tend", "value": 0.10, "buildings": ["drill", "vein_extractor"]},
	"water_sense": {"name": "Water sense", "text": "Hears the spring: +10% on shore pumps.",
		"kind": "tend", "value": 0.10, "buildings": ["shore_pump"]},
	"refiner": {"name": "Patient refiner", "text": "Never rushes a batch: +10% on refineries.",
		"kind": "tend", "value": 0.10, "buildings": ["refinery"]},
	"night_owl": {"name": "Night owl", "text": "Works until 22:00.",
		"kind": "hours", "value": 0.0, "work_end": 22.0},
	"early_bird": {"name": "Early bird", "text": "Starts at 05:00.",
		"kind": "hours", "value": 0.0, "work_start": 5.0},
	"nature_lover": {"name": "Nature lover", "text": "Likes plants and lamps nearby: +10% comfort.",
		"kind": "comfort", "value": 0.10},
	"social": {"name": "Social", "text": "Cheered by company: +10% comfort with neighbours.",
		"kind": "comfort", "value": 0.10},
	"shy": {"name": "Shy", "text": "Happy with a quiet corner: +5% comfort.",
		"kind": "comfort", "value": 0.05},
	"cheerful": {"name": "Cheerful", "text": "Hums while working: +5% comfort.",
		"kind": "comfort", "value": 0.05},
	"handy": {"name": "Handy", "text": "Good with all machines: +5% on every tended building.",
		"kind": "tend", "value": 0.05, "buildings": []},
}

## Decor a settler may like (read by the comfort ticket). Display names; ids are the keys.
const LIKES := {
	"plants": "Plants", "lamps": "Lamps", "benches": "Benches", "flowers": "Flowers",
	"water": "A view of water", "paths": "Tidy paths",
}


## The identity of arrival number `index` in a colony with `colony_seed`:
## {name, traits: Array[String], like, suit, accent}. Same inputs, same person.
static func generate(colony_seed: int, index: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = colony_seed * SEED_PRIME + index
	var tint: Dictionary = Characters.SETTLER_TINTS[index % Characters.SETTLER_TINTS.size()]
	return {"name": Characters.SETTLER_NAMES[(colony_seed + index * Characters.SETTLER_NAME_STEP) % Characters.SETTLER_NAMES.size()], "traits": _pick(rng),
		"like": _pick_like(rng), "suit": tint.suit, "accent": tint.accent}


## Traits and like for an old save that stored only a name: derived from the name, so they never change.
static func from_name(settler_name: String) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(settler_name)
	return {"traits": _pick(rng), "like": _pick_like(rng)}


static func _pick(rng: RandomNumberGenerator) -> Array[String]:
	var ids: Array = TRAITS.keys()
	var out: Array[String] = []
	while out.size() < TRAIT_COUNT:
		var id: String = ids[rng.randi() % ids.size()]
		if not out.has(id):
			out.append(id)
	return out


static func _pick_like(rng: RandomNumberGenerator) -> String:
	var ids: Array = LIKES.keys()
	return ids[rng.randi() % ids.size()]


## Extra tending speed (0.25 = +25%) the traits give on building `building_id`.
static func tend_bonus(traits: Array[String], building_id: String) -> float:
	var sum := 0.0
	for t in traits:
		var d: Dictionary = TRAITS.get(t, {})
		if d.get("kind", "") == "tend":
			var list: Array = d.buildings
			# an upgraded tier (Drill Mk2) keeps the bonus of the building it grew from
			if list.is_empty() or list.any(func(base: String) -> bool: return Buildings.counts_as(building_id, base)):
				sum += d.value
	return sum


## Hour the work day starts (default `fallback`) or ends, moved by Early bird and Night owl.
static func work_start(traits: Array[String], fallback: float) -> float:
	var h := fallback
	for t in traits:
		h = minf(h, TRAITS.get(t, {}).get("work_start", fallback))
	return h


static func work_end(traits: Array[String], fallback: float) -> float:
	var h := fallback
	for t in traits:
		h = maxf(h, TRAITS.get(t, {}).get("work_end", fallback))
	return h


## "Green thumb, Shy" for tags and the card.
static func names_text(traits: Array[String]) -> String:
	var parts: PackedStringArray = []
	for t in traits:
		parts.append(TRAITS.get(t, {}).get("name", t))
	return ", ".join(parts)


## "+25% Green thumb" style text of what the traits add on `building_id`; "" when nothing.
static func bonus_text(traits: Array[String], building_id: String) -> String:
	var parts: PackedStringArray = []
	for t in traits:
		var b := tend_bonus([t] as Array[String], building_id)
		if b > 0.0:
			parts.append("+%d%% %s" % [roundi(b * 100.0), TRAITS[t].name])
	return ", ".join(parts)
