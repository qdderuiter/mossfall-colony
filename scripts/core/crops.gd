class_name Crops
extends RefCounted
## What a garden plot can grow (rows in `CROPS`) and how fast it grows. Pure data and functions, no state.
## Row: name, seed (the item planted), forage (the wild plant item that also gives this seed when picked),
## days (game days from seed to ripe) and yield ({item: count} of one harvest, seeds not included).

const CROPS := {
	"moss_berry": {"name": "Moss berry", "seed": "moss_berry_seed", "forage": "moss_berry", "days": 2.0,
		"yield": {"moss_berry": 3, "biomass": 1}},
	"sun_bean": {"name": "Sun bean", "seed": "sun_bean_seed", "forage": "sun_herb", "days": 3.0,
		"yield": {"sun_bean": 3, "biomass": 2}},
	"glow_root": {"name": "Glow root", "seed": "glow_root_seed", "forage": "glow_petal", "days": 4.0,
		"yield": {"glow_root": 3, "biomass": 3}},
}
const SEEDS_PER_HARVEST := 1  # every harvest gives its seed back, so one seed keeps a plot going
const FERTILE_MULT := 1.25  # growth on fertile ground (the plot's zone bonus)
const BLOOM_MULT := 1.25  # growth during a jungle bloom (domes use the larger Weather "grow" value)


## Growth speed for one moment: `zone_mult` is the plot's own bonus, the others are event strengths 0..1.
## Any dust storm pauses growth. Rain uses the Weather "grow" value its HUD line promises. `season` is the
## season's own multiplier (see Seasons.grow_mult_now).
static func growth_rate(zone_mult: float, bloom: float, rain: float, storm: float, season := 1.0) -> float:
	if storm > 0.0:
		return 0.0
	return zone_mult * season * lerpf(1.0, BLOOM_MULT, bloom) * lerpf(1.0, float(Weather.EVENTS.rain.grow), rain)


## The seed item picking the wild plant `item` also gives, "" for none.
static func seed_for_forage(item: String) -> String:
	for id: String in CROPS:
		if CROPS[id].forage == item:
			return CROPS[id].seed
	return ""


## The first crop, trying `first` and then table order, that `inv_sources` hold a seed of; "" for none.
static func plantable(first: String, inv_sources: Array[Inventory]) -> String:
	var order: Array = CROPS.keys()
	if CROPS.has(first):
		order.push_front(first)
	for id: String in order:
		if Inventory.total_in(inv_sources, CROPS[id].seed) > 0:
			return id
	return ""
