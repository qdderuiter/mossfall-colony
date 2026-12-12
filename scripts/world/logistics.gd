class_name Logistics
extends RefCounted
## Drone job system, owned by World. A drone hub asks `find_job` for the best delivery whose two
## ends are both inside its range. Jobs reserve their units at both ends, so two drones never
## take the same units or overfill a machine. Priorities, best first:
##   1 producer output -> a request, 2 storage -> a request, 3 producer output -> storage that prefers the item,
##   4 producer output -> nearest storage, 5 producer output -> the hub's own storage.
## Never storage -> storage, never back to the source.

const RANK_PENALTY := 100000.0  # px added per storage rank (silo before crate); a matching filter beats any rank

var _out := {}  # Building -> {item: units reserved for pick-up}
var _in := {}  # Building -> {item: units reserved for delivery}


## Units of `item` on offer at `b` that no job has claimed yet.
func free_units(b: Building, item: String) -> int:
	return b.output_counts().get(item, 0) - _reserved(_out, b, item)


func reserved_in(b: Building, item: String) -> int:
	return _reserved(_in, b, item)


func _reserved(table: Dictionary, b: Building, item: String) -> int:
	return table.get(b, {}).get(item, 0)


## The best job for `hub` right now: {source, dest, item, count}, or {} when there is nothing to do.
func find_job(hub: Building, carry: int) -> Dictionary:
	var near: Array[Building] = []
	for b: Building in hub.world.buildings.values():
		if b != hub and hub.in_range(b):
			near.append(b)
	var requests: Array = []  # {dest, item, n}
	for b in near:
		var w := b.wants()
		for item: String in w:
			var n: int = w[item] - _reserved(_in, b, item)
			if n > 0:
				requests.append({"dest": b, "item": item, "n": n})
	# 1 and 2: serve requests, from producers first and then from storage.
	for from_storage in [false, true]:
		var best := {}
		var best_d := INF
		for r in requests:
			for s in near:
				if s.is_storage() != from_storage or not s.has_offer() or s == r.dest:
					continue
				var avail := free_units(s, r.item)
				if avail <= 0:
					continue
				var d := s.global_position.distance_to(hub.global_position) + s.global_position.distance_to(r.dest.global_position)
				if d < best_d:
					best_d = d
					best = {"source": s, "dest": r.dest, "item": r.item, "count": mini(mini(avail, r.n), carry)}
		if not best.is_empty():
			return _reserve(best)
	# 3, 4 and 5: clear producer output into storage.
	var best := {}
	var best_score := INF
	for s in near:
		if s.is_storage() or not s.has_offer():
			continue
		var counts := s.output_counts()
		for item: String in counts:
			var avail := free_units(s, item)
			if avail <= 0:
				continue
			var dest := _storage_for(near, s, item)
			if dest == null:
				if hub.storage.can_add(item) and s != hub:
					dest = hub
				else:
					continue
			var score := s.global_position.distance_to(dest.global_position) + dest.storage_rank() * RANK_PENALTY - (RANK_PENALTY * 5.0 if dest.prefers_item(item) else 0.0)
			if score < best_score:
				best_score = score
				best = {"source": s, "dest": dest, "item": item, "count": mini(avail, carry)}
	return _reserve(best) if not best.is_empty() else {}


func _storage_for(near: Array[Building], source: Building, item: String) -> Building:
	var best: Building = null
	var best_score := INF
	for b in near:
		if not b.is_storage() or not b.accepts_delivery(item) or b == source:
			continue
		var score := source.global_position.distance_to(b.global_position) + b.storage_rank() * RANK_PENALTY - (RANK_PENALTY * 5.0 if b.prefers_item(item) else 0.0)
		if score < best_score:
			best_score = score
			best = b
	return best


func _reserve(job: Dictionary) -> Dictionary:
	_add(_out, job.source, job.item, job.count)
	_add(_in, job.dest, job.item, job.count)
	return job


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
