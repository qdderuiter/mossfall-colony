class_name VeinExtractor
extends Building
## Sits in a vein zone and mines the zone's ore forever into its own storage.

static var INTERVAL: float:  # game seconds per ore
	get:
		return Tuning.num("vein_interval")
const CAPACITY := 40

var ore := "iron"  # deposit type of the vein this stands in
var _timer := 0.0


func _on_setup() -> void:
	ore = world.gen.zone_at(cell).get("ore", "iron")
	storage = Inventory.new(1)


func item_id() -> String:
	return Items.DEPOSITS[ore].item


## PURITY key of the vein this stands in.
func purity() -> String:
	return world.gen.vein_purity_at(cell)


func is_full() -> bool:
	return storage.count(item_id()) >= CAPACITY


## What the bottleneck view shows over it (#917): BOLT_SIGN without power, else the ore while full, else "".
func bottleneck_sign() -> String:
	return BOLT_SIGN if power_ratio() <= 0.0 else item_id() if is_full() else ""


func hums() -> bool:
	return not is_full() and power_ratio() > 0.0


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
	_timer += dt * power_ratio() * tend_mult() * WorldGen.PURITY[purity()].mult
	while _timer >= INTERVAL:
		_timer -= INTERVAL
		storage.add(item_id())
		if world:
			world.note_item(item_id())
			if world.stats:
				world.stats.record_made(item_id())


func interact(player: Player) -> String:
	return collect_output(player, item_id(), "Extractor is still working")


func info_text() -> String:
	var zone := world.gen.zone_at(cell)
	return "Vein extractor (%s, %s x%.1f): %d/%d %s%s" % [zone.get("name", "vein"), purity(), WorldGen.PURITY[purity()].mult,
		storage.count(item_id()), CAPACITY, Items.item_name(item_id()).to_lower(), "  FULL" if is_full() else ""]
