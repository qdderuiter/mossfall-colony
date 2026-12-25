class_name DroneHub
extends Building
## Sends drones to collect from drills (and smelter output) within RADIUS tiles
## and bring it to the nearest crate in range. Without a crate, drones bring it
## to the hub's own small storage. The Mk2 tier (Buildings `drone_hub_mk2`) has a bigger fleet and
## auto-restock: its drones keep every recipe machine in range stocked (see Logistics).

static var RADIUS: int:  # tiles
	get:
		return Tuning.count("hub_radius")
const DRONES := 3  # of the first tier; a tier with a `drones` field in Buildings has that many
const HOME_COLUMNS := 3  # drones hovering side by side before the next row starts
const HOME_GAP := 28  # px between two hovering drones
const RESTOCK_BATCHES: Array[int] = [1, 2, 3]  # batches kept ready on top of the buffer; Q steps through them
const SEARCH_INTERVAL := 0.25  # game seconds an auto-restocking hub waits after finding no job, so a big idle fleet costs little
const NO_JOB := {}
const REASON_BLOCKED := "No storage accepts "  # the idle reason when a producer holds an item nothing takes
const REASON_IDLE := "Nothing to carry"  # the idle reason when no job and nothing is stuck
const RANK_PENALTY := 100000.0  # px added per storage rank, so machines beat silos and silos beat crates

var drones: Array = []
var restock_batches := RESTOCK_BATCHES[0]  # how far ahead a Mk2 hub stocks the machines
var nothing_to_do := false  # a drone found no job this frame and none has acted since, so the others need not look
var _search_wait := 0.0  # game seconds until idle drones may look for work again


func _on_setup() -> void:
	storage = Inventory.new(4)
	_fill_fleet()


## An upgrade keeps the drones it has, cargo and jobs included, and adds the missing ones.
func change_id(p_id: String) -> void:
	super(p_id)
	_fill_fleet()


func _fill_fleet() -> void:
	for i in range(drones.size(), fleet_size()):
		var d := preload("res://scripts/buildings/drone.gd").new()
		d.hub = self
		d.home = position + Vector2(-14 + i % HOME_COLUMNS * HOME_GAP, -40 - i / HOME_COLUMNS * HOME_GAP)
		add_child(d)
		drones.append(d)


## On a co-op client the drones are copies of the host's, which hands the cargo back itself.
func on_removed() -> void:
	if world.mirror_mode:
		return
	for d: Drone in drones:
		d.shut_down()


func fleet_size() -> int:
	return Buildings.def(id).get("drones", DRONES)


## Most items one of its drones takes per trip.
func carry() -> int:
	return Buildings.def(id).get("carry", Drone.CARRY)


## Do its drones keep machines stocked from storage (the Mk2 tier)?
func auto_restocks() -> bool:
	return Buildings.def(id).get("auto_restock", false)


func _save_fields() -> Dictionary:
	return {"restock_batches": restock_batches}


func _load_fields(d: Dictionary) -> void:
	restock_batches = clampi(int(d.get("restock_batches", RESTOCK_BATCHES[0])), RESTOCK_BATCHES[0], RESTOCK_BATCHES[-1])


## Runs before its drones on every frame.
func _tick(dt: float) -> void:
	nothing_to_do = false
	_search_wait = maxf(0.0, _search_wait - dt)


## The square of cells a hub at `hub_cell` reaches. The logic and the Z overlay both use it.
static func range_cells(hub_cell: Vector2i) -> Rect2i:
	var reach := Vector2i(RADIUS, RADIUS)
	return Rect2i(hub_cell - reach, reach * 2 + Vector2i.ONE)  # both ends inclusive


func in_range(b: Building) -> bool:
	return range_cells(cell).has_point(b.cell)


## Next job for a drone, claimed in the world's job system ({} when idle).
func request_job() -> Dictionary:
	if nothing_to_do or _search_wait > 0.0:
		return NO_JOB
	var job := world.logistics.find_job(self, carry())
	nothing_to_do = job.is_empty()
	if nothing_to_do and auto_restocks():
		_search_wait = SEARCH_INTERVAL
	return job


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
	return world.logistics.idle_reason(self, carry(), fleet_size() - active_drones())


## The hub card: drones active, jobs waiting and the top blocking reason.
func card_text() -> String:
	var jobs: int = world.logistics.status(self, carry()).jobs.size()
	var text := "%s: %d/%d drones active, %d job%s waiting" % [display_name(), active_drones(), fleet_size(), jobs, "" if jobs == 1 else "s"]
	var why := idle_reason()
	return text + ("\n" + why if why != "" else "")


func interact(player: Player) -> String:
	var moved := storage.transfer_all_to(player.inventory)
	return "Took %d items" % moved if moved > 0 else "%s: %d drones, range %d tiles. Output lands in a crate or the pod" % [display_name(), fleet_size(), RADIUS]


## What Space takes or why drones idle, then what Q does: the upgrade with its cost, or on a Mk2 the stock level.
func use_hint(player: Player) -> String:
	var up := Buildings.upgrade_of(id)
	var second := "{prev}: Upgrade, %s" % Buildings.list_text(Buildings.price(up.cost)) if not up.is_empty() \
			else "{prev}: Stock level, %s" % _stock_level_text()
	return InputSetup.with_keys(_status_hint() + HINT_SEPARATOR + second)


func _status_hint() -> String:
	if storage_text() != "empty":
		return "{use}: take  (%s)" % storage_text()
	var why := idle_reason()
	return why if why.begins_with(REASON_BLOCKED) else "Drones carry output to a crate or the pod"


func _stock_level_text() -> String:
	return "%d batch%s and the buffer" % [restock_batches, "" if restock_batches == 1 else "es"]


## Q: upgrade a first tier hub, or step how far ahead a Mk2 stocks its machines.
func prev_interact(player: Player) -> String:
	var up := Buildings.upgrade_of(id)
	if up.is_empty():
		restock_batches = RESTOCK_BATCHES[(RESTOCK_BATCHES.find(restock_batches) + 1) % RESTOCK_BATCHES.size()]
		return "Machines are kept stocked for %s" % _stock_level_text()
	var short := player.payment.pay_for(self, up.cost)
	if short != "":
		return short
	world.upgrade_building(self)
	PlacePulse.spawn(world, self)
	return "Upgraded to %s" % display_name()


func info_text() -> String:
	return card_text() + "  (" + storage_text() + ")"
