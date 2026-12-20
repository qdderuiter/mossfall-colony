class_name DroneHub
extends Building
## Sends drones to collect from drills (and smelter output) within RADIUS tiles
## and bring it to the nearest crate in range. Without a crate, drones bring it
## to the hub's own small storage.

const RADIUS := 10  # tiles
const DRONES := 3
const REASON_BLOCKED := "No storage accepts "  # the idle reason when a producer holds an item nothing takes
const REASON_IDLE := "Nothing to carry"  # the idle reason when no job and nothing is stuck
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


## The square of cells a hub at `hub_cell` reaches. The logic and the Z overlay both use it.
static func range_cells(hub_cell: Vector2i) -> Rect2i:
	var reach := Vector2i(RADIUS, RADIUS)
	return Rect2i(hub_cell - reach, reach * 2 + Vector2i.ONE)  # both ends inclusive


func in_range(b: Building) -> bool:
	return range_cells(cell).has_point(b.cell)


## Next job for a drone, claimed in the world's job system ({} when idle).
func request_job() -> Dictionary:
	return world.logistics.find_job(self, Drone.CARRY)


## Where a drone that holds cargo without a job (its target vanished) takes it: storage first, else here.
func find_destination(item: String, from: Vector2) -> Building:
	var best: Building = null
	var best_score := INF
	for b in world.buildings.values():
		if b == self or not in_range(b) or not b.accepts_delivery(item):
			continue
		var score: float = from.distance_to(b.global_position) + (0.0 if b.all_wants().has(item) else (Building.PRIORITY_HIGH - b.delivery_priority()) * Logistics.PRIORITY_PENALTY + b.storage_rank() * RANK_PENALTY)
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


## Drones that are flying a job or carrying cargo right now.
func active_drones() -> int:
	var n := 0
	for d: Drone in drones:
		if d.cargo > 0 or not d.job.is_empty():
			n += 1
	return n


## Why idle drones idle ("" when every drone is busy), for the hub card and the HUD hint.
func idle_reason() -> String:
	return world.logistics.idle_reason(self, Drone.CARRY, DRONES - active_drones())


## The hub card: drones active, jobs waiting and the top blocking reason.
func card_text() -> String:
	var jobs: int = world.logistics.status(self, Drone.CARRY).jobs.size()
	var text := "Drone hub: %d/%d drones active, %d job%s waiting" % [active_drones(), DRONES, jobs, "" if jobs == 1 else "s"]
	var why := idle_reason()
	return text + ("\n" + why if why != "" else "")


func interact(player: Player) -> String:
	var moved := storage.transfer_all_to(player.inventory)
	return "Took %d items" % moved if moved > 0 else "Drone hub: %d drones, range %d tiles. Output lands in a crate or the pod" % [DRONES, RADIUS]


func use_hint(_player: Player) -> String:
	if storage_text() != "empty":
		return "Space: take  (%s)" % storage_text()
	var why := idle_reason()
	return why if why.begins_with(REASON_BLOCKED) else "Drones carry output to a crate or the pod"


func info_text() -> String:
	return card_text() + "  (" + storage_text() + ")"


func _draw() -> void:
	# range outline while game shows it (always, faint)
	var r := (RADIUS + 0.5) * World.TILE
	draw_rect(Rect2(-r, -r, r * 2, r * 2), Color(0.4, 0.9, 1.0, 0.12), false, 2.0)
	draw_box(Buildings.def(id).color, box_height, 48, 34)
	draw_circle(Vector2(0, -44), 10, Color(0.4, 0.9, 1.0, 0.6))
