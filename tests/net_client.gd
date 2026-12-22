extends Node
## The joining game of tests/features/test_net_session.gd, which starts this scene as a second process:
##   godot --headless --path . res://tests/net_client.tscn -- port=<port> out=<file> [block_ms=<ms>] [refused=1]
## Joins 127.0.0.1 and writes what it got to `out` with store_var. `refused=1` tries every mismatch instead.

const TEST_SAVE_DIR := "user://test_saves"
const LOOPBACK := "127.0.0.1"
const WATCHDOG_SECONDS := 150.0  # the test kills this process; this is for a test run that died itself
const WARM_UP_SECONDS := 3.0  # before a block; see PING_MS in the test
const SETTLE_SECONDS := 2.0  # a dropped connection shows within this time after a block


## A client that can lie about itself and freeze while it loads.
class FakeClient extends NetSession:
	var fake_info := {}
	var seed_shift := 0  # builds another map than the seed says, like a generator that differs
	var block_ms := 0

	func local_info() -> Dictionary:
		return super().merged(fake_info, true)

	func _generate(world_seed: int) -> WorldGen:
		return super(world_seed + seed_shift)

	func _load(save: Dictionary) -> void:
		if block_ms > 0:
			await get_tree().create_timer(WARM_UP_SECONDS).timeout
			OS.delay_msec(block_ms)
		await super(save)


## Survives the scene change into the joined run.
class Driver extends Node:
	var args := {}
	var session := FakeClient.new()
	var joined := false
	var ended := ""  # why the session closed

	func _ready() -> void:
		get_tree().root.add_child.call_deferred(session)
		await session.ready
		session.joined.connect(func() -> void: joined = true)
		session.closed.connect(func(reason: String) -> void: ended = reason)
		get_tree().create_timer(WATCHDOG_SECONDS).timeout.connect(get_tree().quit.bind(1))
		if args.has("refused"):
			_write(await _try_mismatches())
		else:
			_write(await _join())
		while FileAccess.file_exists(str(args.out)):  # stays connected until the test has read it
			await get_tree().process_frame
		session.close()
		get_tree().quit()

	func _join() -> Dictionary:
		session.block_ms = int(args.get("block_ms", 0))
		var started := Time.get_ticks_msec()
		session.join(LOOPBACK, int(args.port))
		while not joined and ended.is_empty():
			await get_tree().process_frame
		var load_ms := Time.get_ticks_msec() - started
		if not joined:
			return {"ended": ended, "load_ms": load_ms}
		var main := get_tree().current_scene
		await get_tree().create_timer(SETTLE_SECONDS).timeout
		return {"ended": ended, "load_ms": load_ms, "mirror": main.world.mirror_mode, "players": main.coop.players().size(), "snapshot": main.world.snapshot()}

	## Joins once per mismatch; returns what each attempt was told.
	func _try_mismatches() -> Dictionary:
		var reasons := {}
		for info: Dictionary in [{"version": "v0.0.0"}, {"protocol": 999}, {"save_version": 998}]:
			reasons[info.keys()[0]] = await _refusal(info, 0)
		reasons["map_hash"] = await _refusal({}, 1)
		return reasons

	func _refusal(info: Dictionary, seed_shift: int) -> String:
		session.fake_info = info
		session.seed_shift = seed_shift
		session.join(LOOPBACK, int(args.port))
		return await session.closed

	## Under its final name only when complete, because the test reads it as soon as it exists.
	func _write(result: Dictionary) -> void:
		var out := str(args.out)
		var file := FileAccess.open(out + ".tmp", FileAccess.WRITE)
		file.store_var(result)
		file.close()
		DirAccess.rename_absolute(out + ".tmp", out)


func _ready() -> void:
	SaveSystem.dir = TEST_SAVE_DIR  # on top of the user folder of its own the test gives this process
	GameSettings.path = TEST_SAVE_DIR + "/settings.cfg"
	var driver := Driver.new()
	for arg: String in OS.get_cmdline_user_args():
		driver.args[arg.get_slice("=", 0)] = arg.trim_prefix(arg.get_slice("=", 0) + "=")
	get_tree().root.add_child.call_deferred(driver)
