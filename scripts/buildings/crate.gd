extends Building
## Storage crate. Use with items to put everything in; use with empty hands to take everything out.


func _on_setup() -> void:
	storage = Inventory.new(16)
	box_height = 22.0


func interact(player: Player) -> String:
	var moved := 0
	for s in player.inventory.to_dict():
		if s == null:
			continue
		var left := storage.add(s.id, s.count)
		moved += player.inventory.remove(s.id, s.count - left)
	if moved > 0:
		return "Stored %d items" % moved
	for s in storage.to_dict():
		if s == null:
			continue
		var left := player.inventory.add(s.id, s.count)
		moved += storage.remove(s.id, s.count - left)
	return "Took %d items" % moved if moved > 0 else "Crate is empty"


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
	draw_box(Buildings.DEFS[id].color, box_height, 44, 30)
	draw_line(Vector2(-22, -2), Vector2(22, -2), Color(0, 0, 0, 0.3), 2)
