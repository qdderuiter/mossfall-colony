class_name Stats
extends Node
## Colony statistics for the G panel and the daily production goals. Machines and drills report
## what they make and use (`record_made`, `record_used`); once per game hour the counts and the
## power grid are pushed into ring buffers that cover the last three game days. Owned by main.gd
## (`world.stats`) and saved with the world snapshot; an old save starts with empty buffers.

## A sample was pushed (the panel redraws).
signal sampled
## The statistics panel was opened; a co-op client then asks the host for the numbers.
signal wanted

const HOURS_KEPT := 72  # three game days of samples
const HOURS_PER_DAY := 24
const RATE_HOURS := 24  # samples a per-minute rate averages over: one game day
const SECONDS_PER_MINUTE := 60.0
const BYTES_PER_SAMPLE := 4  # buffers hold 32 bit ints
const POWER_SERIES := ["supply", "demand", "stored", "capacity", "people"]

var world: World
var made := {}  # item -> PackedInt32Array, one entry per game hour, oldest first
var used := {}
var power := {}  # POWER_SERIES name -> PackedInt32Array
var samples := 0  # entries in every buffer (at most HOURS_KEPT)
var _hour := -1  # the game hour the running counts belong to
var _made_now := {}  # item -> count since the last sample
var _used_now := {}
var _recent: Array[Dictionary] = []  # {second, items: {item: count}} for each game second of the last game day in which something was made (not saved)
var _last_day := {}  # item -> count over all of `_recent`, kept up to date because goals ask for every item made (#525)


func _init() -> void:
	_clear()


## Machine output arrives through `World.item_made`; drills and extractors call `record_made` themselves.
func setup(p_world: World) -> void:
	world = p_world
	world.item_made.connect(record_made)


func _clear() -> void:
	made.clear()
	used.clear()
	power.clear()
	for key: String in POWER_SERIES:
		power[key] = PackedInt32Array()
	samples = 0
	_made_now.clear()
	_used_now.clear()
	_recent.clear()
	_last_day.clear()
	_hour = -1


## Game seconds in one sample.
static func hour_seconds() -> float:
	return GameClock.DAY_LENGTH / float(HOURS_PER_DAY)


# --- Counting -----------------------------------------------------------------

## `n` of `item` was produced (a machine batch, a drill or extractor item).
func record_made(item: String, n := 1) -> void:
	if world != null and world.mirror_mode:
		return
	_add(_made_now, item, n)
	var second := floori(GameClock.elapsed)
	if _recent.is_empty() or int(_recent[-1].second) != second:
		_recent.append({"second": second, "items": {}})
	_add(_recent[-1].items, item, n)
	_add(_last_day, item, n)
	_drop_old()


## Forgets what was made more than a game day ago.
func _drop_old() -> void:
	var oldest := floori(GameClock.elapsed - GameClock.DAY_LENGTH)
	while not _recent.is_empty() and int(_recent[0].second) < oldest:
		var items: Dictionary = _recent.pop_front().items
		for item: String in items:
			_add(_last_day, item, -int(items[item]))


static func _add(counts: Dictionary, item: String, n: int) -> void:
	counts[item] = int(counts.get(item, 0)) + n


## `n` of `item` was used up (a machine batch's inputs).
func record_used(item: String, n := 1) -> void:
	if world != null and world.mirror_mode:
		return
	_add(_used_now, item, n)


## How many of `item` were made within the last game day.
func made_last_day(item: String) -> int:
	_drop_old()
	return int(_last_day.get(item, 0))


## {item: count} of everything made since the game second of `from` (a GameClock.elapsed within the last game day).
func made_since(from: float) -> Dictionary:
	var out := {}
	for made_then: Dictionary in _recent:
		if int(made_then.second) >= floori(from):
			for item: String in made_then.items:
				_add(out, item, made_then.items[item])
	return out


# --- Sampling -----------------------------------------------------------------

func _process(_delta: float) -> void:
	update()


## Pushes one sample for every game hour that has passed since the last call.
func update() -> void:
	if world == null or world.mirror_mode:
		return
	var hour := int(floorf(GameClock.absolute_hours()))
	if _hour < 0:
		_hour = hour
	if hour < _hour:  # the clock went back (a loaded run)
		_hour = hour
	var pushed := false
	while _hour < hour:
		_push_sample()
		_hour += 1
		pushed = true
	if pushed:
		sampled.emit()


func _push_sample() -> void:
	for item: String in _made_now:
		_series(made, item)
	for item: String in _used_now:
		_series(used, item)
	for item: String in made:
		_append(made[item], int(_made_now.get(item, 0)))
	for item: String in used:
		_append(used[item], int(_used_now.get(item, 0)))
	var grid := world.power
	_append(power.supply, roundi(grid.supply))
	_append(power.demand, roundi(grid.demand))
	_append(power.stored, roundi(grid.stored))
	_append(power.capacity, roundi(grid.capacity))
	_append(power.people, world.colony.settlers.size() if world.colony != null else 0)
	samples = mini(samples + 1, HOURS_KEPT)
	_made_now.clear()
	_used_now.clear()


## The buffer of `item` in `table`, created (filled with zeros to the current length) when it is new.
func _series(table: Dictionary, item: String) -> void:
	if not table.has(item):
		var empty := PackedInt32Array()
		empty.resize(samples)
		table[item] = empty


func _append(buffer: PackedInt32Array, value: int) -> void:
	buffer.append(value)
	if buffer.size() > HOURS_KEPT:
		buffer.remove_at(0)


# --- Questions ----------------------------------------------------------------

## Items per game minute made (`table` = made) or used (`table` = used) over the last `RATE_HOURS` samples.
func rate_per_min(table: Dictionary, item: String) -> float:
	if not table.has(item):
		return 0.0
	var buffer: PackedInt32Array = table[item]
	var n := mini(buffer.size(), RATE_HOURS)
	if n == 0:
		return 0.0
	var total := 0
	for i in range(buffer.size() - n, buffer.size()):
		total += buffer[i]
	return float(total) / (float(n) * GameClock.day_seconds() / HOURS_PER_DAY / SECONDS_PER_MINUTE)


func made_per_min(item: String) -> float:
	return rate_per_min(made, item)


func used_per_min(item: String) -> float:
	return rate_per_min(used, item)


## Every item with a buffer, busiest first (made plus used per minute, then name).
func items_sorted() -> Array[String]:
	var seen := {}
	for item: String in made:
		seen[item] = true
	for item: String in used:
		seen[item] = true
	var list: Array[String] = []
	list.assign(seen.keys())
	list.sort_custom(func(a: String, b: String) -> bool:
		var ra := made_per_min(a) + used_per_min(a)
		var rb := made_per_min(b) + used_per_min(b)
		return ra > rb or (is_equal_approx(ra, rb) and a < b))
	return list


## The buffer for `item` in `table`, or an empty one.
func series_of(table: Dictionary, item: String) -> PackedInt32Array:
	return table.get(item, PackedInt32Array())


## Bytes the buffers take.
func memory_bytes() -> int:
	var n := 0
	for table: Dictionary in [made, used, power]:
		for key: String in table:
			n += (table[key] as PackedInt32Array).size() * BYTES_PER_SAMPLE
	return n


# --- Saving -------------------------------------------------------------------

## The buffers as plain int lists (compact JSON).
func to_save() -> Dictionary:
	return {"made": _to_lists(made), "used": _to_lists(used), "power": _to_lists(power), "samples": samples}


## Restores the buffers. Without saved data (an old save) they start empty.
func from_save(d: Dictionary) -> void:
	_clear()
	_from_lists(made, d.get("made", {}))
	_from_lists(used, d.get("used", {}))
	var saved_power: Dictionary = d.get("power", {})
	for key: String in POWER_SERIES:
		if saved_power.has(key):
			power[key] = _to_buffer(saved_power[key])
	samples = clampi(int(d.get("samples", 0)), 0, HOURS_KEPT)
	for key: String in power:  # damaged data: keep the buffers the same length
		if (power[key] as PackedInt32Array).size() != samples:
			_clear()
			return
	_hour = int(floorf(GameClock.absolute_hours()))  # no sample is made for the time the save was away


static func _to_lists(table: Dictionary) -> Dictionary:
	var out := {}
	for key: String in table:
		out[key] = Array(table[key] as PackedInt32Array)
	return out


func _from_lists(table: Dictionary, saved: Dictionary) -> void:
	for key: String in saved:
		table[key] = _to_buffer(saved[key])


static func _to_buffer(list: Array) -> PackedInt32Array:
	var buffer := PackedInt32Array()
	for v in list:
		buffer.append(int(v))
	return buffer
