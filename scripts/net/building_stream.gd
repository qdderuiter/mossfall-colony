class_name BuildingStream
extends Node
## Online co-op (docs/plan-online-coop.md): twice a second the host sends the time, the buildings that were placed,
## removed or changed (only the fields that did) and the numbers of every power network, packed with zstd: a large
## colony's update is mostly the same field names, about 17 kB that pack to 1.5 kB. A pause or speed change
## goes out at once in a `clock` message of its own. The time alone goes out 20 times a second, and the client's clock
## never runs more than AHEAD past the newest one, so it waits for a host that freezes instead of running on.
## NetSession owns this node, at the same path on both sides.

## Client: an update is in.
signal applied

const NODE_NAME := "Buildings"
const INTERVAL := 0.5  # seconds between updates
const TICK := 1.0 / 20.0  # seconds between `time` messages
const AHEAD := 0.075  # seconds at 1x the client's clock runs past the newest time it heard: a TICK and some jitter
const MAX_UPDATE_BYTES := 4 * 1024 * 1024  # unpacked; every building of a 1000 building colony is about 300 kB

var _watchers: Array[int] = []  # host: peers whose run is loaded
var _since := 0.0  # host: seconds since the last update
var _since_tick := 0.0  # host: seconds since the last `time`
var _heard := INF  # client: the host's newest elapsed, INF before the first
var _sent := {}  # host: anchor cell -> [the building's instance id, its to_save() as last sent]
var _clock: Array = []  # host: [speed index, speed, pause reason, paused by] as last sent
@onready var _session := get_parent() as NetSession


func _init() -> void:
	name = NODE_NAME


func _ready() -> void:
	_session.joined.connect(_follow_host)
	multiplayer.peer_disconnected.connect(func(id: int) -> void: _watchers.erase(id))


## Forgets the session's peers; a client's clock is its own again.
func reset() -> void:
	_watchers.clear()
	_sent.clear()
	_heard = INF
	GameClock.stop_following_host()


func _process(delta: float) -> void:
	if GameClock.following_host:  # after GameClock, an autoload, has ticked this frame
		GameClock.elapsed = minf(GameClock.elapsed, _heard + AHEAD * GameClock.speed())
		return
	var main := _session.followed_run()
	if main == null or _watchers.is_empty():
		return
	var now: Array = [GameClock.speed_index, GameClock.speed(), GameClock.pause_reason, GameClock.paused_by]
	if now != _clock:
		_clock = now
		for peer in _watchers:
			_send_clock(peer, now)
	_since_tick += delta
	if _since_tick >= TICK - MoverStream.INTERVAL_SLACK:
		_since_tick = minf(_since_tick - TICK, TICK)
		for peer in _watchers:
			time.rpc_id(peer, GameClock.elapsed)
	_since += delta
	if _since < INTERVAL - MoverStream.INTERVAL_SLACK:
		return
	_since = minf(_since - INTERVAL, INTERVAL)  # one update after a slow frame, not a burst
	var update := _update(main.world)
	for peer in _watchers:
		_send_state(peer, update)


# --- Messages -----------------------------------------------------------------

## Client to host: the run is loaded, start streaming.
@rpc("any_peer", "call_remote", "reliable")
func watch() -> void:
	var id := multiplayer.get_remote_sender_id()
	if not _session.is_remote_player(id) or _watchers.has(id):
		return
	if not _watchers.is_empty():  # the others get what changed before the record of it is dropped
		var update := _update(_session.followed_run().world)
		for peer in _watchers:
			_send_state(peer, update)
	_watchers.append(id)
	_sent.clear()  # so the next frame sends every building and the clock
	_clock = []
	_since = INTERVAL


## Host to client: the host's pause and speed.
@rpc("authority", "call_remote", "reliable")
func clock(speed_index: int, speed: float, pause_reason: String, paused_by: String, elapsed: float) -> void:
	if _session.followed_run() == null:
		return
	GameClock.follow_host(speed_index, speed, pause_reason, paused_by)
	_hear(elapsed)


## Host to client: the host's time alone. A lost one is made up by the next.
@rpc("authority", "call_remote", "unreliable_ordered")
func time(elapsed: float) -> void:
	if _session.followed_run() != null:
		_hear(elapsed)


## Host to client: see `_update`, as var_to_bytes() packed with zstd.
@rpc("authority", "call_remote", "reliable")
func state(packed: PackedByteArray, raw_size: int) -> void:
	var main := _session.followed_run()
	if main == null or raw_size <= 0 or raw_size > MAX_UPDATE_BYTES:  # capped before unpacking: another machine's number
		return
	var update: Dictionary = bytes_to_var(packed.decompress(raw_size, FileAccess.COMPRESSION_ZSTD))
	var world: World = main.world
	_hear(update.elapsed)
	var records: Dictionary = update.records
	var gone: Array = update.removed
	if update.full:  # what was removed while this side was loading
		gone = world.buildings.keys().filter(func(cell: Vector2i) -> bool: return not records.has(cell))
	for cell: Vector2i in gone:
		if world.buildings.has(cell):
			world.remove_building(cell)
	for cell: Vector2i in records:
		_apply(world, cell, records[cell])
	world.power.mirror(world.buildings.values(), update.legacy_grid, update.nets)
	applied.emit()


# --- Host ---------------------------------------------------------------------

## {elapsed, full: `records` holds every building, removed: anchor cells, records: anchor cell -> to_save() of a new
## building or the changed fields of a known one (null = the field is gone), legacy_grid, nets: PowerGrid.numbers()}
func _update(world: World) -> Dictionary:
	var full := _sent.is_empty()
	var removed: Array[Vector2i] = []
	var records := {}
	var now := {}
	for b: Building in world.buildings.values():
		var record := b.to_save()
		var last: Array = _sent.get(b.cell, [])
		if not last.is_empty() and last[0] == b.get_instance_id():
			var fields := _changed(last[1], record)
			if not fields.is_empty():
				records[b.cell] = fields
		else:
			if not last.is_empty():
				removed.append(b.cell)  # another building stands where one was
			records[b.cell] = record
		now[b.cell] = [b.get_instance_id(), record]
	for cell: Vector2i in _sent:
		if not now.has(cell):
			removed.append(cell)
	_sent = now
	return {"elapsed": GameClock.elapsed, "full": full, "removed": removed, "records": records,
		"legacy_grid": world.power.legacy_shared_grid, "nets": world.power.numbers()}


## The fields that differ, running timers aside. When one does, the timers go along so the client's line up again.
## A `growth` that went down is a change: a plot was harvested and sown again since the last update.
static func _changed(before: Dictionary, now: Dictionary) -> Dictionary:
	var out := {}
	for key: String in now:
		if not key in Building.CLOCKS and before.get(key) != now[key]:
			out[key] = now[key]
	for key: String in before:
		if not now.has(key):
			out[key] = null  # e.g. a request that was cleared
	if now.get("growth", 0.0) < before.get("growth", 0.0):
		out.growth = now.growth
	if now.get("left", 0.0) > before.get("left", 0.0):  # a new unit burns, though the hopper may hold as many
		out.left = now.left
	if not out.is_empty():
		for key: String in Building.CLOCKS:
			if now.has(key):
				out[key] = now[key]
	return out


func _send_state(peer: int, update: Dictionary) -> void:
	var raw := var_to_bytes(update)
	state.rpc_id(peer, raw.compress(FileAccess.COMPRESSION_ZSTD), raw.size())


## `speed` is [speed index, speed, pause reason, paused by].
func _send_clock(peer: int, speed: Array) -> void:
	clock.rpc_id(peer, speed[0], speed[1], speed[2], speed[3], GameClock.elapsed)


# --- Client -------------------------------------------------------------------

func _follow_host() -> void:
	GameClock.following_host = true  # before the first message: an arrival seen here must not pause this side
	watch.rpc_id(1)


## The host's clock is the run's; this side's only fills in between messages.
func _hear(elapsed: float) -> void:
	_heard = elapsed
	GameClock.elapsed = elapsed


func _apply(world: World, cell: Vector2i, fields: Dictionary) -> void:
	var b: Building = world.buildings.get(cell)
	if b != null and fields.has("id"):
		_upgrade(world, b, fields.id)
		if b.id != fields.id or b.rot != int(fields.get("rot", b.rot)):
			world.remove_building(cell)
			b = null
	if b == null:
		if not fields.has("id"):
			return
		b = _place(world, cell, fields)
	var record := b.to_save()
	for key: String in fields:
		if fields[key] == null:
			record.erase(key)
		else:
			record[key] = fields[key]
	b.from_save(record)


## Grows `b` in place to `id` when that is a later tier of it, so what lives in it stays.
static func _upgrade(world: World, b: Building, id: String) -> void:
	var tier := b.id
	while tier != id and tier != "":
		tier = Buildings.upgrade_of(tier).get("to", "")
	while tier == id and b.id != id:
		world.upgrade_building(b)


static func _place(world: World, cell: Vector2i, record: Dictionary) -> Building:
	var id: String = record.id
	# A drill needs its deposit, which this side's map may lack: a tree the host regrew, or a meteor.
	if Buildings.place_rule(id) == "deposit" and not world.gen.deposits.has(cell):
		var type: String = record.deposit_type
		world.gen.deposits[cell] = {"type": type, "hits": Items.DEPOSITS[type].hits, "size": 1, "jitter": 0}
	return world.place_building(id, cell, int(record.rot))
