extends "res://tests/features/test_mover_stream.gd"
## Online co-op soak (#602, #842): this process hosts the spike's typical colony, `clients` others join it, each through
## a relay of its own that delays and drops its packets, and a bot plays on each side. Every MARK_SECONDS every side
## hashes what a client mirrors, at the same place in the order of the reliable messages, and the hashes must be equal.
##   godot --headless --max-fps 60 --path . res://tests/net_soak.tscn -- [minutes=60] [rtt=100] [loss=2] [saplings=4]
##     [clients=1] [structures=0] [drop=0] [frames=0]
## `rtt` is the added round trip, so half of it each way. `structures` fills the colony up to that many buildings.
## `drop=1` kills the first client halfway and lets it join again. `frames=1800` also times the host's frames offline and
## with the clients in; run that on a PC with a free core for every game.
## The large four-player run of #842: clients=3 structures=1000 rtt=500 loss=5 drop=1 frames=1800 minutes=10
## Not --fixed-fps: the delay is real time, so the game must run in real time too. Exits 1 when a check fails.

const SCENE := "res://tests/net_soak.tscn"
const SOAK_DIR := "user://net_soak"
const MARK_SECONDS := 10.0  # game seconds between checksums
const MAX_WIRE_BYTES_PER_SECOND := 10000.0  # host to one client, packet headers included
const MAX_END_ERROR_PX := 1.0  # once everything has stopped, as in test_mover_stream
const END_SETTLE_MS := 3000
const UPKEEP_SECONDS := 30.0
const METEOR_SECONDS := 300.0
const ARRIVAL_SECONDS := 420.0
const RESIDENTS := 8  # over this many, one leaves again, so the colony stays the typical size
const LARGE_SETTLERS := 30  # moved into the homes a `structures` colony adds, as in perf_report's base
const DROP_AT := 0.5  # share of the run after which `drop=1` kills the first client
const AWAY_SECONDS := 20.0  # game seconds the killed client stays away, at least until the host has let go of it
const FRAME_USEC := 16667  # one frame at 60 a second
const SAMPLING_CLIENT_FPS := 20  # a client's frame rate while the host is timed: on one PC its game competes with the host
const WARM_UP_FRAMES := 300  # before a sample: the restocked colony settles and nothing still streams in
const MAX_HOSTING_FRAME_COST := 1.10  # p95 with the clients in, against offline
## Kept growing on the map, so that growth is part of what is compared. The typical colony has none.
const SAPLINGS := 4
const SAPLING_RADIUS := 12  # cells around the spawn cell they are planted in
const PROGRESS_MARKS := 6  # a progress line once a game minute
const SHOWN_DIFFERENCES := 8
const SPARE_STOCK := 40  # of each building material in the client's bag, so its requests can be paid
const MATERIALS: Array[String] = ["regolith", "iron_plate", "copper_wire", "wood", "crystal", "coal"]

var _args := {}
var _is_driver := false  # the client's node under the root, which outlives the change to the joined run
var _probe: Probe
var _clients: Array[Client] = []  # host
var _away_seconds := 0.0  # host: how long the dropped client was out, 0 until it is back
var _max_residents := RESIDENTS  # host
var _throttle := ENetPacketPeer.PACKET_THROTTLE_SCALE  # host: the lowest ENet let a connection fall to
var _heard_ms := {}  # host: peer id -> when its last heartbeat came
var _old_seat := 0  # host: the player number the dropped client had
var _new_seat := 0  # host: and the one it got back


## A UDP relay between the client and the host, on its own thread so that the games' frames don't add to the delay.
class Relay extends RefCounted:
	const POLL_USEC := 1000
	const UDP_IP_HEADER_BYTES := 28
	const LOOPBACK_IP := "127.0.0.1"

	var port := 0  # where the client connects
	var down_bytes := 0  # host to client, payload of every packet the host sent
	var down_packets := 0
	var down_dropped := 0
	var up_packets := 0
	var up_dropped := 0
	var first_down_ms := 0
	var last_down_ms := 0
	var joined_ms := 0  # when its client was in the run; the numbers below are what had been sent by then
	var joined_bytes := 0
	var joined_packets := 0
	var joined_game := 0.0  # GameClock.elapsed then
	var done_bytes := 0  # and when its client left or the play ended
	var done_packets := 0
	var done_game := 0.0
	var _front := PacketPeerUDP.new()  # the client's side
	var _back := PacketPeerUDP.new()  # the host's side
	var _down: Array = []  # [due at msec, packet], oldest first
	var _up: Array = []
	var _delay_ms := 0.0  # one way
	var _loss := 0.0  # share of packets dropped, each way
	var _dice := RandomNumberGenerator.new()
	var _thread := Thread.new()
	var _running := true
	var _client_ip := ""
	var _client_port := 0

	func start(host_port: int, rtt_ms: float, loss: float, seed_value: int) -> Error:
		_delay_ms = rtt_ms / 2.0
		_loss = loss
		_dice.seed = seed_value
		var err := _front.bind(0, LOOPBACK_IP)
		if err == OK:
			err = _back.connect_to_host(LOOPBACK_IP, host_port)
		if err == OK:
			port = _front.get_local_port()
			err = _thread.start(_run)
		return err

	func note_joined() -> void:
		joined_ms = Time.get_ticks_msec()
		joined_bytes = down_bytes
		joined_packets = down_packets
		joined_game = GameClock.elapsed

	func note_done() -> void:
		done_bytes = down_bytes
		done_packets = down_packets
		done_game = GameClock.elapsed

	## Host to client in bytes a second of the game while its client was in, headers included. A host too slow to keep
	## the game at 1x sends less a real second; this is what it would send if it did.
	func game_rate() -> float:
		var bytes := done_bytes - joined_bytes + (done_packets - joined_packets) * UDP_IP_HEADER_BYTES
		return bytes / maxf(done_game - joined_game, 1.0)

	## Host to client in bytes a second, every packet the host sent with its UDP/IP headers: on average since it
	## connected, or with `after_join` since its client was in the run, without the colony it was sent to load.
	func wire_rate(after_join := false) -> float:
		var bytes := down_bytes - (joined_bytes if after_join else 0)
		var packets := down_packets - (joined_packets if after_join else 0)
		var seconds := maxf((last_down_ms - (joined_ms if after_join else first_down_ms)) / 1000.0, 1.0)
		return (bytes + packets * UDP_IP_HEADER_BYTES) / seconds

	func stop() -> void:
		_running = false
		if _thread.is_started():
			_thread.wait_to_finish()

	func _run() -> void:
		while _running:
			var now := Time.get_ticks_msec()
			while _front.get_available_packet_count() > 0:
				var packet := _front.get_packet()
				_client_ip = _front.get_packet_ip()
				_client_port = _front.get_packet_port()
				up_packets += 1
				if _dice.randf() < _loss:
					up_dropped += 1
				else:
					_up.append([now + _delay_ms, packet])
			while _back.get_available_packet_count() > 0:
				var packet := _back.get_packet()
				down_packets += 1
				down_bytes += packet.size()
				first_down_ms = now if first_down_ms == 0 else first_down_ms
				last_down_ms = now
				if _dice.randf() < _loss:
					down_dropped += 1
				else:
					_down.append([now + _delay_ms, packet])
			while not _up.is_empty() and _up[0][0] <= now:
				_back.put_packet(_up.pop_front()[1])
			while not _down.is_empty() and _down[0][0] <= now:
				_front.set_dest_address(_client_ip, _client_port)
				_front.put_packet(_down.pop_front()[1])
			OS.delay_usec(POLL_USEC)


## The host's side of one client: its process, its user folder and a relay per connection it made.
class Client extends RefCounted:
	var number := 0  # 1..clients
	var relays: Array[Relay] = []
	var logs: Array[String] = []
	var pid := 0
	var peer := 0  # its peer id while it is in the run, else 0
	var matched := 0  # checksums that were equal, on its latest connection


## The soak's own messages. It sits under NetSession on both sides, so a `mark` arrives after every reliable state
## message the host sent before it, and before every one it sends after.
class Probe extends Node:
	const KEPT_MARKS := 3  # states the client keeps to explain a mismatch

	var soak: Node  # this file's script, on either side
	var ready_peers := {}  # host: peer id -> client number, of those in the run
	var answers := {}  # host: [mark, peer id] -> [section -> hash, round trip ms, movers or {}]
	var explained := {}  # host: [mark, peer id] -> the client's sections
	var is_playing := false  # both: the bots use panels and build, not only walk and mine
	var is_resting := false  # client: the play is over, its bot lets go
	var finished := false  # client: the host is done
	var _kept := {}  # client: mark -> section -> value

	## Every node has had its _process. Between a build and the World's own, the power numbers are still zero.
	signal frame_ended

	func _init() -> void:
		name = "Soak"
		process_priority = 1000  # after the run's nodes

	func _process(_delta: float) -> void:
		frame_ended.emit()

	@rpc("any_peer", "call_remote", "reliable")
	func joined(number: int) -> void:
		var id := multiplayer.get_remote_sender_id()
		ready_peers[id] = number
		if is_playing:
			play.rpc_id(id)

	@rpc("authority", "call_remote", "reliable")
	func play() -> void:
		is_playing = true

	@rpc("authority", "call_remote", "reliable")
	func rest() -> void:
		is_playing = false
		is_resting = true

	@rpc("authority", "call_remote", "reliable")
	func mark(number: int, is_last: bool) -> void:
		var main := NetSession.of(get_tree()).followed_run()
		var state: Dictionary = soak.state_of(main)
		_kept[number] = state
		_kept.erase(number - KEPT_MARKS)
		var link := (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(1)
		var movers: Dictionary = soak.NET_CLIENT.Movers.of(main) if is_last else {}
		summed.rpc_id(1, number, soak.hashes(state), link.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME), movers)

	@rpc("any_peer", "call_remote", "reliable")
	func summed(number: int, sums: Dictionary, rtt_ms: float, movers: Dictionary) -> void:
		answers[[number, multiplayer.get_remote_sender_id()]] = [sums, rtt_ms, movers]

	@rpc("authority", "call_remote", "reliable")
	func explain(number: int) -> void:
		explanation.rpc_id(1, number, _kept.get(number, {}))

	@rpc("any_peer", "call_remote", "reliable")
	func explanation(number: int, state: Dictionary) -> void:
		explained[[number, multiplayer.get_remote_sender_id()]] = state

	@rpc("authority", "call_remote", "reliable")
	func finish() -> void:
		finished = true


## Plays one colonist: walks to a cell, holds the use key when it is a deposit, then picks the next thing to do.
class Bot extends RefCounted:
	const SEGMENT_MS := 5000  # real time: game time stands still while paused
	const ARRIVED_PX := 24.0
	const MINING_PX := 100.0
	const ROAM_CELLS := 14  # from the spawn cell, so the colony stays in reach

	var main: Node
	var me: Player
	var chores: Array[Callable] = []  # each gets this bot
	var done := {}  # what it did -> how often
	var target := Vector2i.ZERO
	var is_mining := false
	var on_arrival := Callable()
	var _dice := RandomNumberGenerator.new()
	var _next_ms := 0
	var _turn := 0

	func _init(p_main: Node, p_me: Player, seed_value: int) -> void:
		main = p_main
		me = p_me
		_dice.seed = seed_value
		target = (main.world as World).gen.spawn_cell

	func roll(count: int) -> int:
		return _dice.randi_range(0, count - 1)

	func note(what: String) -> void:
		done[what] = int(done.get(what, 0)) + 1

	## One physics tick of play.
	func tick() -> void:
		var world: World = main.world
		# The dawn card and the like would swallow the keys, and nobody is here to close them.
		GameSession.menu_open = false
		GameSession.typing = false
		GameSession.map_open = false
		if Time.get_ticks_msec() >= _next_ms:
			_next_segment(world)
		var to := world.center_of(target) - me.global_position
		var frame := PlayerInput.new()
		if to.length() > ARRIVED_PX:
			frame.direction = to.normalized()
		if is_mining and to.length() <= MINING_PX:
			frame.held.append("use")
		if on_arrival.is_valid() and to.length() <= MINING_PX:
			on_arrival.call()
			on_arrival = Callable()
		me.inject_input(frame)

	func _next_segment(world: World) -> void:
		_next_ms = Time.get_ticks_msec() + SEGMENT_MS
		on_arrival = Callable()
		is_mining = false
		_turn += 1
		var spawn := world.gen.spawn_cell
		var roam := spawn + Vector2i(roll(ROAM_CELLS * 2) - ROAM_CELLS, roll(ROAM_CELLS * 2) - ROAM_CELLS)
		if _turn % 3 == 0:
			var nearest := Vector2i.MAX
			for c: Vector2i in world.gen.deposits:
				if c.distance_squared_to(roam) < nearest.distance_squared_to(roam):
					nearest = c
			target = nearest
			is_mining = true
			note("mine")
		else:
			target = roam
			note("walk")
		if not chores.is_empty():
			chores[roll(chores.size())].call(self)


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		_args[arg.get_slice("=", 0)] = arg.trim_prefix(arg.get_slice("=", 0) + "=")
	SaveSystem.dir = TEST_SAVE_DIR  # never the real saves
	DirAccess.make_dir_recursive_absolute(TEST_SAVE_DIR)
	GameSettings.path = TEST_SAVE_DIR + "/settings_soak_%s.cfg" % _args.get("role", "host")
	PowerGrid.new_world_legacy = true  # the typical colony is built without power poles, as in the stream tests
	if _is_driver:
		await _play_client()
	elif _args.get("role", "") == "client":
		var driver: Node = (get_script() as GDScript).new()
		driver._is_driver = true
		get_tree().root.add_child.call_deferred(driver)
	else:
		await _soak()


# --- Host ---------------------------------------------------------------------

func _soak() -> void:
	var minutes := float(_args.get("minutes", 60))
	var rtt := float(_args.get("rtt", 100))
	var loss := float(_args.get("loss", 2)) / 100.0
	var count := int(_args.get("clients", 1))
	var structures := int(_args.get("structures", 0))
	var frames := int(_args.get("frames", 0))
	var errors: Logger = preload("res://tests/test_runner.gd").ScriptErrorLog.new()
	OS.add_logger(errors)
	var main := await _typical_run()
	var world: World = main.world
	if structures > 0:
		PerfReport._add_large_base(world, structures, LARGE_SETTLERS)
	_max_residents = maxi(RESIDENTS, world.colony.settlers.size())
	print("Soak: %.0f game minutes, %d buildings, %d settlers, %d client(s), %.0f ms added each way, %.0f%% packet loss"
		% [minutes, world.buildings.size(), world.colony.settlers.size(), count, rtt / 2.0, loss * 100])
	var session := NetSession.of(get_tree())
	_probe = Probe.new()
	_probe.soak = self
	session.add_child(_probe)
	multiplayer.peer_disconnected.connect(_note_left)
	GameClock.set_speed_index(1)
	var bot := Bot.new(main, main.coop.player(1), 1)
	var tick := bot.tick
	get_tree().physics_frame.connect(tick)
	var offline := await _frame_times(main, frames)
	if session.host_run(main, 0, LOOPBACK) != OK:
		check(false, "the host could not open a port")
		await _quit(main)
		return
	for number in range(1, count + 1):
		var client := Client.new()
		client.number = number
		_clients.append(client)
		var asked_at := Time.get_ticks_msec()
		if not _start_client(client, minutes, rtt, loss):
			check(false, "the relay could not open a port")
			await _quit(main)
			return
		await _until(func() -> bool: return _peer_of(number) != 0)
		if not _note_joined(client):
			check(false, "client %d did not join" % number)
			print(FileAccess.get_file_as_string(client.logs.back()))
			await _quit(main)
			return
		print("  client %d in the run %.1f s after it was started" % [number, (Time.get_ticks_msec() - asked_at) / 1000.0])
	var hosting := await _frame_times(main, frames)
	_probe.is_playing = true
	for peer: int in _probe.ready_peers:
		_probe.play.rpc_id(peer)
	bot.chores = [_host_build, _host_demolish, _host_upgrade, _host_drop, _host_pause]
	await _play_marks(main, bot, minutes, rtt, loss)
	get_tree().physics_frame.disconnect(tick)
	_probe.finished = true  # clients that leave from now on were told to
	for peer: int in _probe.ready_peers:  # not a broadcast: ENet still lists the killed client for a while
		_probe.finish.rpc_id(peer)
	await _until(func() -> bool: return _clients.all(func(c: Client) -> bool: return not OS.is_process_running(c.pid)))
	var logged_errors := false
	for client in _clients:
		for log_path in client.logs:
			var client_log := FileAccess.get_file_as_string(log_path)
			logged_errors = logged_errors or client_log.is_empty() or client_log.contains("SCRIPT ERROR")
			print("  client %d log:\n" % client.number, client_log)
	var host_errors: Array = errors.found
	for error: String in host_errors:
		print("  host script error at ", error)
	check(host_errors.is_empty() and not logged_errors, "the run logs no SCRIPT ERROR on either side")
	if frames > 0:
		session.close()  # offline again, so a colony that changed during the run counts on both sides
		GameClock.set_speed_index(1)
		get_tree().physics_frame.connect(tick)
		bot.chores = []
		var after := await _frame_times(main, frames)
		get_tree().physics_frame.disconnect(tick)
		_check_frames(count, world.buildings.size(), offline, hosting, after)
	await _quit(main)


func _quit(main: Node) -> void:
	for client in _clients:
		for relay in client.relays:
			relay.stop()
	await _end_run(main)
	print("\n%s" % ("ALL PASSED" if failures == 0 else "%d FAILED" % failures))
	get_tree().quit(1 if failures else 0)


## Starts `client` with a user folder of its own, the same one when it joins again, behind a new relay.
func _start_client(client: Client, minutes: float, rtt: float, loss: float) -> bool:
	var relay := Relay.new()
	client.relays.append(relay)
	var relay_seed := 602 + client.number * 10 + client.relays.size()
	if relay.start(NetSession.of(get_tree()).bound_port(), rtt, loss, relay_seed) != OK:
		return false
	var dir := ProjectSettings.globalize_path("%s/client_%d" % [SOAK_DIR, client.number])
	DirAccess.make_dir_recursive_absolute(dir)
	var log_path := dir.path_join("client_%d.log" % client.relays.size())
	client.logs.append(log_path)
	var args: Array[String] = ["--headless", "--max-fps", "60", "--path", ProjectSettings.globalize_path("res://"),
		"--log-file", log_path, SCENE, "--", "role=client", "number=%d" % client.number, "port=%d" % relay.port,
		"minutes=%f" % minutes, "timing=%d" % int(int(_args.get("frames", 0)) > 0)]
	var home := "APPDATA" if OS.get_name() == "Windows" else "XDG_DATA_HOME"
	var own := OS.get_environment(home)
	OS.set_environment(home, dir)
	client.pid = OS.create_process(OS.get_executable_path(), args)
	_pids.append(client.pid)
	if own.is_empty():
		OS.unset_environment(home)
	else:
		OS.set_environment(home, own)
	return true


## The peer id client `number` is in the run with, 0 when it is not.
func _peer_of(number: int) -> int:
	var found: Variant = _probe.ready_peers.find_key(number)
	return 0 if found == null else found


func _note_joined(client: Client) -> bool:
	client.peer = _peer_of(client.number)
	if client.peer != 0:
		client.relays.back().note_joined()
	return client.peer != 0


## The work in each of `frames` host frames in ms, paced at 60 a second with the wait between them left out. Empty
## when `frames` is 0. The colony is restocked first, so every sample has the same machines running.
func _frame_times(main: Node, frames: int) -> PackedFloat32Array:
	var times := PackedFloat32Array()
	if frames <= 0:
		return times
	_upkeep(main)
	main.meadow.finish_pending()
	var cap := Engine.max_fps
	Engine.max_fps = 0
	await get_tree().process_frame
	var last := Time.get_ticks_usec()
	for i in WARM_UP_FRAMES + frames:
		await get_tree().process_frame
		var spent := Time.get_ticks_usec() - last
		if i >= WARM_UP_FRAMES:
			times.append(spent / PerfReport.USEC_PER_MS)
		OS.delay_usec(maxi(0, FRAME_USEC - spent))
		last = Time.get_ticks_usec()
	Engine.max_fps = cap
	times.sort()
	return times


static func _p95(sorted: PackedFloat32Array) -> float:
	return sorted[ceili(sorted.size() * PerfReport.FRAME_PERCENTILE) - 1]  # nearest-rank percentile


func _check_frames(count: int, buildings: int, before: PackedFloat32Array, hosting: PackedFloat32Array, after: PackedFloat32Array) -> void:
	var offline := (_p95(before) + _p95(after)) / 2.0
	var cost := _p95(hosting) / offline
	for row: Array in [["offline, before", before], ["with %d clients" % count, hosting], ["offline, after", after]]:
		var times: PackedFloat32Array = row[1]
		print("  host frame work %s: p50 %.2f, p95 %.2f, p99 %.2f, worst %.2f ms over %d frames"
			% [row[0], times[times.size() / 2], _p95(times), times[ceili(times.size() * 0.99) - 1], times[-1], times.size()])
	check(cost <= MAX_HOSTING_FRAME_COST, "with %d clients and %d structures the host's p95 frame time is %.2f ms, %+.1f%% on %.2f ms offline (at most %+.0f%%)"
		% [count, buildings, _p95(hosting), (cost - 1.0) * 100.0, offline, (MAX_HOSTING_FRAME_COST - 1.0) * 100.0])


## Plays `minutes` of game time, takes a checksum every MARK_SECONDS and one more once everything has stopped.
func _play_marks(main: Node, bot: Bot, minutes: float, rtt: float, loss: float) -> void:
	var world: World = main.world
	var seconds := minutes * 60.0
	var start := GameClock.elapsed
	var next_upkeep := start
	var next_meteor := start + METEOR_SECONDS / 2.0
	var next_arrival := start + ARRIVAL_SECONDS / 2.0
	var drop_at := start + seconds * DROP_AT if _args.get("drop", "0") == "1" else INF
	var dropped: Client = null  # while it is away
	var dropped_at := 0.0
	var unanswered := {}  # mark -> {state: the host's section -> value, waiting: peer id -> true}
	var seen := {}  # checksum -> true: how often the mirrored state changed between marks
	var mismatched: Array[String] = []
	var round_trips: Array[float] = []
	var meteors := 0
	var number := 0
	var next_mark := start + MARK_SECONDS
	var played_from_ms := Time.get_ticks_msec()
	var first_frame := Engine.get_process_frames()
	while GameClock.elapsed - start < seconds and _all_running(dropped):
		await _probe.frame_ended
		_note_links()
		if GameClock.elapsed >= next_upkeep:
			next_upkeep += UPKEEP_SECONDS
			_upkeep(main)
		if GameClock.elapsed >= next_meteor:
			next_meteor += METEOR_SECONDS
			meteors += 1
			world.spawn_meteor(meteors)
		if GameClock.elapsed >= next_arrival:
			next_arrival += ARRIVAL_SECONDS
			world.colony._next_arrival_day = GameClock.day_number()
			world.colony.arrive()
		if GameClock.elapsed >= drop_at:
			drop_at = INF
			dropped = _clients[0]
			dropped_at = GameClock.elapsed
			_old_seat = (main.coop as Coop).remote_index(dropped.peer)
			_drop(dropped, unanswered)
		if dropped != null:
			if dropped.peer != 0 and not multiplayer.get_peers().has(dropped.peer) and GameClock.elapsed - dropped_at >= AWAY_SECONDS:
				dropped.peer = 0  # the host has let go of it: join again
				_start_client(dropped, minutes, rtt, loss)
			elif dropped.peer == 0 and _note_joined(dropped):
				_new_seat = (main.coop as Coop).remote_index(dropped.peer)
				_away_seconds = GameClock.elapsed - dropped_at
				print("  client %d is back after %.0f s as player %d (was %d)" % [dropped.number, _away_seconds, _new_seat, _old_seat])
				dropped = null
		if GameClock.elapsed >= next_mark and not _probe.ready_peers.is_empty():
			next_mark += MARK_SECONDS
			number += 1
			if _top_up(world):
				await _probe.frame_ended  # until then the new buildings' power numbers are zero
			unanswered[number] = _mark(main, number, false)
			seen[hashes(unanswered[number].state)] = true
		for answered: Array in _probe.answers.keys():
			await _compare(main, answered, unanswered, start, mismatched, round_trips)
	var played := GameClock.elapsed - start
	var fps := (Engine.get_process_frames() - first_frame) / maxf((Time.get_ticks_msec() - played_from_ms) / 1000.0, 1.0)
	var was_connected := multiplayer.get_peers().size() == _clients.size()
	for client in _clients:
		client.relays.back().note_done()
	bot.chores = []
	for peer: int in _probe.ready_peers:  # or their bots walk, build and unpause on while the last answers come in
		_probe.rest.rpc_id(peer)
	await _settle()  # what they asked before that has arrived, a pause's end among it
	GameClock.set_speed_index(0)
	await _settle()
	await _probe.frame_ended
	if _top_up(world):
		await _probe.frame_ended
	number += 1
	unanswered[number] = _mark(main, number, true)
	var last_answers := _probe.ready_peers.keys().map(func(peer: int) -> Array: return [number, peer])
	await _until(func() -> bool: return last_answers.all(func(key: Array) -> bool: return _probe.answers.has(key)) or not _all_running(null))
	var theirs: Array = last_answers.filter(func(key: Array) -> bool: return _probe.answers.has(key)) \
		.map(func(key: Array) -> Dictionary: return _probe.answers[key][2])
	for answered: Array in _probe.answers.keys():
		await _compare(main, answered, unanswered, start, mismatched, round_trips)
	for unmatched: int in unanswered:
		mismatched.append("%d unanswered" % unmatched)  # no answer is no match
	round_trips.sort()
	var median: float = 0.0 if round_trips.is_empty() else round_trips[round_trips.size() / 2]
	_report(bot, meteors, seen.size(), round_trips, fps)
	_check_checksums(world, played, seconds, median, number, was_connected, mismatched)
	var worst := 0.0
	var mine := NET_CLIENT.Movers.of(main)
	for client_movers: Dictionary in theirs:
		worst = maxf(worst, _worst(mine, client_movers))
	check(theirs.size() == _clients.size() and worst <= MAX_END_ERROR_PX,
		"once everything stops, every player, drone, settler and animal is within %.2f px on every client" % worst)
	_check_bytes()


## Builds the colony back up to `structures`: the bots and the meteors take buildings down.
func _top_up(world: World) -> bool:
	var wanted := int(_args.get("structures", 0))
	if world.buildings.size() >= wanted:
		return false
	PerfReport._add_large_base(world, wanted, 0)
	return true


## Notes what says why a connection was lost: ENet drops unreliable packets, heartbeats among them, as its throttle falls.
func _note_links() -> void:
	for peer: int in multiplayer.get_peers():
		var link := (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(peer)
		_throttle = mini(_throttle, int(link.get_statistic(ENetPacketPeer.PEER_PACKET_THROTTLE)))
		var heard: Dictionary = NetSession.of(get_tree()).presence._heard
		if heard.has(peer):
			_heard_ms[peer] = heard[peer]


## A client the harness did not cut off is gone. A heartbeat some 8 s old means the host let go of a quiet client, a
## recent one that the client left first.
func _note_left(peer: int) -> void:
	if not _probe.ready_peers.has(peer):
		return
	if not _probe.finished:
		print("  client %d left %.0f s in, its last heartbeat %d ms ago" % [_probe.ready_peers[peer], GameClock.elapsed,
			Time.get_ticks_msec() - int(_heard_ms.get(peer, 0))])
	_probe.ready_peers.erase(peer)


## False once a client that was not dropped on purpose has left or its process has ended.
func _all_running(dropped: Client) -> bool:
	return _clients.all(func(c: Client) -> bool:
		return c == dropped or (OS.is_process_running(c.pid) and multiplayer.get_peers().has(c.peer)))


## Kills the client's game, as a lost connection would look to the host, and forgets what was asked of it.
func _drop(client: Client, unanswered: Dictionary) -> void:
	print("  client %d is cut off" % client.number)
	client.relays.back().note_done()
	OS.kill(client.pid)
	_pids.erase(client.pid)
	_probe.ready_peers.erase(client.peer)
	client.matched = 0
	for number: int in unanswered.keys():
		var waiting: Dictionary = unanswered[number].waiting
		waiting.erase(client.peer)
		_probe.answers.erase([number, client.peer])
		if waiting.is_empty():
			unanswered.erase(number)


func _check_checksums(world: World, played: float, seconds: float, median: float, number: int, was_connected: bool,
		mismatched: Array[String]) -> void:
	var wanted := int(_args.get("structures", 0))
	var all_matched := _clients.all(func(c: Client) -> bool: return c.matched > 0)
	var drops: bool = _args.get("drop", "0") == "1"
	var rejoined := not drops or (_away_seconds > 0.0 and _old_seat != 0 and _new_seat == _old_seat)
	var sent := 0
	var lost := 0
	for client in _clients:
		for relay in client.relays:
			sent += relay.down_packets
			lost += relay.down_dropped
	var what := "one drop and rejoin (%.0f s away, player %d again)" % [_away_seconds, _new_seat] if drops else "no drop"
	check(was_connected and played >= seconds and number >= int(seconds / MARK_SECONDS) and mismatched.is_empty() and all_matched
			and rejoined and world.buildings.size() >= wanted,
		"%d players, %d structures, %.1f game minutes, %.0f ms each way (%.0f ms median round trip), %d of %d packets to the clients dropped, %s: %d checksums, one every %.0f s, %d do not match %s"
		% [_clients.size() + 1, world.buildings.size(), played / 60.0, float(_args.get("rtt", 100)) / 2.0, median, lost, sent, what,
			number, MARK_SECONDS, mismatched.size(), mismatched.slice(0, SHOWN_DIFFERENCES)])


func _check_bytes() -> void:
	var rows: Array[String] = []
	var worst := 0.0
	for client in _clients:
		for i in client.relays.size():
			var relay := client.relays[i]
			worst = maxf(worst, maxf(relay.game_rate(), maxf(relay.wire_rate(), relay.wire_rate(true))))
			rows.append("client %d%s: %.2f kB/s from connecting, %.2f kB/s once in, %.2f kB a game second, %.1f kB over %.0f s"
				% [client.number, " again" if i > 0 else "", relay.wire_rate() / 1000.0, relay.wire_rate(true) / 1000.0, relay.game_rate() / 1000.0,
					(relay.down_bytes + relay.down_packets * Relay.UDP_IP_HEADER_BYTES) / 1000.0,
					(relay.last_down_ms - relay.first_down_ms) / 1000.0])
	for row in rows:
		print("  ", row)
	check(worst <= MAX_WIRE_BYTES_PER_SECOND,
		"the host sends each client at most %.2f kB/s on average, UDP/IP headers included, over %d connections (at most %.0f kB/s)"
		% [worst / 1000.0, rows.size(), MAX_WIRE_BYTES_PER_SECOND / 1000.0])


func _report(bot: Bot, meteors: int, states: int, round_trips: Array[float], fps: float) -> void:
	print("  host bot: %s; %d meteors; the mirrored state differed between marks %d times; host %.0f frames a second"
		% [bot.done, meteors, states, fps])
	print("  lowest ENet packet throttle on the host: %d of %d" % [_throttle, ENetPacketPeer.PACKET_THROTTLE_SCALE])
	if not round_trips.is_empty():
		print("  round trip on the clients: %.0f to %.0f ms" % [round_trips.front(), round_trips.back()])


## Sends what the streams still have to send, then the mark; returns the host's state at that point and whom it asked.
func _mark(main: Node, number: int, is_last: bool) -> Dictionary:
	var session := NetSession.of(get_tree())
	session.movers._send(main)
	session.buildings._process(0.0)  # a changed clock
	var update := session.buildings._update(main.world)  # once: a second call would find nothing changed
	for peer in session.buildings._watchers:
		session.buildings._send_state(peer, update)
	session.sections._send_changes(main)
	session.events._note_growth(WorldEvents.GROWTH_INTERVAL)
	session.events._send_cells()
	session.events._send_drop_changes()
	session.events._send_fall_change()
	var waiting := {}
	for peer: int in _probe.ready_peers:
		waiting[peer] = true
		_probe.mark.rpc_id(peer, number, is_last)
	return {"state": state_of(main), "waiting": waiting}


## Checks the answer under `key` ([mark, peer id]) against the host's state at that mark.
func _compare(main: Node, key: Array, unanswered: Dictionary, start: float, mismatched: Array[String], round_trips: Array[float]) -> void:
	var number: int = key[0]
	var peer: int = key[1]
	var answer: Array = _probe.answers[key]
	_probe.answers.erase(key)
	if not unanswered.has(number) or not unanswered[number].waiting.has(peer) or not _probe.ready_peers.has(peer):
		return
	var mine: Dictionary = unanswered[number].state
	unanswered[number].waiting.erase(peer)
	if unanswered[number].waiting.is_empty():
		unanswered.erase(number)
	var client := _clients[int(_probe.ready_peers[peer]) - 1]
	round_trips.append(answer[1])
	var own := hashes(mine)
	var sums: Dictionary = answer[0]
	var wrong := own.keys().filter(func(section: String) -> bool: return sums.get(section) != own[section])
	if wrong.is_empty():
		client.matched += 1
		if number % PROGRESS_MARKS == 0:
			print("  mark %d at %.0f s: client %d matches %s, %d buildings, %.2f kB/s so far" % [number, number * MARK_SECONDS,
				client.number, str(own).md5_text().left(8), main.world.buildings.size(), client.relays.back().wire_rate() / 1000.0])
		return
	mismatched.append("%d client %d" % [number, client.number])
	printerr("  mark %d at %.0f s (game %.0f s): client %d differs in %s" % [number, number * MARK_SECONDS,
		GameClock.elapsed - start, client.number, wrong])
	_probe.explain.rpc_id(peer, number)
	await _until(func() -> bool: return _probe.explained.has(key))
	var theirs: Dictionary = _probe.explained.get(key, {})
	for section: String in wrong:
		var found: Array[String] = []
		_differences(mine[section], theirs.get(section), section, found)
		for line in found.slice(0, SHOWN_DIFFERENCES):
			printerr("    ", line)


func _differences(mine: Variant, theirs: Variant, path: String, found: Array[String]) -> void:
	if mine is Dictionary and theirs is Dictionary:
		var keys: Dictionary = (mine as Dictionary).merged(theirs)
		for key: String in keys:
			_differences(mine.get(key), theirs.get(key), "%s/%s" % [path, key], found)
	elif typeof(mine) != typeof(theirs) or mine != theirs:
		found.append("%s: host %s, client %s" % [path, mine, theirs])


func _settle() -> void:
	var deadline := Time.get_ticks_msec() + END_SETTLE_MS
	while Time.get_ticks_msec() < deadline:
		await get_tree().process_frame


## Keeps the colony busy and the clients' bags stocked for an hour.
func _upkeep(main: Node) -> void:
	var world: World = main.world
	for b: Building in world.buildings.values():
		if b is Machine:
			for item: String in (b as Machine).batch_inputs():
				b.deliver(item, (b as Machine).input_cap(item))
		if b is BurnerGen:
			b.deliver("coal", BurnerGen.MAX_FUEL)
		elif b is Habitat:
			(b as Habitat).pantry = PANTRY
		elif b.storage != null and b.id != "crash_pod":
			b.storage.clear()
	for guest: Player in main.coop.players().slice(1):
		for item in MATERIALS:
			guest.inventory.add(item, maxi(0, SPARE_STOCK - guest.inventory.count(item)))
	while world.colony.settlers.size() > _max_residents:
		world.colony.remove_settler(world.colony.settlers.back())
	_keep_saplings(world)


func _keep_saplings(world: World) -> void:
	var wanted := int(_args.get("saplings", SAPLINGS))
	for y in range(-SAPLING_RADIUS, SAPLING_RADIUS):
		for x in range(-SAPLING_RADIUS, SAPLING_RADIUS):
			var cell := world.gen.spawn_cell + Vector2i(x, y)
			if world.forestry.saplings.size() >= wanted:
				return
			if not world.forestry.saplings.has(cell) and world.placement_error("crate", cell) == "":
				world.forestry.plant(cell)


func _host_build(bot: Bot) -> void:
	var world: World = bot.main.world
	var id: String = ["crate", "solar", "battery"][bot.roll(3)]
	var cell := _spot_near(world, id, world.cell_of(bot.me.global_position))
	if cell != Vector2i(-1, -1):
		world.place_building(id, cell)
		bot.note("build")


## Takes one of the kinds the bots add back out, down to the typical colony.
func _host_demolish(bot: Bot) -> void:
	var world: World = bot.main.world
	for id: String in ["crate", "solar", "battery"]:
		var built: Array = world.buildings.values().filter(func(b: Building) -> bool: return b.id == id)
		if built.size() > int(TYPICAL[id]):
			world.remove_building((built.back() as Building).cell)
			bot.note("demolish")


func _host_upgrade(bot: Bot) -> void:
	var world: World = bot.main.world
	for b: Building in world.buildings.values():
		var next: String = Buildings.upgrade_of(b.id).get("to", "")
		if next != "" and b.id != "crate":
			world.upgrade_building(b)
			bot.note("upgrade")
			return


func _host_drop(bot: Bot) -> void:
	bot.me._spawn_pickup("regolith", bot.me.global_position + Vector2(World.TILE * 3, 0))
	bot.note("drop")


func _host_pause(bot: Bot) -> void:
	if bot.roll(4) != 0:
		return
	GameClock.pause_by_player(true, bot.me.colonist_name)
	get_tree().create_timer(1.0).timeout.connect(GameClock.pause_by_player.bind(false, bot.me.colonist_name))
	bot.note("pause")


# --- Client -------------------------------------------------------------------

func _play_client() -> void:
	var session := NetSession.of(get_tree())
	await get_tree().process_frame
	_probe = Probe.new()
	_probe.soak = self
	session.add_child(_probe)
	var minutes := float(_args.get("minutes", 60))
	var number := int(_args.get("number", 1))
	get_tree().create_timer(minutes * 120.0 + 600.0).timeout.connect(get_tree().quit.bind(1))  # if the host died
	var ended: Array[String] = []
	session.closed.connect(func(reason: String) -> void: ended.append(reason))
	var is_in: Array[bool] = []
	session.joined.connect(func() -> void: is_in.append(true))
	session.join(LOOPBACK, int(_args.port))
	while is_in.is_empty() and ended.is_empty():
		await get_tree().process_frame
	if not ended.is_empty():
		print("Could not join: ", ended[0])
		return get_tree().quit(1)
	var main := get_tree().current_scene
	var bot := Bot.new(main, main.coop.player(main.seat), 1 + number)
	var chores: Array[Callable] = [_client_build, _client_demolish, _client_bag, _client_machine, _client_settler,
		_client_claim, _client_paint, _client_colony, _client_pause]
	var told := {}  # message the host sent this player -> how often
	bot.me.message.connect(func(text: String) -> void: told[text] = int(told.get(text, 0)) + 1)
	var tick := bot.tick
	get_tree().physics_frame.connect(tick)
	_probe.joined.rpc_id(1, number)
	var throttle := ENetPacketPeer.PACKET_THROTTLE_SCALE
	var silent_ms := 0
	var quietest_ms := 0  # the longest wait for a heartbeat of the host
	var slowest_ms := 0  # and the longest frame of this game
	var frame_ms := Time.get_ticks_msec()
	var is_timing: bool = _args.get("timing", "0") == "1"
	while not _probe.finished and ended.is_empty():
		if _probe.is_playing and bot.chores.is_empty():
			bot.chores = chores
		if _probe.is_resting and get_tree().physics_frame.is_connected(tick):
			get_tree().physics_frame.disconnect(tick)
		Engine.max_fps = SAMPLING_CLIENT_FPS if is_timing and not _probe.is_playing else FPS
		var link := (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(1)
		throttle = mini(throttle, int(link.get_statistic(ENetPacketPeer.PEER_PACKET_THROTTLE)))
		silent_ms = Time.get_ticks_msec() - session.presence._host_heard_ms
		quietest_ms = maxi(quietest_ms, silent_ms)
		slowest_ms = maxi(slowest_ms, Time.get_ticks_msec() - frame_ms)
		frame_ms = Time.get_ticks_msec()
		await get_tree().process_frame
	print("client bot: ", bot.done)
	print("client was told: ", told)
	if not ended.is_empty():
		print("Disconnected: %s (host silent %d ms)" % [ended[0], silent_ms])
	print("lowest ENet packet throttle %d, longest wait for a heartbeat %d ms, longest frame %d ms" % [throttle, quietest_ms, slowest_ms])
	if get_tree().physics_frame.is_connected(tick):
		get_tree().physics_frame.disconnect(tick)
	session.close()
	get_tree().quit()


func _ask_host(bot: Bot, act: Requests.Act, args: Array) -> void:
	(bot.main.world as World).requests.ask(act, args, bot.me)
	bot.note(str(Requests.Act.find_key(act)).to_lower())


## A building of `kind` picked by the bot, null when there is none.
func _some(bot: Bot, kind: Callable) -> Building:
	var found: Array = (bot.main.world as World).buildings.values().filter(kind)
	return null if found.is_empty() else found[bot.roll(found.size())]


## Walks to `b` and calls `then` with it there, unless the host has removed it by then.
func _visit(bot: Bot, b: Building, then: Callable) -> void:
	if b == null:
		return
	var cell := b.cell
	var id := b.id
	bot.target = cell
	bot.is_mining = false
	bot.on_arrival = func() -> void:
		var now := (bot.main.world as World).building_at(cell)
		if now != null and now.id == id:
			then.call(now)


func _client_build(bot: Bot) -> void:
	var world: World = bot.main.world
	var id: String = ["crate", "solar", "battery"][bot.roll(3)]
	var cell := _spot_near(world, id, world.cell_of(bot.me.global_position))
	if cell != Vector2i(-1, -1):
		_ask_host(bot, Requests.Act.PLACE, [id, cell, 0, Player.NO_CELL])


func _client_demolish(bot: Bot) -> void:
	var b := _some(bot, func(it: Building) -> bool: return it.id in ["solar", "battery"])
	_visit(bot, b, func(there: Building) -> void: _ask_host(bot, Requests.Act.DEMOLISH, [there.cell]))
	if bot.roll(3) == 0:
		_ask_host(bot, Requests.Act.UNDO, [])


func _client_bag(bot: Bot) -> void:
	_ask_host(bot, Requests.Act.SORT_BAG, [])
	var slot: Variant = bot.me.inventory.slots[0]
	if slot != null:
		_ask_host(bot, Requests.Act.DRAG_STACK, [0, str(slot.id), bot.me.inventory.slots.size() - 1])
	var crate := _some(bot, func(it: Building) -> bool: return it.id == "crate")
	_visit(bot, crate, func(there: Building) -> void:
		var held: Variant = bot.me.inventory.slots[0]
		if held != null:
			_ask_host(bot, Requests.Act.MOVE_STACK, [0, str(held.id), there.cell, false, true, false])
		_ask_host(bot, Requests.Act.QUICK_STACK, []))


func _client_machine(bot: Bot) -> void:
	var machine := _some(bot, func(it: Building) -> bool: return it is Machine and not (it as Machine).available_recipes().is_empty()) as Machine
	_visit(bot, machine, func(there: Machine) -> void:
		var recipes := there.available_recipes()
		var recipe: String = recipes[bot.roll(recipes.size())]
		_ask_host(bot, Requests.Act.RECIPE, [there.cell, recipe])
		_ask_host(bot, Requests.Act.QUEUE, [there.cell, recipe, bot.roll(2) == 0])
		_ask_host(bot, Requests.Act.PRESS, [there.cell, PlayerInput.to_bits(["load"]), false]))


func _client_settler(bot: Bot) -> void:
	var colony: Colony = (bot.main.world as World).colony
	if colony.visitor != null:
		_ask_host(bot, Requests.Act.ACCEPT_VISITOR if bot.roll(2) == 0 else Requests.Act.WAIT_VISITOR, [])
	if colony.settlers.is_empty():
		return
	var id := (bot.main.world as World).requests.settler_id(colony.settlers[bot.roll(colony.settlers.size())])
	var jobs: Array = Jobs.JOBS.keys()
	match bot.roll(4):
		0:
			_ask_host(bot, Requests.Act.JOB, [id, str(jobs[bot.roll(jobs.size())])])
		1:
			_ask_host(bot, Requests.Act.AUTO_JOBS, [bot.roll(2) == 0])
		2:
			_ask_host(bot, Requests.Act.RENAME_SETTLER, [id, "Soak %d" % bot.roll(100)])
		3:
			var crate := _some(bot, func(it: Building) -> bool: return it.id == "crate")
			_ask_host(bot, Requests.Act.ROUTE, [id, bot.roll(2) == 0, crate.cell if crate != null else Settler.NO_CELL])


func _client_claim(bot: Bot) -> void:
	var letters := (bot.main.world as World).letters
	_ask_host(bot, Requests.Act.CLAIM_TASK, [bot.roll(3)])
	if not letters.delivered.is_empty():
		var id: String = letters.delivered[bot.roll(letters.delivered.size())]
		_ask_host(bot, Requests.Act.READ_LETTER, [id])
		_ask_host(bot, Requests.Act.CLAIM_GIFT, [id])


func _client_paint(bot: Bot) -> void:
	var b := _some(bot, func(it: Building) -> bool: return it.id != "crash_pod")
	var swatch: String = ModelLoader.PAINT_PALETTE[bot.roll(ModelLoader.PAINT_PALETTE.size())].hex
	_visit(bot, b, func(there: Building) -> void: _ask_host(bot, Requests.Act.PAINT, [there.cell, swatch, false]))


func _client_colony(bot: Bot) -> void:
	if bot.roll(4) == 0:
		_ask_host(bot, Requests.Act.IDENTITY, ["Soak %d" % bot.roll(100), bot.roll(3), bot.roll(3)])
	elif not bot.me.recent_buildings.is_empty():
		_ask_host(bot, Requests.Act.HOTBAR, [0])


func _client_pause(bot: Bot) -> void:
	if bot.roll(4) != 0:
		return
	_ask_host(bot, Requests.Act.PAUSE, [true])
	get_tree().create_timer(1.0).timeout.connect(_ask_host.bind(bot, Requests.Act.PAUSE, [false]))


# --- The checksum -------------------------------------------------------------

## What the client mirrors, section by section, in a form in which equal states read the same. Left out: the running
## timers and game time, which each side counts for itself, positions and what drones carry, which come over the
## unreliable mover stream and are compared once everything has stopped, and statistics, which are sent on request.
func state_of(main: Node) -> Dictionary:
	var world: World = main.world
	var session := NetSession.of(get_tree())
	if session.seat != 0:
		session.sections._apply_waiting(main)
	var snapshot := world.snapshot()
	var movers: Array = NET_CLIENT.Movers.of(main).at.keys()
	var drops: Array = []
	for p: Pickup in get_tree().get_nodes_in_group("pickups"):
		if not p.is_queued_for_deletion():
			drops.append([p.item_id, p.magnet_target.player_index if is_instance_valid(p.magnet_target) else 0])
	var records := {}
	var kept: Dictionary = session.sections._records(main)
	for key: Array in kept:
		var section: Dictionary = records.get_or_add(str(key[0]), {})
		var value: Variant = kept[key]
		if key[2] in ["seen_items", "caught_fish"]:
			value = _unordered(value)
		section["%s/%s" % [key[1], key[2]]] = value
	var weather: Dictionary = snapshot.weather
	var forestry: Dictionary = snapshot.forestry
	var out := {
		"buildings": NET_CLIENT.Built.of(world),
		"power": NET_CLIENT.Built.nets(world),
		"clock": [GameClock.speed_index, GameClock.pause_reason],
		"movers": _unordered(movers),
		"pickups": _unordered(drops),
		"deposits": _unordered(snapshot.deposits),
		"meteors": _unordered(weather.meteors),
		"craters": _unordered(weather.craters),
		"forage": _unordered(snapshot.forage),
		"finds": _unordered(snapshot.finds),
		"animals": snapshot.fauna,
	}
	for part: String in forestry:
		out["forestry " + part] = _unordered(forestry[part]) if forestry[part] is Array else forestry[part]
	for section: String in records:
		out["records " + section] = records[section]
	for section: String in out.keys():
		out[section] = _plain(out[section])
	return out


## Section -> hash of its value.
func hashes(state: Dictionary) -> Dictionary:
	var out := {}
	for section: String in state:
		out[section] = JSON.stringify(state[section], "", true, true).md5_text()
	return out


## For lists whose order depends on when each entry arrived.
static func _unordered(list: Array) -> Array:
	var out := list.duplicate()
	out.sort_custom(func(a: Variant, b: Variant) -> bool: return var_to_str(_plain(a)) < var_to_str(_plain(b)))
	return out


## A loaded game holds floats where a played one holds ints, and a message keeps either: compare them as floats.
static func _plain(value: Variant) -> Variant:
	if value is int:
		return float(value)
	if value is StringName:
		return String(value)
	if value is Array:
		return (value as Array).map(_plain)
	if value is Dictionary:
		var out := {}
		for key: Variant in value:
			out[var_to_str(_plain(key))] = _plain(value[key])
		return out
	return value
