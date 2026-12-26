class_name WorldReuse
## Keeps what a world costs to make, so a process that builds the same world again gets it at once (#966). Only the
## test runner turns it on, because it builds hundreds of worlds, nearly all from one seed. A game builds one per run.

const KEEP := 4  # results held per kind, the least recently used dropped first: a Large map takes tens of MB

static var on := false
static var _runs := {}  # kind -> how often `take` had to make one
static var _kept := {}  # kind -> {key: result}, the most recently used last
static var _lock := Mutex.new()  # the loading screen builds worlds on a worker thread


## What `make` returns, made once per `key`. `copy` gives each caller a result of its own; leave it out only for results
## that nobody changes. While `on` is false every call makes a new one.
static func take(kind: String, key: Array, make: Callable, copy := Callable()) -> Variant:
	if not on:
		return make.call()
	_lock.lock()
	var kept: Dictionary = _kept.get_or_add(kind, {})
	var result: Variant
	if kept.has(key):
		result = kept[key]
		kept.erase(key)
	else:
		result = make.call()
		_runs[kind] = runs(kind) + 1
		if kept.size() == KEEP:
			kept.erase(kept.keys()[0])
	kept[key] = result
	if copy.is_valid():
		result = copy.call(result)
	_lock.unlock()
	return result


## `take` for cells that `make` picks from the map as it is now, leaving out `taken`.
static func take_cells(kind: String, gen: WorldGen, taken: Dictionary, make: Callable) -> Variant:
	if not on:
		return make.call()
	var key := [gen.seed_value, gen.grid, gen.spawn_cell, hash(gen.regions), hash(gen.deposits), hash(gen.framing_palms), hash(taken)]
	return take(kind, key, make, func(cells: Variant) -> Variant: return cells.duplicate())


static func runs(kind: String) -> int:
	return _runs.get(kind, 0)
