class_name Inventory
extends RefCounted
## A small slot-based inventory. Each slot holds one item type up to STACK_MAX.

signal changed

const STACK_MAX := 50

var slots: Array = []  # Array of {"id": String, "count": int} or null


func _init(slot_count: int = 8) -> void:
	slots.resize(slot_count)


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


func to_dict() -> Array:
	return slots.duplicate(true)


## The slots as plain data: an array of null or {"id", "count"} (JSON-safe).
func to_save() -> Array:
	return slots.duplicate(true)


## Refills the slots from `to_save` data (counts may come back from JSON as floats).
func from_save(data: Array) -> void:
	for i in slots.size():
		slots[i] = null
	for i in mini(data.size(), slots.size()):
		var s = data[i]
		if s != null:
			slots[i] = {"id": str(s.id), "count": int(s.count)}
	changed.emit()
