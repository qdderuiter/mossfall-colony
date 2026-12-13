extends Building
## Storage crate. Use with items to put everything in; use with empty hands to take everything out.


func _on_setup() -> void:
	storage = Inventory.new(16)
	box_height = 22.0


## True when the player has no free slot, so Space should take rather than store.
func _hands_full(player: Player) -> bool:
	for slot in player.inventory.slots:
		if slot == null:
			return false
	return true


## "take" when there is stock and the hands are empty or full, "store" when the player carries
## something, "" when there is nothing to do.
func _use_mode(player: Player) -> String:
	var carries := false
	for slot in player.inventory.slots:
		if slot != null:
			carries = true
	var has_stock := false
	for slot in storage.slots:
		if slot != null:
			has_stock = true
	if has_stock and (not carries or _hands_full(player)):
		return "take"
	return "store" if carries else ""


func use_hint(player: Player) -> String:
	match _use_mode(player):
		"take":
			return "Space: take  (%s)" % storage_text()
		"store":
			return "Space: store what you carry"
	return "Empty. Drones fill it"


func interact(player: Player) -> String:
	var mode := _use_mode(player)
	var moved := 0
	if mode == "take":
		moved = storage.transfer_all_to(player.inventory)
		if moved > 0:
			return "Took %d items" % moved
		mode = "store"  # nothing fit in full hands: put the hands' load away instead
	if mode == "store":
		moved = player.inventory.transfer_all_to(storage)
		if moved > 0:
			return "Stored %d items" % moved
		return "Storage is full, build another crate or silo"
	return "Empty. Drones fill it"


func is_storage() -> bool:
	return true


func has_output() -> bool:
	return false  # drones deliver to crates, they don't empty them


func accepts_delivery(item: String) -> bool:
	return storage.can_add(item)


func deliver(item: String, amount: int) -> int:
	return storage.add(item, amount)


func info_text() -> String:
	return "Crate: " + storage_text()


func _draw() -> void:
	draw_box(Buildings.def(id).color, box_height, 44, 30)
	draw_line(Vector2(-22, -2), Vector2(22, -2), Color(0, 0, 0, 0.3), 2)
