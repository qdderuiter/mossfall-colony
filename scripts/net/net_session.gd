class_name NetSession
extends Node
## Online co-op by address (docs/plan-online-coop.md): the host opens the run it is playing, a client is checked
## (protocol, versions, map) and then loads the host's save as a mirror. A session lasts as long as its run's scene.
## The messages here must keep their names: the engine numbers a node's RPCs by name, so an older client could not
## even be told why it is refused. State streams belong on nodes of their own.

## Client: the host's run arrived and is about to load, which blocks for seconds.
signal loading
## Client: the host's colony is loaded.
signal joined
## Client: refused, unreachable or cut off; `reason` is text for the player.
signal closed(reason: String)

const NODE_NAME := "NetSession"  # RPCs find each other by path, so it is /root/NetSession on both sides
const PROTOCOL := 20  # raise it whenever a network message changes
const DEFAULT_PORT := 47522
const MAX_PEERS := Coop.MAX_PLAYERS  # one more than the free seats, so a client too many hears why it can't join
const LOAD_TIMEOUT_MS := 60000  # a client is silent for seconds while it loads
const LOAD_SERVICE_MS := 100  # how often a loading client answers the network
const GOODBYE_MS := 500  # a closing host waits at most this long for the other side to hear it
const GOODBYE_POLL_MS := 5
const MENU := "res://scenes/menu/main_menu.tscn"
const MAX_SNAPSHOT_BYTES := 4 * 1024 * 1024  # unpacked; a large colony is about 45 kB
const GAME := "res://scenes/main.tscn"
## What both sides must have in common, in the order it is checked, and what a refused player reads: host value, own value.
const CHECKS := {
	"protocol": "The host uses network protocol %s, you have %s",
	"version": "The host plays %s, you have %s",
	"format": "The host uses save format %s, you have %s",
	"save_version": "The host uses save version %s, you have %s",
	"map_hash": "The host's map is %s, your game builds %s from the same seed",
}
const FULL := "The host's colony is full"
const UNREADABLE := "The host sent a colony this game can't read"
const LOST := "The connection to the host was lost"
const HOST_ENDED := "The host ended the game"

var movers := MoverStream.new()  # where players, drones, settlers and animals are
var buildings := BuildingStream.new()  # what is built, the power numbers and the clock
var events := WorldEvents.new()  # deposits, trees, plants, finds, meteors and pickups
var sections := SectionStream.new()  # bags, gear, the colony log, board, letters and settlers
var requests := Requests.new()  # what a client's player wants done
var beacon := LanBeacon.new()  # host: tells the local network about this game
var presence := Presence.new()  # notices a client or host that is gone, and says when the host quits
var seat := 0  # client: the player slot of this side's own colonist
var _transport: NetTransport  # the connection; null when there is none
var _run: Node  # main.gd of the run this session belongs to; null while a client is still joining
var _map_hash := ""  # host: of the map as generated
var _address := ""  # client: where it is joining, for the failure text
var _checked := {}  # host: peer id -> its install id, between a good `hello` and its `map_built`
var _hosting := false
var _attempt := 0  # goes up on every close, so a lobby that opens too late is dropped
var _loading_run := false  # client: main.gd is building the host's colony
var _serviced_ms := 0  # client: when the connection was last answered during that load
var _goodbye_at_risk := false  # client: from the start of a load until the host's first heartbeat in the run


## The game's one session node, made on first use.
static func of(tree: SceneTree) -> NetSession:
	var session := tree.root.get_node_or_null(NODE_NAME) as NetSession
	if session == null:
		session = NetSession.new()
		tree.root.add_child(session)
	return session


func _init() -> void:
	name = NODE_NAME
	add_child(movers)
	add_child(buildings)
	add_child(events)
	add_child(sections)
	add_child(requests)
	add_child(beacon)
	add_child(presence)


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connection_failed.connect(func() -> void: _end("No answer from %s" % _address))
	multiplayer.server_disconnected.connect(_on_server_disconnected)


## Closing the window skips the pause menu, so a host saves here.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _hosting:
		_run.autosave()
		close()


## Opens `run` (main.gd) to another player on `port` (0 = any free one, see `bound_port`). Tests bind to 127.0.0.1.
func host_run(run: Node, port := DEFAULT_PORT, bind_ip := "*") -> Error:
	close()
	var direct := NetTransport.Enet.new()
	var err := direct.listen(port, MAX_PEERS, bind_ip)
	if err != OK:
		return err
	host_over(direct, run)
	beacon.announce(_beacon_info, LanBeacon.BROADCAST if bind_ip == "*" else bind_ip)  # a test stays on loopback
	return OK


## Opens `run` to Steam friends, who join by invite. Returns "" when it is open, or why it is not.
func host_steam(run: Node) -> String:
	close()
	if not SteamTransport.start():
		return SteamTransport.NOT_RUNNING
	var attempt := _attempt
	var transport := SteamTransport.new()
	var problem: String = await transport.host(MAX_PEERS + 1)  # the host is a member too
	var cancelled := attempt != _attempt or not is_instance_valid(run) or not run.is_inside_tree()
	if cancelled or problem != "":
		transport.release()
		return problem
	host_over(transport, run)
	return ""


## Opens `run` to the players who reach it over `transport`, whose peer is already hosting.
func host_over(transport: NetTransport, run: Node) -> void:
	close()
	# Built again from the seed: the run's own map has been mined and built on.
	var gen := (run.world as World).gen
	_map_hash = map_hash(_generate(gen.seed_value, gen.map_size, gen.version))
	_use(transport)
	_hosting = true
	_follow(run)


## Joins the run at `address`; `joined` or `closed` tells how it went.
func join(address: String, port := DEFAULT_PORT) -> Error:
	close()
	var direct := NetTransport.Enet.new()
	var err := direct.connect_to(address, port)
	if err == OK:
		join_over(direct, "%s:%d" % [address, port])
	return err


## Joins the friend whose Steam `lobby` this player was invited to; `joined` or `closed` tells how it went.
func join_steam(lobby: int) -> void:
	close()
	var attempt := _attempt
	var transport := SteamTransport.new()
	var problem: String = await transport.enter(lobby)
	if attempt != _attempt:
		transport.release()
	elif problem != "":
		transport.release()
		closed.emit(problem)
	else:
		join_over(transport, transport.host_name)


## Joins the run at the other end of `transport`, whose peer is already connecting. `address` names it in the failure text.
func join_over(transport: NetTransport, address: String) -> void:
	close()
	_address = address
	_use(transport)


## Ends the session on this side; the run itself goes on. A host tells the other player first.
func close() -> void:
	_attempt += 1
	var was_hosting := _hosting
	_hosting = false  # first: what arrives during the goodbye finds no run
	if _run != null:
		_run.tree_exiting.disconnect(close)
		_run = null
	_checked.clear()
	movers.reset()
	buildings.reset()
	events.reset()
	sections.reset()
	requests.reset()
	beacon.stop()
	presence.reset()
	if was_hosting:
		_say_goodbye()
	seat = 0
	_goodbye_at_risk = false
	multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if _transport != null:
		_transport.release()
	_transport = null


## main.gd of the run in this session, null when there is none (yet).
func followed_run() -> Node:
	return _run


## Host: the Steam connection friends can be invited to, null when this run is not open on Steam.
func steam_host() -> SteamTransport:
	return _transport as SteamTransport if _hosting else null


## Host: is `id` a peer that was let in and has a colonist?
func is_remote_player(id: int) -> bool:
	return multiplayer.is_server() and _run != null and (_run.coop as Coop).remote_index(id) != 0


## Client: the host is closing its game.
func host_ended() -> void:
	_end(HOST_ENDED)


## Client: the host's heartbeat came through, so whatever waited out the load has been read.
func host_heard() -> void:
	_goodbye_at_risk = false


## Client: the host has gone quiet for too long.
func host_lost() -> void:
	_end(LOST)


## Host: the UDP port it listens on, 0 when its transport has none.
func bound_port() -> int:
	return _transport.bound_port()


## This game's side of CHECKS; the map hash follows once the seed is known.
func local_info() -> Dictionary:
	return {"protocol": PROTOCOL, "version": GameVersion.text(), "format": SaveSystem.FORMAT, "save_version": World.SAVE_VERSION}


## What the host's beacon says; the name is the colonist's, never the computer's or the account's.
func _beacon_info() -> Dictionary:
	var coop: Coop = _run.coop
	var info := local_info()
	info.merge({"name": coop.player(1).colonist_name, "players": coop.players().size(), "limit": Coop.MAX_PLAYERS,
		"port": bound_port()})
	return info


## Why a client with `theirs` can't join a host with `mine`, or "" when it can. Only the keys in `mine` are compared.
static func mismatch(mine: Dictionary, theirs: Dictionary) -> String:
	for key: String in CHECKS:
		if not mine.has(key):
			continue
		var own := str(mine[key])  # as text: a client may send any type, and comparing int with String is an error
		var other := str(theirs.get(key, "none"))
		if own != other:
			return CHECKS[key] % [own, other]
	return ""


## Short fingerprint of a freshly generated map, e.g. "9f3a01c4". Not a security check: it catches generators that differ.
static func map_hash(gen: WorldGen) -> String:
	return "%08x" % hash(var_to_bytes([gen.regions, gen.deposits, gen.purity, gen.rare_veins, gen.zone_id, gen.zones]))


## The save in a packed snapshot, or {} when it is too big, damaged or misses something the load needs. It comes from another
## machine, so the size is capped before unpacking and objects are not decoded.
static func unpack(packed: PackedByteArray, raw_size: int) -> Dictionary:
	if raw_size <= 0 or raw_size > MAX_SNAPSHOT_BYTES:
		return {}
	var raw := packed.decompress(raw_size, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != raw_size:
		return {}
	var data: Variant = bytes_to_var(raw)
	return data if SnapshotShape.fits(data, SnapshotShape.SAVE) else {}


# --- Messages, in the order they are sent -------------------------------------

## Client to host: what this game is (see `local_info`) and which install it runs on.
@rpc("any_peer", "call_remote", "reliable")
func hello(info: Dictionary) -> void:
	if not multiplayer.is_server() or _run == null:
		return
	var id := multiplayer.get_remote_sender_id()
	var reason := mismatch(local_info(), info)
	if reason != "":
		_refuse(id, reason)
		return
	_checked[id] = str(info.get("install", "")).left(GameSettings.INSTALL_ID_BYTES * 2)  # two hex digits a byte
	var gen := (_run.world as World).gen
	build_map.rpc_id(id, gen.seed_value, gen.map_size, gen.version)


## Host to client: build the map of this seed, size and generator version and send back its hash.
@rpc("authority", "call_remote", "reliable")
func build_map(world_seed: int, map_size: int, version: int) -> void:
	map_built.rpc_id(1, map_hash(_generate(world_seed, map_size, version)))


## Client to host: the last check. A client that passes takes a player slot and gets the run.
@rpc("any_peer", "call_remote", "reliable")
func map_built(client_hash: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not _checked.has(id):  # only after a good hello, and only once
		return
	var install: String = _checked[id]
	_checked.erase(id)
	var reason := mismatch({"map_hash": _map_hash}, {"map_hash": client_hash})
	if reason == "" and (_run.coop as Coop).join_remote(id, install) == 0:
		reason = FULL
	if reason != "":
		_refuse(id, reason)
		return
	var save: Dictionary = _run.save_data()
	save.erase("map_pins")  # pins are each player's own
	save["seat"] = (_run.coop as Coop).remote_index(id)
	save["seats"] = (_run.coop as Coop).players().map(func(p: Player) -> int: return p.player_index)  # of save.players
	events.admit(id, _run.world)
	var raw := var_to_bytes(save)
	load_run.rpc_id(id, raw.compress(FileAccess.COMPRESSION_ZSTD), raw.size())


## Host to client: the run as `save_data()`, packed with zstd.
@rpc("authority", "call_remote", "reliable")
func load_run(packed: PackedByteArray, raw_size: int) -> void:
	var save := unpack(packed, raw_size)
	if save.is_empty():
		_end(UNREADABLE)
		return
	seat = int(save.get("seat", 0))
	loading.emit()
	_goodbye_at_risk = true
	await _load(save)
	# Cut off while loading: `closed` has said so, or says so at the tree's next poll (see _answer_while_loading).
	if multiplayer.multiplayer_peer is OfflineMultiplayerPeer \
			or multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return
	_follow(get_tree().current_scene)
	joined.emit()


## Host to client: you can't join, and why.
@rpc("authority", "call_remote", "reliable")
func refuse(reason: String) -> void:
	_end(reason)


# ------------------------------------------------------------------------------

func _on_peer_connected(id: int) -> void:
	if id != 1 and not multiplayer.is_server():  # a client only talks to the host
		return
	_transport.allow_silence(id, LOAD_TIMEOUT_MS)  # both sides wait for a loading client
	_transport.keep_unreliable(id)
	if not multiplayer.is_server():
		hello.rpc_id(1, local_info().merged({"install": GameSettings.install_id()}))


func _on_peer_disconnected(id: int) -> void:
	_checked.erase(id)
	if _run == null:
		return
	var coop: Coop = _run.coop
	var index := coop.remote_index(id)
	if index != 0:
		coop.leave(index, true)


## The other side hung up; a host that only went quiet is `presence`'s to notice. A loading client answers the network
## without reading it, and a closing ENet peer drops what is unread, the goodbye among it (#842). Nothing but a closing
## host hangs up on a client between its load and the first heartbeat, so it reads as that.
func _on_server_disconnected() -> void:
	_end(HOST_ENDED if _goodbye_at_risk else LOST)


func _refuse(id: int, reason: String) -> void:
	refuse.rpc_id(id, reason)
	_transport.disconnect_after_sending(id)  # so the reason still arrives


## Host: tells every connected player the game is over, and gives that a moment to arrive before the port closes.
func _say_goodbye() -> void:
	for id in multiplayer.get_peers():
		presence.ended.rpc_id(id)
		_transport.disconnect_after_sending(id)
	var deadline := Time.get_ticks_msec() + GOODBYE_MS
	while not multiplayer.get_peers().is_empty() and Time.get_ticks_msec() < deadline:
		multiplayer.poll()
		OS.delay_msec(GOODBYE_POLL_MS)


func _use(transport: NetTransport) -> void:
	_transport = transport
	multiplayer.multiplayer_peer = transport.peer


## Only for `map_hash`, so without the rules' richness: the client is asked before it has the host's rules.
func _generate(world_seed: int, map_size: int, version: int) -> WorldGen:
	return WorldGen.made(world_seed, map_size, 1.0, version)


## Client: enters the host's run through the normal load, as a mirror.
func _load(save: Dictionary) -> void:
	save["mirror"] = true
	GameSession.pending_load = save
	_loading_run = true
	get_tree().node_added.connect(_on_node_loaded)
	get_tree().change_scene_to_file(GAME)
	await get_tree().scene_changed
	get_tree().node_added.disconnect(_on_node_loaded)
	_loading_run = false


## The load blocks for seconds, and ENet only answers when asked to. A client that goes quiet drives the other side's
## round-trip estimate up to many seconds; a reliable message sent then and lost isn't sent again for half a minute or
## more, and holds up all behind it (#842). So answer between the nodes the load adds, and between the yard's tiles.
func _on_node_loaded(node: Node) -> void:
	if node is ColonyYard:
		(node as ColonyYard).tile_finished.connect(_answer_while_loading)
	_answer_while_loading()


## Only the connection: what arrives waits for the scene tree's next poll, when the run it is about exists.
func _answer_while_loading() -> void:
	var now := Time.get_ticks_msec()
	if not _loading_run or _transport == null or now - _serviced_ms < LOAD_SERVICE_MS:
		return
	var peer := _transport.peer
	if peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:  # an earlier poll may have found it gone
		_serviced_ms = now
		peer.set_block_signals(true)  # a host gone by now is reported at the tree's poll, not in a half-built scene
		peer.poll()
		peer.set_block_signals(false)


## Ties the session to `run`: loading another save or going to the menu ends it.
func _follow(run: Node) -> void:
	_run = run
	run.tree_exiting.connect(close)


func _end(reason: String) -> void:
	var in_host_run := seat != 0  # this client has the host's colony, or is loading it
	close()
	closed.emit(reason)
	if in_host_run:
		GameSession.menu_notice = reason
		Transition.go(self, MENU)
