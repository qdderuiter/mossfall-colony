extends Building
## Storage crate. Use opens its panel (StorageScreen), but takes everything out of the truck stop;
## the load key puts everything carried in.
## Drone settings: up to MAX_FILTERS items drones may bring here (none = anything), a delivery
## priority and an optional request slot. The player can always put anything in by hand.
## Name: a player can write one (`custom_name`), shown as its name tag.
## Label: the crate shows the icon of `label`, or of its first filter item while no label was picked.

const MAX_FILTERS := 4
const NEARLY_FULL_RATIO := 0.8  # at least 80% of slots used warns before drones stall (silo: 20/24, crate: 13/16)
const EMPTY_HINT := "Empty. Drones fill it"
const NO_LABEL := "none"  # picked label that hides the icon of a filtered crate
const QUICK_STACK_RANGE := 3  # cells from player to a crate or silo

var filters: Array[String] = []  # item ids drones bring here, empty = anything
var priority := PRIORITY_NORMAL
var label := ""  # "" follows the first filter item, else an item id or NO_LABEL


func _on_setup() -> void:
	storage = Inventory.new(16)


## What its panel calls it.
func noun() -> String:
	return id


func can_name() -> bool:
	return true


func _has_items(inventory: Inventory) -> bool:
	return inventory.slots.any(func(slot): return slot != null)


func use_hint(player: Player) -> String:
	var parts: PackedStringArray = []
	if StorageScreen.opens(self):
		parts.append("{use}: open")
	elif _has_items(storage):
		parts.append("{use}: take  (%s)" % storage_text())
	if _has_items(player.inventory):
		parts.append("{load}: store what you carry")
	if _has_items(storage) and _has_items(player.inventory):
		parts.append("{quick_stack}: quick-stack")
	return InputSetup.with_keys(HINT_SEPARATOR.join(parts)) if not parts.is_empty() else EMPTY_HINT


func interact(player: Player) -> String:
	if not _has_items(storage):
		return EMPTY_HINT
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


## The item whose icon the crate shows, or "" for none.
func shown_label() -> String:
	if label == NO_LABEL:
		return ""
	if label != "":
		return label
	return "" if filters.is_empty() else filters[0]


## The labels a player can pick: no pick, each filtered or stored item, then (only when filtered) no icon.
func label_choices() -> Array[String]:
	var options: Array[String] = [""]
	for item in filters:
		options.append(item)
	for s in storage.slots:
		if s != null and not options.has(str(s.id)):
			options.append(str(s.id))
	if not filters.is_empty():
		options.append(NO_LABEL)  # without a filter, no pick already shows no icon
	return options


## Steps through `label_choices`.
func cycle_label() -> String:
	var options := label_choices()
	if options.size() == 1 and label == "":
		return "Store an item first, then pick its label"
	label = options[(options.find(label) + 1) % options.size()]
	var shown := shown_label()
	return "Label: " + (Items.item_name(shown) if shown != "" else "no icon")


func _save_fields() -> Dictionary:
	return {"filters": filters.duplicate(), "priority": priority, "label": label}


func _load_fields(d: Dictionary) -> void:
	filters.clear()
	for item in d.get("filters", []):
		if filters.size() < MAX_FILTERS:
			filters.append(str(item))
	var legacy: String = d.get("filter", "")  # saves from before several filters kept one item
	if legacy != "" and filters.is_empty():
		filters.append(legacy)
	priority = clampi(int(d.get("priority", PRIORITY_NORMAL)), PRIORITY_LOW, PRIORITY_HIGH)
	var saved_label := str(d.get("label", ""))
	label = saved_label if saved_label == NO_LABEL or Items.ITEMS.has(saved_label) else ""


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


## Number of occupied slots in this storage.
func used_slots() -> int:
	if storage == null:
		return 0
	var used := 0
	for s in storage.slots:
		if s != null:
			used += 1
	return used


## True when drones cannot deliver any more items this storage is allowed to receive:
## - With filters set: no filtered or requested item id passes `storage.can_add(id)`. Mirrors `accepts_delivery`,
##   where a request alone does not restrict what drones may bring.
## - Unfiltered: no empty slot (`storage.can_add("")` is false) and no occupied stack has room
##   (`storage.can_add(s.id)` is false for every distinct item held).
func is_full() -> bool:
	if storage == null or storage.slots.is_empty():
		return false
	if not filters.is_empty():
		for f: String in filters:
			if storage.can_add(f):
				return false
		var req_item: String = str(request.get("item", ""))
		return req_item == "" or not storage.can_add(req_item)
	if storage.can_add(""):
		return false
	var seen := {}
	for s in storage.slots:
		if s != null:
			var item_id: String = str(s.id)
			if not seen.has(item_id):
				seen[item_id] = true
				if storage.can_add(item_id):
					return false
	return true


## True when at least NEARLY_FULL_RATIO (80%) of slots are occupied and the storage is not full.
func is_nearly_full() -> bool:
	if storage == null or storage.slots.is_empty() or is_full():
		return false
	return float(used_slots()) / float(storage.slots.size()) >= NEARLY_FULL_RATIO


## Current status lamp state derived from storage fullness (nothing stored in saves).
func status_state() -> State:
	if is_full():
		return State.STORAGE_FULL
	if is_nearly_full():
		return State.STORAGE_NEARLY_FULL
	return State.IDLE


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


## The items the filter can be set to here: what is inside, and what it already names.
func filter_choices() -> Array[String]:
	var out: Array[String] = []
	for s in storage.slots:
		if s != null and not out.has(str(s.id)):
			out.append(str(s.id))
	for item in filters:
		if not out.has(item):
			out.append(item)
	return out


## Adds `item` to the filter or takes it out. Returns a short message.
func toggle_filter(item: String) -> String:
	if filters.has(item):
		filters.erase(item)
	elif filters.size() < MAX_FILTERS:
		filters.append(item)
	else:
		return "Drones can be limited to %d items" % MAX_FILTERS
	return filter_text()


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
