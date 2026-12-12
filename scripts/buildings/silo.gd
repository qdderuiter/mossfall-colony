extends "res://scripts/buildings/crate.gd"
## Silo: a 2x2 bulk store with 24 slots. Used like a crate; drones deliver here before crates.

const SLOTS := 24

var filter := ""  # item id drones bring here first, "" = any


func _on_setup() -> void:
	storage = Inventory.new(SLOTS)
	box_height = 60.0


func _save_fields() -> Dictionary:
	return {"filter": filter}


func _load_fields(d: Dictionary) -> void:
	filter = d.get("filter", "")


func storage_rank() -> int:
	return RANK_SILO


## Drones put the filtered item here first, and a filtered silo takes nothing else from them.
func prefers_item(item: String) -> bool:
	return filter != "" and filter == item


func accepts_delivery(item: String) -> bool:
	return (filter == "" or filter == item) and storage.can_add(item)


## The second action key (R) cycles the filter through the items stored here, then back to "any".
func alt_interact(_player: Player) -> String:
	var kinds: Array[String] = []
	for s in storage.slots:
		if s != null and not kinds.has(s.id):
			kinds.append(s.id)
	var i := kinds.find(filter)
	if filter != "" and i == -1:
		filter = ""
	elif i + 1 < kinds.size():
		filter = kinds[i + 1]
	else:
		filter = ""
	return "Silo filter: " + (Items.item_name(filter) if filter != "" else "any item")


func info_text() -> String:
	var tag := "  [filter: %s]" % Items.item_name(filter) if filter != "" else ""
	return _info_base() + tag


func _info_base() -> String:
	var items := 0
	var used := 0
	for s in storage.slots:
		if s != null:
			items += s.count
			used += 1
	return "Silo: %d items (%d/%d slots)" % [items, used, SLOTS]


func _draw() -> void:
	draw_box(Buildings.def(id).color, box_height, size.x * World.TILE - 16, size.y * World.TILE - 24)
