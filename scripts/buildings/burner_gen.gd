class_name BurnerGen
extends Building
## Burns coal, wood or biofuel for power. Use opens its panel; the load key is a shortcut that loads every fuel you
## carry. It burns whenever it has fuel.

## Game seconds one unit of each fuel burns.
static var FUELS: Dictionary:
	get:
		return {"coal": Tuning.num("coal_burn"), "wood": 15.0, "biofuel": 60.0}
static var POWER: float:
	get:
		return Tuning.num("burner_power")
const MAX_FUEL := 20  # units waiting in the hopper, all fuels together

var fuel := {}  # fuel item -> units in the hopper (not counting the one burning)
var _left := 0.0  # game seconds left on the unit burning now
var _burning := ""


func _save_fields() -> Dictionary:
	return {"fuel": fuel.duplicate(), "left": _left, "burning": _burning}


func _load_fields(d: Dictionary) -> void:
	fuel = Building.counts_from(d.get("fuel", {}))
	_left = float(d.get("left", 0.0))
	_burning = d.get("burning", "")


func fuel_count() -> int:
	var n := 0
	for item: String in fuel:
		n += fuel[item]
	return n


func is_burning() -> bool:
	return _left > 0.0 or fuel_count() > 0


## What the bottleneck view shows over it (#917), at any distance: its warning sign.
func bottleneck_sign() -> String:
	return warning_sign()


func power_output() -> float:
	return POWER if is_burning() else 0.0


## Game seconds until it runs out: the unit burning now and all the hopper holds.
func seconds_left() -> int:
	var total := _left
	for item: String in fuel:
		total += fuel[item] * float(FUELS[item])
	return ceili(total)


## The item its warning sign shows: coal without fuel, else "".
func warning_sign() -> String:
	return "" if is_burning() else "coal"


func _tick(dt: float) -> void:
	var remaining := dt
	while remaining > 0.0:
		if _left <= 0.0 and not _light_next():
			return
		var burn := minf(_left, remaining)
		_left -= burn
		remaining -= burn


## A co-op client: the unit burning now runs down between the host's updates.
func _run_clocks(dt: float) -> void:
	_left = maxf(_left - dt, 0.0)


## Takes one unit from the hopper (FUELS order) and starts burning it. False when the hopper is empty.
func _light_next() -> bool:
	for item: String in FUELS:
		if fuel.get(item, 0) > 0:
			fuel[item] -= 1
			_burning = item
			_left = FUELS[item]
			return true
	_burning = ""
	return false


func accepts_delivery(item: String) -> bool:
	return FUELS.has(item) and fuel_count() < MAX_FUEL


func deliver(item: String, amount: int) -> int:
	if not FUELS.has(item):
		return amount
	var put := mini(amount, MAX_FUEL - fuel_count())
	fuel[item] = fuel.get(item, 0) + put
	return amount - put


func use_hint(player: Player) -> String:
	if fuel_count() >= MAX_FUEL:
		return ""
	var carried := FUELS.keys().filter(func(item: String) -> bool: return player.inventory.count(item) > 0)
	var names := carried.map(func(item: String) -> String: return Items.item_name(item).to_lower())
	return InputSetup.with_keys("{use}: open to load %s" % ", ".join(names)) if not names.is_empty() else ""


func load_interact(player: Player) -> String:
	var parts: PackedStringArray = []
	for item: String in FUELS:
		var n := load_fuel(player, item)
		if n > 0:
			parts.append("%d %s" % [n, Items.item_name(item)])
	return "Loaded " + ", ".join(parts) if not parts.is_empty() else "Bring coal, wood or biofuel"


## Moves as much of fuel `item` from the bag into the hopper as fits. Returns how much that was.
func load_fuel(player: Player, item: String) -> int:
	var n := mini(player.inventory.count(item), MAX_FUEL - fuel_count())
	if n > 0:
		deliver(item, player.inventory.remove(item, n))
	return n


func info_text() -> String:
	if not is_burning():
		return "Burner: no fuel (coal, wood or biofuel)"
	var parts: PackedStringArray = []
	for item: String in FUELS:
		if fuel.get(item, 0) > 0:
			parts.append("%s %d" % [item, fuel[item]])
	return "Burner: %s, %d s left" % [", ".join(parts) if not parts.is_empty() else "last unit", ceili(_left)]
