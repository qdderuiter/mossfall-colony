class_name ShorePump
extends Building
## Pumps water from the lake it stands beside into its own tank. Use to collect.

const INTERVAL := 2.0  # game seconds per water at full power
const CAPACITY := 30

var _timer := 0.0


func _on_setup() -> void:
	storage = Inventory.new(1)
	box_height = 30.0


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


func _tick(dt: float) -> void:
	if is_full():
		_timer = 0.0
		return
	_timer += dt * power_ratio() * rate_mult() * tend_mult()
	while _timer >= INTERVAL and not is_full():
		_timer -= INTERVAL
		storage.add("water")


func interact(player: Player) -> String:
	var have := storage.count("water")
	if have == 0:
		return "The pump tank is empty"
	var left := player.inventory.add("water", have)
	storage.remove("water", have - left)
	return "Took %d water" % (have - left) if have > left else "Inventory full"


func info_text() -> String:
	var bonus := bonus_text()
	return "Shore pump: %d/%d water%s" % [storage.count("water"), CAPACITY, "  (%s)" % bonus if bonus != "" else ""]


func _draw() -> void:
	draw_box(Buildings.def(id).color, box_height, 40, 26)
