class_name SkyEvents
extends RefCounted
## The things that come out of the sky: the rare events (#254: comet, eclipse and star rain) and what a supply drop
## and a meteor shower leave to run out for (#745). Schedule, warnings and solar effect are rows in `Weather.EVENTS`;
## this holds where things land, how long they stay and what is in them. No state: `SkyDrops` has that.

const IDS: Array[String] = ["comet", "eclipse", "star_rain"]
const COMET_CRYSTALS := 3
const COMET_ITEM := "crystal"
## Cells from the crash pod: outside `Pickup.MAGNET_CELLS`, so a colonist at the pod has to walk out to them.
const DROP_RADIUS_MIN := 3
const DROP_RADIUS_MAX := 4
const SEED_FACTOR := 6271  # keeps the drop's dice apart from the meteor's for the same hour

const CRATE := "supply_crate"
const SHARD := "star_shard"
const METEOR := "meteor"  # the shower's big deposit: mined like any other, not walked into
const SALVAGE := "salvage"  # what a distress signal calls you to (#870)
## Kind -> game hours it stays after its event began (a meteor: after it landed) and real seconds it takes to fall.
## The hours of a crate match its `Weather.EVENTS` row, so the event and the crate end together.
const KINDS := {
	CRATE: {"hours": 8.0, "fall": 6.0},
	SHARD: {"hours": 12.0, "fall": 2.0},
	METEOR: {"hours": 24.0, "fall": 0.0},
	SALVAGE: {"hours": 11.0, "fall": 1.0},  # the hours match the `distress_signal` row
}
## Event id -> what falls when it starts: kind, how many, and between how many cells from the crash pod. Far enough
## to be a run, and for the markers to stand apart on the corner minimap, where 16 cells are 10 pixels.
const FALLS := {
	"supply_drop": {"kind": CRATE, "count": 1, "near": 20, "far": 30},
	"meteor_shower": {"kind": SHARD, "count": 5, "near": 8, "far": 22},
	"distress_signal": {"kind": SALVAGE, "count": 1, "near": 40, "far": 70},  # a real trip, worth a rover
}
const NEAR_FALLBACK := 2  # cells from the pod when a ring has no room (a small island, a crowded base)
## What a crate can hold. Only things a young colony can make or find itself, so a crate never skips a goal.
const CRATE_GIFTS: Array[Dictionary] = [
	{"iron_plate": 6, "copper_wire": 4, "glass": 2},
	{"cable": 8, "copper_wire": 4, "iron_plate": 2},
	{"moss_berry_seed": 2, "sun_bean_seed": 2, "glow_root_seed": 2, "wood": 4},
	{"crystal": 3, "gold_ore": 3},
]
const SHARD_ITEMS: Array[String] = ["crystal", "gold_ore", "uranium_ore"]  # one of these, SHARD_COUNT times
const SHARD_COUNT := 2
## One fabricated part per salvage: the reason to make the trip before the colony can build its own.
const SALVAGE_ITEMS: Array[String] = ["circuit", "frame", "power_cell"]
## What the wreck had to say, shown when its salvage is opened.
const SALVAGE_LORE: Array[String] = [
	"\"Day 40. The beacon is all that still has power. Take what you need.\"",
	"\"We planted the seeds by the lake. If you find them grown, they are yours.\"",
	"\"Third landing attempt. The pod held. The ship did not.\"",
	"\"The harts came close tonight. Nobody had told us anything here would be gentle.\"",
]


## The cells the crystals of the comet that began at hour `salt` land on. Fewer than `COMET_CRYSTALS` only when the
## ring is that crowded.
static func crystal_cells(seed_value: int, salt: int, centre: Vector2i, fits: Callable) -> Array[Vector2i]:
	return ring_cells(seed_value, salt, centre, DROP_RADIUS_MIN, DROP_RADIUS_MAX, COMET_CRYSTALS, fits)


## The cells what `FALLS[id]` names lands on: ground `fits` accepts that a walker can reach from `centre`.
static func fall_cells(id: String, seed_value: int, salt: int, centre: Vector2i, walkable: Callable, fits: Callable) -> Array[Vector2i]:
	var fall: Dictionary = FALLS[id]
	var far: int = fall.far
	var reached := _reachable(centre, far, walkable)
	var open := func(c: Vector2i) -> bool: return reached.has(c) and fits.call(c)
	var out := ring_cells(seed_value, salt, centre, fall.near, far, fall.count, open)
	return out if not out.is_empty() else ring_cells(seed_value, salt, centre, NEAR_FALLBACK, far, fall.count, open)


## Up to `count` different cells between `near` and `far` cells from `centre` that `fits` accepts, the same every
## time for a seed and `salt`.
static func ring_cells(seed_value: int, salt: int, centre: Vector2i, near: int, far: int, count: int, fits: Callable) -> Array[Vector2i]:
	var open: Array[Vector2i] = []
	for dy in range(-far, far + 1):
		for dx in range(-far, far + 1):
			var cell := centre + Vector2i(dx, dy)
			if maxi(absi(dx), absi(dy)) >= near and fits.call(cell):
				open.append(cell)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * SEED_FACTOR + salt
	var out: Array[Vector2i] = []
	while out.size() < count and not open.is_empty():
		out.append(open.pop_at(rng.randi() % open.size()))
	return out


## The items in the crate or shard at `cell` whose event began at hour `salt`: the same however often it is asked.
static func gift(kind: String, seed_value: int, salt: int, cell: Vector2i) -> Array[String]:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, salt, cell])
	var out: Array[String] = []
	if kind == SHARD:
		out.resize(SHARD_COUNT)
		out.fill(SHARD_ITEMS[rng.randi() % SHARD_ITEMS.size()])
	elif kind == SALVAGE:
		out.append(SALVAGE_ITEMS[rng.randi() % SALVAGE_ITEMS.size()])
	elif kind == CRATE:
		var gifts: Dictionary = CRATE_GIFTS[rng.randi() % CRATE_GIFTS.size()]
		for item: String in gifts:
			for i: int in gifts[item]:
				out.append(item)
		out.append(Items.CRYSTALS[rng.randi() % Items.CRYSTALS.size()])  # the prize: a tuning crystal
	return out


## The lore line of the salvage at `cell`, the same however often it is asked.
static func lore(seed_value: int, cell: Vector2i) -> String:
	return SALVAGE_LORE[absi(hash([seed_value, cell])) % SALVAGE_LORE.size()]


## Cells within `far` of `centre` that connect to it over `walkable` ground.
static func _reachable(centre: Vector2i, far: int, walkable: Callable) -> Dictionary:
	var seen := {centre: true}
	var queue: Array[Vector2i] = [centre]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		for d: Vector2i in World.NEIGHBOURS:
			var next := cell + d
			var away := (next - centre).abs()
			if not seen.has(next) and maxi(away.x, away.y) <= far and walkable.call(next):
				seen[next] = true
				queue.append(next)
	return seen
