extends Building
## Turns iron ore into iron plates. Use to collect plates and load ore.

const INTERVAL := 3.0
const MAX_ORE := 50
const MAX_PLATES := 50

var ore := 0
var _timer := 0.0


func _on_setup() -> void:
	storage = Inventory.new(1)
	box_height = 40.0


func working() -> bool:
	return ore > 0 and storage.count("iron_plate") < MAX_PLATES


func _tick(dt: float) -> void:
	if not working():
		_timer = 0.0
		return
	_timer += dt * power_ratio()
	if _timer >= INTERVAL:
		_timer -= INTERVAL
		ore -= 1
		storage.add("iron_plate")


func interact(player: Player) -> String:
	var msgs: PackedStringArray = []
	var plates := storage.count("iron_plate")
	if plates > 0:
		var left := player.inventory.add("iron_plate", plates)
		storage.remove("iron_plate", plates - left)
		if plates > left:
			msgs.append("Took %d iron plates" % (plates - left))
	var load_n: int = min(player.inventory.count("iron_ore"), MAX_ORE - ore)
	if load_n > 0:
		ore += player.inventory.remove("iron_ore", load_n)
		msgs.append("Loaded %d iron ore" % load_n)
	return " / ".join(msgs) if not msgs.is_empty() else "Bring iron ore to smelt"


func accepts_delivery(item: String) -> bool:
	return item == "iron_ore" and ore < MAX_ORE


func deliver(item: String, amount: int) -> int:
	if item != "iron_ore":
		return amount
	var put: int = min(amount, MAX_ORE - ore)
	ore += put
	return amount - put


func info_text() -> String:
	return "Smelter: %d ore in, %d plates ready" % [ore, storage.count("iron_plate")]


func _draw() -> void:
	draw_box(Buildings.DEFS[id].color, box_height, 48, 30)
	# chimney and furnace mouth
	draw_rect(Rect2(10, -78, 10, 26), Color(0.3, 0.28, 0.32))
	var glow := Color(1.0, 0.55, 0.2) if working() else Color(0.25, 0.2, 0.2)
	if working():
		glow = glow.lightened(0.15 * sin(Time.get_ticks_msec() * 0.01))
	draw_rect(Rect2(-10, -8, 20, 14), glow)
