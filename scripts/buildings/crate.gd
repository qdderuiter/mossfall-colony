extends Building
## Storage crate. Use with items to put everything in; use with empty hands to take everything out.
## Drone settings: up to MAX_FILTERS items drones may bring here (none = anything), a delivery
## priority and an optional request slot. The player can always put anything in by hand.

const MAX_FILTERS := 4

var filters: Array[String] = []  # item ids drones bring here, empty = anything
var priority := PRIORITY_NORMAL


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


func _save_fields() -> Dictionary:
	return {"filters": filters.duplicate(), "priority": priority}


func _load_fields(d: Dictionary) -> void:
	filters.clear()
	for item in d.get("filters", []):
		if filters.size() < MAX_FILTERS:
			filters.append(str(item))
	var legacy: String = d.get("filter", "")  # saves from before several filters kept one item
	if legacy != "" and filters.is_empty():
		filters.append(legacy)
	priority = clampi(int(d.get("priority", PRIORITY_NORMAL)), PRIORITY_LOW, PRIORITY_HIGH)


func is_storage() -> bool:
	return true


func can_request() -> bool:
	return true


func delivery_priority() -> int:
	return priority


## Drones put a filtered item here first.
func prefers_item(item: String) -> bool:
	return filters.has(item)


## Drones bring only the filtered items (or what a request asks for); the player can drop anything in.
func accepts_delivery(item: String) -> bool:
	return (filters.is_empty() or filters.has(item) or request.get("item", "") == item) and storage.can_add(item)


## The second action key adds the next stored item kind to the filter, and clears it after the last.
func alt_interact(_player: Player) -> String:
	var kinds: Array[String] = []
	for s in storage.slots:
		if s != null and not kinds.has(s.id):
			kinds.append(s.id)
	var next := ""
	for k in kinds:
		if not filters.has(k):
			next = k
			break
	if next != "" and filters.size() < MAX_FILTERS:
		filters.append(next)
	else:
		filters.clear()
	return filter_text()


## Q steps the delivery priority low, normal, high.
func prev_interact(_player: Player) -> String:
	priority = (priority + 1) % PRIORITY_NAMES.size()
	return "Priority: " + PRIORITY_NAMES[priority]


func filter_text() -> String:
	if filters.is_empty():
		return "Filter: any item"
	var names: PackedStringArray = []
	for f in filters:
		names.append(Items.item_name(f))
	return "Filter: " + ", ".join(names)


## Short tags for the info line: filter, priority when not normal, request.
func settings_text() -> String:
	var parts: PackedStringArray = []
	if not filters.is_empty():
		parts.append(filter_text())
	if priority != PRIORITY_NORMAL:
		parts.append("priority " + PRIORITY_NAMES[priority])
	if not request.is_empty():
		parts.append(request_text())
	return "  [%s]" % ", ".join(parts) if not parts.is_empty() else ""


func has_output() -> bool:
	return false  # drones deliver to crates, they don't empty them


func deliver(item: String, amount: int) -> int:
	return storage.add(item, amount)


func info_text() -> String:
	return "Crate: " + storage_text() + settings_text()


func _draw() -> void:
	draw_box(Buildings.def(id).color, box_height, 44, 30)
	draw_line(Vector2(-22, -2), Vector2(22, -2), Color(0, 0, 0, 0.3), 2)
