class_name Trade
extends RefCounted
## The orbital trade ship (#199): when it lands, what it offers and what the colony bought. The visit days and
## usual offers follow from the seed and the day, so only the ship's own item, the traded offers and bought upgrades
## are saved. Needs a TradePad on the map. Game logic only; TradeShipView draws the ship and TradeDialog the offers.

## An offer was accepted, or the saved state was loaded.
signal changed

const WORLD_PART := {"key": "trade", "setup": [World.Setup.BEFORE_MAP, 40],
	"tick": [World.Tick.ON_HOST, 20, World.Clock.REAL],
	"phase": World.Phase.AFTER_BUILDINGS, "order": 50, "default": {},
	"shape": {}}
const PAD_ID := "trade_pad"
const VISIT_EVERY_DAYS := 2  # days 2, 4, 6 ...
const ARRIVAL_HOUR := 8.0
const STAY_HOURS := 12.0
const OFFERS_MIN := 3
const OFFERS_MAX := 4
const SEED_FACTOR := 5851  # spreads neighbouring world seeds apart in the offer dice
const DRONE_SPEED := "drone_speed"
const DRONE_SPEED_MULT := 1.2
## Upgrade id -> what the trade screen calls it. An upgrade is bought once and then holds for good.
const UPGRADES := {DRONE_SPEED: "Faster drones (+20%)"}
## Each offer takes `give` from the bag and returns `get`, or fits `upgrade`.
const TRADE_OFFERS: Array[Dictionary] = [
	{"id": "plates_for_circuits", "give": {"iron_plate": 30}, "get": {"circuit": 4}},
	{"id": "glass_for_lens", "give": {"glass": 20}, "get": {"focus_lens": 1}},
	{"id": "rock_for_plates", "give": {"regolith": 40}, "get": {"iron_plate": 10}},
	{"id": "wood_for_glass", "give": {"wood": 20}, "get": {"glass": 8}},
	{"id": "circuits_for_azure", "give": {"circuit": 4}, "get": {"crystal_azure": 2}},
	{"id": "biomass_for_seeds", "give": {"biomass": 20}, "get": {"sun_bean_seed": 5}},
	{"id": "wire_for_cells", "give": {"copper_wire": 20}, "get": {"power_cell": 2}},
	{"id": "crystal_for_pellet", "give": {"crystal": 10}, "get": {"isotope_pellet": 1}},
	{"id": "drone_speed", "give": {"circuit": 6, "power_cell": 2}, "upgrade": DRONE_SPEED},
]
## What exists nowhere else (#940). Every visit has one of these after the usual offers.
const SHIP_ONLY: Array[Dictionary] = [
	{"id": "prism_crystal", "give": {"crystal": 12, "circuit": 4}, "get": {Items.CRYSTAL_PRISM: 1}, "ship_only": true},
	{"id": "orbital_chart", "give": {"copper_wire": 15, "circuit": 2}, "get": {Items.ORBITAL_CHART: 1}, "ship_only": true},
	{"id": "recall_flare", "give": {"power_cell": 2}, "get": {Items.RECALL_FLARE: 1}, "ship_only": true},
]

var world: World
var upgrades := {}  # upgrade id -> day it was bought
var _taken := {}  # offer id -> true, for the visit of `_taken_day`
var _taken_day := 0
var _special := {}  # the SHIP_ONLY offer of `_special_day`
var _special_day := 0


func setup(p_world: World) -> void:
	world = p_world


static func is_visit_day(day: int) -> bool:
	return day % VISIT_EVERY_DAYS == 0


## Is a ship due at `hour` (0..24) of `day`, given a pad to land on?
static func is_visit_time(day: int, hour: float) -> bool:
	return is_visit_day(day) and hour >= ARRIVAL_HOUR and hour < ARRIVAL_HOUR + STAY_HOURS


func pad() -> TradePad:
	return world.find_building(PAD_ID) as TradePad


func is_visiting() -> bool:
	return pad() != null and is_visit_time(GameClock.day_number(), GameClock.time_of_day() * 24.0)


## The day of the next landing, today included while the ship is not due yet.
func next_visit_day() -> int:
	var day := GameClock.day_number()
	if is_visit_day(day) and GameClock.time_of_day() * 24.0 < ARRIVAL_HOUR:
		return day
	return day + VISIT_EVERY_DAYS - day % VISIT_EVERY_DAYS


## Host, every tick: picks the ship's own item as it lands, so no site mapped later that day can change it.
func update(_delta := 0.0) -> void:
	if is_visiting():
		_pick_special()


## Today's offers, the same all visit, with the one from SHIP_ONLY last. An upgrade bought on an earlier day is no longer offered.
func offers() -> Array[Dictionary]:
	var day := GameClock.day_number()
	var pool := TRADE_OFFERS.filter(func(o: Dictionary) -> bool:
		return not o.has("upgrade") or int(upgrades.get(o.upgrade, day)) >= day)
	var rng := RandomNumberGenerator.new()
	rng.seed = world.gen.seed_value * SEED_FACTOR + day
	var wanted := rng.randi_range(OFFERS_MIN, OFFERS_MAX)
	var out: Array[Dictionary] = []
	while out.size() < wanted and not pool.is_empty():
		out.append(pool.pop_at(rng.randi() % pool.size()))
	_pick_special()
	out.append(_special)
	return out


## Picks today's SHIP_ONLY offer, once a day. The chart takes part only while there is a site left to map.
func _pick_special() -> void:
	var day := GameClock.day_number()
	if _special_day == day:
		return
	var pool := SHIP_ONLY.filter(func(o: Dictionary) -> bool:
		return o.id != Items.ORBITAL_CHART or world.poi.nearest_unmapped(world.gen.spawn_cell) != Player.NO_CELL)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world.gen.seed_value, SEED_FACTOR, day])
	_special = pool[rng.randi() % pool.size()]
	_special_day = day


func is_taken(offer_id: String) -> bool:
	return _taken_day == GameClock.day_number() and _taken.has(offer_id)


## Why `offer` can't be accepted with `bag`, "" when it can.
func refusal(offer: Dictionary, bag: Inventory) -> String:
	if is_taken(offer.id):
		return "Already traded"
	for item: String in offer.give:
		if bag.count(item) < int(offer.give[item]):
			return "Not enough " + Items.item_name(item)
	var trial := Inventory.new(bag.slots.size())
	trial.from_save(bag.to_save())
	return "" if _swap(offer, trial) else "No room in your bag"


## Accepts today's offer number `index` out of `bag`. Returns what to tell the player.
func accept(index: int, bag: Inventory) -> String:
	if not is_visiting():
		return "The trade ship has left"
	var list := offers()
	if index < 0 or index >= list.size():
		return ""
	var offer := list[index]
	var why := refusal(offer, bag)
	if why != "":
		return why
	_swap(offer, bag)
	var day := GameClock.day_number()
	if _taken_day != day:
		_taken.clear()
		_taken_day = day
	_taken[offer.id] = true
	if offer.has("upgrade"):
		upgrades[offer.upgrade] = day
	for item: String in offer.get("get", {}):
		world.note_item(item)
	changed.emit()
	return "Traded %s for %s" % [amounts_text(offer.give), reward_text(offer)]


## Moves the items of `offer` in `bag`; false when what comes back does not fit.
static func _swap(offer: Dictionary, bag: Inventory) -> bool:
	for item: String in offer.give:
		bag.remove(item, int(offer.give[item]))
	var fits := true
	for item: String in offer.get("get", {}):
		fits = bag.add(item, int(offer.get[item])) == 0 and fits
	return fits


static func amounts_text(amounts: Dictionary) -> String:
	var parts: PackedStringArray = []
	for item: String in amounts:
		parts.append("%d %s" % [int(amounts[item]), Items.item_name(item)])
	return ", ".join(parts)


static func reward_text(offer: Dictionary) -> String:
	return UPGRADES[offer.upgrade] if offer.has("upgrade") else amounts_text(offer["get"])


func drone_speed_mult() -> float:
	return DRONE_SPEED_MULT if upgrades.has(DRONE_SPEED) else 1.0


func to_save() -> Dictionary:
	return {"upgrades": upgrades.duplicate(), "day": _taken_day, "taken": _taken.keys(),
		"special": _special.get("id", ""), "special_day": _special_day}


## Older saves have none: nothing traded and no upgrades.
func from_save(d: Dictionary) -> void:
	upgrades.clear()
	var saved: Dictionary = d.get("upgrades", {})
	for id: String in saved:
		upgrades[id] = int(saved[id])
	_taken_day = int(d.get("day", 0))
	_taken.clear()
	for id: String in d.get("taken", []):
		_taken[id] = true
	_special = {}
	_special_day = 0  # an unknown item is picked again
	for o in SHIP_ONLY:
		if o.id == str(d.get("special", "")):
			_special = o
			_special_day = int(d.get("special_day", 0))
	changed.emit()
