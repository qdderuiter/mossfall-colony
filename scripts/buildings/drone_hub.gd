class_name DroneHub
extends Building
## Sends drones to collect from drills (and smelter output) within RADIUS tiles
## and bring it to the nearest crate or silo in range. It holds no items itself: a drone with
## cargo nothing takes waits at home with it. The Mk2 tier (Buildings `drone_hub_mk2`) has a bigger fleet and
## auto-restock: its drones keep every recipe machine in range stocked (see Logistics).

static var RADIUS: int:  # tiles
	get:
		return Tuning.count("hub_radius")
const DRONES := 3  # of the first tier; a tier with a `drones` field in Buildings has that many
const HOME_COLUMNS := 3  # drones hovering side by side before the next row starts
const HOME_GAP := 28  # px between two hovering drones
const SEARCH_INTERVAL := 0.25  # game seconds an auto-restocking hub waits after finding no job, so a big idle fleet costs little
const NO_JOB := {}
const WORKING := "%d drone%s working"
const FULL := "Nothing to do, storage nearby is full"
const NO_STORE := "Nothing to do, no crate or silo nearby"
const IDLE := "Nothing to carry right now"
const WAITING := "Jobs waiting for a free drone"
const NO_POWER := "No power"
const HOME_REACH := 2.0  # px from its home a co-op client's drone still counts as resting there
const RANK_PENALTY := 100000.0  # px added per storage rank, so machines beat silos and silos beat crates

var drones: Array = []
var nothing_to_do := false  # a drone found no job this frame and none has acted since, so the others need not look
var _search_wait := 0.0  # game seconds until idle drones may look for work again
var _old_storage: Array = []  # what a save from before #1123 had in the hub, until `move_old_storage`


func _on_setup() -> void:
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


func _load_fields(d: Dictionary) -> void:
	_old_storage = d.get("storage", [])


## Hands what an old save kept in the hub to the storages in range; what none takes lies beside the hub.
## World calls it once the whole save is loaded, when those storages are there and filled.
func move_old_storage() -> void:
	for stack: Variant in _old_storage:
		if stack != null and Items.ITEMS.has(str(stack.id)):
			world.stow_items(str(stack.id), int(stack.count), global_position + Vector2(0, World.TILE), in_range)
	_old_storage = []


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


## Where a drone that holds cargo without a job (its target vanished) takes it: a storage, else null and it waits.
func find_destination(item: String, from: Vector2) -> Building:
	var best: Building = null
	var best_score := INF
	for b in world.buildings.values():
		if not in_range(b) or not b.accepts_delivery(item):
			continue
		var score: float = from.distance_to(b.global_position) + (0.0 if b.all_wants().has(item) else (Building.PRIORITY_HIGH - b.delivery_priority()) * Logistics.PRIORITY_PENALTY + b.storage_rank() * RANK_PENALTY)
		if score < best_score:
			best_score = score
			best = b
	return best


func has_output() -> bool:
	return false


## Does `d` hold cargo that nothing in range takes?
func is_stuck(d: Drone) -> bool:
	if d.cargo <= 0 or (is_instance_valid(d.dest) and d.dest.accepts_delivery(d.cargo_id)):
		return false
	return find_destination(d.cargo_id, d.global_position) == null


## Drones flying a job or carrying cargo that has somewhere to go. A co-op client's copies have no job, so there a
## drone away from home counts.
func active_drones() -> int:
	var n := 0
	for d: Drone in drones:
		if d.cargo > 0:
			n += 0 if is_stuck(d) else 1
		elif not d.job.is_empty() or (world.mirror_mode and d.global_position.distance_to(d.home) > HOME_REACH):
			n += 1
	return n


## What the drones do, the one line of its panel.
func status_line() -> String:
	if power_ratio() <= 0.0:
		return NO_POWER
	var working := active_drones()
	if working > 0:
		return WORKING % [working, "" if working == 1 else "s"]
	return world.logistics.idle_reason(self)


## The atlas picture of the warning sign over the hub: a crate while the drones have nowhere to deliver, else "".
func warning_sign() -> String:
	return StatusLamps.NO_ROOM if status_line() in [FULL, NO_STORE] else ""


## What the bottleneck view shows over it (#917): the bolt without power too.
func bottleneck_sign() -> String:
	return BOLT_SIGN if power_ratio() <= 0.0 else warning_sign()


## Q: upgrade a first tier hub.
func prev_interact(player: Player) -> String:
	var up := Buildings.upgrade_of(id)
	if up.is_empty():
		return ""
	var short := player.payment.pay_for(self, up.cost)
	if short != "":
		return short
	world.upgrade_building(self)
	PlacePulse.spawn(world, self)
	return "Upgraded to %s" % display_name()


func info_text() -> String:
	return "%s: %s" % [display_name(), status_line()]
