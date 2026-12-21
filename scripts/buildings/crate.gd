extends Building
## Storage crate. Use takes everything out; the load key puts everything carried in.
## Drone settings: up to MAX_FILTERS items drones may bring here (none = anything), a delivery
## priority and an optional request slot. The player can always put anything in by hand.

const MAX_FILTERS := 4
const QUICK_STACK_RANGE := 3  # cells from player to a crate or silo
const QUICK_STACK_HINT_KEY := "T"  # player 1's quick-stack key in HUD hints; bound as "quick_stack" in input_setup.gd

var filters: Array[String] = []  # item ids drones bring here, empty = anything
var priority := PRIORITY_NORMAL


func _on_setup() -> void:
	storage = Inventory.new(16)


func _has_items(inventory: Inventory) -> bool:
	return inventory.slots.any(func(slot): return slot != null)


func use_hint(player: Player) -> String:
	var parts: PackedStringArray = []
	if _has_items(storage):
		parts.append("Space: take  (%s)" % storage_text())
	if _has_items(player.inventory):
		parts.append("%s: store what you carry" % LOAD_HINT_KEY)
	if _has_items(storage) and _has_items(player.inventory):
		parts.append("%s: quick-stack" % QUICK_STACK_HINT_KEY)
	return HINT_SEPARATOR.join(parts) if not parts.is_empty() else "Empty. Drones fill it"


func interact(player: Player) -> String:
	if not _has_items(storage):
		return "Empty. Drones fill it"
	var moved := storage.transfer_all_to(player.inventory)
	return "Took %d items" % moved if moved > 0 else "Inventory full"


func load_interact(player: Player) -> String:
	if not _has_items(player.inventory):
		return "Nothing to store"
	var moved := player.inventory.transfer_all_to(storage)
	return "Stored %d items" % moved if moved > 0 else "Storage is full, build another crate or silo"


## Moves only item types this storage already holds from `inventory` into `storage`. Returns units moved.
func quick_stack_from(inventory: Inventory) -> int:
	if storage == null:
		return 0
	var held := {}  # item id -> true
	for s in storage.slots:
		if s != null:
			held[str(s.id)] = true
	if held.is_empty():
		return 0
	var moved := 0
	for i in inventory.slots.size():
		var s = inventory.slots[i]
		if s != null and held.has(str(s.id)):
			moved += inventory.move_stack(i, int(s.count), storage)
	return moved


## Quick-stacks matching items from `player`'s bag into crates and silos within `max_range` cells, nearest first.
static func quick_stack_nearby(player: Player, max_range: int = QUICK_STACK_RANGE) -> int:
	if player == null or player.world == null:
		return 0
	var here: Array[Vector2i] = [player.world.cell_of(player.global_position)]
	var moved := 0
	for b: Building in Logistics.build_storages(player.world, here):
		if b.storage != null and Logistics.cell_gap(here, b.cells()) <= max_range and b.has_method("quick_stack_from"):
			moved += int(b.call("quick_stack_from", player.inventory))
	return moved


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
