class_name Rover
extends Building
## A parked rover (#197): a 2x2 building with a trunk. Use drives off with it (see RoverDrive), which takes it off the
## map until the driver gets out. The load key stores what you carry and Q takes it all back.

const ID := "rover"
const KIT := "rover_kit"  # the fabricator item the rover is built from
const TRUNK_SLOTS := 16

var boarding := false  # set while a driver takes it off the map, so that does not sound like a removal


func _on_setup() -> void:
	storage = Inventory.new(TRUNK_SLOTS)


func interact(player: Player) -> String:
	return player.rover.enter(player, self)


func load_interact(player: Player) -> String:
	if player.inventory.slots.all(func(s: Variant) -> bool: return s == null):
		return "Nothing to store"
	var moved := player.inventory.transfer_all_to(storage)
	return "Stored %d items in the rover" % moved if moved > 0 else "The rover's trunk is full"


func prev_interact(player: Player) -> String:
	if storage.slots.all(func(s: Variant) -> bool: return s == null):
		return "The rover's trunk is empty"
	var moved := storage.transfer_all_to(player.inventory)
	return "Took %d items from the rover" % moved if moved > 0 else "Inventory full"


func use_hint(player: Player) -> String:
	return InputSetup.with_keys(HINT_SEPARATOR.join(["{use}: drive", "{load}: store", "{prev}: take"]), player)


func info_text() -> String:
	return "Rover: " + storage_text()


## The placeholder model has no accent to paint.
func can_paint() -> bool:
	return false


## Drones leave the trunk alone.
func has_output() -> bool:
	return false


func stopgap_model() -> Node3D:
	return RoverModel.new()
