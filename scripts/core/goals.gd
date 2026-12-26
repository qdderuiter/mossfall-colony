class_name Goals
## The colony log's goals: eight chapters of small steps that teach the game. Pure data; GoalTracker
## ticks them off. A chapter opens when every required goal of the one before it is done.
## Row: id, chapter (1-based), title, hint (names keys as "{action}", see InputSetup.with_keys), check, optional count and reward.
## Every structure the player has to build is a goal of its own, so no hint has to ask for a second one.
## A "harmless_hint" stands in for a hint that claims storm harm, see `hint_of`.
## A save that holds a goal's "medal" has done the goal, see `GoalTracker.from_save`.
## Every goal is required, so none waits for random weather: the story calls the storm of `storm_survived`. That "called"
## goal waits for its weather event (see `Weather.called`) and is optional only in a run where nothing is called.
## A goal added after a colony finished its chapter stays open there.
## Inside a chapter the goals stand in the order the HUD line should show them.
## Checks: {kind: collect|make, item}, {kind: build, id}, {kind: build_any, ids}, {kind: settlers},
## {kind: event, name}, {kind: stock, item} (held in storage now),
## {kind: mood, above} (the residents' average mood is higher than this), {kind: grid, id} (one stands on the crash pod's power network),
## {kind: spire_base} (the Signal spire's base is repaired).
## An event check with a "reset" name starts its counter over whenever that event happens.
## A "place" is where the goal happens, for the world marker (see `GoalMarker`): {deposit: item} the nearest deposit that
## yields it, {building: id} the nearest such building, {maker: item} the nearest machine that makes it. No place, no marker.
## `count` is how many are needed (default 1). Chapters 7 and 8 open after the signal is sent and end the log.

const CHAPTERS: Array[String] = ["Landfall", "Hands off", "Lights on", "Industry", "Neighbours", "The signal", "Beyond the signal", "Open skies"]

const STORED_PLATE := "drone_stored_plate"  # a drone put a fresh iron plate into storage
const HAND_WORK := "hand_work"  # a player loaded or emptied a drill or machine

const GOALS: Array[Dictionary] = [
	{"id": "mine_regolith", "chapter": 1, "title": "Mine 15 rock", "count": 15,
		"hint": "Mine the nearby rocks: face one and hold {use}.",
		"check": {"kind": "collect", "item": "regolith"}, "place": {"deposit": "regolith"}},
	{"id": "mine_iron", "chapter": 1, "title": "Mine 6 iron ore", "count": 6,
		"hint": "Iron is the dark rusty rock: hold {use} in front of it. 5 ore go into the smelter, 1 into your first iron plate.",
		"check": {"kind": "collect", "item": "iron_ore"}, "place": {"deposit": "iron_ore"}},
	{"id": "build_smelter", "chapter": 1, "title": "Build a smelter",
		"hint": "Press {build}, Make, Smelter (15 rock, 5 iron ore).",
		"check": {"kind": "build", "id": "smelter"}, "reward": {"regolith": 4}},
	{"id": "wire_smelter", "chapter": 1, "title": "Cable the smelter to the crash pod",
		"hint": "Chop a tree: 1 wood pays for 4 cables. Then drag a Power cable from the crash pod to the smelter.",
		"check": {"kind": "grid", "id": "smelter"}},
	{"id": "first_plate", "chapter": 1, "title": "Make your first iron plate",
		"hint": "Walk up to the smelter, face it and press {use}, then pick iron ore from your inventory. Take the plate when it is ready.",
		"check": {"kind": "make", "item": "iron_plate"}, "place": {"maker": "iron_plate"}, "reward": {"iron_plate": 4}},

	{"id": "build_drill", "chapter": 2, "title": "Build a drill on a deposit",
		"hint": "Press {build}, Gather, Drill (15 rock, 6 iron plate). Place it on an iron deposit.",
		"check": {"kind": "build", "id": "drill"}},
	{"id": "build_hub", "chapter": 2, "title": "Build a drone hub",
		"hint": "Press {build}, Base, Drone hub. Its drones haul between buildings in range.",
		"check": {"kind": "build", "id": "drone_hub"}},
	{"id": "build_crate", "chapter": 2, "title": "Build a crate or silo to store things",
		"hint": "Press {build}, Base, Storage crate or Silo.",
		"check": {"kind": "build_any", "ids": ["crate", "silo"]}},
	{"id": "hands_off", "chapter": 2, "title": "Let drones store 10 iron plates while nobody touches a machine", "count": 10,
		"hint": "Put a drill, a smelter and a crate near the hub. Loading or emptying a drill or machine by hand sets the count back to 0.",
		"check": {"kind": "event", "name": STORED_PLATE, "reset": HAND_WORK}, "place": {"building": "drone_hub"}, "reward": {"iron_plate": 6}},
	{"id": "build_garden", "chapter": 2, "title": "Build a garden plot",
		"hint": "Press {build}, Make, Garden plot. Wild plants give seeds: face the plot, press {use} and pick a crop, then {use} again when ripe.",
		"check": {"kind": "build", "id": "garden_plot"}},

	{"id": "build_solar", "chapter": 3, "title": "Build 2 solar panels", "count": 2,
		"hint": "Press {build}, Power, Solar panel (6 rock, 9 iron plate). Sunny zones ({toggle_zones}) give a bonus.",
		"check": {"kind": "build", "id": "solar"}},
	{"id": "build_battery", "chapter": 3, "title": "Build a crystal battery",
		"hint": "Press {build}, Power, Crystal battery (4 crystal, 4 iron plate). Crystal is the orange gem rock in the golden highlands.",
		"check": {"kind": "build", "id": "battery"}},
	{"id": "build_turbine", "chapter": 3, "title": "Build a wind turbine",
		"hint": "Press {build}, Power, Wind turbine (6 iron plate, 4 copper wire from a smelter). It makes power day and night, more in a dust storm.",
		"check": {"kind": "build", "id": "wind_turbine"}},
	{"id": "night_power", "chapter": 3, "title": "Keep power above half through a night",
		"hint": "Solar stops at night. Batteries carry the grid from 20:00 to 05:00.",
		"check": {"kind": "event", "name": "night_powered"}},
	{"id": "storm_survived", "chapter": 3, "title": "Survive your first dust storm with batteries",
		"hint": "A storm cuts solar output by 70% for most of a day and is announced half a day ahead. Build batteries and keep power above half.",
		"harmless_hint": "A dust storm is announced half a day ahead and slows nothing here. Build batteries and keep power above half.",
		"check": {"kind": "event", "name": "storm_survived"}, "called": "dust_storm", "reward": {"regolith": 6}},

	{"id": "first_glass", "chapter": 4, "title": "Make glass",
		"hint": "Smelter recipe Glass: 2 rock and 1 salt.",
		"check": {"kind": "make", "item": "glass"}, "place": {"maker": "glass"}},
	{"id": "build_refinery", "chapter": 4, "title": "Build a refinery",
		"hint": "Needs glass first. Press {build}, Make, Refinery.",
		"check": {"kind": "build", "id": "refinery"}},
	{"id": "build_fabricator", "chapter": 4, "title": "Build a fabricator",
		"hint": "Needs copper wire from a smelter. Press {build}, Make, Fabricator.",
		"check": {"kind": "build", "id": "fabricator"}},
	{"id": "first_circuit", "chapter": 4, "title": "Make a circuit",
		"hint": "Fabricator recipe Circuit: 3 copper wire, 1 gold bar and 1 glass.",
		"check": {"kind": "make", "item": "circuit"}, "place": {"maker": "circuit"}, "reward": {"circuit": 2}},
	{"id": "build_extractor", "chapter": 4, "title": "Build a vein extractor in a vein zone",
		"hint": "Needs aluminium. Press {toggle_zones} to find a vein zone, then {build}, Gather, Vein extractor.",
		"check": {"kind": "build", "id": "vein_extractor"}},

	{"id": "build_dome", "chapter": 5, "title": "Build a grow dome",
		"hint": "Press {build}, Make, Grow dome. Fertile ground ({toggle_zones}) grows faster.",
		"check": {"kind": "build", "id": "grow_dome"}},
	{"id": "first_biomass", "chapter": 5, "title": "Make biomass",
		"hint": "Hold {use} facing a lake to collect water, then face the grow dome, press {use} and pick water.",
		"check": {"kind": "make", "item": "biomass"}, "place": {"maker": "biomass"}},
	{"id": "build_habitat", "chapter": 5, "title": "Build a habitat dome",
		"hint": "Needs frames from the fabricator. Press {build}, Base, Habitat dome.",
		"check": {"kind": "build", "id": "habitat"}},
	{"id": "first_settler", "chapter": 5, "title": "Welcome your first settler",
		"hint": "Settlers arrive in the morning once a habitat has food.",
		"check": {"kind": "event", "name": "settler_arrived"}},
	{"id": "build_second_habitat", "chapter": 5, "title": "Build a second habitat dome", "count": 2,
		"hint": "Press {build}, Base, Habitat dome again. Each one has 2 beds.",
		"check": {"kind": "build", "id": "habitat"}},
	{"id": "three_settlers", "chapter": 5, "title": "Grow the colony to 3 settlers", "count": 3,
		"hint": "Each habitat has 2 beds. Build more homes and keep them fed.",
		"check": {"kind": "settlers"}},
	{"id": "first_wish", "chapter": 5, "title": "Do something a settler asked for", "medal": "first_wish",
		"hint": "A heart shows over a settler who has a wish.",
		"check": {"kind": "event", "name": "wish_granted"}},

	{"id": "build_spire", "chapter": 6, "title": "Repair the base of the Signal spire",
		"hint": "Go to the broken spire near the crash pod and press {use}.",
		"check": {"kind": "spire_base"}, "place": {"building": "signal_spire"}},
	{"id": "send_signal", "chapter": 6, "title": "Send the signal",
		"hint": "Deliver every part to the spire, then keep the power on while it charges.",
		"check": {"kind": "event", "name": "signal_sent"}, "place": {"building": "signal_spire"}},

	{"id": "build_third_habitat", "chapter": 7, "title": "Build a third habitat dome", "count": 3,
		"hint": "Press {build}, Base, Habitat dome. Two settlers can arrive a day now, so they need the beds.",
		"check": {"kind": "build", "id": "habitat"}},
	{"id": "six_settlers", "chapter": 7, "title": "Grow the colony to 6 settlers", "count": 6,
		"hint": "Two settlers can arrive a day now. Build a habitat for every 2 and keep their pantries stocked with biomass.",
		"check": {"kind": "settlers"}},

	{"id": "build_cottage", "chapter": 8, "title": "Raise a Cottage",
		"hint": "Face a habitat dome and press {prev} to make it a Cottage (6 glass, 10 iron plate).",
		"check": {"kind": "build", "id": "cottage"}, "place": {"building": "habitat"}},
	{"id": "raise_lodge", "chapter": 8, "title": "Raise a Lodge",
		"hint": "Face a Cottage and press {prev} to make it a Lodge (6 frame, 4 circuit). It grows one cell to the right.",
		"check": {"kind": "build", "id": "lodge"}},
	{"id": "build_bonfire", "chapter": 8, "title": "Build a bonfire",
		"hint": "Press {build}, Base, Bonfire (8 wood, 6 rock). With 3 settlers, they hold a festival there at 18:00 every 10th day.",
		"check": {"kind": "build", "id": "bonfire"}},

]

## The required goals of each chapter when finished chapters were first saved (#927), to tell which chapters a save from
## before that had finished. Frozen: never change it along with GOALS, ids that no longer exist included.
const REQUIRED_BEFORE_CLOSING: Array[Array] = [
	["mine_regolith", "mine_iron", "build_smelter", "first_plate"],
	["build_drill", "build_hub", "auto_plates", "build_crate"],
	["build_solar", "build_battery", "night_power", "storm_survived", "turbine_storm", "zones"],
	["build_refinery", "first_glass", "build_fabricator", "first_circuit", "aurora_charge", "build_extractor"],
	["build_dome", "build_habitat", "first_settler", "three_settlers"],
	["build_spire", "send_signal"],
	["six_settlers", "plate_day", "stock_plates", "storm_stocked"],
	["meteor_found", "bloom_dome", "circuit_day", "ten_settlers", "raise_lodge", "hold_festival"],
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


## The buildings this goal asks you to build (checks `build`, `build_any` and `spire_base`), else none.
static func buildings_of(g: Dictionary) -> Array[String]:
	var out: Array[String] = []
	match str(g.check.kind):
		"build":
			out.append(str(g.check.id))
		"build_any":
			out.assign(g.check.ids)
		"spire_base":
			out.append(SignalSpire.ID)
	return out


static func is_optional(g: Dictionary) -> bool:
	return g.has("called") and not Weather.has_calls()


## Where goal `g` happens, {} when it has no place in the world.
static func place_of(g: Dictionary) -> Dictionary:
	return g.get("place", {})


## How many of this goal are needed.
static func count_of(g: Dictionary) -> int:
	return int(g.get("count", 1))


## Does a counter check (collect, make or event) count this happening? `key` is the item or event name.
## Shared by the colony log and the bulletin board.
static func counts(check: Dictionary, kind: String, key: String) -> bool:
	return check.kind == kind and check.get("name" if kind == "event" else "item") == key


## The hint of goal `g` as this run feels it: `harmless_hint` replaces it when storms slow nothing (Creative).
static func hint_of(g: Dictionary) -> String:
	var hint: String = g.get("hint", "")
	return hint if Weather.storm_slows() else str(g.get("harmless_hint", hint))


## What finishing goal `g` pays in this run: nothing when the rules turn goal rewards off (Creative).
static func reward_of(g: Dictionary) -> Dictionary:
	return g.get("reward", {}) if GameRules.has_goal_rewards(GameSession.rules) else {}


## "6 iron plate" style text for a reward bundle.
static func reward_text(reward: Dictionary) -> String:
	var parts: PackedStringArray = []
	for item: String in reward:
		parts.append("%d %s" % [reward[item], Items.item_name(item).to_lower()])
	return ", ".join(parts)
