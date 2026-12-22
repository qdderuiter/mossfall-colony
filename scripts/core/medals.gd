class_name Medals
## Small collectable achievements shown as pins on the colony log's shelf.
## Pure data; GoalTracker checks and saves them alongside colony log goals.
## Row: id, name, text, check, hidden (bool). Hidden medals show no text until earned.

const VALID_CHECKS: Array[String] = [
	"collect", "make", "build", "build_any", "settlers", "stock", "mood", "daily",
	"event", "fish_rare", "fish_all", "finds", "goals", "day",
]

const MEDALS: Array[Dictionary] = [
	# --- Visible milestones (20) ---
	{"id": "first_light", "name": "First light", "text": "Build your first solar panel.",
		"check": {"kind": "build", "id": "solar"}, "hidden": false},
	{"id": "ten_lamps", "name": "Ten lamps", "text": "Light the colony with ten lamp posts.",
		"check": {"kind": "build", "id": "lamp_post", "count": 10}, "hidden": false},
	{"id": "first_rock", "name": "Rock hound", "text": "Mine 50 rock.",
		"check": {"kind": "collect", "item": "regolith", "count": 50}, "hidden": false},
	{"id": "iron_age", "name": "Iron age", "text": "Smelt 10 iron plates.",
		"check": {"kind": "make", "item": "iron_plate", "count": 10}, "hidden": false},
	{"id": "glass_maker", "name": "Clear view", "text": "Make your first piece of glass.",
		"check": {"kind": "make", "item": "glass", "count": 1}, "hidden": false},
	{"id": "wired_up", "name": "Wired up", "text": "Make a circuit in a fabricator.",
		"check": {"kind": "make", "item": "circuit", "count": 1}, "hidden": false},
	{"id": "home_sweet_home", "name": "Home sweet home", "text": "Build your first habitat dome.",
		"check": {"kind": "build", "id": "habitat"}, "hidden": false},
	{"id": "cozy_village", "name": "Cozy village", "text": "Grow the colony to 5 settlers.",
		"check": {"kind": "settlers", "count": 5}, "hidden": false},
	{"id": "full_house", "name": "Full house", "text": "Grow the colony to 10 settlers.",
		"check": {"kind": "settlers", "count": 10}, "hidden": false},
	{"id": "first_harvest", "name": "Green thumb", "text": "Harvest your first garden crop.",
		"check": {"kind": "event", "name": "harvest"}, "hidden": false},
	{"id": "battery_bank", "name": "Bottled sunlight", "text": "Build a crystal battery.",
		"check": {"kind": "build", "id": "battery"}, "hidden": false},
	{"id": "wind_rider", "name": "Wind rider", "text": "Build a wind turbine.",
		"check": {"kind": "build", "id": "wind_turbine"}, "hidden": false},
	{"id": "drone_crew", "name": "Drone crew", "text": "Have drones deliver 50 items.",
		"check": {"kind": "event", "name": "drone_delivery", "count": 50}, "hidden": false},
	{"id": "park_bench", "name": "Take a seat", "text": "Place 3 benches for the settlers.",
		"check": {"kind": "build", "id": "bench", "count": 3}, "hidden": false},
	{"id": "happy_days", "name": "Happy days", "text": "Keep colony mood above 7.",
		"check": {"kind": "mood", "above": 7}, "hidden": false},
	{"id": "well_stocked", "name": "Well stocked", "text": "Store 100 iron plates in crates or silos.",
		"check": {"kind": "stock", "item": "iron_plate", "count": 100}, "hidden": false},
	{"id": "rare_fish", "name": "Caught a rare fish", "text": "Reel in a rare species from the deep.",
		"check": {"kind": "fish_rare", "count": 1}, "hidden": false},
	{"id": "first_wish", "name": "Wishmaker", "text": "Grant a settler's wish.",
		"check": {"kind": "event", "name": "wish_granted"}, "hidden": false},
	{"id": "settled_in", "name": "Settled in", "text": "Finish 5 colony log goals.",
		"check": {"kind": "goals", "count": 5}, "hidden": false},
	{"id": "long_stay", "name": "Ten dawns", "text": "Reach day 10 on the colony.",
		"check": {"kind": "day", "count": 10}, "hidden": false},

	# --- Hidden milestones (13) ---
	{"id": "first_find", "name": "Curiosity", "text": "Uncover a hidden find.",
		"check": {"kind": "finds", "count": 1}, "hidden": true},
	{"id": "relic_hunter", "name": "Relic hunter", "text": "Uncover 5 hidden finds.",
		"check": {"kind": "finds", "count": 5}, "hidden": true},
	{"id": "night_owl", "name": "Night owl", "text": "Keep power above half through a night.",
		"check": {"kind": "event", "name": "night_powered"}, "hidden": true},
	{"id": "storm_chaser", "name": "Storm chaser", "text": "Survive a dust storm with batteries.",
		"check": {"kind": "event", "name": "storm_survived"}, "hidden": true},
	{"id": "aurora_gazer", "name": "Aurora gazer", "text": "Let an aurora night charge a battery.",
		"check": {"kind": "event", "name": "aurora_seen"}, "hidden": true},
	{"id": "meteor_miner", "name": "Starfall", "text": "Mine a meteor deposit.",
		"check": {"kind": "event", "name": "meteor_mined"}, "hidden": true},
	{"id": "tuner", "name": "Fine tuned", "text": "Tune a machine with a crystal.",
		"check": {"kind": "event", "name": "machine_tuned"}, "hidden": true},
	{"id": "party_host", "name": "Bonfire night", "text": "Hold a colony festival.",
		"check": {"kind": "event", "name": "festival_held"}, "hidden": true},
	{"id": "master_angler", "name": "Master angler", "text": "Catch every kind of fish.",
		"check": {"kind": "fish_all"}, "hidden": true},
	{"id": "signal_sent", "name": "Hello out there", "text": "Send the Signal spire transmission.",
		"check": {"kind": "event", "name": "signal_sent"}, "hidden": true},
	{"id": "comet_wisher", "name": "Comet wisher", "text": "Be there for a comet night.",
		"check": {"kind": "event", "name": "comet_seen"}, "hidden": true},
	{"id": "midday_dusk", "name": "Midday dusk", "text": "Be there for an eclipse.",
		"check": {"kind": "event", "name": "eclipse_seen"}, "hidden": true},
	{"id": "star_bather", "name": "Star bather", "text": "Be there for a star rain.",
		"check": {"kind": "event", "name": "star_rain_seen"}, "hidden": true},
]


## The medal row with this id ({} if there is none).
static func row(id: String) -> Dictionary:
	for m: Dictionary in MEDALS:
		if str(m.id) == id:
			return m
	return {}


static func is_hidden(m: Dictionary) -> bool:
	return bool(m.get("hidden", false))


static func hidden_count() -> int:
	var n := 0
	for m: Dictionary in MEDALS:
		if is_hidden(m):
			n += 1
	return n


## How many units this medal requires (defaults to 1).
static func count_of(m: Dictionary) -> int:
	var c: Dictionary = m.check
	return int(c.get("count", 1))


## Name safe for UI display; hidden unearned medals expose no text.
static func display_name(m: Dictionary, earned: bool) -> String:
	if is_hidden(m) and not earned:
		return ""
	return str(m.name)


## Description safe for UI display; hidden unearned medals expose no text.
static func display_text(m: Dictionary, earned: bool) -> String:
	if is_hidden(m) and not earned:
		return ""
	return str(m.text)


## Tooltip text safe for UI display; "" when hidden and unearned.
static func tooltip_for(m: Dictionary, earned: bool) -> String:
	if is_hidden(m) and not earned:
		return ""
	return "%s — %s" % [str(m.name), str(m.text)]
