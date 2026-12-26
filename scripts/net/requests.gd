class_name Requests
extends Node
## Online co-op (docs/plan-online-coop.md): what a client's player wants done. The client sends the action and what it
## points at, never an amount, a cost or where the player stands; the host looks those up in its own run, checks the
## action and does it, or says why not. The result reaches the client through the streams.
## New panels that change the run must `ask` too while `World.requests` is set.
## NetSession owns this node, at the same path on both sides.

enum Act { ACCEPT_VISITOR, WAIT_VISITOR, AUTO_JOBS, JOB, ROUTE, RENAME_SETTLER, MOVE_STACK, SORT_BAG, EQUIP, HOTBAR,
	CLAIM_TASK, CLAIM_GIFT, IDENTITY, PLACE, PRESS, RECIPE, PAUSE, KEYS, PLACE_ROW, DEMOLISH, UNDO, PAINT, QUICK_STACK,
	QUEUE, CLEAR_QUEUE, CRYSTAL, READ_LETTER, DRAG_STACK, NAME_BUILDING, PASTE, TRADE, TAKE, LOAD_STACK,
	TAKE_ALL, STORE_MATCHING, CRATE_STACK, CRATE_PRIORITY, CRATE_FILTER, CRATE_LABEL, PLANT, TRAVEL, LOAD_FUEL, DRIVE, BUDDY,
	SCAN_FOR, UPGRADE }
enum View { RECIPES, BOARD, MAILBOX, SCAN, NAME, TRADE, STORAGE, DRILL, HUB, GARDEN, HABITAT, BEACON, BURNER, ROVER, BUDDY }  # what the host has a client open for its player

const NODE_NAME := "Requests"
## How far past BUILD_RANGE a cell may lie: the client's colonist walks ahead of the host's copy (#598), so its screen
## counts the range from up to a cell further on, or 1.41 cells diagonally.
const LEAD_CELLS := 1.5
const REACH_CELLS := 1  # a player's target cell is at most this far from the cell they stand on (Player.REACH)
const QUARTER_TURNS := 4
const NOT_YOURS := "That is the other player's"
const TOO_FAR := "Too far away"
const NO_ROUTE_END := "They can't haul to or from there"

var _world: World  # client: the world whose panels ask through this node
var _spent_strokes := {}  # host: player index -> true, its held stroke ran out of materials until the next press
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
	Act.PRESS: [_press, [TYPE_VECTOR2I, TYPE_INT, TYPE_BOOL]],
	Act.RECIPE: [_pick_recipe, [TYPE_VECTOR2I, TYPE_STRING]],
	Act.PAUSE: [_pause, [TYPE_BOOL]],
	Act.KEYS: [_press_keys, [TYPE_INT, TYPE_BOOL]],
	Act.PLACE_ROW: [_place_row, [TYPE_STRING, TYPE_VECTOR2I, TYPE_INT, TYPE_VECTOR2I]],
	Act.DEMOLISH: [_demolish, [TYPE_VECTOR2I]],
	Act.UNDO: [_undo, []],
	Act.PAINT: [_paint, [TYPE_VECTOR2I, TYPE_STRING, TYPE_BOOL]],
	Act.QUICK_STACK: [_quick_stack, []],
	Act.QUEUE: [_queue_recipe, [TYPE_VECTOR2I, TYPE_STRING, TYPE_BOOL]],
	Act.CLEAR_QUEUE: [_clear_queue, [TYPE_VECTOR2I]],
	Act.CRYSTAL: [_toggle_crystal, [TYPE_VECTOR2I]],
	Act.READ_LETTER: [_read_letter, [TYPE_STRING]],
	Act.DRAG_STACK: [_drag_stack, [TYPE_INT, TYPE_STRING, TYPE_INT]],
	Act.NAME_BUILDING: [_name_building, [TYPE_VECTOR2I, TYPE_STRING]],
	Act.PASTE: [_paste, [TYPE_ARRAY, TYPE_VECTOR2I]],
	Act.TRADE: [_trade, [TYPE_INT]],
	Act.TAKE: [_take, [TYPE_VECTOR2I]],
	Act.PLANT: [_plant, [TYPE_VECTOR2I, TYPE_STRING]],
	Act.LOAD_STACK: [_load_stack, [TYPE_INT, TYPE_STRING, TYPE_VECTOR2I]],
	Act.TAKE_ALL: [_take_all, [TYPE_VECTOR2I]],
	Act.STORE_MATCHING: [_store_matching, [TYPE_VECTOR2I]],
	Act.CRATE_STACK: [_crate_stack, [TYPE_INT, TYPE_STRING, TYPE_VECTOR2I, TYPE_BOOL]],
	Act.CRATE_PRIORITY: [_crate_priority, [TYPE_VECTOR2I, TYPE_INT]],
	Act.CRATE_FILTER: [_crate_filter, [TYPE_VECTOR2I, TYPE_STRING]],
	Act.CRATE_LABEL: [_crate_label, [TYPE_VECTOR2I, TYPE_STRING]],
	Act.TRAVEL: [_travel, [TYPE_VECTOR2I, TYPE_VECTOR2I]],
	Act.LOAD_FUEL: [_load_fuel, [TYPE_VECTOR2I, TYPE_STRING]],
	Act.DRIVE: [_drive, [TYPE_VECTOR2I]],
	Act.BUDDY: [_buddy, [TYPE_INT, TYPE_INT, TYPE_STRING]],
	Act.SCAN_FOR: [_scan_for, [TYPE_STRING]],
	Act.UPGRADE: [_upgrade, [TYPE_VECTOR2I, TYPE_STRING]],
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
	_spent_strokes.clear()


## Client: asks the host to do `act` for `player`, or for this side's own colonist when it is about the whole colony.
func ask(act: Act, args: Array = [], player: Player = null) -> void:
	request.rpc_id(1, player.player_index if player != null else _session.seat, act, args)


func _ask_pause(paused: bool) -> void:
	ask(Act.PAUSE, [paused])


## Client: is `player` the colonist of whoever sits here?
func is_own(player: Player) -> bool:
	return player.player_index == _session.seat


## Client: what its player holds now (keys as PlayerInput.to_bits); the mover stream takes it to the host.
func hold(direction: Vector2, aim: Vector2, held: int) -> void:
	_session.movers.hold(direction, aim, held)


## Client: keeps its own colonist, which walks ahead, to where the host has it.
func prediction() -> Prediction:
	return _session.movers.prediction


## Client: how a request names settler `s`.
func settler_id(s: Settler) -> int:
	return _session.movers.id_of(s)


# --- Messages -----------------------------------------------------------------

## Client to host: the run is loaded. Its colonist here now follows its keys, and what that colonist says and opens
## is for the client's screen.
@rpc("any_peer", "call_remote", "reliable")
func watch() -> void:
	var id := multiplayer.get_remote_sender_id()
	if not _session.is_remote_player(id):
		return
	var player := _player_of(id)
	if player.message.is_connected(_tell.bind(id)):
		return
	# The host's HUD never listens to a remote player.
	player.message.connect(_tell.bind(id))
	player.settler_card_requested.connect(_show_card.bind(id))
	player.fish_caught.connect(_show_catch.bind(id))
	player.screen_requested.connect(_show_view.bind(id))
	player.travel.arrived.connect(_tell_recharge.bind(player, id))
	_tell_recharge(player, id)  # a trip made before this side loaded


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


## Host to client: its player's beacons recharge for `seconds` more.
@rpc("authority", "call_remote", "reliable")
func recharging(seconds: float) -> void:
	var player := _own_player()
	if player != null:
		player.travel.cooldown_left = seconds


## Host to client: its hotbar request is fine, `id` is being placed.
@rpc("authority", "call_remote", "reliable")
func placing(id: String) -> void:
	var player := _own_player()
	if player != null:
		player.start_placing(id)


## Host to client: its player used something that opens `view`; `cell` is the machine for RECIPES, the building for NAME.
@rpc("authority", "call_remote", "reliable")
func opened(view: int, cell: Vector2i) -> void:
	var player := _own_player()
	if player == null:
		return
	if view == View.SCAN:
		player.show_scan()
	elif player.build_state != Player.BuildState.NONE or player.screen is BuildingScreen:
		if view == View.BUDDY and not player.screen is BuddyScreen:
			ask(Act.BUDDY, [BuddyScreen.Do.RELEASE, BuddyScreen.NO_SLOT, ""], player)  # the host holds it still
		return  # the player has opened something else since
	elif view == View.BOARD:
		LogScreen.open_board(player)
	elif view == View.MAILBOX:
		MailboxScreen.open(player)
	elif view == View.TRADE:
		TradeScreen.open(player)
	elif view == View.RECIPES:
		var machine := player.world.building_at(cell) as Machine
		if machine != null:
			player.open_panel(machine)
	elif view == View.DRILL:
		var drill := player.world.building_at(cell) as Drill
		if drill != null:
			DrillScreen.open(player, drill)
	elif view == View.HUB:
		var hub := player.world.building_at(cell) as DroneHub
		if hub != null:
			HubScreen.open(player, hub)
	elif view == View.GARDEN:
		var plot := player.world.building_at(cell) as GardenPlot
		if plot != null:
			GardenScreen.open(player, plot)
	elif view == View.HABITAT:
		var home := player.world.building_at(cell) as Habitat
		if home != null:
			HabitatScreen.open(player, home)
	elif view == View.BEACON:
		var beacon := player.world.building_at(cell) as Beacon
		if beacon != null:
			BeaconScreen.open(player, beacon)
	elif view == View.BURNER:
		var burner := player.world.building_at(cell) as BurnerGen
		if burner != null:
			BurnerScreen.open(player, burner)
	elif view == View.BUDDY:
		if player.buddy != null:
			BuddyScreen.open(player, player.buddy)
	elif view == View.ROVER:
		var rover := player.world.building_at(cell) as Rover
		if rover != null:
			RoverScreen.open(player, rover)
	elif view == View.STORAGE:
		var building := player.world.building_at(cell)
		if StorageScreen.opens(building):
			StorageScreen.open(player, building as StorageScreen.CRATE)
	elif view == View.NAME:
		var building := player.world.building_at(cell)
		if building != null and building.can_name():
			player.name_requested.emit(building)


## Host to client: its player used the settler with mover stream id `id`.
@rpc("authority", "call_remote", "reliable")
func card_opened(id: int) -> void:
	var player := _own_player()
	var settler := _session.movers.copy_of(id) as Settler
	if player != null and settler != null:
		player.settler_card_requested.emit(settler)


## Host to client: its player landed a fish.
@rpc("authority", "call_remote", "reliable")
func landed(item: String, cm: int, first: bool) -> void:
	var player := _own_player()
	if player != null:
		player.fish_caught.emit(item, cm, first)


# --- Client -------------------------------------------------------------------

func _follow_host() -> void:
	var main := _session.followed_run()
	_world = main.world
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


func _tell_recharge(player: Player, peer: int) -> void:
	if multiplayer.get_peers().has(peer):
		recharging.rpc_id(peer, player.travel.cooldown_left)


func _show_view(view: View, cell: Vector2i, peer: int) -> void:
	if multiplayer.get_peers().has(peer):
		opened.rpc_id(peer, view, cell)


func _show_card(settler: Settler, peer: int) -> void:
	if multiplayer.get_peers().has(peer):
		card_opened.rpc_id(peer, _session.movers.id_of(settler))


func _show_catch(item: String, cm: int, first: bool, peer: int) -> void:
	if multiplayer.get_peers().has(peer):
		landed.rpc_id(peer, item, cm, first)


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


## Is `cell` where the client of `player` could have put the cursor? If not, the player hears so.
func _is_in_build_range(player: Player, cell: Vector2i) -> bool:
	if player.travel.is_active() or Vector2(cell - player.world.cell_of(player.global_position)).length() > player.build_range() + LEAD_CELLS:
		player.message.emit(TOO_FAR)
		return false
	return true


## Is `item` what the host has in slot `slot` of `inventory`? It may have changed since the client clicked.
func _holds(inventory: Inventory, slot: int, item: String) -> bool:
	if slot < 0 or slot >= inventory.slots.size():
		return false
	var stack: Variant = inventory.slots[slot]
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
	if not _holds(player.inventory, slot, item):
		return
	var b := _building_in_reach(player, cell)
	if b != null and b.is_storage() and b.storage != null:
		var amount := InventoryBar.transfer_amount(int(player.inventory.slots[slot].count), ctrl, shift, right_click)
		player.inventory.move_stack(slot, amount, b.storage)


func _sort_bag(player: Player) -> void:
	player.sort_bag()


func _equip(player: Player, slot: int, item: String) -> void:
	if _holds(player.inventory, slot, item):
		player.use_slot(slot)


func _use_hotbar(player: Player, slot: int) -> void:
	if slot < 0 or slot >= player.recent_buildings.size():
		return
	var id := player.recent_buildings[slot]
	placing.rpc_id(multiplayer.get_remote_sender_id(), id)
	var missing := Buildings.missing_text(id, player.inventory, player.count_sources())
	if missing != "":
		player.message.emit(missing)


func _claim_task(player: Player, index: int) -> void:
	LogScreen.claim_task(player, index)


func _claim_gift(player: Player, id: String) -> void:
	MailboxScreen.claim_letter_gift(player, id)


func _set_identity(player: Player, colony_name: String, emblem: int, palette: int) -> void:
	var world := player.world
	world.set_colony_identity(ColonyIdentity.sanitize_name(colony_name, world.colony_name), emblem, palette)
	GameSession.set_colony_identity(world.colony_name, world.colony_emblem, world.colony_palette)


## Could the build menu have offered `id`, turned by `rot`?
func _is_on_menu(id: String, rot: int) -> bool:
	if not Buildings.menu_ids().has(id):  # e.g. the crash pod, which costs nothing
		return false
	return rot == 0 or (rot > 0 and rot < QUARTER_TURNS and Buildings.is_rotatable(id))


## `cell` is where the cursor was, `from` the structure a cable starts at. The placement rule and the cost are
## checked by `Player.place_here`, as for the host's own ghost.
func _place(player: Player, id: String, cell: Vector2i, rot: int, from: Vector2i) -> void:
	_spent_strokes.erase(player.player_index)  # a press starts a new stroke
	if not _is_on_menu(id, rot) or not _is_in_build_range(player, cell):
		return
	var world := player.world
	if Buildings.upgrade_from(id) != "" and not Buildings.is_unlocked(id, world.seen_items):
		player.message.emit(Buildings.unlock_hint(id, world.seen_items))  # an upgrade card has no placement rule to say so
	elif id == Buildings.CABLE and world.building_at(from) == null:
		player.message.emit(CableRoute.PICK_START)
	else:
		player.place_for_client(id, cell, rot, from)


## A stroke held from cell `from` to `cell`; `Player.drag_for_client` checks its length, the rule and the cost. The
## client does not know when its stroke has run out, so what it still sends is dropped without another message.
func _place_row(player: Player, id: String, cell: Vector2i, rot: int, from: Vector2i) -> void:
	if _spent_strokes.has(player.player_index) or not _is_on_menu(id, rot):
		return
	if _is_in_build_range(player, cell) and _is_in_build_range(player, from) and player.drag_for_client(id, cell, rot, from):
		_spent_strokes[player.player_index] = true


## `pieces`: the client's copied layout, `cell` where its cursor was.
func _paste(player: Player, pieces: Array, cell: Vector2i) -> void:
	var layout := Blueprint.sanitize(pieces)
	if not layout.is_empty() and _is_in_build_range(player, cell):
		player.paste_for_client(layout, cell)


## `bits`: the keys pressed at the building on `cell`, as PlayerInput.to_bits.
func _press(player: Player, cell: Vector2i, bits: int, shift: bool) -> void:
	if GameClock.is_paused():  # as for a player at this machine: using things is part of the frozen world
		return
	if player.is_sitting():  # then the keys are about the seat
		_press_keys(player, bits, shift)
		return
	var b := _building_in_reach(player, cell)
	if b != null:
		player.use_building(b, PlayerInput.from_bits(bits, Player.BUILDING_KEYS), shift)


## The mineral the client's player picked, for the pulses the host fires for it (#1009).
func _scan_for(player: Player, ore: String) -> void:
	if ore == "" or Scanner.is_mineral(ore):
		player.scanner.choice = ore


## `seen`: the upgrade the client's screen offered for the building on `cell`. A paused or seated player buys nothing.
func _upgrade(player: Player, cell: Vector2i, seen: String) -> void:
	if GameClock.is_paused() or player.is_sitting():
		return
	var b := _building_in_reach(player, cell)
	if b != null:
		var said := player.buy_upgrade(b, seen)
		if said != "":
			player.message.emit(said)


## Keys pressed at whatever the host has in front of the player.
func _press_keys(player: Player, bits: int, shift: bool) -> void:
	player.press_remotely(PlayerInput.from_bits(bits, Player.PRESS_KEYS), shift)


func _demolish(player: Player, cell: Vector2i) -> void:
	if _is_in_build_range(player, cell):
		player.demolish_at(cell)


func _undo(player: Player) -> void:
	player.undo_last()


func _paint(player: Player, cell: Vector2i, hex: String, all_of_type: bool) -> void:
	var is_swatch := ModelLoader.PAINT_PALETTE.any(func(swatch: Dictionary) -> bool: return swatch.hex == hex)
	if (hex == "" or is_swatch) and _is_in_build_range(player, cell):
		player.paint_color = hex
		player.paint_at(cell, all_of_type)


func _quick_stack(player: Player) -> void:
	if not GameClock.is_paused() and not player.travel.is_active():
		player.quick_stack()


## The machine on `cell` when `player` can reach it and it makes `recipe`, else null.
func _machine_for(player: Player, cell: Vector2i, recipe: String) -> Machine:
	var machine := _building_in_reach(player, cell) as Machine
	return machine if machine != null and machine.available_recipes().has(recipe) else null


func _pause(player: Player, paused: bool) -> void:
	GameClock.pause_by_player(paused, player.colonist_name)


func _pick_recipe(player: Player, cell: Vector2i, recipe: String) -> void:
	var machine := _machine_for(player, cell, recipe)
	if machine != null:
		MachineScreen.pick_recipe(player, machine, recipe)


func _queue_recipe(player: Player, cell: Vector2i, recipe: String, many: bool) -> void:
	var machine := _machine_for(player, cell, recipe)
	if machine != null:
		MachineScreen.queue_recipe(player, machine, recipe, many)


func _clear_queue(player: Player, cell: Vector2i) -> void:
	var machine := _building_in_reach(player, cell) as Machine
	if machine != null and machine.can_clear():
		MachineScreen.clear_queue(player, machine)


func _toggle_crystal(player: Player, cell: Vector2i) -> void:
	var machine := _building_in_reach(player, cell) as Machine
	if machine != null:
		MachineScreen.toggle_crystal(player, machine)


## The machine on `cell` when `player` may use it now, else null. A paused game is frozen for them, as in `_press`.
func _usable_machine(player: Player, cell: Vector2i) -> Machine:
	return null if GameClock.is_paused() else _building_in_reach(player, cell) as Machine


## From a machine, a drill or a ripe garden plot. A paused game is frozen for them, as in `_press`.
func _take(player: Player, cell: Vector2i) -> void:
	if GameClock.is_paused():
		return
	var b := _building_in_reach(player, cell)
	if b is Machine:
		MachineScreen.take(player, b as Machine)
	elif b is Drill:
		DrillScreen.take(player, b as Drill)
	elif b is GardenPlot:
		GardenScreen.harvest(player, b as GardenPlot)


func _plant(player: Player, cell: Vector2i, crop: String) -> void:
	var plot := _building_in_reach(player, cell) as GardenPlot
	if plot != null and not GameClock.is_paused():
		GardenScreen.plant(player, plot, crop)


func _load_stack(player: Player, slot: int, item: String, cell: Vector2i) -> void:
	var machine := _usable_machine(player, cell)
	if machine != null and _holds(player.inventory, slot, item):
		MachineScreen.load_stack(player, machine, slot)


## The crate or silo on `cell` when `player` may use it now, else null. A paused game is frozen for them, as in `_press`.
func _usable_storage(player: Player, cell: Vector2i) -> StorageScreen.CRATE:
	if GameClock.is_paused():
		return null
	var b := _building_in_reach(player, cell)
	return b as StorageScreen.CRATE if StorageScreen.opens(b) else null


func _take_all(player: Player, cell: Vector2i) -> void:
	var crate := _usable_storage(player, cell)
	if crate != null:
		StorageScreen.take_all(player, crate)


func _store_matching(player: Player, cell: Vector2i) -> void:
	var crate := _usable_storage(player, cell)
	if crate != null:
		StorageScreen.store_matching(player, crate)


## Also a rover's trunk.
func _crate_stack(player: Player, slot: int, item: String, cell: Vector2i, is_take: bool) -> void:
	var b: Building = _usable_storage(player, cell)
	if b == null and not GameClock.is_paused():
		b = _building_in_reach(player, cell) as Rover
	if b != null and _holds(b.storage if is_take else player.inventory, slot, item):
		StorageScreen.move_stack(player, b, slot, is_take)


func _drive(player: Player, cell: Vector2i) -> void:
	var rover := _building_in_reach(player, cell) as Rover
	if rover != null:
		RoverScreen.drive(player, rover)


## A button of the player's own buddy bot panel; `item` is what the client has in `slot` for a single stack.
func _buddy(player: Player, what: int, slot: int, item: String) -> void:
	var bot := player.buddy
	if bot == null or what < 0 or what >= BuddyScreen.Do.size():
		return
	if what == BuddyScreen.Do.RELEASE:
		bot.is_held = false
		return
	if bot.global_position.distance_to(player.global_position) > BuddyBot.USE_REACH + LEAD_CELLS * World.TILE:
		player.message.emit(TOO_FAR)
		return
	if what == BuddyScreen.Do.TAKE_STACK and not _holds(bot.bag, slot, item):
		return
	if what == BuddyScreen.Do.GIVE_STACK and not _holds(player.inventory, slot, item):
		return
	BuddyScreen.press(player, what as BuddyScreen.Do, slot)


func _crate_priority(player: Player, cell: Vector2i, priority: int) -> void:
	var crate := _usable_storage(player, cell)
	if crate != null and priority >= Building.PRIORITY_LOW and priority <= Building.PRIORITY_HIGH:
		StorageScreen.set_priority(player, crate, priority)


func _crate_filter(player: Player, cell: Vector2i, item: String) -> void:
	var crate := _usable_storage(player, cell)
	if crate != null and crate.filter_choices().has(item):
		StorageScreen.toggle_filter(player, crate, item)


func _crate_label(player: Player, cell: Vector2i, label: String) -> void:
	var crate := _usable_storage(player, cell)
	if crate != null and crate.label_choices().has(label):
		StorageScreen.set_label(player, crate, label)


func _load_fuel(player: Player, cell: Vector2i, item: String) -> void:
	if GameClock.is_paused() or not BurnerGen.FUELS.has(item):
		return
	var burner := _building_in_reach(player, cell) as BurnerGen
	if burner != null:
		BurnerScreen.load_fuel(player, burner, item)


## From the beacon on `cell` to the one on `to_cell`. BeaconTravel checks power, cells, room and the recharge.
func _travel(player: Player, cell: Vector2i, to_cell: Vector2i) -> void:
	if GameClock.is_paused():
		return
	var from := _building_in_reach(player, cell) as Beacon
	var to := player.world.building_at(to_cell) as Beacon
	if from != null and to != null and from != to:
		player.message.emit(player.travel.start(player, from, to))


## `index`: which of today's offers. The host checks the reach, the visit and the bag.
func _trade(player: Player, index: int) -> void:
	var pad := player.world.trade.pad()
	if pad != null and _building_in_reach(player, pad.cell) != null:
		player.message.emit(player.world.trade.accept(index, player.inventory))


func _read_letter(player: Player, id: String) -> void:
	player.world.letters.mark_read(id)  # refuses one that was not delivered


func _name_building(player: Player, cell: Vector2i, text: String) -> void:
	var b := _building_in_reach(player, cell)
	if b != null and b.can_name():
		b.set_given_name(text)


func _drag_stack(player: Player, from: int, item: String, to: int) -> void:
	if _holds(player.inventory, from, item) and to >= 0 and to < player.inventory.slots.size():
		player.drag_stack(from, to)
