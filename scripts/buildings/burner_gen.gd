class_name BurnerGen
extends Building
## Burns coal, wood or biofuel for power. The load key loads fuel. It burns whenever it has fuel.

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


## What the bottleneck view shows over it (#917): the first fuel while it has none, else "".
func bottleneck_sign() -> String:
	return "" if is_burning() else str(FUELS.keys()[0])


func power_output() -> float:
	return POWER if is_burning() else 0.0


func _tick(dt: float) -> void:
	var remaining := dt
	while remaining > 0.0:
		if _left <= 0.0 and not _light_next():
			return
		var burn := minf(_left, remaining)
		_left -= burn
		remaining -= burn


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


## A burner makes nothing to take.
func interact(player: Player) -> String:
	return InputSetup.with_keys("Nothing to take. {load} loads coal, wood or biofuel")


func use_hint(player: Player) -> String:
	if fuel_count() >= MAX_FUEL:
		return ""
	var carried := FUELS.keys().filter(func(item: String) -> bool: return player.inventory.count(item) > 0)
	var names := carried.map(func(item: String) -> String: return Items.item_name(item).to_lower())
	return InputSetup.with_keys("{load}: load %s" % ", ".join(names)) if not names.is_empty() else ""


func load_interact(player: Player) -> String:
	var parts: PackedStringArray = []
	for item: String in FUELS:
		var n := mini(player.inventory.count(item), MAX_FUEL - fuel_count())
		if n > 0:
			deliver(item, player.inventory.remove(item, n))
			parts.append("%d %s" % [n, Items.item_name(item)])
	return "Loaded " + ", ".join(parts) if not parts.is_empty() else "Bring coal, wood or biofuel"


func info_text() -> String:
	if not is_burning():
		return "Burner: no fuel (coal, wood or biofuel)"
	var parts: PackedStringArray = []
	for item: String in FUELS:
		if fuel.get(item, 0) > 0:
			parts.append("%s %d" % [item, fuel[item]])
	return "Burner: %s, %d s left" % [", ".join(parts) if not parts.is_empty() else "last unit", ceili(_left)]
