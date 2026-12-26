class_name ShorePump
extends Building
## Pumps water from the lake it stands beside into its own tank. Use to collect.

static var INTERVAL: float:  # game seconds per water at full power
	get:
		return Tuning.num("pump_interval")
const CAPACITY := 30

var _timer := 0.0


func _on_setup() -> void:
	storage = Inventory.new(1)


func _save_fields() -> Dictionary:
	return {"timer": _timer}


func _load_fields(d: Dictionary) -> void:
	_timer = float(d.get("timer", 0.0))


func can_be_tended() -> bool:
	return true


## Speed multiplier from the ground: +50% in a spring zone. 1 = no bonus.
func rate_mult() -> float:
	return zone_mult


func is_full() -> bool:
	return storage.count("water") >= CAPACITY


## What the bottleneck view shows over it (#917): BOLT_SIGN without power, else water while the tank is full, else "".
func bottleneck_sign() -> String:
	return BOLT_SIGN if power_ratio() <= 0.0 else "water" if is_full() else ""


func rain_refill(amount: int) -> void:
	storage.add("water", mini(amount, CAPACITY - storage.count("water")))


func _tick(dt: float) -> void:
	if is_full():
		_timer = 0.0
		return
	_timer += dt * power_ratio() * rate_mult() * tend_mult()
	while _timer >= INTERVAL and not is_full():
		_timer -= INTERVAL
		storage.add("water")


func interact(player: Player) -> String:
	return collect_output(player, "water", "The pump tank is empty", "water")


func info_text() -> String:
	var bonus := bonus_text()
	return "Shore pump: %d/%d water%s" % [storage.count("water"), CAPACITY, "  (%s)" % bonus if bonus != "" else ""]
