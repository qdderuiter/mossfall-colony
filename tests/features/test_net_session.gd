extends "res://tests/test_base.gd"
## Online co-op by address (#590): this process hosts, tests/net_client.gd joins from a second process on
## 127.0.0.1. Each client gets a user folder of its own and is killed when its test ends, however it ends.

const LOOPBACK := "127.0.0.1"
const UNUSED_PORT := 9  # nobody answers there; the test only needs an open connection to see it closed
const CLIENT_DIR := "user://test_net_client"
const BLOCK_MS := 15000  # the ticket's 15 s load
const SLOW_LOAD_MS := 2000  # well past the goodbye a host waits for, so its disconnect arrives inside the load
## ENet gives up after a number of round trips, and assumes slow ones on a new connection. Frequent pings before the
## block teach it the real, short ones, as in a longer session; without `set_timeout` this test then fails.
const PING_MS := 20
const WAIT_MS := 120000  # a client start, a blocked load and a slow machine
const FRAME_WAIT_MS := 5  # --fixed-fps does not pace headless frames; waiting for a process should not take a whole core
const NOTICE_MS := 10000  # #599, #841: a killed client or host is noticed within 10 s
const WAITING_S := 3.0  # #841: silence after which a client says it waits
const BEAT_S := 1.0  # the host's last word can be this much older than its death
const LATE_S := 1.0  # frames and process start-up on a slow machine
const LOADING_LIMIT_MS := 60000  # #841: what a loading client still waits
const BAG_GLASS := 7
const REJOIN_SLOT := 3
const WATCHDOG_S := 10  # #983: the client watchdog of its own test
const PROMPT_MS := 1000  # #983: what a question to an ended client may take

var _pids: Array[int] = []
var _pid_of := {}  # client dir -> pid of the last client started in it
var _client_dir := CLIENT_DIR  # of the client `_client` starts and `_ask` talks to


## Notes a load instead of doing it: the real one would change the scene and take the test runner with it.
class RecordingSession extends NetSession:
	var loaded := false

	func _load(_save: Dictionary) -> void:
		loaded = true


## #844: a client in this process. It follows the host's own run, so it has to leave as soon as it has joined.
class SameProcessSession extends RecordingSession:
	var host_run_node: Node
	var info_changes := {}  # what it claims to be, over the real `local_info`

	func _follow(_run_node: Node) -> void:
		super(host_run_node)

	func local_info() -> Dictionary:
		return super().merged(info_changes, true)


## #844: a transport that is not ENet: Godot's WebSocket peer.
class StubTransport extends NetTransport:
	const BUFFER_BYTES := 1 << 20  # a run does not fit the default 64 kB

	var let_go: Array[int] = []  # the peers the session asked to disconnect
	var _socket := WebSocketMultiplayerPeer.new()

	func _init() -> void:
		super(_socket)
		_socket.inbound_buffer_size = BUFFER_BYTES
		_socket.outbound_buffer_size = BUFFER_BYTES

	## A closing WebSocket loses its last message. A refused client hangs up by itself once it has read why.
	func disconnect_after_sending(id: int) -> void:
		let_go.append(id)

	func serve(port: int) -> Error:
		return _socket.create_server(port, LOOPBACK)

	func reach(port: int) -> Error:
		return _socket.create_client("ws://%s:%d" % [LOOPBACK, port])


func run() -> bool:
	var finished: Variant = await _run_tests()  # null when a script error cut it short
	_kill_clients()
	_remove_dir(ProjectSettings.globalize_path(CLIENT_DIR))
	return finished == true


## Also when the run quits before `run` gets to it.
func _exit_tree() -> void:
	_kill_clients()


func _run_tests() -> bool:
	await _test_join_snapshot()
	await _test_refusals()
	await _test_blocked_load()
	await _test_killed_client()
	await _test_rejoin()
	await _test_host_quits()
	await _test_host_quits_mid_load()
	await _test_killed_host()
	await _test_full_colony_toast()
	await _test_other_transport()
	await _test_client_watchdog()
	_test_unpack()
	_test_broken_snapshots()
	return true


func _test_join_snapshot() -> void:
	var main := await _hosted_run()
	var world: World = main.world
	var result := await _client([])
	var theirs: Dictionary = result.get("snapshot", {})
	var mine := world.snapshot()
	var settlers: Array = mine.colony.settlers
	var same: Array[String] = []
	for key: String in ["seed", "buildings", "deposits"]:
		if theirs.get(key) == mine[key]:
			same.append(key)
	if theirs.get("colony", {}).get("settlers") == settlers:
		same.append("settlers")
	check(same == ["seed", "buildings", "deposits", "settlers"] and (mine.deposits as Array).size() == 2 and settlers.size() == 1,
		"after joining, the client's snapshot equals the host's for seed, buildings (%d), deposits and settlers (same: %s)" % [world.buildings.size(), same])
	var parts: Array = [mine.colony.get("visitor", {}), mine.pickups, mine.prospected, mine.caught_fish, mine.forage, mine.finds,
		mine.weather.meteors, mine.weather.craters, mine.forestry.saplings, mine.forestry.stumps, mine.fauna, mine.daily.tasks]
	check(not theirs.is_empty() and parts.all(func(part: Variant) -> bool: return not part.is_empty()),
		"a run with something in every part the client checks is accepted")
	var seated: bool = main.coop.player(2) != null
	_let_client_quit()
	await _until(func() -> bool: return main.coop.player(2) == null)
	check(result.get("mirror") == true and result.get("players") == 2 and seated and main.coop.free_index() == 2,
		"the client is player 2 in a mirror of the host's run, and the slot is free again once it quits")
	await _end_run(main)


func _test_refusals() -> void:
	var main := await _hosted_run()
	var reasons := await _client(["refused=1"])
	var seed_value: int = main.world.gen.seed_value
	var told := {
		"version": [GameVersion.text(), "v0.0.0"],
		"protocol": [str(NetSession.PROTOCOL), "999"],
		"save_version": [str(World.SAVE_VERSION), "998"],
		"map_hash": [_hash_of(seed_value), _hash_of(seed_value + 1)],
	}
	var good := reasons.size() == told.size()
	for key: String in told:
		good = good and reasons.get(key) == NetSession.CHECKS[key] % told[key]
	check(good and main.coop.players().size() == 1,
		"a client with another version, protocol, save version or map hash is refused, and the reason names both values: %s" % [reasons.values()])
	await _end_run(main)


func _test_blocked_load() -> void:
	var main := await _hosted_run()
	main.multiplayer.peer_connected.connect(func(id: int) -> void:
		(main.multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(id).ping_interval(PING_MS), CONNECT_ONE_SHOT)
	var result := await _client(["block_ms=%d" % BLOCK_MS])
	var still_seated: bool = main.coop.player(2) != null
	check(result.get("ended") == "" and result.get("players") == 2 and int(result.get("load_ms", 0)) >= BLOCK_MS and still_seated,
		"a client that blocks for 15 s while loading stays connected (loaded in %d ms, still on the host: %s)" % [result.get("load_ms", 0), still_seated])
	await _end_run(main)


## #599: a client that dies without a word is noticed, and only its colonist leaves; the bag waits.
func _test_killed_client() -> void:
	var main := await _hosted_run()
	await _client([])
	var coop: Coop = main.coop
	coop.player(2).inventory.add("glass", BAG_GLASS)
	GameClock.set_speed_override(Player.SIT_TIME_SCALE, 2)
	var killed_at := Time.get_ticks_msec()
	OS.kill(_pids.back())
	await _until(func() -> bool: return coop.player(2) == null)
	var noticed_ms := Time.get_ticks_msec() - killed_at
	GameClock.set_speed_index(1)
	var speed := GameClock.speed()
	GameClock.set_speed_index(0)
	var waiting: Array = coop.park_remotes({}).away_players.values()
	check(noticed_ms <= NOTICE_MS and coop.player(2) == null and waiting.size() == 1 and _glass(waiting[0]) == BAG_GLASS and speed == 1.0,
		"a killed client is noticed after %d ms (at most %d), its colonist leaves, its bag waits and its 4x is gone (speed %.0f)" % [noticed_ms, NOTICE_MS, speed])
	await _end_run(main)


## #599: the colonist belongs to the install, through drop-outs and the host's save.
func _test_rejoin() -> void:
	var main := await _hosted_run()
	await _client([])
	var friend: Player = main.coop.player(2)
	friend.wear("backpack", 1)
	friend.wear("tool", 2)
	friend.inventory.add("glass", BAG_GLASS)
	var kit := _kit(main)
	await _ask("do save_settings")  # rewriting the settings keeps the install id
	await _drop_client(main)

	await _client(["install=other"])
	var stranger: Player = main.coop.player(2)
	var fresh: bool = stranger != null and stranger.inventory.count("glass") == 0 and stranger.gear.tool == 0
	await _drop_client(main)

	await _client([])
	var back := _kit(main) == kit
	await _drop_client(main)
	main.save_to(REJOIN_SLOT)
	await _end_run(main)

	var old := SaveSystem.read(REJOIN_SLOT)
	old.erase("away_players")  # as saved before this key existed
	GameSession.pending_load = old
	main = await _fresh_run()
	var old_loads: bool = main.coop.players().size() == 1
	await _end_run(main)

	GameSession.pending_load = SaveSystem.read(REJOIN_SLOT)
	main = await _fresh_run()
	NetSession.of(get_tree()).host_run(main, 0, LOOPBACK)
	await _client([])
	var after_load := _kit(main) == kit
	check(fresh and back and old_loads and after_load,
		"the same install rejoins with its bag and gear (%s), also after the host saved and loaded (%s); another install gets a free slot with its own colonist (%s); an older save loads (%s)"
		% [back, after_load, fresh, old_loads])
	await _end_run(main)
	SaveSystem.delete(REJOIN_SLOT)


## #599: both ways a host quits.
func _test_host_quits() -> void:
	var results: Array[String] = []
	var good := true
	for way: String in ["pause menu", "window"]:
		var main := await _hosted_run()
		SaveSystem.delete(SaveSystem.AUTOSAVE)
		await _client([])
		main.coop.player(2).inventory.add("glass", BAG_GLASS)
		await _ask("do save")  # the client tries
		var saved_first: Array[bool] = []  # was the save there when the client was let go?
		main.multiplayer.peer_disconnected.connect(func(_id: int) -> void:
			saved_first.append(FileAccess.file_exists(SaveSystem.slot_path(SaveSystem.AUTOSAVE))), CONNECT_ONE_SHOT)
		if way == "window":
			get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
		else:
			main.pause_menu._leave_run()
		var waiting: Array = SaveSystem.read(SaveSystem.AUTOSAVE).get("away_players", {}).values()
		var theirs := await _ask("menu")
		var deadline := Time.get_ticks_msec() + WAIT_MS
		while theirs.get("scene", NetSession.MENU) != NetSession.MENU and Time.get_ticks_msec() < deadline:
			theirs = await _ask("menu")
		var passed: bool = saved_first == ([true] as Array[bool]) and waiting.size() == 1 and _glass(waiting[0]) == BAG_GLASS \
				and theirs.get("scene") == NetSession.MENU and theirs.get("notice") == "The host ended the game" and theirs.get("saves") == false
		good = good and passed
		results.append("%s: saved first %s, client reads \"%s\", has a save %s" % [way, saved_first, theirs.get("notice"), theirs.get("saves")])
		await _end_run(main)
	SaveSystem.delete(SaveSystem.AUTOSAVE)
	check(good, "a quitting host saves first and the client returns to the main menu with \"The host ended the game\", writing no save (%s)" % "; ".join(results))


## #842: a client answers the network while it loads, so a quitting host's disconnect can arrive in the load and take
## the unread goodbye with it.
func _test_host_quits_mid_load() -> void:
	var main := await _hosted_run()
	var loading := await _client(["slow_load_ms=%d" % SLOW_LOAD_MS])
	main.pause_menu._leave_run()
	var theirs := await _ask("menu")
	var deadline := Time.get_ticks_msec() + WAIT_MS
	while theirs.get("scene", NetSession.MENU) != NetSession.MENU and Time.get_ticks_msec() < deadline:
		theirs = await _ask("menu")
	check(loading.get("loading") == true and theirs.get("scene") == NetSession.MENU and theirs.get("notice") == "The host ended the game",
		"a client still loading when the host quits reads \"The host ended the game\" (%s)" % theirs.get("notice"))
	await _end_run(main)
	SaveSystem.delete(SaveSystem.AUTOSAVE)


## #841: a host that dies without a word. The host is a process of its own here, so it can be killed.
func _test_killed_host() -> void:
	var port := await _host_process()
	var loading := await _client(["stall_load=1"], port)
	OS.kill(_pids.front())
	var patient_until := Time.get_ticks_msec() + NOTICE_MS + int(LATE_S * 1000)
	await _until(func() -> bool: return Time.get_ticks_msec() >= patient_until)
	var stalled := await _ask("menu")
	_kill_clients()

	port = await _host_process()
	await _client([], port)
	var killed_at := Time.get_unix_time_from_system()
	OS.kill(_pids.front())
	var theirs := await _ask("menu")
	var deadline := Time.get_ticks_msec() + WAIT_MS
	while theirs.get("scene", NetSession.MENU) != NetSession.MENU and Time.get_ticks_msec() < deadline:
		theirs = await _ask("menu")
	var lost_s: float = theirs.get("lost_at", 0.0) - killed_at
	var waited_s: float = theirs.get("waited_at", 0.0) - killed_at
	_kill_clients()

	check(theirs.get("notice") == NetSession.LOST and lost_s > 0.0 and lost_s <= NOTICE_MS / 1000.0,
		"after the host process is killed the client reads \"%s\" after %.1f s (at most %d)" % [theirs.get("notice"), lost_s, NOTICE_MS / 1000])
	check(loading.get("loading") == true and stalled.get("lost_at") == 0.0 and NetSession.LOAD_TIMEOUT_MS == LOADING_LIMIT_MS,
		"a client still loading the colony is not dropped after %d ms of silence, its limit stays %d ms" % [NOTICE_MS, NetSession.LOAD_TIMEOUT_MS])
	check(waited_s >= WAITING_S - BEAT_S and waited_s <= WAITING_S + LATE_S,
		"the client shows \"Waiting for the host\" %.1f s after the kill, 3 s after its last word" % waited_s)


## #983: a client in use outlives its watchdog, and a question to one that has ended does not wait for it.
func _test_client_watchdog() -> void:
	var main := await _hosted_run()
	await _client(["refused=1", "watchdog=%d" % WATCHDOG_S])  # loads no colony, so the join takes little of the watchdog
	var from := Time.get_ticks_msec()
	var asked_ms := 0
	var answered := true
	while answered and asked_ms <= (WATCHDOG_S + 1) * 1000:
		answered = not (await _ask("menu")).is_empty()
		asked_ms = Time.get_ticks_msec() - from
	check(answered, "a client with a %d s watchdog still answers after %.1f s of questions (last one answered: %s)" % [WATCHDOG_S, asked_ms / 1000.0, answered])
	var pid: int = _pids.back()
	if not answered:
		print("  the client stopped answering (still running: %s, answer file: %s); its log:\n" % [OS.is_process_running(pid), FileAccess.file_exists(_answer_path())], FileAccess.get_file_as_string(ProjectSettings.globalize_path(_client_dir).path_join("client.log")))
	_let_client_quit()
	await _until(func() -> bool: return not OS.is_process_running(pid))
	from = Time.get_ticks_msec()
	var reply := await _ask("menu")
	var waited_ms := Time.get_ticks_msec() - from
	check(reply.is_empty() and waited_ms < PROMPT_MS and not FileAccess.file_exists(_answer_path() + ".ask"),
		"a question to an ended client returns {} after %d ms (under %d) and leaves no question behind" % [waited_ms, PROMPT_MS])
	await _end_run(main)


## Starts a host in a process of its own, the first of `_pids`, and returns its port.
func _host_process() -> int:
	_client_dir = CLIENT_DIR.path_join("host")
	var answer := await _client(["host=1"], UNUSED_PORT)  # it joins nobody
	_client_dir = CLIENT_DIR
	return int(answer.get("port", 0))


## The bag and gear of the colonist in slot 2.
func _kit(main: Node) -> Array:
	var friend: Player = main.coop.player(2)
	return [] if friend == null else [friend.inventory.to_save(), friend.gear.duplicate()]


## Glass in the bag of a Player.to_save() record; a loaded one holds floats.
func _glass(record: Dictionary) -> int:
	var total := 0
	for stack: Variant in record.inventory:
		if stack != null and stack.id == "glass":
			total += int(stack.count)
	return total


## The client quits on its own; waits until the host has let go of its colonist.
func _drop_client(main: Node) -> void:
	_let_client_quit()
	await _until(func() -> bool: return main.coop.player(2) == null)


## The client's answer to `question` (see tests/net_client.gd), {} when it did not answer or has ended.
func _ask(question: String) -> Dictionary:
	var asked := _answer_path() + ".ask"
	var told := _answer_path() + ".reply"
	var file := FileAccess.open(asked + ".tmp", FileAccess.WRITE)
	file.store_var(question)
	file.close()
	DirAccess.rename_absolute(asked + ".tmp", asked)
	var pid: int = _pid_of[_client_dir]
	# Windows refuses a file another program, e.g. a virus scanner, still has open; the next frame tries again
	await _until(func() -> bool: return FileAccess.open(told, FileAccess.READ) != null or not OS.is_process_running(pid))
	var answer := FileAccess.open(told, FileAccess.READ)
	if answer == null:
		DirAccess.remove_absolute(asked)  # a later client in this dir must not answer it
		return {}
	var result: Dictionary = answer.get_var()
	answer.close()
	DirAccess.remove_absolute(told)
	return result


## The snapshot comes from another machine: capped, and never decoded with objects.
func _test_unpack() -> void:
	var raw := var_to_bytes({"world": {"seed": 42}})
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var object := var_to_bytes_with_objects({"world": {"seed": RefCounted.new()}})
	var decoded := NetSession.unpack(object.compress(FileAccess.COMPRESSION_ZSTD), object.size())
	check(NetSession.unpack(packed, raw.size()) == {"world": {"seed": 42}} and NetSession.unpack(packed, NetSession.MAX_SNAPSHOT_BYTES + 1).is_empty()
		and not decoded.get("world", {}).get("seed") is RefCounted,
		"a snapshot over the size cap is refused and objects in one are not decoded")


## Each of these would stop the load halfway with a script error. The client must be told instead, and enter no run.
func _test_broken_snapshots() -> void:
	var broken := {
		"no world": {},
		"no seed": {"world": {}},
		"seed null": {"world": {"seed": null}},
		"seed as text": {"world": {"seed": "42"}},
		"players not a list": {"world": {"seed": 42}, "players": {}},
		"player bag slot": {"world": {"seed": 42}, "players": [{"inventory": [null, {"id": "glass"}]}]},
	}
	var rows := {
		"buildings": [{"id": "crate", "rot": 0}],
		"deposits": [[1, 2]],
		"pickups": [{"item": "glass", "x": 1.0}],
		"prospected": [[1, 2]],
		"forage": [[1, 2]],
		"finds": [[1]],
		"fauna": [{"home": [1]}],
		"weather": {"craters": [[1, 2]]},
		"forestry": {"trees": [[1, 2, "tree_palm"]]},
		"daily": {"tasks": [{"id": "bring_regolith"}]},
		"colony": {"settlers": [{"name": "Ada", "suit": "ffffff", "accent": "ffffff", "hungry": false}]},
	}
	for key: String in rows:
		broken["short row in " + key] = {"world": {"seed": 42, key: rows[key]}}
	var accepted: Array[String] = []
	for what: String in broken:
		var raw := var_to_bytes(broken[what])
		if not NetSession.unpack(raw.compress(FileAccess.COMPRESSION_ZSTD), raw.size()).is_empty():
			accepted.append(what)
	check(accepted.is_empty(), "a snapshot that misses what the load reads is refused, %d kinds (accepted: %s)" % [broken.size(), accepted])

	var session := RecordingSession.new()
	add_child(session)
	var told: Array[String] = []
	session.closed.connect(func(reason: String) -> void: told.append(reason))
	session.join(LOOPBACK, UNUSED_PORT)
	var no_seed := var_to_bytes({"world": {}})
	session.load_run(no_seed.compress(FileAccess.COMPRESSION_ZSTD), no_seed.size())
	check(told == ([NetSession.UNREADABLE] as Array[String]) and not session.loaded and session.multiplayer.multiplayer_peer is OfflineMultiplayerPeer,
		"a client sent a run without a seed is told so and disconnected, and loads nothing")
	session.free()


## A paused run with something in every part of the save a snapshot is checked for, open to a client on a free port.
func _hosted_run() -> Node:
	var main := await _fresh_run()
	var world: World = main.world
	var near := world.gen.spawn_cell
	for id: String in ["crate", "smelter", "solar"]:
		world.place_building(id, _spot_near(world, id, near))
	var habitat := world.place_building("habitat", _spot_near(world, "habitat", near)) as Habitat
	world.colony.spawn_settler(habitat)
	habitat.pantry = Colony.ARRIVAL_FOOD
	world.colony._next_arrival_day = GameClock.day_number()
	world.colony.arrive()  # a visitor waiting to be asked in
	var rocks: Array[Vector2i] = []
	for c: Vector2i in world.gen.deposits:
		if world.gen.deposits[c].type == "rock" and world.gen.deposits[c].hits > 1 and rocks.size() < 2:
			rocks.append(c)
	world.hit_deposit(rocks[0])
	while not world.deposit_at(rocks[1]).is_empty():
		world.hit_deposit(rocks[1])
	var host: Player = main.coop.player(1)
	host.inventory.add("glass", 1)
	host.add_buddy()
	host._spawn_pickup("regolith", host.global_position)
	world.find_building("crash_pod").storage.add("glass", 1)
	world.pick_plant(world.forage.plants.keys()[0])
	world.collect_find(world.finds.spots.keys()[0])
	world.prospected[rocks[0]] = "rock"
	world.caught_fish["fish"] = true
	world.forestry.plant(_free_cell_near(world, near, []))
	world.forestry.stumps[rocks[1]] = GameClock.DAY_LENGTH
	world.spawn_meteor(1)
	world.land_meteor()
	world.daily.tasks = [{"day": 1, "id": "bring_regolith", "count": 6, "progress": 0, "claimed": false}]
	var err := NetSession.of(get_tree()).host_run(main, 0, LOOPBACK)
	if err != OK:
		check(false, "the host could not open a port (error %d)" % err)
	return main


## #700: a run with every slot taken has none left for a friend.
func _test_full_colony_toast() -> void:
	var main := await _fresh_run()
	for index in range(2, Coop.MAX_PLAYERS + 1):
		main.spawn_player(index, Color.RED, Color.BLUE)
	main._open_to_network(0, LOOPBACK)
	var toast: String = main.hud.message_toast()
	check(toast.contains("colony is full") and not toast.contains("can join"),
		"hosting a full colony does not invite a friend (%s)" % toast)
	await _end_run(main)


## #844: the session over a peer that is not ENet, with the client in this process. The runner turns a script error
## into a failure.
func _test_other_transport() -> void:
	var main := await _fresh_run()
	var coop: Coop = main.coop
	var host := NetSession.of(get_tree())
	var port := _free_tcp_port()
	var transport := StubTransport.new()
	var serving := transport.serve(port) == OK
	host.host_over(transport, main)

	var joined: Array[bool] = []  # was the client's colonist there when it joined?
	var guest := _stub_client(main)
	guest.joined.connect(func() -> void:
		joined.append(coop.player(2) != null)
		guest.close())
	_join_stub(guest, port)
	await _until(func() -> bool: return not joined.is_empty() and coop.player(2) == null)
	check(serving and joined == ([true] as Array[bool]) and guest.loaded and coop.free_index() == 2,
		"a client on a stub transport that is not ENet joins as player 2, and its slot is free again once it leaves")
	_free_stub_client(guest)

	var told: Array[String] = []
	var old := _stub_client(main)
	old.info_changes = {"protocol": 0}
	old.closed.connect(func(reason: String) -> void: told.append(reason))
	_join_stub(old, port)
	await _until(func() -> bool: return not told.is_empty() and main.multiplayer.get_peers().is_empty())
	check(told == ([NetSession.CHECKS.protocol % [NetSession.PROTOCOL, 0]] as Array[String]) and not old.loaded and transport.let_go.size() == 1,
		"a client refused over the stub transport reads why, and the session asks the transport to disconnect it (%s)" % [told])
	_free_stub_client(old)
	await _end_run(main)


## A client session with a multiplayer of its own. RPC paths count from its parent, as they do from /root on the host.
func _stub_client(host_run_node: Node) -> SameProcessSession:
	var root := Node.new()
	add_child(root)
	get_tree().set_multiplayer(SceneMultiplayer.new(), root.get_path())
	var session := SameProcessSession.new()
	session.host_run_node = host_run_node
	root.add_child(session)
	return session


func _join_stub(client: NetSession, port: int) -> void:
	var transport := StubTransport.new()
	if transport.reach(port) == OK:
		client.join_over(transport, "the stub host")


func _free_stub_client(client: NetSession) -> void:
	var root := client.get_parent()
	client.close()
	get_tree().set_multiplayer(null, root.get_path())
	root.free()


## A WebSocket server can't say which port it got for 0, so the port is picked first.
func _free_tcp_port() -> int:
	var probe := TCPServer.new()
	probe.listen(0, LOOPBACK)
	var port := probe.get_local_port()
	probe.stop()
	return port


func _end_run(main: Node) -> void:
	_kill_clients()
	main.queue_free()
	await get_tree().process_frame


func _hash_of(world_seed: int) -> String:
	return NetSession.map_hash(WorldGen.new().generate(world_seed))


## Starts a client on this host and returns what it wrote, {} when it did not answer in time. It stays
## connected until `_let_client_quit` or `_kill_clients`. It joins `port`, or this process's host when 0.
func _client(extra: Array[String], port := 0) -> Dictionary:
	var dir := ProjectSettings.globalize_path(_client_dir)
	DirAccess.make_dir_recursive_absolute(dir)
	_let_client_quit()  # no answer of an earlier client is left
	var args: Array[String] = ["--headless", "--max-fps", "60", "--path", ProjectSettings.globalize_path("res://"),
		"--log-file", dir.path_join("client.log"), "res://tests/net_client.tscn", "--",
		"port=%d" % (port if port > 0 else NetSession.of(get_tree()).bound_port()), "out=" + _answer_path()]
	args.append_array(extra)
	# The child inherits the environment, and user:// follows this variable: it gets a user folder of its own.
	var home := "APPDATA" if OS.get_name() == "Windows" else "XDG_DATA_HOME"
	var own := OS.get_environment(home)
	OS.set_environment(home, dir)
	var pid := OS.create_process(OS.get_executable_path(), args)
	if own.is_empty():
		OS.unset_environment(home)
	else:
		OS.set_environment(home, own)
	_pids.append(pid)
	_pid_of[_client_dir] = pid
	await _until(func() -> bool: return FileAccess.file_exists(_answer_path()) or not OS.is_process_running(pid))
	if not FileAccess.file_exists(_answer_path()):
		print("  no answer from the client; its log:\n", FileAccess.get_file_as_string(dir.path_join("client.log")))
		return {}
	var answer := FileAccess.open(_answer_path(), FileAccess.READ)
	var result: Dictionary = answer.get_var()
	answer.close()  # Windows does not delete an open file, and deleting it is what lets the client quit
	return result


## The client leaves by itself once its answer is gone.
func _let_client_quit() -> void:
	DirAccess.remove_absolute(_answer_path())


func _answer_path() -> String:
	return ProjectSettings.globalize_path(_client_dir).path_join("answer.bin")


## Runs frames, so the host keeps serving the connection, until `done` or WAIT_MS of real time have passed.
func _until(done: Callable) -> void:
	var deadline := Time.get_ticks_msec() + WAIT_MS
	while not done.call() and Time.get_ticks_msec() < deadline:
		OS.delay_msec(FRAME_WAIT_MS)
		await get_tree().process_frame


func _kill_clients() -> void:
	for pid in _pids:
		if OS.is_process_running(pid):
			OS.kill(pid)
	_pids.clear()
	_pid_of.clear()


func _remove_dir(path: String) -> void:
	for sub in DirAccess.get_directories_at(path):
		_remove_dir(path.path_join(sub))
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)
