class_name VeinExtractor
extends Building
## Sits in a vein zone and mines the zone's ore forever into its own storage.

const INTERVAL := 1.5  # game seconds per ore
const CAPACITY := 40

var ore := "iron"  # deposit type of the vein this stands in
var _timer := 0.0


func _on_setup() -> void:
	ore = world.gen.zone_at(cell).get("ore", "iron")
	storage = Inventory.new(1)
	box_height = 44.0


func item_id() -> String:
	return Items.DEPOSITS[ore].item


func is_full() -> bool:
	return storage.count(item_id()) >= CAPACITY


func _save_fields() -> Dictionary:
	return {"ore": ore, "timer": _timer}


func _load_fields(d: Dictionary) -> void:
	ore = d.get("ore", ore)
	_timer = float(d.get("timer", 0.0))


func can_be_tended() -> bool:
	return true


func _tick(dt: float) -> void:
	if is_full():
		return
	_timer += dt * power_ratio() * tend_mult()
	while _timer >= INTERVAL:
		_timer -= INTERVAL
		storage.add(item_id())
		if world:
			world.note_item(item_id())


func interact(player: Player) -> String:
	var have := storage.count(item_id())
	if have == 0:
		return "Extractor is still working"
	var left := player.inventory.add(item_id(), have)
	storage.remove(item_id(), have - left)
	return "Took %d %s" % [have - left, Items.item_name(item_id())] if have > left else "Inventory full"


func info_text() -> String:
	var zone := world.gen.zone_at(cell)
	return "Vein extractor (%s): %d/%d %s%s" % [zone.get("name", "vein"), storage.count(item_id()), CAPACITY,
		Items.item_name(item_id()).to_lower(), "  FULL" if is_full() else ""]
