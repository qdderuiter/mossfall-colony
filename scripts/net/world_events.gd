class_name WorldEvents
extends Node
## Online co-op (docs/plan-online-coop.md): the host sends what changes on the map (deposits, trees, saplings, plants,
## finds, meteors, sky drops) and on the ground (pickups), with the results of its own dice, so the client rolls none. A cell
## travels as its whole new state, so what changed while a client was loading is sent once it has loaded.
## NetSession owns this node, at the same path on both sides.

const NODE_NAME := "WorldEvents"
# Seconds between updates of how far the saplings have grown. A client shows only their stage, which arrives at once.
const GROWTH_INTERVAL := 5.0
const NO_CELL := Vector2i(-1, -1)  # where no meteor is in the air

var _world: World  # host: the world whose changes are noted
var _changed := {}  # host: peer id -> {cell: true} it has yet to hear of; a peer is in here from its snapshot on
var _watchers: Array[int] = []  # host: peers whose run is loaded
var _drops := {}  # host: pickup's instance id -> index of the player it flies to (0 = none), as last sent
var _growth := {}  # host: sapling cell -> game days of growth, as last noted
var _since := 0.0  # host: seconds since the saplings were last looked at
var _growth_due := false  # host: the watchers have yet to get the growth of the saplings
var _fall := NO_CELL  # host: where the meteor in the air was last said to be heading
var _sky_due := false  # host: the watchers have yet to get the current sky drops
var _opened: Array[Vector2i] = []  # host: sky drops collected since the last message; the others that went ran out of time
var _copies := {}  # client: the host's pickup id -> this side's Pickup
@onready var _session := get_parent() as NetSession


func _init() -> void:
	name = NODE_NAME


func _ready() -> void:
	_session.joined.connect(func() -> void: watch.rpc_id(1))
	multiplayer.peer_disconnected.connect(_forget)


## Host: `peer` has its snapshot of `world` from this moment; what changes from here on is for it too.
func admit(peer: int, world: World) -> void:
	_listen(world)
	_changed[peer] = {}


## Forgets the session's peers and ids.
func reset() -> void:
	if is_instance_valid(_world):
		for noted: Signal in _cell_signals(_world):
			noted.disconnect(_note)
		_world.deposit_mined.disconnect(_note_hit)
		_world.sky_drops.changed.disconnect(_note_sky)
		_world.sky_drops.gone.disconnect(_note_sky_gone)
	_world = null
	_changed.clear()
	_watchers.clear()
	_drops.clear()
	_growth.clear()
	_growth_due = false
	_copies.clear()
	_fall = NO_CELL
	_sky_due = false
	_opened.clear()


func _process(delta: float) -> void:
	if _changed.is_empty():  # a client, or nobody joined
		return
	_note_growth(delta)
	_send_cells()
	_send_drop_changes()
	_send_fall_change()
	_send_sky_change()


# --- Messages -----------------------------------------------------------------

## Client to host: the run is loaded, send what happened since the snapshot.
@rpc("any_peer", "call_remote", "reliable")
func watch() -> void:
	var id := multiplayer.get_remote_sender_id()
	if not _session.is_remote_player(id) or not _changed.has(id) or _watchers.has(id):
		return
	_send_drop_changes()  # to the others, so `_drops` is current
	_watchers.append(id)
	_growth_due = true  # its snapshot's numbers are from before it loaded
	var rows := {}
	for drop: int in _drops:
		rows[drop] = (instance_from_id(drop) as Pickup).to_stream()
	drops.rpc_id(id, rows, [], _drops, true)
	_send_fall(id)
	sky.rpc_id(id, _world.sky_drops.to_save(), [] as Array[Vector2i])


## Host to client: cell -> World.cell_state().
@rpc("authority", "call_remote", "reliable")
func cells(states: Dictionary) -> void:
	var main := _session.followed_run()
	if main == null:
		return
	for cell: Vector2i in states:
		(main.world as World).mirror_cell(cell, states[cell])


## Host to client: how far the sapling on each cell has grown, in game days.
@rpc("authority", "call_remote", "reliable")
func growth(cells_grown: PackedVector2Array, days: PackedFloat64Array) -> void:
	var main := _session.followed_run()
	if main != null:
		(main.world as World).forestry.mirror_growth(cells_grown, days)


## Host to client: pickups that appeared (id -> Pickup.to_stream()), the ids of those that are gone and
## id -> player index of those that now fly to a player (0 = to nobody). `full`: `rows` is every pickup there is.
@rpc("authority", "call_remote", "reliable")
func drops(rows: Dictionary, gone: Array, targets: Dictionary, full: bool) -> void:
	var main := _session.followed_run()
	if main == null:
		return
	if full:  # the snapshot's pickups have no ids, and lie where the host's may no longer
		for p: Node in get_tree().get_nodes_in_group("pickups"):
			_remove_drop(p)
		_copies.clear()
	for id: int in rows:
		_copies[id] = _add_drop(main.world, rows[id])
	for id: int in targets:
		if is_instance_valid(_copies.get(id)):
			(_copies[id] as Pickup).magnet_target = (main.coop as Coop).player(targets[id])
	for id: int in gone:
		if is_instance_valid(_copies.get(id)):
			_remove_drop(_copies[id])
		_copies.erase(id)


## Host to client: a meteor is `left` seconds from landing on `cell`; `left` 0 means none is in the air.
@rpc("authority", "call_remote", "reliable")
func falling(cell: Vector2i, left: float) -> void:
	var main := _session.followed_run()
	if main != null:
		(main.world as World).mirror_fall(cell, left)


## Host to client: every sky drop there is (SkyDrops.to_save()) and the cells of those just collected.
@rpc("authority", "call_remote", "reliable")
func sky(rows: Array, opened: Array[Vector2i]) -> void:
	var main := _session.followed_run()
	if main != null:
		(main.world as World).sky_drops.mirror(rows, opened)


# --- Host ---------------------------------------------------------------------

## The signals that carry one cell: whatever they name has changed.
func _cell_signals(world: World) -> Array[Signal]:
	return [world.deposit_depleted, world.deposit_restored, world.meteor_landed, world.forestry.changed,
		world.forage.changed, world.finds.changed, world.poi.changed, world.roads.changed]


func _listen(world: World) -> void:
	if _world == world:
		return
	_world = world
	for noted: Signal in _cell_signals(world):
		noted.connect(_note)
	world.deposit_mined.connect(_note_hit)
	world.sky_drops.changed.connect(_note_sky)
	world.sky_drops.gone.connect(_note_sky_gone)


func _note(cell: Vector2i) -> void:
	for peer: int in _changed:
		_changed[peer][cell] = true


func _note_hit(cell: Vector2i, _item: String) -> void:
	_note(cell)


func _note_sky() -> void:
	_sky_due = true


func _note_sky_gone(_kind: String, cell: Vector2i, opened: bool) -> void:
	if opened:
		_opened.append(cell)


## Saplings grow between their stage changes, which no signal reports. A stopped clock has nothing left to wait for,
## so the client has the host's numbers whenever the game is paused.
func _note_growth(delta: float) -> void:
	_since += delta
	if _since < GROWTH_INTERVAL and GameClock.scaled(delta) > 0.0:
		return
	_since = 0.0
	if _world.forestry.saplings != _growth:
		_growth = _world.forestry.saplings.duplicate()
		_growth_due = true


## Sends the changed cells whole and then the saplings' growth, in that order: a new stage has to arrive with its
## cell, which redraws it, not with the number.
func _send_cells() -> void:
	for peer in _watchers:
		var dirty: Dictionary = _changed[peer]
		if dirty.is_empty():
			continue
		var states := {}
		for cell: Vector2i in dirty:
			states[cell] = _world.cell_state(cell)
		dirty.clear()
		cells.rpc_id(peer, states)
	if not _growth_due:
		return
	_growth_due = false
	var saplings := _world.forestry.saplings
	for peer in _watchers:
		growth.rpc_id(peer, PackedVector2Array(saplings.keys()), PackedFloat64Array(saplings.values()))


## Compares the pickups on the ground with those last sent.
func _send_drop_changes() -> void:
	var rows := {}
	var targets := {}
	var found := {}
	for p: Pickup in get_tree().get_nodes_in_group("pickups"):
		if p.is_queued_for_deletion():
			continue
		var id := p.get_instance_id()
		var target := p.magnet_target.player_index if is_instance_valid(p.magnet_target) else 0
		if not _drops.has(id):
			rows[id] = p.to_stream()
			_drops[id] = 0
		if _drops[id] != target:
			_drops[id] = target
			targets[id] = target
		found[id] = true
	var gone := _drops.keys().filter(func(id: int) -> bool: return not found.has(id))
	for id: int in gone:
		_drops.erase(id)
	if rows.is_empty() and targets.is_empty() and gone.is_empty():
		return
	for peer in _watchers:
		drops.rpc_id(peer, rows, gone, targets, false)


func _send_fall_change() -> void:
	var cell: Vector2i = _world.falling_meteor().get("cell", NO_CELL)
	if cell == _fall:
		return
	_fall = cell
	for peer in _watchers:
		_send_fall(peer)


func _send_fall(peer: int) -> void:
	var fall := _world.falling_meteor()
	var left: float = 0.0 if fall.is_empty() else (1.0 - float(fall.progress)) * World.METEOR_FALL_SECONDS
	falling.rpc_id(peer, fall.get("cell", NO_CELL), left)


func _send_sky_change() -> void:
	if not _sky_due:
		return
	_sky_due = false
	for peer in _watchers:
		sky.rpc_id(peer, _world.sky_drops.to_save(), _opened)
	_opened.clear()


func _forget(peer: int) -> void:
	_watchers.erase(peer)
	_changed.erase(peer)


# --- Client -------------------------------------------------------------------

func _add_drop(world: World, row: Array) -> Pickup:
	var p := Pickup.new()
	p.world = world
	p.from_stream(row)
	world.objects_parent.add_child(p)
	p.global_position = row[1]
	return p


func _remove_drop(p: Node) -> void:
	p.remove_from_group("pickups")  # gone for the views at once, not only when it is freed
	p.queue_free()
