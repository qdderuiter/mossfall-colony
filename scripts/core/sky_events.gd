class_name SkyEvents
extends RefCounted
## The rare sky events (#254): comet, eclipse and star rain. Their schedule, warnings and solar effect are rows in
## `Weather.EVENTS`; this holds what only they have, the crystals a comet leaves near the base. No state.

const IDS: Array[String] = ["comet", "eclipse", "star_rain"]
const COMET_CRYSTALS := 3
const COMET_ITEM := "crystal"
## Cells from the crash pod: outside `Pickup.MAGNET_CELLS`, so a colonist at the pod has to walk out to them.
const DROP_RADIUS_MIN := 3
const DROP_RADIUS_MAX := 4
const SEED_FACTOR := 6271  # keeps the drop's dice apart from the meteor's for the same hour


## The cells the crystals of the comet that began at hour `salt` land on: different cells round `centre` that
## `fits` accepts, the same every time for a seed. Fewer than `COMET_CRYSTALS` only when the ring is that crowded.
static func crystal_cells(seed_value: int, salt: int, centre: Vector2i, fits: Callable) -> Array[Vector2i]:
	var open: Array[Vector2i] = []
	for dy in range(-DROP_RADIUS_MAX, DROP_RADIUS_MAX + 1):
		for dx in range(-DROP_RADIUS_MAX, DROP_RADIUS_MAX + 1):
			var cell := centre + Vector2i(dx, dy)
			if maxi(absi(dx), absi(dy)) >= DROP_RADIUS_MIN and fits.call(cell):
				open.append(cell)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * SEED_FACTOR + salt
	var out: Array[Vector2i] = []
	while out.size() < COMET_CRYSTALS and not open.is_empty():
		out.append(open.pop_at(rng.randi() % open.size()))
	return out
