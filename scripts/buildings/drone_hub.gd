extends Building
## Sends drones to collect from drills (and smelter output) within RADIUS tiles
## and bring it to the nearest crate in range. Without a crate, drones bring it
## to the hub's own small storage.

const RADIUS := 8  # tiles
const DRONES := 2
const RANK_PENALTY := 100000.0  # px added per storage rank, so machines beat silos and silos beat crates

var drones: Array = []


func _on_setup() -> void:
	storage = Inventory.new(4)
	box_height = 26.0
	for i in DRONES:
		var d := preload("res://scripts/buildings/drone.gd").new()
		d.hub = self
		d.home = position + Vector2(-14 + i * 28, -40)
		add_child(d)
		drones.append(d)


func in_range(b: Building) -> bool:
	return abs(b.cell.x - cell.x) <= RADIUS and abs(b.cell.y - cell.y) <= RADIUS


## Pick a source with items that no other drone is already heading to.
func find_source(for_drone) -> Building:
	var best: Building = null
	var best_n := 0
	for b in world.buildings.values():
		if b == self or not in_range(b) or not b.has_output():
			continue
		if drones.any(func(d): return d != for_drone and d.source == b):
			continue
		var n := 0
		for s in b.storage.slots:
			if s != null:
				n += s.count
		if n > best_n:
			best_n = n
			best = b
	return best


## Machines that use the item (smelter) come first, then the nearest silo, then the nearest crate.
func find_destination(item: String, from: Vector2) -> Building:
	var best: Building = null
	var best_score := INF
	for b in world.buildings.values():
		if b == self or not in_range(b) or not b.accepts_delivery(item):
			continue
		var score: float = from.distance_to(b.global_position) + b.storage_rank() * RANK_PENALTY
		if score < best_score:
			best_score = score
			best = b
	return best if best else (self if storage.can_add(item) else null)


func storage_rank() -> int:
	return RANK_HUB


func accepts_delivery(item: String) -> bool:
	return storage.can_add(item)


func deliver(item: String, amount: int) -> int:
	return storage.add(item, amount)


func has_output() -> bool:
	return false


func interact(player: Player) -> String:
	var moved := 0
	for s in storage.to_dict():
		if s == null:
			continue
		var left := player.inventory.add(s.id, s.count)
		moved += storage.remove(s.id, s.count - left)
	return "Took %d items" % moved if moved > 0 else "Drone hub: %d drones, range %d tiles" % [DRONES, RADIUS]


func info_text() -> String:
	return "Drone hub: " + storage_text()


func _draw() -> void:
	# range outline while game shows it (always, faint)
	var r := (RADIUS + 0.5) * World.TILE
	draw_rect(Rect2(-r, -r, r * 2, r * 2), Color(0.4, 0.9, 1.0, 0.12), false, 2.0)
	draw_box(Buildings.def(id).color, box_height, 48, 34)
	draw_circle(Vector2(0, -44), 10, Color(0.4, 0.9, 1.0, 0.6))
