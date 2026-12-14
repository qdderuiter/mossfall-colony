class_name Inventory
extends RefCounted
## A small slot-based inventory. Each slot holds one item type up to STACK_MAX.

signal changed

const STACK_MAX := 50

var slots: Array = []  # Array of {"id": String, "count": int} or null


func _init(slot_count: int = 8) -> void:
	slots.resize(slot_count)


## Grows or shrinks to `slot_count` slots; stacks in the slots that go away are lost.
func set_slot_count(slot_count: int) -> void:
	if slot_count == slots.size():
		return
	slots.resize(slot_count)
	changed.emit()


## Adds items and returns how many did not fit.
func add(id: String, amount: int = 1) -> int:
	var left := amount
	for i in slots.size():
		if left == 0:
			break
		var s = slots[i]
		if s != null and s.id == id and s.count < STACK_MAX:
			var put: int = min(left, STACK_MAX - s.count)
			s.count += put
			left -= put
	for i in slots.size():
		if left == 0:
			break
		if slots[i] == null:
			var put: int = min(left, STACK_MAX)
			slots[i] = {"id": id, "count": put}
			left -= put
	if left != amount:
		changed.emit()
	return left


func can_add(id: String) -> bool:
	for s in slots:
		if s == null or (s.id == id and s.count < STACK_MAX):
			return true
	return false


func count(id: String) -> int:
	var total := 0
	for s in slots:
		if s != null and s.id == id:
			total += s.count
	return total


## Units of `item` in all of `sources` together.
static func total_in(sources: Array[Inventory], item: String) -> int:
	var total := 0
	for inv in sources:
		total += inv.count(item)
	return total


## All-or-nothing: takes `cost` ({item: amount}) from `sources` in order, so an earlier one is emptied of
## an item before the next is touched. Returns one {source (index), item, count} per share taken;
## takes nothing and returns [] when together they are short of any item.
static func take_across(sources: Array[Inventory], cost: Dictionary) -> Array[Dictionary]:
	var shares: Array[Dictionary] = []
	for item: String in cost:
		if total_in(sources, item) < int(cost[item]):
			return shares
	for item: String in cost:
		var left: int = cost[item]
		for i in sources.size():
			var taken := sources[i].remove(item, left)
			if taken > 0:
				shares.append({"source": i, "item": item, "count": taken})
				left -= taken
	return shares


## Removes up to `amount` and returns how many were removed.
func remove(id: String, amount: int) -> int:
	var left := amount
	for i in range(slots.size() - 1, -1, -1):
		var s = slots[i]
		if left == 0:
			break
		if s != null and s.id == id:
			var take: int = min(left, s.count)
			s.count -= take
			left -= take
			if s.count == 0:
				slots[i] = null
	if left != amount:
		changed.emit()
	return amount - left


func clear() -> void:
	slots.fill(null)
	changed.emit()


## Returns the amount moved. Only remove items the destination accepted.
func transfer_to(destination: Inventory, item: String, amount: int) -> int:
	var available := mini(amount, count(item))
	var left := destination.add(item, available)
	return remove(item, available - left)


## Snapshot first because remove() consumes later stacks of the same item first.
func transfer_all_to(destination: Inventory) -> int:
	var moved := 0
	for stack in stacks():
		if stack != null:
			moved += transfer_to(destination, stack.id, stack.count)
	return moved


func stacks() -> Array:
	return slots.duplicate(true)


## The slots as plain data: an array of null or {"id", "count"} (JSON-safe).
func to_save() -> Array:
	return stacks()


## Refills the slots from `to_save` data (counts may come back from JSON as floats).
func from_save(data: Array) -> void:
	slots.fill(null)
	for i in mini(data.size(), slots.size()):
		var s = data[i]
		if s != null:
			slots[i] = {"id": str(s.id), "count": int(s.count)}
	changed.emit()
