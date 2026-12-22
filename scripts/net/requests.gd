class_name Requests
extends Node
## Online co-op (docs/plan-online-coop.md): what a client's player wants done. The client sends the action and what it
## points at, never an amount, a cost or where the player stands; the host looks those up in its own run, checks the
## action and does it, or says why not. The result reaches the client through the streams.
## New panels that change the run must `ask` too while `World.requests` is set.
## NetSession owns this node, at the same path on both sides.

enum Act { ACCEPT_VISITOR, WAIT_VISITOR, AUTO_JOBS, JOB, ROUTE, RENAME_SETTLER, MOVE_STACK, SORT_BAG, EQUIP, HOTBAR,
	CLAIM_TASK, CLAIM_GIFT, IDENTITY, PLACE, PRESS, RECIPE, PAUSE }

const NODE_NAME := "Requests"
const REACH_CELLS := 1  # a player's target cell is at most this far from the cell they stand on (Player.REACH)
const QUARTER_TURNS := 4
const NOT_YOURS := "That is the other player's"
const TOO_FAR := "Too far away"
const NO_ROUTE_END := "They can't haul to or from there"

var _world: World  # client: the world whose panels ask through this node
## Act -> [the host's method for it, the types of the arguments after the player].
var _handlers := {
	Act.ACCEPT_VISITOR: [_accept_visitor, []],
	Act.WAIT_VISITOR: [_wait_visitor, []],
	Act.AUTO_JOBS: [_set_auto_jobs, [TYPE_BOOL]],
	Act.JOB: [_set_job, [TYPE_INT, TYPE_STRING]],
	Act.ROUTE: [_set_route_end, [TYPE_INT, TYPE_BOOL, TYPE_VECTOR2I]],
	Act.RENAME_SETTLER: [_rename_settler, [TYPE_INT, TYPE_STRING]],
	Act.MOVE_STACK: [_move_stack, [TYPE_INT, TYPE_STRING, TYPE_VECTOR2I, TYPE_BOOL, TYPE_BOOL, TYPE_BOOL]],
	Act.SORT_BAG: [_sort_bag, []],
	Act.EQUIP: [_equip, [TYPE_INT, TYPE_STRING]],
	Act.HOTBAR: [_use_hotbar, [TYPE_INT]],
	Act.CLAIM_TASK: [_claim_task, [TYPE_INT]],
	Act.CLAIM_GIFT: [_claim_gift, [TYPE_STRING]],
	Act.IDENTITY: [_set_identity, [TYPE_STRING, TYPE_INT, TYPE_INT]],
	Act.PLACE: [_place, [TYPE_STRING, TYPE_VECTOR2I, TYPE_INT, TYPE_VECTOR2I]],
	Act.PRESS: [_press, [TYPE_VECTOR2I, TYPE_STRING, TYPE_BOOL]],
	Act.RECIPE: [_pick_recipe, [TYPE_VECTOR2I, TYPE_STRING]],
	Act.PAUSE: [_pause, [TYPE_BOOL]],
}
@onready var _session := get_parent() as NetSession


func _init() -> void:
	name = NODE_NAME


func _ready() -> void:
	_session.joined.connect(_follow_host)
	GameClock.pause_asked.connect(_ask_pause)


## Forgets the session's run.
func reset() -> void:
	if is_instance_valid(_world):
		_world.requests = null
	_world = null


## Client: asks the host to do `act` for `player`, or for this side's own colonist when it is about the whole colony.
func ask(act: Act, args: Array = [], player: Player = null) -> void:
	request.rpc_id(1, player.player_index if player != null else _session.seat, act, args)


func _ask_pause(paused: bool) -> void:
	ask(Act.PAUSE, [paused])


## Client: how a request names settler `s`.
func settler_id(s: Settler) -> int:
	return _session.movers.id_of(s)


# --- Messages -----------------------------------------------------------------

## Client to host: the run is loaded; what the host's copy of its colonist says is for the client's screen.
@rpc("any_peer", "call_remote", "reliable")
func watch() -> void:
	var id := multiplayer.get_remote_sender_id()
	if not _session.is_remote_player(id):
		return
	var main := _session.followed_run()
	var player := _player_of(id)
	if player.message.is_connected(main.hud.show_message):
		player.message.disconnect(main.hud.show_message)
		player.message.connect(_tell.bind(id))


## Client to host: `act` for the player in slot `index`, which must be the sender's own.
@rpc("any_peer", "call_remote", "reliable")
func request(index: int, act: int, args: Array) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not _session.is_remote_player(id) or not _is_well_formed(act, args):
		return
	var player := _player_of(id)
	if player.player_index != index:
		_tell(NOT_YOURS, id)
		return
	_perform(player, act, args)


## Host to client: a message for its player.
@rpc("authority", "call_remote", "reliable")
func told(text: String) -> void:
	var player := _own_player()
	if player != null:
		player.message.emit(text)


## Host to client: its hotbar request is fine, `id` is being placed.
@rpc("authority", "call_remote", "reliable")
func placing(id: String) -> void:
	var player := _own_player()
	if player != null:
		player.start_placing(id)


# --- Client -------------------------------------------------------------------

func _follow_host() -> void:
	_world = _session.followed_run().world
	_world.requests = self
	watch.rpc_id(1)


func _own_player() -> Player:
	var main := _session.followed_run()
	return (main.coop as Coop).player(_session.seat) if main != null else null


# --- Host ---------------------------------------------------------------------

func _player_of(peer: int) -> Player:
	var coop: Coop = _session.followed_run().coop
	return coop.player(coop.remote_index(peer))


func _tell(text: String, peer: int) -> void:
	if multiplayer.get_peers().has(peer):
		told.rpc_id(peer, text)


func _is_well_formed(act: int, args: Array) -> bool:
	if not _handlers.has(act):
		return false
	var types: Array = _handlers[act][1]
	if args.size() != types.size():
		return false
	for i in types.size():
		if typeof(args[i]) != types[i]:
			return false
	return true


func _perform(player: Player, act: int, args: Array) -> void:
	(_handlers[act][0] as Callable).callv([player] + args)


## The building on `cell` when the host has `player` standing next to it, else null and the player hears so.
func _building_in_reach(player: Player, cell: Vector2i) -> Building:
	var b := player.world.building_at(cell)
	var here: Array[Vector2i] = [player.world.cell_of(player.global_position)]
	if b == null or player.travel.is_active() or Logistics.cell_gap(here, b.cells()) > REACH_CELLS:
		player.message.emit(TOO_FAR)
		return null
	return b


## Is `item` what the host has in slot `slot` of the bag? The bag may have changed since the client clicked.
func _holds(player: Player, slot: int, item: String) -> bool:
	if slot < 0 or slot >= player.inventory.slots.size():
		return false
	var stack: Variant = player.inventory.slots[slot]
	return stack != null and stack.id == item


## The resident a request names, null when there is none (any more).
func _resident(player: Player, id: int) -> Settler:
	var s := _session.movers.mover_of(id) as Settler
	return s if s != null and player.world.colony.settlers.has(s) else null


func _accept_visitor(player: Player) -> void:
	var colony := player.world.colony
	var visitor := colony.visitor
	if visitor != null:  # else the other player has answered already
		player.message.emit(visitor.settler_name + " moves in" if colony.accept_visitor() else Colony.NO_BED)


func _wait_visitor(player: Player) -> void:
	var colony := player.world.colony
	if colony.visitor != null:
		colony.wait_visitor()
		player.message.emit(colony.visitor.settler_name + " will wait in the yard")


func _set_auto_jobs(player: Player, on: bool) -> void:
	player.world.colony.set_auto_jobs(on)
	player.world.colony.rebalance_if_needed()


func _set_job(player: Player, id: int, job: String) -> void:
	var s := _resident(player, id)
	if s != null and Jobs.JOBS.has(job):
		player.world.colony.set_auto_jobs(false)
		s.set_job(job)


func _set_route_end(player: Player, id: int, is_to: bool, cell: Vector2i) -> void:
	var s := _resident(player, id)
	if s == null:
		return
	var b := player.world.building_at(cell)
	if cell != Settler.NO_CELL and (b == null or b.cell != cell or not s.can_haul_at(b, is_to)):
		player.message.emit(NO_ROUTE_END)
		return
	s.set_route_end(is_to, cell)


func _rename_settler(player: Player, id: int, new_name: String) -> void:
	var s := _session.movers.mover_of(id) as Settler
	if s != null and (s == player.world.colony.visitor or player.world.colony.settlers.has(s)):
		s.settler_name = Characters.sanitize_name(new_name, s.settler_name)


## A click on a bag slot while facing a storage; how many that moves follows from the host's own bag.
func _move_stack(player: Player, slot: int, item: String, cell: Vector2i, ctrl: bool, shift: bool, right_click: bool) -> void:
	if not _holds(player, slot, item):
		return
	var b := _building_in_reach(player, cell)
	if b != null and b.is_storage() and b.storage != null:
		var amount := InventoryBar.transfer_amount(int(player.inventory.slots[slot].count), ctrl, shift, right_click)
		player.inventory.move_stack(slot, amount, b.storage)


func _sort_bag(player: Player) -> void:
	player.sort_bag()


func _equip(player: Player, slot: int, item: String) -> void:
	if _holds(player, slot, item):
		player.equip(slot)


func _use_hotbar(player: Player, slot: int) -> void:
	if slot < 0 or slot >= player.recent_buildings.size():
		return
	var id := player.recent_buildings[slot]
	placing.rpc_id(multiplayer.get_remote_sender_id(), id)
	var missing := Buildings.missing_text(id, player.inventory, player.count_sources())
	if missing != "":
		player.message.emit(missing)


func _claim_task(player: Player, index: int) -> void:
	player.claim_task(index)


func _claim_gift(player: Player, id: String) -> void:
	player.claim_letter_gift(id)


func _set_identity(player: Player, colony_name: String, emblem: int, palette: int) -> void:
	var world := player.world
	world.set_colony_identity(ColonyIdentity.sanitize_name(colony_name, world.colony_name), emblem, palette)
	GameSession.set_colony_identity(world.colony_name, world.colony_emblem, world.colony_palette)


## `cell` is where the cursor was, `from` the structure a cable starts at. The placement rule and the cost are
## checked by `Player.place_here`, as for the host's own ghost.
func _place(player: Player, id: String, cell: Vector2i, rot: int, from: Vector2i) -> void:
	if not Buildings.menu_ids().has(id):  # e.g. the crash pod, which costs nothing
		return
	if rot != 0 and (rot < 0 or rot >= QUARTER_TURNS or not Buildings.is_rotatable(id)):
		return
	var world := player.world
	if player.travel.is_active() or Vector2(cell - world.cell_of(player.global_position)).length() > Player.BUILD_RANGE:
		player.message.emit(TOO_FAR)
	elif Buildings.upgrade_from(id) != "" and not Buildings.is_unlocked(id, world.seen_items):
		player.message.emit(Buildings.unlock_hint(id, world.seen_items))  # an upgrade card has no placement rule to say so
	elif id == Buildings.CABLE and world.building_at(from) == null:
		player.message.emit(CableRoute.PICK_START)
	else:
		player.place_for_client(id, cell, rot, from)


func _press(player: Player, cell: Vector2i, key: String, shift: bool) -> void:
	if GameClock.is_paused():  # as for a player at this machine: using things is part of the frozen world
		return
	if player.is_sitting():
		player.stand()
		return
	var b := _building_in_reach(player, cell)
	if b != null:
		var text := player.press_on(b, key, shift)
		if text != "":
			player.message.emit(text)


func _pause(player: Player, paused: bool) -> void:
	GameClock.pause_by_player(paused, player.colonist_name)


func _pick_recipe(player: Player, cell: Vector2i, recipe: String) -> void:
	var machine := _building_in_reach(player, cell) as Machine
	if machine != null and machine.available_recipes().has(recipe):
		player.pick_recipe(machine, recipe)
