extends "res://tests/test_base.gd"
## Online co-op by address (#590): this process hosts, tests/net_client.gd joins from a second process on
## 127.0.0.1. Each client gets a user folder of its own and is killed when its test ends, however it ends.

const LOOPBACK := "127.0.0.1"
const CLIENT_DIR := "user://test_net_client"
const BLOCK_MS := 15000  # the ticket's 15 s load
## ENet gives up after a number of round trips, and assumes slow ones on a new connection. Frequent pings before the
## block teach it the real, short ones, as in a longer session; without `set_timeout` this test then fails.
const PING_MS := 20
const WAIT_MS := 120000  # a client start, a blocked load and a slow machine
const FRAME_WAIT_MS := 5  # --fixed-fps does not pace headless frames; waiting for a process should not take a whole core

var _pids: Array[int] = []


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
	_test_unpack()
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


## The snapshot comes from another machine: capped, and never decoded with objects.
func _test_unpack() -> void:
	var raw := var_to_bytes({"world": {"seed": 42}})
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var object := var_to_bytes_with_objects({"world": {"seed": RefCounted.new()}})
	var decoded := NetSession.unpack(object.compress(FileAccess.COMPRESSION_ZSTD), object.size())
	check(NetSession.unpack(packed, raw.size()) == {"world": {"seed": 42}} and NetSession.unpack(packed, NetSession.MAX_SNAPSHOT_BYTES + 1).is_empty()
		and not decoded.get("world", {}).get("seed") is RefCounted,
		"a snapshot over the size cap is refused and objects in one are not decoded")


## A paused run with machines, a settler, a mined-out and a half-mined deposit, open to a client on a free port.
func _hosted_run() -> Node:
	var main := await _fresh_run()
	var world: World = main.world
	var near := world.gen.spawn_cell
	for id: String in ["crate", "smelter", "solar"]:
		world.place_building(id, _spot_near(world, id, near))
	world.colony.spawn_settler(world.place_building("habitat", _spot_near(world, "habitat", near)) as Habitat)
	var rocks: Array[Vector2i] = []
	for c: Vector2i in world.gen.deposits:
		if world.gen.deposits[c].type == "rock" and world.gen.deposits[c].hits > 1 and rocks.size() < 2:
			rocks.append(c)
	world.hit_deposit(rocks[0])
	while not world.deposit_at(rocks[1]).is_empty():
		world.hit_deposit(rocks[1])
	var err := NetSession.of(get_tree()).host_run(main, 0, LOOPBACK)
	if err != OK:
		check(false, "the host could not open a port (error %d)" % err)
	return main


func _end_run(main: Node) -> void:
	_kill_clients()
	main.queue_free()
	await get_tree().process_frame


func _hash_of(world_seed: int) -> String:
	return NetSession.map_hash(WorldGen.new().generate(world_seed))


## Starts a client on this host and returns what it wrote, {} when it did not answer in time. It stays
## connected until `_let_client_quit` or `_kill_clients`.
func _client(extra: Array[String]) -> Dictionary:
	var dir := ProjectSettings.globalize_path(CLIENT_DIR)
	DirAccess.make_dir_recursive_absolute(dir)
	_let_client_quit()  # no answer of an earlier client is left
	var args: Array[String] = ["--headless", "--max-fps", "60", "--path", ProjectSettings.globalize_path("res://"),
		"--log-file", dir.path_join("client.log"), "res://tests/net_client.tscn", "--",
		"port=%d" % NetSession.of(get_tree()).bound_port(), "out=" + _answer_path()]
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
	return ProjectSettings.globalize_path(CLIENT_DIR).path_join("answer.bin")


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


func _remove_dir(path: String) -> void:
	for sub in DirAccess.get_directories_at(path):
		_remove_dir(path.path_join(sub))
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)
