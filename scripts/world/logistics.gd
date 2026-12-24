class_name Logistics
extends RefCounted
## Drone job system, owned by World. A drone hub asks `find_job` for the best delivery whose two
## ends are both inside its range. Jobs reserve their units at both ends, so two drones never
## take the same units or overfill a machine. Priorities, best first:
##   1 producer output -> a request, 2 storage surplus -> a request, then producer output -> the best storage
##   (highest priority, then silo before crate with a matching filter first, then nearest), else the hub's own storage.
## Requests are a machine's needs and the request slot of a machine, crate or silo. A storage keeps what its own
## request asks for. Candidates are listed in map-cell order, so the same state always gives the same job.
## Never storage -> storage except to fill a request, never back to the source.
## A Mk2 hub (DroneHub.auto_restocks) also shares scarce inputs out: it asks for `Machine.restock_target` instead of
## a machine's own `wants`, serves the machine with the fewest batches first and draws low priority storage down first.
## Trucks between two depots (see Truck) load by the same requests, priorities, filters and claims (`find_load`).
## Without drones, producers also push into edge-adjacent buildings (`push_adjacent`).

const RANK_PENALTY := 100000.0  # px added per storage rank (silo before crate); a matching filter beats any rank
const RESTOCK_SHORT := "Needs %d %s: none in storage in range"
const PRIORITY_PENALTY := 10000000.0  # px added per priority step below high: priority beats rank and filter
const BUILD_STORAGE_IDS: Array[String] = ["crate", "silo"]  # storages a new building may be paid from

var _out := {}  # Building -> {item: units reserved for pick-up}
var _in := {}  # Building -> {item: units reserved for delivery}


## Pairs of buildings that do better side by side (#875), keyed by the one that gains. The dome's gain is no speed:
## the pump's water reaches it by the hand-off (`push_adjacent`), so no drone or colonist has to bring it.
const NEIGHBOUR_BONUS := {
	"smelter": {"with": "burner_gen", "mult": 1.15, "text": "+15% beside a burner"},
	"grow_dome": {"with": "shore_pump", "mult": 1.0, "text": "water straight from the pump"},
}


## The buildings that would pair with `id` standing on `anchor`, whichever of the two is being placed.
static func neighbour_partners(world: World, id: String, anchor: Vector2i, size: Vector2i) -> Array[Building]:
	var found: Array[Building] = []
	for edge in edge_cells(anchor, size):
		var other := world.building_at(edge.cell)
		if other == null or found.has(other):
			continue
		for gainer: String in NEIGHBOUR_BONUS:
			var partner: String = NEIGHBOUR_BONUS[gainer].with
			if gainer == "grow_dome" and not GameSettings.adjacent_handoff:
				continue
			if (Buildings.counts_as(id, gainer) and Buildings.counts_as(other.id, partner)) \
					or (Buildings.counts_as(id, partner) and Buildings.counts_as(other.id, gainer)):
				found.append(other)
	return found


## What the pairing of `id` with `partners` gives, "" without any.
static func pairing_text(id: String, partners: Array[Building]) -> String:
	for gainer: String in NEIGHBOUR_BONUS:
		var pair: Dictionary = NEIGHBOUR_BONUS[gainer]
		if partners.any(func(other: Building) -> bool:
				return (Buildings.counts_as(id, gainer) and Buildings.counts_as(other.id, pair.with)) \
					or (Buildings.counts_as(id, pair.with) and Buildings.counts_as(other.id, gainer))):
			return pair.text
	return ""


## The pairing `b` gains from where it stands now, {} without one.
static func neighbour_bonus(b: Building) -> Dictionary:
	for gainer: String in NEIGHBOUR_BONUS:
		if Buildings.counts_as(b.id, gainer) and not neighbour_partners(b.world, b.id, b.cell, b.size).is_empty():
			return NEIGHBOUR_BONUS[gainer]
	return {}


## The cells touching a footprint, clockwise from north, as {cell, side}: `side` points out of the footprint.
static func edge_cells(anchor: Vector2i, size: Vector2i) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for x in size.x:
		out.append({"cell": anchor + Vector2i(x, -1), "side": Vector2i.UP})
	for y in size.y:
		out.append({"cell": anchor + Vector2i(size.x, y), "side": Vector2i.RIGHT})
	for x in range(size.x - 1, -1, -1):
		out.append({"cell": anchor + Vector2i(x, size.y), "side": Vector2i.DOWN})
	for y in range(size.y - 1, -1, -1):
		out.append({"cell": anchor + Vector2i(-1, y), "side": Vector2i.LEFT})
	return out


## Cells between the closest cells of two footprints, counted as a square like the drone hub range.
static func cell_gap(a: Array[Vector2i], b: Array[Vector2i]) -> int:
	var best := WorldGen.MAX_GRID
	for from in a:
		for to in b:
			best = mini(best, maxi(absi(from.x - to.x), absi(from.y - to.y)))
	return best


## Every crate and silo on the map, which may all pay for a building on `footprint` or feed a machine there, nearest first (ties by map cell).
static func build_storages(world: World, footprint: Array[Vector2i]) -> Array[Building]:
	var found := world.storages().duplicate()
	var gaps := {}  # Building -> cell_gap, worked out once: the sort compares each storage several times
	for b: Building in found:
		gaps[b] = cell_gap(footprint, b.cells())
	found.sort_custom(func(a: Building, b: Building) -> bool:
		return gaps[a] < gaps[b] if gaps[a] != gaps[b] else _by_cell(a, b))
	return found


## The items a building placed at `anchor` would produce, [] for one that produces nothing.
static func preview_outputs(world: World, id: String, anchor: Vector2i) -> Array:
	match Buildings.place_rule(id):
		"deposit":
			var type: String = world.gen.deposits.get(anchor, {}).get("type", "")
			return [Items.DEPOSITS[type].item] if type != "" and not Items.is_tree(type) else []
		"zone_vein":
			var ore: String = world.gen.zone_at(anchor).get("ore", "")
			return [Items.DEPOSITS[ore].item] if ore != "" else []
	if id == "shore_pump":
		return ["water"]
	var recipes := Recipes.for_machine(Buildings.machine_of(id))
	return Recipes.RECIPES[recipes[0]].out.keys() if not recipes.is_empty() else []


## The first neighbour, clockwise from north, that takes one of `items`: {building, item, cell, side},
## {} when none does. A drone hub is skipped: its buffer is only for drones, so items would be stuck there.
func adjacent_target(world: World, anchor: Vector2i, size: Vector2i, items: Array) -> Dictionary:
	for edge in edge_cells(anchor, size):
		var b := world.building_at(edge.cell)
		if b == null or b is DroneHub:
			continue
		for item: String in items:
			if b.accepts_delivery(item):
				return {"building": b, "item": item, "cell": edge.cell, "side": edge.side}
	return {}


## Moves one unit no drone has claimed from `source` into a neighbour. False when nothing could move.
func push_adjacent(source: Building) -> bool:
	var items: Array = source.output_counts().keys().filter(
		func(item: String) -> bool: return free_units(source, item) > 0)
	items.sort()
	var target := adjacent_target(source.world, source.cell, source.size, items)
	if target.is_empty():
		return false
	var item: String = target.item
	var left: int = target.building.deliver(item, source.take_item(item, 1))
	if left > 0:
		source.storage.add(item, left)
	return left == 0


## Units of `item` on offer at `b` that no job has claimed yet.
func free_units(b: Building, item: String) -> int:
	return b.output_counts().get(item, 0) - _reserved(_out, b, item)


func _reserved(table: Dictionary, b: Building, item: String) -> int:
	return table.get(b, {}).get(item, 0)


## The best job for `hub` right now: {source, dest, item, count}, or {} when there is nothing to do.
func find_job(hub: Building, carry: int) -> Dictionary:
	var plan := _plan(hub, carry)
	return _reserve(plan.jobs[0]) if not plan.jobs.is_empty() else {}


## What the hub's drones could do right now, nothing reserved: {jobs: Array of jobs best first,
## blocked: items producers hold that no storage in range accepts, power: the hub's power ratio}.
## The order is fixed by the state alone: ties break on map cell, then item id.
func status(hub: Building, carry: int) -> Dictionary:
	var plan := _plan(hub, carry)
	return {"jobs": plan.jobs, "blocked": plan.blocked}


## Why the hub's idle drones are idle, always a sentence: "" only when `idle` is zero.
func idle_reason(hub: Building, carry: int, idle: int) -> String:
	if idle <= 0:
		return ""
	if hub.power_ratio() <= 0.0:
		return "No power"
	var plan := _plan(hub, carry)
	if not plan.jobs.is_empty():
		return "Jobs waiting for a free drone"
	if not plan.blocked.is_empty():
		return DroneHub.REASON_BLOCKED + Items.item_name(plan.blocked[0])
	for b in _within(hub.world, hub.cell, DroneHub.RADIUS):
		var short := restock_reason(hub as DroneHub, b as Machine) if b is Machine else ""
		if short != "":
			return "%s (%s)" % [short, b.display_name()]
	return DroneHub.REASON_IDLE


## "Needs 4 iron ore: none in storage in range" for the first input of `m` that auto-restock is short of and nothing
## in range of `hub` offers; "" when nothing is wrong or `hub` does not restock `m`.
func restock_reason(hub: DroneHub, m: Machine) -> String:
	if not hub.auto_restocks() or not m.auto_restock:
		return ""
	for item: String in m.batch_inputs():
		var short := m.restock_target(item, hub.restock_batches) - _covered(m, item)
		if short > 0 and not _is_offered(hub, m, item):
			return RESTOCK_SHORT % [short, Items.item_name(item).to_lower()]
	return ""


## Does anything in range of `hub`, other than `m`, have unclaimed `item` to give?
func _is_offered(hub: DroneHub, m: Machine, item: String) -> bool:
	return _within(hub.world, hub.cell, DroneHub.RADIUS).any(func(b: Building) -> bool:
		return b != hub and b != m and b.has_offer() and _surplus(b, item, b.output_counts()) > 0)


## Units of `item` in the machine's buffer plus those already on their way.
func _covered(m: Machine, item: String) -> int:
	return m.inputs.get(item, 0) + _reserved(_in, m, item)


## Units of `item` among `counts`, the offer of `b`, that no job has claimed and no request of `b` keeps.
func _surplus(b: Building, item: String, counts: Dictionary) -> int:
	return counts.get(item, 0) - _reserved(_out, b, item) - (_kept(b, item) if b.is_storage() else 0)


static func _by_cell(a: Building, b: Building) -> bool:
	return a.cell.y < b.cell.y or (a.cell.y == b.cell.y and a.cell.x < b.cell.x)


## Every job the hub could start, best first, plus the items that are stuck for want of a storage.
func _plan(hub: Building, carry: int) -> Dictionary:
	var restocker := hub as DroneHub if hub is DroneHub and (hub as DroneHub).auto_restocks() else null
	var near: Array[Building] = []
	var offers := {}  # Building -> {item: count}, for the buildings something can be picked up from
	var reach := DroneHub.range_cells(hub.cell)
	for b: Building in hub.world.buildings.values():
		if b != hub and reach.has_point(b.cell):
			near.append(b)
			if b.has_offer():
				offers[b] = b.output_counts()
	if offers.is_empty():  # idle drones ask on every frame
		return {"jobs": [], "blocked": []}
	near.sort_custom(_by_cell)
	var producers: Array[Building] = []
	var stores: Array[Building] = []
	for b in near:
		if offers.has(b):
			(stores if b.is_storage() else producers).append(b)
	var requests: Array = []  # {dest, item, n, level: batches a machine already has, 0 unless the hub restocks}
	for b in near:
		if restocker != null and b is Machine:
			_add_restock_requests(requests, b as Machine, restocker.restock_batches)
			continue
		var w := b.all_wants()
		var items: Array = w.keys()
		items.sort()
		for item: String in items:
			var n: int = w[item] - _reserved(_in, b, item)
			if n > 0:
				requests.append({"dest": b, "item": item, "n": n, "level": 0.0})
	if restocker != null:
		requests = _share_out(requests, offers)
	var found: Array = []  # {job, tier, level, drain, score}
	# Tier 0 and 1: serve requests, from producers first and then from storage.
	for tier in 2:
		for r in requests:
			for s in (stores if tier == 1 else producers):
				if s == r.dest:
					continue
				var avail: int = offers[s].get(r.item, 0) - _reserved(_out, s, r.item)
				if tier == 1:
					avail -= _kept(s, r.item)
				if avail <= 0:
					continue
				var d := s.global_position.distance_to(hub.global_position) + s.global_position.distance_to(r.dest.global_position)
				found.append({"job": {"source": s, "dest": r.dest, "item": r.item, "count": mini(mini(avail, r.n), carry)}, "tier": tier,
					"level": r.level, "drain": s.delivery_priority() if restocker != null else 0, "score": d})
	# Tier 2: clear producer output into storage (the best place by priority, rank, then distance).
	var blocked: Array[String] = []
	for s in producers:
		var counts: Dictionary = offers[s]
		var items: Array = counts.keys()
		items.sort()
		for item: String in items:
			var avail: int = counts[item] - _reserved(_out, s, item)
			if avail <= 0:
				continue
			var dest := _storage_for(near, s, item)
			if dest == null:
				if hub.storage.can_add(item) and s != hub:
					dest = hub
				else:
					if not blocked.has(item):
						blocked.append(item)
					continue
			found.append({"job": {"source": s, "dest": dest, "item": item, "count": mini(avail, carry)}, "tier": 2, "level": 0.0, "drain": 0, "score": _score(s, dest, item)})
	# Stable sort: entries equal in all four keys keep the cell-then-item order they were found in.
	var order: Array = range(found.size())
	order.sort_custom(func(i: int, j: int) -> bool:
		var a: Dictionary = found[i]
		var b: Dictionary = found[j]
		if a.tier != b.tier:
			return a.tier < b.tier
		if not is_equal_approx(a.level, b.level):
			return a.level < b.level
		if a.drain != b.drain:
			return a.drain < b.drain
		if not is_equal_approx(a.score, b.score):
			return a.score < b.score
		return i < j)
	var jobs: Array = []
	for i in order:
		jobs.append(found[i].job)
	return {"jobs": jobs, "blocked": blocked}


## What a Mk2 hub brings to `m`: once an input (with what is on its way) is below its target, enough to fill the
## buffer, so drones fly full loads. The hand-set request counts too, and alone when auto-restock is off.
func _add_restock_requests(requests: Array, m: Machine, batches: int) -> void:
	var asked := m.request_wants()
	var needs := m.batch_inputs()
	for item: String in needs:
		var covered := _covered(m, item)
		var n: int = asked.get(item, 0) - _reserved(_in, m, item)
		if m.auto_restock and covered < m.restock_target(item, batches):
			n = maxi(n, m.input_cap(item) - covered)
		if n > 0:
			var batch: int = needs[item]
			requests.append({"dest": m, "item": item, "n": n, "level": float(covered) / batch, "covered": covered, "batch": batch})


## Splits what is on offer over the machines that ask for it. Each may be brought up to an equal level, rounded up
## to a whole batch (half a batch helps nobody), so 10 ore for two empty smelters is 5 each and not 10 for the nearest.
## Returns the requests that still get something; requests of other buildings pass unchanged.
func _share_out(requests: Array, offers: Dictionary) -> Array:
	var pool := {}  # item -> units on offer plus units the asking machines already have
	var askers := {}  # item -> machines asking for it
	for r: Dictionary in requests:
		if r.has("batch"):
			pool[r.item] = pool.get(r.item, 0) + r.covered
			askers[r.item] = askers.get(r.item, 0) + 1
	for s: Building in offers:
		for item: String in offers[s]:
			if askers.has(item):
				pool[item] += maxi(0, _surplus(s, item, offers[s]))
	var out: Array = []
	for r: Dictionary in requests:
		if r.has("batch"):
			var share := ceili(float(pool[r.item]) / askers[r.item])
			r.n = mini(r.n, ceili(float(share) / r.batch) * r.batch - r.covered)
		if r.n > 0:
			out.append(r)
	return out


## Units of `item` a storage keeps for its own request (not surplus).
func _kept(b: Building, item: String) -> int:
	return int(b.request.count) if b.request.get("item", "") == item else 0


## Lower is better: priority first, then rank (silo before crate), a matching filter beats rank, then distance.
func _score(source: Building, dest: Building, item: String) -> float:
	return source.global_position.distance_to(dest.global_position) + (Building.PRIORITY_HIGH - dest.delivery_priority()) * PRIORITY_PENALTY \
		+ dest.storage_rank() * RANK_PENALTY - (RANK_PENALTY * 5.0 if dest.prefers_item(item) else 0.0)


func _storage_for(near: Array[Building], source: Building, item: String) -> Building:
	var best: Building = null
	var best_score := INF
	for b in near:
		if not b.is_storage() or not b.accepts_delivery(item) or b == source:
			continue
		var score := _score(source, b, item)
		if score < best_score:
			best_score = score
			best = b
	return best


func _reserve(job: Dictionary) -> Dictionary:
	_add(_out, job.source, job.item, job.count)
	_add(_in, job.dest, job.item, job.count)
	return job


## A settler hauler's trip, claimed like a drone's: {source, dest, item, count}, {} when there is
## nothing to carry. Without a chosen `from` it takes from producers within `reach` cells of
## `center`; without a chosen `to` it uses the best storage there. The fullest source goes first.
func find_haul(world: World, center: Vector2i, reach: int, carry: int, from: Building = null, to: Building = null) -> Dictionary:
	var near := _within(world, center, reach)
	var sources: Array[Building] = []
	if from != null:
		sources.append(from)
	else:
		sources.assign(near.filter(func(b: Building) -> bool: return not b.is_storage() and b.has_offer()))
	var best := {}
	for s in sources:
		var items: Array = s.output_counts().keys()
		items.sort()
		for item: String in items:
			var avail := free_units(s, item) - (_kept(s, item) if s.is_storage() else 0)
			var count := mini(avail, carry)
			if count <= 0 or (not best.is_empty() and count <= best.count):
				continue
			var dest := _storage_for(near, s, item) if to == null else to
			if dest != null and dest != s and dest.accepts_delivery(item):
				best = {"source": s, "dest": dest, "item": item, "count": count}
	return _reserve(best) if not best.is_empty() else {}


## What a truck with room for `stacks` should take from the depot `from` to the depot `to`, item -> count, nothing
## claimed yet. First what a request of `to` still misses, counting what drones already bring; then what `to` ranks above
## `from` for: a higher priority, or at the same priority a filter that names the item. Equal depots trade nothing, so
## no item goes back and forth. It never takes more than `to` has room for.
func find_load(from: Building, to: Building, stacks: int) -> Dictionary:
	var room := Inventory.new(to.storage.slots.size())
	room.from_save(to.storage.to_save())
	for item: String in _in.get(to, {}):
		room.add(item, _reserved(_in, to, item))
	var bed := Inventory.new(stacks)
	var offer := from.output_counts()
	var items: Array = offer.keys()
	items.sort()
	var asked := to.request_wants()
	var out := {}
	for item: String in items:
		_add_to_load(out, item, mini(_surplus(from, item, offer), asked.get(item, 0) - _reserved(_in, to, item)), bed, room)
	for item: String in items:
		if to.accepts_delivery(item) and _outranks(to, from, item):
			_add_to_load(out, item, _surplus(from, item, offer) - out.get(item, 0), bed, room)
	return out


## Adds up to `count` of `item` to the load `out`, as far as both the truck `bed` and the `room` at the depot hold it.
static func _add_to_load(out: Dictionary, item: String, count: int, bed: Inventory, room: Inventory) -> void:
	if count <= 0:
		return
	var aboard := count - bed.add(item, count)
	var too_many := room.add(item, aboard)
	bed.remove(item, too_many)
	if aboard > too_many:
		out[item] = out.get(item, 0) + aboard - too_many


## Is `item` better kept in `a` than in `b`? The order of `_score`: priority first, then a matching filter.
static func _outranks(a: Building, b: Building, item: String) -> bool:
	if a.delivery_priority() != b.delivery_priority():
		return a.delivery_priority() > b.delivery_priority()
	return a.prefers_item(item) and not b.prefers_item(item)


## Claims the delivery of `count` of `item` that is on its way to `dest`; `release_dest` drops it.
func claim_dest(dest: Building, item: String, count: int) -> void:
	_add(_in, dest, item, count)


## Where to put down `count` of `item` already in a hauler's hands, claimed: {source: home, dest, item, count} or {}.
func find_drop(world: World, home: Building, reach: int, item: String, count: int, to: Building = null) -> Dictionary:
	var dest := _storage_for(_within(world, home.cell, reach), home, item) if to == null else to
	if dest == null or not dest.accepts_delivery(item):
		return {}
	_add(_in, dest, item, count)
	return {"source": home, "dest": dest, "item": item, "count": count}


func _within(world: World, center: Vector2i, reach: int) -> Array[Building]:
	var out: Array[Building] = []
	for b: Building in world.buildings.values():
		if maxi(absi(b.cell.x - center.x), absi(b.cell.y - center.y)) <= reach:
			out.append(b)
	out.sort_custom(_by_cell)
	return out


## Drop the pick-up claim of a job (after the drone took the items, or gave up).
func release_source(job: Dictionary) -> void:
	_add(_out, job.source, job.item, -job.count)


## Drop the delivery claim of a job.
func release_dest(job: Dictionary) -> void:
	_add(_in, job.dest, job.item, -job.count)


func _add(table: Dictionary, b, item: String, n: int) -> void:
	if not is_instance_valid(b):
		return
	var d: Dictionary = table.get(b, {})
	d[item] = maxi(0, d.get(item, 0) + n)
	table[b] = d


## Forget everything about a removed building.
func forget(b: Building) -> void:
	_out.erase(b)
	_in.erase(b)
