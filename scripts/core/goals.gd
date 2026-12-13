class_name Goals
## The colony log's goals: six chapters of small steps that teach the game. Pure data; GoalTracker
## ticks them off. A chapter opens when every goal of the one before it is done.
## Row: id, chapter (1-based), title, hint (names the key to press), check, optional count and reward.
## Checks: {kind: collect|make, item}, {kind: build, id}, {kind: build_any, ids}, {kind: settlers},
## {kind: event, name}. `count` is how many are needed (default 1).

const CHAPTERS: Array[String] = ["Landfall", "Hands off", "Lights on", "Industry", "Neighbours", "The signal"]

const GOALS: Array[Dictionary] = [
	{"id": "mine_regolith", "chapter": 1, "title": "Mine 10 regolith", "count": 10,
		"hint": "Face a red rock and hold Space.",
		"check": {"kind": "collect", "item": "regolith"}},
	{"id": "mine_iron", "chapter": 1, "title": "Mine 6 iron ore", "count": 6,
		"hint": "Iron is the dark rusty rock. Hold Space in front of it.",
		"check": {"kind": "collect", "item": "iron_ore"}},
	{"id": "build_smelter", "chapter": 1, "title": "Build a smelter",
		"hint": "Press B, Make, Smelter (15 regolith, 5 iron ore).",
		"check": {"kind": "build", "id": "smelter"}, "reward": {"regolith": 4}},
	{"id": "first_plate", "chapter": 1, "title": "Make your first iron plate",
		"hint": "Walk up to the smelter holding iron ore and press Space, then Space again to collect.",
		"check": {"kind": "make", "item": "iron_plate"}, "reward": {"iron_plate": 4}},

	{"id": "build_drill", "chapter": 2, "title": "Build a drill on a deposit",
		"hint": "Press B, Gather, Drill (10 regolith, 4 iron plate). Place it on an iron deposit.",
		"check": {"kind": "build", "id": "drill"}},
	{"id": "build_hub", "chapter": 2, "title": "Build a drone hub",
		"hint": "Press B, Base, Drone hub. Its drones haul between buildings in range.",
		"check": {"kind": "build", "id": "drone_hub"}},
	{"id": "auto_plates", "chapter": 2, "title": "Have drones carry 20 items", "count": 20,
		"hint": "Put the drill, a smelter and a crate near the hub and let it work.",
		"check": {"kind": "event", "name": "drone_delivery"}, "reward": {"iron_plate": 6}},
	{"id": "build_crate", "chapter": 2, "title": "Build a crate or silo to store things",
		"hint": "Press B, Base, Storage crate or Silo.",
		"check": {"kind": "build_any", "ids": ["crate", "silo"]}},

	{"id": "build_solar", "chapter": 3, "title": "Build 2 solar panels", "count": 2,
		"hint": "Press B, Power, Solar panel (4 regolith, 6 iron plate). Sunny zones (Z) give a bonus.",
		"check": {"kind": "build", "id": "solar"}},
	{"id": "build_battery", "chapter": 3, "title": "Build a crystal battery",
		"hint": "Press B, Power, Crystal battery. It needs 4 crystal: orange gem rocks out in the golden highlands.",
		"check": {"kind": "build", "id": "battery"}},
	{"id": "night_power", "chapter": 3, "title": "Keep power above half through a night",
		"hint": "Solar stops at night. Batteries carry the grid from 20:00 to 05:00.",
		"check": {"kind": "event", "name": "night_powered"}},
	{"id": "storm_survived", "chapter": 3, "title": "Survive your first dust storm with batteries",
		"hint": "A storm cuts solar output by 70% for most of a day and is announced half a day ahead. Build batteries and keep power above half.",
		"check": {"kind": "event", "name": "storm_survived"}, "reward": {"regolith": 6}},
	{"id": "zones", "chapter": 3, "title": "Open the zone view with Z",
		"hint": "Press Z to see veins, springs, fertile and sunny ground.",
		"check": {"kind": "event", "name": "zones_opened"}},

	{"id": "build_refinery", "chapter": 4, "title": "Build a refinery",
		"hint": "Needs glass first. Press B, Make, Refinery.",
		"check": {"kind": "build", "id": "refinery"}},
	{"id": "first_glass", "chapter": 4, "title": "Make glass",
		"hint": "Smelter recipe Glass: 2 regolith and 1 salt.",
		"check": {"kind": "make", "item": "glass"}},
	{"id": "build_fabricator", "chapter": 4, "title": "Build a fabricator",
		"hint": "Needs copper wire from a smelter. Press B, Make, Fabricator.",
		"check": {"kind": "build", "id": "fabricator"}},
	{"id": "first_circuit", "chapter": 4, "title": "Make a circuit",
		"hint": "Fabricator recipe Circuit: 3 copper wire, 1 gold bar and 1 glass.",
		"check": {"kind": "make", "item": "circuit"}, "reward": {"circuit": 2}},
	{"id": "aurora_charge", "chapter": 4, "title": "Let an aurora night top up a battery",
		"hint": "Some nights the sky glows green and trickle-charges your batteries. Just keep one built.",
		"check": {"kind": "event", "name": "aurora_seen"}, "reward": {"circuit": 1}},
	{"id": "build_extractor", "chapter": 4, "title": "Build a vein extractor in a vein zone",
		"hint": "Needs aluminium. Press Z to find a vein zone, then B, Gather, Vein extractor.",
		"check": {"kind": "build", "id": "vein_extractor"}},

	{"id": "build_dome", "chapter": 5, "title": "Grow biomass in a grow dome",
		"hint": "Press B, Make, Grow dome. Feed it water; fertile ground (Z) grows faster.",
		"check": {"kind": "build", "id": "grow_dome"}},
	{"id": "build_habitat", "chapter": 5, "title": "Build a habitat dome",
		"hint": "Needs frames from the fabricator. Press B, Base, Habitat dome.",
		"check": {"kind": "build", "id": "habitat"}},
	{"id": "first_settler", "chapter": 5, "title": "Welcome your first settler",
		"hint": "Settlers arrive in the morning once a habitat has food.",
		"check": {"kind": "event", "name": "settler_arrived"}},
	{"id": "three_settlers", "chapter": 5, "title": "Grow the colony to 3 settlers", "count": 3,
		"hint": "Each habitat has 2 beds. Build more homes and keep them fed.",
		"check": {"kind": "settlers"}},

	{"id": "build_spire", "chapter": 6, "title": "Build the Signal spire",
		"hint": "Needs a circuit. Press B, Base, Signal spire.",
		"check": {"kind": "build", "id": "signal_spire"}},
	{"id": "send_signal", "chapter": 6, "title": "Send the signal",
		"hint": "Deliver every part to the spire, then keep the power on while it charges.",
		"check": {"kind": "event", "name": "signal_sent"}},
]


## The goal row with this id ({} if there is none).
static func row(id: String) -> Dictionary:
	for g in GOALS:
		if g.id == id:
			return g
	return {}


static func chapter_count() -> int:
	return CHAPTERS.size()


## Every goal of chapter `chapter` (1-based), in table order.
static func in_chapter(chapter: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for g in GOALS:
		if g.chapter == chapter:
			out.append(g)
	return out


## How many of this goal are needed.
static func count_of(g: Dictionary) -> int:
	return int(g.get("count", 1))


## "6 iron plate" style text for a reward bundle.
static func reward_text(reward: Dictionary) -> String:
	var parts: PackedStringArray = []
	for item: String in reward:
		parts.append("%d %s" % [reward[item], Items.item_name(item).to_lower()])
	return ", ".join(parts)
