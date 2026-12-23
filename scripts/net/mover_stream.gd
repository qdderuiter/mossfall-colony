class_name MoverStream
extends Node
## Online co-op (docs/plan-online-coop.md): the host sends where every player, buddy bot, drone, truck, settler and animal
## is, 20 times a second, and the client moves its own copies there. A reliable `roster` says who each stream id is
## whenever that set changes; an unreliable `movers` message carries packed records for those that moved.
## The other way, the client says at the same pace what its player holds, and at once when that changes; the host moves
## that colonist itself. The client walks its own copy ahead of that and only corrects it (see Prediction).
## NetSession owns this node, at the same path on both sides.

enum Kind { PLAYER, BUDDY, DRONE, SETTLER, ANIMAL, TRUCK }  # first element of a roster row

const NODE_NAME := "Movers"
const INTERVAL := 1.0 / 20.0  # seconds between messages
const INTERVAL_SLACK := 0.001  # three frames of 1/60 s add up to a hair under INTERVAL
const QUANT := 2.0  # a coordinate travels in half px: the Large map's 512 cells x 64 px x 2 fills a u16
const MAX_COORD := 65535
const RECORD_BYTES := 7  # u16 id, u16 x, u16 y, u8 flags
const RESEND_TICKS := 5  # a changed record is sent this many ticks running, so a lost message does no harm
const FULL_EVERY := 20  # ticks between messages that carry every mover
const SNAP_PX := 192.0  # three cells: nothing walks or flies this far in one tick, so it jumped (a beacon, a door)
const WALKING_SPEED := 1.0  # px/s above which a colonist or buddy bot counts as moving
const SWING_PROGRESS := 0.5  # any mining progress makes the view swing the pick
const NO_HOME := Vector2i(-1, -1)  # the home of the visitor waiting in the yard
# Flags: the facing in eighth turns, then per kind. An animal has its state above the facing; a drone's whole
# byte is what it carries, 1 + the index in Items.ITEMS, 0 when empty.
const FACINGS := 8
const FACING_MASK := 7
const MOVING := 8
const SWINGING := 16  # players
const INDOORS := 16  # settlers
const LOADED := 16  # trucks
const ROOTED := 32  # players: travelling, asleep or seated, so its keys don't walk it
const STATE_SHIFT := 3  # animals: index in the species' `clips`


## Client: one copy of a host mover, easing from where it was to where the host last had it.
class Shown extends RefCounted:
	var mover: Object  # Player, BuddyBot, Drone, Truck, Settler or Fauna.Animal
	var row: Array  # its roster row
	var from := Vector2.ZERO
	var to := Vector2.INF  # INF until the first record
	var age := 0.0  # seconds since the last record

	func _init(p_mover: Object, p_row: Array) -> void:
		mover = p_mover
		row = p_row


var _watchers: Array[int] = []  # host: peers whose run is loaded
var _ids := {}  # host: a mover's instance id -> its stream id, never reused within a session
var _roster := {}  # host: stream id -> row, as last sent
var _records := {}  # host: stream id -> [record as Vector3i(x, y, flags), tick it last changed]
var _tick := 0
var _since := 0.0  # host: seconds since the last tick
var _shown := {}  # client: stream id -> Shown
var prediction := Prediction.new()  # client: its own colonist, ahead of the host
var _followers := {}  # host: slot of a client's player -> Prediction.Follower
var _hold_tick := 0  # client: the physics tick of the last `hold`
var _direction := Vector2.ZERO  # client: where its player walks
var _sent_direction := Vector2.ZERO  # client: the same, as the last message said
var _sent_held := 0  # client: _held in the last message
var _aim := Vector2.ZERO  # client: where its right stick pointed since the last message
var _held := 0  # client: the keys held since the last message, as PlayerInput.to_bits
var _releases := 0  # client: messages left that say everything was let go
@onready var _session := get_parent() as NetSession


func _init() -> void:
	name = NODE_NAME


func _ready() -> void:
	_session.joined.connect(func() -> void: watch.rpc_id(1))
	multiplayer.peer_disconnected.connect(func(id: int) -> void: _watchers.erase(id))


## Forgets the session's peers and ids.
func reset() -> void:
	_watchers.clear()
	_ids.clear()
	_roster.clear()
	_records.clear()
	_shown.clear()
	prediction = Prediction.new()
	_followers.clear()
	_direction = Vector2.ZERO
	_sent_direction = Vector2.ZERO
	_sent_held = 0
	_aim = Vector2.ZERO
	_held = 0
	_releases = 0


## The stream id of `mover` on either side, 0 when it has none (yet).
func id_of(mover: Object) -> int:
	for id: int in _shown:  # client; empty on the host
		if (_shown[id] as Shown).mover == mover:
			return id
	return _ids.get(mover.get_instance_id(), 0)


## Host: the mover sent under stream id `id`, null when there is none (any more).
func mover_of(id: int) -> Object:
	var instance: Variant = _ids.find_key(id)
	return instance_from_id(instance) if instance != null and is_instance_id_valid(instance) else null


## Client: this side's copy of the host's mover `id`, null when it has none.
func copy_of(id: int) -> Object:
	var shown: Shown = _shown.get(id)
	return shown.mover if shown != null and is_instance_valid(shown.mover) else null


## Client: its player holds these in this physics tick. A short tap stays until a message has told it. A start, a stop or
## a turn goes out with this frame: waiting for the next message would have the host walk on for longer than this side.
func hold(direction: Vector2, aim: Vector2, held: int) -> void:
	_hold_tick = Engine.get_physics_frames()
	if Prediction.is_turn(_sent_direction, direction) or held != _sent_held:
		_since = INTERVAL
	if direction != Vector2.ZERO or _direction == _sent_direction:
		_direction = direction
	if aim != Vector2.ZERO:
		_aim = aim
	_held |= held


func _process(delta: float) -> void:
	var main := _session.followed_run()
	if main == null:
		return
	_ease(main.world, delta)
	prediction.settle(delta)
	var is_client := _session.seat != 0
	if not is_client and _watchers.is_empty():
		return
	_since += delta
	if _since < INTERVAL - INTERVAL_SLACK:
		return
	_since = minf(_since - INTERVAL, INTERVAL)  # one message after a slow frame, not a burst
	if is_client:
		_send_held()
		return
	_tick += 1
	_send(main)


# --- Messages -----------------------------------------------------------------

## Client to host: the run is loaded, start streaming.
@rpc("any_peer", "call_remote", "reliable")
func watch() -> void:
	var id := multiplayer.get_remote_sender_id()
	if not _session.is_remote_player(id) or _watchers.has(id):
		return
	_watchers.append(id)
	_followers.erase((_session.followed_run().coop as Coop).remote_index(id))  # of whoever sat there before
	_roster.clear()  # so the next tick sends the roster and every mover


## Client to host: the direction, right stick and keys its player holds at its physics tick `tick`. Where that takes the
## colonist is the host's to work out.
@rpc("any_peer", "call_remote", "unreliable_ordered")
func holding(tick: int, direction: Vector2, aim: Vector2, held: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not _session.is_remote_player(id) or not direction.is_finite() or not aim.is_finite():
		return
	var coop: Coop = _session.followed_run().coop
	var index := coop.remote_index(id)
	(_followers.get_or_add(index, Prediction.Follower.new()) as Prediction.Follower).hear(tick, direction, held)
	coop.player(index).hold_remotely(direction.limit_length(), aim.limit_length(), PlayerInput.from_bits(held, Player.HELD_KEYS))


## Host to client: every mover there is, stream id -> [Kind, what identifies it].
@rpc("authority", "call_remote", "reliable")
func roster(list: Dictionary) -> void:
	var main := _session.followed_run()
	if main == null:
		return
	var before := _shown
	_shown = {}
	var claimed := {}  # instance id -> true: one copy per stream id
	for id: int in list:
		var known: Shown = before.get(id)
		if known != null and is_instance_valid(known.mover):
			_shown[id] = known
			claimed[known.mover.get_instance_id()] = true
	for id: int in list:
		var row: Array = list[id]
		if not _shown.has(id):
			var mover := _find(main, row, claimed)
			if mover == null:
				continue
			claimed[mover.get_instance_id()] = true
			_shown[id] = Shown.new(mover, row)
		var shown: Shown = _shown[id]
		shown.row = row
		if row[0] == Kind.SETTLER:
			_house(main.world, shown.mover as Settler, row[4])
	_drop_unlisted(main, claimed)


## Host to client: the tick (u32) of this client that its own colonist's record belongs to, then RECORD_BYTES per mover.
@rpc("authority", "call_remote", "unreliable_ordered")
func movers(data: PackedByteArray) -> void:
	var main := _session.followed_run()
	if main == null:
		return
	var buf := StreamPeerBuffer.new()
	buf.data_array = data
	var tick := buf.get_u32()
	while buf.get_available_bytes() >= RECORD_BYTES:
		var id := buf.get_u16()
		var x := buf.get_u16()
		var y := buf.get_u16()
		var flags := buf.get_u8()
		var shown: Shown = _shown.get(id)
		if shown == null or not is_instance_valid(shown.mover):
			continue
		if shown.mover is Player and (shown.mover as Player).player_index == _session.seat:
			_correct_own(shown.mover as Player, tick, Vector2(x, y) / QUANT, flags)
		else:
			_show(main.world, shown, Vector2(x, y) / QUANT, flags)


# --- Host ---------------------------------------------------------------------

func _send(main: Node) -> void:
	var found := _movers(main)
	var list := {}
	for id: int in found:
		list[id] = found[id][0]
	var changed := list != _roster
	if changed:
		_roster = list
		for peer in _watchers:
			_send_roster(peer, list)
	var data := _pack(main.world, found, changed or _tick % FULL_EVERY == 0)
	if not data.is_empty():
		for peer in _watchers:
			var follower: Prediction.Follower = _followers.get((main.coop as Coop).remote_index(peer))
			var header := StreamPeerBuffer.new()
			header.put_u32(follower.tick() if follower != null else 0)
			_send_records(peer, header.data_array + data)


func _send_roster(peer: int, list: Dictionary) -> void:
	roster.rpc_id(peer, list)


func _send_records(peer: int, data: PackedByteArray) -> void:
	movers.rpc_id(peer, data)


## Stream id -> [roster row, mover] for everything that moves in `main`.
func _movers(main: Node) -> Dictionary:
	var world: World = main.world
	var found := {}
	for p: Player in (main.coop as Coop).players():
		_add(found, p, [Kind.PLAYER, p.player_index, str(GameSession.character_for(p.player_index).id), p.colonist_name])
		if p.buddy != null:
			_add(found, p.buddy, [Kind.BUDDY, p.player_index])
	for b: Building in world.buildings.values():
		if b is DroneHub:
			var drones: Array = (b as DroneHub).drones
			for slot in drones.size():
				_add(found, drones[slot], [Kind.DRONE, b.cell, slot])
	for truck: Truck in world.haul.trucks():
		_add(found, truck, [Kind.TRUCK, HaulRoutes.home_of(truck)])
	for s in world.colony.settlers:
		_add(found, s, _settler_row(s, s.home.cell))
	if world.colony.visitor != null:
		_add(found, world.colony.visitor, _settler_row(world.colony.visitor, NO_HOME))
	for i in world.fauna.animals.size():
		_add(found, world.fauna.animals[i], [Kind.ANIMAL, i])
	return found


func _add(found: Dictionary, mover: Object, row: Array) -> void:
	var id: int = _ids.get_or_add(mover.get_instance_id(), _ids.size() + 1)
	found[id] = [row, mover]


func _settler_row(s: Settler, home: Vector2i) -> Array:
	return [Kind.SETTLER, s.settler_name, s.suit_color.to_html(false), s.accent_color.to_html(false), home, s.traits, s.like]


## The records of the movers that changed in the last RESEND_TICKS ticks, or of all of them when `full`. A client's own
## colonist is always among them while its player holds something: it may walk there and stand still here.
func _pack(world: World, found: Dictionary, full: bool) -> PackedByteArray:
	var buf := StreamPeerBuffer.new()
	for id: int in found:
		var mover: Object = found[id][1]
		var at := _position(world, mover)
		var record := Vector3i(clampi(roundi(at.x * QUANT), 0, MAX_COORD), clampi(roundi(at.y * QUANT), 0, MAX_COORD), _flags(world, mover))
		var last: Array = _records.get(id, [])
		if last.is_empty() or last[0] != record:
			last = [record, _tick]
			_records[id] = last
		var follower: Prediction.Follower = _followers.get((mover as Player).player_index) if mover is Player else null
		if full or _tick - int(last[1]) < RESEND_TICKS or (follower != null and follower.is_live()):
			buf.put_u16(id)
			buf.put_u16(record.x)
			buf.put_u16(record.y)
			buf.put_u8(record.z)
	return buf.data_array


func _flags(world: World, mover: Object) -> int:
	if mover is Drone:
		var drone := mover as Drone
		return Items.ITEMS.keys().find(drone.cargo_id) + 1 if drone.cargo > 0 else 0
	if mover is Truck:
		var truck := mover as Truck
		return _eighths(truck.facing) | (MOVING if truck.moving else 0) | (LOADED if truck.loaded else 0)
	if mover is Fauna.Animal:
		var animal := mover as Fauna.Animal
		var state: int = Fauna.SPECIES[animal.species].clips.keys().find(animal.state)
		return state << STATE_SHIFT | _eighths(world.fauna.facing_of(animal))
	if mover is Player:
		var p := mover as Player
		var is_rooted := p.travel.is_active() or p.is_sleeping() or p.is_sitting()
		return _eighths(p.facing) | (MOVING if p.velocity.length() > WALKING_SPEED else 0) | (SWINGING if p.is_swinging() else 0) \
			| (ROOTED if is_rooted else 0)
	if mover is BuddyBot:
		var bot := mover as BuddyBot
		return _eighths(bot.velocity) | (MOVING if bot.velocity.length() > WALKING_SPEED else 0)
	var s := mover as Settler
	return _eighths(s.facing) | (MOVING if s.moving else 0) | (INDOORS if s.at_home else 0)


static func _eighths(direction: Vector2) -> int:
	return posmod(roundi(direction.angle() / (TAU / FACINGS)), FACINGS)


static func _position(world: World, mover: Object) -> Vector2:
	if mover is Fauna.Animal:
		return world.fauna.position_of(mover as Fauna.Animal)
	return (mover as Node2D).global_position


# --- Client -------------------------------------------------------------------

## Sent while anything is held and RESEND_TICKS times after, so a lost message does no harm.
func _send_held() -> void:
	if _direction != Vector2.ZERO or _aim != Vector2.ZERO or _held != 0:
		_releases = RESEND_TICKS
	elif _releases > 0:
		_releases -= 1
	else:
		return
	holding.rpc_id(1, _hold_tick, _direction, _aim, _held)
	_sent_direction = _direction
	_sent_held = _held
	_aim = Vector2.ZERO
	_held = 0


## This side's copy of a roster row: the one the snapshot brought, else a new one. Null when it can't have one.
func _find(main: Node, row: Array, claimed: Dictionary) -> Object:
	var world: World = main.world
	match row[0]:
		Kind.PLAYER, Kind.BUDDY:
			var coop: Coop = main.coop
			var p := coop.player(row[1])
			if p == null and row[0] == Kind.PLAYER:  # joined after this side did
				p = coop.mirror_join(row[1], row[2], row[3])
			if p == null:
				return null
			var body: Node = p if row[0] == Kind.PLAYER else p.add_buddy()
			body.set_physics_process(body is Player and p.player_index == _session.seat)  # reads its keys and walks ahead
			return body
		Kind.DRONE:
			var own := _hub_drone(world, row[1], row[2])
			return own if own != null else _loose_drone(world, row[1], row[2])
		Kind.TRUCK:
			return world.haul.mirror_truck(row[1])
		Kind.SETTLER:
			return _settler(world, row, claimed)
		Kind.ANIMAL:
			return world.fauna.animals[row[1]] if row[1] < world.fauna.animals.size() else null
	return null


## Drone `slot` of the hub at `cell`, null when this side has no such hub.
func _hub_drone(world: World, cell: Vector2i, slot: int) -> Drone:
	var hub := world.building_at(cell) as DroneHub
	return hub.drones[slot] if hub != null and hub.cell == cell and slot < hub.drones.size() else null


## A drone of a hub built after joining, drawn without one until this side has the building.
func _loose_drone(world: World, cell: Vector2i, slot: int) -> Drone:
	var drone := Drone.new()
	drone.name = "Drone_%d_%d_%d" % [cell.x, cell.y, slot]
	drone.home = world.center_of(cell)
	world.objects_parent.add_child(drone)
	return drone


## The settler of that name and colours no other stream id has, else a new one, indoors until its first record.
func _settler(world: World, row: Array, claimed: Dictionary) -> Settler:
	for s: Settler in get_tree().get_nodes_in_group("settlers"):
		if not claimed.has(s.get_instance_id()) and not s.is_queued_for_deletion() and s.settler_name == row[1] \
				and s.suit_color.to_html(false) == row[2] and s.accent_color.to_html(false) == row[3]:
			return s
	var s := Settler.new()
	s.apply_identity({"name": row[1], "suit": Color.html(row[2]), "accent": Color.html(row[3]), "traits": row[5], "like": row[6]})
	s.colony = world.colony
	s.world = world
	s.position = world.objects_parent.to_local(world.center_of(world.gen.spawn_cell))
	world.objects_parent.add_child(s)
	if row[4] != NO_HOME and not world.building_at(row[4]) is Habitat:
		world.colony.settler_added.emit(s)  # no habitat here yet: drawn, but not one of the colony's residents
	return s


## Waiting in the yard or living at `home`, as on the host.
func _house(world: World, s: Settler, home: Vector2i) -> void:
	var colony := world.colony
	if home == NO_HOME:
		if colony.visitor != s:
			s.visitor = true
			colony.visitor = s
			colony.visitor_arrived.emit(s)
		return
	if colony.visitor == s:  # accepted on the host
		colony.visitor = null
		s.visitor = false
	var habitat := world.building_at(home) as Habitat
	if habitat == null or colony.settlers.has(s):
		return
	s.home = habitat
	habitat.residents.append(s)
	colony.settlers.append(s)
	colony.settler_added.emit(s)


## Removes the settlers, drones, trucks and buddy bots the host no longer has.
func _drop_unlisted(main: Node, claimed: Dictionary) -> void:
	var world: World = main.world
	for s: Settler in get_tree().get_nodes_in_group("settlers"):
		if not claimed.has(s.get_instance_id()) and not s.is_queued_for_deletion():
			s.cargo = {}  # what it carried is the host's to put back
			world.colony.remove_settler(s)
	for drone: Drone in get_tree().get_nodes_in_group("drones"):
		if not claimed.has(drone.get_instance_id()):
			if drone.hub != null:
				drone.hub.drones.erase(drone)
			drone.queue_free()
	world.haul.drop_unlisted(claimed)
	for p: Player in (main.coop as Coop).players():
		if p.player_index != _session.seat and not claimed.has(p.get_instance_id()):  # left the host's run
			(main.coop as Coop).mirror_leave(p.player_index)
			continue
		if p.buddy != null and not claimed.has(p.buddy.get_instance_id()):
			p.buddy.queue_free()
			p.buddy = null


## Takes in one record: the pose at once, the position over the next INTERVAL.
func _show(world: World, shown: Shown, at: Vector2, flags: int) -> void:
	var was_indoors: bool = shown.mover is Settler and (shown.mover as Settler).at_home
	_pose(world, shown.mover, at, flags)
	var here := _position(world, shown.mover)
	var jumps := was_indoors or not shown.to.is_finite() or here.distance_to(at) > SNAP_PX
	shown.from = at if jumps else here
	shown.to = at
	shown.age = 0.0


## Takes in one record of this side's own colonist, which walks ahead by itself (see Player).
func _correct_own(p: Player, tick: int, at: Vector2, flags: int) -> void:
	prediction.can_walk = flags & ROOTED == 0
	if not prediction.can_walk or prediction.is_caught_up(tick):
		p.facing = _facing_in(flags)
	p.mine_progress = SWING_PROGRESS if flags & SWINGING != 0 else 0.0
	prediction.correct(tick, at)


static func _facing_in(flags: int) -> Vector2:
	return Vector2.from_angle((flags & FACING_MASK) * TAU / FACINGS)


func _pose(world: World, mover: Object, at: Vector2, flags: int) -> void:
	var facing := _facing_in(flags)
	var moving := flags & MOVING != 0
	if mover is Drone:
		var drone := mover as Drone
		drone.cargo = 1 if flags > 0 else 0  # the view only shows whether and what
		drone.cargo_id = str(Items.ITEMS.keys()[flags - 1]) if flags > 0 and flags <= Items.ITEMS.size() else ""
	elif mover is Truck:
		var truck := mover as Truck
		truck.facing = facing
		truck.moving = moving
		truck.loaded = flags & LOADED != 0
	elif mover is Fauna.Animal:
		var animal := mover as Fauna.Animal
		var states: Array = Fauna.SPECIES[animal.species].clips.keys()
		animal.state = states[mini(flags >> STATE_SHIFT, states.size() - 1)]
		animal.mirrored_facing = facing
	elif mover is Player:
		var p := mover as Player
		p.facing = facing
		p.velocity = facing * Player.SPEED if moving else Vector2.ZERO
		p.target_cell = world.cell_of(at + facing * Player.REACH)
		p.mine_progress = SWING_PROGRESS if flags & SWINGING != 0 else 0.0
	elif mover is BuddyBot:
		(mover as BuddyBot).velocity = facing * BuddyBot.MAX_SPEED if moving else Vector2.ZERO
	else:
		var s := mover as Settler
		s.facing = facing
		s.moving = moving
		s.at_home = flags & INDOORS != 0


func _ease(world: World, delta: float) -> void:
	for shown: Shown in _shown.values():
		if not is_instance_valid(shown.mover):
			continue
		if shown.row[0] == Kind.DRONE and (shown.mover as Drone).hub == null:
			_give_hub(world, shown)
		if shown.row[0] == Kind.SETTLER and (shown.mover as Settler).home == null and shown.row[4] != NO_HOME:
			_house(world, shown.mover as Settler, shown.row[4])  # its habitat was built after the roster came
		if shown.to.is_finite():
			shown.age += delta
			_move(world, shown.mover, shown.from.lerp(shown.to, minf(shown.age / INTERVAL, 1.0)))


## Once this side has the hub of a loose drone, its own drone takes over, so none is drawn twice.
func _give_hub(world: World, shown: Shown) -> void:
	var own := _hub_drone(world, shown.row[1], shown.row[2])
	if own == null:
		return
	var loose := shown.mover as Drone
	own.global_position = loose.global_position
	own.cargo = loose.cargo
	own.cargo_id = loose.cargo_id
	loose.queue_free()
	shown.mover = own


func _move(world: World, mover: Object, at: Vector2) -> void:
	if not mover is Fauna.Animal:
		(mover as Node2D).global_position = at
		return
	var animal := mover as Fauna.Animal
	animal.mirrored_at = at
	var half := animal.mirrored_facing * World.TILE / 2.0  # its two cells lie either side of its middle
	animal.tail = world.cell_of(at - half)
	animal.cell = world.cell_of(at + half)
	animal.next = Fauna.NO_CELL
