extends "res://scripts/buildings/crate.gd"
## Silo: a 2x2 bulk store with 24 slots. Used like a crate (same filters, priority and request); drones deliver here before crates.

const SLOTS := 24


func _on_setup() -> void:
	storage = Inventory.new(SLOTS)


func storage_rank() -> int:
	return RANK_SILO


func info_text() -> String:
	return _info_base() + settings_text()


func _info_base() -> String:
	var items := 0
	var used := 0
	for s in storage.slots:
		if s != null:
			items += s.count
			used += 1
	return "Silo: %d items (%d/%d slots)" % [items, used, SLOTS]
